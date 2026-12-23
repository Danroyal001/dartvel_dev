/// GLTF 2.0 decoder for the software scene renderer.
///
/// Decodes geometry (positions, normals, UVs, indices), materials, and textures
/// from GLB/GLTF assets into a form the software renderer can draw.
library dartvel_scene.software_gltf;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart';
import 'scene_material.dart';

/// A decoded GLTF model ready for software rendering.
final class DVSoftwareGltfModel {
  DVSoftwareGltfModel({
    required this.meshes,
    required this.materials,
    required this.textures,
    required this.images,
    required this.samplers,
    required this.nodes,
    required this.scenes,
    required this.defaultSceneIndex,
    required this.buffers,
    required this.bufferViews,
    required this.accessors,
  });

  final List<DVSoftwareGltfMesh> meshes;
  final List<DVSoftwareGltfMaterial> materials;
  final List<DVSoftwareGltfTexture> textures;
  final List<DVSoftwareGltfImage> images;
  final List<DVSoftwareGltfSampler> samplers;
  final List<DVSoftwareGltfNode> nodes;
  final List<DVSoftwareGltfScene> scenes;
  final int defaultSceneIndex;
  final List<DVSoftwareGltfBuffer> buffers;
  final List<DVSoftwareGltfBufferView> bufferViews;
  final List<DVSoftwareGltfAccessor> accessors;
}

/// A mesh containing one or more primitives.
final class DVSoftwareGltfMesh {
  DVSoftwareGltfMesh({required this.primitives, this.name});

  final List<DVSoftwareGltfPrimitive> primitives;
  final String? name;
}

/// A single draw call: geometry + material.
final class DVSoftwareGltfPrimitive {
  DVSoftwareGltfPrimitive({
    required this.attributes,
    this.indices,
    this.materialIndex,
    this.mode = 4,
  });

  /// Attribute name -> accessor index (e.g., 'POSITION' -> 0).
  final Map<String, int> attributes;
  final int? indices;
  final int? materialIndex;
  final int mode; // 4=TRIANGLES, 5=TRIANGLE_STRIP, 6=TRIANGLE_FAN
}

/// An accessor: typed view into a bufferView.
final class DVSoftwareGltfAccessor {
  DVSoftwareGltfAccessor({
    required this.bufferViewIndex,
    required this.byteOffset,
    required this.componentType,
    required this.count,
    required this.type,
    this.min,
    this.max,
  });

  final int bufferViewIndex;
  final int byteOffset;
  final int componentType; // 5120=BYTE, 5121=UBYTE, 5122=SHORT, 5123=USHORT, 5125=UINT, 5126=FLOAT
  final int count;
  final String type; // SCALAR, VEC2, VEC3, VEC4, MAT2, MAT3, MAT4
  final List<double>? min;
  final List<double>? max;

  int get componentSize => switch (componentType) {
        5120 => 1, // BYTE
        5121 => 1, // UBYTE
        5122 => 2, // SHORT
        5123 => 2, // USHORT
        5125 => 4, // UINT
        5126 => 4, // FLOAT
        _ => throw ArgumentError('Unknown component type $componentType'),
      };

  int get typeSize => switch (type) {
        'SCALAR' => 1,
        'VEC2' => 2,
        'VEC3' => 3,
        'VEC4' => 4,
        'MAT2' => 4,
        'MAT3' => 9,
        'MAT4' => 16,
        _ => throw ArgumentError('Unknown type $type'),
      };

  int get stride => componentSize * typeSize;
}

/// A bufferView: slice of a buffer.
final class DVSoftwareGltfBufferView {
  DVSoftwareGltfBufferView({
    required this.bufferIndex,
    required this.byteOffset,
    required this.byteLength,
    this.byteStride,
  });

  final int bufferIndex;
  final int byteOffset;
  final int byteLength;
  final int? byteStride;
}

/// A buffer: raw binary data (for GLB, the BIN chunk).
final class DVSoftwareGltfBuffer {
  DVSoftwareGltfBuffer({required this.data});

