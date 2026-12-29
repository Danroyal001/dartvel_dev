/// Reading a texted one-time code from the message itself.
///
/// A field for a code sent by text (`DVInputKind.smsCode`,
/// `DV.Auth.askForCode(sentBy: .sms)`) asks the platform for the code when it
/// appears, fills itself with it as typing would, and goes on as Enter
/// would -- the next field, or the submit. It cancels the request when it
/// goes. Where nothing can read texts it is the plain code field it was.
///
/// - **Web:** WebOTP, `navigator.credentials.get({otp: {transport:
///   ['sms']}})`, where the browser has it (`'OTPCredential' in window`:
///   Chrome and Edge on Android). The server-rendered page starts the same
///   request before Flutter takes over (`dvWebOtpScript` in dartvel_core);
///   the app takes that request over rather than asking again, since a second
///   request cancels the first. The text must end with `@<host> #<code>`,
///   which `DVSmsCode` writes on the server.
/// - **Android:** the SMS User Consent API (Google Play services). No SMS
///   permission: Android shows the one message to the person, who allows the
///   app to read it. The bridge is the generated `DartvelSmsCode` Java class,
///   which `dartvel build android` writes for an app whose code asks for a
///   texted code (`dartvel.smsCode.androidConsent` turns it off).
/// - **iOS and Safari:** nothing to ask. The keyboard offers the code from
///   Messages on a `oneTimeCode` field (`autocomplete="one-time-code"` on the
///   web), which every code field already is; the `@<host>` line also binds
///   it to the site there.
library dartvel_flutter.auth.sms_code_reader;

import 'dart:async';

import 'package:flutter/widgets.dart';

import 'sms_code_platform_stub.dart'
    if (dart.library.js_interop) 'sms_code_platform_web.dart'
    if (dart.library.ffi) 'sms_code_platform_io.dart';

/// The semantics identifier that marks a texted code's field, so the
/// server-rendered page writes it with the WebOTP script.
const String dvSmsCodeSemanticsIdentifier = 'dartvel:sms-code';

/// One request for a texted code.
abstract class DVSmsCodeRequest {
  /// The code, or null when none came (cancelled, refused, timed out).
  /// Never an error.
  Future<String?> get code;

  /// Stops asking. [code] then answers null if it had not answered.
  void cancel();
}

/// What reads texted codes on this platform.
abstract class DVSmsCodeSource {
  /// Whether anything here can read a texted code.
  bool get available;

  DVSmsCodeRequest start();

  /// Replaces the platform's source, for tests.
  @visibleForTesting
  static DVSmsCodeSource? debugOverride;

  static DVSmsCodeSource? _platform;

  /// This platform's source, or [debugOverride].
  static DVSmsCodeSource get current => debugOverride ?? (_platform ??= dvPlatformSmsCodeSource());
}

/// A source that reads nothing.
class DVNoSmsCodeSource implements DVSmsCodeSource {
  const DVNoSmsCodeSource();

  @override
  bool get available => false;

  @override
  DVSmsCodeRequest start() => _Nothing();
}

class _Nothing implements DVSmsCodeRequest {
  @override
  Future<String?> get code => Future<String?>.value();

  @override
  void cancel() {}
}

/// A WebOTP request as the page and the app share it on `window.__dvWebOtp`:
/// its answer, the code once it came, and how to abort it.
class DVSharedOtp {
  DVSharedOtp({required this.code, required this.abort, this.received, this.handle});

  /// The code, or null; never an error.
  final Future<String?> code;

  /// The code, once it has come.
  String? received;

  /// Aborts the browser's request.
  final void Function() abort;

  /// The page's own object, for the browser binding.
  final Object? handle;
}

/// The browser's credentials API, as far as WebOTP needs it.
abstract class DVOtpCredentials {
  /// `'OTPCredential' in window`.
  bool get supported;

  /// The request on `window.__dvWebOtp`, the page's or the app's, if any.
  DVSharedOtp? get shared;
  set shared(DVSharedOtp? request);

