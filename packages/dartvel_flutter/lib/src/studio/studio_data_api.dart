part of 'studio_server.dart';

/// A switch with its words beside it, the words also its tooltip and its
/// accessible name.
Widget _dvStudioNamedSwitch({
  required String id,
  required String label,
  required bool value,
  required ValueChanged<bool>? onChanged,
}) =>
    Tooltip(
      message: label,
      child: Semantics(
        label: label,
        toggled: value,
        child: Row(
          mainAxisSize: .min,
          children: <Widget>[
            Switch(
              key: ValueKey<String>(id),
              value: value,
              activeThumbColor: DVStudioStyle.accent,
              onChanged: onChanged,
            ),
            const SizedBox(width: DVStudioStyle.space2),
            Flexible(child: DVStudioStyle.body(label)),
          ],
        ),
      ),
    );

/// What the API is called and where it answers, in one line.
String _dvStudioDataApiState(Map<String, Object?> state) =>
    state['enabled'] == true
        ? 'On for this project: other sites and apps read the opened data '
            'models at ${state['path']} and at /_dartvel/data, the same API.'
        : 'Off for this project. Turn it on with dataApi: enabled: true '
            'under dartvel in pubspec.yaml; what is set here waits until then.';

/// The switches on a data model's settings: whether other sites and apps may
/// read it through the API, whether anybody may without a key, and whether a
/// key with write access may change it. Each saves at once.
class _DVStudioDataApiModelPanel extends StatefulWidget {
  const _DVStudioDataApiModelPanel({required this.client, required this.model});

  final DVStudioClient client;
  final String model;

  @override
  State<_DVStudioDataApiModelPanel> createState() =>
      _DVStudioDataApiModelPanelState();
}

