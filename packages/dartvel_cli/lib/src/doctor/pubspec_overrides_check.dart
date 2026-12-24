/// Whether a project's `pubspec_overrides.yaml` drops the overrides its own
/// `pubspec.yaml` declares.
///
/// pub reads `dependency_overrides` from `pubspec_overrides.yaml` in place of
/// the pubspec's whenever the file names that key -- even empty -- and says
/// nothing about the ones it stopped applying. An application that pinned a
/// package for a reason (`image: 4.10.2`, because `pdf` needs an `archive`
/// the newer `image` cannot use) and then added the file to build against a
/// local Dartvel resolved the newer package with no warning, and found out
/// from a compile error minutes into the build.
///
/// Dartvel does not decide which file pub reads, so it cannot merge the two.
/// It says which of the application's overrides the file leaves out, with
/// each as it was declared so it can be copied across, before anything is
/// resolved: `dartvel build` and `dartvel dev` print it as a warning and go
/// on, and `dartvel doctor` reports it. An override the file restates with
/// another value is the file's choice and is not reported.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

class DVPubspecOverridesCheck {
  const DVPubspecOverridesCheck({required this.dropped, required this.lines});

  /// The packages the pubspec overrides and `pubspec_overrides.yaml` leaves
  /// out, in the pubspec's order.
  final List<String> dropped;

  /// What to tell the developer; empty when nothing is dropped.
  final List<String> lines;

  /// Whether every override the pubspec declares is still applied.
  bool get ok => lines.isEmpty;

  static const String fileName = 'pubspec_overrides.yaml';

  static DVPubspecOverridesCheck run(String root) {
    const DVPubspecOverridesCheck nothing = DVPubspecOverridesCheck(
      dropped: <String>[],
      lines: <String>[],
    );
    final File overridesFile = File(p.join(root, fileName));
    final File pubspecFile = File(p.join(root, 'pubspec.yaml'));
    if (!overridesFile.existsSync() || !pubspecFile.existsSync()) {
      return nothing;
    }

    final YamlMap? pubspec = _mapOf(pubspecFile);
    // A pubspec that does not parse has its own message from whatever reads
    // it next; a second one from here would only point somewhere else.
    if (pubspec == null) return nothing;
    final Object? declared = pubspec['dependency_overrides'];
    if (declared is! YamlMap || declared.isEmpty) return nothing;

    final YamlMap? overrides;
    try {
      overrides = _mapOf(overridesFile, strict: true);
    } on YamlException catch (error) {
      return DVPubspecOverridesCheck(
        dropped: const <String>[],
        lines: <String>[
          '$fileName does not parse (${error.message}), so pub will refuse '
              'it; the dependency_overrides in pubspec.yaml are not applied '
              'until it does.',
        ],
      );
    }
    // pub keeps the pubspec's overrides unless the file names the key.
    if (overrides == null || !overrides.containsKey('dependency_overrides')) {
      return nothing;
    }
    final Object? replacing = overrides['dependency_overrides'];
    final Set<String> kept = <String>{
      if (replacing is YamlMap)
        for (final Object? name in replacing.keys) '$name',
    };

    final List<String> dropped = <String>[
      for (final Object? name in declared.keys)
        if (!kept.contains('$name')) '$name',
    ];
    if (dropped.isEmpty) return nothing;

    final String source = pubspecFile.readAsStringSync();
    return DVPubspecOverridesCheck(
      dropped: dropped,
      lines: <String>[
        '$fileName replaces the dependency_overrides in pubspec.yaml, and '
            'leaves out ${dropped.length == 1 ? 'one' : '${dropped.length}'} '
            'of them: ${dropped.join(', ')}. pub resolves '
            '${dropped.length == 1 ? 'it' : 'them'} as if never overridden.',
        'Copy what pubspec.yaml declares into the dependency_overrides of '
            '$fileName to keep ${dropped.length == 1 ? 'it' : 'them'}:',
        for (final String name in dropped)
          ..._declaration(source, declared, name),
      ],
    );
  }

  static YamlMap? _mapOf(File file, {bool strict = false}) {
    try {
      final Object? document = loadYaml(file.readAsStringSync());
      return document is YamlMap ? document : null;
    } on YamlException {
      if (strict) rethrow;
      return null;
    }
  }

  /// [name]'s entry under `dependency_overrides` as the pubspec wrote it,
  /// indented under the key, so it can be pasted as it is.
  static List<String> _declaration(
    String source,
    YamlMap declared,
    String name,
  ) {
    final YamlNode? key = declared.nodes.keys
        .whereType<YamlNode>()
        .where((YamlNode node) => '${node.value}' == name)
        .firstOrNull;
    final YamlNode? value = declared.nodes[name];
    if (key != null && value != null) {
      final int start = key.span.start.offset;
      final int end = value.span.end.offset;
      if (start >= 0 && end <= source.length && start < end) {
        final List<String> text = source
            .substring(source.lastIndexOf('\n', start) + 1, end)
            .trimRight()
            .split('\n');
        final int indent = text.first.length - text.first.trimLeft().length;
        return <String>[
          for (final String line in text)
            '    ${line.length >= indent ? line.substring(indent) : line.trimLeft()}',
        ];
      }
    }
    return <String>['    $name: ${declared[name]}'];
  }
}
