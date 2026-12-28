# The Dartvel CLI as a Dartvel project

Status: phases 1 and 2 built on `feat/cli-in-dartvel` (PR #367); phases 3
and 4 in progress there. Owner goal: "Make the dartvel cli a dartvel -cli/-tui
app so we're fully bootstrapping. Building dartvel in dartvel."

## Where we start

- `packages/dartvel_cli` is a pure-Dart package: `package:args`
  `CommandRunner`, 50-odd hand-written `Command<void>` subclasses registered in
  `dartvelCommandRunner()` (`lib/dartvel_impl.dart`). It does not depend on
  Flutter, and the release binaries are `dart build cli` executables
  (`.github/workflows/cli-release.yml`).
- The CLI is also Dartvel's one code generator (`dartvel routes`). Today that
  generator only knows Flutter applications: run in a pure-Dart package it
  writes a Flutter client that cannot compile.
- NEW_SPEC.md already designs what is needed:
  - `DVEntry.command(name)` (*What entered the process*) exists in
    `dartvel_core` as a type; nothing produces it yet.
  - *Commands* (under the boot sequence): "A pure Dart project with
    `@DVCommand` functions gets a CLI from the same line: `DV.run()` dispatches
    `reindex acme --dry-run` to the typed command, with generated `--help`".
  - *Shell and Task Runner*: `@DVCommand(description: ...)` on a private
    function, "parsing, `--help` and argument types generated from the
    signature" -- marked "designed and not built".
  - *Terminal Rendering*: `<desktop>-cli`/`-tui` builds (paid, built by
    `dartvel_targets_pro` in the private `dartvel_enterprise`, over the
    `jiahaog/flt` fork `dartvel_cli_flt`), and the free dual-mode opt-in
    `dartvel.terminal: true` + `--tui`.

So "the CLI is a Dartvel app" splits into two different things, and they have
different costs:

1. **The CLI's commands are Dartvel commands.** Every `dartvel <command>` is a
   private `@DVCommand` function; the parser, help and dispatcher are generated
   by the CLI's own generator, run over the CLI's own source. This is the
   bootstrap: the generator generates the program that is the generator. It is
   pure Dart, free, and stays in the public repository.
2. **`dartvel` with no command is a Dartvel terminal UI.** A project dashboard
   (routes, data models, build targets, doctor) written with DV primitives and
   rendered in the terminal. That needs Flutter and a terminal backend, which is
   where the public/private split bites (below).

## Part 1: `@DVCommand`, built in the one generator

### The surface (what an application writes)

```dart
// lib/commands/reindex.dart
import 'package:dartvel_core/dartvel.dart';

@DVCommand(description: 'Backfill search vectors for one tenant')
Future<void> _reindex(String tenant, {bool dryRun = false, int batch = 500}) async {
  ...
}
```

- The input is private (the generation-input rule every other annotation
  follows) and has a block or expression body.
- The command name is the function name without `_`, in kebab-case
  (`_backfillVectors` is `backfill-vectors`); `@DVCommand(name: 'x')` overrides
  it.
- Positional parameters are positional arguments; named parameters are options
  (`dryRun` is `--dry-run`). `bool` named parameters are flags (`--dry-run`,
  `--no-dry-run`). Supported types in phase 1: `String`, `int`, `double`,
  `bool` (named only), each nullable where Dart allows it. Defaults are the
  ones written in the signature -- the dispatcher passes only what was given,
  so a default is never restated in generated code and cannot drift.
- Return type `void`/`Future<void>` exits 0; `int`/`Future<int>` is the exit
  status.
- Anything else (a `List`, a model type, a record) is refused by the generator
  naming the parameter, rather than generated into something that does not
  compile.

### What is generated

`dartvel routes` writes `lib/dartvel_client/commands.g.dart` when, and only
when, the project declares at least one `@DVCommand` (a project without one is
byte-for-byte what it was -- Generated Code Determinism). The file holds:

- each command's body, lowered out of its source file the way `@DVJob.handler()`
  and `@DVBoot` bodies are (top-level names of the source file reached through
  an aliased import; the file's own imports carried; a reference to a private
  name of the source file refused with the name and file);
- `dartvelCommands`, a `const`-shaped table of `DVCommandSpec` (name,
  description, typed parameters, invoker);
- `dartvelRunCommand(List<String> args)`, which dispatches against the table
  with stdout/stderr and returns the exit status.

A pure-Dart project's `bin/<name>.dart` is then:

```dart
import 'package:my_tool/dartvel_client/commands.g.dart';

Future<void> main(List<String> args) async => exitCode = await dartvelRunCommand(args);
```

Phase 2 folds it into `DV.run()`. Core's `DV` (the server-side one in
`package:dartvel_core/dv.dart`, which the Flutter barrel hides) has
`static Future<void> run()`. A pure-Dart project writes its main the way an
application does:

