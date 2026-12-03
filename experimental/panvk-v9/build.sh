#!/usr/bin/env bash
# Build a PanVK tree on Hydra (arm64, rootless podman). Run on Hydra from
# ~/Build/panvk-v9/scripts (sync-to-hydra.sh puts it there).
#   build.sh               our tree: mesa-fourfectvk -> build/, out/,
#                          installed on the Astro as /var/tmp/panvk-v9
#   VARIANT=t70 build.sh   another tree: mesa-t70 -> build-t70/, out-t70/,
#                          /var/tmp/panvk-t70 (so both can sit side by side)
#   VARIANT=ndebug build.sh  our tree, assertions off -> /var/tmp/panvk-v9-ndebug
#   build.sh clean         drop that variant's build dir first
#   JOBS=N build.sh        parallel jobs (default 4: Hydra has 15 GB RAM)
# Results: $WORK/out[-VARIANT]/{build.log,stage/var/tmp/panvk-*}.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-$HOME/Build/panvk-v9}
IMAGE=panvk-v9-build
VARIANT=${VARIANT:-}

EXTRA=
if [ "$VARIANT" = ndebug ]; then
    # Our tree with assertions compiled out (-Db_ndebug=true), as
    # FourFectVK's builds are: for A/B against the assertion build.
    MESA=$WORK/mesa-fourfectvk BUILD=$WORK/build-ndebug OUT=$WORK/out-ndebug
    PREFIX=/var/tmp/panvk-v9-ndebug EXTRA=-Db_ndebug=true
elif [ -z "$VARIANT" ]; then
    MESA=$WORK/mesa-fourfectvk BUILD=$WORK/build OUT=$WORK/out
    PREFIX=/var/tmp/panvk-v9
else
    MESA=$WORK/mesa-$VARIANT BUILD=$WORK/build-$VARIANT OUT=$WORK/out-$VARIANT
    PREFIX=/var/tmp/panvk-$VARIANT
fi

[ -d "$MESA/.git" ] || { echo "no Mesa tree at $MESA"; exit 1; }
[ "${1-}" = clean ] && rm -rf "$BUILD"
mkdir -p "$BUILD" "$OUT"

# Cached layers make this a no-op unless the Containerfile changed.
echo "==> $IMAGE image"
podman build -q -t "$IMAGE" -f "$HERE/Containerfile" "$HERE"

echo "==> building $(basename "$MESA") $(git -C "$MESA" log --oneline -1) -> $PREFIX"
# The source is mounted read-write: meson downloads subprojects into it
# (Rust crates, and wayland-protocols >= 1.50 for current Mesa main, newer
# than trixie/backports). Hydra's trees are disposable copies.
podman run --rm --security-opt label=disable \
    -e JOBS="${JOBS:-4}" -e PREFIX="$PREFIX" -e EXTRA="$EXTRA" \
    -v "$MESA:/src" -v "$BUILD:/build" -v "$OUT:/out" \
    -v "$HERE/build-in-container.sh:/run.sh:ro" \
    "$IMAGE" bash /run.sh
