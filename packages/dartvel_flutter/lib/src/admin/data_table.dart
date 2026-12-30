/// The records table every admin screen in Dartvel draws: Studio's records
/// list and a data model's generated `Model.Admin()`.
///
/// One component, so the two cannot drift apart: a search that is asked of
/// the server, a filter by a field's value, a header that sorts each column,
/// a menu that hides and shows columns (kept for the person who chose them),
/// a box to tick each row, actions on everything ticked -- delete, publish,
/// download as a spreadsheet, or one the application adds -- and numbered
/// pages read one at a time from the server.
///
/// The table does not read records itself. Its owner holds the [DVDataView]
/// (Studio keeps it in the address, so a filtered, sorted page is a link and
/// Back undoes a sort), reads the page that view names, and hands the rows
/// back. Everything a person does in the table arrives as a new view through
/// [DVDataTable.onViewChanged], or as an action run on the ticked rows.
library;

import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../../dartvel_flutter.dart';

/// How a filter compares a field with its value. [code] is how the address
/// writes it (`field.ne:value`; "is" is plain `field:value`), [words] how a
/// person reads it.
enum DVDataFilterOp {
  isEqual('eq', 'is'),
  isNot('ne', 'is not'),
  lessThan('lt', 'is less than'),
  moreThan('gt', 'is more than'),
  contains('contains', 'contains'),
  oneOf('in', 'is one of');

  const DVDataFilterOp(this.code, this.words);

  final String code;
  final String words;

  /// The operator [code] names, or null.
  static DVDataFilterOp? of(String code) =>
      values.where((DVDataFilterOp op) => op.code == code).firstOrNull;

  /// `field:value` or `field.op:value`, as the address writes a filter.
  String filter(String field, String value) =>
      this == isEqual ? '$field:$value' : '$field.$code:$value';
}

/// How a person is looking at a list of records: what they searched for,
/// the filters, the column it is sorted by and which way, and the page.
///
/// It is the address as much as the screen's state: [address] is what a
/// list puts after `?`, and [DVDataView.fromAddress] reads it back.
@immutable
class DVDataView {
  const DVDataView({
    this.search = '',
    this.filters = const <String>[],
    this.sort,
    this.descending = false,
    this.page = 1,
    this.perPage = pageSize,
  });

  /// The list as the address names it. Anything it cannot read is left at
  /// its default rather than refused: a hand-edited link still opens.
  factory DVDataView.fromAddress(
    Map<String, List<String>> query, {
    int perPage = pageSize,
  }) {
    final String? sort = query['sort']?.firstOrNull;
    return DVDataView(
      search: query['q']?.firstOrNull ?? '',
      filters: <String>[
        for (final String filter in query['filter'] ?? const <String>[])
          if (filter.indexOf(':') > 0) filter,
      ],
      sort: sort == null || sort.isEmpty ? null : sort,
      descending: query['order']?.firstOrNull == 'desc',
      page: math.max(1, int.tryParse(query['page']?.firstOrNull ?? '') ?? 1),
      perPage: perPage,
    );
  }

  /// How many records a page shows unless a list says otherwise.
  static const int pageSize = 50;

  /// What is searched for in every field that may be seen.
  final String search;

  /// `field:value`, each of which a record must match.
  final List<String> filters;

  /// The field the list is sorted by, or null for the order the records are
  /// kept in.
  final String? sort;
  final bool descending;

  /// Which page, from 1.
  final int page;

  /// How many records a page holds.
  final int perPage;

  int get offset => (page - 1) * perPage;

  /// The filters as `(field, operator, value)`, each a record must match.
  /// A filter whose operator is not one this table knows is left out.
  List<(String, DVDataFilterOp, String)> get filterParts =>
      <(String, DVDataFilterOp, String)>[
        for (final String filter in filters)
          if (filter.indexOf(':') case final int colon when colon > 0)
            if (_filterPart(filter.substring(0, colon), filter.substring(colon + 1))
                case final (String, DVDataFilterOp, String) part)
              part,
      ];

  static (String, DVDataFilterOp, String)? _filterPart(String left, String value) {
    final int dot = left.indexOf('.');
    if (dot < 0) return (left, DVDataFilterOp.isEqual, value);
    final DVDataFilterOp? op = DVDataFilterOp.of(left.substring(dot + 1));
    return op == null ? null : (left.substring(0, dot), op, value);
  }

  /// The filters as `(field, value)` pairs.
  List<(String, String)> get filterPairs => <(String, String)>[
        for (final String filter in filters)
          if (filter.indexOf(':') case final int colon when colon > 0)
            (filter.substring(0, colon), filter.substring(colon + 1)),
      ];

  DVDataView copyWith({
    String? search,
    List<String>? filters,
    String? sort,
    bool? descending,
    int? page,
    int? perPage,
  }) =>
      DVDataView(
        search: search ?? this.search,
        filters: filters ?? this.filters,
        sort: sort ?? this.sort,
        descending: descending ?? this.descending,
        page: page ?? this.page,
        perPage: perPage ?? this.perPage,
      );

  /// The address's query: only what differs from the plain list, so the
  /// plain list's address is the model's own.
  Map<String, List<String>> get address => <String, List<String>>{
        if (sort != null) 'sort': <String>[sort!],
        if (sort != null) 'order': <String>[descending ? 'desc' : 'asc'],
        if (filters.isNotEmpty) 'filter': filters,
        if (search.trim().isNotEmpty) 'q': <String>[search.trim()],
        if (page > 1) 'page': <String>['$page'],
      };

  /// The query a records API reads: the same list, as an offset and a limit
  /// rather than a page.
  String get serverQuery => Uri(queryParameters: <String, Object>{
        if (search.trim().isNotEmpty) 'q': search.trim(),
        if (filters.isNotEmpty) 'filter': filters,
        if (sort != null) 'sort': sort!,
        if (sort != null) 'order': descending ? 'desc' : 'asc',
        'offset': '$offset',
        'limit': '$perPage',
      }).query;

  @override
  bool operator ==(Object other) =>
      other is DVDataView &&
      other.search == search &&
      listEquals(other.filters, filters) &&
      other.sort == sort &&
      other.descending == descending &&
      other.page == page &&
      other.perPage == perPage;

  @override
  int get hashCode => Object.hash(
      search, Object.hashAll(filters), sort, descending, page, perPage);
}

/// One column of a [DVDataTable].
class DVDataColumn<R> {
  const DVDataColumn({
    required this.name,
    required this.label,
    required this.cell,
    this.sortable = true,
    this.filterable = true,
    this.values,
    this.operators,
  });

  /// The field's name: what a sort or a filter names.
  final String name;

  /// What a person reads over the column.
  final String label;

  /// The cell's words for [row].
  final String Function(R row) cell;

  /// Whether its header sorts the list.
  final bool sortable;

  /// Whether the list can be filtered by it.
  final bool filterable;

  /// The values a filter offers to pick from -- an enum's, yes and no --
  /// or null for a field whose value is typed.
  final List<String>? values;

  /// How a filter may compare it, or null for what suits it: is, is not and
  /// is one of for a field with [values], every operator otherwise.
  final List<DVDataFilterOp>? operators;

  /// The operators a filter offers for this column.
  List<DVDataFilterOp> get filterOperators =>
      operators ??
      (values != null
          ? const <DVDataFilterOp>[
              DVDataFilterOp.isEqual,
              DVDataFilterOp.isNot,
              DVDataFilterOp.oneOf,
            ]
          : DVDataFilterOp.values);
}

/// Something done to every record ticked in a [DVDataTable]: delete them,
/// publish them, download them, or what an application adds.
class DVDataAction<R> {
  const DVDataAction({
    required this.id,
    required this.label,
    required this.run,
    this.icon,
    this.confirm,
    this.destructive = false,
    this.wholeList = false,
  });

  /// Names its control: `delete`, `publish`, `export`.
  final String id;

