// A Dartvel site has a sitemap, a canonical address and a link-preview picture
// without being told to.
//
// Dor Xtra, 1 Dec 2026: the project declared prodBackendHost
// https://dorxtra.com and a PWA icon, but no dartvel.seo.siteUrl or image. The
// build skipped the sitemap (404), wrote no og:url, and WhatsApp unfurled the
// link as bare text. Everything needed was already in the pubspec.
import 'dart:io';

import 'package:dartvel_cli/src/config/dartvel_config.dart';
import 'package:dartvel_cli/src/config/dartvel_section.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Map<Object?, Object?> sectionFor(String dartvel) {
  final Directory root = Directory.systemTemp.createTempSync('dv_seo_defaults_');
  addTearDown(() => root.deleteSync(recursive: true));
  File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('name: app\ndartvel:\n$dartvel');
  return dvDartvelSection(root.path).values;
}

Map<Object?, Object?> seoOf(Map<Object?, Object?> section) => (section['seo'] as Map).cast<Object?, Object?>();

void main() {
  test('the configuration the route generator loads carries the same defaults', () async {
    final Directory root = Directory.systemTemp.createTempSync('dv_seo_load_');
    addTearDown(() => root.deleteSync(recursive: true));
    File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('name: app\ndartvel:\n  prodBackendHost: https://dorxtra.com\n');
    final DartvelConfig config = await DartvelConfig.load(root);
    expect((config.raw['seo'] as Map)['siteUrl'], 'https://dorxtra.com');
    expect((config.raw['seo'] as Map)['image'], 'icons/Icon-512.png');
  });

  test('the site address defaults to the production address', () {
    final section = sectionFor('  prodBackendHost: https://dorxtra.com\n  seo:\n    siteName: Dor Xtra\n');
    expect(seoOf(section)['siteUrl'], 'https://dorxtra.com');
    expect(seoOf(section)['siteName'], 'Dor Xtra');
  });

  test('a trailing slash on the production address is not carried into every URL', () {
    final section = sectionFor('  prodBackendHost: https://dorxtra.com/\n');
    expect(seoOf(section)['siteUrl'], 'https://dorxtra.com');
  });

  test('a declared site address wins', () {
    final section = sectionFor('  prodBackendHost: https://api.example.com\n  seo:\n    siteUrl: https://example.com\n');
    expect(seoOf(section)['siteUrl'], 'https://example.com');
  });

  test('no address is invented from a local or plain-http host', () {
    expect(seoOf(sectionFor('  prodBackendHost: http://127.0.0.1:8080\n'))['siteUrl'], isNull);
    expect(seoOf(sectionFor('  prodBackendHost: http://localhost\n'))['siteUrl'], isNull);
  });

  test('the preview picture defaults to the app icon', () {
    final section = sectionFor('  prodBackendHost: https://dorxtra.com\n');
    expect(seoOf(section)['image'], 'icons/Icon-512.png');
  });

  test('a declared preview picture wins, under either name', () {
    expect(seoOf(sectionFor('  seo:\n    image: assets/og.png\n'))['image'], 'assets/og.png');
    expect(seoOf(sectionFor('  seo:\n    defaultImage: assets/og.png\n'))['image'], isNull,
        reason: 'defaultImage is read where it is written; no second default beside it');
  });
}

// The route generator reads the project through DartvelConfig.load, not
// dvDartvelSection, and so never saw the defaults: dorxtra.com had a
// sitemap.xml but no readable /sitemap page (owner, 1 Dec 2026: "this issue
// shouldn't exist").