import 'package:material_ui/material_ui.dart';

import '../../components/site.dart';
import '../../dartvel_client/dartvel_client.dart';

// Upgrading. Sources: docs/cli-upgrade.md, the 3.47.0 and 3.50.0 entries of
// CHANGELOG.md, and the update, upgrade and migrate-code commands
// (docs_cli_reference.dart). The status box follows "The Golden Path" in
// docs/spec-status.json.
@DVPage(
  title: 'Upgrading Dartvel and its version numbers',
  description:
      'Move a project to a new Dartvel release with dartvel update '
      'and dartvel upgrade --project, and read what the version number '
      'means: Flutter\'s major and minor, then our own release count.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsUpgradingPage(BuildContext context) => const DocsArticle(
  page: DVRoutes.docsupgrading,
  lead: <String>[
    'Move a project to a new release in two commands: update the CLI, then '
        'run `dartvel upgrade --project` in the project.',
    'A Dartvel version is Flutter\'s major and minor followed by our own '
        'release number.',
  ],
  sections: <DocsSection>[
    DocsSection(
      id: 'version',
      title: 'What the version number means',
      children: <Widget>[
        Bullets(<String>[
          'A version is `<Flutter major>.<Flutter minor>.<Dartvel '
              'release>`. The first release on Flutter 3.47 was 3.47.0, and '
              'each Dartvel release on that Flutter counts up from there. '
              'The current one is $kDartvelVersion.',
          'Every published package, the CLI, the npm packages and the '
              'Homebrew formula carry the same version.',
          'Releases up to 0.13.x were numbered 0.x. A caret constraint on '
              '0.13.x never reaches 3.x, so `pub upgrade` alone keeps a '
              'project there and reports nothing.',
          'Each release declares the Flutter it needs, so pub picks the '
              'newest Dartvel your installed Flutter can run. To take a '
              'release built on a newer Flutter, upgrade Flutter first.',
        ]),
      ],
    ),
    DocsSection(
      id: 'cli',
      title: 'Update the CLI',
      children: <Widget>[
        DocsShell(<String>[
          'dartvel update --check',
          'dartvel update',
          'dartvel --version',
        ]),
        Bullets(<String>[
          '`dartvel update` and `dartvel upgrade` install the latest '
              'released CLI. `--check` only says whether one exists, and '
              '`--force` reinstalls even when the version matches. An '
              'already current CLI changes nothing.',
          'The download\'s SHA-256 is checked before any file changes. If '
              'a later step fails, the old binary, its permissions and '
              'your PATH are put back. Open a new terminal afterwards so '
              'the PATH is read again.',
          'Updating the CLI changes no project: no dependency moves and '
              'no migration runs.',
        ]),
      ],
    ),
    DocsSection(
      id: 'install-paths',
      title: 'Install paths and what each needs',
      children: <Widget>[
        DocsTable(
          columns: <String>['Path', 'Upgrade with', 'What it needs'],
          rows: <List<String>>[
            <String>[
              'pub',
              'dart pub global activate dartvel_cli',
              'Dart and Flutter on your machine, at the release\'s floor. '
                  'Works on every operating system',
            ],
            <String>[
              'Homebrew',
              'brew upgrade dartvel_dev',
              'Nothing else. A prebuilt binary, Linux x64 and arm64 only. '
                  'The tap is updated after each release, so it can trail '
                  'pub',
            ],
            <String>[
              'npm',
              'npm install -g dartvel_dev@latest',
              'Node, and the same Linux binary as Homebrew',
            ],
            <String>[
              'Release binary',
              'dartvel update',
              'Nothing else. Download it from the GitHub releases, which '
                  'list SHA-256 sums. `dartvel ensure-path` adds it to '
                  'your PATH',
            ],
            <String>[
              'In a project',
              'dart run dartvel_cli:dartvel',
              'dartvel_cli in dev_dependencies. It runs the version the '
                  'project pins, and the first run compiles it',
            ],
          ],
        ),
        Bullets(<String>[
          'Prebuilt binaries are Linux only today. On macOS and Windows, '
              'install with pub.',
          'A pub install upgrades with `dart pub global activate`. '
              '`dartvel update` is for the binary installs.',
        ]),
        ExternalLink('Download a release', kReleasesUrl),
      ],
    ),
    DocsSection(
      id: 'project',
      title: 'Move a project with `dartvel upgrade --project`',
      children: <Widget>[
        DocsShell(<String>[
          'dartvel upgrade --plan',
          'dartvel upgrade --project',
          'dartvel migrate-code',
          'dartvel migrate-code --apply',
        ]),
        Bullets(<String>[
          '`--plan` writes nothing. It reports what the release changes in '
              'the toolchain, dependencies, source, generated code, '
              'protocol, database, modules, plugins and deployment, and '
              'lists the files that still import Flutter\'s deprecated '
              'design libraries.',
          '`--project`, run from the project root, rewrites each hosted '
              'Dartvel constraint that excludes the CLI\'s release to a '
              'caret on it, does the same in each local module, then runs '
              'pub upgrade on the Dartvel packages. It also upgrades a '
              'package whose lock sits below the release when the '
              'constraint already admits it.',
          '`migrate-code` rewrites deprecated Dartvel names to their '
              'replacements. It is a dry run until you pass `--apply`. '
              'Generated code is rewritten by the next build.',
        ]),
        DocsNote(
          'What `--project` leaves alone',
          'Only the constraint changes: comments, order and every other '
              'dependency stay as written. A path or git dependency and a '
              'dependency override are reported and left. A project newer '
              'than the CLI is refused, so run `dartvel update` first. If '
              'the packages do not resolve, every file is put back and '
              'the resolver\'s message is printed. A module that '
              '`dartvel add` generated is left as it is, and the command '
              'names `dartvel add --refresh <id>`, which regenerates it '
              'for this release.',
        ),
      ],
    ),
    DocsSection(
      id: 'from-0',
      title: 'Moving from 0.13.x',
      children: <Widget>[
        DocsShell(<String>[
          'npm install -g dartvel_dev@latest',
          'dartvel --version',
          'cd your-project',
          'dartvel upgrade --project',
        ]),
        Bullets(<String>[
          'Install the CLI any way above, or run `dartvel update`. '
              '`dartvel --version` must print 3.47.0 or later.',
          'Install the Flutter the release needs first, then run '
              '`dartvel upgrade --project`. That is the step a caret '
              'constraint cannot do for you.',
        ]),
      ],
    ),
    DocsSection(
      id: 'v350',
      title: 'What 3.50 changed, in the order to fix it',
      children: <Widget>[
        DocsTable(
          columns: <String>['Change', 'What breaks', 'What to do'],
          rows: <List<String>>[
            <String>[
              'Flutter 3.50.0 and Dart 3.14.0 are the floor',
              'A project on an older Flutter cannot resolve the 3.50 '
                  'packages. Android projects take Flutter 3.50\'s '
                  'defaults: AGP 9.3.1, Gradle 9.5, compile and target SDK '
                  '36, minimum SDK 24',
              'Upgrade Flutter, then `dartvel upgrade --project`',
            ],
            <String>[
              'Widgets are built on `material_ui` and `cupertino_ui`',
              'Flutter 3.50 deprecates `package:flutter/material.dart` '
                  'and `package:flutter/cupertino.dart`. The new packages '
                  'are separate copies and re-export nothing, so a page left on '
                  'the old import builds against a second Material library '
                  'that the app never themes',
              '`dartvel upgrade --project` adds both packages where they '
                  'are used and runs `dart fix --apply '
                  '--code=migrate_design_widgets`. It names any import the '
                  'fix left behind and exits 1',
            ],
            <String>[
              'Widget tests find a tooltip with `find.dvTooltip`',
              '`find.byTooltip` no longer finds a Dartvel control\'s '
                  'tooltip under Flutter 3.50',
              'Import `package:dartvel_flutter/testing.dart` and use '
                  '`find.dvTooltip(\'Save\')`. `dartvel upgrade --project` '
                  'moves `test/` and `integration_test/` for you',
            ],
            <String>[
              'dart2js refuses `dart:html`, `dart:js` and `dart:js_util`',
              'A web build that still imports them stops, as the wasm '
                  'app always did',
              'Move to `package:web` and `dart:js_interop`, or set '
                  '`dartvel.web.deprecatedJsInterop: true` to allow them '
                  'again',
            ],
            <String>[
              'A release Android build ignores Intent extras from other '
                  'apps',
              'Extras another app sends to the Flutter activity no '
                  'longer reach your app',
              'Nothing to run. Check any flow another app starts yours '
                  'with',
            ],
          ],
        ),
        Bullets(<String>[
          '`dartvel routes` also writes `test/flutter_test_config.dart`, '
              'which loads every page before a widget test runs, unless '
              'your app has its own.',
        ]),
      ],
    ),
    DocsSection(
      id: 'more',
      title: 'Release notes',
      children: <Widget>[
        DocsText(
          'Every release from 3.47.0 on, with its date, is on the '
          'changelog page.',
        ),
        GhostLink('Changelog', '/docs/changelog'),
      ],
    ),
    DocsSection(
      id: 'status',
      title: 'Status',
      children: <Widget>[
        DocsStatus(
          'The Golden Path',
          missing: <String>[
            'Applying a whole project upgrade plan is not built. '
                '`--project` moves the Dartvel constraints and the design '
                'libraries. The other changes the plan lists you make '
                'yourself, with `migrate-code --apply` for source rewrites.',
          ],
        ),
      ],
    ),
  ],
);