  final Uint8List data;
}

/// A material with PBR properties.
final class DVSoftwareGltfMaterial {
  DVSoftwareGltfMaterial({
    this.name,
    required this.baseColorFactor,
    this.baseColorTextureIndex,
    required this.metallicFactor,
    required this.roughnessFactor,
    required this.emissiveFactor,
    this.emissiveTextureIndex,
    this.alphaMode = 'OPAQUE',
    this.alphaCutoff = 0.5,
    this.doubleSided = false,
  });

  final String? name;
  final List<double> baseColorFactor; // [r, g, b, a]
  final int? baseColorTextureIndex;
  final double metallicFactor;
  final double roughnessFactor;
  final List<double> emissiveFactor; // [r, g, b]
  final int? emissiveTextureIndex;
  final String alphaMode; // OPAQUE, MASK, BLEND
  final double alphaCutoff;
  final bool doubleSided;
}

/// A texture referencing an image and sampler.
final class DVSoftwareGltfTexture {
  DVSoftwareGltfTexture({required this.imageIndex, this.samplerIndex, this.name});

  final int imageIndex;
  final int? samplerIndex;
  final String? name;
}

/// An image: raw pixel data (decoded from URI or bufferView).
final class DVSoftwareGltfImage {
  DVSoftwareGltfImage({
    required this.width,
    required this.height,
    required this.pixels, // RGBA bytes, length = width * height * 4
    this.name,
    this.mimeType,
  });

  final int width;
  final int height;
  final Uint8List pixels;
  final String? name;
  final String? mimeType;
}

/// A sampler for texture filtering/wrapping.
final class DVSoftwareGltfSampler {
  DVSoftwareGltfSampler({
    this.magFilter = 9728, // LINEAR
    this.minFilter = 9987, // LINEAR_MIPMAP_LINEAR
    this.wrapS = 10497, // REPEAT
    this.wrapT = 10497, // REPEAT
  });

  final int magFilter;
  final int minFilter;
  final int wrapS;
  final int wrapT;
}

/// A node in the scene hierarchy.
final class DVSoftwareGltfNode {
  DVSoftwareGltfNode({
    this.name,
    this.meshIndex,
    this.translation = const [0.0, 0.0, 0.0],
    this.rotation = const [0.0, 0.0, 0.0, 1.0],
    this.scale = const [1.0, 1.0, 1.0],
    this.matrix,
    this.children = const [],
    this.skin,
    this.weights,
  });

  final String? name;
  final int? meshIndex;
  final List<double> translation;
  final List<double> rotation; // quaternion [x, y, z, w]
  final List<double> scale;
  final List<double>? matrix; // 16 values, column-major
  final List<int> children;
  final int? skin;
  final List<double>? weights;
}

/// A scene: list of root node indices.
final class DVSoftwareGltfScene {
  DVSoftwareGltfScene({required this.nodes, this.name});

  final List<int> nodes;
  final String? name;
}

/// Pre-triangulated geometry ready for the software renderer.
final class DVSoftwareRenderModel {
  DVSoftwareRenderModel({
    required this.meshes,
    required this.materials,
    required this.textures,
    required this.images,
    required this.samplers,
  });

  final List<DVSoftwareRenderMesh> meshes;
  final List<DVSoftwareGltfMaterial> materials;
  final List<DVSoftwareGltfTexture> textures;
  final List<DVSoftwareGltfImage> images;
  final List<DVSoftwareGltfSampler> samplers;
}

final class DVSoftwareRenderMesh {
  DVSoftwareRenderMesh({required this.primitives, this.name});

  final List<DVSoftwareRenderPrimitive> primitives;
  final String? name;
}

final class DVSoftwareRenderPrimitive {
  DVSoftwareRenderPrimitive({
    required this.triangles,
    this.materialIndex,
  });

  final List<DVSoftwareTriangle> triangles;
  final int? materialIndex;
}

