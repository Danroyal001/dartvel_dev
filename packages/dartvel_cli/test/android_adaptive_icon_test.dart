import 'dart:io';

import 'package:dartvel_cli/src/build/launcher_identity.dart';
import 'package:dartvel_cli/src/build/pwa_icons.dart';
import 'package:test/test.dart';

/// Android 8+ draws an app's icon from an `<adaptive-icon>`: a full-bleed
/// background layer and a foreground layer, 108dp each, which the launcher
/// masks to its own shape. With only a legacy `ic_launcher.png` a launcher
/// that masks to a circle (Samsung One UI) shrinks the picture onto a white
/// plate, so an icon that should fill the circle shows as a small tile.
void main() {
  late Directory root;
  late String res;

  const Map<String, int> layerSizes = <String, int>{
    'mdpi': 108, 'hdpi': 162, 'xhdpi': 216, 'xxhdpi': 324, 'xxxhdpi': 432,
  };

  DVRgbaImage solid(int size, int r, int g, int b, {int a = 255}) {
    final DVRgbaImage image = DVRgbaImage(size, size);
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        image.set(x, y, r: r, g: g, b: b, a: a);
      }
    }
    return image;
  }

  void png(String rel, DVRgbaImage image) => File('${root.path}/$rel')
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(dvPngEncode(image));

  void pubspec(String dartvel) => File('${root.path}/pubspec.yaml')
      .writeAsStringSync('name: my_app\ndartvel:\n$dartvel');

  String read(String rel) => File('$res/$rel').readAsStringSync();
  DVRgbaImage image(String rel) => dvPngDecode(File('$res/$rel').readAsBytesSync());

  setUp(() {
    root = Directory.systemTemp.createTempSync('dv_adaptive_');
    res = '${root.path}/android/app/src/main/res';
    Directory('${root.path}/android/app/src/main').createSync(recursive: true);
    File('${root.path}/android/app/src/main/AndroidManifest.xml').writeAsStringSync(
        '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <application android:label="my_app" android:icon="@mipmap/ic_launcher">\n'
        '    </application>\n</manifest>\n');
    png('assets/icon.png', solid(256, 200, 30, 40));
  });

  tearDown(() => root.deleteSync(recursive: true));

  test('the PWA icon becomes an adaptive icon, round and square', () {
    pubspec('  pwa:\n    name: Vault\n    backgroundColor: "#123456"\n');
    dvWriteAndroidLauncher(root.path);
    for (final String name in <String>['ic_launcher.xml', 'ic_launcher_round.xml']) {
      final String xml = read('mipmap-anydpi-v26/$name');
      expect(xml, contains('<adaptive-icon'), reason: name);
      expect(xml, contains('<background android:drawable="@color/ic_launcher_background"'),
          reason: name);
      expect(xml, contains('<foreground android:drawable="@mipmap/ic_launcher_foreground"'),
          reason: name);
    }
    expect(read('values/ic_launcher_background.xml'),
        contains('<color name="ic_launcher_background">#FF123456</color>'));
  });

  test('the foreground is the icon inside the safe zone, transparent around it', () {
    pubspec('  pwa:\n    name: Vault\n');
    dvWriteAndroidLauncher(root.path);
    layerSizes.forEach((String density, int size) {
      final DVRgbaImage layer = image('mipmap-$density/ic_launcher_foreground.png');
      expect(layer.width, size, reason: density);
      expect(layer.height, size, reason: density);
      expect(layer.get(size ~/ 2, size ~/ 2), <int>[200, 30, 40, 255],
          reason: 'the artwork at the centre ($density)');
      expect(layer.get(0, 0)[3], 0, reason: 'the corner is transparent ($density)');
      // The art spans the 66dp safe zone of the 108dp layer: 21dp in from each edge.
      final int inset = (size * 21 / 108).round();
      expect(layer.get(inset - 2, size ~/ 2)[3], 0,
          reason: 'just outside the safe zone ($density)');
      expect(layer.get(inset + 2, size ~/ 2)[3], 255,
          reason: 'just inside the safe zone ($density)');
    });
  });

  test('older Android keeps its legacy launcher icons', () {
    pubspec('  pwa:\n    name: Vault\n');
    dvWriteAndroidLauncher(root.path);
    expect(image('mipmap-xxxhdpi/ic_launcher.png').width, 192);
    expect(image('mipmap-mdpi/ic_launcher.png').width, 48);
  });

  test('the background falls back to the theme colour, then white', () {
    pubspec('  pwa:\n    name: Vault\n    themeColor: "#00ff00"\n');
    dvWriteAndroidLauncher(root.path);
    expect(read('values/ic_launcher_background.xml'), contains('#FF00FF00'));

    pubspec('  pwa:\n    name: Vault\n');
    dvWriteAndroidLauncher(root.path);
    expect(read('values/ic_launcher_background.xml'), contains('#FFFFFFFF'));
  });

  test('dartvel.android.icon.background wins over the PWA colours', () {
    pubspec('  pwa:\n    name: Vault\n    backgroundColor: "#123456"\n'
        '  android:\n    icon:\n      background: "#abcdef"\n');
    dvWriteAndroidLauncher(root.path);
    expect(read('values/ic_launcher_background.xml'), contains('#FFABCDEF'));
  });

  test('a background image is a full-bleed layer at every density', () {
    png('assets/bg.png', solid(64, 0, 128, 128));
    pubspec('  pwa:\n    name: Vault\n'
        '  android:\n    icon:\n      background: assets/bg.png\n');
    dvWriteAndroidLauncher(root.path);
    expect(read('mipmap-anydpi-v26/ic_launcher.xml'),
        contains('<background android:drawable="@mipmap/ic_launcher_background"'));
    layerSizes.forEach((String density, int size) {
      final DVRgbaImage layer = image('mipmap-$density/ic_launcher_background.png');
      expect(layer.width, size, reason: density);
      expect(layer.get(0, 0), <int>[0, 128, 128, 255], reason: 'full bleed ($density)');
    });
    expect(File('$res/values/ic_launcher_background.xml').existsSync(), isFalse,
        reason: 'no stale colour beside the image');
  });

  test('a foreground image is the whole layer, already placed by the app', () {
    // A foreground drawn for the 108dp layer: art in the middle, a marker at the edge.
    final DVRgbaImage foreground = solid(108, 0, 0, 0, a: 0);
    for (var y = 40; y < 68; y++) {
      for (var x = 40; x < 68; x++) {
        foreground.set(x, y, r: 255, g: 255, b: 255);
      }
    }
    foreground.set(0, 54, r: 9, g: 9, b: 9);
    png('assets/fg.png', foreground);
    pubspec('  pwa:\n    name: Vault\n'
        '  android:\n    icon:\n      foreground: assets/fg.png\n      background: "#0b7a75"\n');
    dvWriteAndroidLauncher(root.path);
    final DVRgbaImage layer = image('mipmap-mdpi/ic_launcher_foreground.png');
    expect(layer.get(0, 54), <int>[9, 9, 9, 255], reason: 'not shrunk into the safe zone again');
    expect(layer.get(54, 54), <int>[255, 255, 255, 255]);
    expect(read('values/ic_launcher_background.xml'), contains('#FF0B7A75'));
  });

  test('a separate foreground also gives Android 13 a themed (monochrome) icon', () {
    final DVRgbaImage foreground = solid(108, 0, 0, 0, a: 0);
    for (var y = 40; y < 68; y++) {
      for (var x = 40; x < 68; x++) {
        foreground.set(x, y, r: 10, g: 120, b: 200);
      }
    }
    png('assets/fg.png', foreground);
    pubspec('  pwa:\n    name: Vault\n'
        '  android:\n    icon:\n      foreground: assets/fg.png\n');
    dvWriteAndroidLauncher(root.path);
    expect(read('mipmap-anydpi-v26/ic_launcher.xml'),
        contains('<monochrome android:drawable="@mipmap/ic_launcher_monochrome"'));
    final DVRgbaImage mono = image('mipmap-mdpi/ic_launcher_monochrome.png');
    expect(mono.get(54, 54), <int>[255, 255, 255, 255], reason: 'the shape, in one colour');
    expect(mono.get(5, 5)[3], 0, reason: 'transparent where the foreground is');
  });

  test('an icon only from dartvel.pwa gets no monochrome blob', () {
    pubspec('  pwa:\n    name: Vault\n');
    dvWriteAndroidLauncher(root.path);
    expect(read('mipmap-anydpi-v26/ic_launcher.xml'), isNot(contains('monochrome')));
    expect(File('$res/mipmap-mdpi/ic_launcher_monochrome.png').existsSync(), isFalse);
  });

  test('a foreground and background alone, with no PWA icon, still make every icon', () {
    File('${root.path}/assets/icon.png').deleteSync();
    final DVRgbaImage foreground = solid(108, 0, 0, 0, a: 0);
    for (var y = 40; y < 68; y++) {
      for (var x = 40; x < 68; x++) {
        foreground.set(x, y, r: 255, g: 255, b: 255);
      }
    }
    png('assets/fg.png', foreground);
    pubspec('  android:\n    icon:\n      foreground: assets/fg.png\n      background: "#000000"\n');
    dvWriteAndroidLauncher(root.path);
    expect(read('mipmap-anydpi-v26/ic_launcher.xml'), contains('<adaptive-icon'));
    final DVRgbaImage legacy = image('mipmap-xxxhdpi/ic_launcher.png');
    expect(legacy.width, 192);
    expect(legacy.get(96, 96), <int>[255, 255, 255, 255], reason: 'foreground');
    expect(legacy.get(2, 2), <int>[0, 0, 0, 255], reason: 'over the background');
  });

  test('a named layer that does not exist is an error, not a silent fallback', () {
    pubspec('  pwa:\n    name: Vault\n'
        '  android:\n    icon:\n      foreground: assets/missing.png\n');
    expect(() => dvWriteAndroidLauncher(root.path), throwsA(isA<DVPngError>()));
  });

  test('with no icon configured the adaptive icon is the Dartvel logo', () {
    File('${root.path}/assets/icon.png').deleteSync();
    pubspec('  pwa:\n    name: Vault\n');
    dvWriteAndroidLauncher(root.path);
    expect(File('$res/mipmap-anydpi-v26/ic_launcher.xml').existsSync(), isTrue);
    expect(File('$res/mipmap-xxxhdpi/ic_launcher_background.png').existsSync(), isTrue,
        reason: 'the brand gradient behind the white D');
  });
}
