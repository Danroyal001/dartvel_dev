# `--format snap`

`dartvel build linux --format snap` (and `web-server`) writes
`build/packages/<name>_<version>_<amd64|arm64>.snap`: a squashfs holding the
application and `meta/snap.yaml`, packed by `snap pack` where snapd is
installed (the same validation the store runs) and by `mksquashfs` otherwise.
Nothing needs `snapcraft` or LXD on the build machine; the files come from the
build, not from a source build in a container.

## Confinement: classic

Dartvel applications are packaged with `confinement: classic`. A strict snap
cannot be a development tool: it sees no hidden files in the user's home
(`~/.dartvel`, `~/.pub-cache`, `~/.config/flutter`), cannot run the host's
Flutter, Dart, git or compilers, and cannot write anywhere in a project. The
Dartvel CLI does all four, so strict is not available to it, and an application
that shells out to host tools is in the same position. A graphical application
that only needs its own window and files could be strict; that is not offered
yet (`--format snap` always writes classic).

The Snap Store grants classic confinement per snap name, after a request on
forum.snapcraft.io (category `store-requests`, subcategory `classic-confinement`),
and only for a supported category. The ones that fit Dartvel: "compilers, debug
tools, IDEs and programming languages" and "tools for local, non-root
development environment setup". Reviewers vet the publisher as well; the
request must say why classic is needed in technical terms (above). Until it is
granted an upload with classic confinement is held for review and a user
installs the file from a release with `sudo snap install --dangerous --classic
dartvel_<version>_amd64.snap`.

## Licence

snapd validates `license:` against its own SPDX list and rejects the Functional
Source License (`FSL-1.1-MIT`) and any `LicenseRef-` value (checked with
`snap pack`: `unknown license`). So a package whose licence snapd does not know
is declared `license: Proprietary`, the one other value the store accepts, and
the store page says Proprietary. The real licence is the repository's LICENSE
and is installed in the snap under `/usr/share/doc/<name>/`. A project under an
SPDX licence snapd knows (MIT, Apache-2.0, BSD, GPL, ...) declares it as is.

## What was run

On this server (snapd 2.78, Ubuntu 26.04), with the real 3.50.4 CLI:
`snap pack` accepted it (name, base `core24`, license `Proprietary`, command),
`sudo snap install --dangerous --classic dartvel_3.50.4_amd64.snap` installed
it, `dartvel --version` through `/snap/bin/dartvel` printed `Dartvel CLI:
3.50.4`, and `snap remove` removed it.

Not done: the upload. Registering the name and uploading need the owner's Snap
Store login (Ubuntu One), and the classic request needs the owner to post on the
forum or approve a post. See docs/releasing.md for the exact steps; the release
script (`tool/release_linux_packages.sh`) uploads with `snapcraft upload
--release=stable` once a login exists and reports `BLOCKED` until then.
The name `dartvel` returns "not found" from the store API; whether it is
registered but unpublished is only visible after logging in (`snapcraft
register dartvel` says).
