# AppImage (`--format appimage`)

`dartvel build linux --format appimage` writes `<name>-<version>-<arch>.AppImage`, one file that runs on
most Linux distributions without installing anything. `<arch>` is the word `uname -m` prints:
`x86_64` or `aarch64`.

An AppImage is a small ELF program (the runtime) with a squashfs image of the application appended to it.
Started normally, the runtime mounts the image with FUSE and runs `AppRun` from it.

## What goes in the image

- `AppRun`: finds itself, puts the image's `usr/bin` on `PATH`, `usr/share` on `XDG_DATA_DIRS`, and runs the
  application's main executable. `LD_LIBRARY_PATH` is set only when the image carries libraries directly
  under `usr/lib`, so a command line program does not pass its own libraries to every tool it starts.
- The application's files under `usr/`, laid out exactly as the deb and rpm packages install them.
- A desktop entry and an icon at the root (`<id>.desktop`, `<icon>.png`, `.DirIcon`). A graphical
  application's own entry and icon are used (`Icon=` is set to the file placed beside it, and
  `X-AppImage-Version` is added). A command line program gets a terminal entry and a plain placeholder
  icon, because AppImage integration expects one.
- AppStream metadata (`usr/share/metainfo/<id>.appdata.xml`) for a graphical application that has an id.

Nothing else is bundled. A Flutter bundle uses the host's GTK 3, as most Flutter AppImages do; the package
tool reads the libraries the binaries load (`dvElfNeedsOf`), and for a Flutter Linux bundle those are GTK 3,
GLib, GDK, cairo, pango, atk and the C library. The command line itself needs only the C library (glibc 2.34
or newer) and `libgcc_s.so.1`. A distribution older than the glibc the binary was built against cannot run it.

## The runtime

The runtime is the AppImage project's own type 2 build, release `20251108`
(github.com/AppImage/type2-runtime), downloaded once into `~/.cache/dartvel/appimage-runtime/20251108/` and
checked against a pinned SHA-256 before every use. A file with another digest is refused, never used.

| Architecture | File | SHA-256 |
|---|---|---|
| x86_64 | `runtime-x86_64` | `2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d` |
| aarch64 | `runtime-aarch64` | `00cbdfcf917cc6c0ff6d3347d59e0ca1f7f45a6df1a428a0d6d8a78664d87444` |

Both match the digests GitHub reports for the release assets and the detached signatures the project
publishes (`runtime-<arch>.sig`, key `570C77ACEA40C0F1B758902CBF96CCA56490F695`), which were verified with
`gpg --verify` when the pin was chosen. Moving to a newer runtime is a change to the version and the two
digests in `appimage_package.dart`.

An arm64 AppImage is written on an x86-64 host: the writer only joins files. It needs `mksquashfs`
(squashfs-tools).

## Running without FUSE

A container, a locked-down server or a system without FUSE cannot mount the image. Two options, both built
into the runtime:

```sh
./dartvel-3.50.4-x86_64.AppImage --appimage-extract-and-run --version
./dartvel-3.50.4-x86_64.AppImage --appimage-extract && ./squashfs-root/AppRun --version
```

`--appimage-extract-and-run` unpacks to a temporary folder for one run. `--appimage-extract` leaves
`squashfs-root/` for repeated use.

## Update information

`dvWriteAppImage(spec, directory, updateInformation: ...)` writes AppImageUpdate information into the
runtime's `.upd_info` section. `dvAppImageUpdateInformation(owner:, repository:, name:, arch:)` builds the
GitHub releases form, for example
`gh-releases-zsync|Danroyal001|dartvel_dev|latest|dartvel-*-x86_64.AppImage.zsync`. The file prints it with
`--appimage-updateinformation`. The `.zsync` file it names is made with `zsyncmake` and published beside the
AppImage on the release; the writer does not make it, so an AppImage carrying update information for a
`.zsync` that is not published cannot update itself.

## Checked

Verified: the written file runs under `--appimage-extract-and-run` and `--appimage-extract` in a clean
`debian:stable-slim` container (no FUSE), for the Dartvel CLI release binary and for a graphical test
application; `--appimage-updateinformation` prints the embedded string; the file is byte-for-byte the same
when written twice; the squashfs lists `AppRun`, `.DirIcon`, the desktop entry, the icon and the symlinks.

Not verified: running an aarch64 AppImage (this box has no aarch64 emulation); running on a machine with
FUSE (the mount path; `--appimage-extract-and-run` exercises the same runtime and image); a desktop
integration tool such as AppImageLauncher; `desktop-file-validate` (not installed on the build host or in the
test image); an Ubuntu container (the only local image was the arm64 variant).
