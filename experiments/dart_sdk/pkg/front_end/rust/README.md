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
checker); unevaluated constants; extension types, `FutureOr`, type
parameters left in a type, and subtype tests outside interface types (the
type system, below); `RecordUse` and weak-reference / external-effect
pragmas; `dart.library.` environment keys; typedef tear-offs; non-const
records of constants; libraries before Dart 3.

## Types

The evaluator asks the type system for `isSubtypeOf`, `norm` and erasure.
That system is being ported separately (branch `agent/rust-cfe-types`,
which had nothing to offer when this was written), so `src/kernel/types.rs`
answers only where the answer is certain (interface types with interface
type arguments, `Null`, the top types; `norm` where it changes nothing
but `Never?`) and returns `None` otherwise, which declines. When the
type-system port lands, `types.rs` delegates to it and those declines go.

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

### Results (24 Dec 2026)

405 programs: **274 identical** byte for byte, **115 declined**, **0
differ**; 16 that upstream cannot read back (below). 34 programs have
messages; the port declined on every one. The declines, by reason:

```
declined 2: not ported: a non-const record literal in a constant context
declined 3: not ported: a record element of a constant collection
declined 17: not ported: a static type kernel's getStaticType does not compute
declined 6: not ported: a subtype test the type-system port has not reached
declined 3: not ported: an extension type member
declined 46: not ported: an invalid expression (an earlier error)
declined 5: not ported: an invalid initializer (an earlier error)
declined 3: not ported: an invocation or property get that needs const functions or records
declined 5: not ported: normalizing a type (norm.dart)
declined 3: not ported: the erasure of an extension type
declined 2: the kernel writer refused the result: Invalid argument(s)
declined 1: upstream reports ConstConstructorRedirectionToNonConst: The constructor is not const.
declined 6: upstream reports ConstConstructorWithBody: A const constructor can't have a body.
declined 2: upstream reports ConstEvalCircularity: Constant expression depends on itself.
declined 1: upstream reports ConstEvalExternalConstructor: External constructors can't be evaluated in constant expressions.
declined 2: upstream reports ConstEvalFailedAssertion: This assertion failed.
declined 2: upstream reports ConstEvalInvalidMethodInvocation: The method '[]' can't be invoked in a constant expression.
declined 2: upstream reports ConstEvalNegativeShift: Binary operator '<<' on '2' requires non-negative operand, but was '-1'.
declined 1: upstream reports ConstEvalZeroDivisor: Binary operator '~/' on '0' requires non-zero divisor, but divisor was '0'.
declined 1: upstream reports NotAConstantExpression: Not a constant expression.
declined 1: upstream reports NotConstantExpression: Non-constant list literal is not a constant expression.
declined 1: upstream reports NotConstantExpression: Non-redirecting const factory invocation is not a constant expression.
```

The 17 "getStaticType does not compute" declines are panics of the kernel
crate's partial `getStaticType` (a `Substitution.fromPairs` length check),
caught and turned into a decline. No speed claim yet: the run above is a
debug build, and the port is not wired into any pipeline.

Upstream's binary format cannot hold some pre-evaluation trees: a
`ConstantPattern` is written with `writeOptionalNode` for its types and read
back with `readDartType`, so a component with patterns that have not been
lowered (lowering happens in this very transformer) cannot be read back.
Those programs cannot be fed to either evaluator from bytes and are counted
apart.

The precompiled corpus of the kernel and TFA oracles (`vm_platform.dill`,
the `-aot` programs, the Dartvel CLI's `--aot` kernel) is already past
constant evaluation; its programs are fed from source instead (above). The
platform and the Dartvel CLI themselves are not in this corpus yet.
