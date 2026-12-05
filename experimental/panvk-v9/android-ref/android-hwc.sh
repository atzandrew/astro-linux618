#!/bin/bash
# android-hwc.sh TAG [samples...]: Mali hardware counters (hwcsample, HWCPipe) during the
# Sascha Willems --benchmark runs on stock Android (ARM driver). Each sample: wake the
# screen, start the APK (same args as android-vks.sh), sample 12 s from 6 s in, wait for
# the run to end, screen off. Results: ~/Build/aref/android/hwc-TAG-<sample>.csv (+ .res).
set -u
# adb calls time out so a dropped USB link cannot hang the batch (2026-12-05).
adb() { timeout 60 /usr/bin/adb "$@"; }
TAG=$1; shift
SAMPLES=${*:-deferred hdr bloom ssao shadowmappingcascade indirectdraw instancing computeparticles gltfscenerendering pbrtexture}
OUT=~/Build/aref/android; mkdir -p $OUT
declare -A PKG=([deferred]=Deferred [hdr]=HDR [bloom]=Bloom [ssao]=SSAO
  [shadowmappingcascade]=Shadowmappingcascade [indirectdraw]=Indirectdraw
  [instancing]=Instancing [computeparticles]=Computeparticles
  [gltfscenerendering]=Scenerendering [pbrtexture]=PBRTexture)
adb shell setprop debug.vks.args "'-b -bw 3 -br 20 -bt -bf result.txt'"
for s in $SAMPLES; do
  p=de.saschawillems.vulkan${PKG[$s]}
  adb shell 'input keyevent KEYCODE_WAKEUP; wm dismiss-keyguard'; sleep 3
  adb shell am force-stop $p
  adb shell am start -n $p/de.saschawillems.vulkanSample.VulkanActivity > /dev/null
  adb shell /data/local/tmp/hwcsample 12 200 6 > $OUT/hwc-$TAG-$s.csv 2> /dev/null
  for i in $(seq 30); do adb shell pidof $p > /dev/null || break; sleep 1; done
  adb shell am force-stop $p
  adb shell run-as $p cat files/result.txt > $OUT/hwc-$TAG-$s.res 2>&1
  adb shell input keyevent KEYCODE_SLEEP
  echo "$s fps $(sed -n 2p $OUT/hwc-$TAG-$s.res | cut -d, -f5) counters $(($(wc -l < $OUT/hwc-$TAG-$s.csv) - 1))"
  sleep 5
done
