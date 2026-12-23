// Local production-build verification for Studio. No live writes: the probe
// refuses any target that is not loopback, so it can only ever be pointed at a
// disposable server started from a build in this repository.
//
// DARTVEL_STUDIO_PROBE_EMAIL / DARTVEL_STUDIO_PROBE_PASSWORD name a
// disposable account that already holds the Studio grant.
//
//   dart run dartvel_cli:dartvel build web-server
//   DARTVEL_PORT=8826 DARTVEL_DATA_DIR=/tmp/probe build/server &
//   dart run packages/dartvel_cli/tool/studio_browser_check.dart \
//     http://127.0.0.1:8826 /tmp/studio-evidence
//
// It writes results.json, a summary.md and screenshots. A failure is a failure:
// the exit code is non-zero when any check fails, so this is usable from a
// script rather than by reading a log.
import 'dart:convert';
import 'dart:io';

import 'package:puppeteer/puppeteer.dart';

/// DARTVEL_STUDIO_PROBE_DARK=1 runs the probe in a browser started in dark mode.
final bool _dark = Platform.environment['DARTVEL_STUDIO_PROBE_DARK'] == '1';

/// Every Studio address the probe reads, with a word that must be in the
/// document the server sends for it.
const List<(String, String)> _screens = <(String, String)>[
  ('/__studio/pages', 'Pages'),
  ('/__studio/components', 'Components'),
  ('/__studio/sitemap', 'Site map'),
  ('/__studio/team', 'Team'),
  ('/__studio/data', 'Data'),
];