```dart
// lib/main.dart
import 'package:dartvel_core/dv.dart';

void main() => DV.run();
```

`dartvel routes` then writes `lib/dartvel_client/main.g.dart` beside the
table, and the program is compiled from it (`bin/my_tool.dart` can be
`export 'package:my_tool/dartvel_client/main.g.dart';`). The entry hands
`DV.run()` what Dart gives only to a `main(List<String>)` -- the process's
arguments -- with the command table and the `@DVBoot` steps whose entries
include `command` (a step that names the command entry from a file importing
Flutter is refused, DV-RUN-008), then calls the program's own main. `DV.run()`
boots with `DVEntry.command(name)` once the line has parsed, runs the command
and sets the exit status; `--help`, `help` and a usage error print and exit
without booting.

Named parameters say more about themselves with `@DVCommand.option(help:,
allowed:, allowedFrom:, negatable:, hidden:)`. `allowedFrom` names a
function, for values known only when the line is read (`doctor --target`
accepts targets a package registers). A named `List<String>` is an option
given any number of times or comma-separated (`--target android,ios`); the
last positional `List<String>` takes the remaining arguments.

### The runtime it calls

`DVCommandSpec`, `DVCommandParameter` and `dvRunCommands` live in
`dartvel_core` (`src/run/command.dart`, exported from `framework.dart`, not
from the barrel an application imports -- an application names its function,
never the spec). The parser is ours, not `package:args`, so `dartvel_core`
gains no dependency and the generated code of any project needs nothing new.
It takes its output sinks as arguments and imports no `dart:io`, so core stays
web-compatible. It handles `--name value`, `--name=value`, `--flag`,
`--no-flag`, `--`, `-h`/`--help` per command, `help <command>`, and exits 64
(EX_USAGE, what the CLI already uses) with the command's usage on any parse
error: unknown option, missing or extra positional, a value of the wrong type.

### Pure-Dart projects in `dartvel routes`

A project that declares `@DVCommand` and has no Flutter dependency is a
command-line project: `dartvel routes` generates its commands and nothing else
(no router, no Flutter client). A Flutter application with `@DVCommand`
functions gets the same `commands.g.dart`; running those commands as
`dartvel <name>` inside the application's runtime (DV.Database, policies,
jobs available) is a later phase, because it needs a generated command
entry beside the server entry.

## Part 2: moving the CLI onto it

The CLI keeps `package:args` and its `CommandRunner` while it moves, so the
top-level `dartvel --help`, `help <cmd>` and every existing test stay as they
are. A small adapter (`DVCommandAdapter`, in the CLI) turns a generated
`DVCommandSpec` into an `args` `Command<void>`: the same name, description and
options, and its `run` hands the parsed values to the core invoker. Converted
commands are added to `dartvelCommandRunner()` through the adapter; the
unconverted ones stay hand-written. When the last one moves, the runner can be
replaced by `dartvelRunCommand` itself, and `dartvel --help` becomes the
generated help (an output change, so a decision then, not now).

