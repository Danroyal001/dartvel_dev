/// SSR-first in the app's own look, the build's side (`dartvel.web.ssrFirst`).
///
/// While the semantics capture has a route open in Chrome, [dvCaptureLayout]
/// resizes the page to each width the document is laid out for, in light and
/// dark, and records what the app painted (its capture hook's `snapshot()`,
/// `dvPaintSnapshot` in dartvel_flutter) and where each link, button and
/// field is ([dvLayoutControlsScript]). [dvApplySsrFirstLayout] then lays the
/// route's semantic HTML out from that file with `dvSsrFirstLayout`
/// (dartvel_core), in the app's own fonts ([dvLayoutFonts]). The result is the
/// route's captured HTML, which the static build writes and the web-server
/// binary serves from its manifest.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:dartvel_core/dartvel.dart'
    show DVLayoutFont, DVSsrThemePage, dvSsrFirstLayout, dvSsrFirstTheme, dvSsrFirstThemeFromPages, dvSsrFirstThemePage, dvSsrFirstThemeStyle, dvSsrThemeId;
import 'package:path/path.dart' as p;
import 'package:puppeteer/puppeteer.dart';

import 'semantics_capture.dart' show dvSemanticsPathFor;

/// The size every route's semantics tree is read at: the document is the
/// page as a laptop shows it, with what a narrow screen folds into a menu
/// (a docs side menu, header links) written out. It is puppeteer's own
/// default, which is what the first route of every tab was always read at;
/// it is named so that nothing else decides it.
const DeviceViewport dvSemanticsReadViewport = DeviceViewport(width: 1280, height: 1024);

/// The widths the document is laid out for unless `ssrFirst.widths` says:
/// small and common phones, a tablet upright and lying down, a laptop and a
/// desktop. Between two of them every box moves linearly.
const List<int> dvSsrFirstDefaultWidths = <int>[360, 390, 768, 1024, 1366, 1920];

/// The screen height a width is captured at: what a screen that wide
/// usually is, since a section sized to the screen is laid out from it.
int dvSsrFirstHeight(int width) {
  if (width < 375) return 800;
  if (width <= 480) return 844;
  if (width <= 900) return 1024;
  if (width <= 1100) return 768;
  if (width <= 1500) return 900;
  return 1080;
}

/// The second screen height a width is read at: a quarter taller. What
/// moves or grows between the two (a hero the height of the screen, what
/// follows it, a bar pinned to the bottom) is laid out in `dvh`, so the
/// document fits a screen of any height as the app does.
int dvSsrFirstTallHeight(int height) => (height * 1.25).round();

/// Where a route's layout capture is written: beside its semantics tree.
String dvLayoutCapturePathFor(String projectRoot, String route) =>
    dvSemanticsPathFor(projectRoot, route).replaceFirst(RegExp(r'\.json$'), '.layout.json');

/// Each link, button, field and password eye on the semantics host, with
/// its box: `[{k: a|b|f|r, href, name, r: [left, top, width, height]}]`.
const String dvLayoutControlsScript = r'''() => {
  const host = document.querySelector('flt-semantics-host');
  if (!host) return '[]';
  const own = (el) => {
    let text = '';
    for (const child of el.childNodes) {
      if (child.nodeType === Node.TEXT_NODE || child.tagName === 'SPAN') text += child.textContent;
    }
    return text.trim();
  };
  const box = (el) => {
    const r = el.getBoundingClientRect();
    const round = (v) => Math.round(v * 100) / 100;
    return [round(r.left + scrollX), round(r.top + scrollY), round(r.width), round(r.height)];
  };
  const out = [];
  const seen = new Set();
  for (const el of host.querySelectorAll('a[href], [role="button"], input, textarea, [flt-semantics-identifier^="dartvel:reveal"], [flt-semantics-identifier^="dartvel:module|"], [flt-semantics-identifier^="dartvel:row|"]')) {
    if (seen.has(el)) continue;
    seen.add(el);
    const r = box(el);
    if (r[2] < 1 || r[3] < 1) continue;
    const identifier = el.getAttribute('flt-semantics-identifier') || '';
    if (identifier.startsWith('dartvel:reveal')) {
      out.push({k: 'r', name: el.getAttribute('aria-label') || own(el), r});
    } else if (identifier.startsWith('dartvel:row|')) {
      // A row of a list whose length changes by request (DVModifier.pageRow):
      // its box marks what is painted inside it with the row, which the
      // server repeats or leaves out with it. A link inside it is read below.
      out.push({k: 'w', name: identifier.slice('dartvel:row|'.length), r});
    } else if (identifier.startsWith('dartvel:module|') && el.tagName !== 'A') {
      // A module's card or section (module_slots.dart): its box marks what
      // is painted inside it, which the server leaves out with it while the
      // module is off. A module's link is read as a link below.
      out.push({k: 'm', name: identifier.slice('dartvel:module|'.length), r});
    } else if (el.tagName === 'A') {
      // A link a module added says whose it is: the capture reads the page
      // again with that module off.
      const link = {k: 'a', href: el.getAttribute('href'), name: el.getAttribute('aria-label') || own(el)};
      if (identifier.startsWith('dartvel:module|')) link.m = identifier.slice('dartvel:module|'.length);
      link.r = r;
      out.push(link);
    } else if (el.tagName === 'INPUT' || el.tagName === 'TEXTAREA') {
      // The field's node, not the input Flutter sizes inside it.
      const node = el.closest('flt-semantics');
      out.push({k: 'f', name: el.getAttribute('aria-label') || '', r: node ? box(node) : r});
    } else {
      out.push({k: 'b', name: el.getAttribute('aria-label') || own(el), r});
    }
  }
  return JSON.stringify(out);
}''';

