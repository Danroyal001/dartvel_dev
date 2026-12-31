import 'package:material_ui/material_ui.dart';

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
              'A service that may write only to its data directory keeps its '
                  'crash records in `crashes` inside DARTVEL_DATA_DIR, or in '
                  'DARTVEL_CRASH_DIR when that is set.',
              'Set DATABASE_URL to use PostgreSQL or MySQL. The binary does '
                  'not migrate those on start: run `dartvel db migrate`.',
              'With dartvel.admin.enabled on, the binary serves the admin at '
                  '/__studio. dartvel.admin.path moves it.',
            ]),
            DocsText('Nobody can open the admin until it has an owner. Being '
                'signed in is not enough, because every customer who signs up '
                'is signed in. On its first start with no owner the binary '
                'prints a one-time setup code to its log and keeps only a hash '
                'of it. Open /__studio/setup, type the code, and sign in or '
                'create the account that will own Studio. After that the page '
                'says Studio already has an owner, and no code is printed or '
                'accepted again while anybody holds a grant, restarts included.'),
            DocsShell(<String>[
              r'$ journalctl -u shop | grep -A4 "setup code"',
              r'$ dartvel admin setup-code --database /srv/shop/dartvel_data/data.db',
            ]),
            Bullets(<String>[
              'Lost the log? `dartvel admin setup-code` prints a new code and '
                  'replaces the old one. It is refused once Studio has an owner.',
              'The code carries 140 bits from a secure random and is compared '
                  'in constant time. A client may try five times in 15 minutes. '
                  'The claim needs the CSRF header Studio\'s own page sends and '
                  'refuses a request another site sent. The code is never in a '
                  'page or a response.',
            ]),
            DocsText('Grant more people, or grant without the browser, by the '
                'user id they sign in as, in the database the binary uses:'),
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
                'build on Linux arm64. With no machine of that kind, '
                '`dartvel build web-server --cloud --cloud-os macos` builds '
                'on a Dartvel Cloud worker of that system.'),
            DocsNote('macOS signing',
                'The macOS binary has only the ad-hoc signature the Dart '
                'compiler gives it. CI runs a copy of it on the Mac that built '
                'it. A copy downloaded through a browser has not been tested.'),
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
            DocsText('The address bar\'s query does not split this cache: an ad '
                'click\'s fbclid or gclid, utm_ tags or any other parameter get '
                'the kept page at once, and the page\'s own code still reads '
                'them, so analytics keeps its attribution. Visitors\' '
                'Accept-Language counts only as the language they ask for '
                'first.'),
            DocsText('Safe pages send an ETag and require revalidation. Browsers '
                'and CDNs can reuse the same document with a 304 response, '
                'while a content change reaches the next request. The cache '
                'is bounded and local to each server process.'),
            DocsText('After it starts, the server renders each static page into '
                'this cache, one at a time, so the first visitor does not wait '
                'for a render. It warms each page once without Accept-Language '
                '(as crawlers ask) and, for a site with locales, once in the '
                'default locale. The log says how many pages it warmed and how '
                'long it took. DARTVEL_OFF=cache-warm turns this off.'),
            DocsText('A page with route parameters is written from the page\'s '
                'data on each request, and laid out in the app\'s look from the '
                'build\'s capture of the page\'s shape.'),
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
              'keepPath: true on a redirecting domain (www.example.com, '
                  'redirect: https://example.com) keeps the path, and a path '
                  'the site redirects goes straight to where it ends in one '
                  'redirect instead of two.',
              'Each domain has its own robots.txt and sitemap.xml. The pages '
                  'of a wildcard domain (*.tools.example.com) are also listed '
                  'by the domain above it (tools.example.com), whose sitemap '
                  'each of them names in its robots.txt, so search engines '
                  'find every one.',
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
            DocsSubheading('Give a slow upload more time'),
            DocsText('A request may take 60 seconds, headers, body and answer '
                'together. Past that the server answers 408 or 504. A route that '
                'takes large uploads from slow connections needs longer, and a '
                'proxy in front of the binary needs a matching limit.'),
            DocsShell(<String>[
              '# pubspec.yaml',
              'dartvel:',
              '  server:',
              '    requestTimeoutSeconds: 600   # whole seconds, every request',
            ]),
            DocsText('A value that is not a positive whole number stops the '
                'build.'),
          ],
        ),
        DocsSection(
          id: 'endpoints',
          title: 'Know what the server answers on its own',
          children: <Widget>[
            DocsText('Every Dartvel server answers a few addresses you did not '
                'write. A firewall or a WAF rule in front of it has to let them '
                'through.'),
            DocsTable(columns: <String>[
              'Address',
              'What it does',
            ], rows: <List<String>>[
              <String>['GET /_dartvel/link-preview?url=', 'Reads another '
                  'site\'s page for the card that shows when a visitor hovers '
                  'a link to it. Http and https only, never an address inside '
                  'your network, five seconds, 512 KB, 30 new pages a minute '
                  'per visitor.'],
              <String>['<api>/_dartvel/analytics/collect', 'Receives the '
                  'interaction batches of `dartvel.analytics.interactions`, '
                  'after the visitor accepts consent.'],
              <String>['og/<route>.<hash>.jpg', 'The link-preview card of each '
                  'public page. A changed card gets a new address, and it is '
                  'served immutable.'],
            ]),
            DocsText('With `dartvel.crashes` set to the `dartvel` sink, the '
                'backend also answers <api>/_dartvel/crashes for crash '
                'reports. See Monitoring.'),
          ],
        ),
        DocsSection(
          id: 'off-switches',
          title: 'Turn a framework feature off without a rebuild',
          children: <Widget>[
            DocsText('Set DARTVEL_OFF in the server\'s environment (or its .env) '
                'and restart the binary. Names are separated by commas or '
                'spaces. The server logs which switches are on when it starts, '
                'and names any it does not know.'),
            DocsShell(<String>[
              'DARTVEL_OFF=page-scroll-button,ssr-first',
            ]),
            DocsTable(columns: <String>[
              'Switch',
              'What it turns off',
            ], rows: <List<String>>[
              <String>['page-scroll-button', 'The "To the bottom / Back to '
                  'top" button of pageScrollToTop. The page still scrolls.'],
              <String>['ssr-first', 'SSR-first pages. Each page is served as a '
                  'build with ssrFirst: false serves it.'],
              <String>['analytics', 'Every analytics module (Meta Pixel, Google '
                  'Analytics): no vendor script loads and the server sends '
                  'nothing on.'],
              <String>['module:<id>', 'One mounted module, by its id in '
                  'dartvel.modules.'],
              <String>['cache-warm', 'Filling the page cache when the server '
                  'starts.'],
            ]),
            DocsText('The browser learns which switches are off from one '
                '<meta name="dartvel-off"> tag the server adds to every page. '
                'With nothing off, or only server switches off, there is no '
                'tag and every page is exactly as before. Apps outside the '
                'browser have nothing switched off.'),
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
              'dartvel deploy --provider server',
              'dartvel deploy --dev --watch',
              'dartvel deploy --functions --function-target cloud-run',
            ]),
            DocsTable(columns: <String>[
              '--provider',
              'Runs',
            ], rows: <List<String>>[
              <String>['server', 'Installs build/server under dartvel.deploy.server, on this machine or over ssh (below)'],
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
                'Firebase App Distribution use `dartvel deploy --store`, '
                'below.'),
            DocsStatus('Deployment', missing: <String>[
              '`dartvel deploy` calls each host\'s own CLI. It holds no cloud '
                  'credentials itself.',
              'There is no plan step for `dartvel deploy` yet, and automatic '
                  'rollback covers `--provider server` only.',
            ]),
          ],
        ),
        DocsSection(
          id: 'server-deploy',
          title: 'Deploy to your own server, and a development server that follows your edits',
          children: <Widget>[
            DocsText('`dartvel deploy --provider server` builds the web-server '
                'binary and installs it as a release: a new directory under '
                'releases/, `current` switched to it in one rename, the '
                'service restarted, then its health path and every route the '
                'build says changed are requested. The same binary again is '
                'not installed or restarted. Over ssh, the new release starts '
                'as a copy of the live one and rsync sends only what differs.'),
            DocsShell(<String>[
              'dartvel:',
              '  deploy:',
              '    server:',
              '      root: /srv/shop',
              '      host: deploy@shop.example   # leave out for this machine',
              '      url: https://shop.example',
              '      health: /api/health',
              '      restart: sudo systemctl restart shop',
              '      routes: [/, /pricing]      # asked of every release',
              '      watch: 10s',
            ]),
            Bullets(<String>[
              'With no restart, Dartvel runs the binary itself and stops the '
                  'one it started by its pid. It passes DARTVEL_PORT, '
                  'DARTVEL_DATA_DIR (root/data, kept across releases) and '
                  'DARTVEL_ENVIRONMENT.',
              'The newest keep releases stay (5 by default).',
              'A production deploy rolls back by itself. The new release is '
                  'first tried on its own port (trialPort, port + 1 by default) '
                  'and refused there if a page that worked now fails, before '
                  'anyone sees it. Then it is switched in and watched (watch, '
                  '10s by default); a failing page, more errors or a slower '
                  'p95 than the release it replaced switches that one back.',
              'Every release records its commit and SHA-256, and history.json '
                  'records what served when. `dartvel deploy --provider server '
                  '--rollback` goes back to the release before, `--to <stamp>` '
                  'to a named one.',
              'rollback: false keeps a failing release live and fails the '
                  'command instead: fix it and deploy again. A development '
                  'deploy works that way by default.',
              'The switch is a restart. Behind the Caddy that `dartvel infra '
                  'provision` installs, requests wait for the new process '
                  'instead of failing. Under a restart command there is no '
                  'trial, only the watch after the switch.',
              'A development build is refused for production.',
            ]),
            DocsText('`dartvel deploy --dev` is the same deploy with a '
                'development build: the JavaScript app alone, no '
                'WebAssembly, no page capture, no static-path resolvers. With nothing '
                'configured it serves the app at http://127.0.0.1:8088 from '
                '.dartvel/dev-deploy; dartvel.deploy.dev takes the same keys '
                'as server.'),
            DocsText('Add `--watch` to deploy again after every edit, one at '
                'a time. Each build reruns only what the edit touched: a '
                'backend edit recompiles the backend, an asset edit compiles '
                'nothing. Build output, generated code and files your '
                '.gitignore leaves out do not count as edits.'),
            DocsNote('Development builds are for you',
                'Pages of a development build have no server-rendered text '
                'for crawlers or link previews. Deploy a release build '
                'anywhere other people look.'),
          ],
        ),
        DocsSection(
          id: 'stores',
          title: 'Publish to the app stores with `dartvel deploy --store`',
          children: <Widget>[
            DocsShell(<String>[
              'dartvel build android --format aab',
              'dartvel deploy --store play --dry-run',
              'dartvel deploy --store play',
            ]),
            DocsShell(<String>[
              '# pubspec.yaml',
              'dartvel:',
              '  app:',
              '    id: digital.sigmadev.shop',
              '  deploy:',
              '    stores:',
              '      play:',
              '        track: production       # internal, alpha, beta or production',
              '        rollout: 10             # optional: per cent of users',
              '        credentials: secrets/play.json',
            ]),
            Bullets(<String>[
              'Google Play is published to through its own API, from any '
                  'computer, with nothing else to install. The key is a '
                  'Google Cloud service account key with release access in '
                  'the Play Console. Keep it out of git.',
              'One edit carries the bundle, the store text and the release, '
                  'and is only committed when every step worked.',
              'While Play still holds a new app as a draft, the release is '
                  'made as a draft and the command says so. Finish the '
                  'listing in the Play Console and roll it out there.',
              '--dry-run says what would be published and sends nothing.',
            ]),
            DocsText('The store text lives beside your code, one file per '
                'language, in the format your app\'s own strings are '
                'translated in. Every key is optional; a file with only '
                'releaseNotes leaves that language\'s listing as it is.'),
            DocsShell(<String>[
              '// store/en-US.arb',
              '{',
              '  "title": "Shop",',
              '  "shortDescription": "Order from the shop down the road.",',
              '  "fullDescription": "Everything the shop sells, delivered.",',
              '  "releaseNotes": "Faster checkout."',
              '}',
            ]),
            DocsText('Text over Play\'s limits (title 30 characters, short '
                'description 80, full description 4000, release notes 500) '
                'or a key spelt wrong stops the command before anything is '
                'uploaded.'),
            DocsText('appstore and testflight upload an IPA with Xcode\'s '
                'xcrun altool, so they run on a Mac, or with --cloud on a '
                'Dartvel Cloud Mac. firebase-app-distribution uses the '
                'firebase CLI.'),
            DocsStatus('App Store Deployment and Privacy Manifests', missing: <String>[
              'App Store text, screenshots and phased release are not sent.',
              'No store has been published to from CI with a real account '
                  'yet.',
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
            DocsText(
              'On a fresh Debian or Ubuntu server, one command as root installs '
              'the CLI and provisions the machine it runs on from your project:',
            ),
            DocsShell(<String>[
              'curl -fsSL https://dl.dartvel.dev/install.sh | sh -s -- --provision production --project /srv/shop',
            ]),
            Bullets(<String>[
              'It connects over ssh and sets up Caddy, a firewall and a systemd '
                  'unit per backend instance, worker and cron process.',
              'When DATABASE_URL points at the server itself (localhost), it '
                  'installs the database server too: PostgreSQL, or MariaDB for '
                  'mysql and mariadb. It creates your app\'s user and database '
                  'with the password in DATABASE_URL. SQLite needs nothing. Set '
                  'database.server: external to never install one.',
              'The firewall lets in ssh, 80 and 443 and nothing else. The '
                  'database port stays closed.',
              '--local provisions the machine the command runs on, without '
                  'ssh. That is what the installer\'s --provision runs.',
              'Running it again changes nothing when nothing changed.',
              'An unknown key under dartvel.infra is refused.',
              'provision asks before it removes anything, unless you pass '
                  '--confirm-destructive.',
            ]),
            DocsStatus('Server Provisioning', missing: <String>[
              'It does not install the backend binary. Services stay stopped '
                  'until something puts the server on the host.',
              'Only the ssh adapter works. The database step was checked by hand '
                  'on Debian 12 in a container; the full provision has not yet '
                  'been run end to end, on Ubuntu, or on an arm64 server.',
            ]),
          ],
        ),
        DocsSection(
          id: 'backups',
          title: 'Back up and restore with `dartvel backup` and Studio',
          children: <Widget>[
            DocsText(
              'A backup holds the database and every file `DV.FileStorage` '
              'keeps. The server takes one on the schedule, checks that it '
              'restores, and removes the ones it no longer keeps. Studio\'s '
              'Backups screen does the same by hand, at `/__studio/backups`.',
            ),
            DocsYaml('yaml-backup'),
            DocsShell(<String>[
              'dartvel backup create',
              'dartvel backup list',
              'dartvel backup verify latest',
              'dartvel backup restore 20261228T030000000Z',
              'dartvel backup prune',
            ]),
            Bullets(<String>[
              'SQLite is copied while the server keeps writing. PostgreSQL '
                  'uses `pg_dump` and MySQL or MariaDB uses `mysqldump`, which '
                  'must be installed where the backup runs.',
              'Every file in a backup has its SHA-256 written down. '
                  '`dartvel backup verify` checks each one and restores the '
                  'database into a throwaway copy, and a backup that fails is '
                  'never put back.',
              '`dartvel backup restore` puts the copy back beside the live '
                  'data first, checks it there, and only then switches it in. '
                  'What was live is kept as `before-restore`.',
              'A running server cannot swap its database. Studio stages the '
                  'restore and it switches in when the server next starts; '
                  'under systemd Studio can restart the server for you. From '
                  'the command line, stop the server or pass `--next-start`.',
              'Backups go in `backups` inside the data folder, or where '
                  '`DARTVEL_BACKUP_DIR` or `dartvel.backup.directory` says. '
                  'Put them on another disk for a copy that outlives this one.',
              'On a host `dartvel infra provision` set up, the backend takes '
                  'these backups into `/var/lib/<app>/backups` and no second '
                  'timer is installed. `dartvel infra check` reports a restore '
                  'older than `database.backup.verifiedRestoreWithin` '
                  '(DV-INFRA-004).',
            ]),
          ],
        ),
      ],
    );
