/// The modules an application mounts, and how to add one.
///
/// A module is a whole Dartvel application mounted inside another, and Studio
/// had no section for them: a module's pages showed up in the Site map with
/// no way to learn which module they came from, where it was mounted, or that
/// a declared module had failed to mount at all.
///
/// Read from the project graph the build writes beside Studio, which is the
/// one place a running server knows this from. A module that failed to mount
/// is in that file on purpose, so it is in this section too.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../dartvel_flutter.dart';
import '../accessibility/reduced_motion.dart';

/// One module, as the graph records it.
class DVStudioModule {
  const DVStudioModule({
    required this.id,
    required this.package,
    required this.mount,
    required this.source,
    required this.deployment,
    required this.mounted,
    required this.pages,
    required this.data,
    this.version,
    this.location,
    this.fromPackage = false,
    this.problems = const <String>[],
  });

  final String id;
  final String package;
  final String mount;
  final String source;
  final String deployment;

  /// Whether the build could honour the declaration.
  final bool mounted;
  final int pages;
  final String data;
  final String? version;
  final String? location;
  final bool fromPackage;
  final List<String> problems;

  /// One from a `graph.json` entry. Unknown keys are ignored, so a graph
  /// written by a newer build opens here instead of failing.
  factory DVStudioModule.fromJson(Map<String, Object?> json) => DVStudioModule(
        id: '${json['id'] ?? ''}',
        package: '${json['package'] ?? ''}',
        mount: '${json['mount'] ?? '/'}',
        source: '${json['source'] ?? ''}',
        deployment: '${json['deployment'] ?? 'embedded'}',
        mounted: json['mounted'] != false,
        pages: json['pages'] is int ? json['pages']! as int : 0,
        data: '${json['data'] ?? 'shared'}',
        version: json['version'] as String?,
        location: json['location'] as String?,
        fromPackage: json['fromPackage'] == true,
        problems: <String>[
          for (final Object? problem
              in (json['problems'] as List?) ?? const <Object?>[])
            '$problem',
        ],
      );

  /// What the deployment means in the words a site owner reads.
  String get deploymentLabel => switch (deployment) {
        'federated' => 'Runs elsewhere',
        'splitBackend' || 'split-backend' => 'Its own backend',
        _ => 'In this app',
      };

  /// What the data mode means in those words.
  String get dataLabel => switch (data) {
        'schema-isolated' || 'schemaIsolated' => 'Its own tables',
        'database-isolated' || 'databaseIsolated' => 'Its own database',
        'remote' => 'Its own deployment',
        _ => "This app's tables",
      };
}

/// One declared setting of a module, with its current value.
class DVStudioModuleSettingField {
  const DVStudioModuleSettingField({
    required this.key,
    required this.type,
    required this.label,
    this.help,
    this.options = const <String>[],
    this.defaultValue,
    this.value,
  });

  factory DVStudioModuleSettingField.fromJson(Map<String, Object?> json) =>
      DVStudioModuleSettingField(
        key: '${json['key'] ?? ''}',
        type: '${json['type'] ?? 'string'}',
        label: '${json['label'] ?? json['key'] ?? ''}',
        help: json['help'] as String?,
        options: <String>[
          for (final Object? option
              in (json['options'] as List?) ?? const <Object?>[])
            '$option',
        ],
        defaultValue: json['default'],
        value: json['value'],
      );

  final String key;

  /// `string`, `int`, `double`, `bool` or `choice`.
  final String type;
  final String label;
  final String? help;

  /// The values a `choice` may take.
  final List<String> options;
  final Object? defaultValue;
  final Object? value;
}

/// A module as the running server holds it: whether it is on, what it needs,
/// what it owns and how it is set up.
///
/// The graph says what a build mounted; this says what an operator has done
/// with it since, which only the running server knows.
class DVStudioModuleState {
  const DVStudioModuleState({
    required this.id,
    required this.name,
    this.description,
    this.version,
    this.mount,
    this.enabled = true,
    this.installed = true,
    this.required = false,
    this.dependsOn = const <String>[],
    this.dependents = const <String>[],
    this.ownedData = const <String>[],
    this.failure,
    this.lifecycle,
    this.settings = const <DVStudioModuleSettingField>[],
  });

