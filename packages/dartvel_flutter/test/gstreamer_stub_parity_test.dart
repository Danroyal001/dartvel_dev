// The web stub of the GStreamer API against the real one.
//
// `gstreamer.dart` exports `gstreamer_unsupported.dart` where dart:ffi is
// missing (the web) and `gstreamer_ffi.dart` everywhere else. An application
// compiles against both, so a name or a signature the real API has and the
// stub lacks is an analyzer error on the web target only -- found in the
// 3.50.12 rollout, when `DVGStreamer.runToEos`, `DVGStreamerPlayer` and
// `DVGStreamerFrameEncoder` existed on Linux and nowhere in the stub, and an
// app had to import the src file to build for the web.
//
// So the two are compared here, name by name and member by member, as the
// analyzer resolves them: whatever the real API gains, the stub must gain too.
@TestOn('vm')
library;

import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Dart SDK of the Flutter running this test: the tester sits in
/// `bin/cache/artifacts/engine/<host>/`, the SDK in `bin/cache/dart-sdk`.
String _dartSdk() {
  final String? root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    final Directory sdk = Directory('$root/bin/cache/dart-sdk');
    if (sdk.existsSync()) return sdk.path;
  }
  Directory dir = File(Platform.resolvedExecutable).parent;
  while (dir.parent.path != dir.path) {
    final Directory sdk = Directory('${dir.path}/dart-sdk');
    if (File('${sdk.path}/version').existsSync()) return sdk.path;
    dir = dir.parent;
  }
  throw StateError('no Dart SDK found above ${Platform.resolvedExecutable}');
}

String _type(DartType type) => type.getDisplayString();

/// Every public member of [element] a caller can reach, one line each, with
/// its type: what an application compiles against.
Set<String> _surface(InterfaceElement element) {
  final Set<String> out = <String>{};
  if (element is ClassElement) {
    out.add('modifiers: '
        '${element.isAbstract ? 'abstract ' : ''}'
        '${element.isBase ? 'base ' : ''}'
        '${element.isFinal ? 'final ' : ''}'
        '${element.isInterface ? 'interface ' : ''}'
        '${element.isSealed ? 'sealed ' : ''}'
        '${element.isMixinClass ? 'mixin ' : ''}');
  }
  final InterfaceType? superType = element.supertype;
  if (superType != null && !superType.isDartCoreObject) {
    out.add('extends ${_type(superType)}');
  }
  for (final InterfaceType type in element.interfaces) {
    out.add('implements ${_type(type)}');
  }
  for (final InterfaceType type in element.mixins) {
    out.add('with ${_type(type)}');
  }
  for (final ConstructorElement constructor in element.constructors) {
    if (constructor.isPrivate) continue;
    out.add('${constructor.isConst ? 'const ' : ''}'
        '${constructor.isFactory ? 'factory ' : ''}'
        'new ${constructor.name}: ${_type(constructor.type)}');
  }
  for (final MethodElement method in element.methods) {
    if (method.isPrivate) continue;
    out.add('${method.isStatic ? 'static ' : ''}${method.name}: '
        '${_type(method.type)}');
  }
  for (final GetterElement getter in element.getters) {
    if (getter.isPrivate) continue;
    out.add('${getter.isStatic ? 'static ' : ''}get ${getter.name}: '
        '${_type(getter.returnType)}');
  }
  for (final SetterElement setter in element.setters) {
    if (setter.isPrivate) continue;
    out.add('${setter.isStatic ? 'static ' : ''}set ${setter.name}: '
        '${_type(setter.type)}');
  }
  return out;
}

/// One line for anything exported that is not a class: its kind and type.
String _describe(Element element) => switch (element) {
      TopLevelFunctionElement function =>
        'function: ${_type(function.type)}',
      TypeAliasElement alias => 'typedef: ${_type(alias.aliasedType)}',
      GetterElement getter => 'get: ${_type(getter.returnType)}',
      SetterElement setter => 'set: ${_type(setter.type)}',
      _ => element.kind.displayName,
    };

void main() {
  late LibraryElement real;
  late LibraryElement stub;

  setUpAll(() async {
    final String lib =
        Directory('lib/src/platform/linux').absolute.uri.toFilePath();
    final String realPath = '${lib}gstreamer_ffi.dart';
    final String stubPath = '${lib}gstreamer_unsupported.dart';
    final AnalysisContextCollection collection = AnalysisContextCollection(
      includedPaths: <String>[realPath, stubPath],
      sdkPath: _dartSdk(),
    );
    Future<LibraryElement> resolve(String path) async {
      final SomeResolvedLibraryResult result = await collection
          .contextFor(path)
          .currentSession
          .getResolvedLibrary(path);
      if (result is! ResolvedLibraryResult) {
        throw StateError('could not resolve $path: $result');
      }
      for (final ResolvedUnitResult unit in result.units) {
        final List<String> errors = <String>[
          for (final diagnostic in unit.diagnostics)
            if (diagnostic.severity.name == 'ERROR') diagnostic.toString(),
        ];
        expect(errors, isEmpty, reason: '${unit.path} must compile');
      }
      return result.element;
    }

    real = await resolve(realPath);
    stub = await resolve(stubPath);
  });

  test('the stub exports every name the real API exports, and nothing else',
      () {
    final Set<String> realNames =
        real.exportNamespace.definedNames2.keys.toSet();
    final Set<String> stubNames =
        stub.exportNamespace.definedNames2.keys.toSet();
    expect(realNames.difference(stubNames), isEmpty,
        reason: 'missing from gstreamer_unsupported.dart');
    expect(stubNames.difference(realNames), isEmpty,
        reason: 'in the stub but not the real API');
  });

  test('each name has the same members, with the same types, in both', () {
    final Map<String, Element> realNames = real.exportNamespace.definedNames2;
    final Map<String, Element> stubNames = stub.exportNamespace.definedNames2;
    final List<String> drift = <String>[];
    for (final MapEntry<String, Element>(key: String name, value: Element mine)
        in realNames.entries) {
      final Element? theirs = stubNames[name];
      if (theirs == null) continue; // reported by the test above
      if (identical(mine, theirs)) continue; // the same shared declaration
      if (mine is InterfaceElement && theirs is InterfaceElement) {
        final Set<String> want = _surface(mine);
        final Set<String> have = _surface(theirs);
        for (final String member in want.difference(have)) {
          drift.add('$name is missing  $member');
        }
        for (final String member in have.difference(want)) {
          drift.add('$name has extra    $member');
        }
      } else if (_describe(mine) != _describe(theirs)) {
        drift.add('$name: real ${_describe(mine)}, stub ${_describe(theirs)}');
      }
    }
    expect(drift, isEmpty, reason: drift.join('\n'));
  });

  test('the stub imports neither dart:ffi nor the FFI implementation', () {
    // Its own imports only: the barrel it reaches through the media types
    // picks its FFI branches by conditional import, which the analyzer here
    // resolves for the VM.
    final List<String> imported = <String>[
      for (final fragment in stub.fragments)
        for (final import in fragment.libraryImports)
          if (import.importedLibrary != null)
            import.importedLibrary!.uri.toString(),
    ];
    expect(imported, isNot(contains('dart:ffi')));
    expect(imported.where((String uri) => uri.endsWith('/linux_media_gst.dart') ||
        uri.endsWith('/linux_gst_pipeline.dart') || uri.endsWith('/gstreamer_ffi.dart')), isEmpty);
  });
}
