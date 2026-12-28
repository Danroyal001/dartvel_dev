/// The Dartvel logo: the icon an app carries until it sets its own.
///
/// Every target scaffold the build generates arrives with Flutter's logo in
/// it (Android mipmaps, the iOS and macOS AppIcon sets, the web favicon and
/// manifest icons, Windows' `app_icon.ico`, the vendor embedders' icons). The
/// icon steps only replaced those when the project named an icon, so a
/// `dartvel create` app shipped as Flutter's. A Dartvel app is a Dartvel app:
/// with no icon of its own it gets Dartvel's, everywhere, and the moment it
/// names one (`dartvel.icon`, `dartvel.pwa.icon`, `assets/icon.png`, a
/// foreground under `dartvel.<platform>.icon`) that one wins on every target.
///
/// The logo is drawn here, in Dart, from the same geometry and gradient as
/// `assets/brand/dartvel-badge.svg`, so the CLI carries no image files and the
/// default cannot drift from the brand: `test/default_app_icon_test.dart`
/// compares what this draws with the brand's own 512 export. It is drawn as
/// the layers the icon steps already understand (a full-bleed gradient
/// background, the white D as a 108dp foreground, the D again as the
/// monochrome layer) plus the rounded badge as the app icon itself, and
/// written once to `.dart_tool/dartvel/default_icon/`, never into the
/// project's own source.
library dartvel_cli.build.default_app_icon;

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'pwa_icons.dart';

/// Where the default icon's files are written, relative to the project.
/// Bump the last segment whenever the drawing changes, so a project built by
/// an older CLI does not keep the old files.
const String dvDefaultIconDir = '.dart_tool/dartvel/default_icon/v1';

/// The brand gradient, start to end, along the tile's diagonal.
const List<int> dvDartvelGradientColours = <int>[0xFF7A3BFF, 0xFF2F6BFF, 0xFF1FB6F5];
const List<double> dvDartvelGradientStops = <double>[0, 0.55, 1];

/// The badge's corner radius in its 512 box.
const double _badgeCornerRadius = 116;

/// The D's scale in the badge, about the centre of its 512 box.
const double _badgeMarkScale = 0.82;

/// The D's scale in a 108dp adaptive layer: the same share of the 72dp a
/// launcher shows as the badge's D has of the badge.
const double dvDefaultLayerMarkScale = _badgeMarkScale * 72 / 108;

/// The badge as an SVG: Linux's scalable icon.
const String dvDartvelBadgeSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512" role="img" aria-label="Dartvel">
  <title>Dartvel</title>
  <defs>
    <linearGradient id="bvg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#7A3BFF"/>
      <stop offset="0.55" stop-color="#2F6BFF"/>
      <stop offset="1" stop-color="#1FB6F5"/>
    </linearGradient>
  </defs>
  <rect width="512" height="512" rx="116" fill="url(#bvg)"/>
  <path fill="#FFFFFF" fill-rule="evenodd"
        transform="translate(256,256) scale(0.82) translate(-256,-256)" d="M112 100 H256 C336 100 400 170 400 256 C400 342 336 412 256 412 H112 Z M176 170 H256 L320 256 L256 342 H176 L240 256 Z"/>
