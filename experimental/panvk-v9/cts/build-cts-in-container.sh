#!/usr/bin/env bash
# Runs INSIDE the panvk-v9-build container (see build-cts.sh).
# /work = persistent dir: VK-GL-CTS checkout + build, deqp-runner, output.
# Builds only deqp-vk (no GL/GLES) and deqp-runner, and stages what the
# Astro needs in /work/stage/cts (binary + its data) and /work/stage/bin.
set -euo pipefail
CTS_TAG=${CTS_TAG:-vulkan-cts-1.4.7.1}
RUNNER_VER=${RUNNER_VER:-0.24.0}
JOBS=${JOBS:-3}

# cargo for deqp-runner; GL/EGL/GLX headers because CTS's Linux platform
# layer looks for them even when only deqp-vk is built.
apt-get update -qq
apt-get install -y -qq --no-install-recommends cargo libgl-dev libegl-dev \
    libglx-dev libgles-dev >/dev/null

cd /work
if [ ! -d VK-GL-CTS ]; then
    git clone -q --depth 1 --branch "$CTS_TAG" \
        https://github.com/KhronosGroup/VK-GL-CTS.git
fi
cd VK-GL-CTS
[ -f .deps-fetched ] || { python3 external/fetch_sources.py >/dev/null && touch .deps-fetched; }

cmake -S . -B /work/cts-build -G Ninja -DCMAKE_BUILD_TYPE=Release \
      -DDEQP_TARGET=default >/dev/null
ninja -C /work/cts-build -j"$JOBS" deqp-vk 2>&1 | tail -3

M=/work/cts-build/external/vulkancts/modules/vulkan
rm -rf /work/stage/cts && mkdir -p /work/stage/cts
cp "$M/deqp-vk" /work/stage/cts/
cp -r "$M/vulkan" /work/stage/cts/ 2>/dev/null || true
cp -r /work/VK-GL-CTS/external/vulkancts/mustpass /work/stage/cts/ 2>/dev/null || true

if [ ! -x /work/stage/bin/deqp-runner ]; then
    CARGO_HOME=/work/cargo cargo install --quiet --locked \
        --version "$RUNNER_VER" --root /work/stage deqp-runner
fi
echo "    staged: $(du -sh /work/stage | cut -f1) in /work/stage"
