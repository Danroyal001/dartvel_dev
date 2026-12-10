#!/usr/bin/env bash
#
# Publish the AUR package dartvel-bin for a release.
#
#   tool/ci/aur_publish.sh <version> [--dry-run] [--release N]
#
# Writes PKGBUILD and .SRCINFO from the release's own SHA256SUMS and LICENSE
# (tool/ci/aur_package.dart), then commits them to
# ssh://aur@aur.archlinux.org/dartvel-bin.git and pushes. The AUR holds only the
# recipe; users' machines download the binary from the GitHub release and
# check it against the digest written here.
#
# --dry-run generates and prints both files and stops: it needs no account.
# A real run needs an AUR account whose SSH public key is registered in its
# profile (https://aur.archlinux.org/register). Put the private key's path in
# ~/.config/agent-secrets.env as AUR_SSH_KEY_FILE=... (mode 600 file, key not in
# git). Until that exists this script stops, saying so, and changes nothing.
#
set -euo pipefail

VERSION=""
DRY_RUN=0
RELEASE=1
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --release) RELEASE="$2"; shift ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *) VERSION="${1#v}" ;;
  esac
  shift
done
[[ -n "$VERSION" ]] || { echo "usage: aur_publish.sh <version> [--dry-run] [--release N]" >&2; exit 2; }

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
REPO_URL="https://github.com/Danroyal001/dartvel_dev"
AUR_REMOTE="ssh://aur@aur.archlinux.org/dartvel-bin.git"
DART="${DART:-dart}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "-> fetching SHA256SUMS and LICENSE of v$VERSION"
curl -fsSL -o "$WORK/SHA256SUMS" "$REPO_URL/releases/download/v$VERSION/SHA256SUMS" \
  || { echo "v$VERSION has no SHA256SUMS release asset; publish the GitHub release first." >&2; exit 1; }
curl -fsSL -o "$WORK/LICENSE" "https://raw.githubusercontent.com/Danroyal001/dartvel_dev/v$VERSION/LICENSE" \
  || { echo "could not read LICENSE at tag v$VERSION" >&2; exit 1; }

# The arm64 asset is included only when its launcher really is arm64: a
# release built on an x86-64 host once carried an x86-64 launcher inside the
# arm64 file, and an AUR package for aarch64 built from it installs and fails.
ARCHES="${AUR_ARCHES:-x86_64,aarch64}"
"$DART" "$ROOT/tool/ci/aur_package.dart" "$VERSION" "$WORK/SHA256SUMS" "$WORK/LICENSE" "$WORK/recipe" \
  --release "$RELEASE" --arch "$ARCHES"

if [[ $DRY_RUN -eq 1 ]]; then
  echo
  echo "---- PKGBUILD ----"; cat "$WORK/recipe/PKGBUILD"
  echo "---- .SRCINFO ----"; cat "$WORK/recipe/.SRCINFO"
  echo
  echo "Dry run only: nothing was pushed."
  exit 0
fi

# The account gate. Never create an account here: the owner registers one.
KEY="${AUR_SSH_KEY_FILE:-}"
if [[ -z "$KEY" && -f "$HOME/.config/agent-secrets.env" ]]; then
  KEY="$(grep -E '^AUR_SSH_KEY_FILE=' "$HOME/.config/agent-secrets.env" | head -1 | cut -d= -f2- | sed -E "s/^['\"]//; s/['\"]\$//" || true)"
fi
if [[ -z "$KEY" || ! -f "$KEY" ]]; then
  cat >&2 <<'MSG'
No AUR account is configured, so nothing was pushed.

What is needed (once, by the owner):
  1. Register at https://aur.archlinux.org/register with an SSH public key.
  2. Put the matching private key on this machine and add
       AUR_SSH_KEY_FILE=/path/to/that/key
     to ~/.config/agent-secrets.env.
Then run this script again (tool/ci/aur_publish.sh --dry-run shows what it would push).
MSG
  exit 3
fi

export GIT_SSH_COMMAND="ssh -i $KEY -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=accept-new"
if ! ssh -i "$KEY" -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=accept-new aur@aur.archlinux.org help >/dev/null 2>&1; then
  echo "The AUR refused the key $KEY: is its public half registered in the AUR profile?" >&2
  exit 3
fi

echo "-> cloning $AUR_REMOTE"
git clone --quiet "$AUR_REMOTE" "$WORK/aur" 2>&1 | grep -v 'empty repository' || true
cd "$WORK/aur"
git checkout --quiet -B master
git config user.name Danroyal001
git config user.email danroyaleffiong@gmail.com
cp "$WORK/recipe/PKGBUILD" "$WORK/recipe/.SRCINFO" .
git add PKGBUILD .SRCINFO
if git diff --cached --quiet; then
  echo "The AUR already has dartvel-bin $VERSION-$RELEASE; nothing to push."
  exit 0
fi
git commit --quiet -m "Update to $VERSION-$RELEASE"
git push origin master
echo "Pushed dartvel-bin $VERSION-$RELEASE to the AUR."