/// How long an app that says when it is idle must have been ready -- idle,
/// at its size, in the scheme it was told -- before its picture is taken.
const Duration dvSnapshotQuiet = Duration(milliseconds: 100);

/// What the app has painted now, or null when it has no capture hook.
const String _snapshotScript = '''() => {
  const hook = globalThis.__dartvelCapture;
  return hook && typeof hook.snapshot === "function" ? hook.snapshot() : null;
}''';

/// One read of an app whose hook says when it is idle, done in the page:
/// waits until the app has been ready -- nothing left to draw, told
/// `scheme` -- at every look for `quietMs` on end (or `budgetMs` has passed),
/// then takes its picture and, when `withControls`, the boxes of its controls
/// in the same moment. Returns `[picture, controls]`, or false when the hook
/// does not say when it is idle (the caller reads it the older way).
///
/// In the page rather than polled from Dart: a poll from Dart is a round trip
/// per look, at a tenth of a second apart, so a picture was taken up to two
/// tenths after the app was ready, and its controls a round trip after that,
/// when the app may have moved on (an idle backfill building rows, an image
/// arriving). Eighteen pictures a route, on a site of hundreds of routes.
/// The quiet time is the same; only the time lost after it is gone.
const String _settledReadScript = '''async (scheme, quietMs, budgetMs, withControls) => {
  const hook = globalThis.__dartvelCapture;
  if (!hook || typeof hook.idle !== "function" || typeof hook.brightness !== "function") return false;
  const end = Date.now() + budgetMs;
  let since = -1;
  while (Date.now() < end) {
    await new Promise((resolve) => setTimeout(resolve, 10));
    if (hook.idle() && hook.brightness() === scheme) {
      const now = Date.now();
      if (since < 0) since = now;
      if (now - since >= quietMs) break;
    } else {
      since = -1;
    }
  }
  const picture = typeof hook.snapshot === "function" ? hook.snapshot() : null;
  return [picture, withControls && picture != null ? ($dvLayoutControlsScript)() : null];
}''';

/// A picture, and the boxes of the controls read with it when asked for.
typedef _Read = ({Map<String, Object?> snapshot, List<Object?>? controls});

Future<void> _scheme(Page page, String scheme) =>
    // puppeteer's MediaFeature spells the colour-scheme feature wrongly, so
    // the protocol call is made as written. Reduced motion stays on: the
    // document is the page at rest, as the semantics read is.
    page.devTools.client.send('Emulation.setEmulatedMedia', <String, Object?>{
      'features': <Map<String, String>>[
        <String, String>{'name': 'prefers-color-scheme', 'value': scheme},
        <String, String>{'name': 'prefers-reduced-motion', 'value': 'reduce'},
      ],
    });