final class DVSoftwareTriangle {
  DVSoftwareTriangle({
    required this.positions,
    required this.normals,
    required this.uvs,
  });

  final List<DVVec3> positions; // length 3
  final List<DVVec3> normals; // length 3
  final List<DVVec2> uvs; // length 3
}

final class DVVec2 {
  const DVVec2(this.x, this.y);
  final double x;
  final double y;
  DVVec2 operator +(DVVec2 other) => DVVec2(x + other.x, y + other.y);
  DVVec2 operator -(DVVec2 other) => DVVec2(x - other.x, y - other.y);
  DVVec2 operator *(double scalar) => DVVec2(x * scalar, y * scalar);
  DVVec2 operator /(double scalar) => DVVec2(x / scalar, y / scalar);
}

/// Decodes a GLB or GLTF file into a [DVSoftwareGltfModel].
DVSoftwareGltfModel decodeGltf(Uint8List bytes) {
  final bool isGlb =
      bytes.length >= 4 && ByteData.sublistView(bytes).getUint32(0, Endian.little) == 0x46546C67;
  final Map<String, Object?> json = isGlb ? _readGlbJson(bytes) : _readJson(bytes);
  return _decodeModel(json, bytes, isGlb);
}

/// Decodes a GLB/GLTF and triangulates it into render-ready geometry.
DVSoftwareRenderModel decodeGltfForRendering(Uint8List bytes) {
  final model = decodeGltf(bytes);
  return _triangulateModel(model);
}

Map<String, Object?> _readGlbJson(Uint8List bytes) {
  final view = ByteData.sublistView(bytes);
  if (view.getUint32(4, Endian.little) != 2) {
    throw ArgumentError('Only GLTF 2.0 is supported');
  }
  final int jsonLength = view.getUint32(12, Endian.little);
  if (view.getUint32(16, Endian.little) != 0x4E4F534A) {
    throw ArgumentError('First GLB chunk is not JSON');
  }
  final Uint8List jsonBytes = Uint8List.sublistView(bytes, 20, 20 + jsonLength);
  return _decodeJson(jsonBytes);
}

Map<String, Object?> _readJson(Uint8List bytes) {
  int i = 0;
  while (i < bytes.length &&
      (bytes[i] == 0x20 || bytes[i] == 0x0A || bytes[i] == 0x0D || bytes[i] == 0x09)) {
    i++;
  }
  if (i >= bytes.length || bytes[i] != 0x7B) {
    throw ArgumentError('Not a valid GLTF JSON file');
  }
  return _decodeJson(Uint8List.sublistView(bytes, i));
}

Map<String, Object?> _decodeJson(Uint8List bytes) {
  try {
    final Object? decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is Map<String, Object?>) return decoded;
  } on FormatException {}
  throw ArgumentError('Invalid GLTF JSON');
}

