/// Visual backend workflows: a serializable step tree that can be executed
/// directly or exported as an ordinary `@DVBackendFunction`.
///
/// The same bargain the page builder makes. A workflow is data, so saving it
/// publishes; and it exports to real Dart, so a project can take the builder
/// out of the loop whenever it wants.
library;

import 'dart:async';
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';

/// Thrown when a workflow cannot run: an unknown action, a missing variable,
/// a malformed step.
///
/// Deliberately loud. A workflow that silently yields null on a typo is worse
/// than one that stops and says which step failed.
class DVWorkflowException implements Exception {
  final String message;

  /// The step that failed, when the failure belongs to one.
  final String? stepId;

  const DVWorkflowException(this.message, {this.stepId});

  @override
  String toString() => 'DVWorkflowException'
      '${stepId == null ? '' : ' (step $stepId)'}: $message';
}

/// A value a step consumes: either a literal or a reference to a variable.
///
/// `{'\$var': 'user'}` reads the variable `user`; anything else is the literal
/// itself. Keeping references explicit means a literal string that happens to
/// look like a name is never mistaken for one.
class DVWorkflowValue {
  final Object? literal;
  final String? variable;

  const DVWorkflowValue.literal(this.literal) : variable = null;
  const DVWorkflowValue.reference(String this.variable) : literal = null;

  static DVWorkflowValue fromJson(Object? json) {
    if (json is Map && json.length == 1 && json[r'$var'] is String) {
      return DVWorkflowValue.reference(json[r'$var'] as String);
    }
    return DVWorkflowValue.literal(json);
  }

  Object? toJson() =>
      variable == null ? literal : <String, Object?>{r'$var': variable};

  /// Resolves against [variables], failing loudly on an unknown name.
  Object? resolve(Map<String, Object?> variables, {String? stepId}) {
    final name = variable;
    if (name == null) return literal;
    if (!variables.containsKey(name)) {
      throw DVWorkflowException(
        'Unknown variable "$name". Declared variables: '
        '${variables.keys.join(', ')}',
        stepId: stepId,
      );
    }
    return variables[name];
  }

  /// The Dart expression for this value, for code export.
  String toDartSource() {
    if (variable != null) return variable!;
    final value = literal;
    if (value is String) {
      return "'${value.replaceAll(r'\', r'\\').replaceAll("'", r"\'")}'";
    }
    return '$value';
  }
}

/// One step in a workflow.
class DVWorkflowStep {
  final String id;

  /// `call`, `set`, `condition`, or `return`.
  final String type;

  /// For `call`: the registered action name. For `set`: the variable name.
  final String? name;

  /// Arguments for `call`, or the single `value` for `set`/`return`.
  final Map<String, DVWorkflowValue> arguments;

  /// For `call`: the variable the result is stored in, when it is kept.
  final String? assignTo;

  /// For `condition`: the branches, keyed `then` and `else`.
  final Map<String, List<DVWorkflowStep>> branches;

  DVWorkflowStep({
    String? id,
    required this.type,
    this.name,
    Map<String, DVWorkflowValue>? arguments,
    this.assignTo,
    Map<String, List<DVWorkflowStep>>? branches,
  })  : id = id ?? _newId(),
        arguments = arguments ?? <String, DVWorkflowValue>{},
        branches = branches ?? <String, List<DVWorkflowStep>>{};

  static int _counter = 0;

  static String _newId() =>
      's${DateTime.now().microsecondsSinceEpoch}-${_counter++}';

  /// Calls a registered action, optionally keeping its result.
  factory DVWorkflowStep.call(
    String action, {
    Map<String, DVWorkflowValue> arguments = const <String, DVWorkflowValue>{},
    String? assignTo,
  }) =>
      DVWorkflowStep(
        type: 'call',
        name: action,
        arguments: arguments,
        assignTo: assignTo,
      );

  /// Assigns a value to a variable.
  factory DVWorkflowStep.set(String variable, DVWorkflowValue value) =>
      DVWorkflowStep(
        type: 'set',
        name: variable,
        arguments: <String, DVWorkflowValue>{'value': value},
      );

