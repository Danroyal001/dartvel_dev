/// `dartvel updates ... --cloud`: over-the-air patches hosted by Dartvel
/// Cloud instead of a patch source the project runs itself.
///
/// Cloud serves the same patch source a self-hosted web-server binary does
/// (`DVShorebirdPatchSource`), so code patches go through the self-hosted
/// path unchanged: this file only asks Cloud where the project's patch source
/// is (`GET /api/v1/updates/<project>`), points the release's shorebird.yaml
/// at it, and publishes with the Cloud token. Cloud hosts only signed
/// patches, so a release needs `--public-key` and a patch `--private-key`;
/// both are refused here before anything is built.
///
/// Page patches (`dartvel updates pages --cloud`) reach every target, web and
/// desktop included: a page bundle sealed with the project's P-256 key, which
/// Cloud checks before it takes the bundle and the app checks before it
/// applies it (`DV.Updates.applyPages(signedBy: ...)`).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartvel_core/cloud.dart'
    show dvCloudDefaultUrl, dvCloudPlansUrl, dvCloudTokenVariable, dvCloudUrlVariable;
import 'package:dartvel_core/dartvel.dart'
    show DVDevClientSigner, DVWebPushKeyPair, dvWebPushBase64Decode, dvWebPushBase64Encode;
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'self_hosted_updates.dart';

/// Where a project's patches go on Cloud, and the context to publish with.
class DVCloudUpdatesTarget {
  const DVCloudUpdatesTarget({required this.patchSource, required this.context, required this.pageKey});

  /// `<cloud>/api/updates/<account>/<project>`: shorebird.yaml's base_url.
  final Uri patchSource;

  /// The caller's context with `DARTVEL_UPDATES_TOKEN` set to the Cloud token.
  final DVUpdatesContext context;

  /// The P-256 key page patches must be sealed with, or null before the first.
  final String? pageKey;
}

class DVCloudUpdates {
  DVCloudUpdates(this.context);

  final DVUpdatesContext context;

  String get _root => context.root;

  /// The pubspec name, which is how Cloud names the project.
  String _project() {
    final File pubspec = File(p.join(_root, 'pubspec.yaml'));
    final Object? doc = pubspec.existsSync() ? loadYaml(pubspec.readAsStringSync()) : null;
    final Object? name = doc is Map ? doc['name'] : null;
    if (name is! String || name.isEmpty) {
      throw const DVSelfHostedUpdateError('pubspec.yaml has no name, and Cloud names the project by it.');
    }
    return name;
  }

  (Uri, String) _access() {
    final String? token = context.environment[dvCloudTokenVariable]?.trim();
    if (token == null || token.isEmpty) {
      throw const DVSelfHostedUpdateError(
        'No Dartvel Cloud token. Set $dvCloudTokenVariable to a token from the dashboard\'s API tokens page. '
        'OTA patches on Cloud need a paid plan: $dvCloudPlansUrl',
      );
    }
    final String url = context.environment[dvCloudUrlVariable]?.trim() ?? '';
    return (Uri.parse(url.isEmpty ? dvCloudDefaultUrl : url), token);
  }

  Future<({int status, String body})> _send(String method, Uri url, String token, {List<int>? body, String? type}) async {
    final HttpClient client = HttpClient();
    try {
      final HttpClientRequest request = await client.openUrl(method, url);
      request.headers.set('authorization', 'Bearer $token');
      if (body != null) {
        request.headers.set('content-type', type ?? 'application/json');
        request.contentLength = body.length;
        request.add(body);
      }
      final HttpClientResponse response = await request.close();
      return (status: response.statusCode, body: await utf8.decodeStream(response));
    } on IOException catch (error) {
      throw DVSelfHostedUpdateError('Could not reach Dartvel Cloud at $url: $error');
    } finally {
      client.close(force: true);
    }
  }

  static String _refusal(String body) {
    try {
      final Object? decoded = jsonDecode(body);
      if (decoded is Map && decoded['message'] is String) return decoded['message'] as String;
    } on FormatException {
      // Not JSON: the body as it came.
    }
    return body;
  }

