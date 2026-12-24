// Publishing to Google Play through its own API, with no fastlane.
//
// One edit carries everything: the bundle, the listing text, the release on
// its track. It is committed only when every step worked, and deleted when
// one did not, so a failed publish leaves nothing half-done in the Console.
import 'dart:convert';

import 'package:dartvel_cli/src/deploy/play_publish.dart';
import 'package:dartvel_cli/src/deploy/store_texts.dart';
import 'package:dartvel_core/dartvel.dart' show DVHttpRequest, DVHttpResponse;
import 'package:test/test.dart';

const String _app =
    'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.shopfront.app';

class _Play {
  _Play({this.failOn, this.draftApp = false});

  /// A request (method and path) answered with an error.
  final String? failOn;
  final bool draftApp;
  final List<DVHttpRequest> requests = <DVHttpRequest>[];

  String _where(DVHttpRequest request) =>
      '${request.method} ${request.url.replace(query: '')}'.replaceAll(
        RegExp(r'\?$'),
        '',
      );

  Future<DVHttpResponse> call(DVHttpRequest request) async {
    requests.add(request);
    final String where = _where(request);
    if (failOn != null && where == failOn) {
      return DVHttpResponse(
        statusCode: 403,
        body: jsonEncode(<String, Object?>{
          'error': <String, Object?>{
            'code': 403,
            'message': 'The caller does not have permission',
          },
        }),
      );
    }
    if (where == 'POST $_app/edits') {
      return const DVHttpResponse(statusCode: 200, body: '{"id": "edit-1"}');
    }
    if (where.contains('/upload/') && where.endsWith('/edits/edit-1/bundles')) {
      return const DVHttpResponse(
        statusCode: 200,
        body: '{"versionCode": 42, "sha256": "abc"}',
      );
    }
    if (draftApp && where == 'PUT $_app/edits/edit-1/tracks/internal') {
      final Map<String, Object?> body =
          jsonDecode(utf8.decode(request.body)) as Map<String, Object?>;
      final Map<String, Object?> release =
          (body['releases']! as List<Object?>).single! as Map<String, Object?>;
      if (release['status'] != 'draft') {
        return DVHttpResponse(
          statusCode: 400,
          body: jsonEncode(<String, Object?>{
            'error': <String, Object?>{
              'code': 400,
              'message':
                  'Only releases with status draft may be created on '
                  'draft app.',
            },
          }),
        );
      }
    }
    return const DVHttpResponse(statusCode: 200, body: '{}');
  }

  List<String> get trail => requests.map(_where).toList();

  Map<String, Object?> jsonOf(String where) => jsonDecode(
    utf8.decode(requests.lastWhere((r) => _where(r) == where).body),
  ) as Map<String, Object?>;
}

DVPlayPublisher _publisher(_Play play) =>
    DVPlayPublisher(send: play.call, accessToken: () async => 'token-1');

void main() {
  final List<int> bundle = utf8.encode('a bundle');

  test('one edit: the bundle, the listing, the release, then commit', () async {
    final _Play play = _Play();

    final int versionCode = await _publisher(play).publish(
      packageName: 'com.shopfront.app',
      bundle: bundle,
      track: 'internal',
      listings: const <String, DVStoreText>{
        'en-US': DVStoreText(
          title: 'Shopfront',
          shortDescription: 'Order from the shop.',
          releaseNotes: 'Faster checkout.',
        ),
        'fr-FR': DVStoreText(releaseNotes: 'Paiement plus rapide.'),
      },
    );

    expect(versionCode, 42);
    expect(play.trail, <String>[
      'POST $_app/edits',
      'POST https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/com.shopfront.app/edits/edit-1/bundles',
      'PATCH $_app/edits/edit-1/listings/en-US',
      'PUT $_app/edits/edit-1/tracks/internal',
      'POST $_app/edits/edit-1:commit',
    ]);
    for (final DVHttpRequest request in play.requests) {
      expect(request.headers['authorization'], 'Bearer token-1');
    }

    final DVHttpRequest upload = play.requests[1];
    expect(upload.url.queryParameters['uploadType'], 'media');
    expect(upload.headers['content-type'], 'application/octet-stream');
    expect(upload.body, bundle);

    // Only the fields the file gave: a listing patched with an empty full
    // description would wipe the one already in the Console.
    expect(
      play.jsonOf('PATCH $_app/edits/edit-1/listings/en-US'),
      <String, Object?>{
        'language': 'en-US',
        'title': 'Shopfront',
        'shortDescription': 'Order from the shop.',
      },
    );

    expect(
      play.jsonOf('PUT $_app/edits/edit-1/tracks/internal'),
      <String, Object?>{
        'track': 'internal',
        'releases': <Object?>[
          <String, Object?>{
            'versionCodes': <Object?>['42'],
            'status': 'completed',
            'releaseNotes': <Object?>[
              <String, Object?>{
                'language': 'en-US',
                'text': 'Faster checkout.',
              },
              <String, Object?>{
                'language': 'fr-FR',
                'text': 'Paiement plus rapide.',
              },
            ],
          },
        ],
      },
    );
  });

  test(
    'a rollout percentage is a staged release to that share of users',
    () async {
      final _Play play = _Play();

      await _publisher(play).publish(
        packageName: 'com.shopfront.app',
        bundle: bundle,
        track: 'production',
        rolloutPercent: 10,
      );

      final Map<String, Object?> release =
          (play.jsonOf('PUT $_app/edits/edit-1/tracks/production')['releases']!
                      as List<Object?>)
                  .single!
              as Map<String, Object?>;
      expect(release['status'], 'inProgress');
      expect(release['userFraction'], 0.1);
    },
  );

  test('a failure deletes the edit and says what Google said', () async {
    final _Play play = _Play(failOn: 'PUT $_app/edits/edit-1/tracks/internal');

    await expectLater(
      _publisher(play).publish(
        packageName: 'com.shopfront.app',
        bundle: bundle,
        track: 'internal',
      ),
      throwsA(
        isA<DVPlayPublishException>().having(
          (DVPlayPublishException e) => e.message,
          'message',
          allOf(
            contains('The caller does not have permission'),
            contains('403'),
          ),
        ),
      ),
    );
    // Nothing committed, and nothing left open for the next publish to trip on.
    expect(play.trail, isNot(contains('POST $_app/edits/edit-1:commit')));
    expect(play.trail.last, 'DELETE $_app/edits/edit-1');
  });

  test(
    'an app Play still holds as a draft gets a draft release, said so',
    () async {
      // Until an app's first listing is complete Play takes only draft
      // releases. Refusing would stop the first upload Play asks for.
      final _Play play = _Play(draftApp: true);
      final List<String> said = <String>[];

      await DVPlayPublisher(
        send: play.call,
        accessToken: () async => 'token-1',
        log: said.add,
      ).publish(
        packageName: 'com.shopfront.app',
        bundle: bundle,
        track: 'internal',
      );

      expect(play.trail.last, 'POST $_app/edits/edit-1:commit');
      final Map<String, Object?> release =
          (play.jsonOf('PUT $_app/edits/edit-1/tracks/internal')['releases']!
                      as List<Object?>)
                  .single!
              as Map<String, Object?>;
      expect(release['status'], 'draft');
      expect(said.join(' '), contains('draft'));
    },
  );
}
