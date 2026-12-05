import 'dart:io';

import 'package:dartvel_core/dartvel.dart'
    show
        DVAnalyticsConfigurationError,
        DVAnalyticsFinding,
        DVAnalyticsSettings,
        DVConsentBannerText,
        DVConsentDeclaration,
        DVConsentPrompt,
        DVConsentTarget,
        DVInteractionSettings;
import 'package:path/path.dart' as p;

import 'privacy_declarations.dart';

/// `dartvel.analytics` read at generation, and the Dart the running
/// application starts `DV.Analytics` and `DV.Privacy` from.
///
/// Two files, both importing only dartvel_core, because the generated server
/// imports them as well as the client runtime and a Flutter import would
/// compile Flutter into a process with no dart:ui.
class AnalyticsGenerator {
  const AnalyticsGenerator._();

  /// Reads and checks `dartvel.analytics` from [dv], or returns null when
  /// the project declares none.
  ///
  /// Throws [StateError] naming the key for anything it does not understand.
  /// Called before anything is generated, because a build that is going to
  /// fail must not leave half a client behind it -- and a value that was
  /// skipped instead would be a setting the application believes it made.
  static DVAnalyticsSettings? read(Map<Object?, Object?> dv) {
    final Object? analytics = dv['analytics'];
    if (analytics == null) return null;
    if (analytics is! Map) {
      throw StateError('dartvel.analytics must be a map with a consent policy, '
          'not "$analytics"');
    }
    final DVAnalyticsSettings settings;
    try {
      settings = DVAnalyticsSettings.fromConfig(analytics);
    } on DVAnalyticsConfigurationError catch (error) {
      throw StateError(error.message);
    }
    for (final DVConsentDeclaration d in settings.consent.categories) {
      final String name = d.category.name;
      if (!RegExp(r'^[a-z][A-Za-z0-9]*$').hasMatch(name) ||
          _reserved.contains(name)) {
        throw StateError(
          'dartvel.analytics.consent.categories: "$name" cannot be generated '
          'as ConsentCategories.$name. Category names are lowerCamelCase Dart '
          'names that are not keywords, such as productUsage.',
        );
      }
    }
    return settings;
  }

  /// `DV-ANALYTICS-002`: a declared category with no way to ask on a platform
  /// this application builds for, which would be denied there for ever.
  ///
  /// On iOS a tracking category is asked through App Tracking Transparency,
  /// and the system will not show that prompt without
  /// `NSUserTrackingUsageDescription` in `ios/Runner/Info.plist` -- the
  /// application is terminated instead. A project with that runner and no
  /// such key has no prompt there, and the policy's own check says what that
  /// means for each category. A key inside a comment is not a key.
  static void checkTargets({
    required String root,
    required DVAnalyticsSettings? settings,
  }) {
    if (settings == null) return;
    final File plist = File(p.join(root, 'ios', 'Runner', 'Info.plist'));
    if (!plist.existsSync()) return;
    final String declared = plist
        .readAsStringSync()
        .replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');
    final bool canPrompt = RegExp(
      r'<key>\s*NSUserTrackingUsageDescription\s*</key>\s*'
      r'<string>[^<]*\S[^<]*</string>',
    ).hasMatch(declared);
    final List<DVAnalyticsFinding> findings = settings.consent.check(
      targets: <DVConsentTarget>[
        DVConsentTarget(
          'ios',
          prompts: <DVConsentPrompt>{
            DVConsentPrompt.settingsScreen,
            if (canPrompt) DVConsentPrompt.appTrackingTransparency,
          },
          tracksWithAppTrackingTransparency: true,
        ),
      ],
    );
    if (findings.isEmpty) return;
    throw StateError(
      '${findings.join('\n')}\n'
      'ios/Runner/Info.plist has no NSUserTrackingUsageDescription, and iOS '
      'will not show the App Tracking Transparency prompt without one. Add '
      'the key with the sentence iOS shows the person, or declare the '
      'category without tracking: true.',
    );
  }

