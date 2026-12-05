#!/bin/bash
# vks-env.sh SAMPLE SECONDS [env...]: one Sascha sample (benchmark, 1 s warmup) in a
# headless KWin at 2340x1080 with extra environment for PanVK debugging. Astro, as user.
S=$1 SEC=$2; shift 2
export XDG_RUNTIME_DIR=/run/user/$(id -u)
ICD=/var/tmp/panvk-v9/share/vulkan/icd.d/panfrost_icd.aarch64.json
timeout -k 10 $((SEC+40)) env XDG_CONFIG_HOME=/var/tmp/kwin-headless-config \
  dbus-run-session kwin_wayland --virtual --width 2340 --height 1080 \
  --socket wayland-vkd --exit-with-session \
  "env WAYLAND_DISPLAY=wayland-vkd PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1 VK_ICD_FILENAMES=$ICD $* /var/tmp/vks/bin/$S -rp /var/tmp/vks/ -w 2340 -h 1080 -f -b -bw 1 -br $SEC -bf /var/tmp/aref/dbg-$S.txt" \
  > /var/tmp/aref/dbg-$S.log 2>&1
echo "rc=$? $(sed -n 2p /var/tmp/aref/dbg-$S.txt 2>/dev/null)"
