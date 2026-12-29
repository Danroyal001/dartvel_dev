// Every web-server build resizes the pictures uploaded through Studio's
// Media library, configured or not: its binary keeps them, and a phone should
// not download the 4000-pixel original a person uploaded. A static web build
// has no server and no Media library, so it has none.
import 'dart:io';

import 'package:dartvel_cli/src/build/image_variants_build.dart';
import 'package:dartvel_cli/src/build/web_server.dart';
import 'package:dartvel_core/dartvel.dart' show DVImageVariants;
import 'package:dartvel_shelf/src/image_endpoint.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('a web-server build with nothing configured resizes Media uploads', () {
    final DVImageVariants built = dvBuildImageVariants(
      declared: const DVImageVariants(),
      assetWidths: const <String, int>{},
      platform: 'web-server',
    );
    expect(built.media, isTrue);
    expect(built.isActive, isTrue);
    // ...and nothing else: the application's own images are fetched as they are.
    expect(built.endpoint, isFalse);
  });

  test('a static web build and a native one have no Media uploads to resize', () {
    for (final String platform in <String>['web', 'android', 'linux']) {
      expect(
        dvBuildImageVariants(declared: const DVImageVariants(), assetWidths: const <String, int>{}, platform: platform).media,
        isFalse,
        reason: platform,
      );
    }
  });

  test('declared hosts and asset widths are kept as they were', () {
    final DVImageVariants built = dvBuildImageVariants(
      declared: const DVImageVariants(widths: <int>[320, 640], remoteHosts: <String>['cdn.example.com']),
      assetWidths: const <String, int>{'assets/assets/hero.png': 1000},
      platform: 'web-server',
    );
    expect(built.widths, <int>[320, 640]);
    expect(built.endpoint, isTrue);
    expect(built.assetWidths, <String, int>{'assets/assets/hero.png': 1000});
  });

  test('the server reads that it resizes Media uploads', () {
    final Directory web = Directory.systemTemp.createTempSync('dv_media_manifest_');
    addTearDown(() => web.deleteSync(recursive: true));
    File(p.join(web.path, 'dartvel_routes.json')).writeAsStringSync(dvWebServerManifest(
      routes: const <String>['/'],
      titles: const <String, String>{},
      text: const <String, List<String>>{},
      siteUrl: null,
      images: const DVImageVariants(media: true),
    ));
    expect(dvImageVariantsFor(web.path).media, isTrue);
  });
}
