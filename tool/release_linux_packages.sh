#!/usr/bin/env bash
#
# Update every Linux install channel for a Dartvel release.
#
#   tool/release_linux_packages.sh v3.50.4            build and publish everything
#   tool/release_linux_packages.sh v3.50.4 --check    only report what each channel serves now
#   tool/release_linux_packages.sh v3.50.4 --skip snap,aur
#
# A release is not done until this ends with every channel DONE (or a BLOCKED
# line naming the account step an owner has to take). It runs, in order:
#
#   1. downloads the GitHub release's binaries and SHA256SUMS into dist/
#      (the release must already carry them: docs/releasing.md),
#   2. packages the CLI in every format with tool/ci/package_cli.dart,
#   3. publishes the signed repositories (apt, rpm, pacman, apk, and the dl host:
#      tarball, AppImage, installer) with tool/publish_linux_packages.sh,
#   4. uploads the snap (snapcraft; needs the owner's Snap Store login),
#   5. updates the AUR recipe (tool/ci/aur_publish.sh; needs the owner's AUR account),
#   3b. builds the Flatpak repository in a container (tool/linux-packages/build_flatpak.sh) and publishes
#       the Nix flake to github.com/Danroyal001/dartvel-nix (tool/ci/nix_publish.sh),
#   6. pushes the container image (tool/linux-packages/publish_image.sh; needs a token
#      with write:packages).
#
# Steps 3 to 6 stop independently: a channel that is blocked on an account does not
# hold back the others, and is listed in the summary with what to do. Exit status:
# 0 all done, 3 something is blocked on an account, 1 something failed.
#
set -uo pipefail
SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
cd "$(dirname "$SELF")/.." || exit 1

TAG=""; CHECK=0; SKIP=","
while [[ $# -gt 0 ]]; do
  case "$1" in
    --check) CHECK=1; shift ;;
    --skip) SKIP=",$2,"; shift 2 ;;
    -h|--help) sed -n "2,25p" "$SELF" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "unknown argument: $1" >&2; exit 2 ;;
    *) TAG="$1"; shift ;;
  esac
done
[[ -n "$TAG" ]] || { echo "usage: tool/release_linux_packages.sh vX.Y.Z [--check] [--skip a,b]" >&2; exit 2; }
VERSION="${TAG#v}"
REPO="Danroyal001/dartvel_dev"

for candidate in "${FLUTTER_ROOT:-}" "$HOME/sdk/flutter-3.50.2" /workspaces/.toolchains/flutter "$HOME/flutter" /opt/flutter; do
  if [[ -n "$candidate" && -x "$candidate/bin/dart" ]]; then PATH="$candidate/bin:$PATH"; export PATH; break; fi
done

red()   { printf '\033[31m%s\033[0m\n' "$*"; }
green() { printf '\033[32m%s\033[0m\n' "$*"; }
dim()   { printf '\033[2m%s\033[0m\n' "$*"; }

declare -a SUMMARY=()
FAILED=0; BLOCKED=0
record() { SUMMARY+=("$1|$2|$3"); }   # channel|DONE/BLOCKED/FAILED/SKIPPED|detail
skipped() { [[ "$SKIP" == *",$1,"* ]]; }

