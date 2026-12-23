import 'package:flutter/material.dart';

import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Run and deploy a Dartvel backend',
  description: 'Run a generated Dartvel backend as a web server, a job worker '
      'or a cron process, and deploy it with dartvel deploy or your '
      'own servers with dartvel infra.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsDeployingPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docsdeploying,
      lead: <String>[
        'Run the generated backend as a web server, a job worker or a cron '
            'process.',
        'Deploy it with `dartvel deploy`, or provision your own servers with '
            '`dartvel infra`.',
      ],
      sections: <DocsSection>[
        DocsSection(
          id: 'web-server',
          title: 'Build one file with `dartvel build web-server`',
          children: <Widget>[
            DocsText('`dartvel build web-server` writes build/server: one '
                'executable with your backend, the native server, the web app '
                'and the admin dashboard inside it.'),
            DocsText('The server reads each bundled asset when a request needs '
                'it. Compressed files are sent in that encoding when the browser '
                'accepts it; other requests use a decoded copy. Public files '
                'have ETags and byte ranges. Studio files stay private and '
                'are never kept in the asset cache.'),
            DocsText('DARTVEL_CACHE_DIR moves the disposable asset cache. '
                'Linux builds can also load deferred backend code from inside '
                'the executable on first use. Other hosts compile one code '
                'unit; the app uses the same page render path on every host.'),
            DocsShell(<String>[
              r'$ dartvel build web-server',
              r'$ scp build/server you@host:/srv/shop/',
              r'$ ssh you@host "cd /srv/shop && ./server"',
            ]),
            Bullets(<String>[
              'With no DATABASE_URL, the first run creates '
                  '/srv/shop/dartvel_data/data.db next to the binary, with your '
                  'models\' tables in it. Back up that one folder.',
              'DARTVEL_DATA_DIR moves dartvel_data somewhere else, such as a '
                  'mounted volume.',
              'Set DATABASE_URL to use PostgreSQL or MySQL. The binary does '
                  'not migrate those on start: run `dartvel db migrate`.',
              'With dartvel.admin.enabled on, the binary serves the admin at '
                  '/__studio. dartvel.admin.path moves it.',
            ]),
            DocsText('Nobody can open the admin until you grant access. Being '
                'signed in is not enough, because every customer who signs up '
                'is signed in. Grant access to your own account, by the user '
                'id you sign in as, in the database the binary uses:'),
            DocsShell(<String>[
              r'$ dartvel admin grant <user-id> --database /srv/shop/dartvel_data/data.db',
              r'$ dartvel admin list --database /srv/shop/dartvel_data/data.db',
              r'$ dartvel admin revoke <user-id> --database /srv/shop/dartvel_data/data.db',
            ]),
            Bullets(<String>[
              'With DATABASE_URL set, leave out --database. Add --tenant when '
                  'the account signs in on a tenant other than default.',
              'Studio signs people in at /__studio/login, against your app\'s '
                  'accounts, and does not need your app\'s own /login page. '
                  'Signed in without a grant, it tells them the account may '
                  'not open Studio; its files and API answer a stranger as a '
                  'page that does not exist.',
              'If your app already knows who its operators are, register your '
                  'own rule instead: DV.Auth.authorization.registerAction('
                  '\'Studio.access\', (caller, _) => ...). It replaces the '
                  'grants.',
              'A --profile development build serves the admin to anyone who '
                  'can reach it, for local work. Never deploy one.',
            ]),
            DocsNote('Build it on the kind of machine it runs on',
                'build/server runs on the operating system and CPU it was '
                'built on. CI builds and runs it on Linux x64 and arm64, '
                'macOS arm64 and x64, and Windows x64 and arm64, where the '
                'file is build/server.exe. To deploy to a Linux arm64 server, '
                'build on Linux arm64.'),
            DocsNote('macOS signing',
                'The macOS binary has only the ad-hoc signature the Dart '
                'compiler gives it. CI runs a copy of it on the Mac that built '
                'it. A copy downloaded through a browser has not been tested.'),
          ],
        ),
        DocsSection(
          id: 'zero-downtime',
          title: 'Deploy a new release without dropping a request',
          children: <Widget>[
            DocsText('`dartvel build web-server` also writes build/systemd: a '
                'socket unit, a service template and a switch script. '
                'Install them once, and every release after that goes live '
                'with no refused connection and no failed request.'),
            DocsText('systemd opens the socket and keeps it open across '
                'releases. Every server process it starts serves from that '
                'socket, so a connection that arrives while a process '
                'restarts waits instead of being refused. Restarting the '
                'service the old way (moving the current link and killing the '
                'process) refused hundreds of requests on one deploy.'),
            DocsShell(<String>[
              r'$ sudo cp build/systemd/shop.socket build/systemd/shop@.service /etc/systemd/system/',
              r'$ sudo systemctl daemon-reload',
              r'$ sudo systemctl enable --now shop.socket shop@main.service',
              r'# each release: install it, point current at it, switch',
              r'$ ln -sfn /srv/shop/releases/42 /srv/shop/current.next && mv -Tf /srv/shop/current.next /srv/shop/current',
              r'$ SYSTEMCTL="sudo systemctl" build/systemd/shop-switch.sh',
            ]),
            Bullets(<String>[
              'The switch starts shop@handover on the new release and waits '
                  'until it is ready. It then restarts shop@main on the new '
                  'release while handover serves, and stops handover.',
              'Ready means the server has answered its readiness path, / by '
                  'default, through your whole app before it accepts a '
                  'connection. A release that answers 500 there never takes '
                  'a request: the switch fails and the old release keeps '
                  'serving.',
              'On SIGTERM a server stops accepting, finishes the requests it '
                  'has already accepted, and exits. It waits 30 seconds at '
                  'most by default.',
              'dartvel.server.handover sets drainTimeout, readinessPath, and '
                  'unit, root, listen, user and environmentFile for the '
                  'generated units. handover: false turns all of it off.',
              'Without systemd the binary binds its port as before.',
            ]),
            DocsShell(<String>[
              'dartvel:',
              '  server:',
              '    handover:',
              '      drainTimeout: 30s',
              '      readinessPath: /',
              '      root: /srv/shop',
              '      listen: 127.0.0.1:8080',
              '      user: shop',
            ]),
          ],
        ),
        DocsSection(
          id: 'rendering',
          title: 'Serve each page with its data and head tags',
          children: <Widget>[
            Bullets(<String>[
              'The server resolves the route, loads the page\'s data and writes '
                  'the title, description, image, canonical link and JSON-LD '
                  'before the app starts, so crawlers and link previews see '
                  'the real page.',
              'A hidden or unpublished record answers 404, and one the visitor '
                  'may not see answers 401, without its data.',
              'Page data can be awaited, cached for a while, served stale and '
                  'refreshed, or left to the app. With a shared cache such as '
                  'Redis, every instance serves what one of them resolved.',
            ]),
            DocsText('Public GET pages with compiled content keep the rendered '
                'HTML after the first request. Cookies, authorization, guarded '
                'routes and runtime data bypass this cache. Studio saves and '
                'publishes and successful OTA updates purge it. Set cache: '
                'false on a DVRoute in route config to opt out.'),
            DocsText('Safe pages send an ETag and require revalidation. Browsers '
                'and CDNs can reuse the same document with a 304 response, '
                'while a content change reaches the next request. The cache '
                'is bounded and local to each server process.'),
            DocsStatus('Web Server Rendering', missing: <String>[
              'Widgets are not rendered to HTML on each request. Crawlers get '
                  'the text, links and headings the build captured from each '
                  'page, and for a record\'s page the head tags and text '
                  'written from its data.',
            ]),
          ],
        ),
        DocsSection(
          id: 'hosts',
          title: 'Serve several domains from one binary',
          children: <Widget>[
            DocsText('dartvel.hosts in pubspec.yaml maps each domain to a part of the '
                'site: docs.example.com can show the pages under /docs. A domain '
                'whose content moved can just redirect.'),
            DocsShell(<String>[
              'hosts:',
              '  example.com: {}',
              '  docs.example.com: { mount: /docs, siteUrl: https://docs.example.com }',
              '  old-example.net:',
              '    redirect: https://example.com/about',
              '    redirects: { /tools: https://example.com/tools }',
            ]),
            Bullets(<String>[
              'A link to a page another domain shows is written with that '
                  'domain, in the page as served and in the running app: on '
                  'docs.example.com a link to /pricing goes to '
                  'https://example.com/pricing.',
              'A redirecting domain serves no pages: every path is sent on with a '
                  'permanent (301) redirect, keeping the query string.',
              'redirects sends exact paths somewhere of their own.',
              'Hosts on one registrable domain share one sign-in: signed in '
                  'on example.com is signed in on docs.example.com. See Auth, '
                  'Stay signed in across your hosts.',
              'Only the web-server build serves hosts; a static build serves every '
                  'page on every domain.',
            ]),
          ],
        ),
        DocsSection(
          id: 'roles',
          title: 'Run as web, worker or cron',
          children: <Widget>[
            DocsText('The generated backend reads its role and port from the '
                'environment.'),
            DocsTable(columns: <String>[
              'Variable',
              'Effect',
            ], rows: <List<String>>[
              <String>['DARTVEL_ROLE', 'web, worker or cron. With none, it '
                  'serves HTTP and runs schedules'],
              <String>['DARTVEL_PORT', 'The HTTP port. Else the host\'s '
                  'PORT, else dartvel.backendPort'],
              <String>['DARTVEL_QUEUE', 'The queues a worker works, comma '
                  'separated'],
              <String>['DARTVEL_HEALTH_PORT', '/healthz for a worker or cron '
                  'process'],
              <String>['DATABASE_URL', 'The shared job queue and schedule '
                  'leases'],
            ]),
            DocsText('A value it cannot use, such as a port that is not a '
                'number, stops the process at startup.'),
          ],
        ),
        DocsSection(
          id: 'deploy',
          title: 'Deploy with `dartvel deploy`',
          children: <Widget>[
            DocsShell(<String>[
              'dartvel deploy --target web --provider vercel',
              'dartvel deploy --target web --provider firebase-hosting',
              'dartvel deploy --target server --environment staging',
              'dartvel deploy --functions --function-target cloud-run',
            ]),
            DocsTable(columns: <String>[
              '--provider',
              'Runs',
            ], rows: <List<String>>[
              <String>['firebase-hosting', '`firebase deploy`, from the firebase CLI'],
              <String>['vercel', '`vercel --prod`'],
              <String>['netlify', 'netlify deploy --prod --dir=build/web'],
              <String>['cloudflare', 'wrangler pages publish build/web'],
              <String>['custom', 'Nothing. It builds, and you ship build/ yourself'],
            ]),
            Bullets(<String>[
              '--target is web, server or all. server builds web-server first.',
              'It builds first, unless you pass --no-build.',
              'Secrets the environment requires must resolve before anything '
                  'ships.',
              '--functions writes a deployment artifact per backend function '
                  'into build/deploy: lambda, cloud-run, container, edge, fly, '
                  'railway or bare-metal.',
            ]),
            DocsText('Uploads to Google Play, the App Store, TestFlight and '
                'Firebase App Distribution use `dartvel deploy --store`. See App '
                'stores.'),
            DocsStatus('Deployment', missing: <String>[
              '`dartvel deploy` calls each host\'s own CLI. It holds no cloud '
                  'credentials itself.',
              'There is no plan or rollback step for `dartvel deploy` yet.',
            ]),
          ],
        ),
        DocsSection(
          id: 'infra',
          title: 'Provision servers with `dartvel infra`',
          children: <Widget>[
            DocsYaml('yaml-infra'),
            DocsShell(<String>[
              'dartvel infra plan production --out plan.json',
              'dartvel infra provision production --plan plan.json',
              'dartvel infra check production',
            ]),
            Bullets(<String>[
              'It connects over ssh and sets up Caddy, a firewall and a systemd '
                  'unit per backend instance, worker and cron process.',
              'An unknown key under dartvel.infra is refused.',
              'provision asks before it removes anything, unless you pass '
                  '--confirm-destructive.',
            ]),
            DocsStatus('Server Provisioning', missing: <String>[
              'It does not install the backend binary. Services stay stopped '
                  'until something puts the server on the host.',
              'Only the ssh adapter works, and it has not been run against a '
                  'real host.',
            ]),
          ],
        ),
      ],
    );
