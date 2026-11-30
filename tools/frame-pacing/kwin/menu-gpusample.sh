#!/bin/sh
# menu-gpusample.sh TAG: KWin perf log (experiment shim) + 1 kHz panfrost fdinfo sampling of KWin and
# plasmashell, 45 s settle, 8 start-menu toggles. Restores stock KWin and profiling.
TAG=$1
S() { echo "${SUDO_PW:?set SUDO_PW}" | sudo -S -p "" "$@"; }
M() { python3 -c "import time;print(time.monotonic_ns(),time.time_ns())"; }
export DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u)/bus XDG_RUNTIME_DIR=/run/user/$(id -u) WAYLAND_DISPLAY=wayland-0
F="$HOME/kwin perf statistics DSI-1.csv"; rm -f /var/tmp/marks-$TAG
PF=$(ls /sys/bus/platform/devices/*.gpu/profiling)
echo "export KWIN_LOG_PERFORMANCE_DATA=1" > /var/tmp/kwin-env
S install -m 755 /var/tmp/kwin-shim /usr/local/bin/kwin_wayland
qdbus6 org.kde.KWin /KWin org.kde.KWin.replace; sleep 45
S sh -c "echo 1 > $PF"
K=$(pgrep -x kwin_wayland | head -1); P=$(pgrep -x plasmashell | head -1)
S nice -n -5 python3 /var/tmp/gpusamp.py /var/tmp/gs-$TAG.txt 12 $K $P & sleep 1
echo "menu_start $(M)" >> /var/tmp/marks-$TAG
i=0; while [ $i -lt 8 ]; do qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.activateLauncherMenu >/dev/null; sleep 1.2; i=$((i+1)); done
echo "menu_end $(M)" >> /var/tmp/marks-$TAG; wait
S sh -c "echo 0 > $PF"
S rm -f /usr/local/bin/kwin_wayland; rm -f /var/tmp/kwin-env
qdbus6 org.kde.KWin /KWin org.kde.KWin.replace; sleep 8
cp "$F" /var/tmp/kwinperf-$TAG.csv
echo "$TAG rows $(wc -l < /var/tmp/kwinperf-$TAG.csv) samples $(wc -l < /var/tmp/gs-$TAG.txt) pids $K $P; shim '$(ls /usr/local/bin)' profiling $(cat $PF)"
