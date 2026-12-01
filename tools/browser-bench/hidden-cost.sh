#!/bin/sh
# hidden-cost.sh — Firefox CPU (all processes, % of one core) and GPU
# (fragment ms/s) over 10 s with an animating page, visible then minimized.
cd /var/tmp
cpu() { for p in $(pgrep -x firefox-esr) $(pgrep -f /usr/lib/firefox-esr/); do awk '{print $14+$15}' /proc/$p/stat; done 2>/dev/null | awk '{s+=$1} END{print s}'; }
gpu() { for f in /proc/$(pgrep -x firefox-esr | head -1)/fdinfo/*; do grep -s "^drm-engine-fragment" $f; done | awk '{if ($2>m) m=$2} END{print m+0}'; }
meas() { c0=$(cpu); g0=$(gpu); sleep 10; c1=$(cpu); g1=$(gpu); echo "$1: CPU $(( (c1 - c0) * 100 / 1000 ))% of a core, GPU fragment $(( (g1 - g0) / 10000000 )) ms/s"; }
python3 drive.py ff nav "file:///var/tmp/work.html?mode=imgs&n=50&secs=600" >/dev/null; sleep 4
meas visible
./kwin-minimize.sh on; sleep 3
meas minimized
./kwin-minimize.sh off
