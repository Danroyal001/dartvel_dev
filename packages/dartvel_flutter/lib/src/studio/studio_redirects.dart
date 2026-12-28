/// Studio's Redirects screen: the old addresses of a site and where each one
/// now sends a visitor, changed by the person running the site with no
/// rebuild.
///
/// Two lists. The redirects kept in Studio, stored in the application's
/// database and answered by the running server the moment they are saved;
/// and the ones from the project's settings (`dartvel.redirects` in
/// `pubspec.yaml`), shown read-only because they are code. When both name
/// the same address the one kept in Studio wins, and the settings row says
/// so.
///
/// `<mount>/redirects` is the screen and `<mount>/redirects/<old address>`
/// opens one redirect's form, each at its own address.
library;

import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import '../../dartvel_flutter.dart';

/// The kinds a person picks from, in the words Studio uses.
const List<(int, String)> _kinds = <(int, String)>[
  (301, 'Moved for good (301)'),
  (302, 'Moved for now (302)'),
  (410, 'Gone (410)'),
  (308, 'Moved for good, form kept (308)'),
  (307, 'Moved for now, form kept (307)'),
];

String _kindLabel(Object? status) {
  for (final (int code, String label) in _kinds) {
    if (code == status) return label;
  }
  return 'Status $status';
}

/// The Redirects screen.
class DVStudioRedirectsSection extends StatefulWidget {
  const DVStudioRedirectsSection({
    super.key,
    required this.client,
    this.redirect,
    this.onSelect,
  });

  final DVStudioClient client;

  /// The old address the screen's address names, with or without its first
  /// slash, or null for the list.
  final String? redirect;

  /// Called with the old address a person opened, or null when they close
  /// it, so the address bar follows.
  final void Function(String? from)? onSelect;

  @override
  State<DVStudioRedirectsSection> createState() =>
      _DVStudioRedirectsSectionState();
}

class _DVStudioRedirectsSectionState extends State<DVStudioRedirectsSection> {
  List<Map<String, Object?>>? _stored;
  List<Map<String, Object?>> _settings = const <Map<String, Object?>>[];
  String? _error;
  bool _adding = false;
  String? _notice;
  List<String> _warnings = const <String>[];
  String _testPath = '';
  Map<String, Object?>? _trace;
  String? _traceError;

  /// The old address the screen's address names, with its first slash.
  String? get _open {
    final String? asked = widget.redirect;
    if (asked == null || asked.isEmpty) return null;
    return asked.startsWith('/') ? asked : '/$asked';
  }

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final Map<String, Object?> list = await widget.client.redirects();
      List<Map<String, Object?>> entries(String key) => <Map<String, Object?>>[
            for (final Object? e in (list[key] as List?) ?? const <Object?>[])
              if (e is Map) e.cast<String, Object?>(),
          ];
      if (!mounted) return;
      setState(() {
        _stored = entries('redirects');
        _settings = entries('fromSettings');
        _error = null;
      });
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  void _saved(Map<String, Object?> answer, String verb) {
    final Object? warnings = answer['warnings'];
    final Object? redirect = answer['redirect'];
    setState(() {
      _adding = false;
      _warnings = <String>[
        if (warnings is List)
          for (final Object? w in warnings) '$w',
      ];
      _notice = redirect is Map ? '$verb the redirect from ${redirect['from']}.' : null;
    });
    widget.onSelect?.call(null);
    unawaited(_load());
  }

