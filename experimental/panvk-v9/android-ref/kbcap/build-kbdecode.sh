#!/bin/bash
# build-kbdecode.sh: build kbdecode on Hydra in the panvk-v9-build container against the
# PanVK build tree (~/Build/panvk-v9/build, sources ~/Build/panvk-v9/mesa-fourfectvk).
# Output: ~/Build/panvk-v9/kbcap/kbdecode (arm64, runs on Hydra or the Astro).
set -e
B=$HOME/Build/panvk-v9
mkdir -p $B/kbcap
cp "$(dirname "$0")/kbdecode.c" $B/kbcap/
podman run --rm -v $B:/w:Z localhost/panvk-v9-build:latest bash -c '
set -e
cd /w/kbcap
S=/w/mesa-fourfectvk; O=/w/build
LIBS=$(find $O/src/panfrost $O/src/compiler $O/src/util $O/src/c11 -name "*.a" 2>/dev/null | grep -v -e vulkan -e gallium | tr "\n" " ")
cc -O1 -g -o kbdecode kbdecode.c \
  -I$S/src/panfrost/lib -I$S/src/panfrost/genxml -I$S/src/panfrost -I$S/include -I$S/src \
  -Wl,--start-group $LIBS -Wl,--end-group -lm -lpthread -ldl -lz -lzstd -lexpat -lstdc++
ls -la kbdecode
'
