/// The private top-level declarations a lowered function carries with it.
///
/// A private `@DVBackendFunction` (or `@DVMiddleware.define`) is lowered into
/// a generated library of its own, because nothing outside its file can call
/// a private function. The body used to be copied with the file's imports and
/// nothing else, so a private declaration beside it -- `final Map<String,
/// List<int>> _tries = {};` above the function that counts sign-in attempts
/// -- was left behind, and the backend failed "Undefined name '_tries'" only
/// at `dartvel build`, while the file analysed clean.
///
/// The declarations the body reaches, directly or through each other, are
/// copied into the lowered library now. The original function stays in its
/// file, private and never called, so the copy is the one instance the
/// running backend touches. That holds only while nothing else in the file
/// reaches the same mutable state: a public function reading `_tries` would
/// read the file's own instance, which the lowered body never writes. That
/// case is refused at generation, naming both, rather than split in two.
library;

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';

/// One top-level declaration of a source file.
class _TopLevelDeclaration {
  const _TopLevelDeclaration({
    required this.text,
    required this.names,
    required this.generationInput,
    required this.mutableState,
  });

  /// As written, with its doc comment and annotations.
  final String text;

  /// The names it declares (several for `var _a = 0, _b = 1;`).
  final List<String> names;

  /// Annotated `@DV...`: another generation input, lowered on its own.
  final bool generationInput;

  /// A top-level variable that is not `const`: a second copy of it would be a
  /// second instance.
  final bool mutableState;

  bool get isPrivate => names.every((String name) => name.startsWith('_'));
}

/// The private top-level declarations of [source] that [reaching] (the
/// lowered function's text) uses, directly or through each other, in source
/// order, ready to be written beside it.
///
/// Throws a [StateError] naming the declaration when a public declaration of
/// [source] reaches the same non-const variable, since the copy would split
/// that state in two. [relative] names the file in the message.
String dvCarriedPrivateDeclarations({
  required String source,
  required String reaching,
  required String relative,
}) {
  if (!source.contains('_')) return '';
  final List<_TopLevelDeclaration> declarations = _topLevelDeclarations(source);
  // A list per name: a getter and its setter are two declarations.
  final Map<String, List<_TopLevelDeclaration>> privateByName =
      <String, List<_TopLevelDeclaration>>{};
  for (final _TopLevelDeclaration declaration in declarations) {
    if (!declaration.isPrivate || declaration.generationInput) continue;
    for (final String name in declaration.names) {
      (privateByName[name] ??= <_TopLevelDeclaration>[]).add(declaration);
    }
  }
  if (privateByName.isEmpty) return '';

  final Set<_TopLevelDeclaration> carried =
      _reachedFrom(reaching, privateByName);
  if (carried.isEmpty) return '';

  // State the file's public declarations reach: copying it would leave them
  // reading an instance the lowered function never writes.
  for (final _TopLevelDeclaration declaration in declarations) {
    if (declaration.isPrivate || declaration.generationInput) continue;
    final List<String> shared = <String>[
      for (final _TopLevelDeclaration reached
          in _reachedFrom(declaration.text, privateByName))
        if (reached.mutableState && carried.contains(reached)) ...reached.names,
    ]..sort();
    if (shared.isEmpty) continue;
    throw StateError(
      'dartvel: the backend function in $relative uses ${shared.join(', ')}, '
      'which ${declaration.names.join(', ')} in the same file also uses. The '
      'function is lowered into a generated library and takes its private '
      'declarations with it, so the two would no longer share one '
      '${shared.length == 1 ? 'value' : 'set of values'}.\n'
      'Move ${shared.join(', ')} and what reads it into a library under lib/ '
      'that both import (for example lib/server/), or keep it used only by '
      'the backend function.',
    );
  }

  return <String>[
    for (final _TopLevelDeclaration declaration in declarations)
      if (carried.contains(declaration)) declaration.text,
  ].join('\n\n');
}

/// The private declarations [text] uses, and those they use in turn.
Set<_TopLevelDeclaration> _reachedFrom(
  String text,
  Map<String, List<_TopLevelDeclaration>> privateByName,
) {
  final Set<_TopLevelDeclaration> reached = <_TopLevelDeclaration>{};
  final List<String> pending = <String>[text];
  while (pending.isNotEmpty) {
    for (final String name in _privateNamesIn(pending.removeLast())) {
      for (final _TopLevelDeclaration declaration
          in privateByName[name] ?? const <_TopLevelDeclaration>[]) {
        if (reached.add(declaration)) pending.add(declaration.text);
      }
    }
  }
  return reached;
}

/// Every private identifier [text] names, member accesses (`a._b`) aside.
/// A name after `$` is kept: inside a string it is an interpolation, and a
/// `$` within an identifier is rare enough that carrying one declaration the
/// body does not need is the cheaper mistake.
Iterable<String> _privateNamesIn(String text) =>
    RegExp(r'(?<![A-Za-z0-9_.])_[A-Za-z0-9_]+')
        .allMatches(text)
        .map((RegExpMatch match) => match.group(0)!);

List<_TopLevelDeclaration> _topLevelDeclarations(String source) {
  final CompilationUnit unit;
  try {
    unit = parseString(content: source, throwIfDiagnostics: false).unit;
    // The analyzer runs out of stack on a source nested very deeply, and
    // that is an Error; such a file carries nothing rather than stopping the
    // generation here, and the compiler reports it as it always did.
    // ignore: avoid_catches_without_on_clauses
  } catch (_) {
    return const <_TopLevelDeclaration>[];
  }
  return <_TopLevelDeclaration>[
    for (final CompilationUnitMember member in unit.declarations)
      if (_declaredNames(member) case final List<String> names
          when names.isNotEmpty)
        _TopLevelDeclaration(
          text: source.substring(member.offset, member.end),
          names: names,
          generationInput: member.metadata.any(
            (Annotation annotation) => annotation.name.name.startsWith('DV'),
          ),
          mutableState: member is TopLevelVariableDeclaration &&
              !member.variables.isConst,
        ),
  ];
}

List<String> _declaredNames(CompilationUnitMember member) => switch (member) {
  TopLevelVariableDeclaration() => <String>[
    for (final VariableDeclaration variable in member.variables.variables)
      variable.name.lexeme,
  ],
  FunctionDeclaration() => <String>[member.name.lexeme],
  ClassDeclaration() => <String>[member.namePart.typeName.lexeme],
  EnumDeclaration() => <String>[member.namePart.typeName.lexeme],
  ExtensionTypeDeclaration() => <String>[member.namePart.typeName.lexeme],
  MixinDeclaration() => <String>[member.name.lexeme],
  ExtensionDeclaration() => <String>[?member.name?.lexeme],
  TypeAlias() => <String>[member.name.lexeme],
  _ => const <String>[],
};
