# The `.dv` language

`.dv` is Dart with a few things added that Dart does not have yet: optional
semicolons, data classes, union types (tagged and plain) and a safe cast.
Every `.dv` file turns into a plain, readable `.dart` file beside it, so the
analyzer, the compilers, Flutter and pub only ever see Dart.

- Every Dart file is already a `.dv` file. Rename `user.dart` to `user.dv`
  and nothing changes: it turns back into the same Dart, byte for byte.
- Each addition is something Dart refuses today, so it can never change the
  meaning of Dart code.
- If Dart ships one of these, `.dv` follows Dart.
- You can leave any time: `dartvel dv to-dart` replaces every `.dv` file with
  the Dart it stands for.

The design and the reasons are in
[the proposal](../proposals/2026-11-17-dv-language.md). The compiler is
`packages/dartvel_cli/lib/src/dv/`.

## What it adds

### Optional semicolons

A semicolon at the end of a line can be left out. The rules (Go's, adapted to
Dart) are in [semicolons.md](semicolons.md); they round-trip 3,407 of the
3,408 files in `packages/` and 99.98% of 9,941 files from the Dart SDK,
Flutter and Dartvel byte for byte.

```dart
void main() {
  final names = ['Ada', 'Grace']
  print(names.join(', '))
}
```

### Data classes

```dart
data class User(String name, int age, {String? email})
```

A `data class` lists its fields in its header. It becomes a `final class`
with a primary constructor (`final class const User(final String name, ...)`)
and gets `==`, `hashCode`, `toString` and `copyWith`. Fields are final; the
class may have a body with more members. `copyWith(email: null)` really sets
`null`. Equality compares each field with `==`, as records do.

### Tagged unions

```dart
typedef Shape = Circle(double radius) | Square(double side) | Dot
```

or, with members shared by every case:

```dart
sealed class Result<T> {
  case Ok<T>(T value)
  case Err(String message)

  bool get isOk => this is Ok<T>
}
```

Both become a `sealed class` and one `final class` per case, each a data
class. Dart's `switch` then checks them exhaustively, with no new syntax:

```dart
double area(Shape shape) => switch (shape) {
  Circle(:final radius) => pi * radius * radius,
  Square(:final side) => side * side,
  Dot() => 0,
}
```

A case that declares a type parameter of the base (`Ok<T>`) extends
`Result<T>`; one that does not extends `Result<Never>`. A bare name among
cases (`Dot`) is a case with no fields. The base may not declare a
constructor.

### Union types

```dart
typedef Id = int | String
typedef Json = Map<String, Object?> | List<Object?> | String | num | bool | Null
```

A union type becomes an alias of its members' common supertype (`Object`,
`Object?` when a member can be null, `num` for numbers only), with the
members in its documentation. On top of that:

- `x is Id` checks every member: `(x is int || x is String)`.
- After lowering, a checker resolves the Dart and holds every argument,
  typed variable, assignment, return and list element whose type is a union
  to its members: `take(1.5)` where `take(Id id)` is an error at the `.dv`
  line, "a `double` is not one of `int | String`".
- A `switch` over a union must handle every member. When it does, the
  generated Dart gets the `_ => throw StateError(...)` arm Dart needs; when it
  does not, the error names the missing members.

Dart code that calls into a `.dv` library sees `Object` and gets no check:
that is the cost of turning unions into plain Dart. Union types are named
(declared with `typedef`); a union written inline in a parameter is not
supported yet, and neither is a generic union.

### Safe cast `as?`

```dart
final port = settings['port'] as? int
```

`as?` gives `null` instead of throwing when the value is not of the type:
`(switch (settings['port']) { int dvValue => dvValue, _ => null })`.

### Importing `.dv` files

A `.dv` file imports Dart files as usual, and may import another `.dv` file by
its `.dv` name (`import 'people.dv'`), which becomes the `.dart` name. Dart
files import a `.dv` library through its generated `.dart` file.

## How it fits in a project

- `lib/src/user.dv` turns into `lib/src/user.dart`, beside it, starting with
  `// Generated from user.dv by dartvel. Do not edit.` Commit both, like any
  generated file, so a clone builds with the stock tools.
- A hand-written `.dart` file with the same name as a `.dv` file is an error;
  it is never overwritten. A generated file whose `.dv` file was deleted is
  removed.
- `dartvel build`, `dartvel dev` and `dartvel routes` turn `.dv` files into
  Dart before anything else, with no `build_runner`: a page, a data model or
  a backend function can be a `.dv` file. `dartvel dev` reloads the app when
  a `.dv` file changes anywhere under `lib/`.
- Each generated file has a source map (Source Map v3) in
  `.dart_tool/dartvel/dv/`, from every position in the Dart back to the
  `.dv` position that produced it. Code the compiler wrote maps to the
  declaration it came from.
- A project with no `.dv` file is untouched: nothing is written.

## Commands

| Command | What it does |
|---|---|
| `dartvel create --dv` | A new project whose pages, backend functions and `main` are `.dv` files. |
| `dartvel dv build` | Write the `.dart` file for every `.dv` file. |
| `dartvel dv analyze` | `dart analyze`, with errors in generated files shown at their `.dv` lines. |
| `dartvel dv to-dart` | Leave `.dv`: replace every `.dv` file with its Dart. |
| `dartvel dv lsp` | The language server editors talk to. |

## Editors

The VS Code extension is in [`tool/dv_vscode/`](../../tool/dv_vscode/):
highlighting, and through `dartvel dv lsp` errors at `.dv` lines, hover, go
to definition, find references, completion, signature help and highlights.
The language server wraps Dart's own analysis server: it lowers each open
`.dv` file in memory, hands the Dart to the analysis server as an unsaved
file, and moves every position through the source map both ways.

Not mapped yet: rename, code actions, formatting, document symbols and
semantic highlighting. Debugging stops at the generated Dart lines.

## What is not built yet

From the proposal: parameter destructuring, the pipe `|>`, `when`/`if` as
expressions, `derives`, function clauses, inline and generic union types, a
`.dv` formatter, and publishing (`dartvel publish` leaving the `.dv` files
out). The native layer of `NEW_SPEC.md` (`struct`, ownership, `nogc` and the
rest) is a separate, later piece.
