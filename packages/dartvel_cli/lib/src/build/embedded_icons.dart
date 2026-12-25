/// App icons for the targets built through a vendor embedder: tvOS, webOS and
/// Tizen.
///
/// Each embedder scaffolds its platform folder with its own placeholder: the
/// tvOS brand assets name images that are not there, webOS ships Flutter's
/// logo at 96x96 for both of its icons, and Tizen Flutter's logo at 192. The
/// app's icon (`dartvel.icon`, with `dartvel.<platform>.icon` over it) now
/// goes where each one reads it, after the scaffold exists and before the
/// embedder packages it:
///
/// - **tvOS**: every image the `AppIcon.brandassets` set names. The layered
///   app icons (small 400x240 and large 1280x768, at each scale) get an
///   opaque back layer (the background), an empty middle and the icon on a
///   transparent front, so the focus parallax lifts the icon off its plate;
///   the top shelf images (1920x720 and 2320x720) are the background with the
///   icon in the middle.
/// - **webOS**: `webos/meta/icon.png` (80x80) and `largeIcon.png` (130x130),
///   named in `appinfo.json` with the app's name as its title and the
///   background as its `iconColor`.
/// - **Tizen**: the icon `tizen-manifest.xml` names, in `tizen/shared/res`:
///   512x512, or the 512x423 a Samsung TV asks for with `--device-profile tv`.
///
/// A project with no icon keeps what the embedder wrote.
library dartvel_cli.build.embedded_icons;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'app_icon.dart';
import 'launcher_identity.dart' show dvLauncherLabel;
import 'pwa_icons.dart';

/// Writes [platform]'s icons into its scaffold, returning the files written
/// relative to [root].
List<String> dvWriteEmbeddedIcons(String root, String platform, {String? deviceProfile}) {
  final DVIconSource? source = dvIconSource(root, platform);
  if (source == null) return const <String>[];
  return switch (platform) {
    'tvos' => _tvos(root, source),
    'webos' => _webos(root, source),
    'tizen' => _tizen(root, source, deviceProfile: deviceProfile),
    _ => const <String>[],
  };
}

Map<String, Object?> _json(File file) {
  try {
    final Object? decoded = jsonDecode(file.readAsStringSync());
    return decoded is Map ? decoded.cast<String, Object?>() : const <String, Object?>{};
  } on Object {
    return const <String, Object?>{};
  }
}

/// Each image an `.imageset`'s Contents.json names, with its scale.
Iterable<(String, int)> _images(Directory imageset) sync* {
  final Object? images = _json(File(p.join(imageset.path, 'Contents.json')))['images'];
  for (final Object? image in images is List ? images : const <Object?>[]) {
    if (image is! Map) continue;
    final Object? name = image['filename'];
    if (name is! String) continue;
    yield (name, int.tryParse('${image['scale'] ?? '1x'}'.replaceAll('x', '')) ?? 1);
  }
}

List<String> _tvos(String root, DVIconSource source) {
  final Directory brand = Directory(p.join(root, 'tvos', 'Runner', 'Assets.xcassets', 'AppIcon.brandassets'));
  if (!brand.existsSync()) return const <String>[];
  final List<String> written = <String>[];
  void write(Directory dir, String name, DVRgbaImage picture) {
    final File file = File(p.join(dir.path, name));
    file.writeAsBytesSync(dvPngEncode(picture));
    written.add(p.relative(file.path, from: root));
  }

  final Object? assets = _json(File(p.join(brand.path, 'Contents.json')))['assets'];
  for (final Object? asset in assets is List ? assets : const <Object?>[]) {
    if (asset is! Map) continue;
    final Object? name = asset['filename'];
    final List<int> size = '${asset['size']}'.split('x').map((String n) => int.tryParse(n) ?? 0).toList();
    if (name is! String || size.length != 2 || size.contains(0)) continue;
    final Directory dir = Directory(p.join(brand.path, name));
    if (name.endsWith('.imagestack')) {
      final Object? layers = _json(File(p.join(dir.path, 'Contents.json')))['layers'];
      for (final Object? layer in layers is List ? layers : const <Object?>[]) {
        final Object? layerName = layer is Map ? layer['filename'] : null;
        if (layerName is! String) continue;
        final Directory imageset = Directory(p.join(dir.path, layerName, 'Content.imageset'));
        final bool back = layerName.startsWith('Back');
        final bool front = layerName.startsWith('Front');
        for (final (String file, int scale) in _images(imageset)) {
          write(imageset, file,
              dvIconPicture(source, size[0] * scale, size[1] * scale, opaque: back, icon: front));
        }
      }
    } else {
      for (final (String file, int scale) in _images(dir)) {
        write(dir, file, dvIconPicture(source, size[0] * scale, size[1] * scale, iconShare: 0.6));
      }
    }
  }
  return written;
}

/// The icon as one square image: the icon itself, or a foreground layer drawn
/// over its background (a white mark alone would vanish on a light launcher).
DVRgbaImage _square(DVIconSource source, int size) => source.layered
    ? dvIconPicture(source, size, size, iconShare: 1)
    : dvResizeRgba(source.front, size, size);

String _hex(int argb) => '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

List<String> _webos(String root, DVIconSource source) {
  final File appinfo = File(p.join(root, 'webos', 'meta', 'appinfo.json'));
  if (!appinfo.existsSync()) return const <String>[];
  final List<String> written = <String>[];
  for (final (String name, int size) in <(String, int)>[('icon.png', 80), ('largeIcon.png', 130)]) {
    final File file = File(p.join(appinfo.parent.path, name));
    file.writeAsBytesSync(dvPngEncode(_square(source, size)));
    written.add(p.relative(file.path, from: root));
  }
  final Map<String, Object?> info = Map<String, Object?>.of(_json(appinfo));
  info['icon'] = 'icon.png';
  info['largeIcon'] = 'largeIcon.png';
  info['iconColor'] = _hex(source.backgroundColour);
  final String? label = dvLauncherLabel(root);
  if (label != null) info['title'] = label;
  appinfo.writeAsStringSync('${const JsonEncoder.withIndent('    ').convert(info)}\n');
  written.add(p.relative(appinfo.path, from: root));
  return written;
}

List<String> _tizen(String root, DVIconSource source, {String? deviceProfile}) {
  final File manifest = File(p.join(root, 'tizen', 'tizen-manifest.xml'));
  if (!manifest.existsSync()) return const <String>[];
  final List<String> written = <String>[];
  String text = manifest.readAsStringSync();
  final RegExpMatch? named = RegExp(r'<icon>([^<]+)</icon>').firstMatch(text);
  final String icon = named?.group(1)?.trim() ?? 'ic_launcher.png';
  if (named == null) {
    final RegExpMatch? label = RegExp(r'([ \t]*)<label>[^<]*</label>\n?').firstMatch(text);
    final RegExpMatch? app = RegExp(r'<ui-application\b[^>]*>\n?').firstMatch(text);
    if (label != null) {
      text = text.replaceRange(label.end, label.end, '${label.group(1)}<icon>$icon</icon>\n');
    } else if (app != null) {
      text = text.replaceRange(app.end, app.end, '        <icon>$icon</icon>\n');
    }
    manifest.writeAsStringSync(text);
    written.add(p.relative(manifest.path, from: root));
  }
  final DVRgbaImage picture = deviceProfile == 'tv'
      ? dvIconPicture(source, 512, 423, iconShare: 0.8)
      : _square(source, 512);
  final File file = File(p.join(root, 'tizen', 'shared', 'res', icon));
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(dvPngEncode(picture));
  written.add(p.relative(file.path, from: root));
  return written;
}