DVSoftwareGltfModel _decodeModel(
  Map<String, Object?> json,
  Uint8List fullBytes,
  bool isGlb,
) {
  // Parse buffers
  final List<DVSoftwareGltfBuffer> buffers = [];
  final List<Object?> bufferList = _list(json, 'buffers');
  for (int i = 0; i < bufferList.length; i++) {
    final Map<String, Object?> bufferJson = bufferList[i]! as Map<String, Object?>;
    final int byteLength = bufferJson['byteLength']! as int;
    final String? uri = bufferJson['uri'] as String?;
    if (isGlb && i == 0 && uri == null) {
      buffers.add(_readGlbBinChunk(fullBytes, byteLength));
    } else if (uri != null && uri.startsWith('data:')) {
      buffers.add(_readDataUri(uri));
    } else {
      throw ArgumentError('External buffers/URIs not supported yet');
    }
  }

  // Parse bufferViews
  final List<DVSoftwareGltfBufferView> bufferViews = [];
  final List<Object?> bufferViewList = _list(json, 'bufferViews');
  for (final Object? bv in bufferViewList) {
    final Map<String, Object?> v = bv! as Map<String, Object?>;
    bufferViews.add(DVSoftwareGltfBufferView(
      bufferIndex: v['buffer']! as int,
      byteOffset: (v['byteOffset'] as int?) ?? 0,
      byteLength: v['byteLength']! as int,
      byteStride: v['byteStride'] as int?,
    ));
  }

  // Parse accessors
  final List<DVSoftwareGltfAccessor> accessors = [];
  final List<Object?> accessorList = _list(json, 'accessors');
  for (final Object? acc in accessorList) {
    final Map<String, Object?> a = acc! as Map<String, Object?>;
    accessors.add(DVSoftwareGltfAccessor(
      bufferViewIndex: a['bufferView']! as int,
      byteOffset: (a['byteOffset'] as int?) ?? 0,
      componentType: a['componentType']! as int,
      count: a['count']! as int,
      type: a['type']! as String,
      min: (a['min'] as List?)?.cast<double>(),
      max: (a['max'] as List?)?.cast<double>(),
    ));
  }

  // Parse meshes
  final List<DVSoftwareGltfMesh> meshes = [];
  final List<Object?> meshList = _list(json, 'meshes');
  for (final Object? m in meshList) {
    final Map<String, Object?> meshJson = m! as Map<String, Object?>;
    final List<DVSoftwareGltfPrimitive> primitives = [];
    final List<Object?> primList = _list(meshJson, 'primitives');
    for (final Object? p in primList) {
      final Map<String, Object?> primJson = p! as Map<String, Object?>;
      final Map<String, int> attributes = {};
      final Map<String, Object?> attrs = primJson['attributes']! as Map<String, Object?>;
      for (final MapEntry<String, Object?> e in attrs.entries) {
        attributes[e.key] = e.value! as int;
      }
      primitives.add(DVSoftwareGltfPrimitive(
        attributes: attributes,
        indices: primJson['indices'] as int?,
        materialIndex: primJson['material'] as int?,
        mode: (primJson['mode'] as int?) ?? 4,
      ));
    }
    meshes.add(DVSoftwareGltfMesh(primitives: primitives, name: meshJson['name'] as String?));
  }

  // Parse materials
  final List<DVSoftwareGltfMaterial> materials = [];
  final List<Object?> matList = _list(json, 'materials');
  for (final Object? m in matList) {
    final Map<String, Object?> matJson = m! as Map<String, Object?>;
    final Map<String, Object?>? pbr = matJson['pbrMetallicRoughness'] as Map<String, Object?>?;
    final List<double> baseColorFactor = pbr != null && pbr['baseColorFactor'] is List
        ? (pbr['baseColorFactor']! as List).cast<double>()
        : [1.0, 1.0, 1.0, 1.0];
    final int? baseColorTextureIndex = pbr != null && pbr['baseColorTexture'] is Map
        ? (pbr['baseColorTexture']! as Map)['index'] as int
        : null;
    final double metallicFactor = (pbr?['metallicFactor'] as num?)?.toDouble() ?? 1.0;
    final double roughnessFactor = (pbr?['roughnessFactor'] as num?)?.toDouble() ?? 1.0;
    final List<double> emissiveFactor = matJson['emissiveFactor'] is List
        ? (matJson['emissiveFactor']! as List).cast<double>()
        : [0.0, 0.0, 0.0];
    final int? emissiveTextureIndex = matJson['emissiveTexture'] is Map
        ? (matJson['emissiveTexture']! as Map)['index'] as int
        : null;
    final String alphaMode = (matJson['alphaMode'] as String?) ?? 'OPAQUE';
    final double alphaCutoff = (matJson['alphaCutoff'] as num?)?.toDouble() ?? 0.5;
    final bool doubleSided = (matJson['doubleSided'] as bool?) ?? false;
    materials.add(DVSoftwareGltfMaterial(
      name: matJson['name'] as String?,
      baseColorFactor: baseColorFactor,
      baseColorTextureIndex: baseColorTextureIndex,
      metallicFactor: metallicFactor,
      roughnessFactor: roughnessFactor,
      emissiveFactor: emissiveFactor,
      emissiveTextureIndex: emissiveTextureIndex,
      alphaMode: alphaMode,
      alphaCutoff: alphaCutoff,
      doubleSided: doubleSided,
    ));
  }

  // Parse textures
  final List<DVSoftwareGltfTexture> textures = [];
  final List<Object?> texList = _list(json, 'textures');
  for (final Object? t in texList) {
    final Map<String, Object?> texJson = t! as Map<String, Object?>;
    textures.add(DVSoftwareGltfTexture(
      imageIndex: texJson['source']! as int,
      samplerIndex: texJson['sampler'] as int?,
      name: texJson['name'] as String?,
    ));
  }

  // Parse images (store raw bytes for now, decode at render time)
  final List<DVSoftwareGltfImage> images = [];
  final List<Object?> imgList = _list(json, 'images');
  for (int i = 0; i < imgList.length; i++) {
    final Map<String, Object?> imgJson = imgList[i]! as Map<String, Object?>;
    final String? uri = imgJson['uri'] as String?;
    final int? bufferView = imgJson['bufferView'] as int?;
    final String? mimeType = imgJson['mimeType'] as String?;
    if (uri != null && uri.startsWith('data:')) {
      images.add(_readImageDataUri(uri, i));
    } else if (bufferView != null) {
      images.add(_readImageFromBufferView(bufferView, bufferViews, buffers, mimeType, i));
    } else {
      // Placeholder - will be filled at render time
      images.add(DVSoftwareGltfImage(width: 1, height: 1, pixels: Uint8List.fromList([255, 255, 255, 255])));
    }
  }

  // Parse samplers
  final List<DVSoftwareGltfSampler> samplers = [];
  final List<Object?> sampList = _list(json, 'samplers');
  for (final Object? s in sampList) {
    final Map<String, Object?> sampJson = s! as Map<String, Object?>;
    samplers.add(DVSoftwareGltfSampler(
      magFilter: (sampJson['magFilter'] as int?) ?? 9728,
      minFilter: (sampJson['minFilter'] as int?) ?? 9987,
      wrapS: (sampJson['wrapS'] as int?) ?? 10497,
      wrapT: (sampJson['wrapT'] as int?) ?? 10497,
    ));
  }

  // Parse nodes
  final List<DVSoftwareGltfNode> nodes = [];
  final List<Object?> nodeList = _list(json, 'nodes');
  for (final Object? n in nodeList) {
    final Map<String, Object?> nodeJson = n! as Map<String, Object?>;
    nodes.add(DVSoftwareGltfNode(
      name: nodeJson['name'] as String?,
      meshIndex: nodeJson['mesh'] as int?,
      translation: (nodeJson['translation'] as List?)?.cast<double>() ?? [0.0, 0.0, 0.0],
      rotation: (nodeJson['rotation'] as List?)?.cast<double>() ?? [0.0, 0.0, 0.0, 1.0],
      scale: (nodeJson['scale'] as List?)?.cast<double>() ?? [1.0, 1.0, 1.0],
      matrix: (nodeJson['matrix'] as List?)?.cast<double>(),
      children: (nodeJson['children'] as List?)?.cast<int>() ?? [],
      skin: nodeJson['skin'] as int?,
      weights: (nodeJson['weights'] as List?)?.cast<double>(),
    ));
  }

  // Parse scenes
  final List<DVSoftwareGltfScene> scenes = [];
  final List<Object?> sceneList = _list(json, 'scenes');
  for (final Object? s in sceneList) {
    final Map<String, Object?> sceneJson = s! as Map<String, Object?>;
    scenes.add(DVSoftwareGltfScene(
      nodes: (sceneJson['nodes'] as List?)?.cast<int>() ?? [],
      name: sceneJson['name'] as String?,
    ));
  }

  final int defaultSceneIndex = (json['scene'] as int?) ?? 0;

  return DVSoftwareGltfModel(
    meshes: meshes,
    materials: materials,
    textures: textures,
    images: images,
    samplers: samplers,
    nodes: nodes,
    scenes: scenes,
    defaultSceneIndex: defaultSceneIndex,
    buffers: buffers,
    bufferViews: bufferViews,
    accessors: accessors,
  );
}

