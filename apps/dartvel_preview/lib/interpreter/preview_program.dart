/// A project's code, compiled to bytecode by `dartvel dev`, run in Preview.
///
/// This is what lets a release build of Preview, the one a store can carry,
/// open any Dartvel project without that project being built for the device:
/// `dartvel dev` compiles the project's pages to dart_eval bytecode against
/// the APIs this build bridges, and this file runs them, with Flutter's own
/// layout and painting underneath.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:dart_eval/dart_eval.dart';
import 'package:flutter_eval/flutter_eval.dart';
import 'package:flutter_eval/widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'dartvel_eval_plugin.dart';

/// One page of the project, as `dartvel dev` describes it.
class PreviewRoute {
  const PreviewRoute({
    required this.path,
    this.title,
    this.showAppBar = false,
  });

  factory PreviewRoute.fromJson(Map<String, Object?> json) => PreviewRoute(
        path: json['path']! as String,
        title: json['title'] as String?,
        showAppBar: json['showAppBar'] == true,
      );

  final String path;
  final String? title;
  final bool showAppBar;
}

/// What `dartvel dev` answers: the program, or why there is none.
sealed class PreviewAnswer {
  const PreviewAnswer(this.sequence);

  /// Rises whenever what `dartvel dev` serves changes.
  final int sequence;

  /// Reads the program endpoint's JSON. Anything it cannot read is a
  /// [PreviewRefusal] that says so, never an exception.
  static PreviewAnswer fromJson(Object? json) {
    if (json is! Map) {
      return const PreviewRefusal(0,
          message: 'dartvel dev answered with something Preview cannot read.');
    }
    final int sequence = (json['sequence'] as num?)?.toInt() ?? 0;
    final Object? refusal = json['refusal'];
    if (refusal is Map) {
      return PreviewRefusal(
        sequence,
        message: '${refusal['message'] ?? ''}',
        missing: <String>[
          for (final Object? item in refusal['missing'] as List? ?? const [])
            '$item',
        ],
      );
    }
    final Object? program = json['program'];
    if (program is! String) {
      return PreviewRefusal(sequence,
          message: 'dartvel dev sent no program. Update dartvel and Preview.');
    }
    return PreviewProgram(
      sequence,
      name: json['name'] as String? ?? 'project',
      library: json['library']! as String,
      bytecode: base64Decode(program),
      routes: <PreviewRoute>[
        for (final Object? route in json['routes'] as List? ?? const [])
          if (route is Map) PreviewRoute.fromJson(route.cast<String, Object?>()),
      ],
    );
  }
}

/// The project could not be compiled for Preview, and why.
class PreviewRefusal extends PreviewAnswer {
  const PreviewRefusal(super.sequence,
      {required this.message, this.missing = const <String>[]});

  final String message;

  /// Each API or package the project uses that this Preview does not bridge.
  final List<String> missing;
}

/// A project's pages as bytecode.
class PreviewProgram extends PreviewAnswer {
  const PreviewProgram(
    super.sequence, {
    required this.name,
    required this.library,
    required this.bytecode,
    required this.routes,
  });

  final String name;

  /// The entry library `dartvel dev` wrote, with `dvPreviewStart` and
  /// `dvPreviewPage`.
  final String library;
  final Uint8List bytecode;
  final List<PreviewRoute> routes;

  /// Loads the bytecode into a fresh interpreter with every bridge this build
  /// has, and runs the project's `main`. Throws [PreviewRunError] when the
  /// project cannot start.
  PreviewRun start() {
    final Runtime runtime;
    try {
      runtime = Runtime(Uint8List.fromList(bytecode).buffer)
        ..addPlugin(flutterEvalPlugin)
        ..addPlugin(const DartvelPreviewPlugin());
    } on Object catch (error) {
      throw PreviewRunError(
          'This Preview cannot load the program dartvel dev sent: $error');
    }
    final Object? started;
    try {
      started = runtime.executeLib(library, 'dvPreviewStart');
    } on Object catch (error) {
      throw PreviewRunError('lib/main.dart stopped before the app started: '
          '${previewErrorText(error)}');
    }
    if (started != true) {
      throw const PreviewRunError(
          'lib/main.dart did not call DV.run(), so there is no app to open.');
    }
    return PreviewRun._(this, runtime);
  }
}

/// A started program: builds its pages.
class PreviewRun {
  PreviewRun._(this.program, this._runtime);

  final PreviewProgram program;
  final Runtime _runtime;

  /// The widget the project's page at [path] builds in [context].
  Widget page(BuildContext context, String path) =>
      _runtime.executeLib(program.library, 'dvPreviewPage', arguments: {
        'context': $BuildContext.wrap(context),
        'path': path,
      }) as Widget;
}

class PreviewRunError implements Exception {
  const PreviewRunError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The first line of an interpreter error, which is the part that says what
/// went wrong; the rest is the interpreter's own stack.
String previewErrorText(Object error) {
  final String text = '$error'.trim();
  final int newline = text.indexOf('\n');
  return newline < 0 ? text : text.substring(0, newline);
}