  Future<void> _remove(Map<String, Object?> redirect) async {
    final String from = '${redirect['from']}';
    final Map<String, Object?>? settings =
        _settings.where((Map<String, Object?> s) => s['from'] == from).firstOrNull;
    final bool? sure = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialog) => AlertDialog(
        title: DVText('Remove the redirect from $from?'),
        content: DVStudioStyle.body(settings == null
            ? 'Visitors to $from will get the page not found, unless a page '
                'answers that address.'
            : "Visitors to $from will be sent where the project's settings "
                'say: ${settings['to']}.'),
        actions: <Widget>[
          DVStudioControl(
            key: const ValueKey<String>('dv-studio-redirect-remove-cancel'),
            label: 'Keep it',
            enabled: true,
            onTap: () => Navigator.of(dialog).pop(false),
          ),
          DVStudioControl(
            key: const ValueKey<String>('dv-studio-redirect-remove-confirm'),
            label: 'Remove the redirect',
            primary: true,
            enabled: true,
            onTap: () => Navigator.of(dialog).pop(true),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await widget.client.deleteRedirect(from);
      if (!mounted) return;
      setState(() {
        _notice = 'Removed the redirect from $from.';
        _warnings = const <String>[];
      });
      widget.onSelect?.call(null);
      unawaited(_load());
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  Future<void> _test() async {
    final String path = _testPath.trim();
    if (path.isEmpty) return;
    try {
      final Map<String, Object?> trace = await widget.client.traceRedirect(path);
      if (mounted) {
        setState(() {
          _trace = trace;
          _traceError = null;
        });
      }
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _traceError = error.message);
    }
  }

  Future<void> _export() async {
    final String csv;
    try {
      csv = await widget.client.redirectsCsv();
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _error = error.message);
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialog) => AlertDialog(
        title: const DVText('Redirects as CSV'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: SelectableText(
              csv,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: DVStudioStyle.ink),
            ),
          ),
        ),
        actions: <Widget>[
          DVStudioControl(
            key: const ValueKey<String>('dv-studio-redirects-csv-copy'),
            label: 'Copy',
            icon: Icons.copy_outlined,
            enabled: true,
            onTap: () => unawaited(Clipboard.setData(ClipboardData(text: csv))),
          ),
          DVStudioControl(
            key: const ValueKey<String>('dv-studio-redirects-csv-close'),
            label: 'Close',
            primary: true,
            enabled: true,
            onTap: () => Navigator.of(dialog).pop(),
          ),
        ],
      ),
    );
  }

  Future<void> _import() async {
    String typed = '';
    final String? csv = await showDialog<String>(
      context: context,
      builder: (BuildContext dialog) => AlertDialog(
        title: const DVText('Import redirects from CSV'),
        content: SizedBox(
          width: 560,
          child: DVBox.list(<Widget>[
            DVStudioStyle.body('Paste lines of: old address, new address, kind '
                '(301, 302, 307, 308 or 410), note. A line for an address '
                'already here replaces it.'),
            DVStudioTextInput(
              key: const ValueKey<String>('dv-studio-redirects-import-text'),
              semanticLabel: 'Redirects as CSV',
              placeholder: 'from,to,status,note\n/old,/new,301,Renamed',
              lines: 8,
              code: true,
              onChanged: (String value) => typed = value,
            ),
          ], spacing: DVStudioStyle.space3, crossAlign: .stretch),
        ),
        actions: <Widget>[
          DVStudioControl(
            key: const ValueKey<String>('dv-studio-redirects-import-cancel'),
            label: 'Cancel',
            enabled: true,
            onTap: () => Navigator.of(dialog).pop(),
          ),
          DVStudioControl(
            key: const ValueKey<String>('dv-studio-redirects-import-confirm'),
            label: 'Import',
            primary: true,
            enabled: true,
            onTap: () => Navigator.of(dialog).pop(typed),
          ),
        ],
      ),
    );
    if (csv == null || csv.trim().isEmpty) return;
    try {
      final Map<String, Object?> result = await widget.client.importRedirects(csv);
      if (!mounted) return;
      final List<Object?> refused = (result['refused'] as List?) ?? const <Object?>[];
      setState(() {
        _notice = 'Imported ${result['saved'] ?? 0} '
            '${result['saved'] == 1 ? 'redirect' : 'redirects'}.';
        _warnings = <String>[
          for (final Object? r in refused)
            if (r is Map) 'Line ${r['line']} (${r['from']}) was not saved: ${r['message']}',
          for (final Object? w in (result['warnings'] as List?) ?? const <Object?>[]) '$w',
        ];
      });
      unawaited(_load());
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Map<String, Object?>>? stored = _stored;
    return Column(
      crossAxisAlignment: .stretch,
      children: <Widget>[
        DVStudioStyle.panelHeader(
          title: 'Redirects',
          subtitle: stored == null
              ? null
              : '${stored.length} here, ${_settings.length} from the project\'s settings',
          actions: <Widget>[
            DVStudioIconButton(
              key: const ValueKey<String>('dv-studio-redirect-add'),
              icon: Icons.add,
              tooltip: 'Add a redirect',
              onTap: () => setState(() {
                _adding = true;
                _notice = null;
              }),
            ),
            DVStudioIconButton(
              key: const ValueKey<String>('dv-studio-redirects-import'),
              icon: Icons.upload_file_outlined,
              tooltip: 'Import redirects from CSV',
              onTap: () => unawaited(_import()),
            ),
            DVStudioIconButton(
              key: const ValueKey<String>('dv-studio-redirects-export'),
              icon: Icons.download_outlined,
              tooltip: 'Show the redirects as CSV',
              onTap: () => unawaited(_export()),
            ),
            DVStudioIconButton(
              key: const ValueKey<String>('dv-studio-redirects-refresh'),
              icon: Icons.refresh,
              tooltip: 'Refresh',
              onTap: () => unawaited(_load()),
            ),
          ],
        ),
        Expanded(
          child: stored == null
              ? (_error == null
                  ? DVStudioStyle.placeholder('Loading redirects…')
                  : DVStudioStyle.emptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'The server did not answer',
                      message: _error,
                    ))
              : SingleChildScrollView(
                  padding: const .all(DVStudioStyle.space5),
                  child: Column(
                    crossAxisAlignment: .stretch,
                    children: <Widget>[
                      DVStudioStyle.body(
                          'Send visitors from an old address to a new one, or tell '
                          'them a page is gone. Saved here, a redirect works at once, '
                          'with no rebuild.',
                          color: DVStudioStyle.muted),
                      const SizedBox(height: DVStudioStyle.space4),
                      ..._messages(),
                      _tester(),
                      const SizedBox(height: DVStudioStyle.space5),
                      if (_adding) ...<Widget>[
                        _DVStudioRedirectForm(
                          key: const ValueKey<String>('dv-studio-redirect-form-new'),
                          title: 'New redirect',
                          save: widget.client.addRedirect,
                          onSaved: (Map<String, Object?> answer) => _saved(answer, 'Added'),
                          onCancel: () => setState(() => _adding = false),
                        ),
                        const SizedBox(height: DVStudioStyle.space5),
                      ],
                      DVStudioStyle.heading('Kept in Studio'),
                      const SizedBox(height: DVStudioStyle.space3),
                      if (stored.isEmpty)
                        DVStudioStyle.body('No redirects here yet. Add one with the + button.',
                            color: DVStudioStyle.muted)
                      else
                        for (final Map<String, Object?> redirect in stored) ...<Widget>[
                          _row(redirect),
                          const SizedBox(height: DVStudioStyle.space3),
                        ],
                      const SizedBox(height: DVStudioStyle.space5),
                      DVStudioStyle.heading("From the project's settings"),
                      const SizedBox(height: DVStudioStyle.space1),
                      DVStudioStyle.body(
                          'dartvel.redirects in pubspec.yaml: change these in code. A '
                          'redirect kept in Studio for the same address wins.',
                          color: DVStudioStyle.muted),
                      const SizedBox(height: DVStudioStyle.space3),
                      if (_settings.isEmpty)
                        DVStudioStyle.body('None.', color: DVStudioStyle.muted)
                      else
                        for (final Map<String, Object?> redirect in _settings) ...<Widget>[
                          _settingsRow(redirect),
                          const SizedBox(height: DVStudioStyle.space2),
                        ],
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  List<Widget> _messages() => <Widget>[
        if (_error != null && _stored != null) ...<Widget>[
          Semantics(
            liveRegion: true,
            child: DVStudioStyle.banner(
              tone: DVStudioStyle.danger,
              icon: Icons.error_outline,
              child: DVStudioStyle.body(_error!),
            ),
          ),
          const SizedBox(height: DVStudioStyle.space3),
        ],
        if (_notice != null) ...<Widget>[
          Semantics(
            liveRegion: true,
            child: DVStudioStyle.body(_notice!, color: DVStudioStyle.success),
          ),
          const SizedBox(height: DVStudioStyle.space3),
        ],
        for (final String warning in _warnings) ...<Widget>[
          DVStudioStyle.banner(
            tone: DVStudioStyle.warning,
            icon: Icons.warning_amber_outlined,
            child: DVStudioStyle.body(warning),
          ),
          const SizedBox(height: DVStudioStyle.space3),
        ],
      ];

  /// "Where does this address end up?", followed through every redirect.
  Widget _tester() {
    final Map<String, Object?>? trace = _trace;
    return DVStudioStyle.card(
      child: DVBox.list(<Widget>[
        DVStudioStyle.caption('Where does an address end up?'),
        DVBox.wrapLine(<Widget>[
          SizedBox(
            width: 320,
            child: DVStudioTextInput(
              key: const ValueKey<String>('dv-studio-redirect-test-path'),
              semanticLabel: 'Address to follow',
              placeholder: '/old-page',
              onChanged: (String value) => _testPath = value,
              onSubmitted: (_) => unawaited(_test()),
            ),
          ),
          DVStudioControl(
            key: const ValueKey<String>('dv-studio-redirect-test'),
            label: 'Follow it',
            icon: Icons.route_outlined,
            enabled: true,
            onTap: () => unawaited(_test()),
          ),
        ], spacing: DVStudioStyle.space3),
        if (_traceError != null) DVStudioStyle.body(_traceError!, color: DVStudioStyle.danger),
        if (trace != null)
          Semantics(
            liveRegion: true,
            child: DVStudioStyle.body(_traceWords(trace)),
          ),
      ], spacing: DVStudioStyle.space2, crossAlign: .start),
    );
  }

  static String _traceWords(Map<String, Object?> trace) {
    final List<Object?> hops = (trace['hops'] as List?) ?? const <Object?>[];
    if (trace['loop'] == true) return 'It goes round in a circle: ${trace['path']}.';
    if (trace['gone'] == true) {
      return hops.isEmpty
          ? '${trace['start']} is answered as gone.'
          : '${trace['path']}, which is answered as gone.';
    }
    if (hops.isEmpty) return 'No redirect: ${trace['start']} is answered by the site itself.';
    final String sent = hops.length == 1 ? 'once' : '${hops.length} times';
    return '${trace['path']} (sent $sent${trace['leavesSite'] == true ? ', to another site' : ''}).';
  }

  Widget _row(Map<String, Object?> redirect) {
    final String from = '${redirect['from']}';
    final bool open = _open == from;
    final bool gone = redirect['status'] == 410;
    final String facts = <String>[
      _kindLabel(redirect['status']),
      '${redirect['hits'] ?? 0} ${redirect['hits'] == 1 ? 'visit' : 'visits'}',
      if (redirect['lastHitAt'] != null) 'last ${'${redirect['lastHitAt']}'.split('T').first}',
      if (redirect['createdBy'] != null) 'added by ${redirect['createdBy']}',
    ].join(' · ');
    return KeyedSubtree(
      key: ValueKey<String>('dv-studio-redirect-$from'),
      child: DVStudioStyle.card(
      selected: open,
      child: DVBox.list(<Widget>[
        DVBox.wrapLine(<Widget>[
          SelectableText(from,
              style: const TextStyle(fontSize: 14, fontWeight: .w600, color: DVStudioStyle.ink)),
          DVStudioStyle.body('→', color: DVStudioStyle.muted),
          SelectableText(gone ? 'Gone' : '${redirect['to']}',
              style: TextStyle(fontSize: 14, color: gone ? DVStudioStyle.danger : DVStudioStyle.ink)),
        ], spacing: DVStudioStyle.space2),
        DVStudioStyle.caption(facts),
        if (redirect['note'] != null) DVStudioStyle.body('${redirect['note']}', color: DVStudioStyle.muted),
        if (open)
          _DVStudioRedirectForm(
            key: ValueKey<String>('dv-studio-redirect-form-$from'),
            title: 'Change this redirect',
            initial: redirect,
            save: (Map<String, Object?> body) => widget.client.updateRedirect(from, body),
            onSaved: (Map<String, Object?> answer) => _saved(answer, 'Saved'),
            onCancel: () => widget.onSelect?.call(null),
          )
        else
          DVBox.wrapLine(<Widget>[
            DVStudioControl(
              key: ValueKey<String>('dv-studio-redirect-edit-$from'),
              label: 'Change',
              icon: Icons.edit_outlined,
              enabled: widget.onSelect != null,
              onTap: () => widget.onSelect?.call(from),
            ),
            DVStudioControl(
              key: ValueKey<String>('dv-studio-redirect-remove-$from'),
              label: 'Remove',
              icon: Icons.delete_outline,
              enabled: true,
              onTap: () => unawaited(_remove(redirect)),
            ),
          ], spacing: DVStudioStyle.space3),
      ], spacing: DVStudioStyle.space2, crossAlign: .start),
      ),
    );
  }

  Widget _settingsRow(Map<String, Object?> redirect) => KeyedSubtree(
        key: ValueKey<String>('dv-studio-redirect-settings-${redirect['from']}'),
        child: DVStudioStyle.card(
        child: DVBox.wrapLine(<Widget>[
          SelectableText('${redirect['from']}',
              style: const TextStyle(fontSize: 13, fontWeight: .w600, color: DVStudioStyle.ink)),
          DVStudioStyle.body('→', color: DVStudioStyle.muted),
          SelectableText('${redirect['to']}', style: const TextStyle(fontSize: 13, color: DVStudioStyle.ink)),
          DVStudioStyle.caption(_kindLabel(redirect['status'])),
          if (redirect['replaced'] == true)
            DVStudioStyle.badge('Replaced by a redirect kept in Studio', tone: DVStudioStyle.warning),
        ], spacing: DVStudioStyle.space2),
        ),
      );
}

/// The add and change form: old address, new address, kind and note.
class _DVStudioRedirectForm extends StatefulWidget {
  const _DVStudioRedirectForm({
    super.key,
    required this.title,
    required this.save,
    required this.onSaved,
    required this.onCancel,
    this.initial,
  });

  final String title;
  final Map<String, Object?>? initial;
  final Future<Map<String, Object?>> Function(Map<String, Object?> body) save;
  final void Function(Map<String, Object?> answer) onSaved;
  final VoidCallback onCancel;

  @override
  State<_DVStudioRedirectForm> createState() => _DVStudioRedirectFormState();
}

class _DVStudioRedirectFormState extends State<_DVStudioRedirectForm> {
  late String _from = '${widget.initial?['from'] ?? ''}';
  late String _to = '${widget.initial?['to'] ?? ''}';
  late String _note = '${widget.initial?['note'] ?? ''}';
  late int _status = (widget.initial?['status'] as num?)?.toInt() ?? 301;
  bool _busy = false;
  String? _problem;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final Map<String, Object?> answer = await widget.save(<String, Object?>{
        'from': _from.trim(),
        'to': _status == 410 ? '' : _to.trim(),
        'status': _status,
        'note': _note.trim(),
      });
      if (mounted) widget.onSaved(answer);
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _problem = error.message);
    } on Object catch (error) {
      if (mounted) setState(() => _problem = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(String label, String value, String placeholder, ValueChanged<String> changed, String key) =>
      DVBox.list(<Widget>[
        DVStudioStyle.caption(label),
        SizedBox(
          width: 360,
          child: DVStudioTextInput(
            key: ValueKey<String>(key),
            value: value,
            semanticLabel: label,
            placeholder: placeholder,
            onChanged: changed,
          ),
        ),
      ], spacing: DVStudioStyle.space1, crossAlign: .start);

  @override
  Widget build(BuildContext context) => DVStudioStyle.card(
        child: DVBox.list(<Widget>[
          DVStudioStyle.heading(widget.title),
          _field('Old address', _from, '/old-page', (String v) => _from = v, 'dv-studio-redirect-from'),
          DVBox.list(<Widget>[
            DVStudioStyle.caption('Kind'),
            DVBox.wrapLine(<Widget>[
              for (final (int code, String label) in _kinds)
                Semantics(
                  selected: _status == code,
                  inMutuallyExclusiveGroup: true,
                  child: DVStudioControl(
                    key: ValueKey<String>('dv-studio-redirect-kind-$code'),
                    label: label,
                    icon: _status == code ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                    primary: _status == code,
                    enabled: true,
                    onTap: () => setState(() => _status = code),
                  ),
                ),
            ], spacing: DVStudioStyle.space2),
          ], spacing: DVStudioStyle.space1, crossAlign: .start),
          if (_status != 410)
            _field('New address', _to, '/new-page or https://example.com/page', (String v) => _to = v,
                'dv-studio-redirect-to')
          else
            DVStudioStyle.body('Visitors are told the page is gone, with the site\'s page-not-found.',
                color: DVStudioStyle.muted),
          _field('Note (for you, never shown to visitors)', _note, 'Why it is here', (String v) => _note = v,
              'dv-studio-redirect-note'),
          if (_problem != null)
            Semantics(
              liveRegion: true,
              child: DVStudioStyle.banner(
                tone: DVStudioStyle.danger,
                icon: Icons.error_outline,
                child: DVStudioStyle.body(_problem!),
              ),
            ),
          DVBox.wrapLine(<Widget>[
            DVStudioControl(
              key: const ValueKey<String>('dv-studio-redirect-save'),
              label: _busy ? 'Saving…' : 'Save redirect',
              icon: Icons.check,
              primary: true,
              enabled: !_busy,
              onTap: () => unawaited(_submit()),
            ),
            DVStudioControl(
              key: const ValueKey<String>('dv-studio-redirect-cancel'),
              label: 'Cancel',
              enabled: !_busy,
              onTap: widget.onCancel,
            ),
          ], spacing: DVStudioStyle.space3),
        ], spacing: DVStudioStyle.space4, crossAlign: .start),
      );
}
