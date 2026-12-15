import 'package:material_ui/material_ui.dart';

import '../../components/site.dart';
import '../../dartvel_client/dartvel_client.dart';

// Which targets Dartvel Cloud builds today. The target lists follow
// docs/build-targets.md (what a worker came back with) and what the Cloud
// service takes now. A target the service refuses is not listed as built
// there, even where a CI run once built it. No prices are copied here: the
// plans are on /cloud.
@DVPage(
  title: 'Build on Dartvel Cloud',
  description:
      'Build with dartvel build --cloud for a target whose toolchain '
      'is not on your machine, such as iOS without a Mac. Which targets build '
      'on Cloud today, which do not, and that store upload is not open.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsCloudBuildsPage(BuildContext context) => const DocsArticle(
  page: DVRoutes.docscloudbuilds,
  lead: <String>[
    'Build for a target whose toolchain is not on your machine: an iOS '
        'app without a Mac, an Android app without the Android SDK.',
    'Cloud builds need a paid plan, and only some targets build there '
        'today. This page says which, and what stays on your own machine.',
  ],
  sections: <DocsSection>[
    DocsSection(
      id: 'how',
      title: 'How a cloud build runs',
      children: <Widget>[
        DocsShell(<String>[
          'export DARTVEL_CLOUD_TOKEN=...',
          'dartvel build android --cloud',
          'dartvel build ios --cloud',
          'dartvel build web-server --cloud',
        ]),
        Bullets(<String>[
          '`--cloud` zips your project, sends it to a worker that runs the '
              'target\'s operating system, and the worker runs the same '
              '`dartvel build <target>` with `--auto-install`.',
          'The log streams to your terminal. The result downloads into '
              '`build/cloud/<target>`, and a file is kept only when its '
              'size and SHA-256 match what the worker reports.',
          'What is sent is your source without build output, tool caches '
              'or `.env` files. In a git repository it is the files git '
              'tracks plus untracked ones that are not ignored.',
        ]),
      ],
    ),
    DocsSection(
      id: 'account',
      title: 'The token, the plan and the exit codes',
      children: <Widget>[
        Bullets(<String>[
          'The token comes from your Dartvel Cloud account. Set '
              '`DARTVEL_CLOUD_TOKEN`, which keeps it out of shell history, '
              'or pass `--cloud-token`.',
          'Every cloud build is paid, with no free tier. Building on your '
              'own machines stays free. Plans and prices are on the Cloud '
              'page.',
          'Exit codes: 0 built and downloaded, 1 the build failed, 64 '
              'usage or a target Cloud does not build, 65 Cloud refused '
              'the request, 69 Cloud was unreachable, 77 no token or no '
              'plan, 78 the project is not ready.',
        ]),
        GhostLink('Plans on the Cloud page', '/cloud'),
      ],
    ),
    DocsSection(
      id: 'targets',
      title: 'What builds on Cloud today',
      children: <Widget>[
        DocsText('Open on a paid plan:'),
        DocsTable(
          columns: <String>['Target', 'Worker', 'What comes back'],
          rows: <List<String>>[
            <String>['web', 'Linux', 'The web build'],
            <String>[
              'web-server',
              'Linux',
              'The server binary. `--cloud-os` names the worker\'s '
                  'operating system, which is the one the binary runs on, '
                  'and defaults to linux',
            ],
            <String>[
              'android',
              'Linux',
              'An APK, or an App Bundle with `--format aab`',
            ],
            <String>['linux', 'Linux', 'The desktop app as a tarball'],
            <String>['ios', 'macOS', 'The app, unsigned for a device'],
            <String>['macos', 'macOS', 'The app bundle'],
            <String>[
              'tvos',
              'macOS',
              'A simulator build. It must be asked for with `--simulator`; a '
                  'device build is refused before anything is sent',
            ],
          ],
        ),
        DocsText('Not open on Cloud today:'),
        DocsTable(
          columns: <String>['Target', 'Where it stands'],
          rows: <List<String>>[
            <String>[
              'windows',
              'The service can build it, and it is closed for now',
            ],
            <String>[
              'tizen, sony-elinux',
              'Built end to end in a test of the service, and refused '
                  'by the live service today. Build them on your own '
                  'machine',
            ],
            <String>[
              'fireos, linux-cli, chrome-extension, firefox-extension, '
                  'vscode',
              'The CLI accepts the names. The live service does not '
                  'take them today. Build them on your own machine',
            ],
            <String>[
              'webos, fuchsia',
              'Not on Cloud. Their embedders ship a Dart below '
                  'Dartvel\'s floor, so no build finishes anywhere',
            ],
          ],
        ),
        ExternalLink('Read what each target came back with', kBuildTargetsUrl),
      ],
    ),
    DocsSection(
      id: 'signing',
      title: 'Signing keys',
      children: <Widget>[
        DocsShell(<String>[
          'dartvel key cloud android-keystore ./upload.jks',
          'dartvel key cloud',
          'dartvel key cloud android-keystore --delete',
        ]),
        Bullets(<String>[
          '`dartvel key cloud <name> <file>` keeps a signing credential '
              'for this project on Cloud. With no name it lists them by '
              'name, never by value, and `--delete` removes one.',
          'A release Android build is signed with the key you keep '
              'there. Signing a build for an iPhone or the App Store is '
              'not available from Cloud.',
        ]),
      ],
    ),
    DocsSection(
      id: 'stores',
      title: 'Store upload is not open',
      children: <Widget>[
        DocsText(
          'Cloud returns the App Bundle or the app. It does not '
          'upload either to a store. `dartvel deploy --store play '
          '--cloud` exists in the CLI, and the service refuses it.',
        ),
        DocsShell(<String>[
          'dartvel build android --cloud --format aab',
          'dartvel deploy --store play',
        ]),
        DocsText(
          'Download the artifact, then run `dartvel deploy '
          '--store` on your own machine.',
        ),
      ],
    ),
    DocsSection(
      id: 'status',
      title: 'Status',
      children: <Widget>[
        DocsStatus(
          'Dartvel Cloud',
          missing: <String>[
            'Store upload from Cloud and managed iOS signing are not open. '
                'Managed signing is tested against a stand-in for App Store '
                'Connect only.',
            'Tizen, Sony eLinux, the extension targets and Windows do not '
                'build on Cloud today.',
            'webOS and Fuchsia cannot build on Cloud or anywhere else yet.',
          ],
        ),
      ],
    ),
  ],
);
