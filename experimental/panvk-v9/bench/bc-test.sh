#!/bin/bash
# bc-test.sh: BC1-BC7 device test from zenithblue-oss/panvk-kbase-android
# (tests/dxvk/vulkan/bc, MIT). Runs on Hydra: fetches the test at a pinned
# commit, builds bc_decode + the reference decoder bc_ref in the build
# container, runs bc_decode on the Astro against /var/tmp/panvk-v9 (headless),
# then checks the sampled texels with bc_verify.py (needs Pillow).
# Prints BC_DEVICE_FAILS and BC_VERIFY_FAILS; one ledger line on the Astro.
set -euo pipefail
REPO=https://github.com/zenithblue-oss/panvk-kbase-android
REV=${REV:-cf70e02b918e1864cbcd746a7fefa57b96c673ce}
WORK=$HOME/Build/panvk-v9 ASTRO=atzero@192.168.0.138
T=$WORK/bctest

if [ ! -f "$T/bc/bc_decode.c" ]; then
    rm -rf "$T" && mkdir -p "$T" && cd "$T"
    git init -q src && cd src && git remote add origin "$REPO"
    git sparse-checkout set tests/dxvk/vulkan/bc
    git fetch -q --depth 1 origin "$REV" && git checkout -q FETCH_HEAD
    cp -r tests/dxvk/vulkan/bc "$T/bc"
fi
cd "$T/bc"
# The upstream test wants every BC format optimal-only (linear features 0),
# which holds for emulated formats only. Ours keeps BC1-BC3 native on this
# G57, where linear BC is a supported layout, so drop that one condition.
sed -i 's/ && r == VK_SUCCESS &&$/ \&\& r == VK_SUCCESS;/; /^ *fp.linearTilingFeatures == 0;$/d' bc_decode.c
grep -q 'fp.linearTilingFeatures == 0;' bc_decode.c && { echo "bc_decode.c: linear rule not patched"; exit 1; }
podman run --rm --security-opt label=disable -v "$WORK:/w" -w /w/bctest/bc \
    panvk-v9-build sh -c '
    M=/w/mesa-fourfectvk
    gcc -O2 -I$M/include -o bc_decode bc_decode.c -ldl
    gcc -O2 -DHAVE_STRUCT_TIMESPEC -DHAVE_TIMESPEC_GET -DHAVE_PTHREAD \
        -DUTIL_ARCH_LITTLE_ENDIAN=1 -DUTIL_ARCH_BIG_ENDIAN=0 -include stdlib.h \
        -I$M/src -I$M/include -o bc_ref bc_ref.c \
        $M/src/util/half_float.c $M/src/util/softfloat.c -lm'

tar cf - bc_decode | ssh $ASTRO 'mkdir -p /var/tmp/bctest && tar xf - -C /var/tmp/bctest'
ssh $ASTRO 'cd /var/tmp/bctest && rm -rf out && mkdir out && T0=$(date +%s)
    PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1 timeout 120 ./bc_decode \
        /var/tmp/panvk-v9/lib/libvulkan_panfrost.so out > out.log 2>&1; rc=$?
    printf "%s\t%s\tbc_decode\t-\t%d\trc=%s\n" $(date -d @$T0 +%H:%M:%S) \
        $(date +%H:%M:%S) $(( $(date +%s) - T0 )) $rc >> /var/tmp/run-ledger.tsv
    grep -E "^CASE|FAILS|BC_SUMMARY" out.log || tail -5 out.log'
rm -rf out && ssh $ASTRO 'tar -C /var/tmp/bctest -cf - out' | tar xf -
python3 -W ignore bc_verify.py out ./bc_ref | grep -E "VERIFY|FAILS"
