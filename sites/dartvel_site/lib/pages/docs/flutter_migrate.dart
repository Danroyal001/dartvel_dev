import 'package:flutter/material.dart';

import '../../components/docs_article.dart';
import '../../components/docs_cli_command.dart';
import '../../components/docs_status.dart';
import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Migrating a plain Flutter app to Dartvel',
  description:
      'Convert an existing Flutter application to a Dartvel project with `dartvel flutter migrate`. '
      'Routes, state management, HTTP calls, and platform channels are automatically mapped to Dartvel equivalents.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsFlutterMigratePage(BuildContext context) => DocsArticle(
  page: DVRoutes.docsfluttermigrate,
  lead: const <String>[
    '`dartvel flutter migrate` converts a plain Flutter application into a Dartvel project. '
    'It analyzes your Flutter code using AST parsing (not regex) and generates a new Dartvel project '
    'with typed routes, signals for state management, backend function stubs, and FFI bindings for platform channels.',
    'This is a **PRO-only** command: it requires a valid Dartvel Pro subscription. '
    'The entitlement is checked via `DARTVEL_ENTITLEMENT` environment variable or `~/.dartvel/entitlement.jwt`.',
  ],
  sections: <DocsSection>[
    DocsSection(
      id: 'overview',
      title: 'What gets migrated',
      children: <Widget>[
        const DocsPara(
          'The migration analyzes your Flutter project and converts:'
        ),
        const DocsBullets(<String>[
          'Routes: MaterialApp routes, go_router GoRoute definitions, and Navigator.pushNamed calls → typed Dartvel pages with DVRoutes',
          'State management: Provider (ChangeNotifierProvider), Riverpod (StateNotifierProvider), ValueNotifier, and Bloc → Dartvel signals (`context.signal`, `DV.global`)',
          'HTTP calls: http/dio GET, POST, PUT, PATCH, DELETE calls → `@DVBackendFunction` stubs with suggested names',
          'Platform channels: MethodChannel, EventChannel, BasicMessageChannel → FFI binding stubs with implementation notes',
          'Dependencies: pubspec.yaml dependencies copied with version placeholders',
          'Assets: All assets from pubspec.yaml copied to the new project',
        ]),
        const DocsPara(
          'Widgets are kept as-is in the generated page stubs. You will need to replace the placeholder content '
          'with your actual widget trees.'
        ),
      ],
    ),
    DocsSection(
      id: 'usage',
      title: 'Usage',
      children: <Widget>[
        const DocsCliEntry(DocsCliCommand(
          name: 'dartvel flutter migrate',
          description: 'Convert a plain Flutter app to a Dartvel project (PRO only).',
          options: <String>[
            '    --dry-run        Print the migration plan and write nothing.',
            '    --entitlement    Override the entitlement token (default: DARTVEL_ENTITLEMENT or ~/.dartvel/entitlement.jwt)',
          ],
        )),
        const DocsPara(
          'Run from the parent directory of both projects:'
        ),
        const DocsCode('dartvel flutter migrate ../my_flutter_app ../my_dartvel_app'),
        const DocsPara(
          'The source Flutter app is never modified. A new Dartvel project is created at the destination path.'
        ),
      ],
    ),
    DocsSection(
      id: 'dry-run',
      title: 'Dry run',
      children: <Widget>[
        const DocsPara(
          'Use `--dry-run` to see what would be migrated without writing any files:'
        ),
        const DocsCode('dartvel flutter migrate ../my_flutter_app ../my_dartvel_app --dry-run'),
        const DocsPara(
          'This prints the migration plan showing routes found, state providers detected, '
          'HTTP calls identified, and platform channels found.'
        ),
      ],
    ),
    DocsSection(
      id: 'entitlement',
      title: 'Pro entitlement',
      children: <Widget>[
        const DocsPara(
          'This command requires a Dartvel Pro subscription. The entitlement is checked via:'
        ),
        const DocsBullets(<String>[
          'Environment variable: `DARTVEL_ENTITLEMENT` (recommended for CI)',
          'File: `~/.dartvel/entitlement.jwt` (for local development)',
        ]),
        const DocsPara(
          'Get your entitlement token at https://dartvel.dev/pricing. In development mode, '
          'any non-empty token is accepted for testing.'
        ),
      ],
    ),
    DocsSection(
      id: 'output',
      title: 'Generated project structure',
      children: <Widget>[
        const DocsPara(
          'The generated Dartvel project has this structure:'
        ),
        const DocsCode('''my_dartvel_app/
├── lib/
│   ├── main.dart                 # Entry point with createDartvelApp()
│   ├── pages/
│   │   ├── home.page.dart        # One page per Flutter route
│   │   ├── counter.page.dart
│   │   └── settings.page.dart
│   ├── models/
│   │   ├── counter_model.dart    # One model per state provider
│   │   └── user_model.dart
│   ├── backend/
│   │   └── functions/
│   │       ├── get_posts_1.dart  # One function per HTTP endpoint
│   │       └── post_posts.dart
│   ├── services/
│   │   └── native_channel_x.dart # FFI stubs for platform channels
│   └── components/
├── assets/                       # Copied from Flutter app
├── pubspec.yaml                  # With Dartvel dependencies
├── analysis_options.yaml
├── .gitignore
├── README.md
└── MIGRATION-REPORT.md           # Detailed conversion report'''),
      ],
    ),
    DocsSection(
      id: 'migration-report',
      title: 'Migration report',
      children: <Widget>[
        const DocsPara(
          'A `MIGRATION-REPORT.md` is generated with:'
        ),
        const DocsBullets(<String>[
          'Conversion percentage (items converted / items detected)',
          'Routes converted 1:1 with source file:line references',
          'State management mapped to suggested signal types',
          'HTTP calls grouped by suggested backend function',
          'Platform channels with FFI binding names',
          'Gaps requiring manual work (page content, function bodies, FFI implementations)',
          'Next steps checklist',
        ]),
      ],
    ),
    DocsSection(
      id: 'next-steps',
      title: 'After migration',
      children: <Widget>[
        const DocsPara(
          'After running the migration:'
        ),
        const DocsBullets(<String>[
          '`cd <destination>`',
          '`flutter pub get` to resolve dependencies',
          '`dartvel routes` to generate the client (dartvel_client)',
          '`dartvel dev` to start the development server',
          'Review and implement backend function stubs',
          'Define model fields for state management based on original app',
          'Implement FFI bindings for platform channels using ffigen',
          'Run `dart analyze` to verify the project compiles',
        ]),
      ],
    ),
    DocsSection(
      id: 'limitations',
      title: 'Limitations & known gaps',
      children: <Widget>[
        const DocsBullets(<String>[
          'Page widget content is not migrated — only route structure and page stubs are generated',
          'Complex state logic (reducers, effects, computed values) needs manual migration',
          'Backend function bodies are stubs — you must implement the actual logic',
          'FFI bindings for platform channels are placeholders — you must use ffigen to generate actual bindings',
          'Navigation guards/middleware need manual implementation',
          'Authentication/authorization on backend functions needs to be added manually',
          'Request/response DTOs for backend functions need to be defined as models',
        ]),
      ],
    ),
    DocsSection(
      id: 'status',
      title: 'Status',
      children: <Widget>[
        DocsStatus(
          'Flutter Migration',
          missing: <String>[
            'Only regex-based analysis (not full AST) — some edge cases may be missed',
            'Bloc/Cubit detection is partial — only BlocProvider/CubitProvider detected',
            'Dio interceptors and advanced HTTP client configurations not detected',
            'EventChannel/BasicMessageChannel method extraction is basic',
            'Generated page stubs use placeholder content',
          ],
        ),
      ],
    ),
  ],
);