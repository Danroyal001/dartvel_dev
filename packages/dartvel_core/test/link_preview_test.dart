// Link previews for links to other sites.
//
// A Dartvel link shows where it goes on a resting pointer, a keyboard focus
// and a long press. For a link to another site there is no page to build, so
// the app's own server reads the target's title, description, site name,
// icon and image, and the card shows those. The server fetching an address a
// visitor names is a server-side request forgery waiting to happen, so most
// of this file is about what it must refuse: anything that is not http(s),
// any name or address that lands inside the server's own network (before and
// after every redirect), more than three redirects, a slow or endless body,
// and anything that is not HTML. What it reads is plain text, never markup.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/http.dart';
import 'package:test/test.dart';

/// One canned answer from the network, by URL.
class _Answer {
  _Answer(this.status, this.headers, this.body);
  final int status;
  final Map<String, String> headers;
  final Stream<List<int>> body;
}

final List<DVHttpRequest> sent = <DVHttpRequest>[];
final Map<String, _Answer Function()> answers = <String, _Answer Function()>{};
final Map<String, List<String>> dns = <String, List<String>>{};

_Answer html(String text, {String type = 'text/html; charset=utf-8'}) =>
    _Answer(200, <String, String>{'content-type': type},
        Stream<List<int>>.value(utf8.encode(text)));

_Answer redirect(String location, {int status = 302}) => _Answer(
    status, <String, String>{'location': location}, const Stream<List<int>>.empty());

Request get(String path, {String peer = '203.0.113.9'}) => Request(
      method: 'GET',
      url: Uri.parse('http://app.test$path'),
      headers: Headers(),
      bodyStream: const Stream<List<int>>.empty(),
      peerAddress: DVPeerAddress.tryParse(peer),
    );

String previewPath(String target) =>
    '${DVLinkPreviewServer.path}?url=${Uri.encodeQueryComponent(target)}';

const String githubHead = '''
<!DOCTYPE html>
<html lang="en" data-color-mode="auto">
<head>
  <meta charset="utf-8">
  <link rel="dns-prefetch" href="https://github.githubassets.com">
  <script>document.write('<meta property="og:title" content="from a script">')</script>
  <!-- <meta property="og:title" content="from a comment"> -->
  <title>GitHub - Danroyal001/dartvel_dev: Flutter&#39;s Laravel &amp; more</title>
  <meta name="description" content="Flutter&#x27;s Laravel. Contribute to Danroyal001/dartvel_dev development by creating an account on GitHub.">
  <link rel="icon" class="js-site-favicon" type="image/svg+xml" href="https://github.githubassets.com/favicons/favicon.svg">
  <link rel="alternate icon" class="js-site-favicon" type="image/png" href="https://github.githubassets.com/favicons/favicon.png">
  <meta name="twitter:image" content="https://opengraph.githubassets.com/abc/Danroyal001/dartvel_dev" />
  <meta name="twitter:site" content="@github" />
  <meta name="twitter:card" content="summary_large_image" />
  <meta name="twitter:title" content="GitHub - Danroyal001/dartvel_dev" />
  <meta property="og:image" content="https://opengraph.githubassets.com/abc/Danroyal001/dartvel_dev" />
  <meta property="og:image:alt" content="Flutter's Laravel." />
  <meta property="og:site_name" content="GitHub" />
  <meta property="og:type" content="object" />
  <meta property="og:title" content="GitHub - Danroyal001/dartvel_dev: Flutter's Laravel" />
  <meta property="og:url" content="https://github.com/Danroyal001/dartvel_dev" />
  <meta property="og:description" content="Flutter's Laravel. Contribute to Danroyal001/dartvel_dev development by creating an account on GitHub." />
</head>
<body><h1>not read</h1></body></html>
''';