  /// What the control says, a verb a person reads: `Delete`, `Publish`.
  /// The count of ticked records follows it.
  final String label;
  final IconData? icon;

  /// Does it to [rows] and answers what to tell the person, or null when
  /// there is nothing to say. A thrown error is shown in its place.
  ///
  /// With [wholeList], [rows] is empty when nothing is ticked: the action is
  /// for every record the list matches, across its pages.
  final Future<String?> Function(List<R> rows) run;

  /// The question asked before it runs, for this many records; null runs it
  /// straight away. Whatever cannot be undone asks.
  final String Function(int count)? confirm;

  /// Drawn as a warning, and its confirming button says what it does.
  final bool destructive;

  /// Offered when nothing is ticked too, for the whole list.
  final bool wholeList;
}

/// Rows a person can put in order: by dragging one by its handle, by moving
/// the focused handle with the up and down arrow keys, or with a screen
/// reader's Move up and Move down actions. The table moves the row at once
/// and hands [onReorder] the page in its new order; the owner writes it and
/// reads the page again. What [onReorder] answers is shown beside the list.
class DVDataReorder<R> {
  const DVDataReorder({required this.label, required this.onReorder});

  /// What a row is called on its handle: "Move Sunrise".
  final String Function(R row) label;

  final Future<String?> Function(List<R> rows) onReorder;
}

/// The numbers a reordered page is written with. [positions] are the order
/// numbers of the rows as they were drawn, lowest first; [order] is, for
/// each place in the new order, the place that row had. The same numbers are
/// handed out again in the new order, so rows on other pages, or outside a
/// filter, keep their places. Where two rows shared a number (records made
/// at the default 0), the page is numbered from its first number instead.
List<int> dvReorderPositions(List<int> positions, List<int> order) {
  if (order.length != positions.length ||
      order.toSet().length != order.length ||
      order.any((int at) => at < 0 || at >= positions.length)) {
    throw ArgumentError.value(order, 'order', 'is not an order of the rows');
  }
  final List<int> sorted = <int>[...positions]..sort();
  bool distinct = true;
  for (int i = 1; i < sorted.length; i++) {
    if (sorted[i] == sorted[i - 1]) distinct = false;
  }
  return <int>[
    for (int i = 0; i < order.length; i++)
      distinct ? sorted[i] : (sorted.isEmpty ? i : sorted.first + i),
  ];
}

/// Something done to one record with one click, on its row: Approve,
/// Reject. Offered on the rows [appliesTo] admits.
class DVDataRowAction<R> {
  const DVDataRowAction({
    required this.id,
    required this.label,
    required this.run,
    this.appliesTo,
  });

  /// Names its control: `<row key>-action-<id>`.
  final String id;

  /// What the button says; the record's name follows it for a screen reader
  /// and in the tooltip: "Approve Ada".
  final String label;

  /// Does it to the row and answers what to tell the person, or null.
  final Future<String?> Function(R row) run;

  /// Whether the row is offered it; every row when null. A comment already
  /// approved is not offered Approve.
  final bool Function(R row)? appliesTo;
}

/// One press that narrows the list to a filter, with how many match:
/// "Waiting (2)". Pressed again, it lets the list go.
class DVDataQuickFilter {
  const DVDataQuickFilter({
    required this.id,
    required this.label,
    required this.filter,
    this.count,
  });

  /// Names its control: `<keyPrefix>-quick-<id>`.
  final String id;
  final String label;

  /// `field:value`, as [DVDataView.filters] holds it.
  final String filter;

  /// How many records match, shown after the label; null when not known.
  final int? count;
}

/// Where a table keeps what its reader chose: the columns they hid.
///
/// Studio keeps it on the server for each signed-in person, so it follows
/// them to another device; an application can keep it wherever it keeps a
/// person's settings.
abstract interface class DVDataTablePreferences {
  Future<Map<String, Object?>?> read(String name);
  Future<void> write(String name, Map<String, Object?> value);
}

/// Preferences kept in memory for as long as the app runs. What a table
/// uses when it is given nowhere else to keep them.
class DVMemoryDataTablePreferences implements DVDataTablePreferences {
  DVMemoryDataTablePreferences();

  final Map<String, Map<String, Object?>> _kept =
      <String, Map<String, Object?>>{};

  @override
  Future<Map<String, Object?>?> read(String name) async => _kept[name];

  @override
  Future<void> write(String name, Map<String, Object?> value) async =>
      _kept[name] = value;
}

/// The records table: see the library's documentation.
class DVDataTable<R> extends StatefulWidget {
  const DVDataTable({
    super.key,
    required this.name,
    required this.noun,
    required this.columns,
    required this.view,
    required this.onViewChanged,
    required this.rows,
    required this.total,
    required this.keyOf,
    this.keyPrefix = 'dv-table',
    this.rowKeyPrefix,
    this.onOpen,
    this.selectedKey,
    this.actions = const <Never>[],
    this.rowActions = const <Never>[],
    this.quickFilters = const <DVDataQuickFilter>[],
    this.rowName,
    this.preferences,
    this.onChanged,
    this.error,
    this.reorder,
  });

  /// Names the table where its reader's choices are kept: one name per list,
  /// such as the data model's.
  final String name;

  /// What a row is, in a person's words, for the search box, the counts and
  /// an empty list: `User` makes "Search User records", "3 User records".
  final String noun;

  final List<DVDataColumn<R>> columns;

  /// The list as it is drawn.
  final DVDataView view;

  /// Called with the list a person asked for: a search, a sort, a filter,
  /// another page. The owner reads that page and draws the table with it.
  final ValueChanged<DVDataView> onViewChanged;

  /// The page [view] names; null while it is being read.
  final List<R>? rows;

  /// How many records match [view] across every page.
  final int total;

  final String Function(R row) keyOf;

  /// Prefix of the keys the controls carry (`<prefix>-search`,
  /// `<prefix>-next`), so a screen with two tables can tell them apart.
  final String keyPrefix;

  /// Prefix of each row's key (`<prefix>-<key>`) and its box
  /// (`<prefix>-check-<key>`); [keyPrefix]`-row` when null.
  final String? rowKeyPrefix;

  /// Opens a row; null when the rows open nothing.
  final void Function(R row)? onOpen;

  /// The row drawn as the one open.
  final String? selectedKey;

  /// What can be done to the ticked rows.
  final List<DVDataAction<R>> actions;

  /// What can be done to one row with one click, on the row itself.
  final List<DVDataRowAction<R>> rowActions;

  /// Presses that narrow the list to a filter, beside the search.
  final List<DVDataQuickFilter> quickFilters;

  /// What a row is called, for a screen reader, its box and its actions:
  /// "Open Ada", "Approve Ada". Its cells, joined, when null.
  final String Function(R row)? rowName;

  /// Where the columns a person hid are kept; null keeps them for as long as
  /// the table is on screen.
  final DVDataTablePreferences? preferences;

  /// Called after an action ran, so the owner reads the page again.
  final VoidCallback? onChanged;

  /// Why the page could not be read, shown in place of the rows.
  final String? error;

  /// Lets the rows be put in order; null when their order is not a
  /// person's to set (or the list is sorted by something else).
  final DVDataReorder<R>? reorder;

  @override
  State<DVDataTable<R>> createState() => _DVDataTableState<R>();
}

class _DVDataTableState<R> extends State<DVDataTable<R>> {
  late String _typed = widget.view.search;
  Timer? _searchWait;

  /// The rows ticked on this page, by key.
  final Set<String> _chosen = <String>{};

  /// Which field the filter is being made for, before a value is chosen.
  String? _filterField;

  /// How that filter compares, before a value is chosen.
  DVDataFilterOp _filterOp = DVDataFilterOp.isEqual;

  /// The views this reader saved, by name: each a list's address.
  Map<String, String> _views = <String, String>{};

  /// The columns this reader hid, by name.
  Set<String> _hidden = <String>{};

