// ignore_for_file: unused_import, unnecessary_import
// ignore_for_file: always_specify_types, avoid_redundant_argument_values
// ignore_for_file: sort_constructors_first
// ignore_for_file: no_leading_underscores_for_local_identifiers
// ignore_for_file: prefer_is_empty
// ignore_for_file: undefined_hidden_name
// ignore_for_file: dead_code, unused_local_variable
// ignore_for_file: unnecessary_type_check, unnecessary_non_null_assertion
// ignore_for_file: unnecessary_cast
// ignore_for_file: sdk_version_since
// ignore_for_file: non_constant_identifier_names
// ignore_for_file: argument_type_not_assignable_to_error_handler
// ignore_for_file: avoid_function_literals_in_foreach_calls

import 'package:dart_eval/dart_eval.dart';
import 'package:dart_eval/dart_eval_bridge.dart';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/material.dart';
import 'package:dart_eval/stdlib/core.dart'
    hide
        $DVAlign,
        $DVCrossAlign,
        $DVModifier,
        $DVText,
        $DVBox,
        $DVReadableSignal,
        $DVSignal;
import 'package:flutter_eval/flutter_eval.dart';
import 'package:dart_eval/src/eval/runtime/runtime.dart';
import 'package:dart_eval/src/eval/runtime/typed/typed_interop.dart';

/// dart_eval wrapper binding for [DVReadableSignal]
class $DVReadableSignal<T> implements $Instance {
  /// Configure this class for use in a [Runtime]
  static void configureForRuntime(Runtime runtime) {}

  /// Configure this class for use during compilation
  static void configureForCompile(BridgeDeclarationRegistry registry) {
    registry.defineBridgeClass($declaration);
  }

  /// Compile-time type specification of [$DVReadableSignal]
  static const $spec = BridgeTypeSpec(
    'package:dartvel_flutter/dartvel_flutter.dart',
    'DVReadableSignal',
  );

  /// Compile-time type declaration of [$DVReadableSignal]
  static const $type = BridgeTypeRef($spec);

  /// Compile-time class declaration of [$DVReadableSignal]
  static const $declaration = BridgeClassDef(
    BridgeClassType(
      $type,
      isAbstract: true,
      generics: {'T': BridgeGenericParam()},
    ),
    constructors: {},
    methods: {
      'read': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef.ref('T')),
        ),
        isAbstract: true,
      ),
    },
    getters: {
      'value': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef.ref('T')),
        ),
        isAbstract: true,
      ),
    },
    bridge: false,
    wrap: true,
  );

  final $Instance _superclass;

  @override
  final DVReadableSignal<T> $value;

  @override
  DVReadableSignal<T> get $reified => $value;

  /// Wrap a [DVReadableSignal] in a [$DVReadableSignal]
  $DVReadableSignal.wrap(this.$value) : _superclass = $Object($value);

  @override
  int $getRuntimeType(Runtime runtime) {
    final data = Runtime.bridgeData[this];
    return data == null
        ? runtime.lookupType($spec)
        : runtime.importRuntimeType(data.runtime, data.$runtimeType);
  }

  @override
  $Value? $getProperty(Runtime runtime, String identifier) {
    switch (identifier) {
      case 'value':
        final _value = $value.value;
        return (_value is List || _value is Map || _value is Set
            ? TypedInterop.boxExternal(_value, runtime: runtime)!
            : runtime.wrapAlways(_value));
      case 'read':
        return $Closure(__read.func, this);
    }
    return _superclass.$getProperty(runtime, identifier);
  }

  static const $Function __read = $Function(_read);
  static $Value? _read(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVReadableSignal;
    final result = self.$value.read();
    return (result is List || result is Map || result is Set
        ? TypedInterop.boxExternal(result, runtime: runtime)!
        : runtime.wrapAlways(result));
  }

  @override
  void $setProperty(Runtime runtime, String identifier, $Value value) {
    return _superclass.$setProperty(runtime, identifier, value);
  }
}

/// dart_eval wrapper binding for [DVSignal]
class $DVSignal<T> implements $Instance {
  /// Configure this class for use in a [Runtime]
  static void configureForRuntime(Runtime runtime) {}

  /// Configure this class for use during compilation
  static void configureForCompile(BridgeDeclarationRegistry registry) {
    registry.defineBridgeClass($declaration);
  }

  /// Compile-time type specification of [$DVSignal]
  static const $spec = BridgeTypeSpec(
    'package:dartvel_flutter/dartvel_flutter.dart',
    'DVSignal',
  );

  /// Compile-time type declaration of [$DVSignal]
  static const $type = BridgeTypeRef($spec);

