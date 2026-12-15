#!/usr/bin/env bash
#
# Publish a release's Linux packages to the signed apt, dnf, pacman, apk, download and Flatpak
# repositories (apt, rpm, arch, apk, dl and flatpak .dartvel.dev).
#
#   tool/publish_linux_packages.sh v3.50.4 dist/packages
#   tool/publish_linux_packages.sh v3.50.4 dist/packages --only apt,rpm
#   tool/publish_linux_packages.sh --verify-only
#
# Builds and downloads nothing: it takes the packages already built, in
# <dir>/deb, <dir>/rpm, <dir>/pacman, <dir>/apk (each holding both
# architectures), <dir>/dl (tarballs, AppImages, nix payloads) and <dir>/flatpak
# (repo/ and dartvel.flatpakrepo), and runs the repository tools in that order. Each tool builds
# the new state in a staging directory next to the live repository, verifies
# signatures, indexes and packages, and only then swaps it in with one rename
# (tool/ci/repo_publish.dart), so a run that fails leaves that repository as it
# was. The repositories are separate: a failure in one stops the run and
# says which were already published, and re-running is safe (it replaces a
# package of the same name and version and rebuilds every index).
#
# Runs on the server that hosts the repositories: the signing key lives there
# (~/.config/dartvel-apt/gnupg, passphrase DARTVEL_APT_GPG_PASSPHRASE in
# ~/.config/agent-secrets.env; the apk key in ~/.config/dartvel-apk).
# docs/linux-package-repositories.md describes the repositories and recovery.
#
set -uo pipefail
SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
cd "$(dirname "$SELF")/.." || exit 1

TAG=""
DIR=""
ONLY="apt,rpm,arch,apk,dl,flatpak"
VERIFY_ONLY=0
KEEP=10
while [[ $# -gt 0 ]]; do
  case "$1" in
    --only) ONLY="$2"; shift 2 ;;
    --keep) KEEP="$2"; shift 2 ;;
    --verify-only) VERIFY_ONLY=1; shift ;;
    -h|--help) sed -n "2,24p" "$SELF" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "unknown argument: $1" >&2; exit 2 ;;
    *) if [[ -z "$TAG" ]]; then TAG="$1"; elif [[ -z "$DIR" ]]; then DIR="$1"; else echo "unexpected argument: $1" >&2; exit 2; fi; shift ;;
  esac
done

red()   { printf '\033[31m%s\033[0m\n' "$*"; }
green() { printf '\033[32m%s\033[0m\n' "$*"; }
fail()  { red "$*"; exit 1; }

# dart: the Flutter SDK's, found the way publish.sh finds it.
for candidate in "${FLUTTER_ROOT:-}" "$HOME/sdk/flutter-3.50.2" /workspaces/.toolchains/flutter "$HOME/flutter" /opt/flutter; do
  if [[ -n "$candidate" && -x "$candidate/bin/dart" ]]; then PATH="$candidate/bin:$PATH"; export PATH; break; fi
done
command -v dart >/dev/null 2>&1 || fail "no dart on PATH and no Flutter SDK found. Set FLUTTER_ROOT."

# Only the passphrase is taken from the secrets file, not the whole file.
if [[ -z "${DARTVEL_APT_GPG_PASSPHRASE:-}" && -f "$HOME/.config/agent-secrets.env" ]]; then
  DARTVEL_APT_GPG_PASSPHRASE="$(grep '^DARTVEL_APT_GPG_PASSPHRASE=' "$HOME/.config/agent-secrets.env" | cut -d= -f2-)"
  export DARTVEL_APT_GPG_PASSPHRASE
fi

want() { [[ ",$ONLY," == *",$1,"* ]]; }

if [[ $VERIFY_ONLY -eq 1 ]]; then
  status=0
  want apt  && { dart tool/ci/apt_repository.dart  --verify-only || status=1; }
  want rpm  && { dart tool/ci/rpm_repository.dart  --verify-only || status=1; }
  want arch && { dart tool/ci/arch_repository.dart --verify-only || status=1; }
  want apk  && { dart tool/ci/apk_repository.dart  --verify-only || status=1; }
  want dl   && { dart tool/ci/dl_repository.dart   --verify-only || status=1; }
  exit $status
fi

[[ -n "$TAG" && -n "$DIR" ]] || fail "usage: tool/publish_linux_packages.sh <tag> <packages dir> [--only apt,rpm,arch,apk,dl,flatpak] [--keep N]"
[[ -d "$DIR" ]] || fail "$DIR is not a directory"
[[ -n "${DARTVEL_APT_GPG_PASSPHRASE:-}" ]] || fail "DARTVEL_APT_GPG_PASSPHRASE is not set and ~/.config/agent-secrets.env does not hold it (this runs on the server that holds the signing key)"
VERSION="${TAG#v}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+([-+~.][0-9A-Za-z.~+-]+)?$ ]] || fail "'$TAG' is not a release tag such as v3.50.4"

# A package of another release in this directory would be published under this
# tag: refuse before anything is signed.
# deb and rpm take the version as written (a pre-release 3.51.0-beta.1 is 3.51.0~beta.1 there);
# the check is on the numeric part only, which is the same in every format.
NUMERIC="${VERSION%%[-+~]*}"
check_versions() {
  local sub="$1" bad=0 file
  while IFS= read -r file; do
    [[ "$(basename "$file")" == *"$NUMERIC"* ]] || { red "  $file does not carry version $NUMERIC"; bad=1; }
  done < <(find "$DIR/$sub" -maxdepth 2 -type f \( -name '*.deb' -o -name '*.rpm' -o -name '*.pkg.tar.*' -o -name '*.apk' \) ! -name '*.sig')
  return $bad
}

published=()
run() {
  local name="$1" sub="$2"; shift 2
  want "$name" || return 0
  if [[ ! -d "$DIR/$sub" ]] || [[ -z "$(find "$DIR/$sub" -maxdepth 2 -type f ! -name '*.sig' 2>/dev/null | head -1)" ]]; then
    red "$name: no packages in $DIR/$sub, skipped"
    return 0
  fi
  echo "-- $name ($DIR/$sub)"
  check_versions "$sub" || fail "$name: packages of another release are in $DIR/$sub; nothing published for $name"
  if "$@"; then
    published+=("$name")
    green "   $name published"
  else
    red "$name FAILED; its live repository is unchanged. Already published: ${published[*]:-nothing}. Fix it and re-run with --only $name (and the repositories after it)."
    exit 1
  fi
}

run apt  deb    dart tool/ci/apt_repository.dart  --debs "$DIR/deb"    --keep "$KEEP"
run rpm  rpm    dart tool/ci/rpm_repository.dart  --rpms "$DIR/rpm"    --keep "$KEEP"
run arch pacman dart tool/ci/arch_repository.dart --pkgs "$DIR/pacman" --keep "$KEEP"
run apk  apk    dart tool/ci/apk_repository.dart  --apks "$DIR/apk"    --keep "$KEEP"
run dl   dl     dart tool/ci/dl_repository.dart   --version "$VERSION" --files "$DIR/dl" --keep 20
run flatpak flatpak dart tool/ci/flatpak_repository.dart --repo "$DIR/flatpak/repo" --repo-file "$DIR/flatpak/dartvel.flatpakrepo"

echo
green "Published $TAG to: ${published[*]:-nothing}"