  /// Branches on the truthiness of `condition`.
  factory DVWorkflowStep.condition(
    DVWorkflowValue condition, {
    List<DVWorkflowStep> then = const <DVWorkflowStep>[],
    List<DVWorkflowStep> otherwise = const <DVWorkflowStep>[],
  }) =>
      DVWorkflowStep(
        type: 'condition',
        arguments: <String, DVWorkflowValue>{'condition': condition},
        branches: <String, List<DVWorkflowStep>>{
          // Copied into growable lists: the defaults are const, and a branch
          // that cannot accept a drop is not a branch.
          'then': List<DVWorkflowStep>.of(then),
          'else': List<DVWorkflowStep>.of(otherwise),
        },
      );

  /// Ends the workflow with a value.
  factory DVWorkflowStep.returns(DVWorkflowValue value) => DVWorkflowStep(
        type: 'return',
        arguments: <String, DVWorkflowValue>{'value': value},
      );

  /// A copy with a different action or variable name.
  DVWorkflowStep withName(String? value) => DVWorkflowStep(
        id: id,
        type: type,
        name: value,
        arguments: arguments,
        assignTo: assignTo,
        branches: branches,
      );

  /// A copy with one argument set, or removed when [value] is null.
  DVWorkflowStep withArgument(String key, DVWorkflowValue? value) {
    final next = <String, DVWorkflowValue>{...arguments};
    if (value == null) {
      next.remove(key);
    } else {
      next[key] = value;
    }
    return DVWorkflowStep(
      id: id,
      type: type,
      name: name,
      arguments: next,
      assignTo: assignTo,
      branches: branches,
    );
  }

  /// A copy storing its result in [value], or discarding it when null.
  DVWorkflowStep withAssignTo(String? value) => DVWorkflowStep(
        id: id,
        type: type,
        name: name,
        arguments: arguments,
        assignTo: value,
        branches: branches,
      );

  factory DVWorkflowStep.fromJson(Map<String, Object?> json) => DVWorkflowStep(
        id: json['id'] as String?,
        type: json['type']! as String,
        name: json['name'] as String?,
        assignTo: json['assignTo'] as String?,
        arguments: <String, DVWorkflowValue>{
          for (final entry
              in ((json['arguments'] as Map?) ?? const <Object?, Object?>{})
                  .entries)
            '${entry.key}': DVWorkflowValue.fromJson(entry.value),
        },
        branches: <String, List<DVWorkflowStep>>{
          for (final entry
              in ((json['branches'] as Map?) ?? const <Object?, Object?>{})
                  .entries)
            '${entry.key}': <DVWorkflowStep>[
              for (final step in entry.value! as List)
                DVWorkflowStep.fromJson((step! as Map).cast<String, Object?>()),
            ],
        },
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'type': type,
        if (name != null) 'name': name,
        if (assignTo != null) 'assignTo': assignTo,
        if (arguments.isNotEmpty)
          'arguments': <String, Object?>{
            for (final entry in arguments.entries)
              entry.key: entry.value.toJson(),
          },
        if (branches.isNotEmpty)
          'branches': <String, Object?>{
            for (final entry in branches.entries)
              entry.key: <Object?>[
                for (final step in entry.value) step.toJson(),
              ],
          },
      };
}

/// A type a workflow input or result can have, named for a site owner.
///
/// These are the types a `@DVBackendFunction` parameter decodes, so an
/// exported workflow validates its input the way a hand-written one does.
enum DVWorkflowType {
  text('String', 'Text'),
  wholeNumber('int', 'Whole number'),
  number('double', 'Number'),
  yesNo('bool', 'Yes or no');

  const DVWorkflowType(this.dart, this.label);

  /// The Dart type an export declares.
  final String dart;

  /// What Studio calls it.
  final String label;

  static DVWorkflowType? fromDart(Object? name) {
    for (final DVWorkflowType type in values) {
      if (type.dart == name) return type;
    }
    return null;
  }