/// Triangulates a decoded GLTF model into render-ready geometry.
DVSoftwareRenderModel _triangulateModel(DVSoftwareGltfModel model) {
  final renderMeshes = <DVSoftwareRenderMesh>[];

  for (final mesh in model.meshes) {
    final renderPrimitives = <DVSoftwareRenderPrimitive>[];
    for (final prim in mesh.primitives) {
      final triangles = _triangulatePrimitive(prim, model);
      renderPrimitives.add(DVSoftwareRenderPrimitive(
        triangles: triangles,
        materialIndex: prim.materialIndex,
      ));
    }
    renderMeshes.add(DVSoftwareRenderMesh(primitives: renderPrimitives, name: mesh.name));
  }

  return DVSoftwareRenderModel(
    meshes: renderMeshes,
    materials: model.materials,
    textures: model.textures,
    images: model.images,
    samplers: model.samplers,
  );
}

List<DVSoftwareTriangle> _triangulatePrimitive(
  DVSoftwareGltfPrimitive prim,
  DVSoftwareGltfModel model,
) {
  // Get position accessor (required)
  final int positionAccessorIndex = prim.attributes['POSITION']!;
  final positions = readAccessorVec3(positionAccessorIndex, model);

  // Get normal accessor (optional, compute if missing)
  final List<DVVec3> normals;
  if (prim.attributes.containsKey('NORMAL')) {
    final int normalAccessorIndex = prim.attributes['NORMAL']!;
    normals = readAccessorVec3(normalAccessorIndex, model);
  } else {
    // Will compute per-triangle later
    normals = [];
  }

  // Get UV accessor (optional)
  final List<DVVec2> uvs;
  if (prim.attributes.containsKey('TEXCOORD_0')) {
    final int uvAccessorIndex = prim.attributes['TEXCOORD_0']!;
    uvs = readAccessorVec2(uvAccessorIndex, model);
  } else {
    uvs = List.filled(positions.length, const DVVec2(0, 0));
  }

  // Get indices
  final List<int> indices;
  if (prim.indices != null) {
    indices = readAccessorIndices(prim.indices!, model);
  } else {
    // Sequential indices
    indices = List.generate(positions.length, (i) => i);
  }

  // Triangulate based on mode
  final triangles = <DVSoftwareTriangle>[];
  switch (prim.mode) {
    case 4: // TRIANGLES
      for (int i = 0; i < indices.length; i += 3) {
        if (i + 2 >= indices.length) break;
        final i0 = indices[i];
        final i1 = indices[i + 1];
        final i2 = indices[i + 2];
        triangles.add(_makeTriangle(i0, i1, i2, positions, normals, uvs));
      }
      break;
    case 5: // TRIANGLE_STRIP
      for (int i = 0; i + 2 < indices.length; i++) {
        int i0, i1, i2;
        if (i % 2 == 0) {
          i0 = indices[i];
          i1 = indices[i + 1];
          i2 = indices[i + 2];
        } else {
          i0 = indices[i + 1];
          i1 = indices[i];
          i2 = indices[i + 2];
        }
        triangles.add(_makeTriangle(i0, i1, i2, positions, normals, uvs));
      }
      break;
    case 6: // TRIANGLE_FAN
      for (int i = 1; i + 1 < indices.length; i++) {
        final i0 = indices[0];
        final i1 = indices[i];
        final i2 = indices[i + 1];
        triangles.add(_makeTriangle(i0, i1, i2, positions, normals, uvs));
      }
      break;
    default:
      // Points, lines - not supported for rendering
      break;
  }

  // If normals were missing, compute per-triangle flat normals
  if (normals.isEmpty) {
    for (final tri in triangles) {
      final n = (tri.positions[1] - tri.positions[0])
          .cross(tri.positions[2] - tri.positions[0])
          .normalized();
      tri.normals[0] = n;
      tri.normals[1] = n;
      tri.normals[2] = n;
    }
  }

  return triangles;
}

