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

import 'package:flutter/src/animation/curves.dart' as bindgenNative0;
import 'package:flutter/src/painting/box_shadow.dart' as bindgenNative1;
import 'package:flutter/src/widgets/framework.dart' as bindgenNative2;

/// dart_eval enum wrapper binding for [DVAlign]
class $DVAlign implements $Instance {
  /// Configure this enum for use in a [Runtime]
  static void configureForRuntime(Runtime runtime) {
    runtime.registerBridgeEnumValues(
      'package:dartvel_flutter/dartvel_flutter.dart',
      'DVAlign',
      $DVAlign._$values,
    );

    runtime.registerBridgeFuncRegisters(
      'package:dartvel_flutter/dartvel_flutter.dart',
      'DVAlign.values*g',
      $DVAlign.$values,
    );
  }

  /// Configure this enum for use during compilation
  static void configureForCompile(BridgeDeclarationRegistry registry) {
    registry.defineBridgeEnum($declaration);
  }

  /// Compile-time type specification of [$DVAlign]
  static const $spec = BridgeTypeSpec(
    'package:dartvel_flutter/dartvel_flutter.dart',
    'DVAlign',
  );

  /// Compile-time type declaration of [$DVAlign]
  static const $type = BridgeTypeRef($spec);

  /// Compile-time class declaration of [$DVAlign]
  static const $declaration = BridgeEnumDef(
    $type,
    values: [
      'start',
      'center',
      'end',
      'spaceBetween',
      'spaceAround',
      'spaceEvenly',
    ],
    fields: {
      'values': BridgeFieldDef(
        BridgeTypeAnnotation(
          BridgeTypeRef(BridgeTypeSpec('dart:core', 'List'), [
            BridgeTypeAnnotation($type),
          ]),
        ),
        isStatic: true,
      ),
    },
  );
  static final _$values = {
    'start': $DVAlign.wrap(DVAlign.start),
    'center': $DVAlign.wrap(DVAlign.center),
    'end': $DVAlign.wrap(DVAlign.end),
    'spaceBetween': $DVAlign.wrap(DVAlign.spaceBetween),
    'spaceAround': $DVAlign.wrap(DVAlign.spaceAround),
    'spaceEvenly': $DVAlign.wrap(DVAlign.spaceEvenly),
  };

  /// Wrapper for the [DVAlign.values] getter
  static $Value? $values(Runtime runtime, Object? r, Object? s, Object? c) {
    final value = DVAlign.values;
    return runtime.wrapAlways(value);
  }

  final $Instance _superclass;

  @override
  final DVAlign $value;

  @override
  DVAlign get $reified => $value;

  /// Wrap a [DVAlign] in a [$DVAlign]
  $DVAlign.wrap(this.$value) : _superclass = $Object($value);

  @override
  int $getRuntimeType(Runtime runtime) => runtime.lookupType($spec);

  @override
  $Value? $getProperty(Runtime runtime, String identifier) {
    return _superclass.$getProperty(runtime, identifier);
  }

  @override
  void $setProperty(Runtime runtime, String identifier, $Value value) {
    return _superclass.$setProperty(runtime, identifier, value);
  }
}

/// dart_eval enum wrapper binding for [DVCrossAlign]
class $DVCrossAlign implements $Instance {
  /// Configure this enum for use in a [Runtime]
  static void configureForRuntime(Runtime runtime) {
    runtime.registerBridgeEnumValues(
      'package:dartvel_flutter/dartvel_flutter.dart',
      'DVCrossAlign',
      $DVCrossAlign._$values,
    );

    runtime.registerBridgeFuncRegisters(
      'package:dartvel_flutter/dartvel_flutter.dart',
      'DVCrossAlign.values*g',
      $DVCrossAlign.$values,
    );
  }

  /// Configure this enum for use during compilation
  static void configureForCompile(BridgeDeclarationRegistry registry) {
    registry.defineBridgeEnum($declaration);
  }

  /// Compile-time type specification of [$DVCrossAlign]
  static const $spec = BridgeTypeSpec(
    'package:dartvel_flutter/dartvel_flutter.dart',
    'DVCrossAlign',
  );

  /// Compile-time type declaration of [$DVCrossAlign]
  static const $type = BridgeTypeRef($spec);

  /// Compile-time class declaration of [$DVCrossAlign]
  static const $declaration = BridgeEnumDef(
    $type,
    values: ['stretch', 'start', 'center', 'end'],
    fields: {
      'values': BridgeFieldDef(
        BridgeTypeAnnotation(
          BridgeTypeRef(BridgeTypeSpec('dart:core', 'List'), [
            BridgeTypeAnnotation($type),
          ]),
        ),
        isStatic: true,
      ),
    },
  );
  static final _$values = {
    'stretch': $DVCrossAlign.wrap(DVCrossAlign.stretch),
    'start': $DVCrossAlign.wrap(DVCrossAlign.start),
    'center': $DVCrossAlign.wrap(DVCrossAlign.center),
    'end': $DVCrossAlign.wrap(DVCrossAlign.end),
  };

  /// Wrapper for the [DVCrossAlign.values] getter
  static $Value? $values(Runtime runtime, Object? r, Object? s, Object? c) {
    final value = DVCrossAlign.values;
    return runtime.wrapAlways(value);
  }

  final $Instance _superclass;

  @override
  final DVCrossAlign $value;

  @override
  DVCrossAlign get $reified => $value;

  /// Wrap a [DVCrossAlign] in a [$DVCrossAlign]
  $DVCrossAlign.wrap(this.$value) : _superclass = $Object($value);

  @override
  int $getRuntimeType(Runtime runtime) => runtime.lookupType($spec);

  @override
  $Value? $getProperty(Runtime runtime, String identifier) {
    return _superclass.$getProperty(runtime, identifier);
  }

  @override
  void $setProperty(Runtime runtime, String identifier, $Value value) {
    return _superclass.$setProperty(runtime, identifier, value);
  }
}

/// dart_eval wrapper binding for [DVModifier]
class $DVModifier implements $Instance {
  /// Configure this class for use in a [Runtime]
  static void configureForRuntime(Runtime runtime) {
    runtime.registerBridgeFuncRegisters(
      'package:dartvel_flutter/dartvel_flutter.dart',
      'DVModifier.',
      $DVModifier.$new,
    );
  }

  /// Configure this class for use during compilation
  static void configureForCompile(BridgeDeclarationRegistry registry) {
    registry.defineBridgeClass($declaration);
  }

  /// Compile-time type specification of [$DVModifier]
  static const $spec = BridgeTypeSpec(
    'package:dartvel_flutter/dartvel_flutter.dart',
    'DVModifier',
  );

  /// Compile-time type declaration of [$DVModifier]
  static const $type = BridgeTypeRef($spec);