  /// [value] as this type, or null when it is not one. A whole number is a
  /// number, as JSON has only one kind.
  Object? accept(Object? value) => switch (this) {
        DVWorkflowType.text => value is String ? value : null,
        DVWorkflowType.wholeNumber =>
          value is int ? value : (value is double && value == value.truncateToDouble() ? value.toInt() : null),
        DVWorkflowType.number => value is num ? value.toDouble() : null,
        DVWorkflowType.yesNo => value is bool ? value : null,
      };
}

/// An input a workflow takes: a name, a type and whether it may be left out.
///
/// [type] is null only for a workflow saved before inputs had types; such a
/// workflow neither runs nor exports until each input is given one.
class DVWorkflowParameter {
  const DVWorkflowParameter(this.name, this.type, {this.optional = false});

  final String name;
  final DVWorkflowType? type;
  final bool optional;

  /// `String`, `int?`: what an export declares.
  String get dartType => '${type!.dart}${optional ? '?' : ''}';

  factory DVWorkflowParameter.fromJson(Object? json) {
    if (json is String) return DVWorkflowParameter(json, null);
    final Map<String, Object?> map = (json! as Map).cast<String, Object?>();
    return DVWorkflowParameter(
      map['name']! as String,
      DVWorkflowType.fromDart(map['type']),
      optional: map['optional'] == true,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'name': name,
        if (type != null) 'type': type!.dart,
        if (optional) 'optional': true,
      };

  DVWorkflowParameter copyWith({String? name, DVWorkflowType? type, bool? optional}) =>
      DVWorkflowParameter(name ?? this.name, type ?? this.type,
          optional: optional ?? this.optional);

  @override
  bool operator ==(Object other) =>
      other is DVWorkflowParameter &&
      other.name == name &&
      other.type == type &&
      other.optional == optional;

  @override
  int get hashCode => Object.hash(name, type, optional);

  @override
  String toString() => '$name: ${type?.label ?? 'no type'}${optional ? ' (optional)' : ''}';
}

/// A builder-editable backend function.
/// Where a workflow runs, and so what it exports as.
///
/// A backend function runs on the server and exports as a
/// `@DVBackendFunction`. A frontend function runs in the app -- what a button
/// does, which backend function to call and what to do with the answer -- and
/// exports as a plain function whose Call steps go through the generated
/// client, so it calls a backend function by name as hand-written app code
/// does.
enum DVWorkflowSide {
  frontend('Frontend'),
  backend('Backend');

  const DVWorkflowSide(this.label);

  final String label;
}

class DVWorkflowDocument {
  /// The generated function's name, and the key it is stored under.
  final String name;

  /// The inputs, in order. They arrive as variables when the workflow runs.
  final List<DVWorkflowParameter> parameters;

  /// What a `return` step hands back, or null for a workflow that returns
  /// nothing.
  final DVWorkflowType? returns;

  final List<DVWorkflowStep> steps;

  /// Where it runs. A workflow saved before there were two is a backend one,
  /// which is all there was.
  final DVWorkflowSide side;

  DVWorkflowDocument({
    required this.name,
    this.side = DVWorkflowSide.backend,
    List<DVWorkflowParameter>? parameters,
    this.returns,
    List<DVWorkflowStep>? steps,
  })  : parameters = List<DVWorkflowParameter>.of(
            parameters ?? const <DVWorkflowParameter>[]),
        steps = List<DVWorkflowStep>.of(steps ?? const <DVWorkflowStep>[]);

