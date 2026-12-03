#!/usr/bin/env bash
# Build GFXReconstruct (LunarG Vulkan capture/replay) on Hydra in the
# panvk-v9-build image, for the Astro. Run on Hydra from
# ~/Build/panvk-v9/scripts/bench. Result: ~/Build/panvk-v9/bench/gfxr/install
# (capture layer + gfxrecon-replay etc.), deployed to /var/tmp/gfxr.
set -euo pipefail
WORK=${WORK:-$HOME/Build/panvk-v9/bench}
TAG=${GFXR_TAG:-v1.0.4}
mkdir -p "$WORK"
[ -d "$WORK/gfxr/src" ] || git clone -q --depth 1 --branch "$TAG" --recursive \
    --shallow-submodules https://github.com/LunarG/gfxreconstruct.git "$WORK/gfxr/src"
podman run --rm --security-opt label=disable -v "$WORK/gfxr:/g" panvk-v9-build bash -c '
    set -e
    apt-get update -qq >/dev/null && apt-get install -y -qq --no-install-recommends \
        liblz4-dev libzstd-dev zlib1g-dev libxcb-keysyms1-dev >/dev/null
    cmake -S /g/src -B /g/build -G Ninja -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/var/tmp/gfxr -DBUILD_WERROR=OFF >/dev/null
    ninja -C /g/build -j3 2>&1 | grep -E "error|FAILED" || true
    rm -rf /g/install && DESTDIR=/g/install ninja -C /g/build install >/dev/null
    find /g/install -name "*.json" -o -name "gfxrecon-replay" | head'
