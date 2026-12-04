// In a browser: the landing address and referrer, sessionStorage for the
// session's start, navigator.sendBeacon when the page is hidden and a
// keepalive fetch otherwise.
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'interactions.dart';

JSObject? _get(JSObject? on, String name) {
  try {
    final JSAny? value = on?[name];
    return value is JSObject ? value : null;
  } on Object {
    return null;
  }
}

Uri? dvInteractionLanding() {
  try {
    final String? href =
        (_get(globalContext, 'location')?['href'] as JSString?)?.toDart;
    return href == null ? null : Uri.tryParse(href);
  } on Object {
    return null;
  }
}

String? dvInteractionReferrer() {
  try {
    final String? referrer =
        (_get(globalContext, 'document')?['referrer'] as JSString?)?.toDart;
    return referrer == null || referrer.isEmpty ? null : referrer;
  } on Object {
    return null;
  }
}

/// `navigator.doNotTrack == '1'` or `navigator.globalPrivacyControl`.
bool dvDoNotTrack() {
  try {
    final JSObject? navigator = _get(globalContext, 'navigator');
    if (navigator == null) return false;
    final JSAny? gpc = navigator['globalPrivacyControl'];
    if (gpc != null && gpc.isA<JSBoolean>() && (gpc as JSBoolean).toDart) {
      return true;
    }
    final JSAny? dnt = navigator['doNotTrack'];
    if (dnt != null && dnt.isA<JSString>() && (dnt as JSString).toDart == '1') {
      return true;
    }
    final JSAny? legacy = _get(globalContext, 'window')?['doNotTrack'];
    return legacy != null &&
        legacy.isA<JSString>() &&
        (legacy as JSString).toDart == '1';
  } on Object {
    return false;
  }
}

DVInteractionSession dvInteractionSession(String key) => _SessionStorage(key);

final class _SessionStorage implements DVInteractionSession {
  _SessionStorage(this.key);
  final String key;
  JSObject? get _storage => _get(globalContext, 'sessionStorage');

  @override
  String? read() {
    try {
      return (_storage?.callMethod<JSAny?>('getItem'.toJS, key.toJS)
              as JSString?)
          ?.toDart;
    } on Object {
      return null;
    }
  }

  @override
  void write(String value) {
    _storage?.callMethod<JSAny?>('setItem'.toJS, key.toJS, value.toJS);
  }

  @override
  void clear() {
    _storage?.callMethod<JSAny?>('removeItem'.toJS, key.toJS);
  }
}

Future<bool> dvSendInteractions(Uri endpoint, String body,
    {required bool beacon}) async {
  try {
    final JSObject? navigator = _get(globalContext, 'navigator');
    // text/plain: a simple request, so no preflight, and sendBeacon needs no
    // header it cannot set.
    if (beacon && navigator != null && navigator.has('sendBeacon')) {
      final JSAny? queued = navigator.callMethod<JSAny?>(
          'sendBeacon'.toJS, endpoint.toString().toJS, body.toJS);
      return queued != null && (queued as JSBoolean).toDart;
    }
    final JSObject init = JSObject()
      ..['method'] = 'POST'.toJS
      ..['body'] = body.toJS
      ..['keepalive'] = true.toJS
      ..['credentials'] = 'same-origin'.toJS
      ..['headers'] = (JSObject()..['content-type'] = 'text/plain;charset=UTF-8'.toJS);
    final JSPromise<JSObject> response = globalContext.callMethod<JSPromise<JSObject>>(
        'fetch'.toJS, endpoint.toString().toJS, init);
    final JSObject answered = await response.toDart;
    final int status = (answered['status'] as JSNumber).toDartInt;
    return status < 500 && status != 429;
  } on Object {
    return false;
  }
}

void dvOnPageHidden(void Function() hidden) {
  try {
    final JSObject? document = _get(globalContext, 'document');
    document?.callMethod<JSAny?>(
        'addEventListener'.toJS,
        'visibilitychange'.toJS,
        ((JSAny _) {
          if ((document['visibilityState'] as JSString?)?.toDart == 'hidden') {
            hidden();
          }
        }).toJS);
    globalContext.callMethod<JSAny?>(
        'addEventListener'.toJS, 'pagehide'.toJS, ((JSAny _) {
      hidden();
    }).toJS);
  } on Object {
    // No document: nothing to hear.
  }
}
