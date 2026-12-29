/// Activity: what was done to this application and by whom -- Studio edits,
/// publishing, data records created, changed and deleted, sign-ins and
/// sign-outs, settings, access and modules -- newest first.
///
/// The screen is at `<mount>/activity`, a filtered view at
/// `<mount>/activity?kind=sign-in&who=ada` (the filters are the address's
/// query, so a view can be bookmarked and shared), and one entry at
/// `<mount>/activity/<id>`. The server writes the same first page into the
/// screen's document, so find, selection and a screen reader reach it before
/// the app paints.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../dartvel_flutter.dart';

/// The Activity section: the filters, the entries, one entry, the exports
/// and how long entries are kept.
class DVStudioActivitySection extends StatefulWidget {
  const DVStudioActivitySection({
    super.key,
    required this.client,
    this.object,
    this.onSelect,
    this.mount,
    this.open,
  });

  final DVStudioClient client;

  /// What the address names: null or `?<query>` for the list, filtered by
  /// the query; an entry's id for that entry.
  final String? object;

  /// Called with what the address should name next: an entry's id, or
  /// `?<query>` (null for no filter) for the list.
  final void Function(String? object)? onSelect;

  /// The mount Studio is served at, for the export links. Null where Studio
  /// runs inside the application and there is no server to download from.
  final String? mount;

  /// Loads a path from the server; the exports are downloads it starts.
  final void Function(String path)? open;

  @override
  State<DVStudioActivitySection> createState() =>
      _DVStudioActivitySectionState();
}

class _DVStudioActivitySectionState extends State<DVStudioActivitySection> {
  Map<String, Object?>? _list;
  Map<String, Object?>? _entry;
  String? _error;
  String? _notice;
  bool _busy = false;

  /// The filters being typed, before Show is pressed.
  Map<String, String> _filters = <String, String>{};
  int _page = 1;
  int _fields = 0;
  String _retention = '';

  bool get _onEntry {
    final String? object = widget.object;
    return object != null && object.isNotEmpty && !object.startsWith('?');
  }

  Map<String, String> get _addressQuery {
    final String? object = widget.object;
    if (object == null || !object.startsWith('?') || object.length < 2) {
      return const <String, String>{};
    }
    return Uri.splitQueryString(object.substring(1));
  }