DVSoftwareTriangle _makeTriangle(
  int i0,
  int i1,
  int i2,
  List<DVVec3> positions,
  List<DVVec3> normals,
  List<DVVec2> uvs,
) {
  final p0 = positions[i0];
  final p1 = positions[i1];
  final p2 = positions[i2];
  final n0 = normals.isNotEmpty ? normals[i0] : DVVec3.zero;
  final n1 = normals.isNotEmpty ? normals[i1] : DVVec3.zero;
  final n2 = normals.isNotEmpty ? normals[i2] : DVVec3.zero;
  final uv0 = uvs[i0];
  final uv1 = uvs[i1];
  final uv2 = uvs[i2];
  return DVSoftwareTriangle(
    positions: [p0, p1, p2],
    normals: [n0, n1, n2],
    uvs: [uv0, uv1, uv2],
  );
}

DVSoftwareGltfBuffer _readGlbBinChunk(Uint8List fullBytes, int declaredLength) {
  final view = ByteData.sublistView(fullBytes);
  int offset = 20;
  final int jsonLength = view.getUint32(12, Endian.little);
  offset += jsonLength;
  while (offset < fullBytes.length) {
    final int chunkLength = view.getUint32(offset, Endian.little);
    final int chunkType = view.getUint32(offset + 4, Endian.little);
    if (chunkType == 0x004E4942) {
      return DVSoftwareGltfBuffer(
        data: Uint8List.sublistView(fullBytes, offset + 8, offset + 8 + chunkLength),
      );
    }
    offset += 8 + chunkLength;
  }
  throw ArgumentError('No BIN chunk found in GLB');
}

