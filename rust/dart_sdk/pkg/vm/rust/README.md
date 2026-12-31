# `vm` in Rust

A file-by-file Rust port of the AOT global type-flow analysis of this
package (`lib/transformations/type_flow/`, about 16,000 lines of Dart), to
become a drop-in stage of `gen_kernel --aot`: the Dart passes before it, the
Rust type flow (kernel in, kernel out), the Dart passes after it, stock
`gen_snapshot`. Same input, same output, byte for byte; the proof is
upstream's own tests and expectation files, unchanged.

It builds on the kernel crate (`../../kernel/rust`), whose binary reader and
writer are byte-identical to upstream's. Each file under `src/` ports the
Dart library at the same path under `../lib` and names it in its first line.

## The oracle

Upstream's `test/transformations/type_flow/summary_collector_test.dart`
compiles each program in `testcases/transformations/type_flow/summary_collector`,
prints the summary of every member of the main library (and of each local
function) and compares the text with the program's `.expect` file.

- `oracle/build_inputs.dart` (run on the installed Dart VM, this checkout's
  `pkg/front_end`, `pkg/kernel` and `pkg/vm` from source) builds this
  checkout's VM platform, compiles each testcase as the test does (VmTarget,
  the platform as SDK summary, the main library renamed `#lib`) and writes
  its `.dill`. It then runs the test's own `PrintSummaries`, copied from the
  test file at build time (everything above `class TestOptions`, minus the
  `package:test` and `common_test_utils.dart` imports, which it does not
  use), on the component in memory and on the `.dill` read back. Both must
  equal the `.expect` file: **12 of 12 do**, so the `.dill` carries
  everything the test's output depends on.
- `tests/summary_collector_test.rs` ports the test: its fakes
  (`FakeTypesBuilder`, `FakeEntryPointsListener`, `FakeSharedVariableBuilder`)
  and `PrintSummaries`, run on the Rust port over each `.dill`, compared byte
  for byte with the unchanged `.expect` file.

```sh
DART=/path/to/dart cargo test -p vm --test summary_collector_test -- --nocapture
```

Inputs go to `target/tfa_oracle` (or `TFA_ORACLE`); the test builds them
when they are missing. Each run writes the port's text to
`<name>.rust.txt` beside the `.dill`.

## The metadata oracle

The type-flow stage writes its results as kernel metadata, so the kernel
writer has to write metadata exactly as upstream does.
`oracle/metadata_roundtrip.dart` reads each `.dill` with
`BinaryBuilderWithMetadata` into a component holding every repository
`gen_kernel --aot` can leave (call-site attributes, direct call, inferred
type, inferred argument and return types, unreachable, procedure
attributes, table selectors, closure ids, unboxing info, obfuscation
prohibitions, loading units, in that order) and writes it with
`BinaryPrinter`; `src/bin/metadata_roundtrip.rs` does the same with the
port. `tests/metadata_roundtrip_oracle.rs` compares them byte for byte.
Upstream's output is identical to its `--aot` input, so the port has to
reproduce what `gen_kernel` wrote, payloads and mappings included.

```sh
DART=/path/to/dart-3.15.0-dev ORACLE_PACKAGES=/path/to/package_config.json \
  KERNEL_CORPUS=/path/to/corpus cargo test -p vm --test metadata_roundtrip_oracle -- --nocapture
```

`ORACLE_PACKAGES` resolves `kernel`, `vm`, `front_end` and their
dependencies to this checkout's upstream sources (on branch
`feat/rust-stack-experiments`).

## The transformer oracle