Future<void> main(List<String> args) async {
  final base = args.first;
  if (!['127.0.0.1', 'localhost', '::1'].contains(Uri.parse(base).host)) {
    throw ArgumentError('The probe requires a disposable local server.');
  }
  final out = Directory(args[1])..createSync(recursive: true);
  final email = Platform.environment['DARTVEL_STUDIO_PROBE_EMAIL']!;
  final password = Platform.environment['DARTVEL_STUDIO_PROBE_PASSWORD']!;
  final browser = await puppeteer.launch(
    executablePath: '/usr/bin/google-chrome',
    headless: true,
    args: [
      '--no-sandbox',
      '--disable-dev-shm-usage',
      // Dark is set when Chrome starts: emulating the colour scheme over CDP
      // did not reach the page here.
      if (_dark) '--blink-settings=preferredColorScheme=0',
    ],
  );
  final page = await browser.newPage();
  await page.setViewport(const DeviceViewport(width: 1440, height: 1000));
  final errors = <String>[];
  final results = <String, Object?>{};
  page.onError.listen((ClientError e) {
    // The message alone says what went wrong; the stack says where, and a
    // web-server-only null error is the kind that cannot be found from a
    // widget test because nothing in the widget tree is null in it.
    final StringBuffer buffer = StringBuffer(e.message ?? 'page error');
    final frames = e.details?.stackTrace?.callFrames;
    if (frames != null) {
      for (final callFrame in frames.take(6)) {
        buffer.write('\n    at ${callFrame.functionName.isEmpty ? '<anonymous>' : callFrame.functionName}'
            ' (${callFrame.url}:${callFrame.lineNumber}:${callFrame.columnNumber})');
      }
    }
    errors.add(buffer.toString());
  });
  // What each sign-in sent, as matches only (never the values): a refused
  // sign-in says which field the app had wrong.
  final List<Map<String, Object?>> signIns = <Map<String, Object?>>[];
  results['sign_in_requests'] = signIns;
  final List<String> authRequests = <String>[];
  results['auth_requests'] = authRequests;
  page.onRequest.listen((Request request) {
    if (request.url.contains('/api/auth/')) {
      authRequests.add('${request.method} ${Uri.parse(request.url).path} body ${(request.postData ?? '').length}');
    }
    if (!request.url.endsWith('/api/auth/sign-in')) return;
    try {
      final Object? body = jsonDecode(request.postData ?? '{}');
      if (body is Map) {
        signIns.add(<String, Object?>{
          'emailMatches': body['email'] == Platform.environment['DARTVEL_STUDIO_PROBE_EMAIL'],
          'emailLength': '${body['email'] ?? ''}'.length,
          'passwordMatches': body['password'] == Platform.environment['DARTVEL_STUDIO_PROBE_PASSWORD'],
          'passwordLength': '${body['password'] ?? ''}'.length,
        });
      }
    } on Object {
      signIns.add(<String, Object?>{'unreadable': true});
    }
  });
  final List<String> consoleLines = <String>[];
  results['console'] = consoleLines;
  page.onConsole.listen((ConsoleMessage e) => consoleLines.add('${e.type}: ${e.text}'));
  page.onConsole.listen((ConsoleMessage e) {
    if (e.type == ConsoleMessageType.error) errors.add(e.text ?? 'Console error');
  });
  Future<void> shot(String name) async =>
      File('${out.path}/$name.png').writeAsBytes(await page.screenshot());
  Future<String> path() => page.evaluate<String>('() => location.pathname');
  Future<void> ready() async {
    await page.waitForFunction(
        '() => document.querySelectorAll("flt-semantics").length > 5',
        timeout: const Duration(seconds: 60));
    await Future<void>.delayed(const Duration(seconds: 2));
  }
  Future<void> visit(String route) async {
    await page.goto('$base$route',
        wait: Until.networkIdle, timeout: const Duration(seconds: 60));
    await ready();
  }
  void check(String name, bool value, [Object? detail]) {
    results[name] = <String, Object?>{'pass': value, if (detail != null) 'detail': detail};
    stdout.writeln('$name: ${value ? 'PASS' : 'FAIL'}');
  }
  Future<void> control(String label) async {
    final point = await page.evaluate<Map<String, dynamic>>(r'''(label) => {
      const e = [...document.querySelectorAll('[role=button],button')].find(e =>
        (e.getAttribute('aria-label') || e.textContent).trim() === label);
      if (!e) throw Error('Missing control: ' + label);
      const r = e.getBoundingClientRect(); return {x:r.x+r.width/2,y:r.y+r.height/2};
    }''', args: [label]);
    await page.mouse.click(Point(point['x'] as num, point['y'] as num));
    await Future<void>.delayed(const Duration(seconds: 2));
  }
  /// Clicks where the app draws the field a screen reader calls [label]: its
  /// semantics node, never the server-rendered input the takeover hid and
  /// emptied (`data-dv-taken`), which still matches `input[type=...]`.
  Future<void> clickField(String label) async {
    final point = await page.evaluate<Map<String, dynamic>>(r'''(label) => {
      const named = e => (e.getAttribute('aria-label') || '').trim();
      // Never a server-rendered field (data-dv-field), taken or not yet.
      const fields = [...document.querySelectorAll('input:not([data-dv-field]), textarea:not([data-dv-field]), [role=textbox]')];
      // The field, not the text naming it above: of the matches, the largest.
      const area = e => { const r = e.getBoundingClientRect(); return r.width * r.height; };
      const node = [...fields, ...document.querySelectorAll('flt-semantics')].filter(e => {
        const name = named(e);
        return name.toLowerCase().startsWith(label.toLowerCase()) && !/show|hide/i.test(name) && area(e) > 0;
      }).sort((a, b) => area(b) - area(a))[0];
      if (!node) throw Error('No field named ' + label);
      const r = node.getBoundingClientRect();
      return {x: r.x + Math.min(40, r.width / 2), y: r.y + r.height / 2};
    }''', args: <Object?>[label]);
    await page.mouse.click(Point(point['x'] as num, point['y'] as num));
    await Future<void>.delayed(const Duration(milliseconds: 400));
  }
  Future<void> login({required bool tab}) async {
    await page.waitForSelector('input[type=password]');
    // Typed once the app has the page: the takeover hides the server-rendered
    // form, and typing goes to the fields the app draws.
    await ready();
    // The takeover is done when the app marks the document.
    await page.waitForFunction("() => document.documentElement.hasAttribute('data-dv-app')",
        timeout: const Duration(seconds: 60));
    // sendCharacter uses the browser's text-input path, avoiding Puppeteer's
    // inconsistent NumpadSubtract locations for a hyphen in an email/password.
    // Each field is read back from the input the app focused, and typed again
    // if the takeover was still settling when it was clicked.
    // Real key events, as a person types; insertText (sendCharacter) only for
    // a hyphen, whose key Puppeteer can place on the number pad.
    Future<void> typeKeys(String text) => text.contains('-')
        ? page.keyboard.sendCharacter(text)
        : page.keyboard.type(text, delay: const Duration(milliseconds: 20));
    Future<void> typeInto(String label, String text) async {
      for (var attempt = 0; attempt < 3; attempt++) {
        await clickField(label);
        await page.evaluate<Object?>('() => { const e = document.activeElement; if (e && "value" in e) e.select(); }');
        await typeKeys(text);
        await Future<void>.delayed(const Duration(milliseconds: 300));
        final String typed = await page.evaluate<String>('() => document.activeElement?.value ?? ""');
        if (typed == text) return;
      }
      check('login_typed_${label.toLowerCase()}', false, 'the field did not keep what was typed');
    }
    final List<Map<String, Object?>> signInSteps = <Map<String, Object?>>[];
    (results['sign_in_steps'] ??= <Object?>[]) as List<Object?>;
    (results['sign_in_steps']! as List<Object?>).add(signInSteps);
    Future<void> step(String name) async {
      final Map<String, dynamic> state = await page.evaluate<Map<String, dynamic>>(r'''() => ({
        navigations: performance.getEntriesByType('navigation').length,
        timeOrigin: performance.timeOrigin,
        app: document.documentElement.hasAttribute('data-dv-app'),
        carried: document.documentElement.getAttribute('data-dv-carried'),
        url: location.pathname + location.search,
      })''');
      String load = '';
      try {
        load = File('/proc/loadavg').readAsStringSync().split(' ').take(3).join(' ');
      } on Object {
        load = '?';
      }
      signInSteps.add(<String, Object?>{'step': name, ...state, 'load': load});
    }
    await step('before typing');
    await typeInto('Email', email);
    // Flutter moves one editing input between its fields, so the password is
    // reached the way a person reaches it from the email: Tab.
    await page.keyboard.press(Key.tab);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final bool onPassword = await page.evaluate<bool>('() => document.activeElement?.type === "password"');
    check('login_tab_reaches_password', onPassword);
    var passwordKept = false;
    for (var attempt = 0; attempt < 3 && !passwordKept; attempt++) {
      await page.evaluate<Object?>('() => document.activeElement?.select?.()');
      await typeKeys(password);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      passwordKept = await page.evaluate<String>('() => document.activeElement?.value ?? ""') == password;
    }
    check('login_password_kept', passwordKept);
    if (tab) {
      // The password field has a show-password button after it, so Sign in is
      // reached within two presses of Tab.
      final List<String> order = <String>[];
      for (var press = 0; press < 2 && (order.isEmpty || order.last != 'Sign in'); press++) {
        await page.keyboard.press(Key.tab);
        await Future<void>.delayed(const Duration(milliseconds: 300));
        order.add(await page.evaluate<String>(r'''() => {
          const e=document.activeElement;
          return (e?.getAttribute('aria-label') || e?.textContent || '').trim();
        }'''));
      }
      // The app's Sign in, not the server-rendered form's button of the same
      // name that the takeover left in the document.
      final bool inApp = await page.evaluate<bool>(
          '() => !!document.activeElement?.closest("flutter-view, flt-semantics-host, flt-glass-pane")');
      check('login_tab_reaches_sign_in', order.last == 'Sign in' && inApp, <Object?>[...order, inApp ? 'in the app' : 'outside the app']);
      await shot('login-focused');
      await step('at the login-focused screenshot');
      // Submitted from the password field, as the second sign-in is: Enter on
      // the focused Sign in button sent empty fields in every run (reported
      // separately), and this probe checks the screens behind the sign-in.
      await clickField('Password');
      await page.keyboard.press(Key.end);
    }
    await step('before Enter');
    await page.keyboard.press(Key.enter);
    await page.waitForFunction('() => !location.pathname.endsWith("/login")',
        timeout: const Duration(seconds: 30));
    await ready();
  }
  try {
    await visit('/__studio/data');
    check('guard_preserves_deep_link', await page.evaluate<bool>(
        '() => location.pathname.endsWith("/login") && new URLSearchParams(location.search).get("from") === "/__studio/data"'));
    final ax = await page.accessibility.snapshot();
    File('${out.path}/login-accessibility.txt').writeAsStringSync('$ax');
    check('login_accessible_button', '$ax'.contains('role: button, name: Sign in'));
    check('login_labelled_fields', await page.evaluate<bool>(r'''() =>
      [...document.querySelectorAll('input')].every(i =>
        (i.getAttribute('aria-label') || i.getAttribute('placeholder') ||
         (i.labels && i.labels.length)).toString().length > 0)'''));
    await login(tab: true);
    check('login_returns_to_data', await path() == '/__studio/data', await path());
    await shot('data');
    // The render path, read with scripting switched off: what a reader with
    // JavaScript disabled, a crawler or a printer is served is the document,
    // not an empty body Flutter has yet to paint over.
    await page.setJavaScriptEnabled(false);
    for (final (route, word) in _screens) {
      final response = await page.goto('$base$route',
          timeout: const Duration(seconds: 30));
      final body = _visibleText(await page.content ?? '');
      final int? status = response?.status;
      check('server_renders_$route', status == 200 && body.contains(word),
          '$status, ${body.length} chars, "${_excerpt(body, word)}"');
    }
    await page.goto('$base/__studio/login', timeout: const Duration(seconds: 30));
    File('${out.path}/server-rendered-login.html')
        .writeAsStringSync(await page.content ?? '');
    await page.setJavaScriptEnabled(true);

    await visit('/__studio/data');
    await control('Team');
    final teamPath = await path();
    check('rail_updates_address', teamPath == '/__studio/access', teamPath);
    await page.goBack(wait: Until.networkIdle);
    await ready();
    check('browser_back', await path() == '/__studio/data', await path());
    await page.goForward(wait: Until.networkIdle);
    await ready();
    check('browser_forward', await path() == teamPath, await path());
    for (final route in ['pages', 'components', 'sitemap', 'team', 'data/SitePage']) {
      await visit('/__studio/$route');
      check('deep_link_$route', await path() == '/__studio/$route', await path());
    }
    await visit('/__studio/pages');
    check('native_find', await page.evaluate<bool>('() => window.find("Pages")'));
    await page.keyboard.down(Key.controlLeft);
    await page.keyboard.press(Key.keyF);
    await page.keyboard.up(Key.controlLeft);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await page.keyboard.sendCharacter('Pages');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await shot('find');
    results['find_ui'] = await page.evaluate<String>('() => document.body.innerText');
    await page.keyboard.press(Key.escape);
    final tabs = <String>[];
    for (var i = 0; i < 12; i++) {
      await page.keyboard.press(Key.tab);
      tabs.add(await page.evaluate<String>(r'''() => {
        const e=document.activeElement;
        return (e?.getAttribute('role') || e?.tagName || '') + ':' +
          (e?.getAttribute('aria-label') || e?.textContent || '').trim().slice(0,70);
      }'''));
    }
    check('tab_visits_controls', tabs.toSet().length > 3, tabs);
    check('tab_reaches_a_control',
        tabs.any((String t) => t.startsWith('button:')), tabs);
    await shot('pages-focused');
    final tree = await page.accessibility.snapshot();
    File('${out.path}/pages-accessibility.txt').writeAsStringSync('$tree');
    check('screen_reader_buttons', '$tree'.contains('role: button'));
    // Select actual visible text with a pointer drag, then copy it. A synthetic
    // DOM Range alone would not prove Flutter's selection/copy path works.
    final box = await page.evaluate<Map<String, dynamic>>(r'''() => {
      const all=[...document.querySelectorAll('flt-semantics')].filter(e =>
        !e.querySelector('flt-semantics') && e.textContent.trim().length > 25);
      const e=all.find(e => {const r=e.getBoundingClientRect();return r.x>250&&r.y>60&&r.bottom<950&&r.width>100;});
      if(!e) return {}; const r=e.getBoundingClientRect();
      return {x:r.x,y:r.y,w:r.width,h:r.height,text:e.textContent};
    }''');
    results['selection_target'] = box;
    if (box.isNotEmpty) {
      final x = (box['x'] as num).toDouble(), y = (box['y'] as num).toDouble();
      final width = (box['w'] as num).toDouble();
      await page.mouse.move(Point(x + 2, y + 9));
      await page.mouse.down();
      await page.mouse.move(Point(x + width - 2, y + 9), steps: 20);
      await page.mouse.up();
      await shot('selection');
      await browser.defaultBrowserContext.overridePermissions(base,
          [PermissionType.clipboardReadWrite, PermissionType.clipboardSanitizedWrite]);
      await page.keyboard.down(Key.controlLeft);
      await page.keyboard.press(Key.keyC);
      await page.keyboard.up(Key.controlLeft);
      final copied = await page.evaluate<String>('() => navigator.clipboard.readText()');
      check('selection_copy', copied.trim().isNotEmpty, copied);
    } else {
      check('selection_copy', false, 'No visible text target');
    }
    await _appIconChecks(page, base, out, check: check, shot: shot, visit: visit, path: path, control: control);
    await visit('/__studio/login?from=/__studio/components');
    await login(tab: false);
    check('password_enter_submits', await path() == '/__studio/components');
    await shot('components');
  } catch (error, stack) {
    results['probe_exception'] = '$error\n$stack';
    stderr.writeln(error);
    await shot('failure');
    exitCode = 1;
  } finally {
    check('no_page_errors', errors.isEmpty, errors);
    File('${out.path}/results.json').writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(results));
    File('${out.path}/summary.md').writeAsStringSync(_summary(results));
    await browser.close();
  }
  if (results['probe_exception'] != null ||
      results.values.any((Object? v) => v is Map && v['pass'] == false)) {
    exitCode = 1;
  }
}