  /// Compile-time class declaration of [$DVModifier]
  static const $declaration = BridgeClassDef(
    BridgeClassType($type),
    constructors: {
      '': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          namedParams: [
            BridgeParameter(
              'dropTargetValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/src/platform/drag_drop_widgets.dart',
                    'DVDropTargetSpec',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'draggableValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/src/platform/drag_drop.dart',
                    'DVDragPayload',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'dragDropSite',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'paddingValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/edge_insets.dart',
                    'EdgeInsetsGeometry',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'marginValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/edge_insets.dart',
                    'EdgeInsetsGeometry',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'borderRadius',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/border_radius.dart',
                    'BorderRadiusGeometry',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'borderValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/box_border.dart',
                    'BoxBorder',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'textColor',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:ui', 'Color')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'fontSizeValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'fontWeightValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:ui', 'FontWeight')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'letterSpacingValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'fontFamilyValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'lineHeightValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'maxLinesValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'int')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'overflowValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/text_painter.dart',
                    'TextOverflow',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'decorationValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:ui', 'TextDecoration')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'boxColor',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:ui', 'Color')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'gradientValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/gradient.dart',
                    'Gradient',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'constraintsValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/rendering/box.dart',
                    'BoxConstraints',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'animateDuration',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'Duration')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'animateCurve',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/animation/curves.dart',
                    'Curve',
                  ),
                ),
              ),
              true,
              defaultValueSource: "Curves.easeOut",
            ),
            BridgeParameter(
              'opacityValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'rotateDegrees',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'offsetValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:ui', 'Offset')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'blurSigma',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'backdropBlurSigma',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'centeredValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'bool')),
              ),
              true,
              defaultValueSource: "false",
            ),
            BridgeParameter(
              'fillValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'bool')),
              ),
              true,
              defaultValueSource: "false",
            ),
            BridgeParameter(
              'clipValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'bool')),
              ),
              true,
              defaultValueSource: "false",
            ),
            BridgeParameter(
              'onHoverChangedCallback',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                    params: [
                      BridgeParameter(
                        'value',
                        BridgeTypeAnnotation(
                          BridgeTypeRef(BridgeTypeSpec('dart:core', 'bool')),
                        ),
                        false,
                      ),
                    ],
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'hoverValue',
              BridgeTypeAnnotation($type, nullable: true),
              true,
            ),
            BridgeParameter(
              'revealValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'bool')),
              ),
              true,
              defaultValueSource: "false",
            ),
            BridgeParameter(
              'revealDelay',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'Duration')),
              ),
              true,
              defaultValueSource: "Duration.zero",
            ),
            BridgeParameter(
              'motionValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/src/motion/motion.dart',
                    'DVMotionSpec',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'widthValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'heightValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'alignmentValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/alignment.dart',
                    'AlignmentGeometry',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'shadows',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'List'), [
                  BridgeTypeAnnotation(
                    BridgeTypeRef(
                      BridgeTypeSpec(
                        'package:flutter/src/painting/box_shadow.dart',
                        'BoxShadow',
                      ),
                    ),
                  ),
                ]),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'onTapCallback',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'onLongPressCallback',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'onHoldStartCallback',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'onHoldEndCallback',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'gestureSet',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/src/gestures/gestures.dart',
                    'DVGestureSet',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'bgImage',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/decoration_image.dart',
                    'DecorationImage',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'bgVideo',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_core/src/media/media_source.dart',
                    'DVMediaSource',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'semanticLabelValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'tooltipValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'tapSite',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'trackEventValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'untrackedValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'bool')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'semanticHintValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'semanticButtonValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'bool')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'semanticHeadingValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'int')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'semanticRoleValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'pageRowValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'pageRowsValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'minimumTapTargetValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:ui', 'Size')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'inputValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'bool')),
              ),
              true,
              defaultValueSource: "false",
            ),
            BridgeParameter(
              'inputLabelValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'inputHintValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'inputHelperValue',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'inputObscureText',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'bool')),
              ),
              true,
              defaultValueSource: "false",
            ),
            BridgeParameter(
              'inputVisibilityToggle',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/dartvel_flutter.dart',
                    'DVVisibilityToggle',
                  ),
                ),
              ),
              true,
              defaultValueSource: "DVVisibilityToggle.none",
            ),
            BridgeParameter(
              'inputMultiline',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'bool')),
              ),
              true,
              defaultValueSource: "false",
            ),
            BridgeParameter(
              'inputKind',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/dartvel_flutter.dart',
                    'DVInputKind',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'inputSubmitted',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'inputErrorText',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'inputChanged',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                    params: [
                      BridgeParameter(
                        'value',
                        BridgeTypeAnnotation(
                          BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
                        ),
                        false,
                      ),
                    ],
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
          ],
        ),
      ),
    },
    methods: {
      'padding': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'paddingSymmetric': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          namedParams: [
            BridgeParameter(
              'horizontal',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'vertical',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
          ],
        ),
      ),
      'paddingOnly': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          namedParams: [
            BridgeParameter(
              'left',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'top',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'right',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'bottom',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
          ],
        ),
      ),
      'margin': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'marginOnly': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          namedParams: [
            BridgeParameter(
              'left',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'top',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'right',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'bottom',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
          ],
        ),
      ),
      'rounded': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'radius': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/border_radius.dart',
                    'BorderRadiusGeometry',
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'border': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/box_border.dart',
                    'BoxBorder',
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'color': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:ui', 'Color')),
              ),
              false,
            ),
          ],
        ),
      ),
      'fontSize': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'fontWeight': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:ui', 'FontWeight')),
              ),
              false,
            ),
          ],
        ),
      ),
      'letterSpacing': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'fontFamily': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
              ),
              false,
            ),
          ],
        ),
      ),
      'lineHeight': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'maxLines': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'int')),
              ),
              false,
            ),
          ],
        ),
      ),
      'overflow': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/text_painter.dart',
                    'TextOverflow',
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'decoration': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:ui', 'TextDecoration')),
              ),
              false,
            ),
          ],
        ),
      ),
      'backgroundColor': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:ui', 'Color')),
              ),
              false,
            ),
          ],
        ),
      ),
      'width': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'maxWidth': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'minWidth': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'maxHeight': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'minHeight': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'gradient': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/gradient.dart',
                    'Gradient',
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'clipContent': BridgeMethodDef(
        BridgeFunctionDef(returns: BridgeTypeAnnotation($type)),
      ),
      'opacity': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'rotate': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'degrees',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'offset': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'dx',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
            BridgeParameter(
              'dy',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'centered': BridgeMethodDef(
        BridgeFunctionDef(returns: BridgeTypeAnnotation($type)),
      ),
      'fill': BridgeMethodDef(
        BridgeFunctionDef(returns: BridgeTypeAnnotation($type)),
      ),
      'animate': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'duration',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'Duration')),
              ),
              false,
            ),
          ],
          namedParams: [
            BridgeParameter(
              'curve',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/animation/curves.dart',
                    'Curve',
                  ),
                ),
              ),
              true,
              defaultValueSource: "Curves.easeOut",
            ),
          ],
        ),
      ),
      'hover': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter('whenHovered', BridgeTypeAnnotation($type), false),
          ],
        ),
      ),
      'onHoverChanged': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'onChanged',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                    params: [
                      BridgeParameter(
                        'value',
                        BridgeTypeAnnotation(
                          BridgeTypeRef(BridgeTypeSpec('dart:core', 'bool')),
                        ),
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
      'liftOnHover': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'distance',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
                nullable: true,
              ),
              true,
            ),
          ],
        ),
      ),
      'pressScale': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'scale',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
                nullable: true,
              ),
              true,
            ),
          ],
        ),
      ),
      'merge': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter('other', BridgeTypeAnnotation($type), false),
          ],
        ),
      ),
      'height': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'align': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/alignment.dart',
                    'AlignmentGeometry',
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'shadow': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'shadows',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'List'), [
                  BridgeTypeAnnotation(
                    BridgeTypeRef(
                      BridgeTypeSpec(
                        'package:flutter/src/painting/box_shadow.dart',
                        'BoxShadow',
                      ),
                    ),
                  ),
                ]),
              ),
              false,
            ),
          ],
        ),
      ),
      'card': BridgeMethodDef(
        BridgeFunctionDef(returns: BridgeTypeAnnotation($type)),
      ),
      'onTap': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'callback',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'onPressed': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'callback',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'onLongPress': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'callback',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'onDoubleTap': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'callback',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'tooltip': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
              ),
              false,
            ),
          ],
        ),
      ),
      'semanticLabel': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
              ),
              false,
            ),
          ],
        ),
      ),
      'semanticHint': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
              ),
              false,
            ),
          ],
        ),
      ),
      'semanticButton': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'bool')),
              ),
              true,
              defaultValueSource: "true",
            ),
          ],
        ),
      ),
      'anchor': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'id',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
              ),
              false,
            ),
          ],
        ),
      ),
      'semanticHeading': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'level',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'int')),
              ),
              false,
            ),
          ],
        ),
      ),
      'heading': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'level',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'int')),
              ),
              false,
            ),
          ],
        ),
      ),
      'minimumTapTarget': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          namedParams: [
            BridgeParameter(
              'width',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "48",
            ),
            BridgeParameter(
              'height',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "48",
            ),
          ],
        ),
      ),
    },
    bridge: false,
    wrap: true,
  );

  /// Wrapper for the [DVModifier.new] constructor
  static $Value? $new(Runtime runtime, Object? r, Object? s, Object? c) {
    final _arg2OrNull = c is List && c.length > 0 ? c[0] as $Value? : null;
    final _arg3OrNull = c is List && c.length > 1 ? c[1] as $Value? : null;
    final _arg4OrNull = c is List && c.length > 2 ? c[2] as $Value? : null;
    final _arg5OrNull = c is List && c.length > 3 ? c[3] as $Value? : null;
    final _arg6OrNull = c is List && c.length > 4 ? c[4] as $Value? : null;
    final _arg7OrNull = c is List && c.length > 5 ? c[5] as $Value? : null;
    final _arg8OrNull = c is List && c.length > 6 ? c[6] as $Value? : null;
    final _arg9OrNull = c is List && c.length > 7 ? c[7] as $Value? : null;
    final _arg10OrNull = c is List && c.length > 8 ? c[8] as $Value? : null;
    final _arg11OrNull = c is List && c.length > 9 ? c[9] as $Value? : null;
    final _arg12OrNull = c is List && c.length > 10 ? c[10] as $Value? : null;
    final _arg13OrNull = c is List && c.length > 11 ? c[11] as $Value? : null;
    final _arg14OrNull = c is List && c.length > 12 ? c[12] as $Value? : null;
    final _arg15OrNull = c is List && c.length > 13 ? c[13] as $Value? : null;
    final _arg16OrNull = c is List && c.length > 14 ? c[14] as $Value? : null;
    final _arg17OrNull = c is List && c.length > 15 ? c[15] as $Value? : null;
    final _arg18OrNull = c is List && c.length > 16 ? c[16] as $Value? : null;
    final _arg19OrNull = c is List && c.length > 17 ? c[17] as $Value? : null;
    final _arg20OrNull = c is List && c.length > 18 ? c[18] as $Value? : null;
    final _arg21OrNull = c is List && c.length > 19 ? c[19] as $Value? : null;
    final _arg22OrNull = c is List && c.length > 20 ? c[20] as $Value? : null;
    final _arg23OrNull = c is List && c.length > 21 ? c[21] as $Value? : null;
    final _arg24OrNull = c is List && c.length > 22 ? c[22] as $Value? : null;
    final _arg25OrNull = c is List && c.length > 23 ? c[23] as $Value? : null;
    final _arg26OrNull = c is List && c.length > 24 ? c[24] as $Value? : null;
    final _arg27OrNull = c is List && c.length > 25 ? c[25] as $Value? : null;
    final _arg28OrNull = c is List && c.length > 26 ? c[26] as $Value? : null;
    final _arg29OrNull = c is List && c.length > 27 ? c[27] as $Value? : null;
    final _arg30OrNull = c is List && c.length > 28 ? c[28] as $Value? : null;
    final _arg31OrNull = c is List && c.length > 29 ? c[29] as $Value? : null;
    final _arg32OrNull = c is List && c.length > 30 ? c[30] as $Value? : null;
    final _arg33OrNull = c is List && c.length > 31 ? c[31] as $Value? : null;
    final _arg34OrNull = c is List && c.length > 32 ? c[32] as $Value? : null;
    final _arg35OrNull = c is List && c.length > 33 ? c[33] as $Value? : null;
    final _arg36OrNull = c is List && c.length > 34 ? c[34] as $Value? : null;
    final _arg37OrNull = c is List && c.length > 35 ? c[35] as $Value? : null;
    final _arg38OrNull = c is List && c.length > 36 ? c[36] as $Value? : null;
    final _arg39OrNull = c is List && c.length > 37 ? c[37] as $Value? : null;
    final _arg40OrNull = c is List && c.length > 38 ? c[38] as $Value? : null;
    final _arg41OrNull = c is List && c.length > 39 ? c[39] as $Value? : null;
    final _arg42OrNull = c is List && c.length > 40 ? c[40] as $Value? : null;
    final _arg43OrNull = c is List && c.length > 41 ? c[41] as $Value? : null;
    final _arg44OrNull = c is List && c.length > 42 ? c[42] as $Value? : null;
    final _arg45OrNull = c is List && c.length > 43 ? c[43] as $Value? : null;
    final _arg46OrNull = c is List && c.length > 44 ? c[44] as $Value? : null;
    final _arg47OrNull = c is List && c.length > 45 ? c[45] as $Value? : null;
    final _arg48OrNull = c is List && c.length > 46 ? c[46] as $Value? : null;
    final _arg49OrNull = c is List && c.length > 47 ? c[47] as $Value? : null;
    final _arg50OrNull = c is List && c.length > 48 ? c[48] as $Value? : null;
    final _arg51OrNull = c is List && c.length > 49 ? c[49] as $Value? : null;
    final _arg52OrNull = c is List && c.length > 50 ? c[50] as $Value? : null;
    final _arg53OrNull = c is List && c.length > 51 ? c[51] as $Value? : null;
    final _arg54OrNull = c is List && c.length > 52 ? c[52] as $Value? : null;
    final _arg55OrNull = c is List && c.length > 53 ? c[53] as $Value? : null;
    final _arg56OrNull = c is List && c.length > 54 ? c[54] as $Value? : null;
    final _arg57OrNull = c is List && c.length > 55 ? c[55] as $Value? : null;
    final _arg58OrNull = c is List && c.length > 56 ? c[56] as $Value? : null;
    final _arg59OrNull = c is List && c.length > 57 ? c[57] as $Value? : null;
    final _arg60OrNull = c is List && c.length > 58 ? c[58] as $Value? : null;
    final _arg61OrNull = c is List && c.length > 59 ? c[59] as $Value? : null;
    final _arg62OrNull = c is List && c.length > 60 ? c[60] as $Value? : null;
    final _arg63OrNull = c is List && c.length > 61 ? c[61] as $Value? : null;
    final _arg64OrNull = c is List && c.length > 62 ? c[62] as $Value? : null;
    final _arg65OrNull = c is List && c.length > 63 ? c[63] as $Value? : null;
    final _arg66OrNull = c is List && c.length > 64 ? c[64] as $Value? : null;
    final _arg67OrNull = c is List && c.length > 65 ? c[65] as $Value? : null;

    return $DVModifier.wrap(
      DVModifier(
        dropTargetValue: (r is $Value ? r : null)?.$value,
        draggableValue: (s is $Value ? s : null)?.$value,
        dragDropSite: _arg2OrNull?.$value,
        paddingValue: _arg3OrNull?.$value,
        marginValue: _arg4OrNull?.$value,
        borderRadius: _arg5OrNull?.$value,
        borderValue: _arg6OrNull?.$value,
        textColor: _arg7OrNull?.$value,
        fontSizeValue: _arg8OrNull?.$value,
        fontWeightValue: _arg9OrNull?.$value,
        letterSpacingValue: _arg10OrNull?.$value,
        fontFamilyValue: _arg11OrNull?.$value,
        lineHeightValue: _arg12OrNull?.$value,
        maxLinesValue: _arg13OrNull?.$value,
        overflowValue: _arg14OrNull?.$value,
        decorationValue: _arg15OrNull?.$value,
        boxColor: _arg16OrNull?.$value,
        gradientValue: _arg17OrNull?.$value,
        constraintsValue: _arg18OrNull?.$value,
        animateDuration: _arg19OrNull?.$value,
        animateCurve: _arg20OrNull == null
            ? bindgenNative0.Curves.easeOut
            : _arg20OrNull!.$value,
        opacityValue: _arg21OrNull?.$value,
        rotateDegrees: _arg22OrNull?.$value,
        offsetValue: _arg23OrNull?.$value,
        blurSigma: _arg24OrNull?.$value,
        backdropBlurSigma: _arg25OrNull?.$value,
        centeredValue: _arg26OrNull == null
            ? false
            : (_arg26OrNull as $bool).$value,
        fillValue: _arg27OrNull == null
            ? false
            : (_arg27OrNull as $bool).$value,
        clipValue: _arg28OrNull == null
            ? false
            : (_arg28OrNull as $bool).$value,
        onHoverChangedCallback: _arg29OrNull == null || _arg29OrNull is $null
            ? null
            : (() {
                final _callbackType0 = runtime.lookupType(
                  BridgeTypeSpec('dart:core', 'bool'),
                );
                return runtime.cachedCallback(
                  _arg29OrNull! as EvalCallable,
                  "void Function(bool);export=false"
                  ";types=$_callbackType0",
                  (_callable) => (bool value) {
                    _callable.call(
                      runtime,
                      null,
                      runtime.wrapAlways(value),
                      null,
                      1,
                    );
                  },
                );
              })(),
        hoverValue: _arg30OrNull?.$value,
        revealValue: _arg31OrNull == null
            ? false
            : (_arg31OrNull as $bool).$value,
        revealDelay: _arg32OrNull == null
            ? Duration.zero
            : _arg32OrNull!.$value,
        motionValue: _arg33OrNull?.$value,
        widthValue: _arg34OrNull?.$value,
        heightValue: _arg35OrNull?.$value,
        alignmentValue: _arg36OrNull?.$value,
        shadows: (TypedInterop.exportExternal(
          _arg37OrNull,
          runtime: runtime,
        ) as List?)?.cast<bindgenNative1.BoxShadow>(),
        onTapCallback: _arg38OrNull == null || _arg38OrNull is $null
            ? null
            : runtime.cachedCallback(
                _arg38OrNull! as EvalCallable,
                "void Function();export=false",
                (_callable) => () {
                  _callable.call(runtime, null, null, null, 0);
                },
              ),
        onLongPressCallback: _arg39OrNull == null || _arg39OrNull is $null
            ? null
            : runtime.cachedCallback(
                _arg39OrNull! as EvalCallable,
                "void Function();export=false",
                (_callable) => () {
                  _callable.call(runtime, null, null, null, 0);
                },
              ),
        onHoldStartCallback: _arg40OrNull == null || _arg40OrNull is $null
            ? null
            : runtime.cachedCallback(
                _arg40OrNull! as EvalCallable,
                "void Function();export=false",
                (_callable) => () {
                  _callable.call(runtime, null, null, null, 0);
                },
              ),
        onHoldEndCallback: _arg41OrNull == null || _arg41OrNull is $null
            ? null
            : runtime.cachedCallback(
                _arg41OrNull! as EvalCallable,
                "void Function();export=false",
                (_callable) => () {
                  _callable.call(runtime, null, null, null, 0);
                },
              ),
        gestureSet: _arg42OrNull?.$value,
        bgImage: _arg43OrNull?.$value,
        bgVideo: _arg44OrNull?.$value,
        semanticLabelValue: _arg45OrNull?.$value,
        tooltipValue: _arg46OrNull?.$value,
        tapSite: _arg47OrNull?.$value,
        trackEventValue: _arg48OrNull?.$value,
        untrackedValue: _arg49OrNull?.$value,
        semanticHintValue: _arg50OrNull?.$value,
        semanticButtonValue: _arg51OrNull?.$value,
        semanticHeadingValue: _arg52OrNull?.$value,
        semanticRoleValue: _arg53OrNull?.$value,
        pageRowValue: _arg54OrNull?.$value,
        pageRowsValue: _arg55OrNull?.$value,
        minimumTapTargetValue: _arg56OrNull?.$value,
        inputValue: _arg57OrNull == null
            ? false
            : (_arg57OrNull as $bool).$value,
        inputLabelValue: _arg58OrNull?.$value,
        inputHintValue: _arg59OrNull?.$value,
        inputHelperValue: _arg60OrNull?.$value,
        inputObscureText: _arg61OrNull == null
            ? false
            : (_arg61OrNull as $bool).$value,
        inputVisibilityToggle: _arg62OrNull == null
            ? DVVisibilityToggle.none
            : _arg62OrNull!.$value,
        inputMultiline: _arg63OrNull == null
            ? false
            : (_arg63OrNull as $bool).$value,
        inputKind: _arg64OrNull?.$value,
        inputSubmitted: _arg65OrNull == null || _arg65OrNull is $null
            ? null
            : runtime.cachedCallback(
                _arg65OrNull! as EvalCallable,
                "void Function();export=false",
                (_callable) => () {
                  _callable.call(runtime, null, null, null, 0);
                },
              ),
        inputErrorText: _arg66OrNull?.$value,
        inputChanged: _arg67OrNull == null || _arg67OrNull is $null
            ? null
            : (() {
                final _callbackType0 = runtime.lookupType(
                  BridgeTypeSpec('dart:core', 'String'),
                );
                return runtime.cachedCallback(
                  _arg67OrNull! as EvalCallable,
                  "void Function(String);export=false"
                  ";types=$_callbackType0",
                  (_callable) => (String value) {
                    _callable.call(
                      runtime,
                      null,
                      runtime.wrapAlways(value),
                      null,
                      1,
                    );
                  },
                );
              })(),
      ),
    );
  }

  final $Instance _superclass;

  @override
  final DVModifier $value;

  @override
  DVModifier get $reified => $value;

  /// Wrap a [DVModifier] in a [$DVModifier]
  $DVModifier.wrap(this.$value) : _superclass = $Object($value);

  @override
  int $getRuntimeType(Runtime runtime) => runtime.lookupType($spec);

  @override
  $Value? $getProperty(Runtime runtime, String identifier) {
    switch (identifier) {
      case 'padding':
        return $Closure(__padding.func, this);

      case 'paddingSymmetric':
        return $Closure(__paddingSymmetric.func, this);

      case 'paddingOnly':
        return $Closure(__paddingOnly.func, this);

      case 'margin':
        return $Closure(__margin.func, this);

      case 'marginOnly':
        return $Closure(__marginOnly.func, this);

      case 'rounded':
        return $Closure(__rounded.func, this);

      case 'radius':
        return $Closure(__radius.func, this);

      case 'border':
        return $Closure(__border.func, this);

      case 'color':
        return $Closure(__color.func, this);

      case 'fontSize':
        return $Closure(__fontSize.func, this);

      case 'fontWeight':
        return $Closure(__fontWeight.func, this);

      case 'letterSpacing':
        return $Closure(__letterSpacing.func, this);

      case 'fontFamily':
        return $Closure(__fontFamily.func, this);

      case 'lineHeight':
        return $Closure(__lineHeight.func, this);

      case 'maxLines':
        return $Closure(__maxLines.func, this);

      case 'overflow':
        return $Closure(__overflow.func, this);

      case 'decoration':
        return $Closure(__decoration.func, this);

      case 'backgroundColor':
        return $Closure(__backgroundColor.func, this);

      case 'width':
        return $Closure(__width.func, this);

      case 'maxWidth':
        return $Closure(__maxWidth.func, this);

      case 'minWidth':
        return $Closure(__minWidth.func, this);

      case 'maxHeight':
        return $Closure(__maxHeight.func, this);

      case 'minHeight':
        return $Closure(__minHeight.func, this);

      case 'gradient':
        return $Closure(__gradient.func, this);

      case 'clipContent':
        return $Closure(__clipContent.func, this);

      case 'opacity':
        return $Closure(__opacity.func, this);

      case 'rotate':
        return $Closure(__rotate.func, this);

      case 'offset':
        return $Closure(__offset.func, this);

      case 'centered':
        return $Closure(__centered.func, this);

      case 'fill':
        return $Closure(__fill.func, this);

      case 'animate':
        return $Closure(__animate.func, this);

      case 'hover':
        return $Closure(__hover.func, this);

      case 'onHoverChanged':
        return $Closure(__onHoverChanged.func, this);

      case 'liftOnHover':
        return $Closure(__liftOnHover.func, this);

      case 'pressScale':
        return $Closure(__pressScale.func, this);

      case 'merge':
        return $Closure(__merge.func, this);

      case 'height':
        return $Closure(__height.func, this);

      case 'align':
        return $Closure(__align.func, this);

      case 'shadow':
        return $Closure(__shadow.func, this);

      case 'card':
        return $Closure(__card.func, this);

      case 'onTap':
        return $Closure(__onTap.func, this);

      case 'onPressed':
        return $Closure(__onPressed.func, this);

      case 'onLongPress':
        return $Closure(__onLongPress.func, this);

      case 'onDoubleTap':
        return $Closure(__onDoubleTap.func, this);

      case 'tooltip':
        return $Closure(__tooltip.func, this);

      case 'semanticLabel':
        return $Closure(__semanticLabel.func, this);

      case 'semanticHint':
        return $Closure(__semanticHint.func, this);

      case 'semanticButton':
        return $Closure(__semanticButton.func, this);

      case 'anchor':
        return $Closure(__anchor.func, this);

      case 'semanticHeading':
        return $Closure(__semanticHeading.func, this);

      case 'heading':
        return $Closure(__heading.func, this);

      case 'minimumTapTarget':
        return $Closure(__minimumTapTarget.func, this);
    }
    return _superclass.$getProperty(runtime, identifier);
  }

  static const $Function __padding = $Function(_padding);
  static $Value? _padding(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.padding((r as $double).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __paddingSymmetric = $Function(_paddingSymmetric);
  static $Value? _paddingSymmetric(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.paddingSymmetric(
      horizontal: (r is $Value ? r : null) == null ? 0 : (r as $double).$value,
      vertical: (s is $Value ? s : null) == null ? 0 : (s as $double).$value,
    );
    return $DVModifier.wrap(result);
  }

  static const $Function __paddingOnly = $Function(_paddingOnly);
  static $Value? _paddingOnly(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.paddingOnly(
      left: (r is $Value ? r : null) == null ? 0 : (r as $double).$value,
      top: (s is $Value ? s : null) == null ? 0 : (s as $double).$value,
      right:
          (c is List && (c as List).length > 0
                  ? (c as List)[0] as $Value?
                  : null) ==
              null
          ? 0
          : ((c is List && (c as List).length > 0 ? (c as List)[0] : null)
                    as $double)
                .$value,
      bottom:
          (c is List && (c as List).length > 1
                  ? (c as List)[1] as $Value?
                  : null) ==
              null
          ? 0
          : ((c is List && (c as List).length > 1 ? (c as List)[1] : null)
                    as $double)
                .$value,
    );
    return $DVModifier.wrap(result);
  }

  static const $Function __margin = $Function(_margin);
  static $Value? _margin(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.margin((r as $double).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __marginOnly = $Function(_marginOnly);
  static $Value? _marginOnly(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.marginOnly(
      left: (r is $Value ? r : null) == null ? 0 : (r as $double).$value,
      top: (s is $Value ? s : null) == null ? 0 : (s as $double).$value,
      right:
          (c is List && (c as List).length > 0
                  ? (c as List)[0] as $Value?
                  : null) ==
              null
          ? 0
          : ((c is List && (c as List).length > 0 ? (c as List)[0] : null)
                    as $double)
                .$value,
      bottom:
          (c is List && (c as List).length > 1
                  ? (c as List)[1] as $Value?
                  : null) ==
              null
          ? 0
          : ((c is List && (c as List).length > 1 ? (c as List)[1] : null)
                    as $double)
                .$value,
    );
    return $DVModifier.wrap(result);
  }

  static const $Function __rounded = $Function(_rounded);
  static $Value? _rounded(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.rounded((r as $double).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __radius = $Function(_radius);
  static $Value? _radius(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.radius((r as $Value?)!.$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __border = $Function(_border);
  static $Value? _border(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.border((r as $Value?)!.$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __color = $Function(_color);
  static $Value? _color(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.color((r as $Value?)!.$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __fontSize = $Function(_fontSize);
  static $Value? _fontSize(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.fontSize((r as $double).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __fontWeight = $Function(_fontWeight);
  static $Value? _fontWeight(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.fontWeight((r as $Value?)!.$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __letterSpacing = $Function(_letterSpacing);
  static $Value? _letterSpacing(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.letterSpacing((r as $double).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __fontFamily = $Function(_fontFamily);
  static $Value? _fontFamily(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.fontFamily((r as $String).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __lineHeight = $Function(_lineHeight);
  static $Value? _lineHeight(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.lineHeight((r as $double).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __maxLines = $Function(_maxLines);
  static $Value? _maxLines(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.maxLines((r as $int).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __overflow = $Function(_overflow);
  static $Value? _overflow(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.overflow((r as $Value?)!.$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __decoration = $Function(_decoration);
  static $Value? _decoration(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.decoration((r as $Value?)!.$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __backgroundColor = $Function(_backgroundColor);
  static $Value? _backgroundColor(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.backgroundColor((r as $Value?)!.$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __width = $Function(_width);
  static $Value? _width(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.width((r as $double).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __maxWidth = $Function(_maxWidth);
  static $Value? _maxWidth(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.maxWidth((r as $double).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __minWidth = $Function(_minWidth);
  static $Value? _minWidth(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.minWidth((r as $double).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __maxHeight = $Function(_maxHeight);
  static $Value? _maxHeight(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.maxHeight((r as $double).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __minHeight = $Function(_minHeight);
  static $Value? _minHeight(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.minHeight((r as $double).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __gradient = $Function(_gradient);
  static $Value? _gradient(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.gradient((r as $Value?)!.$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __clipContent = $Function(_clipContent);
  static $Value? _clipContent(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.clipContent();
    return $DVModifier.wrap(result);
  }

  static const $Function __opacity = $Function(_opacity);
  static $Value? _opacity(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.opacity((r as $double).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __rotate = $Function(_rotate);
  static $Value? _rotate(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.rotate((r as $double).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __offset = $Function(_offset);
  static $Value? _offset(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.offset(
      (r as $double).$value,
      (s as $double).$value,
    );
    return $DVModifier.wrap(result);
  }

  static const $Function __centered = $Function(_centered);
  static $Value? _centered(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.centered();
    return $DVModifier.wrap(result);
  }

  static const $Function __fill = $Function(_fill);
  static $Value? _fill(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.fill();
    return $DVModifier.wrap(result);
  }

  static const $Function __animate = $Function(_animate);
  static $Value? _animate(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.animate(
      (r as $Value?)!.$value,
      curve: (s is $Value ? s : null) == null
          ? bindgenNative0.Curves.easeOut
          : (s is $Value ? s : null)!.$value,
    );
    return $DVModifier.wrap(result);
  }

  static const $Function __hover = $Function(_hover);
  static $Value? _hover(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.hover((r as $Value?)!.$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __onHoverChanged = $Function(_onHoverChanged);
  static $Value? _onHoverChanged(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.onHoverChanged(
      (() {
        final _callbackType0 = runtime.lookupType(
          BridgeTypeSpec('dart:core', 'bool'),
        );
        return runtime.cachedCallback(
          (r as $Value?)! as EvalCallable,
          "void Function(bool);export=false"
          ";types=$_callbackType0",
          (_callable) => (bool value) {
            _callable.call(runtime, null, runtime.wrapAlways(value), null, 1);
          },
        );
      })(),
    );
    return $DVModifier.wrap(result);
  }

  static const $Function __liftOnHover = $Function(_liftOnHover);
  static $Value? _liftOnHover(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.liftOnHover((r is $Value ? r : null)?.$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __pressScale = $Function(_pressScale);
  static $Value? _pressScale(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.pressScale((r is $Value ? r : null)?.$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __merge = $Function(_merge);
  static $Value? _merge(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.merge((r as $Value?)!.$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __height = $Function(_height);
  static $Value? _height(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.height((r as $double).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __align = $Function(_align);
  static $Value? _align(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.align((r as $Value?)!.$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __shadow = $Function(_shadow);
  static $Value? _shadow(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.shadow(
      (TypedInterop.exportExternal((r as $Value?), runtime: runtime) as List)
          .cast<bindgenNative1.BoxShadow>(),
    );
    return $DVModifier.wrap(result);
  }

  static const $Function __card = $Function(_card);
  static $Value? _card(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.card();
    return $DVModifier.wrap(result);
  }

  static const $Function __onTap = $Function(_onTap);
  static $Value? _onTap(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.onTap(
      runtime.cachedCallback(
        (r as $Value?)! as EvalCallable,
        "void Function();export=false",
        (_callable) => () {
          _callable.call(runtime, null, null, null, 0);
        },
      ),
    );
    return $DVModifier.wrap(result);
  }

  static const $Function __onPressed = $Function(_onPressed);
  static $Value? _onPressed(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.onPressed(
      runtime.cachedCallback(
        (r as $Value?)! as EvalCallable,
        "void Function();export=false",
        (_callable) => () {
          _callable.call(runtime, null, null, null, 0);
        },
      ),
    );
    return $DVModifier.wrap(result);
  }

  static const $Function __onLongPress = $Function(_onLongPress);
  static $Value? _onLongPress(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.onLongPress(
      runtime.cachedCallback(
        (r as $Value?)! as EvalCallable,
        "void Function();export=false",
        (_callable) => () {
          _callable.call(runtime, null, null, null, 0);
        },
      ),
    );
    return $DVModifier.wrap(result);
  }

  static const $Function __onDoubleTap = $Function(_onDoubleTap);
  static $Value? _onDoubleTap(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.onDoubleTap(
      runtime.cachedCallback(
        (r as $Value?)! as EvalCallable,
        "void Function();export=false",
        (_callable) => () {
          _callable.call(runtime, null, null, null, 0);
        },
      ),
    );
    return $DVModifier.wrap(result);
  }

  static const $Function __tooltip = $Function(_tooltip);
  static $Value? _tooltip(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.tooltip((r as $String).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __semanticLabel = $Function(_semanticLabel);
  static $Value? _semanticLabel(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.semanticLabel((r as $String).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __semanticHint = $Function(_semanticHint);
  static $Value? _semanticHint(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.semanticHint((r as $String).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __semanticButton = $Function(_semanticButton);
  static $Value? _semanticButton(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.semanticButton(
      (r is $Value ? r : null) == null ? true : (r as $bool).$value,
    );
    return $DVModifier.wrap(result);
  }

  static const $Function __anchor = $Function(_anchor);
  static $Value? _anchor(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.anchor((r as $String).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __semanticHeading = $Function(_semanticHeading);
  static $Value? _semanticHeading(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.semanticHeading((r as $int).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __heading = $Function(_heading);
  static $Value? _heading(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.heading((r as $int).$value);
    return $DVModifier.wrap(result);
  }

  static const $Function __minimumTapTarget = $Function(_minimumTapTarget);
  static $Value? _minimumTapTarget(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVModifier;
    final result = self.$value.minimumTapTarget(
      width: (r is $Value ? r : null) == null ? 48 : (r as $double).$value,
      height: (s is $Value ? s : null) == null ? 48 : (s as $double).$value,
    );
    return $DVModifier.wrap(result);
  }

  @override
  void $setProperty(Runtime runtime, String identifier, $Value value) {
    return _superclass.$setProperty(runtime, identifier, value);
  }
}

/// dart_eval wrapper binding for [DVText]
class $DVText implements $Instance {
  /// Configure this class for use in a [Runtime]
  static void configureForRuntime(Runtime runtime) {
    runtime.registerBridgeFuncRegisters(
      'package:dartvel_flutter/dartvel_flutter.dart',
      'DVText.',
      $DVText.$new,
    );
  }

  /// Configure this class for use during compilation
  static void configureForCompile(BridgeDeclarationRegistry registry) {
    registry.defineBridgeClass($declaration);
  }

  /// Compile-time type specification of [$DVText]
  static const $spec = BridgeTypeSpec(
    'package:dartvel_flutter/dartvel_flutter.dart',
    'DVText',
  );

  /// Compile-time type declaration of [$DVText]
  static const $type = BridgeTypeRef($spec);

  /// Compile-time class declaration of [$DVText]
  static const $declaration = BridgeClassDef(
    BridgeClassType(
      $type,
      $extends: BridgeTypeRef(
        BridgeTypeSpec(
          'package:flutter/src/widgets/framework.dart',
          'StatelessWidget',
        ),
      ),
    ),
    constructors: {
      '': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'text',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
              ),
              false,
            ),
            BridgeParameter(
              'modifier',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/dartvel_flutter.dart',
                    'DVModifier',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
          ],
        ),
      ),
    },
    methods: {
      'padding': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'paddingSymmetric': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          namedParams: [
            BridgeParameter(
              'horizontal',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'vertical',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
          ],
        ),
      ),
      'paddingOnly': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          namedParams: [
            BridgeParameter(
              'left',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'top',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'right',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'bottom',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
          ],
        ),
      ),
      'margin': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'marginOnly': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          namedParams: [
            BridgeParameter(
              'left',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'top',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'right',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'bottom',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
          ],
        ),
      ),
      'rounded': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'radius': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/border_radius.dart',
                    'BorderRadiusGeometry',
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'border': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/box_border.dart',
                    'BoxBorder',
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'color': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:ui', 'Color')),
              ),
              false,
            ),
          ],
        ),
      ),
      'fontSize': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'fontWeight': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:ui', 'FontWeight')),
              ),
              false,
            ),
          ],
        ),
      ),
      'letterSpacing': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'fontFamily': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
              ),
              false,
            ),
          ],
        ),
      ),
      'lineHeight': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'maxLines': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'int')),
              ),
              false,
            ),
          ],
        ),
      ),
      'overflow': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/text_painter.dart',
                    'TextOverflow',
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'decoration': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:ui', 'TextDecoration')),
              ),
              false,
            ),
          ],
        ),
      ),
      'backgroundColor': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:ui', 'Color')),
              ),
              false,
            ),
          ],
        ),
      ),
      'width': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'maxWidth': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'minWidth': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'maxHeight': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'minHeight': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'gradient': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/gradient.dart',
                    'Gradient',
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'clipContent': BridgeMethodDef(
        BridgeFunctionDef(returns: BridgeTypeAnnotation($type)),
      ),
      'opacity': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'rotate': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'degrees',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'offset': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'dx',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
            BridgeParameter(
              'dy',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'centered': BridgeMethodDef(
        BridgeFunctionDef(returns: BridgeTypeAnnotation($type)),
      ),
      'fill': BridgeMethodDef(
        BridgeFunctionDef(returns: BridgeTypeAnnotation($type)),
      ),
      'animate': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'duration',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'Duration')),
              ),
              false,
            ),
          ],
          namedParams: [
            BridgeParameter(
              'curve',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/animation/curves.dart',
                    'Curve',
                  ),
                ),
              ),
              true,
              defaultValueSource: "Curves.easeOut",
            ),
          ],
        ),
      ),
      'hover': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'whenHovered',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/dartvel_flutter.dart',
                    'DVModifier',
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'onHoverChanged': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'onChanged',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                    params: [
                      BridgeParameter(
                        'value',
                        BridgeTypeAnnotation(
                          BridgeTypeRef(BridgeTypeSpec('dart:core', 'bool')),
                        ),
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
      'liftOnHover': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'distance',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
                nullable: true,
              ),
              true,
            ),
          ],
        ),
      ),
      'pressScale': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'scale',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
                nullable: true,
              ),
              true,
            ),
          ],
        ),
      ),
      'height': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'align': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/alignment.dart',
                    'AlignmentGeometry',
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'shadow': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'shadows',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'List'), [
                  BridgeTypeAnnotation(
                    BridgeTypeRef(
                      BridgeTypeSpec(
                        'package:flutter/src/painting/box_shadow.dart',
                        'BoxShadow',
                      ),
                    ),
                  ),
                ]),
              ),
              false,
            ),
          ],
        ),
      ),
      'card': BridgeMethodDef(
        BridgeFunctionDef(returns: BridgeTypeAnnotation($type)),
      ),
      'onTap': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'callback',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'onPressed': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'callback',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'onLongPress': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'callback',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'onDoubleTap': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'callback',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'tooltip': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
              ),
              false,
            ),
          ],
        ),
      ),
      'semanticLabel': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
              ),
              false,
            ),
          ],
        ),
      ),
      'semanticHint': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
              ),
              false,
            ),
          ],
        ),
      ),
      'semanticButton': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'bool')),
              ),
              true,
              defaultValueSource: "true",
            ),
          ],
        ),
      ),
      'anchor': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'id',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
              ),
              false,
            ),
          ],
        ),
      ),
      'semanticHeading': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'level',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'int')),
              ),
              false,
            ),
          ],
        ),
      ),
      'heading': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'level',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'int')),
              ),
              false,
            ),
          ],
        ),
      ),
      'minimumTapTarget': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          namedParams: [
            BridgeParameter(
              'width',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "48",
            ),
            BridgeParameter(
              'height',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "48",
            ),
          ],
        ),
      ),
      'modifier': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'mod',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/dartvel_flutter.dart',
                    'DVModifier',
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
    },
    bridge: false,
    wrap: true,
  );

  /// Wrapper for the [DVText.new] constructor
  static $Value? $new(Runtime runtime, Object? r, Object? s, Object? c) {
    return $DVText.wrap(
      DVText((r as $String).$value, (s is $Value ? s : null)?.$value),
    );
  }

  final $Instance _superclass;

  @override
  final DVText $value;

  @override
  DVText get $reified => $value;

  /// Wrap a [DVText] in a [$DVText]
  $DVText.wrap(this.$value) : _superclass = $Object($value);

  @override
  int $getRuntimeType(Runtime runtime) => runtime.lookupType($spec);

  @override
  $Value? $getProperty(Runtime runtime, String identifier) {
    switch (identifier) {
      case 'text':
        final _text = $value.text;
        return runtime.wrapAlways(_text);
      case 'padding':
        return $Closure(__padding.func, this);

      case 'paddingSymmetric':
        return $Closure(__paddingSymmetric.func, this);

      case 'paddingOnly':
        return $Closure(__paddingOnly.func, this);

      case 'margin':
        return $Closure(__margin.func, this);

      case 'marginOnly':
        return $Closure(__marginOnly.func, this);

      case 'rounded':
        return $Closure(__rounded.func, this);

      case 'radius':
        return $Closure(__radius.func, this);

      case 'border':
        return $Closure(__border.func, this);

      case 'color':
        return $Closure(__color.func, this);

      case 'fontSize':
        return $Closure(__fontSize.func, this);

      case 'fontWeight':
        return $Closure(__fontWeight.func, this);

      case 'letterSpacing':
        return $Closure(__letterSpacing.func, this);

      case 'fontFamily':
        return $Closure(__fontFamily.func, this);

      case 'lineHeight':
        return $Closure(__lineHeight.func, this);

      case 'maxLines':
        return $Closure(__maxLines.func, this);

      case 'overflow':
        return $Closure(__overflow.func, this);

      case 'decoration':
        return $Closure(__decoration.func, this);

      case 'backgroundColor':
        return $Closure(__backgroundColor.func, this);

      case 'width':
        return $Closure(__width.func, this);

      case 'maxWidth':
        return $Closure(__maxWidth.func, this);

      case 'minWidth':
        return $Closure(__minWidth.func, this);

      case 'maxHeight':
        return $Closure(__maxHeight.func, this);

      case 'minHeight':
        return $Closure(__minHeight.func, this);

      case 'gradient':
        return $Closure(__gradient.func, this);

      case 'clipContent':
        return $Closure(__clipContent.func, this);

      case 'opacity':
        return $Closure(__opacity.func, this);

      case 'rotate':
        return $Closure(__rotate.func, this);

      case 'offset':
        return $Closure(__offset.func, this);

      case 'centered':
        return $Closure(__centered.func, this);

      case 'fill':
        return $Closure(__fill.func, this);

      case 'animate':
        return $Closure(__animate.func, this);

      case 'hover':
        return $Closure(__hover.func, this);

      case 'onHoverChanged':
        return $Closure(__onHoverChanged.func, this);

      case 'liftOnHover':
        return $Closure(__liftOnHover.func, this);

      case 'pressScale':
        return $Closure(__pressScale.func, this);

      case 'height':
        return $Closure(__height.func, this);

      case 'align':
        return $Closure(__align.func, this);

      case 'shadow':
        return $Closure(__shadow.func, this);

      case 'card':
        return $Closure(__card.func, this);

      case 'onTap':
        return $Closure(__onTap.func, this);

      case 'onPressed':
        return $Closure(__onPressed.func, this);

      case 'onLongPress':
        return $Closure(__onLongPress.func, this);

      case 'onDoubleTap':
        return $Closure(__onDoubleTap.func, this);

      case 'tooltip':
        return $Closure(__tooltip.func, this);

      case 'semanticLabel':
        return $Closure(__semanticLabel.func, this);

      case 'semanticHint':
        return $Closure(__semanticHint.func, this);

      case 'semanticButton':
        return $Closure(__semanticButton.func, this);

      case 'anchor':
        return $Closure(__anchor.func, this);

      case 'semanticHeading':
        return $Closure(__semanticHeading.func, this);

      case 'heading':
        return $Closure(__heading.func, this);

      case 'minimumTapTarget':
        return $Closure(__minimumTapTarget.func, this);

      case 'modifier':
        return $Closure(__modifier.func, this);
    }
    return _superclass.$getProperty(runtime, identifier);
  }

  static const $Function __padding = $Function(_padding);
  static $Value? _padding(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.padding((r as $double).$value);
    return $DVText.wrap(result);
  }

  static const $Function __paddingSymmetric = $Function(_paddingSymmetric);
  static $Value? _paddingSymmetric(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.paddingSymmetric(
      horizontal: (r is $Value ? r : null) == null ? 0 : (r as $double).$value,
      vertical: (s is $Value ? s : null) == null ? 0 : (s as $double).$value,
    );
    return $DVText.wrap(result);
  }

  static const $Function __paddingOnly = $Function(_paddingOnly);
  static $Value? _paddingOnly(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.paddingOnly(
      left: (r is $Value ? r : null) == null ? 0 : (r as $double).$value,
      top: (s is $Value ? s : null) == null ? 0 : (s as $double).$value,
      right:
          (c is List && (c as List).length > 0
                  ? (c as List)[0] as $Value?
                  : null) ==
              null
          ? 0
          : ((c is List && (c as List).length > 0 ? (c as List)[0] : null)
                    as $double)
                .$value,
      bottom:
          (c is List && (c as List).length > 1
                  ? (c as List)[1] as $Value?
                  : null) ==
              null
          ? 0
          : ((c is List && (c as List).length > 1 ? (c as List)[1] : null)
                    as $double)
                .$value,
    );
    return $DVText.wrap(result);
  }

  static const $Function __margin = $Function(_margin);
  static $Value? _margin(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.margin((r as $double).$value);
    return $DVText.wrap(result);
  }

  static const $Function __marginOnly = $Function(_marginOnly);
  static $Value? _marginOnly(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.marginOnly(
      left: (r is $Value ? r : null) == null ? 0 : (r as $double).$value,
      top: (s is $Value ? s : null) == null ? 0 : (s as $double).$value,
      right:
          (c is List && (c as List).length > 0
                  ? (c as List)[0] as $Value?
                  : null) ==
              null
          ? 0
          : ((c is List && (c as List).length > 0 ? (c as List)[0] : null)
                    as $double)
                .$value,
      bottom:
          (c is List && (c as List).length > 1
                  ? (c as List)[1] as $Value?
                  : null) ==
              null
          ? 0
          : ((c is List && (c as List).length > 1 ? (c as List)[1] : null)
                    as $double)
                .$value,
    );
    return $DVText.wrap(result);
  }

  static const $Function __rounded = $Function(_rounded);
  static $Value? _rounded(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.rounded((r as $double).$value);
    return $DVText.wrap(result);
  }

  static const $Function __radius = $Function(_radius);
  static $Value? _radius(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.radius((r as $Value?)!.$value);
    return $DVText.wrap(result);
  }

  static const $Function __border = $Function(_border);
  static $Value? _border(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.border((r as $Value?)!.$value);
    return $DVText.wrap(result);
  }

  static const $Function __color = $Function(_color);
  static $Value? _color(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.color((r as $Value?)!.$value);
    return $DVText.wrap(result);
  }

  static const $Function __fontSize = $Function(_fontSize);
  static $Value? _fontSize(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.fontSize((r as $double).$value);
    return $DVText.wrap(result);
  }

  static const $Function __fontWeight = $Function(_fontWeight);
  static $Value? _fontWeight(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.fontWeight((r as $Value?)!.$value);
    return $DVText.wrap(result);
  }

  static const $Function __letterSpacing = $Function(_letterSpacing);
  static $Value? _letterSpacing(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.letterSpacing((r as $double).$value);
    return $DVText.wrap(result);
  }

  static const $Function __fontFamily = $Function(_fontFamily);
  static $Value? _fontFamily(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.fontFamily((r as $String).$value);
    return $DVText.wrap(result);
  }

  static const $Function __lineHeight = $Function(_lineHeight);
  static $Value? _lineHeight(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.lineHeight((r as $double).$value);
    return $DVText.wrap(result);
  }

  static const $Function __maxLines = $Function(_maxLines);
  static $Value? _maxLines(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.maxLines((r as $int).$value);
    return $DVText.wrap(result);
  }

  static const $Function __overflow = $Function(_overflow);
  static $Value? _overflow(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.overflow((r as $Value?)!.$value);
    return $DVText.wrap(result);
  }

  static const $Function __decoration = $Function(_decoration);
  static $Value? _decoration(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.decoration((r as $Value?)!.$value);
    return $DVText.wrap(result);
  }

  static const $Function __backgroundColor = $Function(_backgroundColor);
  static $Value? _backgroundColor(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.backgroundColor((r as $Value?)!.$value);
    return $DVText.wrap(result);
  }

  static const $Function __width = $Function(_width);
  static $Value? _width(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.width((r as $double).$value);
    return $DVText.wrap(result);
  }

  static const $Function __maxWidth = $Function(_maxWidth);
  static $Value? _maxWidth(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.maxWidth((r as $double).$value);
    return $DVText.wrap(result);
  }

  static const $Function __minWidth = $Function(_minWidth);
  static $Value? _minWidth(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.minWidth((r as $double).$value);
    return $DVText.wrap(result);
  }

  static const $Function __maxHeight = $Function(_maxHeight);
  static $Value? _maxHeight(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.maxHeight((r as $double).$value);
    return $DVText.wrap(result);
  }

  static const $Function __minHeight = $Function(_minHeight);
  static $Value? _minHeight(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.minHeight((r as $double).$value);
    return $DVText.wrap(result);
  }

  static const $Function __gradient = $Function(_gradient);
  static $Value? _gradient(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.gradient((r as $Value?)!.$value);
    return $DVText.wrap(result);
  }

  static const $Function __clipContent = $Function(_clipContent);
  static $Value? _clipContent(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.clipContent();
    return $DVText.wrap(result);
  }

  static const $Function __opacity = $Function(_opacity);
  static $Value? _opacity(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.opacity((r as $double).$value);
    return $DVText.wrap(result);
  }

  static const $Function __rotate = $Function(_rotate);
  static $Value? _rotate(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.rotate((r as $double).$value);
    return $DVText.wrap(result);
  }

  static const $Function __offset = $Function(_offset);
  static $Value? _offset(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.offset(
      (r as $double).$value,
      (s as $double).$value,
    );
    return $DVText.wrap(result);
  }

  static const $Function __centered = $Function(_centered);
  static $Value? _centered(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.centered();
    return $DVText.wrap(result);
  }

  static const $Function __fill = $Function(_fill);
  static $Value? _fill(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.fill();
    return $DVText.wrap(result);
  }

  static const $Function __animate = $Function(_animate);
  static $Value? _animate(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.animate(
      (r as $Value?)!.$value,
      curve: (s is $Value ? s : null) == null
          ? bindgenNative0.Curves.easeOut
          : (s is $Value ? s : null)!.$value,
    );
    return $DVText.wrap(result);
  }

  static const $Function __hover = $Function(_hover);
  static $Value? _hover(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.hover((r as $Value?)!.$value);
    return $DVText.wrap(result);
  }

  static const $Function __onHoverChanged = $Function(_onHoverChanged);
  static $Value? _onHoverChanged(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.onHoverChanged(
      (() {
        final _callbackType0 = runtime.lookupType(
          BridgeTypeSpec('dart:core', 'bool'),
        );
        return runtime.cachedCallback(
          (r as $Value?)! as EvalCallable,
          "void Function(bool);export=false"
          ";types=$_callbackType0",
          (_callable) => (bool value) {
            _callable.call(runtime, null, runtime.wrapAlways(value), null, 1);
          },
        );
      })(),
    );
    return $DVText.wrap(result);
  }

  static const $Function __liftOnHover = $Function(_liftOnHover);
  static $Value? _liftOnHover(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.liftOnHover((r is $Value ? r : null)?.$value);
    return $DVText.wrap(result);
  }

  static const $Function __pressScale = $Function(_pressScale);
  static $Value? _pressScale(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.pressScale((r is $Value ? r : null)?.$value);
    return $DVText.wrap(result);
  }

  static const $Function __height = $Function(_height);
  static $Value? _height(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.height((r as $double).$value);
    return $DVText.wrap(result);
  }

  static const $Function __align = $Function(_align);
  static $Value? _align(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.align((r as $Value?)!.$value);
    return $DVText.wrap(result);
  }

  static const $Function __shadow = $Function(_shadow);
  static $Value? _shadow(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.shadow(
      (TypedInterop.exportExternal((r as $Value?), runtime: runtime) as List)
          .cast<bindgenNative1.BoxShadow>(),
    );
    return $DVText.wrap(result);
  }

  static const $Function __card = $Function(_card);
  static $Value? _card(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.card();
    return $DVText.wrap(result);
  }

  static const $Function __onTap = $Function(_onTap);
  static $Value? _onTap(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.onTap(
      runtime.cachedCallback(
        (r as $Value?)! as EvalCallable,
        "void Function();export=false",
        (_callable) => () {
          _callable.call(runtime, null, null, null, 0);
        },
      ),
    );
    return $DVText.wrap(result);
  }

  static const $Function __onPressed = $Function(_onPressed);
  static $Value? _onPressed(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.onPressed(
      runtime.cachedCallback(
        (r as $Value?)! as EvalCallable,
        "void Function();export=false",
        (_callable) => () {
          _callable.call(runtime, null, null, null, 0);
        },
      ),
    );
    return $DVText.wrap(result);
  }

  static const $Function __onLongPress = $Function(_onLongPress);
  static $Value? _onLongPress(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.onLongPress(
      runtime.cachedCallback(
        (r as $Value?)! as EvalCallable,
        "void Function();export=false",
        (_callable) => () {
          _callable.call(runtime, null, null, null, 0);
        },
      ),
    );
    return $DVText.wrap(result);
  }

  static const $Function __onDoubleTap = $Function(_onDoubleTap);
  static $Value? _onDoubleTap(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.onDoubleTap(
      runtime.cachedCallback(
        (r as $Value?)! as EvalCallable,
        "void Function();export=false",
        (_callable) => () {
          _callable.call(runtime, null, null, null, 0);
        },
      ),
    );
    return $DVText.wrap(result);
  }

  static const $Function __tooltip = $Function(_tooltip);
  static $Value? _tooltip(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.tooltip((r as $String).$value);
    return $DVText.wrap(result);
  }

  static const $Function __semanticLabel = $Function(_semanticLabel);
  static $Value? _semanticLabel(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.semanticLabel((r as $String).$value);
    return $DVText.wrap(result);
  }

  static const $Function __semanticHint = $Function(_semanticHint);
  static $Value? _semanticHint(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.semanticHint((r as $String).$value);
    return $DVText.wrap(result);
  }

  static const $Function __semanticButton = $Function(_semanticButton);
  static $Value? _semanticButton(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.semanticButton(
      (r is $Value ? r : null) == null ? true : (r as $bool).$value,
    );
    return $DVText.wrap(result);
  }

  static const $Function __anchor = $Function(_anchor);
  static $Value? _anchor(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.anchor((r as $String).$value);
    return $DVText.wrap(result);
  }

  static const $Function __semanticHeading = $Function(_semanticHeading);
  static $Value? _semanticHeading(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.semanticHeading((r as $int).$value);
    return $DVText.wrap(result);
  }

  static const $Function __heading = $Function(_heading);
  static $Value? _heading(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.heading((r as $int).$value);
    return $DVText.wrap(result);
  }

  static const $Function __minimumTapTarget = $Function(_minimumTapTarget);
  static $Value? _minimumTapTarget(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.minimumTapTarget(
      width: (r is $Value ? r : null) == null ? 48 : (r as $double).$value,
      height: (s is $Value ? s : null) == null ? 48 : (s as $double).$value,
    );
    return $DVText.wrap(result);
  }

  static const $Function __modifier = $Function(_modifier);
  static $Value? _modifier(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVText;
    final result = self.$value.modifier((r as $Value?)!.$value);
    return $DVText.wrap(result);
  }

  @override
  void $setProperty(Runtime runtime, String identifier, $Value value) {
    return _superclass.$setProperty(runtime, identifier, value);
  }
}