  /// What the last action said, beside the list.
  String? _notice;
  bool _noticeIsProblem = false;

  /// An action is running; the controls wait for it.
  bool _busy = false;

  /// The page in the order a person just moved it to, drawn until the owner
  /// hands back the page as written.
  List<R>? _moved;

  String get _rowPrefix => widget.rowKeyPrefix ?? '${widget.keyPrefix}-row';
  String get _preferenceName => 'table:${widget.name}';

  @override
  void initState() {
    super.initState();
    unawaited(_readPreferences());
  }

  @override
  void didUpdateWidget(DVDataTable<R> old) {
    super.didUpdateWidget(old);
    if (old.name != widget.name) {
      _hidden = <String>{};
      _views = <String, String>{};
      _filterField = null;
      unawaited(_readPreferences());
    }
    if (old.view != widget.view) {
      // Another list: Back after a sort, or a link pasted over this one.
      // What was ticked was ticked on the other list.
      if (widget.view.search != old.view.search) _typed = widget.view.search;
      if (old.view.filters.isNotEmpty || widget.view.filters.isNotEmpty) {
        _filterField = null;
      }
      _chosen.clear();
    }
    if (!identical(old.rows, widget.rows)) _moved = null;
    final List<R>? rows = widget.rows;
    if (rows != null) {
      final Set<String> keys = <String>{for (final R row in rows) widget.keyOf(row)};
      _chosen.removeWhere((String key) => !keys.contains(key));
    }
  }

  @override
  void dispose() {
    _searchWait?.cancel();
    super.dispose();
  }

  Future<void> _readPreferences() async {
    final DVDataTablePreferences? preferences = widget.preferences;
    if (preferences == null) return;
    try {
      final Map<String, Object?>? kept =
          await preferences.read(_preferenceName);
      final Object? hidden = kept?['hidden'];
      final Object? views = kept?['views'];
      if (!mounted) return;
      setState(() {
        if (hidden is List) _hidden = <String>{for (final Object? h in hidden) '$h'};
        if (views is Map) {
          _views = <String, String>{
            for (final MapEntry<Object?, Object?> view in views.entries)
              '${view.key}': '${view.value}',
          };
        }
      });
    } catch (_) {
      // A choice that could not be read is the table as it comes; nothing
      // a person is in the middle of depends on it.
    }
  }

  void _toggleColumn(String name) {
    final List<DVDataColumn<R>> shown = _shownColumns;
    setState(() {
      if (!_hidden.remove(name)) {
        // The last column stays: a table of nothing is a broken screen.
        if (shown.length <= 1) return;
        _hidden.add(name);
      }
    });
    _writePreferences();
  }

  /// Keeps this reader's hidden columns and saved views, together: one
  /// record per table, so writing one never drops the other.
  void _writePreferences() {
    final DVDataTablePreferences? preferences = widget.preferences;
    if (preferences != null) {
      unawaited(preferences
          .write(_preferenceName, <String, Object?>{
            'hidden': _hidden.toList()..sort(),
            if (_views.isNotEmpty) 'views': _views,
          })
          .catchError((Object _) {}));
    }
  }

  /// The address of the list as it is now, without its page: what a saved
  /// view keeps.
  String get _viewAddress =>
      Uri(queryParameters: widget.view.copyWith(page: 1).address).query;

