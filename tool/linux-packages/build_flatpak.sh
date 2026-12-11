#!/usr/bin/env bash
#
# Build the signed Flatpak repository for a release, in a throwaway container.
#
#   tool/linux-packages/build_flatpak.sh <flatpak dir>
#
# <flatpak dir> is dist/packages/flatpak as `tool/ci/package_cli.dart` wrote it: it holds
# dartvel-<version>-flatpak/ (the manifest, the payload and the AppStream file). This script
# runs flatpak-builder on that manifest in a privileged Fedora container (the server has no
# flatpak, and flatpak-builder needs its runtime and SDK, about a gigabyte, which are thrown
# away with the container), signs the commit and the summary with the Dartvel release key,
# and leaves beside the manifest directory:
#
#   <flatpak dir>/repo/                  the ostree repository, signed
#   <flatpak dir>/dartvel.flatpakrepo    what `flatpak remote-add` takes (carries the public key)
#
# `tool/publish_linux_packages.sh` then publishes both (tool/ci/flatpak_repository.dart).
#
# The key is the apt/rpm one (~/.config/dartvel-apt/gnupg). A copy of that home is mounted
# into the container; the passphrase reaches the container's gpg-agent as an environment
# variable (never an argument) from DARTVEL_APT_GPG_PASSPHRASE or ~/.config/agent-secrets.env.
# The container is privileged because bubblewrap, which flatpak-builder runs the build in,
# needs namespaces Docker's default profile refuses; it runs for the length of one build.
set -euo pipefail

DIR="${1:-}"
[[ -d "$DIR" ]] || { echo "usage: tool/linux-packages/build_flatpak.sh <flatpak dir>" >&2; exit 2; }
DIR="$(cd "$DIR" && pwd)"
MANIFEST_DIR="$(ls -d "$DIR"/*-flatpak 2>/dev/null | head -1)"
[[ -n "$MANIFEST_DIR" ]] || { echo "$DIR holds no <name>-<version>-flatpak directory" >&2; exit 1; }
MANIFEST="$(ls "$MANIFEST_DIR"/*.yml | head -1)"
FINGERPRINT=90E541549E54A48B5834D976C249694E4FABD2A8
HOST_GNUPG="${DARTVEL_APT_GNUPGHOME:-$HOME/.config/dartvel-apt/gnupg}"
IMAGE="${FLATPAK_BUILD_IMAGE:-fedora:latest}"

if [[ -z "${DARTVEL_APT_GPG_PASSPHRASE:-}" && -f "$HOME/.config/agent-secrets.env" ]]; then
  DARTVEL_APT_GPG_PASSPHRASE="$(grep '^DARTVEL_APT_GPG_PASSPHRASE=' "$HOME/.config/agent-secrets.env" | cut -d= -f2-)"
fi
[[ -n "${DARTVEL_APT_GPG_PASSPHRASE:-}" ]] || { echo "DARTVEL_APT_GPG_PASSPHRASE is not set" >&2; exit 1; }
export DARTVEL_APT_GPG_PASSPHRASE

free_gb="$(df -BG --output=avail / | tail -1 | tr -dc '0-9')"
[[ "$free_gb" -ge 18 ]] || { echo "only ${free_gb} GB free: the runtime and SDK need about 3 GB and the disk floor is 15 GB" >&2; exit 1; }

work="$(mktemp -d)"
cleanup() { rm -rf "$work"; docker rmi -f "$IMAGE" >/dev/null 2>&1 || true; }
trap cleanup EXIT
cp -a "$HOST_GNUPG" "$work/gnupg"
rm -f "$work"/gnupg/S.* "$work"/gnupg/*.lock 2>/dev/null || true
chmod 700 "$work/gnupg"
mkdir -p "$work/repo"
base="$(basename "$MANIFEST_DIR")"

# Inside the container, as root.
docker run --rm --privileged -e DARTVEL_APT_GPG_PASSPHRASE -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" \
  -v "$MANIFEST_DIR:/src:ro" -v "$work/gnupg:/gnupg" -v "$work/repo:/repo" \
  "$IMAGE" bash -euo pipefail -c '
    dnf install -y -q flatpak flatpak-builder gnupg2 ostree >/dev/null
    export GNUPGHOME=/gnupg
    # The key sits behind a passphrase: preset it in this container'\''s gpg-agent.
    echo "allow-preset-passphrase" >> /gnupg/gpg-agent.conf
    gpgconf --kill gpg-agent || true
    gpg-agent --daemon --homedir /gnupg >/dev/null
    preset=$(find /usr -name gpg-preset-passphrase | head -1)
    for grip in $(gpg --homedir /gnupg --with-keygrip --list-secret-keys '"$FINGERPRINT"' | awk "/Keygrip/{print \$3}"); do
      printf "%s" "$DARTVEL_APT_GPG_PASSPHRASE" | "$preset" --preset "$grip"
    done
    flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
    runtime=$(sed -n "s/^runtime: //p" /src/*.yml); sdk=$(sed -n "s/^sdk: //p" /src/*.yml)
    version=$(sed -n "s/^runtime-version: \"\(.*\)\"/\1/p" /src/*.yml)
    flatpak install -y --noninteractive flathub "$runtime//$version" "$sdk//$version" >/dev/null
    cp -r /src /build-src
    flatpak-builder --disable-rofiles-fuse --disable-cache --force-clean \
      --default-branch=stable --repo=/repo --gpg-sign='"$FINGERPRINT"' --gpg-homedir=/gnupg \
      /build-dir /build-src/*.yml
    flatpak build-update-repo --gpg-sign='"$FINGERPRINT"' --gpg-homedir=/gnupg --generate-static-deltas --prune /repo
    ostree --repo=/repo refs
    ostree --repo=/repo summary --view | head -20
    chown -R "$HOST_UID:$HOST_GID" /repo /gnupg
  '

rm -rf "$DIR/repo"
cp -a "$work/repo" "$DIR/repo"

# dartvel.flatpakrepo: the same text dvFlatpakRepoFile writes (flatpak_package.dart).
key="$(gpg --homedir "$HOST_GNUPG" --export "$FINGERPRINT" | base64 -w0)"
printf '[Flatpak Repo]\nTitle=Dartvel\nUrl=https://flatpak.dartvel.dev/repo/\nHomepage=https://dartvel.dev\nComment=Applications built with Dartvel\nDefaultBranch=stable\nGPGKey=%s\n' "$key" > "$DIR/dartvel.flatpakrepo"
echo "built $DIR/repo and $DIR/dartvel.flatpakrepo"