The transformer port (`src/transformations/type_flow/transformer.rs`) is
checked against upstream's type-flow stage of `gen_kernel --aot` step by
step, before the analysis port runs: `tool/ci/tfa_transformer_oracle.dart`
(Dart, in the repository's `tool/ci`, run with this checkout's packages)
runs upstream's `transformComponent` body one step at a time and writes,
per component, `input.dill` (what TFA is given), `c0.dill` (after
`CleanupAnnotations` and `MoveFieldInitializers`), `analysis.dill` (c0 with
upstream's analysis results in the metadata repository
`dartvel.tfa.analysis`, the nodes they are about named by keys carried in
their file offsets), `c1.dill` (after the tree shaker), `final.dill` and
`stock.dill` (upstream's untouched `transformComponent`; the tool fails
unless the two are identical, which proves the steps are upstream's stage).
Each file comes from its own run: writing a component in the middle of the
stage disturbs what follows (a class hierarchy error on the next step).

`tests/transformer_oracle.rs` (`TFA_TRANSFORMER_ORACLE`, the directory of
those per-component directories) runs `src/bin/tfa_transformer.rs` on them:

| Step | Port | Must equal |
|---|---|---|
| keys | read `analysis.dill` with `AnalysisDumpRepository`, build `DumpedAnalysisResults` (every result, `VarId`s resolved from the keys), put the offsets back, drop the dump | `c0.dill` |
| c0 | `CleanupAnnotations`, `MoveFieldInitializers` on `input.dill` | `c0.dill` |
| c1 | the tree shaker (`tree_shaker.rs`), fed upstream's analysis results from `analysis.dill`, keys put back | `c1.dill` |
| stage-c1 | the port alone on `input.dill` (`stage.rs`): `CleanupAnnotations`, RTA, `MoveFieldInitializers`, the analysis on the port's own roots, its results handed to the tree shaker through `analysis_export.rs`, keys put back | `c1.dill` |
| stage | all of `transformComponent` on the port alone (`stage.rs`): step c1 as above, then step final: `TFADevirtualization`, `TableSelectorAssigner`, `SignatureShaker`, `UnboxingInfoManager`, `AnnotateKernel`, the metadata in upstream's repository order | `stock.dill` (upstream's untouched stage), or a decline |

