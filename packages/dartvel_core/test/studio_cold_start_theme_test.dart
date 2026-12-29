// Studio has no document of its own: a Studio screen served before Flutter
// takes over is the app's shell rendered by the one route-page function,
// and with SSR-first it is shown from the first paint. It must be in the
// app's look then -- its fonts, sizes, colours and column, light and dark --
// exactly as a data page the build could not capture is, not the plain
// reading column in the system font.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

const DVAdminMount _mount = DVAdminMount(path: '/__studio', enabled: true, requiresAuth: true);

Request _get(String path, {String? cookie}) => Request(
      method: 'GET',
      url: Uri.parse('http://localhost:3000$path'),
      headers: Headers(<String, String>{'cookie': ?cookie}),
      bodyStream: const Stream<List<int>>.empty(),
    );

/// A shell as an SSR-first build writes it, with the app's theme.
String _shell({bool ssrFirst = true, bool theme = true}) => '<!DOCTYPE html><html><head>'
    '<title>Shop</title>'
    '${ssrFirst ? dvSsrFirstHead(background: '#FFFFFF', darkBackground: '#0D0F14', accent: '#4F5B93') : ''}'
    '${theme ? dvSsrFirstThemeStyle('.dvt h1{font:600 28px/36px "Manrope"}') : ''}'
    '</head><body></body></html>';

void main() {
  late Directory root;
  const DVStudioDevGrant grant = DVStudioDevGrant('0123456789abcdef0123456789abcdef');
  const String cookie = '${DVStudioDevGrant.cookieName}=${'0123456789abcdef0123456789abcdef'}';

  Future<String> page(String shell, String path, {String? withCookie = cookie}) async {
    File('${root.path}/index.html').writeAsStringSync(shell);
    final DVAdminServer server = DVAdminServer(
      mount: _mount,
      root: root.path,
      webRoot: root.path,
      devGrant: withCookie == null ? null : grant,
      database: MemoryDVDatabaseAdapter(),
    );
    final Response? response = await server.respond(_get(path, cookie: withCookie));
    expect(response?.status, 200);
    return utf8.decode(await response!.body!.bytes());
  }

  setUp(() {
    root = Directory.systemTemp.createTempSync('dartvel_studio_theme_');
    addTearDown(() => root.deleteSync(recursive: true));
  });

  String document(String html) {
    final int start = html.indexOf('<div class="dv-fallback"');
    expect(start, greaterThanOrEqualTo(0), reason: html);
    return html.substring(start);
  }

  test('a Studio screen is laid out in the app theme the shell carries', () async {
    final String html = await page(_shell(), '/__studio/');
    // Laid out on the window, as the app lays Studio out, not in the
    // reading column measured from the application's own pages.
    expect(document(html), startsWith('<div class="dv-fallback" data-dv-path="/__studio/"><div class="$dvSsrThemeClass" data-dv-layout="window">'));
    // The rail is marked as the document's side navigation, which the
    // theme sets beside the screen on a wide window as the app does.
    expect(html, contains('<nav aria-label="Studio sections" data-dv-rail>'));
    // The words are all still there, findable.
    expect(html, contains('<h1>'));
  });

  test('the signed-out sign-in screen too', () async {
    final String html = await page(_shell(), '/__studio/login', withCookie: null);
    expect(document(html), contains('<div class="$dvSsrThemeClass" data-dv-layout="window">'));
    expect(html, contains('Sign in to Studio'));
  });

  test('a shell with no theme, or not SSR-first, is left as it was', () async {
    expect(await page(_shell(theme: false), '/__studio/'), isNot(contains('class="$dvSsrThemeClass"')));
    expect(await page(_shell(ssrFirst: false), '/__studio/'), isNot(contains('class="$dvSsrThemeClass"')));
  });
}