  factory DVWorkflowDocument.fromJson(Map<String, Object?> json) {
    final name = json['name'];
    if (name is! String || name.isEmpty) {
      throw ArgumentError.value(
        json,
        'json',
        'A workflow needs a non-empty "name": it is both the generated '
            'function name and the key it is stored under.',
      );
    }
    return DVWorkflowDocument(
      name: name,
      side: json['side'] == DVWorkflowSide.frontend.name
          ? DVWorkflowSide.frontend
          : DVWorkflowSide.backend,
      parameters: <DVWorkflowParameter>[
        for (final p in (json['parameters'] as List?) ?? const <Object?>[])
          DVWorkflowParameter.fromJson(p),
      ],
      returns: DVWorkflowType.fromDart(json['returns']),
      steps: <DVWorkflowStep>[
        for (final step in (json['steps'] as List?) ?? const <Object?>[])
          DVWorkflowStep.fromJson((step! as Map).cast<String, Object?>()),
      ],
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'name': name,
        if (side == DVWorkflowSide.frontend) 'side': side.name,
        'parameters': <Object?>[for (final p in parameters) p.toJson()],
        if (returns != null) 'returns': returns!.dart,
        'steps': <Object?>[for (final step in steps) step.toJson()],
      };

  /// Full code export: the workflow as an ordinary private
  /// `@DVBackendFunction`, the same shape a hand-written one has.
  ///
  /// Actions become calls to functions of the same name, so an exported
  /// workflow depends on the same code the runner called — not on any part
  /// of the builder.
  /// Inputs saved before inputs had types, which must be given one before
  /// the workflow runs or exports.
  List<String> get untyped => <String>[
        for (final DVWorkflowParameter p in parameters)
          if (p.type == null) p.name,
      ];

  void _requireTypes() {
    final List<String> missing = untyped;
    if (missing.isNotEmpty) {
      throw DVWorkflowException(
        'Give ${missing.join(', ')} a type before "$name" runs or is '
        'exported. An input with no type is checked by nothing.',
      );
    }
  }

  String toDartSource() {
    _requireTypes();
    final String result = returns == null ? 'void' : returns!.dart;
    final String signature = parameters
        .map((DVWorkflowParameter p) => '${p.dartType} ${p.name}')
        .join(', ');
    final String names =
        parameters.map((DVWorkflowParameter p) => p.name).join(', ');
    if (side == DVWorkflowSide.frontend) {
      return _frontendSource(result, signature);
    }
    final buffer = StringBuffer()
      ..writeln("import 'package:dartvel_core/dartvel.dart';")
      ..writeln()
      ..writeln('// Exported from Dartvel Studio. Ordinary backend function:')
      ..writeln('// edit freely, the builder is no longer involved.')
      ..writeln('@DVBackendFunction()')
      ..writeln("@pragma('vm:entry-point')")
      // The generator requires a private backend function to be
      // expression-bodied until body lowering exists, so the steps live in a
      // public helper — the same shape the spec documents for pages that need
      // a larger body.
      ..writeln(
        'Future<$result> _$name($signature) => ${name}Body($names);',
      )
      ..writeln()
      ..writeln(
        'Future<$result> ${name}Body($signature) async {',
      );
    _writeBody(buffer);
    return buffer.toString();
  }

  /// A frontend function: public, in the app, and calling backend functions
  /// through the generated client. The path assumes the file is saved in
  /// `lib/functions/`, beside `lib/dartvel_client/`.
  String _frontendSource(String result, String signature) {
    final buffer = StringBuffer()
      ..writeln("import '../dartvel_client/dartvel_client.dart';")
      ..writeln()
      ..writeln('// Exported from Dartvel Studio. Ordinary frontend function:')
      ..writeln('// it runs in the app, and calls backend functions through')
      ..writeln('// the generated client. Edit freely, the builder is no')
      ..writeln('// longer involved.')
      ..writeln('Future<$result> $name($signature) async {');
    _writeBody(buffer);
    return buffer.toString();
  }

  void _writeBody(StringBuffer buffer) {
    for (final step in steps) {
      _writeStep(buffer, step, 1);
    }
    // The trailing return is only emitted when the body can actually fall
    // through; after an unconditional return it would be dead code the
    // analyzer rejects.
    if (returns != null && (steps.isEmpty || steps.last.type != 'return')) {
      // A typed result has no null to fall back on: reaching the end without
      // one is the failure the runner reports too.
      buffer.writeln("  throw StateError('$name finished without a result');");
    }
    buffer.writeln('}');
  }

  /// True when a Return step hands back something: a variable, or a
  /// literal other than the empty one a new Return step starts with.
  static bool _givesValue(DVWorkflowStep step) {
    final DVWorkflowValue? value = step.arguments['value'];
    if (value == null) return false;
    if (value.variable != null) return true;
    return value.literal != null && value.literal != '';
  }

  void _writeStep(StringBuffer buffer, DVWorkflowStep step, int depth) {
    final pad = '  ' * depth;
    switch (step.type) {
      case 'set':
        buffer.writeln(
          '${pad}final ${step.name} = '
          '${step.arguments['value']!.toDartSource()};',
        );
      case 'call':
        final args = step.arguments.entries
            .map((MapEntry<String, DVWorkflowValue> e) =>
                '${e.key}: ${e.value.toDartSource()}')
            .join(', ');
        final call = 'await ${step.name}($args)';
        buffer.writeln(
          step.assignTo == null
              ? '$pad$call;'
              : '${pad}final ${step.assignTo} = $call;',
        );
      case 'condition':
        buffer.writeln(
          '${pad}if (${step.arguments['condition']!.toDartSource()} == true) {',
        );
        for (final child in step.branches['then'] ?? const <DVWorkflowStep>[]) {
          _writeStep(buffer, child, depth + 1);
        }
        final otherwise = step.branches['else'] ?? const <DVWorkflowStep>[];
        if (otherwise.isEmpty) {
          buffer.writeln('$pad}');
        } else {
          buffer.writeln('$pad} else {');
          for (final child in otherwise) {
            _writeStep(buffer, child, depth + 1);
          }
          buffer.writeln('$pad}');
        }
      case 'return':
        if (returns == null && _givesValue(step)) {
          throw DVWorkflowException(
            'A Return step gives a value, and "$name" returns nothing. '
            'Choose what it returns.',
            stepId: step.id,
          );
        }
        buffer.writeln(
          returns == null
              ? '${pad}return;'
              : '${pad}return ${step.arguments['value']!.toDartSource()};',
        );
      default:
        throw DVWorkflowException(
          'Cannot export a step of unknown type "${step.type}".',
          stepId: step.id,
        );
    }
  }
}

/// Structural edits to a workflow's step tree.
///
/// A parent is either [rootParent] for the top level, or `<stepId>/<branch>`
/// for a condition's branch — a string so the same value can travel as a
/// drag payload.
class DVWorkflowDocumentEditor {
  final DVWorkflowDocument document;

