#!/bin/bash
# android-kbcap.sh SAMPLE [FIRST] [COUNT]: capture ARM's job submissions for one Sascha
# sample (debuggable APK) with libkbcap.so on stock Android, GPU pinned at 748 MHz.
# The APK carries libkbcap.so and lib/arm64-v8a/wrap.sh (debuggable apps run wrap.sh
# instead of the normal launch; user builds ignore wrap.<package> properties), see
# kbcap/README in this folder. Settings go through the debug.kbcap property.
# Dumps: ~/Build/aref/kbcap/<sample>/submit-NNNN.{atoms,mem}. Runs on LivingWall.
set -u
S=$1; FIRST=${2:-600}; COUNT=${3:-2}
declare -A PKG=([deferred]=Deferred [hdr]=HDR [bloom]=Bloom [ssao]=SSAO
  [shadowmappingcascade]=Shadowmappingcascade [indirectdraw]=Indirectdraw
  [instancing]=Instancing [computeparticles]=Computeparticles
  [gltfscenerendering]=Scenerendering [pbrtexture]=PBRTexture)
P=de.saschawillems.vulkan${PKG[$S]}
D=/data/data/$P/files
OUT=~/Build/aref/kbcap/$S; mkdir -p $OUT
adb shell am force-stop $P
adb shell run-as $P sh -c "'mkdir -p files/kbcap; rm -f files/kbcap/*'"
adb shell setprop debug.kbcap "'$FIRST $COUNT 512'"
adb shell setprop debug.vks.args "'-b -bw 3 -br 20 -bt -bf result.txt'"
adb shell 'input keyevent KEYCODE_WAKEUP; wm dismiss-keyguard'; sleep 3
adb logcat -c
adb shell am start -n $P/de.saschawillems.vulkanSample.VulkanActivity > /dev/null
sleep 5
for i in $(seq 60); do adb shell pidof $P > /dev/null || break; sleep 1; done
adb shell am force-stop $P
adb shell input keyevent KEYCODE_SLEEP
adb logcat -d | grep -a kbcap | tail -8
for f in $(adb shell run-as $P ls files/kbcap); do
  adb exec-out run-as $P cat files/kbcap/$f > $OUT/$f
done
ls -la $OUT
