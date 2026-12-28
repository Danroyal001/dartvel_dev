// A password field's eye, in a browser, under the page's own
// Content-Security-Policy.
//
// The eye used to be an inline `onclick`. A Dartvel page's policy lists its
// inline scripts by hash (`'inline-scripts'`), and an inline event handler is
// not a script element: no hash allows it short of `'unsafe-inline'`, which
// the framework never writes. So under the policy every Dartvel app ships
// with, the eye did nothing until Flutter took over -- found on Dartvel
// Authenticator's sign-in during the 3.50.12 rollout. The markup was right
// and the page was dead, so this is checked where it fails: in Chrome, with
// the policy the server would send, counting what the browser refused.
@TestOn('vm')
library;

import 'dart:io';

import 'package:dartvel_cli/src/build/chrome_launch.dart';
import 'package:dartvel_cli/src/build/semantic_html.dart';
import 'package:dartvel_core/dartvel.dart' show dvPageContentSecurityPolicy;
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

/// The policy shape a Dartvel app writes in `dartvel.security.pageCsp`: no
/// `'unsafe-inline'` for scripts, its own inline scripts by hash.
const String _policy = "default-src 'self'; script-src 'self' 'inline-scripts'; "
    "style-src 'self' 'unsafe-inline'; object-src 'none'; base-uri 'self'";

late Browser browser;
late HttpServer server;
late String html;

void main() {
  setUpAll(() async {
    final String body = dvSemanticHtml(<DVSemanticNode>[
      const DVSemanticNode(role: 'textbox', label: 'Password', fieldType: 'password'),
      const DVSemanticNode(role: 'reveal'),
      const DVSemanticNode(role: 'textbox', label: 'Confirm password', fieldType: 'password'),
      const DVSemanticNode(role: 'reveal'),
    ]);
    html = '<!DOCTYPE html><html><head><meta charset="UTF-8"><title>t</title>'
        '</head><body><main class="dv-fallback">$body</main></body></html>';
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest request) {
      request.response.headers
        ..contentType = ContentType.html
        ..set('Content-Security-Policy', dvPageContentSecurityPolicy(_policy, html));
      request.response
        ..write(html)
        ..close();
    });
    browser = await puppeteer.launch(
      executablePath: await dvChromeExecutable(),
      args: dvChromeLaunchArgs,
    );
  });

  tearDownAll(() async {
    await browser.close();
    await server.close(force: true);
  });

  test('the eye flips its own field before any app script, with nothing '
      'refused by the policy', () async {
    final Page page = await browser.newPage();
    final List<String> refused = <String>[];
    page.onConsole.listen((ConsoleMessage message) {
      if ((message.text ?? '').contains('Content Security Policy')) {
        refused.add(message.text!);
      }
    });
    // Injected through the protocol, so the policy does not govern it.
    await page.evaluateOnNewDocument('''() => {
      window.__violations = [];
      document.addEventListener('securitypolicyviolation', (e) =>
        window.__violations.push(e.violatedDirective + ' ' + e.blockedURI));
    }''');
    await page.goto('http://127.0.0.1:${server.port}/', wait: Until.load);

    Future<List<Object?>> state(String id) async => <Object?>[
          await page.evaluate<String>('() => document.getElementById("$id").type'),
          await page.evaluate<String>(
              '() => document.querySelector(\'[aria-controls="$id"]\').getAttribute("aria-pressed")'),
        ];

    expect(await state('dv-field-1'), <Object?>['password', 'false']);
    await page.click('[aria-controls="dv-field-1"]');
    expect(await state('dv-field-1'), <Object?>['text', 'true'],
        reason: 'one press shows the password, once');
    expect(await state('dv-field-2'), <Object?>['password', 'false'],
        reason: 'the other field is not its business');

    await page.click('[aria-controls="dv-field-2"]');
    expect(await state('dv-field-2'), <Object?>['text', 'true']);

    await page.click('[aria-controls="dv-field-1"]');
    expect(await state('dv-field-1'), <Object?>['password', 'false'],
        reason: 'a second press hides it again');

    final List<Object?> violations =
        await page.evaluate<List<Object?>>('() => window.__violations');
    expect(violations, isEmpty);
    expect(refused, isEmpty);
    await page.close();
  });
}