  factory DVStudioModuleState.fromJson(Map<String, Object?> json) {
    List<String> strings(String key) => <String>[
          for (final Object? value in (json[key] as List?) ?? const <Object?>[])
            '$value',
        ];
    return DVStudioModuleState(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? json['id'] ?? ''}',
      description: json['description'] as String?,
      version: json['version'] as String?,
      mount: json['mount'] as String?,
      enabled: json['enabled'] == true,
      installed: json['installed'] != false,
      required: json['required'] == true,
      dependsOn: strings('dependsOn'),
      dependents: strings('dependents'),
      ownedData: strings('ownedData'),
      failure: json['failure'] as String?,
      lifecycle: json['lifecycle'] as String?,
      settings: <DVStudioModuleSettingField>[
        for (final Object? field
            in (json['settings'] as List?) ?? const <Object?>[])
          if (field is Map)
            DVStudioModuleSettingField.fromJson(field.cast<String, Object?>()),
      ],
    );
  }

  final String id;
  final String name;
  final String? description;
  final String? version;
  final String? mount;
  final bool enabled;
  final bool installed;

  /// Declared `required`: the application cannot run without it, so it can be
  /// neither switched off nor removed.
  final bool required;
  final List<String> dependsOn;
  final List<String> dependents;

  /// The data an uninstall deletes, by name.
  final List<String> ownedData;

  /// Why the last switch failed, when a hook threw.
  final String? failure;
  final String? lifecycle;
  final List<DVStudioModuleSettingField> settings;

  /// The state in the words the card uses.
  String get stateLabel => failure != null
      ? 'Failed'
      : !installed
          ? 'Not installed'
          : enabled
              ? 'On'
              : 'Off';

  Color get stateTone => failure != null
      ? DVStudioStyle.danger
      : enabled
          ? DVStudioStyle.success
          : DVStudioStyle.muted;
}

/// Studio's Modules section: every module with an On/Off switch, a Remove
/// that says what it deletes, and its settings at its own address -- what a
/// WordPress admin does with plugins, for a Dartvel app's modules.
class DVStudioModulesSection extends StatefulWidget {
  const DVStudioModulesSection({
    super.key,
    required this.manifest,
    this.client,
    this.module,
    this.onSelect,
  });

  /// The project graph the build wrote beside Studio.
  final Future<Map<String, Object?>> Function() manifest;

  /// The server's own calls: each module's state, switching it, removing it
  /// and saving its settings. Null shows what the build mounted and nothing
  /// to change.
  final DVStudioClient? client;

  /// The module the address names: its card is marked and its settings are
  /// open.
  final String? module;

  /// Called with the module a person chose, so the address can follow.
  final void Function(String id)? onSelect;

  @override
  State<DVStudioModulesSection> createState() => _DVStudioModulesSectionState();
}

class _DVStudioModulesSectionState extends State<DVStudioModulesSection> {
  List<DVStudioModule>? _modules;
  Map<String, DVStudioModuleState>? _states;
  bool _canEdit = false;
  String? _error;

  /// The registry's reason, per module, for the last change it refused.
  final Map<String, String> _refusals = <String, String>{};

  /// The modules with a change on its way to the server.
  final Set<String> _busy = <String>{};