</svg>
''';

typedef _Point = (double, double);

List<_Point> _cubic(_Point from, _Point c1, _Point c2, _Point to, {int steps = 32}) => <_Point>[
      for (var i = 1; i <= steps; i++)
        () {
          final double t = i / steps, u = 1 - t;
          return (
            u * u * u * from.$1 + 3 * u * u * t * c1.$1 + 3 * u * t * t * c2.$1 + t * t * t * to.$1,
            u * u * u * from.$2 + 3 * u * u * t * c1.$2 + 3 * u * t * t * c2.$2 + t * t * t * to.$2,
          );
        }(),
    ];

/// The D with the dart as its counter, in the brand's 512 box. Filled
/// even-odd, so the counter is a hole.
final List<List<_Point>> _markOutlines = <List<_Point>>[
  <_Point>[
    (112, 100),
    (256, 100),
    ..._cubic((256, 100), (336, 100), (400, 170), (400, 256)),
    ..._cubic((400, 256), (400, 342), (336, 412), (256, 412)),
    (112, 412),
  ],
  <_Point>[(176, 170), (256, 170), (320, 256), (256, 342), (176, 342), (240, 256)],
];

List<_Point> _roundedSquare(double size, double radius) {
  const int steps = 24;
  final List<_Point> points = <_Point>[];
  void corner(double cx, double cy, double startAngle) {
    for (var i = 0; i <= steps; i++) {
      final double angle = startAngle + (math.pi / 2) * i / steps;
      points.add((cx + radius * math.cos(angle), cy + radius * math.sin(angle)));
    }
  }

  corner(size - radius, radius, -math.pi / 2);
  corner(size - radius, size - radius, 0);
  corner(radius, size - radius, math.pi / 2);
  corner(radius, radius, math.pi);
  return points;
}

/// Coverage (0..1) of [outlines], drawn in a 512 box scaled by [scale] about
/// its centre, at [size] pixels: 4x4 samples a pixel, even-odd.
Float64List _coverage(List<List<_Point>> outlines, int size, {double scale = 1}) {
  const int samples = 4;
  final double toPixels = size / 512;
  final List<(double, double, double, double)> edges = <(double, double, double, double)>[];
  for (final List<_Point> outline in outlines) {
    for (var i = 0; i < outline.length; i++) {
      final _Point a = outline[i], b = outline[(i + 1) % outline.length];
      double map(double v) => (256 + (v - 256) * scale) * toPixels;
      edges.add((map(a.$1), map(a.$2), map(b.$1), map(b.$2)));
    }
  }
  final Float64List coverage = Float64List(size * size);
  final int columns = size * samples;
  final List<double> crossings = <double>[];
  for (var row = 0; row < size * samples; row++) {
    final double y = (row + 0.5) / samples;
    crossings.clear();
    for (final (double x0, double y0, double x1, double y1) in edges) {
      if ((y0 <= y && y < y1) || (y1 <= y && y < y0)) {
        crossings.add(x0 + (y - y0) / (y1 - y0) * (x1 - x0));
      }
    }
    crossings.sort();
    final int pixelRow = (row ~/ samples) * size;
    for (var i = 0; i + 1 < crossings.length; i += 2) {
      final int first = math.max(0, (crossings[i] * samples - 0.5).ceil());
      final int last = math.min(columns - 1, (crossings[i + 1] * samples - 0.5).ceil() - 1);
      for (var column = first; column <= last; column++) {
        coverage[pixelRow + column ~/ samples] += 1 / (samples * samples);
      }
    }
  }
  return coverage;
}

/// The brand gradient at (x, y) of a [size] square (SVG's objectBoundingBox
/// from the top left to the bottom right), as r, g, b. With [inset], the ramp
/// runs across the middle of the square only, each edge's [inset] share held
/// at the end colour: an adaptive layer shows its middle 72 of 108dp, and
/// what the launcher shows should carry the whole ramp, as the badge does.
List<double> _gradient(int x, int y, int size, {double inset = 0}) {
  final double u = ((x + 0.5) / size - inset) / (1 - 2 * inset);
  final double v = ((y + 0.5) / size - inset) / (1 - 2 * inset);
  final double t = ((u + v) / 2).clamp(0, 1).toDouble();
  var i = 0;
  while (i < dvDartvelGradientStops.length - 2 && t > dvDartvelGradientStops[i + 1]) {
    i++;
  }
  final double span = dvDartvelGradientStops[i + 1] - dvDartvelGradientStops[i];
  final double f = ((t - dvDartvelGradientStops[i]) / span).clamp(0, 1).toDouble();
  final int a = dvDartvelGradientColours[i], b = dvDartvelGradientColours[i + 1];
  double channel(int shift) => ((a >> shift) & 0xFF) * (1 - f) + ((b >> shift) & 0xFF) * f;
  return <double>[channel(16), channel(8), channel(0)];
}

/// The app icon: the white D knocked out of the rounded gradient tile.
DVRgbaImage dvDartvelBadge(int size) {
  final Float64List tile = _coverage(<List<_Point>>[_roundedSquare(512, _badgeCornerRadius)], size);
  final Float64List mark = _coverage(_markOutlines, size, scale: _badgeMarkScale);
  final DVRgbaImage out = DVRgbaImage(size, size);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final double alpha = tile[y * size + x];
      if (alpha <= 0) continue;
      final double white = mark[y * size + x].clamp(0, 1).toDouble();
      final List<double> g = _gradient(x, y, size);
      out.set(x, y,
          r: (g[0] + (255 - g[0]) * white).round(),
          g: (g[1] + (255 - g[1]) * white).round(),
          b: (g[2] + (255 - g[2]) * white).round(),
          a: (alpha.clamp(0, 1) * 255).round());
    }
  }
  return out;
}

/// The adaptive background: the gradient, full bleed, its ramp across the
/// 72dp a launcher shows.
DVRgbaImage dvDartvelGradient(int size) {
  final DVRgbaImage out = DVRgbaImage(size, size);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final List<double> g = _gradient(x, y, size, inset: 18 / 108);
      out.set(x, y, r: g[0].round(), g: g[1].round(), b: g[2].round());
    }
  }
  return out;
}

/// The adaptive foreground (and monochrome) layer: the white D on
/// transparent, inside the 66dp safe zone of a 108dp layer.
DVRgbaImage dvDartvelMarkLayer(int size) {
  final Float64List mark = _coverage(_markOutlines, size, scale: dvDefaultLayerMarkScale);
  final DVRgbaImage out = DVRgbaImage(size, size);
  for (var i = 0; i < size * size; i++) {
    final double alpha = mark[i].clamp(0, 1).toDouble();
    if (alpha <= 0) continue;
    out.set(i % size, i ~/ size, r: 255, g: 255, b: 255, a: (alpha * 255).round());
  }
  return out;
}

Map<Object?, Object?> _dartvel(String root) {
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return const <Object?, Object?>{};
  try {
    final Object? document = loadYaml(pubspec.readAsStringSync());
    final Object? dartvel = document is Map ? document['dartvel'] : null;
    return dartvel is Map ? dartvel : const <Object?, Object?>{};
  } on Object {
    return const <Object?, Object?>{};
  }
}

bool _named(Object? value) => value is String && value.trim().isNotEmpty;

/// Whether the project has art of its own for an icon: `dartvel.pwa.icon`,
/// `dartvel.icon.image`, a foreground under `dartvel.icon` or any
/// `dartvel.<platform>.icon`, or `assets/icon.png` / `web/icon.png`. A
/// project with only a background or a monochrome layer has no art, and
/// gets the Dartvel logo with those laid over it.
bool dvHasOwnIconArt(String root) {
  final Map<Object?, Object?> dartvel = _dartvel(root);
  final Object? pwa = dartvel['pwa'];
  if (pwa is Map && _named(pwa['icon'])) return true;
  final Object? shared = dartvel['icon'];
  if (shared is Map && (_named(shared['image']) || _named(shared['foreground']))) return true;
  for (final Object? section in dartvel.values) {
    final Object? icon = section is Map ? section['icon'] : null;
    if (icon is Map && (_named(icon['image']) || _named(icon['foreground']))) return true;
  }
  for (final String candidate in <String>['assets/icon.png', 'web/icon.png']) {
    if (File(p.join(root, candidate)).existsSync()) return true;
  }
  return false;
}

/// Writes the default icon's files under [dvDefaultIconDir] (once) and
/// returns them as `dartvel.icon` settings, paths relative to [root].
Map<String, String> dvDefaultIconSettings(String root) {
  final String dir = p.join(root, dvDefaultIconDir);
  final Map<String, String> settings = <String, String>{
    'image': '$dvDefaultIconDir/icon.png',
    'background': '$dvDefaultIconDir/background.png',
    'foreground': '$dvDefaultIconDir/foreground.png',
    'monochrome': '$dvDefaultIconDir/monochrome.png',
    'svg': '$dvDefaultIconDir/icon.svg',
  };
  void write(String name, List<int> Function() bytes) {
    final File file = File(p.join(dir, name));
    if (file.existsSync() && file.lengthSync() > 0) return;
    file.parent.createSync(recursive: true);
    // Written whole, then moved into place, so two builds at once never read
    // half a file.
    final File partial = File('${file.path}.$pid.part')..writeAsBytesSync(bytes());
    partial.renameSync(file.path);
  }

  write('icon.png', () => dvPngEncode(dvDartvelBadge(1024)));
  write('background.png', () => dvPngEncode(dvDartvelGradient(432)));
  List<int>? mark;
  write('foreground.png', () => mark ??= dvPngEncode(dvDartvelMarkLayer(432)));
  write('monochrome.png', () => mark ??= dvPngEncode(dvDartvelMarkLayer(432)));
  write('icon.svg', () => dvDartvelBadgeSvg.codeUnits);
  return settings;
}

/// The default app icon file (the badge), written if it is not there yet.
File dvDefaultIconFile(String root) => File(p.join(root, dvDefaultIconSettings(root)['image']!));

/// Whether [file] is the default icon rather than one the project named.
bool dvIsDefaultIcon(File file) =>
    p.split(file.path).join('/').contains(dvDefaultIconDir);
