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

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'android_adaptive_icon.dart';
import 'default_app_icon.dart';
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
    // No icon art of its own: the Dartvel logo's layers, under anything the
    // project did set (a background colour, a monochrome layer).
    if (!dvHasOwnIconArt(root)) ...dvDefaultIconSettings(root),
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
  const DVIconSource(
      {required this.front, required this.backgroundColour, this.backgroundImage, this.layered = false});

  /// The icon as a square: the foreground layer as a launcher shows it, or
  /// the app icon itself.
  final DVRgbaImage front;

  /// Opaque ARGB, used when there is no [backgroundImage].
  final int backgroundColour;
  final DVRgbaImage? backgroundImage;

  /// Whether [front] is a foreground layer that only reads over its
  /// background (a white mark, say), so a platform that shows one square
  /// image has to draw the two together rather than [front] alone.
  final bool layered;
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
  final DVRgbaImage? backgroundImage = layers?.backgroundImage;
  return DVIconSource(
    front: front,
    // A background image still needs a colour for a platform that takes one
    // (webOS's iconColor): the image's own, from its middle.
    backgroundColour: layers?.backgroundColour ??
        (backgroundImage != null
            ? _middleColour(backgroundImage)
            : (colour is String ? dvHexToArgb(colour) : 0xFFFFFFFF)),
    backgroundImage: backgroundImage,
    layered: layers != null,
  );
}

int _middleColour(DVRgbaImage image) {
  final List<int> px = image.get(image.width ~/ 2, image.height ~/ 2);
  return 0xFF000000 | (px[0] << 16) | (px[1] << 8) | px[2];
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

// ---------------------------------------------------------------------------
// Studio previews

/// The edge, in pixels, of a square preview.
const int dvIconPreviewSize = 128;

/// [image] with every pixel outside the shape [inside] describes made
/// transparent; [inside] answers how far inside the shape a point is, in
/// pixels (negative outside), so the edge is antialiased.
DVRgbaImage _masked(DVRgbaImage image, double Function(double x, double y) inside) {
  final DVRgbaImage out = DVRgbaImage(image.width, image.height)..pixels.setAll(0, image.pixels);
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      final double coverage = (inside(x + 0.5, y + 0.5) + 0.5).clamp(0, 1).toDouble();
      final int i = (y * image.width + x) * 4 + 3;
      out.pixels[i] = (out.pixels[i] * coverage).round();
    }
  }
  return out;
}

DVRgbaImage _circle(DVRgbaImage image) {
  final double r = image.width / 2;
  return _masked(image, (double x, double y) => r - math.sqrt((x - r) * (x - r) + (y - r) * (y - r)));
}

/// A superellipse (|x|^4 + |y|^4 = 1): the squircle some launchers mask to.
DVRgbaImage _squircle(DVRgbaImage image) {
  final double r = image.width / 2;
  return _masked(image, (double x, double y) {
    final double u = (x - r) / r, v = (y - r) / r;
    return (1 - math.pow(u.abs(), 4) - math.pow(v.abs(), 4)) * r / 4;
  });
}

DVRgbaImage _roundedSquare(DVRgbaImage image, double radiusShare) {
  final double half = image.width / 2;
  return _masked(image, (double x, double y) =>
      -_roundedSquareDistance(x, y, half, half, image.width * radiusShare));
}

DVRgbaImage _fill(int width, int height, int argb) {
  final DVRgbaImage out = DVRgbaImage(width, height);
  for (var i = 0; i < out.pixels.length; i += 4) {
    out.pixels[i] = (argb >> 16) & 0xFF;
    out.pixels[i + 1] = (argb >> 8) & 0xFF;
    out.pixels[i + 2] = argb & 0xFF;
    out.pixels[i + 3] = 255;
  }
  return out;
}

/// [front] drawn over [back], same size.
DVRgbaImage _over(DVRgbaImage back, DVRgbaImage front) {
  final DVRgbaImage out = DVRgbaImage(back.width, back.height)..pixels.setAll(0, back.pixels);
  for (var i = 0; i < out.pixels.length; i += 4) {
    final double fa = front.pixels[i + 3] / 255, ba = out.pixels[i + 3] / 255;
    final double alpha = fa + ba * (1 - fa);
    if (alpha <= 0) continue;
    for (var c = 0; c < 3; c++) {
      out.pixels[i + c] = ((front.pixels[i + c] * fa + out.pixels[i + c] * ba * (1 - fa)) / alpha).round();
    }
    out.pixels[i + 3] = (alpha * 255).round();
  }
  return out;
}

