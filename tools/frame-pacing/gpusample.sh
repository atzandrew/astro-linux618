#!/bin/bash
# gpusample.sh SECONDS: panfrost GPU time per client (fdinfo drm-engine-*,
# needs .../13000000.gpu/profiling = 1) of KWin and Firefox over SECONDS,
# starting 3 s after Firefox's drop test is full screen and playing.
snap() {
	for pid in $(pgrep -x kwin_wayland) $(pgrep firefox-esr) $(pgrep -f 'RDD Process'); do
		comm=$(cat /proc/$pid/comm 2>/dev/null)
		for f in /proc/$pid/fdinfo/*; do
			grep -q '^drm-driver:.*panfrost' "$f" 2>/dev/null || continue
			awk -v c="$comm" '/^drm-client-id:/{id=$2} /^drm-engine-/{sub(":","",$1); print c"|"id"|"$1, $2}' "$f"
		done
	done | awk '{if ($2>m[$1]) m[$1]=$2} END{for (k in m) print k, m[k]}' | sort
}
until grep -q 'fs=true playing=true' /var/tmp/drops.log 2>/dev/null; do sleep 1; done
sleep 3
a=$(date +%s.%N); snap > /tmp/gs0; b=$(date +%s.%N)
sleep "$1"
c=$(date +%s.%N); snap > /tmp/gs1; d=$(date +%s.%N)
s=$(echo "($c + $d - $a - $b) / 2" | bc -l)
printf 'interval %.2f s (snapshots %.2f / %.2f s)\n' "$s" "$(echo "$b - $a" | bc -l)" "$(echo "$d - $c" | bc -l)"
join /tmp/gs0 /tmp/gs1 | awk -v s="$s" '{split($1,k,"|"); x=($3-$2)/1e6; if (x>0) printf "%-14s client %-4s %-24s %6.1f ms/s  %5.2f ms/frame@60\n", k[1], k[2], k[3], x/s, x/s/60}' | sort -k5 -nr
grep 'fs=true playing=true' /var/tmp/drops.log | tail -"${1%.*}" | awk -F'total=| dropped=|"' 'NR==1{t0=$3;d0=$4} {t=$3;d=$4} END{printf "window: %d frames, %d dropped (%.0f%%)\n", t-t0, d-d0, 100*(d-d0)/(t-t0)}'
echo DONE
