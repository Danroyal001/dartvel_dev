#!/usr/bin/env bash
#
# Push a Dartvel image (the contexts `dartvel build ... --format docker-distroless`
# wrote, one per architecture) as one multi-architecture image.
#
#   tool/linux-packages/publish_image.sh <version> <contexts-dir> [options]
#
#   <contexts-dir> holds dartvel-<version>-amd64-distroless/ and
#                  dartvel-<version>-arm64-distroless/ (the build output).
#   --image <ref>  repository to push to (default ghcr.io/danroyal001/dartvel)
#   --no-latest    do not move the :latest tag
#   --dry-run      print every command, run none of them
#
# The Dockerfile has no RUN step, so both architectures build on one machine
# with no emulation (buildx, `--platform`). Each is pushed under an
# architecture tag and the two are joined into <version> (and latest).
#
# Account side, done once by the owner, not by this script:
#   * the GitHub token needs the write:packages scope
#     (`gh auth refresh -s write:packages -h github.com`, a browser step), and
#     `docker login ghcr.io` must have been run with it;
#   * a package pushed for the first time is PRIVATE. The Dartvel CLI image is
#     public: set it under github.com/users/Danroyal001/packages/container/dartvel/settings
#     ("Change visibility"; there is no API for it). An application's image keeps the
#     private default.
set -euo pipefail

usage() { sed -n '3,24p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }

[[ $# -ge 2 ]] || usage
version="$1"; contexts="$2"; shift 2
image="ghcr.io/danroyal001/dartvel"
latest=1
dry=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --image) image="$2"; shift 2 ;;
    --no-latest) latest=0; shift ;;
    --dry-run) dry=1; shift ;;
    *) echo "unknown argument: $1" >&2; usage ;;
  esac
done

version="${version#v}"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]] || { echo "not a version: $version" >&2; exit 2; }

run() { if [[ $dry -eq 1 ]]; then printf '+'; printf ' %q' "$@"; printf '\n'; else "$@"; fi; }

for arch in amd64 arm64; do
  [[ -f "$contexts/dartvel-$version-$arch-distroless/Dockerfile" ]] \
    || { echo "missing $contexts/dartvel-$version-$arch-distroless (build it for $arch first)" >&2; exit 1; }
done

if [[ $dry -eq 0 ]]; then
  docker buildx version >/dev/null 2>&1 || { echo "docker buildx is required (https://docs.docker.com/go/buildx/)" >&2; exit 1; }
  registry="${image%%/*}"
  grep -q "\"$registry\"" "$HOME/.docker/config.json" 2>/dev/null \
    || { echo "not logged in to $registry: docker login $registry" >&2; exit 1; }
fi

source_url="https://github.com/Danroyal001/dartvel_dev"
for arch in amd64 arm64; do
  run docker buildx build \
    --platform "linux/$arch" \
    --provenance=false \
    --label "org.opencontainers.image.source=$source_url" \
    --tag "$image:$version-$arch" \
    --push \
    "$contexts/dartvel-$version-$arch-distroless"
done

tags=(--tag "$image:$version")
[[ $latest -eq 1 ]] && tags+=(--tag "$image:latest")
run docker buildx imagetools create "${tags[@]}" "$image:$version-amd64" "$image:$version-arm64"

if [[ $dry -eq 0 ]]; then
  docker buildx imagetools inspect "$image:$version"
fi
exit 0
