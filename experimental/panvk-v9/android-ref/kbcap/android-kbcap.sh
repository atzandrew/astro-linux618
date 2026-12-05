#!/bin/bash
# android-kbcap.sh SAMPLE [FIRST] [COUNT]: capture ARM's job submissions for one Sascha
# sample (debuggable APK) with libkbcap.so on stock Android, GPU pinned at 748 MHz.
# The APK carries libkbcap.so and lib/arm64-v8a/wrap.sh (debuggable apps run wrap.sh
# instead of the normal launch; user builds ignore wrap.<package> properties), see
# kbcap/README in this folder. Settings go through the debug.kbcap property.
# Dumps: ~/Build/aref/kbcap/<sample>/submit-NNNN.{atoms,mem}. Runs on LivingWall.
set -u
# Every adb call times out so a dropped USB link cannot hang an unattended batch.
A() { timeout 30 adb "$@"; }
timeout 10 adb get-state > /dev/null || { echo "no device"; exit 2; }
S=$1; FIRST=${2:-600}; COUNT=${3:-2}
declare -A PKG=([deferred]=Deferred [hdr]=HDR [bloom]=Bloom [ssao]=SSAO
  [shadowmappingcascade]=Shadowmappingcascade [indirectdraw]=Indirectdraw
  [instancing]=Instancing [computeparticles]=Computeparticles
  [gltfscenerendering]=Scenerendering [pbrtexture]=PBRTexture)
P=de.saschawillems.vulkan${PKG[$S]}
D=/data/data/$P/files
OUT=~/Build/aref/kbcap/$S; mkdir -p $OUT
A shell am force-stop $P
A shell run-as $P sh -c "'mkdir -p files/kbcap; rm -f files/kbcap/*'"
A shell setprop debug.kbcap "'$FIRST $COUNT 512'"
A shell setprop debug.vks.args "'-b -bw 3 -br 20 -bt -bf result.txt'"
A shell 'input keyevent KEYCODE_WAKEUP; wm dismiss-keyguard'; sleep 3
A logcat -c
A shell am start -n $P/de.saschawillems.vulkanSample.VulkanActivity > /dev/null
sleep 5
for i in $(seq 60); do A shell pidof $P > /dev/null || break; sleep 1; done
A shell am force-stop $P
A shell input keyevent KEYCODE_SLEEP
A logcat -d | grep -a kbcap | tail -8
for f in $(A shell run-as $P ls files/kbcap); do
  timeout 300 adb exec-out run-as $P cat files/kbcap/$f > $OUT/$f
done
ls -la $OUT
