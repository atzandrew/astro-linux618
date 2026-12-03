#!/usr/bin/env bash
# Build PanVK v9 on Hydra (arm64, rootless podman). Run on Hydra from
# ~/Build/panvk-v9/scripts (sync-to-hydra.sh puts it there).
#   build.sh           incremental build (configures on first run)
#   build.sh clean     drop the build dir first
#   JOBS=N build.sh    parallel jobs (default 4: Hydra has 15 GB RAM)
# Results: ~/Build/panvk-v9/out/{build.log,stage/var/tmp/panvk-v9}.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-$HOME/Build/panvk-v9}
MESA=$WORK/mesa-fourfectvk
IMAGE=panvk-v9-build

[ -d "$MESA/.git" ] || { echo "no Mesa tree at $MESA"; exit 1; }
[ "${1-}" = clean ] && rm -rf "$WORK/build"
mkdir -p "$WORK/build" "$WORK/out"

if ! podman image exists "$IMAGE"; then
    echo "==> building the $IMAGE image (once)"
    podman build -t "$IMAGE" -f "$HERE/Containerfile" "$HERE"
fi

echo "==> building $(git -C "$MESA" log --oneline -1)"
podman run --rm --security-opt label=disable \
    -e JOBS="${JOBS:-4}" \
    -v "$MESA:/src:ro" -v "$WORK/build:/build" -v "$WORK/out:/out" \
    -v "$HERE/build-in-container.sh:/run.sh:ro" \
    "$IMAGE" bash /run.sh