  Future<void> _saveView() async {
    String name = '';
    final String? chosen = await showDialog<String>(
      context: context,
      builder: (BuildContext dialog) => AlertDialog(
        title: const Text('Save this view'),
        content: SizedBox(
          width: 320,
          child: DVStudioTextInput(
            key: ValueKey<String>('${widget.keyPrefix}-view-name'),
            value: '',
            placeholder: 'A name, such as Paid this month',
            semanticLabel: 'The view\'s name',
            onChanged: (String typed) => name = typed,
            onSubmitted: (String typed) => Navigator.of(dialog).pop(typed),
          ),
        ),
        actions: <Widget>[
          TextButton(
            key: ValueKey<String>('${widget.keyPrefix}-view-cancel'),
            onPressed: () => Navigator.of(dialog).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: ValueKey<String>('${widget.keyPrefix}-view-save'),
            onPressed: () => Navigator.of(dialog).pop(name),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final String trimmed = (chosen ?? '').trim();
    if (trimmed.isEmpty || !mounted) return;
    setState(() {
      _views = <String, String>{..._views, trimmed: _viewAddress};
      _notice = 'Saved the view $trimmed.';
      _noticeIsProblem = false;
    });
    _writePreferences();
  }

  void _openView(String name) {
    final String? address = _views[name];
    if (address == null) return;
    _show(DVDataView.fromAddress(Uri(query: address).queryParametersAll,
        perPage: widget.view.perPage));
  }

  void _deleteView(String name) {
    setState(() {
      _views = <String, String>{..._views}..remove(name);
      _notice = 'Deleted the view $name.';
      _noticeIsProblem = false;
    });
    _writePreferences();
  }

  /// The saved views: open one, save the list as it is now, or delete the
  /// one open. Only where the table has somewhere to keep them.
  List<Widget> _viewControls() {
    if (widget.preferences == null) return const <Widget>[];
    final String now = _viewAddress;
    final String? current = _views.entries
        .where((MapEntry<String, String> v) => v.value == now)
        .firstOrNull
        ?.key;
    final List<String> names = _views.keys.toList()..sort();
    return <Widget>[
      _DVDataMenuControl(
        key: ValueKey<String>('${widget.keyPrefix}-views'),
        label: 'Saved views',
        text: current ?? 'Views',
        icon: Icons.bookmark_border,
        options: <(String, String)>[
          for (final String name in names) ('open:$name', name),
          ('save', 'Save this view…'),
          if (current != null) ('delete:$current', 'Delete the view $current'),
        ],
        onChanged: (String picked) {
          if (picked == 'save') {
            unawaited(_saveView());
          } else if (picked.startsWith('open:')) {
            _openView(picked.substring(5));
          } else if (picked.startsWith('delete:')) {
            _deleteView(picked.substring(7));
          }
        },
      ),
    ];
  }

  List<DVDataColumn<R>> get _shownColumns => <DVDataColumn<R>>[
        for (final DVDataColumn<R> column in widget.columns)
          if (!_hidden.contains(column.name)) column,
      ];

  void _show(DVDataView next) {
    if (next == widget.view) return;
    setState(() {
      _chosen.clear();
      _notice = null;
    });
    widget.onViewChanged(next);
  }

  void _searchFor(String text) {
    setState(() => _typed = text);
    _searchWait?.cancel();
    _searchWait = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _show(widget.view.copyWith(search: text, page: 1));
    });
  }

  void _sortBy(String field) => _show(DVDataView(
        search: widget.view.search,
        filters: widget.view.filters,
        sort: field,
        // A column sorts A to Z first, and the same column again turns it.
        descending: widget.view.sort == field && !widget.view.descending,
        perPage: widget.view.perPage,
      ));

  /// What [row] is called: [DVDataTable.rowName], or its shown cells.
  String _nameOf(R row) {
    final String? named = widget.rowName?.call(row).trim();
    if (named != null && named.isNotEmpty) return named;
    final String cells = <String>[
      for (final DVDataColumn<R> c in _shownColumns)
        if (c.cell(row).trim().isNotEmpty) c.cell(row).trim(),
    ].take(3).join(', ');
    return cells.isEmpty ? widget.keyOf(row) : cells;
  }

  /// Runs [action] on [row], with what it says shown as a bulk action's is.
  Future<void> _runOnRow(DVDataRowAction<R> action, R row) async {
    setState(() => _busy = true);
    String? said;
    bool problem = false;
    try {
      said = await action.run(row);
    } catch (error) {
      said = error is DVStudioRemoteError ? error.message : '$error';
      problem = true;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _notice = said;
      _noticeIsProblem = problem;
    });
    widget.onChanged?.call();
  }

  /// The list narrowed to [quick]'s filter, or let go when it already is.
  void _toggleQuick(DVDataQuickFilter quick) {
    final bool on = widget.view.filters.length == 1 &&
        widget.view.filters.single == quick.filter;
    setState(() => _filterField = null);
    _show(DVDataView(
      search: widget.view.search,
      filters: on ? const <String>[] : <String>[quick.filter],
      sort: widget.view.sort,
      descending: widget.view.descending,
      perPage: widget.view.perPage,
    ));
  }

  String _count(int count) =>
      '$count ${count == 1 ? 'record' : 'records'}';

  Future<void> _run(DVDataAction<R> action, List<R> rows) async {
    final String Function(int count)? confirm = action.confirm;
    if (confirm != null) {
      final String what = rows.isEmpty
          ? 'every ${widget.noun} record in this list'
          : _count(rows.length);
      final bool? sure = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialog) => AlertDialog(
          title: Text('${action.label} $what?'),
          content: Text(confirm(rows.length)),
          actions: <Widget>[
            TextButton(
              key: ValueKey<String>(
                  '${widget.keyPrefix}-bulk-${action.id}-cancel'),
              onPressed: () => Navigator.of(dialog).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              key: ValueKey<String>(
                  '${widget.keyPrefix}-bulk-${action.id}-confirm'),
              onPressed: () => Navigator.of(dialog).pop(true),
              child: Text('${action.label} $what'),
            ),
          ],
        ),
      );
      if (sure != true || !mounted) return;
    }
    setState(() => _busy = true);
    String? said;
    bool problem = false;
    try {
      said = await action.run(rows);
    } catch (error) {
      said = error is DVStudioRemoteError ? error.message : '$error';
      problem = true;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _notice = said;
      _noticeIsProblem = problem;
      if (!problem) _chosen.clear();
    });
    widget.onChanged?.call();
  }

  /// Moves the row at [from] to [to] and hands the new order to the owner.
  Future<void> _move(List<R> shown, int from, int to) async {
    final DVDataReorder<R>? reorder = widget.reorder;
    if (reorder == null || from == to || to < 0 || to >= shown.length) return;
    final List<R> next = <R>[...shown];
    next.insert(to, next.removeAt(from));
    setState(() => _moved = next);
    try {
      final String? said = await reorder.onReorder(next);
      if (mounted) {
        setState(() {
          _notice = said;
          _noticeIsProblem = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _moved = null;
          _notice = 'The new order could not be saved: $error';
          _noticeIsProblem = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<DVDataColumn<R>> columns = _shownColumns;
    final List<R>? rows = _moved ?? widget.rows;
    final String typed = _typed.trim().toLowerCase();
    // Until the server answers what is typed, the page already drawn is
    // narrowed to it, so the list answers each key at once.
    final List<R> shown = rows == null
        ? <R>[]
        : typed == widget.view.search.trim().toLowerCase()
            ? rows
            : <R>[
                for (final R row in rows)
                  if (typed.isEmpty ||
                      widget.keyOf(row).toLowerCase().contains(typed) ||
                      widget.columns.any((DVDataColumn<R> c) =>
                          c.cell(row).toLowerCase().contains(typed)))
                    row,
              ];
    final bool allChosen = shown.isNotEmpty &&
        shown.every((R row) => _chosen.contains(widget.keyOf(row)));
    final List<R> chosen = <R>[
      for (final R row in rows ?? <R>[])
        if (_chosen.contains(widget.keyOf(row))) row,
    ];
    final List<DVDataAction<R>> offered = <DVDataAction<R>>[
      for (final DVDataAction<R> action in widget.actions)
        if (chosen.isNotEmpty || action.wholeList) action,
    ];
    return Column(
      crossAxisAlignment: .stretch,
      children: <Widget>[
        Wrap(
          spacing: DVStudioStyle.space2,
          runSpacing: DVStudioStyle.space2,
          crossAxisAlignment: .center,
          children: <Widget>[
            SizedBox(
              width: 280,
              child: DVStudioTextInput(
                key: ValueKey<String>('${widget.keyPrefix}-search'),
                value: _typed,
                placeholder: 'Search ${widget.noun} records',
                semanticLabel: 'Search ${widget.noun} records',
                icon: Icons.search,
                onChanged: _searchFor,
              ),
            ),
            for (final DVDataQuickFilter quick in widget.quickFilters)
              _DVDataQuickToggle(
                key: ValueKey<String>('${widget.keyPrefix}-quick-${quick.id}'),
                label: quick.count == null
                    ? quick.label
                    : '${quick.label} (${quick.count})',
                on: widget.view.filters.length == 1 &&
                    widget.view.filters.single == quick.filter,
                onTap: () => _toggleQuick(quick),
              ),
            ..._filterControls(),
            ..._viewControls(),
            _DVDataColumnsControl(
              key: ValueKey<String>('${widget.keyPrefix}-columns'),
              columns: <(String, String, bool)>[
                for (final DVDataColumn<R> column in widget.columns)
                  (column.name, column.label, !_hidden.contains(column.name)),
              ],
              onToggle: _toggleColumn,
            ),
            // A node of its own, as each control in this bar is: merged
            // into the list's, a reader would hear the bar as one control.
            for (final DVDataAction<R> action in offered)
              Semantics(
                container: true,
                child: DVStudioControl(
                  key: ValueKey<String>('${widget.keyPrefix}-bulk-${action.id}'),
                  label: chosen.isEmpty
                      ? '${action.label} all'
                      : '${action.label} ${_count(chosen.length)}',
                  enabled: !_busy,
                  icon: action.icon,
                  onTap: () => unawaited(_run(action, chosen)),
                ),
              ),
          ],
        ),
        if (_notice != null) ...<Widget>[
          const SizedBox(height: DVStudioStyle.space2),
          Semantics(
            liveRegion: true,
            child: DVStudioStyle.body(
              _notice!,
              color: _noticeIsProblem ? DVStudioStyle.danger : DVStudioStyle.ink,
            ),
          ),
        ],
        const SizedBox(height: DVStudioStyle.space3),
        if (widget.error != null)
          DVStudioStyle.emptyState(
            icon: Icons.cloud_off_outlined,
            title: 'The ${widget.noun} records could not be read',
            message: widget.error,
          )
        else if (rows == null)
          DVStudioStyle.placeholder('Loading ${widget.noun} records…')
        else if (shown.isEmpty)
          DVStudioStyle.emptyState(
            icon: Icons.search_off,
            title: widget.view.search.isEmpty &&
                    widget.view.filters.isEmpty &&
                    typed.isEmpty
                ? 'No ${widget.noun} records yet'
                : 'No ${widget.noun} records match',
            message: widget.view.search.isEmpty &&
                    widget.view.filters.isEmpty &&
                    typed.isEmpty
                ? null
                : 'Clear the search or the filter to see them all.',
          )
        else
          _DVDataGrid(
            headers: <String>[for (final DVDataColumn<R> c in columns) c.label],
            headerCells: <Widget>[
              for (final DVDataColumn<R> c in columns)
                c.sortable
                    ? _DVDataSortHeader(
                        key: ValueKey<String>('${widget.keyPrefix}-sort-${c.name}'),
                        title: c.label,
                        sorted: widget.view.sort == c.name,
                        descending: widget.view.descending,
                        onTap: () => _sortBy(c.name),
                      )
                    : _DVDataSortHeader.plain(c.label),
            ],
            headerLeading: widget.actions.isEmpty
                ? null
                : _DVDataCheck(
                    key: ValueKey<String>('${widget.keyPrefix}-check-all'),
                    label: 'Choose every record on this page',
                    checked: allChosen,
                    onTap: () => setState(() {
                      if (allChosen) {
                        _chosen.removeAll(shown.map(widget.keyOf));
                      } else {
                        _chosen.addAll(shown.map(widget.keyOf));
                      }
                    }),
                  ),
            leading: widget.actions.isEmpty
                ? null
                : <Widget>[
                    for (final R row in shown)
                      _DVDataCheck(
                        key: ValueKey<String>(
                            '$_rowPrefix-check-${widget.keyOf(row)}'),
                        label: 'Choose ${_nameOf(row)}',
                        checked: _chosen.contains(widget.keyOf(row)),
                        onTap: () => setState(() {
                          final String key = widget.keyOf(row);
                          if (!_chosen.remove(key)) _chosen.add(key);
                        }),
                      ),
                  ],
            rows: <List<String>>[
              for (final R row in shown)
                <String>[for (final DVDataColumn<R> c in columns) c.cell(row)],
            ],
            rowKeys: <Key>[
              for (final R row in shown)
                ValueKey<String>('$_rowPrefix-${widget.keyOf(row)}'),
            ],
            rowNames: <String>[for (final R row in shown) _nameOf(row)],
            trailing: widget.rowActions.isEmpty
                ? null
                : <Widget>[
                    for (final R row in shown)
                      Wrap(
                        spacing: DVStudioStyle.space1,
                        children: <Widget>[
                          for (final DVDataRowAction<R> action
                              in widget.rowActions)
                            if (action.appliesTo?.call(row) ?? true)
                              _DVDataRowButton(
                                key: ValueKey<String>(
                                    '$_rowPrefix-${widget.keyOf(row)}-action-${action.id}'),
                                label: action.label,
                                name: '${action.label} ${_nameOf(row)}',
                                enabled: !_busy,
                                onTap: () =>
                                    unawaited(_runOnRow(action, row)),
                              ),
                        ],
                      ),
                  ],
            selected: widget.selectedKey == null
                ? null
                : shown.indexWhere(
                    (R row) => widget.keyOf(row) == widget.selectedKey),
            onTap: widget.onOpen == null
                ? null
                : (int index) => widget.onOpen!(shown[index]),
            // Only the whole page as the server sent it can be put in order:
            // a narrowed one would hand out numbers to the rows it hides.
            reorder: widget.reorder == null || shown.length != rows.length || shown.length < 2
                ? null
                : (
                    labels: <String>[for (final R row in shown) widget.reorder!.label(row)],
                    keyPrefix: '$_rowPrefix-move',
                    keys: <String>[for (final R row in shown) widget.keyOf(row)],
                    move: (int from, int to) => unawaited(_move(shown, from, to)),
                  ),
          ),
        const SizedBox(height: DVStudioStyle.space3),
        _pages(rows?.length ?? 0),
      ],
    );
  }

  /// Where this page is in the whole, and the numbered pages around it.
  Widget _pages(int onThisPage) {
    final DVDataView view = widget.view;
    final int total = widget.total;
    final int lastPage = math.max(1, (total / view.perPage).ceil());
    final int first = total == 0 ? 0 : view.offset + 1;
    final int last = view.offset + onThisPage;
    // The first and last pages, and two either side of this one; a gap
    // between them is drawn as an ellipsis.
    final List<int> numbers = <int>{
      1,
      for (int n = view.page - 2; n <= view.page + 2; n++)
        if (n >= 1 && n <= lastPage) n,
      lastPage,
    }.toList()
      ..sort();
    final List<Widget> pageButtons = <Widget>[];
    for (int i = 0; i < numbers.length; i++) {
      if (i > 0 && numbers[i] - numbers[i - 1] > 1) {
        pageButtons.add(ExcludeSemantics(child: DVStudioStyle.caption('…')));
      }
      final int n = numbers[i];
      pageButtons.add(_DVDataPageNumber(
        key: ValueKey<String>('${widget.keyPrefix}-page-$n'),
        page: n,
        current: n == view.page,
        onTap: () => _show(view.copyWith(page: n)),
      ));
    }
    return Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: DVStudioStyle.space1,
      runSpacing: DVStudioStyle.space1,
      children: <Widget>[
        Semantics(
          liveRegion: true,
          child: DVStudioStyle.caption(
              total == 0 ? '0 of 0' : '$first-$last of $total'),
        ),
        const SizedBox(width: DVStudioStyle.space2),
        Semantics(
          container: true,
          child: DVStudioIconButton(
            key: ValueKey<String>('${widget.keyPrefix}-previous'),
            icon: Icons.chevron_left,
            tooltip: 'Previous page',
            onTap: view.page > 1
                ? () => _show(view.copyWith(page: view.page - 1))
                : null,
          ),
        ),
        if (lastPage > 1) ...pageButtons,
        Semantics(
          container: true,
          child: DVStudioIconButton(
            key: ValueKey<String>('${widget.keyPrefix}-next'),
            icon: Icons.chevron_right,
            tooltip: 'Next page',
            onTap: last < total
                ? () => _show(view.copyWith(page: view.page + 1))
                : null,
          ),
        ),
      ],
    );
  }

  /// The filters: each one applied, with a way to take it off, and the
  /// next one being made -- a field, how it compares, then a value. A field
  /// with a fixed set of values -- an enum, a yes or no -- offers them; any
  /// other takes what is typed. Every filter applies at once.
  List<Widget> _filterControls() {
    final List<DVDataColumn<R>> filterable = <DVDataColumn<R>>[
      for (final DVDataColumn<R> c in widget.columns)
        if (c.filterable) c,
    ];
    if (filterable.isEmpty) return const <Widget>[];
    final List<(String, DVDataFilterOp, String)> applied = widget.view.filterParts;
    String labelOf(String name) =>
        widget.columns.where((DVDataColumn<R> c) => c.name == name).firstOrNull?.label ??
        name;
    final DVDataColumn<R>? field = filterable
        .where((DVDataColumn<R> c) => c.name == _filterField)
        .firstOrNull;
    final List<DVDataFilterOp> operators =
        field?.filterOperators ?? const <DVDataFilterOp>[];
    final DVDataFilterOp op =
        operators.contains(_filterOp) ? _filterOp : DVDataFilterOp.isEqual;
    // A choice from the field's values, unless several are typed.
    final List<String>? values = op == DVDataFilterOp.oneOf ? null : field?.values;
    void showFilters(List<String> filters) {
      setState(() {
        _filterField = null;
        _filterOp = DVDataFilterOp.isEqual;
      });
      _show(DVDataView(
        search: widget.view.search,
        filters: filters,
        sort: widget.view.sort,
        descending: widget.view.descending,
        perPage: widget.view.perPage,
      ));
    }

    void apply(String chosen) {
      if (chosen.trim().isEmpty) return;
      final String filter = op.filter(field!.name, chosen.trim());
      showFilters(<String>[
        for (final String f in widget.view.filters)
          if (f != filter) f,
        filter,
      ]);
    }

    return <Widget>[
      for (final (int index, (String name, DVDataFilterOp how, String value))
          in applied.indexed)
        _DVDataFilterChip(
          key: ValueKey<String>('${widget.keyPrefix}-filter-$index'),
          words: '${labelOf(name)} ${how.words} $value',
          removeKey: ValueKey<String>('${widget.keyPrefix}-filter-remove-$index'),
          onRemove: () => showFilters(<String>[
            for (final (int i, String f) in widget.view.filters.indexed)
              if (i != index) f,
          ]),
        ),
      _DVDataMenuControl(
        key: ValueKey<String>('${widget.keyPrefix}-filter-field'),
        label: applied.isEmpty ? 'Filter by a field' : 'Add a filter',
        text: field == null ? (applied.isEmpty ? 'Filter' : 'Add a filter') : field.label,
        icon: Icons.filter_list,
        options: <(String, String)>[
          for (final DVDataColumn<R> c in filterable) (c.name, c.label),
        ],
        onChanged: (String name) => setState(() {
          _filterField = name;
          _filterOp = DVDataFilterOp.isEqual;
        }),
      ),
      if (field != null)
        _DVDataMenuControl(
          key: ValueKey<String>('${widget.keyPrefix}-filter-op'),
          label: 'How ${field.label} is compared',
          text: op.words,
          options: <(String, String)>[
            for (final DVDataFilterOp o in operators) (o.code, o.words),
          ],
          onChanged: (String code) => setState(
              () => _filterOp = DVDataFilterOp.of(code) ?? DVDataFilterOp.isEqual),
        ),
      if (field != null && values != null)
        _DVDataMenuControl(
          key: ValueKey<String>('${widget.keyPrefix}-filter-value'),
          label: 'Filter ${field.label} by a value',
          text: 'Pick a value',
          options: <(String, String)>[for (final String v in values) (v, v)],
          onChanged: apply,
        )
      else if (field != null)
        SizedBox(
          width: 180,
          child: DVStudioTextInput(
            key: ValueKey<String>('${widget.keyPrefix}-filter-value'),
            value: '',
            placeholder: op == DVDataFilterOp.oneOf
                ? 'Values, with commas'
                : '${field.label} ${op.words}…',
            semanticLabel: 'Filter ${field.label} by a value',
            onSubmitted: apply,
          ),
        ),
      if (field != null || applied.isNotEmpty)
        Semantics(
          container: true,
          child: DVStudioIconButton(
            key: ValueKey<String>('${widget.keyPrefix}-filter-clear'),
            icon: Icons.close,
            tooltip: applied.length > 1 ? 'Clear the filters' : 'Clear the filter',
            onTap: () => showFilters(const <String>[]),
          ),
        ),
    ];
  }
}

/// One filter applied to a list, in words, with the button that takes it
/// off: named for a screen reader as what it removes.
class _DVDataFilterChip extends StatelessWidget {
  const _DVDataFilterChip({
    super.key,
    required this.words,
    required this.removeKey,
    required this.onRemove,
  });

  final String words;
  final Key removeKey;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsetsDirectional.only(start: DVStudioStyle.space2),
        decoration: BoxDecoration(
          color: DVStudioStyle.surface,
          border: Border.all(color: DVStudioStyle.lineStrong),
          borderRadius: BorderRadius.circular(DVStudioStyle.radius),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            DVStudioStyle.caption(words, color: DVStudioStyle.ink),
            Semantics(
              container: true,
              child: DVStudioIconButton(
                key: removeKey,
                icon: Icons.close,
                tooltip: 'Remove the filter: $words',
                onTap: onRemove,
              ),
            ),
          ],
        ),
      );
}