# --- what each channel serves now --------------------------------------------
check() {
  echo "Channels serving $VERSION?"
  local apt dl snap aur
  apt="$(curl -fsS https://apt.dartvel.dev/dists/stable/main/binary-amd64/Packages 2>/dev/null | awk '/^Version:/{print $2}' | sort -V | tail -1)"
  dl="$(curl -fsS https://dl.dartvel.dev/latest 2>/dev/null | head -1)"
  snap="$(curl -fsS -H 'Snap-Device-Series: 16' https://api.snapcraft.io/v2/snaps/info/dartvel?fields=channel-map 2>/dev/null | grep -o '"version": *"[^"]*"' | head -1 | cut -d'"' -f4)"
  aur="$(curl -fsS 'https://aur.archlinux.org/rpc/?v=5&type=info&arg=dartvel-bin' 2>/dev/null | grep -o '"Version":"[^"]*"' | head -1 | cut -d'"' -f4)"
  printf '  %-26s %s\n' "apt (apt.dartvel.dev)" "${apt:-none}"
  printf '  %-26s %s\n' "tarball/AppImage (dl)" "${dl:-none}"
  printf '  %-26s %s\n' "Snap Store" "${snap:-not published}"
  printf '  %-26s %s\n' "AUR dartvel-bin" "${aur:-not published}"
  echo "  (rpm, pacman and apk are published with apt by tool/publish_linux_packages.sh; --verify-only re-checks them)"
  [[ "$apt" == "$VERSION"* ]] && green "apt is at $VERSION" || red "apt is NOT at $VERSION"
}
if [[ $CHECK -eq 1 ]]; then check; exit 0; fi

# --- 1. release binaries --------------------------------------------------------
mkdir -p dist
if [[ ! -f dist/SHA256SUMS ]] || ! grep -q "$VERSION" <(cat dist/.release 2>/dev/null) ; then
  rm -f dist/dartvel-linux-amd64 dist/dartvel-linux-arm64 dist/SHA256SUMS dist/latest.json
  gh release download "$TAG" -R "$REPO" -D dist --pattern 'dartvel-linux-*' --pattern SHA256SUMS --pattern latest.json \
    || { red "The GitHub release $TAG has no binaries (docs/releasing.md: build and attach them first)."; exit 1; }
  echo "$VERSION" > dist/.release
fi
(cd dist && sha256sum -c SHA256SUMS) || { red "dist/ does not match SHA256SUMS"; exit 1; }

# The curl installer rides with the release too, so the release page carries
# the one command that installs the CLI and provisions a server
# (tool/linux-packages/install.sh --provision). Replaced on every run: the
# copy on the release is the one in the tree this runs from.
if gh release upload "$TAG" tool/linux-packages/install.sh -R "$REPO" --clobber >/dev/null; then
  record installer-asset DONE "install.sh attached to the GitHub release $TAG"
else
  record installer-asset FAILED "gh release upload install.sh failed"; FAILED=1
fi

# --- 2. packages ----------------------------------------------------------------
rm -rf dist/packages
if dart tool/ci/package_cli.dart --version "$VERSION" --assets dist --out dist/packages; then
  record packages DONE "dist/packages"
else
  # Not fatal by itself: a format or architecture that cannot be built (the arm64
  # asset rebuilt on an x86 machine, say) is named in the output above and in the
  # summary, and what was built is still published.
  record packages FAILED "some packages were not built (see above); the rest are published"
  FAILED=1
fi

# The Flatpak repository is built in a container (build_flatpak.sh) before the repositories are published.
if ! skipped flatpak; then
  if tool/linux-packages/build_flatpak.sh dist/packages/flatpak; then record flatpak-build DONE "signed ostree repository"
  else record flatpak-build FAILED "tool/linux-packages/build_flatpak.sh failed"; FAILED=1; rm -rf dist/packages/flatpak; fi
fi

# The download site takes the tarball, the AppImage and the Nix payload together.
rm -rf dist/packages/dl; mkdir -p dist/packages/dl
cp dist/packages/tarball/*.tar.gz dist/packages/appimage/*.AppImage dist/packages/nix/*/*.tar.gz dist/packages/dl/ 2>/dev/null

# --- 3. signed repositories -----------------------------------------------------
if skipped repos; then record repositories SKIPPED "--skip"; else
  if tool/publish_linux_packages.sh "$TAG" dist/packages; then record repositories DONE "apt rpm pacman apk dl"
  else record repositories FAILED "see tool/publish_linux_packages.sh output"; FAILED=1; fi
fi

# --- 3b. Nix flake (its payload is on the download site by now) ---------------------
NIXDIR="$(ls -d dist/packages/nix/*-nix 2>/dev/null | head -1)"
if skipped nix; then record nix SKIPPED "--skip"
elif [[ -z "$NIXDIR" ]]; then record nix FAILED "no flake was built"; FAILED=1
elif tool/ci/nix_publish.sh "$VERSION" "$NIXDIR"; then record nix DONE "github:Danroyal001/dartvel-nix"
else record nix FAILED "tool/ci/nix_publish.sh failed"; FAILED=1; fi

# --- 4. Snap Store --------------------------------------------------------------
SNAP="$(ls dist/packages/snap/*_amd64.snap 2>/dev/null | head -1)"
if skipped snap; then record snap SKIPPED "--skip"
elif [[ -z "$SNAP" ]]; then record snap FAILED "no .snap was built"; FAILED=1
elif ! command -v snapcraft >/dev/null 2>&1; then
  record snap BLOCKED "snapcraft is not installed here (sudo snap install snapcraft --classic)"; BLOCKED=1
elif ! snapcraft whoami >/dev/null 2>&1 && [[ -z "${SNAPCRAFT_STORE_CREDENTIALS:-}" ]]; then
  record snap BLOCKED "no Snap Store login: the owner signs in at snapcraft.io, then 'snapcraft export-login' (docs/releasing.md)"; BLOCKED=1
else
  ok=1
  for file in dist/packages/snap/*.snap; do snapcraft upload --release=stable "$file" || ok=0; done
  [[ $ok -eq 1 ]] && record snap DONE "uploaded and released to stable" || { record snap FAILED "snapcraft upload failed (classic confinement not yet approved?)"; FAILED=1; }
fi

# --- 5. AUR ---------------------------------------------------------------------
if skipped aur; then record aur SKIPPED "--skip"; else
  tool/ci/aur_publish.sh "$VERSION"; code=$?
  case $code in
    0) record aur DONE "dartvel-bin $VERSION" ;;
    3) record aur BLOCKED "no AUR account/key (AUR_SSH_KEY_FILE in agent-secrets.env)"; BLOCKED=1 ;;
    *) record aur FAILED "aur_publish.sh exit $code"; FAILED=1 ;;
  esac
fi

# --- 6. container image ---------------------------------------------------------
if skipped docker; then record docker SKIPPED "--skip"; else
  if ! gh auth status 2>&1 | grep -q write:packages; then
    record docker BLOCKED "the GitHub token lacks write:packages (gh auth refresh -s write:packages; docker login ghcr.io)"; BLOCKED=1
  elif tool/linux-packages/publish_image.sh "$VERSION" dist/packages/docker-distroless; then record docker DONE "ghcr.io/danroyal001/dartvel:$VERSION"
  else record docker FAILED "publish_image.sh failed"; FAILED=1; fi
fi

echo; echo "---- summary for $TAG ----"
for row in "${SUMMARY[@]}"; do
  IFS='|' read -r channel state detail <<<"$row"
  case "$state" in DONE) green "$(printf '%-14s %-8s %s' "$channel" "$state" "$detail")" ;;
    BLOCKED) printf '\033[33m%s\033[0m\n' "$(printf '%-14s %-8s %s' "$channel" "$state" "$detail")" ;;
    FAILED) red "$(printf '%-14s %-8s %s' "$channel" "$state" "$detail")" ;;
    *) dim "$(printf '%-14s %-8s %s' "$channel" "$state" "$detail")" ;; esac
done
[[ $FAILED -eq 1 ]] && exit 1
[[ $BLOCKED -eq 1 ]] && exit 3
exit 0
