#!/bin/bash
# pfcnt-run.sh TAG [samples...]: Mali hardware counters (pfcnt, panfrost perfcnt) during the
# Sascha --benchmark runs on PanVK, GPU pinned at 748 MHz: the Linux twin of
# android-hwc.sh. Each sample: vks-virtual.sh (2340x1080, 3 s warmup + 20 s), counters
# for 12 s starting 9 s after launch. Output /var/tmp/aref/pf-TAG-<sample>.csv (+ the
# benchmark result vks-pf-TAG-<sample>.txt). Astro, as the user; SUDO_PW for sysfs.
set -u
TAG=$1; shift
SAMPLES=${*:-hdr deferred bloom pbrtexture ssao shadowmappingcascade instancing computeparticles gltfscenerendering}
OUT=/var/tmp/aref; mkdir -p $OUT
sudo() { echo "${SUDO_PW:?set SUDO_PW}" | command sudo -S -p "" "$@"; }
G=/sys/class/devfreq/13000000.gpu; MINF=$(cat $G/min_freq)
sudo sh -c "echo Y > /sys/module/panfrost/parameters/unstable_ioctls; echo 748000000 > $G/min_freq"
trap 'sudo sh -c "echo $MINF > $G/min_freq"' EXIT
for s in $SAMPLES; do
  /var/tmp/vks-virtual.sh pf-$TAG 2340 1080 $s > /dev/null 2>&1 &
  RUN=$!
  sleep 9
  /var/tmp/pfcnt 12 200 > $OUT/pf-$TAG-$s.csv 2> /dev/null
  wait $RUN
  echo "$s: $(sed -n 2p $OUT/vks-pf-$TAG-$s.txt | cut -d, -f5) fps, $(grep -c , $OUT/pf-$TAG-$s.csv) counters"
  sleep 3
done