/// [rows] as CSV, a spreadsheet's plain-text file: a header of [columns]'
/// names, then a line per row. A cell a spreadsheet would read as a formula
/// is written with a `'` in front, so opening the file never runs what
/// somebody typed into a record.
String dvDataTableCsv<R>(List<DVDataColumn<R>> columns, List<R> rows) {
  String cell(String value) {
    String safe = value;
    if (safe.isNotEmpty && '=+-@\t\r'.contains(safe[0])) safe = "'$safe";
    final bool quote = safe.contains(RegExp(r'[",\r\n]'));
    return quote ? '"${safe.replaceAll('"', '""')}"' : safe;
  }

  final StringBuffer out = StringBuffer()
    ..write(columns.map((DVDataColumn<R> c) => cell(c.name)).join(','))
    ..write('\r\n');
  for (final R row in rows) {
    out
      ..write(columns.map((DVDataColumn<R> c) => cell(c.cell(row))).join(','))
      ..write('\r\n');
  }
  return out.toString();
}

/// Saves [csv] as [fileName]: the browser's download on the web, the share
/// sheet where an app has no downloads folder to put one in.
Future<void> dvDataTableSaveCsv(String fileName, String csv) async {
  if (DVImageSaver.canSave) {
    DVImageSaver.save(
      Uri.dataFromString(csv, mimeType: 'text/csv', encoding: utf8).toString(),
      fileName,
    );
    return;
  }
  await DV.Platform.share.shareText(csv);
}

