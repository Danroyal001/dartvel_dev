/// The captcha challenge in the browser: the provider's script, loaded once
/// and only on a page whose form draws one, and the widget as a platform view.
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// The script and the global it defines, per provider.
(String, String)? _script(String provider, String siteKey, int? version) =>
    switch (provider) {
      'turnstile' => (
          'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit',
          'turnstile'
        ),
      'hcaptcha' => ('https://js.hcaptcha.com/1/api.js?render=explicit', 'hcaptcha'),
      'recaptcha' => (
          version == 3
              ? 'https://www.google.com/recaptcha/api.js?render=${Uri.encodeQueryComponent(siteKey)}'
              : 'https://www.google.com/recaptcha/api.js?render=explicit',
          'grecaptcha'
        ),
      _ => null,
    };

final Set<String> _loaded = <String>{};
int _views = 0;

void _load(String url) {
  if (!_loaded.add(url)) return;
  final web.HTMLScriptElement script =
      web.document.createElement('script') as web.HTMLScriptElement
        ..async = true
        ..defer = true
        ..src = url;
  web.document.head?.append(script);
}

/// Waits for the provider's global to have [method], for up to 20 seconds.
Future<JSObject?> _global(String name, String method) async {
  for (int tries = 0; tries < 200; tries++) {
    final JSAny? value = globalContext.getProperty(name.toJS);
    if (value != null && value.isA<JSObject>() && (value as JSObject).has(method)) {
      return value;
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  return null;
}

/// The challenge widget for [provider], reporting each token it produces to
/// [onToken] (null when a token expires). Null for a provider this build does
/// not know.
Widget? dvFormChallengeView({
  required String provider,
  required String siteKey,
  int? version,
  required bool dark,
  required String action,
  required void Function(String? token) onToken,
}) {
  final (String, String)? script = _script(provider, siteKey, version);
  if (script == null) return null;
  final (String url, String global) = script;
  _load(url);
  final String viewType = 'dv-form-challenge-${_views++}';
  ui_web.platformViewRegistry.registerViewFactory(viewType, (int _) {
    final web.HTMLDivElement host =
        web.document.createElement('div') as web.HTMLDivElement;
    host.style
      ..width = '100%'
      ..height = '100%';
    unawaited(() async {
      if (provider == 'recaptcha' && version == 3) {
        // No puzzle: a score for this action, refreshed before the two-minute
        // token expires.
        final JSObject? recaptcha = await _global(global, 'execute');
        if (recaptcha == null) return;
        Future<void> run() async {
          final JSObject options = JSObject()..setProperty('action'.toJS, action.toJS);
          final JSAny? promise = recaptcha.callMethod('execute'.toJS, siteKey.toJS, options);
          if (promise != null && promise.isA<JSPromise<JSString>>()) {
            onToken((await (promise as JSPromise<JSString>).toDart).toDart);
          }
        }

        await run();
        Timer.periodic(const Duration(seconds: 90), (Timer timer) {
          if (!host.isConnected) return timer.cancel();
          unawaited(run());
        });
        return;
      }
      final JSObject? widget = await _global(global, 'render');
      if (widget == null) return;
      while (!host.isConnected) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      final JSObject options = JSObject()
        ..setProperty('sitekey'.toJS, siteKey.toJS)
        ..setProperty('theme'.toJS, (dark ? 'dark' : 'light').toJS)
        ..setProperty('callback'.toJS, ((JSString token) => onToken(token.toDart)).toJS)
        ..setProperty('expired-callback'.toJS, (() => onToken(null)).toJS)
        ..setProperty('error-callback'.toJS, (() => onToken(null)).toJS);
      if (provider == 'turnstile') options.setProperty('action'.toJS, action.toJS);
      widget.callMethod('render'.toJS, host, options);
    }());
    return host;
  });
  return HtmlElementView(viewType: viewType);
}
