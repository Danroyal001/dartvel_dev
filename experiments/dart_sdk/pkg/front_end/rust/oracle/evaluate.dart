// The reference the Rust constant evaluator is checked against (not a
// mirrored file; see ../README.md): upstream's
// `constants.transformLibraries`, from this checkout's source, run on a
// component read back from capture.dart's `<in>.pre.dill`.
//
// Writes `<out>.dill` (the whole component after constant evaluation) and
// `<out>.diags` (every message the evaluator reported, with its context,
// one field per line, in the order reported).
//
// Usage: dart --packages=<oracle package config> evaluate.dart (see main)
import 'dart:io';

import 'package:front_end/src/base/messages.dart' show LocatedMessage;
import 'package:front_end/src/kernel/constant_evaluator.dart' as constants;
import 'package:kernel/ast.dart';
import 'package:kernel/binary/ast_to_binary.dart';
import 'package:kernel/class_hierarchy.dart';
import 'package:kernel/core_types.dart';
import 'package:kernel/target/targets.dart';
import 'package:kernel/type_environment.dart';
import 'package:vm/modular/target/vm.dart';

import 'pre_lowering_binary.dart';

class RecordingReporter extends constants.ErrorReporter {
  final StringBuffer out = new StringBuffer();
  bool seenError;

  new(this.seenError);

  @override
  bool get supportsTrackingReportedErrors => true;

  @override
  bool get hasSeenError => seenError;

  void write(String label, LocatedMessage message) {
    out.writeln(
      '$label ${message.code.name} ${message.uri} '
      '${message.charOffset} ${message.length}',
    );
    out.writeln('  problem: ${message.problemMessage}');
    if (message.correctionMessage != null) {
      out.writeln('  correction: ${message.correctionMessage}');
    }
  }

  @override
  void report(LocatedMessage message, [List<LocatedMessage>? context]) {
    // Constant evaluation reports errors only (KernelConstantErrorReporter
    // adds them as problems with the message's own severity, which for
    // every constant evaluation message is error).
    seenError = true;
    write('message', message);
    for (LocatedMessage contextMessage in context ?? const []) {
      write('context', contextMessage);
    }
  }
}

void run(String input, String output) {
  List<String> libs = new File('$input.libs').readAsLinesSync();
  bool hasSeenError = libs.first == 'hasSeenError=true';
  Map<String, String>? defines = {};
  List<String> uris = [];
  for (String line in libs.skip(1)) {
    if (line.isEmpty) continue;
    if (line == 'nodefines') {
      defines = null;
    } else if (line.startsWith('define ')) {
      int equals = line.indexOf('=');
      defines![line.substring(7, equals)] = line.substring(equals + 1);
    } else {
      uris.add(line);
    }
  }

  Component component = new Component();
  // capture.dart writes .pre.dill in the oracle's pre-lowering encoding.
  new PreLoweringBinaryBuilder(
    new File('$input.pre.dill').readAsBytesSync(),
  ).readPreLoweringComponent(component);
  List<Library> libraries = [
    for (String uri in uris)
      component.libraries.firstWhere((l) => '${l.importUri}' == uri),
  ];

  Target target = new VmTarget(new TargetFlags());
  CoreTypes coreTypes = new CoreTypes(component);
  ClassHierarchy hierarchy = new ClassHierarchy(component, coreTypes);
  TypeEnvironment environment = new TypeEnvironment(coreTypes, hierarchy);
  RecordingReporter reporter = new RecordingReporter(hasSeenError);
  constants.ConstantEvaluationData data = constants.transformLibraries(
    component,
    libraries,
    target,
    defines,
    environment,
    reporter,
    evaluateAnnotations: true,
    enableTripleShift: true,
    enableConstFunctions: false,
    enableConstructorTearOff: true,
    errorOnUnevaluatedConstant: false,
  );
  // What KernelTarget.runBuildTransformations does with the result before
  // anything else runs ("Added constant coverage").
  data.coverage.constructorCoverage.forEach((
    Uri fileUri,
    Set<Reference> value,
  ) {
    Source? source = component.uriToSource[fileUri];
    if (source != null) {
      source.constantCoverageConstructors ??= new Set<Reference>();
      source.constantCoverageConstructors!.addAll(value);
    }
  });

  BytesSink sink = new BytesSink();
  new BinaryPrinter(sink).writeComponentFile(component);
  new File('$output.dill').writeAsBytesSync(sink.builder.takeBytes());
  new File('$output.diags').writeAsStringSync(reporter.out.toString());
}

/// `evaluate.dart <in> <out>`, or `evaluate.dart --batch <list>` where each
/// line of <list> is `<in> <out>`. A component upstream cannot read back
/// leaves `<out>.refused` with the reader's error instead.
void main(List<String> args) {
  List<List<String>> jobs = args[0] == '--batch'
      ? [
          for (String line in new File(args[1]).readAsLinesSync())
            if (line.trim().isNotEmpty) line.split(' '),
        ]
      : [
          [args[0], args[1]],
        ];
  for (List<String> job in jobs) {
    try {
      run(job[0], job[1]);
    } catch (e) {
      new File('${job[1]}.refused').writeAsStringSync('$e\n');
    }
  }
}
