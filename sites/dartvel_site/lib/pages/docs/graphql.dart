import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Dartvel GraphQL and OpenAPI endpoints',
  description: 'Your backend functions already have an OpenAPI document, '
      'and the generated backend serves a GraphQL endpoint for the fields '
      'you register. Models get generated GraphQL fields in the app\'s '
      'client.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsGraphqlPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docsgraphql,
      lead: <String>[
        'Your backend functions already have an OpenAPI document, and the '
            'generated backend serves a GraphQL endpoint for the fields you '
            'register.',
        'Both are served with no setup.',
        'The webhook events you send get an AsyncAPI document the same way.',
      ],
      sections: <DocsSection>[
        DocsSection(
          id: 'endpoints',
          title: 'The endpoints',
          children: <Widget>[
            DocsTable(columns: <String>[
              'Endpoint',
              'Serves',
            ], rows: <List<String>>[
              <String>['POST /api/graphql', 'Queries and mutations'],
              <String>['GET /api/graphql/schema', 'The schema as SDL'],
              <String>['POST /api/graphql/stream', 'Subscriptions as server-sent '
                  'events'],
              <String>['GET /api/openapi.json', 'OpenAPI 3.1 for your backend '
                  'functions'],
              <String>['GET /api/asyncapi.json', 'AsyncAPI 3.0 for the webhook '
                  'events you send'],
            ]),
          ],
        ),
        DocsSection(
          id: 'models',
          title: 'Query your models',
          children: <Widget>[
            Bullets(<String>[
              'Each model with a key gets a generated type, list and single '
                  'queries, and save and delete mutations. They are '
                  'registered in the app\'s client today; a server route does '
                  'not read or write a model through them yet.',
              'Sensitive fields are left out of the schema.',
              'Every resolver checks the model\'s policy.',
            ]),
            DocsStatus('Authorization', missing: <String>[
              'The generated GraphQL fields are registered in the client '
                  'only, so the server\'s /api/graphql does not serve them.',
            ]),
          ],
        ),
        DocsSection(
          id: 'fields',
          title: 'Add your own fields',
          children: <Widget>[
            DocsCode('graphql-field'),
            DocsText('DVGraphQLField also takes args, cost, pageSize and '
                'policy.'),
          ],
        ),
        DocsSection(
          id: 'limits',
          title: 'Set limits',
          children: <Widget>[
            DocsYaml('yaml-graphql'),
            Bullets(<String>[
              'maxDepth and maxCost take a number or auto.',
              'introspection is development, never or authenticated.',
              'persistedQueries is off, prefer or require.',
            ]),
          ],
        ),
        DocsSection(
          id: 'import',
          title: 'Go the other way: generate a client from a spec',
          children: <Widget>[
            DocsShell(<String>[
              'dartvel import openapi openapi.yaml --dry-run',
              'dartvel import postman collection.json',
            ]),
          ],
        ),
        DocsSection(
          id: 'status',
          title: 'Status',
          children: <Widget>[
            DocsStatus('APIs'),
          ],
        ),
      ],
    );
