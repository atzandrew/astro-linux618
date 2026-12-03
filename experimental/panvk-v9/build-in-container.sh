#!/usr/bin/env bash
# Runs INSIDE the panvk-v9-build container started by build.sh.
# /src = Mesa tree, /build = persistent build dir, /out = results.
# Vulkan only (PanVK), prefix $PREFIX (from build.sh; the path it lives at on
# the Astro; never installed system-wide). Kernel interfaces: panfrost (the
# Astro) plus panthor, which PanVK's v10+ (CSF) code links against; at runtime
# the driver uses whichever kernel driver the device has. No kbase.
set -euo pipefail
PREFIX=${PREFIX:-/var/tmp/panvk-v9}
JOBS=${JOBS:-4}

# LLVM 21 (see Containerfile), not trixie's 19.
printf "[binaries]\nllvm-config = '/usr/bin/llvm-config-21'\n" > /build/native-llvm21.ini
OPTS=(--prefix="$PREFIX" --libdir=lib --buildtype=debugoptimized
      -Dvulkan-drivers=panfrost
      -Dgallium-drivers= -Dplatforms=wayland,x11
      -Dopengl=false -Dgles1=disabled -Dgles2=disabled -Degl=disabled
      -Dglx=disabled -Dgbm=disabled -Dvideo-codecs= -Dvulkan-layers=
      -Dbuild-tests=false ${EXTRA:-})
# Older trees choose the kernel interfaces; current Mesa main has no such
# option (it builds them all).
if grep -q "'panfrost-kmds'" /src/meson.options; then
    OPTS+=(-Dpanfrost-kmds=panfrost,panthor)
fi
if [ -f /build/build.ninja ]; then
    # Existing build dir: re-apply the options above (only reconfigures).
    meson setup --reconfigure /build /src "${OPTS[@]}" >/dev/null
else
    meson setup /build /src --native-file /build/native-llvm21.ini "${OPTS[@]}"
fi

# -k 0: keep going, so one run lists every compile error (the port list).
ninja -C /build -j"$JOBS" -k 0 2>&1 | tee /out/build.log
status=${PIPESTATUS[0]}
[ "$status" = 0 ] || { echo "!! build failed, errors in out/build.log"; exit "$status"; }

rm -rf /out/stage
DESTDIR=/out/stage meson install -C /build --quiet
echo "    staged in out/stage$PREFIX"
