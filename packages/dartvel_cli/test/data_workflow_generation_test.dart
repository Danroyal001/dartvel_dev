import 'dart:io';

import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('model generator emits import export and report facades', () async {
    final root =
        await Directory.systemTemp.createTemp('dartvel_data_workflow_test_');
    try {
      Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
      Directory(p.join(root.path, 'lib', 'dartvel_client'))
          .createSync(recursive: true);
      File(p.join(root.path, 'lib', 'models', 'order.dart'))
          .writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
@pragma('vm:entry-point')
class _Order {
  final String id;
  final String status;

  const _Order({
    required this.id,
    required this.status,
  });
}
''');

      await ModelGenerator.generate(
        root: root.path,
        pkgName: 'workflow_app',
        buildId: 'test-build',
      );

      final models = File(
        p.join(root.path, 'lib', 'dartvel_client', 'models.g.dart'),
      );
      final content = models.readAsStringSync();
      expect(
        content,
        isNot(contains("export 'package:workflow_app/models/order.dart'")),
      );
      expect(content, contains('class const Order({'));
      expect(content, isNot(contains('required this.')));
      // The form on the class creates, the form on an instance edits, and
      // neither takes a callback: saving is what a form does.
      expect(content, contains('static Widget Form() =>'));
      expect(content, contains('extension OrderFormX on Order {'));
      expect(content, contains('Widget Form() => DVForm<Order>(this,'));
      expect(content, contains('static Widget List('));
      expect(content, contains('static Widget Table('));
      expect(
        content,
        contains('static const OrderPageComponent Page = OrderPageComponent._();'),
      );
      expect(content, contains('class OrderPageComponent'));
      expect(content, contains('static Widget Card(Order model)'));
      expect(content, isNot(contains('Widget OrderForm(Order model)')));
      expect(content, isNot(contains('Widget OrderList(')));
      expect(content, isNot(contains('Widget OrderTable(')));
      expect(content, isNot(contains('Widget OrderPage(')));
      // Importing is a member of the data model. The class behind it is
      // private, so no reader learns a second name for one model's own
      // capability.
      expect(content, contains('static DVImportResult<Order> importCsv('));
      expect(content, contains('class _OrderImport'));
      expect(content, isNot(contains('class OrderImport')));
      expect(content, contains('class const OrderFactory'));
      expect(content, contains('Map<String, Object?> toJson()'));
      expect(
        content,
        contains('static Order fromJson(Map<String, Object?> json)'),
      );
      expect(content, contains('final row = <String, Object?>{};'));
      expect(content, isNot(contains('dynamic')));
      expect(content, isNot(contains('var ')));
      expect(content, contains('  final String? id,'));
      expect(content, contains('  final String? status,'));
      expect(
        content,
        contains('bool get statusIsValid => status.trim().isNotEmpty;'),
      );
      expect(content, isNot(contains('statusIsValid => true')));
      expect(content, contains('OrderFactory admin()'));
      expect(content, contains('Order create()'));
      expect(content, contains("status: status ?? 'active'"));
      expect(content, isNot(contains('Unsupported' 'Error')));
      expect(content, contains('static DVImportResult<Order> csv'));
      expect(
          content,
          contains(
              'static Future<List<DVJobEnvelope<DVImportChunk>>> resumableCsv'));
      expect(content, contains('static DVImportResult<Order> ndjson'));
      expect(
          content,
          contains(
              'static Future<List<DVJobEnvelope<DVImportChunk>>> resumableNdjson'));
      expect(content, contains('static DVImportResult<Order> excel'));
      expect(content, contains('const DVQueues().dispatch<DVImportChunk>'));
      expect(content, contains('static DVExportResult exportCsv('));
      expect(content, contains('class _OrderExport'));
      expect(content, isNot(contains('class OrderExport')));
      expect(content, contains('static DVExportResult csv'));
      expect(content, contains('static DVExportResult json'));
      expect(content, contains('static DVExportResult ndjson'));
      expect(content, contains('static DVExportResult excel'));
      expect(content, contains('DVExportOptions<Order> options'));
      expect(content, contains('static Stream<DVExportResult> streamCsv'));
      expect(content, contains('static Stream<DVExportResult> streamNdjson'));
      expect(content, contains('options.apply(items)'));
      expect(content, contains('metadata: options.exportMetadata()'));
      expect(content, contains('application/x-ndjson; charset=utf-8'));
      expect(content, contains('application/vnd.ms-excel; charset=utf-8'));
      expect(content, contains('class OrderReport'));
      expect(content, contains('static DVReportResult monthly'));
      expect(content, contains('static DVScheduledReport scheduleMonthly'));
      expect(
          content,
          contains(
              'static Future<DVJobEnvelope<DVScheduledReport>> dispatchMonthly'));
      expect(content, contains('const DVQueues().dispatch<DVScheduledReport>'));
      final parserStart = content.indexOf('class OrderParser');
      final formStart = content.indexOf('class OrderFormControls');
      final reportStart = content.indexOf('class OrderReport');
      final facetsStart = content.indexOf('String _escapeCsvValue');
      expect(parserStart, isNonNegative);
      expect(formStart, isNonNegative);
      expect(reportStart, isNonNegative);
      expect(facetsStart, isNonNegative);
      expect(content, contains('registerDVModelFactory<Order>'));
      expect(content, contains('registerDVModelSerializer<Order>'));
      final parserBlock = content.substring(parserStart, formStart);
      final reportBlock = content.substring(reportStart, facetsStart);
      expect(parserBlock, isNot(contains('scheduleMonthly')));
      expect(reportBlock, contains('static DVScheduledReport scheduleMonthly'));
      expect(
          reportBlock,
          contains(
              'static Future<DVJobEnvelope<DVScheduledReport>> dispatchMonthly'));
      expect(content, contains('const convert.LineSplitter()'));
      // CSV is read by record through one shared reader, so a quoted comma
      // or line break -- which the exporter writes -- reads back intact.
      expect(content, contains('final lines = dvParseCsv(content);'));
      expect(content, isNot(contains("line.split(',')")));
    } finally {
      root.deleteSync(recursive: true);
    }
  });

  test('model factory generation supports typed collection defaults', () async {
    final root =
        await Directory.systemTemp.createTemp('dartvel_factory_defaults_test_');
    try {
      Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
      Directory(p.join(root.path, 'lib', 'dartvel_client'))
          .createSync(recursive: true);
      File(p.join(root.path, 'lib', 'models', 'metric.dart'))
          .writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class _Metric {
  final String id;
  final List<double> scores;
  final Map<String, int> counts;
  final Map<String, bool> flags;

  const _Metric({
    required this.id,
    required this.scores,
    required this.counts,
    required this.flags,
  });
}
''');

      await ModelGenerator.generate(
        root: root.path,
        pkgName: 'workflow_app',
        buildId: 'test-build',
      );

      final content = File(
        p.join(root.path, 'lib', 'dartvel_client', 'models.g.dart'),
      ).readAsStringSync();
      expect(content, contains('scores: scores ?? const <double>[1.0]'));
      expect(content,
          contains("counts: counts ?? const <String, int>{'test': 1}"));
      expect(
        content,
        contains("flags: flags ?? const <String, bool>{'test': true}"),
      );
      expect(content, isNot(contains('Unsupported' 'Error')));
    } finally {
      root.deleteSync(recursive: true);
    }
  });

  test('model factory generation rejects unsupported required defaults',
      () async {
    final root =
        await Directory.systemTemp.createTemp('dartvel_factory_error_test_');
    try {
      Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
      Directory(p.join(root.path, 'lib', 'dartvel_client'))
          .createSync(recursive: true);
      File(p.join(root.path, 'lib', 'models', 'account.dart'))
          .writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

class Profile {
  const Profile();
}

@DVModel()
class _Account {
  final String id;
  final Profile profile;

  const _Account({
    required this.id,
    required this.profile,
  });
}
''');

      // Awaited: generate() is async, and the finally below deletes the
      // fixture out from under it — the read then fails with a path error
      // instead of the StateError this is checking for.
      await expectLater(
        () => ModelGenerator.generate(
          root: root.path,
          pkgName: 'workflow_app',
          buildId: 'test-build',
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains(
              'Cannot generate AccountFactory default for required field '
              'Account.profile of type Profile',
            ),
          ),
        ),
      );
    } finally {
      root.deleteSync(recursive: true);
    }
  });

  test('model generation rejects public annotated model inputs', () async {
    final root =
        await Directory.systemTemp.createTemp('dartvel_public_model_test_');
    try {
      Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
      Directory(p.join(root.path, 'lib', 'dartvel_client'))
          .createSync(recursive: true);
      File(p.join(root.path, 'lib', 'models', 'user.dart'))
          .writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class User {
  final String id;

  const User({required this.id});
}
''');

      // Awaited: generate() is async, and the finally below deletes the
      // fixture out from under it — the read then fails with a path error
      // instead of the StateError this is checking for.
      await expectLater(
        () => ModelGenerator.generate(
          root: root.path,
          pkgName: 'workflow_app',
          buildId: 'test-build',
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('Dartvel model generation inputs must be private'),
          ),
        ),
      );
    } finally {
      root.deleteSync(recursive: true);
    }
  });
  test('resumable imports chunk against the shared, tested chunker', () async {
    // The bug this replaced: the generated chunker split every line and
    // attached none of them to a header. Chunk 0 carried the header row as if
    // it were a record, and chunks 1..n carried no header at all -- so a
    // worker had no column order and could not build a record. Resumable CSV
    // import could not work, and the assertions here only checked the
    // method's signature.
    final root = await Directory.systemTemp.createTemp('dartvel_chunker_');
    addTearDown(() => root.deleteSync(recursive: true));

    Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
    Directory(p.join(root.path, 'lib', 'dartvel_client'))
        .createSync(recursive: true);
    File(p.join(root.path, 'lib', 'models', 'order.dart')).writeAsStringSync("""
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class _Order {
  final String id;
  const _Order({required this.id});
}
""");

    await ModelGenerator.generate(
      root: root.path,
      pkgName: 'chunker_app',
      buildId: 'test-build',
    );

    final generated = File(
      p.join(root.path, 'lib', 'dartvel_client', 'models.g.dart'),
    ).readAsStringSync();

    // CSV has a header; NDJSON does not, so its first line is data.
    expect(generated, contains('hasHeader: true'));
    expect(generated, contains('hasHeader: false'));
    // Carried on every chunk, not only the first.
    expect(generated, contains('header: chunk.header'));
    // One implementation, tested in dartvel_core. A copy emitted into every
    // generated client is a copy nothing exercises.
    expect(generated, isNot(contains('_chunkImportRows')));
    expect(generated, contains('dvChunkImportRows'));
  });
}
