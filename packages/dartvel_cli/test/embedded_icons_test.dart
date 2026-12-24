import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/build/embedded_icons.dart';
import 'package:dartvel_cli/src/build/pwa_icons.dart';
import 'package:test/test.dart';

/// The vendor embedders scaffold their platform folder with the vendor's own
/// placeholder (Flutter's logo on webOS and Tizen, no images at all in the
/// tvOS brand assets), and nothing put the app's icon there.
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

  void file(String rel, String text) => File('${root.path}/$rel')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);

  DVRgbaImage image(String rel) => dvPngDecode(File('${root.path}/$rel').readAsBytesSync());

  setUp(() {
    root = Directory.systemTemp.createTempSync('dv_embedded_icons_');
    File('${root.path}/assets/icon.png')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(dvPngEncode(solid(64, 200, 30, 40)));
    file('pubspec.yaml', 'name: my_app\ndartvel:\n  pwa:\n    name: Vault Keeper\n'
        '    shortName: Vault\n    backgroundColor: "#0b7a75"\n');
  });

  tearDown(() => root.deleteSync(recursive: true));

  group('tvOS', () {
    const String brand = 'tvos/Runner/Assets.xcassets/AppIcon.brandassets';

    String imageset(String name) => jsonEncode(<String, Object?>{
          'images': <Object?>[
            <String, String>{'idiom': 'tv', 'filename': '$name.png', 'scale': '1x'},
            <String, String>{'idiom': 'tv', 'filename': '$name@2x.png', 'scale': '2x'},
          ],
        });

    setUp(() {
      // The brand assets flutter-tvos scaffolds: Contents.json files that name
      // images it does not ship.
      file('$brand/Contents.json', jsonEncode(<String, Object?>{
        'assets': <Object?>[
          <String, String>{'filename': 'App Icon - Large.imagestack', 'role': 'primary-app-icon', 'size': '1280x768'},
          <String, String>{'filename': 'App Icon - Small.imagestack', 'role': 'primary-app-icon', 'size': '400x240'},
          <String, String>{'filename': 'Top Shelf Image Wide.imageset', 'role': 'top-shelf-image-wide', 'size': '2320x720'},
          <String, String>{'filename': 'Top Shelf Image.imageset', 'role': 'top-shelf-image', 'size': '1920x720'},
        ],
      }));
      for (final String stack in <String>['Large', 'Small']) {
        file('$brand/App Icon - $stack.imagestack/Contents.json', jsonEncode(<String, Object?>{
          'layers': <Object?>[
            <String, String>{'filename': 'Front.imagestacklayer'},
            <String, String>{'filename': 'Middle.imagestacklayer'},
            <String, String>{'filename': 'Back.imagestacklayer'},
          ],
        }));
        for (final String layer in <String>['Front', 'Middle', 'Back']) {
          file('$brand/App Icon - $stack.imagestack/$layer.imagestacklayer/Content.imageset/Contents.json',
              imageset('${stack.toLowerCase()}_${layer.toLowerCase()}'));
        }
      }
      file('$brand/Top Shelf Image.imageset/Contents.json', imageset('top_shelf'));
      file('$brand/Top Shelf Image Wide.imageset/Contents.json', imageset('top_shelf_wide'));
    });

    test('the layered app icon: an opaque back, the icon on the front, every size', () {
      dvWriteEmbeddedIcons(root.path, 'tvos');
      const String small = '$brand/App Icon - Small.imagestack';
      final DVRgbaImage back = image('$small/Back.imagestacklayer/Content.imageset/small_back.png');
      expect(<int>[back.width, back.height], <int>[400, 240]);
      expect(back.get(0, 0), <int>[0x0b, 0x7a, 0x75, 255], reason: 'the back layer is opaque');
      final DVRgbaImage front = image('$small/Front.imagestacklayer/Content.imageset/small_front@2x.png');
      expect(<int>[front.width, front.height], <int>[800, 480]);
      expect(front.get(400, 240), <int>[200, 30, 40, 255], reason: 'the icon in the middle');
      expect(front.get(0, 0)[3], 0, reason: 'the front is transparent around it');
      final DVRgbaImage middle = image('$small/Middle.imagestacklayer/Content.imageset/small_middle.png');
      expect(middle.get(200, 120)[3], 0, reason: 'nothing between them');
      final DVRgbaImage large =
          image('$brand/App Icon - Large.imagestack/Back.imagestacklayer/Content.imageset/large_back.png');
      expect(<int>[large.width, large.height], <int>[1280, 768]);
    });

    test('the top shelf images: the background with the icon, opaque', () {
      dvWriteEmbeddedIcons(root.path, 'tvos');
      final DVRgbaImage shelf = image('$brand/Top Shelf Image.imageset/top_shelf.png');
      expect(<int>[shelf.width, shelf.height], <int>[1920, 720]);
      expect(shelf.get(5, 5), <int>[0x0b, 0x7a, 0x75, 255]);
      expect(shelf.get(960, 360), <int>[200, 30, 40, 255]);
      final DVRgbaImage wide = image('$brand/Top Shelf Image Wide.imageset/top_shelf_wide@2x.png');
      expect(<int>[wide.width, wide.height], <int>[4640, 1440]);
    });
  });

  group('webOS', () {
    setUp(() => file('webos/meta/appinfo.json', '{\n    "id": "com.flutter.app.my_app",\n'
        '    "title": "Flutter my_app app",\n    "icon": "icon.png",\n'
        '    "iconColor": "#ffffff",\n    "largeIcon": "icon.png",\n    "visible": true\n}\n'));

    test('icon 80x80 and largeIcon 130x130, named in appinfo.json with the app\'s name and colour', () {
      dvWriteEmbeddedIcons(root.path, 'webos');
      expect(<int>[image('webos/meta/icon.png').width, image('webos/meta/icon.png').height], <int>[80, 80]);
      expect(image('webos/meta/largeIcon.png').width, 130);
      expect(image('webos/meta/icon.png').get(40, 40), <int>[200, 30, 40, 255]);
      final Map<String, Object?> info = (jsonDecode(
              File('${root.path}/webos/meta/appinfo.json').readAsStringSync()) as Map)
          .cast<String, Object?>();
      expect(info['icon'], 'icon.png');
      expect(info['largeIcon'], 'largeIcon.png');
      expect(info['iconColor'], '#0b7a75');
      expect(info['title'], 'Vault');
      expect(info['id'], 'com.flutter.app.my_app', reason: 'everything else kept');
      expect(info['visible'], true);
    });
  });

  group('Tizen', () {
    const String manifest = '<?xml version="1.0" encoding="utf-8"?>\n'
        '<manifest package="com.example.my_app" version="1.0.0" api-version="6.0">\n'
        '    <ui-application appid="com.example.my_app" exec="Runner" type="dotnet">\n'
        '        <label>my_app</label>\n'
        '        <icon>ic_launcher.png</icon>\n'
        '    </ui-application>\n</manifest>\n';

    test('the launcher icon the manifest names, at 512', () {
      file('tizen/tizen-manifest.xml', manifest);
      dvWriteEmbeddedIcons(root.path, 'tizen');
      final DVRgbaImage icon = image('tizen/shared/res/ic_launcher.png');
      expect(<int>[icon.width, icon.height], <int>[512, 512]);
      expect(icon.get(256, 256), <int>[200, 30, 40, 255]);
    });

    test('a TV build gets the 512x423 icon Samsung TVs ask for', () {
      file('tizen/tizen-manifest.xml', manifest);
      dvWriteEmbeddedIcons(root.path, 'tizen', deviceProfile: 'tv');
      final DVRgbaImage icon = image('tizen/shared/res/ic_launcher.png');
      expect(<int>[icon.width, icon.height], <int>[512, 423]);
      expect(icon.get(2, 2), <int>[0x0b, 0x7a, 0x75, 255]);
      expect(icon.get(256, 211), <int>[200, 30, 40, 255]);
    });

    test('a manifest with no icon gets one named', () {
      file('tizen/tizen-manifest.xml', manifest.replaceFirst('        <icon>ic_launcher.png</icon>\n', ''));
      dvWriteEmbeddedIcons(root.path, 'tizen');
      expect(File('${root.path}/tizen/tizen-manifest.xml').readAsStringSync(),
          contains('<icon>ic_launcher.png</icon>'));
    });
  });

  test('with no icon, the scaffold is left as the vendor wrote it', () {
    File('${root.path}/assets/icon.png').deleteSync();
    file('tizen/tizen-manifest.xml', '<manifest><ui-application><icon>ic_launcher.png</icon>'
        '</ui-application></manifest>');
    expect(dvWriteEmbeddedIcons(root.path, 'tizen'), isEmpty);
    expect(File('${root.path}/tizen/shared/res/ic_launcher.png').existsSync(), isFalse);
  });
}
