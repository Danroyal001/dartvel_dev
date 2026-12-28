import 'dart:async';
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart' show DVOrder, DVRow, DVWhere;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import '../../dartvel_flutter.dart';

/// A column of a model's admin table: how a cell reads, and what the
/// database is asked when a person sorts, searches or filters by it.
///
/// The generator writes one per field a person may see, each with its
/// model's own typed field (`row.title`), so a sort, a search or a filter
/// runs in the database on every engine, never over rows already read.
class DVAdminColumn<T> extends DVDataColumn<T> {
  const DVAdminColumn({
    required super.name,
    required super.label,
    required super.cell,
    this.order,
    this.match,
    this.where,
    this.set,
    super.values,
  }) : super(sortable: order != null, filterable: where != null);

  /// The order by this column; null when it cannot be sorted by.
  final DVOrder<T> Function(DVRow<T> row, bool descending)? order;

  /// Whether a record matches typed [text]; the search asks every column
  /// that has one, and a record matching any of them is found.
  final DVWhere<T> Function(DVRow<T> row, String text)? match;

  /// The records whose value is [value], for a filter.
  final DVWhere<T> Function(DVRow<T> row, String value)? where;

  /// [model] with this column set to [value], for an action on several
  /// records at once: Publish sets a `published` column to true.
  final T Function(T model, String value)? set;
}

/// A table's choices kept on this device, for the person signed in: the
/// columns they hid on an admin table come back on their next visit, and a
/// second person on the same device has their own.
class DVDeviceDataTablePreferences implements DVDataTablePreferences {
  const DVDeviceDataTablePreferences();

  String _path(String name) {
    final String who = const DVAuth().currentUser?.id ?? 'anyone';
    final String safe = '$who/$name'.replaceAll(RegExp(r'[^A-Za-z0-9_./-]'), '_');
    return 'dartvel/tables/$safe.json';
  }

  @override
  Future<Map<String, Object?>?> read(String name) async {
    try {
      final Object? kept = jsonDecode(
          utf8.decode(await DV.Platform.fileStorage.get(_path(name))));
      return kept is Map ? kept.cast<String, Object?>() : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String name, Map<String, Object?> value) =>
      DV.Platform.fileStorage
          .put(_path(name), utf8.encode(jsonEncode(value)), contentType: 'application/json');
}

/// Generated CRUD admin for one model.
///
/// The model supplies the four operations — list, blank, save, delete — and
/// its own generated form; this is the screen around them. It is deliberately
/// not model-aware: every type-specific decision arrives as a callback, so
/// the generator emits one call rather than a screen per model.
///
/// Every action is asked of `DV.Auth.authorization` as `T.create`,
/// `T.update` or `T.delete` on the record it would touch. An action the
/// policy refuses is not drawn, and each is asked again at the moment it
/// writes, so a button drawn before a role was removed still writes nothing.
/// An action no policy answers is refused, as every unanswered policy is.
class DVModelAdmin<T> extends StatefulWidget {
  /// Who the policy is asked about: the application's own user, such as the
  /// generated `User` a policy written the specification's way takes.
  ///
  /// Null asks about `DV.Auth.currentUser`, which suits a policy written
  /// against `DVAuthUser` or `Object?`. A caller the policy cannot take is
  /// refused rather than cast. One given here is never exchanged for the
  /// session user when the policy cannot take it, because that would answer
  /// for somebody the application did not name.
  final Object? as;

  /// What the model is called, for the heading.
  final String title;

  /// Every stored record. The admin of a model that can page uses
  /// [loadPage] instead, which reads one page at a time.
  final Future<List<T>> Function()? load;

  /// One page of records and the count of them all: the admin reads
  /// [perPage] at a time and moves between pages, rather than loading every
  /// record to show a screenful. When both are given, this wins.
  final Future<DVPaginator<T>> Function(int page, int perPage)? loadPage;

  /// How many records a page holds.
  final int perPage;

  /// The model's query. Given with [columns], the list is a table a person
  /// searches, filters, sorts and pages through, each asked of the
  /// database, with actions on the records they tick.
  final DVQuery<T>? query;