void main() {
  late DateTime now;

  setUp(() {
    DVLinkPreviewServer.reset();
    sent.clear();
    answers.clear();
    dns
      ..clear()
      ..['github.com'] = <String>['140.82.121.4']
      ..['example.com'] = <String>['93.184.215.14']
      ..['www.credly.com'] = <String>['18.66.15.80']
      ..['opengraph.githubassets.com'] = <String>['185.199.108.154']
      ..['github.githubassets.com'] = <String>['185.199.108.154'];
    now = DateTime.utc(2026, 12, 4, 12);
    DVLinkPreviewServer.clock = () => now;
    DVLinkPreviewServer.resolveHost =
        (String host) async => dns[host] ?? const <String>[];
    DVLinkPreviewServer.send = (DVHttpRequest request) async {
      sent.add(request);
      final _Answer Function()? answer = answers[request.url.toString()];
      if (answer == null) {
        return DVHttpStreamedResponse(
            statusCode: 404,
            headers: const <String, String>{},
            body: const Stream<List<int>>.empty());
      }
      final _Answer a = answer();
      return DVHttpStreamedResponse(
          statusCode: a.status, headers: a.headers, body: a.body);
    };
  });
  tearDown(DVLinkPreviewServer.reset);

  group('parsing a page', () {
    test('reads the title, description, site, image and icon a real page carries',
        () {
      final DVLinkPreviewData data = dvParseLinkPreview(
          githubHead, Uri.parse('https://github.com/Danroyal001/dartvel_dev'));
      expect(data.kind, DVLinkKind.page);
      expect(data.title, "GitHub - Danroyal001/dartvel_dev: Flutter's Laravel");
      expect(data.description,
          "Flutter's Laravel. Contribute to Danroyal001/dartvel_dev development by creating an account on GitHub.");
      expect(data.siteName, 'GitHub');
      expect(data.image,
          'https://opengraph.githubassets.com/abc/Danroyal001/dartvel_dev');
      // The SVG icon is passed over: it is a document, not a picture.
      expect(data.icon, 'https://github.githubassets.com/favicons/favicon.png');
    });

    test('falls back to <title> and meta description, decoding entities', () {
      final DVLinkPreviewData data = dvParseLinkPreview('''
<html><head><title>
  Caf&eacute; &amp; Bar &mdash; Menu &#8211; &#x1F37A;
</title>
<meta content="Open late. &lt;b&gt;Book&lt;/b&gt; a table." name=description>
</head></html>''', Uri.parse('https://www.example.com/menu'));
      expect(data.title, 'Café & Bar — Menu – 🍺');
      // Decoded to text, and markup in it is text too: it is never rendered
      // as HTML anywhere, and tags are dropped so it does not read as code.
      expect(data.description, 'Open late. Book a table.');
      // No og:site_name: the host, without www.
      expect(data.siteName, 'example.com');
      expect(data.image, isNull);
      expect(data.icon, 'https://www.example.com/favicon.ico');
    });

    test('meta in scripts and comments is not read', () {
      final DVLinkPreviewData data = dvParseLinkPreview('''
<head><!-- <meta property="og:title" content="comment"> -->
<script type="text/javascript">var x = '<meta property="og:title" content="script">';</script>
<title>Real</title></head>''', Uri.parse('https://example.com/'));
      expect(data.title, 'Real');
    });

    test('a relative image is resolved; javascript:, data: and file: images are dropped',
        () {
      expect(
          dvParseLinkPreview(
                  '<meta property="og:image" content="/img/card.png">',
                  Uri.parse('https://example.com/a/b'))
              .image,
          'https://example.com/img/card.png');
      for (final String bad in <String>[
        'javascript:alert(1)',
        'data:image/png;base64,AAAA',
        'file:///etc/passwd',
        'ftp://example.com/x.png',
      ]) {
        expect(
            dvParseLinkPreview('<meta property="og:image" content="$bad">',
                    Uri.parse('https://example.com/'))
                .image,
            isNull,
            reason: bad);
      }
    });

    test('control characters are removed, whitespace collapsed, long text cut',
        () {
      final String long = List<String>.filled(400, 'word').join(' ');
      final DVLinkPreviewData data = dvParseLinkPreview(
          '<title>a\u0000b‮\n\n  c</title>'
          '<meta name="description" content="$long">',
          Uri.parse('https://example.com/'));
      expect(data.title, 'ab c');
      expect(data.description!.length, lessThanOrEqualTo(301));
      expect(data.description, endsWith('…'));
    });

    test('round-trips through JSON and refuses what is not a string', () {
      final DVLinkPreviewData data = dvParseLinkPreview(
          githubHead, Uri.parse('https://github.com/Danroyal001/dartvel_dev'));
      final DVLinkPreviewData back = DVLinkPreviewData.fromJson(
          jsonDecode(jsonEncode(data.toJson())) as Map<String, Object?>);
      expect(back.title, data.title);
      expect(back.image, data.image);
      final DVLinkPreviewData odd = DVLinkPreviewData.fromJson(
          <String, Object?>{'url': 'https://x.test/', 'title': 42, 'kind': 'nope'});
      expect(odd.title, isNull);
      expect(odd.kind, DVLinkKind.page);
    });
  });

  group('what a link is, without fetching it', () {
    test('files, mail, phone and pages', () {
      expect(dvLinkKindOf('https://example.com/cv.pdf?x=1').kind, DVLinkKind.file);
      expect(dvLinkKindOf('https://example.com/cv.pdf').label, 'PDF document');
      expect(dvLinkKindOf('/card.vcf').label, 'Contact card');
      expect(dvLinkKindOf('mailto:hi@example.com').kind, DVLinkKind.email);
      expect(dvLinkKindOf('tel:+2348000000000').kind, DVLinkKind.phone);
      expect(dvLinkKindOf('https://github.com/x').kind, DVLinkKind.page);
      expect(dvLinkKindOf('https://example.com/blog.html').kind, DVLinkKind.page);
    });
  });

  group('refusing what is not a public web page (SSRF)', () {
    Future<void> refused(String target) async {
      await expectLater(DVLinkPreviewServer.preview(Uri.parse(target)),
          throwsA(isA<DVLinkPreviewRefusedException>()),
          reason: target);
    }

    test('only http and https', () async {
      for (final String target in <String>[
        'ftp://example.com/',
        'file:///etc/passwd',
        'gopher://example.com/',
        'javascript:alert(1)',
        'mailto:a@example.com',
        '//example.com/',
        '/relative',
      ]) {
        await refused(target);
      }
      expect(sent, isEmpty);
    });

    test('loopback, private, link-local, metadata and multicast literals',
        () async {
      for (final String target in <String>[
        'http://127.0.0.1/',
        'http://127.1.2.3:8080/',
        'http://0.0.0.0/',
        'http://10.0.0.1/',
        'http://172.16.0.1/',
        'http://172.31.255.255/',
        'http://192.168.1.1/',
        'http://100.64.0.1/',
        'http://169.254.169.254/latest/meta-data/',
        'http://224.0.0.1/',
        'http://255.255.255.255/',
        'http://[::1]/',
        'http://[::]/',
        'http://[fe80::1]/',
        'http://[fc00::1]/',
        'http://[fd12:3456::1]/',
        'http://[ff02::1]/',
        'http://[::ffff:127.0.0.1]/',
        'http://[::ffff:a9fe:a9fe]/',
        'http://[64:ff9b::a9fe:a9fe]/',
      ]) {
        await refused(target);
      }
      expect(sent, isEmpty);
    });

    test('local and metadata names, and numeric hosts a resolver would expand',
        () async {
      for (final String target in <String>[
        'http://localhost/',
        'http://LOCALHOST./',
        'http://api.localhost/',
        'http://metadata/',
        'http://metadata.google.internal/',
        'http://service.internal/',
        'http://intranet/',
        'http://2130706433/',
        'http://0x7f.0.0.1/',
        'http://017700000001/',
      ]) {
        await refused(target);
      }
      expect(sent, isEmpty);
    });

    test('a public name that resolves to a private address', () async {
      dns['rebind.example'] = <String>['10.1.2.3'];
      dns['mixed.example'] = <String>['93.184.215.14', '127.0.0.1'];
      dns['v6.example'] = <String>['2606:4700::1', 'fe80::1'];
      dns['metadata.example'] = <String>['169.254.169.254'];
      await refused('https://rebind.example/');
      await refused('https://mixed.example/');
      await refused('https://v6.example/');
      await refused('https://metadata.example/');
      expect(sent, isEmpty);
    });

    test('a name that does not resolve', () async {
      await refused('https://nowhere.example/');
    });

    test('the connection goes to the address that was checked', () async {
      answers['https://github.com/Danroyal001'] = () => html(githubHead);
      await DVLinkPreviewServer.preview(Uri.parse('https://github.com/Danroyal001'));
      expect(sent.single.connectAddress, '140.82.121.4');
      expect(sent.single.method, 'GET');
    });

    test('a redirect to a private address is refused', () async {
      answers['https://example.com/go'] = () => redirect('http://127.0.0.1:2375/');
      await refused('https://example.com/go');
      expect(sent.length, 1);
    });

    test('a redirect to a name that resolves privately is refused', () async {
      dns['inside.example'] = <String>['192.168.0.10'];
      answers['https://example.com/go'] =
          () => redirect('https://inside.example/admin', status: 301);
      await refused('https://example.com/go');
    });

    test('a redirect to another scheme is refused', () async {
      answers['https://example.com/go'] = () => redirect('file:///etc/passwd');
      await refused('https://example.com/go');
    });

    test('three redirects are followed, a fourth is not', () async {
      answers['https://example.com/1'] = () => redirect('/2');
      answers['https://example.com/2'] = () => redirect('/3');
      answers['https://example.com/3'] = () => redirect('https://github.com/x');
      answers['https://github.com/x'] = () => html('<title>Arrived</title>');
      final DVLinkPreviewData data =
          await DVLinkPreviewServer.preview(Uri.parse('https://example.com/1'));
      expect(data.title, 'Arrived');
      expect(data.url, 'https://example.com/1');

      answers['https://example.com/0'] = () => redirect('/1');
      await expectLater(
          DVLinkPreviewServer.preview(Uri.parse('https://example.com/0')),
          throwsA(isA<DVLinkPreviewUnavailableException>()));
    });

    test('the HTTP endpoint answers a refusal with 422 and fetches nothing',
        () async {
      final Response response =
          await Router().call(get(previewPath('http://169.254.169.254/')));
      expect(response.status, 422);
      expect(sent, isEmpty);
      final Response missing = await Router().call(get(DVLinkPreviewServer.path));
      expect(missing.status, 400);
    });
  });

  group('reading the page', () {
    test('a body that never ends times out', () async {
      DVLinkPreviewServer.timeout = const Duration(milliseconds: 100);
      final StreamController<List<int>> endless = StreamController<List<int>>();
      addTearDown(endless.close);
      answers['https://example.com/slow'] = () => _Answer(
          200, <String, String>{'content-type': 'text/html'}, endless.stream);
      final Stopwatch clock = Stopwatch()..start();
      await expectLater(
          DVLinkPreviewServer.preview(Uri.parse('https://example.com/slow')),
          throwsA(isA<DVLinkPreviewUnavailableException>()));
      expect(clock.elapsedMilliseconds, lessThan(2000));
    });

    test('reads at most the first 512 KB and lets go of the rest', () async {
      int delivered = 0;
      bool cancelled = false;
      late StreamController<List<int>> body;
      body = StreamController<List<int>>(
        onListen: () async {
          body.add(utf8.encode('<html><head><title>Big</title></head><body>'));
          for (int i = 0; i < 64 && !cancelled; i++) {
            final Uint8List chunk = Uint8List(64 * 1024)..fillRange(0, 64 * 1024, 0x61);
            delivered += chunk.length;
            body.add(chunk);
            await Future<void>.delayed(Duration.zero);
          }
        },
        onCancel: () => cancelled = true,
      );
      answers['https://example.com/big'] = () => _Answer(
          200, <String, String>{'content-type': 'text/html'}, body.stream);
      final DVLinkPreviewData data =
          await DVLinkPreviewServer.preview(Uri.parse('https://example.com/big'));
      expect(data.title, 'Big');
      expect(cancelled, isTrue);
      expect(delivered, lessThan(1024 * 1024));
    });

    test('a response that is not HTML is a file card, its body let go of unread', () async {
      bool cancelled = false;
      answers['https://example.com/download'] = () => _Answer(
          200,
          <String, String>{'content-type': 'application/pdf'},
          StreamController<List<int>>(onCancel: () => cancelled = true).stream);
      final DVLinkPreviewData data = await DVLinkPreviewServer.preview(
          Uri.parse('https://example.com/download'));
      expect(data.kind, DVLinkKind.file);
      expect(data.label, 'PDF document');
      expect(data.title, isNull);
      expect(cancelled, isTrue,
          reason: 'the connection is released, not drained');
    });

    test('a link to a file by its name is not fetched at all', () async {
      final DVLinkPreviewData data = await DVLinkPreviewServer.preview(
          Uri.parse('https://example.com/files/cv.pdf'));
      expect(data.kind, DVLinkKind.file);
      expect(sent, isEmpty);
    });

    test('an error status is unavailable', () async {
      answers['https://example.com/gone'] =
          () => _Answer(500, const <String, String>{}, const Stream<List<int>>.empty());
      await expectLater(
          DVLinkPreviewServer.preview(Uri.parse('https://example.com/gone')),
          throwsA(isA<DVLinkPreviewUnavailableException>()));
    });
  });

  group('caching', () {
    test('a page is fetched once a day', () async {
      answers['https://github.com/x'] = () => html(githubHead);
      await DVLinkPreviewServer.preview(Uri.parse('https://github.com/x'));
      await DVLinkPreviewServer.preview(Uri.parse('https://github.com/x'));
      now = now.add(const Duration(hours: 23));
      await DVLinkPreviewServer.preview(Uri.parse('https://github.com/x'));
      expect(sent.length, 1);
      now = now.add(const Duration(hours: 2));
      await DVLinkPreviewServer.preview(Uri.parse('https://github.com/x'));
      expect(sent.length, 2);
    });

    test('concurrent asks for one page share one fetch', () async {
      answers['https://github.com/x'] = () => html(githubHead);
      await Future.wait(<Future<DVLinkPreviewData>>[
        for (int i = 0; i < 5; i++)
          DVLinkPreviewServer.preview(Uri.parse('https://github.com/x')),
      ]);
      expect(sent.length, 1);
    });

    test('a failure is remembered, for less time', () async {
      answers['https://example.com/gone'] =
          () => _Answer(503, const <String, String>{}, const Stream<List<int>>.empty());
      Future<void> fails() => expectLater(
          DVLinkPreviewServer.preview(Uri.parse('https://example.com/gone')),
          throwsA(isA<DVLinkPreviewUnavailableException>()));
      await fails();
      await fails();
      expect(sent.length, 1);
      now = now.add(const Duration(minutes: 11));
      await fails();
      expect(sent.length, 2);
    });

    test('the result is kept in DV.Cache, so it outlives the memory copy', () async {
      answers['https://github.com/x'] = () => html(githubHead);
      await DVLinkPreviewServer.preview(Uri.parse('https://github.com/x'));
      DVLinkPreviewServer.forgetMemory();
      final DVLinkPreviewData again =
          await DVLinkPreviewServer.preview(Uri.parse('https://github.com/x'));
      expect(again.siteName, 'GitHub');
      expect(sent.length, 1);
    });
  });

  group('the HTTP endpoint', () {
    test('answers JSON with the image and icon served through this server',
        () async {
      answers['https://github.com/x'] = () => html(githubHead);
      final Response response =
          await Router().call(get(previewPath('https://github.com/x')));
      expect(response.status, 200);
      expect(response.headers.get('content-type'), startsWith('application/json'));
      expect(response.headers.get('x-content-type-options'), 'nosniff');
      final Map<String, Object?> body =
          jsonDecode(await response.body!.text()) as Map<String, Object?>;
      expect(body['title'], "GitHub - Danroyal001/dartvel_dev: Flutter's Laravel");
      expect(body['image'], startsWith('${DVLinkPreviewServer.imagePath}?url='));
      expect(body['icon'], startsWith('${DVLinkPreviewServer.imagePath}?url='));
    });

    test('limits how many pages one client can make it fetch', () async {
      DVLinkPreviewServer.fetchesPerMinute = 3;
      for (int i = 0; i < 3; i++) {
        answers['https://example.com/p$i'] = () => html('<title>$i</title>');
        expect((await Router().call(get(previewPath('https://example.com/p$i')))).status,
            200);
      }
      final Response limited =
          await Router().call(get(previewPath('https://example.com/p9')));
      expect(limited.status, 429);
      expect(limited.headers.get('retry-after'), isNotNull);
      // A page already read costs nothing.
      expect((await Router().call(get(previewPath('https://example.com/p0')))).status,
          200);
      // Another client has its own allowance.
      answers['https://example.com/p9'] = () => html('<title>9</title>');
      expect(
          (await Router().call(
                  get(previewPath('https://example.com/p9'), peer: '198.51.100.7')))
              .status,
          200);
      now = now.add(const Duration(minutes: 1, seconds: 1));
      answers['https://example.com/p8'] = () => html('<title>8</title>');
      expect((await Router().call(get(previewPath('https://example.com/p8')))).status,
          200);
    });

    test('an application route at the same path wins', () async {
      final Router router = Router()
        ..get(DVLinkPreviewServer.path, (Request req) async => Response.text('mine'));
      final Response response =
          await router.call(get(previewPath('https://github.com/x')));
      expect(await response.body!.text(), 'mine');
    });
  });

  group('the image a card shows', () {
    final Uint8List png = Uint8List.fromList(<int>[
      0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 13, //
      0x49, 0x48, 0x44, 0x52,
    ]);

    Future<Map<String, Object?>> previewGithub() async {
      answers['https://github.com/x'] = () => html(githubHead);
      final Response response =
          await Router().call(get(previewPath('https://github.com/x')));
      return jsonDecode(await response.body!.text()) as Map<String, Object?>;
    }

    test('is fetched through this server, with headers that keep it a picture',
        () async {
      final Map<String, Object?> body = await previewGithub();
      answers['https://opengraph.githubassets.com/abc/Danroyal001/dartvel_dev'] =
          () => _Answer(200, <String, String>{'content-type': 'image/png'},
              Stream<List<int>>.value(png));
      final Response image = await Router().call(get(body['image']! as String));
      expect(image.status, 200);
      expect(image.headers.get('content-type'), 'image/png');
      expect(image.headers.get('x-content-type-options'), 'nosniff');
      expect(image.headers.get('content-security-policy'), contains("default-src 'none'"));
      expect(sent.last.connectAddress, '185.199.108.154');
    });

    test('only an image a preview offered: never an open proxy', () async {
      final Response response = await Router().call(get(
          '${DVLinkPreviewServer.imagePath}?url=${Uri.encodeQueryComponent('https://example.com/any.png')}'));
      expect(response.status, 404);
      expect(sent, isEmpty);
    });

    test('an SVG, or bytes that are not an image, are refused', () async {
      final Map<String, Object?> body = await previewGithub();
      answers['https://opengraph.githubassets.com/abc/Danroyal001/dartvel_dev'] =
          () => _Answer(200, <String, String>{'content-type': 'image/svg+xml'},
              Stream<List<int>>.value(utf8.encode('<svg onload="alert(1)"/>')));
      expect((await Router().call(get(body['image']! as String))).status, 502);
      DVLinkPreviewServer.forgetImages();
      answers['https://opengraph.githubassets.com/abc/Danroyal001/dartvel_dev'] =
          () => _Answer(200, <String, String>{'content-type': 'image/png'},
              Stream<List<int>>.value(utf8.encode('<html>not a png</html>')));
      expect((await Router().call(get(body['image']! as String))).status, 502);
    });
  });
}
