/// What a backend function declares about running in the background:
/// `@DVBackendFunction(background: true, durable: true, retries: 5, ...)`.
///
/// The options are read from the source and handed to the generated route as
/// the text they were written as. What is read is checked, because a function
/// that asked for something the build cannot give would otherwise run in the
/// request and look as if it had worked.
library;

import 'annotation_args.dart';
import 'model_rules.dart' show dvDartStringLiteral;

/// The background options of one function.
class DVBackgroundOptions {
  const DVBackgroundOptions({
    this.background = false,
    this.durable = false,
    this.retries = 2,
    this.queue,
    this.backoff,
    this.timeout,
  });

  /// Whether the call is taken now and run by a worker.
  final bool background;

  /// Whether the call is refused rather than put on a queue that loses it.
  final bool durable;

  /// How many more attempts follow a failed one.
  final int retries;

  /// The queue, as the string it names, or null for `default`.
  final String? queue;

  /// `const Duration(...)` source, or null for the annotation's default.
  final String? backoff;

  /// `const Duration(...)` source, or null for none.
  final String? timeout;
}

/// The background options [source]'s `@DVBackendFunction` declares. [rel] names
/// the file in a refusal; [returnType] is the function's return type and
/// [raw] says whether it takes the request itself.
DVBackgroundOptions dvBackgroundOptionsFromSource(
  String source, {
  required String rel,
  required String returnType,
  required bool raw,
  required List<String> parameterTypes,
}) {
  final String? args = dvAnnotationArgs(source, 'DVBackendFunction');
  if (args == null) return const DVBackgroundOptions();
  String? read(String name) {
    for (final String part in dvSplitArgs(args)) {
      final int colon = part.indexOf(':');
      if (colon < 0) continue;
      if (part.substring(0, colon).trim() == name) return part.substring(colon + 1).trim();
    }
    return null;
  }

  bool flag(String name) {
    final String? value = read(name);
    if (value == null || value == 'false') return false;
    if (value == 'true') return true;
    throw StateError(
      '$rel declares @DVBackendFunction($name: $value). Write true or false: '
      'the build reads it from the source, and an expression it cannot read '
      'would run the function in the request without a word.',
    );
  }

  final bool background = flag('background');
  final bool durable = flag('durable');
  final String? retriesSource = read('retries');
  final String? queueSource = read('queue');
  final String? backoffSource = read('backoff');
  final String? timeoutSource = read('timeout');

  if (!background) {
    if (durable) {
      throw StateError(
        '$rel declares @DVBackendFunction(durable: true) without background: '
        'true. A durable function runs through the queue, so it needs '
        'background: true; a durable function that hands its result back to '
        'the caller (a workflow engine) is not built.',
      );
    }
    for (final (String name, String? value) in <(String, String?)>[
      ('retries', retriesSource),
      ('queue', queueSource),
      ('backoff', backoffSource),
      ('timeout', timeoutSource),
    ]) {
      if (value != null) {
        throw StateError(
          '$rel declares @DVBackendFunction($name: ...) without background: '
          'true, where it would change nothing. Add background: true, or '
          'remove it.',
        );
      }
    }
    return const DVBackgroundOptions();
  }

  final String type = returnType.replaceAll(RegExp(r'\s+'), '');
  if (type != 'Future<void>' && type != 'void' && type.isNotEmpty) {
    throw StateError(
      '$rel is a background function that returns $returnType. The route '
      'answers 202 before the function runs, so there is no result to give: '
      'return Future<void>, and keep what the caller needs to read in a '
      'data model.',
    );
  }
  if (raw) {
    throw StateError(
      '$rel is a background function that takes the request itself. A request '
      'cannot be put on a queue: take its parts as parameters.',
    );
  }
  for (final String parameterType in parameterTypes) {
    final String bare = parameterType.replaceAll('?', '').trim();
    if (bare == 'DVFile' || bare == 'Uint8List' || bare.startsWith('Stream<') || bare == 'DVUpload') {
      throw StateError(
        '$rel is a background function with a $bare parameter. A call is '
        'written to a queue as JSON, which a file or a stream is not: '
        'store the file first and pass its key.',
      );
    }
  }

  int retries = 2;
  if (retriesSource != null) {
    final int? parsed = int.tryParse(retriesSource);
    if (parsed == null || parsed < 0) {
      throw StateError(
        '$rel declares @DVBackendFunction(retries: $retriesSource). Write a '
        'whole number of retries, 0 or more.',
      );
    }
    retries = parsed;
  }
  String? queue;
  if (queueSource != null) {
    queue = dvDartStringLiteral(queueSource);
    if (queue == null || !RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]*$').hasMatch(queue)) {
      throw StateError(
        "$rel declares @DVBackendFunction(queue: $queueSource). Write the queue's name as a string literal of letters, digits, \"-\" and \"_\".",
      );
    }
  }
  String? duration(String name, String? value) {
    if (value == null) return null;
    if (!RegExp(r'^(const\s+)?Duration\([^()]*\)$').hasMatch(value)) {
      throw StateError(
        '$rel declares @DVBackendFunction($name: $value). Write it as '
        'Duration(seconds: 30): the build copies it into the generated route, '
        'which cannot see anything else the application declares.',
      );
    }
    return value.startsWith('const') ? value : 'const $value';
  }

  return DVBackgroundOptions(
    background: true,
    durable: durable,
    retries: retries,
    queue: queue,
    backoff: duration('backoff', backoffSource),
    timeout: duration('timeout', timeoutSource),
  );
}

