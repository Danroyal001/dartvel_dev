/// The store listing a project keeps beside its code: `store/<locale>.arb`.
///
/// ```json
/// {
///   "title": "Shopfront",
///   "shortDescription": "Order from the shop down the road.",
///   "fullDescription": "Everything the shop sells, delivered.",
///   "releaseNotes": "Faster checkout."
/// }
/// ```
///
/// ARB because it is the format the app's own strings are translated in, so
/// a translator gets one more file of the kind they already handle, and the
/// text a store shows is reviewed in a pull request like any other text.
/// Every key is optional: a file with only `releaseNotes` says what is new in
/// this release and leaves that language's listing as the Console has it.
///
/// What is checked here is what would otherwise fail late or not at all: a
/// misspelt key is a field that never reaches the store, and text over a
/// store's limit is refused by the store after the bundle has uploaded.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// One language's text for a store.
class DVStoreText {
  const DVStoreText({
    this.title,
    this.shortDescription,
    this.fullDescription,
    this.releaseNotes,
  });

  final String? title;
  final String? shortDescription;
  final String? fullDescription;

  /// What is new in this release.
  final String? releaseNotes;

  /// Whether there is listing text, as opposed to release notes alone.
  bool get hasListing =>
      title != null || shortDescription != null || fullDescription != null;
}

/// Every language's listing, and what is wrong with the files.
class DVStoreTexts {
  const DVStoreTexts(this.byLocale, this.problems);

  /// Keyed by BCP-47 tag as the stores spell it: `en-US`, `fr-FR`.
  final Map<String, DVStoreText> byLocale;
  final List<String> problems;
}

/// The keys a listing file may hold, with Google Play's limit in characters
/// (support.google.com/googleplay/android-developer/answer/9859152 for the
/// listing, answer/9859348 for release notes).
const Map<String, int> dvStoreTextLimits = <String, int>{
  'title': 30,
  'shortDescription': 80,
  'fullDescription': 4000,
  'releaseNotes': 500,
};

final RegExp _language = RegExp(r'^[a-z]{2,3}([-_][A-Za-z0-9]{2,4})?$');

/// Reads `store/*.arb` under [root].
DVStoreTexts dvReadStoreTexts(String root) {
  final Directory folder = Directory(p.join(root, 'store'));
  final Map<String, DVStoreText> byLocale = <String, DVStoreText>{};
  final List<String> problems = <String>[];
  if (!folder.existsSync()) return DVStoreTexts(byLocale, problems);

  final List<File> files =
      folder
          .listSync()
          .whereType<File>()
          .where((File file) => file.path.endsWith('.arb'))
          .toList()
        ..sort((File a, File b) => a.path.compareTo(b.path));

  for (final File file in files) {
    final String name = p.basenameWithoutExtension(file.path);
    final String shown = 'store/${p.basename(file.path)}';
    if (!_language.hasMatch(name)) {
      problems.add(
        '$shown is not named for a language. Name it for the '
        'language it is written in, such as store/en-US.arb.',
      );
      continue;
    }
    final String locale = name.replaceAll('_', '-');

    final Object? decoded;
    try {
      decoded = jsonDecode(file.readAsStringSync());
    } on FormatException catch (error) {
      problems.add('$shown is not valid JSON: ${error.message}.');
      continue;
    }
    if (decoded is! Map<String, Object?>) {
      problems.add('$shown must be a JSON object of texts.');
      continue;
    }

    final Map<String, String> texts = <String, String>{};
    for (final MapEntry<String, Object?> entry in decoded.entries) {
      // ARB's own metadata: @@locale, and @key descriptions for translators.
      if (entry.key.startsWith('@')) continue;
      final int? limit = dvStoreTextLimits[entry.key];
      if (limit == null) {
        problems.add(
          '$shown has "${entry.key}", which is not a store text. '
          'The texts are ${dvStoreTextLimits.keys.join(', ')}.',
        );
        continue;
      }
      final Object? value = entry.value;
      if (value is! String) {
        problems.add('$shown: ${entry.key} must be text.');
        continue;
      }
      final int length = value.runes.length;
      if (length > limit) {
        problems.add(
          '$shown: ${entry.key} is $length characters, and the '
          'store takes at most $limit.',
        );
        continue;
      }
      texts[entry.key] = value;
    }
    byLocale[locale] = DVStoreText(
      title: texts['title'],
      shortDescription: texts['shortDescription'],
      fullDescription: texts['fullDescription'],
      releaseNotes: texts['releaseNotes'],
    );
  }
  return DVStoreTexts(byLocale, problems);
}