/// The snapshot once the app has been told [scheme] and three reads a
/// quarter second apart agree (or after [settle]).
///
/// Waiting for the scheme matters: a theme switch reaches the app a frame
/// or more after the browser's, and Material animates it, so a read taken at
/// once is the old scheme's colours, and holds still long enough to look
/// settled. sigmadev.digital's pricing page was laid out in dark colours for the
/// light scheme at 1024 that way.
///
/// With [withControls], the boxes of the links, buttons and fields
/// ([dvLayoutControlsScript]) come with it, read in the same moment when the
/// app says when it is idle.
Future<_Read?> _settledSnapshot(Page page, Duration settle, String scheme, int width,
    {int? height, bool withControls = false}) async {
  final DateTime deadline = DateTime.now().add(settle);
  // An app whose hook says when it is idle and which scheme it has been told
  // is read once, when both are so: a picture is the largest thing the
  // capture moves, and three of each per width made the read of a site of
  // two hundred pages take an hour.
  //
  // Idle is not enough on its own: a resize reaches the app a frame or more
  // after the browser's, and on a loaded machine the app can be idle at its
  // old width meanwhile. A picture at the wrong width is read again.
  while (true) {
    final int budget = deadline.difference(DateTime.now()).inMilliseconds;
    final Object? read = await page.evaluate<Object?>(_settledReadScript,
        args: <Object?>[scheme, dvSnapshotQuiet.inMilliseconds, budget < 0 ? 0 : budget, withControls]);
    if (read is! List) break;
    final Object? now = read[0];
    if (now is! String) return null;
    final Object? decoded = jsonDecode(now);
    if (decoded is! Map) return null;
    if ((_atWidth(decoded, width) && _atHeight(decoded, height)) || !DateTime.now().isBefore(deadline)) {
      final Object? controls = read[1];
      return (
        snapshot: decoded.cast<String, Object?>(),
        controls: controls is String ? jsonDecode(controls) as List<Object?> : null,
      );
    }
  }
  final List<String> reads = <String>[];
  while (true) {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final String? now = await page.evaluate<String?>(_snapshotScript);
    if (now == null) return null;
    final Object? decoded = jsonDecode(now);
    if (decoded is! Map) return null;
    final Object? told = decoded['brightness'];
    final bool arrived = (told == null || told == scheme) && _atWidth(decoded, width) && _atHeight(decoded, height);
    if (arrived) reads.add(now);
    final int count = reads.length;
    final bool still = count >= 3 && reads[count - 1] == reads[count - 2] && reads[count - 2] == reads[count - 3];
    if (still || DateTime.now().isAfter(deadline)) {
      return (
        snapshot: decoded.cast<String, Object?>(),
        controls: withControls
            ? jsonDecode(await page.evaluate<String>(dvLayoutControlsScript)) as List<Object?>
            : null,
      );
    }
  }
}

/// Whether [snapshot] was drawn at [height] (within a pixel), when one is
/// asked for.
bool _atHeight(Map<Object?, Object?> snapshot, int? height) {
  final Object? drawn = snapshot['height'];
  return height == null || drawn is! num || (drawn - height).abs() <= 1;
}

/// Whether [snapshot] was drawn at [width] (within a pixel).
bool _atWidth(Map<Object?, Object?> snapshot, int width) {
  final Object? drawn = snapshot['width'];
  return drawn is! num || (drawn - width).abs() <= 1;
}