  /// Whether the panel that says how to add one is open.
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    List<DVStudioModule>? modules;
    Object? failure;
    try {
      final Map<String, Object?> graph = await widget.manifest();
      modules = <DVStudioModule>[
        for (final Object? entry
            in (graph['modules'] as List?) ?? const <Object?>[])
          if (entry is Map) DVStudioModule.fromJson(entry.cast<String, Object?>()),
      ];
    } on Object catch (error) {
      failure = error;
    }
    // The state is the running server's, and a server from before modules
    // could be switched answers no such endpoint: the section then shows
    // what the build mounted, as it did, rather than nothing.
    ({List<DVStudioModuleState> modules, bool canEdit})? states;
    final DVStudioClient? client = widget.client;
    if (client != null) {
      try {
        states = await client.moduleStates();
      } on Object {
        states = null;
      }
    }
    if (!mounted) return;
    setState(() {
      if (modules == null && states == null) {
        _error = '$failure';
        return;
      }
      _modules = modules ?? const <DVStudioModule>[];
      _states = states == null
          ? null
          : <String, DVStudioModuleState>{
              for (final DVStudioModuleState state in states.modules)
                state.id: state,
            };
      _canEdit = states?.canEdit ?? false;
      _error = null;
    });
  }

  /// Every module, in the order the build declared them, then any the server
  /// holds that the graph does not name.
  List<String> get _ids => <String>[
        for (final DVStudioModule module in _modules ?? const <DVStudioModule>[])
          module.id,
        for (final String id in (_states ?? const <String, DVStudioModuleState>{}).keys)
          if (!(_modules ?? const <DVStudioModule>[])
              .any((DVStudioModule module) => module.id == id))
            id,
      ];

  Future<void> _change(
    DVStudioModuleState module,
    Future<DVStudioModuleState> Function(DVStudioClient client) change,
  ) async {
    final DVStudioClient? client = widget.client;
    if (client == null) return;
    setState(() {
      _busy.add(module.id);
      _refusals.remove(module.id);
    });
    try {
      final DVStudioModuleState next = await change(client);
      if (mounted) setState(() => _states?[module.id] = next);
      // The app this Studio is part of mirrors its server's module state;
      // read it again so its menus and routes follow the change.
      unawaited(DV.Modules.refresh());
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _refusals[module.id] = error.message);
    } on Object catch (error) {
      if (mounted) setState(() => _refusals[module.id] = '$error');
    } finally {
      if (mounted) setState(() => _busy.remove(module.id));
    }
  }

  Future<void> _toggle(DVStudioModuleState module) => _change(
        module,
        (DVStudioClient client) => module.enabled
            ? client.disableModule(module.id)
            : client.enableModule(module.id),
      );

  Future<void> _remove(DVStudioModuleState module) async {
    final bool? sure = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialog) => _DVStudioModuleRemoveDialog(
        module: module,
        onAnswer: (bool answer) => Navigator.of(dialog).pop(answer),
      ),
    );
    if (sure != true) return;
    await _change(
        module, (DVStudioClient client) => client.uninstallModule(module.id));
  }

  @override
  Widget build(BuildContext context) {
    final List<DVStudioModule>? modules = _modules;
    final List<String> ids = modules == null ? const <String>[] : _ids;
    return Column(
      crossAxisAlignment: .stretch,
      children: <Widget>[
        DVStudioStyle.panelHeader(
          title: 'Modules',
          subtitle: modules == null
              ? null
              : _states == null
                  ? '${ids.length} declared in this app'
                  : '${ids.length} in this app, '
                      '${_states!.values.where((DVStudioModuleState s) => s.enabled).length} on',
          actions: <Widget>[
            DVStudioIconButton(
              key: const ValueKey<String>('dv-studio-module-add'),
              icon: Icons.add,
              tooltip: 'Add a module',
              onTap: () => setState(() => _adding = !_adding),
            ),
            DVStudioIconButton(
              key: const ValueKey<String>('dv-studio-modules-refresh'),
              icon: Icons.refresh,
              tooltip: 'Refresh',
              onTap: () => unawaited(_load()),
            ),
          ],
        ),
        Expanded(
          child: modules == null
              ? (_error == null
                  ? DVStudioStyle.placeholder('Loading modules…')
                  : DVStudioStyle.emptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'The server did not answer',
                      message: '$_error',
                    ))
              : SingleChildScrollView(
                  padding: const .all(DVStudioStyle.space5),
                  child: Column(
                    crossAxisAlignment: .stretch,
                    children: <Widget>[
                      if (_adding) ...<Widget>[
                        const _DVStudioModuleImport(),
                        const SizedBox(height: DVStudioStyle.space5),
                      ],
                      if (ids.isEmpty)
                        _empty()
                      else
                        ...<Widget>[
                          for (final String id in ids) ...<Widget>[
                            _card(id),
                            const SizedBox(height: DVStudioStyle.space3),
                          ],
                        ],
                      const SizedBox(height: DVStudioStyle.space5),
                      const _DVStudioModuleMarketplace(),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _card(String id) {
    final DVStudioModule? built = _modules
        ?.where((DVStudioModule module) => module.id == id)
        .firstOrNull;
    final DVStudioModuleState? state = _states?[id];
    final bool selected = widget.module == id;
    return _DVStudioModuleCard(
      key: ValueKey<String>('dv-studio-module-$id'),
      id: id,
      module: built,
      state: state,
      canEdit: _canEdit && !_busy.contains(id),
      refusal: _refusals[id],
      // The module the address names, so a link to one says which one it is
      // rather than showing a list and leaving the reader to find it.
      selected: selected,
      onSelect:
          widget.onSelect == null ? null : () => widget.onSelect!(id),
      onToggle: state == null ? null : () => unawaited(_toggle(state)),
      onRemove: state == null ? null : () => unawaited(_remove(state)),
      settings: selected && state != null && state.settings.isNotEmpty
          ? _DVStudioModuleSettingsForm(
              key: ValueKey<String>('dv-studio-module-settings-form-$id'),
              module: state,
              canEdit: _canEdit,
              save: (Map<String, Object?> values) async {
                final DVStudioModuleState next =
                    await widget.client!.saveModuleSettings(id, values);
                if (mounted) setState(() => _states?[id] = next);
                return next;
              },
            )
          : null,
    );
  }

  Widget _empty() => DVStudioStyle.card(
        child: Column(
          crossAxisAlignment: .start,
          mainAxisSize: .min,
          children: <Widget>[
            DVStudioStyle.heading('No modules in this app yet'),
            const SizedBox(height: DVStudioStyle.space2),
            DVStudioStyle.body(
              'A module is a whole Dartvel app with its own pages, data and '
              'backend. Mount one at a path and this app serves all of it: '
              'a shop under /store, a help centre under /help, the same '
              'checkout in three products. Add opens the declaration to '
              'paste into your pubspec.',
            ),
          ],
        ),
      );
}

/// One module's card: what the build mounted, whether it is on, and what
/// may be done with it.
class _DVStudioModuleCard extends StatelessWidget {
  const _DVStudioModuleCard({
    super.key,
    required this.id,
    this.module,
    this.state,
    this.canEdit = false,
    this.refusal,
    this.selected = false,
    this.onSelect,
    this.onToggle,
    this.onRemove,
    this.settings,
  });

  final String id;

  /// What the build's graph says, or null for a module only the server
  /// names.
  final DVStudioModule? module;

  /// What the running server says, or null where it does not say.
  final DVStudioModuleState? state;

  /// Whether this caller may change it, and no change is on its way.
  final bool canEdit;

  /// The registry's reason for the last change it refused.
  final String? refusal;

  /// Whether this is the module the address names. Marked rather than
  /// reordered: reordering would move every card under the reader, and a
  /// highlight answers the question the address was asked.
  final bool selected;
  final VoidCallback? onSelect;
  final VoidCallback? onToggle;
  final VoidCallback? onRemove;

  /// The settings form, when this module's settings are open.
  final Widget? settings;

  @override
  Widget build(BuildContext context) {
    final DVStudioModule? built = module;
    final DVStudioModuleState? live = state;
    final String name = live?.name ?? id;
    final Widget card = DVStudioStyle.card(
      selected: selected,
      child: Column(
        crossAxisAlignment: .start,
        mainAxisSize: .min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: DVStudioStyle.heading(name)),
              if (live != null && live.required) ...<Widget>[
                DVStudioStyle.badge('Required', tone: DVStudioStyle.muted),
                const SizedBox(width: DVStudioStyle.space2),
              ],
              if (built != null && !built.mounted)
                DVStudioStyle.badge('Not mounted', tone: DVStudioStyle.danger)
              else if (live != null)
                DVStudioStyle.badge(live.stateLabel, tone: live.stateTone)
              else if (built != null)
                DVStudioStyle.badge(built.deploymentLabel),
            ],
          ),
          if (live?.description != null) ...<Widget>[
            const SizedBox(height: DVStudioStyle.space1),
            DVStudioStyle.body(live!.description!, color: DVStudioStyle.muted),
          ],
          const SizedBox(height: DVStudioStyle.space2),
          DVBox.wrapLine(<Widget>[
            if (built != null) ...<Widget>[
              _fact('Served at', built.mount),
              _fact(built.fromPackage ? 'Package' : 'From', built.source),
            ] else if (live?.mount != null)
              _fact('Served at', live!.mount!),
            if ((built?.version ?? live?.version) != null)
              _fact('Version', (built?.version ?? live?.version)!),
            if (built != null) ...<Widget>[
              _fact('Pages', '${built.pages}'),
              _fact('Data', built.dataLabel),
              if (built.location != null) _fact('Answers from', built.location!),
            ],
            if (live != null && live.dependsOn.isNotEmpty)
              _fact('Needs', live.dependsOn.join(', ')),
            if (live != null && live.dependents.isNotEmpty)
              _fact('Needed by', live.dependents.join(', ')),
          ], spacing: DVStudioStyle.space5),
          if (built != null && built.problems.isNotEmpty) ...<Widget>[
            const SizedBox(height: DVStudioStyle.space3),
            for (final String problem in built.problems)
              DVStudioStyle.banner(
                tone: DVStudioStyle.danger,
                icon: Icons.error_outline,
                child: DVText(problem).modifier(const DVModifier().fontSize(13)),
              ),
          ],
          if (live?.failure != null) ...<Widget>[
            const SizedBox(height: DVStudioStyle.space3),
            DVStudioStyle.banner(
              tone: DVStudioStyle.danger,
              icon: Icons.error_outline,
              child: DVText('It could not be switched on: ${live!.failure}')
                  .modifier(const DVModifier().fontSize(13)),
            ),
          ],
          if (refusal != null) ...<Widget>[
            const SizedBox(height: DVStudioStyle.space3),
            Semantics(
              liveRegion: true,
              child: DVStudioStyle.banner(
                tone: DVStudioStyle.warning,
                icon: Icons.block,
                child: DVText(refusal!).modifier(const DVModifier().fontSize(13)),
              ),
            ),
          ],
          if (live != null) ...<Widget>[
            const SizedBox(height: DVStudioStyle.space3),
            _actions(live),
          ],
          if (settings != null) ...<Widget>[
            const SizedBox(height: DVStudioStyle.space4),
            const Divider(height: 1, color: DVStudioStyle.line),
            const SizedBox(height: DVStudioStyle.space4),
            settings!,
          ],
        ],
      ),
    );
    // With the server's state the card holds its own controls, and a card
    // that was itself one button would hide them from a screen reader: the
    // Settings control is what opens it then.
    if (live != null || onSelect == null) {
      return Semantics(
        identifier: id,
        selected: selected,
        container: true,
        child: card,
      );
    }
    return Semantics(
      identifier: id,
      button: true,
      selected: selected,
      onTap: onSelect,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: .opaque,
          onTap: onSelect,
          child: card,
        ),
      ),
    );
  }

  Widget _actions(DVStudioModuleState live) {
    final bool switchable = canEdit && !live.required && onToggle != null;
    final String switchTip = live.required
        ? '${live.name} is required by this app, so it stays on'
        : !canEdit
            ? 'Only the app\'s owner may switch modules'
            : live.enabled
                ? 'Turn ${live.name} off: its pages and menus go away, its data stays'
                : 'Turn ${live.name} on';
    return DVBox.wrapLine(<Widget>[
      DVStudioStyle.tooltip(
        switchTip,
        DVStudioSwitch(
          key: ValueKey<String>('dv-studio-module-switch-$id'),
          label: '${live.name} enabled',
          on: live.enabled,
          onTap: switchable ? onToggle : null,
          builder: _track,
        ),
      ),
      if (live.settings.isNotEmpty && onSelect != null)
        DVStudioControl(
          key: ValueKey<String>('dv-studio-module-settings-$id'),
          label: 'Settings',
          icon: Icons.tune,
          enabled: true,
          onTap: onSelect,
        ),
      if (canEdit && !live.required && live.installed && onRemove != null)
        DVStudioControl(
          key: ValueKey<String>('dv-studio-module-remove-$id'),
          label: 'Remove',
          icon: Icons.delete_outline,
          enabled: true,
          onTap: onRemove,
        ),
    ], spacing: DVStudioStyle.space3);
  }

  Widget _fact(String label, String value) => Column(
        crossAxisAlignment: .start,
        mainAxisSize: .min,
        children: <Widget>[
          DVStudioStyle.caption(label),
          DVStudioStyle.body(value),
        ],
      );
}

