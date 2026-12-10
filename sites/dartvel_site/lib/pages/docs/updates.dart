import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

// Over-the-air updates. The status box follows the "absent" note of the
// "OTA Updates" entry in docs/spec-status.json, and the commands are the ones
// `dartvel updates --help` prints (docs_cli_reference.dart).
@DVPage(
  title: 'Over-the-air updates for Dartvel apps',
  description:
      'Ship a Dart fix to installed apps without a store release: '
      'dartvel updates with Shorebird or with your own web-server binary, and '
      'DV.Updates in the app. Android is proven; applying a patch on an '
      'iPhone is not.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsUpdatesPage(BuildContext context) => const DocsArticle(
  page: DVRoutes.docsupdates,
  lead: <String>[
    'Ship a Dart fix to apps people already installed, without a store '
        'release.',
    'Patches go through Shorebird or through your own web-server binary. '
        'Android is proven end to end. Applying a patch on an iPhone is '
        'not proven yet.',
  ],
  sections: <DocsSection>[
    DocsSection(
      id: 'what',
      title: 'What it is, and what it is not',
      children: <Widget>[
        Bullets(<String>[
          'A patch is the difference between your app\'s compiled Dart '
              'code and the release it patches. The device downloads it, '
              'checks its SHA-256 and runs it from the next launch.',
          'It cannot change native code, plugins, permissions or the '
              'manifest. A change like that is a new store release.',
          'Each store has its own rules about downloaded code. Read them '
              'before you ship a patch.',
          'Page bundles are separate. They are data, they apply on every '
              'target with `DV.Updates.applyPages`, and they need none of '
              'the patch machinery below.',
        ]),
      ],
    ),
    DocsSection(
      id: 'commands',
      title: 'Release, patch and roll back',
      children: <Widget>[
        DocsShell(<String>[
          'dartvel updates release --platform android',
          'dartvel updates patch --platform android',
          'dartvel updates rollback --release-version 1.2.0 --patch-number 3',
        ]),
        Bullets(<String>[
          '`release` builds the version people install and records it. '
              '`patch` builds again and publishes the difference to that '
              'release. `rollback` takes a patch back, and devices drop it. '
              '`push` is an alias of `patch`.',
          'By default these drive Shorebird\'s code push tool, whose '
              'updater is built into the engine of a release build. '
              '`--dry-run` prints the Shorebird commands and runs none of '
              'them.',
          '`--platform` takes android or ios, and repeats. Arguments after '
              '`--` go to the build.',
        ]),
      ],
    ),
    DocsSection(
      id: 'own-server',
      title: 'Patch from your own server',
      children: <Widget>[
        DocsText(
          'With `--patch-source`, releases and patches are '
          'published into a patch source your own web-server binary '
          'serves, and no Shorebird account is involved.',
        ),
        DocsShell(<String>[
          '# the token the server was started with',
          'export DARTVEL_UPDATES_TOKEN=...',
          'dartvel updates release --patch-source https://app.example.com/ '
              '--public-key public.pem',
          'dartvel updates patch --patch-source https://app.example.com/ '
              '--private-key private.pem',
          'dartvel updates rollout --release-version 1.2.0 --patch-number 3 '
              '--percent 25 --patch-source https://app.example.com/',
        ]),
        Bullets(<String>[
          'Put your server\'s address in `shorebird.yaml` as `base_url`. '
              'The web-server binary then answers the updater\'s check, '
              'serves patch downloads with range resume, counts installs, '
              'and keeps patches under DARTVEL_UPDATES_DIR (default '
              '.dartvel/updates).',
          'The server publishes and rolls back only when it was started '
              'with DARTVEL_UPDATES_TOKEN and the request carries it. '
              'The commands refuse before they publish a patch with no '
              'release made here, a patch built by another engine than '
              'its release, a URL with no token, and an app that does not '
              'bundle `shorebird.yaml` or lacks the INTERNET permission.',
          '`--public-key` builds an RSA key into the release, and '
              '`--private-key` signs each patch. A device then boots only '
              'patches that verify, and the server refuses the rest. '
              '`--channel` picks the channel, and `--rollout` the share '
              'of devices a patch reaches first.',
          'The build uses Shorebird\'s Flutter at your project\'s Flutter '
              'version. `--auto-install` fetches it and the patch tool '
              'without asking, which is the default in CI.',
        ]),
      ],
    ),
    DocsSection(
      id: 'in-the-app',
      title: 'Check, apply and roll back in the app',
      children: <Widget>[
        CodeBlock(<String>[
          'final DVUpdateInfo update = await DV.Updates.check();',
          'if (update.available) {',
          '  await DV.Updates.apply(update: update);',
          '}',
          '',
          '// Apply a rollback that was published for this release.',
          'await DV.Updates.rollback();',
        ]),
        Bullets(<String>[
          '`check` answers with every rule below already applied. '
              '`available` is true only when this device should apply the '
              'update now, and `hold` says why when it is false.',
          '`apply` installs the patch for the next launch and throws with '
              'the updater\'s own message when it fails. It also throws '
              'when you pass an update that was held back. A successful '
              '`apply` or `rollback` clears the app\'s cached rendered '
              'pages.',
          'Channels are production, beta, staging and development. Pass '
              'one as `channel:` to `check`, `apply` and `rollback`.',
          'On an engine without Shorebird\'s updater nothing is '
              'registered, and `check` throws.',
        ]),
      ],
    ),
    DocsSection(
      id: 'rules',
      title: 'What decides whether a device updates',
      children: <Widget>[
        DocsTable(
          columns: <String>['Rule', 'What it does', 'Held back as'],
          rows: <List<String>>[
            <String>[
              'Staged rollout',
              'A patch reaches a share of the release\'s devices. A device '
                  'gets the same answer every time, and a growing share '
                  'keeps every device it already had. Name the device with '
                  '`DVUpdates.identifyDevice(id)`, using an id that '
                  'survives restarts.',
              'rollout',
            ],
            <String>[
              'Pinned version',
              '`lockVersion(version)` makes `apply` refuse any other '
                  'update until `unlockVersion()`.',
              'versionLock',
            ],
            <String>[
              'Skipped version',
              '`skipImmediateNextVersion(version)` declines exactly that '
                  'version and no other.',
              'skipped',
            ],
            <String>[
              'Kiosk window',
              'A kiosk applies updates only inside its maintenance window, '
                  'or only while staff are present, as its policy says.',
              'maintenanceWindow or staffMode',
            ],
            <String>[
              'Required update',
              'A minimum supported version. It is not staged, a pin or a '
                  'skip does not hold it, and on a kiosk outside its '
                  'window it resets the session first.',
              'not held',
            ],
          ],
        ),
      ],
    ),
    DocsSection(
      id: 'pages',
      title: 'Page bundles',
      children: <Widget>[
        DocsText(
          '`DV.Updates.applyPages(from: uri)` fetches a page bundle '
          'and installs it. With `signedBy`, the P-256 public key the '
          'bundles are sealed with, only a bundle that verifies is '
          'applied and anything else throws. A pinned version declines '
          'a bundle of another version. The result says what happened, '
          'so you can report it.',
        ),
      ],
    ),
    DocsSection(
      id: 'cloud',
      title: 'Hosted patches',
      children: <Widget>[
        DocsText(
          'Dartvel Cloud hosts signed patches too, with channels, '
          'staged rollout, pause and rollback. Serving them from your '
          'own binary stays free.',
        ),
        DVBox.wrapLine(
          <Widget>[
            GhostLink('Dartvel Cloud', '/cloud'),
            GhostLink('Build on Dartvel Cloud', '/docs/cloud-builds'),
          ],
          spacing: 20,
          crossAlign: .center,
        ),
      ],
    ),
    DocsSection(
      id: 'status',
      title: 'Status',
      children: <Widget>[
        DocsStatus(
          'OTA Updates',
          missing: <String>[
            'Android is proven: CI releases the example, patches it into '
                'its running web-server binary and checks that an emulator '
                'applies the patch after a relaunch.',
            'Applying a patch on an iPhone is not proven. It needs a '
                'physical device and a signing team, and a simulator '
                'cannot take a patch.',
            'The iOS release and patch commands exist for your own server '
                'and run on a Mac. Their tests fake Shorebird\'s tools, and no '
                'device has run one.',
          ],
        ),
      ],
    ),
  ],
);
