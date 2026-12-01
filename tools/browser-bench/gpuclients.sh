#!/bin/bash
# gpuclients.sh SECONDS — panfrost GPU time per client process (fdinfo
# drm-engine-*, needs .../13000000.gpu/profiling = 1) over SECONDS:
# KWin, Firefox and Chromium processes.
snap() {
	for pid in $(pgrep -x kwin_wayland) $(pgrep -x firefox-esr) $(pgrep -x chromium) $(pgrep -f '/usr/lib/(firefox-esr|chromium)/'); do
		comm=$(cat /proc/$pid/comm 2>/dev/null)
		for f in /proc/$pid/fdinfo/*; do
			grep -q '^drm-driver:.*panfrost' "$f" 2>/dev/null || continue
			awk -v c="$comm" '/^drm-client-id:/{id=$2} /^drm-engine-/{sub(":","",$1); print c"|"id"|"$1, $2}' "$f"
		done
	done 2>/dev/null | awk '{if ($2>m[$1]) m[$1]=$2} END{for (k in m) print k, m[k]}' | sort
}
T=$(mktemp -d)
a=$(date +%s.%N); snap > $T/0; sleep "$1"; snap > $T/1; c=$(date +%s.%N)
s=$(echo "$c - $a" | bc -l)
join $T/0 $T/1 | awk -v s="$s" '{split($1,k,"|"); x=($3-$2)/1e6; if (x>0) printf "%-16s client %-4s %-24s %6.1f ms/s\n", k[1], k[2], k[3], x/s}' | sort -k5 -nr
rm -rf $T