  /// The table's columns; see [query].
  final List<DVAdminColumn<T>>? columns;

  /// Actions of the application's own on the ticked records, offered after
  /// Delete, Download and the ones a column's `set` makes.
  final List<DVDataAction<T>> actions;

  /// Where the columns a person hid are kept; this device by default.
  final DVDataTablePreferences preferences;

  /// Upserts a record. Returns what was stored.
  final Future<T> Function(T model) save;

  /// Removes a record.
  final Future<void> Function(T model) destroy;

  /// A new, empty record — what "New" opens.
  final T Function() blank;

  /// How a record is identified in the list.
  final String Function(T model) label;

  /// The model's generated form, wired to call [onSubmit] with the edited
  /// value.
  final Widget Function(T model, void Function(T edited) onSubmit) form;

  const DVModelAdmin({
    super.key,
    this.as,
    required this.title,
    this.load,
    this.loadPage,
    this.perPage = 25,
    this.query,
    this.columns,
    this.actions = const <Never>[],
    this.preferences = const DVDeviceDataTablePreferences(),
    required this.save,
    required this.destroy,
    required this.blank,
    required this.label,
    required this.form,
  }) : assert(load != null || loadPage != null, 'give load or loadPage');

  @override
  State<DVModelAdmin<T>> createState() => _DVModelAdminState<T>();
}

class _DVModelAdminState<T> extends State<DVModelAdmin<T>> {
  List<T> _records = <T>[];
  int _page = 1;
  int _lastPage = 1;
  int _total = 0;
  T? _editing;
  String? _error;
  String? _notice;
  bool _loading = true;

  /// Whether the editor holds a record that is not stored yet, so saving it
  /// is a create rather than an update.
  bool _editingIsNew = false;

  /// What the policy answered for the screen as drawn. Null is not answered
  /// yet, and nothing is offered until it is.
  bool _mayCreate = false;
  bool? _maySave;
  bool? _mayDelete;

  String get _saveAction => _editingIsNew ? 'create' : 'update';

  /// Whether the list is the table: the model gave its query and columns.
  bool get _tabled => widget.query != null && widget.columns != null;

  /// The table as a person is looking at it, and the page it names.
  late DVDataView _view = DVDataView(perPage: widget.perPage);
  List<T>? _rows;
  int _rowTotal = 0;
  String? _tableError;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() => _tabled ? _readView() : _reload();

  /// The model's query narrowed to [view]: searched across every column
  /// that can be, filtered, and sorted, all by the database.
  DVQuery<T> _matching(DVDataView view) {
    final List<DVAdminColumn<T>> columns = widget.columns!;
    DVQuery<T> query = widget.query!;
    final String search = view.search.trim();
    if (search.isNotEmpty) {
      final List<DVAdminColumn<T>> searched = <DVAdminColumn<T>>[
        for (final DVAdminColumn<T> column in columns)
          if (column.match != null) column,
      ];
      if (searched.isNotEmpty) {
        query = query.where((DVRow<T> row) => searched
            .map((DVAdminColumn<T> column) => column.match!(row, search))
            .reduce((DVWhere<T> a, DVWhere<T> b) => a | b));
      }
    }
    for (final (String name, String value) in view.filterPairs) {
      final DVAdminColumn<T>? column =
          columns.where((DVAdminColumn<T> c) => c.name == name).firstOrNull;
      final DVWhere<T> Function(DVRow<T>, String)? where = column?.where;
      if (where == null) {
        throw StateError('$T cannot be filtered by $name.');
      }
      query = query.where((DVRow<T> row) => where(row, value));
    }
    final DVAdminColumn<T>? sortBy = columns
        .where((DVAdminColumn<T> c) => c.name == view.sort && c.order != null)
        .firstOrNull;
    if (sortBy != null) {
      query = query.orderBy(
          (DVRow<T> row) => <DVOrder<T>>[sortBy.order!(row, view.descending)]);
    }
    return query;
  }

