#!/bin/sh
# Installs the Dartvel command line on any Linux (x86_64 or aarch64).
#
#   curl -fsSL https://dl.dartvel.dev/install.sh | sh
#   curl -fsSL https://dl.dartvel.dev/install.sh | sh -s -- --version 3.50.4
#
# On a fresh Debian or Ubuntu server (x86_64 or aarch64), as root, one command
# installs the CLI and provisions the machine from the project's
# dartvel.infra.<environment>: Caddy with certificates, the firewall, the
# database server and the application's role, and the service units:
#
#   curl -fsSL https://dl.dartvel.dev/install.sh | sh -s -- --provision production --project /srv/shop
#
# It downloads the release tarball and SHA256SUMS, checks that SHA256SUMS is
# signed by the Dartvel release key (fingerprint below, checked after the key
# is fetched, so a swapped key file is refused), checks the tarball against
# it, and only then installs: to ~/.local by default, to /usr/local with
# --system. Distribution packages are better where you have one (apt, dnf,
# pacman, apk, snap); see https://dartvel.dev/docs.
set -eu

NAME=dartvel
BASE=${DARTVEL_DL_URL:-https://dl.dartvel.dev}
# The Dartvel release signing key. DARTVEL_KEY_FINGERPRINT replaces it for a
# mirror that signs with its own key; that is announced on every run.
PINNED_FINGERPRINT='90E5 4154 9E54 A48B 5834 D976 C249 694E 4FAB D2A8'
FINGERPRINT=${DARTVEL_KEY_FINGERPRINT:-$PINNED_FINGERPRINT}
FINGERPRINT=$(printf '%s' "$FINGERPRINT" | tr -d ' ' | tr 'a-f' 'A-F')

version=''
prefix=''
system=0
verify=1
uninstall=0
provision=''
project=''

say() { printf '%s\n' "$*"; }
die() { printf '%s: %s\n' "$NAME-install" "$*" >&2; exit 1; }

usage() {
  cat <<USAGE
usage: install.sh [--version X.Y.Z] [--prefix DIR] [--system] [--no-verify] [--uninstall]
                  [--provision ENVIRONMENT [--project DIR]]

  --version X.Y.Z  install that release instead of the latest
  --prefix DIR     install under DIR (default: ~/.local)
  --system         install under /usr/local (uses sudo when you are not root)
  --no-verify      do not check the release signature. The checksum is still
                   checked, but it only catches a damaged download: it cannot
                   tell you the server was tampered with. Needed when gpg is
                   not installed.
  --uninstall      remove what an earlier install put under the prefix
  --provision ENV  after installing, provision this machine from the project's
                   dartvel.infra.ENV (runs `dartvel infra provision ENV --local`):
                   database server, firewall, Caddy and the service units.
                   Run it as root, or as a user sudo lets in without a password.
  --project DIR    the project to provision from (default: the current folder);
                   its pubspec.yaml and .env are read there

Environment: DARTVEL_DL_URL (mirror), DARTVEL_KEY_FINGERPRINT (that mirror's key).
USAGE
}

while [ $# -gt 0 ]; do
  case "$1" in
    --version) [ $# -ge 2 ] || die '--version needs a value'; version=$2; shift 2 ;;
    --version=*) version=${1#--version=}; shift ;;
    --prefix) [ $# -ge 2 ] || die '--prefix needs a folder'; prefix=$2; shift 2 ;;
    --prefix=*) prefix=${1#--prefix=}; shift ;;
    --system) system=1; shift ;;
    --no-verify) verify=0; shift ;;
    --uninstall) uninstall=1; shift ;;
    --provision) [ $# -ge 2 ] || die '--provision needs an environment'; provision=$2; shift 2 ;;
    --provision=*) provision=${1#--provision=}; shift ;;
    --project) [ $# -ge 2 ] || die '--project needs a folder'; project=$2; shift 2 ;;
    --project=*) project=${1#--project=}; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; die "unknown option $1" ;;
  esac
done

# A provision that cannot start is refused before anything is downloaded.
if [ -n "$provision" ]; then
  case "$provision" in
    *[!a-z0-9_-]*|'') die "\"$provision\" is not an environment name (lower-case letters, digits, - and _)" ;;
  esac
  [ -n "$project" ] || project=$(pwd)
  [ -f "$project/pubspec.yaml" ] || die "no pubspec.yaml in $project: --project names the Dartvel project to provision from"
elif [ -n "$project" ]; then
  die '--project goes with --provision'
fi

if [ -z "$prefix" ]; then
  if [ "$system" = 1 ] || [ "$(id -u)" = 0 ]; then
    prefix=/usr/local
  else
    [ -n "${HOME:-}" ] || die 'HOME is not set; give --prefix'
    prefix=$HOME/.local
  fi
fi

# Run a command as root when the prefix is the system's and we are not root.
as_root() {
  if [ "$system" = 1 ] && [ "$(id -u)" != 0 ]; then
    command -v sudo >/dev/null 2>&1 || die "--system needs root: run this as root, or install sudo"
    sudo "$@"
  else
    "$@"
  fi
}

if [ "$uninstall" = 1 ]; then
  script=$prefix/share/$NAME/uninstall.sh
  [ -f "$script" ] || die "nothing to remove: $script does not exist"
  as_root sh "$script"
  exit 0
