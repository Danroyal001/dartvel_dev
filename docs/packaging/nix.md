# Nix and NixOS: `--format nix`

`dartvel build linux --format nix` writes a flake and a derivation for the
built application. It targets `x86_64-linux` and `aarch64-linux`, which is
every Linux target Dartvel ships binaries for.

## What it writes

A directory `<name>-<version>-nix/`:

| File | What it is |
|---|---|
| `flake.nix` | `packages.<system>.default` and `packages.<system>.<name>`, and `overlays.default`. The flake allows exactly this one unfree package (see Licence below), so no global `allowUnfree` is needed. |
| `default.nix` | The derivation, callable with `callPackage`. |
| `sources.json` | Per system: the payload file, its SRI hash and, once uploaded, its `url`. |
| `<name>-<version>-<system>.tar.gz` | The payload: the same install tree every other format installs. |

Writing the second architecture into the same directory adds it and keeps the
first, so the release writes x86_64 and aarch64 in turn. The same inputs give
the same bytes, so a rebuilt release does not change the hashes.

## How the derivation treats the binaries

- The binaries are glibc. NixOS has no `/lib64/ld-linux-x86-64.so.2`, so the
  derivation uses `autoPatchelfHook`, which sets the loader and the library
  path of every ELF file it installs. The libraries come from nixpkgs through
  the soname table in `nix_package.dart` (`libgcc_s.so.1` is
  `stdenv.cc.cc.lib`, `libgtk-3.so.0` is `gtk3`, and so on). A library with no
  entry is refused with its name, because a guessed one builds and then fails
  to start.
- A graphical application is also wrapped with `wrapGAppsHook3`, so GTK finds
  its schemas and icon themes.
- **A launcher that unpacks itself.** The Dartvel CLI release file is a
  `/bin/sh` script that extracts its real program into `~/.cache` at first
  run. `autoPatchelfHook` cannot patch what does not exist yet, so on NixOS the
  extracted launcher would not start. The derivation therefore does the
  extraction at build time (`tail -n +N file | tar -xzf -`, with `N` read from
  the script itself), installs the result under `$out/lib/<name>`, patches it,
  and makes `bin/<name>` a link to it. Nothing is written to the user's home.

## Using it

The flake lives in its own public repository, `Danroyal001/dartvel-nix`.
`tool/ci/nix_publish.sh` pushes the generated files there at every release (after
the payload is on `dl.dartvel.dev`, and after checking that the file served there has the
hash the flake pins), together with a committed `flake.lock` that pins nixpkgs, which a
remote flake needs. The directory also works from a path:

```sh
nix build path:./dartvel-3.50.4-nix
nix run path:./dartvel-3.50.4-nix -- --version
```

From the repository:

```sh
nix run github:Danroyal001/dartvel-nix                # run without installing
nix profile install github:Danroyal001/dartvel-nix    # install for the user
```

NixOS (flake-based configuration): add the flake as an input and put
`inputs.dartvel-nix.packages.${system}.default` in `environment.systemPackages`.
Because the licence is unfree to Nix, a NixOS configuration that uses the
package from its own `nixpkgs` set needs
`nixpkgs.config.allowUnfreePredicate = pkg: lib.getName pkg == "dartvel";`.
Using the flake's own `packages` output does not.

A NixOS module (`services.<name>`) is not written.

## Licence

Dartvel is under the Functional Source License, which Nix treats as unfree
(`meta.license.free = false`). That is why the flake is ours and not nixpkgs:
getting the package into nixpkgs would need its licence reviewed and the
package flagged unfree, and nixpkgs would then not build it on Hydra or serve
it from `cache.nixos.org`. The flake route works today without that review.

## What is verified

Live (2026-12-11): `nix run github:Danroyal001/dartvel-nix -- --version` in a clean `nixos/nix` container (x86_64) downloads the payload from dl.dartvel.dev, builds and prints `Dartvel CLI: 3.50.5`.

Checked in a `nixos/nix` container on x86_64 (2026-12-10), nixpkgs `nixos-unstable` at `f13cc226`:

- A sample command line package: `nix build path:.` and `nix run path:.` print its output.
- The real Dartvel CLI 3.50.4 release binary (`dartvel-linux-amd64`): `nix build path:.` unpacks the embedded bundle at build time, patches it to the store's glibc 2.44 loader, and `bin/dartvel --version` and `nix run path:. -- --version` print `Dartvel CLI: 3.50.4`.
- aarch64-linux: the flake evaluates and `nix build --system aarch64-linux --dry-run` plans a derivation. It was not built or run (no aarch64 machine here).

Not verified: a graphical application (GTK libraries, `wrapGAppsHook3`), a real NixOS machine (the image is Nix on another Linux, not NixOS), macOS (the package is a Linux binary; Dartvel ships no darwin build through this format, so `x86_64-darwin` and `aarch64-darwin` are not offered).

Known release bug found while testing: the published 3.50.4 `dartvel-linux-arm64` file carries an x86-64 launcher (`bin/dartvel` inside it is an x86-64 ELF; only its two `.so` files are aarch64). A package built from it for aarch64 cannot start whatever the format. `dvWrongArchitecture` in `elf_needs.dart` finds this before a package is written.
