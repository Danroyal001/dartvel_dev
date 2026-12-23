import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dartvel_cli/src/build/app_id.dart';
import 'package:dartvel_cli/src/commands/init_command.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// A project folder with [pubspec] as its pubspec.yaml.
Directory _project(String pubspec) {
  final Directory root = Directory.systemTemp.createTempSync('dv_app_id_');
  addTearDown(() => root.deleteSync(recursive: true));
  File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync(pubspec);
  return root;
}

void _write(Directory root, String path, String content) {
  final File file = File(p.join(root.path, path));
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(content);
}

String _read(Directory root, String path) =>
    File(p.join(root.path, path)).readAsStringSync();

void main() {
  group('one application id, read from pubspec', () {
    test('dartvel.app.id wins over everything else', () {
      final Directory root = _project('''
name: shop
dartvel:
  org: com.acme
  app:
    id: digital.sigmadev.till
    domain: other.dev
''');
      final DVAppIdResolution id = dvResolveAppId(root.path);
      expect(id.id, 'digital.sigmadev.till');
      expect(id.source, 'dartvel.app.id');
    });

    test('dartvel.app.domain is reversed and the package name appended', () {
      final Directory root = _project('''
name: eating_today
dartvel:
  app:
    domain: sigmadev.digital
''');
      expect(dvResolveAppId(root.path).id, 'digital.sigmadev.eating_today');
      expect(dvResolveAppId(root.path).source, 'dartvel.app.domain');
    });

    test('the older dartvel.org still gives org + package name', () {
      final Directory root = _project('''
name: eating_today
dartvel:
  org: digital.sigmadev
''');
      expect(dvResolveAppId(root.path).id, 'digital.sigmadev.eating_today');
      expect(dvResolveAppId(root.path).source, 'dartvel.org');
    });

    test('a project that names none has no id, not com.example', () {
      final Directory root = _project('name: shop\ndartvel:\n  ota: false\n');
      expect(dvResolveAppId(root.path).id, isNull);
    });
  });

  group('placeholders and malformed ids', () {
    test('template placeholders are recognised', () {
      for (final String id in <String>[
        'com.example',
        'com.example.shop',
        'org.example.shop',
        'net.example.shop',
        'example.shop',
        'com.yourcompany.shop',
        'com.mycompany.shop',
        'com.company.shop',
        'io.flutter.shop',
        'com.flutter.app.shop',
      ]) {
        expect(dvIsPlaceholderAppId(id), isTrue, reason: id);
      }
    });

    test('real ids that merely contain the word are not placeholders', () {
      for (final String id in <String>[
        'digital.sigmadev.shop',
        'com.examplesoft.shop',
        'dev.rtn.myrtn',
        'com.acme.example',
      ]) {
        expect(dvIsPlaceholderAppId(id), isFalse, reason: id);
      }
    });

    test('ids every store would refuse are named, with the reason', () {
      expect(dvAppIdProblem('shop'), contains('at least two'));
      expect(dvAppIdProblem('digital.1sigmadev.shop'), contains('letter'));
      expect(dvAppIdProblem('digital.sigma-dev.shop'), contains('-'));
      expect(dvAppIdProblem('digital..shop'), isNotNull);
      expect(dvAppIdProblem('digital.sigmadev.shop'), isNull);
      expect(dvAppIdProblem('digital.sigmadev.eating_today'), isNull);
    });
  });

  group('each platform gets the form it accepts', () {
    test('Apple bundle ids are camel-cased as flutter create makes them; webOS hyphenated', () {
      const String id = 'digital.sigmadev.eating_today';
      expect(dvPlatformAppId(id, 'android'), id);
      expect(dvPlatformAppId(id, 'linux'), id);
      expect(dvPlatformAppId(id, 'ios'), 'digital.sigmadev.eatingToday');
      expect(dvPlatformAppId(id, 'macos'), 'digital.sigmadev.eatingToday');
      expect(dvPlatformAppId(id, 'tvos'), 'digital.sigmadev.eatingToday');
      expect(dvPlatformAppId('digital.SigmaDev.Eating_Today', 'webos'),
          'digital.sigmadev.eating-today');
    });
  });

  group('dartvel build refuses a placeholder id before generating anything', () {
    test('no id at all: a native target is refused with the fix', () {
      final Directory root = _project('name: shop\ndartvel:\n  ota: false\n');
      final String? refusal = dvAppIdRefusal(root.path, 'android');
      expect(refusal, isNotNull);
      expect(refusal, contains('dartvel:'));
      expect(refusal, contains('app:'));
      expect(refusal, contains('id:'));
      expect(refusal, contains('com.example'));
    });

    test('com.example from dartvel.org is refused and says where it came from', () {
      final Directory root =
          _project('name: shop\ndartvel:\n  org: com.example\n');
      final String? refusal = dvAppIdRefusal(root.path, 'ios');
      expect(refusal, contains('com.example.shop'));
      expect(refusal, contains('dartvel.org'));
    });

    test('a malformed id is refused with the store rule it breaks', () {
      final Directory root = _project(
          'name: shop\ndartvel:\n  app:\n    id: digital.sigma-dev.shop\n');
      expect(dvAppIdRefusal(root.path, 'android'), contains('-'));
    });

    test('every native target is checked; web and the server are not', () {
      final Directory root = _project('name: shop\ndartvel:\n  ota: false\n');
      for (final String platform in <String>[
        'android', 'fireos', 'ios', 'macos', 'linux', 'windows', 'tizen',
        'webos', 'tvos', 'sony-elinux',
      ]) {
        expect(dvAppIdRefusal(root.path, platform), isNotNull, reason: platform);
      }
      for (final String platform in <String>['web', 'web-server', 'server']) {
        expect(dvAppIdRefusal(root.path, platform), isNull, reason: platform);
      }
    });

    test('a real id passes', () {
      final Directory root = _project(
          'name: shop\ndartvel:\n  app:\n    id: digital.sigmadev.shop\n');
      expect(dvAppIdRefusal(root.path, 'android'), isNull);
    });
  });

  group('the id is applied to every generated native folder', () {
    const String newId = 'digital.sigmadev.shop_app';

    test('Android: applicationId, namespace, and MainActivity moves with it', () {
      final Directory root = _project('name: shop_app\n');
      _write(root, 'android/app/build.gradle.kts', '''
android {
    namespace = "com.example.shop_app"
    defaultConfig {
        applicationId = "com.example.shop_app"
    }
}
''');
      _write(root, 'android/app/src/main/kotlin/com/example/shop_app/MainActivity.kt',
          'package com.example.shop_app\n\nimport io.flutter.embedding.android.FlutterActivity\n\nclass MainActivity : FlutterActivity()\n');

      final List<String> changed =
          dvApplyAppId(root: root.path, platform: 'android', id: newId);

      final String gradle = _read(root, 'android/app/build.gradle.kts');
      expect(gradle, contains('namespace = "$newId"'));
      expect(gradle, contains('applicationId = "$newId"'));
      expect(gradle, isNot(contains('com.example')));
      final File moved = File(p.join(root.path,
          'android/app/src/main/kotlin/digital/sigmadev/shop_app/MainActivity.kt'));
      expect(moved.existsSync(), isTrue);
      expect(moved.readAsStringSync(), startsWith('package $newId\n'));
      expect(
          Directory(p.join(root.path, 'android/app/src/main/kotlin/com'))
              .existsSync(),
          isFalse);
      expect(changed, isNotEmpty);
      // Applying again is a no-op.
      expect(dvApplyAppId(root: root.path, platform: 'android', id: newId),
          isEmpty);
    });

    test('Android Groovy build.gradle', () {
      final Directory root = _project('name: shop_app\n');
      _write(root, 'android/app/build.gradle',
          'android {\n    namespace "com.example.shop_app"\n    defaultConfig {\n        applicationId "com.example.shop_app"\n    }\n}\n');
      dvApplyAppId(root: root.path, platform: 'fireos', id: newId);
      final String gradle = _read(root, 'android/app/build.gradle');
      expect(gradle, contains('namespace "$newId"'));
      expect(gradle, contains('applicationId "$newId"'));
    });

    test('iOS and macOS: every bundle id, extensions keep their suffix', () {
      final Directory root = _project('name: shop_app\n');
      const String pbx = '''
				PRODUCT_BUNDLE_IDENTIFIER = com.example.shopApp;
				PRODUCT_BUNDLE_IDENTIFIER = com.example.shopApp.RunnerTests;
				PRODUCT_BUNDLE_IDENTIFIER = com.example.shopApp;
''';
      _write(root, 'ios/Runner.xcodeproj/project.pbxproj', pbx);
      _write(root, 'macos/Runner.xcodeproj/project.pbxproj', pbx);
      _write(root, 'macos/Runner/Configs/AppInfo.xcconfig',
          'PRODUCT_NAME = shop_app\nPRODUCT_BUNDLE_IDENTIFIER = com.example.shopApp\nPRODUCT_COPYRIGHT = Copyright © 2026 com.example. All rights reserved.\n');

      dvApplyAppId(root: root.path, platform: 'ios', id: newId);
      dvApplyAppId(root: root.path, platform: 'macos', id: newId);

      for (final String dir in <String>['ios', 'macos']) {
        final String text = _read(root, '$dir/Runner.xcodeproj/project.pbxproj');
        expect(text, contains('PRODUCT_BUNDLE_IDENTIFIER = digital.sigmadev.shopApp;'));
        expect(text, contains('PRODUCT_BUNDLE_IDENTIFIER = digital.sigmadev.shopApp.RunnerTests;'));
        expect(text, isNot(contains('com.example')));
      }
      final String xcconfig = _read(root, 'macos/Runner/Configs/AppInfo.xcconfig');
      expect(xcconfig, contains('PRODUCT_BUNDLE_IDENTIFIER = digital.sigmadev.shopApp\n'));
      expect(xcconfig, contains('2026 digital.sigmadev.'));
    });

    test('Linux and Sony eLinux: APPLICATION_ID', () {
      final Directory root = _project('name: shop_app\n');
      _write(root, 'linux/CMakeLists.txt',
          'set(BINARY_NAME "shop_app")\nset(APPLICATION_ID "com.example.shop_app")\n');
      dvApplyAppId(root: root.path, platform: 'linux', id: newId);
      expect(_read(root, 'linux/CMakeLists.txt'),
          contains('set(APPLICATION_ID "$newId")'));
    });

    test('Windows: the company in Runner.rc is the organisation', () {
      final Directory root = _project('name: shop_app\n');
      _write(root, 'windows/runner/Runner.rc',
          '            VALUE "CompanyName", "com.example" "\\0"\n            VALUE "LegalCopyright", "Copyright (C) 2026 com.example. All rights reserved." "\\0"\n');
      dvApplyAppId(root: root.path, platform: 'windows', id: newId);
      final String rc = _read(root, 'windows/runner/Runner.rc');
      expect(rc, contains('"CompanyName", "digital.sigmadev"'));
      expect(rc, isNot(contains('com.example')));
    });

    test('Tizen: package and appid in tizen-manifest.xml', () {
      final Directory root = _project('name: shop_app\n');
      _write(root, 'tizen/tizen-manifest.xml',
          '<manifest package="com.example.shop_app" version="1.0.0">\n    <ui-application appid="com.example.shop_app" exec="runner"/>\n</manifest>\n');
      dvApplyAppId(root: root.path, platform: 'tizen', id: newId);
      final String manifest = _read(root, 'tizen/tizen-manifest.xml');
      expect(manifest, contains('package="$newId"'));
      expect(manifest, contains('appid="$newId"'));
    });

    test('webOS: id in meta/appinfo.json, lowercase and hyphenated', () {
      final Directory root = _project('name: shop_app\n');
      _write(root, 'webos/meta/appinfo.json',
          '{\n    "id": "com.flutter.app.shop_app",\n    "version": "1.0.0"\n}\n');
      dvApplyAppId(root: root.path, platform: 'webos', id: newId);
      expect(_read(root, 'webos/meta/appinfo.json'),
          contains('"id": "digital.sigmadev.shop-app"'));
    });

    test('tvOS: bundle ids in the tvos project', () {
      final Directory root = _project('name: shop_app\n');
      _write(root, 'tvos/Runner.xcodeproj/project.pbxproj',
          '				PRODUCT_BUNDLE_IDENTIFIER = com.example.shopApp;\n');
      dvApplyAppId(root: root.path, platform: 'tvos', id: newId);
      expect(_read(root, 'tvos/Runner.xcodeproj/project.pbxproj'),
          contains('PRODUCT_BUNDLE_IDENTIFIER = digital.sigmadev.shopApp;'));
    });
  });

  group('dartvel doctor flags placeholder ids', () {
    test('no id is flagged with the fix', () {
      final Directory root = _project('name: shop\ndartvel:\n  ota: false\n');
      final List<String> lines = dvAppIdDoctorLines(root.path);
      expect(lines.first, startsWith('[!]'));
      expect(lines.join('\n'), contains('dartvel.app.id'));
    });

    test('a placeholder is flagged', () {
      final Directory root = _project('name: shop\ndartvel:\n  org: com.example\n');
      expect(dvAppIdDoctorLines(root.path).first, allOf(startsWith('[!]'), contains('com.example.shop')));
    });

    test('a real id passes, and a stale native folder is named', () {
      final Directory root = _project(
          'name: shop\ndartvel:\n  app:\n    id: digital.sigmadev.shop\n');
      _write(root, 'android/app/build.gradle.kts',
          'android {\n  namespace = "com.example.shop"\n  defaultConfig { applicationId = "com.example.shop" }\n}\n');
      final List<String> lines = dvAppIdDoctorLines(root.path);
      expect(lines.first, allOf(startsWith('[+]'), contains('digital.sigmadev.shop')));
      expect(lines.skip(1).join('\n'), allOf(contains('[!]'), contains('android')));
    });
  });

  group('dartvel create never writes com.example', () {
    test('--domain becomes the reverse-domain id', () {
      expect(
        dvCreateAppId(projectName: 'shop', domain: 'sigmadev.digital'),
        'digital.sigmadev.shop',
      );
    });

    test('--org is used as given', () {
      expect(dvCreateAppId(projectName: 'shop', org: 'digital.sigmadev'),
          'digital.sigmadev.shop');
    });

    test('the developer config gives the default organisation', () {
      final Directory home = Directory.systemTemp.createTempSync('dv_home_');
      addTearDown(() => home.deleteSync(recursive: true));
      _write(home, '.dartvel/config.yaml', 'domain: acme.dev\n');
      expect(dvCreateAppId(projectName: 'shop', home: home.path),
          'dev.acme.shop');
    });

    test('nothing given and nobody to ask: no id, never com.example', () {
      final Directory home = Directory.systemTemp.createTempSync('dv_home_');
      addTearDown(() => home.deleteSync(recursive: true));
      expect(dvCreateAppId(projectName: 'shop', home: home.path), isNull);
    });

    test('asks, and asks again when the answer is a placeholder', () {
      final Directory home = Directory.systemTemp.createTempSync('dv_home_');
      addTearDown(() => home.deleteSync(recursive: true));
      final List<String> answers = <String>['example.com', 'sigmadev.digital'];
      final List<String> asked = <String>[];
      final String? id = dvCreateAppId(
        projectName: 'shop',
        home: home.path,
        ask: (String question) {
          asked.add(question);
          return answers.removeAt(0);
        },
      );
      expect(id, 'digital.sigmadev.shop');
      expect(asked, hasLength(2));
    });

    test('--org com.example is refused, not written', () {
      expect(
        () => dvCreateAppId(projectName: 'shop', org: 'com.example'),
        throwsA(isA<FormatException>()),
      );
    });

    test('create with no organisation, non-interactively, writes nothing', () async {
      final Directory home = Directory.systemTemp.createTempSync('dv_home_');
      final Directory parent = Directory.systemTemp.createTempSync('dv_create_');
      addTearDown(() {
        home.deleteSync(recursive: true);
        parent.deleteSync(recursive: true);
      });
      final String target = p.join(parent.path, 'shop');
      final CommandRunner<void> runner = CommandRunner<void>('dartvel', 'x')
        ..addCommand(InitCommand(home: home.path));
      final int before = exitCode;
      await runner.run(<String>['create', target]);
      expect(exitCode, isNot(0));
      exitCode = before;
      expect(File(p.join(target, 'pubspec.yaml')).existsSync(), isFalse);
    });
  });
}
