import 'package:flutter/material.dart';

import '../../components/docs_cli_command.dart';
import '../../components/docs_cli_reference.dart';
import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Dartvel CLI reference: every command and flag',
  description:
      'Every dartvel command and flag, taken from the CLI itself: '
      'create, dev, build, deploy, db and test, matching what dartvel '
      '--help prints.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsCliPage(BuildContext context) => DocsArticle(
  page: DVRoutes.docscli,
  lead: const <String>[
    'Every dartvel command, with its flags, as `dartvel --help` prints them.',
    'This page is generated from the CLI\'s command table on each change.',
    'dartvel upgrade installs the latest packaged CLI after SHA-256 verification. '
        'Framework transaction compensations restore the previous binary and PATH '
        'if installation, PATH configuration or stale-copy cleanup fails. '
        'Open a new terminal to refresh PATH. Windows retires locked old binaries '
        'on a later invocation. dartvel update uses the same flow. '
        'Inside a Dartvel project upgrade also updates hosted dependencies and SDK '
        'minimums, runs pub get and regenerates the client. Failure restores the '
        'project and CLI together. Path/git sources and overrides stay unchanged. '
        'Use --no-project for CLI-only upgrades; outside a project it skips silently. '
        '--plan previews the same dependency and SDK edits without writing them.',
  ],
  sections: <DocsSection>[
    for (final DocsCliCommand command in kCliCommands)
      DocsSection(
        id: command.name,
        title: 'dartvel ${command.name}',
        children: <Widget>[DocsCliEntry(command: command)],
      ),
    const DocsSection(
      id: 'status',
      title: 'Status',
      children: <Widget>[
        DocsStatus(
          'CLI',
          missing: <String>[
            'No crashes or meters commands, and no deploy --plan or deploy '
                'rollback.',
            'No branch-deployment logs or captured-mail view.',
            'No application commands declared with an annotation.',
          ],
        ),
      ],
    ),
  ],
);
