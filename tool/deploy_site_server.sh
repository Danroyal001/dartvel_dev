#!/usr/bin/env bash
# Deploys dartvel.dev: builds the site as a web-server binary, installs it
# beside the previous ones, swaps it in atomically, restarts the service and
# checks that it serves. A release that fails its checks stays live and the
# script exits non-zero: fix forward (owner, 3 Dec 2026: never roll back
# unasked). --rollback is there for when the owner asks for one.
#
#   tool/deploy_site_server.sh               build, then deploy
#   tool/deploy_site_server.sh --skip-build  deploy sites/dartvel_site/build/server as it is
#   tool/deploy_site_server.sh --rollback    go back to the previous release
#
# Layout under $DARTVEL_SITE_ROOT (default /srv/dartvel.dev):
#
#   releases/<stamp>-<sha>/server   every release installed, newest five kept
#   current -> releases/...         what the service runs
#   data/                           DARTVEL_DATA_DIR: the SQLite database with
#                                   the Studio account and grant; never touched
#
# The service is the systemd unit dartvel-site (Restart=always). The script
# restarts it by signalling its main process, which the unit's own user may
# do, so a deploy needs no sudo: systemd starts the process again, on the
# binary `current` now points at.
set -euo pipefail

ROOT="${DARTVEL_SITE_ROOT:-/srv/dartvel.dev}"
PORT="${DARTVEL_SITE_PORT:-8740}"
UNIT="${DARTVEL_SITE_UNIT:-dartvel-site}"
KEEP=5
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SITE="$REPO/sites/dartvel_site"
SERVER="${DARTVEL_SITE_SERVER:-$SITE/build/server}"
BASE="http://127.0.0.1:$PORT"

say() { printf 'deploy: %s\n' "$*"; }
die() { printf 'deploy: %s\n' "$*" >&2; exit 1; }

restart() {
  local pid
  pid="$(systemctl show -p MainPID --value "$UNIT" 2>/dev/null || echo 0)"
  if [ "${pid:-0}" != 0 ]; then
    kill -TERM "$pid"
    # Wait for that process to go, so the check below is of the new one.
    for _ in $(seq 1 30); do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
  else
    systemctl start "$UNIT" 2>/dev/null || sudo -n systemctl start "$UNIT"
  fi
}

healthy() {
  local i
  for i in $(seq 1 90); do
    curl -sf -o /dev/null "$BASE/sitemap.xml" && break
    sleep 1
  done
  # Every page in the sitemap rendered on the server with its title, meta
  # description and crawler text; Studio answering a stranger as an unknown
  # path; the image endpoint resizing.
  dart "$REPO/tool/ci/server_pages_check.dart" "$BASE"
}

activate() {
  # A symlink replaced by rename is never missing, even for an instant.
  ln -sfn "$1" "$ROOT/current.next"
  mv -Tf "$ROOT/current.next" "$ROOT/current"
}

previous_release() {
  local now
  now="$(readlink -f "$ROOT/current" || true)"
  ls -1d "$ROOT"/releases/*/ 2>/dev/null | sed 's#/$##' | sort | grep -vxF "$now" | tail -1
}

mode=deploy
case "${1:-}" in
  --skip-build) mode=skip-build ;;
  --rollback) mode=rollback ;;
  "") ;;
  *) die "unknown option $1" ;;
esac

[ -d "$ROOT/releases" ] || die "$ROOT/releases does not exist; see sites/dartvel_site/README.md"

# The page check below runs on this repository's Dart. A Dart under the floor
# the root pubspec declares cannot read the repository, so the check would
# fail for a reason that has nothing to do with the site -- after the switch.
# 5 Dec 2026: the machine's Dart 3.13 did exactly that to the 3.50.0 deploy.
floor="$(sed -nE 's/^[[:space:]]*sdk:[[:space:]]*["'"'"']?>=([0-9.]+).*/\1/p' "$REPO/pubspec.yaml" | head -1)"
have="$(dart --version 2>&1 | sed -nE 's/.*Dart SDK version: ([0-9]+\.[0-9]+\.[0-9]+).*/\1/p' | head -1)"
if [ -n "$floor" ] && { [ -z "$have" ] || [ "$(printf '%s\n%s\n' "$floor" "$have" | sort -V | head -1)" != "$floor" ]; }; then
  die "dart on PATH is ${have:-missing}; this repository needs Dart >= $floor (put the matching Flutter's bin first on PATH). Nothing was installed."
fi

if [ "$mode" = rollback ]; then
  prev="$(previous_release)"
  [ -n "$prev" ] || die "no earlier release to go back to"
  say "rolling back to $prev"
  activate "$prev"
  restart
  healthy || die "the previous release does not answer either"
  say "rolled back"
  exit 0
fi

if [ "$mode" = deploy ]; then
  say "building the site as a web-server binary"
  (cd "$SITE" && flutter pub get >/dev/null && dart run dartvel_cli:dartvel build web-server)
fi
[ -x "$SERVER" ] || die "no $SERVER"

# Nothing to deploy when the build made the binary that is already live:
# same bytes, same site. A restart would only cost the gap and the checks.
live_binary="$(readlink -f "$ROOT/current" 2>/dev/null || true)/server"
if [ "$mode" != rollback ] && [ -f "$live_binary" ] && cmp -s "$SERVER" "$live_binary"; then
  say "the build is byte for byte the live release ($(readlink -f "$ROOT/current")); nothing to deploy"
  exit 0
fi
# What the build changed (build/dartvel_build_changes.json): which steps ran
# and which routes' server documents differ from the last build's.
changes="$(dirname "$SERVER")/dartvel_build_changes.json"
if [ -f "$changes" ]; then
  say "build changes: $(tr -d '\n ' < "$changes" | cut -c1-400)"
fi

sha="$(git -C "$REPO" rev-parse --short=8 HEAD)"
release="$ROOT/releases/$(date -u +%Y%m%d%H%M%S)-$sha"
mkdir -p "$release"
cp "$SERVER" "$release/server.tmp"
chmod 755 "$release/server.tmp"
mv "$release/server.tmp" "$release/server"

before="$(readlink -f "$ROOT/current" || true)"
say "installing $release"
activate "$release"
restart
if ! healthy; then
  say "the new release failed its checks"
  journalctl -u "$UNIT" -n 30 --no-pager 2>/dev/null || true
  # Kept live: fix forward. The previous release is $before; `--rollback`
  # goes back to it when the owner asks for that.
  say "kept live: $release (previous: ${before:-none}); fix forward"
  exit 1
fi

# The newest $KEEP releases stay, and always the one running.
ls -1d "$ROOT"/releases/*/ | sed 's#/$##' | sort | head -n -"$KEEP" | while read -r old; do
  [ "$old" = "$(readlink -f "$ROOT/current")" ] || rm -rf "$old"
done
say "live: $release on $BASE"