  /// Compile-time class declaration of [$DVSignal]
  static const $declaration = BridgeClassDef(
    BridgeClassType(
      $type,
      $extends: BridgeTypeRef(
        BridgeTypeSpec(
          'package:dartvel_flutter/dartvel_flutter.dart',
          'DVReadableSignal',
        ),
      ),
      $implements: [
        BridgeTypeRef(
          BridgeTypeSpec(
            'package:dartvel_flutter/dartvel_flutter.dart',
            'DVReadableSignal',
          ),
          [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
        ),
      ],
      generics: {'T': BridgeGenericParam()},
    ),
    constructors: {},
    methods: {
      'read': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef.ref('T')),
        ),
      ),
      'update': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.voidType)),
          params: [
            BridgeParameter(
              'cb',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(BridgeTypeRef.ref('T')),
                    params: [
                      BridgeParameter(
                        '',
                        BridgeTypeAnnotation(BridgeTypeRef.ref('T')),
                        false,
                      ),
                    ],
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
    },
    getters: {
      'value': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef.ref('T')),
        ),
      ),
    },
    setters: {
      'value': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.voidType)),
          params: [
            BridgeParameter(
              'newValue',
              BridgeTypeAnnotation(BridgeTypeRef.ref('T')),
              false,
            ),
          ],
        ),
      ),
    },
    bridge: false,
    wrap: true,
  );

  final $Instance _superclass;

  @override
  final DVSignal<T> $value;

  @override
  DVSignal<T> get $reified => $value;

  /// Wrap a [DVSignal] in a [$DVSignal]
  $DVSignal.wrap(this.$value) : _superclass = $Object($value);

  @override
  int $getRuntimeType(Runtime runtime) {
    final data = Runtime.bridgeData[this];
    return data == null
        ? runtime.lookupType($spec)
        : runtime.importRuntimeType(data.runtime, data.$runtimeType);
  }

  @override
  $Value? $getProperty(Runtime runtime, String identifier) {
    switch (identifier) {
      case 'value':
        final _value = $value.value;
        return (_value is List || _value is Map || _value is Set
            ? TypedInterop.boxExternal(_value, runtime: runtime)!
            : runtime.wrapAlways(_value));
      case 'read':
        return $Closure(__read.func, this);

      case 'update':
        return $Closure(__update.func, this);
    }
    return _superclass.$getProperty(runtime, identifier);
  }

  static const $Function __read = $Function(_read);
  static $Value? _read(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVSignal;
    final result = self.$value.read();
    return (result is List || result is Map || result is Set
        ? TypedInterop.boxExternal(result, runtime: runtime)!
        : runtime.wrapAlways(result));
  }

  static const $Function __update = $Function(_update);
  static $Value? _update(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVSignal;
    self.$value.update(
      (() {
        final _callbackType0 =
            runtime.runtimeTypeArgumentAt(self.$getRuntimeType(runtime), 0) ??
            runtime.lookupType(CoreTypes.dynamic);
        return runtime.cachedCallback(
          (r as $Value?)! as EvalCallable,
          "T Function(T);export=false"
          ";types=$_callbackType0",
          (_callable) => (dynamic arg0) {
            return TypedInterop.exportExternal(
              _callable.call(
                runtime,
                null,
                TypedInterop.boxExternal(
                  arg0,
                  runtime: runtime,
                  runtimeTypeId: _callbackType0,
                ),
                null,
                1,
              ),
              runtime: runtime,
            ) as dynamic;
          },
        );
      })(),
    );
    return null;
  }

  @override
  void $setProperty(Runtime runtime, String identifier, $Value value) {
    switch (identifier) {
      case 'value':
        $value.value = value.$reified;
        return;
    }
    return _superclass.$setProperty(runtime, identifier, value);
  }
}

/// dart_eval function wrapper binding for [signal]
class $signalFn {
  const $signalFn();

  static void configureForRuntime(Runtime runtime) {
    return runtime.registerBridgeFuncRegisters(
      'package:dartvel_flutter/dartvel_flutter.dart',
      'signal',
      $signalFn.callRegisters,
    );
  }

  static const $declaration = BridgeFunctionDeclaration(
    'package:dartvel_flutter/dartvel_flutter.dart',
    'signal',
    BridgeFunctionDef(
      returns: BridgeTypeAnnotation(
        BridgeTypeRef(
          BridgeTypeSpec(
            'package:dartvel_flutter/dartvel_flutter.dart',
            'DVSignal',
          ),
          [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
        ),
      ),
      generics: {'T': BridgeGenericParam()},
      params: [
        BridgeParameter(
          'context',
          BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:flutter/src/widgets/framework.dart',
                'BuildContext',
              ),
            ),
          ),
          false,
        ),
        BridgeParameter(
          'value',
          BridgeTypeAnnotation(BridgeTypeRef.ref('T')),
          false,
        ),
      ],
    ),
  );
  static $Value? callRegisters(
    Runtime runtime,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final result = signal(
      (r as $Value?)!.$value,
      TypedInterop.exportExternal((s as $Value?), runtime: runtime) as dynamic,
    );
    return $DVSignal.wrap(result);
  }
}