  @override
  void initState() {
    super.initState();
    _fromAddress();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(DVStudioActivitySection old) {
    super.didUpdateWidget(old);
    if (old.object != widget.object) {
      _fromAddress();
      unawaited(_load());
    }
  }

  void _fromAddress() {
    if (_onEntry) return;
    final Map<String, String> query = _addressQuery;
    _filters = <String, String>{
      for (final MapEntry<String, String> e in query.entries)
        if (e.key != 'page') e.key: e.value,
    };
    _page = int.tryParse(query['page'] ?? '') ?? 1;
    _fields += 1;
  }

  Future<void> _load() async {
    try {
      if (_onEntry) {
        final Map<String, Object?> entry =
            await widget.client.activityEntry(widget.object!);
        if (mounted) {
          setState(() {
            _entry = entry;
            _error = null;
          });
        }
        return;
      }
      final Map<String, Object?> list = await widget.client.activity(query: <String, String>{
        ..._filters,
        if (_page > 1) 'page': '$_page',
      });
      if (mounted) {
        setState(() {
          _list = list;
          _entry = null;
          _error = null;
          _retention = '${list['retentionDays'] ?? 90}';
        });
      }
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  /// The view [filters] and [page] name, at its own address.
  void _show(Map<String, String> filters, {int page = 1}) {
    final Map<String, String> query = <String, String>{
      for (final MapEntry<String, String> e in filters.entries)
        if (e.value.trim().isNotEmpty) e.key: e.value.trim(),
      if (page > 1) 'page': '$page',
    };
    final String? object =
        query.isEmpty ? null : '?${Uri(queryParameters: query).query}';
    final void Function(String?)? select = widget.onSelect;
    if (select != null && object != widget.object) {
      select(object);
      return;
    }
    setState(() {
      _filters = <String, String>{...filters};
      _page = page;
    });
    unawaited(_load());
  }

  String get _queryString {
    final Map<String, String> query = <String, String>{
      for (final MapEntry<String, String> e in _filters.entries)
        if (e.value.trim().isNotEmpty) e.key: e.value.trim(),
    };
    return query.isEmpty ? '' : '&${Uri(queryParameters: query).query}';
  }

  void _export(String format) {
    final String? mount = widget.mount;
    final void Function(String)? open = widget.open;
    if (mount == null || open == null) return;
    open('$mount/api/activity/export?format=$format$_queryString');
  }

  Future<void> _saveRetention() async {
    final int? days = int.tryParse(_retention.trim());
    if (days == null || days < 1) {
      setState(() => _error = 'Keep activity for a whole number of days, 1 or more.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      final int saved = await widget.client.saveActivityRetention(days);
      if (!mounted) return;
      setState(() => _notice = 'Entries are now kept for $saved days.');
      await _load();
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Map<String, Object?>> get _kinds => <Map<String, Object?>>[
        for (final Object? kind in (_list?['kinds'] as List?) ?? const <Object?>[])
          if (kind is Map) kind.cast<String, Object?>(),
      ];

  String _kindLabel(String? id) {
    if (id == null || id.isEmpty) return 'Everything';
    for (final Map<String, Object?> kind in _kinds) {
      if (kind['id'] == id) return '${kind['label']}';
    }
    return id;
  }

  static String _when(Object? iso) {
    final DateTime? at = DateTime.tryParse('${iso ?? ''}');
    if (at == null) return '${iso ?? ''}';
    final String text = at.toUtc().toIso8601String();
    return '${text.substring(0, 10)} ${text.substring(11, 16)} UTC';
  }

  @override
  Widget build(BuildContext context) {
    final bool canExport = widget.mount != null && widget.open != null;
    final Map<String, Object?>? list = _list;
    return Column(
      crossAxisAlignment: .stretch,
      children: <Widget>[
        DVStudioStyle.panelHeader(
          title: 'Activity',
          subtitle: _onEntry || list == null
              ? null
              : '${list['total'] ?? 0} entries, kept for ${list['retentionDays'] ?? 90} days',
          actions: <Widget>[
            DVStudioIconButton(
              key: const ValueKey<String>('dv-studio-activity-refresh'),
              icon: Icons.refresh,
              tooltip: 'Refresh',
              onTap: () => unawaited(_load()),
            ),
          ],
        ),
        Expanded(
          child: _error != null && list == null && _entry == null
              ? DVStudioStyle.emptyState(
                  icon: Icons.cloud_off_outlined,
                  title: 'The server did not answer',
                  message: _error!,
                )
              : _onEntry
                  ? (_entry == null
                      ? DVStudioStyle.placeholder('Loading the entry…')
                      : _entryView(_entry!))
                  : (list == null
                      ? DVStudioStyle.placeholder('Loading the activity…')
                      : _listView(list, canExport)),
        ),
      ],
    );
  }

  Widget _filterField(String key, String label, {String? placeholder, IconData? icon}) =>
      SizedBox(
        width: 220,
        child: DVStudioTextInput(
          key: ValueKey<String>('dv-studio-activity-filter-$key-$_fields'),
          value: _filters[key] ?? '',
          label: label,
          semanticLabel: label,
          placeholder: placeholder,
          icon: icon,
          onChanged: (String value) => _filters[key] = value,
          onSubmitted: (_) => _show(_filters),
        ),
      );

  Widget _listView(Map<String, Object?> list, bool canExport) {
    final List<Map<String, Object?>> entries = <Map<String, Object?>>[
      for (final Object? e in (list['entries'] as List?) ?? const <Object?>[])
        if (e is Map) e.cast<String, Object?>(),
    ];
    final int pages = (list['pages'] as num?)?.toInt() ?? 1;
    final bool canEdit = list['canEdit'] == true;
    return SingleChildScrollView(
      padding: const .all(DVStudioStyle.space5),
      child: Column(
        crossAxisAlignment: .stretch,
        children: <Widget>[
          DVStudioStyle.body(
              'What was done to this application and by whom: edits, '
              'publishing, data changes, sign-ins, settings and access. No '
              'password, secret or sensitive field is ever kept here, and '
              'addresses are cut short.'),
          const SizedBox(height: DVStudioStyle.space4),
          DVStudioStyle.overline('Show'),
          const SizedBox(height: DVStudioStyle.space2),
          Wrap(
            spacing: DVStudioStyle.space2,
            runSpacing: DVStudioStyle.space2,
            crossAxisAlignment: .center,
            children: <Widget>[
              _filterField('who', 'Who', placeholder: 'Address or account id', icon: Icons.person_outline),
              Builder(
                builder: (BuildContext context) => DVStudioControl(
                  key: const ValueKey<String>('dv-studio-activity-filter-kind'),
                  label: 'What: ${_kindLabel(_filters['kind'])}',
                  icon: Icons.filter_list,
                  enabled: true,
                  onTap: () => unawaited(_pickKind(context)),
                ),
              ),
              _filterField('object', 'About', placeholder: 'models/Order', icon: Icons.link),
              _filterField('q', 'Words', placeholder: 'In the summary', icon: Icons.search),
              _filterField('from', 'From', placeholder: 'YYYY-MM-DD', icon: Icons.event),
              _filterField('to', 'To', placeholder: 'YYYY-MM-DD', icon: Icons.event),
              DVStudioControl(
                key: const ValueKey<String>('dv-studio-activity-apply'),
                label: 'Show',
                primary: true,
                icon: Icons.check,
                enabled: true,
                onTap: () => _show(_filters),
              ),
              DVStudioControl(
                key: const ValueKey<String>('dv-studio-activity-clear'),
                label: 'Clear',
                icon: Icons.clear,
                enabled: _filters.values.any((String v) => v.trim().isNotEmpty),
                onTap: () => _show(const <String, String>{}),
              ),
            ],
          ),
          if (canExport) ...<Widget>[
            const SizedBox(height: DVStudioStyle.space3),
            Wrap(
              spacing: DVStudioStyle.space2,
              runSpacing: DVStudioStyle.space2,
              children: <Widget>[
                DVStudioControl(
                  key: const ValueKey<String>('dv-studio-activity-export-csv'),
                  label: 'Download this view as CSV',
                  icon: Icons.download_outlined,
                  enabled: true,
                  onTap: () => _export('csv'),
                ),
                DVStudioControl(
                  key: const ValueKey<String>('dv-studio-activity-export-json'),
                  label: 'Download as JSON',
                  icon: Icons.data_object,
                  enabled: true,
                  onTap: () => _export('json'),
                ),
              ],
            ),
          ],
          const SizedBox(height: DVStudioStyle.space5),
          if (entries.isEmpty)
            DVStudioStyle.emptyState(
              icon: Icons.history,
              title: 'Nothing here yet',
              message: _filters.values.any((String v) => v.trim().isNotEmpty)
                  ? 'No activity matches these filters.'
                  : 'Edits, publishing, data changes and sign-ins appear here as they happen.',
            )
          else
            DVStudioStyle.card(
              padding: .zero,
              child: Column(
                crossAxisAlignment: .stretch,
                children: <Widget>[
                  for (int i = 0; i < entries.length; i++)
                    _entryRow(entries[i], last: i == entries.length - 1),
                ],
              ),
            ),
          if (pages > 1) ...<Widget>[
            const SizedBox(height: DVStudioStyle.space3),
            Row(
              mainAxisAlignment: .end,
              children: <Widget>[
                DVStudioControl(
                  key: const ValueKey<String>('dv-studio-activity-newer'),
                  label: 'Newer',
                  icon: Icons.chevron_left,
                  enabled: _page > 1,
                  onTap: () => _show(_filters, page: _page - 1),
                ),
                const SizedBox(width: DVStudioStyle.space2),
                DVStudioStyle.caption('Page $_page of $pages'),
                const SizedBox(width: DVStudioStyle.space2),
                DVStudioControl(
                  key: const ValueKey<String>('dv-studio-activity-older'),
                  label: 'Older',
                  icon: Icons.chevron_right,
                  enabled: _page < pages,
                  onTap: () => _show(_filters, page: _page + 1),
                ),
              ],
            ),
          ],
          const SizedBox(height: DVStudioStyle.space6),
          DVStudioStyle.overline('How long entries are kept'),
          const SizedBox(height: DVStudioStyle.space2),
          Row(
            children: <Widget>[
              SizedBox(
                width: 160,
                child: DVStudioTextInput(
                  key: ValueKey<String>('dv-studio-activity-retention-$_fields-${list['retentionDays']}'),
                  value: _retention,
                  label: 'Days',
                  semanticLabel: 'Days entries are kept',
                  onChanged: canEdit ? (String value) => _retention = value : null,
                  onSubmitted: canEdit ? (_) => unawaited(_saveRetention()) : null,
                ),
              ),
              const SizedBox(width: DVStudioStyle.space2),
              DVStudioControl(
                key: const ValueKey<String>('dv-studio-activity-retention-save'),
                label: 'Save',
                icon: Icons.save_outlined,
                enabled: canEdit && !_busy,
                onTap: () => unawaited(_saveRetention()),
              ),
            ],
          ),
          const SizedBox(height: DVStudioStyle.space2),
          DVStudioStyle.caption(canEdit
              ? 'Older entries are removed. Shortening this removes them now.'
              : "Only the application's owner can change this."),
          if (_notice != null) ...<Widget>[
            const SizedBox(height: DVStudioStyle.space2),
            DVStudioStyle.body(_notice!, color: DVStudioStyle.success),
          ],
          if (_error != null) ...<Widget>[
            const SizedBox(height: DVStudioStyle.space2),
            DVStudioStyle.body(_error!, color: DVStudioStyle.danger),
          ],
        ],
      ),
    );
  }

  Future<void> _pickKind(BuildContext context) async {
    final RenderObject? box = context.findRenderObject();
    final OverlayState? overlay = Overlay.maybeOf(context);
    final RenderObject? overlayBox = overlay?.context.findRenderObject();
    if (box is! RenderBox || overlayBox is! RenderBox) return;
    final Offset origin = box.localToGlobal(Offset.zero, ancestor: overlayBox);
    final String? picked = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(origin & box.size, Offset.zero & overlayBox.size),
      items: <PopupMenuItem<String>>[
        const PopupMenuItem<String>(value: '', child: Text('Everything')),
        for (final Map<String, Object?> kind in _kinds)
          PopupMenuItem<String>(value: '${kind['id']}', child: Text('${kind['label']}')),
      ],
    );
    if (picked == null) return;
    _show(<String, String>{..._filters, 'kind': picked});
  }

  Widget _entryRow(Map<String, Object?> entry, {required bool last}) {
    final String id = '${entry['id']}';
    final String who = '${entry['email'] ?? entry['userId'] ?? 'Nobody signed in'}';
    return Container(
      padding: const .symmetric(horizontal: DVStudioStyle.space3, vertical: DVStudioStyle.space2),
      decoration: BoxDecoration(
        border: last ? null : const Border(bottom: BorderSide(color: DVStudioStyle.line)),
      ),
      child: Row(
        crossAxisAlignment: .center,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: .start,
              children: <Widget>[
                DVStudioStyle.body('${entry['summary'] ?? ''}'),
                const SizedBox(height: 2),
                DVStudioStyle.caption(<String>[
                  _when(entry['at']),
                  who,
                  '${entry['kindLabel'] ?? entry['kind']}',
                  if ('${entry['source'] ?? ''}'.isNotEmpty) 'from ${entry['source']}',
                ].join(' · ')),
              ],
            ),
          ),
          DVStudioIconButton(
            key: ValueKey<String>('dv-studio-activity-open-$id'),
            icon: Icons.chevron_right,
            tooltip: 'Open this entry',
            onTap: () => _openEntry(id),
          ),
        ],
      ),
    );
  }

  void _openEntry(String id) {
    final void Function(String?)? select = widget.onSelect;
    if (select != null) {
      select(id);
      return;
    }
    setState(() => _entry = null);
    unawaited(() async {
      try {
        final Map<String, Object?> entry = await widget.client.activityEntry(id);
        if (mounted) setState(() => _entry = entry);
      } on Object catch (error) {
        if (mounted) setState(() => _error = '$error');
      }
    }());
  }

  Widget _entryView(Map<String, Object?> entry) {
    final Map<Object?, Object?> changes =
        (entry['changes'] as Map?) ?? const <Object?, Object?>{};
    final String about = <Object?>[entry['screen'], entry['object']]
        .whereType<String>()
        .where((String s) => s.isNotEmpty)
        .join(' / ');
    final Object? href = entry['href'];
    Widget line(String label, String value) => value.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const .only(bottom: DVStudioStyle.space2),
            child: Row(
              crossAxisAlignment: .start,
              children: <Widget>[
                SizedBox(width: 120, child: DVStudioStyle.caption(label)),
                Expanded(child: DVStudioStyle.body(value)),
              ],
            ),
          );
    return SingleChildScrollView(
      padding: const .all(DVStudioStyle.space5),
      child: Column(
        crossAxisAlignment: .stretch,
        children: <Widget>[
          Align(
            alignment: .centerLeft,
            child: DVStudioControl(
              key: const ValueKey<String>('dv-studio-activity-back'),
              label: 'All activity',
              icon: Icons.arrow_back,
              enabled: true,
              onTap: () => widget.onSelect == null
                  ? setState(() {
                      _entry = null;
                      unawaited(_load());
                    })
                  : widget.onSelect!(null),
            ),
          ),
          const SizedBox(height: DVStudioStyle.space4),
          DVStudioStyle.title('${entry['summary'] ?? ''}'),
          const SizedBox(height: DVStudioStyle.space4),
          DVStudioStyle.card(
            child: Column(
              crossAxisAlignment: .stretch,
              children: <Widget>[
                line('When', _when(entry['at'])),
                line('What', '${entry['kindLabel'] ?? entry['kind']}'),
                line('Who', '${entry['email'] ?? ''}'),
                line('Account id', '${entry['userId'] ?? ''}'),
                line('From', '${entry['source'] ?? ''}'),
                line('About', about),
              ],
            ),
          ),
          if (href is String && widget.open != null) ...<Widget>[
            const SizedBox(height: DVStudioStyle.space3),
            Align(
              alignment: .centerLeft,
              child: DVStudioControl(
                key: const ValueKey<String>('dv-studio-activity-object'),
                label: 'Open $about',
                icon: Icons.open_in_new,
                enabled: true,
                onTap: () => widget.open!(href),
              ),
            ),
          ],
          if (changes.isNotEmpty) ...<Widget>[
            const SizedBox(height: DVStudioStyle.space5),
            DVStudioStyle.heading('What changed'),
            const SizedBox(height: DVStudioStyle.space3),
            DVStudioStyle.card(
              child: Column(
                crossAxisAlignment: .stretch,
                children: <Widget>[
                  for (final MapEntry<Object?, Object?> change in changes.entries)
                    () {
                      final Map<Object?, Object?> value = change.value is Map
                          ? change.value! as Map
                          : const <Object?, Object?>{};
                      final bool hidden = value['redacted'] == true;
                      return line(
                        '${change.key}',
                        hidden
                            ? 'Changed (sensitive, so the values are not kept)'
                            : '${value['from'] ?? '(empty)'}  →  ${value['to'] ?? '(empty)'}',
                      );
                    }(),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
