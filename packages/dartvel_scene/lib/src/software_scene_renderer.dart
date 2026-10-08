/// A bounded, flat shaded Canvas renderer for devices without Flutter GPU.
library dartvel_scene.software;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart'
    show DVSceneCanvasRenderer;

import 'scene_material.dart';

/// Renders primitive meshes without GPU APIs. Imported models, textures,
/// shadows and metallic/roughness response are not supported.
final class DVSoftwareSceneRenderer implements DVSceneCanvasRenderer {
  final Map<int, DVSceneMaterialSpec> _materials = {};
  int _next = 1;
  bool _disposed = false;
  @override
  String get name => 'software';
  @override
  DV3DDegradation initialize() => .none;
  @override
  DVSceneResource upload(
    String assetKey,
    DVSceneAsset asset,
    DVSceneAssetState loaded,
  ) {
    final resource = DVSceneResource(_next++, assetKey);
    if (asset.kind == .material) {
      _materials[resource.handle] = DVSceneMaterialSpec.fromBytes(
        loaded.bytes!,
      );
    }
    return resource;
  }

  @override
  void release(DVSceneResource resource) => _materials.remove(resource.handle);
  @override
  void render(DVSceneFrame frame) {}
  @override
  void dispose() {
    _disposed = true;
    _materials.clear();
  }

