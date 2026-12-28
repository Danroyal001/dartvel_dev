// dartvel.redirects is read once, by one parser, into one type, and the server
// answers from what that type wrote. The build carried its own parser and its
// own class of the same two fields beside core's reader, so a field added to
// one side had nowhere to go on the other.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  test('what the parser accepts is what the server answers', () {
    final List<String> problems = <String>[];
    final Map<String, DVConfiguredRedirect> parsed = dvParseRedirects(<String, Object?>{
      '/downloads': '/downloads/',
      '/botm': <String, Object?>{'to': '/book-of-the-month/', 'status': 302},
      '/away': 'https://example.org/x',
    }, problems);
    expect(problems, isEmpty);

    final Map<String, Object?> manifest = <String, Object?>{
      for (final MapEntry<String, DVConfiguredRedirect> entry in parsed.entries) entry.key: entry.value.toJson(),
    };
    for (final MapEntry<String, DVConfiguredRedirect> entry in parsed.entries) {
      final DVConfiguredRedirect? answered = dvConfiguredRedirect(manifest, entry.key);
      expect(answered?.to, entry.value.to, reason: entry.key);
      expect(answered?.status, entry.value.status, reason: entry.key);
    }
    expect(dvConfiguredRedirect(manifest, '/botm')!.status, 302);
    expect(dvConfiguredRedirect(manifest, '/downloads')!.status, 301);
  });

  test('a declaration it cannot honour is reported and left out', () {
    final List<String> problems = <String>[];
    final Map<String, DVConfiguredRedirect> parsed = dvParseRedirects(<String, Object?>{
      'nope': '/x',
      '/loop': '/loop',
      '/bad-status': <String, Object?>{'to': '/x', 'status': 200},
      '/no-target': 42,
      '/ftp': 'ftp://example.org/',
    }, problems);
    expect(parsed, isEmpty);
    expect(problems, hasLength(5));
    expect(dvParseRedirects('not a map', problems = <String>[]), isEmpty);
    expect(problems, hasLength(1));
  });
}
