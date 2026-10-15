/// App artwork replaces Flutter's stock web icons, identified by their bytes.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import 'pwa_icons.dart' show dvHexToArgb;

/// Flutter template PNG SHA-256 values (including flutter_template_images' maskables).
const dvFlutterIconHashes = <String>{
  '7ab2525f4b86b65d3e4c70358a17e5a1aaf6f437f99cbcc046dad73d59bb9015',
  '3dce99077602f70421c1c6b2a240bc9b83d64d86681d45f2154143310c980be3',
  'baccb205ae45f0b421be1657259b4943ac40c95094ab877f3bcbe12cd544dcbe',
  'd2c842e22a9f4ec9d996b23373a905c88d9a203b220c5c151885ad621f974b5c',
  '6aee06cdcab6b2aef74b1734c4778f4421d2da100b0ff9e52b21b55240202929',
};

/// Require a source even with PWA disabled: the favicon still represents the app.
/// Custom artwork in web/ is preserved; missing and stock files are generated.
img.Image dvAppArtwork(String root, Map<Object?, Object?> dartvel) {
  final pwa = dartvel['pwa'];
  final configured = dartvel['icon'] ?? (pwa is Map ? pwa['icon'] : null);
  final fallback = File(p.join(root, 'assets/icon.png')).existsSync()
      ? 'assets/icon.png'
      : 'web/icon.png';
  final source = File(
    p.join(root, configured is String ? configured : fallback),
  );
  if (!source.existsSync()) {
    throw StateError(
      'DV-ICON-001: No app icon. Set dartvel.icon to an image file '
      'or add assets/icon.png (${source.path}).',
    );
  }
  final bytes = source.readAsBytesSync();
  final image = img.decodeImage(bytes);
  if (image == null ||
      dvFlutterIconHashes.contains(sha256.convert(bytes).toString())) {
    throw StateError(
      'DV-ICON-002: App icon ${source.path} must be decodable app artwork, not Flutter’s template.',
    );
  }
  return image;
}

void dvWriteAppIcons(String root, Map<Object?, Object?> dartvel) {
  final image = dvAppArtwork(root, dartvel);
  final pwa = dartvel['pwa'];
  final background = dvHexToArgb(
    pwa is Map ? '${pwa['backgroundColor'] ?? '#FFFFFF'}' : '#FFFFFF',
  );
  final web = Directory(p.join(root, 'build/web'))..createSync(recursive: true);
  void write(String path, int width, int height, {bool maskable = false}) {
    if (width < 1 ||
        height < 1 ||
        width > 4096 ||
        height > 4096 ||
        p.isAbsolute(path) ||
        p.split(path).contains('..') ||
        path.contains('://')) {
      throw StateError(
        'DV-ICON-003: Invalid manifest icon $path ($width x $height).',
      );
    }
    final dest = File(p.join(web.path, path));
    if (dest.existsSync() &&
        !dvFlutterIconHashes.contains(
          sha256.convert(dest.readAsBytesSync()).toString(),
        ))
      return;
    dest.parent.createSync(recursive: true);
    final img.Image output;
    if (maskable) {
      output = img.fill(
        img.Image(width: width, height: height),
        color: img.ColorRgba8(
          (background >> 16) & 255,
          (background >> 8) & 255,
          background & 255,
          255,
        ),
      );
      final inner = img.copyResize(
        image,
        width: (width * .8).round(),
        height: (height * .8).round(),
        interpolation: .average,
      );
      img.compositeImage(
        output,
        inner,
        dstX: (width - inner.width) ~/ 2,
        dstY: (height - inner.height) ~/ 2,
      );
    } else {
      output = img.copyResize(
        image,
        width: width,
        height: height,
        interpolation: .average,
      );
    }
    dest.writeAsBytesSync(img.encodePng(output));
  }

  write('favicon.png', 32, 32);
  final manifest = File(p.join(web.path, 'manifest.json'));
  if (manifest.existsSync()) {
    final data = jsonDecode(manifest.readAsStringSync()) as Map;
    for (final icon in (data['icons'] as List? ?? const [])) {
      final match = RegExp(r'^(\d+)x(\d+)$').firstMatch('${icon['sizes']}');
      if (match == null)
        throw StateError(
          'DV-ICON-003: Manifest icon ${icon['src']} needs a pixel size.',
        );
      write(
        '${icon['src']}',
        int.parse(match[1]!),
        int.parse(match[2]!),
        maskable: '${icon['purpose'] ?? ''}'.split(' ').contains('maskable'),
      );
    }
  }
  // Flutter's template contains these even when a custom manifest omits them.
  final icons = Directory(p.join(web.path, 'icons'));
  if (icons.existsSync()) {
    for (final file in icons.listSync().whereType<File>()) {
      if (!dvFlutterIconHashes.contains(
        sha256.convert(file.readAsBytesSync()).toString(),
      ))
        continue;
      final old = img.decodeImage(file.readAsBytesSync())!;
      write(
        p.relative(file.path, from: web.path),
        old.width,
        old.height,
        maskable: file.path.contains('maskable'),
      );
    }
  }
}