/// The track and thumb every module switch is drawn with.
Widget _track(BuildContext context, bool on, Color track) => AnimatedContainer(
      duration: dvMotionDuration(context, const Duration(milliseconds: 120)),
      width: 36,
      height: 20,
      padding: const .all(2),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: track,
        borderRadius: .circular(99),
      ),
      child: Container(
        width: 16,
        height: 16,
        decoration: const BoxDecoration(
          color: Color(0xFFFFFFFF),
          shape: BoxShape.circle,
          boxShadow: DVStudioStyle.shadow,
        ),
      ),
    );

/// Asks before a module is removed, naming what goes with it.
///
/// Removing runs the module's uninstall and deletes every piece of data it
/// owns, which nothing brings back; a confirmation that only said "Are you
/// sure?" would leave the reader to guess what they were agreeing to.
class _DVStudioModuleRemoveDialog extends StatelessWidget {
  const _DVStudioModuleRemoveDialog({
    required this.module,
    required this.onAnswer,
  });

  final DVStudioModuleState module;
  final void Function(bool answer) onAnswer;

  @override
  Widget build(BuildContext context) {
    final String data = module.ownedData.isEmpty
        ? 'It keeps no data of its own. Its settings are forgotten.'
        : 'This deletes its data: ${module.ownedData.join(', ')}. Its settings '
            'are forgotten.';
    return AlertDialog(
      title: DVText('Remove ${module.name}?'),
      content: DVBox.list(<Widget>[
        DVStudioStyle.body(data),
        DVStudioStyle.body('This cannot be undone. Turning it on again later '
            'installs it fresh, with nothing in it.'),
      ], spacing: DVStudioStyle.space2, crossAlign: .start),
      actions: <Widget>[
        DVStudioControl(
          key: const ValueKey<String>('dv-studio-module-remove-cancel'),
          label: 'Keep it',
          enabled: true,
          onTap: () => onAnswer(false),
        ),
        DVStudioControl(
          key: const ValueKey<String>('dv-studio-module-remove-confirm'),
          label: 'Remove ${module.name} and its data',
          primary: true,
          enabled: true,
          onTap: () => onAnswer(true),
        ),
      ],
    );
  }
}