class _DVStudioDataApiModelPanelState
    extends State<_DVStudioDataApiModelPanel> {
  Map<String, Object?>? _state;
  Map<String, Object?> _setting = const <String, Object?>{};
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final Map<String, Object?> state = await widget.client.dataApi();
      if (!mounted) return;
      setState(() {
        _state = state;
        _setting = <String, Object?>{
          for (final Object? model in (state['models'] as List?) ?? const <Object?>[])
            if (model is Map && model['model'] == widget.model)
              ...model.cast<String, Object?>(),
        };
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  Future<void> _save({bool? enabled, bool? public, bool? writes}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bool on = enabled ?? _setting['enabled'] == true;
      final Map<String, Object?> saved = await widget.client.saveDataApiModel(
        widget.model,
        enabled: on,
        public: on && (public ?? _setting['public'] == true),
        writes: on && (writes ?? _setting['writes'] == true),
      );
      if (mounted) setState(() => _setting = saved);
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, Object?>? state = _state;
    if (state == null) {
      return DVStudioStyle.caption(_error ?? 'Loading…');
    }
    final bool on = _setting['enabled'] == true;
    return Column(
      crossAxisAlignment: .stretch,
      children: <Widget>[
        DVStudioStyle.caption(_dvStudioDataApiState(state)),
        const SizedBox(height: DVStudioStyle.space2),
        _dvStudioNamedSwitch(
          id: 'dv-studio-data-api-enabled',
          label: 'Other sites and apps may read these records with a key',
          value: on,
          onChanged: _busy ? null : (bool value) => unawaited(_save(enabled: value)),
        ),
        _dvStudioNamedSwitch(
          id: 'dv-studio-data-api-public',
          label: 'Anyone may read them, without a key',
          value: on && _setting['public'] == true,
          onChanged: _busy || !on ? null : (bool value) => unawaited(_save(public: value)),
        ),
        _dvStudioNamedSwitch(
          id: 'dv-studio-data-api-writes',
          label: 'A key with write access may add, change and delete them',
          value: on && _setting['writes'] == true,
          onChanged: _busy || !on ? null : (bool value) => unawaited(_save(writes: value)),
        ),
        DVStudioStyle.caption(
          on
              ? 'At ${state['path']}/${widget.model}. Who may use the data still '
                  'applies: anyone reads without a key only when it lets anyone '
                  'read. Sensitive fields are never sent. Keys are made on the '
                  'API screen.'
              : 'Closed: nothing of this model is sent to other sites and apps.',
          color: DVStudioStyle.faint,
        ),
        if (_error != null)
          DVStudioStyle.body(_error!, color: DVStudioStyle.danger),
      ],
    );
  }
}

/// The API screen: whether the project opened its data API to other sites and apps, which data
/// models it opens, and the keys other sites and apps use, made and taken
/// back here.
class _DVStudioDataApiSection extends StatefulWidget {
  const _DVStudioDataApiSection({required this.client});

  final DVStudioClient client;

  @override
  State<_DVStudioDataApiSection> createState() =>
      _DVStudioDataApiSectionState();
}

class _DVStudioDataApiSectionState extends State<_DVStudioDataApiSection> {
  static const String _everyModel = 'Every opened data model';
  static const String _readOnly = 'Read only';
  static const String _readWrite = 'Read and write';

  late Future<Map<String, Object?>> _state = widget.client.dataApi();
  String _name = '';
  int _field = 0;
  String _access = _readOnly;
  String _scope = _everyModel;

  /// How long a new key works: never stopping, or a number of days.
  static const Map<String, int?> _expiries = <String, int?>{
    'Never expires': null,
    'Expires in 30 days': 30,
    'Expires in 90 days': 90,
    'Expires in a year': 365,
  };
  String _expiry = 'Never expires';

  /// The rate plans a key may be made on, and the one picked.
  List<String> _plans = const <String>[];
  String? _plan;
  bool _busy = false;
  String? _error;

  /// The key just made, shown this once.
  String? _secret;

  void _reload() => setState(() {
        _state = widget.client.dataApi();
      });

  Future<void> _create() async {
    final String name = _name.trim();
    if (_busy) return;
    if (name.isEmpty) {
      setState(() => _error = 'Give the key a name, such as the site that will use it.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final Map<String, Object?> made = await widget.client.createDataApiKey(
        name: name,
        write: _access == _readWrite,
        models: _scope == _everyModel ? const <String>[] : <String>[_scope],
        ratePlan: _plans.isEmpty ? null : (_plan ?? _plans.first),
        expiresInDays: _expiries[_expiry],
      );
      if (!mounted) return;
      setState(() {
        _secret = '${made['secret']}';
        _name = '';
        _field += 1;
      });
      _reload();
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke(String id) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.client.revokeDataApiKey(id);
      _reload();
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool phone =
        (MediaQuery.maybeSizeOf(context)?.width ?? 1440) < dvStudioPhoneWidth;
    return Column(
      crossAxisAlignment: .stretch,
      children: <Widget>[
        DVStudioStyle.panelHeader(
          title: 'API',
          subtitle: 'Keys for other sites and apps',
        ),
        Expanded(
          child: _loading<Map<String, Object?>>(_state, (Map<String, Object?> state) {
            // Read in build so the select and the key made from it agree.
            _plans = <String>[
              for (final Object? plan in (state['ratePlans'] as List?) ?? const <Object?>[]) '$plan',
            ];
            final List<Map<String, Object?>> models = <Map<String, Object?>>[
              for (final Object? m in (state['models'] as List?) ?? const <Object?>[])
                if (m is Map) m.cast<String, Object?>(),
            ];
            final List<Map<String, Object?>> opened = <Map<String, Object?>>[
              for (final Map<String, Object?> m in models)
                if (m['enabled'] == true) m,
            ];
            final List<Map<String, Object?>> keys = <Map<String, Object?>>[
              for (final Object? k in (state['keys'] as List?) ?? const <Object?>[])
                if (k is Map) k.cast<String, Object?>(),
            ];
            final String? secret = _secret;
            return SingleChildScrollView(
              padding: .all(phone ? DVStudioStyle.space3 : DVStudioStyle.space5),
              child: Column(
                crossAxisAlignment: .stretch,
                children: <Widget>[
                  DVStudioStyle.body(_dvStudioDataApiState(state)),
                  if (state['enabled'] == true) ...<Widget>[
                    const SizedBox(height: DVStudioStyle.space2),
                    DVStudioStyle.caption(
                      'Its description, for tools that read OpenAPI: '
                      '${state['path']}/openapi.json. A key goes in the '
                      'Authorization header: Bearer, then the key.',
                    ),
                  ],
                  const SizedBox(height: DVStudioStyle.space5),
                  DVStudioStyle.overline('Opened data models'),
                  const SizedBox(height: DVStudioStyle.space2),
                  if (opened.isEmpty)
                    DVStudioStyle.body('None yet. Open a data model from its '
                        'settings on the Data screen.')
                  else
                    _DVStudioTable(
                      headers: const <String>['Data model', 'Without a key', 'Changes'],
                      rows: <List<String>>[
                        for (final Map<String, Object?> m in opened)
                          <String>[
                            '${m['model']}',
                            m['public'] == true ? 'Anyone may read' : 'Key needed',
                            m['writes'] == true ? 'Keys with write access' : 'Read only',
                          ],
                      ],
                    ),
                  const SizedBox(height: DVStudioStyle.space5),
                  DVStudioStyle.overline('Make a key'),
                  const SizedBox(height: DVStudioStyle.space2),
                  KeyedSubtree(
                    key: const ValueKey<String>('dv-studio-data-key-name'),
                    child: DVStudioTextInput(
                      key: ValueKey<int>(_field),
                      placeholder: 'Who it is for, such as the partner site',
                      icon: Icons.key_outlined,
                      onChanged: (String value) => _name = value,
                      onSubmitted: (_) => unawaited(_create()),
                    ),
                  ),
                  const SizedBox(height: DVStudioStyle.space2),
                  Wrap(
                    spacing: DVStudioStyle.space2,
                    runSpacing: DVStudioStyle.space2,
                    crossAxisAlignment: .center,
                    children: <Widget>[
                      SizedBox(
                        width: 180,
                        child: _DVStudioSelect(
                          key: const ValueKey<String>('dv-studio-data-key-access'),
                          value: _access,
                          options: const <String>[_readOnly, _readWrite],
                          onChanged: (String picked) => setState(() => _access = picked),
                        ),
                      ),
                      SizedBox(
                        width: 240,
                        child: _DVStudioSelect(
                          key: const ValueKey<String>('dv-studio-data-key-models'),
                          value: _scope,
                          options: <String>[
                            _everyModel,
                            for (final Map<String, Object?> m in models) '${m['model']}',
                          ],
                          onChanged: (String picked) => setState(() => _scope = picked),
                        ),
                      ),
                      if (_plans.isNotEmpty)
                        SizedBox(
                          width: 180,
                          child: _DVStudioSelect(
                            key: const ValueKey<String>('dv-studio-data-key-plan'),
                            value: _plan ?? _plans.first,
                            options: _plans,
                            onChanged: (String picked) => setState(() => _plan = picked),
                          ),
                        ),
                      SizedBox(
                        width: 200,
                        child: _DVStudioSelect(
                          key: const ValueKey<String>('dv-studio-data-key-expiry'),
                          value: _expiry,
                          options: _expiries.keys.toList(),
                          onChanged: (String picked) => setState(() => _expiry = picked),
                        ),
                      ),
                      DVStudioControl(
                        key: const ValueKey<String>('dv-studio-data-key-create'),
                        label: 'Make key',
                        enabled: !_busy,
                        onTap: _busy ? null : () => unawaited(_create()),
                        primary: true,
                        icon: Icons.add,
                      ),
                    ],
                  ),
                  const SizedBox(height: DVStudioStyle.space2),
                  DVStudioStyle.caption(
                    'A key reads only opened data models, and only the ones it '
                    'was made for. It is kept as a fingerprint, so it can be '
                    'shown only once: copy it now. '
                    '${_plans.isEmpty ? 'No rate plans are declared, so keys '
                        'are not limited: declare them under '
                        'platformApi: ratePlans in pubspec.yaml. ' : 'Each key '
                        'is limited by the rate plan it is made on. '}'
                    'A visitor without a key may make '
                    '${state['publicRateLimit']} requests.',
                  ),
                  if (secret != null) ...<Widget>[
                    const SizedBox(height: DVStudioStyle.space3),
                    DVStudioStyle.card(
                      padding: const .all(DVStudioStyle.space3),
                      child: Column(
                        crossAxisAlignment: .stretch,
                        children: <Widget>[
                          DVStudioStyle.overline('The new key, shown this once'),
                          const SizedBox(height: DVStudioStyle.space2),
                          SelectableText(
                            secret,
                            key: const ValueKey<String>('dv-studio-data-key-secret'),
                            style: const TextStyle(fontFamily: 'monospace'),
                          ),
                          const SizedBox(height: DVStudioStyle.space2),
                          Wrap(
                            spacing: DVStudioStyle.space2,
                            children: <Widget>[
                              DVStudioControl(
                                key: const ValueKey<String>('dv-studio-data-key-copy'),
                                label: 'Copy key',
                                enabled: true,
                                onTap: () => unawaited(
                                    Clipboard.setData(ClipboardData(text: secret))),
                                icon: Icons.copy,
                              ),
                              DVStudioControl(
                                key: const ValueKey<String>('dv-studio-data-key-done'),
                                label: 'I have kept it',
                                enabled: true,
                                onTap: () => setState(() => _secret = null),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_error != null) ...<Widget>[
                    const SizedBox(height: DVStudioStyle.space3),
                    DVStudioStyle.body(_error!, color: DVStudioStyle.danger),
                  ],
                  const SizedBox(height: DVStudioStyle.space5),
                  DVStudioStyle.overline('Keys'),
                  const SizedBox(height: DVStudioStyle.space2),
                  if (keys.isEmpty)
                    DVStudioStyle.body('No key has been made.')
                  else
                    _DVStudioTable(
                      headers: const <String>['Name', 'Access', 'Data models', 'Made', 'Expires', 'State'],
                      fitColumns: const <int>{3, 4},
                      rows: <List<String>>[
                        for (final Map<String, Object?> key in keys)
                          <String>[
                            _cell(key['name']),
                            key['access'] == 'write' ? _readWrite : _readOnly,
                            ((key['models'] as List?) ?? const <Object?>[]).isEmpty
                                ? 'Every opened one'
                                : ((key['models'] as List?) ?? const <Object?>[]).join(', '),
                            _when(key['createdAt']),
                            key['expiresAt'] == null ? 'Never' : _when(key['expiresAt']),
                            key['revokedAt'] != null
                                ? 'Taken back'
                                : key['expired'] == true
                                    ? 'Expired'
                                    : 'Working',
                          ],
                      ],
                      trailing: <Widget>[
                        for (final Map<String, Object?> key in keys)
                          key['revokedAt'] != null || key['expired'] == true
                              ? const SizedBox.shrink()
                              : DVStudioIconButton(
                                  key: ValueKey<String>('dv-studio-data-key-revoke-${key['id']}'),
                                  icon: Icons.block,
                                  tooltip: 'Take back ${key['name']}',
                                  onTap: _busy ? null : () => unawaited(_revoke('${key['id']}')),
                                ),
                      ],
                    ),
                ],
              ),
            );
          }),
        ),
      ],
    );
  }

  static String _when(Object? value) {
    final DateTime? at = DateTime.tryParse('${value ?? ''}');
    return at == null ? _cell(value) : _formatMoment(at);
  }
}