/// Studio's App icon page (`/__studio/platforms/icon`): the server sends the
/// previews as pictures a reader can find and a screen reader names, the
/// pictures come from Studio's own API, the page has its own address and
/// history, and it reads at a phone's, a tablet's and a laptop's width in
/// light and dark.
Future<void> _appIconChecks(
  Page page,
  String base,
  Directory out, {
  required void Function(String name, bool value, [Object? detail]) check,
  required Future<void> Function(String name) shot,
  required Future<void> Function(String route) visit,
  required Future<String> Function() path,
  required Future<void> Function(String label) control,
}) async {
  const String route = '/__studio/platforms/icon';
  // The document, with scripting off: what a crawler, a printer or a reader
  // without JavaScript gets.
  await page.setJavaScriptEnabled(false);
  final Response? served = await page.goto('$base$route', timeout: const Duration(seconds: 30));
  final String html = await page.content ?? '';
  File('${out.path}/server-rendered-app-icon.html').writeAsStringSync(html);
  final List<String> alts = <String>[
    for (final RegExpMatch m in RegExp(r'<img[^>]*alt="([^"]*)"').allMatches(html)) m.group(1)!,
  ];
  check('app_icon_server_renders_pictures', served?.status == 200 && alts.length >= 10,
      '${served?.status}, ${alts.length} pictures: ${alts.take(4).join(' | ')}');
  check('app_icon_server_renders_captions',
      _visibleText(html).contains('Round launchers') && html.contains('<figcaption>'));
  await page.setJavaScriptEnabled(true);

  // Each picture is a PNG from Studio's API on the same origin.
  final String types = await page.evaluate<String>(r'''async (route) => {
    const r = await fetch(route.replace('/platforms/icon', '/api/platforms/icon/android-round.png'));
    return r.status + ' ' + r.headers.get('content-type');
  }''', args: <Object?>[route]);
  check('app_icon_picture_endpoint', types == '200 image/png', types);

  // Its own address, reached from Platforms, with history.
  await visit('/__studio/platforms');
  // The list arrives from Studio's API after the page itself is up. Each
  // card is one button to a screen reader, named by its heading and what
  // it says, as the Web card is.
  await page.waitForFunction(r'''() => [...document.querySelectorAll('[role=button],button')].some(e =>
      (e.getAttribute('aria-label') || e.textContent).trim().startsWith('App icon'))''',
      timeout: const Duration(seconds: 30));
  // Activated as a screen reader activates it: the node, not a point on it.
  await page.evaluate<Object?>(r'''() => [...document.querySelectorAll('[role=button],button')].find(e =>
      (e.getAttribute('aria-label') || e.textContent).trim().startsWith('App icon')).click()''');
  await Future<void>.delayed(const Duration(seconds: 2));
  check('app_icon_opens_at_its_address', await path() == route, await path());
  await page.goBack(wait: Until.networkIdle);
  await Future<void>.delayed(const Duration(seconds: 2));
  check('app_icon_back', await path() == '/__studio/platforms', await path());
  await page.goForward(wait: Until.networkIdle);
  await Future<void>.delayed(const Duration(seconds: 2));
  check('app_icon_forward', await path() == route, await path());
  await visit(route);
  check('app_icon_deep_link', await path() == route, await path());

  // Find, and what a screen reader hears.
  check('app_icon_find', await page.evaluate<bool>('() => window.find("Round launchers")'));
  final Object? tree = await page.accessibility.snapshot();
  File('${out.path}/app-icon-accessibility.txt').writeAsStringSync('$tree');
  check('app_icon_screen_reader_names',
      '$tree'.contains('Android: Round launchers (Samsung, Pixel)') && '$tree'.contains('Apple TV'), null);

  // A phone, a tablet and a laptop, light and dark.
  final String scheme = _dark ? 'dark' : 'light';
  check('app_icon_colour_scheme_is_$scheme', await page.evaluate<bool>(
      "() => matchMedia('(prefers-color-scheme: dark)').matches") == _dark);
  {
    for (final int width in <int>[390, 1024, 1366]) {
      await page.setViewport(DeviceViewport(width: width, height: 900));
      await visit(route);
      final bool overflow = await page.evaluate<bool>(
          '() => document.documentElement.scrollWidth > window.innerWidth + 1');
      check('app_icon_${width}_${scheme}_no_sideways_scroll', !overflow);
      // The app's own page, not the server document it takes over from.
      await page.waitForFunction(r'''() => [...document.querySelectorAll('flt-semantics')].some(e =>
          (e.getAttribute('aria-label') || '').startsWith('Android: Round launchers'))''',
          timeout: const Duration(seconds: 30));
      await Future<void>.delayed(const Duration(seconds: 2));
      // Headless Chrome sometimes captures a frame the worker-thread renderer
      // has not drawn yet: keep the fullest of a few captures.
      List<int> best = const <int>[];
      for (var attempt = 0; attempt < 6; attempt++) {
        final List<int> frame = await page.screenshot();
        if (frame.length > best.length) best = frame;
        if (best.length > 40000) break;
        await Future<void>.delayed(const Duration(milliseconds: 1500));
      }
      File('${out.path}/app-icon-$width-$scheme.png').writeAsBytesSync(best);
    }
  }
  await page.setViewport(const DeviceViewport(width: 1440, height: 1000));
}