/// The table itself: a header row and a row per record.
class _DVDataGrid extends StatelessWidget {
  const _DVDataGrid({
    required this.headers,
    required this.rows,
    this.rowKeys,
    this.onTap,
    this.selected,
    this.headerCells,
    this.leading,
    this.headerLeading,
    this.reorder,
    this.rowNames,
    this.trailing,
  });

  /// The rows' handles: what each is called, the key each carries
  /// (`<keyPrefix>-<key>`), and what moving one does.
  final ({List<String> labels, String keyPrefix, List<String> keys, void Function(int from, int to) move})? reorder;

  /// What each row is called, for a screen reader: its cells are one
  /// control named "Open <name>" when the rows open.
  final List<String>? rowNames;

  /// Each row's own one-click actions, at its end.
  final List<Widget>? trailing;

  final List<String> headers;
  final List<Widget>? headerCells;
  final List<Widget>? leading;
  final Widget? headerLeading;
  static const double leadingWidth = 40;
  final List<List<String>> rows;
  final List<Key>? rowKeys;
  final void Function(int index)? onTap;
  final int? selected;

  /// The narrowest a column is drawn. Below it the table scrolls sideways
  /// rather than squeezing a heading until it breaks mid-word.
  static const double minColumnWidth = 112;

  /// The room a row's one-click actions take.
  static const double trailingWidth = 180;

  /// Row [i]'s cells: one control, "Open <name>", a Tab stop that Enter and
  /// Space open, when the rows open; plain text otherwise. Without it a row
  /// was a bare gesture: no name, no role and no keyboard way in.
  Widget _cells(int i, Widget Function(String text) cell) {
    final Widget cells = Row(children: <Widget>[
      for (final String value in rows[i]) Expanded(child: cell(value)),
    ]);
    final void Function(int index)? open = onTap;
    if (open == null) return cells;
    final String name = rowNames?[i] ?? rows[i].join(', ');
    return _DVDataPressable(
      label: 'Open $name',
      tooltip: 'Open $name',
      selected: selected == i,
      onTap: () => open(i),
      builder: (bool focused, bool hovered) => DecoratedBox(
        decoration: BoxDecoration(
          border: focused
              ? Border.all(color: DVStudioStyle.accent, width: 2)
              : null,
        ),
        child: cells,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final double needed = headers.length * minColumnWidth +
            (leading == null ? 0 : leadingWidth + DVStudioStyle.space2) +
            (reorder == null ? 0 : leadingWidth) +
            (trailing == null ? 0 : trailingWidth);
        if (!box.maxWidth.isFinite || box.maxWidth >= needed) return _table();
        return _DVDataSideways(
          child: SizedBox(width: needed, child: _table()),
        );
      },
    );
  }

