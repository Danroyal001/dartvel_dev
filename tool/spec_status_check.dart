// Validates docs/spec-status.json against NEW_SPEC.md and the tree.
//
// The labels in that index are only worth having if something checks them.
// Without this, a section stays "Shipped" long after the code it named moved,
// which is the drift the Specification Status section exists to end.
//
//   dart run tool/spec_status_check.dart
//
// Exits non-zero and prints every problem it found, rather than the first.
import 'dart:convert';
import 'dart:io';

import 'ci/spec_coverage.dart';

const _statuses = <String>{'Designed', 'Partial', 'Shipped'};
const _stabilities = <String>{'Draft', 'Contract'};

int main(List<String> arguments) {
  final root = Directory.current.path;
  final specFile = File('$root/NEW_SPEC.md');
  final indexFile = File('$root/docs/spec-status.json');

  if (!specFile.existsSync()) return _fail(['NEW_SPEC.md not found']);
  if (!indexFile.existsSync()) return _fail(['docs/spec-status.json not found']);

  // Through the shared reader, which skips fenced code blocks.
  //
  // This used to take any line starting with "# ", and the specification is
  // full of shell samples whose comments start the same way. So it demanded
  // an index entry for `# Mobile`, `# Web`, `# Desktop`, `# etc.` and three
  // others -- and somebody added them, which is why the index carried seven
  // sections that were comments in a bash block. Five of them had no status,
  // no stability and no evidence, because there was nothing to say.
  final specSections = dvSpecHeadings(specFile.readAsStringSync());

  final Object? decoded;
  try {
    decoded = jsonDecode(indexFile.readAsStringSync());
  } on FormatException catch (error) {
    return _fail(['docs/spec-status.json is not valid JSON: ${error.message}']);
  }
  if (decoded is! Map<String, Object?> || decoded['sections'] is! List) {
    return _fail(['docs/spec-status.json must be an object with a "sections" list']);
  }

  final problems = <String>[];
  final seen = <String>{};

  // The Dart sources an evidence symbol is looked up in, read once and only
  // when some entry names a symbol.
  List<String>? sourceCache;
  List<String> sources() => sourceCache ??= _dartSources(root);

  for (final entry in decoded['sections']! as List<Object?>) {
    if (entry is! Map<String, Object?>) {
      problems.add('A "sections" entry is not an object.');
      continue;
    }
    final name = entry['section'];
    if (name is! String || name.isEmpty) {
      problems.add('A "sections" entry has no "section" name.');
      continue;
    }
    if (!seen.add(name)) problems.add('$name: listed more than once.');
    if (!specSections.contains(name)) {
      problems.add('$name: no such section in NEW_SPEC.md.');
      continue;
    }
    // Narrative sections describe no API, so they carry no labels.
    if (entry['kind'] == 'narrative') continue;

    final stability = entry['stability'];
    if (stability is! String || !_stabilities.contains(stability)) {
      problems.add('$name: stability must be one of ${_stabilities.join(', ')}.');
    }
    final status = entry['status'];
    if (status is! String || !_statuses.contains(status)) {
      problems.add('$name: status must be one of ${_statuses.join(', ')}.');
      continue;
    }

    final evidence = entry['evidence'];
    final paths = evidence is List
        ? evidence.whereType<String>().toList()
        : const <String>[];

    // The rule the whole index rests on: a claim that something is built must
    // name what proves it, and that thing must exist.
    if (status != 'Designed') {
      if (paths.isEmpty) {
        problems.add('$name: "$status" must cite at least one evidence path.');
      }
      for (final path in paths) {
        // A promised API name, not a file: it has to be declared in the
        // sources, or the section is claiming a member nobody wrote.
        final String? symbol = dvEvidenceSymbol(path);
        if (symbol != null) {
          if (!dvSymbolExists(symbol, sources())) {
            problems.add('$name: evidence symbol "$symbol" is not declared '
                'in packages/*/lib, modules/ or lib/.');
          }
          continue;
        }
        final exists = File('$root/$path').existsSync() ||
            Directory('$root/$path').existsSync();
        if (!exists) problems.add('$name: evidence "$path" does not exist.');
      }
    } else if (paths.isNotEmpty) {
      problems.add('$name: "Designed" cites evidence; use Partial or Shipped.');
    }

    // The opposite lie: a Shipped entry whose own text lists what is not
    // built. Routing, Authorization, Database, Admin and Deployment were all
    // Shipped with "Absent:" and "Not built:" in the entry, and the label is
    // what a reader sees. A Shipped section has nothing absent.
    if (status == 'Shipped') {
      final absent = entry['absent'];
      if (absent is String && dvAbsentContradictsShipped(absent)) {
        problems.add('$name: "Shipped" but the entry still lists something '
            'absent or not built. Mark it Partial, or remove what has been '
            'built from the text.');
      }
    }

    // "Partial" without saying which part is missing is indistinguishable from
    // "Shipped" to a reader, which is how a gap stops being visible.
    if (status == 'Partial') {
      final absent = entry['absent'];
      if (absent is! String || absent.trim().isEmpty) {
        problems.add('$name: "Partial" must say what is absent.');
      } else if (RegExp(r'Absent:\s*nothing named here', caseSensitive: false)
          .hasMatch(absent)) {
        // Non-empty was the whole of the old rule, and a section that closed
        // its last gap kept saying Partial while its own prose said nothing
        // was missing. Scheduling sat that way from the moment its client
        // ticking landed: a check that asks whether a field has text in it
        // cannot tell what the text says.
        problems.add(
          '$name: "Partial" but the entry names no absence. Promote it to '
          '"Shipped", or say what is still missing.',
        );
      }
    }
  }

  for (final name in specSections) {
    if (!seen.contains(name)) {
      problems.add('$name: section is missing from docs/spec-status.json.');
    }
  }

  // The labels the specification prints, against the ones the index records.
  // The Specification Status section says every h1 carries both, and a label
  // in prose that disagrees with the index is the drift this file exists to
  // end -- with the added sting that the prose is what a reader believes.
  final labels = dvSpecLabels(specFile.readAsStringSync());
  for (final entry in decoded['sections']! as List<Object?>) {
    if (entry is! Map<String, Object?>) continue;
    final name = entry['section'];
    if (name is! String || entry['kind'] == 'narrative') continue;
    if (!specSections.contains(name)) continue;

    final printed = labels[name];
    if (printed == null) {
      problems.add('$name: the section prints no '
          '"Stability: ... · Status: ..." line.');
      continue;
    }
    if (printed.stability != entry['stability'] ||
        printed.status != entry['status']) {
      problems.add('$name: the section prints '
          '${printed.stability}/${printed.status}; the index records '
          '${entry['stability']}/${entry['status']}.');
    }
  }

  if (problems.isNotEmpty) return _fail(problems);

  // The README's feature table makes the same claim in a second place, and a
  // second place is where a claim goes stale. It said PWA was implemented
  // while the index recorded it as having no service worker at all -- which
  // is most of what a PWA is -- and nothing noticed, because nothing checked.
  // A Shipped section whose own subsection prints Designed or Partial is
  // Shipped only in its heading: State held "Signals outside Flutter",
  // Forms held autosave, Admin held its logs and traces views, each labelled
  // Designed under a Shipped h1.
  problems.addAll(dvSubsectionContradictions(
    statusBySection: <String, String>{
      for (final entry in (decoded['sections']! as List).whereType<Map<String, Object?>>())
        if (entry['section'] is String && entry['status'] is String)
          entry['section']! as String: entry['status']! as String,
    },
    subsections: dvSpecSubsectionLabels(specFile.readAsStringSync()),
  ));

  problems.addAll(_readmeDisagreements(root, decoded));
  if (problems.isNotEmpty) return _fail(problems);

  final labelled = seen.length - _narrativeCount(decoded);
  stdout.writeln('spec-status: ${seen.length} sections, $labelled labelled, '
      'all evidence present.');
  return 0;
}