  /// Writes `analytics.g.dart` and `privacy.g.dart` under
  /// `lib/dartvel_client`, whether or not analytics is declared: the client
  /// runtime and the generated server call both unconditionally.
  static void generate({
    required String root,
    required DVAnalyticsSettings? settings,
    required DVPrivacyDeclarations privacy,
  }) {
    final Directory out = Directory(p.join(root, 'lib', 'dartvel_client'))
      ..createSync(recursive: true);
    File(p.join(out.path, 'analytics.g.dart'))
        .writeAsStringSync(_analyticsSource(settings));
    File(p.join(out.path, 'privacy.g.dart')).writeAsStringSync(privacy.render());
  }

  static String _literal(String value) =>
      "'${value.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$')}'";

  static String _analyticsSource(DVAnalyticsSettings? settings) {
    final StringBuffer sb = StringBuffer()
      ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND')
      ..writeln()
      ..writeln("import 'dart:async';")
      ..writeln()
      ..writeln("import 'package:dartvel_core/dartvel.dart';")
      ..writeln();

    if (settings == null) {
      sb
        ..writeln('/// `dartvel.analytics` from pubspec.yaml. This project declares none,')
        ..writeln('/// so there is no policy and `DV.Analytics` throws when used.')
        ..writeln('const DVAnalyticsSettings? dartvelAnalyticsSettings = null;')
        ..writeln()
        ..writeln('/// Starts nothing: this project declares no `dartvel.analytics`.')
        ..writeln('void configureDartvelAnalytics({')
        ..writeln('  required FutureOr<DVDatabaseAdapter> Function() database,')
        ..writeln('}) {')
        ..writeln('  // No consent policy is declared, so none is asked for: where a visitor')
        ..writeln('  // came from is kept on the device from the first page, as before.')
        ..writeln('  DVAttribution.current.allowPersistence();')
        ..writeln('}')
        ..writeln()
        ..writeln('/// Starts nothing: this project declares no `dartvel.analytics`.')
        ..writeln('void startDartvelInteractions({required Uri Function(String path) api}) {}');
      return sb.toString();
    }

    sb
      ..writeln('/// The consent categories `dartvel.analytics.consent` declares.')
      ..writeln('///')
      ..writeln('/// An event names its category through one of these rather than a')
      ..writeln('/// string, so a misspelt category is a compile error instead of a')
      ..writeln('/// second category that is denied for ever.')
      ..writeln('abstract final class ConsentCategories {');
    for (final DVConsentDeclaration d in settings.consent.categories) {
      final String name = d.category.name;
      sb.writeln('  static const DVConsentCategory $name = '
          'DVConsentCategory(${_literal(name)});');
    }
    sb
      ..writeln('}')
      ..writeln()
      ..writeln('/// `dartvel.analytics` from pubspec.yaml, as read and checked when')
      ..writeln('/// this file was generated.')
      ..writeln('final DVAnalyticsSettings? dartvelAnalyticsSettings = DVAnalyticsSettings(')
      ..writeln('  consent: DVConsentPolicy(')
      ..writeln('    version: ${_literal(settings.consent.version)},')
      ..writeln('    categories: const <DVConsentDeclaration>[');
    for (final DVConsentDeclaration d in settings.consent.categories) {
      final List<String> args = <String>[
        'ConsentCategories.${d.category.name}',
        if (d.required) 'required: true',
        if (!d.required) 'defaultGranted: ${d.defaultGranted}',
        if (d.tracking) 'tracking: true',
      ];
      sb.writeln('      DVConsentDeclaration(${args.join(', ')}),');
    }
    sb.writeln('    ],');
    // The banner's words, as `dartvel.analytics.consent.banner` gave them.
    final DVConsentBannerText banner = settings.consent.banner;
    const DVConsentBannerText defaults = DVConsentBannerText();
    final List<String> words = <String>[
      if (banner.title != defaults.title) 'title: ${_literal(banner.title)}',
      if (banner.body != null) 'body: ${_literal(banner.body!)}',
      if (banner.privacyUrl != null)
        'privacyUrl: ${_literal(banner.privacyUrl!)}',
      if (banner.privacyLabel != defaults.privacyLabel)
        'privacyLabel: ${_literal(banner.privacyLabel)}',
      if (banner.acceptLabel != defaults.acceptLabel)
        'acceptLabel: ${_literal(banner.acceptLabel)}',
      if (banner.rejectLabel != defaults.rejectLabel)
        'rejectLabel: ${_literal(banner.rejectLabel)}',
      if (banner.settingsLabel != defaults.settingsLabel)
        'settingsLabel: ${_literal(banner.settingsLabel)}',
    ];
    if (settings.consent.domain case final String domain) {
      sb.writeln('    domain: ${_literal(domain)},');
    }
    if (words.isNotEmpty) {
      sb
        ..writeln('    banner: DVConsentBannerText(')
        ..writeln(words.map((String w) => '      $w,').join('\n'))
        ..writeln('    ),');
    }
    sb.writeln('  ),');
    if (settings.flagExposureCategory != null) {
      sb.writeln('  flagExposureCategory: '
          'ConsentCategories.${settings.flagExposureCategory!.name},');
    }
    if (settings.interactions case final DVInteractionSettings interactions) {
      sb.writeln('  interactions: ${interactions.toSource()},');
    }
    sb
      ..writeln('  sessionCap: ${settings.sessionCap},')
      ..writeln(');')
      ..writeln()
      ..writeln('/// Starts `DV.Analytics` over the database [database] opens.')
      ..writeln('///')
      ..writeln('/// Called by the generated client runtime, over the device\'s own')
      ..writeln('/// database, and by the generated server over the application\'s.')
      ..writeln('/// Returns at once; an event tracked before the stored consent has')
      ..writeln('/// been read waits for it rather than being judged against the')
      ..writeln('/// declared defaults.')
      ..writeln('void configureDartvelAnalytics({')
      ..writeln('  required FutureOr<DVDatabaseAdapter> Function() database,')
      ..writeln('}) {')
      ..writeln('  DVAnalyticsRuntime.start(')
      ..writeln('    settings: dartvelAnalyticsSettings!,')
      ..writeln('    database: database,')
      ..writeln('  );')
      ..writeln('}')
      ..writeln()
      ..writeln('/// Starts first-party interaction analytics in a client, posting to')
      ..writeln("/// the application's own backend at [DVInteractionIngest.path].");
    if (settings.interactions == null) {
      sb
        ..writeln('/// `dartvel.analytics.interactions` is not declared, so nothing.')
        ..writeln('void startDartvelInteractions({required Uri Function(String path) api}) {}');
    } else {
      sb
        ..writeln('void startDartvelInteractions({required Uri Function(String path) api}) {')
        ..writeln('  DVInteractions.start(')
        ..writeln('    settings: dartvelAnalyticsSettings!.interactions!,')
        ..writeln('    endpoint: () => api(DVInteractionIngest.path),')
        ..writeln('  );')
        ..writeln('}');
    }
    return sb.toString();
  }

  static const Set<String> _reserved = <String>{
    'abstract', 'as', 'assert', 'async', 'await', 'base', 'break', 'case',
    'catch', 'class', 'const', 'continue', 'covariant', 'default', 'deferred',
    'do', 'dynamic', 'else', 'enum', 'export', 'extends', 'extension',
    'external', 'factory', 'false', 'final', 'finally', 'for', 'function',
    'get', 'hide', 'if', 'implements', 'import', 'in', 'interface', 'is',
    'late', 'library', 'mixin', 'new', 'null', 'of', 'on', 'operator', 'part',
    'required', 'rethrow', 'return', 'sealed', 'set', 'show', 'static',
    'super', 'switch', 'sync', 'this', 'throw', 'true', 'try', 'type',
    'typedef', 'var', 'void', 'when', 'while', 'with', 'yield',
  };
}
