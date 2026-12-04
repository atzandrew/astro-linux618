#!/bin/bash
# measure-replay.sh TAG [env...]: one headless replay of the Heaven capture
# (frames 104-244 = steady rendering; earlier ones are loading). Samples the
# replay process twice a second: CPU time (all threads) and panfrost GPU
# engine busy time (fdinfo drm-engine-fragment / -vertex-tiler). Prints FPS
# for the range and, over the sampled steady stretch, CPU cores used and the
# fraction of time each GPU engine was busy (needs panfrost's root-only
# "profiling" switch; reads 0 while it is off). Runs on the Astro.
TAG=$1; shift
cd /var/tmp/fblog
T0=$(date +%s)
env PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1 PANVK_NO_HOST_IMAGE_COPY=1 \
    VK_ICD_FILENAMES=/var/tmp/panvk-v9/share/vulkan/icd.d/panfrost_icd.aarch64.json "$@" \
    timeout 300 /var/tmp/gfxr/bin/gfxrecon-replay --opcd --remove-unsupported \
    --swapchain offscreen --measurement-frame-range 104-244 --flush-measurement-range \
    --measurement-file /var/tmp/fblog/meas-$TAG.json /var/tmp/gfxr-cap/heaven.gfxr \
    > replay-$TAG.out 2>&1 &
WPID=$!
PID=
for i in $(seq 50); do PID=$(pgrep -P $(pgrep -P $WPID | head -1) 2>/dev/null | head -1); [ -z "$PID" ] && PID=$(pgrep -n -f "gfxrecon-replay.*meas-$TAG"); [ -n "$PID" ] && break; sleep 0.1; done
: > samples-$TAG.txt
while kill -0 $PID 2>/dev/null; do
    t=$(awk '{print $14+$15}' /proc/$PID/stat 2>/dev/null) || break
    f=0; v=0
    for fd in /proc/$PID/fdinfo/*; do
        grep -q '^drm-driver:.*panfrost' $fd 2>/dev/null || continue
        a=$(awk '/^drm-engine-fragment:/{print $2}' $fd); f=$(( f + ${a:-0} ))
        b=$(awk '/^drm-engine-vertex-tiler:/{print $2}' $fd); v=$(( v + ${b:-0} ))
    done
    echo "$(date +%s.%N) $t $f $v" >> samples-$TAG.txt
    sleep 0.5
done
wait $WPID; rc=$?
python3 - "$TAG" <<'PY'
import json, sys, os
tag = sys.argv[1]
m = json.load(open(f"/var/tmp/fblog/meas-{tag}.json"))["frame_range"]
s = [list(map(float, l.split())) for l in open(f"/var/tmp/fblog/samples-{tag}.txt") if len(l.split()) == 4]
# steady stretch: the last duration seconds before the final sample
end = s[-2] if len(s) > 2 else s[-1]
start = next((x for x in s if x[0] >= end[0] - m["duration"] * 0.9), s[0])
dt = end[0] - start[0]
hz = os.sysconf("SC_CLK_TCK")
print(f"{tag}: {m['fps']:.2f} fps frames 104-244 ({m['duration']:.1f} s); "
      f"over {dt:.1f} s: CPU {(end[1]-start[1])/hz/dt:.2f} cores, "
      f"GPU fragment busy {(end[2]-start[2])/1e9/dt*100:.0f}%, "
      f"vertex-tiler busy {(end[3]-start[3])/1e9/dt*100:.0f}%")
PY
printf "%s\t%s\treplay-%s\t-\t%d\trc=%s headless\n" $(date -d @$T0 +%H:%M:%S) \
    $(date +%H:%M:%S) "$TAG" $(( $(date +%s) - T0 )) $rc >> /var/tmp/run-ledger.tsv