The CLI's own `lib/dartvel_client/commands.g.dart` is generated by running the
CLI's generator over the CLI, and committed. A test regenerates it in memory
and compares bytes, so a command edited without regenerating fails the suite
(DV-GEN-001's rule, applied to ourselves). That is the bootstrap: the shipped
generator built the shipped command table.

Order, smallest first, each with identical output and the existing tests
unchanged:

1. `version` (phase 1): no options, one output; `dartvel --version` and
   `dartvel version` both go through the generated command.
2. `doctor`: needs multi-value options with an allowed list (`--target
   android,ios`), per-option help, and the constructor-injected `root` its
   tests use. That means `List<String>` parameters, `allowed:` values and
   option help in the annotation (`@DVCommand.option(help:, allowed:)` on the
   parameter, under the `@DVCommand` parent like `@DVModel.sensitiveField()`).
3. Single-command, flag-only commands (`explain`, `spec`, `flags`, `targets`),
   then commands with subcommands, which need `@DVCommand(name: 'db migrate')`
   style grouping -- designed with the doctor slice, not before.
4. `routes`/`build`/`dev` last: they are the generator and the build, and
   moving them is where a mistake costs the most.

## Part 3: `dartvel` with no arguments as a terminal UI

What it is: `dartvel` (on a TTY, inside a project) or `dartvel --tui` opens a
dashboard built from DV primitives -- the project's routes, data models,
commands, build targets with their doctor status, and actions that run the same
`@DVCommand` functions. It is an ordinary Dartvel application (pages, signals,
`DVBox`/`DVText`), so it is also the first real dogfood of terminal rendering.

### Non-interactive commands must not need a Flutter engine

They do not, and the design keeps it that way:

- Every `@DVCommand` is pure Dart. The generator refuses a command declared
  in a file that imports Flutter, dartvel_flutter or the client barrel,
  followed through every import and export of the project's own files as
  the job handler check is, so the command table compiles into the plain `dart build cli` binary that ships
  today, runs on CI and servers, and has no engine.
- The TUI is a **separate binary** (`dartvel-tui`, a Flutter Dartvel app in its
  own package), not linked into `dartvel`. The CLI looks for it on PATH (and
  under `~/.dartvel/toolchains/`) and `exec`s it for `dartvel --tui`; absent,
  it says how to get it and exits 69, as a paid target refusal does. This is
  the Terminal Rendering rule ("never link a backend by default") applied to
  our own tool: a CI run of `dartvel build web` never loads a renderer.
- `dartvel` with no arguments keeps printing help when stdout is not a TTY or
  the TUI is not installed, so scripts and CI see exactly today's output.

### The public/private split -- owner decision

The TUI binary is a `<desktop>-tui` build, and that target is paid: its build
code is `dartvel_targets_pro` in the private `dartvel_enterprise`. The public
CLI must stay buildable and publishable from the public repository (pub.dev,
npm, the GitHub release binaries). Options:

| Option | What it means | Cost |
|---|---|---|
| A. TUI ships from the private side | `dartvel-tui` is built by `dartvel_targets_pro` and released with the paid tooling; the free CLI only `exec`s it when present. | Free users never see "Dartvel in Dartvel"; the bootstrap story is half-public. Nothing moves between free and paid. |
| B. Free terminal build for this one app | Our release pipeline (with access to `dartvel_enterprise`) builds `dartvel-tui` and publishes the binary for free; the terminal target stays paid for everyone else's apps. | Binary is free, source of the build step is not; the public repo cannot reproduce the binary. Needs a deploy key or a manual release step (dartvel_enterprise access rules apply). |
| C. Make `<desktop>-tui` free again | Move the terminal targets back to the free list and into this repository. | Reverses the 0.11.5 paid decision; a free/paid list change is explicitly the owner's call. |
| D. Dual-mode CLI (`dartvel.terminal: true`) | One binary with the Flutter engine and both backends. | Rejected: every CI/server install carries an engine, contradicting "keep the published CLI small". |
| E. A pure-Dart cell renderer for DV primitives | Draw DV primitives as ANSI without Flutter. | Rejected: a second render path beside flt, the opposite of the one-render-path rule, and DV primitives are Flutter widgets. |

Recommendation for the owner to accept or overrule: **A now, B later.** A
needs nothing decided about pricing, keeps the public CLI exactly as
publishable as today, and the TUI source can still live publicly (it is an
ordinary app; only its build target is paid). B is a release-pipeline change
worth making once the TUI is good enough to show. C and D/E are listed so the
choice is visible, not because they are recommended.

**Owner decisions (3 Dec 2026):**

- **Option B.** Our release builds a free `dartvel-tui` binary for the Dartvel
  CLI itself; the terminal target stays paid for everyone else's apps. The
  release runs on our own server, which already has `dartvel_enterprise`, so no
  deploy key or CI access to the private repository is added.
- **Plain `dartvel` opens the TUI.** On an interactive terminal with
  `dartvel-tui` installed, `dartvel` with no arguments opens it. With no TTY,
  or no `dartvel-tui`, it prints help exactly as today, so scripts and CI see
  no change. `dartvel --tui` always asks for the TUI and says how to get it if
  it is missing.

## Phases

1. `@DVCommand` annotation, core runtime, generator (`commands.g.dart`),
   pure-Dart projects in `dartvel routes`, CLI adapter, `version` moved with
   identical output. **Built.**
2. `DV.run()` dispatch for pure-Dart projects (`DVEntry.command`, `@DVBoot`
   filtered to commands); `@DVCommand.option(help:, allowed:)`, `List<String>`;
   `doctor` moved. **Built**: `doctor` and the other moved commands are
   compared byte for byte with fixtures captured from the CLI built at
   204bacab5 (`test/fixtures/cli_baseline/`), and the project directory its
   tests inject is `@DVCommand.option(fromHost: true)`: a value the host
   supplies, not an option, so `doctor` takes exactly the options it took
   before. `test/cli_help_golden_test.dart` pins the help, options (hidden
   ones too) and aliases of every command, captured before any move.
3. Subcommand grouping; the flag-only commands moved; `dartvel <name>` running
   an application's own commands in its runtime. **Partly built**: groups
   (`@DVCommand(name: 'flags list')`, `@DVCommand.group(...)` on the library),
   `invocation:` and rest arguments; `explain`, `spec status`, `flags list`
   and `flags prune` moved. `targets` stays hand-written for now: its tests
   inject a process runner, which is not a command-line value. Not built:
   `dartvel <name>` for an application's commands, which needs a command
   branch in the generated server entry (stores, modules, policies, jobs,
   then the command entry's boot steps).
4. `dartvel-tui` package (an app over the project graph `dartvel inspect`
   already exposes), built per the owner's choice above; `dartvel --tui` exec.
   **Partly built**: `apps/dartvel_tui` (routes, data models, targets,
   doctor/generate/build/dev actions over `dartvel inspect --json`), the
   launch from plain `dartvel` and `dartvel --tui`, and `tool/release_tui.dart`,
   the release step that copies the app, adds `dartvel_targets_pro` from the
   local `dartvel_enterprise` checkout to the copy only and runs `dartvel build
   linux-cli`. Not done: a real terminal build, which needs the
   `dartvel_cli_flt` embedder built and a desktop build for the native-asset
   settings (several GB of disk the release server does not have spare).
5. The remaining commands; the runner replaced by the generated dispatcher.
   **Mostly built (3.50.12)**: every command but `build`, `deploy`,
   `preview` and `metrics` is a `@DVCommand` function, registered from the
   table the CLI generates over itself. What the hand-written commands used
   from `package:args` is on the annotation now: abbreviations, option
   aliases, value help, per-value help, `splitCommas`, an option's own name
   (`@DVCommand.option(name: 'class')`), command aliases and hidden commands,
   with literal defaults carried as values so help prints them as before. A
   command that has to know whether an option was given, or hands the line
   to another program, takes `DVCommandLine? line`; a value the host injects
   (a test's process runner) is `@DVCommand.option(fromHost: true)`. Proof:
   `test/cli_help_golden_test.dart` pins the help, every option (hidden ones
   included) and the aliases of all 122 command paths, captured from main
   before the move and unchanged after it, and the commands' own tests pass
   unchanged. Still hand-written, and why: `build` and `deploy` read options
   by computed name and forward the raw line to Dartvel Cloud and target
   packages in ways that need their own pass; `preview` takes any arguments
   (`ArgParser.allowAnything`), which a typed signature cannot state;
   `metrics` shows a default read from the environment in its help. Group
   containers (`db`, `queue`, `generate` with its `--check`, ...) are still
   small `Command` classes that register the generated subcommands. The
   top-level runner is still `package:args`, so `dartvel --help` is
   unchanged; replacing it with the generated dispatcher is the step after.

## Definition of done (per phase)

Existing CLI tests green unchanged; the converted command's output diffed
against the previous binary's; the generated file byte-identical on
regeneration; `docs/spec-status.json` names the evidence; the site's CLI
reference (built from `dartvelCommandRunner()`) unchanged in content.
