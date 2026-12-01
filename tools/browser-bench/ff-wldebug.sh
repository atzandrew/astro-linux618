#!/bin/sh
# ff-wldebug.sh TAG URL: KWin perf log (experiment shim, restored at the end)
# + Firefox WAYLAND_DEBUG=client while URL (work.html-style, sets
# window.res) runs. Leaves /var/tmp/{kwinperf,wl,marks}-TAG for
# frame-pacing/kwin/wl-timeline.py-style analysis. Needs SUDO_PW.
TAG=$1; URL=$2
S() { echo "${SUDO_PW:?set SUDO_PW}" | sudo -S -p "" "$@"; }
M() { python3 -c "import time;print(time.monotonic_ns(),time.time_ns())"; }
export DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u)/bus XDG_RUNTIME_DIR=/run/user/$(id -u) WAYLAND_DISPLAY=wayland-0
F="$HOME/kwin perf statistics DSI-1.csv"; rm -f /var/tmp/marks-$TAG "$F"
cd /var/tmp; pkill -x firefox-esr; sleep 2
echo "export KWIN_LOG_PERFORMANCE_DATA=1" > /var/tmp/kwin-env
S install -m 755 /var/tmp/kwin-shim /usr/local/bin/kwin_wayland
qdbus6 org.kde.KWin /KWin org.kde.KWin.replace; sleep 30
(WAYLAND_DEBUG=client setsid ./launch.sh ff > /var/tmp/wl-$TAG.txt 2>&1 &); sleep 15
python3 drive.py ff nav "$URL" >/dev/null; sleep 1
echo "menu_start $(M)" >> /var/tmp/marks-$TAG
python3 drive.py ff wait window.res 60 >/dev/null; python3 drive.py ff eval window.res
echo "menu_end $(M)" >> /var/tmp/marks-$TAG
pkill -x firefox-esr; sleep 2
S rm -f /usr/local/bin/kwin_wayland; rm -f /var/tmp/kwin-env
qdbus6 org.kde.KWin /KWin org.kde.KWin.replace; sleep 8
cp "$F" /var/tmp/kwinperf-$TAG.csv
echo "$TAG kwin rows $(wc -l < /var/tmp/kwinperf-$TAG.csv) wl lines $(wc -l < /var/tmp/wl-$TAG.txt) shim '$(ls /usr/local/bin)'"
