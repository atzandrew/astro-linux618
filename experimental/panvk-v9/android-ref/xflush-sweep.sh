#!/bin/bash
# xflush-sweep.sh TAG: panfrost per-job L2 flush modes (module param xflush, test module
# from /tmp/pfx: 0 = upstream clean+invalidate at job start and end, 1 = end clean only,
# 2 = end clean + start shader-core invalidate only, 3 = end nothing). For each mode
# (0 first and last for drift): the 5 Sascha samples (vks-busy.sh, 748 MHz) and one
# Heaven quick-FPS window; new panfrost faults per mode. Output /var/tmp/aref/xf-TAG.*
# Astro, as the user, SUDO_PW set. Restores xflush=0 at the end.
set -u
TAG=$1; MODES=${MODES:-0 1 2 3 0}
SAMPLES=${SAMPLES:-shadowmappingcascade gltfscenerendering computeparticles instancing ssao}
O=/var/tmp/aref/xf-$TAG; mkdir -p /var/tmp/aref; : > $O.log; rm -f $O.done
P=/sys/module/panfrost/parameters/xflush
sudo() { echo "${SUDO_PW:?set SUDO_PW}" | command sudo -S -p "" "$@"; }
nfault() { sudo dmesg | grep -ciE "panfrost.*(fault|timeout|reset)|job timed out"; }
[ -e $P ] || { echo "no $P: test module not loaded" >> $O.log; touch $O.done; exit 1; }
trap 'sudo sh -c "echo 0 > $P"' EXIT
i=0
for m in $MODES; do
  i=$((i + 1)); n=m$m-$i
  sudo sh -c "echo $m > $P"; f0=$(nfault)
  echo "$(date +%T) xflush=$(cat $P) ($n)" >> $O.log
  timeout -k 10 600 /var/tmp/vks-busy.sh xf-$TAG-$n $SAMPLES < /dev/null 2>&1 | tail -n +3 >> $O.log
  G=/sys/class/devfreq/13000000.gpu; MINF=$(cat $G/min_freq)
  sudo sh -c "echo 748000000 > $G/min_freq"
  CAP=95 timeout -k 10 300 /var/tmp/qfps.sh xf-$TAG-$n < /dev/null >> $O.log 2>&1
  sudo sh -c "echo $MINF > $G/min_freq"
  echo "faults: $(( $(nfault) - f0 ))" >> $O.log
done
touch $O.done
