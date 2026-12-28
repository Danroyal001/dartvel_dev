/// `dartvel.forms` in pubspec.yaml: the spam protection every form has.
///
/// ```yaml
/// dartvel:
///   forms:
///     spamProtection: true        # default; false opts the project out
///     minimumSeconds: 2           # least time from drawing a form to its submit
///     maximumAgeMinutes: 1440     # how long a drawn form stays valid
///     challenge:                  # optional: a captcha on every form
///       provider: turnstile       # turnstile | hcaptcha | recaptcha
///       siteKey: 0x4AAAAAAA...    # public
///       secret: ${TURNSTILE_SECRET}   # an environment variable, never the secret
///       version: 3                # recaptcha only: 2 (default) or 3
///       minimumScore: 0.5         # recaptcha v3 only
/// ```
///
/// With no block, the honeypot and the two-second stamp are on and no
/// challenge is drawn. The same object is `DartvelConfig.forms` in a project
/// that writes its configuration as a class. Read by the build, which refuses
/// a block it cannot honour (`DV-FORMS-001`) or a secret written out
/// (`DV-FORMS-002`), and by the generated server, which reads the secret
/// from its environment at startup.
library dartvel_core.edge.forms_config;

import 'bot_protection.dart';
import 'captcha_providers.dart';

/// The captcha providers `dartvel.forms.challenge.provider` can name.
enum DVCaptchaProviderName { turnstile, hcaptcha, recaptcha }

/// A `dartvel.forms` block Dartvel cannot honour.
final class DVFormsConfigException implements Exception {
  const DVFormsConfigException(this.code, this.message);

  /// `DV-FORMS-001` (not something Dartvel can do) or `DV-FORMS-002` (a
  /// secret written into pubspec.yaml).
  final String code;
  final String message;

  @override
  String toString() => '$code: $message';
}

final RegExp _reference = RegExp(r'^\$\{([A-Za-z_][A-Za-z0-9_]*)\}$');

/// `dartvel.forms.challenge`.
final class DVFormsChallengeConfig {
  const DVFormsChallengeConfig({
    required this.provider,
    required this.siteKey,
    required this.secret,
    this.version = 2,
    this.minimumScore = 0.5,
  });

  final DVCaptchaProviderName provider;
  final String siteKey;

  /// `${NAME}`: the environment variable holding the secret.
  final String secret;

  /// reCAPTCHA only.
  final int version;

  /// reCAPTCHA v3 only.
  final double minimumScore;

  /// The variable [secret] names, or null when it is not a reference.
  String? get secretVariable => _reference.firstMatch(secret)?.group(1);

  /// The provider, with the secret read from [environment]. Throws
  /// [StateError] naming the variable when it is not set.
  DVBotProtection build(Map<String, String> environment) {
    final String variable = secretVariable ?? '';
    final String? value = environment[variable]?.trim();
    if (value == null || value.isEmpty) {
      throw StateError('dartvel.forms.challenge needs the ${provider.name} secret in '
          '$variable, which is not set in this server\'s environment.');
    }
    return switch (provider) {
      .turnstile => DVTurnstileProtection(secret: value, siteKey: siteKey),
      .hcaptcha => DVHCaptchaProtection(secret: value, siteKey: siteKey),
      .recaptcha => DVRecaptchaProtection(
          secret: value, siteKey: siteKey, version: version, minimumScore: minimumScore),
    };
  }

  /// What a page's Content-Security-Policy must allow for the challenge
  /// to load: the provider's script and the frame it draws in. The build
  /// adds these to `dartvel.security.pageCsp` when the project has one.
  Map<String, List<String>> get cspSources => switch (provider) {
        .turnstile => const <String, List<String>>{
            'script-src': <String>['https://challenges.cloudflare.com'],
            'frame-src': <String>['https://challenges.cloudflare.com'],
          },
        .hcaptcha => const <String, List<String>>{
            'script-src': <String>['https://hcaptcha.com', 'https://*.hcaptcha.com'],
            'frame-src': <String>['https://hcaptcha.com', 'https://*.hcaptcha.com'],
            'style-src': <String>['https://hcaptcha.com', 'https://*.hcaptcha.com'],
            'connect-src': <String>['https://hcaptcha.com', 'https://*.hcaptcha.com'],
          },
        .recaptcha => const <String, List<String>>{
            'script-src': <String>['https://www.google.com/recaptcha/', 'https://www.gstatic.com/recaptcha/'],
            'frame-src': <String>['https://www.google.com/recaptcha/', 'https://recaptcha.google.com/recaptcha/'],
          },
      };

  Map<String, Object?> toPubspec() => <String, Object?>{
        'provider': provider.name,
        'siteKey': siteKey,
        'secret': secret,
        if (provider == .recaptcha && version != 2) 'version': version,
        if (provider == .recaptcha && version == 3 && minimumScore != 0.5)
          'minimumScore': minimumScore,
      };

  @override
  bool operator ==(Object other) =>
      other is DVFormsChallengeConfig &&
      other.provider == provider &&
      other.siteKey == siteKey &&
      other.secret == secret &&
      other.version == version &&
      other.minimumScore == minimumScore;

  @override
  int get hashCode => Object.hash(provider, siteKey, secret, version, minimumScore);
}

/// A read `dartvel.forms` block.
final class DVFormsConfig {
  const DVFormsConfig({
    this.spamProtection = true,
    this.minimumTime = const Duration(seconds: 2),
    this.maximumAge = const Duration(hours: 24),
    this.challenge,
  });

