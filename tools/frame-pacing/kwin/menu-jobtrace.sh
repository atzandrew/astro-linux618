#!/bin/sh
# menu-jobtrace.sh TAG: KWin perf log (experiment shim) + panfrost job_trace (debug module), 45 s settle,
# 8 start-menu toggles. Restores stock KWin and job_trace=N.
TAG=$1
S() { echo "${SUDO_PW:?set SUDO_PW}" | sudo -S -p "" "$@"; }
M() { python3 -c "import time;print(time.monotonic_ns(),time.time_ns())"; }
export DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u)/bus XDG_RUNTIME_DIR=/run/user/$(id -u) WAYLAND_DISPLAY=wayland-0
F="$HOME/kwin perf statistics DSI-1.csv"; rm -f /var/tmp/marks-$TAG
P=/sys/module/panfrost/parameters/job_trace; D=/sys/kernel/debug/dri/1/job_trace
echo "export KWIN_LOG_PERFORMANCE_DATA=1" > /var/tmp/kwin-env
S install -m 755 /var/tmp/kwin-shim /usr/local/bin/kwin_wayland
qdbus6 org.kde.KWin /KWin org.kde.KWin.replace; sleep 45
K=$(pgrep -x kwin_wayland | head -1); PS=$(pgrep -x plasmashell | head -1)
echo "pids kwin $K plasmashell $PS" >> /var/tmp/marks-$TAG
S sh -c "echo Y > $P; cat $D > /dev/null"
echo "menu_start $(M)" >> /var/tmp/marks-$TAG
i=0; while [ $i -lt 8 ]; do qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.activateLauncherMenu >/dev/null; sleep 1.2; i=$((i+1)); done
echo "menu_end $(M)" >> /var/tmp/marks-$TAG
S sh -c "echo N > $P; cat $D > /var/tmp/jt-$TAG.txt"
S rm -f /usr/local/bin/kwin_wayland; rm -f /var/tmp/kwin-env
qdbus6 org.kde.KWin /KWin org.kde.KWin.replace; sleep 8
cp "$F" /var/tmp/kwinperf-$TAG.csv
echo "$TAG rows $(wc -l < /var/tmp/kwinperf-$TAG.csv) jobs $(wc -l < /var/tmp/jt-$TAG.txt); shim '$(ls /usr/local/bin)' job_trace $(cat $P)"
