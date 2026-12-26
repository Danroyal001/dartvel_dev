import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart' show DVCommand, DVCronSchedule;
import 'package:dartvel_core/framework.dart' show DVCommandUsageError;
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../adoption/adoption_inventory.dart';
import '../generators/backend_generator.dart';
import '../graph/kiosk_inspection.dart';
import '../graph/live_windows.dart';
import '../graph/project_graph.dart';
import '../graph/windowing_config.dart';
import 'dv_command_adapter.dart';

/// `dartvel inspect` — what this application is made of.
///
/// Every subcommand answers from the same [DartvelProjectGraph] rather than
/// rediscovering the project for itself, so two inspectors cannot disagree
/// about the same fact. `--json` is a serialization of that graph, not a
/// separate rendering path.
///
/// Output goes to stdout unprefixed: `--json` has to be parseable by whatever
/// reads it.
@DVCommand(
  description: 'Inspect the project graph: routes, models, functions, jobs and schedules.',
  invocation: 'dartvel inspect [routes|models|model <Name>|modules|functions|function <name>|jobs|schedules|windows|kiosk|adoption] '
      '[--json] [--device-profile <id>]',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _inspect(
  List<String> inspector, {
  @DVCommand.option(negatable: false, help: 'Emit the graph as JSON. The shape is versioned by graphVersion.')
  bool json = false,
  @DVCommand.option(
    help: 'For kiosk: the device profile a build would select, whose kiosk '
        'entry goes over the section.',
  )
  String? deviceProfile,
  // The project; the working directory when absent. A test passes its own.
  @DVCommand.option(fromHost: true) String? root,
  // What "now" is for a schedule's next run; the machine's clock when absent.
  // A test pins it.
  @DVCommand.option(fromHost: true) DateTime Function()? clock,
}) =>
    DartvelInspect(root: root, clock: clock).run(inspector, asJson: json, deviceProfile: deviceProfile);

/// `dartvel inspect`, registered from the generated table. [root] is the
/// project; null reads the working directory when the command runs.
class InspectCommand extends DVCommandAdapter {
  InspectCommand({String? root, DateTime Function()? clock})
      : super(dvGeneratedCommand('inspect'), presets: <String, Object>{
          if (root != null) 'root': root,
          if (clock != null) 'clock': clock,
        });
}

/// The work behind `dartvel inspect`.
class DartvelInspect {
  DartvelInspect({this._root, DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  /// The usage line help shows.
  static const String invocation =
      'dartvel inspect [routes|models|model <Name>|modules|functions|function <name>|jobs|schedules|windows|kiosk|adoption] [--json] [--device-profile <id>]';

  String? _deviceProfile;

  final String? _root;

  /// What "now" is for a schedule's next run. A test pins it.
  final DateTime Function() _clock;

  Future<void> run(List<String> rest, {required bool asJson, String? deviceProfile}) async {
    _deviceProfile = deviceProfile;
    final String root = _root ?? Directory.current.path;

    final DartvelProjectGraph graph = await DartvelProjectGraph.build(
      root: root,
      pkgName: _packageName(root),
    );

    if (rest.isEmpty) {
      if (asJson) {
        _emit(const JsonEncoder.withIndent('  ').convert(graph.toJson()));
        return;
      }
      _emitSummary(graph);
      return;
    }

    switch (rest.first) {
      case 'routes':
        _emitList(
          asJson,
          graph.routes.map((DVGraphRoute r) => r.toJson()).toList(),
          graph.routes
              .map((DVGraphRoute r) => '${r.path}  ${r.page}  ${r.source}'),
          'No routes found under lib/pages.',
        );
      case 'models':
        _emitList(
          asJson,
          graph.models.map((DVGraphModel m) => m.toJson()).toList(),
          graph.models.map(
            (DVGraphModel m) => '${m.name}  ${m.fields.length} fields  ${m.source}',
          ),
          'No @DVModel inputs found.',
        );
      case 'functions':
        _emitList(
          asJson,
          graph.functions.map((DVGraphFunction f) => f.toJson()).toList(),
          graph.functions.map(
            (DVGraphFunction f) => '${f.method} ${f.path}  ${f.name}  ${f.source}',
          ),
          'No @DVBackendFunction inputs found.',
        );
      case 'jobs':
        _emitList(
          asJson,
          graph.jobs.map((DVGraphJob j) => j.toJson()).toList(),
          graph.jobs
              .map((DVGraphJob j) => '${j.name}  queue=${j.queue}  ${j.source}'),
          'No @DVJob inputs found.',
        );
      case 'schedules':
        await _emitSchedules(root, asJson);
      case 'modules':
        _emitList(
          asJson,
          graph.modules.map((DVGraphModule m) => m.toJson()).toList(),
          graph.modules.map((DVGraphModule m) =>
              '${m.id}  ${m.kind ?? 'dartvel'}  ${m.pin?.source ?? m.source}  '
              '${m.operations.length} operations'
              '${m.wrapperIntact == false ? '  DV-MODULE-016' : ''}'),
          'This project mounts no modules.',
        );
      case 'windows':
        _emitWindows(root, graph, asJson);
      case 'kiosk':
        _emitKiosk(root, asJson);
      case 'adoption':
        _emitAdoption(root, graph, asJson);
      case 'model':
        _emitModel(graph, rest.length > 1 ? rest[1] : null, asJson);
      case 'function':
        _emitFunction(graph, rest.length > 1 ? rest[1] : null, asJson);
      default:
        throw DVCommandUsageError(
          'Unknown inspector "${rest.first}".', usage: invocation);
    }
  }

  /// The static windowing picture: the policy in effect, and where each part
  /// of it came from.
  ///
  /// Not the live window list. That needs a running application to ask, and
  /// this command reads a directory -- saying so is better than reporting an
  /// empty list, which would read as "no windows are open".
  /// The effective kiosk policy: per target, per kiosk window, each value
  /// with its source. Read from the declaration, not from a running app --
  /// runtime never changes policy, so the declaration is the whole answer.
  void _emitKiosk(String root, bool asJson) {
    final DVKioskInspection inspection = DVKioskInspection.of(
      _dartvelSection(root),
      profile: _deviceProfile,
    );
    if (asJson) {
      _emit(const JsonEncoder.withIndent('  ').convert(inspection.toJson()));
      return;
    }
    inspection.lines().forEach(_emit);
  }

  void _emitWindows(String root, DartvelProjectGraph graph, bool asJson) {
    final DVWindowingConfig config =
        DVWindowingConfig.parse(_dartvelSection(root));
    final DVLiveWindowsFile live = DVLiveWindowsFile.read(root);

    if (asJson) {
      _emit(const JsonEncoder.withIndent('  ').convert(<String, Object?>{
        'graphVersion': graph.graphVersion,
        'windowing': config.toJson(),
        // Window identity is the canonical URL, so every route is a window
        // that could be opened rather than a separate declaration.
        'routes': graph.routes.length,
        'live': live.live,
      }));
      return;
    }

    _emit('windowing');
    for (final MapEntry<String, Object?> entry
        in <String, Object?>{
      'enabled': config.enabled,
      'singleInstance': config.singleInstance,
      'exit': config.exit,
      'restoreOnLaunch': config.restoreOnLaunch,
      'workspace.persist': config.workspacePersist,
      'workspace.tearOut': config.workspaceTearOut,
    }.entries) {
      final String source = config.sources[entry.key] ?? 'default';
      _emit('  ${entry.key.padRight(20)} ${entry.value}'
          '${source == 'default' ? '  (default)' : ''}');
    }
    final Map<String, Object?>? state = live.live;
    if (state == null) {
      _emit('live: ${live.notRunning}');
    } else {
      final List<Object?> windows = state['windows'] is List ? state['windows']! as List<Object?> : const <Object?>[];
      _emit('live: ${windows.length} window(s) open, as of ${state['at']}');
      for (final Object? w in windows) {
        if (w is Map) _emit('  ${w['route']}  kind=${w['kind']}  ${w['nativeId'] ?? ''}');
      }
    }
    _emit('  ${'routes'.padRight(20)} ${graph.routes.length}'
        '  (window identity is the route URL)');

    config.displayNames.forEach((String id, Map<String, int> names) {
      final String pairs = names.entries
          .map((MapEntry<String, int> e) => '${e.key}=${e.value}')
          .join(', ');
      _emit('  ${'displays[$id]'.padRight(20)} $pairs');
    });

    for (final String problem in config.problems) {
      _emit('  ! $problem');
    }
    _emit('');
    _emit('The live window list needs a running application to ask.');
  }

  /// What is Dartvel-managed and what is not: routes, models, screens and
  /// functions. See Adoption: this is what makes stopping part way legitimate.
  void _emitAdoption(String root, DartvelProjectGraph graph, bool asJson) {
    final Object? section = _dartvelSection(root);
    final Object? pagesDir = section is YamlMap ? section['pagesDir'] : null;
    final DVAdoptionInventory inventory = dvAdoptionInventory(
      root: root,
      pagesDir: pagesDir is String ? pagesDir : 'lib/pages',
      graph: graph,
    );
    if (asJson) {
      _emit(const JsonEncoder.withIndent('  ').convert(inventory.toJson()));
      return;
    }
    inventory.lines().forEach(_emit);
  }

  /// The `dartvel:` section of the project's pubspec, or null.
  static Object? _dartvelSection(String root) {
    final File pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return null;
    try {
      final Object? loaded = loadYaml(pubspec.readAsStringSync());
      return loaded is YamlMap ? loaded['dartvel'] : null;
    } on Object {
      // A pubspec that will not parse is the build's problem to report, not
      // this inspector's to crash on.
      return null;
    }
  }

  void _emitModel(DartvelProjectGraph graph, String? name, bool asJson) {
    if (name == null) {
      throw DVCommandUsageError('Name the model to inspect.', usage: invocation);
    }
    final Iterable<DVGraphModel> matches =
        graph.models.where((DVGraphModel m) => m.name == name);
    if (matches.isEmpty) {
      // Saying nothing would read as "this model has no fields".
      _emit('Model "$name" not found. Known models: '
          '${graph.models.isEmpty ? '(none)' : graph.models.map((DVGraphModel m) => m.name).join(', ')}');
      return;
    }
    final DVGraphModel model = matches.first;
    if (asJson) {
      _emit(const JsonEncoder.withIndent('  ').convert(model.toJson()));
      return;
    }
    _emit('${model.name}  ${model.source}');
    for (final DVGraphField field in model.fields) {
      // Named, marked, never valued.
      _emit('  ${field.type} ${field.name}'
          '${field.sensitive ? '  (sensitive)' : ''}');
    }
  }

  void _emitFunction(DartvelProjectGraph graph, String? name, bool asJson) {
    if (name == null) {
      throw DVCommandUsageError('Name the function to inspect.', usage: invocation);
    }
    final Iterable<DVGraphFunction> matches =
        graph.functions.where((DVGraphFunction f) => f.name == name);
    if (matches.isEmpty) {
      _emit('Function "$name" not found. Known functions: '
          '${graph.functions.isEmpty ? '(none)' : graph.functions.map((DVGraphFunction f) => f.name).join(', ')}');
      return;
    }
    final DVGraphFunction function = matches.first;
    if (asJson) {
      _emit(const JsonEncoder.withIndent('  ').convert(function.toJson()));
      return;
    }
    _emit('${function.name}  ${function.method} ${function.path}  '
        '${function.source}');
  }

  void _emitList(
    bool asJson,
    List<Map<String, Object?>> json,
    Iterable<String> lines,
    String whenEmpty,
  ) {
    if (asJson) {
      _emit(const JsonEncoder.withIndent('  ').convert(json));
      return;
    }
    if (json.isEmpty) {
      _emit(whenEmpty);
      return;
    }
    lines.forEach(_emit);
  }

  /// Every `@DVBackendCron` and `@DVClientCron`, read the way the generated
  /// server and client register them, with the next time each runs on this
  /// machine's clock (the clock the scheduler ticks on).
  Future<void> _emitSchedules(String root, bool asJson) async {
    final schedules = await BackendGenerator.cronSchedules(
      root: root,
      pkgName: _packageName(root),
    );
    final DateTime now = _clock();
    final List<Map<String, Object?>> json = <Map<String, Object?>>[];
    final List<String> lines = <String>[];
    for (final schedule in schedules) {
      DateTime? next;
      String? problem;
      try {
        next = DVCronSchedule.parse(schedule.cron).nextAfter(now);
      } on FormatException catch (error) {
        problem = 'invalid: ${error.message}';
      }
      final String runsOn = schedule.client ? 'app' : 'server';
      json.add(<String, Object?>{
        'name': schedule.name,
        'cron': schedule.cron,
        'runsOn': runsOn,
        'catchUp': schedule.catchUp,
        'nextRun': next?.toIso8601String(),
        'file': schedule.file,
      });
      final String when = problem ?? (next == null ? 'never' : 'next ${_minute(next)}');
      final String catchUp = switch (schedule.catchUp) {
        true => 'catch-up on',
        false => 'catch-up off',
        null => 'catch-up default',
      };
      lines.add('${schedule.name}  ${schedule.cron}  $runsOn  $when  $catchUp  ${schedule.file}');
    }
    _emitList(asJson, json, lines, 'No @DVBackendCron or @DVClientCron schedules found.');
  }

  static String _minute(DateTime at) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${at.year}-${two(at.month)}-${two(at.day)} ${two(at.hour)}:${two(at.minute)} '
        '${at.isUtc ? 'UTC' : at.timeZoneName}';
  }

  void _emitSummary(DartvelProjectGraph graph) {
    _emit('graphVersion ${graph.graphVersion}');
    _emit('  routes     ${graph.routes.length}');
    _emit('  models     ${graph.models.length}');
    _emit('  functions  ${graph.functions.length}');
    _emit('  jobs       ${graph.jobs.length}');
    _emit('');
    _emit('dartvel inspect routes | models | functions | jobs');
    _emit('dartvel inspect model <Name> | function <name>');
    _emit('dartvel inspect adoption');
    _emit('dartvel inspect --json');
  }

  // ignore: avoid_print
  void _emit(String line) => print(line);

  static String _packageName(String root) {
    final File pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return 'app';
    final Object? loaded = loadYaml(pubspec.readAsStringSync());
    if (loaded is YamlMap && loaded['name'] is String) {
      return loaded['name'] as String;
    }
    return 'app';
  }
}
