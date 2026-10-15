import 'dart:io';

import 'package:dartvel_cli/src/build/template_icons.dart';
import 'package:dartvel_cli/src/build/pwa_icons.dart';
import 'package:test/test.dart';

void main() {
  test('maskable icons keep artwork inside the launcher safe zone', () {
    final root = Directory.systemTemp.createTempSync('maskable_');
    try {
      final art = DVRgbaImage(1, 1)..set(0, 0, r: 200, g: 20, b: 30);
      File('${root.path}/icon.png').writeAsBytesSync(dvPngEncode(art));
      Directory('${root.path}/build/web').createSync(recursive: true);
      File('${root.path}/build/web/manifest.json').writeAsStringSync(
        '{"icons":[{"src":"icons/mask.png","sizes":"100x100","purpose":"maskable"}]}',
      );
      dvWriteAppIcons(root.path, {
        'icon': 'icon.png',
        'pwa': {'backgroundColor': '#FFFFFF'},
      });
      final icon = dvPngDecode(
        File('${root.path}/build/web/icons/mask.png').readAsBytesSync(),
      );
      expect(icon.get(0, 0), [255, 255, 255, 255]);
      expect(icon.get(50, 50), [200, 20, 30, 255]);
    } finally {
      root.deleteSync(recursive: true);
    }
  });
}
