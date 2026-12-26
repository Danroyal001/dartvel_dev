import 'package:material_ui/material_ui.dart';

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
    'On an interactive terminal, plain `dartvel` opens the Dartvel TUI when '
        '`dartvel-tui` is installed: the project\'s routes, data models and '
        'build targets, with doctor, generate, build and dev a keypress away. '
        'Without a terminal or without it, `dartvel` prints the help as before; '
        '`dartvel --tui` asks for it and says where to get it. The `dartvel-tui` '
        'binary is not published yet: its terminal build is still blocked.',
    'The CLI is itself a Dartvel program: its commands are typed @DVCommand '
        'functions, generated into its command table by the same `dartvel routes` '
        'that generates an application (all but build, deploy, preview and metrics, '
        'which are still hand-written).',
    '`dartvel upgrade` installs the latest packaged CLI after SHA-256 verification. '
        'Framework transaction compensations restore the previous binary and PATH '
        'if installation, PATH configuration or stale-copy cleanup fails. '
        'Open a new terminal to refresh PATH. Windows retires locked old binaries '
        'on a later invocation. `dartvel update` uses the same flow. '
        '`dartvel upgrade --plan` remains a read-only project plan.',
    '`dartvel upgrade --project` moves the Dartvel packages in pubspec.yaml, and '
        'in the project\'s local modules, to the CLI\'s release and resolves them. '
        'From 3.47.0 a Dartvel version is Flutter\'s major and minor followed by '
        'Dartvel\'s own release number. Releases until 0.13.51 were numbered '
        '0.x, and a project still on 0.13.x moves across with this command, '
        'because a caret constraint on 0.13.x never reaches 3.x. '
        'It also moves the project off Flutter\'s deprecated '
        'flutter/material and flutter/cupertino libraries: it adds material_ui '
        '(and cupertino_ui where it is used) and runs Flutter\'s own '
        '`dart fix --apply --code=migrate_design_widgets`, naming any import '
        'the fix left behind.',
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
            '@DVCommand gives a program with no pages its commands through '
                'DV.run(); an application\'s own commands do not run as '
                'dartvel <name> inside its runtime yet.',
          ],
        ),
      ],
    ),
  ],
);
