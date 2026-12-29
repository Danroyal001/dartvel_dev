/// The captcha providers Dartvel bundles: Cloudflare Turnstile, hCaptcha and
/// Google reCAPTCHA (v2, and v3 with a score threshold).
///
/// Each verifies a token against its provider's own siteverify endpoint, with
/// the secret the server holds, through [DVHttpSend] -- the framework's HTTP
/// client by default, a fake in tests. A provider that cannot be reached, or
/// answers anything but 200 with JSON, throws: [DVBotChallenge] turns that
/// into a refusal, because a check that passes whenever the provider is down
/// is bypassed by taking the provider down.
///
/// An application names one in `pubspec.yaml` (`dartvel.forms.challenge`)
/// rather than constructing it; see `forms_config.dart`.
library dartvel_core.edge.captcha_providers;

import 'dart:convert';

import '../http/transport.dart';
import 'bot_protection.dart';

/// A provider whose challenge a form draws with a public [siteKey].
abstract class DVCaptchaProtection implements DVBotProtection {
  DVCaptchaProtection({
    required this.secret,
    required this.siteKey,
    DVHttpSend? send,
  }) : _send = send ?? dvSendHttpRequest;

  /// The server-side secret. Never sent to a browser.
  final String secret;

  /// The public key the challenge widget is drawn with.
  final String siteKey;

  final DVHttpSend _send;

  /// The provider's siteverify endpoint.
  Uri get endpoint;

  /// Fields beyond the secret, the token and the client address.
  Map<String, String> get extraFields => const <String, String>{};

  /// The verdict on a successful answer: whatever else the provider's own
  /// answer must say for the token to be a person's.
  DVBotVerdict judge(Map<String, Object?> answer, {String? action}) {
    final Object? answered = answer['action'];
    if (action != null && answered is String && answered.isNotEmpty && answered != action) {
      return DVBotVerdict.bot('the token was solved for "$answered", not "$action"');
    }
    return const DVBotVerdict.human();
  }

  @override
  Future<DVBotVerdict> verify(String? token, {String? action, String? source}) async {
    if (token == null || token.trim().isEmpty) {
      return const DVBotVerdict.bot('no challenge token');
    }
    final DVHttpResponse response = await _send(DVHttpRequest(
      url: endpoint,
      method: 'POST',
      headers: const <String, String>{
        'content-type': 'application/x-www-form-urlencoded',
        'accept': 'application/json',
      },
      body: utf8.encode(Uri(queryParameters: <String, String>{
        'secret': secret,
        'response': token.trim(),
        ...extraFields,
        if (source != null && source.isNotEmpty) 'remoteip': source,
      }).query),
    ));
    if (response.statusCode != 200) {
      throw StateError('$provider siteverify answered ${response.statusCode}');
    }
    final Object? decoded = jsonDecode(response.body);
    if (decoded is! Map) {
      throw StateError('$provider siteverify answered something that is not JSON');
    }
    final Map<String, Object?> answer = Map<String, Object?>.from(decoded);
    if (answer['success'] != true) {
      final Object? codes = answer['error-codes'];
      return DVBotVerdict.bot('$provider refused the token'
          '${codes is List && codes.isNotEmpty ? ' (${codes.join(', ')})' : ''}');
    }
    return judge(answer, action: action);
  }
}

/// Cloudflare Turnstile.
class DVTurnstileProtection extends DVCaptchaProtection {
  DVTurnstileProtection({required super.secret, required super.siteKey, super.send});

  @override
  String get provider => 'turnstile';

  @override
  Uri get endpoint =>
      Uri.parse('https://challenges.cloudflare.com/turnstile/v0/siteverify');
}

/// hCaptcha.
class DVHCaptchaProtection extends DVCaptchaProtection {
  DVHCaptchaProtection({required super.secret, required super.siteKey, super.send});

  @override
  String get provider => 'hcaptcha';

  @override
  Uri get endpoint => Uri.parse('https://api.hcaptcha.com/siteverify');

  /// hCaptcha checks the token was solved on this site key.
  @override
  Map<String, String> get extraFields => <String, String>{'sitekey': siteKey};
}

/// Google reCAPTCHA: v2 (the checkbox) or v3 (a score, no puzzle).
class DVRecaptchaProtection extends DVCaptchaProtection {
  DVRecaptchaProtection({
    required super.secret,
    required super.siteKey,
    this.version = 2,
    this.minimumScore = 0.5,
    super.send,
  }) {
    if (version != 2 && version != 3) {
      throw ArgumentError.value(version, 'version', 'reCAPTCHA is version 2 or 3.');
    }
    if (minimumScore < 0 || minimumScore > 1) {
      throw ArgumentError.value(
          minimumScore, 'minimumScore', 'A reCAPTCHA score is between 0 and 1.');
    }
  }

  final int version;

  /// v3 only: the lowest score taken for a person. Google's own suggestion
  /// is 0.5.
  final double minimumScore;

  @override
  String get provider => 'recaptcha';

  @override
  Uri get endpoint => Uri.parse('https://www.google.com/recaptcha/api/siteverify');

  @override
  DVBotVerdict judge(Map<String, Object?> answer, {String? action}) {
    if (version == 3) {
      final Object? score = answer['score'];
      if (score is! num) return const DVBotVerdict.bot('reCAPTCHA v3 gave no score');
      final Object? answered = answer['action'];
      if (action != null && answered != action) {
        return DVBotVerdict.bot('the token was solved for "$answered", not "$action"');
      }
      if (score < minimumScore) {
        return DVBotVerdict.bot('reCAPTCHA scored $score, under $minimumScore');
      }
      return const DVBotVerdict.human();
    }
    return super.judge(answer, action: action);
  }
}
