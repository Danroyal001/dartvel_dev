/// One icon config for every platform: `dartvel.icon`.
///
/// ```yaml
/// dartvel:
///   icon:
///     image: assets/icon.png        # the app icon (dartvel.pwa.icon still works)
///     background: "#0b7a75"         # a colour, or an image drawn full bleed
///     foreground: assets/icon_fg.png  # a 108dp-style layer: art inside the middle 66/108
///     monochrome: assets/icon_mono.png # themed icons (Android 13)
///     svg: assets/icon.svg          # Linux's scalable icon
///   android:
///     icon:                         # any key here overrides dartvel.icon on Android
///       background: "#000000"
/// ```
///
/// Each platform reads `dartvel.icon` with its own `dartvel.<platform>.icon`
/// laid over it key by key, and draws what it expects from that: Android an
/// adaptive icon, iOS an opaque full-bleed icon, macOS Apple's rounded square
/// with its margin and shadow, the web maskable icons inside their 80% safe
/// zone, Linux hicolor PNGs and the SVG.
library dartvel_cli.build.app_icon;

import 'dart:io';
import 'dart:math' as math;

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'android_adaptive_icon.dart';
import 'pwa_icons.dart';

Map<Object?, Object?> _dartvel(String root) {
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return const <Object?, Object?>{};
  try {
    final Object? document = loadYaml(pubspec.readAsStringSync());
    final Object? dartvel = document is Map ? document['dartvel'] : null;
    return dartvel is Map ? dartvel : const <Object?, Object?>{};
  } on Object {
    // An unparseable pubspec is the build's own failure to report.
    return const <Object?, Object?>{};
  }
}

/// `dartvel.icon` with `dartvel.<platform>.icon` laid over it, key by key.
Map<Object?, Object?> dvIconSettings(String root, String platform) {
  final Map<Object?, Object?> dartvel = _dartvel(root);
  final Object? shared = dartvel['icon'];
  final Object? section = dartvel[platform == 'fireos' ? 'android' : platform];
  final Object? own = section is Map ? section['icon'] : null;
  return <Object?, Object?>{
    if (shared is Map) ...shared,
    if (own is Map) ...own,
  };
}

/// The layers [platform] draws from when the project names a foreground or a
/// background for it; null otherwise, so a project that says nothing keeps
/// the icon it had.
DVAdaptiveIconLayers? dvIconLayers(String root, String platform) {
  final Map<Object?, Object?> settings = dvIconSettings(root, platform);
  if (settings['foreground'] == null && settings['background'] == null) return null;
  final Object? pwa = _dartvel(root)['pwa'];
  final Map<Object?, Object?> pwaSettings = pwa is Map ? pwa : const <Object?, Object?>{};
  return dvAdaptiveIconLayers(
    root: root,
    pwa: pwaSettings,
    androidIcon: settings,
    pwaIcon: dvPwaIconSource(root, pwaSettings),
  );
}

/// The share of a 108dp layer a web maskable icon shows: its 80% safe circle
/// (radius 40%) then holds exactly the layer's 66dp safe circle.
const double dvMaskableLayerShare = (33 / 0.4) / 108;

// ---------------------------------------------------------------------------
// macOS: Apple's icon grid.

/// The rounded square every macOS 11+ app icon is drawn in: 824 of 1024, with
/// a corner radius of about 22.5% of its edge, centred.
const int dvMacIconCanvas = 1024;
const int dvMacIconShape = 824;
const double dvMacIconCornerRadius = 185.4;

/// Whether [art]'s four corners are opaque: a full-bleed square that a macOS
/// icon has to be cut to shape, rather than one drawn with its own shape.
bool dvIsFullBleed(DVRgbaImage art) =>
    art.get(0, 0)[3] == 255 &&
    art.get(art.width - 1, 0)[3] == 255 &&
    art.get(0, art.height - 1)[3] == 255 &&
    art.get(art.width - 1, art.height - 1)[3] == 255;

/// Signed distance from (x, y) to a rounded square centred at (c, c).
double _roundedSquareDistance(double x, double y, double centre, double half, double radius) {
  final double qx = (x - centre).abs() - (half - radius);
  final double qy = (y - centre).abs() - (half - radius);
  final double outside = math.sqrt(math.max(qx, 0) * math.max(qx, 0) + math.max(qy, 0) * math.max(qy, 0));
  return outside + math.min(math.max(qx, qy), 0) - radius;
}