/// dart_eval wrapper binding for [DVBox]
class $DVBox<T> implements $Instance {
  /// Configure this class for use in a [Runtime]
  static void configureForRuntime(Runtime runtime) {
    runtime.registerBridgeFuncRegisters(
      'package:dartvel_flutter/dartvel_flutter.dart',
      'DVBox.',
      $DVBox.$new,
    );

    runtime.registerBridgeFuncRegisters(
      'package:dartvel_flutter/dartvel_flutter.dart',
      'DVBox.list',
      $DVBox.$list,
    );

    runtime.registerBridgeFuncRegisters(
      'package:dartvel_flutter/dartvel_flutter.dart',
      'DVBox.row',
      $DVBox.$row,
    );

    runtime.registerBridgeFuncRegisters(
      'package:dartvel_flutter/dartvel_flutter.dart',
      'DVBox.wrap',
      $DVBox.$wrap,
    );

    runtime.registerBridgeFuncRegisters(
      'package:dartvel_flutter/dartvel_flutter.dart',
      'DVBox.stack',
      $DVBox.$stack,
    );

    runtime.registerBridgeFuncRegisters(
      'package:dartvel_flutter/dartvel_flutter.dart',
      'DVBox.grid',
      $DVBox.$grid,
    );
  }

  /// Configure this class for use during compilation
  static void configureForCompile(BridgeDeclarationRegistry registry) {
    registry.defineBridgeClass($declaration);
  }

