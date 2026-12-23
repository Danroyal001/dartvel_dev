/// The project portion of an upgrade, sharing the CLI's transaction.
library;

import 'dart:io';

import 'package:dartvel_core/dartvel.dart' show DVContext;
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:yaml/yaml.dart';
import 'package:yaml_edit/yaml_edit.dart';

class const DVProjectRelease({
  required final String version,
  required final String generator,
  required final String dart,
  required final String flutter,
}) {
  Map<String, Object?> toJson() => {
    'version': version,
    'generator': generator,
    'dart': dart,
    'flutter': flutter,
  };

  static DVProjectRelease fromJson(Map<String, Object?> json) {
    String version(String key) {
      final value = json[key];
      if (value is! String) {
        throw StateError('Release metadata is missing $key.');
      }
      Version.parse(value);
      return value;
    }

    return DVProjectRelease(
      version: version('version'),
      generator: version('generator'),
      dart: version('dart'),
      flutter: version('flutter'),
    );
  }
}

class const DVProjectUpgradePlan(
  final String pubspec,
  final List<String> reports,
);

typedef DVProjectProcess = Future<int> Function(
  String executable,
  List<String> args,
  String root,
);

/// Walk upward, accepting a configuration section or a Dartvel dependency.
String? dvFindUpgradeProject(String from) {
  var directory = Directory(from).absolute;
  while (true) {
    final file = File(p.join(directory.path, 'pubspec.yaml'));
    if (file.existsSync()) {
      final yaml = loadYaml(file.readAsStringSync());
      if (yaml is YamlMap &&
          (yaml.containsKey('dartvel') ||
              ['dependencies', 'dev_dependencies'].any((section) {
                final deps = yaml[section];
                return deps is YamlMap &&
                    deps.keys.any((key) => '$key'.startsWith('dartvel_'));
              }))) {
        return directory.path;
      }
    }
    final parent = directory.parent;
    if (parent.path == directory.path) return null;
    directory = parent;
  }
}

bool dvProjectUsesFlutter(YamlMap yaml) =>
    yaml.containsKey('flutter') ||
    ['dependencies', 'dev_dependencies'].any((section) {
      final deps = yaml[section];
      return deps is YamlMap &&
          deps['flutter'] is YamlMap &&
          deps['flutter']['sdk'] == 'flutter';
    });

/// Used by both --plan and the write path. Source declarations are untouched;
/// an override still leaves the hosted declaration ready for its later removal.
DVProjectUpgradePlan dvProjectUpgradePlan(
  String root,
  DVProjectRelease release,
) {
  final text = File(p.join(root, 'pubspec.yaml')).readAsStringSync();
  final yaml = loadYaml(text);
  if (yaml is! YamlMap) throw StateError('pubspec.yaml must be a mapping.');
  final editor = YamlEditor(text);
  final reports = <String>[];
  void update(List<Object> path, String value) {
    final node = editor.parseAt(path, orElse: () => wrapAsYamlNode(null));
    editor.update(
      path,
      wrapAsYamlNode(
        value,
        scalarStyle: node is YamlScalar ? node.style : .ANY,
      ),
    );
  }

  for (final section in ['dependencies', 'dev_dependencies']) {
    final deps = yaml[section];
    if (deps is! YamlMap) continue;
    for (final entry in deps.entries) {
      final name = '${entry.key}';
      if (!name.startsWith('dartvel_')) continue;
      final value = entry.value;
      if (value is YamlMap &&
          (value.containsKey('path') ||
              value.containsKey('git') ||
              value.containsKey('sdk'))) {
        reports.add('$section.$name: source declaration left unchanged');
        continue;
      }
      final target =
          '^${name == 'dartvel_generator' ? release.generator : release.version}';
      final path = <Object>[section, name, if (value is YamlMap) 'version'];
      final old = value is YamlMap ? value['version'] : value;
      if (old is String) {
        final constraint = VersionConstraint.parse(old);
        final version = Version.parse(target.substring(1));
        if (constraint is VersionRange &&
            constraint.min != null &&
            constraint.min! > version) {
          throw StateError(
            '$section.$name is newer than release $version; refusing to downgrade.',
          );
        }
      }
      if (old != target) {
        update(path, target);
        reports.add('$section.$name: ${old ?? 'any'} → $target');
      }
    }
  }
  for (final fileName in ['pubspec.yaml', 'pubspec_overrides.yaml']) {
    final file = File(p.join(root, fileName));
    if (!file.existsSync()) continue;
    final doc = fileName == 'pubspec.yaml'
        ? yaml
        : loadYaml(file.readAsStringSync());
    final overrides = doc is YamlMap ? doc['dependency_overrides'] : null;
    if (overrides is YamlMap) {
      for (final name in overrides.keys) {
        if ('$name'.startsWith('dartvel_')) {
          reports.add(
            '$fileName: $name override left unchanged; it takes precedence',
          );
        }
      }
    }
  }
  final environment = yaml['environment'];
  if (environment == null) editor.update(['environment'], <String, Object?>{});
  if (environment != null && environment is! YamlMap) {
    throw StateError('environment must be a mapping.');
  }
  for (final entry in {
    'sdk': '>=${release.dart} <4.0.0',
    if (dvProjectUsesFlutter(yaml)) 'flutter': '>=${release.flutter}',
  }.entries) {
    final old = environment is YamlMap ? environment[entry.key] : null;
    // Do not lower a project's deliberately stricter minimum or lose its
    // upper bound. Reject a range incompatible with the release's floor.
    var target = entry.value;
    if (old is String) {
      final constraint = VersionConstraint.parse(old);
      final floor = Version.parse(
        entry.key == 'sdk' ? release.dart : release.flutter,
      );
      if (constraint is VersionRange) {
        if (constraint.min != null && constraint.min! >= floor) continue;
        final upper = constraint.max;
        if (upper != null && upper <= floor) {
          throw StateError(
            'environment.${entry.key} excludes the release floor $floor.',
          );
        }
        final upperText =
            RegExp(r'<=?\s*[^ ]+').firstMatch(old)?.group(0) ??
            (upper == null
                ? null
                : '${constraint.includeMax ? '<=' : '<'}${upper.toString().replaceFirst(RegExp(r'-0$'), '')}');
        target = '>=$floor${upperText == null ? '' : ' $upperText'}';
      }
    }
    if (old != target) {
      update(['environment', entry.key], target);
      reports.add('environment.${entry.key}: ${old ?? '(missing)'} → $target');
    }
  }
  return DVProjectUpgradePlan(editor.toString(), reports);
}

