#!/bin/sh
# mm-quiet.sh — MotionMark 1.3 in Firefox without touching the page while it
# runs. Watchdog = Firefox's panfrost GPU time (fdinfo, passive; needs
# .../gpu/profiling = 1 (root), else it reads 0 and kills a healthy run): under
# 1 ms/s for 3 checks of 20 s -> stall, Firefox closed. Page polled only
# after 330 s. Run inside kde-inhibit so the session does not lock.
cd /var/tmp
gt() { for f in /proc/$(pgrep -x firefox-esr -o; pgrep -x firefox-bin -o)/fdinfo/*; do grep -s "^drm-engine-fragment" "$f"; done | awk '{if ($2>m) m=$2} END{print m+0}'; }
python3 drive.py ff nav "https://browserbench.org/MotionMark1.3/" >/dev/null; sleep 8
python3 drive.py ff eval "(benchmarkController.startBenchmark(), 1)" >/dev/null
t=0; low=0; prev=$(gt)
while [ $t -lt 330 ]; do
	sleep 20; t=$((t + 20)); cur=$(gt); r=$(( (cur - prev) / 20000000 )); prev=$cur
	echo "${t}s firefox GPU ${r} ms/s"
	if [ $r -lt 1 ]; then low=$((low + 1)); else low=0; fi
	[ $low -ge 3 ] && { echo "STALL: no Firefox GPU work for 60 s"; pkill -x firefox-esr; exit 2; }
done
i=0; while [ $i -lt 30 ]; do
	python3 drive.py ff eval "document.querySelector('#results').classList.contains('selected')" | grep -q true && break
	sleep 10; i=$((i + 1))
done
python3 drive.py ff eval "document.querySelector('#results .score').textContent + ' | ' + document.querySelector('#results-score').innerText.replace(/\\s+/g,' ')"
