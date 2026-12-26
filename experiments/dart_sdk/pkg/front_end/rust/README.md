# `front_end` in Rust

**Not shipped** (see `experiments/README.md`). A file-by-file Rust port of
`pkg/front_end` (the CFE), starting with its constant evaluator:
`lib/src/kernel/constant_evaluator.dart` (6,899 lines),
`constant_collection_builders.dart` (439) and `constant_int_folder.dart`
(328). It is meant as a drop-in for `constants.transformLibraries`, the
step of `KernelTarget.runBuildTransformations` that turns every constant
expression of the libraries being compiled into a `ConstantExpression`:
kernel in, kernel out.

It builds on the kernel crate (`../../kernel/rust`: the AST, the binary
reader and writer, core types, the class hierarchy and `getStaticType`),
which it uses read-only. Each file under `src/` ports the Dart library at
the same path under `../lib` and names it in its first line;
`src/kernel/types.rs` is the one exception (see below).

## What is ported, and what declines

The port is a drop-in that is not complete yet. Where it answers, the
answer must be upstream's, byte for byte; everywhere else the whole run
**declines** and the caller keeps Dart's output (Rust may make an answer
faster, never different). Ported, for the VM target (`VmTarget`'s
constants backend, `environmentDefines` given, const functions off,
annotations evaluated):

- the transformer over every non-pattern node: const fields, const locals,
  annotations (libraries, classes, members, parameters, type parameters,
  imports, parts, typedefs, extensions, extension types), default values,
  switch case expressions, the inlining of const fields and locals, tear-offs,
  instantiations, `== null` rewritten to `EqualsNull`, redirecting factory
  invocations unwrapped, and the constructor coverage it records (in the
  order upstream records it);
- the evaluator: literals, symbols, type literals, const lists, sets and maps
  (with spreads, duplicate and primitive-equality checks), const records,
  const constructor invocation (field initializers, initializer lists, super
  and redirecting constructors, asserts, default values, type arguments),
  `int`/`double`/`bool`/`String` operators with the VM's 64-bit semantics
  (`constant_int_folder.rs`), `String.length`, string interpolation (with
  Dart's `double.toString`), `==`, `identical`, `!`, `&&`, `||`, `?:`, `is`,
  `as`, `let`, `bool/int/String.fromEnvironment` and `hasEnvironment`;
- canonicalization by upstream's `Constant.==`.

It declines on: any message upstream would report (the messages are not
ported yet, so every error path declines, keeping its upstream code for the
port of the diagnostics); patterns and switch expressions (upstream lowers
them in this transformer with `matching_cache.dart` and the exhaustiveness
checker); unevaluated constants; `RecordUse` and weak-reference / external-effect
pragmas; `dart.library.` environment keys; typedef tear-offs; const
extension type members (they run the member as a const function).

## Types

The evaluator asks the type system for `isSubtypeOf`, `norm`, extension type
erasure, substitution with fresh structural parameters and `DartType ==`.
`src/kernel/types.rs` (not a mirrored file) gathers those calls and
delegates every one to the kernel crate's port of the type algebra
(`kernel::src::types`, `kernel::src::norm`, `kernel::type_algebra`), which
its own oracle proves identical to upstream's.

## The oracle

`tests/const_eval_oracle.rs`. For every program of the corpus:

1. `oracle/capture.dart` compiles it with this checkout's front end (from
   source, on a Dart VM at the same version), with a `VmTarget` whose two
   hooks around constant evaluation write the component exactly as
   `transformLibraries` gets it (`.pre.dill`: the unevaluated constant
   expressions) and as it leaves it (`.inproc.dill`), and the list of
   libraries it converts (`.libs`).
2. `oracle/evaluate.dart` reads `.pre.dill` back and runs upstream's
   `transformLibraries` on it, writing the reference (`.post.dill`) and every
   message reported (`.post.diags`). It must equal `.inproc.dill` wherever
   nothing is reported (where something is, the in-process run also stores
   the problem in the library, which the read-back run cannot).
3. The port gets the same bytes and must write `.post.dill` byte for byte,
   or decline. Answering where upstream reports a message counts as a
   difference.