  DVWorkflowDocumentEditor(this.document);

  /// The parent id meaning "the workflow's top-level steps".
  static const String rootParent = 'root';

  DVWorkflowStep? find(String id) => _find(document.steps, id);

  static DVWorkflowStep? _find(List<DVWorkflowStep> steps, String id) {
    for (final step in steps) {
      if (step.id == id) return step;
      for (final branch in step.branches.values) {
        final found = _find(branch, id);
        if (found != null) return found;
      }
    }
    return null;
  }

  /// The list a parent id addresses, or null when it addresses nothing.
  List<DVWorkflowStep>? childrenOf(String parent) {
    if (parent == rootParent) return document.steps;
    final slash = parent.lastIndexOf('/');
    if (slash == -1) return null;
    final step = find(parent.substring(0, slash));
    if (step == null) return null;
    final branch = parent.substring(slash + 1);
    return step.branches.putIfAbsent(branch, () => <DVWorkflowStep>[]);
  }

  void insert(DVWorkflowStep step, {required String parent, int? index}) {
    final children = childrenOf(parent);
    if (children == null) {
      throw ArgumentError.value(parent, 'parent', 'No such step or branch.');
    }
    children.insert(
      index == null || index > children.length ? children.length : index,
      step,
    );
  }

  DVWorkflowStep remove(String id) {
    final owner = _ownerOf(document.steps, id);
    if (owner == null) {
      throw ArgumentError.value(id, 'id', 'No such step.');
    }
    final step = owner.firstWhere((DVWorkflowStep s) => s.id == id);
    owner.remove(step);
    return step;
  }

  static List<DVWorkflowStep>? _ownerOf(
    List<DVWorkflowStep> steps,
    String id,
  ) {
    for (final step in steps) {
      if (step.id == id) return steps;
      for (final branch in step.branches.values) {
        final owner = _ownerOf(branch, id);
        if (owner != null) return owner;
      }
    }
    return null;
  }

