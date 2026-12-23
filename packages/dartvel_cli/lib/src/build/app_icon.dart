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
// Icons that are not square: TV banners, top shelves, tvOS layers.

/// What a platform draws a picture that is not a square icon from: the icon
/// (transparent where it draws nothing) and what goes behind it.
class DVIconSource {
  const DVIconSource({required this.front, required this.backgroundColour, this.backgroundImage});

  /// The icon as a square: the foreground layer as a launcher shows it, or
  /// the app icon itself.
  final DVRgbaImage front;

  /// Opaque ARGB, used when there is no [backgroundImage].
  final int backgroundColour;
  final DVRgbaImage? backgroundImage;
}

/// The icon and background [platform] draws from, or null when the project
/// has no icon.
DVIconSource? dvIconSource(String root, String platform) {
  final Object? pwaSection = _dartvel(root)['pwa'];
  final Map<Object?, Object?> pwa = pwaSection is Map ? pwaSection : const <Object?, Object?>{};
  final File? source = dvPwaIconSource(root, pwa);
  final DVAdaptiveIconLayers? layers = dvIconLayers(root, platform);
  if (source == null && layers == null) return null;
  final Object? colour = pwa['backgroundColor'] ?? pwa['themeColor'];
  final DVRgbaImage front;
  if (layers != null) {
    // The foreground as a launcher shows it: the middle 72dp of the layer.
    final DVRgbaImage layer = dvAdaptiveForeground(layers, 432);
    final int visible = (432 * dvAndroidAdaptiveVisible).round();
    front = _crop(layer, (432 - visible) ~/ 2, visible);
  } else {
    front = dvPngDecode(source!.readAsBytesSync());
  }
  return DVIconSource(
    front: front,
    backgroundColour: layers?.backgroundColour ?? (colour is String ? dvHexToArgb(colour) : 0xFFFFFFFF),
    backgroundImage: layers?.backgroundImage,
  );
}

DVRgbaImage _crop(DVRgbaImage image, int offset, int edge) {
  final DVRgbaImage out = DVRgbaImage(edge, edge);
  for (var y = 0; y < edge; y++) {
    out.pixels.setRange(y * edge * 4, (y + 1) * edge * 4, image.pixels, ((y + offset) * image.width + offset) * 4);
  }
  return out;
}

/// The background at [width] x [height]: the image covering it (scaled to
/// fill, the overflow cut off evenly), or the colour.
DVRgbaImage _background(DVIconSource source, int width, int height) {
  final DVRgbaImage? image = source.backgroundImage;
  if (image != null) {
    final double scale = math.max(width / image.width, height / image.height);
    final int w = (image.width * scale).ceil(), h = (image.height * scale).ceil();
    final DVRgbaImage scaled = dvResizeRgba(image, w, h);
    final DVRgbaImage out = DVRgbaImage(width, height);
    final int left = (w - width) ~/ 2, top = (h - height) ~/ 2;
    for (var y = 0; y < height; y++) {
      out.pixels.setRange(y * width * 4, (y + 1) * width * 4, scaled.pixels, ((y + top) * w + left) * 4);
    }
    return out;
  }
  final int c = source.backgroundColour;
  final DVRgbaImage out = DVRgbaImage(width, height);
  for (var i = 0; i < out.pixels.length; i += 4) {
    out.pixels[i] = (c >> 16) & 0xFF;
    out.pixels[i + 1] = (c >> 8) & 0xFF;
    out.pixels[i + 2] = c & 0xFF;
    out.pixels[i + 3] = 255;
  }
  return out;
}

/// A [width] x [height] picture with the icon in the middle, [iconShare] of
/// the shorter side tall: over the background when [opaque], otherwise on
/// transparent (a tvOS front layer).
DVRgbaImage dvIconPicture(DVIconSource source, int width, int height,
    {double iconShare = 0.75, bool opaque = true, bool icon = true}) {
  final DVRgbaImage out = opaque ? _background(source, width, height) : DVRgbaImage(width, height);
  if (!icon) return out;
  final int side = (math.min(width, height) * iconShare).round();
  final DVRgbaImage front = dvResizeRgba(source.front, side, side);
  final int left = (width - side) ~/ 2, top = (height - side) ~/ 2;
  for (var y = 0; y < side; y++) {
    for (var x = 0; x < side; x++) {
      final int f = (y * side + x) * 4;
      final int b = ((y + top) * width + x + left) * 4;
      final double fa = front.pixels[f + 3] / 255, ba = out.pixels[b + 3] / 255;
      final double alpha = fa + ba * (1 - fa);
      if (alpha <= 0) continue;
      for (var c = 0; c < 3; c++) {
        out.pixels[b + c] = ((front.pixels[f + c] * fa + out.pixels[b + c] * ba * (1 - fa)) / alpha).round();
      }
      out.pixels[b + 3] = (alpha * 255).round();
    }
  }
  return out;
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
  final DVIconSource? source = dvIconSource(root, 'android');
  if (source == null) return null;
  final File file = File(p.join(res.path, 'drawable-xhdpi', 'dv_tv_banner.png'));
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(dvPngEncode(dvIconPicture(source, 320, 180, iconShare: 140 / 180)));
  return '@drawable/dv_tv_banner';
}
