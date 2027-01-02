/// A project running in Preview's interpreter: its pages, kept current with
/// every save, and a plain account of anything that stops it.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../dartvel_client/dartvel_client.dart';

import 'bridges/bridges_digest.g.dart';
import 'preview_program.dart';

/// Where programs come from: `dartvel dev`, or a test.
abstract class PreviewProgramSource {
  /// The project's name as the link gives it.
  String get label;

  /// The next answer. With [after], waits until the program moves past that
  /// sequence; null when the wait ran out with nothing new.
  Future<PreviewAnswer?> next({int? after});

  void close();
}

/// The program endpoint of the `dartvel dev` a pairing link names, over TLS
/// pinned to the link's key, as the development build's tunnel is.
class PreviewDevServerSource implements PreviewProgramSource {
  PreviewDevServerSource(this.pairing, {this.label = 'project'})
      : _http = dvDevClientHttpClient(pairing);

  final DVDevClientPairing pairing;
  final HttpClient _http;

  @override
  final String label;

  @override
  Future<PreviewAnswer?> next({int? after}) async {
    final Uri uri = pairing.server.replace(
      path: dvDevClientProgramPath,
      queryParameters: <String, String>{
        'bridges': previewBridgesDigest,
        if (after != null) 'after': '$after',
      },
    );
    final HttpClientRequest request = await _http.getUrl(uri);
    request.headers.set('authorization', 'Bearer ${pairing.token}');
    final HttpClientResponse response = await request.close();
    final String body = await utf8.decodeStream(response);
    if (response.statusCode == HttpStatus.noContent) return null;
    if (response.statusCode != HttpStatus.ok) {
      return PreviewRefusal(after ?? 0,
          message: body.isEmpty
              ? 'dartvel dev answered ${response.statusCode}.'
              : body);
    }
    return PreviewAnswer.fromJson(jsonDecode(body));
  }

  @override
  void close() => _http.close(force: true);
}

/// Runs what [source] serves and follows it: each new program replaces the
/// running one, on the page the reader was on.
class PreviewProjectView extends StatefulWidget {
  const PreviewProjectView({super.key, required this.source});

  final PreviewProgramSource source;

  @override
  State<PreviewProjectView> createState() => _PreviewProjectViewState();
}

class _PreviewProjectViewState extends State<PreviewProjectView> {
  PreviewRun? _run;
  PreviewRefusal? _refusal;
  String? _problem;
  String _path = '/';
  int? _sequence;
  bool _closed = false;
  Timer? _retry;

  @override
  void initState() {
    super.initState();
    unawaited(_follow());
  }

  @override
  void dispose() {
    _closed = true;
    _retry?.cancel();
    widget.source.close();
    super.dispose();
  }

  Future<void> _follow() async {
    int failures = 0;
    while (!_closed) {
      try {
        final PreviewAnswer? answer =
            await widget.source.next(after: _sequence);
        failures = 0;
        if (_closed || answer == null) continue;
        _take(answer);
      } on Object catch (error) {
        if (_closed) return;
        setState(() => _problem =
            'Cannot reach dartvel dev: ${previewErrorText(error)}. Check that '
            'it is still running and that this device is on the same network.');
        failures++;
        final Completer<void> waited = Completer<void>();
        _retry = Timer(Duration(seconds: failures < 5 ? 2 : 5), waited.complete);
        await waited.future;
      }
    }
  }

  void _take(PreviewAnswer answer) {
    _sequence = answer.sequence;
    switch (answer) {
      case PreviewRefusal():
        setState(() {
          _refusal = answer;
          _run = null;
          _problem = null;
        });
      case PreviewProgram():
        try {
          final PreviewRun run = answer.start();
          setState(() {
            _run = run;
            _refusal = null;
            _problem = null;
            if (!answer.routes.any((PreviewRoute r) => r.path == _path)) {
              _path = answer.routes.isEmpty ? '/' : answer.routes.first.path;
            }
          });
        } on PreviewRunError catch (error) {
          setState(() {
            _run = null;
            _problem = error.message;
          });
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final PreviewRun? run = _run;
    final PreviewRefusal? refusal = _refusal;
    if (refusal != null) {
      return _Notice(
        title: '${widget.source.label} needs more than Preview has',
        lines: <String>[refusal.message, ...refusal.missing],
      );
    }
    if (run == null) {
      return _Notice(
        title: _problem == null
            ? 'Opening ${widget.source.label}...'
            : '${widget.source.label} did not open',
        lines: <String>[?_problem],
        busy: _problem == null,
      );
    }
    final List<PreviewRoute> routes = run.program.routes;
    final PreviewRoute? route = routes
        .where((PreviewRoute r) => r.path == _path)
        .firstOrNull;
    return Scaffold(
      appBar: route != null && route.showAppBar
          ? AppBar(
              title: Semantics(
                headingLevel: 1,
                child: Text(route.title ?? run.program.name),
              ),
            )
          : null,
      drawer: routes.length > 1
          ? Drawer(
              child: ListView(children: <Widget>[
                for (final PreviewRoute r in routes)
                  ListTile(
                    title: Text(r.title ?? r.path),
                    subtitle: Text(r.path),
                    selected: r.path == _path,
                    onTap: () {
                      Navigator.of(context).pop();
                      setState(() => _path = r.path);
                    },
                  ),
              ]),
            )
          : null,
      body: _InterpretedPage(
        key: ValueKey<int?>(_sequence),
        run: run,
        path: _path,
      ),
    );
  }
}

/// One interpreted page. A page that throws while building shows what it
/// threw, in place, instead of taking Preview down with it.
class _InterpretedPage extends StatelessWidget {
  const _InterpretedPage({super.key, required this.run, required this.path});

  final PreviewRun run;
  final String path;

  @override
  Widget build(BuildContext context) {
    try {
      return run.page(context, path);
    } on Object catch (error) {
      return _Notice(
        title: 'This page stopped while it was being built',
        lines: <String>[previewErrorText(error)],
      );
    }
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.title, this.lines = const <String>[], this.busy = false});

  final String title;
  final List<String> lines;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: DVBox(
            DVBox.list(<Widget>[
              if (busy) const LinearProgressIndicator(),
              DVText(title).modifier(const DVModifier()
                  .fontSize(22)
                  .fontWeight(.w700)
                  .semanticHeading(1)),
              for (final String line in lines)
                SelectableText(line,
                    style: TextStyle(
                        fontSize: 15, height: 1.5, color: colors.onSurfaceVariant)),
            ], spacing: 12, crossAlign: .stretch),
            const DVModifier().padding(24).maxWidth(640).centered(),
          ),
        ),
      ),
    );
  }
}
