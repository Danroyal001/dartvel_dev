// A generated model's lifecycle observers.
//
// `Order.observe(...)` is a member of the model, not a companion class. The
// generated save, destroy and restore have to consult it at the right points:
// before-hooks ahead of the write (so they can change or veto it), after-hooks
// after the change is stored and published.
import 'dart:io';

import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Future<String> generated(String annotation) async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_observers_gen_');
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'dartvel_client'))
      .createSync(recursive: true);
  File(p.join(root.path, 'lib', 'models', 'order.dart')).writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

$annotation
class _Order {
  final String id;
  final String reference;
  final int quantity;

  const _Order({
    required this.id,
    required this.reference,
    required this.quantity,
  });
}
''');
  await ModelGenerator.generate(
    root: root.path,
    pkgName: 'observers_app',
    buildId: 'test-build',
  );
  return File(p.join(root.path, 'lib', 'dartvel_client', 'models.g.dart'))
      .readAsStringSync();
}

void main() {
  String member(String content, String signature) {
    final int start = content.indexOf(signature);
    expect(start, isNonNegative, reason: 'no $signature generated');
    final int end = content.indexOf(RegExp(r'\n  (static |///)|\n}'), start);
    return content.substring(start, end < 0 ? content.length : end);
  }

  group('a plain model', () {
    late String source;
    setUpAll(() async => source = await generated('@DVModel()'));

    test('has an observe member naming every hook', () {
      final String observe = member(source, 'static DVModelObservation observe(');
      for (final String hook in <String>[
        'saving', 'creating', 'updating', 'deleting', 'restoring',
        'saved', 'created', 'updated', 'deleted', 'restored',
      ]) {
        expect(observe, contains(' $hook,'), reason: hook);
      }
      expect(observe, contains('bool afterCommit = false'));
      expect(observe, contains('DVModelObservers.add<Order>('));
    });

    test('save runs the before-hooks first and the after-hooks last', () {
      final String save = member(source, 'static Future<Order> save(');
      final int before = save.indexOf('DVModelObservers.beforeSave<Order>');
      final int write = save.indexOf('_dvRecords().write(');
      final int publish = save.indexOf('DVModelSync.publish<Order>');
      final int after = save.indexOf('DVModelObservers.afterSave<Order>');
      expect(before, isNonNegative);
      expect(before, lessThan(write), reason: 'a hook that vetoes writes nothing');
      expect(after, greaterThan(publish));
      expect(save, contains('isNew: written.inserted'));
    });

    test('a replacement from a before-hook keeps the version it was read at', () {
      final String save = member(source, 'static Future<Order> save(');
      expect(save, contains('_dvRead[next] = _dvRead[model]'));
    });

    test('destroy runs deleting before and deleted after', () {
      final String destroy = member(source, 'static Future<void> destroy(');
      final int before = destroy.indexOf('DVModelObservers.beforeDelete<Order>');
      final int write = destroy.indexOf('_dvRecords().delete(');
      final int after = destroy.indexOf('DVModelObservers.afterDelete<Order>');
      expect(before, isNonNegative);
      expect(before, lessThan(write));
      expect(after, greaterThan(write));
    });

    test('has no restore, because it has no soft delete', () {
      expect(source, isNot(contains('DVModelObservers.beforeRestore')));
    });
  });

  group('a soft-deleting model', () {
    test('restore runs restoring before and restored after', () async {
      final String source = await generated('@DVModel(softDelete: true)');
      final String restore = member(source, 'static Future<Order> restore(');
      final int before = restore.indexOf('DVModelObservers.beforeRestore<Order>');
      final int write = restore.indexOf('records.restore(');
      final int after = restore.indexOf('DVModelObservers.afterRestore<Order>');
      expect(before, isNonNegative);
      expect(before, lessThan(write));
      expect(after, greaterThan(write));
    });
  });

  group('an offline model', () {
    test('save and destroy run the same hooks', () async {
      final String source = await generated(
          '@DVModel(offline: DVConflict.serverWins)');
      final String save = member(source, 'static Future<Order> save(');
      expect(save, contains('DVModelObservers.beforeSave<Order>'));
      expect(save, contains('DVModelObservers.afterSave<Order>'));
      final String destroy = member(source, 'static Future<void> destroy(');
      expect(destroy, contains('DVModelObservers.beforeDelete<Order>'));
      expect(destroy, contains('DVModelObservers.afterDelete<Order>'));
    });
  });
}
