import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../dartvel_flutter.dart';

/// A query's records, read a page at a time.
///
/// What `Model.List(query: ...)` and `Model.Table(query: ...)` draw: the first
/// page is read when the widget appears, "Load more" reads the next by cursor,
/// and [builder] draws everything read so far. Nothing loads a table to show a
/// screenful, and a page added or removed while it is open cannot make a
/// record repeat or vanish.
class DVPagedModels<T> extends StatefulWidget {
  const DVPagedModels({
    super.key,
    required this.query,
    required this.builder,
    this.perPage = 25,
  });

  /// The records to show.
  final DVQuery<T> query;

  /// How a list of the records read so far is drawn.
  final Widget Function(List<T> loaded) builder;

  /// How many records one page reads.
  final int perPage;

  @override
  State<DVPagedModels<T>> createState() => _DVPagedModelsState<T>();
}

class _DVPagedModelsState<T> extends State<DVPagedModels<T>> {
  final List<T> _loaded = <T>[];
  String? _next;
  bool _loading = true;
  bool _started = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  @override
  void didUpdateWidget(DVPagedModels<T> old) {
    super.didUpdateWidget(old);
    if (!identical(old.query, widget.query) || old.perPage != widget.perPage) {
      _loaded.clear();
      _next = null;
      _started = false;
      unawaited(_read());
    }
  }

  Future<void> _read() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final DVCursorPage<T> page = await widget.query.cursorPaginate(
        perPage: widget.perPage,
        after: _started ? _next : null,
      );
      if (!mounted) return;
      setState(() {
        _started = true;
        _loaded.addAll(page.items);
        _next = page.next;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DVBox.list(<Widget>[
      widget.builder(List<T>.unmodifiable(_loaded)),
      if (_error != null) DVText('Could not read: $_error'),
      if (_loading) const DVText('Loading…'),
      if (!_loading && _next != null)
        GestureDetector(
          key: const ValueKey<String>('dv-paged-more'),
          onTap: () => unawaited(_read()),
          child: const DVText('Load more'),
        ),
    ]);
  }
}