  @override
  void paint(ui.Canvas canvas, ui.Size size, DVSceneFrame frame) {
    if (_disposed || size.isEmpty) return;
    final view = frame.view;
    final forward = (view.target - view.eye).normalized();
    final right = forward.cross(view.up).normalized();
    final up = right.cross(forward);
    final focal =
        size.height / (2 * math.tan(view.fovYDegrees * math.pi / 360));
    DVVec3 camera(DVVec3 p) {
      final d = p - view.eye;
      return DVVec3(d.dot(right), d.dot(up), d.dot(forward));
    }

    ui.Offset project(DVVec3 p) => ui.Offset(
      size.width / 2 + focal * p.x / p.z,
      size.height / 2 - focal * p.y / p.z,
    );
    final triangles =
        <({double depth, List<ui.Offset> points, ui.Color color})>[];
    for (final draw in frame.draws) {
      final primitive = draw.primitive;
      if (primitive == null) continue;
      final material =
          _materials[draw.material?.handle] ?? const DVSceneMaterialSpec();
      final center = camera(draw.world.transformPoint(.zero));
      final radius = draw.world
          .transformDirection(DVVec3(primitive.size.x, 0, 0))
          .length;
      final segments = (focal * radius / math.max(view.near, center.z) / 8)
          .ceil()
          .clamp(6, 20);
      for (final local in _geometry(primitive, segments)) {
        final world = local.map(draw.world.transformPoint).toList();
        final normal = (world[1] - world[0])
            .cross(world[2] - world[0])
            .normalized();
        final midpoint = (world[0] + world[1] + world[2]) * (1 / 3);
        final facing = normal.dot(view.eye - midpoint);
        if (frame.mirrored ? facing >= 0 : facing <= 0) continue;
        final polygon = world.map(camera).toList();
        // Clip rather than dropping a triangle that crosses the near/far plane.
        final clipped = _clip(_clip(polygon, view.near, true), view.far, false);
        for (int i = 1; i + 1 < clipped.length; i++) {
          final points = [clipped[0], clipped[i], clipped[i + 1]];
          triangles.add((
            depth: points.fold<double>(0, (s, p) => s + p.z) / 3,
            points: points.map(project).toList(),
            color: _shade(
              material,
              frame.lights,
              midpoint,
              frame.mirrored ? -normal : normal,
            ),
          ));
        }
      }
    }
    triangles.sort((a, b) => b.depth.compareTo(a.depth));
    if (triangles.isEmpty) return;
    final vertices = ui.Vertices(
      .triangles,
      [for (final t in triangles) ...t.points],
      colors: [
        for (final t in triangles) ...[t.color, t.color, t.color],
      ],
    );
    canvas.save();
    canvas.clipRect(ui.Offset.zero & size);
    canvas.drawVertices(
      vertices,
      .srcOver,
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
    canvas.restore();
    vertices.dispose();
  }

  static List<DVVec3> _clip(List<DVVec3> input, double plane, bool near) {
    final output = <DVVec3>[];
    if (input.isEmpty) return output;
    var previous = input.last;
    bool inside(DVVec3 p) => near ? p.z >= plane : p.z <= plane;
    for (final current in input) {
      if (inside(previous) != inside(current)) {
        final t = (plane - previous.z) / (current.z - previous.z);
        output.add(previous + (current - previous) * t);
      }
      if (inside(current)) output.add(current);
      previous = current;
    }
    return output;
  }

  static ui.Color _shade(
    DVSceneMaterialSpec material,
    List<DVSceneLightDraw> lights,
    DVVec3 point,
    DVVec3 normal,
  ) {
    final base = DVSceneMaterialSpec.channels(material.baseColor);
    final glow = DVSceneMaterialSpec.channels(material.emissive);
    final illumination = <double>[0.18, 0.18, 0.18];
    for (final draw in lights) {
      final light = draw.light;
      final direction = draw.world
          .transformDirection(light.direction ?? const DVVec3(0, -1, 0))
          .normalized();
      final delta = draw.world.transformPoint(.zero) - point;
      var weight = light.intensity;
      final toward = light.type == .directional
          ? -direction
          : delta.normalized();
      if (light.type != .directional) {
        final range = light.range;
        if (range != null && range > 0)
          weight *= math.max(0, 1 - delta.length / range);
        if (light.type == .spot) {
          final cosine = (-toward).dot(direction);
          final outer = math.cos(
            (light.outerConeDegrees ?? 45) * math.pi / 180,
          );
          final inner = math.cos((light.innerConeDegrees ?? 0) * math.pi / 180);
          weight *= ((cosine - outer) / math.max(0.00001, inner - outer)).clamp(
            0,
            1,
          );
        }
      }
      weight *= math.max(0, normal.dot(toward));
      final rgb = DVSceneMaterialSpec.channels(light.color);
      for (int i = 0; i < 3; i++) {
        illumination[i] += rgb[i] * weight;
      }
    }
    int channel(int i) =>
        ((base[i] * illumination[i] + glow[i]).clamp(0, 1) * 255).round();
    return ui.Color.fromARGB(
      (material.opacity * 255).round(),
      channel(0),
      channel(1),
      channel(2),
    );
  }

  static Iterable<List<DVVec3>> _geometry(
    DVScenePrimitive primitive,
    int segments,
  ) sync* {
    final s = primitive.size;
    if (primitive.shape == .sphere) {
      final rings = segments ~/ 2;
      DVVec3 point(int ring, int segment) {
        final latitude = math.pi * ring / rings;
        final longitude = 2 * math.pi * segment / segments;
        return DVVec3(
          s.x * math.sin(latitude) * math.cos(longitude),
          s.x * math.cos(latitude),
          s.x * math.sin(latitude) * math.sin(longitude),
        );
      }

      for (int r = 0; r < rings; r++) {
        for (int j = 0; j < segments; j++) {
          final a = point(r, j),
              b = point(r + 1, j),
              c = point(r + 1, j + 1),
              d = point(r, j + 1);
          yield [a, d, b];
          yield [d, c, b];
        }
      }
      return;
    }
    final x = s.x / 2, y = s.y / 2, z = s.z / 2;
    if (primitive.shape == .plane) {
      yield [DVVec3(-x, 0, -z), DVVec3(-x, 0, z), DVVec3(x, 0, z)];
      yield [DVVec3(-x, 0, -z), DVVec3(x, 0, z), DVVec3(x, 0, -z)];
      return;
    }
    final vertices = [
      DVVec3(-x, -y, -z),
      DVVec3(x, -y, -z),
      DVVec3(x, y, -z),
      DVVec3(-x, y, -z),
      DVVec3(-x, -y, z),
      DVVec3(x, -y, z),
      DVVec3(x, y, z),
      DVVec3(-x, y, z),
    ];
    for (final face in [
      [4, 5, 6, 7],
      [1, 0, 3, 2],
      [0, 4, 7, 3],
      [5, 1, 2, 6],
      [3, 7, 6, 2],
      [0, 1, 5, 4],
    ]) {
      yield [vertices[face[0]], vertices[face[1]], vertices[face[2]]];
      yield [vertices[face[0]], vertices[face[2]], vertices[face[3]]];
    }
  }
}