  /// Reads the page [_view] names, and draws it when it is still the one
  /// asked for by the time the database answers.
  Future<void> _readView() async {
    final DVDataView asked = _view;
    try {
      final DVPaginator<T> page =
          await _matching(asked).paginate(page: asked.page, perPage: asked.perPage);
      final bool mayCreate = await _may('create', widget.blank());
      if (!mounted || asked != _view) return;
      // A page that emptied (its last records deleted) steps back.
      if (page.items.isEmpty && asked.page > 1 && asked.page > page.lastPage) {
        _view = asked.copyWith(page: page.lastPage);
        return await _readView();
      }
      setState(() {
        _rows = page.items;
        _rowTotal = page.total;
        _mayCreate = mayCreate;
        _loading = false;
        _tableError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _tableError = '$error';
      });
    }
  }

  void _showView(DVDataView next) {
    setState(() => _view = next);
    unawaited(_readView());
  }

  /// What was done to [done] records, and why [refused] were left alone.
  String _said(String verb, int done, int refused) {
    String count(int n) => '$n ${n == 1 ? 'record' : 'records'}';
    final String did = '$verb ${count(done)}.';
    return refused == 0
        ? did
        : '$did ${count(refused)} not allowed, so left as ${refused == 1 ? 'it was' : 'they were'}.';
  }

  /// Delete, Download, a Publish or Set for each column that can be set,
  /// then the application's own. Each record is asked of the policy on its
  /// own, at the moment it is written, as one edit is.
  List<DVDataAction<T>> _tableActions() {
    final List<DVDataAction<T>> actions = <DVDataAction<T>>[
      DVDataAction<T>(
        id: 'delete',
        label: 'Delete',
        icon: Icons.delete_outline,
        destructive: true,
        confirm: (int count) =>
            'The ${widget.title} ${count == 1 ? 'record' : 'records'} ticked '
            'on this page ${count == 1 ? 'goes' : 'go'} for good.',
        run: (List<T> rows) async {
          int done = 0;
          int refused = 0;
          for (final T row in rows) {
            if (!await _may('delete', row)) {
              refused++;
              continue;
            }
            await widget.destroy(row);
            done++;
            if (mounted && identical(_editing, row)) {
              setState(() => _editing = null);
            }
          }
          return _said('Deleted', done, refused);
        },
      ),
      DVDataAction<T>(
        id: 'export',
        label: 'Download',
        icon: Icons.download_outlined,
        wholeList: true,
        run: (List<T> rows) async {
          // Nothing ticked is the whole list as searched and filtered,
          // every page of it, up to a size a spreadsheet opens.
          final List<T> chosen =
              rows.isNotEmpty ? rows : await _matching(_view).limit(10000).all();
          await dvDataTableSaveCsv(
              '${widget.title}.csv', dvDataTableCsv<T>(widget.columns!, chosen));
          return 'Downloaded ${chosen.length} ${chosen.length == 1 ? 'record' : 'records'}.';
        },
      ),
    ];
    for (final DVAdminColumn<T> column in widget.columns!) {
      final T Function(T, String)? set = column.set;
      final List<String>? values = column.values;
      if (set == null || values == null || values.length > 6) continue;
      final bool published = column.name == 'published';
      for (final String value in values) {
        actions.add(DVDataAction<T>(
          id: 'set-${column.name}-$value',
          label: published
              ? (value == 'true' ? 'Publish' : 'Unpublish')
              : 'Set ${column.label} to $value on',
          icon: published
              ? (value == 'true' ? Icons.public : Icons.public_off)
              : Icons.edit_outlined,
          run: (List<T> rows) async {
            int done = 0;
            int refused = 0;
            for (final T row in rows) {
              if (!await _may('update', row)) {
                refused++;
                continue;
              }
              await widget.save(set(row, value));
              done++;
            }
            return _said('Changed', done, refused);
          },
        ));
      }
    }
    return <DVDataAction<T>>[...actions, ...widget.actions];
  }

