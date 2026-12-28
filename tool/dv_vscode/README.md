# Dartvel .dv for VS Code

Support for Dartvel `.dv` files in VS Code. A `.dv` file is Dart with a few extras:
semicolons at line ends are optional, `data class User(String name, int age)`,
tagged unions (`typedef Shape = Circle(double radius) | Square(double side)`),
union types (`typedef Id = int | String`) and the safe cast `value as? int`.

## What you get

- Colours for everything Dart has, plus the `.dv` extras.
- Errors shown on the `.dv` line they belong to.
- Hover to see a type and its docs.
- Go to definition, type definition and implementation.
- Find all references and highlight the other uses of a name.
- Completion and signature help while you type.
- Comment toggling, bracket matching, and `///` doc comments that continue on Enter.

Everything except the colours comes from the Dartvel CLI's language server
(`dartvel dv lsp`), so the CLI must be installed.

## Install

1. Install the Dartvel CLI and make sure `dartvel` runs in a terminal:
   https://dartvel.dev/docs/cli
2. Install the extension from the `.vsix` file:

   ```
   code --install-extension dartvel-dv-0.1.0.vsix
   ```

3. Open a folder with `.dv` files.

## Settings

| Setting | Default | What it does |
|---|---|---|
| `dartvel.dv.command` | `dartvel` | The CLI to run. Set a full path if `dartvel` is not on your PATH. |
| `dartvel.dv.args` | `["dv", "lsp"]` | The arguments that start the language server. |

To use a CLI from a Dartvel checkout instead, set the command to `dart` and the
arguments to `["run", "/path/to/dartvel_dev/packages/dartvel_cli/bin/dartvel.dart", "dv", "lsp"]`.

If the server does not start, VS Code shows a message with the command it tried.
Change the settings above, then run **Developer: Reload Window**.

## Build the .vsix

```
cd tool/dv_vscode
npm install --no-audit --no-fund
npx --yes @vscode/vsce package
```

## License

FSL-1.1-MIT, the same as the rest of Dartvel (see `LICENSE`). The colour rules
are based on the Dart grammar from dart-lang/dart-syntax-highlight (BSD-3-Clause,
see `THIRD_PARTY_NOTICES.md`).
