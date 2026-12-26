// `dartvel logs`, `dartvel traces` and `dartvel metrics`.
//
// These used to print hardcoded sample output -- a fixed trace id, "CPU
// Usage: 1.2%", "Backend server started successfully" -- whether or not
// anything was running. A number that looks like a real measurement and
// isn't is worse than the command not existing, because nothing about it
// looks fake.
//
// All three read a running server now. `metrics` fetches GET /metrics, which
// every Dartvel server answers with its Prometheus registry. `logs` and
// `traces` fetch GET /_dartvel/logs and GET /_dartvel/traces, which serve the
// runtime's recent log records and finished spans as newline-delimited JSON
// (packages/dartvel_core/lib/src/http/router.dart).
//
// Those two endpoints are off unless the server was started with
// DARTVEL_DIAGNOSTICS set, because a log buffer is where a service's most
// sensitive data all sits together. So the case these commands must handle
// well is not "no server" -- it is a perfectly healthy server answering 404,
// where "Not found" alone would send a developer hunting for a routing bug
// that is not there.
//
// Output goes to stdout unprefixed: a scrape target's Prometheus text has to
// stay parseable, and the other two commands should read the same way.
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dartvel_core/dartvel.dart' show DVCommand;

import 'dv_command_adapter.dart';

/// What a fetch came back with.
///
/// A sealed-ish trio rather than exceptions, because each of these ends in a
/// different sentence for the developer and losing the difference is how a
/// command ends up saying "could not connect" to a server it just talked to.
class _Fetched {
  const _Fetched.body(this.body)
      : missing = false,
        failure = null;
  const _Fetched.missing()
      : body = '',
        missing = true,
        failure = null;
  const _Fetched.failure(this.failure)
      : body = '',
        missing = false;

  final String body;

  /// The server answered, and does not have this endpoint.
  final bool missing;

  /// Nothing answered.
  final String? failure;
}

Future<_Fetched> _fetch(Uri target, {String? bearer}) async {
  final HttpClient client = HttpClient();
  try {
    final HttpClientRequest request =
        await client.getUrl(target).timeout(const Duration(seconds: 3));
    if (bearer != null && bearer.isNotEmpty) {
      request.headers.set('authorization', 'Bearer $bearer');
    }
    final HttpClientResponse response =
        await request.close().timeout(const Duration(seconds: 5));
    final String body = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 5));

    if (response.statusCode == 404) return const _Fetched.missing();
    if (response.statusCode != 200) {
      return _Fetched.failure(
        '$target responded with HTTP ${response.statusCode}.',
      );
    }
    return _Fetched.body(body);
  } on Object catch (error) {
    return _Fetched.failure(
      'Could not reach a Dartvel server at $target: $error. Start one with '
      '`dartvel dev`, or pass --url to point at a running instance.',
    );
  } finally {
    client.close(force: true);
  }
}

/// The NDJSON body as records, skipping anything that will not parse.
///
/// A truncated last line is normal when a response is read while the buffer
/// is being written to, and throwing on it would lose every record before it.
List<Map<String, Object?>> _records(String body) {
  final List<Map<String, Object?>> out = <Map<String, Object?>>[];
  for (final String line in body.split('\n')) {
    if (line.trim().isEmpty) continue;
    try {
      final Object? decoded = jsonDecode(line);
      if (decoded is Map<String, Object?>) out.add(decoded);
    } on FormatException {
      continue;
    }
  }
  return out;
}

String _diagnosticsOff(String command) =>
    'The server answered, but it is not serving $command. The diagnostics '
    'endpoints are off unless the server process was started with '
    'DARTVEL_DIAGNOSTICS=1, because a log buffer holds a service\'s most '
    'sensitive data. Restart it with that set -- `dartvel dev` does it for '
    'you -- and run this again.';

@DVCommand(description: 'Read the recent log records of a running Dartvel server.')
// ignore: unused_element -- read by the generator, never called here.
Future<void> _logs({
  @DVCommand.option(help: 'Base URL of the running Dartvel server to read from.') String url = 'http://localhost:8080',
  @DVCommand.option(help: 'Show only the most recent N entries.') String? limit,
  @DVCommand.option(negatable: false, help: 'Print each entry as the JSON the server sent, for piping.') bool json = false,
}) =>
    dvReadDiagnostics(DVDiagnosticsKind.logs, url: url, limit: limit, rawJson: json);

@DVCommand(description: 'Read the recent trace spans of a running Dartvel server.')
// ignore: unused_element -- read by the generator, never called here.
Future<void> _traces({
  @DVCommand.option(help: 'Base URL of the running Dartvel server to read from.') String url = 'http://localhost:8080',
  @DVCommand.option(help: 'Show only the most recent N entries.') String? limit,
  @DVCommand.option(negatable: false, help: 'Print each entry as the JSON the server sent, for piping.') bool json = false,
}) =>
    dvReadDiagnostics(DVDiagnosticsKind.traces, url: url, limit: limit, rawJson: json);