The corpus is upstream's constant-evaluation test suite (the data files of
`pkg/front_end/test/id_tests/constant_test.dart`, and every test case of
`pkg/front_end/testcases` whose path names `const`), plus the programs of
the kernel oracle's corpus (`../../kernel/rust/tests/kernel_corpus`).

```sh
DART=/path/to/dart-3.15.0-dev ORACLE_PACKAGES=/path/to/package_config.json \
CONST_EVAL_PLATFORM=/path/to/vm_platform.dill CONST_EVAL_WORK=/tmp/const-eval \
CONST_EVAL_SDK=/path/to/upstream/sdk cargo test -p front_end --test const_eval_oracle -- --nocapture
```

`CONST_EVAL_WORK/report.txt` lists every program's outcome and the
declines by reason.

### Results

Against **Dart 3.14.2** (Dartvel's shipped SDK, kernel format 141, the
same as the port's 3.15.0-dev; its front end from source, tag 3.14.2), 25
Dec 2026: 407 programs, **350 identical** byte for byte, **40 declined**,
**0 differ**; 17 that upstream cannot read back (below). 34 programs have
messages; the port declined on every one. The declines:

```
declined 5: not ported: an extension type member
declined 6: not ported: an invocation or property get that needs const functions or records
declined 2: upstream reports ConstConstructorRedirectionToNonConst: The constructor is not const.
declined 7: upstream reports ConstConstructorWithBody: A const constructor can't have a body.
declined 2: upstream reports ConstEvalCircularity: Constant expression depends on itself.
declined 2: upstream reports ConstEvalExternalConstructor: External constructors can't be evaluated in constant expressions.
declined 1: upstream reports ConstEvalExternalFactory: External factory constructors can't be evaluated in constant expressions.
declined 3: upstream reports ConstEvalFailedAssertion: This assertion failed.
declined 2: upstream reports ConstEvalInvalidMethodInvocation: The method '[]' can't be invoked in a constant expression.
declined 1: upstream reports ConstEvalInvalidPropertyGet: The property 'y' can't be accessed on a constant.
declined 3: upstream reports ConstEvalInvalidType: The constant does not have the expected type.
declined 2: upstream reports ConstEvalNegativeShift: Binary operator '<<' on '2' requires non-negative operand, but was '-1'.
declined 1: upstream reports ConstEvalZeroDivisor: Binary operator '~/' on '0' requires non-zero divisor, but divisor was '0'.
declined 1: upstream reports NotAConstantExpression: Not a constant expression.
declined 1: upstream reports NotConstantExpression: Non-constant list literal is not a constant expression.
declined 1: upstream reports NotConstantExpression: Non-redirecting const factory invocation is not a constant expression.
```

Every decline but the five extension type members is a message upstream
reports (the six "needs const functions or records" are invocations
upstream rejects with a message too); porting the messages is next.

The first 466 programs of the whole CFE test suite (`CONST_EVAL_ALL`, 4,012
test cases; the run was stopped there to free the shared build slot): 378
identical, 76 declined, 0 differ, 11 that upstream cannot read back.

Earlier, against 3.15.0-dev (24 Dec, before the type checks went through
the kernel's type algebra): 405 programs, 274 identical, 115 declined, 0
differ.

The run is a debug build, and the port is not wired into any pipeline, so
there is no speed claim yet.

## What cannot be fed yet: patterns, the platform, the Dartvel CLI

Upstream's binary format cannot hold a tree whose patterns are not yet
lowered (lowering happens in this very transformer): `BinaryPrinter` writes
a `ConstantPattern`'s types with `writeOptionalNode` and `BinaryBuilder`
reads them with `readDartType`; a `RelationalPattern`'s `Name` cannot be
written at all ("serialization of Names"); an `OrPattern`'s joint variables
are written as references before they are declared. Every program with a
pattern or a switch expression is therefore out of reach of a byte-based
oracle, and that includes **the VM platform** (`dart:core` and the rest use
patterns; `oracle/capture_platform.dart` gets as far as writing the
captured component and fails there) and **the Dartvel CLI** (same failure).
Feeding them needs an encoding of pre-lowering patterns that both the
oracle's writer and the kernel crate's reader accept; the pattern lowering
itself waits on that.