int _narrativeCount(Map<String, Object?> decoded) => (decoded['sections']! as List)
    .whereType<Map<String, Object?>>()
    .where((e) => e['kind'] == 'narrative')
    .length;

/// Rows in the README's feature table whose badge contradicts the index.
///
/// The mapping is explicit rather than inferred from the row's name: a table
/// for readers and an index for tooling do not have to use the same words, and
/// guessing at the correspondence would fail in whichever direction is
/// quietest.
List<String> _readmeDisagreements(String root, Map<String, Object?> decoded) {
  final readme = File('$root/README.md');
  if (!readme.existsSync()) return const <String>[];

  const rowToSection = <String, String>{
    'UI Primitives': 'UI',
    'Routing': 'Routing',
    'State Management': 'State',
    'Data models & Forms': 'Models',
    'Data API for other sites and apps': 'Admin, Devtools, and Scaffolding',
    'Record History': 'Record History and Optimistic Concurrency',
    'Offline-First Models': 'Offline-First Models',
    'Local data models': 'Offline-First Models',
    'Backend Runtime': 'Backend',
    'Database': 'Database',
    'Cache': 'Cache',
    'Billing': 'Billing',
    'File Storage': 'File Storage',
    'Queues & Jobs': 'Queues, Jobs, and Signals',
    'Events & Observers': 'Queues, Jobs, and Signals',
    'Authentication': 'Authentication',
    'Sessions & Second Factor': 'Sessions and Account Management',
    'Outbound HTTP': 'Outbound HTTP',
    'Outbound Webhooks': 'Outbound Webhooks',
    'Platform APIs': 'Platform',
    'Audio Calls': 'Platform',
    'Notifications': 'Mail and Notifications',
    'Search': 'Search',
    'Semantic Search': 'Semantic Search and Embeddings',
    'AI Integration': 'AI',
    'PWA': 'PWA',
    // The font step is specified in the PWA section, with the worker: both
    // are what a web page costs to load.
    'Web fonts': 'PWA',
    'SEO': 'SEO',
    'Feature Flags': 'Feature Flags and Staged Rollout',
    'OTA Updates': 'OTA Updates',
    'Crash Reporting': 'Crash Reporting and Release Health',
    'Usage Metering': 'Usage Metering and Quotas',
    'Observability': 'Monitoring and Observability',
    'Sensitive Fields': 'Sensitive Model Fields',
    'Lifecycle Signals': 'Lifecycle Signals',
    'Modules': 'Modules',
    'Module Sources': 'Module Sources',
    'Native Binding Graph': 'Native Binding Graph',
    'Module Health': 'Module Health',
    'Reversible Transactions': 'Reversible Transactions',
    'Scheduling': 'Scheduling',
    'Testing': 'Testing',
    'Deployment': 'Deployment',
    'Dartvel Studio': 'Dartvel Studio',
    'Development Builds': 'Dev Client',
    'Development Builds & Preview': 'Dev Client',
    'Dartvel Cloud': 'Dartvel Cloud',
    'Data Workflows': 'Data Import, Export, and Reporting',
    'Secrets': 'Secrets and Environments',
    'i18n': 'Internationalization and Localization',
    'Accessibility': 'Accessibility',
    'Terminal Rendering': 'Terminal Rendering',
    'Multi-Window': 'Multi-Window',
    'Kiosk Mode': 'Kiosk Mode',
    'Build Targets': 'Embedded, Television, and Extension Build Targets',
    'Coding Agents': 'Coding Agent Documentation',
  };

  final status = <String, String>{
    for (final entry
        in (decoded['sections']! as List).whereType<Map<String, Object?>>())
      '${entry['section']}': '${entry['status']}',
  };

  final problems = <String>[];
  final rowPattern = RegExp(r'^\| \*\*(.+?)\*\* \|.*\| (.+?) \|$', multiLine: true);
  for (final match in rowPattern.allMatches(readme.readAsStringSync())) {
    final row = match.group(1)!;
    final badge = match.group(2)!;
    final claimed = badge.contains('✅')
        ? 'Shipped'
        : badge.contains('⚠️')
            ? 'Partial'
            : badge.contains('📐')
                ? 'Designed'
                : null;
    if (claimed == null) continue;

    // A badged row nobody mapped used to be skipped, which is how a row can
    // claim a status for years with nothing comparing it. Unmapped is a
    // failure, and so is a mapping to a section the index does not have:
    // 'Backend Runtime' pointed at 'Backend Functions', which never existed,
    // so that row was never checked either.
    final section = rowToSection[row];
    if (section == null) {
      problems.add('README feature table row "$row" carries a status badge '
          'and no spec section in rowToSection, so nothing checks it.');
      continue;
    }
    final recorded = status[section];
    if (recorded == null) {
      problems.add('README feature table row "$row" maps to "$section", '
          'which docs/spec-status.json does not record.');
      continue;
    }
    if (claimed != recorded) {
      problems.add(
        'README feature table says "$row" is $claimed; docs/spec-status.json '
        'records $section as $recorded.',
      );
    }
  }
  return problems;
}

/// Every Dart source an API symbol can be declared in.
List<String> _dartSources(String root) {
  final List<String> sources = <String>[];
  final List<Directory> roots = <Directory>[
    Directory('$root/modules'),
    Directory('$root/lib'),
    for (final FileSystemEntity package
        in Directory('$root/packages').listSync())
      if (package is Directory) Directory('${package.path}/lib'),
  ];
  for (final Directory directory in roots) {
    if (!directory.existsSync()) continue;
    for (final FileSystemEntity file
        in directory.listSync(recursive: true, followLinks: false)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      if (file.path.contains('/build/') || file.path.contains('/.dart_tool/')) {
        continue;
      }
      sources.add(file.readAsStringSync());
    }
  }
  return sources;
}

int _fail(List<String> problems) {
  stderr.writeln('spec-status: ${problems.length} problem(s)');
  for (final problem in problems) {
    stderr.writeln('  - $problem');
  }
  exitCode = 1;
  return 1;
}