fi

machine=$(uname -m)
case "$machine" in
  x86_64|amd64) arch=x86_64 ;;
  aarch64|arm64) arch=aarch64 ;;
  *) die "this machine is $machine, and Dartvel has Linux builds for x86_64 and aarch64." ;;
esac
[ "$(uname -s)" = Linux ] || die "$(uname -s) is not Linux; use the Homebrew formula or the GitHub release for other systems."

if command -v curl >/dev/null 2>&1; then
  fetch() { curl -fsSL --retry 3 -o "$2" "$1" || die "could not download $1"; }
elif command -v wget >/dev/null 2>&1; then
  fetch() { wget -q -O "$2" "$1" || die "could not download $1"; }
else
  die 'curl or wget is needed to download Dartvel.'
fi

work=$(mktemp -d "${TMPDIR:-/tmp}/$NAME-install.XXXXXX")
trap 'rm -rf "$work"' EXIT HUP INT TERM

if [ -z "$version" ]; then
  fetch "$BASE/latest" "$work/latest"
  version=$(tr -d ' \t\r\n' < "$work/latest")
fi
case "$version" in
  [0-9]*.[0-9]*.[0-9]*) ;;
  *) die "\"$version\" is not a version like 3.50.4" ;;
esac
case "$version" in
  *[!0-9A-Za-z.+-]*) die "\"$version\" is not a version like 3.50.4" ;;
esac

tarball=$NAME-$version-linux-$arch.tar.gz
release=$BASE/releases/v$version
say "Installing Dartvel $version for $arch under $prefix"
fetch "$release/$tarball" "$work/$tarball"
fetch "$release/SHA256SUMS" "$work/SHA256SUMS"

if [ "$verify" = 1 ]; then
  command -v gpg >/dev/null 2>&1 || die "gpg is not installed, so the release signature cannot be checked. Install gnupg, or run again with --no-verify to go on without checking it (the checksum alone only catches a damaged download)."
  fetch "$release/SHA256SUMS.asc" "$work/SHA256SUMS.asc"
  fetch "$BASE/dartvel.asc" "$work/dartvel.asc"
  if [ "$FINGERPRINT" != "$(printf '%s' "$PINNED_FINGERPRINT" | tr -d ' ')" ]; then
    say "Note: using the key fingerprint from DARTVEL_KEY_FINGERPRINT ($FINGERPRINT), not the Dartvel release key."
  fi
  GNUPGHOME=$work/gnupg
  export GNUPGHOME
  mkdir "$GNUPGHOME"
  chmod 700 "$GNUPGHOME"
  gpg --batch --quiet --import "$work/dartvel.asc" 2>/dev/null || die "$BASE/dartvel.asc is not a key gpg can read"
  primary=$(gpg --batch --with-colons --fingerprint 2>/dev/null | awk -F: '$1 == "fpr" { print $10; exit }')
  if [ "$primary" != "$FINGERPRINT" ]; then
    die "the key at $BASE/dartvel.asc has fingerprint ${primary:-none}, not $FINGERPRINT. It was not used and nothing was installed."
  fi
  status=$(gpg --batch --status-fd 1 --verify "$work/SHA256SUMS.asc" "$work/SHA256SUMS" 2>/dev/null || true)
  signer=$(printf '%s\n' "$status" | awk '$2 == "VALIDSIG" { print $NF; exit }')
  if [ "$signer" != "$FINGERPRINT" ]; then
    die "the signature on SHA256SUMS is not valid for the Dartvel release key. Nothing was installed."
  fi
  say "Signature: Good signature on SHA256SUMS from key $FINGERPRINT"
else
  say 'Signature: NOT verified (--no-verify). The checksum below only rules out a damaged download.'
fi

expected=$(awk -v f="$tarball" '$2 == f || $2 == "*" f { print $1; exit }' "$work/SHA256SUMS")
[ -n "$expected" ] || die "SHA256SUMS has no checksum for $tarball. Nothing was installed."
if command -v sha256sum >/dev/null 2>&1; then
  actual=$(sha256sum "$work/$tarball" | cut -d ' ' -f 1)
elif command -v shasum >/dev/null 2>&1; then
  actual=$(shasum -a 256 "$work/$tarball" | cut -d ' ' -f 1)
elif command -v openssl >/dev/null 2>&1; then
  actual=$(openssl dgst -sha256 "$work/$tarball" | sed 's/^.*= //')
else
  die 'sha256sum, shasum or openssl is needed to check the download.'
fi
if [ "$actual" != "$expected" ]; then
  die "checksum mismatch for $tarball: SHA256SUMS says $expected, the download is $actual. Nothing was installed."
fi
say "Checksum: $tarball matches SHA256SUMS"

mkdir "$work/unpacked"
tar -xzf "$work/$tarball" -C "$work/unpacked"
installer=$work/unpacked/$NAME-$version-linux-$arch/install.sh
[ -f "$installer" ] || die "$tarball does not contain install.sh"
as_root env PREFIX="$prefix" sh "$installer"

if [ -n "$provision" ]; then
  say "Provisioning this machine from $project (dartvel.infra.$provision)"
  cd "$project" || die "cannot enter $project"
  status=0
  "$prefix/bin/$NAME" infra provision "$provision" --local || status=$?
  exit "$status"
fi