/// Preserve the project, including untracked output and resolution state.
/// Git metadata and build artifacts cannot be changed by pub get/routes and
/// are excluded to avoid copying an entire repository history or native build.
Future<void> dvApplyProjectUpgrade(
  DVContext context,
  String root,
  DVProjectRelease release, {
  required String executable,
  required void Function(String) out,
  DVProjectProcess? run,
}) async {
  final plan = dvProjectUpgradePlan(root, release);
  final flutter = dvProjectUsesFlutter(loadYaml(plan.pubspec) as YamlMap);
  final backup = Directory.systemTemp.createTempSync('dartvel-upgrade-backup-');
  const excluded = {'.git', 'build'};
  void copy(String from, String to) {
    Directory(to).createSync(recursive: true);
    for (final entity in Directory(from).listSync(followLinks: false)) {
      if (excluded.contains(p.basename(entity.path))) continue;
      final target = p.join(to, p.basename(entity.path));
      if (entity is Link) {
        Link(target).createSync(entity.targetSync());
      } else if (entity is Directory) {
        copy(entity.path, target);
      } else if (entity is File) {
        entity.copySync(target);
      }
    }
  }

  try {
    copy(root, backup.path);
  } catch (_) {
    backup.deleteSync(recursive: true);
    rethrow;
  }
  context.compensate(() {
    for (final entity in Directory(root).listSync(followLinks: false)) {
      if (!excluded.contains(p.basename(entity.path))) {
        entity.deleteSync(recursive: true);
      }
    }
    copy(backup.path, root);
    backup.deleteSync(recursive: true);
  });
  context.afterCommit(() => backup.deleteSync(recursive: true));
  File(p.join(root, 'pubspec.yaml')).writeAsStringSync(plan.pubspec);
  for (final report in plan.reports) {
    out(report);
  }
  final execute =
      run ??
      (String exe, List<String> args, String at) async {
        final process = await Process.start(
          exe,
          args,
          workingDirectory: at,
          runInShell: Platform.isWindows,
          mode: .inheritStdio,
        );
        return process.exitCode;
      };
  for (final command in [
    (flutter ? 'flutter' : 'dart', ['pub', 'get']),
    (executable, ['routes']),
  ]) {
    final code = await execute(command.$1, command.$2, root);
    if (code != 0) {
      throw StateError(
        '${command.$1} ${command.$2.join(' ')} failed ($code); upgrade rolled back.',
      );
    }
  }
  out('Project upgraded to Dartvel ${release.version}.');
}
