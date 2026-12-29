/// A one-time code sent by text message, written so the phone and the browser
/// can fill it in by themselves.
///
/// Three readers look at a texted code, and each wants its own line:
///
/// - The WebOTP API (Chrome on Android, Edge) and Safari's "From Messages"
///   read the origin-bound last line, `@<host> #<code>`, and offer the code
///   only on that host. A site that sends the line gets its code field filled
///   with one tap, or none; a phishing page on another host gets nothing.
/// - Android's SMS Retriever reads an 11-character hash of the app's signing
///   key anywhere in the text. Only an app that names its hash
///   (`dartvel.smsCode.androidAppHash`) writes one; the SMS User Consent API
///   the Android app uses by default needs none.
///
/// The host is the site's own configured address -- the tenant's while a
/// tenant's request runs ([DVSiteAddress.current]) -- and never the Host a
/// request named: a Host header an attacker sent would bind a real person's
/// code to the attacker's site.
///
/// ```yaml
/// dartvel:
///   smsCode:
///     bindToSite: true          # default; false leaves the @host line out
///     androidAppHash: FA+9qCX9VSu   # optional: the SMS Retriever hash
///     androidConsent: true      # default; false leaves the Android reader out
/// ```
library dartvel_core.auth.sms_code;

import '../web/site_address.dart' show DVSiteAddress;

/// `dartvel.smsCode` in pubspec.yaml, and `DartvelConfig.smsCode`.
final class DVSmsCodeConfig {
  const DVSmsCodeConfig({
    this.bindToSite = true,
    this.androidAppHash,
    this.androidConsent = true,
  });

  /// The key under `dartvel:`.
  static const String key = 'smsCode';

  /// Whether a texted code ends with `@<host> #<code>`, so Chrome and Safari
  /// offer it on this site and nowhere else. On unless the project says no.
  final bool bindToSite;

  /// The SMS Retriever hash of the Android app's signing key: 11 characters
  /// of base64. Written into the text when set; null writes none.
  final String? androidAppHash;

  /// Whether the Android build links the SMS User Consent reader (Google
  /// Play services) for an app whose code asks for a texted code. On unless
  /// the project says no.
  final bool androidConsent;

  static final RegExp _hash = RegExp(r'^[A-Za-z0-9+/]{11}$');

  bool get isDefault => bindToSite && androidAppHash == null && androidConsent;

  /// Reads the `dartvel.smsCode` value: null or a map. Throws an
  /// [ArgumentError] naming the setting for anything it cannot honour.
  factory DVSmsCodeConfig.read(Object? value) {
    if (value == null) return const DVSmsCodeConfig();
    if (value is! Map) {
      throw ArgumentError.value(value, 'dartvel.smsCode', 'must be a map');
    }
    for (final Object? name in value.keys) {
      if (name != 'bindToSite' && name != 'androidAppHash' && name != 'androidConsent') {
        throw ArgumentError.value(name, 'dartvel.smsCode',
            'has no setting "$name" (bindToSite, androidAppHash, androidConsent)');
      }
    }
    bool flag(String name) {
      final Object? written = value[name];
      if (written == null) return true;
      if (written is bool) return written;
      throw ArgumentError.value(written, 'dartvel.smsCode.$name', 'must be true or false');
    }

    final Object? hash = value['androidAppHash'];
    if (hash != null && (hash is! String || !_hash.hasMatch(hash))) {
      throw ArgumentError.value(hash, 'dartvel.smsCode.androidAppHash',
          'must be the 11-character hash Android\'s AppSignatureHelper prints');
    }
    return DVSmsCodeConfig(
      bindToSite: flag('bindToSite'),
      androidAppHash: hash as String?,
      androidConsent: flag('androidConsent'),
    );
  }

  /// The `dartvel.smsCode` map, with defaults left out.
  Map<String, Object?> toPubspec() => <String, Object?>{
        if (!bindToSite) 'bindToSite': false,
        if (androidAppHash != null) 'androidAppHash': androidAppHash,
        if (!androidConsent) 'androidConsent': false,
      };

  @override
  bool operator ==(Object other) =>
      other is DVSmsCodeConfig &&
      other.bindToSite == bindToSite &&
      other.androidAppHash == androidAppHash &&
      other.androidConsent == androidConsent;

  @override
  int get hashCode => Object.hash(bindToSite, androidAppHash, androidConsent);
}

/// Writing a texted code. See the library comment.
abstract final class DVSmsCode {
  static DVSmsCodeConfig _config = const DVSmsCodeConfig();

  /// The project's `dartvel.smsCode`, which the generated server sets when
  /// it starts.
  static DVSmsCodeConfig get config => _config;

  static void configure(DVSmsCodeConfig config) => _config = config;

  static final RegExp _code = RegExp(r'^[A-Za-z0-9]+$');
  static final RegExp _host = RegExp(r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*$');

  /// The host a texted code is bound to: the current tenant's address, else
  /// the site's (`dartvel.seo.siteUrl`), else null -- never a request's Host.
  static String? get siteHost {
    final String? address = DVSiteAddress.current;
    if (address == null) return null;
    final String host = Uri.tryParse(address)?.host.toLowerCase() ?? '';
    return host.isEmpty ? null : host;
  }

  /// The text of a message carrying [code].
  ///
  /// [message] is what the person reads (`Your code is <code>.` when null).
  /// After it, on lines of their own: the Android app hash when [config]
  /// names one, then `@<host> #<code>` -- the last line, where WebOTP and
  /// Safari look for it -- when [config] binds codes to the site and [host]
  /// is a host. A [host] that is not one (a URL, a port, a space) writes no
  /// line rather than one no browser will ever match.
  static String text(String code, {String? message, String? host, DVSmsCodeConfig? config}) {
    if (!_code.hasMatch(code)) {
      throw ArgumentError.value(code, 'code', 'A texted code is letters and digits only');
    }
    final DVSmsCodeConfig settings = config ?? _config;
    final String said = (message ?? 'Your code is $code.').replaceAll(RegExp(r'\s+$'), '');
    final String? bound = settings.bindToSite && host != null && _host.hasMatch(host.toLowerCase())
        ? host.toLowerCase()
        : null;
    final List<String> lines = <String>[
      if (settings.androidAppHash case final String hash) hash,
      if (bound != null) '@$bound #$code',
    ];
    return lines.isEmpty ? said : '$said\n\n${lines.join('\n')}';
  }
}

/// The generated Java class behind the Android reader (`dartvel build
/// android` writes it), as JNI names it.
const String dvAndroidSmsCodeBridgeClass = 'dev/dartvel/jni/DartvelSmsCode';

/// The Google Play services library with the SMS User Consent API.
const String dvAndroidSmsConsentLibrary = 'com.google.android.gms:play-services-auth-api-phone:18.3.1';
