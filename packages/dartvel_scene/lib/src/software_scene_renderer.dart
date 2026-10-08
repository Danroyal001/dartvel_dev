/// A bounded, flat shaded Canvas renderer for devices without Flutter GPU.
library dartvel_scene.software;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart'
    show DVSceneCanvasRenderer;

import 'scene_material.dart';

typedef _SoftwareLight = ({
  DVSceneLight light,
  DVVec3 direction,
  DVVec3 position,
  List<double> rgb,
});

/// Renders primitive meshes without GPU APIs. Imported models, textures,
/// shadows and metallic/roughness response are not supported.
final class DVSoftwareSceneRenderer implements DVSceneCanvasRenderer {
  final Map<int, DVSceneMaterialSpec> _materials = {};
  final Map<(DVScenePrimitiveShape, DVVec3, int), List<List<DVVec3>>> _meshes =
      {};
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
    _meshes.clear();
  }

  @override
  void paint(ui.Canvas canvas, ui.Size size, DVSceneFrame frame) {
    if (_disposed || size.isEmpty) return;
    // Raster cost is proportional to pixels. A large CPU viewport uses a
    // bounded backing image; camera/picking still use the displayed size.
    final scale = math.min(1.0, math.sqrt(90000 / (size.width * size.height)));
    if (scale >= 1) {
      _paint(canvas, size, frame);
      return;
    }
    final backing = ui.Size(
      math.max(1, (size.width * scale).round()).toDouble(),
      math.max(1, (size.height * scale).round()).toDouble(),
    );
    final recorder = ui.PictureRecorder();
    _paint(ui.Canvas(recorder), backing, frame);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      backing.width.toInt(),
      backing.height.toInt(),
    );
    canvas.drawImageRect(
      image,
      ui.Offset.zero & backing,
      ui.Offset.zero & size,
      ui.Paint()..filterQuality = .low,
    );
    image.dispose();
    picture.dispose();
  }

  void _paint(ui.Canvas canvas, ui.Size size, DVSceneFrame frame) {
    if (_disposed || size.isEmpty) return;
    final lights = <_SoftwareLight>[
      for (final draw in frame.lights)
        (
          light: draw.light,
          direction: draw.world
              .transformDirection(
                draw.light.direction ?? const DVVec3(0, -1, 0),
              )
              .normalized(),
          position: draw.world.transformPoint(.zero),
          rgb: DVSceneMaterialSpec.channels(draw.light.color),
        ),
    ];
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
      final base = DVSceneMaterialSpec.channels(material.baseColor);
      final glow = DVSceneMaterialSpec.channels(material.emissive);
      final center = camera(draw.world.transformPoint(.zero));
      final radius = draw.world
          .transformDirection(DVVec3(primitive.size.x, 0, 0))
          .length;
      final segments = (focal * radius / math.max(view.near, center.z) / 8)
          .ceil()
          .clamp(6, 20);
      final transformed = Map<DVVec3, DVVec3>.identity();
      final cameraPoints = Map<DVVec3, DVVec3>.identity();
      DVVec3 worldPoint(DVVec3 p) =>
          transformed.putIfAbsent(p, () => draw.world.transformPoint(p));
      DVVec3 cameraPoint(DVVec3 p) =>
          cameraPoints.putIfAbsent(p, () => camera(p));
      for (final local in _mesh(primitive, segments)) {
        final world = local.map(worldPoint).toList();
        final normal = (world[1] - world[0])
            .cross(world[2] - world[0])
            .normalized();
        final midpoint = (world[0] + world[1] + world[2]) * (1 / 3);
        final facing = normal.dot(view.eye - midpoint);
        if (frame.mirrored ? facing >= 0 : facing <= 0) continue;
        final polygon = world.map(cameraPoint).toList();
        // Clip rather than dropping a triangle that crosses the near/far plane.
        final clipped = _clip(_clip(polygon, view.near, true), view.far, false);
        for (int i = 1; i + 1 < clipped.length; i++) {
          final points = [clipped[0], clipped[i], clipped[i + 1]];
          triangles.add((
            depth: points.fold<double>(0, (s, p) => s + p.z) / 3,
            points: points.map(project).toList(),
            color: _shade(
              material,
              lights,
              base,
              glow,
              midpoint,
              frame.mirrored ? -normal : normal,
            ),
          ));
        }
      }
    }
    triangles.sort((a, b) => b.depth.compareTo(a.depth));
    if (triangles.isEmpty) return;
    canvas.save();
    canvas.clipRect(ui.Offset.zero & size);
    // Constant face colours avoid Skia's per-pixel vertex-colour interpolation
    // on its software rasterizer. Batch only consecutive colours, preserving
    // painter order even for transparent faces.
    final paint = ui.Paint();
    var points = <ui.Offset>[];
    ui.Color? color;
    void flush() {
      if (points.isEmpty) return;
      final vertices = ui.Vertices(.triangles, points);
      canvas.drawVertices(vertices, .srcOver, paint..color = color!);
      vertices.dispose();
      points = [];
    }

    for (final triangle in triangles) {
      if (color != triangle.color) {
        flush();
        color = triangle.color;
      }
      points.addAll(triangle.points);
    }
    flush();
    canvas.restore();
  }

  List<List<DVVec3>> _mesh(DVScenePrimitive primitive, int segments) {
    final key = (primitive.shape, primitive.size, segments);
    final cached = _meshes[key];
    if (cached != null) return cached;
    if (_meshes.length >= 128) _meshes.remove(_meshes.keys.first);
    // Intern shared corners once, so each vertex transforms only once per draw.
    final corners = <DVVec3, DVVec3>{};
    final mesh = [
      for (final triangle in _geometry(primitive, segments))
        [for (final p in triangle) corners.putIfAbsent(p, () => p)],
    ];
    _meshes[key] = mesh;
    return mesh;
  }

  static List<DVVec3> _clip(List<DVVec3> input, double plane, bool near) {
    final output = <DVVec3>[];
    if (input.isEmpty) return output;
    if (input.every((p) => near ? p.z >= plane : p.z <= plane)) return input;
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
    List<_SoftwareLight> lights,
    List<double> base,
    List<double> glow,
    DVVec3 point,
    DVVec3 normal,
  ) {
    final illumination = <double>[0.18, 0.18, 0.18];
    for (final draw in lights) {
      final light = draw.light;
      final direction = draw.direction;
      final delta = draw.position - point;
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
      final rgb = draw.rgb;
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
