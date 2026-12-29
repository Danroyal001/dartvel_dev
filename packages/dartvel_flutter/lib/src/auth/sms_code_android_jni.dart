/// The SMS User Consent API behind a texted code's field, over JNI.
///
/// The work is the generated `DartvelSmsCode` Java class, which `dartvel
/// build android` writes for an app whose code asks for a texted code: it
/// listens for the next text with a code in it, has Android ask the person
/// whether the app may read that one message, and keeps the answer for Dart
/// to poll -- the billing and capture bridges' shape, for their reason: no
/// callback into Dart from whichever thread Play services picks. No SMS
/// permission is involved, and Play services gives up after five minutes.
library dartvel_flutter.auth.sms_code_android_jni;

import 'dart:async';
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart' show dvAndroidSmsCodeBridgeClass;
import 'package:jni/jni.dart';

import 'sms_code_reader.dart';

class DVAndroidSmsConsentSource implements DVSmsCodeSource {
  JClass? _bridge;
  bool _looked = false;

  JClass? _class() {
    if (!_looked) {
      _looked = true;
      try {
        _bridge = JClass.forName(dvAndroidSmsCodeBridgeClass);
      } on Object {
        // An APK from plain `flutter build`, or one whose project turned
        // dartvel.smsCode.androidConsent off: the plain code field.
        _bridge = null;
      }
    }
    return _bridge;
  }

  @override
  bool get available => _class() != null;

  @override
  DVSmsCodeRequest start() => _ConsentRequest(_class()!);
}

class _ConsentRequest implements DVSmsCodeRequest {
  _ConsentRequest(this._bridge) {
    _code = _run();
  }

  final JClass _bridge;
  late final Future<String?> _code;
  String? _id;
  bool _cancelled = false;

  /// Play services stops listening after five minutes; a little longer here.
  static const Duration _patience = Duration(minutes: 6);

  Future<String?> _run() async {
    try {
      final String id = _bridge
          .staticMethodId('start', '()Ljava/lang/String;')
          .call(_bridge, JString.type, const <dynamic>[])
          .toDartString(releaseOriginal: true);
      _id = id;
      if (_cancelled) {
        _stop(id);
        return null;
      }
      final JStaticMethodId poll = _bridge.staticMethodId('poll', '(Ljava/lang/String;)Ljava/lang/String;');
      final DateTime deadline = DateTime.now().add(_patience);
      while (!_cancelled && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        final JString key = id.toJString();
        final JString? answer;
        try {
          answer = poll.callNullable(_bridge, JString.type, <dynamic>[key]);
        } finally {
          key.release();
        }
        if (answer == null) continue;
        final Object? decoded = jsonDecode(answer.toDartString(releaseOriginal: true));
        final Object? message = decoded is Map ? decoded['message'] : null;
        return message is String ? dvCodeFromSms(message) : null;
      }
      _stop(id);
      return null;
    } on Object {
      return null;
    }
  }

  void _stop(String id) {
    try {
      final JString key = id.toJString();
      try {
        _bridge.staticMethodId('cancel', '(Ljava/lang/String;)V').call(_bridge, jvoid.type, <dynamic>[key]);
      } finally {
        key.release();
      }
    } on Object {
      // Nothing to stop.
    }
  }

  @override
  Future<String?> get code => _code.then((String? code) => _cancelled ? null : code);

  @override
  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final String? id = _id;
    if (id != null) _stop(id);
  }
}