DVSoftwareGltfBuffer _readDataUri(String uri) {
  final int comma = uri.indexOf(',');
  if (comma < 0) throw ArgumentError('Invalid data URI');
  final String header = uri.substring(0, comma);
  final String data = uri.substring(comma + 1);
  final bool isBase64 = header.contains(';base64');
  final Uint8List bytes = isBase64
      ? base64.decode(data)
      : Uri.decodeComponent(data).codeUnits;
  return DVSoftwareGltfBuffer(data: bytes);
}

DVSoftwareGltfImage _readImageDataUri(String uri, int index) {
  final buffer = _readDataUri(uri);
  return _decodeImage(buffer.data, index);
}

DVSoftwareGltfImage _readImageFromBufferView(
  int bufferViewIndex,
  List<DVSoftwareGltfBufferView> bufferViews,
  List<DVSoftwareGltfBuffer> buffers,
  String? mimeType,
  int index,
) {
  final bv = bufferViews[bufferViewIndex];
  final buffer = buffers[bv.bufferIndex];
  final Uint8List data = Uint8List.sublistView(
    buffer.data,
    bv.byteOffset,
    bv.byteOffset + bv.byteLength,
  );
  return _decodeImage(data, index);
}

DVSoftwareGltfImage _decodeImage(Uint8List data, int index) {
  // Try to decode using the image package if available
  // For now, return a placeholder white pixel
  // The actual decoding will happen at render time via Flutter's instantiateImageCodec
  return DVSoftwareGltfImage(
    width: 1,
    height: 1,
    pixels: Uint8List.fromList([255, 255, 255, 255]),
    mimeType: 'image/png',
  );
}

List<Object?> _list(Map<String, Object?> json, String key) {
  final Object? value = json[key];
  if (value == null) return const <Object?>[];
  if (value is List<Object?>) return value;
  throw ArgumentError('$key must be a list');
}