/// `dartvel logs`, registered from the generated table.
class LogsCommand extends DVCommandAdapter {
  LogsCommand() : super(dvGeneratedCommand('logs'));
}

/// `dartvel traces`, registered from the generated table.
class TracesCommand extends DVCommandAdapter {
  TracesCommand() : super(dvGeneratedCommand('traces'));
}

/// Which diagnostics endpoint `logs` and `traces` read.
enum DVDiagnosticsKind { logs, traces }

/// `dartvel logs` and `dartvel traces`: read the endpoint, one line a record.
Future<void> dvReadDiagnostics(
  DVDiagnosticsKind kind, {
  required String url,
  String? limit,
  bool rawJson = false,
}) async {
  final String path = kind == DVDiagnosticsKind.logs ? '/_dartvel/logs' : '/_dartvel/traces';
  final String base = url.trim();
  final Uri target = Uri.parse(base).replace(
    path: path,
    queryParameters: limit == null ? null : <String, String>{'limit': limit},
  );

  final _Fetched result = await _fetch(target);
  if (result.missing) {
    _emit(_diagnosticsOff(path));
    exitCode = 1;
    return;
  }
  if (result.failure != null) {
    _emit(result.failure!);
    exitCode = 1;
    return;
  }

  final List<Map<String, Object?>> records = _records(result.body);
  if (records.isEmpty) {
    _emit(kind == DVDiagnosticsKind.logs
        ? 'No log records. The server is running and has not logged anything '
            'this buffer still holds.'
        : 'No spans. The server is running and nothing it still holds was '
            'traced.');
    return;
  }

  for (final Map<String, Object?> record in records) {
    _emit(rawJson
        ? jsonEncode(record)
        : kind == DVDiagnosticsKind.logs
            ? _renderLog(record)
            : _renderSpan(record));
  }
}

String _renderLog(Map<String, Object?> record) {
  final StringBuffer line = StringBuffer()
    ..write(record['time'] ?? '')
    ..write('  ')
    // Padded so the messages line up: a level column that moves left and
    // right is the thing that makes a log wall unreadable at a glance.
    ..write('${record['level'] ?? 'info'}'.toUpperCase().padRight(5))
    ..write('  ')
    ..write(record['message'] ?? '');

  final Object? traceId = record['traceId'];
  if (traceId != null) line.write('  trace=$traceId');

  final Object? context = record['context'];
  if (context is Map && context.isNotEmpty) line.write('  ${jsonEncode(context)}');

  final Object? error = record['error'];
  if (error != null) line.write('\n        $error');

  return line.toString();
}

String _renderSpan(Map<String, Object?> record) {
  final Object? duration = record['durationMs'];
  final StringBuffer line = StringBuffer()
    ..write('${record['status'] ?? 'unset'}'.padRight(5))
    ..write('  ')
    ..write(duration == null ? '' : '${duration}ms'.padLeft(9))
    ..write('  ')
    ..write(record['name'] ?? '')
    ..write('  trace=${record['traceId']} span=${record['spanId']}');

  if (record['parentSpanId'] != null) {
    line.write(' parent=${record['parentSpanId']}');
  }

  final Object? attributes = record['attributes'];
  if (attributes is Map && attributes.isNotEmpty) {
    line.write('\n      ${jsonEncode(attributes)}');
  }

  return line.toString();
}

/// `dartvel metrics` stays hand-written: its `--token` defaults to the
/// DARTVEL_METRICS_TOKEN the environment holds when the command is built,
/// which is not a literal a signature can carry, and help prints it.
class MetricsCommand extends Command<void> {
  @override
  final String name = 'metrics';
  @override
  final String description =
      'Fetch the /metrics endpoint of a running Dartvel server.';

  MetricsCommand() {
    argParser.addOption(
      'url',
      defaultsTo: 'http://localhost:8080',
      help: 'Base URL of the running Dartvel server to read /metrics from.',
    );
    argParser.addOption(
      'token',
      defaultsTo: Platform.environment['DARTVEL_METRICS_TOKEN'],
      help: 'The server\'s DARTVEL_METRICS_TOKEN, sent as a bearer token. A '
          'server answers /metrics without it only to its own host and '
          'private networks.',
    );
  }

  @override
  Future<void> run() async {
    final String base = (argResults!['url'] as String).trim();
    final Uri target = Uri.parse(base).resolve('/metrics');

    final _Fetched result =
        await _fetch(target, bearer: argResults!['token'] as String?);
    if (result.missing) {
      _emit(
        '$target answered 404. A Dartvel server answers /metrics only to its '
        'own host, a private network, or a caller sending its '
        'DARTVEL_METRICS_TOKEN (--token); otherwise this is not a Dartvel '
        'server, or its application registered its own route at /metrics.',
      );
      exitCode = 1;
      return;
    }
    if (result.failure != null) {
      _emit(result.failure!);
      exitCode = 1;
      return;
    }

    if (result.body.trim().isEmpty) {
      _emit('No metrics recorded at $target.');
      return;
    }

    _emit(result.body.trimRight());
  }
}

// ignore: avoid_print
void _emit(String line) => print(line);