  /// A new `navigator.credentials.get({otp: {transport: ['sms']}})`.
  DVSharedOtp request();
}

/// WebOTP as a [DVSmsCodeSource]: takes over the request the page started,
/// or starts one and shares it, so there is only ever one.
class DVWebOtpSource implements DVSmsCodeSource {
  DVWebOtpSource(this.credentials);

  final DVOtpCredentials credentials;

  @override
  bool get available => credentials.supported;

  @override
  DVSmsCodeRequest start() {
    DVSharedOtp? otp = credentials.shared;
    if (otp == null) {
      otp = credentials.request();
      credentials.shared = otp;
    }
    return _WebOtpRequest(this, otp);
  }
}

class _WebOtpRequest implements DVSmsCodeRequest {
  _WebOtpRequest(this._source, this._otp) {
    final String? already = _otp.received;
    final Future<String?> answer =
        already != null ? Future<String?>.value(already) : _otp.code.catchError((Object _) => null);
    _code = answer.then((String? code) {
      _release();
      return _cancelled ? null : code;
    });
  }

  final DVWebOtpSource _source;
  final DVSharedOtp _otp;
  late final Future<String?> _code;
  bool _cancelled = false;

  /// Spent or cancelled: the next field asks afresh.
  void _release() {
    if (identical(_source.credentials.shared, _otp)) _source.credentials.shared = null;
  }

  @override
  Future<String?> get code => _code;

  @override
  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _release();
    _otp.abort();
  }
}

/// The code in the text of a message: the one its origin-bound line names
/// (`@<host> #<code>`), else its first run of 4 to 10 digits, else null.
String? dvCodeFromSms(String text) {
  final List<String> lines = text.trimRight().split('\n');
  final RegExpMatch? bound = RegExp(r'^@\S+ #([A-Za-z0-9]+)$').firstMatch(lines.last.trim());
  if (bound != null) return bound.group(1);
  return RegExp(r'(?<![0-9])[0-9]{4,10}(?![0-9])').firstMatch(text)?.group(0);
}

/// Asks [DVSmsCodeSource.current] for a texted code while [child] is on
/// screen and hands it to [onCode]; marks [child] for the server-rendered
/// page with [dvSmsCodeSemanticsIdentifier] and names it [label].
class DVSmsCodeAutofill extends StatefulWidget {
  const DVSmsCodeAutofill({
    super.key,
    required this.child,
    required this.onCode,
    this.enabled = true,
    this.label,
  });

  final Widget child;

  /// Fill the field with the code and go on, as a person would.
  final ValueChanged<String> onCode;

  /// False: the plain field, asking nothing.
  final bool enabled;

  /// The field's name, for a field whose decoration has none.
  final String? label;

  @override
  State<DVSmsCodeAutofill> createState() => _DVSmsCodeAutofillState();
}

class _DVSmsCodeAutofillState extends State<DVSmsCodeAutofill> {
  DVSmsCodeRequest? _request;

  @override
  void initState() {
    super.initState();
    if (widget.enabled) _listen();
  }

  @override
  void didUpdateWidget(DVSmsCodeAutofill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled == oldWidget.enabled) return;
    if (widget.enabled) {
      _listen();
    } else {
      _stop();
    }
  }

  void _listen() {
    final DVSmsCodeSource source = DVSmsCodeSource.current;
    if (!source.available) return;
    final DVSmsCodeRequest request = source.start();
    _request = request;
    unawaited(request.code.then((String? code) {
      if (!identical(_request, request)) return;
      _request = null;
      if (!mounted || code == null || code.isEmpty) return;
      widget.onCode(code);
    }, onError: (Object _) {}));
  }

  void _stop() {
    final DVSmsCodeRequest? request = _request;
    _request = null;
    request?.cancel();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.enabled
      ? Semantics(identifier: dvSmsCodeSemanticsIdentifier, label: widget.label, child: widget.child)
      : widget.child;
}
