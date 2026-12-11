// Field shapes a real app (the Dartvel store) hit on 3.47.20.
//
// - An enum field went into toJson as the enum object, so jsonEncode threw
//   and a function answer holding the model was a 500; fromJson cast the
//   decoded string `as Mood` and threw on the way back.
// - A List of an enum or of a model stopped generation: the test factory had
//   no default for it.
import 'dart:io';

import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _model = '''
import 'package:dartvel_core/dartvel.dart';

enum ListingState { draft, live, suspended }

@DVModel()
class _Screenshot {
  final String id;
  final String url;

  const _Screenshot({required this.id, required this.url});
}

@DVModel()
class _Listing {
  final String id;
  final String title;
  final ListingState state;
  final ListingState? previousState;
  final List<ListingState> history;
  final List<Screenshot> screenshots;
  final Map<String, ListingState> byChannel;
  final List<String> tags;
  final Map<String, Screenshot>? latestByChannel;
  final List<String>? labels;
  final Screenshot? cover;
  @DVModel.embedded()
  final Screenshot? banner;

  const _Listing({
    required this.id,
    required this.title,
    this.state = ListingState.draft,
    this.previousState,
    this.history = const <ListingState>[],
    this.screenshots = const <Screenshot>[],
    this.byChannel = const <String, ListingState>{},
    this.tags = const <String>[],
    this.latestByChannel,
    this.labels,
    this.cover,
    this.banner,
  });
}
''';

Future<String> generate(String source) async {
  final root = await Directory.systemTemp.createTemp('dartvel_wire_shapes_');
  try {
    Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
    Directory(p.join(root.path, 'lib', 'dartvel_client'))
        .createSync(recursive: true);
    File(p.join(root.path, 'lib', 'models', 'model.dart'))
        .writeAsStringSync(source);
    await ModelGenerator.generate(
      root: root.path,
      pkgName: 'wire_app',
      buildId: 'test-build',
    );
    final File server = File(p.join(root.path, 'lib', 'dartvel_client', 'models_server.g.dart'));
    // save() and _fromRow live in the server half when there is one.
    return File(p.join(root.path, 'lib', 'dartvel_client', 'models.g.dart')).readAsStringSync() +
        (server.existsSync() ? server.readAsStringSync() : '');
  } finally {
    root.deleteSync(recursive: true);
  }
}

/// The body of [member] inside Listing's generated extension (Screenshot,
/// declared first, has members of the same names).
String bodyOf(String generated, String member) {
  final scope = generated.indexOf('extension ListingDartvelExtension');
  final start = member.startsWith('static Listing')
      ? generated.indexOf(member)
      : generated.indexOf(member, scope);
  expect(start, greaterThan(-1), reason: 'no $member was generated');
  final end = generated.indexOf('  }', start);
  return generated.substring(start, end == -1 ? generated.length : end);
}

