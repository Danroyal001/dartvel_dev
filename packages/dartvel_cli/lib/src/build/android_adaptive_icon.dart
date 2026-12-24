/// Android's adaptive launcher icon, from the same icon as every other
/// platform, or from layers an application draws itself.
///
/// Since Android 8 a launcher draws an app's icon from an `<adaptive-icon>`:
/// a full-bleed background layer and a foreground layer, each 108dp, masked
/// to the launcher's own shape (a circle on Samsung One UI and Pixel, a
/// squircle elsewhere). An app with only a legacy `ic_launcher.png` is shrunk
/// onto a white plate inside that shape, so an icon that should fill the
/// circle shows as a small tile in it. Every Dartvel Android build had only
/// the legacy icon.
///
/// Now the build writes `mipmap-anydpi-v26/ic_launcher.xml` (and
/// `ic_launcher_round.xml`) with:
///
/// - **background**: `dartvel.android.icon.background`, a colour (`"#0b7a75"`)
///   or an image drawn full bleed; else `dartvel.pwa.backgroundColor`, else
///   `dartvel.pwa.themeColor`, else white;
/// - **foreground**: `dartvel.android.icon.foreground`, an image drawn for the
///   whole 108dp layer (art inside the middle 66dp, as Android asks); else the
///   PWA icon scaled into that 66dp safe zone on transparent;
/// - **monochrome** (Android 13 themed icons): `dartvel.android.icon.monochrome`,
///   else the silhouette of an explicit foreground. A PWA icon alone gets
///   none, since it is usually an opaque tile whose silhouette is a blob, and
///   without one Android shows the normal icon.
///
/// The legacy `ic_launcher.png` mipmaps stay for Android 7 and older.
library dartvel_cli.build.android_adaptive_icon;

import 'dart:io';
import 'dart:math' as math;

import 'package:path/path.dart' as p;

import 'pwa_icons.dart';

/// The 108dp adaptive layer, in pixels, for each Android density bucket.
const Map<String, int> dvAndroidAdaptiveLayerSizes = <String, int>{
  'mdpi': 108,
  'hdpi': 162,
  'xhdpi': 216,
  'xxhdpi': 324,
  'xxxhdpi': 432,
};

/// The safe zone's edge as a share of the layer: 66dp of 108dp. A launcher's
/// mask never cuts inside it.
const double dvAndroidAdaptiveSafeZone = 66 / 108;

/// The part of the layer a launcher shows at most: 72dp of 108dp.
const double dvAndroidAdaptiveVisible = 72 / 108;

/// What the build draws an adaptive icon from.
class DVAdaptiveIconLayers {
  const DVAdaptiveIconLayers({
    required this.foreground,
    required this.foregroundIsLayer,
    this.backgroundColour,
    this.backgroundImage,
    this.monochrome,
  });

  /// The foreground art: a whole layer when [foregroundIsLayer], otherwise
  /// an icon to place inside the safe zone.
  final DVRgbaImage foreground;
  final bool foregroundIsLayer;

  /// Opaque ARGB, when the background is a colour.
  final int? backgroundColour;

  /// The background layer, when it is an image.
  final DVRgbaImage? backgroundImage;

  /// The themed-icon layer, or null for none.
  final DVRgbaImage? monochrome;
}

/// The layers `dartvel.android.icon` and `dartvel.pwa` describe, or null when
/// the project names no icon at all.
///
/// [pwa] and [androidIcon] are the `dartvel.pwa` and `dartvel.android.icon`
/// maps; [pwaIcon] is the PWA icon's source file, if any. A layer named in
/// `dartvel.android.icon` that does not exist is a [DVPngError], never a
/// quiet fallback to some other picture.
DVAdaptiveIconLayers? dvAdaptiveIconLayers({
  required String root,
  required Map<Object?, Object?> pwa,
  required Map<Object?, Object?> androidIcon,
  required File? pwaIcon,
}) {
  DVRgbaImage? named(String key) {
    final Object? value = androidIcon[key];
    if (value is! String || value.trim().isEmpty) return null;
    final File file = File(p.join(root, value.trim()));
    if (!file.existsSync()) {
      throw DVPngError('dartvel.android.icon.$key names ${value.trim()}, which '
          'does not exist.');
    }
    return dvPngDecode(file.readAsBytesSync());
  }

  final DVRgbaImage? foregroundLayer = named('foreground');
  final DVRgbaImage? art = foregroundLayer ??
      (pwaIcon == null ? null : dvPngDecode(pwaIcon.readAsBytesSync()));
  if (art == null) return null;

  int? colour;
  DVRgbaImage? backgroundImage;
  final Object? background = androidIcon['background'];
  if (background is String && background.trim().startsWith('#')) {
    colour = dvHexToArgb(background);
  } else if (background is String && background.trim().isNotEmpty) {
    backgroundImage = named('background');
  } else {
    final Object? pwaColour = pwa['backgroundColor'] ?? pwa['themeColor'];
    colour = pwaColour is String ? dvHexToArgb(pwaColour) : 0xFFFFFFFF;
  }

  final DVRgbaImage? monochrome = named('monochrome') ??
      (foregroundLayer == null ? null : _silhouette(foregroundLayer));

  return DVAdaptiveIconLayers(
    foreground: art,
    foregroundIsLayer: foregroundLayer != null,
    backgroundColour: colour,
    backgroundImage: backgroundImage,
    monochrome: monochrome,
  );
}