  /// Whether the policy for [action] allows it on [record], asked now.
  ///
  /// Never a cast: `canAction` refuses a caller or a resource the policy
  /// cannot take, and says why once. A policy that throws has not said yes.
  Future<bool> _may(String action, T record) async {
    final Object? caller = widget.as ?? const DVAuth().currentUser;
    try {
      return await const DVAuthAuthorization()
          .canAction(caller, '$T.$action', resource: record);
    } catch (_) {
      return false;
    }
  }

  /// Opens [record] in the editor and asks what may be done with it.
  void _open(T record, {required bool isNew}) {
    setState(() {
      _editing = record;
      _editingIsNew = isNew;
      _maySave = null;
      _mayDelete = null;
      _notice = null;
    });
    unawaited(_ask(record, isNew: isNew));
  }

  Future<void> _ask(T record, {required bool isNew}) async {
    final bool maySave = await _may(isNew ? 'create' : 'update', record);
    final bool mayDelete = await _may('delete', record);
    // Answered for a record the editor no longer holds.
    if (!mounted || !identical(_editing, record)) return;
    setState(() {
      _maySave = maySave;
      _mayDelete = mayDelete;
    });
  }

  Future<void> _goTo(int page) {
    _page = page;
    return _reload();
  }

  Future<void> _reload() async {
    try {
      final List<T> records;
      final DVPaginator<T>? pageOf = widget.loadPage == null
          ? null
          : await widget.loadPage!(_page, widget.perPage);
      if (pageOf != null) {
        records = pageOf.items;
        _lastPage = pageOf.lastPage;
        _total = pageOf.total;
        // A page that emptied (its last record deleted) steps back.
        if (records.isEmpty && _page > 1 && _page > pageOf.lastPage) {
          _page = pageOf.lastPage;
          return _reload();
        }
      } else {
        records = await widget.load!();
      }
      final bool mayCreate = await _may('create', widget.blank());
      if (!mounted) return;
      setState(() {
        _records = records;
        _mayCreate = mayCreate;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      // An unmigrated table is the normal state of a fresh app. Showing an
      // empty list for it would read as "you have no records".
      setState(() {
        _loading = false;
        _error = '$error';
      });
    }
  }

  Future<void> _save(T edited) async {
    final T? editing = _editing;
    if (editing == null) return;
    // A create is asked about what it would store. An update is asked about
    // the stored record, because ownership is judged on what exists: typing
    // somebody else's value into the form must not make a record editable.
    final String action = _saveAction;
    if (!await _may(action, _editingIsNew ? edited : editing)) {
      if (!mounted) return;
      setState(() {
        _maySave = false;
        _error = null;
        _notice = '$T.$action is not allowed.';
      });
      return;
    }
    try {
      await widget.save(edited);
      if (!mounted) return;
      _open(edited, isNew: false);
      setState(() {
        _notice = 'Saved.';
        _error = null;
      });
      await _refresh();
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  Future<void> _delete() async {
    final editing = _editing;
    if (editing == null) return;
    if (!await _may('delete', editing)) {
      if (!mounted) return;
      setState(() {
        _mayDelete = false;
        _error = null;
        _notice = '$T.delete is not allowed.';
      });
      return;
    }
    try {
      await widget.destroy(editing);
      if (!mounted) return;
      setState(() {
        _editing = null;
        _notice = 'Deleted.';
        _error = null;
      });
      await _refresh();
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return DVText('Loading ${widget.title}…');
    final editing = _editing;
    if (_tabled) {
      return LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          // Beside the table where there is room for both; on a phone the
          // record takes the screen, and Close goes back to the table.
          if (editing == null) return _table();
          if (box.maxWidth < 900) return _editor(editing);
          return DVBox.row(<Widget>[
            Expanded(flex: 3, child: _table()),
            Expanded(flex: 2, child: _editor(editing)),
          ]);
        },
      );
    }
    return DVBox.row(<Widget>[
      Expanded(flex: 2, child: _list()),
      if (editing != null)
        Expanded(flex: 5, child: _editor(editing))
      else
        Expanded(
          flex: 5,
          child: DVText('Select or create a ${widget.title} to edit.'),
        ),
    ]);
  }

  Widget _list() {
    return DVBox.scrollableList(<Widget>[
      DVText(widget.title)
          .modifier(const DVModifier().fontSize(20).fontWeight(.bold)),
      if (_error != null) DVText('Could not read ${widget.title}: $_error'),
      if (_notice != null) DVText(_notice!),
      for (final record in _records)
        GestureDetector(
          key: ValueKey<String>('dv-admin-record-${widget.label(record)}'),
          // Editing reads the record already listed rather than fetching it
          // again, so the form cannot disagree with the row that opened it.
          onTap: () => _open(record, isNew: false),
          child: DVText(widget.label(record)),
        ),
      if (_records.isEmpty && _error == null)
        DVText('No ${widget.title} records yet.'),
      if (widget.loadPage != null && _lastPage > 1)
        DVBox.wrapLine(<Widget>[
          if (_page > 1)
            GestureDetector(
              key: const ValueKey<String>('dv-admin-previous'),
              onTap: () => _goTo(_page - 1),
              child: const DVText('Previous'),
            ),
          DVText('Page $_page of $_lastPage ($_total in all)'),
          if (_page < _lastPage)
            GestureDetector(
              key: const ValueKey<String>('dv-admin-next'),
              onTap: () => _goTo(_page + 1),
              child: const DVText('Next'),
            ),
        ]),
      if (_mayCreate)
        GestureDetector(
          key: const ValueKey<String>('dv-admin-new'),
          onTap: () => _open(widget.blank(), isNew: true),
          child: const DVText('New'),
        ),
    ]);
  }

  Widget _table() {
    return DVBox.scrollableList(<Widget>[
      DVBox.wrapLine(<Widget>[
        DVText(widget.title)
            .modifier(const DVModifier().fontSize(20).fontWeight(.bold)),
        if (_mayCreate)
          GestureDetector(
            key: const ValueKey<String>('dv-admin-new'),
            onTap: () => _open(widget.blank(), isNew: true),
            child: DVText('New ${widget.title}'),
          ),
      ]),
      if (_error != null) DVText('Could not save ${widget.title}: $_error'),
      if (_notice != null) DVText(_notice!),
      DVDataTable<T>(
        name: widget.title,
        noun: widget.title,
        keyPrefix: 'dv-admin',
        rowKeyPrefix: 'dv-admin-record',
        columns: widget.columns!,
        view: _view,
        onViewChanged: _showView,
        rows: _rows,
        total: _rowTotal,
        error: _tableError,
        keyOf: widget.label,
        selectedKey: _editing == null || _editingIsNew ? null : widget.label(_editing as T),
        onOpen: (T record) => _open(record, isNew: false),
        actions: _tableActions(),
        preferences: widget.preferences,
        onChanged: () => unawaited(_readView()),
      ),
    ]);
  }

  Widget _editor(T editing) {
    return DVBox.scrollableList(<Widget>[
      DVBox.wrapLine(<Widget>[
        DVText(widget.label(editing)).modifier(
            const DVModifier().fontSize(18).fontWeight(.bold)),
        if (_mayDelete == true)
          GestureDetector(
            key: const ValueKey<String>('dv-admin-delete'),
            onTap: _delete,
            child: const DVText('Delete'),
          ),
        GestureDetector(
          key: const ValueKey<String>('dv-admin-close'),
          onTap: () => setState(() {
            _editing = null;
            _notice = null;
          }),
          child: const DVText('Close'),
        ),
      ]),
      if (_maySave == false)
        DVText('$T.$_saveAction is not allowed, so this record is read only.'),
      // Keyed by the record being edited so opening a different one rebuilds
      // the form rather than reusing the previous record's field state. A
      // record the policy will not let save is shown without Save, since a
      // DVForm with no onSubmit is a display.
      KeyedSubtree(
        key: ValueKey<String>('dv-admin-form-${widget.label(editing)}'),
        child: _maySave == true
            ? widget.form(editing, _save)
            : DVForm<T>(editing),
      ),
    ]);
  }
}
