// Everything an application can use must be reachable through the single
// public entrypoint. Core is re-exported with an explicit `show` list, so a
// symbol added to dartvel_core but not listed there is invisible to
// applications even though its own tests pass. This file imports only the
// public barrel; if it compiles, the surface is wired up.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AI provider surface is reachable from the public barrel', () {
    expect(AnthropicDVAIAdapter(apiKey: 'k'), isA<DVAIAdapter>());
    expect(OpenAIDVAIAdapter(apiKey: 'k'), isA<DVHttpAIAdapter>());
    expect(OpenRouterDVAIAdapter(apiKey: 'k'), isA<DVAIAdapter>());
    expect(GeminiDVAIAdapter(apiKey: 'k'), isA<DVAIAdapter>());
    expect(OllamaDVAIAdapter(), isA<DVAIAdapter>());
    expect(const LocalDVAIAdapter(), isA<DVAIAdapter>());

    expect(
      const DVAIToolDefinition(name: 'n', handler: _tool).jsonSchema,
      isNotEmpty,
    );
    expect(DVJsonCodec.toJson(const DVJsonString('x')), 'x');
    expect(
      const DVAIProviderException('p', 'm').toString(),
      contains('DVAIProviderException'),
    );
  });

  test('DV.AI passes reasoning and extraBody to an HTTP adapter', () async {
    final List<Map<String, Object?>> bodies = <Map<String, Object?>>[];
    DV.AI.configure(OpenRouterDVAIAdapter(
      apiKey: 'k',
      reasoning: const DVAIReasoning.effort(DVAIReasoningEffort.high),
      send: (DVAIHttpRequest request) async {
        bodies.add(
            jsonDecode(utf8.decode(request.body)) as Map<String, Object?>);
        return const DVAIHttpResponse(
          statusCode: 200,
          body: '{"choices":[{"message":{"content":"{\\"a\\":1}"}}]}',
        );
      },
    ));
    addTearDown(() => DV.AI.configure(const LocalDVAIAdapter()));

    await DV.AI.chat('hi', reasoning: const DVAIReasoning.off());
    await DV.AI.structuredOutput(
      'hi',
      const <String, DVJsonValue>{'type': DVJsonString('object')},
      extraBody: const <String, DVJsonValue>{'temperature': DVJsonNumber(0)},
    );

    expect(bodies[0]['reasoning'], <String, Object?>{'enabled': false});
    expect(bodies[1]['reasoning'], <String, Object?>{'effort': 'high'});
    expect(bodies[1]['temperature'], 0);

    // An adapter that is not an HTTP adapter ignores the settings.
    DV.AI.configure(const LocalDVAIAdapter());
    expect(
      await DV.AI.chat('x', reasoning: const DVAIReasoning.off()),
      isNotEmpty,
    );
  });

  test('database adapters and DV.Cache are reachable', () {
    expect(MemoryDVDatabaseAdapter(), isA<DVDatabaseAdapter>());
    // The cache's store is dartvel.cache, not an adapter a page constructs;
    // cache_surface_test checks the adapters stay out of this barrel.
    expect(DV.Cache, isA<DVCache>());
    // SqliteDVDatabaseAdapter is named here rather than constructed: on the
    // Flutter test VM it is the dart:ffi implementation, and the point is that
    // the type resolves through the barrel.
    expect(SqliteDVDatabaseAdapter, isNotNull);
  });

  test('queue and job codec surface is reachable', () {
    expect(DVInMemoryQueueAdapter(), isA<DVQueueAdapter>());
    expect(
      DVDatabaseQueueAdapter(MemoryDVDatabaseAdapter()),
      isA<DVQueueAdapter>(),
    );
    expect(const DVJobPayloadCodecs().names, isA<List<String>>());
    expect(
      DVJobPayloadCodec<String>(
        name: 'n',
        encode: (value) => <String, Object?>{'v': value},
        decode: (json) => json['v']! as String,
      ).name,
      'n',
    );
  });

  test('search providers are reachable', () {
    expect(
      MeilisearchProvider<String, String>(
        baseUrl: Uri.https('search.example.com'),
        apiKey: 'k',
        indexName: 'i',
        fromJson: _stringFrom,
      ),
      isA<DVSearchProvider<String, String>>(),
    );
    expect(
      AlgoliaSearchProvider<String, String>(
        applicationId: 'a',
        apiKey: 'k',
        indexName: 'i',
        fromJson: _stringFrom,
      ),
      isA<DVHttpSearchProvider<String, String>>(),
    );
    expect(
      OpenSearchProvider<String, String>(
        baseUrl: Uri.https('search.example.com'),
        indexName: 'i',
        fromJson: _stringFrom,
      ),
      isA<DVSearchProvider<String, String>>(),
    );
    expect(DVSqliteSearchProvider, isNotNull);
    expect(
      const DVSearchProviderException('p', 'm').toString(),
      contains('DVSearchProviderException'),
    );
  });

  test('mail providers are reachable', () {
    expect(ResendMailProvider(apiKey: 'k'), isA<DVMailProvider>());
    expect(SendGridMailProvider(apiKey: 'k'), isA<DVHttpMailProvider>());
    expect(PostmarkMailProvider(apiKey: 'k'), isA<DVMailProvider>());
    expect(
      MailgunMailProvider(apiKey: 'k', domain: 'd'),
      isA<DVMailProvider>(),
    );
    expect(
      SesMailProvider(
        credentials: const DVAwsCredentials(
          accessKeyId: 'a',
          secretAccessKey: 's',
        ),
        region: 'us-east-1',
      ),
      isA<DVMailProvider>(),
    );
    expect(SmtpMailProvider(host: 'h'), isA<DVMailProvider>());
    expect(DVMemoryMailProvider(), isA<DVMailProvider>());
  });

  test('notification providers are reachable', () {
    expect(
      FirebasePushProvider(projectId: 'p', accessToken: _token),
      isA<DVNotificationProvider>(),
    );
    expect(
      TwilioSmsProvider(
        accountSid: 'AC',
        authToken: 't',
        fromNumber: '+15550000000',
      ).kind,
      DVNotificationProviderKind.sms,
    );
  });

  test('storage adapters are reachable', () {
    expect(DVMemoryFileStorageAdapter(), isA<DVFileStorageAdapter>());
    expect(
      S3FileStorageAdapter(
        bucket: 'b',
        region: 'us-east-1',
        credentials: const DVAwsCredentials(
          accessKeyId: 'a',
          secretAccessKey: 's',
        ),
      ),
      isA<DVFileStorageAdapter>(),
    );
  });

  test('auth surface is reachable', () {
    expect(DVPasswordHasher(iterations: 1000).hash('pw'), isNotEmpty);
    expect(LocalAuthProvider(), isA<AuthProvider>());
    expect(
      AuthException.invalidCredentials.failure,
      AuthFailure.invalidCredentials,
    );

    final oauth = DVOAuth2Client(
      config: DVOAuth2Config.github(
        clientId: 'c',
        redirectUri: Uri.https('app.example.com', '/callback'),
      ),
    );
    expect(oauth.createAuthorization(), isA<DVOAuth2Authorization>());
    expect(const DVOAuth2Tokens(accessToken: 'a').tokenType, 'Bearer');
    // A page's "Sign in with ..." button links here; the server serves it.
    expect(DVExternalSignIn.startPath('360', returnTo: '/app'),
        '/auth/external/360/start?return=%2Fapp');
  });

  test('the shared HTTP and signing seam is reachable', () {
    expect(
      DVHttpRequest(url: Uri.https('example.com')).method,
      'POST',
    );
    expect(
      const DVHttpResponse(statusCode: 200, body: 'ok').isSuccess,
      isTrue,
    );
    expect(dvSendHttpRequest, isA<DVHttpSend>());
    expect(
      DVAwsSigV4.signedHeaders(
        method: 'GET',
        url: Uri.https('example.com', '/'),
        headers: const <String, String>{},
        body: const <int>[],
        credentials: const DVAwsCredentials(
          accessKeyId: 'a',
          secretAccessKey: 's',
        ),
        region: 'us-east-1',
        service: 's3',
        timestamp: DateTime.utc(2026),
      ),
      contains('authorization'),
    );
  });

  test('the model-field encryption surface is reachable', () {
    // A host that loads keys from a manager rather than the environment has
    // to be able to hand the cipher over, and a caller has to be able to
    // catch what an unreadable column throws. Generated models import core
    // directly, so both would have compiled while staying invisible to the
    // application that has to configure them.
    addTearDown(DVFieldEncryption.reset);
    final DVFieldCipher cipher = DVFieldCipher(
      DVFieldKeyring.parse('k1:${base64Encode(List<int>.filled(32, 7))}'),
    );
    DVFieldEncryption.configure(cipher);
    expect(DVFieldEncryption.isAvailable, isTrue);

    final String sealed =
        DVFieldEncryption.encrypt('User', 'taxNumber', 'GB-4471-22')!;
    expect(DVFieldEncryption.decrypt('User', 'taxNumber', sealed),
        'GB-4471-22');
    expect(
      () => DVFieldEncryption.decrypt('User', 'other', sealed),
      throwsA(isA<DVFieldDecryptionFailure>()),
    );

    DVFieldEncryption.reset();
    expect(
      () => DVFieldEncryption.encrypt('User', 'taxNumber', 'GB-4471-22'),
      throwsA(isA<DVFieldEncryptionUnavailable>()),
    );
  });

  test('platform device namespaces carry the names the spec uses', () {
    // NEW_SPEC.md lists each of these as `DV.Platform.X` with a `DV.X` proxy.
    // Application code written against the spec has to compile.
    expect(DV.Platform.camera, isA<DVCamera>());
    expect(DV.Platform.location, isA<DVLocation>());
    expect(DV.Platform.bluetooth, isA<DVBluetooth>());
    expect(DV.Platform.nfc, isA<DVNfc>());
    expect(DV.Platform.clipboard, isA<DVClipboard>());
    expect(DV.Platform.share, isA<DVShare>());
    expect(DV.Platform.sensors, isA<DVSensors>());
    expect(DV.Platform.biometrics, isA<DVBiometrics>());
    expect(DV.Platform.deepLinks, isA<DVDeepLinks>());
    expect(DV.Platform.haptics, isA<DVHaptics>());
    expect(DV.Platform.contacts, isA<DVContacts>());

    expect(DV.Location, isA<DVLocation>());
    expect(DV.Bluetooth, isA<DVBluetooth>());
    expect(DV.NFC, isA<DVNfc>());
    expect(DV.Clipboard, isA<DVClipboard>());
    expect(DV.Share, isA<DVShare>());
    expect(DV.Sensors, isA<DVSensors>());
    expect(DV.Biometrics, isA<DVBiometrics>());
    expect(DV.DeepLinking, isA<DVDeepLinks>());
    expect(DV.Haptics, isA<DVHaptics>());
    expect(DV.Contacts, isA<DVContacts>());
  });

  test('DV.currentTenant is an alias for DV.Tenants.currentTenant', () {
    // The spec defines it as an alias, so writing either must be visible
    // through the other rather than two states drifting apart.
    addTearDown(DVTenants.reset);

    DV.currentTenant = 'acme';
    expect(DV.Tenants.currentTenant, 'acme');

    DV.Tenants.currentTenant = 'other';
    expect(DV.currentTenant, 'other');

    DV.withTenant('scoped', () {
      expect(DV.Tenants.currentTenant, 'scoped');
    });
    expect(DV.currentTenant, 'other');
  });

  test('platform storage and notifications proxy the DV facades', () {
    // The spec calls these proxies, not separate platform-local APIs, so they
    // must be the same surface rather than a parallel one. File storage is
    // that surface bound to the device's own disk, whatever adapter the app's
    // default storage uses.
    expect(DV.Platform.fileStorage, isA<DVStorage>());
    expect(DV.Platform.fileStorage, isA<DVDeviceStorage>());
    expect(DV.Platform.notifications, isA<DVNotificationsService>());
    expect(DV.Platform.notifications, isA<DVNotifications>());
    // ignore: deprecated_member_use_from_same_package
    expect(DV.Platform.Notifications, same(DV.Platform.notifications));
    expect(DV.notifications, same(DV.Notifications));
  });

  test('storage has one canonical name, and the framework uses it', () {
    // Three getters, one object. DV.FileStorage is canonical, DV.BlobStorage
    // is the documented alias, and DV.Storage is deprecated: an application
    // written against any of them reaches the same storage.
    // ignore: deprecated_member_use_from_same_package
    expect(DV.Storage.runtimeType, DV.FileStorage.runtimeType);
    expect(DV.BlobStorage.runtimeType, DV.FileStorage.runtimeType);

    // And the framework does not call its own deprecated name. A framework
    // that does teaches every reader to call it too, and cannot remove it
    // later without breaking the code it taught. Mentions in comments and in
    // the deprecation message itself are not uses.
    final List<String> callers = <String>[
      for (final FileSystemEntity entity
          in Directory('lib').listSync(recursive: true))
        if (entity is File && entity.path.endsWith('.dart'))
          for (final String line in entity.readAsLinesSync())
            if (!line.trimLeft().startsWith('//') &&
                !line.contains('@Deprecated') &&
                RegExp(r'\bDV\.Storage\b').hasMatch(line))
              '${entity.path}: ${line.trim()}',
    ];
    expect(callers, isEmpty,
        reason: 'these call DV.Storage rather than DV.FileStorage: $callers');
  });
}

DVJsonValue _tool(DVJsonObject input) => const DVJsonNull();
String _stringFrom(Map<String, Object?> hit) => hit['v']?.toString() ?? '';
Future<String> _token() async => 't';
