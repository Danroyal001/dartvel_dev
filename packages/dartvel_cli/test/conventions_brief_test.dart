import 'dart:io';

import 'package:dartvel_cli/src/analysis/conventions_check.dart';
import 'package:test/test.dart';

void main() {
  test('flags Flutter widget classes and builders', () {
    for (final name in [
      'StatelessWidget',
      'StatefulWidget',
      'ListenableBuilder',
      'ValueListenableBuilder',
    ]) {
      expect(
        dvFindConventionIssues(
          path: 'lib/page.dart',
          source: 'class _Page extends $name {} $name();',
        ),
        isNotEmpty,
        reason: name,
      );
    }
  });
  test('rejects a widget passed to DV.run', () {
    expect(
      dvFindConventionIssues(
        path: 'lib/main.dart',
        source: 'void main() => DV.run(MyApp());',
      ),
      isNotEmpty,
    );
    expect(
      dvFindConventionIssues(
        path: 'lib/main.dart',
        source: 'void main(List<String> args) => DV.run(args);',
      ),
      isEmpty,
    );
    expect(
      dvFindConventionIssues(
        path: 'lib/main.dart',
        source: 'void main() => DV.run();',
      ),
      isEmpty,
    );
  });
  test('flags legacy middleware and manual backend serialization', () {
    expect(
      dvFindConventionIssues(
        path: 'lib/backend/functions/save.dart',
        source: '@DVUseMiddleware([DVMiddlewares.auth])\n@DVBackendFunction()\nFuture<Object> _save(Object input) async => input.toJson();',
      ),
      isNotEmpty,
    );
  });
  test('ignores comments and strings in Dart', () {
    expect(
      dvFindConventionIssues(
        path: 'lib/main.dart',
        source: '// runApp(Container());\nconst sample = "DV.Mail MethodChannel Text()";\nvoid main() => DV.run();',
      ),
      isEmpty,
    );
  });
  test(
    'project scan checks root page, tooling, docs and excludes generated',
    () {
      final root = Directory.systemTemp.createTempSync('dv-conventions-');
      addTearDown(() => root.deleteSync(recursive: true));
      File('${root.path}/lib/main.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync('void main() => DV.run();');
      File('${root.path}/lib/dartvel_client/widgets.g.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync('Text();');
      File('${root.path}/tool/helper.py')
        ..createSync(recursive: true)
        ..writeAsStringSync('pass');
      File('${root.path}/tool/build.sh').writeAsStringSync('exit 0');
      File('${root.path}/README.md').writeAsStringSync(
        'Run ~/heavy.sh dartvel build, from /home/alice/project.',
      );
      final findings = dvScanProjectForConventions(root.path);
      expect(
        findings.map((f) => f.rule),
        containsAll([
          'missingRootPage',
          'nonDartTooling',
          'privateHostTooling',
        ]),
      );
      expect(findings.any((f) => f.path.contains('dartvel_client')), isFalse);
      File('${root.path}/lib/pages/index.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync('@DVPage() Widget _index() => DVText("Hello");');
      expect(
        dvScanProjectForConventions(root.path)
            .any((f) => f.rule == 'missingRootPage'),
        isFalse,
      );
    },
  );
  // An application whose home page comes from a module mounted at / (lms-dv:
  // core's pages/index.dart) has a root page; it was told it had none.
  test('a module mounted at / with an index page is the root page', () {
    final root = Directory.systemTemp.createTempSync(
      'dv-conventions-module-root-',
    );
    addTearDown(() => root.deleteSync(recursive: true));
    File('${root.path}/lib/main.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync('void main() => DV.run();');
    File('${root.path}/pubspec.yaml').writeAsStringSync(
      'name: school\ndartvel:\n  modules:\n    core: {source: {path: modules/core}, mount: /, deployment: embedded}\n',
    );
    File('${root.path}/modules/core/pubspec.yaml')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        'name: school_core\ndartvel:\n  module: {id: core}\n',
      );
    File('${root.path}/modules/core/lib/pages/index.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        '@DVPage() Widget _home(BuildContext context) => DVText("Hello");',
      );
    expect(
      dvScanProjectForConventions(root.path)
          .any((f) => f.rule == 'missingRootPage'),
      isFalse,
    );
  });
  test('folders the project\'s .gitignore excludes are not scanned; committed ones are', () {
    // The build writes android/ (gradlew.bat and all) into a folder the
    // project ignores; flagging it was flagging Dartvel's own output.
    final root = Directory.systemTemp.createTempSync('dv-conventions-native-');
    addTearDown(() => root.deleteSync(recursive: true));
    File('${root.path}/lib/pages/index.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync('// page');
    File(
      '${root.path}/.gitignore',
    ).writeAsStringSync('# Ephemeral native folders\nandroid/\n/ios\nbuild/\n');
    File('${root.path}/android/gradlew.bat')
      ..createSync(recursive: true)
      ..writeAsStringSync('@echo off');
    File('${root.path}/ios/run.sh')
      ..createSync(recursive: true)
      ..writeAsStringSync('exit 0');
    File('${root.path}/tool/deploy.sh')
      ..createSync(recursive: true)
      ..writeAsStringSync('exit 0');
    final flagged = dvScanProjectForConventions(root.path)
        .where((f) => f.rule == 'nonDartTooling')
        .map((f) => f.path)
        .toList();
    expect(flagged, ['tool/deploy.sh']);
  });
}