/// Records the route open in [page] at each of [widths], light and dark, and
/// writes it to [path]. Returns false, writing nothing, when the app has no
/// capture hook. The page is put back at [restore] -- by default the size it
/// was at when the capture began -- and the light scheme.
///
/// Put back where it was found, not at a fixed size: the semantics read of
/// the next route in the same tab happens at whatever size this leaves. It
/// used to leave a fixed 800 x 600, so every route a tab moved to after its
/// first was read at 800 px. dartvel.dev's docs shell is the narrow one there,
/// and every docs page but the first few shipped a menu button and no menu,
/// while the menu and header links, painted at 1366 and 1920, were laid out
/// as pictures of text with no link behind them.
///
/// Every width in the light scheme first, then every width in the dark: one
/// switch of scheme rather than one per width.
Future<bool> dvCaptureLayout(
  Page page,
  List<int> widths, {
  required String path,
  DeviceViewport? restore,
  Duration settle = const Duration(seconds: 8),
}) async {
  final DeviceViewport back = restore ?? page.viewport ?? dvSemanticsReadViewport;
  final List<Map<String, Object?>> captured = <Map<String, Object?>>[];
  try {
    await _scheme(page, 'light');
    for (final int width in widths) {
      final int height = dvSsrFirstHeight(width);
      await page.setViewport(DeviceViewport(width: width, height: height));
      final _Read? light = await _settledSnapshot(page, settle, 'light', width, withControls: true);
      if (light == null) return false;
      final Map<String, Object?> entry = <String, Object?>{
        'width': width,
        'height': height,
        'light': light.snapshot,
        'controls': light.controls,
      };
      // The same width at a taller screen, light only: the layout does not
      // change with the scheme.
      final int tallHeight = dvSsrFirstTallHeight(height);
      await page.setViewport(DeviceViewport(width: width, height: tallHeight));
      final _Read? tall =
          await _settledSnapshot(page, settle, 'light', width, height: tallHeight, withControls: true);
      if (tall != null) {
        entry['tall'] = <String, Object?>{
          'height': tallHeight,
          'items': tall.snapshot['items'],
          if (tall.snapshot['pg'] != null) 'pg': tall.snapshot['pg'],
          'controls': tall.controls,
        };
      }
      captured.add(entry);
    }
    await _scheme(page, 'dark');
    for (final Map<String, Object?> entry in captured) {
      final int width = entry['width']! as int;
      await page.setViewport(DeviceViewport(width: width, height: entry['height']! as int));
      final _Read? dark = await _settledSnapshot(page, settle, 'dark', width);
      if (dark != null) entry['dark'] = dark.snapshot;
    }
    await _captureModulesOff(page, captured, settle);
  } finally {
    await _scheme(page, 'light');
    await page.setViewport(back);
  }
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(jsonEncode(<String, Object?>{'widths': captured}));
  return true;
}

/// The modules that contributed to the page at some width of [captured]: a
/// card or section (`k: m`) or a link (`m`), sorted.
List<String> _modulesOnPage(List<Map<String, Object?>> captured) {
  final Set<String> modules = <String>{};
  for (final Map<String, Object?> entry in captured) {
    for (final Object? control in (entry['controls'] as List<Object?>? ?? const <Object?>[])) {
      if (control is! Map) continue;
      final Object? module = control['k'] == 'm' ? control['name'] : control['m'];
      if (module is String && module.isNotEmpty) modules.add(module);
    }
  }
  return modules.toList()..sort();
}

const String _modulesOffScript = '''(ids) => {
  const hook = globalThis.__dartvelCapture;
  return !!(hook && typeof hook.modulesOff === "function" && hook.modulesOff(ids));
}''';

const String _locationScript = '''() => {
  const hook = globalThis.__dartvelCapture;
  return hook && typeof hook.location === "function" ? String(hook.location()) : null;
}''';

const String _goScript = '''(path) => {
  const hook = globalThis.__dartvelCapture;
  if (hook && typeof hook.go === "function") hook.go(path);
}''';

/// The sets of [modules] (sorted) the capture reads the page with switched
/// off: each one alone, then each pair, and so on. Every set when there are
/// up to four (15 reads at most); past that, each one and each pair, and
/// three or more off at once add up their moves.
List<List<String>> dvModuleOffSets(List<String> modules) {
  final int largest = modules.length <= 4 ? modules.length : 2;
  final List<List<String>> sets = <List<String>>[];
  void pick(int from, List<String> chosen, int size) {
    if (chosen.length == size) {
      sets.add(List<String>.of(chosen));
      return;
    }
    for (int i = from; i < modules.length; i++) {
      pick(i + 1, <String>[...chosen, modules[i]], size);
    }
  }

  for (int size = 1; size <= largest; size++) {
    pick(0, <String>[], size);
  }
  return sets;
}