/// A module's settings, as a form made from what it declares: a text field
/// for a string, a number field for an int or a double, a switch for a bool
/// and a menu for a choice.
class _DVStudioModuleSettingsForm extends StatefulWidget {
  const _DVStudioModuleSettingsForm({
    super.key,
    required this.module,
    required this.canEdit,
    required this.save,
  });

  final DVStudioModuleState module;
  final bool canEdit;
  final Future<DVStudioModuleState> Function(Map<String, Object?> values) save;

  @override
  State<_DVStudioModuleSettingsForm> createState() =>
      _DVStudioModuleSettingsFormState();
}

class _DVStudioModuleSettingsFormState
    extends State<_DVStudioModuleSettingsForm> {
  /// What is typed into each text and number field.
  late final Map<String, String> _text = <String, String>{
    for (final DVStudioModuleSettingField field in widget.module.settings)
      if (_typed(field)) field.key: field.value == null ? '' : '${field.value}',
  };

  /// What each switch and menu is set to.
  late final Map<String, Object?> _picked = <String, Object?>{
    for (final DVStudioModuleSettingField field in widget.module.settings)
      if (!_typed(field)) field.key: field.value,
  };

  String? _problem;
  String? _notice;
  bool _busy = false;

  static bool _typed(DVStudioModuleSettingField field) =>
      field.type != 'bool' && field.type != 'choice';

  Future<void> _submit() async {
    final Map<String, Object?> values = <String, Object?>{};
    for (final DVStudioModuleSettingField field in widget.module.settings) {
      final String text = (_text[field.key] ?? '').trim();
      switch (field.type) {
        case 'int':
          final int? number = int.tryParse(text);
          if (number == null) {
            setState(() {
              _problem = '${field.label} has to be a whole number.';
              _notice = null;
            });
            return;
          }
          values[field.key] = number;
        case 'double':
          final double? number = double.tryParse(text);
          if (number == null) {
            setState(() {
              _problem = '${field.label} has to be a number.';
              _notice = null;
            });
            return;
          }
          values[field.key] = number;
        case 'bool':
        case 'choice':
          values[field.key] = _picked[field.key];
        default:
          values[field.key] = _text[field.key] ?? '';
      }
    }
    setState(() {
      _busy = true;
      _problem = null;
      _notice = null;
    });
    try {
      await widget.save(values);
      if (mounted) setState(() => _notice = 'Saved.');
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _problem = error.message);
    } on Object catch (error) {
      if (mounted) setState(() => _problem = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String id = widget.module.id;
    return DVBox.list(<Widget>[
      DVStudioStyle.heading('${widget.module.name} settings'),
      for (final DVStudioModuleSettingField field in widget.module.settings)
        DVBox.list(<Widget>[
          DVStudioStyle.caption(field.label),
          KeyedSubtree(
            key: ValueKey<String>('dv-studio-module-setting-$id-${field.key}'),
            child: _field(field),
          ),
          if (field.help != null)
            DVStudioStyle.body(field.help!, color: DVStudioStyle.muted),
        ], spacing: DVStudioStyle.space1, crossAlign: .start),
      if (_problem != null)
        Semantics(
          liveRegion: true,
          child: DVStudioStyle.banner(
            tone: DVStudioStyle.danger,
            icon: Icons.error_outline,
            child: DVText(_problem!).modifier(const DVModifier().fontSize(13)),
          ),
        ),
      if (_notice != null)
        Semantics(
          liveRegion: true,
          child: DVStudioStyle.body(_notice!, color: DVStudioStyle.success),
        ),
      DVStudioControl(
        key: ValueKey<String>('dv-studio-module-settings-save-$id'),
        label: _busy ? 'Saving…' : 'Save settings',
        icon: Icons.check,
        primary: true,
        enabled: widget.canEdit && !_busy,
        onTap: () => unawaited(_submit()),
      ),
    ], spacing: DVStudioStyle.space4, crossAlign: .start);
  }

  Widget _field(DVStudioModuleSettingField field) {
    switch (field.type) {
      case 'bool':
        final bool on = _picked[field.key] == true;
        return DVStudioStyle.tooltip(
          field.label,
          DVStudioSwitch(
            label: field.label,
            on: on,
            onTap: widget.canEdit
                ? () => setState(() => _picked[field.key] = !on)
                : null,
            builder: _track,
          ),
        );
      case 'choice':
        final Object? value = _picked[field.key];
        return Semantics(
          label: field.label,
          container: true,
          child: Builder(
            builder: (BuildContext context) => DVStudioControl(
              label: value == null ? 'Choose…' : '$value',
              icon: Icons.expand_more,
              enabled: widget.canEdit,
              onTap: () => unawaited(_choose(context, field)),
            ),
          ),
        );
      default:
        return SizedBox(
          width: 320,
          child: DVStudioTextInput(
            value: _text[field.key] ?? '',
            semanticLabel: field.label,
            placeholder: field.defaultValue == null || '${field.defaultValue}'.isEmpty
                ? null
                : 'Default: ${field.defaultValue}',
            onChanged: widget.canEdit
                ? (String value) => _text[field.key] = value
                : null,
          ),
        );
    }
  }

  Future<void> _choose(
      BuildContext context, DVStudioModuleSettingField field) async {
    final RenderObject? box = context.findRenderObject();
    final OverlayState? overlay = Overlay.maybeOf(context);
    final RenderObject? overlayBox = overlay?.context.findRenderObject();
    if (box is! RenderBox || overlayBox is! RenderBox) return;
    final Offset origin = box.localToGlobal(Offset.zero, ancestor: overlayBox);
    final String? picked = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        origin & box.size,
        Offset.zero & overlayBox.size,
      ),
      items: <PopupMenuItem<String>>[
        for (final String option in field.options)
          PopupMenuItem<String>(value: option, child: DVText(option)),
      ],
    );
    if (picked != null && mounted) setState(() => _picked[field.key] = picked);
  }
}


