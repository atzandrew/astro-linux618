#!/bin/bash
# Inside debian:trixie: build Mesa (ref/mesa tree, +astro1 +astro2 +PAN_BATCHLOG) panfrost-only,
# install to /out/usr. Test build for the experiment KWin only.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
if [ ! -f /done-deps2 ]; then
  sed -i 's/^Types: deb$/Types: deb deb-src/' /etc/apt/sources.list.d/debian.sources
  printf 'Types: deb deb-src\nURIs: http://deb.debian.org/debian\nSuites: trixie-backports\nComponents: main\nSigned-By: /usr/share/keyrings/debian-archive-keyring.gpg\n' > /etc/apt/sources.list.d/backports.sources
  apt-get update -qq
  apt-get install -y -qq --no-install-recommends build-essential meson ninja-build pkg-config python3-mako python3-yaml python3-packaging \
    libdrm-dev libwayland-dev wayland-protocols libwayland-egl-backend-dev libexpat1-dev zlib1g-dev libzstd-dev \
    libglvnd-dev libx11-dev libxext-dev libxfixes-dev libxcb-glx0-dev libxcb-shm0-dev libx11-xcb-dev libxcb-dri2-0-dev libxcb-dri3-dev \
    libxcb-present-dev libxshmfence-dev libxxf86vm-dev libxrandr-dev libudev-dev bison flex glslang-tools python3-pycparser >/dev/null
  apt-get install -y -qq -t trixie-backports meson >/dev/null || true
  apt-get install -y -qq --no-install-recommends llvm-19-dev libclang-19-dev libclang-cpp19-dev libllvmspirvlib-19-dev spirv-tools libclc-19-dev llvm-spirv-19 clang-19 >/dev/null || apt-get install -y -qq -t trixie-backports llvm-dev libclang-dev libclang-cpp-dev libllvmspirvlib-dev spirv-tools libclc-dev >/dev/null
  touch /done-deps2
  touch /done-deps
fi
cd /build
[ -d b ] || meson setup b /mesa --prefix=/usr --libdir=lib/aarch64-linux-gnu -Dbuildtype=release -Db_ndebug=true \
  -Dgallium-drivers=panfrost -Dvulkan-drivers= -Dplatforms=wayland,x11 -Dglvnd=enabled -Degl=enabled -Dgbm=enabled \
  -Dgles1=disabled -Dgles2=enabled -Dllvm=enabled -Dshared-llvm=enabled -Dvalgrind=disabled -Dlibunwind=disabled -Dgallium-va=disabled \
  -Dgallium-rusticl=false -Dteflon=false -Dtools= -Dbuild-tests=false
ninja -C b
rm -rf /out/usr; DESTDIR=/out meson install -C b --no-rebuild >/dev/null
ls /out/usr/lib/aarch64-linux-gnu
