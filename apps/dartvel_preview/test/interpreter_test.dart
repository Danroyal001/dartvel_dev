// A release build of Preview runs a project's pages from bytecode: compiled
// here the way `dartvel dev` compiles them, against this build's bridges.
import 'dart:async';
import 'dart:convert';

import 'package:dart_eval/dart_eval.dart';
import 'package:dartvel_preview/interpreter/dartvel_eval_plugin.dart';
import 'package:dartvel_preview/interpreter/preview_program.dart';
import 'package:dartvel_preview/interpreter/preview_project_view.dart';
import 'package:flutter_eval/flutter_eval.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The project as `dartvel dev` hands it to the compiler: its own files, the
/// barrel pointed at Preview's library, and the entry it writes.
Map<String, String> shop({String welcome = 'Welcome to Dartvel', String main = 'void main() => DV.run();'}) => {
      'dartvel_client/dartvel_client.dart':
          "export 'package:$dvPreviewLibraryName';",
      'main.dart': "import 'dartvel_client/dartvel_client.dart';\n$main",
      'pages/index.dart': '''
import 'package:flutter/widgets.dart';
import '../dartvel_client/dartvel_client.dart';

@DVPage(title: 'Dartvel', showAppBar: true, centerTitle: true)
Widget _indexPage(BuildContext context) => DVBox.list([
      const DVText('$welcome'),
      DVText('DARTVEL').fontSize(28).fontWeight(.w800),
    ]).padding(24).align(.center);
''',
      'dartvel_client/pages/index_page.g.dart': '''
import 'package:material_ui/material_ui.dart';
import 'package:shop/dartvel_client/dartvel_client.dart';

Widget dvPageBody(BuildContext context) {
  return DVBox.list([
        const DVText('$welcome'),
        DVText('DARTVEL').fontSize(28).fontWeight(.w800),
      ]).padding(24).align(.center);
}
''',
      'pages/counter.dart': '',
      'dartvel_client/pages/counter_page.g.dart': '''
import 'package:flutter/widgets.dart';
import 'package:shop/dartvel_client/dartvel_client.dart';

Widget dvPageBody(BuildContext context) {
  final count = context.signal(0);
  return DVBox.list([
    DVText('Pressed \${count.value} times'),
    DVText('Add one').padding(12).onPressed(() => count.value = count.value + 1),
  ]);
}
''',
      'dartvel_preview_entry.dart': '''
import 'package:flutter/widgets.dart';
import 'package:shop/dartvel_client/dartvel_client.dart';
import 'package:shop/main.dart' as app;
import 'package:shop/dartvel_client/pages/index_page.g.dart' as page0;
import 'package:shop/dartvel_client/pages/counter_page.g.dart' as page1;

bool dvPreviewStart() {
  app.main();
  return DV.started;
}

Widget dvPreviewPage(BuildContext context, String path) {
  switch (path) {
    case '/':
      return page0.dvPageBody(context);
    case '/counter':
      return page1.dvPageBody(context);
  }
  return DVText('No page at \$path');
}
''',
    };

PreviewProgram compile(Map<String, String> files, {int sequence = 1}) {
  final compiler = Compiler()
    ..addPlugin(flutterEvalPlugin)
    ..addPlugin(const DartvelPreviewPlugin())
    ..entrypoints.add('package:shop/dartvel_preview_entry.dart');
  final program = compiler.compile({'shop': files});
  return PreviewAnswer.fromJson({
    'sequence': sequence,
    'name': 'shop',
    'library': 'package:shop/dartvel_preview_entry.dart',
    'program': base64Encode(program.write()),
    'routes': [
      {'path': '/', 'title': 'Dartvel', 'showAppBar': true},
      {'path': '/counter'},
    ],
  }) as PreviewProgram;
}

Widget host(PreviewRun run, String path) => MaterialApp(
      home: Scaffold(body: Builder(builder: (context) => run.page(context, path))),
    );

