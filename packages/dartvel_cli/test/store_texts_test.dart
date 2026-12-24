// The store listing a project keeps in the repository: store/<locale>.arb.
//
// The text a store shows is reviewed like any other text and translated in
// the same format as the app's own strings. What matters here is what fails
// silently: a key spelled wrong is a field that never reaches the store, and
// a description one character over is refused by the store only after the
// bundle has been uploaded.
import 'dart:io';

import 'package:dartvel_cli/src/deploy/store_texts.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Directory project() {
  final Directory root = Directory.systemTemp.createTempSync('dv_listing_');
  addTearDown(() => root.deleteSync(recursive: true));
  return root;
}

void write(Directory root, String name, String json) =>
    File(p.join(root.path, 'store', name))
      ..createSync(recursive: true)
      ..writeAsStringSync(json);

void main() {
  test('each locale file gives that locale its listing and release notes', () {
    final Directory root = project();
    write(root, 'en-US.arb', '''
{
  "@@locale": "en-US",
  "title": "Shopfront",
  "@title": {"description": "The name on the store"},
  "shortDescription": "Order from the shop down the road.",
  "fullDescription": "Everything the shop sells, delivered.",
  "releaseNotes": "Faster checkout."
}''');
    write(root, 'fr_FR.arb', '{"releaseNotes": "Paiement plus rapide."}');

    final DVStoreTexts listings = dvReadStoreTexts(root.path);

    expect(listings.problems, isEmpty);
    expect(listings.byLocale.keys, unorderedEquals(<String>['en-US', 'fr-FR']));
    final DVStoreText english = listings.byLocale['en-US']!;
    expect(english.title, 'Shopfront');
    expect(english.shortDescription, 'Order from the shop down the road.');
    expect(english.fullDescription, 'Everything the shop sells, delivered.');
    expect(english.releaseNotes, 'Faster checkout.');
    // Release notes alone are a release, not a listing: the French listing
    // in the store is left as it is.
    final DVStoreText french = listings.byLocale['fr-FR']!;
    expect(french.hasListing, isFalse);
    expect(french.releaseNotes, 'Paiement plus rapide.');
  });

  test('a project with no store folder has nothing to say and no problem', () {
    final DVStoreTexts listings = dvReadStoreTexts(project().path);
    expect(listings.byLocale, isEmpty);
    expect(listings.problems, isEmpty);
  });

  test('a misspelt key is refused, naming the keys there are', () {
    final Directory root = project();
    write(root, 'en-US.arb', '{"releaseNote": "Faster checkout."}');

    final DVStoreTexts listings = dvReadStoreTexts(root.path);

    // Ignored, it would be release notes that never reach the store.
    expect(listings.problems.join(' '), contains('releaseNote'));
    expect(listings.problems.join(' '), contains('releaseNotes'));
    expect(listings.problems.join(' '), contains('store/en-US.arb'));
  });

  test('text over the store limit is refused before anything is uploaded', () {
    final Directory root = project();
    write(root, 'en-US.arb', '''
{
  "title": "${'a' * 31}",
  "shortDescription": "${'b' * 81}",
  "fullDescription": "${'c' * 4001}",
  "releaseNotes": "${'d' * 501}"
}''');

    final String problems = dvReadStoreTexts(root.path).problems.join('\n');

    expect(problems, contains('title is 31 characters'));
    expect(problems, contains('30'));
    expect(problems, contains('shortDescription is 81 characters'));
    expect(problems, contains('fullDescription is 4001 characters'));
    expect(problems, contains('releaseNotes is 501 characters'));
  });

  test('characters are counted as a person counts them, not as UTF-16', () {
    final Directory root = project();
    // 30 emoji are 60 UTF-16 code units and 30 characters.
    write(root, 'en-US.arb', '{"title": "${'\u{1F6D2}' * 30}"}');
    expect(dvReadStoreTexts(root.path).problems, isEmpty);
  });

  test('a file that is not JSON is named, not skipped', () {
    final Directory root = project();
    write(root, 'de-DE.arb', '{"title": ');
    expect(
      dvReadStoreTexts(root.path).problems.join(' '),
      contains('store/de-DE.arb'),
    );
  });

  test('a file name that is not a language is refused', () {
    final Directory root = project();
    write(root, 'english.arb', '{"title": "Shopfront"}');
    expect(
      dvReadStoreTexts(root.path).problems.join(' '),
      contains('english.arb'),
    );
  });
}
