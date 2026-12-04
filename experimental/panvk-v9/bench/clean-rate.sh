#!/bin/bash
# clean-rate.sh TAG N [env...]: N full-length headless Heaven DX11 runs (they
# end on their own; CAP 420 s is only a safety net), 20 s apart so teardown
# never overlaps the next run. Logs every panfrost fault/timeout with its
# offset from the run start; PANVK_FB_LOG per run in /var/tmp/hang/TAG-i.log.
TAG=$1 N=$2; shift 2
mkdir -p /var/tmp/hang
for i in $(seq 1 $N); do
    sleep 20
    T0=$(cut -d' ' -f1 /proc/uptime)
    CAP=420 /var/tmp/hdx-virtual.sh $TAG-$i PANVK_FB_LOG=/var/tmp/hang/$TAG-$i.log "$@" > /tmp/hv.out 2>&1
    T1=$(cut -d' ' -f1 /proc/uptime)
    fps=$(grep -o 'fps=[^ ]*' /tmp/hv.out | head -1)
    ev=$(dmesg | tr -d '[]' | awk -v a="$T0" -v b="$T1" '
        /panfrost.*(sched timeout|Page fault)/ && !/head=0x0,/ { if ($1 >= a && $1 <= b) printf "%+.0fs:%s ", $1 - a, ($0 ~ /Page fault/ ? "PF" : "TO") }')
    echo "$TAG-$i: $fps dur=$(echo "$T1 - $T0" | bc | cut -d. -f1)s events: ${ev:-none}"
done
