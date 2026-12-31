import 'package:material_ui/material_ui.dart';

import '../../components/site.dart';
import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Dartvel build targets: every platform and its status',
  description:
      'Build one Dartvel app for phones, desktops, the web and '
      'TVs, with the verified status of every target, and the paid targets '
      'every Dartvel Cloud plan includes.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsBuildingPage(BuildContext context) => const DocsArticle(
  page: DVRoutes.docsbuilding,
  lead: <String>[
    'Build one app for phones, desktops, the web and TVs.',
    'Each target below shows what has been verified by running the build.',
  ],
  sections: <DocsSection>[
    DocsSection(
      id: 'command',
      title: 'Build with one command',
      children: <Widget>[
        DocsShell(<String>[
          'dartvel build web',
          'dartvel build android',
          'dartvel build android --split-per-abi --arch arm',
          'dartvel build    # every target this machine can build',
          'dartvel build linux --profile development',
        ]),
        Bullets(<String>[
          'Code generation runs first, so there is no separate step.',
          '--profile takes development, profile or release. release is the '
              'default.',
          'A target this host cannot build is skipped with the reason.',
          '--arch on an Android build builds that one ABI (arm, arm64 or '
              'x64), and packs only that ABI\'s native libraries, every plugin\'s '
              'included; without it all three are built.',
          'An Android build turns on Gradle\'s build cache, so a fresh '
              'checkout of an app built before reuses what has not changed.',
          'When the app does not compile, the build ends with the '
              "compiler's own errors: file, line, message and the line of "
              'code. A web build keeps the whole Flutter log in '
              'build/flutter_web_build.log.',
        ]),
      ],
    ),
    DocsSection(
      id: 'app-id',
      title: 'Give the app its id',
      children: <Widget>[
        DocsText('App stores know an app by its id for good: an update under '
            'another id is a different app, and nobody who installed the first '
            'one gets it. Set it once, in one place, before the first upload.'),
        DocsShell(<String>[
          '# pubspec.yaml',
          'dartvel:',
          '  app:',
          '    id: digital.sigmadev.shop   # your domain backwards, then the app',
        ]),
        Bullets(<String>[
          'Every platform is built with it: the Android application id and '
              'namespace, the iPhone, Mac and Apple TV bundle id, and the '
              'Linux, Windows, Tizen and webOS ids.',
          'Apple ids take no underscore, so shop_app becomes shopApp there, '
              'as Flutter has always made it. webOS ids are lowercase with '
              'a hyphen.',
          'domain: shop.dev under dartvel.app gives dev.shop.<app name> '
              'instead. The older dartvel.org still works.',
          '`dartvel build` refuses android, ios and the other installed targets '
              'while the id is missing or a template placeholder such as '
              'com.example, and says what to write. `dartvel doctor` reports the '
              'same.',
          '`dartvel create` asks for your domain, or takes --domain or --org. '
              'Put domain: yourcompany.com in ~/.dartvel/config.yaml to answer '
              'once for every project.',
        ]),
      ],
    ),
    DocsSection(
      id: 'build-flags',
      title: 'Stop a stalled build and tighten the checks',
      children: <Widget>[
        DocsShell(<String>[
          'dartvel build android --build-timeout 45',
          'dartvel build web --strict',
          'dartvel build android --upload-symbols',
        ]),
        Bullets(<String>[
          '--build-timeout takes minutes. A build that stops producing '
              'output looks like a slow one, so this kills it after that '
              'long. 0 turns it off.',
          '--strict treats convention warnings (the DV-CONV codes) as '
              'errors, which is how a CI job keeps them at zero.',
          '--upload-symbols sends the mapping and debug symbols of an '
              'Android release build to your crash backend, so crashes read '
              'in your own code. See Monitoring.',
        ]),
      ],
    ),
    DocsSection(
      id: 'build-cache',
      title: 'Repeat web builds',
      children: <Widget>[
        DocsText('Web and web-server builds reuse raw Flutter web output, '
            'route captures and the web-server backend compile when their '
            'inputs are unchanged, all kept in ~/.dartvel/cache/builds/<app>, shared by every checkout of the app (DARTVEL_BUILD_CACHE moves it). The brotli '
            'encodings of the web files are kept by content in '
            '~/.dartvel/cache, shared by every project on the machine. '
            'Native builds still run.'),
        DocsText('The steps that do run overlap: the backend compile and '
            'the encoding of Flutter\'s engine files run while Flutter '
            'compiles, and the semantics read boots the app once in each of '
            'several browser windows and moves it from route to route. '
            '--capture-jobs sets how many windows; --no-capture-in-app loads '
            'every route afresh instead.'),
        DocsText('The number of windows also follows the memory the build may '
            'use, so a busy server reads with fewer instead of swapping. After '
            'the read, each route\'s SSR-first document and the theme for data '
            'pages are laid out on every core, once per route for both, and '
            'kept for the next build while nothing they are made from changes. '
            'The web files are compressed beside the read, so packing the '
            'binary does not wait for them. A WebAssembly build is split by '
            "Flutter's own deferred loading, in one compile. Subset fonts are "
            'kept in ~/.dartvel/cache for every project on the machine.'),
        DocsText('Every build ends with a table of where its time went, also '
            'written to build/dartvel_build_timings.json, so a slow build says '
            'which step was slow.'),
        DocsShell(<String>['dartvel build web-server --capture-jobs 4']),
        DocsShell(<String>['dartvel build web --no-cache']),
        DocsText('Use --no-cache to bypass cache reads and writes, especially '
            'when prerendered pages read changing external data or the clock. '
            'Corrupt and incomplete entries are rebuilt automatically.'),
        DocsText('Each compile is keyed on the Dart its entry reaches. Other '
            'files in lib/ do not count: the web app never imports a backend '
            'function\'s source, so editing one keeps Flutter\'s compile and '
            'every route\'s capture, and a page edit keeps the backend '
            'compile. An edit that changes only the contents of declared '
            'assets keeps the compiled app too: the new files are written '
            'over their copies. The build says which inputs sent each step '
            'running, and writes build/dartvel_build_changes.json: each step '
            'kept or run, and which routes\' server documents differ from the '
            'last build\'s, for a deploy to check. An edit to one page re-reads only the routes '
            'that ran its code: each route\'s capture keeps the code files it '
            'fetched, and is reused while they and the rest of the output are '
            'unchanged. To turn a framework feature off in production without '
            'a rebuild, set DARTVEL_OFF on the server and restart it. Set '
            'SOURCE_DATE_EPOCH to make two builds of the same sources '
            'byte-identical.'),
      ],
    ),
    DocsSection(
      id: 'syntax',
      title: 'Syntax errors stop the build first',
      children: <Widget>[
        DocsText('Before it generates anything, `dartvel build` parses every '
            'Dart file under lib/ that you wrote. A file that does not parse '
            'stops the build at once, with the file, line and column, instead '
            'of failing minutes later inside the compiler. `dartvel doctor` '
            'lists the same errors.'),
        DocsShell(<String>[
          '❌ 1 syntax error(s) in the project: Nothing was generated or built.',
          "   lib/pages/index.dart:12:18  Expected to find ';'. [expected_token]",
        ]),
        Bullets(<String>[
          'The errors are the Dart analyzer\'s own, word for word.',
          'An installed dartvel binary first asks a parser written in Rust, '
              'a port of the analyzer\'s, which files are clean. It parses '
              'several files at once, so a large project is checked in a '
              'fraction of the time the analyzer takes. Only the '
              'files it does not vouch for are parsed again in Dart, and '
              'only what the Dart analyzer says is shown.',
          'Run from source, or installed with `dart pub global activate`, '
              'the CLI parses everything in Dart. The result is the same.',
          'Generated files are not checked: the build writes them again.',
        ]),
      ],
    ),
    DocsSection(
      id: 'tools',
      title: 'Check tools before you build',
      children: <Widget>[
        DocsShell(<String>[
          'dartvel doctor',
          'dartvel doctor --target tizen',
          'dartvel build webos --auto-install',
        ]),
        Bullets(<String>[
          'The build checks the host, then the tools, before it generates '
              'anything.',
          'Tools Dartvel can fetch unattended install under '
              '~/.dartvel/toolchains. It asks first, and installs without '
              'asking in CI.',
          'Xcode, Visual Studio, the Android SDK and Tizen Studio are never '
              'installed for you.',
        ]),
        DocsText(
          'Inside a project, doctor also checks the directories you '
          'configured as pagesDir, backendDir and modelsDir. A project '
          'that does not use one gets a [-] line, which is information '
          'and needs no fix. [!] is kept for something you have to fix.',
        ),
        DocsShell(<String>[
          '[+] lib/pages exists',
          '[-] lib/backend/functions not present (no backend functions)',
          '[-] lib/models not present (no models)',
        ]),
        DocsText(
          'A pubspec_overrides.yaml replaces the dependency_overrides in '
          'pubspec.yaml whenever it declares that key, so one added to build '
          'against a local Dartvel drops every override your app declared, '
          'and pub resolves those packages as if they were never pinned. '
          '`dartvel build`, `dartvel dev` and `dartvel doctor` name the ones it '
          'leaves out, as pubspec.yaml declares them, before anything is '
          'resolved. Copy them into the file to keep them.',
        ),
        DocsShell(<String>[
          '⚠ pubspec_overrides.yaml replaces the dependency_overrides in '
              'pubspec.yaml, and leaves out one of them: image. pub resolves '
              'it as if never overridden.',
          '⚠ Copy what pubspec.yaml declares into the dependency_overrides '
              'of pubspec_overrides.yaml to keep it:',
          '⚠     image: 4.10.2',
        ]),
      ],
    ),
    DocsSection(
      id: 'targets',
      title: 'Every target and its status',
      children: <Widget>[
        DocsTable(
          columns: <String>['Target', 'Needs', 'Status'],
          rows: <List<String>>[
            <String>['web', 'Any host', 'Builds, and runs in headless Chrome'],
            <String>['android', 'The Android SDK', 'Builds an APK'],
            <String>['fireos', 'The Android SDK', 'Builds the Android APK'],
            <String>[
              'ios',
              'macOS with Xcode',
              'Builds, verified on a macOS '
                  'runner',
            ],
            <String>['macos', 'macOS', 'Builds a universal binary'],
            <String>[
              'windows',
              'Windows',
              'Builds, verified on a Windows '
                  'runner',
            ],
            <String>['linux', 'Linux', 'Builds and runs'],
            <String>[
              'tvos',
              'macOS with Xcode',
              'Builds and runs on the '
                  'simulator. Signed device builds are not verified',
            ],
            <String>[
              'tizen (alias tpk)',
              'Tizen Studio',
              'Builds a signed '
                  'TPK. CI can only skip it',
            ],
            <String>[
              'sony-elinux',
              'Linux',
              'Builds and runs in release on '
                  'a virtual device',
            ],
            <String>[
              'webos',
              'The webOS toolchain',
              '`dartvel build webos` '
                  'skips: LG\'s CLI cannot resolve a Dartvel project. A package '
                  'assembled in CI runs in a Wayland window under ARM '
                  'emulation. Not run on a TV',
            ],
            <String>['web-server', 'Any host', 'See Servers and deploying'],
          ],
        ),
        DocsText(
          'The evidence for every row, with CI run links, is in '
          'build-targets.md.',
        ),
        ExternalLink('Read build-targets.md', kBuildTargetsUrl),
      ],
    ),
    DocsSection(
      id: 'cloud',
      title: 'Build on Dartvel Cloud when your machine cannot',
      children: <Widget>[
        DocsShell(<String>[
          'export DARTVEL_CLOUD_TOKEN=...',
          'dartvel build android --cloud',
          'dartvel build ios --cloud',
          'dartvel build web-server --cloud --cloud-os macos',
        ]),
        Bullets(<String>[
          '--cloud sends the project to a worker of the target\'s own '
              'operating system, which runs the same build. An iOS build '
              'needs no Mac of yours.',
          'Cloud builds web, web-server, Android, Linux, iOS, macOS and the '
              'tvOS simulator today. Windows, Tizen, Sony eLinux and the '
              'extension targets are not open on Cloud yet; build those on '
              'your own machine.',
          'Every cloud build is paid and there is no free tier. Building on '
              'your own machines stays free.',
        ]),
        GhostLink('Build on Dartvel Cloud', '/docs/cloud-builds'),
      ],
    ),
    DocsSection(
      id: 'android-release',
      title: 'Android release builds',
      children: <Widget>[
        DocsText(
          'A release build of android or fireos is signed '
          'with your own key. Without one the build stops before it '
          'starts and says how to set one up. It is never signed with '
          'the debug key.',
        ),
        DocsYaml('yaml-android-release'),
        DocsShell(<String>[
          'keytool -genkeypair -v -keystore upload.jks -keyalg RSA '
              '-keysize 4096 -validity 10000 -alias upload',
          'dartvel build android',
        ]),
        Bullets(<String>[
          'The properties file holds storeFile, storePassword, keyAlias '
              'and keyPassword. storeFile is relative to the file.',
          'In CI, set DARTVEL_ANDROID_KEYSTORE, '
              'DARTVEL_ANDROID_KEYSTORE_PASSWORD and '
              'DARTVEL_ANDROID_KEY_ALIAS instead.',
          'The app may use the network. Set internet: false if it never '
              'does.',
          'Backup is off, including copying to a new phone. With '
              'allowBackup: true, the app\'s databases, its sign-in and '
              'its offline data still stay on the device.',
          'Plain HTTP is refused except to the hosts you list. Debug '
              'builds can also reach your computer from the emulator.',
          'Release builds keep the Java Dartvel calls by name, so '
              'shrinking the app does not break the camera or payments.',
        ]),
      ],
    ),
    DocsSection(
      id: 'store-packages',
      title: 'Build the package a store takes',
      children: <Widget>[
        DocsShell(<String>[
          'dartvel build android --format aab',
          'dartvel build ios --format ipa --export-options-plist ExportOptions.plist',
          'dartvel build ios --format ipa --no-codesign',
        ]),
        Bullets(<String>[
          '--format aab builds the Android App Bundle that Google Play '
              'takes. It is signed with your own key like any Android '
              'release.',
          '--format ipa builds the IPA that App Store Connect takes. It is '
              'signed with the signing Xcode is set up with, or with the '
              'method, team and profile in the ExportOptions.plist you pass.',
          '--no-codesign stops at the unsigned archive in build/ios/archive.',
          'Upload with `dartvel deploy --store`. See Servers and deploying.',
        ]),
      ],
    ),
    DocsSection(
      id: 'embedded',
      title: 'TVs and embedded devices use vendor embedders',
      children: <Widget>[
        Bullets(<String>[
          'tizen, sony-elinux, webos and tvos build through the '
              'platform\'s own Flutter embedder.',
          'Dartvel keeps a pinned fork of each, which it can install for '
              'you.',
          '--arch picks arm, arm64 or x64 for embedded builds. It '
              'defaults to arm64, and to this '
              'machine\'s own for sony-elinux.',
        ]),
        DocsNote(
          'sony-elinux-iso and sony-elinux-img',
          '--format iso and --format img, or the names sony-elinux-iso and '
              'sony-elinux-img, build the bundle and then stop with '
              'DV-ELINUX-IMG. Dartvel does not bundle an imaging toolchain, '
              'so no disk image is written and the target is reported as '
              'skipped.',
        ),
        UpstreamCredits(
          ids: <String>['tizen', 'elinux', 'webos', 'tvos'],
          lead: 'Thanks to the embedders these targets are built on:',
          link: false,
        ),
      ],
    ),
    DocsSection(
      id: 'paid',
      title: 'Paid targets',
      children: <Widget>[
        DocsText(
          'Some targets are not officially supported by Flutter. '
          'They come with every Dartvel Cloud plan instead of the free '
          'install: Apple Vision Pro, Meta Quest, Chrome and Firefox '
          'extensions, VS Code extensions, Telegram Mini Apps, apps that '
          'run in a terminal, Fuchsia, and microcontrollers with no Linux such '
          'as the ESP32-S3, which need the app built entirely from Dartvel '
          'primitives. The runtimes behind '
          'them (the Telegram host, the XR runtime behind DV.Window, '
          'the terminal surface and the browser-extension runtime) '
          'come with the same plans, as the dartvel_runtimes_pro '
          'package that plugs into extension points in the free '
          'framework. Every free target runs without it.',
        ),
        DocsTable(
          columns: <String>['Target', 'What it builds'],
          rows: <List<String>>[
            <String>['visionos', 'The iPad app Apple Vision Pro runs'],
            <String>['horizon', 'A Meta Quest panel app'],
            <String>[
              'chrome-extension, firefox-extension',
              'A browser extension',
            ],
            <String>['vscode', 'A VS Code extension'],
            <String>['telegram', 'A Telegram Mini App'],
            <String>[
              'linux-cli, macos-cli, windows-cli, fuchsia-cli (aliases '
                  'linux-tui, macos-tui, windows-tui, fuchsia-tui)',
              'The app in a terminal, with no window',
            ],
            <String>['fuchsia', 'A Fuchsia package'],
            <String>[
              'mcu',
              'C and LVGL for an ESP32-S3, as an ESP-IDF project. The app '
                  'must use only DVBox, DVText, DVModifier and signals; '
                  'anything else stops the build with its file and line',
            ],
          ],
        ),
        DocsShell(<String>[
          'dartvel targets add pro          # add the package',
          'dartvel build visionos           # build here',
          'dartvel targets                  # what this install can build',
        ]),
        Bullets(<String>[
          'Without a plan, `dartvel build visionos` says which plan '
              'includes it and stops. Nothing is built or sent.',
          'The package adds build steps only. Nothing from it, and no '
              'licence key, ends up in your app.',
          'Dartvel 0.11.5 and earlier built these targets in the open, '
              'and those releases stay MIT licensed.',
        ]),
        DocsNote(
          'Your own targets',
          'The way a paid target plugs in is public. Any package can add '
              'a build target the same way: see the CLI README.',
        ),
      ],
    ),
    DocsSection(
      id: 'upstream',
      title: 'Upstream embedders and credits',
      children: <Widget>[
        DocsText(
          'Every TV, embedded, extension and terminal target runs on '
          'an embedder somebody else wrote. Dartvel keeps a fork of each '
          'so it can pin, patch and track it against the Flutter version '
          'Dartvel ships. Each fork keeps upstream\'s licence and docs '
          'untouched below a banner that says what changed.',
        ),
        UpstreamTable(),
        DocsText(
          'Thank you to the maintainers of these projects at '
          'Samsung, Sony, LG, the Fuchsia team, FlutterTV, Bitwild, and '
          'to SlowGen and Jia Hao. Dartvel\'s TV, embedded and terminal '
          'targets exist because they did the hard part first.',
        ),
        DocsSubheading('Also built on'),
        UpstreamCredit('flutter', lead: 'Every target is'),
        UpstreamCredit('go_router', lead: 'The generated router is built on'),
        UpstreamCredit('shorebird', lead: 'DV.Updates runs on the'),
        UpstreamCredit('axum', lead: 'The Rust server is built on'),
        UpstreamCredit('tokio', lead: 'It runs on'),
      ],
    ),
  ],
);