  Future<Map<String, Object?>> _resolve(Uri cloud, String token, String project) async {
    final ({int status, String body}) answer =
        await _send('GET', cloud.resolve('/api/v1/updates/$project'), token);
    if (answer.status != 200) {
      throw DVSelfHostedUpdateError('Dartvel Cloud refused the project (HTTP ${answer.status}): ${_refusal(answer.body)}');
    }
    return (jsonDecode(answer.body) as Map<Object?, Object?>).cast<String, Object?>();
  }

  /// Asks Cloud for the project's patch source and readies [action]
  /// (`release`, `patch`, `rollout`, `rollback`) to publish there.
  Future<DVCloudUpdatesTarget> prepare({required String action, String? publicKeyPath, String? privateKeyPath}) async {
    if (action == 'release' && (publicKeyPath == null || publicKeyPath.isEmpty)) {
      throw const DVSelfHostedUpdateError(
        'Dartvel Cloud hosts only signed patches. Build the release with --public-key public.pem '
        '(make a pair with `openssl genrsa -out private.pem 2048` and '
        '`openssl rsa -in private.pem -pubout -out public.pem`).',
      );
    }
    if ((action == 'patch' || action == 'push') && (privateKeyPath == null || privateKeyPath.isEmpty)) {
      throw const DVSelfHostedUpdateError(
        'Dartvel Cloud hosts only signed patches. Sign the patch with --private-key private.pem, '
        'the pair of the --public-key its release was built with.',
      );
    }
    final (Uri cloud, String token) = _access();
    final String project = _project();
    final Map<String, Object?> resolved = await _resolve(cloud, token, project);
    final Uri patchSource = Uri.parse('${resolved['patchSource']}');
    if (action == 'release') {
      _pointShorebirdAt(patchSource, project);
    } else if (action == 'patch' || action == 'push') {
      _checkShorebirdPointsAt(patchSource);
    }
    return DVCloudUpdatesTarget(
      patchSource: patchSource,
      pageKey: resolved['pageKey'] as String?,
      context: DVUpdatesContext(
        root: context.root,
        home: context.home,
        environment: <String, String>{...context.environment, 'DARTVEL_UPDATES_TOKEN': token},
        run: context.run,
        flutterVersion: context.flutterVersion,
        log: context.log,
        confirmInstall: context.confirmInstall,
        hostOs: context.hostOs,
      ),
    );
  }

  File get _shorebirdYaml => File(p.join(_root, 'shorebird.yaml'));

  /// Sets base_url to [patchSource], keeping every other line; makes the
  /// file, with the project's name as app_id, when there is none.
  void _pointShorebirdAt(Uri patchSource, String project) {
    final File file = _shorebirdYaml;
    if (!file.existsSync()) {
      file.writeAsStringSync('# Written by `dartvel updates release --cloud`.\napp_id: $project\nbase_url: $patchSource\n');
      context.log('Wrote shorebird.yaml: patches come from $patchSource.');
      return;
    }
    final List<String> lines = file.readAsLinesSync();
    final int at = lines.indexWhere((String line) => line.trimLeft().startsWith('base_url:') && !line.startsWith(' '));
    final String entry = 'base_url: $patchSource';
    if (at >= 0) {
      if (lines[at].trim() == entry) return;
      lines[at] = entry;
    } else {
      lines.add(entry);
    }
    file.writeAsStringSync('${lines.join('\n')}\n');
    context.log('shorebird.yaml now names Dartvel Cloud: $patchSource.');
  }

  void _checkShorebirdPointsAt(Uri patchSource) {
    final File file = _shorebirdYaml;
    final Object? doc = file.existsSync() ? loadYaml(file.readAsStringSync()) : null;
    final Object? base = doc is Map ? doc['base_url'] : null;
    if ('$base'.replaceAll(RegExp(r'/+$'), '') != patchSource.toString().replaceAll(RegExp(r'/+$'), '')) {
      throw DVSelfHostedUpdateError(
        'This app was not released to Dartvel Cloud: shorebird.yaml names ${base ?? 'no base_url'}, and its '
        'devices ask there, not $patchSource. Make a release with `dartvel updates release --cloud` first.',
      );
    }
  }

  // --- page patches ----------------------------------------------------------------

