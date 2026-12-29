/// The Forms screen's settings: the spam protection every form has
/// (`dartvel.forms`), changed in Studio without a rebuild.
///
/// Kept as one record of Studio's settings (`dartvel_studio_settings`, key
/// `forms`), in the shape `dartvel.forms` takes in pubspec.yaml and read by
/// the same reader, so a setting Studio takes is one the build would take
/// and the same refusals apply: a secret is never written out, only the name
/// of the environment variable that holds it. Saved, it is put in place of
/// the project's at once; removed, the project's comes back.
library;

import 'dart:convert';

import '../database/adapter.dart';
import '../edge/form_protection.dart';
import '../edge/forms_config.dart';
import '../http/wintercg.dart';
import 'studio_platforms.dart' show dvStudioSaveSetting, dvStudioSetting;

/// The Studio setting the forms' settings are kept under.
const String dvStudioFormsSettingKey = 'forms';

/// The forms' settings saved in Studio, or null when the project's apply.
Future<DVFormsConfig?> dvStudioFormsSetting(DVDatabaseAdapter database) async {
  final Object? saved = await dvStudioSetting(database, dvStudioFormsSettingKey);
  if (saved is! Map) return null;
  try {
    return DVFormsConfig.read(saved);
  } on DVFormsConfigException {
    return null;
  }
}

/// Puts the settings saved in Studio in place of the project's, as a server
/// does when it starts. A challenge whose secret is missing from
/// [environment] leaves the project's in place, and says why.
Future<String?> dvStudioApplyFormsSetting(
  DVDatabaseAdapter database, {
  required Map<String, String> environment,
}) async {
  final DVFormsConfig? saved = await dvStudioFormsSetting(database);
  if (saved == null) return null;
  try {
    DVFormProtection.applySettings(saved, environment: environment);
    return null;
  } on StateError catch (error) {
    return error.message;
  }
}

/// `GET forms`, `PUT forms` and `DELETE forms` under Studio's API.
Future<Response> dvStudioFormsEndpoint(
  Request request,
  DVDatabaseAdapter database, {
  required Map<String, String> environment,
}) async {
  Response reply(int status, Map<String, Object?> body) => Response(
        status,
        headers: Headers(const <String, String>{
          'content-type': 'application/json; charset=utf-8',
          'cache-control': 'no-store',
        }),
        body: Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
      );
  Future<Response> state() async {
    final DVFormsConfig? saved = await dvStudioFormsSetting(database);
    final DVFormsConfig project =
        DVFormProtection.projectConfig ?? const DVFormsConfig();
    final DVFormsConfig effective = DVFormProtection.config ?? saved ?? project;
    return reply(200, <String, Object?>{
      'saved': saved?.toPubspec(),
      'project': project.toPubspec(),
      'effective': _describe(effective),
      'providers': <String>[
        for (final DVCaptchaProviderName p in DVCaptchaProviderName.values) p.name,
      ],
    });
  }

  switch (request.method) {
    case 'GET':
      return state();
    case 'DELETE':
      await dvStudioSaveSetting(database, dvStudioFormsSettingKey, null);
      try {
        DVFormProtection.applySettings(null, environment: environment);
      } on StateError catch (error) {
        return reply(409, <String, Object?>{
          'error': 'forms_secret',
          'message': error.message,
        });
      }
      return state();
    case 'PUT':
      final Object? body;
      try {
        body = jsonDecode(utf8.decode(await request.body.bytes()));
      } on FormatException {
        return reply(400, <String, Object?>{
          'error': 'bad_forms',
          'message': 'The settings were not valid JSON.',
        });
      }
      if (body is! Map) {
        return reply(400, <String, Object?>{
          'error': 'bad_forms',
          'message': 'The settings are an object, as dartvel.forms is.',
        });
      }
      final DVFormsConfig config;
      try {
        config = DVFormsConfig.read(body);
      } on DVFormsConfigException catch (error) {
        return reply(400, <String, Object?>{
          'error': 'bad_forms',
          'message': _plain(error.message),
        });
      }
      // Put in place before it is kept: a challenge this server cannot run
      // is refused rather than kept to fail at the next start.
      try {
        DVFormProtection.applySettings(config, environment: environment);
      } on StateError catch (error) {
        return reply(400, <String, Object?>{
          'error': 'forms_secret',
          'message': error.message,
        });
      }
      await dvStudioSaveSetting(
          database, dvStudioFormsSettingKey, config.toPubspec());
      return state();
  }
  return reply(405, <String, Object?>{
    'error': 'method',
    'message': 'Read, save or remove the forms settings here.',
  });
}

/// What the screen shows of [config], every value spelled out.
Map<String, Object?> _describe(DVFormsConfig config) => <String, Object?>{
      'spamProtection': config.spamProtection,
      'minimumSeconds': config.minimumTime.inMilliseconds / 1000,
      'maximumAgeMinutes': config.maximumAge.inSeconds / 60,
      if (config.challenge != null) 'challenge': config.challenge!.toPubspec(),
    };

/// A reader's message, as Studio's screen says it: the setting's name
/// without the pubspec path in front.
String _plain(String message) => message.replaceAll('dartvel.forms.', '');
