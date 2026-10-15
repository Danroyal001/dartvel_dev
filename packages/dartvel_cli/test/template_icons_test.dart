import 'dart:io';

import 'package:dartvel_cli/src/build/template_icons.dart';
import 'package:dartvel_cli/src/build/pwa_icons.dart';
import 'package:test/test.dart';

void main() {
  test('build refuses a project without app artwork', () {
    final root = Directory.systemTemp.createTempSync('app_icons_');
    try {
      expect(
        () => dvWriteAppIcons(root.path, {}),
        throwsA(predicate((e) => '$e'.contains('DV-ICON-001'))),
      );
    } finally {
      root.deleteSync(recursive: true);
    }
  });
  test('stock hashes are replaced and custom web artwork survives', () {
    final root = Directory.systemTemp.createTempSync('stock_icons_');
    try {
      final web = Directory('${root.path}/build/web/icons')
        ..createSync(recursive: true);
      File('../../apps/dartvel_preview/web/favicon.png')
          .copySync('${root.path}/build/web/favicon.png');
      File('../../apps/dartvel_preview/web/icons/Icon-192.png')
          .copySync('${web.path}/Icon-192.png');
      final art = DVRgbaImage(1, 1)..set(0, 0, r: 40, g: 90, b: 180);
      File('${root.path}/brand.png').writeAsBytesSync(dvPngEncode(art));
      final custom = dvPngEncode(
        DVRgbaImage(1, 1)..set(0, 0, r: 10, g: 20, b: 30),
      );
      File('${web.path}/custom.png').writeAsBytesSync(custom);
      File('${root.path}/build/web/manifest.json').writeAsStringSync(
        '{"icons":[{"src":"icons/Icon-192.png","sizes":"192x192"},{"src":"icons/custom.png","sizes":"64x64"}]}',
      );
      dvWriteAppIcons(root.path, {'icon': 'brand.png'});
      expect(
        dvPngDecode(File('${web.path}/Icon-192.png').readAsBytesSync())
            .get(50, 50)
            .take(3),
        [40, 90, 180],
      );
      expect(File('${web.path}/custom.png').readAsBytesSync(), custom);
      expect(
        dvPngDecode(
          File('${root.path}/build/web/favicon.png').readAsBytesSync(),
        ).get(0, 0).take(3),
        [40, 90, 180],
      );
    } finally {
      root.deleteSync(recursive: true);
    }
  });
  test('declared app icon produces favicon and every manifest size', () {
    final root = Directory.systemTemp.createTempSync('app_icons_');
    try {
      final image = DVRgbaImage(2, 2);
      for (var y = 0; y < 2; y++) {
        for (var x = 0; x < 2; x++) {
          image.set(x, y, r: 200, g: 20, b: 30);
        }
      }
      File('${root.path}/brand.png').writeAsBytesSync(dvPngEncode(image));
      Directory('${root.path}/build/web').createSync(recursive: true);
      File('${root.path}/build/web/manifest.json').writeAsStringSync(
        '{"icons":[{"src":"icons/custom.png","sizes":"48x48"}]}',
      );
      dvWriteAppIcons(root.path, {'icon': 'brand.png'});
      final favicon = dvPngDecode(
        File('${root.path}/build/web/favicon.png').readAsBytesSync(),
      );
      expect(favicon.width, 32);
      expect(favicon.get(0, 0).take(3), [200, 20, 30]);
      expect(
        dvPngDecode(
          File('${root.path}/build/web/icons/custom.png').readAsBytesSync(),
        ).width,
        48,
      );
    } finally {
      root.deleteSync(recursive: true);
    }
  });
}

// Flutter's template bytes are committed in the preview app as realistic input.
