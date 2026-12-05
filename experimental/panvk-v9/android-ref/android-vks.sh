#!/bin/bash
# android-vks.sh TAG [samples...]: Sascha Willems samples (APKs built with
# vks-android-bench.py) in --benchmark mode on stock Android over adb, same
# settings as vks-virtual.sh (3 s warmup, 20 s, frame times). Runs on the host
# (LivingWall). Results in ~/Build/aref/android/vks-TAG-<sample>.{txt,log,therm}.
set -u
TAG=$1; shift
SAMPLES=${*:-deferred hdr bloom ssao shadowmappingcascade indirectdraw instancing computeparticles gltfscenerendering pbrtexture}
OUT=~/Build/aref/android; mkdir -p $OUT
declare -A PKG=([deferred]=Deferred [hdr]=HDR [bloom]=Bloom [ssao]=SSAO
  [shadowmappingcascade]=Shadowmappingcascade [indirectdraw]=Indirectdraw
  [instancing]=Instancing [computeparticles]=Computeparticles
  [gltfscenerendering]=Scenerendering [pbrtexture]=PBRTexture)
adb shell svc power stayon usb
adb shell setprop debug.vks.args "'-b -bw 3 -br 20 -bt -bf result.txt'"
for s in $SAMPLES; do
  p=de.saschawillems.vulkan${PKG[$s]}
  adb shell am force-stop $p; adb logcat -c
  adb shell run-as $p rm -f files/result.txt
  adb shell am start -n $p/de.saschawillems.vulkanSample.VulkanActivity > /dev/null
  sleep 2
  for i in $(seq 90); do
    adb shell dumpsys thermalservice | grep -E "^\s*Temperature\{" | grep -iE "gpu|skin|battery|cpu" | head -4 | sed "s/^/$(date +%s) /" >> $OUT/vks-$TAG-$s.therm
    adb shell pidof $p > /dev/null || break
    sleep 1
  done
  adb shell am force-stop $p
  adb shell run-as $p cat files/result.txt > $OUT/vks-$TAG-$s.txt 2>&1
  adb logcat -d | grep -aE "vulkanExample|VulkanExample|benchmark|debug.vks" > $OUT/vks-$TAG-$s.log
  echo "$s: $(grep -a "benchmark start" $OUT/vks-$TAG-$s.log | sed 's/.*benchmark start //' | head -1) $(sed -n 2p $OUT/vks-$TAG-$s.txt)"
  sleep 3
done