/// Whether [source]'s `@DVBackendFunction` declares `offline: true`, refused
/// here when the call could not be kept: a GET has nothing to keep, a raw
/// handler takes the request itself, a stream answers over time, and a file
/// is not JSON. [method] is the function's HTTP method.
bool dvOfflineFunctionFromSource(
  String source, {
  required String rel,
  required String method,
  required String returnType,
  required bool raw,
  required List<String> parameterTypes,
}) {
  final String? args = dvAnnotationArgs(source, 'DVBackendFunction');
  if (args == null) return false;
  String? value;
  for (final String part in dvSplitArgs(args)) {
    final int colon = part.indexOf(':');
    if (colon < 0) continue;
    if (part.substring(0, colon).trim() == 'offline') {
      value = part.substring(colon + 1).trim();
    }
  }
  if (value == null || value == 'false') return false;
  if (value != 'true') {
    throw StateError(
      '$rel declares @DVBackendFunction(offline: $value). Write true or false: '
      'the build reads it from the source.',
    );
  }
  final String verb = method.toUpperCase();
  if (verb == 'GET' || verb == 'HEAD') {
    throw StateError(
      '$rel is a $verb function declared offline: true. A read has nothing to '
      'keep on the device; an offline data model is how reads work offline. '
      'Remove offline: true, or make the function a POST.',
    );
  }
  if (raw) {
    throw StateError(
      '$rel takes the request itself and is declared offline: true. A request '
      'cannot be kept on a device: take its parts as parameters.',
    );
  }
  if (returnType.replaceAll(' ', '').contains('Stream<')) {
    throw StateError(
      '$rel returns a stream and is declared offline: true. A queued call is '
      'answered once, later; a stream cannot be.',
    );
  }
  for (final String parameterType in parameterTypes) {
    final String bare = parameterType.replaceAll('?', '').trim();
    if (bare == 'DVFile' ||
        bare == 'Uint8List' ||
        bare.startsWith('Stream<') ||
        bare == 'DVUpload') {
      throw StateError(
        '$rel is declared offline: true and takes a $bare. A queued call is '
        'kept on the device as JSON, which a file is not: store the file '
        'first and pass its key.',
      );
    }
  }
  return true;
}

/// What `@DVBackendFunction(formProof: ...)` declares: `required`, `optional`
/// (the default) or `off`, read from the source as the build reads every
/// other argument. A function that takes the request itself under a raw path
/// answers before the generated checks run, so it cannot require proof.
String dvFormCheckFromSource(String source, {required String rel, required bool rawExposure}) {
  final String? args = dvAnnotationArgs(source, 'DVBackendFunction');
  if (args == null) return 'optional';
  String? value;
  for (final String part in dvSplitArgs(args)) {
    final int colon = part.indexOf(':');
    if (colon < 0) continue;
    if (part.substring(0, colon).trim() == 'formProof') {
      value = part.substring(colon + 1).trim();
    }
  }
  if (value == null) return 'optional';
  final String name = value.startsWith('DVFormCheck.')
      ? value.substring('DVFormCheck.'.length)
      : value.startsWith('.')
          ? value.substring(1)
          : value;
  if (!const <String>['required', 'optional', 'off'].contains(name)) {
    throw StateError(
      '$rel declares @DVBackendFunction(formProof: $value). Write '
      'DVFormCheck.required, DVFormCheck.optional or DVFormCheck.off: the build '
      'reads it from the source.',
    );
  }
  if (name == 'required' && rawExposure) {
    throw StateError(
      '$rel is served at a raw path and declares formProof: required. A raw '
      'route answers before the form check runs; drop the raw path or check '
      'DVFormProtection.guard in the function.',
    );
  }
  return name;
}