/// Reads the page again at each width of [captured] (light, first height)
/// with each module that contributed to it switched off, and each set of
/// them together ([dvModuleOffSets]), into each width's `off` under the
/// set's ids joined by a space: where the app lays out what is left. The
/// server-rendered page moves its pieces there while those modules are off
/// (`dvSsrFirstLayout`), so switching modules off in Studio leaves no gap and
/// no jump at the handover, one or several. A module whose own page this is
/// (the page is not found with it off) is not read off, alone or in a set.
/// The app is put back as it was.
Future<void> _captureModulesOff(Page page, List<Map<String, Object?>> captured, Duration settle) async {
  final List<String> modules = _modulesOnPage(captured);
  if (modules.isEmpty) return;
  final String? home = await page.evaluate<String?>(_locationScript);
  final Set<String> ownPage = <String>{};
  bool switched = false;
  try {
    await _scheme(page, 'light');
    for (final List<String> set in dvModuleOffSets(modules)) {
      if (set.any(ownPage.contains)) continue;
      final String module = set.join(' ');
      if (await page.evaluate<bool>(_modulesOffScript, args: <Object?>[jsonEncode(set)]) != true) {
        return;
      }
      switched = true;
      final Map<String, Map<String, Object?>> reads = <String, Map<String, Object?>>{};
      bool moved = false;
      for (final Map<String, Object?> entry in captured) {
        final int width = entry['width']! as int;
        await page.setViewport(DeviceViewport(width: width, height: entry['height']! as int));
        final _Read? read = await _settledSnapshot(page, settle, 'light', width, withControls: true);
        if (home != null && await page.evaluate<String?>(_locationScript) != home) {
          moved = true;
          break;
        }
        if (read == null) continue;
        reads['$width'] = <String, Object?>{'items': read.snapshot['items'], 'controls': read.controls};
      }
      if (moved) {
        // Its own page: put the module back on and the page back where it was.
        if (set.length == 1) ownPage.add(module);
        await page.evaluate<bool>(_modulesOffScript, args: <Object?>['[]']);
        await page.evaluate<void>(_goScript, args: <Object?>[home]);
        continue;
      }
      for (final Map<String, Object?> entry in captured) {
        final Map<String, Object?>? read = reads['${entry['width']}'];
        if (read == null) continue;
        ((entry['off'] ??= <String, Object?>{}) as Map<String, Object?>)[module] = read;
      }
    }
  } finally {
    if (switched) await page.evaluate<bool>(_modulesOffScript, args: <Object?>['[]']);
  }
}

/// The fonts the app draws with, from the FontManifest.json under [webRoot]
/// as the build left it (subset, WOFF2, content-hashed), by family.
Map<String, List<DVLayoutFont>> dvLayoutFonts(String webRoot) {
  final File manifest = File(p.join(webRoot, 'assets', 'FontManifest.json'));
  if (!manifest.existsSync()) return const <String, List<DVLayoutFont>>{};
  final Object? decoded;
  try {
    decoded = jsonDecode(manifest.readAsStringSync());
  } on FormatException {
    return const <String, List<DVLayoutFont>>{};
  }
  if (decoded is! List) return const <String, List<DVLayoutFont>>{};
  final Map<String, List<DVLayoutFont>> fonts = <String, List<DVLayoutFont>>{};
  for (final Object? family in decoded) {
    if (family is! Map || family['family'] is! String) continue;
    final List<DVLayoutFont> files = <DVLayoutFont>[
      for (final Object? font in (family['fonts'] as List<Object?>? ?? const <Object?>[]))
        if (font is Map && font['asset'] is String)
          DVLayoutFont(
            'assets/${font['asset']}',
            weight: font['weight'] is num ? (font['weight'] as num).toInt() : int.tryParse('${font['weight']}'),
            style: font['style'] is String ? font['style'] as String : null,
          ),
    ];
    if (files.isNotEmpty) fonts[family['family'] as String] = files;
  }
  return fonts;
}

/// [html], the semantic HTML of [route], laid out from its layout capture
/// when there is one; as it was otherwise.
String dvApplySsrFirstLayout(
  String projectRoot,
  String route,
  String html,
  Map<String, List<DVLayoutFont>> fonts,
) {
  final File file = File(dvLayoutCapturePathFor(projectRoot, route));
  if (!file.existsSync()) return html;
  final Object? capture;
  try {
    capture = jsonDecode(file.readAsStringSync());
  } on FormatException {
    return html;
  }
  if (capture is! Map) return html;
  return dvSsrFirstLayout(html, capture.cast<String, Object?>(), fonts: fonts);
}

