/// The Adbirt module's settings: the mount's `config:` in `pubspec.yaml`,
/// or the same value in code. Imports no Flutter.
library;

/// The SigmaDev SSP, which every slot asks. Fixed, so the build can read
/// the one host the module reaches besides Adbirt's.
const String adbirtSspBase = 'https://ssp.sigmadev.digital';

/// Where Adbirt serves direct-publisher ads.
const String adbirtServeBase = 'https://dsp.adbirt.com';

/// `dartvel.modules.adbirt.config`:
///
/// ```yaml
/// dartvel:
///   modules:
///     adbirt:
///       package: dartvel_adbirt
///       grant:
///         egress: [ssp.sigmadev.digital, dsp.adbirt.com]
///       config:
///         app: wahala
/// ```
///
/// Compiled into the client, so never a secret: the SSP knows an app by its
/// public id.
final class AdbirtConfig {
  const AdbirtConfig({this.app = ''});

  /// The app's id on the SSP dashboard, such as `wahala`. No ad is asked
  /// for without one.
  final String app;

  /// Whether an ad can be asked for.
  bool get isConfigured => app.isNotEmpty;

  static final RegExp _appId = RegExp(r'^[a-z0-9][a-z0-9-]{0,62}$');

  /// Reads the mount's `config:`. Throws [ArgumentError] naming the key for
  /// anything it does not understand: a setting that was skipped instead
  /// would be an ad the application believes it placed.
  factory AdbirtConfig.fromModuleConfig(Map<String, Object?> config) {
    for (final String key in config.keys) {
      if (key != 'app') {
        throw ArgumentError('dartvel.modules.adbirt.config.$key is not a setting; '
            'it takes app (the SSP is always $adbirtSspBase)');
      }
    }
    final Object app = config['app'] ?? '';
    if (app is! String || (app.isNotEmpty && !_appId.hasMatch(app))) {
      throw ArgumentError('dartvel.modules.adbirt.config.app must be the app id '
          'from the SSP dashboard: lowercase letters, digits and dashes, such as '
          '"wahala", not "$app"');
    }
    return AdbirtConfig(app: app);
  }

  /// The same settings as the mount's `config:` holds them; read back by
  /// [AdbirtConfig.fromModuleConfig] unchanged.
  Map<String, Object?> toModuleConfig() => <String, Object?>{'app': app};

  @override
  bool operator ==(Object other) => other is AdbirtConfig && other.app == app;

  @override
  int get hashCode => app.hashCode;
}
