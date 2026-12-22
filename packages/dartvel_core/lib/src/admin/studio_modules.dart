/// What Studio's Modules screen shows and may change: every registered
/// module with its state, and the permission to switch, remove and set it up.
///
/// Read from the registry the running server holds, which is the one place
/// that knows whether a module is on: the build's graph says what was
/// mounted, not what an operator has done with it since. The API answers
/// this list and the server-rendered document is written from it, so the
/// page and the app say the same thing.
library;

import '../modules/module_state.dart';
import '../modules/modules.dart';

/// The permission to enable, disable or remove a module and to change its
/// settings.
///
/// The framework's answer is the application's owner, the same rule as
/// editing the HTML every page carries: switching a module off takes its
/// pages down for every reader, and removing one deletes its data. An
/// application names its own with
/// `DV.Auth.authorization.registerAction(dvStudioManageModulesAction, ...)`;
/// the caller it is handed is the Studio account's user id.
const String dvStudioManageModulesAction = 'Studio.manageModules';

/// One declared setting with its current value, as Studio draws its field.
Map<String, Object?> dvStudioModuleSettingJson(
        DVModule module, DVModuleSetting setting) =>
    <String, Object?>{
      'key': setting.key,
      'type': setting.type.name,
      'label': setting.label,
      'help': setting.help,
      'options': setting.options,
      'default': setting.defaultValue,
      'value': module.settings.get<Object?>(setting.key),
    };

/// [module] as the Modules screen reads it.
Map<String, Object?> dvStudioModuleJson(
        DVModule module, DVModuleRegistry registry) =>
    <String, Object?>{
      'id': module.id,
      'name': module.name,
      'description': module.description,
      'version': module.version,
      'mount': module.mountPath,
      'enabled': module.enabled,
      'installed': module.installed,
      'required': module.isRequired,
      'dependsOn': module.dependsOn,
      'dependents': registry.dependentsOf(module.id),
      'ownedData': module.ownedData,
      'failure': module.failure,
      'lifecycle': module.lifecycle.value.name,
      'settings': <Map<String, Object?>>[
        for (final DVModuleSetting setting in module.settings.fields)
          dvStudioModuleSettingJson(module, setting),
      ],
    };

/// Every module [registry] holds, in registration order.
List<Map<String, Object?>> dvStudioModulesState(DVModuleRegistry registry) =>
    <Map<String, Object?>>[
      for (final DVModule module in registry.all)
        dvStudioModuleJson(module, registry),
    ];

/// The state of a module in the words its card and its row use: `On`,
/// `Off`, `Not installed` or `Failed`.
String dvStudioModuleStateLabel(Map<String, Object?> module) {
  if (module['failure'] != null) return 'Failed';
  if (module['installed'] == false) return 'Not installed';
  return module['enabled'] == true ? 'On' : 'Off';
}
