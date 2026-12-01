#!/bin/sh
# glyph-perf.sh TAG — rotating text n=10 in a fresh Firefox; perf of the
# WrGlyphRasterizer thread (user space, own process: no root at paranoid 2).
T=$1; cd /var/tmp
pkill -x firefox-bin 2>/dev/null; for i in $(seq 15); do pgrep -x firefox-bin >/dev/null || break; sleep 1; done
[ -n "$FC" ] && export FONTCONFIG_FILE=$FC
FFBIN=firefox sh launch.sh ff >/var/tmp/ab-$T.log 2>&1 &
for i in $(seq 30); do python3 drive.py ff eval 1 >/dev/null 2>&1 && break; sleep 2; done; sleep 3
FP=; for p in $(pgrep -x firefox-bin); do grep -q contentproc /proc/$p/cmdline || FP=$p; done
echo "== $T pid=$FP limits big $(cat /sys/devices/system/cpu/cpufreq/policy4/scaling_max_freq) little $(cat /sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq) gpu $(cat /sys/class/devfreq/13040000.gpu/max_freq)"
echo "dpr/viewport: $(python3 drive.py ff eval "devicePixelRatio + ' ' + innerWidth + 'x' + innerHeight")"
python3 drive.py ff nav "file:///var/tmp/work.html?mode=text&n=10&secs=14" >/dev/null
sleep 3
for t in /proc/$FP/task/*; do grep -q '^WrGlyph' $t/comm && echo "$(basename $t) $(cat $t/comm)"; done
TIDS=$(for t in /proc/$FP/task/*; do grep -q '^WrGlyph' $t/comm && basename $t; done | paste -sd,)
perf record --all-user -e cpu-clock:u -g --user-callchains -t "$TIDS" -F 2000 -o /var/tmp/perf-$T.data -- sleep 8 2>&1 | tail -3
python3 drive.py ff wait "window.res" 40 >/dev/null; python3 drive.py ff eval "window.res"
perf report -i /var/tmp/perf-$T.data --no-children --sort dso -q --stdio 2>/dev/null | head -8
perf report -i /var/tmp/perf-$T.data --no-children --sort dso,sym -q --stdio -g none 2>/dev/null | head -25
pkill -x firefox-bin
