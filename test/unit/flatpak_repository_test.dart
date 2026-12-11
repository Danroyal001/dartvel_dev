// The Flatpak repository tool (tool/ci/flatpak_repository.dart), its pure parts.
import 'dart:convert';

import 'package:test/test.dart';

import '../../tool/ci/flatpak_repository.dart';

void main() {
  group('repoFileKey', () {
    test('decodes the GPGKey line of a .flatpakrepo file', () {
      final List<int> key = <int>[1, 2, 3, 250, 251];
      final String text = '[Flatpak Repo]\nTitle=Dartvel\nUrl=https://flatpak.dartvel.dev/repo/\nGPGKey=${base64.encode(key)}\n';
      expect(repoFileKey(text), key);
    });

    test('null when the file names no key, so an unsigned remote is never published', () {
      expect(repoFileKey('[Flatpak Repo]\nUrl=https://flatpak.dartvel.dev/repo/\n'), isNull);
    });
  });

  group('repoProblems', () {
    const Set<String> complete = <String>{'config', 'summary', 'summary.sig', 'refs/heads', 'objects'};

    test('a complete repository has none', () {
      expect(repoProblems(complete), isEmpty);
    });

    test('names each missing part', () {
      expect(repoProblems(<String>{'config', 'objects'}), containsAll(<Matcher>[contains('summary'), contains('refs')]));
    });

    test('a repository without a signed summary is refused', () {
      expect(repoProblems(complete.difference(<String>{'summary.sig'})).join(' '), contains('summary.sig'));
    });
  });

  group('repoFileProblems', () {
    final String url = 'https://flatpak.dartvel.dev/repo/';

    test('needs the URL of the served repository and the exported key', () {
      final List<int> key = <int>[9, 9, 9];
      final String good = '[Flatpak Repo]\nUrl=$url\nGPGKey=${base64.encode(key)}\n';
      expect(repoFileProblems(good, expectedUrl: url, publicKey: key), isEmpty);
      expect(repoFileProblems(good.replaceFirst(url, 'https://example.com/'), expectedUrl: url, publicKey: key), isNotEmpty);
      expect(repoFileProblems(good, expectedUrl: url, publicKey: <int>[1]), isNotEmpty);
    });
  });
}