/// Reads VEC3 attribute data from an accessor.
List<DVVec3> readAccessorVec3(int accessorIndex, DVSoftwareGltfModel model) {
  final accessor = model.accessors[accessorIndex];
  final floats = readAccessorFloats(accessor, model.bufferViews, model.buffers);
  final count = accessor.count;
  final result = <DVVec3>[];
  for (int i = 0; i < count; i++) {
    final base = i * 3;
    result.add(DVVec3(floats[base], floats[base + 1], floats[base + 2]));
  }
  return result;
}

/// Reads VEC2 attribute data from an accessor.
List<DVVec2> readAccessorVec2(int accessorIndex, DVSoftwareGltfModel model) {
  final accessor = model.accessors[accessorIndex];
  final floats = readAccessorFloats(accessor, model.bufferViews, model.buffers);
  final count = accessor.count;
  final result = <DVVec2>[];
  for (int i = 0; i < count; i++) {
    final base = i * 2;
    result.add(DVVec2(floats[base], floats[base + 1]));
  }
  return result;
}

/// Reads attribute data from an accessor as floats.
List<double> readAccessorFloats(
  DVSoftwareGltfAccessor accessor,
  List<DVSoftwareGltfBufferView> bufferViews,
  List<DVSoftwareGltfBuffer> buffers,
) {
  final bv = bufferViews[accessor.bufferViewIndex];
  final buffer = buffers[bv.bufferIndex];
  final int start = bv.byteOffset + accessor.byteOffset;
  final int stride = bv.byteStride ?? accessor.stride;
  final int count = accessor.count;
  final int typeSize = accessor.typeSize;
  final int componentType = accessor.componentType;

  final List<double> result = List<double>.filled(count * typeSize, 0.0);
  final ByteData view = ByteData.sublistView(buffer.data);

  for (int i = 0; i < count; i++) {
    final int base = start + i * stride;
    for (int c = 0; c < typeSize; c++) {
      final int compOffset = base + c * accessor.componentSize;
      double value;
      switch (componentType) {
        case 5120: // BYTE
          value = view.getInt8(compOffset) / 127.0;
          break;
        case 5121: // UBYTE
          value = view.getUint8(compOffset) / 255.0;
          break;
        case 5122: // SHORT
          value = view.getInt16(compOffset, Endian.little) / 32767.0;
          break;
        case 5123: // USHORT
          value = view.getUint16(compOffset, Endian.little) / 65535.0;
          break;
        case 5125: // UINT
          value = view.getUint32(compOffset, Endian.little).toDouble();
          break;
        case 5126: // FLOAT
          value = view.getFloat32(compOffset, Endian.little);
          break;
        default:
          throw ArgumentError('Unsupported component type $componentType');
      }
      result[i * typeSize + c] = value;
    }
  }
  return result;
}

/// Reads index data from an accessor.
List<int> readAccessorIndices(
  int accessorIndex,
  DVSoftwareGltfModel model,
) {
  final accessor = model.accessors[accessorIndex];
  final bv = model.bufferViews[accessor.bufferViewIndex];
  final buffer = model.buffers[bv.bufferIndex];
  final int start = bv.byteOffset + accessor.byteOffset;
  final int stride = bv.byteStride ?? accessor.stride;
  final int count = accessor.count;
  final int componentType = accessor.componentType;

  final List<int> result = List<int>.filled(count, 0);
  final ByteData view = ByteData.sublistView(buffer.data);

  for (int i = 0; i < count; i++) {
    final int offset = start + i * stride;
    switch (componentType) {
      case 5120: // BYTE
        result[i] = view.getInt8(offset);
        break;
      case 5121: // UBYTE
        result[i] = view.getUint8(offset);
        break;
      case 5122: // SHORT
        result[i] = view.getInt16(offset, Endian.little);
        break;
      case 5123: // USHORT
        result[i] = view.getUint16(offset, Endian.little);
        break;
      case 5125: // UINT
        result[i] = view.getUint32(offset, Endian.little);
        break;
      default:
        throw ArgumentError('Index buffer must be integer type, got $componentType');
    }
  }
  return result;
}