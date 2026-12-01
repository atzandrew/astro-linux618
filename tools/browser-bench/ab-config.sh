#!/bin/sh
# ab-config.sh TAG [MESA_DIR] [prefs:0|1] — one fresh Mozilla Firefox instance (FFBIN=firefox),
# Finding 1-5 checks: rotating text, MotionMark Images/Canvas Lines c=1, pattern.html.
# Run the set of configs under kde-inhibit --power --screenSaver (auto-lock).
T=$1; M=$2; PR=${3:-0}; cd /var/tmp
pkill -x firefox-bin 2>/dev/null; for i in $(seq 15); do pgrep -x firefox-bin >/dev/null || break; sleep 1; done
pgrep -x firefox-bin >/dev/null && { echo "!! old Firefox still running"; exit 1; }
[ "$PR" = 1 ] && export FFPREFS="gfx.webrender.draw-calls-for-texture-copy=true;widget.wayland.vsync.enabled=false"
[ -n "$M" ] && export MESA=$M
FFBIN=firefox sh launch.sh ff >/var/tmp/ab-$T.log 2>&1 &
for i in $(seq 30); do python3 drive.py ff eval 1 >/dev/null 2>&1 && break; sleep 2; done
sleep 3
FP=; for p in $(pgrep -x firefox-bin); do grep -q contentproc /proc/$p/cmdline || FP=$p; done
G=$(grep -ho 'libgallium-[^ ]*\.so' /proc/$FP/maps | sort -u | tr '\n' ' ')
V=$(FFCTX=chrome python3 drive.py ff eval "Services.prefs.getBoolPref('gfx.webrender.draw-calls-for-texture-copy') + '/' + Services.prefs.getBoolPref('widget.wayland.vsync.enabled') + ' ' + Services.appinfo.version")
echo "== $T pid=$FP mesa=$G draw-calls/wayland-vsync=$V"
for m in "text 10" "text 100"; do set -- $m
  python3 drive.py ff nav "file:///var/tmp/work.html?mode=$1&n=$2&secs=8" >/dev/null
  python3 drive.py ff wait "window.res" 40 >/dev/null && python3 drive.py ff eval "window.res"; done
for t in images lines; do for r in 1 2; do sh mm-test.sh ff $t 1 10; done; done
sh shot-pattern.sh $T
pkill -x firefox-bin 2>/dev/null
