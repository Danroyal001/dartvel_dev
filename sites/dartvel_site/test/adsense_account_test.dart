// dartvel.dev belongs to AdSense publisher pub-9803939692747098: /ads.txt
// authorises Google to sell its ad space, and every page's head carries the
// account meta tag AdSense reads to confirm the site is ours.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

const String publisherId = 'pub-9803939692747098';

void main() {
  test('ads.txt names our AdSense publisher as a direct seller', () {
    final File adsTxt = File('web/ads.txt');
    expect(adsTxt.existsSync(), isTrue, reason: 'web/ads.txt is served at /ads.txt');
    expect(adsTxt.readAsLinesSync(), contains('google.com, $publisherId, DIRECT, f08c47fec0942fa0'));
  });

  test('every page head carries the AdSense account meta tag', () {
    final YamlMap pubspec = loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
    final YamlMap web = (pubspec['dartvel'] as YamlMap)['web'] as YamlMap;
    final YamlList head = (web['document'] as YamlMap)['head'] as YamlList;
    final List<String> snippets = <String>[for (final Object? entry in head) '${(entry as YamlMap)['html']}'];
    expect(snippets, contains('<meta name="google-adsense-account" content="ca-$publisherId">'));
  });
}