/// The app icon as each platform shows it, for Studio's App icon screen:
/// `id`, `platform`, `shape`, `width`, `height` and the picture (`png`, as
/// base64). Drawn with the same code that draws each platform's icons, from
/// the same settings, so what Studio shows is what the build ships. Empty
/// when the project has no icon.
List<Map<String, Object?>> dvIconPreviews(String root) {
  final Object? pwaSection = _dartvel(root)['pwa'];
  final Map<Object?, Object?> pwa = pwaSection is Map ? pwaSection : const <Object?, Object?>{};
  final File? source = dvPwaIconSource(root, pwa);
  final DVAdaptiveIconLayers? android = dvAdaptiveIconLayers(
      root: root, pwa: pwa, androidIcon: dvIconSettings(root, 'android'), pwaIcon: source);
  if (android == null) return const <Map<String, Object?>>[];
  const int size = dvIconPreviewSize;
  final List<Map<String, Object?>> previews = <Map<String, Object?>>[];
  void add(String id, String platform, String shape, DVRgbaImage picture) => previews.add(<String, Object?>{
        'id': id,
        'platform': platform,
        'shape': shape,
        'width': picture.width,
        'height': picture.height,
        'png': base64.encode(dvPngEncode(picture)),
      });
  // The square art a platform without layers draws: the app icon, or the
  // layers flattened when there is no app icon file.
  final DVRgbaImage art =
      source != null ? dvPngDecode(source.readAsBytesSync()) : dvAdaptiveComposite(android, 1024);

  final DVRgbaImage adaptive = dvAdaptiveComposite(android, size);
  add('android-round', 'Android', 'Round launchers (Samsung, Pixel)', _circle(adaptive));
  add('android-squircle', 'Android', 'Squircle launchers', _squircle(adaptive));
  if (android.monochrome != null) {
    // Android 13 themed icons: the one-colour layer tinted by the wallpaper.
    final DVRgbaImage mono = dvResizeRgba(android.monochrome!, 432, 432);
    final int visible = (432 * dvAndroidAdaptiveVisible).round();
    final DVRgbaImage shown = dvResizeRgba(_crop(mono, (432 - visible) ~/ 2, visible), size, size);
    final DVRgbaImage ink = _fill(size, size, 0xFF1F3B38);
    for (var i = 3; i < ink.pixels.length; i += 4) {
      ink.pixels[i] = shown.pixels[i];
    }
    add('android-themed', 'Android 13+', 'Themed icon', _circle(_over(_fill(size, size, 0xFFD3E8E4), ink)));
  }
  add('android-legacy', 'Android 7 and older', 'Launcher icon', dvResizeRgba(art, size, size));
  final DVIconSource? tv = dvIconSource(root, 'android');
  if (tv != null) add('android-tv', 'Android TV', 'Banner', dvIconPicture(tv, 192, 108, iconShare: 140 / 180));

  final DVAdaptiveIconLayers? iosLayers = dvIconLayers(root, 'ios');
  final Object? colour = pwa['backgroundColor'];
  final DVRgbaImage ios = iosLayers != null
      ? dvAdaptiveComposite(iosLayers, size)
      : _over(_fill(size, size, colour is String ? dvHexToArgb(colour) : 0xFFFFFFFF), dvResizeRgba(art, size, size));
  add('ios', 'iPhone and iPad', 'Home screen', _roundedSquare(ios, 0.2237));
  add('macos', 'macOS', 'Dock and Launchpad',
      dvResizeRgba(dvMacIconMaster(art, dvIconLayers(root, 'macos')), size, size));
  add('windows', 'Windows', 'Taskbar and Start', dvResizeRgba(art, size, size));
  add('linux', 'Linux', 'App launcher', dvResizeRgba(art, size, size));

  final DVAdaptiveIconLayers? webLayers = dvIconLayers(root, 'web');
  final Object? web = pwa['backgroundColor'];
  final DVRgbaImage maskable = webLayers != null
      ? dvAdaptiveComposite(webLayers, size, share: dvMaskableLayerShare)
      : () {
          final int inner = (size * 0.8).round();
          final DVRgbaImage tile = _fill(size, size, web is String ? dvHexToArgb(web) : 0xFFFFFFFF);
          final DVRgbaImage placed = DVRgbaImage(size, size);
          final DVRgbaImage scaled = dvResizeRgba(art, inner, inner);
          final int offset = (size - inner) ~/ 2;
          for (var y = 0; y < inner; y++) {
            placed.pixels.setRange(((y + offset) * size + offset) * 4, ((y + offset) * size + offset + inner) * 4,
                scaled.pixels, y * inner * 4);
          }
          return _over(tile, placed);
        }();
  add('web-maskable', 'Installed web app', 'Maskable icon, round', _circle(maskable));
  add('web-favicon', 'Browser tab', 'Favicon, actual size', dvResizeRgba(art, 32, 32));

  final DVIconSource? tvos = dvIconSource(root, 'tvos');
  if (tvos != null) {
    add('tvos', 'Apple TV', 'Layered app icon',
        _over(dvIconPicture(tvos, 200, 120, icon: false), dvIconPicture(tvos, 200, 120, opaque: false)));
  }
  final DVIconSource? webos = dvIconSource(root, 'webos');
  if (webos != null) {
    add('webos', 'LG webOS', 'Launcher tile',
        dvIconPicture(DVIconSource(front: webos.front, backgroundColour: webos.backgroundColour), size, size,
            iconShare: 0.8));
  }
  add('tizen', 'Samsung Tizen', 'Launcher icon', dvResizeRgba(art, size, size));
  return previews;
}

/// The settings the previews were drawn from: `dartvel.icon` as written
/// (with the app icon the build found when `image` is not set), and which
/// platforms change any of it under `dartvel.<platform>.icon`.
Map<String, Object?> dvIconPreviewConfig(String root) {
  final Map<Object?, Object?> dartvel = _dartvel(root);
  final Object? shared = dartvel['icon'];
  final Object? pwaSection = dartvel['pwa'];
  final Map<Object?, Object?> pwa = pwaSection is Map ? pwaSection : const <Object?, Object?>{};
  File? source;
  try {
    source = dvPwaIconSource(root, pwa);
  } on DVPngError {
    source = null;
  }
  return <String, Object?>{
    if (shared is Map)
      for (final MapEntry<Object?, Object?> e in shared.entries)
        if (e.value is String) '${e.key}': e.value,
    if ((shared is! Map || shared['image'] == null) && source != null && !dvIsDefaultIcon(source))
      'image': p.relative(source.path, from: root).replaceAll(r'\', '/'),
    'overrides': <String>[
      for (final MapEntry<Object?, Object?> e in dartvel.entries)
        if (e.key != 'icon' && e.value is Map && (e.value as Map)['icon'] is Map) '${e.key}',
    ],
  };
}