/// How to bring a module in from anywhere.
///
/// The declaration to paste, and not a form that writes it. A build reads
/// `pubspec.yaml`, that file is versioned, and a panel editing it behind your
/// back is a change with no diff and no review. Showing the three shapes is
/// what makes "from anywhere" concrete: a folder beside the project, a
/// package from pub, or a git repository.
class _DVStudioModuleImport extends StatelessWidget {
  const _DVStudioModuleImport();

  @override
  Widget build(BuildContext context) {
    return DVStudioStyle.card(
      child: Column(
        crossAxisAlignment: .start,
        mainAxisSize: .min,
        children: <Widget>[
          DVStudioStyle.heading('Add a module'),
          const SizedBox(height: DVStudioStyle.space2),
          DVStudioStyle.body(
            'Put one of these in your pubspec.yaml and run dartvel dev. The '
            'file is versioned, so Studio shows the declaration instead of '
            'writing it for you.',
          ),
          const SizedBox(height: DVStudioStyle.space4),
          _snippet('A folder beside this project', <String>[
            'dartvel:',
            '  modules:',
            '    notes:',
            '      source:',
            '        path: modules/notes',
            '      mount: /notes',
          ]),
          const SizedBox(height: DVStudioStyle.space3),
          _snippet('A package from pub.dev', <String>[
            'dartvel:',
            '  modules:',
            '    shop:',
            '      source:',
            '        package: acme_shop',
            '      mount: /store',
          ]),
          const SizedBox(height: DVStudioStyle.space3),
          _snippet('A git repository, anywhere', <String>[
            'dartvel:',
            '  modules:',
            '    help:',
            '      source:',
            '        git:',
            '          url: https://github.com/acme/help_module.git',
            '          ref: v2.1.0',
            '      mount: /help',
          ]),
        ],
      ),
    );
  }

