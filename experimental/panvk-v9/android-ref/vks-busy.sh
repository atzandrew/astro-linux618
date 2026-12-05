#!/bin/bash
# vks-busy.sh TAG [samples...]: PanVK GPU busy time per frame for the Sascha samples
# (the Linux side of the Android comparison). GPU pinned at 748 MHz (as on Android),
# panfrost profiling on; each sample runs through vks-virtual.sh at 2340x1080 and its
# panfrost fdinfo (drm-engine-fragment / drm-engine-vertex-tiler, ns) is read every
# second. Window: from 14 s to 2 s before the sample exits (inside the 20 s benchmark).
# Frames in the window = benchmark fps x window. Prints frag and vertex/tiler ms per
# frame. The two engines can overlap, so GPU busy is between max(frag, vt) and the sum.
# Runs on the Astro as the user (sudo for the sysfs writes: SUDO_PW in the environment).
set -u
TAG=$1; shift
SAMPLES=${*:-deferred hdr bloom ssao shadowmappingcascade instancing computeparticles gltfscenerendering pbrtexture}
OUT=/var/tmp/aref; mkdir -p $OUT
sudo() { echo "${SUDO_PW:?set SUDO_PW}" | command sudo -S -p "" "$@"; }
PF=/sys/bus/platform/drivers/panfrost/13000000.gpu/profiling
G=/sys/class/devfreq/13000000.gpu
GOV=$(cat $G/governor); MN=$(cat $G/min_freq); MX=$(cat $G/max_freq)
sudo sh -c "echo 1 > $PF; echo performance > $G/governor"
trap 'sudo sh -c "echo $GOV > $G/governor; echo $MN > $G/min_freq; echo 0 > $PF"' EXIT
snap() { # pid -> "frag_ns vt_ns" (per DRM client, max over its fds)
  for f in /proc/$1/fdinfo/*; do
    grep -q '^drm-driver:.*panfrost' "$f" 2>/dev/null || continue
    awk '/^drm-client-id:/{id=$2} /^drm-engine-fragment:/{fr=$2} /^drm-engine-vertex-tiler:/{vt=$2} END{print id, fr+0, vt+0}' "$f"
  done | awk '{if ($2>f[$1]) f[$1]=$2; if ($3>v[$1]) v[$1]=$3} END{for (k in f) {F+=f[k]; V+=v[k]} print F+0, V+0}'
}
printf "| sample | fps | GPU MHz | frag ms/frame | vertex-tiler ms/frame | frame ms |\n|---|---|---|---|---|---|\n"
for s in $SAMPLES; do
  S=$OUT/busy-$TAG-$s.samples; : > $S
  /var/tmp/vks-virtual.sh busy-$TAG 2340 1080 $s > /dev/null 2>&1 &
  RUN=$!
  pid=""; for i in $(seq 60); do pid=$(pgrep -f "^/var/tmp/vks/bin/$s " | head -1); [ -n "$pid" ] && break; sleep 0.5; done
  [ -n "$pid" ] || { echo "| $s | no process |"; wait $RUN; continue; }
  while kill -0 $pid 2>/dev/null; do
    v=$(snap $pid); [ -n "$v" ] && echo "$(date +%s.%N) $v $(cat $G/cur_freq)" >> $S; sleep 1
  done
  wait $RUN
  fps=$(sed -n 2p $OUT/vks-busy-$TAG-$s.txt 2>/dev/null | cut -d, -f5)  # benchmark file: header, then device,driver,duration,frames,fps
  awk -v fps="${fps:-0}" -v s=$s '{t[NR]=$1; f[NR]=$2; v[NR]=$3; mhz[NR]=$4} END{
      e=NR; while (e>1 && t[NR]-t[e] < 2) e--; b=e; while (b>1 && t[e]-t[b] < 12) b--;
      w=t[e]-t[b]; n=fps*w
      if (n<=0) {printf "| %s | %s | - | - | - | - |\n", s, fps; exit}
      printf "| %s | %.1f | %d | %.2f | %.2f | %.2f |\n", s, fps, mhz[e]/1e6, (f[e]-f[b])/1e6/n, (v[e]-v[b])/1e6/n, 1000/fps}' $S
  sleep 3
done
