// `dartvel updates ... --cloud`: OTA patches hosted by Dartvel Cloud.
//
// The Cloud is a fake HTTP server answering the two calls the CLI makes of
// it (resolve a project, register the page key) and recording what is
// published. What is under test is the CLI's half:
//
//  * the patch source comes from Cloud, never from a URL typed by hand, and
//    the release's shorebird.yaml is pointed at it;
//  * Cloud hosts only signed patches, so a release without --public-key and a
//    patch without --private-key are refused before anything is built;
//  * a page patch is sealed with the project's P-256 key, for the channel it
//    is published to, and the key is registered the first time.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/updates/cloud_updates.dart';
import 'package:dartvel_cli/src/updates/self_hosted_updates.dart';
import 'package:dartvel_core/dartvel.dart'
    show DVSignedBundle, DVSignedBundleException, dvWebPushBase64Decode;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory project;
  late HttpServer cloud;
  late Uri cloudUrl;
  String? registeredKey;
  final List<(String, String, String)> published = <(String, String, String)>[];
  final List<String> logged = <String>[];

  setUp(() async {
    project = Directory.systemTemp.createTempSync('dv_updates_cloud_');
    File(p.join(project.path, 'pubspec.yaml')).writeAsStringSync(
      'name: shop\nversion: 1.0.0+1\nflutter:\n  assets:\n    - shorebird.yaml\n',
    );
    registeredKey = null;
    published.clear();
    logged.clear();
    cloud = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    cloudUrl = Uri.parse('http://127.0.0.1:${cloud.port}');
    cloud.listen((HttpRequest request) async {
      final String body = await utf8.decodeStream(request);
      final String? auth = request.headers.value('authorization');
      if (auth != 'Bearer dvc_test_secret') {
        request.response.statusCode = 401;
        request.response.write('{"code":"unauthorized","message":"The Dartvel Cloud token was missing or not recognised."}');
        return request.response.close();
      }
      final String path = request.uri.path;
      request.response.headers.contentType = ContentType.json;
      if (request.method == 'GET' && path == '/api/v1/updates/shop') {
        request.response.write(jsonEncode(<String, Object?>{
          'account': 'acme',
          'project': 'shop',
          'patchSource': '$cloudUrl/api/updates/acme/shop',
          'pagesUrl': '$cloudUrl/api/updates/acme/shop/pages/production',
          'channels': <String>['production', 'beta'],
          'pageKey': registeredKey,
        }));
      } else if (request.method == 'POST' && path == '/api/v1/updates/shop/page-key') {
        registeredKey = (jsonDecode(body) as Map)['publicKey'] as String;
        request.response.write(jsonEncode(<String, Object?>{'pageKey': registeredKey}));
      } else if (request.method == 'POST' && path.startsWith('/api/updates/acme/shop/pages/')) {
        published.add((path.split('/').last, request.uri.queryParameters['rollout'] ?? '', body));
        request.response.statusCode = 201;
        request.response.write(jsonEncode(<String, Object?>{'number': published.length, 'version': 'v'}));
      } else {
        request.response.statusCode = 404;
        request.response.write('{"code":"not_found","message":"There is nothing here."}');
      }
      await request.response.close();
    });
  });

  tearDown(() async {
    await cloud.close(force: true);
    project.deleteSync(recursive: true);
  });

  DVUpdatesContext context({String? token = 'dvc_test_secret'}) => DVUpdatesContext(
        root: project.path,
        environment: <String, String>{
          'DARTVEL_CLOUD_URL': '$cloudUrl',
          'DARTVEL_CLOUD_TOKEN': ?token,
        },
        log: logged.add,
      );

  group('code patches through Cloud', () {
    test('the patch source is the one Cloud names, and the token is the Cloud token', () async {
      final DVCloudUpdatesTarget target = await DVCloudUpdates(context()).prepare(action: 'release', publicKeyPath: 'public.pem');
      expect(target.patchSource.toString(), '$cloudUrl/api/updates/acme/shop');
      expect(target.context.environment['DARTVEL_UPDATES_TOKEN'], 'dvc_test_secret');
    });

    test('a release points shorebird.yaml at Cloud, making it when there is none', () async {
      await DVCloudUpdates(context()).prepare(action: 'release', publicKeyPath: 'public.pem');
      final String yaml = File(p.join(project.path, 'shorebird.yaml')).readAsStringSync();
      expect(yaml, contains('app_id: shop'));
      expect(yaml, contains('base_url: $cloudUrl/api/updates/acme/shop'));
    });

    test('a release replaces another base_url and keeps the app_id', () async {
      File(p.join(project.path, 'shorebird.yaml'))
          .writeAsStringSync('app_id: my-shop-id\nbase_url: https://old.example.com/updates\nauto_update: false\n');
      await DVCloudUpdates(context()).prepare(action: 'release', publicKeyPath: 'public.pem');
      final String yaml = File(p.join(project.path, 'shorebird.yaml')).readAsStringSync();
      expect(yaml, contains('app_id: my-shop-id'));
      expect(yaml, contains('auto_update: false'));
      expect(yaml, isNot(contains('old.example.com')));
    });

    test('a patch for a release not built for Cloud is refused', () async {
      File(p.join(project.path, 'shorebird.yaml'))
          .writeAsStringSync('app_id: shop\nbase_url: https://old.example.com/updates\n');
      await expectLater(
        DVCloudUpdates(context()).prepare(action: 'patch', privateKeyPath: 'private.pem'),
        throwsA(isA<DVSelfHostedUpdateError>().having((DVSelfHostedUpdateError e) => e.message, 'message',
            contains('was not released to Dartvel Cloud'))),
      );
    });

    test('Cloud hosts only signed patches: no key, no release and no patch', () async {
      await expectLater(DVCloudUpdates(context()).prepare(action: 'release'),
          throwsA(isA<DVSelfHostedUpdateError>().having((DVSelfHostedUpdateError e) => e.message, 'message', contains('--public-key'))));
      await expectLater(DVCloudUpdates(context()).prepare(action: 'patch'),
          throwsA(isA<DVSelfHostedUpdateError>().having((DVSelfHostedUpdateError e) => e.message, 'message', contains('--private-key'))));
    });

    test('no Cloud token is refused with what to set', () async {
      await expectLater(DVCloudUpdates(context(token: null)).prepare(action: 'rollout'),
          throwsA(isA<DVSelfHostedUpdateError>().having((DVSelfHostedUpdateError e) => e.message, 'message', contains('DARTVEL_CLOUD_TOKEN'))));
    });
  });

  group('page patches through Cloud (every target)', () {
    test('a key file is made once and its public key printed', () {
      final String path = p.join(project.path, 'keys', 'pages.key');
      final String publicKey = DVCloudUpdates.createPageKey(path);
      expect(File(path).existsSync(), isTrue);
      expect(dvWebPushBase64Decode(publicKey), hasLength(65));
      expect(() => DVCloudUpdates.createPageKey(path), throwsA(isA<DVSelfHostedUpdateError>()),
          reason: 'never overwrite a key apps already trust');
    });

    test('publishing registers the key, seals the bundle for its channel and sends the rollout', () async {
      final String keyPath = p.join(project.path, 'pages.key');
      final String publicKey = DVCloudUpdates.createPageKey(keyPath);
      final File bundle = File(p.join(project.path, 'pages.json'))
        ..writeAsStringSync(jsonEncode(<String, Object?>{
          'version': 'shop-2',
          'pages': <Object?>[
            <String, Object?>{'route': '/', 'title': 'Patched'},
          ],
        }));
      await DVCloudUpdates(context()).publishPages(bundlePath: bundle.path, keyPath: keyPath, channel: 'beta', rollout: 25);
      expect(registeredKey, publicKey);
      expect(published.single.$1, 'beta');
      expect(published.single.$2, '25');
      final DVSignedBundle opened = DVSignedBundle.open(published.single.$3, publicKey: dvWebPushBase64Decode(publicKey));
      expect(opened.channel, 'beta');
      expect(opened.bundle['version'], 'shop-2');
      expect(() => DVSignedBundle.open(published.single.$3, publicKey: List<int>.filled(65, 4)),
          throwsA(isA<DVSignedBundleException>()));
    });

    test('a bundle with no version is given its content digest', () async {
      final String keyPath = p.join(project.path, 'pages.key');
      final String publicKey = DVCloudUpdates.createPageKey(keyPath);
      final File bundle = File(p.join(project.path, 'pages.json'))
        ..writeAsStringSync(jsonEncode(<String, Object?>{'pages': <Object?>[]}));
      await DVCloudUpdates(context()).publishPages(bundlePath: bundle.path, keyPath: keyPath, channel: 'production', rollout: 100);
      final DVSignedBundle opened = DVSignedBundle.open(published.single.$3, publicKey: dvWebPushBase64Decode(publicKey));
      expect(opened.bundle['version'], startsWith('sha256-'));
    });

    test('a key that is not the one Cloud already has is refused before anything is sent', () async {
      registeredKey = 'BAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
      final String keyPath = p.join(project.path, 'pages.key');
      DVCloudUpdates.createPageKey(keyPath);
      final File bundle = File(p.join(project.path, 'pages.json'))..writeAsStringSync('{"pages":[]}');
      await expectLater(
        DVCloudUpdates(context()).publishPages(bundlePath: bundle.path, keyPath: keyPath, channel: 'production', rollout: 100),
        throwsA(isA<DVSelfHostedUpdateError>().having((DVSelfHostedUpdateError e) => e.message, 'message', contains('another key'))),
      );
      expect(published, isEmpty);
    });
  });
}
