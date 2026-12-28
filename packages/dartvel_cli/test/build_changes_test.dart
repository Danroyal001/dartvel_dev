// Change detection, reported: what changed since the last build, which stages
// that sent running and which routes' server documents differ, so a deploy
// checks the routes that changed instead of every route.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/build/build_cache.dart';
import 'package:dartvel_cli/src/build/build_changes.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;
  setUp(() {
    root = Directory.systemTemp.createTempSync('dv_changes_');
    addTearDown(() => root.deleteSync(recursive: true));
  });

  group('stage inputs', () {
    test('the hash records each input by name, and the same key comes out', () {
      final File a = File(p.join(root.path, 'a.dart'))..writeAsStringSync('a');
      final DVContentHash hash = DVContentHash()
        ..addText('flag', 'x')
        ..addFile('lib/a.dart', a);
      expect(hash.inputs.keys, <String>['flag', 'lib/a.dart']);
      final DVContentHash again = DVContentHash()
        ..addText('flag', 'x')
        ..addFile('lib/a.dart', a);
      expect(again.digest, hash.digest);
    });

    test('names what was edited, added and removed since the last build', () {
      final DVStageInputs inputs = DVStageInputs(p.join(root.path, 'inputs'));
      expect(inputs.changedSince('flutter-web', <String, String>{'lib/a.dart': '1'}), isNull,
          reason: 'no earlier build to compare with');
      inputs.save('flutter-web', <String, String>{'lib/a.dart': '1', 'lib/b.dart': '2', 'lib/c.dart': '3'});
      expect(
        inputs.changedSince('flutter-web', <String, String>{'lib/a.dart': '1', 'lib/b.dart': '9', 'lib/d.dart': '4'}),
        <String>['lib/b.dart', 'lib/c.dart (removed)', 'lib/d.dart (added)'],
      );
      expect(inputs.changedSince('server-compile', <String, String>{}), isNull, reason: 'kept per stage');
    });

    test('a summary line says why a stage ran or was kept', () {
      expect(dvStageSummary('Flutter web build', reused: true, changed: const <String>[]),
          'Flutter web build: kept, none of its inputs changed.');
      expect(dvStageSummary('Backend compile', reused: false, changed: const <String>['lib/models/note.dart']),
          'Backend compile: runs, 1 input changed: lib/models/note.dart.');
      expect(dvStageSummary('Backend compile', reused: false, changed: null),
          'Backend compile: runs (no earlier build to compare with).');
      final List<String> many = <String>[for (int i = 0; i < 12; i++) 'lib/f$i.dart'];
      expect(dvStageSummary('Flutter web build', reused: false, changed: many),
          'Flutter web build: runs, 12 inputs changed: lib/f0.dart, lib/f1.dart, lib/f2.dart, lib/f3.dart, lib/f4.dart and 7 more.');
    });
  });

  group('changed routes', () {
    File manifest(String name, Map<String, Object?> routes, {String site = 'Site'}) =>
        File(p.join(root.path, name))
          ..writeAsStringSync(jsonEncode(<String, Object?>{
            'site': <String, Object?>{'name': site},
            'routes': routes,
          }));

    test('only the routes whose document differs, plus added and removed ones', () {
      final Map<String, String>? before = dvRouteDocumentHashes(manifest('a.json', <String, Object?>{
        '/': <String, Object?>{'html': '<h1>Home</h1>'},
        '/features': <String, Object?>{'html': '<h1>Features</h1>'},
        '/old': <String, Object?>{'html': 'old'},
      }));
      final Map<String, String>? after = dvRouteDocumentHashes(manifest('b.json', <String, Object?>{
        '/': <String, Object?>{'html': '<h1>Home</h1>'},
        '/features': <String, Object?>{'html': '<h1>Features, edited</h1>'},
        '/new': <String, Object?>{'html': 'new'},
      }));
      final DVRouteChanges changes = dvChangedRoutes(before, after!);
      expect(changes.all, isFalse);
      expect(changes.changed, <String>['/features', '/new', '/old']);
      expect(changes.unchanged, 1);
    });

    test('a change outside the routes (site, server settings) touches every route', () {
      final Map<String, Object?> routes = <String, Object?>{'/': <String, Object?>{'html': 'x'}};
      final DVRouteChanges changes = dvChangedRoutes(dvRouteDocumentHashes(manifest('a.json', routes)),
          dvRouteDocumentHashes(manifest('b.json', routes, site: 'Renamed'))!);
      expect(changes.all, isTrue);
      expect(changes.changed, <String>['/']);
    });

    test('a new backend program renders on request, so every route is checked', () {
      final Map<String, Object?> routes = <String, Object?>{
        '/': <String, Object?>{'html': 'x'},
        '/b': <String, Object?>{'html': 'y'},
      };
      final DVRouteChanges changes = dvChangedRoutes(dvRouteDocumentHashes(manifest('a.json', routes)),
          dvRouteDocumentHashes(manifest('b.json', routes))!, serverChanged: true);
      expect(changes.all, isTrue);
      expect(changes.changed, <String>['/', '/b']);
    });

    test('no earlier manifest: every route is new', () {
      final DVRouteChanges changes =
          dvChangedRoutes(null, dvRouteDocumentHashes(manifest('b.json', <String, Object?>{'/': <String, Object?>{}}))!);
      expect(changes.all, isTrue);
      expect(changes.changed, <String>['/']);
    });

    test('an unreadable or missing manifest has no hashes', () {
      expect(dvRouteDocumentHashes(File(p.join(root.path, 'missing.json'))), isNull);
      expect(dvRouteDocumentHashes(File(p.join(root.path, 'bad.json'))..writeAsStringSync('{')), isNull);
    });
  });

  test('the report is written as JSON a deploy can read', () {
    final File out = File(p.join(root.path, 'build', 'dartvel_build_changes.json'));
    dvWriteBuildChanges(
      out,
      stages: <String, DVStageReport>{
        'flutter-web': const DVStageReport(reused: true, changed: <String>[]),
        'server-compile': const DVStageReport(reused: false, changed: <String>['.dart_tool/dartvel_backend_fn0.g.dart']),
      },
      routes: const DVRouteChanges(changed: <String>['/features'], unchanged: 80, all: false),
    );
    final Object? decoded = jsonDecode(out.readAsStringSync());
    expect(decoded, <String, Object?>{
      'profile': 'release',
      'stages': <String, Object?>{
        'flutter-web': <String, Object?>{'reused': true, 'changed': <Object?>[]},
        'server-compile': <String, Object?>{
          'reused': false,
          'changed': <Object?>['.dart_tool/dartvel_backend_fn0.g.dart'],
        },
      },
      'routes': <String, Object?>{'all': false, 'changed': <Object?>['/features'], 'unchanged': 80},
    });
  });
}