  /// Compile-time type specification of [$DVBox]
  static const $spec = BridgeTypeSpec(
    'package:dartvel_flutter/dartvel_flutter.dart',
    'DVBox',
  );

  /// Compile-time type declaration of [$DVBox]
  static const $type = BridgeTypeRef($spec);

  /// Compile-time class declaration of [$DVBox]
  static const $declaration = BridgeClassDef(
    BridgeClassType(
      $type,
      $extends: BridgeTypeRef(
        BridgeTypeSpec(
          'package:flutter/src/widgets/framework.dart',
          'StatelessWidget',
        ),
      ),
      generics: {'T': BridgeGenericParam()},
    ),
    constructors: {
      '': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'child',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/widgets/framework.dart',
                    'Widget',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'modifier',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/dartvel_flutter.dart',
                    'DVModifier',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
          ],
        ),
      ),
      'list': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'children',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'List'), [
                  BridgeTypeAnnotation(
                    BridgeTypeRef(
                      BridgeTypeSpec(
                        'package:flutter/src/widgets/framework.dart',
                        'Widget',
                      ),
                    ),
                  ),
                ]),
              ),
              false,
            ),
          ],
          namedParams: [
            BridgeParameter(
              'modifier',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/dartvel_flutter.dart',
                    'DVModifier',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'spacing',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "8",
            ),
            BridgeParameter(
              'align',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/dartvel_flutter.dart',
                    'DVAlign',
                  ),
                ),
              ),
              true,
              defaultValueSource: "DVAlign.start",
            ),
            BridgeParameter(
              'crossAlign',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/dartvel_flutter.dart',
                    'DVCrossAlign',
                  ),
                ),
              ),
              true,
              defaultValueSource: "DVCrossAlign.stretch",
            ),
          ],
        ),
      ),
      'row': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'children',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'List'), [
                  BridgeTypeAnnotation(
                    BridgeTypeRef(
                      BridgeTypeSpec(
                        'package:flutter/src/widgets/framework.dart',
                        'Widget',
                      ),
                    ),
                  ),
                ]),
              ),
              false,
            ),
          ],
          namedParams: [
            BridgeParameter(
              'modifier',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/dartvel_flutter.dart',
                    'DVModifier',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'spacing',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "8",
            ),
            BridgeParameter(
              'align',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/dartvel_flutter.dart',
                    'DVAlign',
                  ),
                ),
              ),
              true,
              defaultValueSource: "DVAlign.start",
            ),
            BridgeParameter(
              'crossAlign',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/dartvel_flutter.dart',
                    'DVCrossAlign',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
          ],
        ),
      ),
      'wrap': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'children',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'List'), [
                  BridgeTypeAnnotation(
                    BridgeTypeRef(
                      BridgeTypeSpec(
                        'package:flutter/src/widgets/framework.dart',
                        'Widget',
                      ),
                    ),
                  ),
                ]),
              ),
              false,
            ),
          ],
          namedParams: [
            BridgeParameter(
              'modifier',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/dartvel_flutter.dart',
                    'DVModifier',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'spacing',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "8",
            ),
            BridgeParameter(
              'align',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/dartvel_flutter.dart',
                    'DVAlign',
                  ),
                ),
              ),
              true,
              defaultValueSource: "DVAlign.start",
            ),
            BridgeParameter(
              'crossAlign',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/dartvel_flutter.dart',
                    'DVCrossAlign',
                  ),
                ),
              ),
              true,
              defaultValueSource: "DVCrossAlign.stretch",
            ),
          ],
        ),
      ),
      'stack': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'children',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'List'), [
                  BridgeTypeAnnotation(
                    BridgeTypeRef(
                      BridgeTypeSpec(
                        'package:flutter/src/widgets/framework.dart',
                        'Widget',
                      ),
                    ),
                  ),
                ]),
              ),
              false,
            ),
          ],
          namedParams: [
            BridgeParameter(
              'modifier',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/dartvel_flutter.dart',
                    'DVModifier',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
          ],
        ),
      ),
      'grid': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'children',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'List'), [
                  BridgeTypeAnnotation(
                    BridgeTypeRef(
                      BridgeTypeSpec(
                        'package:flutter/src/widgets/framework.dart',
                        'Widget',
                      ),
                    ),
                  ),
                ]),
              ),
              false,
            ),
          ],
          namedParams: [
            BridgeParameter(
              'modifier',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/dartvel_flutter.dart',
                    'DVModifier',
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'columns',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'int')),
              ),
              true,
              defaultValueSource: "2",
            ),
            BridgeParameter(
              'spacing',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "8",
            ),
            BridgeParameter(
              'responsive',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'bool')),
              ),
              true,
              defaultValueSource: "true",
            ),
            BridgeParameter(
              'crossAlign',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/dartvel_flutter.dart',
                    'DVCrossAlign',
                  ),
                ),
              ),
              true,
              defaultValueSource: "DVCrossAlign.start",
            ),
          ],
        ),
      ),
    },
    methods: {
      'padding': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'paddingSymmetric': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          namedParams: [
            BridgeParameter(
              'horizontal',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'vertical',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
          ],
        ),
      ),
      'paddingOnly': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          namedParams: [
            BridgeParameter(
              'left',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'top',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'right',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'bottom',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
          ],
        ),
      ),
      'margin': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'marginOnly': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          namedParams: [
            BridgeParameter(
              'left',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'top',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'right',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
            BridgeParameter(
              'bottom',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "0",
            ),
          ],
        ),
      ),
      'rounded': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'radius': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/border_radius.dart',
                    'BorderRadiusGeometry',
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'border': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/box_border.dart',
                    'BoxBorder',
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'color': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:ui', 'Color')),
              ),
              false,
            ),
          ],
        ),
      ),
      'fontSize': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'fontWeight': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:ui', 'FontWeight')),
              ),
              false,
            ),
          ],
        ),
      ),
      'letterSpacing': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'fontFamily': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
              ),
              false,
            ),
          ],
        ),
      ),
      'lineHeight': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'maxLines': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'int')),
              ),
              false,
            ),
          ],
        ),
      ),
      'overflow': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/text_painter.dart',
                    'TextOverflow',
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'decoration': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:ui', 'TextDecoration')),
              ),
              false,
            ),
          ],
        ),
      ),
      'backgroundColor': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:ui', 'Color')),
              ),
              false,
            ),
          ],
        ),
      ),
      'width': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'maxWidth': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'minWidth': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'maxHeight': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'minHeight': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'gradient': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/gradient.dart',
                    'Gradient',
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'clipContent': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
        ),
      ),
      'opacity': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'rotate': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'degrees',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'offset': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'dx',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
            BridgeParameter(
              'dy',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'centered': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
        ),
      ),
      'fill': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
        ),
      ),
      'animate': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'duration',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'Duration')),
              ),
              false,
            ),
          ],
          namedParams: [
            BridgeParameter(
              'curve',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/animation/curves.dart',
                    'Curve',
                  ),
                ),
              ),
              true,
              defaultValueSource: "Curves.easeOut",
            ),
          ],
        ),
      ),
      'hover': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'whenHovered',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:dartvel_flutter/dartvel_flutter.dart',
                    'DVModifier',
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'onHoverChanged': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'onChanged',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                    params: [
                      BridgeParameter(
                        'value',
                        BridgeTypeAnnotation(
                          BridgeTypeRef(BridgeTypeSpec('dart:core', 'bool')),
                        ),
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
      'liftOnHover': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'distance',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
                nullable: true,
              ),
              true,
            ),
          ],
        ),
      ),
      'pressScale': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'scale',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
                nullable: true,
              ),
              true,
            ),
          ],
        ),
      ),
      'height': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              false,
            ),
          ],
        ),
      ),
      'align': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(
                  BridgeTypeSpec(
                    'package:flutter/src/painting/alignment.dart',
                    'AlignmentGeometry',
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'shadow': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'shadows',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'List'), [
                  BridgeTypeAnnotation(
                    BridgeTypeRef(
                      BridgeTypeSpec(
                        'package:flutter/src/painting/box_shadow.dart',
                        'BoxShadow',
                      ),
                    ),
                  ),
                ]),
              ),
              false,
            ),
          ],
        ),
      ),
      'card': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
        ),
      ),
      'onTap': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'callback',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'onPressed': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'callback',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'onLongPress': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'callback',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'onDoubleTap': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'callback',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
      ),
      'tooltip': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
              ),
              false,
            ),
          ],
        ),
      ),
      'semanticLabel': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
              ),
              false,
            ),
          ],
        ),
      ),
      'semanticHint': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
              ),
              false,
            ),
          ],
        ),
      ),
      'semanticButton': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'bool')),
              ),
              true,
              defaultValueSource: "true",
            ),
          ],
        ),
      ),
      'anchor': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'id',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'String')),
              ),
              false,
            ),
          ],
        ),
      ),
      'semanticHeading': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'level',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'int')),
              ),
              false,
            ),
          ],
        ),
      ),
      'heading': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          params: [
            BridgeParameter(
              'level',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'int')),
              ),
              false,
            ),
          ],
        ),
      ),
      'minimumTapTarget': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(
              BridgeTypeSpec(
                'package:dartvel_flutter/dartvel_flutter.dart',
                'DVBox',
              ),
              [BridgeTypeAnnotation(BridgeTypeRef.ref('T'))],
            ),
          ),
          namedParams: [
            BridgeParameter(
              'width',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "48",
            ),
            BridgeParameter(
              'height',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'double')),
              ),
              true,
              defaultValueSource: "48",
            ),
          ],
        ),
      ),
    },
    bridge: false,
    wrap: true,
  );

  /// Wrapper for the [DVBox.new] constructor
  static $Value? $new(Runtime runtime, Object? r, Object? s, Object? c) {
    return $DVBox.wrap(
      DVBox((r is $Value ? r : null)?.$value, (s is $Value ? s : null)?.$value),
    );
  }

  /// Wrapper for the [DVBox.list] constructor
  static $Value? $list(Runtime runtime, Object? r, Object? s, Object? c) {
    final _arg2OrNull = c is List && c.length > 0 ? c[0] as $Value? : null;
    final _arg3OrNull = c is List && c.length > 1 ? c[1] as $Value? : null;
    final _arg4OrNull = c is List && c.length > 2 ? c[2] as $Value? : null;

    return $DVBox.wrap(
      DVBox.list(
        (TypedInterop.exportExternal((r as $Value?), runtime: runtime) as List)
            .cast<bindgenNative2.Widget>(),
        modifier: (s is $Value ? s : null)?.$value,
        spacing: _arg2OrNull == null ? 8 : (_arg2OrNull as $double).$value,
        align: _arg3OrNull == null ? DVAlign.start : _arg3OrNull!.$value,
        crossAlign: _arg4OrNull == null
            ? DVCrossAlign.stretch
            : _arg4OrNull!.$value,
      ),
    );
  }

  /// Wrapper for the [DVBox.row] constructor
  static $Value? $row(Runtime runtime, Object? r, Object? s, Object? c) {
    final _arg2OrNull = c is List && c.length > 0 ? c[0] as $Value? : null;
    final _arg3OrNull = c is List && c.length > 1 ? c[1] as $Value? : null;
    final _arg4OrNull = c is List && c.length > 2 ? c[2] as $Value? : null;

    return $DVBox.wrap(
      DVBox.row(
        (TypedInterop.exportExternal((r as $Value?), runtime: runtime) as List)
            .cast<bindgenNative2.Widget>(),
        modifier: (s is $Value ? s : null)?.$value,
        spacing: _arg2OrNull == null ? 8 : (_arg2OrNull as $double).$value,
        align: _arg3OrNull == null ? DVAlign.start : _arg3OrNull!.$value,
        crossAlign: _arg4OrNull?.$value,
      ),
    );
  }

  /// Wrapper for the [DVBox.wrap] constructor
  static $Value? $wrap(Runtime runtime, Object? r, Object? s, Object? c) {
    final _arg2OrNull = c is List && c.length > 0 ? c[0] as $Value? : null;
    final _arg3OrNull = c is List && c.length > 1 ? c[1] as $Value? : null;
    final _arg4OrNull = c is List && c.length > 2 ? c[2] as $Value? : null;

    return $DVBox.wrap(
      DVBox.wrap(
        (TypedInterop.exportExternal((r as $Value?), runtime: runtime) as List)
            .cast<bindgenNative2.Widget>(),
        modifier: (s is $Value ? s : null)?.$value,
        spacing: _arg2OrNull == null ? 8 : (_arg2OrNull as $double).$value,
        align: _arg3OrNull == null ? DVAlign.start : _arg3OrNull!.$value,
        crossAlign: _arg4OrNull == null
            ? DVCrossAlign.stretch
            : _arg4OrNull!.$value,
      ),
    );
  }

  /// Wrapper for the [DVBox.stack] constructor
  static $Value? $stack(Runtime runtime, Object? r, Object? s, Object? c) {
    return $DVBox.wrap(
      DVBox.stack(
        (TypedInterop.exportExternal((r as $Value?), runtime: runtime) as List)
            .cast<bindgenNative2.Widget>(),
        modifier: (s is $Value ? s : null)?.$value,
      ),
    );
  }

  /// Wrapper for the [DVBox.grid] constructor
  static $Value? $grid(Runtime runtime, Object? r, Object? s, Object? c) {
    final _arg2OrNull = c is List && c.length > 0 ? c[0] as $Value? : null;
    final _arg3OrNull = c is List && c.length > 1 ? c[1] as $Value? : null;
    final _arg4OrNull = c is List && c.length > 2 ? c[2] as $Value? : null;
    final _arg5OrNull = c is List && c.length > 3 ? c[3] as $Value? : null;

    return $DVBox.wrap(
      DVBox.grid(
        (TypedInterop.exportExternal((r as $Value?), runtime: runtime) as List)
            .cast<bindgenNative2.Widget>(),
        modifier: (s is $Value ? s : null)?.$value,
        columns: _arg2OrNull == null ? 2 : (_arg2OrNull as $int).$value,
        spacing: _arg3OrNull == null ? 8 : (_arg3OrNull as $double).$value,
        responsive: _arg4OrNull == null ? true : (_arg4OrNull as $bool).$value,
        crossAlign: _arg5OrNull == null
            ? DVCrossAlign.start
            : _arg5OrNull!.$value,
      ),
    );
  }

  final $Instance _superclass;

  @override
  final DVBox<T> $value;

  @override
  DVBox<T> get $reified => $value;

  /// Wrap a [DVBox] in a [$DVBox]
  $DVBox.wrap(this.$value) : _superclass = $Object($value);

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
      case 'padding':
        return $Closure(__padding.func, this);

      case 'paddingSymmetric':
        return $Closure(__paddingSymmetric.func, this);

      case 'paddingOnly':
        return $Closure(__paddingOnly.func, this);

      case 'margin':
        return $Closure(__margin.func, this);

      case 'marginOnly':
        return $Closure(__marginOnly.func, this);

      case 'rounded':
        return $Closure(__rounded.func, this);

      case 'radius':
        return $Closure(__radius.func, this);

      case 'border':
        return $Closure(__border.func, this);

      case 'color':
        return $Closure(__color.func, this);

      case 'fontSize':
        return $Closure(__fontSize.func, this);

      case 'fontWeight':
        return $Closure(__fontWeight.func, this);

      case 'letterSpacing':
        return $Closure(__letterSpacing.func, this);

      case 'fontFamily':
        return $Closure(__fontFamily.func, this);

      case 'lineHeight':
        return $Closure(__lineHeight.func, this);

      case 'maxLines':
        return $Closure(__maxLines.func, this);

      case 'overflow':
        return $Closure(__overflow.func, this);

      case 'decoration':
        return $Closure(__decoration.func, this);

      case 'backgroundColor':
        return $Closure(__backgroundColor.func, this);

      case 'width':
        return $Closure(__width.func, this);

      case 'maxWidth':
        return $Closure(__maxWidth.func, this);

      case 'minWidth':
        return $Closure(__minWidth.func, this);

      case 'maxHeight':
        return $Closure(__maxHeight.func, this);

      case 'minHeight':
        return $Closure(__minHeight.func, this);

      case 'gradient':
        return $Closure(__gradient.func, this);

      case 'clipContent':
        return $Closure(__clipContent.func, this);

      case 'opacity':
        return $Closure(__opacity.func, this);

      case 'rotate':
        return $Closure(__rotate.func, this);

      case 'offset':
        return $Closure(__offset.func, this);

      case 'centered':
        return $Closure(__centered.func, this);

      case 'fill':
        return $Closure(__fill.func, this);

      case 'animate':
        return $Closure(__animate.func, this);

      case 'hover':
        return $Closure(__hover.func, this);

      case 'onHoverChanged':
        return $Closure(__onHoverChanged.func, this);

      case 'liftOnHover':
        return $Closure(__liftOnHover.func, this);

      case 'pressScale':
        return $Closure(__pressScale.func, this);

      case 'height':
        return $Closure(__height.func, this);

      case 'align':
        return $Closure(__align.func, this);

      case 'shadow':
        return $Closure(__shadow.func, this);

      case 'card':
        return $Closure(__card.func, this);

      case 'onTap':
        return $Closure(__onTap.func, this);

      case 'onPressed':
        return $Closure(__onPressed.func, this);

      case 'onLongPress':
        return $Closure(__onLongPress.func, this);

      case 'onDoubleTap':
        return $Closure(__onDoubleTap.func, this);

      case 'tooltip':
        return $Closure(__tooltip.func, this);

      case 'semanticLabel':
        return $Closure(__semanticLabel.func, this);

      case 'semanticHint':
        return $Closure(__semanticHint.func, this);

      case 'semanticButton':
        return $Closure(__semanticButton.func, this);

      case 'anchor':
        return $Closure(__anchor.func, this);

      case 'semanticHeading':
        return $Closure(__semanticHeading.func, this);

      case 'heading':
        return $Closure(__heading.func, this);

      case 'minimumTapTarget':
        return $Closure(__minimumTapTarget.func, this);
    }
    return _superclass.$getProperty(runtime, identifier);
  }

  static const $Function __padding = $Function(_padding);
  static $Value? _padding(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.padding((r as $double).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __paddingSymmetric = $Function(_paddingSymmetric);
  static $Value? _paddingSymmetric(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.paddingSymmetric(
      horizontal: (r is $Value ? r : null) == null ? 0 : (r as $double).$value,
      vertical: (s is $Value ? s : null) == null ? 0 : (s as $double).$value,
    );
    return $DVBox.wrap(result);
  }

  static const $Function __paddingOnly = $Function(_paddingOnly);
  static $Value? _paddingOnly(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.paddingOnly(
      left: (r is $Value ? r : null) == null ? 0 : (r as $double).$value,
      top: (s is $Value ? s : null) == null ? 0 : (s as $double).$value,
      right:
          (c is List && (c as List).length > 0
                  ? (c as List)[0] as $Value?
                  : null) ==
              null
          ? 0
          : ((c is List && (c as List).length > 0 ? (c as List)[0] : null)
                    as $double)
                .$value,
      bottom:
          (c is List && (c as List).length > 1
                  ? (c as List)[1] as $Value?
                  : null) ==
              null
          ? 0
          : ((c is List && (c as List).length > 1 ? (c as List)[1] : null)
                    as $double)
                .$value,
    );
    return $DVBox.wrap(result);
  }

  static const $Function __margin = $Function(_margin);
  static $Value? _margin(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.margin((r as $double).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __marginOnly = $Function(_marginOnly);
  static $Value? _marginOnly(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.marginOnly(
      left: (r is $Value ? r : null) == null ? 0 : (r as $double).$value,
      top: (s is $Value ? s : null) == null ? 0 : (s as $double).$value,
      right:
          (c is List && (c as List).length > 0
                  ? (c as List)[0] as $Value?
                  : null) ==
              null
          ? 0
          : ((c is List && (c as List).length > 0 ? (c as List)[0] : null)
                    as $double)
                .$value,
      bottom:
          (c is List && (c as List).length > 1
                  ? (c as List)[1] as $Value?
                  : null) ==
              null
          ? 0
          : ((c is List && (c as List).length > 1 ? (c as List)[1] : null)
                    as $double)
                .$value,
    );
    return $DVBox.wrap(result);
  }

  static const $Function __rounded = $Function(_rounded);
  static $Value? _rounded(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.rounded((r as $double).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __radius = $Function(_radius);
  static $Value? _radius(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.radius((r as $Value?)!.$value);
    return $DVBox.wrap(result);
  }

  static const $Function __border = $Function(_border);
  static $Value? _border(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.border((r as $Value?)!.$value);
    return $DVBox.wrap(result);
  }

  static const $Function __color = $Function(_color);
  static $Value? _color(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.color((r as $Value?)!.$value);
    return $DVBox.wrap(result);
  }

  static const $Function __fontSize = $Function(_fontSize);
  static $Value? _fontSize(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.fontSize((r as $double).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __fontWeight = $Function(_fontWeight);
  static $Value? _fontWeight(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.fontWeight((r as $Value?)!.$value);
    return $DVBox.wrap(result);
  }

  static const $Function __letterSpacing = $Function(_letterSpacing);
  static $Value? _letterSpacing(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.letterSpacing((r as $double).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __fontFamily = $Function(_fontFamily);
  static $Value? _fontFamily(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.fontFamily((r as $String).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __lineHeight = $Function(_lineHeight);
  static $Value? _lineHeight(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.lineHeight((r as $double).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __maxLines = $Function(_maxLines);
  static $Value? _maxLines(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.maxLines((r as $int).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __overflow = $Function(_overflow);
  static $Value? _overflow(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.overflow((r as $Value?)!.$value);
    return $DVBox.wrap(result);
  }

  static const $Function __decoration = $Function(_decoration);
  static $Value? _decoration(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.decoration((r as $Value?)!.$value);
    return $DVBox.wrap(result);
  }

  static const $Function __backgroundColor = $Function(_backgroundColor);
  static $Value? _backgroundColor(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.backgroundColor((r as $Value?)!.$value);
    return $DVBox.wrap(result);
  }

  static const $Function __width = $Function(_width);
  static $Value? _width(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.width((r as $double).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __maxWidth = $Function(_maxWidth);
  static $Value? _maxWidth(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.maxWidth((r as $double).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __minWidth = $Function(_minWidth);
  static $Value? _minWidth(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.minWidth((r as $double).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __maxHeight = $Function(_maxHeight);
  static $Value? _maxHeight(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.maxHeight((r as $double).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __minHeight = $Function(_minHeight);
  static $Value? _minHeight(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.minHeight((r as $double).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __gradient = $Function(_gradient);
  static $Value? _gradient(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.gradient((r as $Value?)!.$value);
    return $DVBox.wrap(result);
  }

  static const $Function __clipContent = $Function(_clipContent);
  static $Value? _clipContent(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.clipContent();
    return $DVBox.wrap(result);
  }

  static const $Function __opacity = $Function(_opacity);
  static $Value? _opacity(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.opacity((r as $double).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __rotate = $Function(_rotate);
  static $Value? _rotate(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.rotate((r as $double).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __offset = $Function(_offset);
  static $Value? _offset(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.offset(
      (r as $double).$value,
      (s as $double).$value,
    );
    return $DVBox.wrap(result);
  }

  static const $Function __centered = $Function(_centered);
  static $Value? _centered(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.centered();
    return $DVBox.wrap(result);
  }

  static const $Function __fill = $Function(_fill);
  static $Value? _fill(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.fill();
    return $DVBox.wrap(result);
  }

  static const $Function __animate = $Function(_animate);
  static $Value? _animate(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.animate(
      (r as $Value?)!.$value,
      curve: (s is $Value ? s : null) == null
          ? bindgenNative0.Curves.easeOut
          : (s is $Value ? s : null)!.$value,
    );
    return $DVBox.wrap(result);
  }

  static const $Function __hover = $Function(_hover);
  static $Value? _hover(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.hover((r as $Value?)!.$value);
    return $DVBox.wrap(result);
  }

  static const $Function __onHoverChanged = $Function(_onHoverChanged);
  static $Value? _onHoverChanged(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.onHoverChanged(
      (() {
        final _callbackType0 = runtime.lookupType(
          BridgeTypeSpec('dart:core', 'bool'),
        );
        return runtime.cachedCallback(
          (r as $Value?)! as EvalCallable,
          "void Function(bool);export=false"
          ";types=$_callbackType0",
          (_callable) => (bool value) {
            _callable.call(runtime, null, runtime.wrapAlways(value), null, 1);
          },
        );
      })(),
    );
    return $DVBox.wrap(result);
  }

  static const $Function __liftOnHover = $Function(_liftOnHover);
  static $Value? _liftOnHover(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.liftOnHover((r is $Value ? r : null)?.$value);
    return $DVBox.wrap(result);
  }

  static const $Function __pressScale = $Function(_pressScale);
  static $Value? _pressScale(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.pressScale((r is $Value ? r : null)?.$value);
    return $DVBox.wrap(result);
  }

  static const $Function __height = $Function(_height);
  static $Value? _height(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.height((r as $double).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __align = $Function(_align);
  static $Value? _align(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.align((r as $Value?)!.$value);
    return $DVBox.wrap(result);
  }

  static const $Function __shadow = $Function(_shadow);
  static $Value? _shadow(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.shadow(
      (TypedInterop.exportExternal((r as $Value?), runtime: runtime) as List)
          .cast<bindgenNative1.BoxShadow>(),
    );
    return $DVBox.wrap(result);
  }

  static const $Function __card = $Function(_card);
  static $Value? _card(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.card();
    return $DVBox.wrap(result);
  }

  static const $Function __onTap = $Function(_onTap);
  static $Value? _onTap(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.onTap(
      runtime.cachedCallback(
        (r as $Value?)! as EvalCallable,
        "void Function();export=false",
        (_callable) => () {
          _callable.call(runtime, null, null, null, 0);
        },
      ),
    );
    return $DVBox.wrap(result);
  }

  static const $Function __onPressed = $Function(_onPressed);
  static $Value? _onPressed(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.onPressed(
      runtime.cachedCallback(
        (r as $Value?)! as EvalCallable,
        "void Function();export=false",
        (_callable) => () {
          _callable.call(runtime, null, null, null, 0);
        },
      ),
    );
    return $DVBox.wrap(result);
  }

  static const $Function __onLongPress = $Function(_onLongPress);
  static $Value? _onLongPress(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.onLongPress(
      runtime.cachedCallback(
        (r as $Value?)! as EvalCallable,
        "void Function();export=false",
        (_callable) => () {
          _callable.call(runtime, null, null, null, 0);
        },
      ),
    );
    return $DVBox.wrap(result);
  }

  static const $Function __onDoubleTap = $Function(_onDoubleTap);
  static $Value? _onDoubleTap(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.onDoubleTap(
      runtime.cachedCallback(
        (r as $Value?)! as EvalCallable,
        "void Function();export=false",
        (_callable) => () {
          _callable.call(runtime, null, null, null, 0);
        },
      ),
    );
    return $DVBox.wrap(result);
  }

  static const $Function __tooltip = $Function(_tooltip);
  static $Value? _tooltip(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.tooltip((r as $String).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __semanticLabel = $Function(_semanticLabel);
  static $Value? _semanticLabel(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.semanticLabel((r as $String).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __semanticHint = $Function(_semanticHint);
  static $Value? _semanticHint(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.semanticHint((r as $String).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __semanticButton = $Function(_semanticButton);
  static $Value? _semanticButton(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.semanticButton(
      (r is $Value ? r : null) == null ? true : (r as $bool).$value,
    );
    return $DVBox.wrap(result);
  }

  static const $Function __anchor = $Function(_anchor);
  static $Value? _anchor(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.anchor((r as $String).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __semanticHeading = $Function(_semanticHeading);
  static $Value? _semanticHeading(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.semanticHeading((r as $int).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __heading = $Function(_heading);
  static $Value? _heading(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.heading((r as $int).$value);
    return $DVBox.wrap(result);
  }

  static const $Function __minimumTapTarget = $Function(_minimumTapTarget);
  static $Value? _minimumTapTarget(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $DVBox;
    final result = self.$value.minimumTapTarget(
      width: (r is $Value ? r : null) == null ? 48 : (r as $double).$value,
      height: (s is $Value ? s : null) == null ? 48 : (s as $double).$value,
    );
    return $DVBox.wrap(result);
  }

  @override
  void $setProperty(Runtime runtime, String identifier, $Value value) {
    return _superclass.$setProperty(runtime, identifier, value);
  }
}