/// [shell] carrying the app's look for a page the build could not capture
/// (`dvSsrFirstTheme`), worked out from each route of [pages] (its semantic
/// HTML, before it was laid out) that has a layout capture. The web-server
/// binary renders a parameterised route's data document in it. A theme from
/// an earlier build is replaced; with nothing captured the shell is returned
/// without one.
String dvWithSsrFirstTheme(
  String projectRoot,
  String shell,
  Map<String, String> pages,
  Map<String, List<DVLayoutFont>> fonts,
) {
  final String bare = _withoutTheme(shell);
  final List<(String, Map<String, Object?>)> captured = <(String, Map<String, Object?>)>[];
  pages.forEach((String route, String html) {
    final File file = File(dvLayoutCapturePathFor(projectRoot, route));
    if (!file.existsSync()) return;
    try {
      final Object? capture = jsonDecode(file.readAsStringSync());
      if (capture is Map) captured.add((html, capture.cast<String, Object?>()));
    } on FormatException {
      return;
    }
  });
  return _withTheme(bare, dvSsrFirstTheme(captured, fonts: fonts));
}

String _withoutTheme(String shell) => shell.replaceAll(RegExp('<style id="$dvSsrThemeId">[\\s\\S]*?</style>'), '');

String _withTheme(String bare, String? theme) {
  if (theme == null) return bare;
  final int head = bare.indexOf('</head>');
  if (head < 0) return bare;
  return '${bare.substring(0, head)}${dvSsrFirstThemeStyle(theme)}${bare.substring(head)}';
}

/// [dvWithSsrFirstTheme], each page laid out in one of [workers] isolates
/// (by default the cores, less one): the same shell, byte for byte, in a
/// fraction of the time on a site of hundreds of routes.
Future<String> dvWithSsrFirstThemeInParallel(
  String projectRoot,
  String shell,
  Map<String, String> pages,
  Map<String, List<DVLayoutFont>> fonts, {
  int? workers,
}) async =>
    dvShellWithSsrFirstTheme(shell, await dvSsrFirstThemeInParallel(projectRoot, pages, fonts, workers: workers));

/// [shell] carrying [theme] (a [dvSsrFirstThemeInParallel] result) in place
/// of any theme it had; with no theme, the shell without one.
String dvShellWithSsrFirstTheme(String shell, String? theme) => _withTheme(_withoutTheme(shell), theme);

/// The theme [dvWithSsrFirstThemeInParallel] writes into the shell, or null
/// when nothing captured gives one.
Future<String?> dvSsrFirstThemeInParallel(
  String projectRoot,
  Map<String, String> pages,
  Map<String, List<DVLayoutFont>> fonts, {
  int? workers,
}) async {
  final List<MapEntry<String, String>> entries = pages.entries.toList();
  final int count = (workers ?? Platform.numberOfProcessors - 1).clamp(1, entries.isEmpty ? 1 : entries.length);
  final List<List<(int, String, String)>> shares = <List<(int, String, String)>>[
    for (int share = 0; share < count; share++)
      <(int, String, String)>[
        for (int index = share; index < entries.length; index += count) (index, entries[index].key, entries[index].value),
      ],
  ];
  final List<List<(int, DVSsrThemePage?)>> done = await Future.wait(<Future<List<(int, DVSsrThemePage?)>>>[
    for (final List<(int, String, String)> share in shares)
      Isolate.run(() {
        // Only the first page with a layout lends the theme its layout, and
        // the first of all is the first of its share.
        bool first = true;
        return <(int, DVSsrThemePage?)>[
          for (final (int index, String route, String html) in share)
            (index, switch (_themePageOf(projectRoot, route, html, fonts)) {
              null => null,
              final DVSsrThemePage page when first => (() {
                  first = false;
                  return page;
                })(),
              final DVSsrThemePage page => page.withoutLayout,
            }),
        ];
      }),
  ]);
  final List<DVSsrThemePage?> ordered = List<DVSsrThemePage?>.filled(entries.length, null);
  for (final List<(int, DVSsrThemePage?)> part in done) {
    for (final (int index, DVSsrThemePage? page) in part) {
      ordered[index] = page;
    }
  }
  return dvSsrFirstThemeFromPages(ordered, fonts: fonts);
}

/// One page's part of the theme, from its layout capture; null as
/// [dvWithSsrFirstTheme] skips it (no capture, unreadable, not a map).
DVSsrThemePage? _themePageOf(String projectRoot, String route, String html, Map<String, List<DVLayoutFont>> fonts) {
  final File file = File(dvLayoutCapturePathFor(projectRoot, route));
  if (!file.existsSync()) return null;
  try {
    final Object? capture = jsonDecode(file.readAsStringSync());
    return capture is Map ? dvSsrFirstThemePage(html, capture.cast<String, Object?>(), fonts: fonts) : null;
  } on FormatException {
    return null;
  }
}