/// The text a reader sees in a document, tags removed.
String _visibleText(String html) => html
    .replaceAll(RegExp(r'<script[\s\S]*?</script>', caseSensitive: false), ' ')
    .replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), ' ')
    .replaceAll(RegExp('<[^>]*>'), ' ')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&#39;', "'")
    .replaceAll('&quot;', '"')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// What the document says around [word], so a failure says what it did serve.
String _excerpt(String text, String word) {
  final at = text.indexOf(word);
  if (at < 0) return '(no "$word")';
  final from = at < 40 ? 0 : at - 40;
  return text.substring(from, (at + word.length + 60).clamp(0, text.length));
}

/// The table a person reads instead of the JSON.
String _summary(Map<String, Object?> results) {
  final buffer = StringBuffer('# Studio browser probe\n\n');
  var failures = 0;
  for (final entry in results.entries) {
    final Object? value = entry.value;
    if (value is! Map || !value.containsKey('pass')) continue;
    final bool pass = value['pass'] == true;
    if (!pass) failures++;
    buffer.writeln('- **${pass ? 'pass' : 'FAIL'}** `${entry.key}`'
        '${value['detail'] == null ? '' : ' — ${value['detail']}'}');
  }
  if (results['probe_exception'] != null) {
    // A probe that stopped partway has not passed the checks it never
    // reached: counted as a failure, so the summary cannot read as clean.
    failures++;
    buffer.writeln('\n```\n${results['probe_exception']}\n```');
    buffer.writeln('\nThe probe stopped here; the checks after this point did not run.');
  }
  buffer.writeln('\n$failures failing check(s).');
  return buffer.toString();
}
