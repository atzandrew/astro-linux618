#!/usr/bin/env bash
# Build vkpeak (nihui/vkpeak: peak Vulkan compute throughput, fp32/fp16/int)
# on Hydra in the panvk-v9-build image, so it runs against the Astro's
# trixie libraries. Run on Hydra from ~/Build/panvk-v9/scripts/bench.
# Result: ~/Build/panvk-v9/bench/vkpeak/build/vkpeak
set -euo pipefail
WORK=${WORK:-$HOME/Build/panvk-v9/bench}
mkdir -p "$WORK"
[ -d "$WORK/vkpeak" ] || git clone -q --depth 1 --recursive --shallow-submodules \
    https://github.com/nihui/vkpeak.git "$WORK/vkpeak"
podman run --rm --security-opt label=disable -v "$WORK:/work" panvk-v9-build bash -c '
    set -e
    cmake -S /work/vkpeak -B /work/vkpeak/build -G Ninja -DCMAKE_BUILD_TYPE=Release >/dev/null
    ninja -C /work/vkpeak/build -j3 vkpeak | tail -2'
ls -la "$WORK/vkpeak/build/vkpeak"
