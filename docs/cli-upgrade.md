# CLI and project upgrades

Run the packaged `dartvel upgrade` executable to install the latest release for
your host. From a Dartvel project or any of its subdirectories, it also upgrades
that project. `--plan` previews the dependency and SDK edits without writing them.

1. Fetch the release manifest and download the matching CLI asset.
2. Verify its published SHA-256 checksum before changing any file.
3. Install as `dartvel` (`dartvel.exe` on Windows), preserving the old image.
4. Configure shell or Windows user PATH and retire stale CLI copies.
5. Find the nearest enclosing Dartvel project (a pubspec with `dartvel:` or
   `dartvel_*` dependencies). Set hosted Dartvel dependencies and dev dependencies
   to the installed release's caret version. The generator uses its own release
   version. Raise Dart/Flutter SDK minimums to that release's declared floors,
   preserving stricter minimums and compatible upper bounds.
6. Run `flutter pub get` for a Flutter project, otherwise `dart pub get`, then
   run `routes` with the installed CLI to regenerate the client.

Edits use `yaml_edit`, preserving comments, formatting and quoting. Path/git
sources and dependency overrides, including `pubspec_overrides.yaml`, remain
untouched and are reported. The hosted declaration beneath an override still
updates, ready for when the override is removed. A newer dependency constraint
or incompatible SDK upper bound is refused instead of silently downgraded.

All steps share `DVTransactionRunner`. If resolution or generation fails,
compensations restore the pubspec, lockfile, resolution state and generated files
(including untracked output), then the original CLI and PATH configuration.
Project snapshots exclude Git metadata and build artifacts. Windows retains a
running image renamed aside until a later CLI invocation can remove it.
Open a new terminal to refresh PATH after upgrading.

`--no-project` skips project changes. Outside a Dartvel project the project step
is silently skipped. An already-current CLI still upgrades an older project.
`dartvel update` upgrades only the CLI; its `--check` reports availability and
`--force` reinstalls even when versions match. For a pub installation, use
`dart pub global activate dartvel_cli` instead of replacing the Dart runtime.

`--plan` uses the selected release's metadata for the exact dependency and SDK
edits. It also retains compatibility diagnostics for source, generated output,
protocol, modules and deployment. Source/generated checks use the running CLI,
so they describe that generator; source migrations remain explicit through
`dartvel migrate-code --apply`. The plan does not install, resolve or regenerate
the original project. Older release manifests obtain package versions and SDK
floors from the matching release tag rather than guessing from the old CLI.
