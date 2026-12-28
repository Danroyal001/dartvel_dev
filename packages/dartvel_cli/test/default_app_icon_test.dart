import 'dart:io';
import 'dart:typed_data';

import 'package:dartvel_cli/src/build/app_icon.dart';
import 'package:dartvel_cli/src/build/desktop_entry.dart';
import 'package:dartvel_cli/src/build/embedded_icons.dart';
import 'package:dartvel_cli/src/build/launcher_identity.dart';
import 'package:dartvel_cli/src/build/native_splash.dart';
import 'package:dartvel_cli/src/build/pwa_icons.dart';
import 'package:dartvel_cli/src/build/web_branding.dart';
import 'package:test/test.dart';

/// A Dartvel app that has not set an icon carries the Dartvel logo on every
/// target the build generates, never the Flutter logo the scaffold ships, and
/// an app that sets its own icon keeps it.
///
/// The reference is the brand's own export, `assets/brand/dartvel-badge-512.png`:
/// what the build draws is compared pixel by pixel with it, so the default
/// cannot drift from the logo the site and the README show.
void main() {
  late Directory root;

  // A stand-in for Flutter's scaffold icon: pure red, which no part of the
  // Dartvel logo is, so a file still holding it is caught on any pixel.
  DVRgbaImage scaffold(int size) {
    final DVRgbaImage image = DVRgbaImage(size, size);
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        image.set(x, y, r: 255, g: 0, b: 0);
      }
    }
    return image;
  }

  void png(String rel, DVRgbaImage image) => File('${root.path}/$rel')
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(dvPngEncode(image));

  void file(String rel, String text) => File('${root.path}/$rel')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);

  DVRgbaImage image(String rel) => dvPngDecode(File('${root.path}/$rel').readAsBytesSync());

  final DVRgbaImage brandBadge =
      dvPngDecode(File('../../assets/brand/dartvel-badge-512.png').readAsBytesSync());

  /// Mean absolute difference per channel (RGB, alpha-weighted) between
  /// [actual] and the brand badge at the same size.
  double distanceFromBadge(DVRgbaImage actual) {
    final DVRgbaImage expected = dvResizeRgba(brandBadge, actual.width, actual.height);
    var total = 0.0;
    for (var y = 0; y < actual.height; y++) {
      for (var x = 0; x < actual.width; x++) {
        final List<int> a = actual.get(x, y), e = expected.get(x, y);
        for (var c = 0; c < 3; c++) {
          total += (a[c] * a[3] / 255 - e[c] * e[3] / 255).abs();
        }
        total += (a[3] - e[3]).abs();
      }
    }
    return total / (actual.width * actual.height * 4);
  }

  /// The logo as it reads at any size and on any plate: the D's stem is white,
  /// the dart in its counter shows the brand gradient, and nothing is
  /// Flutter's (or the scaffold's) colour. [shape] is the share of the canvas
  /// the logo's tile fills (macOS draws it in 824 of 1024).
  void expectDartvelLogo(DVRgbaImage icon, {double shape = 1, String? where}) {
    final String at = where ?? '${icon.width}x${icon.height}';
    List<int> sample(double u, double v) {
      final double x = 0.5 + (u - 0.5) * shape, y = 0.5 + (v - 0.5) * shape;
      return icon.get((x * icon.width).floor().clamp(0, icon.width - 1),
          (y * icon.height).floor().clamp(0, icon.height - 1));
    }

    // The stem of the D: x 112..176 of 512, scaled 0.82 about the centre.
    final List<int> stem = sample(0.32, 0.5);
    expect(stem[0] > 230 && stem[1] > 230 && stem[2] > 230 && stem[3] > 230, isTrue,
        reason: '$at: the D\'s stem should be white, is $stem');
    // The dart in the counter: the gradient, blue over red and green.
    final List<int> dart = sample(0.53, 0.5);
    expect(dart[2] > 200 && dart[0] < 120 && dart[3] > 230, isTrue,
        reason: '$at: the dart should be the brand blue, is $dart');
    // The tile's top-left reads violet, its bottom-right cyan.
    final List<int> violet = sample(0.2, 0.2), cyan = sample(0.8, 0.8);
    expect(violet[0] > violet[1] && violet[2] > 200, isTrue,
        reason: '$at: the tile\'s top left should be violet, is $violet');
    expect(cyan[1] > cyan[0] && cyan[2] > 200, isTrue,
        reason: '$at: the tile\'s bottom right should be cyan, is $cyan');
  }

  setUp(() {
    root = Directory.systemTemp.createTempSync('dv_default_icon_');
    // A `dartvel create` pubspec: no icon anywhere.
    file('pubspec.yaml', 'name: my_app\ndartvel:\n  org: com.example\n');
    // The scaffold Flutter writes at build time, holding its own icon.
    file('android/app/src/main/AndroidManifest.xml',
        '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <application android:label="my_app" android:icon="@mipmap/ic_launcher">\n'
        '    </application>\n</manifest>\n');
    dvAndroidLauncherSizes.forEach((String density, int size) =>
        png('android/app/src/main/res/mipmap-$density/ic_launcher.png', scaffold(size)));
    file('ios/Runner/Info.plist', '<plist><dict></dict></plist>');
    file('ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json',
        '{"images":[{"size":"60x60","scale":"3x","filename":"Icon-App-60x60@3x.png"},'
        '{"size":"1024x1024","scale":"1x","filename":"Icon-App-1024x1024@1x.png"}]}');
    png('ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@3x.png', scaffold(180));
    png('ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png', scaffold(1024));
    file('macos/Runner/Info.plist', '<plist><dict></dict></plist>');
    file('macos/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json',
        '{"images":[{"size":"128x128","scale":"2x","filename":"app_icon_256.png"},'
        '{"size":"512x512","scale":"2x","filename":"app_icon_1024.png"}]}');
    png('macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_256.png', scaffold(256));
    png('macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_1024.png', scaffold(1024));
    file('windows/runner/main.cpp', 'window.Create(L"my_app", origin, size)');
    File('${root.path}/windows/runner/resources/app_icon.ico')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(dvIcoEncode(scaffold(256)));
  });

  tearDown(() => root.deleteSync(recursive: true));

  group('an app with no icon gets the Dartvel logo', () {
    test('the source every platform reads is the Dartvel badge', () {
      final File? source = dvPwaIconSource(root.path, const <Object?, Object?>{});
      expect(source, isNotNull, reason: 'no icon set must mean the Dartvel logo, not none');
      final DVRgbaImage art = dvPngDecode(source!.readAsBytesSync());
      expect(distanceFromBadge(art), lessThan(3));
    });

    test('Android: legacy mipmaps at every density', () {
      dvWriteAndroidLauncher(root.path);
      dvAndroidLauncherSizes.forEach((String density, int size) {
        final DVRgbaImage icon = image('android/app/src/main/res/mipmap-$density/ic_launcher.png');
        expect(icon.width, size);
        expect(distanceFromBadge(icon), lessThan(6), reason: 'mipmap-$density');
        expectDartvelLogo(icon, where: 'mipmap-$density');
      });
    });

    test('Android: an adaptive icon with the gradient behind a white D, and a monochrome layer', () {
      dvWriteAndroidLauncher(root.path);
      final String res = 'android/app/src/main/res';
      final String adaptive =
          File('${root.path}/$res/mipmap-anydpi-v26/ic_launcher.xml').readAsStringSync();
      expect(adaptive, contains('<foreground'));
      expect(adaptive, contains('<monochrome'));
      // The foreground is the white D on transparent, inside the 66dp safe zone.
      final DVRgbaImage foreground = image('$res/mipmap-xxxhdpi/ic_launcher_foreground.png');
      final int edge = foreground.width;
      expect(foreground.get(edge ~/ 2, 2)[3], 0, reason: 'outside the D is transparent');
      final List<int> stem = foreground.get((edge * (0.5 - 0.18 * 72 / 108)).round(), edge ~/ 2);
      expect(stem, <int>[255, 255, 255, 255], reason: 'the D\'s stem is white');
      // The background is the brand gradient, full bleed.
      final DVRgbaImage background = image('$res/mipmap-xxxhdpi/ic_launcher_background.png');
      final List<int> topLeft = background.get(0, 0), bottomRight =
          background.get(background.width - 1, background.height - 1);
      void near(List<int> actual, List<int> expected, String where) {
        for (var c = 0; c < 3; c++) {
          expect((actual[c] - expected[c]).abs(), lessThanOrEqualTo(4), reason: '$where: $actual');
        }
      }

      near(topLeft, <int>[0x7A, 0x3B, 0xFF], 'violet top left');
      near(bottomRight, <int>[0x1F, 0xB6, 0xF5], 'cyan bottom right');
    });

    test('iOS: every AppIcon image, opaque', () {
      dvWriteLauncherIdentity(root.path, 'ios');
      for (final String name in <String>['Icon-App-60x60@3x.png', 'Icon-App-1024x1024@1x.png']) {
        final DVRgbaImage icon = image('ios/Runner/Assets.xcassets/AppIcon.appiconset/$name');
        expectDartvelLogo(icon, where: 'iOS $name');
        // Full bleed: iOS draws its own corners and shows alpha as black.
        expect(icon.get(0, 0)[3], 255);
        expect(icon.get(0, 0)[2], greaterThan(200), reason: 'the corner is the gradient, not white');
      }
    });

    test('macOS: every AppIcon image, in Apple\'s rounded square', () {
      dvWriteLauncherIdentity(root.path, 'macos');
      for (final String name in <String>['app_icon_256.png', 'app_icon_1024.png']) {
        final DVRgbaImage icon = image('macos/Runner/Assets.xcassets/AppIcon.appiconset/$name');
        expectDartvelLogo(icon, shape: dvMacIconShape / dvMacIconCanvas, where: 'macOS $name');
      }
    });

    test('Windows: every size in app_icon.ico', () {
      dvWriteLauncherIdentity(root.path, 'windows');
      final Uint8List ico = File('${root.path}/windows/runner/resources/app_icon.ico').readAsBytesSync();
      final ByteData data = ByteData.sublistView(ico);
      final int count = data.getUint16(4, Endian.little);
      expect(count, dvWindowsIconSizes.length);
      for (var i = 0; i < count; i++) {
        final int length = data.getUint32(6 + 16 * i + 8, Endian.little);
        final int offset = data.getUint32(6 + 16 * i + 12, Endian.little);
        final DVRgbaImage icon = dvPngDecode(ico.sublist(offset, offset + length));
        if (icon.width >= 48) expectDartvelLogo(icon, where: 'ico ${icon.width}');
        expect(distanceFromBadge(icon), lessThan(icon.width >= 48 ? 6 : 12), reason: 'ico ${icon.width}');
      }
    });

    test('Linux: hicolor PNGs at every size, and the badge as the scalable icon', () {
      final Directory bundle = Directory('${root.path}/bundle')..createSync();
      final DVDesktopWrite result = dvWriteLinuxDesktopFiles(root.path, bundle.path);
      for (final int size in dvLinuxIconSizes) {
        final String rel = 'share/icons/hicolor/${size}x$size/apps/my_app.png';
        expect(result.written, contains(rel));
        final DVRgbaImage icon = dvPngDecode(File('${bundle.path}/$rel').readAsBytesSync());
        if (size >= 48) expectDartvelLogo(icon, where: 'hicolor $size');
      }
      final File svg = File('${bundle.path}/share/icons/hicolor/scalable/apps/my_app.svg');
      expect(svg.readAsStringSync(), contains('#7A3BFF'));
      expect(File('${bundle.path}/my_app.desktop').readAsStringSync(),
          contains('Icon=my_app'));
    });

    test('web: favicon, manifest icons (maskable too) and the touch icon', () {
      final File? source = dvPwaIconSource(root.path, const <Object?, Object?>{});
      final Directory web = Directory('${root.path}/build/web');
      final List<String> written = dvGenerateWebIcons(
        source: dvPngDecode(source!.readAsBytesSync()),
        into: web,
        layers: dvIconLayers(root.path, 'web'),
      );
      for (final String rel in written.where((String rel) => rel.endsWith('.png'))) {
        final Uint8List bytes = File('${web.path}/$rel').readAsBytesSync();
        expect(dvIsFlutterTemplateIcon(bytes), isFalse, reason: rel);
        final DVRgbaImage icon = dvPngDecode(bytes);
        if (rel.contains('maskable')) {
          // Full bleed, the D inside the 80% safe zone.
          expect(icon.get(0, 0)[3], 255, reason: rel);
          expect(icon.get(0, 0)[0], greaterThan(icon.get(0, 0)[1]), reason: '$rel: violet corner');
        } else if (icon.width >= 48) {
          expectDartvelLogo(icon, where: rel);
        }
      }
      expect(distanceFromBadge(image('build/web/favicon.png')), lessThan(12));
    });

    test('the splash shows the Dartvel logo', () {
      final DVSplash splash = DVSplash.of(root.path);
      expect(splash.image, isNotNull);
      expect(distanceFromBadge(dvPngDecode(splash.image!.readAsBytesSync())), lessThan(3));
    });

    test('Tizen: the launcher icon', () {
      file('tizen/tizen-manifest.xml',
          '<manifest><ui-application><icon>ic_launcher.png</icon></ui-application></manifest>');
      dvWriteEmbeddedIcons(root.path, 'tizen');
      expectDartvelLogo(image('tizen/shared/res/ic_launcher.png'), where: 'Tizen');
    });

    test('nothing the default writes lands in the project\'s own source', () {
      dvWriteAndroidLauncher(root.path);
      expect(File('${root.path}/assets/icon.png').existsSync(), isFalse);
      expect(File('${root.path}/pubspec.yaml').readAsStringSync(), isNot(contains('icon')));
    });
  });

  group('an app with its own icon keeps it', () {
    DVRgbaImage own(int size) {
      final DVRgbaImage image = DVRgbaImage(size, size);
      for (var y = 0; y < size; y++) {
        for (var x = 0; x < size; x++) {
          image.set(x, y, r: 10, g: 200, b: 30);
        }
      }
      return image;
    }

    void expectOwn(DVRgbaImage icon, String where) =>
        expect(icon.get(icon.width ~/ 2, icon.height ~/ 2).sublist(0, 3), <int>[10, 200, 30],
            reason: where);

    for (final (String label, String config, String? path) in <(String, String, String?)>[
      ('assets/icon.png', '', 'assets/icon.png'),
      ('dartvel.icon.image', '  icon:\n    image: brand/app.png\n', 'brand/app.png'),
      ('dartvel.pwa.icon', '  pwa:\n    icon: brand/app.png\n', 'brand/app.png'),
    ]) {
      test('from $label, on every platform', () {
        png(path!, own(512));
        file('pubspec.yaml', 'name: my_app\ndartvel:\n  org: com.example\n$config');
        dvWriteAndroidLauncher(root.path);
        dvWriteLauncherIdentity(root.path, 'ios');
        dvWriteLauncherIdentity(root.path, 'macos');
        expectOwn(image('android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png'), 'Android');
        expectOwn(image('ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png'), 'iOS');
        expectOwn(image('macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_1024.png'), 'macOS');
        expectOwn(dvLauncherArt(root.path)!, 'web and every platform reading the app icon');
        expect(File('${root.path}/android/app/src/main/res/mipmap-xxxhdpi/ic_launcher_background.png')
            .existsSync(), isFalse, reason: 'no Dartvel gradient behind the app\'s own icon');
      });
    }

    test('an app that names only adaptive layers keeps them, with no Dartvel badge as its legacy icon', () {
      png('brand/fg.png', own(432));
      file('pubspec.yaml',
          'name: my_app\ndartvel:\n  android:\n    icon:\n      foreground: brand/fg.png\n      background: "#000000"\n');
      dvWriteAndroidLauncher(root.path);
      expectOwn(image('android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png'), 'legacy');
    });
  });
}