  void move(String id, {required String parent, int? index}) {
    final moving = find(id);
    if (moving == null) {
      throw ArgumentError.value(id, 'id', 'No such step.');
    }
    // Moving a condition into its own branch would detach the tree from
    // itself and lose everything below it.
    if (parent != rootParent && _find(<DVWorkflowStep>[moving], parent.split('/').first) != null) {
      throw ArgumentError('Cannot move a step into its own branch.');
    }
    remove(id);
    insert(moving, parent: parent, index: index);
  }

  void update(
    String id,
    DVWorkflowStep Function(DVWorkflowStep step) transform,
  ) {
    final owner = _ownerOf(document.steps, id);
    if (owner == null) {
      throw ArgumentError.value(id, 'id', 'No such step.');
    }
    final index = owner.indexWhere((DVWorkflowStep s) => s.id == id);
    owner[index] = transform(owner[index]);
  }
}

/// The registry of actions a workflow may call, and the runner that executes
/// one.
class DVWorkflows {
  DVWorkflows._();

  static final Map<String, Future<Object?> Function(Map<String, Object?>)>
      _actions = {};

  /// Registers an action a workflow step can call by name.
  ///
  /// Generated backend functions register themselves here, so a workflow can
  /// call the same code an application does.
  static void registerAction(
    String name,
    Future<Object?> Function(Map<String, Object?> arguments) handler,
  ) {
    _actions[name] = handler;
  }

  /// The action names currently callable.
  static Set<String> get actions => _actions.keys.toSet();

  static void reset() => _actions.clear();

  /// Runs [document] with [input] bound to its parameters.
  ///
  /// Returns whatever a `return` step produced, or null when none ran.
  static Future<Object?> run(
    DVWorkflowDocument document, {
    Map<String, Object?> input = const <String, Object?>{},
  }) async {
    document._requireTypes();
    final missing = <String>[
      for (final DVWorkflowParameter p in document.parameters)
        if (!p.optional && input[p.name] == null) p.name,
    ];
    if (missing.isNotEmpty) {
      throw DVWorkflowException(
        'Missing input for ${missing.join(', ')}. '
        'Workflow "${document.name}" takes '
        '${document.parameters.join(', ')}.',
      );
    }

    // Checked at the door, before any step runs: a wrong input that reached
    // a step would fail there, or worse, not fail.
    final variables = <String, Object?>{};
    for (final DVWorkflowParameter p in document.parameters) {
      final Object? value = input[p.name];
      if (value == null) {
        variables[p.name] = null;
        continue;
      }
      final Object? typed = p.type!.accept(value);
      if (typed == null) {
        throw DVWorkflowException(
          '${p.name} must be ${p.type!.label}, got ${_describe(value)}.',
        );
      }
      variables[p.name] = typed;
    }
    final result = await _runSteps(document.steps, variables);
    final DVWorkflowType? returns = document.returns;
    if (returns == null) {
      final Object? value = result.value;
      if (result.returned && value != null && value != '') {
        throw DVWorkflowException(
          'A Return step gave a value, and "${document.name}" returns nothing. '
          'Choose what it returns.',
        );
      }
      return null;
    }
    if (!result.returned) {
      throw DVWorkflowException(
          '"${document.name}" finished without returning its '
          '${returns.label}.');
    }
    final Object? typed = returns.accept(result.value);
    if (typed == null) {
      throw DVWorkflowException(
        '"${document.name}" returns ${returns.label}, and its Return step '
        'gave ${_describe(result.value)}.',
      );
    }
    return typed;
  }

  static String _describe(Object? value) => value is String
      ? '"$value" (Text)'
      : '$value (${value.runtimeType})';

