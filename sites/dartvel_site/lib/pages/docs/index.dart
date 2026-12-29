import 'package:material_ui/material_ui.dart';

import '../../components/site.dart';
import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Dartvel docs: install the CLI and run your first app',
  description:
      'Install the dartvel command and run your first app. Every '
      'command on this page matches what dartvel --help prints.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsPage(BuildContext context) => const DocsArticle(
  page: DVRoutes.docs,
  lead: <String>[
    'Install the dartvel command and run a new app on your machine.',
    'Every command here matches what `dartvel --help` prints.',
  ],
  sections: <DocsSection>[
    DocsSection(
      id: 'install',
      title: 'Install the CLI',
      children: <Widget>[
        DocsText(
          'To build an app you need Flutter 3.50 or newer, which ships Dart '
          '3.14. The prebuilt dartvel binary runs without either. Pick one '
          'install method.',
        ),
        DocsShell(<String>[
          '# pub: the CLI as a global command',
          'dart pub global activate dartvel_cli',
          '',
          '# Homebrew: a prebuilt binary',
          'brew install Danroyal001/dartvel_dev/dartvel_dev',
          '',
          '# In a project, from its dev_dependencies',
          'dart run dartvel_cli:dartvel --help',
          '',
          '# npm: the same prebuilt binary',
          'npm install -g dartvel_dev',
          '',
          '# Debian and Ubuntu: apt (the signed repository is added once)',
          'curl -fsSL https://apt.dartvel.dev/dartvel.gpg | sudo tee /usr/share/keyrings/dartvel.gpg >/dev/null',
          'curl -fsSL https://apt.dartvel.dev/dartvel.sources | sudo tee /etc/apt/sources.list.d/dartvel.sources >/dev/null',
          'sudo apt update && sudo apt install dartvel',
          '',
          '# Fedora, RHEL and clones, Amazon Linux: dnf',
          'sudo curl -fsSL https://rpm.dartvel.dev/dartvel.repo -o /etc/yum.repos.d/dartvel.repo',
          'sudo dnf install dartvel',
          '',
          '# Arch Linux: pacman',
          'curl -fsSL https://arch.dartvel.dev/dartvel.asc | sudo pacman-key --add -',
          'sudo pacman-key --lsign-key 90E541549E54A48B5834D976C249694E4FABD2A8',
          'curl -fsSL https://arch.dartvel.dev/dartvel.conf | sudo tee -a /etc/pacman.conf >/dev/null',
          'sudo pacman -Sy dartvel',
          '',
          '# Alpine: apk',
          'wget -O /etc/apk/keys/dartvel@apk.dartvel.dev-058bae61.rsa.pub https://apk.dartvel.dev/keys/dartvel@apk.dartvel.dev-058bae61.rsa.pub',
          'echo https://apk.dartvel.dev/v3/main >> /etc/apk/repositories',
          'apk update && apk add dartvel',
          '',
          '# Any distribution with Flatpak (Flathub is needed for the runtime)',
          'flatpak remote-add --if-not-exists dartvel https://flatpak.dartvel.dev/dartvel.flatpakrepo',
          'flatpak install dartvel dev.dartvel.Dartvel',
          'flatpak run dev.dartvel.Dartvel --version',
          '',
          '# Nix and NixOS: a flake',
          'nix run github:Danroyal001/dartvel-nix',
          'nix profile install github:Danroyal001/dartvel-nix',
          '',
          '# Any Linux: a checked tarball (signature, then digest)',
          'curl -fsSL https://dl.dartvel.dev/install.sh | sh',
        ]),
        Bullets(<String>[
          'The command is `dartvel`, whichever way you install it.',
          'Every Linux repository is signed. apt, dnf, zypper and pacman '
              'share one OpenPGP key; apk has a key of its own. zypper '
              '(openSUSE) and the AppImage (`dl.dartvel.dev`) are in the '
              'packaging docs on GitHub. The same code packages your own app '
              'with `dartvel build linux --format`.',
          'Not published yet: a Snap Store listing (a classic snap builds and '
              'installs from a file, the store listing waits on a Snap Store '
              'login) and a container image on ghcr.io (built but not pushed yet). '
              'On x86_64 only for now: the arm64 release binary has to be '
              'rebuilt on an arm64 machine before it can be packaged. The '
              'packaging docs say what is built and what is not.',
          'The Linux package repositories carry the release they were last '
              'published with, which can be one release behind pub.dev. '
              '`dartvel --version` says which you have.',
          'On Alpine the CLI runs through the `gcompat` layer, because the '
              'release binary is built against glibc. Only `--version`, '
              '`--help`, `doctor` and `update --check` have been run there.',
          'You can also download the binary from the GitHub releases '
              'page. `dartvel ensure-path` adds it to your PATH if your shell '
              'cannot find it.',
          'Activate dartvel_cli, the command. dartvel_dev is the package '
              'your app depends on, and it depends on Flutter, which pub '
              'does not run as a global command.',
          'Pub puts `dartvel` in ~/.pub-cache/bin. Add that to your PATH '
              'if your shell cannot find it.',
          'The Homebrew tap is updated after each release, so it can be a '
              'version behind pub.dev.',
          '`dart run` works in a project that already lists dartvel_cli in '
              'dev_dependencies, which `dartvel create` writes. The first '
              'run compiles the CLI, so it is slower than the binary.',
          '`dartvel update` installs the latest release later.',
          'Versions follow Flutter. Dartvel 3.50.x is built on Flutter 3.50.x, '
              'and the last number counts our own releases. '
              'Releases until 0.13.51 were numbered 0.x.',
        ]),
        DocsNote(
          'Prebuilt binaries are Linux only for now',
          'The release binaries behind Homebrew and npm (v$kDartvelVersion) are Linux '
              'only, for x64 and arm64. The macOS and Windows binaries follow '
              'when the release workflow can run again. On macOS and Windows, '
              'install with pub: `dart pub global activate dartvel_cli`.',
        ),
        DVBox.wrapLine(
          <Widget>[
            ExternalLink('Download a release', kReleasesUrl),
            GhostLink('Upgrading and version numbers', '/docs/upgrading'),
          ],
          spacing: 20,
          crossAlign: .center,
        ),
      ],
    ),
    DocsSection(
      id: 'create',
      title: 'Create an app',
      children: <Widget>[
        DocsShell(<String>['dartvel create my_app', 'cd my_app']),
        Bullets(<String>[
          'It writes pubspec.yaml, a first page, a backend function, `.env` '
              'and a test, then runs `flutter pub get`.',
          'Web, mobile and desktop are all on by default. Leave one out with '
              '--no-web, --no-mobile or --no-desktop.',
          '`dartvel create` writes no android, ios or desktop folders. '
              '`dartvel build <platform>` and `dartvel dev` generate them when '
              'needed. Your launcher name and icon come from `dartvel.pwa` in '
              'pubspec.yaml.',
          '`dartvel create my_site --template site` starts a website instead: '
              'the content modules (a blog, and the others as they ship) '
              'mounted, a home page with a card for each, a menu, and sign in. '
              'It is in your app theme, and the menu follows the modules: switch '
              'one off in Studio and its link goes.',
          '`dartvel create my_app --template blank` starts from a page with only its title '
              'and no sample content. Leave --template out and create asks '
              'which template you want; with no terminal it uses app.',
          '`--domain acme.dev` sets your app id (dev.acme.my_app) and your '
              'production address, https://acme.dev, which your sitemap and '
              'canonical links use. --org dev.acme gives the same.',
          '`dartvel init` adds Dartvel to a Flutter project you already have.',
        ]),
      ],
    ),
    DocsSection(
      id: 'dev',
      title: 'Run it with `dartvel dev`',
      children: <Widget>[
        DocsShell(<String>['dartvel dev']),
        Bullets(<String>[
          'It generates the client, starts the backend and runs the '
              'Flutter app.',
          'Edit a page and Flutter hot-reloads. Edit a backend function\'s '
              'body and the running backend reloads it in place, in about a '
              'second; add, remove or re-sign a function and only the backend '
              'restarts.',
          'Pick a device with -d, for example `dartvel dev -d chrome`.',
        ]),
        DocsNote(
          'Generated code is not committed',
          '`dartvel dev` and `dartvel build` write lib/dartvel_client for you. '
              'After a fresh clone, run `dartvel routes` once before your '
              'editor analyzes the project.',
        ),
      ],
    ),
    DocsSection(
      id: 'first-page',
      title: 'Write your first page',
      children: <Widget>[
        DocsText(
          'A file under lib/pages is a route. This is '
          'lib/pages/index.dart, served at /.',
        ),
        DocsCode('start-index-page'),
        Bullets(<String>[
          'The annotated function is private. Dartvel generates the public '
              'page and the DVRoutes target.',
          'Import the generated barrel, dartvel_client.dart. It exports '
              'Dartvel and your generated code.',
        ]),
      ],
    ),
    DocsSection(
      id: 'structure',
      title: 'Project structure',
      children: <Widget>[
        DocsShell(<String>[
          'my_app/',
          '  pubspec.yaml            # dependencies and the dartvel: block',
          '  .env  .env.example      # values read at startup',
          '  lib/',
          '    main.dart',
          '    pages/                # one file per route',
          '      index.dart',
          '      index.loading.dart  # shown while the page loads',
          '      index.error.dart    # shown when it fails to load',
          '    models/               # @DVModel classes',
          '    components/           # your widgets',
          '    styles/  services/',
          '    backend/functions/    # one file per endpoint',
          '      health.get.dart',
          '      contact.dart',
          '    dartvel_client/       # generated, ignored by git',
          '  test/',
        ]),
        DocsSubheading('The dartvel block in pubspec.yaml'),
        DocsShell(<String>[
          'dartvel:',
          '  backendHost: 0.0.0.0',
          '  backendPort: 3000',
          '  devBackendHost: http://localhost:3000',
          '  prodBackendHost: https://api.my-app.com',
          '  pagesDir: lib/pages',
          '  backendDir: lib/backend',
          '  apiBasePath: /api',
          '  envFiles: [.env, .env.local]',
        ]),
        Bullets(<String>[
          'The app calls devBackendHost in development and prodBackendHost '
              'in a release build.',
          'Backend functions are served under apiBasePath.',
        ]),
        DocsText(
          'Each directory has a key of its own: pagesDir, modelsDir, '
          'backendDir, componentsDir, stylesDir and servicesDir. Leave one '
          'out and it keeps the path shown above.',
        ),
        DocsSubheading('Keep the configuration in Dart'),
        DocsShell(<String>['# pubspec.yaml', 'dartvel: config/dartvel.dart']),
        DocsText(
          'Point `dartvel:` at a Dart file instead of a map. The file '
          'must declare a public class that extends DartvelConfig.',
        ),
        DocsSubheading('One package with every import'),
        DocsText(
          'dartvel_dev re-exports the Dartvel packages as barrels: '
          'dartvel_ui.dart, dartvel_backend.dart, dartvel_auth.dart, '
          'dartvel_database.dart, dartvel_storage.dart, dartvel_ai.dart and '
          'more. A generated app imports its own dartvel_client.dart '
          'barrel.',
        ),
        DocsStatus(
          'Project Structure',
          missing: <String>[
            'Directory keys take one path each. Glob patterns are not read, '
                'so pages cannot live in two directories.',
          ],
        ),
        DocsStatus(
          'Package Structure',
          missing: <String>[
            'The Rust bindings are DVRust and DVRustInt, one integer '
                'type. They are types you construct, so there is no '
                'DV.Rust to call.',
          ],
        ),
      ],
    ),
    DocsSection(
      id: 'services',
      title: 'Choose your services at startup',
      children: <Widget>[
        DocsText(
          'Keep `main.dart` to one line, `void main() => DV.run()`. Set up auth and mail in a private @DVBoot() function; it may call your generated functions and data models. It runs in every entry its code can run in: the app, and the web server, worker and cron processes. A hook in a file that imports Flutter stays in the app. Pure Dartvel apps use the generated root; @DVAppRoot() is optional for an existing Flutter host.',
        ),
        DocsCode('start-configure'),
        DocsStatus(
          'Application Entry',
          missing: <String>[
            'Boot hooks run in the app and in the web server, worker and cron processes. The other headless entries (home widget, background task, push, command), the native single-instance check, boot budgets and the `dartvel migrate-code` rewrite of `runApp` are not built yet.',
          ],
        ),
        DocsText(
          'These are the in-memory versions for development. Each '
          'topic page shows the production adapters.',
        ),
        DocsText(
          'You set the database in configuration and write no code '
          'for it. The generated '
          'backend opens DATABASE_URL for your data models and jobs.',
        ),
        DocsShell(<String>['# .env', 'DATABASE_URL=sqlite:dartvel.db']),
      ],
    ),
    DocsSection(
      id: 'golden-path',
      title: 'Go from idea to production with one CLI',
      children: <Widget>[
        DocsShell(<String>[
          'dartvel doctor',
          'dartvel create shop',
          'cd shop && dartvel dev',
          'dartvel db migrate',
          'dartvel test',
          'dartvel build web-server',
          'dartvel deploy',
          'dartvel upgrade --plan',
        ]),
        Bullets(<String>[
          'Every step is one command, from a new project to a deployed '
              'server.',
          '`dartvel doctor` lists the toolchains each target is missing before '
              'a build fails on them. `dartvel doctor --target tizen` checks one '
              'target.',
          'upgrade --plan lists what a new Dartvel release would change in '
              'your project, and `dartvel migrate-code --apply` rewrites the '
              'source for you.',
        ]),
        DocsStatus(
          'The Golden Path',
          missing: <String>[
            '`dartvel upgrade` updates the CLI and `dartvel upgrade --project` '
                'moves the project\'s Dartvel packages to its release. Applying '
                'the other changes listed by upgrade --plan is Planned.',
          ],
        ),
      ],
    ),
    DocsSection(
      id: 'inspect',
      title: 'Ask the CLI what your project contains',
      children: <Widget>[
        DocsShell(<String>[
          'dartvel inspect routes',
          'dartvel inspect models',
          'dartvel explain DV-GEN-001',
        ]),
        Bullets(<String>[
          'inspect prints the routes, models, functions and jobs the build '
              'found, from the same project graph Studio reads.',
          'explain tells you what a DV- error code means and how to fix it.',
        ]),
        DocsStatus(
          'Unified Development, Transparency, and Contracts',
          missing: <String>[
            'There is no inspector yet for modules, transactions, the schema '
                'or generated files.',
          ],
        ),
      ],
    ),
    DocsSection(
      id: 'determinism',
      title: 'Generated code is the same on every machine',
      children: <Widget>[
        DocsShell(<String>['dartvel generate --check']),
        Bullets(<String>[
          'The same project generates byte-identical files on any machine '
              'and in any folder, with no timestamps or absolute paths.',
          'generate --check fails your CI when the committed files are '
              'stale, without touching the project.',
        ]),
        DocsStatus(
          'Generated Code Determinism',
          missing: <String>[
            'Generated files are not run through `dart format`.',
          ],
        ),
      ],
    ),
    DocsSection(
      id: 'status',
      title: 'Check what is built before you depend on it',
      children: <Widget>[
        Bullets(<String>[
          'Dartvel $kDartvelVersion ships $kSpecShipped spec sections in full '
              'and $kSpecPartial in part; $kSpecDesigned are designed and not '
              'built yet.',
          'Forty sections are a frozen public contract with unfinished '
              'code behind them. Contract stability and implementation '
              'status are tracked separately.',
          'Pages in these docs mark partial features and say what is '
              'missing.',
          'The full record is spec-status.json in the Dartvel repository.',
        ]),
        DocsPlatformIndex(),
        DVBox.wrapLine(
          <Widget>[
            PrimaryLink('See what works today', '/features'),
            ExternalLink('Read spec-status.json', kSpecStatusUrl),
          ],
          spacing: 20,
          crossAlign: .center,
        ),
      ],
    ),
  ],
);