Results (25 Dec 2026), upstream = **Dart 3.14.2**, the Dart Dartvel ships
(`~/src/dart-sdk-3.14.2`, its `pkg/vm` run from source on the 3.14.2 VM;
inputs compiled with 3.14.2's own `gen_kernel` and platform):

| Components | steps == stock (upstream) | keys identical | c0 identical | c1 identical |
|---|---|---|---|---|
| hello, json_roundtrip, language, http_handler (gen_kernel's passes before TFA applied) | 4/4 | **4/4** | **4/4** | **4/4** |
| the Dartvel CLI (plain kernel of `packages/dartvel_cli/bin/dartvel.dart`; 484,914 keyed nodes) | 1/1 | **1/1** | **1/1** | **1/1** |
| pkg/vm's TFA transformer testcases (every one with no `.options`, compiled and run as `transformer_test.dart` does) | 96/96 | **96/96** | **96/96** | **96/96** |

The same port also matched the 3.15.0-dev checkout it was written against
(4 corpus, the CLI, 44 testcases: 49/49 on both steps). Up to c0 the two
versions' `transformer.dart` is the same; after it 3.15 adds record gets
and local-function reachability, which 3.14.2's analysis does not answer
(the dump then says every local function is used, which is what 3.14.2's
tree shaker assumes).

First runs: c0 0/4 (a clone of a moved initializer kept its offsets;
`CloneVisitorNotMembers` gives a clone made outside any file none), then
43/48 (the port kept metadata the testcase kernels carry, which upstream's
reader drops when no repository is registered).

Step c1 (25 Dec 2026): the tree shaker matched on its first run, 101 of
101 (c1 differs from c0 in all of them: the shaker drops about 30% of each
component). Two deliberate mutations each fail the oracle: dropping the
`unsafeCast` a folded conditional needs when its type changes (0 of 96
testcases identical), and keeping the default values of unreachable
members' parameters (0 of 96 too). On the
Dartvel CLI (484,914 keyed nodes) the debug build takes 36 s and peaks at
1.3 GB, about half of it the copy of the component `getStaticType` reads.
The `c1.dill` files are regenerated with `run <input.dill> <dir> c1`
(`--testcase` for the testcases); the test reads `.dill` or `.dill.gz` and
gives each step a time limit (`TFA_ORACLE_TIMEOUT`, default 900 s), and
`TFA_ORACLE_ONLY=<substring>` runs a subset.

Step stage-c1 (29 Dec 2026): the whole stage up to the tree shaker with
nothing from upstream but the input, 101 of 101 identical to upstream Dart
3.14.2 (the Dartvel CLI included). `analysis_export.rs` keys the nodes the
analysis has results for and writes what the tree shaker asks into the
same `AnalysisDump` the oracle reads from `analysis.dill`, so the shaker
runs unchanged; a constant the analysis made that the component lacks (a
literal's value) is added to the constant table, and anything the dump
cannot say makes the stage decline. The summary collector now keeps the
constants of the annotations it visits (upstream's `UsedFieldsCollector`
marks their fields as referenced from native code). First run: 0 of 2 (a
string the analysis made was not in the table). A deliberate mutation
fails it: with RTA's classes not given to the analysis, 0 of 2 (hello,
tc-hello) are identical. `TFA_STAGE=off` skips the step.

Step final (29 Dec 2026): the whole stage on the port alone, from
`input.dill` to upstream's untouched `transformComponent` output
(`stock.dill`), byte-identical on **101 of 101** (the Dartvel CLI's 46.9 MB
kernel included), none declined. Everything step final asks the analysis
goes through the same dump: `analysis_export.rs` adds `specializeTypeCone`
for every class it names and the unboxing facts of every member, and
`adjustFunctionParameters` re-reads them by parameter name when the
signature shaker moves parameters. The type questions are asked of the
component as the analysis saw it (upstream never updates its hierarchy
after the tree shaker), and an interface target the tree shaker removed
is still answered from it, as upstream still holds the node. The metadata
is attached at the end: the writer reports the binary position of every
node (`metadataNodes`), and the repositories go in upstream's order.
First runs: hello declined (a member the shaker removed), then wrote
constructors' return types (upstream annotates procedures only), then
differed only in the flags of the variables hoisted arguments get
(`SyntheticVariable` is synthesized); the full run then showed 99 of 101,
the two others an interface target missing from the table selectors and
an extension type taken for a subtype of its erasure (the type
environment's approximation; the proven `Types.isSubtypeOf` is used now),
and last a record cone keyed by its class node. Two deliberate mutations
fail it (see the PR). `TFA_FINAL=off` skips the step; `stock.dill` comes
from `run <input.dill> <dir> stock`.

Real builds (29 Dec 2026): the stage's input from the dartvel.dev server's
build (`DARTVEL_TFA_KEEP` in the driver) differed from upstream in two
places the corpus never reached. The tree shaker removed an import before
a deferred one and left `LoadLibrary` naming the import before its own
(the port holds an import's place in the list where upstream holds the
import), and the signature shaker decided whether to transform a member
on its own parameters, where upstream looks at every parameter of the
selector the member shares (a member transformed with nothing to change
still has its summary emptied, so its parameters lose their unchecked
mark). Both are fixed; the site's input and the two programs in
`oracle/programs/` that do the same in a few lines joined the corpus, and
each of the three differs without its fix. A program there enters the corpus as
`compile <main.dart> <vm_platform_product.dill> <plain.dill>`, `prepare
<plain.dill> <input.dill>` and `run <input.dill> <dir> all`.
The oracle then: **104 of 104** identical at every step (keys, c0, c1,
stage-c1 and the whole stage), none declined.

The CLI's input is its plain kernel as it stands: `prepare`'s mixin
deduplication leaves references to removed nodes that a file cannot hold,
so its output does not read back; the corpus components read back fine.

## The analysis oracle

The analysis port (`analysis.rs`, with `Summary.apply` and the summaries it
runs) is checked against upstream's `TypeFlowAnalysis` on the transformer
oracle's inputs. `oracle/analysis_dump.dart`, run with an upstream's
packages on that upstream's VM, takes an `input.dill`, runs the stage up to
the end of the analysis as `transformComponent` does (`CleanupAnnotations`,
RTA, `MoveFieldInitializers`, the analysis with `main` and RTA's classes as
roots) and writes `c0.dill`, `roots.txt` (the roots in order),
`analysis.txt` (every answer the transformer can ask for, one fact per line,
sorted) and `upstream.txt` (its Dart version). `tests/analysis_oracle.rs`
(`TFA_ANALYSIS_ORACLE`, the directory of those per-input directories) runs
the port on the same `c0.dill` and prints the same lines.

The roots are the port's own (since 29 Dec): the test reads the same
`input.dill` (`TFA_TRANSFORMER_ORACLE`, default
`~/.cache/tfa-transformer-oracle-3142`), runs the port's
`CleanupAnnotations`, RTA (`rta.rs`) and `MoveFieldInitializers` on it
(the result must equal `c0.dill` byte for byte), then the entry-point
visitor of `native_code.rs` on `c0.dill`, and prints the roots as
`analysis_dump.dart` does: they must equal `roots.txt` line for line, and
the analysis runs on them (and on every member the pragmas mark
dynamically overridden). `TFA_ROOTS=upstream` replays `roots.txt` instead,
to tell a difference in the roots from one in the analysis.

The files mirror this checkout (3.15.0-dev). Dartvel ships Dart 3.14.2,
whose analysis differs: records carry no field types, a recursive
invocation takes a known result or its static type (3.15 starts it empty),
a local function's variable holds one closure made at its declaration, a
changed result invalidates its dependents before saturation, the
dependency of a call is recorded before the call runs, and its summaries
simplify less. `Env.upstream` (`Upstream`) picks which one the port
answers as; the test takes it from `upstream.txt`.

Results (29 Dec 2026):

| Upstream | Inputs | Identical |
|---|---|---|
| 3.14.2 (what Dartvel ships) | the transformer oracle's 101: 4 corpus programs, the Dartvel CLI's `--aot` kernel (325,571 facts), the 96 runnable testcases | **101/101** |
| 3.15.0-dev (this checkout) | 13: the 4 corpus programs, the Dartvel CLI, 8 testcases | **13/13** |

Before the 3.14.2 side existed, the port answered as 3.15 on every input and
0 of the first 50 3.14.2 inputs were identical (about 350 lines each way),
so the oracle tells the two apart.

The first runs differed in a handful of lines each: a local function's
call took the static result type of the function, not of the call method
`createCallMethod` makes (whose return type has fresh type parameters), and
an extension type implementing only extension types counted as non-nullable
(kernel `inherentNullability` looks through them).

## The types oracle

Upstream's `test/transformations/type_flow/types_test.dart` calls
`types.dart` directly (union, intersection, `fromStaticType`, equality and
hash codes), so its oracle runs the test itself:

- `oracle/build_types_inputs.dart` copies the test unchanged except for its
  `package:test` import, which it points at `oracle/types_test_shim.dart`
  (`test`, `expect`, `equals`, `isTrue`, `isFalse`). That `expect` prints
  `<ok|FAIL> | <test> | <reason> | <actual> | <expected>` instead of
  stopping. Upstream prints 446 lines, all `ok`.
- `tests/types_test.rs` (`upstream_types_test`) is the same test, statement
  for statement, run on the port through the same shim. The 446 lines must
  be identical. Upstream builds the test's classes in memory; here they are
  the classes with the same names and libraries in `types.dill`: the mock
  SDK the test uses, its `library dummy:` classes, and its parentless C1
  and C2<E>, which print as bare names.
- `oracle/types_lattice.dart` widens the coverage. It sets up eleven classes
  whose ids are not in declaration order, three record shapes and a pool of
  66 types: empty, any, nullable, concrete, concrete with constant
  attributes, with type arguments and as records, cones, wide cones, sets,
  records nested to the depth limit, runtime and unknown types. It then
  writes every `union`, `intersection`, `==`, `specialize`,
  `hasEmptySpecialization`, `isSubtypeOf`, `nullable`, hash code and
  chained union/intersection that upstream's `types.dart` gives: 51,005
  lines. `lattice_cases` replays them on the port.

```sh
DART=/path/to/dart cargo test -p vm --test types_test -- --nocapture
```

`DART` has to compile this checkout's `pkg/front_end`, so it needs Dart
3.15.0-dev; 3.13 stable fails. Four deliberate mutations of the port (the
wide-cone approximation, attribute identity, a hash seed, record depth)
each fail `lattice_cases`, and one in `union` fails both tests.

## Pass count

| Test | Testcases | Identical |
|---|---|---|
| `summary_collector_test` | 12 | **12** |
| `types_test`, upstream's expectations | 446 lines | **446** |
| `types_test`, generated lattice | 51,005 lines | **51,005** |

The directory holds 13 `.expect` files: `class_generics.dart.expect` has no
`.dart` beside it, so upstream's test never runs it (it prints statements,
`_Instantiate`, that this checkout's summary.dart no longer has).

On a stub (first commit) the oracle passed 0 of 12.

## What is ported

| Dart (`../lib/...`) | Rust (`src/...`) | Extent |
|---|---|---|
| `transformations/type_flow/types.dart` | same path `.rs` | the lattice: types, equality (attribute identity as upstream), hash codes, text, `union`, `intersection`, `specialize`, `hasEmptySpecialization`, `isSubtypeOf`, `fromStaticType`, constant/closure/record types; not `isSubtypeOfRuntimeType`, `RuntimeType.representedType`, `Closure.createCallMethod` |
| `transformations/type_flow/calls.dart` | same | selectors, `Args` |
| `transformations/type_flow/summary.dart` | same | statements (in an arena, by index; nodes and shared variables by identity; what the analysis records in cells on them), text, `Summary`; `simplify` is beside the normalizer, `apply` in analysis.rs; `adjustFunctionParameters` on the dumped results (`analysis_dump.rs`) |
| `transformations/type_flow/summary_collector.dart` | same | `SummaryCollector`, `_SummaryNormalizer`, `_VariablesInfoCollector`, `RuntimeTypeTranslatorImpl`, `ConstantAllocationCollector`; native procedures (`handleNativeProcedure`), field guards, the side tables the transformer reads; not the protobuf handler, `UsedFieldsCollector` |
| `transformations/type_flow/analysis.dart` | same | the whole file: invocations, the invocations cache and selector approximations, field values, shared variables, dynamic target sets, the class hierarchy cache, the work list, `TypeFlowAnalysis` and its queries; with `Summary.apply` and types.dart's `isSubtypeOfRuntimeType`. Proven by the analysis oracle (below) |
| `transformations/type_flow/transformer.dart` | same | `CleanupAnnotations`, `MoveFieldInitializers` (with the offsets and fresh variables `CloneVisitorNotMembers` gives a clone); the tree shaker in `tree_shaker.rs` (`TreeShaker`, `FieldMorpher`, both passes, the type and constant visitors, `_ConstantTreeShaker`, with `FinalizableTypes` of finalizable_types.dart); `TFADevirtualization` (with devirtualization.dart's `Devirtualization`) and `AnnotateKernel` in `annotate_kernel.rs`, with metadata/closure_id.dart's `_ClosureIndexer` |
| `transformations/type_flow/rta.dart` | same | `RapidTypeAnalysis` whole (class infos, dispatch targets, the member and constant visitors, the work list), its classes in upstream's insertion order |
| `transformations/type_flow/native_code.dart` | same | `PragmaEntryPointsVisitor` (as the list of listener calls it makes, in order), `NativeCodeOracle`, `UsedFieldsCollector`; declines (`Err`) where upstream throws, and when a declaration carries `@RecordUse` (record_use.dart) |
| `modular/transformations/pragma.dart` | same | `ConstantPragmaAnnotationParser` for `VmTarget` |
| `modular/transformations/call_site_annotator.dart` | same | `AnnotateWithStaticTypes` over the whole component; the marks come back by node, for the caller to put at the nodes' metadata positions |
| `transformations/obfuscation_prohibitions_annotator.dart` | same | whole, without `--keep-class-names-implementing` (declined by the caller) |
| `transformations/deferred_loading.dart`, `dominators.dart` | same paths | whole: the loading units, Lengauer and Tarjan's dominators without recursion |
| `transformations/type_flow/signature_shaking.dart` | same | whole: `_Collect`, `_resolveUseDependencies`, `_Transform` (parameters moved, removed or made positional, arguments hoisted into lets and local initializers) |
| `transformations/type_flow/table_selector_assigner.dart` | same | whole |
| `transformations/type_flow/unboxing_info.dart` | same | whole; the type questions it asks the analysis are answered by `analysis_export.rs` while the analysis is alive |
| `transformations/type_flow/utils.dart` | same | `mayHaveSideEffects`, `mayHaveOrSeeSideEffects`, `UnionFind` |
| (not a port) | `analysis_results.rs`, `analysis_dump.rs`, `keys.rs` | the interface the analysis and transformer ports share (`AnalysisResults`, `NodeKey`), upstream's results read from the dump, key carriers and whole-component walks |
| `modular/target/vm.dart` | same | `VmTarget`'s concrete classes |
| `metadata/*.dart` (the nine VM repositories), `modular/metadata/call_site_attributes.dart` | same paths | each payload's `writeToBinary` and `readFromBinary`; `src/metadata/mod.rs` holds the shared `Repository` |

In the kernel crate (new modules; the binary reader and writer are not
touched): `reference_index.rs` (what `Reference.node` and parents give
upstream), `visitor.rs` (`visitChildren` order), `visitor_mut.rs` (the same children by mutable reference, for transformers), `core_types.rs`,
`type_algebra.rs` (`Substitution`), `class_hierarchy.rs` (closed-world
generic supertypes, dispatch targets, interface members, subtypes),
`type_environment.rs` (subtyping, `getStaticType`, `getterType`),
`src/printer.rs` (`AstPrinter` with `astTextStrategyForTesting`). Each is
ported as far as the summaries need; the parts not yet exercised by an
oracle (subtyping of function and record types, `nnbdTopMergeSupertype` for
differing instantiations, printing of expressions the summaries do not
print) are approximations or panics, and say so.

## What is next

1. Carried (29 Dec 2026), off by default (`DARTVEL_TFA=rust`): the stage runs
   in the CLI's Linux server compile through the Dart driver in `rust/dartvel_tfa/driver` (upstream's
   gen_kernel of 3.14.2 with only the stage swapped), with gen_kernel as the
   fallback on any decline (`rust/README.md`, "The type-flow stage").
2. The passes around the stage, so a build needs no Dart for them: mixin
   deduplication, unreachable code elimination with the VM constant
   evaluator (the large one; the CFE's evaluator is under way in
   `experiments/dart_sdk/pkg/front_end/rust`), the call-site annotator,
   the obfuscation prohibitions and deferred loading.
3. The stage's own cost, before it can be on by default: on the
   dartvel.dev site it takes 23 s where upstream's takes 18 s (53 s and 24 s
   on crm-dv), and the round trip through bytes adds 4 to 7 s and makes the
   kernel differ in layout and two call-site attributes (`rust/README.md`,
   "The type-flow stage").