void main() {
  late String generated;
  setUpAll(() async => generated = await generate(_model));

  test('an enum field leaves as its name, which jsonEncode can write', () {
    final toJson = bodyOf(generated, 'Map<String, Object?> toJson()');
    expect(toJson, contains("'state': state.name"));
    expect(toJson, contains("'previousState': previousState?.name"));
    expect(toJson, contains("'history': history.map((item) => item.name).toList()"));
    expect(toJson, contains("'byChannel': byChannel.map((key, value) => MapEntry(key, value.name))"));
    final toPublicJson = bodyOf(generated, 'Map<String, Object?> toPublicJson()');
    expect(toPublicJson, contains("'state': state.name"));
  });

  test('an enum field is read back from its name, not cast', () {
    final fromJson = bodyOf(generated, 'static Listing fromJson(');
    expect(fromJson, isNot(contains('as ListingState')));
    expect(fromJson, contains("ListingState.values.byName(json['state'] as String)"));
    expect(fromJson,
        contains("json['previousState'] == null ? null : (ListingState.values.byName(json['previousState'] as String))"));
    expect(fromJson, contains('ListingState.values.byName(item as String)'));
    expect(fromJson, contains('ListingState.values.byName(value as String)'));
  });

  test('a stored list of enums is read back from names too', () {
    // A row holds the list as JSON text of names; a cast of each name to the
    // enum throws on the first read from the database.
    expect(generated, isNot(contains('(item) => item as ListingState')));
  });

  test('a list of models leaves as JSON maps', () {
    final toJson = bodyOf(generated, 'Map<String, Object?> toJson()');
    expect(toJson, contains("'screenshots': screenshots.map((item) => item.toJson()).toList()"));
  });

  test('the test factory defaults a list or map of enums or models to empty', () {
    expect(generated, contains('history: history ?? const <ListingState>[]'));
    expect(generated, contains('screenshots: screenshots ?? const <Screenshot>[]'));
    expect(generated, contains('byChannel: byChannel ?? const <String, ListingState>{}'));
  });
  test('inside the model class a list is core.List, not the List widget', () {
    // The class declares a static List widget, so a bare List<String> in its
    // header or body is that member and the app does not compile.
    final header = generated.substring(
        generated.indexOf('class const Listing('), generated.indexOf(') {', generated.indexOf('class const Listing(')));
    expect(header, contains('core.List<ListingState> history'));
    expect(header, isNot(contains(' List<')));
    final fromRow = bodyOf(generated, 'static Listing _fromRow(');
    expect(fromRow, isNot(contains('as List)')));
  });

  test('a list, a map or a model is stored as JSON text, which the database can bind', () {
    // Left as the Dart object, SQLite refused the statement ("Allowed parameters must
    // either be null or bool, int, num, String or List<int>") and every save of such a
    // model was a 500 (SigmaOne's invoice lines, 4 Dec 2026). _fromRow reads JSON text back.
    // The row map save() writes, in the server half of the generated models.
    final save = generated.substring(generated.lastIndexOf('static Future<Listing> save('));
    expect(save, contains("'screenshots': convert.jsonEncode(model.screenshots.map((item) => item.toJson()).toList())"));
    expect(save, contains("'history': convert.jsonEncode(model.history.map((item) => item.name).toList())"));
    expect(save, contains("'byChannel': convert.jsonEncode(model.byChannel.map((key, value) => MapEntry(key, value.name)))"));
    expect(save, contains("'tags': convert.jsonEncode(model.tags)"));
    expect(save, contains("'state': model.state.name"));
  });

  test('a nullable list, map or embedded model is stored as JSON text and the save compiles', () {
    // 3.47.26 wrote `model.x == null ? null : convert.jsonEncode(model.x.map(...))`: a field does
    // not promote after a null check, so every app with a nullable map or list of models failed
    // to compile (jobs-dv's TrackerResponse.statuses, 4 Dec 2026). The value is asserted instead.
    final save = generated.substring(generated.lastIndexOf('static Future<Listing> save('));
    expect(save, contains("'latestByChannel': (model.latestByChannel == null ? null : convert.jsonEncode(model.latestByChannel!.map((key, value) => MapEntry(key, value.toJson()))))"));
    expect(save, contains("'labels': (model.labels == null ? null : convert.jsonEncode(model.labels!))"));
    expect(save, contains("'banner': (model.banner == null ? null : convert.jsonEncode(model.banner!.toJson()))"));
    expect(save, isNot(contains('model.latestByChannel.map(')));
  });

  test('a model-typed field is a stored reference, a nullable one is a nullable key', () {
    // #412: a field whose type is another data model is a relationship, so the
    // column holds the related model's key and reading the record loads the
    // model. Only @DVModel.embedded() (above, `banner`) and a list or map of
    // models keep the JSON text. The key of an absent model is null, and
    // the save compiles because the null-aware access needs no promotion.
    final save = generated.substring(generated.lastIndexOf('static Future<Listing> save('));
    expect(save, contains("'cover': model.cover?.id"));
    expect(save, isNot(contains('model.cover!.toJson()')));
  });

  test('a field with a default or a nullable type is optional in the constructor', () {
    final header = generated.substring(
        generated.indexOf('class const Listing('), generated.indexOf(') {', generated.indexOf('class const Listing(')));
    expect(header, contains('required final String id,'));
    expect(header, contains('required final String title,'));
    expect(header, contains('final ListingState state = ListingState.draft,'));
    expect(header, contains('final ListingState? previousState,'));
    expect(header, isNot(contains('required final ListingState? previousState')));
    expect(header, contains('final core.List<ListingState> history = const <ListingState>[],'));
  });
}

