import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

// Modules: a whole Dartvel app mounted inside another at a path, the native
// code a module can carry behind its Dart surface, and the signing and
// capability checks that decide whether a published one can be trusted.
// Status boxes follow docs/spec-status.json.
@DVPage(
  title:
      'Dartvel modules: Dart, npm, C, Rust, JVM and Swift behind one surface',
  description:
      'A Dartvel module is a complete app, or a Dart, npm, C, Rust, '
      'JVM or Swift package that dartvel add wraps as one. The parent '
      'mounts, grants and calls it the same way.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsModulesPage(BuildContext context) => const DocsArticle(
  page: DVRoutes.docsmodules,
  lead: <String>[
    'Run `dartvel add <source>` to add a module. It can be a complete '
        'Dartvel app with its own pages, data models and backend, or a package '
        'wrapped automatically behind the same generated surface.',
    'Its Dart can call a Rust crate or a C library over FFI, or an '
        'Android library over JNI. The parent mounts it, grants it and '
        'calls it the same way whatever is underneath. See /docs/native-access '
        'for the native binding graph and module-level capabilities.',
  ],
  sections: <DocsSection>[
    DocsSection(
      id: 'add',
      title: 'Add a module in one command',
      children: <Widget>[
        DocsShell(<String>[
          'dartvel add ../store',
          'dartvel add pub:slugify@^2.0.0',
          'dartvel add npm:@acme/text-kit@^3.0.0',
          'dartvel add cargo:vendor/fastmath',
          'dartvel add swift:vendor/TextKit',
          'dartvel modules list',
          'dartvel build web-server',
        ]),
        DocsText(
          'add resolves the source, generates a wrapper when needed, '
          'writes the mount and pins it in dartvel.module.lock. A Dartvel '
          'application is mounted directly. Build generates the client '
          'automatically; the parent calls DV.Modules.<id>.',
        ),
        DocsText(
          'Use --as to choose the module id, --mount to choose its '
          'mount path, and --dry-run to inspect the changes first. '
          'A bare directory holding C sources, a Cargo.toml, a '
          'Package.swift, a .wasm or a .jar file is detected and wrapped '
          'automatically. For an npm package, a Maven library or a plain '
          'Dart package directory, name the source as npm:, maven: or '
          'path: and it is wrapped the same way.',
        ),
        DocsNote(
          'Planned',
          'Not yet implemented: PyPI and Go packages, and .proto '
              'service definitions, as module sources. `dartvel add` refuses '
              'them with an explanation and writes nothing.',
        ),
      ],
    ),
    DocsSection(
      id: 'first-party',
      title: 'First-party modules',
      children: <Widget>[
        DocsText(
          'The modules Dartvel maintains itself are in the repository\'s '
          'modules/ folder and are published to pub.dev with every release. '
          'Add one by name.',
        ),
        DocsShell(<String>[
          'dartvel add meta-pixel',
          'dartvel add google-analytics',
          'dartvel add woocommerce',
          'dartvel add comments',
          'dartvel add contact',
          'dartvel add gallery',
          'dartvel add google-ads',
          'dartvel add adbirt',
        ]),
        Bullets(<String>[
          'Meta Pixel (DV.Modules.metaPixel): a page view per route and '
              'standard and custom events through the browser pixel, and the '
              'same events through your backend to the Conversions API with '
              'the same event id, so Meta counts each once and an in-app '
              'browser that blocks the pixel still reports. Its id can be left '
              'out of the pubspec and set as META_PIXEL_ID on the server, '
              'which the browser then asks for. The pixel\'s own '
              'automatic page view on each route change, which has no event '
              'id, is switched off, so a route change is one view.',
          'Google Analytics 4 (DV.Modules.googleAnalytics): gtag in the '
              'browser with a page_view per route and the recommended events, '
              'and the Measurement Protocol from your backend and from '
              'devices.',
          'WooCommerce (DV.Modules.woocommerce): a typed REST API v3 client '
              'for the backend, and checkout through the store\'s own payment '
              'gateways. The store prices the order and takes the money; the '
              'payment is confirmed by its signed webhook, or by asking it.',
          'Comments: comments under any record, with '
              'one level of replies. They show under every blog post by '
              'themselves, and anywhere else with CommentsSection(thread: '
              '\'Product:42\'). In Studio, Modules > Comments sets who may '
              'comment (anyone, or signed-in members only) and which comments '
              'wait for approval; Data > Comment is the moderation queue: '
              'how many wait is counted beside it, Waiting lists only those, '
              'and Approve and Reject are one click on each. The approved '
              'comments are in the page the server sends, so they can be '
              'found and read before the app starts. Each comment has its own '
              'link, the post\'s address ending in #comment-<id>, which its '
              'Link action copies.',
          'Contact form (at /contact): a page with name, email, subject and '
              'message, held to the same rules in the form, on the server and '
              'on the data model, five messages an hour per address. Each message is '
              'saved first, as a ContactMessage record you read and mark in '
              'Studio\'s Data screen, then mailed to the address in its '
              'settings with Reply-To set to the sender.',
          'Gallery (mounted at /gallery): photo albums made in Studio. The '
              'album list, each album and each photo have their own page, '
              'server-rendered first with real, sized pictures and taken '
              'over by the app in its own theme. Pictures come from '
              'Studio\'s Media screen or any https address; one uploaded in '
              'Studio is resized by the server, and the page lists the '
              'copies so a phone fetches a small one. Opening a photo shows '
              'it full-screen at its own address: arrow keys or a swipe for '
              'the next and previous photo, Escape to go back. Drag the '
              'photos into order in Studio\'s Data screen.',
          'Google ads (DV.Modules.googleAds): AdSense on the web and '
              'web-server builds, AdMob on Android and iOS, after the '
              'visitor\'s choice, on the same DV.Ads rules: the slot keeps its '
              'height from the first frame and nothing loads before a choice. '
              'GoogleAdSlot(fallback: ...) draws another source where Google '
              'cannot show an ad: desktop, embedded, or a view Google has no '
              'ad for. testMode uses Google\'s sample IDs, so testing never '
              'asks for a real ad.',
          'Adbirt (DV.Modules.adbirt): Adbirt ads through the SigmaDev SSP, '
              'on every target, embedded included. AdbirtSlot(slot: '
              '\'home-banner\', size: \'320x50\') asks the SSP, then Adbirt '
              'from the device, and shows Adbirt\'s ad or the app owner\'s '
              'house ad; a view counts after one second half visible. No '
              'cookies.',
          'Ads off: DV.Modules.adbirt.adsOff, DV.Modules.googleAds.adsOff '
              'and DV.Ads.adsOff are one switch, kept on the device. Turn it '
              'on for a paying member and every slot takes no space and asks '
              'for nothing.',
        ]),
        DocsShell(<String>[
          '# pubspec.yaml',
          'dartvel:',
          '  modules:',
          '    metaPixel:',
          '      package: dartvel_meta_pixel',
          '      backendPolicy: public',
          '      config:',
          '        pixelId: "1234567890"',
          '      grant:',
          '        secrets: [META_PIXEL_ID, META_CONVERSIONS_API_TOKEN]',
          '        egress: [graph.facebook.com]',
          '    googleAnalytics:',
          '      package: dartvel_google_analytics',
          '      backendPolicy: public',
          '      config:',
          '        measurementId: G-XXXXXXXXXX',
          '      grant:',
          '        secrets: [GA4_MEASUREMENT_ID, GA4_API_SECRET]',
          '        egress: [www.google-analytics.com, region1.google-analytics.com]',
          '    woocommerce:',
          '      package: dartvel_woocommerce',
          '      backendPolicy: public',
          '      config:',
          '        storeUrl: https://shop.example.com',
        ]),
        DocsShell(<String>[
          '# .env on the server. Never in pubspec.yaml: a mount is compiled',
          '# into the client.',
          'META_CONVERSIONS_API_TOKEN=...',
          'GA4_API_SECRET=...',
          'WOOCOMMERCE_CONSUMER_KEY=ck_...',
          'WOOCOMMERCE_CONSUMER_SECRET=cs_...',
          'WOOCOMMERCE_WEBHOOK_SECRET=...',
        ]),
        Bullets(<String>[
          'Page views need no code: the page shell reports the first page '
              'and every route change, and the analytics modules listen.',
          'Where the application declares a consent policy under '
              'dartvel.analytics.consent, nothing is loaded or sent until '
              'the module\'s category is granted: marketing for Meta Pixel, '
              'product for Google Analytics. With no policy declared they '
              'send from the first page.',
          'The origins each module needs are added to the page policy you '
              'declared in dartvel.security.pageCsp. There is nothing to '
              'edit, and no unsafe-inline.',
          'With WooCommerce mounted beside them, a purchase is reported to '
              'both once the store confirms the payment, which a buyer coming '
              'back does not prove, and only for a buyer who had consented.',
          'Unconfigured, each does nothing and throws nothing.',
          '`dartvel add` writes each module\'s grant for you. The build reads '
              'the same list from the module\'s code and refuses a mount '
              'whose grant differs. A first-party module needs no pin: it is '
              'released with the framework.',
        ]),
        DocsNote(
          'What has been run',
          'Meta Pixel and Google Analytics have run against faked vendor '
              'hosts. They have not yet run against a live pixel or property. WooCommerce '
              'has not yet passed the module declaration check, because the '
              'store address is set by the application. Use it only after '
              '`dartvel build` accepts the mount.',
        ),
        DocsText(
          'A checkout is two calls: DV.Modules.woocommerce.startCheckout '
          'makes the order and answers with the store\'s own payment page, '
          'and watchOrder yields each change until the store says it is '
          'paid. Give startCheckout an idempotencyKey kept with the cart, '
          'so a double tap or a retry is one order.',
        ),
        DocsNote(
          'Each module\'s README',
          'Every setting, what is sent where, and the store-side setup '
              'are in modules/<name>/README.md in the Dartvel repository.',
        ),
      ],
    ),
    DocsSection(
      id: 'content',
      title: 'Content modules: a blog and more, edited in Studio',
      children: <Widget>[
        DocsText(
          'Content modules bring pages of their own. Each is mounted at an '
          'address of its own, written and run from Studio, and served like '
          'every other page: the server sends the page with its words first, '
          'in your app\'s theme, and the app takes over in place.',
        ),
        DocsShell(<String>[
          'dartvel add blog',
        ]),
        Bullets(<String>[
          'Blog (mounted at /blog): posts with a category, tags and an '
              'author; drafts, and posts scheduled for a time. Each post, '
              'category, tag and author has its own page. RSS and Atom feeds '
              'at /_dartvel/blog/rss.xml and /_dartvel/blog/atom.xml. The '
              'site\'s own /sitemap.xml lists the live posts as they are '
              'published. Write posts in Studio, under Data, BlogPost: draft, '
              'review, then publish or schedule, with every version kept.',
        ]),
        DocsNote(
          'Your own pages, the same way',
          'A module\'s lib/backend/page_data/index.dart writes its pages\' '
              'server-rendered text against its own addresses. Mounted, the '
              'app serves them under the module\'s mount, and not at all while '
              'the module is switched off. The same file can export '
              'dartvelSitemapEntries, the pages written since the build, and '
              'the site\'s /sitemap.xml lists them too.',
        ),
      ],
    ),
    DocsSection(
      id: 'conversions',
      title: 'Conversions, attribution and the consent banner',
      children: <Widget>[
        DocsText(
          'An ad click is only worth counting if the lead or sale it brought '
          'is counted too. Track a conversion once, through DV.Analytics, and '
          'every analytics module you mounted reports it at once: Google '
          'Analytics as its recommended event, Meta Pixel as its standard '
          'event.',
        ),
        DocsShell(<String>[
          '// view_item / ViewContent',
          "DV.Analytics.track(DVViewItem(currency: 'NGN', items: [",
          "  DVAnalyticsItem(id: 'audit', name: 'Website audit', price: 45000),",
          ']));',
          '// add_to_cart / AddToCart, begin_checkout / InitiateCheckout',
          "DV.Analytics.track(DVAddToCart(currency: 'NGN', items: items));",
          "DV.Analytics.track(DVBeginCheckout(currency: 'NGN', items: items));",
          '// generate_lead / Lead: a contact form, a booked call',
          "DV.Analytics.track(DVGenerateLead(leadSource: 'contact form'));",
          '// sign_up / CompleteRegistration, and login (Google only)',
          "DV.Analytics.track(DVSignUp(method: 'email'));",
          "DV.Analytics.track(DVLogin(method: 'google'));",
          '// purchase / Purchase',
          'DV.Analytics.track(DVPurchase(',
          "    transactionId: order.id, value: 45000, currency: 'NGN'));",
        ]),
        Bullets(<String>[
          'A value needs an ISO 4217 currency such as NGN or USD, and a '
              'purchase a transaction id; a mistake Google Analytics would '
              'swallow is refused when the event is made.',
          'Each module waits for its own consent category. The event is kept '
              'in your own analytics store too when its category (analytics, '
              'unless it names another) is declared.',
          'Page views are automatic and counted once. Google\'s tag counts '
              'the page it loads on, with the campaign it came with; every '
              'route change after it sends page_view with page_location (the '
              'page\'s own address), page_path and page_title. Meta gets a '
              'PageView per page.',
        ]),
        DocsText(
          'Where a visitor came from is kept on their device as they land: '
          'utm_source, utm_medium, utm_campaign, utm_content, utm_term, '
          'utm_id, fbclid, gclid, the referring site and the landing path. '
          'The first touch stands for 90 days; the last touch is replaced by '
          'any later campaign visit. Send it with a form or an order so your '
          'backend knows which ad brought the lead.',
        ),
        DocsShell(<String>[
          'await sendContactForm(form, attribution: DV.Analytics.attribution);',
          "// {firstTouch: {utm_source: facebook, fbclid: ..., fbc: fb.1...,",
          '//   landing_path: /services, at: ...}, lastTouch: {...}}',
        ]),
        DocsText(
          'The consent banner is a compact sheet at the bottom of the page, in '
          'your app theme, with three buttons of equal weight: Accept all, '
          'Reject all and Settings. Its words and privacy link are yours. A '
          'choice is remembered in the browser, so the banner asks once, and '
          'withdrawing in Settings stops the modules.',
        ),
        DocsText(
          'An app served on several hosts under one domain (example.com, '
          'tools.example.com and each <tool>.tools.example.com) asks once for '
          'all of them with consent.domain: the choice also goes in a '
          'first-party dv_consent cookie for that domain (Secure over https, '
          'SameSite=Lax, a year), and each host keeps it as its own record. '
          'The newest choice wins, so a withdrawal on one host reaches the '
          'others. A public suffix such as co.uk is refused at build time.',
        ),
        DocsShell(<String>[
          '# pubspec.yaml',
          'dartvel:',
          '  analytics:',
          '    consent:',
          '      version: "2026-11-18"',
          '      domain: example.com  # one choice for every host under it',
          '      categories:',
          '        essential: { required: true }',
          '        analytics: { default: denied }',
          '        marketing: { default: denied, tracking: true }',
          '      banner:',
          '        title: We value your privacy',
          '        body: We use cookies to see which ads bring visitors.',
          '        privacyUrl: /privacy',
          '  modules:',
          '    googleAnalytics:',
          '      package: dartvel_google_analytics',
          '      backendPolicy: public',
          '      config: { measurementId: G-XXXXXXXXXX, consent: analytics }',
          '      grant:',
          '        secrets: [GA4_MEASUREMENT_ID, GA4_API_SECRET]',
          '        egress: [www.google-analytics.com, region1.google-analytics.com]',
          '    metaPixel:',
          '      package: dartvel_meta_pixel',
          '      backendPolicy: public',
          '      config: { pixelId: "1234567890" }',
          '      grant:',
          '        secrets: [META_PIXEL_ID, META_CONVERSIONS_API_TOKEN]',
          '        egress: [graph.facebook.com]',
        ]),
      ],
    ),
    DocsSection(
      id: 'trust',
      title: 'Publish a signed module, and pin what you mount',
      children: <Widget>[
        DocsShell(<String>[
          'dartvel modules publish --key signing.key --key-id acme',
          'dartvel modules pin',
          'dartvel doctor --modules',
        ]),
        Bullets(<String>[
          'publish reads the capabilities your code uses, such as the '
              'domains it calls, the secrets it reads and the native code '
              'it binds, and refuses when they differ from what you '
              'declared. Then it signs and publishes to pub.dev.',
          'pin writes dartvel.module.lock with each module\'s version, '
              'digest, signing key and publisher. A changed key, a '
              'stripped signature or an older version stops the build.',
          'The parent grants each module\'s capabilities under '
              'dartvel.modules. A module that uses more than it was '
              'granted is refused.',
        ]),
      ],
    ),
    DocsSection(
      id: 'sources',
      title: 'Where a module can come from',
      children: <Widget>[
        DocsText(
          'A module is also how capability from outside Dart '
          'reaches an application. Every capability a product needs '
          'already exists behind somebody\'s SDK, so one command '
          'resolves supported sources and what comes back is a '
          'module.',
        ),
        DocsShell(<String>[
          'dartvel add ../store',
          'dartvel add ./vendor_api --as vendorErp',
          'dartvel add ./vendor_api --as vendorErp \\',
          '  --url https://api.vendor.com/graphql',
          'dartvel add ./vendor_api --as vendorErp --dry-run',
        ]),
        Bullets(<String>[
          'add reads the directory and says what it found. A pubspec with '
              'a `dartvel:` key is a Dartvel project and is mounted. C '
              'sources, a Cargo.toml, a Package.swift and a .wasm are '
              'wrapped, and an openapi.yaml or a GraphQL schema is '
              'generated into a module. A build.gradle or a package.json is '
              'named, with the maven:, jar: or npm: source to use instead. '
              'A directory matching none of them is refused with a list of '
              'what it holds (DV-MODULE-009).',
          'A source that is already a Dartvel project is mounted '
              'directly. Nothing is wrapped, because wrapping a module '
              'that is already a module adds a layer whose only job is '
              'to be walked through.',
          'An OpenAPI document or a GraphQL schema is generated into '
              'modules/<package>: a pubspec declaring the module and the '
              'host its calls go through, and a Dart library of typed '
              'methods. There is no binding and no foreign runtime, so a '
              'described API is the cheapest source there is.',
          'A GraphQL schema names no server, so --url gives the endpoint '
              'to post to. It overrides an OpenAPI document\'s servers '
              'too, which is how a published document is used against '
              'staging without editing it.',
          'Each GraphQL call gets its own result types. A class carries '
              'the fields that query selected and no others, so a field '
              'that is null is one the service answered null for. Where '
              'the graph turns back on itself the selection stops and the '
              'class says which type it returned to.',
          'The host goes under dartvel.http, so the base URL, the '
              'credential, the retries and the timeout are configuration. '
              'The generated calls carry none of them.',
          '--dry-run prints every file it would write and changes '
              'nothing. Everything is generated before anything is '
              'written, so a document add cannot read stops the command '
              'with an empty modules directory.',
          'Packages from other ecosystems are wrapped: see the next '
              'section.',
        ]),
      ],
    ),
    DocsSection(
      id: 'foreign',
      title: 'Wrap a package from any ecosystem',
      children: <Widget>[
        DocsText(
          '`dartvel add` turns a Dart package, an npm package, a C '
          'library, a Rust crate, a WebAssembly binary, a Maven artifact '
          'or jar, a Swift package or a CocoaPod into a module you call '
          'as DV.Modules.<id>. Each operation says what it does on a '
          'device, in a browser and on the backend, and the build checks '
          'your calls against it.',
        ),
        DocsShell(<String>[
          'dartvel add pub:slugify@^2.0.0',
          'dartvel add git:https://github.com/acme/textkit.git#v1.4.0',
          'dartvel add npm:@acme/text-kit@^3.0.0',
          'dartvel add vendor/mathkit          # C headers and sources',
          'dartvel add cargo:vendor/fastmath   # or cargo:<crate>@<version>',
          'dartvel add wasm:vendor/engine.wasm',
          'dartvel add maven:com.acme:scanner@4.2.0 --class com.acme.Scanner',
          'dartvel add swift:vendor/TextKit',
          'dartvel add pod:CalcKit@^1.0.0',
          'dartvel inspect modules',
        ]),
        DocsCode('modules-dart-package'),
        DocsTable(
          columns: <String>['Source', 'Device', 'Browser', 'Backend'],
          rows: <List<String>>[
            <String>[
              'Dart package',
              'the package',
              'the package; one that needs dart:io runs on the backend over generated RPC',
              'the package, unless it needs Flutter',
            ],
            <String>[
              'npm package',
              'Node bundled beside a desktop app (Planned: phones)',
              'dynamic import() of the bundled package',
              'Node, one process per call',
            ],
            <String>[
              'C library, Rust crate',
              '@Native, built by the module\'s hook',
              'the same sources compiled to WebAssembly, for functions of numbers',
              '@Native, built by the hook',
            ],
            <String>[
              'WebAssembly binary',
              'Node bundled beside a desktop app (Planned: phones)',
              'WebAssembly.instantiate',
              'Node\'s WebAssembly',
            ],
            <String>[
              'Maven artifact or jar',
              'JNI through package:jni on Android (Planned: other targets)',
              '--elsewhere',
              '--elsewhere',
            ],
            <String>[
              'Swift package or pod',
              'C-ABI shim built by the hook: iOS and macOS, and Linux and Windows with the Swift toolchain unless it imports an Apple framework',
              '--elsewhere',
              'the Swift toolchain, for a package that imports no Apple framework',
            ],
          ],
        ),
        Bullets(<String>[
          'Every download is checked against what its registry publishes: '
              'pub.dev\'s sha256, npm\'s sha512 integrity, crates.io\'s '
              'sha256, Maven Central\'s sha1. git and pod sources are '
              'pinned to a commit.',
          'The module exposes what can cross every environment it runs '
              'in: numbers, booleans, strings, lists and maps. What cannot '
              'is listed in the module\'s README with the reason: a '
              'callback, a generic, an instance method, or a pointer whose '
              'owner nobody named (DV-BIND-003).',
          'Where a source cannot run but the backend can, an asynchronous '
              'call crosses to the backend, and the build asks who may make '
              'it: dartvel.modules.<id>.backendPolicy names a policy, or '
              'public (DV-MODULE-021 when it is missing), because the call '
              'runs with the server\'s authority.',
          '--elsewhere unavailable makes a call from an environment the '
              'source cannot reach throw DVModuleUnavailable naming the '
              'module, the call and the environment, instead of crossing to '
              'the backend. --elsewhere noop makes it do nothing.',
          '`dartvel build` refuses a call it can see reaching an unavailable '
              'operation (DV-MODULE-013), and a call from a target the '
              'module does not run on (DV-MODULE-014).',
          'dartvel.module.lock pins the source, its digest, the hash of the '
              'generated module and the generator version. `dartvel inspect '
              'modules` reports a module edited by hand (DV-MODULE-016).',
          'npm and WebAssembly calls on the backend need Node on the host '
              '(DV-MODULE-020 when it is missing); `dartvel build` copies Node '
              'into a desktop bundle that calls one. Compiling C for the '
              'browser needs clang and a wasm-ld (a Rust toolchain carries '
              'one), and a crate needs the wasm32-unknown-unknown target. Building a C library needs '
              'a C compiler, a crate needs cargo, and a Swift package or '
              'pod needs the appropriate Swift toolchain; Apple frameworks need Xcode.',
        ]),
      ],
    ),
    DocsSection(
      id: 'native',
      title: 'Under the hood: native bindings and capabilities',
      children: <Widget>[
        DocsText(
          'The parent sees a module. Whether its Dart calls a REST '
          'API, a Rust crate over FFI or an Android library over JNI, '
          'it is mounted, granted, pinned and called the same way, and '
          'nothing in the parent names the language underneath.',
        ),
        DocsShell(<String>[
          'modules/payments/',
          '  pubspec.yaml       the module, and what it may reach',
          '  hook/build.dart    runs cargo for the target being built',
          '  rust/Cargo.toml    the crate, built as a cdylib',
          '  lib/payments.dart  the Dart the parent calls',
        ]),
        DocsCode('modules-native-ffi'),
        DocsShell(<String>[
          '# modules/payments/pubspec.yaml',
          'name: payments',
          'dependencies:',
          '  hooks: ^2.0.0',
          '  code_assets: ^0.19.7',
          'dartvel:',
          '  module:',
          '    id: payments',
          '    capabilities:',
          '      nativeBindings: true',
        ]),
        DocsShell(<String>[
          '# pubspec.yaml',
          'dartvel:',
          '  modules:',
          '    payments:',
          '      source:',
          '        path: modules/payments',
          '      mount: /payments',
          '      deployment: embedded',
          '      grant:',
          '        nativeBindings: true',
        ]),
        Bullets(<String>[
          '`dartvel build` reads the module\'s lib, bin and hook '
              'directories first. An import of dart:ffi or package:jni, a '
              'DynamicLibrary.open or an @Native function is a native '
              'binding, and one the parent did not grant stops the build '
              'with DV-MODULE-001.',
          'The module says so too. Binding native code without '
              'declaring nativeBindings is a DV-MODULE-007 warning, and a '
              'grant that differs from what the module asks for stops '
              'the build with DV-MODULE-003. `dartvel doctor --modules` '
              'runs the same checks.',
          'A module holding its own Cargo.toml is still a Dartvel '
              'project, so `dartvel add ../payments` mounts it directly '
              'and wraps nothing.',
          'The crate is compiled by the module\'s build hook, which Dart '
              'runs for each target it builds and bundles with the app. '
              'Dartvel\'s own server is a Rust crate shipped this way: it '
              'lands in bundle/lib on Linux and in Contents/Frameworks on '
              'macOS.',
          'An Android library is reached the same way over JNI: jnigen '
              'generates Dart classes for it and the module\'s surface '
              'calls them. Dartvel\'s own Android features under '
              'DV.Platform are bound like this, and nothing uses platform '
              'channels.',
          'The web has no FFI. A C library or a Rust crate added with '
              '`dartvel add` is also compiled to WebAssembly for the '
              'browser, for functions of numbers. A module whose FFI '
              'surface you wrote yourself keeps those calls behind a '
              'conditional import.',
        ]),
        DocsNote(
          'What `dartvel add` does with a bare directory',
          'Pointed at a directory with a Cargo.toml, C sources, a '
              'Package.swift or a .wasm file, it generates the module as '
              'cargo:, c:, swift: or wasm: would. A build.gradle or a '
              'package.json is named and refused: add the library as '
              'maven: or jar:, or the package as npm:.',
        ),
        DocsStatus(
          'Native Binding Graph',
          missing: <String>[
            'The binding graph itself: DVBindingGraph and its five binding '
                'kinds. A module you write yourself around a crate or an '
                'Android library still has a hand-written FFI or JNI '
                'surface.',
            'Typed errors naming the module, the operation and the '
                'binding kind, and foreign callbacks turned into a Future '
                'or a Stream at the boundary.',
            'An ownership annotation on every pointer that crosses, with '
                'an ambiguous one refused as DV-BIND-003.',
            '`dartvel inspect bindings --json`, and DV-BIND-001 through '
                'DV-BIND-008.',
          ],
        ),
      ],
    ),
    DocsSection(
      id: 'mount',
      title: 'Under the hood: mount configuration',
      children: <Widget>[
        DocsShell(<String>[
          '# pubspec.yaml',
          'dartvel:',
          '  modules:',
          '    notes:',
          '      source:',
          '        path: modules/notes',
          '      mount: /notes',
          '      deployment: embedded',
        ]),
        Bullets(<String>[
          'The module\'s own /view/:id is served at /notes/view/:id. Its '
              'backend functions, schedules and AI tools join the '
              'parent\'s, and `dartvel db migrate` creates its tables.',
          'The parent reaches it as DV.Modules.notes, with paths resolved '
              'against wherever it is mounted, so the module never names '
              'its own mount point.',
          'The parent calls the module\'s backend functions as '
              'DV.Modules.notesFunctions.list(), so two modules can each have '
              'a list function. The module\'s own pages keep calling their '
              'own client.',
          'Two functions on one path, or two models on one table, stop the '
              'build instead of one quietly winning.',
        ]),
        Bullets(<String>[
          'A mounted module keeps its pages and server code. Its tables are '
              'created by the server that runs it, and its pages are drawn '
              'with route parameters, query, page shell and the parent\'s '
              'layouts.',
        ]),
        DocsShell(<String>['dartvel modules list']),
        DocsSubheading('What any module can bring with it'),
        Bullets(<String>[
          '`dartvel.module.csp` adds the origins the module\'s third-party '
              'scripts need to your `dartvel.security.pageCsp`. Origins only, '
              'never a keyword.',
          '`dartvel.module.start` names a function called with the '
              'registered module, in the client and on the server. '
              '`dartvel.modules.<id>.config` reaches the module as '
              '`DV.Modules.<id>.config`.',
          '`DV.Modules.publish(topic, payload)` and '
              '`DV.Modules.subscribe(topic, listener)` carry plain data '
              'between modules that do not import each other. A store module '
              'that confirms a payment publishes `commerce.purchase`, and the '
              'analytics modules report it.',
        ]),
      ],
    ),
    DocsSection(
      id: 'switch-on-and-off',
      title: 'Switch modules on and off while the app runs',
      children: <Widget>[
        DocsText(
          'A module works like a WordPress plugin. It can be enabled, '
          'disabled and removed while the app runs, with no rebuild. The '
          'state is kept in the framework database, so it is still there '
          'after a restart.',
        ),
        DocsShell(<String>[
          '# modules/invoicing/pubspec.yaml',
          'dartvel:',
          '  module:',
          '    id: invoicing',
          '    name: Invoicing',
          '    description: Quotes, invoices and receipts.',
          '    version: 1.2.0',
          '    dependsOn: [core]          # modules this one needs',
          '    hooks:                     # functions in lib/<package>.dart',
          '      install: installInvoicing',
          '      enable: enableInvoicing',
          '      disable: disableInvoicing',
          '      uninstall: uninstallInvoicing',
          '      upgrade: upgradeInvoicing',
          '    settings:',
          '      currency: {type: choice, options: [NGN, USD], default: NGN}',
          '      vatBasisPoints: {type: int, default: 750, label: VAT rate}',
          '    ui: contributeInvoicing    # a function in lib/ui.dart',
        ]),
        Bullets(<String>[
          'Disabled: the module\'s pages answer 404 on the server and in the '
              'app, its backend functions answer 404, and its menu links, '
              'dashboard cards and topic listeners go quiet. Its data stays.',
          'Removed (uninstalled): the uninstall hook runs first, then the '
              'records of every data model the module owns are deleted and '
              'its settings are forgotten. Turning it on again installs it '
              'fresh.',
          'A module another enabled module needs cannot be disabled, and one '
              'another installed module needs cannot be removed. The error '
              'names the module in the way. `required: true` marks a core '
              'module that can never be switched off.',
          '`dartvel.modules.<id>.enabled: false` in the app makes a module '
              'start switched off on a fresh install.',
          'A module that depends on one the app does not mount stops the '
              'build, and `dartvel doctor` says which.',
          'Install runs the first time a module is switched on; upgrade '
              'runs when the app carries a new version of it.',
          'With tenant:, enable and disable switch a module for one tenant '
              'only: its pages, functions, menu links and cards go for that '
              'tenant, and DV.Modules.isEnabled answers for the tenant of the '
              'request. Off for the whole app is off for every tenant; '
              'install, upgrade and remove stay app-wide.',
        ]),
        DocsShell(<String>[
          'await DV.Modules.disable(\'invoicing\');',
          'await DV.Modules.enable(\'invoicing\');',
          'await DV.Modules.uninstall(\'invoicing\');',
          '// One tenant only (the others keep it):',
          'await DV.Modules.disable(\'invoicing\', tenant: DV.currentTenant);',
          'DV.Modules.invoicing.enabled;',
          'DV.Modules.invoicing.settings.get<String>(\'currency\');',
          'await DV.Modules.invoicing.settings.set(\'currency\', \'USD\');',
        ]),
        DocsSubheading('Menus, dashboard cards and other extension points'),
        DocsText(
          'A module adds to the app through slots: the main menu, dashboard '
          'cards, the reports list and settings links. What a disabled module '
          'added disappears, and the app does not need to know which modules '
          'exist.',
        ),
        DocsShell(<String>[
          '// modules/invoicing/lib/ui.dart (client only, may use Flutter)',
          'void contributeInvoicing(DVModule module) {',
          '  module.contribute(DVModuleSlots.navigation,',
          '      DVModuleLink(label: \'Invoices\',',
          '          target: DVRouteTarget(module.resolve(DVRoutes.invoices.path))),',
          '      order: 20);',
          '}',
          '',
          '// the app\'s layout',
          'for (final link in DV.Modules.watch(context, DVModuleSlots.navigation))',
          '  ...',
        ]),
        Bullets(<String>[
          'Built-in slots: `DVModuleSlots.navigation`, `dashboard` '
              '(`DVModuleCard`), `reports` and `settings` (`DVModuleLink`). '
              'Any module or app can open its own: '
              '`const DVModuleSlot<MyThing>(\'invoicing.documentActions\')`.',
          '`DV.Modules.watch(context, slot)` rebuilds the widget when a '
              'module is switched on or off.',
          'The server-rendered page follows: what a module added through '
              '`DV.Modules.watch` (a link to its route, a card, a record '
              'section) is marked when the build captures the page, and the '
              'server leaves it out while the module is off, so readers '
              'without scripts and crawlers never see a dead link. The cards '
              'after it are already where the app draws them, so nothing '
              'moves when the app takes over. That holds with several '
              'modules off at once too: the build reads the page with each '
              'set of them off.',
          '`dartvel.module.start` runs on the server too, so it may not use '
              'Flutter; put menu links and cards in `ui`.',
        ]),
      ],
    ),
    DocsSection(
      id: 'studio',
      title: 'Switch, remove and set up modules in Studio',
      children: <Widget>[
        DocsText(
          'Studio\'s Modules screen, at /__studio/modules, works like the '
          'plugins page of a WordPress admin. Each module shows whether it '
          'is On, Off, Not installed or Failed, what it needs and what needs '
          'it.',
        ),
        Bullets(<String>[
          'The switch turns a module on or off while the app runs. Off takes '
              'its pages, menus and listeners away and keeps its data.',
          'Remove runs its uninstall and deletes the data it owns. Studio '
              'names that data and says it cannot be undone before it asks.',
          'A module another one still needs, or one marked required, is '
              'refused with the reason, the same words code gets.',
          'Settings opens /__studio/modules/<id>, a form made from the '
              'module\'s dartvel.module.settings: text for a string, a number '
              'field for an int or a double, a switch for a bool and a menu '
              'for a choice.',
          'Only the app\'s owner may change modules. Name someone else with '
              'DV.Auth.authorization.registerAction(dvStudioManageModulesAction, '
              '...).',
        ]),
      ],
    ),
    DocsSection(
      id: 'status',
      title: 'Status',
      children: <Widget>[
        DocsStatus(
          'Modules',
          missing: <String>[
            'Tree-shaking per environment, so a module with a heavy native '
                'library costs a web build nothing until a web page calls '
                'it.',
            'Ambient requirements: a module declaring the app lifecycle '
                'hooks, background work and push registration an SDK such '
                'as Firebase needs, wired into the target\'s entry points.',
            'Adding a published module to a running app without a rebuild. '
                'Modules are compiled in; switching them on and off needs no '
                'rebuild, adding a new one does.',
            'A module marketplace in Studio.',
            'Version ranges in dependsOn (a module depends on another by id, '
                'whatever its version).',
          ],
        ),
        DocsStatus(
          'Module Sources',
          missing: <String>[
            'Node on phones, a WebAssembly runtime without Node, and '
                'strings across WebAssembly.',
            'A .proto source, a Swift package with dependencies, the JVM '
                'outside Android, and a backend JVM carrier.',
            'A component library exported with exports: components.',
          ],
        ),
        DocsStatus('Module Health'),
        DocsStatus(
          'Module Distribution and Trust',
          missing: <String>[
            'Capabilities are checked at build time only. A running module\'s '
                'network and secret access are not checked yet.',
            'Nothing calls pub.dev to verify the publisher, so without a '
                'registry lookup it is recorded as unverified.',
          ],
        ),
      ],
    ),
  ],
);
