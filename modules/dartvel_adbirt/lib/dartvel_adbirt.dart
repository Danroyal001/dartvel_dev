/// Adbirt ads in a Dartvel application, through the SigmaDev SSP.
///
/// Mounted in `pubspec.yaml` and reached as `DV.Modules.adbirt`:
///
/// ```yaml
/// dartvel:
///   modules:
///     adbirt:
///       package: dartvel_adbirt
///       config:
///         app: wahala
/// ```
///
/// A page places a slot (`package:dartvel_adbirt/widgets.dart`):
///
/// ```dart
/// AdbirtSlot(slot: 'home-banner', size: '320x50')
/// ```
///
/// and a paying member turns ads off, for every ad source the app has:
///
/// ```dart
/// DV.Modules.adbirt.adsOff = true;
/// ```
///
/// The server and the client both load this library, so it imports no
/// Flutter. See the package's README for what is sent where.
library;

import 'package:dartvel_core/dartvel.dart';

import 'src/config.dart';
import 'src/runtime.dart';

export 'src/config.dart';
export 'src/protocol.dart';
export 'src/runtime.dart';

/// `dartvel.module.start`, in the client and the server: reads the mount's
/// `config:` (or the settings saved in Studio). Settings that cannot be read
/// are reported and leave the module unconfigured, which is to say asking
/// for nothing: a mistake in a pubspec must not stop an application.
void startAdbirt(DVModule module) {
  final AdbirtRuntime runtime = AdbirtRuntime.instance;
  runtime.switchedOff = DVOffSwitches.current.moduleOff(module.id);
  final Object? mounted = module.config['config'];
  final Map<String, Object?> settings = <String, Object?>{
    if (mounted is Map)
      for (final MapEntry<Object?, Object?> entry in mounted.entries) '${entry.key}': entry.value
    else ...<String, Object?>{
      if ((module.settings.get<String>('app') ?? '').isNotEmpty) 'app': module.settings.get<String>('app'),
    },
  };
  try {
    runtime.config = AdbirtConfig.fromModuleConfig(settings);
  } on ArgumentError catch (error) {
    const DVLog().error('${error.message}', tag: 'adbirt');
  }
}

/// `DV.Modules.adbirt`.
final class Adbirt {
  const Adbirt();

  AdbirtRuntime get _runtime => AdbirtRuntime.instance;

  /// Whether an app id is configured. Without one no slot asks for an ad.
  bool get isConfigured => _runtime.config.isConfigured;

  /// The settings in use.
  AdbirtConfig get config => _runtime.config;

  /// Sets the module up in code instead of, or on top of, the mount's
  /// `config:`. The same settings either way.
  void configure(AdbirtConfig config) => _runtime.config = config;

  /// Whether ads are off: the framework's one switch ([DVAdsOff]), so it
  /// turns off Google's ads too (`DV.Ads.adsOff` is the same value). Turn
  /// it on for a paying member; it is kept on the device, and no slot asks
  /// anyone for an ad while it is on.
  bool get adsOff => DVAdsOff.value;

  set adsOff(bool off) => DVAdsOff.value = off;
}
