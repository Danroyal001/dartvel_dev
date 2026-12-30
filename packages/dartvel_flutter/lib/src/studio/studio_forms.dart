part of 'studio_server.dart';

/// The Forms screen: the spam protection every form of the application has
/// (`dartvel.forms`), changed here without a rebuild -- the hidden field and
/// the time a person takes to fill a form, which are always on, and a
/// captcha on every form when one is chosen.
///
/// Kept as one record of Studio's settings, in place of what pubspec.yaml
/// says until it is removed. A captcha's secret is never typed here: only
/// the name of the server's environment variable that holds it.
class _DVStudioFormsSection extends StatefulWidget {
  const _DVStudioFormsSection({required this.client});

  final DVStudioClient client;

  @override
  State<_DVStudioFormsSection> createState() => _DVStudioFormsSectionState();
}

class _DVStudioFormsSectionState extends State<_DVStudioFormsSection> {
  static const String _none = 'No captcha';
  static const Map<String, String> _providers = <String, String>{
    'turnstile': 'Cloudflare Turnstile',
    'hcaptcha': 'hCaptcha',
    'recaptcha': 'Google reCAPTCHA',
  };

  late Future<Map<String, Object?>> _state = _read();
  bool _loaded = false;
  bool _on = true;
  String _seconds = '2';
  String _provider = _none;
  String _siteKey = '';
  String _variable = '';
  int _field = 0;
  bool _busy = false;
  String? _problem;
  String? _notice;

  Future<Map<String, Object?>> _read() async {
    final Map<String, Object?> state = await widget.client.formsSettings();
    final Map<String, Object?> effective =
        (state['effective'] as Map?)?.cast<String, Object?>() ??
        const <String, Object?>{};
    final Map<String, Object?>? challenge = (effective['challenge'] as Map?)
        ?.cast<String, Object?>();
    if (mounted) {
      setState(() {
        _loaded = true;
        _on = effective['spamProtection'] != false;
        final num seconds = (effective['minimumSeconds'] as num?) ?? 2;
        _seconds = seconds == seconds.roundToDouble()
            ? '${seconds.round()}'
            : '$seconds';
        _provider = challenge == null
            ? _none
            : _providers['${challenge['provider']}'] ?? _none;
        _siteKey = '${challenge?['siteKey'] ?? ''}';
        final String secret = '${challenge?['secret'] ?? ''}';
        _variable = secret.startsWith(r'${') && secret.endsWith('}')
            ? secret.substring(2, secret.length - 1)
            : '';
        _field += 1;
      });
    }
    return state;
  }