/// [art] cut to Apple's rounded square on a transparent 1024 canvas, with the
/// soft shadow under it that Apple's template draws.
DVRgbaImage dvMacShapedIcon(DVRgbaImage art) {
  const int size = dvMacIconCanvas;
  const double centre = size / 2;
  const double half = dvMacIconShape / 2;
  const int offset = (size - dvMacIconShape) ~/ 2;
  final DVRgbaImage scaled = dvResizeRgba(art, dvMacIconShape, dvMacIconShape);
  final DVRgbaImage out = DVRgbaImage(size, size);
  const double shadowDrop = 10, shadowSpread = 24, shadowAlpha = 0.3;
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final double px = x + 0.5, py = y + 0.5;
      // The shadow, below the shape and fading out over shadowSpread.
      final double shadowDistance =
          _roundedSquareDistance(px, py - shadowDrop, centre, half, dvMacIconCornerRadius);
      final double shadow = shadowDistance <= 0
          ? shadowAlpha
          : shadowAlpha * math.max(0, 1 - shadowDistance / shadowSpread);
      final double coverage =
          (0.5 - _roundedSquareDistance(px, py, centre, half, dvMacIconCornerRadius)).clamp(0, 1).toDouble();
      final bool inArt = x >= offset && y >= offset && x < offset + dvMacIconShape && y < offset + dvMacIconShape;
      final List<int> a = inArt ? scaled.get(x - offset, y - offset) : const <int>[0, 0, 0, 0];
      final double artAlpha = a[3] / 255 * coverage;
      // Art over the black shadow.
      final double alpha = artAlpha + shadow * (1 - artAlpha);
      if (alpha <= 0) continue;
      out.set(x, y,
          r: (a[0] * artAlpha / alpha).round(),
          g: (a[1] * artAlpha / alpha).round(),
          b: (a[2] * artAlpha / alpha).round(),
          a: (alpha * 255).round());
    }
  }
  return out;
}

/// The 1024 master a macOS icon set is resized from: the layers flattened,
/// or a full-bleed icon, cut to shape; an icon drawn with its own shape as is.
DVRgbaImage dvMacIconMaster(DVRgbaImage art, DVAdaptiveIconLayers? layers) {
  if (layers != null) return dvMacShapedIcon(dvAdaptiveComposite(layers, dvMacIconShape));
  if (dvIsFullBleed(art)) return dvMacShapedIcon(art);
  return dvResizeRgba(art, dvMacIconCanvas, dvMacIconCanvas);
}

// ---------------------------------------------------------------------------
// Linux

/// The hicolor sizes a desktop installs an app icon at.
const List<int> dvLinuxIconSizes = <int>[16, 24, 32, 48, 64, 128, 256, 512];

/// The SVG `dartvel.icon.svg` (or `dartvel.linux.icon.svg`) names, or null.
/// One that does not exist is an error, not a quiet fallback.
File? dvLinuxIconSvg(String root) {
  final Object? svg = dvIconSettings(root, 'linux')['svg'];
  if (svg is! String || svg.trim().isEmpty) return null;
  final File file = File(p.join(root, svg.trim()));
  if (!file.existsSync()) {
    throw DVPngError('dartvel.icon.svg names ${svg.trim()}, which does not exist.');
  }
  return file;
}

// ---------------------------------------------------------------------------
// Android TV

/// Draws the 320x180 banner Android TV lists an app by (`drawable-xhdpi`):
/// the background across the whole banner, the icon in the middle, and
/// returns the resource to name in the manifest. Null when the project has no
/// icon, or no Android folder, so the launcher icon stays the banner.
String? dvWriteAndroidTvBanner(String root) {
  final Directory res = Directory(p.join(root, 'android', 'app', 'src', 'main', 'res'));
  if (!res.parent.existsSync()) return null;
  final Object? pwaSection = _dartvel(root)['pwa'];
  final Map<Object?, Object?> pwa = pwaSection is Map ? pwaSection : const <Object?, Object?>{};
  final File? source = dvPwaIconSource(root, pwa);
  final DVAdaptiveIconLayers? layers = dvIconLayers(root, 'android');
  if (source == null && layers == null) return null;

  const int width = 320, height = 180, iconSize = 140;
  final DVRgbaImage banner;
  if (layers?.backgroundImage != null) {
    banner = dvResizeRgba(layers!.backgroundImage!, width, height);
  } else {
    final Object? colour = pwa['backgroundColor'] ?? pwa['themeColor'];
    final int argb = layers?.backgroundColour ?? (colour is String ? dvHexToArgb(colour) : 0xFFFFFFFF);
    banner = DVRgbaImage(width, height);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        banner.set(x, y, r: (argb >> 16) & 0xFF, g: (argb >> 8) & 0xFF, b: argb & 0xFF);
      }
    }
  }
  final DVRgbaImage icon = layers != null
      ? dvAdaptiveComposite(layers, iconSize)
      : dvResizeRgba(dvPngDecode(source!.readAsBytesSync()), iconSize, iconSize);
  const int left = (width - iconSize) ~/ 2, top = (height - iconSize) ~/ 2;
  for (var y = 0; y < iconSize; y++) {
    for (var x = 0; x < iconSize; x++) {
      final List<int> front = icon.get(x, y);
      final List<int> back = banner.get(x + left, y + top);
      final double alpha = front[3] / 255;
      banner.set(x + left, y + top,
          r: (front[0] * alpha + back[0] * (1 - alpha)).round(),
          g: (front[1] * alpha + back[1] * (1 - alpha)).round(),
          b: (front[2] * alpha + back[2] * (1 - alpha)).round());
    }
  }
  final File file = File(p.join(res.path, 'drawable-xhdpi', 'dv_tv_banner.png'));
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(dvPngEncode(banner));
  return '@drawable/dv_tv_banner';
}
