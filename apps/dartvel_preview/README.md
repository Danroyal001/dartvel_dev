# Dartvel Preview

One app that runs any Dartvel project a `dartvel dev` on the same network
serves, without building that project for the device. The design is in
[docs/proposals/2026-09-dartvel-preview.md](../../docs/proposals/2026-09-dartvel-preview.md),
and the reader's guide is https://dartvel.dev/docs/dev-client#preview.

Build it once for the device:

```bash
dartvel build apk --no-tree-shake-icons      # a phone, release build
dartvel build linux --no-tree-shake-icons    # or macos, windows
dartvel build web                            # any browser
```

Then run `dartvel dev` in a project and scan, paste or pass the
"Open it in Dartvel Preview" link it prints:

```bash
./build/linux/x64/release/bundle/dartvel_preview 'dartvel-preview://open?...'
```

What happens next depends on the build:

- **A release build** (Android, Linux, macOS, Windows) runs the project's
  pages in an interpreter. `dartvel dev` compiles them to dart_eval bytecode
  and Preview runs it; every save sends the new bytecode and the page reloads
  in place. It runs `DVBox`, `DVText`, the `DVModifier` chain, signals,
  `DV.run()` and Flutter's widgets. It does not yet run typed navigation,
  `DV.*` services, backend calls, data models or other packages: a project
  that uses one is told which, and in which file. Interpreted pages run about
  6 times slower than compiled ones.
- **A development build** (`--profile development`) pairs with the project's
  `dartvel dev` and is restarted into the project's real, compiled code;
  every save hot reloads it. It runs everything, as long as Preview was built
  with the plugins the project uses.
- **The web build** frames the project's web build (run
  `dartvel dev -d web-server`).
- Anything else shows the web address to open in a browser.

A project that needs a native plugin or an API Preview does not carry needs
its own development build.

## Keeping the bridges in step

The interpreter's bridges for Dartvel are generated from dartvel_flutter:

```bash
dart run tool/preview_bridges.dart            # lib/interpreter/bridges/
flutter test tool/export_preview_bindings.dart  # the copy dartvel_cli compiles against
```

Run both after changing what Preview bridges. The second writes a digest to
both sides, and `dartvel dev` refuses a Preview whose digest differs.