  Widget _table() {
    Widget cell(String text) => Padding(
          padding: const .symmetric(horizontal: DVStudioStyle.space3, vertical: 9),
          child: Text(
            text,
            maxLines: 1,
            softWrap: false,
            overflow: .ellipsis,
            style: const TextStyle(fontSize: 13, color: DVStudioStyle.ink),
          ),
        );
    return DVStudioStyle.card(
      padding: .zero,
      child: Column(
        crossAxisAlignment: .stretch,
        children: <Widget>[
          Container(
            decoration: const BoxDecoration(
              color: DVStudioStyle.canvas,
              border: Border(bottom: BorderSide(color: DVStudioStyle.line)),
            ),
            child: Row(children: <Widget>[
              if (reorder != null) const SizedBox(width: leadingWidth),
              if (leading != null)
                Padding(
                  padding: const .only(left: DVStudioStyle.space2),
                  child: SizedBox(
                    width: leadingWidth,
                    child: Center(child: headerLeading),
                  ),
                ),
              for (int column = 0; column < headers.length; column++)
                Expanded(child: headerCells?[column] ?? cell(headers[column])),
              if (trailing != null)
                const SizedBox(width: trailingWidth),
            ]),
          ),
          if (reorder case final ({List<String> labels, String keyPrefix, List<String> keys, void Function(int from, int to) move}) order)
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              onReorderItem: order.move,
              children: <Widget>[
                for (int i = 0; i < rows.length; i++)
                  KeyedSubtree(
                    key: ValueKey<String>('row-${order.keys[i]}'),
                    child: _row(i, cell, handle: _DVDataMoveHandle(
                      key: ValueKey<String>('${order.keyPrefix}-${order.keys[i]}'),
                      index: i,
                      label: order.labels[i],
                      first: i == 0,
                      last: i == rows.length - 1,
                      move: order.move,
                    )),
                  ),
              ],
            )
          else
          for (int i = 0; i < rows.length; i++)
            _row(i, cell),
        ],
      ),
    );
  }

  Widget _row(int i, Widget Function(String text) cell, {Widget? handle}) =>
            MouseRegion(
              cursor: onTap == null
                  ? SystemMouseCursors.basic
                  : SystemMouseCursors.click,
              child: GestureDetector(
                key: rowKeys?[i],
                behavior: .opaque,
                onTap: onTap == null ? null : () => onTap!(i),
                child: Container(
                  decoration: BoxDecoration(
                    color: selected == i ? DVStudioStyle.selected : null,
                    border: i == rows.length - 1
                        ? null
                        : const Border(
                            bottom: BorderSide(color: DVStudioStyle.line)),
                  ),
                  child: Row(children: <Widget>[
                    if (handle != null) SizedBox(width: leadingWidth, child: Center(child: handle)),
                    if (leading != null)
                      Padding(
                        padding: const .only(left: DVStudioStyle.space2),
                        child: SizedBox(
                          width: leadingWidth,
                          child: Center(child: leading![i]),
                        ),
                      ),
                    Expanded(child: _cells(i, cell)),
                    if (trailing != null)
                      SizedBox(
                        width: trailingWidth,
                        child: Padding(
                          padding: const .only(right: DVStudioStyle.space2),
                          child: Align(
                            alignment: .centerRight,
                            child: trailing![i],
                          ),
                        ),
                      ),
                  ]),
                ),
              ),
            );
}

/// A row's handle: dragged to move the row, or focused and moved with the up
/// and down arrow keys, or moved by a screen reader's Move up and Move down.
/// One focus stop, named, with a tooltip that says how.
class _DVDataMoveHandle extends StatelessWidget {
  const _DVDataMoveHandle({
    super.key,
    required this.index,
    required this.label,
    required this.first,
    required this.last,
    required this.move,
  });

  final int index;
  final String label;
  final bool first;
  final bool last;
  final void Function(int from, int to) move;

