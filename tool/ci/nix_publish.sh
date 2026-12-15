#!/usr/bin/env bash
#
# Publish the Nix flake for a release to its own public repository,
# github.com/Danroyal001/dartvel-nix (docs/packaging/nix.md).
#
#   tool/ci/nix_publish.sh <version> <flake dir> [--dry-run]
#
# <flake dir> is dartvel-<version>-nix/ as `tool/ci/package_cli.dart` wrote it
# (flake.nix, default.nix, sources.json with the payload's url and hash). The
# payload itself is already on https://dl.dartvel.dev/releases/v<version>/ (the
# repositories step of tool/release_linux_packages.sh publishes it first), and
# this script checks that the file served there has the hash sources.json names
# before it pushes anything. The repository is created (public: a flake has to
# be fetchable by `nix run github:...`) when it does not exist. Every release is
# one commit, tagged v<version>; the tree only ever holds the newest flake.
#
set -euo pipefail

VERSION=""; DIR=""; DRY=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) DRY=1; shift ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *) if [[ -z "$VERSION" ]]; then VERSION="${1#v}"; else DIR="$1"; fi; shift ;;
  esac
done
[[ -n "$VERSION" && -d "$DIR" ]] || { echo "usage: tool/ci/nix_publish.sh <version> <flake dir> [--dry-run]" >&2; exit 2; }
DIR="$(cd "$DIR" && pwd)"
for file in flake.nix default.nix sources.json; do
  [[ -f "$DIR/$file" ]] || { echo "$DIR/$file is missing" >&2; exit 1; }
done
grep -q "\"version\": \"$VERSION\"" "$DIR/sources.json" || { echo "sources.json is not version $VERSION" >&2; exit 1; }

# The payload the flake downloads must be there, with the hash the flake pins.
url="$(grep -o '"url": *"[^"]*"' "$DIR/sources.json" | head -1 | cut -d'"' -f4)"
hash="$(grep -o '"hash": *"[^"]*"' "$DIR/sources.json" | head -1 | cut -d'"' -f4)"
[[ -n "$url" && -n "$hash" ]] || { echo "sources.json has no url and hash (package_cli.dart writes them)" >&2; exit 1; }
served="sha256-$(curl -fsSL "$url" | openssl dgst -sha256 -binary | base64)"
[[ "$served" == "$hash" ]] || { echo "$url serves $served, not $hash: publish the download site first" >&2; exit 1; }
echo "payload ok: $url"
[[ $DRY -eq 1 ]] && { echo "dry run: nothing pushed"; exit 0; }

REPO="Danroyal001/dartvel-nix"
if ! gh repo view "$REPO" >/dev/null 2>&1; then
  gh repo create "$REPO" --public --description "Nix flake for the Dartvel command line (nix run github:$REPO)" >/dev/null
  echo "created public repository $REPO"
fi
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
if git ls-remote --exit-code "https://github.com/$REPO.git" HEAD >/dev/null 2>&1; then
  git clone -q "https://github.com/$REPO.git" "$work/repo"
else
  git init -q -b main "$work/repo"
  git -C "$work/repo" remote add origin "https://github.com/$REPO.git"
fi
cd "$work/repo"
git config user.name Danroyal001; git config user.email danroyaleffiong@gmail.com
cp "$DIR/flake.nix" "$DIR/default.nix" "$DIR/sources.json" .
# A flake fetched as github:... needs a committed lock file (nix will not write one
# into a remote flake). It is made once, with nix in a container, and kept: the repository
# keeps flake.lock between releases, so nixpkgs only moves when the owner updates it.
if [[ ! -f flake.lock ]]; then
  chmod 777 .
  docker run --rm -v "$PWD:/work" -w /work nixos/nix sh -c 'git config --global --add safe.directory /work; nix --extra-experimental-features "nix-command flakes" flake lock; chmod -R a+rwX /work'
  [[ -f flake.lock ]] || { echo "could not create flake.lock" >&2; exit 1; }
fi
cat > README.md <<README
# dartvel-nix

Nix flake for the [Dartvel](https://dartvel.dev) command line. Written by
\`dartvel build linux --format nix\` at every release; the binary is downloaded from
https://dl.dartvel.dev and checked against the hash in \`sources.json\`.

    nix run github:$REPO -- --version
    nix profile install github:$REPO

Dartvel's licence (FSL-1.1-MIT) is unfree to Nix; the flake allows exactly this one
package, so no global \`allowUnfree\` is needed. Linux x86_64 only for now.
README
git add -A
if git diff --cached --quiet; then echo "nothing changed in $REPO"; else
  git commit -q -m "Dartvel $VERSION"
  git tag "v$VERSION" >/dev/null 2>&1 || true   # a release tag is never moved
  git push -q origin HEAD:main
  git push -q origin "v$VERSION" 2>/dev/null || true
  echo "pushed $REPO at v$VERSION"
fi