/// The foreground layer at [size]: a given layer scaled whole, or an icon
/// placed in the middle [dvAndroidAdaptiveSafeZone] on transparent.
DVRgbaImage dvAdaptiveForeground(DVAdaptiveIconLayers layers, int size) {
  if (layers.foregroundIsLayer) return dvResizeRgba(layers.foreground, size, size);
  final int inner = (size * dvAndroidAdaptiveSafeZone).round();
  final int offset = (size - inner) ~/ 2;
  final DVRgbaImage scaled = dvResizeRgba(layers.foreground, inner, inner);
  final DVRgbaImage layer = DVRgbaImage(size, size);
  for (var y = 0; y < inner; y++) {
    final int from = y * inner * 4;
    layer.pixels.setRange(((y + offset) * size + offset) * 4,
        ((y + offset) * size + offset + inner) * 4, scaled.pixels, from);
  }
  return layer;
}

/// The background layer at [size]: the image full bleed, or the colour.
DVRgbaImage dvAdaptiveBackground(DVAdaptiveIconLayers layers, int size) {
  final DVRgbaImage? image = layers.backgroundImage;
  if (image != null) return dvResizeRgba(image, size, size);
  final int colour = layers.backgroundColour ?? 0xFFFFFFFF;
  final DVRgbaImage layer = DVRgbaImage(size, size);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      layer.set(x, y,
          r: (colour >> 16) & 0xFF, g: (colour >> 8) & 0xFF, b: colour & 0xFF);
    }
  }
  return layer;
}

/// Foreground over background at [layerSize], the part a launcher shows
/// ([share], by default [dvAndroidAdaptiveVisible]) cut out and scaled to [size]: what a legacy
/// launcher icon looks like when there is no PWA icon to resize.
DVRgbaImage dvAdaptiveComposite(DVAdaptiveIconLayers layers, int size,
    {int? layerSize, double share = dvAndroidAdaptiveVisible}) {
  layerSize ??= math.max(432, (size / share).ceil());
  final DVRgbaImage back = dvAdaptiveBackground(layers, layerSize);
  final DVRgbaImage front = dvAdaptiveForeground(layers, layerSize);
  for (var i = 0; i < back.pixels.length; i += 4) {
    final double alpha = front.pixels[i + 3] / 255;
    for (var c = 0; c < 3; c++) {
      back.pixels[i + c] =
          (front.pixels[i + c] * alpha + back.pixels[i + c] * (1 - alpha)).round();
    }
    back.pixels[i + 3] = 255;
  }
  final int visible = (layerSize * share).round();
  final int offset = (layerSize - visible) ~/ 2;
  final DVRgbaImage cut = DVRgbaImage(visible, visible);
  for (var y = 0; y < visible; y++) {
    cut.pixels.setRange(y * visible * 4, (y + 1) * visible * 4, back.pixels,
        ((y + offset) * layerSize + offset) * 4);
  }
  return dvResizeRgba(cut, size, size);
}

DVRgbaImage _silhouette(DVRgbaImage layer) {
  final DVRgbaImage mono = DVRgbaImage(layer.width, layer.height);
  for (var i = 0; i < layer.pixels.length; i += 4) {
    mono.pixels[i] = 255;
    mono.pixels[i + 1] = 255;
    mono.pixels[i + 2] = 255;
    mono.pixels[i + 3] = layer.pixels[i + 3];
  }
  return mono;
}

String _adaptiveXml({required bool backgroundIsImage, required bool monochrome}) {
  final String background =
      backgroundIsImage ? '@mipmap/ic_launcher_background' : '@color/ic_launcher_background';
  return '<?xml version="1.0" encoding="utf-8"?>\n'
      '<!-- Written by dartvel build from dartvel.android.icon / dartvel.pwa. -->\n'
      '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
      '    <background android:drawable="$background" />\n'
      '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
      '${monochrome ? '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />\n' : ''}'
      '</adaptive-icon>\n';
}

String _argbHex(int argb) =>
    '#${(argb & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0').toUpperCase()}';

/// Writes the adaptive icon for [layers] under [res] (`android/app/src/main/res`)
/// and returns the files written, relative to [root].
List<String> dvWriteAndroidAdaptiveIcon(
    String root, String res, DVAdaptiveIconLayers layers) {
  final List<String> written = <String>[];
  void write(File file, List<int> bytes) {
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(bytes);
    written.add(p.relative(file.path, from: root));
  }

  void remove(File file) {
    if (file.existsSync()) file.deleteSync();
  }

  final bool backgroundIsImage = layers.backgroundImage != null;
  final bool monochrome = layers.monochrome != null;
  dvAndroidAdaptiveLayerSizes.forEach((String density, int size) {
    final String dir = p.join(res, 'mipmap-$density');
    write(File(p.join(dir, 'ic_launcher_foreground.png')),
        dvPngEncode(dvAdaptiveForeground(layers, size)));
    final File background = File(p.join(dir, 'ic_launcher_background.png'));
    if (backgroundIsImage) {
      write(background, dvPngEncode(dvAdaptiveBackground(layers, size)));
    } else {
      remove(background);
    }
    final File mono = File(p.join(dir, 'ic_launcher_monochrome.png'));
    if (monochrome) {
      write(mono, dvPngEncode(dvResizeRgba(layers.monochrome!, size, size)));
    } else {
      remove(mono);
    }
  });

  final File colour = File(p.join(res, 'values', 'ic_launcher_background.xml'));
  if (backgroundIsImage) {
    remove(colour);
  } else {
    write(
        colour,
        '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
                '    <color name="ic_launcher_background">'
                '${_argbHex(layers.backgroundColour ?? 0xFFFFFFFF)}</color>\n'
                '</resources>\n'
            .codeUnits);
  }

  final String xml =
      _adaptiveXml(backgroundIsImage: backgroundIsImage, monochrome: monochrome);
  for (final String name in <String>['ic_launcher.xml', 'ic_launcher_round.xml']) {
    write(File(p.join(res, 'mipmap-anydpi-v26', name)), xml.codeUnits);
  }
  return written;
}
