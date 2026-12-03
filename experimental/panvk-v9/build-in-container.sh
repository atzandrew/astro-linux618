#!/usr/bin/env bash
# Runs INSIDE the panvk-v9-build container started by build.sh.
# /src = Mesa tree (read-only), /build = persistent build dir, /out = results.
# Vulkan only (PanVK), panfrost kernel interface only, prefix /var/tmp/panvk-v9
# (the path it will live at on the Astro; never installed system-wide).
set -euo pipefail
PREFIX=/var/tmp/panvk-v9
JOBS=${JOBS:-4}

if [ ! -f /build/build.ninja ]; then
    meson setup /build /src \
        --prefix="$PREFIX" --libdir=lib --buildtype=debugoptimized \
        -Dvulkan-drivers=panfrost -Dpanfrost-kmds=panfrost \
        -Dgallium-drivers= -Dplatforms=wayland,x11 \
        -Dopengl=false -Dgles1=disabled -Dgles2=disabled -Degl=disabled \
        -Dglx=disabled -Dgbm=disabled -Dvideo-codecs= -Dvulkan-layers= \
        -Dbuild-tests=false
fi

# -k 0: keep going, so one run lists every compile error (the port list).
ninja -C /build -j"$JOBS" -k 0 2>&1 | tee /out/build.log
status=${PIPESTATUS[0]}
[ "$status" = 0 ] || { echo "!! build failed, errors in out/build.log"; exit "$status"; }

rm -rf /out/stage
DESTDIR=/out/stage meson install -C /build --quiet
echo "    staged in out/stage$PREFIX"