  @override
  Widget build(BuildContext context) {
    final String name = 'Move $label';
    return Semantics(
      container: true,
      label: name,
      hint: 'Drag, or press the up and down arrow keys',
      customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
        if (!first) const CustomSemanticsAction(label: 'Move up'): () => move(index, index - 1),
        if (!last) const CustomSemanticsAction(label: 'Move down'): () => move(index, index + 1),
      },
      child: Focus(
        onKeyEvent: (FocusNode node, KeyEvent event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          if (event.logicalKey == LogicalKeyboardKey.arrowUp && !first) {
            move(index, index - 1);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowDown && !last) {
            move(index, index + 1);
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Builder(
          builder: (BuildContext context) {
            final bool focused = Focus.of(context).hasFocus;
            return ReorderableDragStartListener(
              index: index,
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: DVStudioStyle.tooltip(
                  '$name: drag, or press the up and down arrow keys',
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      borderRadius: .circular(DVStudioStyle.radiusSmall),
                      border: focused ? Border.all(color: DVStudioStyle.accent, width: 2) : null,
                    ),
                    child: const ExcludeSemantics(
                      child: Icon(Icons.drag_indicator, size: 18, color: DVStudioStyle.muted),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A row's one-click action: a small button that says its verb, named for
/// a reader with the record it acts on ("Approve Ada").
class _DVDataRowButton extends StatelessWidget {
  const _DVDataRowButton({
    super.key,
    required this.label,
    required this.name,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final String name;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _DVDataPressable(
        label: name,
        tooltip: name,
        onTap: enabled ? onTap : () {},
        builder: (bool focused, bool hovered) => Container(
          constraints: const BoxConstraints(minHeight: 28),
          padding: const .symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: hovered ? DVStudioStyle.selected : DVStudioStyle.surface,
            borderRadius: .circular(DVStudioStyle.radiusSmall),
            border: Border.all(
              color: focused ? DVStudioStyle.accent : DVStudioStyle.lineStrong,
              width: focused ? 2 : 1,
            ),
          ),
          child: Text(
            label,
            style: const TextStyle(
                fontSize: 12, fontWeight: .w600, color: DVStudioStyle.ink),
          ),
        ),
      );
}

/// A quick filter: pressed, the list shows only what it names.
class _DVDataQuickToggle extends StatelessWidget {
  const _DVDataQuickToggle({
    super.key,
    required this.label,
    required this.on,
    required this.onTap,
  });

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _DVDataPressable(
        label: on ? '$label, shown. Show every record' : 'Show only: $label',
        tooltip: on ? 'Show every record' : 'Show only: $label',
        selected: on,
        onTap: onTap,
        builder: (bool focused, bool hovered) => Container(
          height: 32,
          padding: const .symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: on ? DVStudioStyle.selected : DVStudioStyle.surface,
            borderRadius: .circular(999),
            border: Border.all(
              color: on || focused
                  ? DVStudioStyle.accent
                  : DVStudioStyle.lineStrong,
              width: focused ? 2 : 1,
            ),
          ),
          // As wide as its words: centred without filling the row.
          child: Align(
            widthFactor: 1,
            child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: on ? .w600 : .w500,
              color: DVStudioStyle.ink,
            ),
          ),
          ),
        ),
      );
}

/// What a control in the table is to a keyboard, a mouse and a reader: one
/// focus stop, pressed by Space and Enter, named, with a tooltip that says
/// the same.
class _DVDataPressable extends StatefulWidget {
  const _DVDataPressable({
    required this.label,
    required this.tooltip,
    required this.onTap,
    required this.builder,
    this.checked,
    this.selected,
  });

  final String label;
  final String tooltip;
  final VoidCallback onTap;
  final bool? checked;
  final bool? selected;
  final Widget Function(bool focused, bool hovered) builder;

  @override
  State<_DVDataPressable> createState() => _DVDataPressableState();
}

class _DVDataPressableState extends State<_DVDataPressable> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        child: Actions(
          actions: dvStudioActivate(widget.onTap),
          child: Focus(
            onFocusChange: (bool value) {
              if (value != _focused && mounted) setState(() => _focused = value);
            },
            // Space and Enter press the focused control here, before any
            // shortcut further up -- the page shell's keyboard scrolling
            // binds Space too -- can take the key for something else.
            onKeyEvent: (FocusNode node, KeyEvent event) {
              if (event is! KeyDownEvent) return KeyEventResult.ignored;
              final LogicalKeyboardKey key = event.logicalKey;
              if (key == LogicalKeyboardKey.space ||
                  key == LogicalKeyboardKey.enter ||
                  key == LogicalKeyboardKey.numpadEnter) {
                widget.onTap();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: GestureDetector(
                behavior: .opaque,
                excludeFromSemantics: true,
                onTap: widget.onTap,
                child: Semantics(
                  button: widget.checked == null,
                  checked: widget.checked,
                  selected: widget.selected,
                  enabled: true,
                  label: widget.label,
                  onTap: widget.onTap,
                  excludeSemantics: true,
                  child: DVStudioStyle.tooltip(
                    widget.tooltip,
                    widget.builder(_focused, _hovered),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// The box that ticks a record, or every record on the page.
class _DVDataCheck extends StatelessWidget {
  const _DVDataCheck({
    super.key,
    required this.label,
    required this.checked,
    required this.onTap,
  });

  final String label;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _DVDataPressable(
        label: label,
        tooltip: label,
        checked: checked,
        onTap: onTap,
        builder: (bool focused, bool hovered) => SizedBox(
          width: 32,
          height: 32,
          child: Center(
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: checked ? DVStudioStyle.accent : DVStudioStyle.surface,
                borderRadius: .circular(4),
                border: Border.all(
                  color: focused || hovered || checked
                      ? DVStudioStyle.accent
                      : DVStudioStyle.lineStrong,
                  width: focused ? 2 : 1.5,
                ),
              ),
              child: checked
                  ? const Icon(Icons.check, size: 14, color: Color(0xFFFFFFFF))
                  : null,
            ),
          ),
        ),
      );
}

/// One numbered page: the way straight to it.
class _DVDataPageNumber extends StatelessWidget {
  const _DVDataPageNumber({
    super.key,
    required this.page,
    required this.current,
    required this.onTap,
  });

  final int page;
  final bool current;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _DVDataPressable(
        label: current ? 'Page $page, the page shown' : 'Page $page',
        tooltip: 'Page $page',
        selected: current,
        onTap: onTap,
        builder: (bool focused, bool hovered) => Container(
          // No alignment here: a Container that aligns its child grows to
          // the widest it may be, and in the pager's Wrap that is a
          // full-width bar per page number.
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          padding: const .symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: current
                ? DVStudioStyle.accentSoft
                : hovered
                    ? DVStudioStyle.hover
                    : null,
            borderRadius: .circular(DVStudioStyle.radiusSmall),
            border: focused
                ? Border.all(color: DVStudioStyle.accent, width: 2)
                : null,
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              '$page',
              style: TextStyle(
                fontSize: 13,
                fontWeight: current ? .w700 : .w400,
                color: current ? DVStudioStyle.accentStrong : DVStudioStyle.ink,
              ),
            ),
          ),
        ),
      );
}

/// A column's header: its name, which sorts the list by it, and an arrow
/// that says which way when it does.
class _DVDataSortHeader extends StatelessWidget {
  const _DVDataSortHeader({
    super.key,
    required this.title,
    required this.sorted,
    required this.descending,
    required VoidCallback this.onTap,
  });

  /// A column the list cannot be sorted by: its name and nothing to press.
  const _DVDataSortHeader.plain(this.title)
      : sorted = false,
        descending = false,
        onTap = null;

  final String title;
  final bool sorted;
  final bool descending;
  final VoidCallback? onTap;

  Widget _words({bool focused = false, bool hovered = false}) => Padding(
        padding: const .symmetric(horizontal: DVStudioStyle.space3, vertical: 9),
        child: Row(
          children: <Widget>[
            Flexible(
              child: Text(
                title.toUpperCase(),
                maxLines: 1,
                softWrap: false,
                overflow: .ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: sorted || focused || hovered
                      ? DVStudioStyle.ink
                      : DVStudioStyle.muted,
                  fontWeight: .w600,
                  decoration: focused ? TextDecoration.underline : null,
                ),
              ),
            ),
            if (sorted)
              Icon(
                descending ? Icons.arrow_downward : Icons.arrow_upward,
                size: 12,
                color: DVStudioStyle.accent,
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final VoidCallback? tap = onTap;
    if (tap == null) return _words();
    final String name = 'Sort by $title';
    return _DVDataPressable(
      tooltip: name,
      label: sorted
          ? '$name, sorted ${descending ? 'descending' : 'ascending'}'
          : name,
      onTap: tap,
      builder: (bool focused, bool hovered) =>
          _words(focused: focused, hovered: hovered),
    );
  }
}

/// The look of a control that opens a menu: [text], an optional [icon] and
/// the arrow that says it opens.
Widget _menuLook(String text, IconData? icon, bool focused, bool hovered) =>
    Container(
      height: 32,
      padding: const .symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: hovered ? DVStudioStyle.hover : DVStudioStyle.surface,
        border: Border.all(
          color: focused ? DVStudioStyle.accent : DVStudioStyle.lineStrong,
          width: focused ? 2 : 1,
        ),
        borderRadius: .circular(DVStudioStyle.radiusSmall),
      ),
      child: Row(
        mainAxisSize: .min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 16, color: DVStudioStyle.muted),
            const SizedBox(width: 6),
          ],
          DVStudioStyle.body(text),
          const SizedBox(width: 4),
          const Icon(Icons.expand_more, size: 16, color: DVStudioStyle.muted),
        ],
      ),
    );

/// Where a menu opened from [context]'s box is drawn: under it.
RelativeRect? _menuPosition(BuildContext context) {
  final RenderObject? box = context.findRenderObject();
  final OverlayState? overlay = Overlay.maybeOf(context);
  final RenderObject? overlayBox = overlay?.context.findRenderObject();
  if (box is! RenderBox || overlayBox is! RenderBox) return null;
  final Offset origin = box.localToGlobal(Offset.zero, ancestor: overlayBox);
  return RelativeRect.fromRect(origin & box.size, Offset.zero & overlayBox.size);
}

/// A control that opens a menu of [options] -- `(value, words)` -- and
/// reports the value chosen. [text] is what it shows; [label] names it.
class _DVDataMenuControl extends StatelessWidget {
  const _DVDataMenuControl({
    super.key,
    required this.label,
    required this.text,
    required this.options,
    required this.onChanged,
    this.icon,
  });

  final String label;
  final String text;
  final List<(String, String)> options;
  final ValueChanged<String> onChanged;
  final IconData? icon;

  Future<void> _open(BuildContext context) async {
    final RelativeRect? position = _menuPosition(context);
    if (position == null) return;
    final String? picked = await showMenu<String>(
      context: context,
      position: position,
      items: <PopupMenuItem<String>>[
        for (final (String value, String words) in options)
          PopupMenuItem<String>(value: value, child: Text(words)),
      ],
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) => _DVDataPressable(
        label: '$label: $text',
        tooltip: label,
        onTap: () => unawaited(_open(context)),
        builder: (bool focused, bool hovered) =>
            _menuLook(text, icon, focused, hovered),
      );
}

/// The menu that shows and hides columns: each column with a tick when it
/// is shown.
class _DVDataColumnsControl extends StatelessWidget {
  const _DVDataColumnsControl({
    super.key,
    required this.columns,
    required this.onToggle,
  });

  /// `(name, label, shown)`.
  final List<(String, String, bool)> columns;
  final ValueChanged<String> onToggle;

  Future<void> _open(BuildContext context) async {
    final RelativeRect? position = _menuPosition(context);
    if (position == null) return;
    final String? picked = await showMenu<String>(
      context: context,
      position: position,
      items: <PopupMenuEntry<String>>[
        for (final (String name, String label, bool shown) in columns)
          CheckedPopupMenuItem<String>(
            key: ValueKey<String>('dv-table-column-$name'),
            value: name,
            checked: shown,
            child: Text(label),
          ),
      ],
    );
    if (picked != null) onToggle(picked);
  }

  @override
  Widget build(BuildContext context) {
    final int shown = columns.where(((String, String, bool) c) => c.$3).length;
    return _DVDataPressable(
      label: 'Choose columns: $shown of ${columns.length} shown',
      tooltip: 'Choose columns',
      onTap: () => unawaited(_open(context)),
      builder: (bool focused, bool hovered) =>
          _menuLook('Columns', Icons.view_column_outlined, focused, hovered),
    );
  }
}

/// A table too wide for its space, scrolled sideways with a scrollbar that
/// knows which scroll view it belongs to: a sideways scroll view is never the
/// primary one, so a scrollbar without its own controller fails an assertion
/// the first time a narrow table is drawn.
class _DVDataSideways extends StatefulWidget {
  const _DVDataSideways({required this.child});

  final Widget child;

  @override
  State<_DVDataSideways> createState() => _DVDataSidewaysState();
}

class _DVDataSidewaysState extends State<_DVDataSideways> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
        controller: _controller,
        child: SingleChildScrollView(
          controller: _controller,
          scrollDirection: .horizontal,
          child: widget.child,
        ),
      );
}
