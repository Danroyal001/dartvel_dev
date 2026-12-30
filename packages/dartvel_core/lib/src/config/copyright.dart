/// `dartvel.copyright` in pubspec.yaml, and `DartvelConfig.copyright`: the
/// footer's copyright line and where it links.
///
/// ```yaml
/// dartvel:
///   copyright:
///     holder: Acme Ltd                      # default: the app's name
///     url: https://acme.example/apps        # default: the app's home page, /
///     label: "Acme Ltd: more apps"          # the link's name and tooltip
/// ```
///
/// The generated `DartvelConfig` constants carry it into the app, where
/// `DVCopyrightLink` draws "© <year> <holder>" as a real link.
library dartvel_core.config.copyright;

/// `dartvel.copyright`.
final class DVCopyrightConfig {
  const DVCopyrightConfig({this.holder, this.url, this.label});

  /// The key under `dartvel:`.
  static const String key = 'copyright';

  /// Who holds the copyright. Null: the app's own name.
  final String? holder;

  /// Where the line links: a web address or a page of the app. Null: `/`.
  final String? url;

  /// The link's name, read by a screen reader and shown as its tooltip.
  /// Null: the words it shows.
  final String? label;

  bool get isDefault => holder == null && url == null && label == null;

  /// [holder], or [appName] when none was set.
  String holderOr(String appName) => holder ?? appName;

  /// Where the line links.
  String get href => url ?? '/';

  /// "© [year] holder".
  String line(int year, {required String appName}) => '© $year ${holderOr(appName)}';

  static const List<String> _settings = <String>['holder', 'url', 'label'];

  /// Reads the `dartvel.copyright` value: null or a map. Throws an
  /// [ArgumentError] naming the setting for anything it cannot honour.
  factory DVCopyrightConfig.read(Object? value) {
    if (value == null) return const DVCopyrightConfig();
    if (value is! Map) {
      throw ArgumentError.value(value, 'dartvel.copyright', 'must be a map (holder, url, label)');
    }
    for (final Object? name in value.keys) {
      if (!_settings.contains(name)) {
        throw ArgumentError.value(name, 'dartvel.copyright', 'has no setting "$name" (holder, url, label)');
      }
    }
    String? text(String name) {
      final Object? written = value[name];
      if (written == null) return null;
      if (written is! String || written.trim().isEmpty) {
        throw ArgumentError.value(written, 'dartvel.copyright.$name', 'must be text');
      }
      return written.trim();
    }

    final String? url = text('url');
    if (url != null) {
      final Uri? parsed = Uri.tryParse(url);
      final bool web = parsed != null &&
          (parsed.scheme == 'https' || parsed.scheme == 'http') &&
          parsed.host.isNotEmpty;
      final bool page = url.startsWith('/') && !url.startsWith('//');
      if (!web && !page) {
        throw ArgumentError.value(url, 'dartvel.copyright.url',
            'must be a web address (https://...) or a page of the app (/...)');
      }
    }
    return DVCopyrightConfig(holder: text('holder'), url: url, label: text('label'));
  }

  /// The `dartvel.copyright` map, with defaults left out.
  Map<String, Object?> toPubspec() => <String, Object?>{
        if (holder != null) 'holder': holder,
        if (url != null) 'url': url,
        if (label != null) 'label': label,
      };

  @override
  bool operator ==(Object other) =>
      other is DVCopyrightConfig && other.holder == holder && other.url == url && other.label == label;

  @override
  int get hashCode => Object.hash(holder, url, label);
}