void main() {
  testWidgets('a page built from DVBox and DVText runs from bytecode',
      (tester) async {
    final PreviewRun run = compile(shop()).start();
    await tester.pumpWidget(host(run, '/'));
    expect(find.text('Welcome to Dartvel'), findsOneWidget);
    final Text title = tester.widget<Text>(find.text('DARTVEL'));
    expect(title.style?.fontSize, 28);
    expect(title.style?.fontWeight, FontWeight.w800);
  });

  testWidgets('a signal and a press work in interpreted code', (tester) async {
    final PreviewRun run = compile(shop()).start();
    await tester.pumpWidget(host(run, '/counter'));
    expect(find.text('Pressed 0 times'), findsOneWidget);
    await tester.tap(find.text('Add one'));
    await tester.pump();
    expect(find.text('Pressed 1 times'), findsOneWidget);
  });

  test('a main that never calls DV.run() is reported, not run', () {
    expect(
      () => compile(shop(main: 'void main() {}')).start(),
      throwsA(isA<PreviewRunError>().having(
          (e) => e.message, 'message', contains('DV.run()'))),
    );
  });

  test('a refusal carries what is missing', () {
    final answer = PreviewAnswer.fromJson({
      'sequence': 3,
      'refusal': {
        'message': 'Make a development build.',
        'missing': ['package:camera'],
      },
    });
    expect(answer, isA<PreviewRefusal>());
    expect((answer as PreviewRefusal).missing, ['package:camera']);
  });

  test('an answer Preview cannot read is a refusal, never a throw', () {
    expect(PreviewAnswer.fromJson('nonsense'), isA<PreviewRefusal>());
    expect(PreviewAnswer.fromJson({'sequence': 1}), isA<PreviewRefusal>());
  });

  group('the project view', () {
    Future<void> pump(WidgetTester tester, PreviewProgramSource source) async {
      await tester.pumpWidget(MaterialApp(home: PreviewProjectView(source: source)));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('shows the project\'s first page with its title', (tester) async {
      final source = FakeSource([compile(shop())]);
      await pump(tester, source);
      expect(find.text('Welcome to Dartvel'), findsOneWidget);
      expect(find.text('Dartvel'), findsOneWidget);
    });

    testWidgets('a save reloads the new program in place', (tester) async {
      final source = FakeSource([
        compile(shop(), sequence: 1),
        compile(shop(welcome: 'Hello after a save'), sequence: 2),
      ]);
      await pump(tester, source);
      expect(find.text('Welcome to Dartvel'), findsOneWidget);
      source.deliverNext();
      await tester.pump();
      await tester.pump();
      expect(find.text('Hello after a save'), findsOneWidget);
      expect(source.askedAfter, contains(1));
    });

    testWidgets('a refusal names what is missing and the way forward',
        (tester) async {
      final source = FakeSource([
        const PreviewRefusal(1,
            message: 'Make a development build of this project.',
            missing: ['package:camera/camera.dart (imported by lib/pages/photo.dart)']),
      ]);
      await pump(tester, source);
      expect(find.textContaining('development build'), findsWidgets);
      expect(find.textContaining('package:camera/camera.dart'), findsOneWidget);
    });

    testWidgets('a page that throws shows the error, and Preview keeps running',
        (tester) async {
      final files = shop()
        ..['dartvel_client/pages/index_page.g.dart'] = '''
import 'package:flutter/widgets.dart';

Widget dvPageBody(BuildContext context) {
  throw StateError('the page broke');
}
''';
      final source = FakeSource([compile(files)]);
      await pump(tester, source);
      expect(tester.takeException(), isNull);
      expect(find.textContaining('This page stopped'), findsOneWidget);
    });

    testWidgets('a dev server it cannot reach is said so', (tester) async {
      final source = FakeSource([], error: 'Connection refused');
      await pump(tester, source);
      expect(find.textContaining('Connection refused'), findsOneWidget);
    });
  });
}

/// Answers in order, one per request; after the first, each waits until the
/// test delivers it, as `?after=` waits for a save.
class FakeSource implements PreviewProgramSource {
  FakeSource(this.answers, {this.error});

  final List<PreviewAnswer> answers;
  final String? error;
  final List<int?> askedAfter = [];
  int _next = 0;
  Completer<void>? _gate;

  void deliverNext() => _gate?.complete();

  @override
  String get label => 'shop';

  @override
  Future<PreviewAnswer?> next({int? after}) async {
    askedAfter.add(after);
    if (error != null) throw Exception(error);
    if (_next > 0) {
      _gate = Completer<void>();
      await _gate!.future;
    }
    if (_next >= answers.length) return Completer<PreviewAnswer?>().future;
    return answers[_next++];
  }

  @override
  void close() {}
}