  /// Makes a P-256 key for page patches at [path] and returns its public key
  /// (base64url), which the app passes to `DV.Updates.applyPages(signedBy:)`.
  /// Refuses to replace a key: every installed app trusts the one it has.
  static String createPageKey(String path) {
    final File file = File(path);
    if (file.existsSync()) {
      throw DVSelfHostedUpdateError('$path already holds a key. Apps trust it; keep it, or choose another path.');
    }
    final DVWebPushKeyPair pair = DVWebPushKeyPair.generate();
    file.parent.createSync(recursive: true);
    file.writeAsStringSync('${dvWebPushBase64Encode(pair.privateKey)}\n');
    if (!Platform.isWindows) Process.runSync('chmod', <String>['600', file.path]);
    return dvWebPushBase64Encode(pair.publicKey);
  }

  static DVDevClientSigner _signer(String path) {
    final File file = File(path);
    if (!file.existsSync()) {
      throw DVSelfHostedUpdateError('There is no page key at $path. Make one with `dartvel updates pages-key`.');
    }
    try {
      return DVDevClientSigner.fromPrivateKey(Uint8List.fromList(dvWebPushBase64Decode(file.readAsStringSync().trim())));
    } on Object {
      throw DVSelfHostedUpdateError('$path is not a page key made by `dartvel updates pages-key`.');
    }
  }

  /// Seals the page bundle at [bundlePath] with the key at [keyPath] for
  /// [channel] and publishes it to Cloud, reaching [rollout] per cent of
  /// devices. Registers the key with the project the first time.
  Future<Map<String, Object?>> publishPages({
    required String bundlePath,
    required String keyPath,
    required String channel,
    required int rollout,
  }) async {
    if (rollout < 0 || rollout > 100) throw const DVSelfHostedUpdateError('--rollout is 0 to 100.');
    final File file = File(p.isAbsolute(bundlePath) ? bundlePath : p.join(_root, bundlePath));
    if (!file.existsSync()) throw DVSelfHostedUpdateError('There is no page bundle at ${file.path}.');
    final Object? bundle;
    try {
      bundle = jsonDecode(file.readAsStringSync());
    } on FormatException {
      throw DVSelfHostedUpdateError('${file.path} is not JSON.');
    }
    if (bundle is! Map || bundle['pages'] is! List) {
      throw DVSelfHostedUpdateError('${file.path} is not a page bundle: it needs a "pages" list.');
    }
    final DVDevClientSigner signer = _signer(p.isAbsolute(keyPath) ? keyPath : p.join(_root, keyPath));
    final String publicKey = dvWebPushBase64Encode(signer.publicKey);
    final (Uri cloud, String token) = _access();
    final String project = _project();
    final Map<String, Object?> resolved = await _resolve(cloud, token, project);
    final Object? registered = resolved['pageKey'];
    if (registered == null) {
      final ({int status, String body}) answer = await _send(
          'POST', cloud.resolve('/api/v1/updates/$project/page-key'), token,
          body: utf8.encode(jsonEncode(<String, Object?>{'publicKey': publicKey})));
      if (answer.status != 200) {
        throw DVSelfHostedUpdateError('Dartvel Cloud refused the page key (HTTP ${answer.status}): ${_refusal(answer.body)}');
      }
      context.log('Registered the page key with $project. Apps verify page patches with: $publicKey');
    } else if (registered != publicKey) {
      throw const DVSelfHostedUpdateError(
        'This project\'s page patches are signed with another key, and its apps verify against that one. '
        'Use the key file you published with before.',
      );
    }
    final String envelope = signer.seal(
      bundle: bundle.cast<String, Object?>(),
      channel: channel,
      sequence: DateTime.now().toUtc().millisecondsSinceEpoch,
    );
    final Uri target = Uri.parse('${resolved['patchSource']}/pages/$channel')
        .replace(queryParameters: <String, String>{'rollout': '$rollout'});
    final ({int status, String body}) answer =
        await _send('POST', target, token, body: utf8.encode(envelope), type: 'application/json');
    if (answer.status != 201) {
      throw DVSelfHostedUpdateError('Dartvel Cloud refused the page patch (HTTP ${answer.status}): ${_refusal(answer.body)}');
    }
    final Map<String, Object?> patch = (jsonDecode(answer.body) as Map<Object?, Object?>).cast<String, Object?>();
    context.log('Published page patch ${patch['number']} (version ${patch['version']}) to $channel, '
        'reaching $rollout% of devices.');
    return patch;
  }
}
