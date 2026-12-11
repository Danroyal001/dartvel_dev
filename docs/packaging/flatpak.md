# Flatpak: `--format flatpak`

`dartvel build linux --format flatpak` writes what `flatpak-builder` needs to
build the application, and the text files that make our own Flatpak remote
usable. It is for graphical (`gui`) and server applications.

## What it writes

A directory `<name>-<version>-flatpak/`:

| File | What it is |
|---|---|
| `<appId>.yml` | The manifest: runtime `org.gnome.Platform` (GTK 3 is in it, which a Flutter Linux application needs), the SDK, `command`, `finish-args`, one module that installs the payload. |
| `<appId>.desktop` | The launcher entry with `Icon=<appId>`. |
| `<appId>.png` or `.svg` | The icon. Flatpak exports only icons named after the application id. |
| `<appId>.metainfo.xml` | AppStream metadata. |
| `<name>-<version>-<arch>.tar.gz` | The install tree, one per architecture (`x86_64`, `aarch64`). |
| `flatpak-sources.json` | Which architectures the manifest lists. |

A second architecture written into the same directory is added to the manifest
and the first is kept. The same inputs give the same bytes.

The application id (`dev.dartvel.Shop`) comes from `dartvel.package.appId` and
is never invented: an id under a namespace the project does not own would claim
somebody else's name.

`finish-args` are the permissions a Flutter desktop app needs and no more:
`--share=ipc`, `--socket=wayland`, `--socket=fallback-x11`, `--device=dri` and
`--share=network`. A server application gets only the network.

## Command line tools are refused

A Flatpak runs in a sandbox that cannot reach the compilers, SDKs and project
files a tool such as the Dartvel CLI exists to drive. `dartvel build linux
--format flatpak` therefore refuses a command line application, and the
Dartvel CLI itself is published as one anyway, with `allowCommandLine` (see Our own remote). A tool that needs none of
those can be written with `allowCommandLine`, which adds `--filesystem=home`.

## Our own remote

The CLI is `dev.dartvel.Dartvel`, written by `tool/ci/package_cli.dart` with `allowCommandLine`: a command line
tool runs on `org.freedesktop.Platform` 25.08 (it needs no GTK), is described to AppStream as a
`console-application` with no launcher, and has the network and the home folder. The repository is
built by `tool/linux-packages/build_flatpak.sh` (flatpak-builder in a privileged Fedora container;
the runtime and SDK are downloaded for the build and thrown away with it) and published to
https://flatpak.dartvel.dev with `tool/publish_linux_packages.sh`. Because the runtime comes from
Flathub, the user needs the `flathub` remote.

The release script builds into an ostree repository with the Dartvel signing
key and publishes it as a static site:

    flatpak-builder <dvFlatpakBuilderArguments: --arch, --repo, --default-branch=stable,
                    --force-clean, --gpg-sign=<fingerprint>, --gpg-homedir=<dir>>

`dvFlatpakRepoFile` writes `dartvel.flatpakrepo` (with `Url=` and the public key
as a single base64 line), and `dvFlatpakRefFile` writes one `.flatpakref` per
application. Users:

    flatpak remote-add --if-not-exists dartvel https://flatpak.dartvel.dev/dartvel.flatpakrepo
    flatpak install dartvel dev.dartvel.Shop

The key passphrase is never an argument: it is held by the key's gpg-agent
(preset with `gpg-preset-passphrase`) for the duration of the release.

## Flathub

Flathub accepts applications under a licence it can redistribute and that is
open source in the OSI sense. The Functional Source License is source-available,
not OSI open source, so a Flathub submission would be reviewed and probably does
not fit. Our own remote is the route.

## What is verified

Live (2026-12-11): `flatpak remote-add dartvel https://flatpak.dartvel.dev/dartvel.flatpakrepo`, `flatpak install dartvel dev.dartvel.Dartvel` (commit and summary signatures checked by flatpak against the key in the .flatpakrepo file) and `flatpak run dev.dartvel.Dartvel --version` printing `Dartvel CLI: 3.50.5`, in a Fedora container as an ordinary user. As root the launcher's `tar` complains it cannot change file ownership inside a container's user namespace; an ordinary user is the supported case. The remaining paragraphs describe the earlier, graphical-application checks.


Unit tests cover the manifest, the exported files, the key and ref text, the builder arguments and the refusals (24 tests). **Not checked in a container**: building with `flatpak-builder`, `appstreamcli validate`, installing from the signed repository and running. The GNOME runtime and SDK are about a gigabyte and the server was below its disk floor, so those checks were skipped, not attempted. Until they are run, treat this format as written but unproven. The runtime branch (`51`) is the newest `org.gnome.Platform` on Flathub on 2026-12-10 (from the Flathub API); whether it still ships GTK 3 was not checked.