  static Future<({bool returned, Object? value})> _runSteps(
    List<DVWorkflowStep> steps,
    Map<String, Object?> variables,
  ) async {
    for (final step in steps) {
      switch (step.type) {
        case 'set':
          final value = step.arguments['value'];
          if (value == null || step.name == null) {
            throw DVWorkflowException(
              'A set step needs a variable name and a value.',
              stepId: step.id,
            );
          }
          variables[step.name!] = value.resolve(variables, stepId: step.id);
        case 'call':
          final handler = _actions[step.name];
          if (handler == null) {
            throw DVWorkflowException(
              'No action named "${step.name}". Registered: '
              '${_actions.keys.join(', ')}',
              stepId: step.id,
            );
          }
          final arguments = <String, Object?>{
            for (final entry in step.arguments.entries)
              entry.key: entry.value.resolve(variables, stepId: step.id),
          };
          final value = await handler(arguments);
          if (step.assignTo != null) variables[step.assignTo!] = value;
        case 'condition':
          final condition = step.arguments['condition'];
          if (condition == null) {
            throw DVWorkflowException(
              'A condition step needs a condition.',
              stepId: step.id,
            );
          }
          final branch =
              condition.resolve(variables, stepId: step.id) == true
                  ? 'then'
                  : 'else';
          final result = await _runSteps(
            step.branches[branch] ?? const <DVWorkflowStep>[],
            variables,
          );
          // A return inside a branch ends the whole workflow, not just the
          // branch.
          if (result.returned) return result;
        case 'return':
          final value = step.arguments['value'];
          if (value == null) {
            throw DVWorkflowException(
              'A return step needs a value.',
              stepId: step.id,
            );
          }
          return (
            returned: true,
            value: value.resolve(variables, stepId: step.id),
          );
        default:
          throw DVWorkflowException(
            'Unknown step type "${step.type}".',
            stepId: step.id,
          );
      }
    }
    return (returned: false, value: null);
  }
}

/// Stores workflow documents, the way `DVPageStore` stores pages: saving
/// publishes, because a workflow is data.
/// Where the functions built in Studio are kept.
///
/// Two of them: [DVWorkflowStore] in a database, for an app or a server, and
/// `DVStudioRemoteFunctionStore` over the Studio API, for the Studio a
/// web-server binary serves into a browser.
abstract interface class DVFunctionStore {
  /// Every stored function's name, or only [side]'s.
  Future<List<String>> names({DVWorkflowSide? side});

  Future<DVWorkflowDocument?> load(String name);

  Future<void> save(DVWorkflowDocument document);

  Future<void> delete(String name);
}

class DVWorkflowStore implements DVFunctionStore {
  static const String table = 'dartvel_workflows';

  const DVWorkflowStore();

  static final StreamController<String> _changes =
      StreamController<String>.broadcast();

  /// Workflow names whose document changed.
  static Stream<String> get changes => _changes.stream;

  static const DVRecordShape _shape = DVRecordShape(
    collection: table,
    key: 'name',
    fields: <String, DVFieldType>{
      'name': DVFieldType.text,
      'document': DVFieldType.text,
    },
  );

  Future<void> _initialize() => const DVDatabase().records.ensure(_shape);

  @override
  Future<void> save(DVWorkflowDocument document) async {
    await _initialize();
    final DVRecordAdapter records = const DVDatabase().records;
    await records.delete(table, where: DVFilter.equals('name', document.name));
    await records.insert(table, <String, Object?>{
      'name': document.name,
      'document': jsonEncode(document.toJson()),
    });
    _changes.add(document.name);
  }

  @override
  Future<DVWorkflowDocument?> load(String name) async {
    await _initialize();
    final rows = await const DVDatabase().records.find(
      table,
      where: DVFilter.equals('name', name),
      fields: const <String>['document'],
    );
    if (rows.isEmpty) return null;
    return DVWorkflowDocument.fromJson(
      (jsonDecode(rows.first['document']! as String) as Map)
          .cast<String, Object?>(),
    );
  }

  /// Every stored workflow's name, or only [side]'s. One store holds both
  /// sides: a frontend and a backend function are both top-level functions of
  /// the one app, so one name cannot be both.
  @override
  Future<List<String>> names({DVWorkflowSide? side}) async {
    await _initialize();
    final rows = await const DVDatabase().records.find(table);
    return <String>[
      for (final row in rows)
        if (side == null ||
            DVWorkflowDocument.fromJson(
                        (jsonDecode(row['document']! as String) as Map)
                            .cast<String, Object?>())
                    .side ==
                side)
          row['name']! as String,
    ]..sort();
  }

  @override
  Future<void> delete(String name) async {
    await _initialize();
    await const DVDatabase()
        .records
        .delete(table, where: DVFilter.equals('name', name));
    _changes.add(name);
  }
}
