# Rust that ships in the `dartvel` CLI

Ports of the Dart SDK to Rust that a released Dartvel build uses. Today that
is one thing by default: the syntax check `dartvel build` and `dartvel doctor`
run before anything is generated. Since 29 December 2026 the Linux CLI also
carries the type-flow stage of the server compile (`gen_kernel --aot`'s
global type-flow analysis and the transformations that use it), off by
default and on with `DARTVEL_TFA=rust` ("The type-flow stage" below).

The engine ports still have no job in shipped Dartvel (they need an engine
Dartvel does not build), and `Uri.parse` matches Dart but is no faster
natively and 3.7-4.9 times slower across FFI. `ROADMAP.md`, "Shipping check
for 3.50.12", has the evidence and the numbers.

| Crate | What it is | Lines |
|---|---|---|
| `fe_analyzer_shared/` | Port of `pkg/_fe_analyzer_shared`: the scanner and the parser | about 36,000 |
| `analyzer/` | Port of `pkg/analyzer`, only what `parseString` runs: the AST, the `AstBuilder`, the diagnostics | about 65,000 (47,000 generated) |
| `dartvel_syntax/` | Ours: the helper program the CLI runs, and its tests | about 300 |
| `dartvel_aot/` | Ours: a whole-program Dart compiler on top of the ported parser, with tree shaking (closed-world reachability, rapid type analysis) and a C back end; see `dartvel_aot/README.md` | about 3,000 |
| `dart_sdk/pkg/kernel/rust` | Port of `pkg/kernel`: the AST, the binary reader and writer (byte-identical to upstream's), the text printer, the class hierarchy, the type environment and type algebra | about 23,000 |
| `dart_sdk/pkg/vm/rust` | Port of `pkg/vm`'s type-flow stage: RTA, the entry points, the summaries, the analysis, the tree shaker, devirtualization, signature shaking, unboxing, table selectors, `AnnotateKernel`, and the VM metadata repositories | about 18,500 |
| `dart_sdk/sdk/lib/core/rust` | Parts of `dart:core` the kernel crate needs (`Uri`) | about 2,400 |
| `dartvel_tfa/` | Ours: the type-flow stage as a library (`dartvel_tfa_stage`), and `driver/`, gen_kernel with that stage in Rust | about 150 Rust, 250 Dart beside upstream's two files |

No crate depends on anything outside this folder, and all but
`dartvel_tfa` forbid `unsafe` code; `dartvel_tfa/src/lib.rs` is the one
file with it, the pointers of its C interface. `dartvel_aot` is not in the
CLI yet: it is the first increment of compiling Dart without the VM
runtime, and it needs a C compiler (`$CC` or `cc`) at build time.

## Where the ports come from

- Upstream: `dart-lang/sdk` at commit `ceea75dd2b82` (Dart 3.15.0-dev,
  `analyzer` 14.7.0-dev, `_fe_analyzer_shared` 110.0.0). BSD-3-Clause; its
  licence is `LICENSE.dart-sdk`.
- Ported in: branch `feat/rust-stack-experiments` of this repository (pull
  request #180), where each Rust file sits beside the Dart file it ports
  under `experiments/dart_sdk/pkg/<package>/rust`. Copied from commit
  `6c0b612480cc7be491cc6f00c416a8f5afe878e6` of that branch.
- Each ported file names the Dart library it ports in its first line and
  keeps that library's structure and names, upstream's short ones included,
  so it can be read against the Dart line by line. A file that is not a
  port says so in its first line.

- The type-flow stage and what it stands on (`dart_sdk/pkg/kernel/rust`,
  `dart_sdk/pkg/vm/rust`, `dart_sdk/sdk/lib/core/rust`) follow
  `dart-lang/sdk` at tag 3.14.2, the Dart in the Flutter Dartvel ships (and
  the 3.15.0-dev commit above where the two agree; `Upstream` in the vm crate
  picks). They were ported under `experiments/dart_sdk` and moved here on
  29 Dec 2026, with their tests, once the stage had a call site. Licence:
  `dart_sdk/LICENSE` and `dart_sdk/PATENT_GRANT`.

What was left on the branch, because nothing shipped uses it yet: the
visitors, `toSource`'s callers, `NodeLocator2`, the element model, the
resolver and type analysis of `analyzer`; the dump programs; and the oracle
tests. `analyzer/src/lib.rs` lists exactly the modules taken.

## What the ports are proven to do

On the branch, the Dart code being ported stays in the checkout as the
oracle, and three tests compare the two byte for byte:

| Oracle | Compares | Corpus | Result |
|---|---|---|---|
| `scanner_oracle` | every token (type, offset, lexeme, error) | the scanner's own test inputs, `_fe_analyzer_shared/lib`, `analyzer/lib`: 1,178 files | identical |
| `parser_oracle` | every parser event with its arguments, errors included | the two `lib` folders and `tests/language`: 5,152 files | identical |
| `ast_oracle` | the tree `parseString` builds and every diagnostic (code, offset, length, message, correction) | the analyzer's AST and recovery test inputs, the two `lib` folders, `tests/language` | identical |

`tests/language` is the Dart language's own test suite, including its
files of deliberate syntax errors. So the parser is a port of the whole
language's syntax as of that commit, not of a subset.

Those oracles need the SDK fork and stay with it. What runs here, in this
repository, on every change (`.github/workflows/rust-check.yml`):

- `cargo test` in this folder: the ported unit tests, the helper's own
  tests, 40,000 seeded mutations and every prefix of two sources that use
  most of the language's syntax (none may escape as a panic), and nesting
  20,000 deep in fourteen shapes through the helper program.
- `packages/dartvel_cli/test/syntax_differential_test.dart`: the helper
  against `package:analyzer` over every Dart file in this repository, over
  malformed files, over 3,000 seeded mutations of repository files and over
  nesting up to 400,000 deep. For every file the helper calls clean the
  analyzer must report nothing, and for every file it flags the diagnostics
  must be the analyzer's exactly.

## What the port does not cover, and what the CLI does about it

- **Dart newer than the port.** The port knows the syntax of its upstream
  commit. Syntax added later would be flagged by it.
- **Panics.** Where upstream throws, the port panics, in about 2,400
  places; a slip in the port would look the same.
- **Stack.** The parser is recursive. Upstream stops at 500 nested
  expressions or statements with a `stack_overflow` diagnostic, and the port
  does the same, but other shapes (type arguments, conditionals, prefix
  operators) recurse without that guard. The Dart VM turns running out of
  stack into an error the analyzer survives; a Rust process just dies.
- **Time on hostile nesting.** Some shapes make upstream's parser search
  in time that grows faster than the file: type arguments nested 5,000
  deep take the helper 3.5 s, 50,000 deep more than two minutes. Dart stops
  on those at about 3,000 levels, when its stack runs out; this parser has
  a larger stack and keeps going. The stall timeout below bounds what it
  costs. Every other shape measured, at 50,000 deep, took under 7 s.
- **Encodings.** Dart decides what a byte order mark or a byte sequence
  that is not UTF-8 means.

So the CLI never takes the helper's word that a file is wrong:

1. The helper answers each file `clean`, `flagged` or `deferred`. It defers
   a file that is not plain UTF-8, is larger than 16 MiB, made the parser
   panic, or parsed into a tree more than 500 nodes deep.
2. A `clean` file is done. **Every other file is parsed by
   `package:analyzer`**, and only what the analyzer reports is shown. A
   helper that dies, or answers nothing for 10 seconds, is killed: its
   answers so far stand, the file it was on goes to Dart, and it is started
   again after that file, up to three times. The first run parses several
   files at once, so the file it died on can be later than the first one it
   had not answered; every run after a death passes `--jobs 1`, so from then
   on the file after its last answer is the one it died on. A helper that breaks its
   protocol is not believed about anything in that run.
3. The helper is a separate process, so nothing it does can take the CLI
   down.

The cost of a gap in the port is therefore time, never a wrong verdict. The
one way the helper's answer is final is `clean`, which is the direction the
differential test checks on every file it has.

## How it ships

The CLI is released as one file (npm, the GitHub release binaries, Homebrew)
built by `dart build cli`, which cannot attach a second program. Three ways
to carry the helper were considered:

| | One file | Survives a parser crash | `dart pub global activate` |
|---|---|---|---|
| A dynamic library loaded over FFI (a native asset, as `dartvel_shelf` does for applications) | no: a `lib/` folder beside the binary, so the npm launcher, the tap and the release would all change | no: a panic can be caught, a stack overflow kills the CLI | only with `cargo` on the developer's machine |
| A second download on first use | yes | yes | yes, but a tool that fetches a program at run time, offline failures, and a second thing to sign |
| **The helper inside the executable** | yes | yes | falls back to Dart |

The third is what is built. Before a release binary is compiled,
`packages/dartvel_cli/tool/embed_syntax_helper.dart` builds this workspace
with `cargo build --release --locked` and writes the helper, gzipped and
base64-encoded, into `lib/src/analysis/syntax_helper_carried.g.dart`, which
is compiled into the executable. The first time the CLI needs it, it writes
the helper to `~/.dartvel/native/dartvel_syntax-<digest>`, and before every
use it checks that file against the SHA-256 compiled into the CLI, so a file
somebody else put there is replaced, never run. If the helper cannot be
written or run, the CLI parses in Dart.

In the repository the carried file is empty, so `dart run`, `dart pub global
activate dartvel_cli` and the package on pub.dev carry no helper and parse
every file with `package:analyzer`: the same findings, more slowly.
`DARTVEL_SYNTAX_ENGINE=dart` turns the helper off in a binary that has one.

## The helper's protocol

`dartvel_syntax` reads file paths from standard input, one a line, and
answers in order on standard output, flushing after each file. It parses up
to `--jobs N` files at once (by default one per processor, at most 8); each
file is parsed on its own, and the answers are written in the order the
paths came, so they are the same lines `--jobs 1` writes:

```text
dartvel_syntax	1                  greeting: the protocol version
clean	0
flagged	1	2                      two diagnostics in file 1
deferred	2	byte-order-mark        or not-utf8, too-large, parser-panic, deeply-nested, unreadable
```

Fields are separated by tabs. With `--diagnostics` each flagged file is
followed by `diagnostic <file> <code> <offset> <length> <message>` lines,
which is what the differential test reads.

## Speed

Each file is parsed on its own thread from a pool (`--jobs`), which the
Dart analyzer in the CLI cannot do: it parses one file after another on the
CLI's one isolate. Measured 23 Nov 2026 on the 8-core server (load 3.5-5),
compiled `tool/syntax_check_bench.dart`, nine alternating rounds, every file
answered clean by the helper, findings identical:

| Files | Dart analyzer (median) | Helper, one thread (median) | Helper, parallel (median) |
|---|---|---|---|
| sigmadev-dv `lib/`: 553 files, 2.9 MB | 221 ms | 161 ms | 109 ms |
| `packages/dartvel_flutter/lib`: 695 files, 9.0 MB | 629-700 ms | 477 ms | 122 ms |
| `packages/`: 2,924 files, 28.7 MB | 2,159-2,227 ms | 1,928 ms | 304 ms |

One cold check, as one `dartvel build` runs it (sigmadev-dv `lib/`, five
processes each): Dart 235-272 ms, one thread 149-184 ms, parallel 99-117 ms.

Peak memory: the helper on all of `packages/` peaks at 47 MB parallel (17
MB on one thread); the Dart check of the same files adds 57 MB to the CLI
(67 MB against 9 MB for the same program checking no files). On sigmadev-dv
`lib/`: helper 28 MB, Dart 40 MB more.

A profile of one thread is flat across the ported scanner, parser and AST
builder (no function above 5%; `malloc`/`free` about 7%, the UTF-16
conversion about 4%), so the threads were the large gain left.

Type arguments nested 20,000 deep (in `deep_nesting_is_answered`) take
the helper 64 s and 7.3 GB on one thread, before and after this change; the
CLI's 10 s stall timeout stops it well before that, but run the test with
room for it (`HEAVY_MEMORY_MAX=8G`).

## The type-flow stage

`dvCompileServer` (packages/dartvel_cli/lib/src/build/server_compile.dart)
compiles a web-server binary on Linux as `dart compile exe` does, in two
steps: the SDK's `gen_kernel --aot`, then `gen_snapshot`. gen_kernel runs the
front end, then the global transformations: mixin deduplication and
unreachable code elimination, the **type-flow stage** (pkg/vm's
`transformComponent`: RTA, the global type-flow analysis, the tree shaker,
devirtualization, signature shaking, unboxing, table selectors and the
inferred-type metadata), then the call-site annotator, the obfuscation
prohibitions and deferred loading. The stage is the part this folder ports
whole (`dart_sdk/pkg/vm/rust`, on `dart_sdk/pkg/kernel/rust`).

The SDK ships gen_kernel as one AOT snapshot with no way to stop before the
stage or resume after it, so the CLI carries its own gen_kernel:

- `dartvel_tfa/driver/` is upstream's `gen_kernel.dart` and
  `kernel_front_end.dart` of Dart 3.14.2, unchanged but for the lines marked
  `Dartvel:`. Where `runGlobalTransformations` would call the stage with
  gen_kernel's options, the driver writes the component to bytes, hands them
  to `libdartvel_tfa.so` over FFI, reads the answer back (with the stage's
  metadata repositories, in upstream's order) and runs upstream's passes
  after the stage on it. Every other pass is upstream's code, compiled from
  the SDK's own `pkg/` sources with the SDK's hash (`-Dsdk_hash`).
- `dartvel_tfa/` is the library: `dartvel_tfa_stage` reads the component,
  runs the port's `transformComponent` on a thread with a 1 GiB stack, and
  answers the transformed component or why it declined.
- **It is off by default** and `DARTVEL_TFA=rust` turns it on, because of
  the numbers below: the same AOT snapshot, but slower and with more memory
  than the SDK's own stage. Anything short of the driver saying the stage
  ran in Rust (not asked for, no carried driver, an SDK of another version,
  a declined component (exit 75), a crash) and the CLI compiles with the
  SDK's gen_kernel, as before. Every Linux server build prints which ran:
  `Type-flow stage: Rust (dartvel_tfa).` or `Type-flow stage: the SDK's
  gen_kernel (<why>).`

It ships the way the syntax helper does (below): before a Linux release
binary is compiled, `packages/dartvel_cli/tool/embed_rust_type_flow.dart`
compiles the driver with the Dart applications are built with (3.14.2, from
a dart-lang/sdk checkout at the commit that SDK names), builds the library
with cargo, and writes both, gzipped, into `lib/src/build/tfa_carried.g.dart`;
the CLI installs them to `~/.dartvel/native/dartvel_tfa-<digest>/` and
checks both against their SHA-256 before every use. That adds about 8 MB to
the Linux binary (a 13.7 MB snapshot and a 2.9 MB library, 6.1 MB gzipped,
base64 in the source). arm64 compiles the driver with `--target-arch arm64`
(checked: it gives an aarch64 snapshot) and the library for
`aarch64-unknown-linux-gnu`; neither has been run on an arm64 machine yet.
macOS and Windows compile a server with `dart compile exe` and carry
nothing. `DARTVEL_TFA_DRIVER=<snapshot>` (the library beside it, or
`DARTVEL_TFA_LIBRARY`) uses a driver built by hand in a CLI run from source.
The driver also takes `DARTVEL_TFA_STAGE=dart` (upstream's stage in its
place, timed) and `DARTVEL_TFA_KEEP=<dir>` (keep the stage's input and
answer), for comparing the two.

### What proves it

- **The transformer oracle** (`dart_sdk/pkg/vm/rust/tests/transformer_oracle.rs`,
  upstream side `tool/ci/tfa_transformer_oracle.dart`): the stage on the
  port alone, from the component gen_kernel hands it to the component it
  hands on, against upstream Dart 3.14.2's `transformComponent`, byte for
  byte: **104 of 104 identical, none declined**, over the corpus, pkg/vm's own TFA testcases, the Dartvel
  CLI's 46.9 MB kernel and, since 29 Dec, the stage input of the dartvel.dev
  server's real build and two small programs in
  `dart_sdk/pkg/vm/rust/oracle/programs/`. The site's input found two
  differences the earlier 101 never reached (an import renumbering in the
  tree shaker, the signature shaker deciding per member where upstream
  decides per selector); both are fixed, and each new input fails without
  its fix.
- **Whole builds** (29 Dec 2026, on the server, 8 cores, under the load of
  other jobs, so times are rough): the server compile's own gen_kernel
  command on the dartvel.dev site and crm-dv, three ways, then
  `gen_snapshot` on each kernel:

  | Project | SDK gen_kernel | driver, upstream's stage | driver, Rust stage |
  |---|---|---|---|
  | dartvel.dev site | 30.5 s, 445 MB | 40.8 s, 446 MB (stage 18.1 s) | 46.3 s, 1,168 MB (write 6.0 s, stage 23.3 s, read 1.3 s) |
  | crm-dv | 32.8 s, 442 MB | 43.9 s, 435 MB (stage 24.5 s) | 90.4 s, 1,265 MB (write 3.0 s, stage 52.8 s, read 3.3 s) |

  (lms-dv and hotel-dv did not compile with the SDK's gen_kernel either at
  the time: their own sources had errors.)

  - The **AOT snapshots, and the loading unit each has, are byte-identical**
    on both projects, Rust stage or not.
  - The driver with upstream's stage writes **byte-identical kernels** to
    the SDK's gen_kernel on both: the driver itself changes nothing.
  - With the Rust stage the kernel is **not byte-identical**: 46,872 bytes
    longer on the site, 49,584 on crm-dv. Walked node by node (543,099
    nodes on the site) the kinds, file offsets, flags and call targets are
    all the same; its text (upstream's `dump_kernel`, metadata included)
    is identical on crm-dv and differs on the site in two call-site
    attributes. The rest is binary layout: the sections of the file
    (libraries, metadata, strings, constants) differ in size, not traced
    further. That comes from the round trip, not the port:
    the oracle shows the port's stage output identical to upstream's on
    the same input bytes (the site's input is in it), and the passes after the stage then run on a
    component read from that file, where gen_kernel runs them on the
    objects in memory. The two calls are interface calls to
    `DVSearchProvider.query`, whose covariant `facets` parameter the
    signature shaker removed; in memory the call-site annotator still
    marks them, read back from the file it does not, and `gen_snapshot`
    gives the same snapshot either way.
  - Time and memory: the Rust stage is not faster yet (23.3 s against
    upstream's 18.1 s on the site, 52.8 s against 24.5 s on crm-dv), the
    round trip adds 4 to 7 s, and the driver's peak memory is 2.6 to 2.9
    times the SDK's (the Rust component beside Dart's, and the 1 GiB stack
    it may touch). The driver with upstream's stage is itself about 10 s
    slower than the SDK's gen_kernel (not looked into yet). This is why the stage is off by default.
- `packages/dartvel_cli/test/rust_type_flow_test.dart`: which stage the
  server compile runs and what it prints, off unless asked for, a declined
  or crashing driver falling back to the SDK's gen_kernel, installing the
  carried files.

### Not covered, and next

- Options gen_kernel does not get from the CLI (`--minimal-kernel`,
  `--no-tree-shake-write-only-fields`, the protobuf tree shakers, `--no-rta`,
  `--dynamic-interface`) run upstream's Dart stage inside the driver; the
  oracle checks the port on the options the CLI passes.
- Before it can be on by default: the stage faster than upstream's (it is
  a straight port; the analysis and `getStaticType` copy more than they
  need), and the kernel byte-identical, which means running the passes
  after the stage in Rust too or carrying what the in-memory component
  holds across the round trip.
- The passes before and after the stage are upstream's Dart, run by the
  driver. Porting them (the VM constant evaluator is the large one) is the
  next phase (`ROADMAP.md`); it also removes the round trip.

## Working on it

```sh
cd rust
cargo test --release --workspace --exclude kernel --exclude vm --exclude dart_core -- --nocapture   # the syntax helper; prints how many inputs were answered by a caught panic
cargo build --release                        # target/release/dartvel_syntax

cd ../packages/dartvel_cli
dart test test/syntax_check_test.dart test/syntax_differential_test.dart
DARTVEL_SYNTAX_CORPUS=/path/to/an/app dart test test/syntax_differential_test.dart
```

The type-flow stage (the oracle directories come from
`tool/ci/tfa_transformer_oracle.dart`, run with the packages of a
dart-lang/sdk checkout at 3.14.2; `dart_sdk/pkg/vm/rust/README.md` says how):

```sh
cd rust
cargo test --release -p vm -p dart_core -p dartvel_tfa --lib
TFA_TRANSFORMER_ORACLE=/path/to/oracle cargo test --release -p vm --test transformer_oracle -- --nocapture
cargo build --release -p dartvel_tfa          # target/release/libdartvel_tfa.so

cd ../packages/dartvel_cli
dart test test/rust_type_flow_test.dart
```

To take a newer port from the branch: copy the files `analyzer/src/lib.rs`
names, and all of `fe_analyzer_shared/src` but `bin/`, from the same commit;
update the commit above; run both test commands. Do not edit a ported file
here: fix it on the branch, where the oracle can check the fix, and copy it.

