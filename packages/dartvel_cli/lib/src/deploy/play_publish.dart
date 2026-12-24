/// Publishing to Google Play through the Google Play Developer API.
///
/// `dartvel deploy --store play` used to hand the upload to fastlane, which
/// meant Ruby and a gem on every machine that published, and a tool that
/// stops to ask when something is missing. The API is five requests, and the
/// service account key the project already declares is all it needs.
///
/// Everything goes into one edit: the bundle, the listing text from
/// `store/<locale>.arb`, and the release on its track with its notes. The
/// edit is committed only when every step worked and deleted when one did
/// not, so a failed publish leaves nothing half-done in the Console.
library;

import 'dart:convert';

import 'package:dartvel_core/dartvel.dart'
    show DVHttpRequest, DVHttpResponse, DVHttpSend;

import 'store_texts.dart';

/// The OAuth scope the Play Developer API takes.
const String dvAndroidPublisherScope =
    'https://www.googleapis.com/auth/androidpublisher';

/// Why a publish did not happen, in Google's words where it gave some.
class DVPlayPublishException implements Exception {
  const DVPlayPublishException(this.message);

  final String message;

  @override
  String toString() => message;
}

class DVPlayPublisher {
  DVPlayPublisher({
    required this.send,
    required this.accessToken,
    Uri? api,
    void Function(String line)? log,
  }) : api = api ?? Uri.parse('https://androidpublisher.googleapis.com'),
       _log = log ?? ((String _) {});

  final DVHttpSend send;
  final Future<String> Function() accessToken;

  /// The API's origin; a test points it at a local server.
  final Uri api;
  final void Function(String line) _log;

  /// Uploads [bundle] and releases it on [track], and answers its version
  /// code. [rolloutPercent] stages the release to that share of users.
  Future<int> publish({
    required String packageName,
    required List<int> bundle,
    required String track,
    num? rolloutPercent,
    Map<String, DVStoreText> listings = const <String, DVStoreText>{},
  }) async {
    final String app =
        '/androidpublisher/v3/applications/${Uri.encodeComponent(packageName)}';

    final Map<String, Object?> edit = await _json('POST', '$app/edits');
    final Object? editId = edit['id'];
    if (editId is! String || editId.isEmpty) {
      throw const DVPlayPublishException(
        'Google Play opened no edit: its answer had no id.',
      );
    }
    final String editPath = '$app/edits/${Uri.encodeComponent(editId)}';

    try {
      _log(
        'Uploading the bundle (${(bundle.length / 1048576).toStringAsFixed(1)} MB)...',
      );
      final Map<String, Object?> uploaded = await _json(
        'POST',
        '/upload$editPath/bundles',
        query: const <String, String>{'uploadType': 'media'},
        body: bundle,
        contentType: 'application/octet-stream',
      );
      final Object? versionCode = uploaded['versionCode'];
      if (versionCode is! int) {
        throw const DVPlayPublishException(
          'Google Play took the bundle but named no version code for it.',
        );
      }

      for (final MapEntry<String, DVStoreText> entry in listings.entries) {
        final DVStoreText listing = entry.value;
        if (!listing.hasListing) continue;
        _log('Updating the ${entry.key} listing...');
        await _json(
          'PATCH',
          '$editPath/listings/${Uri.encodeComponent(entry.key)}',
          body: utf8.encode(
            jsonEncode(<String, Object?>{
              'language': entry.key,
              'title': ?listing.title,
              'shortDescription': ?listing.shortDescription,
              'fullDescription': ?listing.fullDescription,
            }),
          ),
        );
      }

      final List<Map<String, String>> notes = <Map<String, String>>[
        for (final MapEntry<String, DVStoreText> entry in listings.entries)
          if (entry.value.releaseNotes case final String text)
            <String, String>{'language': entry.key, 'text': text},
      ];
      Map<String, Object?> release(String status) => <String, Object?>{
        'versionCodes': <String>['$versionCode'],
        'status': status,
        if (status == 'inProgress') 'userFraction': rolloutPercent! / 100,
        if (notes.isNotEmpty) 'releaseNotes': notes,
      };
      Future<void> putTrack(String status) => _json(
        'PUT',
        '$editPath/tracks/${Uri.encodeComponent(track)}',
        body: utf8.encode(
          jsonEncode(<String, Object?>{
            'track': track,
            'releases': <Object?>[release(status)],
          }),
        ),
      );

      final String status = rolloutPercent == null || rolloutPercent >= 100
          ? 'completed'
          : 'inProgress';
      _log('Releasing version $versionCode on $track...');
      try {
        await putTrack(status);
      } on DVPlayPublishException catch (error) {
        // Until an app's first listing is complete Play takes only draft
        // releases. That is the first upload Play asks for, so it is made
        // as a draft rather than refused.
        if (!error.message.contains('draft app')) rethrow;
        await putTrack('draft');
        _log(
          'Play holds this app as a draft until its first listing is '
          'complete, so version $versionCode is a draft release on $track. '
          'Finish the listing in the Play Console and roll it out there.',
        );
      }

      await _json('POST', '$editPath:commit');
      return versionCode;
    } catch (_) {
      try {
        await _send('DELETE', editPath);
      } catch (_) {
        // An uncommitted edit expires on its own; the first error is the one
        // worth reporting.
      }
      rethrow;
    }
  }

  Future<Map<String, Object?>> _json(
    String method,
    String path, {
    Map<String, String>? query,
    List<int> body = const <int>[],
    String contentType = 'application/json',
  }) async {
    final DVHttpResponse response = await _send(
      method,
      path,
      query: query,
      body: body,
      contentType: contentType,
    );
    if (!response.isSuccess) {
      throw DVPlayPublishException(
        'Google Play answered $method .../${path.split('/').last} with '
        '${response.statusCode}: ${_reason(response)}',
      );
    }
    final Object? data = response.data;
    return data is Map<String, Object?> ? data : const <String, Object?>{};
  }

  Future<DVHttpResponse> _send(
    String method,
    String path, {
    Map<String, String>? query,
    List<int> body = const <int>[],
    String contentType = 'application/json',
  }) async {
    final String token = await accessToken();
    return send(
      DVHttpRequest(
        url: api.replace(path: path, queryParameters: query),
        method: method,
        headers: <String, String>{
          'authorization': 'Bearer $token',
          'content-type': contentType,
        },
        body: body,
      ),
    );
  }

  static String _reason(DVHttpResponse response) {
    final Object? data = response.data;
    if (data is Map && data['error'] is Map) {
      final Object? message = (data['error'] as Map)['message'];
      if (message is String && message.isNotEmpty) return message;
    }
    return response.body.isEmpty ? 'no reason given' : response.body;
  }
}
