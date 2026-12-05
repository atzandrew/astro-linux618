#!/bin/bash
# vks-virtual.sh TAG W H [samples...]: Sascha Willems Vulkan samples in
# --benchmark mode (3 s warmup, 20 s run, per-frame times) on PanVK v9, each
# in a private headless KWin at WxH, fullscreen. Logs GPU clock + temps.
# Output /var/tmp/aref/vks-TAG-<sample>.txt. Runs on the Astro as the user.
set -u
TAG=$1 W=$2 H=$3; shift 3
SAMPLES=${*:-deferred hdr bloom ssao shadowmappingcascade indirectdraw instancing computeparticles gltfscenerendering pbrtexture}
VKS=/var/tmp/vks OUT=/var/tmp/aref; mkdir -p $OUT
export XDG_RUNTIME_DIR=/run/user/$(id -u)
ICD=${VKS_ICD:-/var/tmp/panvk-v9/share/vulkan/icd.d/panfrost_icd.aarch64.json}  # VKS_ICD / VKS_ENV: other build, extra env
GPU=/sys/class/devfreq/13000000.gpu
for s in $SAMPLES; do
  ( while sleep 1; do echo "$(date +%s) $(cat $GPU/cur_freq) $(cat /sys/class/thermal/thermal_zone3/temp)"; done ) > $OUT/vks-$TAG-$s.sensors &
  SENS=$!
  timeout -k 10 90 env XDG_CONFIG_HOME=/var/tmp/kwin-headless-config \
    dbus-run-session kwin_wayland --virtual --width $W --height $H \
    --socket wayland-vks --exit-with-session \
    "env WAYLAND_DISPLAY=wayland-vks PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1 VK_ICD_FILENAMES=$ICD ${VKS_ENV:-} $VKS/bin/$s -rp $VKS/ -w $W -h $H -f -b -bw 3 -br 20 -bt -bf $OUT/vks-$TAG-$s.txt" \
    > $OUT/vks-$TAG-$s.log 2>&1
  rc=$?; kill $SENS
  fps=$(grep -a -m1 -i "fps" $OUT/vks-$TAG-$s.txt 2>/dev/null)
  printf '%s\t-\tvks-%s-%s\trc=%s %s\n' "$(date +%H:%M:%S)" "$TAG" "$s" $rc "$fps" >> /var/tmp/run-ledger.tsv
  echo "$s rc=$rc $fps"
  sleep 3
done