  /// False opts every form of the project out of the honeypot, the stamp
  /// and the challenge.
  final bool spamProtection;
  final Duration minimumTime;
  final Duration maximumAge;
  final DVFormsChallengeConfig? challenge;

  static const Set<String> _keys = <String>{
    'spamProtection',
    'minimumSeconds',
    'maximumAgeMinutes',
    'challenge',
  };
  static const Set<String> _challengeKeys = <String>{
    'provider',
    'siteKey',
    'secret',
    'version',
    'minimumScore',
  };

  static Never _refuse(String message) =>
      throw DVFormsConfigException('DV-FORMS-001', message);

  /// Reads [block], the value of `dartvel.forms`; the defaults when null.
  static DVFormsConfig read(Object? block) {
    if (block == null) return const DVFormsConfig();
    if (block is! Map) _refuse('dartvel.forms must be a map, not "$block".');
    for (final Object? key in block.keys) {
      if (!_keys.contains('$key')) {
        _refuse('dartvel.forms.$key is not a setting. It takes: ${_keys.join(', ')}.');
      }
    }
    final Object? protection = block['spamProtection'];
    if (protection != null && protection is! bool) {
      _refuse('dartvel.forms.spamProtection is true or false.');
    }
    num? number(Object? value, String key) {
      if (value == null) return null;
      if (value is! num || value < 0) _refuse('dartvel.forms.$key is a number of 0 or more.');
      return value;
    }

    final num? seconds = number(block['minimumSeconds'], 'minimumSeconds');
    final num? minutes = number(block['maximumAgeMinutes'], 'maximumAgeMinutes');
    if (minutes == 0) _refuse('dartvel.forms.maximumAgeMinutes must be more than 0.');
    return DVFormsConfig(
      spamProtection: protection as bool? ?? true,
      minimumTime: seconds == null
          ? const Duration(seconds: 2)
          : Duration(milliseconds: (seconds * 1000).round()),
      maximumAge: minutes == null
          ? const Duration(hours: 24)
          : Duration(seconds: (minutes * 60).round()),
      challenge: _readChallenge(block['challenge']),
    );
  }

  static DVFormsChallengeConfig? _readChallenge(Object? block) {
    if (block == null) return null;
    if (block is! Map) _refuse('dartvel.forms.challenge must be a map.');
    for (final Object? key in block.keys) {
      if (!_challengeKeys.contains('$key')) {
        _refuse('dartvel.forms.challenge.$key is not a setting. It takes: '
            '${_challengeKeys.join(', ')}.');
      }
    }
    final String names = DVCaptchaProviderName.values.map((DVCaptchaProviderName p) => p.name).join(', ');
    final DVCaptchaProviderName? provider = DVCaptchaProviderName.values
        .where((DVCaptchaProviderName p) => p.name == '${block['provider']}'.trim())
        .firstOrNull;
    if (provider == null) {
      _refuse('dartvel.forms.challenge.provider: "${block['provider']}" is not a provider '
          'Dartvel bundles. Accepted: $names.');
    }
    final String siteKey = '${block['siteKey'] ?? ''}'.trim();
    if (siteKey.isEmpty) _refuse('dartvel.forms.challenge.siteKey is missing.');
    final String secret = '${block['secret'] ?? ''}'.trim();
    if (secret.isEmpty) {
      _refuse(r'dartvel.forms.challenge.secret is missing: write ${NAME}, the '
          'environment variable that holds it.');
    }
    if (_reference.firstMatch(secret) == null) {
      throw const DVFormsConfigException(
          'DV-FORMS-002',
          r'dartvel.forms.challenge.secret is written out in pubspec.yaml. Put it in '
              r'an environment variable and write ${NAME} instead.');
    }
    final Object? version = block['version'] ?? 2;
    if (version != 2 && version != 3) _refuse('dartvel.forms.challenge.version is 2 or 3.');
    final Object? score = block['minimumScore'] ?? 0.5;
    if (score is! num || score < 0 || score > 1) {
      _refuse('dartvel.forms.challenge.minimumScore is between 0 and 1.');
    }
    if (provider != .recaptcha && (block.containsKey('version') || block.containsKey('minimumScore'))) {
      _refuse('dartvel.forms.challenge.version and minimumScore are reCAPTCHA settings.');
    }
    return DVFormsChallengeConfig(
      provider: provider,
      siteKey: siteKey,
      secret: secret,
      version: version! as int,
      minimumScore: score.toDouble(),
    );
  }

  /// The `dartvel.forms` object, leaving defaults out; empty at the defaults.
  Map<String, Object?> toPubspec() => <String, Object?>{
        if (!spamProtection) 'spamProtection': false,
        if (minimumTime != const Duration(seconds: 2))
          'minimumSeconds': minimumTime.inMilliseconds % 1000 == 0
              ? minimumTime.inSeconds
              : minimumTime.inMilliseconds / 1000,
        if (maximumAge != const Duration(hours: 24))
          'maximumAgeMinutes': maximumAge.inSeconds % 60 == 0
              ? maximumAge.inMinutes
              : maximumAge.inSeconds / 60,
        if (challenge != null) 'challenge': challenge!.toPubspec(),
      };

  @override
  bool operator ==(Object other) =>
      other is DVFormsConfig &&
      other.spamProtection == spamProtection &&
      other.minimumTime == minimumTime &&
      other.maximumAge == maximumAge &&
      other.challenge == challenge;

  @override
  int get hashCode => Object.hash(spamProtection, minimumTime, maximumAge, challenge);
}
