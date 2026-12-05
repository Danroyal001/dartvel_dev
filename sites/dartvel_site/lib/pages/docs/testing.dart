import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Testing Dartvel apps with DV.Test fakes',
  description: 'Test mail, HTTP calls, jobs and models without a network or a '
      'server. Each DV.Test fake returns an object you can assert on.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsTestingPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docstesting,
      lead: <String>[
        'Test mail, HTTP calls, jobs and models without a network or a server.',
        'Each DV.Test fake returns an object you can assert on.',
      ],
      sections: <DocsSection>[
        DocsSection(
          id: 'example',
          title: 'A test with fakes',
          children: <Widget>[
            DocsCode('testing-fakes'),
            DocsShell(<String>[
              'dartvel test',
              'dartvel test --watch',
            ]),
          ],
        ),
        DocsSection(
          id: 'fakes',
          title: 'The fakes',
          children: <Widget>[
            DocsTable(columns: <String>[
              'Call',
              'Gives you',
            ], rows: <List<String>>[
              <String>['DV.Test.fakeMail()', 'DVMemoryMailProvider, with .sent'],
              <String>['DV.Test.fakeNotifications()',
                  'DVMemoryNotificationProvider, with .sent'],
              <String>['DV.Test.fakeHttp({...})', 'DVHttpFake, with .calls, '
                  'answering from DVHttpStub'],
              <String>['DV.Test.fakeQueue()', 'An in-memory queue'],
              <String>['DV.Test.fakeDatabase()', 'MemoryDVDatabaseAdapter'],
              <String>['DV.Test.fakeStorage()', 'DVMemoryFileStorageAdapter'],
              <String>['DV.Test.fakeAuthUser()', 'A DVAuthUser for asUser(...)'],
              <String>['DV.Test.withSecrets({...}, body)', 'Secrets for the '
                  'length of body'],
              <String>['DV.Test.fakeAI()', 'LocalDVAIAdapter, with no '
                  'provider called'],
              <String>['DV.Test.fakeNativeBinding(name, handler)', 'An answer '
                  'for one DV.Platform binding'],
              <String>['DV.Test.fakeWindowing(capability)', 'The windowing a '
                  'test declares, instead of the host\'s'],
              <String>['DV.Test.fake3D() and DV.Test.fakeXR(...)', 'A 3D scene '
                  'without a GPU, and a fake XR device'],
            ]),
            Bullets(<String>[
              'DVHttpStub has json, text, status, timeout, error and sequence.',
              'A host with no stub fails the call, so a test never reaches the '
                  'network.',
              'There is no cache fake: in a test DV.Cache is in memory. Call '
                  'DV.Cache.delete(DVCache.all) in setUp.',
            ]),
          ],
        ),
        DocsSection(
          id: 'factories',
          title: 'Make records with generated factories',
          children: <Widget>[
            DocsCode('testing-factories'),
            Bullets(<String>[
              'Every @DVModel gets a Factory class with create, createMany and '
                  'admin.',
              'Ids, emails and slugs carry a sequence, so two records never '
                  'share one.',
              'resetSequence starts the count again, so a snapshot comes out '
                  'the same on every run.',
            ]),
          ],
        ),
        DocsSection(
          id: 'modes',
          title: 'Run one kind of test',
          children: <Widget>[
            DocsShell(<String>[
              'dartvel test e2e',
              'dartvel test golden --update-goldens',
              'dartvel test --total-shards 4 --shard-index 0',
            ]),
            DocsTable(columns: <String>[
              'Mode',
              'Looks in',
            ], rows: <List<String>>[
              <String>['unit (the default)', 'test'],
              <String>['e2e', 'test/e2e, then integration_test'],
              <String>['golden', 'test/golden or test/goldens'],
              <String>['native', 'test/native, test/ffi or test/jni'],
              <String>['accessibility', 'test/accessibility or test/a11y'],
              <String>['release', 'test/release, then the e2e folders, then '
                  'test'],
            ]),
            DocsText('A mode with no tests says so and lists where it looked. '
                'It never runs the whole suite under that mode\'s name.'),
          ],
        ),
        DocsSection(
          id: 'reset',
          title: 'Reset between tests',
          children: <Widget>[
            DocsText('DV.Test has resetQueues, resetMail, resetNotifications, '
                'resetPolicies, resetCacheTags, resetAuth, resetStorage, resetAI '
                'and resetNativeBindings. Call DVHttp.reset after an HTTP fake.'),
          ],
        ),
        DocsSection(
          id: 'tooltips',
          title: 'Find a control by its tooltip',
          children: <Widget>[
            DocsText('In a widget test, find a Dartvel control by its tooltip '
                'with `find.dvTooltip(\'Save\')` from '
                '`package:dartvel_flutter/testing.dart`. Flutter 3.50\'s '
                '`find.byTooltip` finds nothing there: every control names '
                'itself once, by its own label, and the tooltip adds nothing to '
                'the semantics tree. `find.dvTooltip` also finds every tooltip '
                '`find.byTooltip` did. `dartvel upgrade --project` moves your '
                'tests to it.'),
            DocsText('`dartvel routes` writes `test/flutter_test_config.dart`, which '
                'loads every page before your tests run, so a widget test can '
                'show any page. Keep your own version by deleting its first '
                'line.'),
          ],
        ),
        DocsSection(
          id: 'status',
          title: 'Status',
          children: <Widget>[
            DocsStatus('Testing'),
          ],
        ),
      ],
    );
