#!/usr/bin/env bash
# Build the Vulkan CTS (deqp-vk only) and deqp-runner on Hydra, in the same
# panvk-v9-build image as the driver (so the binaries match the Astro's
# trixie libraries). Run on Hydra from ~/Build/panvk-v9/scripts/cts.
#   build-cts.sh                 CTS_TAG=vulkan-cts-1.4.7.1, JOBS=3
# Result: ~/Build/panvk-v9/cts/stage/{cts/deqp-vk,cts/vulkan,bin/deqp-runner}
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-$HOME/Build/panvk-v9/cts}
mkdir -p "$WORK"
podman run --rm --security-opt label=disable \
    -e CTS_TAG="${CTS_TAG:-vulkan-cts-1.4.7.1}" -e JOBS="${JOBS:-3}" \
    -v "$WORK:/work" -v "$HERE/build-cts-in-container.sh:/run.sh:ro" \
    panvk-v9-build bash /run.sh
