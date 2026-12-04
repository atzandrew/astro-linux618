#!/bin/bash
# hdx-capture.sh [FRAMES]: GFXReconstruct capture of Heaven DX11 (Wine +
# Box64 + DXVK) in a headless KWin, via hdx-virtual.sh. Box64 wraps
# libvulkan natively, so the aarch64 capture layer (/var/tmp/gfxr,
# gfxr-test.json) loads the same way it did for the Zink capture.
# FRAMES is a GFXR trim range (default 2000-2239: mid-benchmark, past the
# loading screens; the Phoronix run is ~4000 frames at 13 FPS).
# Host image copy is off for the capture: GFXR 1.0.4 records pHostPointer
# but not its data (see README 2026-12-03), so emulated BC goes through the
# GPU decode path instead. Output: /var/tmp/gfxr-cap/heaven-dx11_*.gfxr
# Runs on the Astro as the user.
set -u
FRAMES=${1:-2000-2239}
mkdir -p /var/tmp/gfxr-cap
CAP=${CAP:-900} /var/tmp/hdx-virtual.sh capture \
    VK_INSTANCE_LAYERS=VK_LAYER_LUNARG_gfxreconstruct \
    GFXRECON_CAPTURE_FILE=/var/tmp/gfxr-cap/heaven-dx11.gfxr \
    GFXRECON_CAPTURE_FRAMES="$FRAMES" \
    GFXRECON_CAPTURE_FILE_TIMESTAMP=false \
    GFXRECON_LOG_LEVEL=warning \
    PANVK_NO_HOST_IMAGE_COPY=1
ls -la /var/tmp/gfxr-cap/ | grep dx11