  Future<void> _save() async {
    final num? seconds = num.tryParse(_seconds.trim());
    if (seconds == null || seconds < 0) {
      setState(
        () => _problem = 'The least time is a number of seconds, such as 2.',
      );
      return;
    }
    final String? provider = _providers.entries
        .where((MapEntry<String, String> p) => p.value == _provider)
        .firstOrNull
        ?.key;
    if (provider != null &&
        (_siteKey.trim().isEmpty || _variable.trim().isEmpty)) {
      setState(
        () => _problem =
            'A captcha needs its site key and the name of the environment variable '
            'that holds its secret.',
      );
      return;
    }
    await _run(
      () => widget.client.saveFormsSettings(<String, Object?>{
        'spamProtection': _on,
        'minimumSeconds': seconds,
        if (provider != null)
          'challenge': <String, Object?>{
            'provider': provider,
            'siteKey': _siteKey.trim(),
            'secret': '\${${_variable.trim()}}',
          },
      }),
      'Saved. Every form uses these settings now.',
    );
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() {
      _busy = true;
      _problem = null;
      _notice = null;
    });
    try {
      await action();
      if (!mounted) return;
      setState(() {
        _notice = done;
        _state = _read();
      });
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _problem = error.message);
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
          title: 'Forms',
          subtitle: 'Spam protection on every form',
        ),
        Expanded(
          child: _loading<Map<String, Object?>>(_state, (
            Map<String, Object?> state,
          ) {
            final bool saved = state['saved'] != null;
            return SingleChildScrollView(
              padding: .all(
                phone ? DVStudioStyle.space3 : DVStudioStyle.space5,
              ),
              child: Column(
                crossAxisAlignment: .stretch,
                children: <Widget>[
                  DVStudioStyle.body(
                    saved
                        ? 'These settings were saved here, in place of the ones in '
                              'pubspec.yaml.'
                        : 'These are the settings in pubspec.yaml. Saving here puts '
                              'new ones in their place without a rebuild.',
                  ),
                  const SizedBox(height: DVStudioStyle.space5),
                  DVStudioStyle.overline('Always on'),
                  const SizedBox(height: DVStudioStyle.space2),
                  _dvStudioNamedSwitch(
                    id: 'dv-studio-forms-on',
                    label: 'Protect every form from spam',
                    value: _on,
                    onChanged: _busy || !_loaded
                        ? null
                        : (bool on) => setState(() => _on = on),
                  ),
                  const SizedBox(height: DVStudioStyle.space2),
                  DVStudioStyle.caption(
                    'A hidden field a person never sees, and the least time a person '
                    'takes to fill a form: a form sent faster, or with the hidden '
                    'field filled, is refused.',
                  ),
                  const SizedBox(height: DVStudioStyle.space3),
                  DVStudioStyle.overline('Least time, in seconds'),
                  const SizedBox(height: DVStudioStyle.space2),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: SizedBox(
                      width: 240,
                      child: DVStudioTextInput(
                        key: ValueKey<String>(
                          'dv-studio-forms-seconds-$_field',
                        ),
                        value: _seconds,
                        placeholder: 'Least time, in seconds',
                        semanticLabel: 'Least time to fill a form, in seconds',
                        onChanged: (String typed) => _seconds = typed,
                      ),
                    ),
                  ),
                  const SizedBox(height: DVStudioStyle.space5),
                  DVStudioStyle.overline('Captcha'),
                  const SizedBox(height: DVStudioStyle.space2),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: SizedBox(
                      width: 280,
                      child: _DVStudioSelect(
                        key: const ValueKey<String>('dv-studio-forms-provider'),
                        value: _provider,
                        options: <String>[_none, ..._providers.values],
                        onChanged: (String picked) =>
                            setState(() => _provider = picked),
                      ),
                    ),
                  ),
                  if (_provider != _none) ...<Widget>[
                    const SizedBox(height: DVStudioStyle.space3),
                    DVStudioStyle.overline('Site key (public)'),
                    const SizedBox(height: DVStudioStyle.space2),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: SizedBox(
                        width: 360,
                        child: DVStudioTextInput(
                          key: ValueKey<String>(
                            'dv-studio-forms-site-key-$_field',
                          ),
                          value: _siteKey,
                          placeholder: 'Site key (public)',
                          semanticLabel: 'The captcha site key',
                          onChanged: (String typed) => _siteKey = typed,
                        ),
                      ),
                    ),
                    const SizedBox(height: DVStudioStyle.space3),
                    DVStudioStyle.overline(
                      'Environment variable with the secret',
                    ),
                    const SizedBox(height: DVStudioStyle.space2),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: SizedBox(
                        width: 360,
                        child: DVStudioTextInput(
                          key: ValueKey<String>(
                            'dv-studio-forms-variable-$_field',
                          ),
                          value: _variable,
                          placeholder: 'Environment variable with the secret',
                          semanticLabel: 'The environment variable that holds the captcha secret',
                          onChanged: (String typed) => _variable = typed,
                        ),
                      ),
                    ),
                    const SizedBox(height: DVStudioStyle.space2),
                    DVStudioStyle.caption(
                      'The secret stays in the server\'s environment, such as '
                      'TURNSTILE_SECRET: it is never typed or kept here.',
                    ),
                  ],
                  const SizedBox(height: DVStudioStyle.space5),
                  Wrap(
                    spacing: DVStudioStyle.space2,
                    runSpacing: DVStudioStyle.space2,
                    children: <Widget>[
                      DVStudioControl(
                        key: const ValueKey<String>('dv-studio-forms-save'),
                        label: 'Save',
                        primary: true,
                        enabled: !_busy && _loaded,
                        onTap: _busy ? null : () => unawaited(_save()),
                      ),
                      if (saved)
                        DVStudioControl(
                          key: const ValueKey<String>('dv-studio-forms-reset'),
                          label: 'Use pubspec.yaml again',
                          enabled: !_busy,
                          onTap: _busy
                              ? null
                              : () => unawaited(
                                  _run(
                                    widget.client.removeFormsSettings,
                                    'Removed. Every form uses pubspec.yaml again.',
                                  ),
                                ),
                        ),
                    ],
                  ),
                  if (_problem != null) ...<Widget>[
                    const SizedBox(height: DVStudioStyle.space3),
                    Semantics(
                      liveRegion: true,
                      child: DVStudioStyle.body(
                        _problem!,
                        color: DVStudioStyle.danger,
                      ),
                    ),
                  ],
                  if (_notice != null) ...<Widget>[
                    const SizedBox(height: DVStudioStyle.space3),
                    Semantics(
                      liveRegion: true,
                      child: DVStudioStyle.body(_notice!),
                    ),
                  ],
                ],
              ),
            );
          }),
        ),
      ],
    );
  }
}
