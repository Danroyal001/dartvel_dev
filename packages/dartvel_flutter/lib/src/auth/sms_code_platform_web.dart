/// WebOTP in the browser, shared with the server-rendered page on
/// `window.__dvWebOtp` (see `dvWebOtpScript` in dartvel_core).
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'sms_code_reader.dart';

DVSmsCodeSource dvPlatformSmsCodeSource() => DVWebOtpSource(_BrowserOtpCredentials());

const String _key = '__dvWebOtp';

class _BrowserOtpCredentials implements DVOtpCredentials {
  @override
  bool get supported => globalContext.has('OTPCredential');

  @override
  DVSharedOtp? get shared {
    final JSAny? found = globalContext.getProperty<JSAny?>(_key.toJS);
    if (found == null || found.isUndefinedOrNull) return null;
    return _read(found as JSObject);
  }

  @override
  set shared(DVSharedOtp? request) {
    final Object? handle = request?.handle;
    if (handle is JSObject) {
      globalContext.setProperty(_key.toJS, handle);
    } else {
      globalContext.delete(_key.toJS);
    }
  }

  /// The page's object: `{a: AbortController, p: Promise<code|null>, c: code|null}`.
  DVSharedOtp _read(JSObject page) {
    final JSAny? came = page.getProperty<JSAny?>('c'.toJS);
    final JSAny? promise = page.getProperty<JSAny?>('p'.toJS);
    final Future<String?> code = promise is JSPromise
        ? promise.toDart.then((JSAny? value) => value is JSString ? value.toDart : null,
            onError: (Object _) => null)
        : Future<String?>.value();
    final DVSharedOtp otp = DVSharedOtp(
      code: code,
      received: came is JSString ? came.toDart : null,
      abort: () => (page.getProperty<JSAny?>('a'.toJS) as web.AbortController?)?.abort(),
      handle: page,
    );
    return otp;
  }

  @override
  DVSharedOtp request() {
    final web.AbortController controller = web.AbortController();
    final JSObject page = JSObject()
      ..setProperty('a'.toJS, controller)
      ..setProperty('c'.toJS, null);
    final Completer<String?> answer = Completer<String?>();
    try {
      final JSObject options = JSObject()
        ..setProperty('otp'.toJS, <String, Object?>{
          'transport': <String>['sms'],
        }.jsify())
        ..setProperty('signal'.toJS, controller.signal);
      final JSPromise<JSAny?> asked = web.window.navigator.credentials
          .callMethod<JSPromise<JSAny?>>('get'.toJS, options);
      unawaited(asked.toDart.then((JSAny? credential) {
        final JSAny? code = credential is JSObject ? credential.getProperty<JSAny?>('code'.toJS) : null;
        final String? text = code is JSString ? code.toDart : null;
        if (text != null) page.setProperty('c'.toJS, text.toJS);
        answer.complete(text);
      }, onError: (Object _) => answer.complete(null)));
    } catch (_) {
      answer.complete(null);
    }
    page.setProperty('p'.toJS, answer.future.then((String? code) => code?.toJS).toJS);
    final DVSharedOtp otp = DVSharedOtp(code: answer.future, abort: controller.abort, handle: page);
    unawaited(answer.future.then((String? code) => otp.received = code));
    return otp;
  }
}