  Widget _snippet(String label, List<String> lines) => Column(
        crossAxisAlignment: .start,
        mainAxisSize: .min,
        children: <Widget>[
          DVStudioStyle.caption(label),
          const SizedBox(height: DVStudioStyle.space1),
          DVBox(
            DVBox.list(<Widget>[
              for (final String line in lines)
                DVText(line).modifier(const DVModifier()
                    .fontSize(12)
                    .fontFamily('RobotoMono')
                    .color(DVStudioStyle.ink)),
            ], spacing: 1, crossAlign: .start),
            const DVModifier()
                .width(double.infinity)
                .padding(DVStudioStyle.space3)
                .backgroundColor(DVStudioStyle.canvas)
                .border(const Border.fromBorderSide(
                    BorderSide(color: DVStudioStyle.line)))
                .rounded(DVStudioStyle.radius),
          ),
        ],
      );
}

/// The marketplace, named and honestly marked.
///
/// It is the plugin shelf a Bubble or Webflow user expects, and it is not
/// running. A section that implied it was would send somebody looking for a
/// page that does not exist.
class _DVStudioModuleMarketplace extends StatelessWidget {
  const _DVStudioModuleMarketplace();

  @override
  Widget build(BuildContext context) {
    return DVStudioStyle.card(
      child: Column(
        crossAxisAlignment: .start,
        mainAxisSize: .min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: DVStudioStyle.heading('Marketplace')),
              DVStudioStyle.badge('Not open yet',
                  tone: DVStudioStyle.warning),
            ],
          ),
          const SizedBox(height: DVStudioStyle.space2),
          DVStudioStyle.body(
            'A public shelf of modules anyone can publish to and mount in one '
            'line: a booking flow, a help centre, a storefront. It is not '
            'open yet. Until it is, a module from a git URL or a pub package '
            'works the same way and needs nobody\'s permission.',
          ),
        ],
      ),
    );
  }
}
