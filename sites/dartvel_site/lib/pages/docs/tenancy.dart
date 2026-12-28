import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Dartvel multi-tenancy: one deployment, many customers',
  description: 'Serve many customers from one deployment, each seeing only '
      'their own data. The tenant is resolved per request and carried '
      'into jobs and the cache.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsTenancyPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docstenancy,
      lead: <String>[
        'Serve many customers from one deployment, each seeing only their own '
            'data.',
        'The tenant is resolved per request and carried into jobs and the '
            'cache.',
      ],
      sections: <DocsSection>[
        DocsSection(
          id: 'resolve',
          title: 'Resolve the tenant from the request',
          children: <Widget>[
            DocsYaml('yaml-tenancy'),
            Bullets(<String>[
              'source is subdomain, header, path-prefix or query-parameter.',
              'header and queryParameter rename the header (x-tenant) and the '
                  'parameter (tenant).',
              'require: true refuses a request with no tenant.',
              'siteUrl is each tenant\'s address. A tenant\'s password-reset '
                  'and other mailed links, its canonical links and its sitemap '
                  'use it; the default tenant keeps seo.siteUrl.',
              'subdomain reads the Host header the visitor sent (acme.example.com '
                  'is acme), behind a proxy too. X-Forwarded-Host counts only from '
                  'a proxy in dartvel.server.trustedProxies.',
              'Without a dartvel.tenancy section the app has one tenant: no request '
                  'names one, whatever host it reached (shop.example.com is not a '
                  'tenant called shop).',
            ]),
          ],
        ),
        DocsSection(
          id: 'models',
          title: 'Scope a model to the tenant',
          children: <Widget>[
            DocsCode('tenancy-model'),
            Bullets(<String>[
              'The table gets a dv_tenant column, and every read and write '
                  'filters on it.',
              'A tenant-scoped model cannot have public pages.',
              'For a table with rows, run `dartvel db migrate --tenant <id>`.',
            ]),
          ],
        ),
        DocsSection(
          id: 'scope',
          title: 'Read and switch the tenant in code',
          children: <Widget>[
            DocsCode('tenancy-scope'),
            DocsText('A job dispatched inside withTenant runs in that tenant. '
                'Cache keys are prefixed with it.'),
          ],
        ),
        DocsSection(
          id: 'remove',
          title: 'Close a tenant',
          children: <Widget>[
            DocsCode('tenancy-remove'),
            Bullets(<String>[
              'remove answers how many data model rows went.',
              'Modules\' tenant-scoped tables are included, wherever the '
                  'module keeps them.',
              'The default tenant cannot be removed.',
              'Only under shared-database isolation; under the other two, drop '
                  'the tenant\'s schema or database.',
            ]),
          ],
        ),
        DocsSection(
          id: 'isolation',
          title: 'Keep tenants in separate schemas or databases',
          children: <Widget>[
            DocsTable(columns: <String>[
              'isolation',
              'Keeps tenants apart by',
            ], rows: <List<String>>[
              <String>['shared-database', 'A dv_tenant column on every scoped '
                  'table, the default'],
              <String>['schema-per-tenant', 'A schema per tenant, chosen when '
                  'each statement runs'],
              <String>['database-per-tenant', 'A database per tenant, opened '
                  'once and kept'],
            ]),
            DocsCode('tenancy-databases'),
            Bullets(<String>[
              'database-per-tenant without configureTenantDatabases is '
                  'refused, so no tenant falls back to a shared database.',
              'A misspelled isolation or source fails the build.',
            ]),
          ],
        ),
        DocsSection(
          id: 'across',
          title: 'Query across tenants on purpose',
          children: <Widget>[
            DocsNote('Planned', 'A generated cross-tenant data model query '
                'surface is not yet implemented. Application queries stay '
                'inside the tenant selected by DV.withTenant.'),
          ],
        ),
        DocsSection(
          id: 'status',
          title: 'Status',
          children: <Widget>[
            DocsStatus('Multi-tenancy', missing: <String>[
              'schema-per-tenant and database-per-tenant do not create the '
                  'schemas or databases.',
              'Hosted search engines are not scoped by tenant.',
              'database-per-tenant is opened by code you write. Configuration '
                  'cannot select it yet.',
            ]),
          ],
        ),
      ],
    );
