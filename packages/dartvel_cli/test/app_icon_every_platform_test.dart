import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartvel_cli/src/build/app_icon.dart';
import 'package:dartvel_cli/src/build/desktop_entry.dart';
import 'package:dartvel_cli/src/build/launcher_identity.dart';
import 'package:dartvel_cli/src/build/pwa_icons.dart';
import 'package:dartvel_cli/src/build/web_branding.dart';
import 'package:test/test.dart';

/// One icon config, `dartvel.icon`, for every platform: the app icon and the
/// optional layers (background, foreground, monochrome, svg), each platform
/// overriding with `dartvel.<platform>.icon` of the same shape.
void main() {
  late Directory root;

  DVRgbaImage solid(int size, int r, int g, int b, {int a = 255}) {
    final DVRgbaImage image = DVRgbaImage(size, size);
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        image.set(x, y, r: r, g: g, b: b, a: a);
      }
    }
    return image;
  }

  /// A 108dp foreground: a white disc filling exactly the 66dp safe circle.
  DVRgbaImage safeDisc() {
    const int size = 432;
    final DVRgbaImage layer = solid(size, 0, 0, 0, a: 0);
    const double radius = size * 33 / 108;
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final double dx = x + 0.5 - size / 2, dy = y + 0.5 - size / 2;
        if (dx * dx + dy * dy <= radius * radius) layer.set(x, y, r: 255, g: 255, b: 255);
      }
    }
    return layer;
  }

  void png(String rel, DVRgbaImage image) => File('${root.path}/$rel')
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(dvPngEncode(image));

  void file(String rel, String text) => File('${root.path}/$rel')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);

  void pubspec(String dartvel) => File('${root.path}/pubspec.yaml')
      .writeAsStringSync('name: my_app\ndartvel:\n$dartvel');

  DVRgbaImage image(String rel) => dvPngDecode(File('${root.path}/$rel').readAsBytesSync());

  setUp(() {
    root = Directory.systemTemp.createTempSync('dv_app_icon_');
    Directory('${root.path}/android/app/src/main').createSync(recursive: true);
    File('${root.path}/android/app/src/main/AndroidManifest.xml').writeAsStringSync(
        '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <application android:label="my_app" android:icon="@mipmap/ic_launcher">\n'
        '    </application>\n</manifest>\n');
  });

  tearDown(() => root.deleteSync(recursive: true));

  group('one config', () {
    test('dartvel.icon.image is the app icon when dartvel.pwa names none', () {
      png('brand/mark.png', solid(64, 10, 20, 30));
      pubspec('  icon:\n    image: brand/mark.png\n');
      dvWriteAndroidLauncher(root.path);
      expect(image('android/app/src/main/res/mipmap-mdpi/ic_launcher.png').get(24, 24),
          <int>[10, 20, 30, 255]);
    });

    test('dartvel.icon layers reach Android', () {
      png('assets/icon.png', solid(64, 200, 30, 40));
      pubspec('  icon:\n    background: "#112233"\n');
      dvWriteAndroidLauncher(root.path);
      expect(File('${root.path}/android/app/src/main/res/values/ic_launcher_background.xml')
          .readAsStringSync(), contains('#FF112233'));
    });

    test('dartvel.android.icon overrides dartvel.icon, key by key', () {
      png('assets/icon.png', solid(64, 200, 30, 40));
      png('brand/fg.png', safeDisc());
      pubspec('  icon:\n    background: "#112233"\n    foreground: brand/fg.png\n'
          '  android:\n    icon:\n      background: "#445566"\n');
      final Map<Object?, Object?> android = dvIconSettings(root.path, 'android');
      expect(android['background'], '#445566');
      expect(android['foreground'], 'brand/fg.png', reason: 'not overridden, so shared');
      expect(dvIconSettings(root.path, 'ios')['background'], '#112233');
    });
  });

  group('web', () {
    test('favicon.ico carries 16, 32 and 48', () {
      final Directory out = Directory('${root.path}/build/web');
      dvGenerateWebIcons(source: solid(64, 200, 30, 40), into: out);
      final Uint8List ico = File('${out.path}/favicon.ico').readAsBytesSync();
      final ByteData header = ByteData.sublistView(ico);
      expect(header.getUint16(2, Endian.little), 1, reason: 'an icon resource');
      expect(header.getUint16(4, Endian.little), 3);
      expect(<int>[for (var i = 0; i < 3; i++) ico[6 + 16 * i]], <int>[16, 32, 48]);
    });

    test('with layers, a maskable icon keeps the safe circle inside its own 80%', () {
      png('assets/icon.png', solid(64, 200, 30, 40));
      png('brand/fg.png', safeDisc());
      pubspec('  icon:\n    background: "#0b7a75"\n    foreground: brand/fg.png\n');
      final Directory out = Directory('${root.path}/build/web');
      dvGenerateWebIcons(
          source: solid(64, 200, 30, 40), into: out, layers: dvIconLayers(root.path, 'web'));
      final DVRgbaImage maskable = dvPngDecode(
          File('${out.path}/icons/Icon-maskable-512.png').readAsBytesSync());
      expect(maskable.get(0, 0), <int>[0x0b, 0x7a, 0x75, 255], reason: 'full-bleed background');
      // The 80% safe zone is a circle of radius 0.4 x size.
      expect(maskable.get(256 + (512 * 0.38).round(), 256), <int>[255, 255, 255, 255],
          reason: 'the foreground reaches the safe circle');
      expect(maskable.get(256 + (512 * 0.42).round(), 256), <int>[0x0b, 0x7a, 0x75, 255],
          reason: 'and stays inside it');
    });
  });

  group('Apple', () {
    const String iosIcons = '{"images":[{"size":"1024x1024","idiom":"ios-marketing",'
        '"filename":"Icon-App-1024x1024@1x.png","scale":"1x"}]}';
    const String macIcons = '{"images":[{"size":"512x512","idiom":"mac",'
        '"filename":"app_icon_1024.png","scale":"2x"}]}';

    test('iOS: with layers, the icon is the background full bleed with the foreground on it', () {
      png('assets/icon.png', solid(64, 200, 30, 40, a: 0));
      png('brand/fg.png', safeDisc());
      pubspec('  icon:\n    background: "#0b7a75"\n    foreground: brand/fg.png\n');
      file('ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json', iosIcons);
      dvWriteLauncherIdentity(root.path, 'ios');
      final DVRgbaImage icon =
          image('ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png');
      expect(icon.get(0, 0), <int>[0x0b, 0x7a, 0x75, 255]);
      expect(icon.get(512, 512), <int>[255, 255, 255, 255]);
    });

    test('macOS: a full-bleed icon is cut to the rounded square, with its margin', () {
      png('assets/icon.png', solid(256, 200, 30, 40));
      pubspec('  pwa:\n    name: Mac App\n');
      file('macos/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json', macIcons);
      dvWriteLauncherIdentity(root.path, 'macos');
      final DVRgbaImage icon =
          image('macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_1024.png');
      expect(icon.width, 1024);
      expect(icon.get(512, 512), <int>[200, 30, 40, 255], reason: 'the art');
      expect(icon.get(2, 2)[3], 0, reason: 'the margin is transparent');
      expect(icon.get(120, 512)[3], 255, reason: 'inside the 824 square');
      expect(icon.get(512, 80)[3], lessThan(255), reason: 'above it is margin (or shadow)');
      expect(icon.get(108, 108)[3], lessThan(128), reason: 'the corner is rounded');
    });

    test('macOS: an icon already shaped (transparent corners) is left as drawn', () {
      final DVRgbaImage shaped = solid(256, 200, 30, 40);
      shaped.set(0, 0, r: 0, g: 0, b: 0, a: 0);
      png('assets/icon.png', shaped);
      pubspec('  pwa:\n    name: Mac App\n');
      file('macos/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json', macIcons);
      dvWriteLauncherIdentity(root.path, 'macos');
      final DVRgbaImage icon =
          image('macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_1024.png');
      expect(icon.get(120, 512)[3], 255);
      expect(icon.get(30, 512)[3], 255, reason: 'not cut to the 824 square');
    });
  });

  group('Linux', () {
    test('hicolor PNGs from 16 to 512, and the SVG when there is one', () {
      png('assets/icon.png', solid(512, 200, 30, 40));
      file('brand/icon.svg', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1 1"/>');
      pubspec('  icon:\n    svg: brand/icon.svg\n');
      final Directory bundle = Directory('${root.path}/bundle')..createSync();
      final DVDesktopWrite result = dvWriteLinuxDesktopFiles(root.path, bundle.path);
      for (final int size in <int>[16, 24, 32, 48, 64, 128, 256, 512]) {
        final String rel = 'share/icons/hicolor/${size}x$size/apps/my_app.png';
        expect(result.written, contains(rel));
        expect(dvPngDecode(File('${bundle.path}/$rel').readAsBytesSync()).width, size);
      }
      expect(result.written, contains('share/icons/hicolor/scalable/apps/my_app.svg'));
      expect(File('${bundle.path}/share/icons/hicolor/scalable/apps/my_app.svg').readAsStringSync(),
          contains('<svg'));
    });
  });

  // Studio's App icon screen shows the icon as each platform shows it, from
  // previews the build draws with the same code that draws the icons.
  group('Studio previews', () {
    test('one preview per platform and shape, each a picture of its stated size', () {
      png('assets/icon.png', solid(64, 200, 30, 40));
      png('brand/fg.png', safeDisc());
      png('brand/mono.png', safeDisc());
      pubspec('  icon:\n    background: "#0b7a75"\n    foreground: brand/fg.png\n'
          '    monochrome: brand/mono.png\n  android:\n    icon:\n      background: "#112233"\n');
      final List<Map<String, Object?>> previews = dvIconPreviews(root.path);
      expect(previews.map((Map<String, Object?> e) => e['id']), containsAll(<String>[
        'android-round', 'android-squircle', 'android-themed', 'android-legacy', 'android-tv',
        'ios', 'macos', 'windows', 'linux', 'web-maskable', 'web-favicon', 'tvos', 'webos', 'tizen',
      ]));
      for (final Map<String, Object?> preview in previews) {
        final DVRgbaImage picture = dvPngDecode(base64.decode(preview['png']! as String));
        expect(<int>[picture.width, picture.height], <Object?>[preview['width'], preview['height']],
            reason: '${preview['id']}');
        expect(preview['platform'], isA<String>());
        expect(preview['shape'], isA<String>());
      }
      DVRgbaImage of(String id) => dvPngDecode(base64.decode(
          previews.firstWhere((Map<String, Object?> e) => e['id'] == id)['png']! as String));
      final DVRgbaImage round = of('android-round');
      expect(round.get(0, 0)[3], 0, reason: 'masked to the circle');
      expect(round.get(64, 64), <int>[255, 255, 255, 255], reason: 'the foreground');
      expect(round.get(64, 4).sublist(0, 3), <int>[0x11, 0x22, 0x33],
          reason: 'Android\'s own background, laid over dartvel.icon');
      expect(of('ios').get(64, 4).sublist(0, 3), <int>[0x0b, 0x7a, 0x75]);
    });

    test('the settings it was drawn from, and which platforms change them', () {
      png('assets/icon.png', solid(64, 200, 30, 40));
      pubspec('  icon:\n    image: assets/icon.png\n    background: "#0b7a75"\n'
          '  android:\n    icon:\n      background: "#112233"\n');
      final Map<String, Object?> config = dvIconPreviewConfig(root.path);
      expect(config['image'], 'assets/icon.png');
      expect(config['background'], '#0b7a75');
      expect(config['overrides'], <String>['android']);
    });

    test('with no icon the previews show the Dartvel logo', () {
      pubspec('  pwa:\n    name: Vault\n');
      expect(dvIconPreviews(root.path), isNotEmpty);
    });
  });

  // Android TV lists an app by a 320x180 banner; a home app's square icon
  // squeezed into one was all Dartvel gave it.
  group('Android TV', () {
    test('a 320x180 banner: the background full width, the icon in the middle', () {
      png('assets/icon.png', solid(64, 200, 30, 40));
      pubspec('  pwa:\n    name: Vault\n    backgroundColor: "#0b7a75"\n');
      expect(dvWriteAndroidTvBanner(root.path), '@drawable/dv_tv_banner');
      final DVRgbaImage banner = image('android/app/src/main/res/drawable-xhdpi/dv_tv_banner.png');
      expect(<int>[banner.width, banner.height], <int>[320, 180]);
      expect(banner.get(4, 90), <int>[0x0b, 0x7a, 0x75, 255]);
      expect(banner.get(160, 90), <int>[200, 30, 40, 255]);
    });

    test('with no icon the banner carries the Dartvel logo', () {
      pubspec('  pwa:\n    name: Vault\n');
      expect(dvWriteAndroidTvBanner(root.path), '@drawable/dv_tv_banner');
    });
  });
}
