#!/bin/sh
# menu-committhread.sh TAG: KWin perf log (experiment shim) + strace of KWin's DRM commit thread only
# (DSI-1; main thread unperturbed), 45 s settle, 8 start-menu toggles. Restores stock KWin.
TAG=$1
S() { echo "${SUDO_PW:?set SUDO_PW}" | sudo -S -p "" "$@"; }
M() { python3 -c "import time;print(time.monotonic_ns(),time.time_ns())"; }
export DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u)/bus XDG_RUNTIME_DIR=/run/user/$(id -u) WAYLAND_DISPLAY=wayland-0
F="$HOME/kwin perf statistics DSI-1.csv"; rm -f /var/tmp/marks-$TAG
echo "export KWIN_LOG_PERFORMANCE_DATA=1" > /var/tmp/kwin-env
S install -m 755 /var/tmp/kwin-shim /usr/local/bin/kwin_wayland
qdbus6 org.kde.KWin /KWin org.kde.KWin.replace; sleep 45
K=$(pgrep -x kwin_wayland | head -1); T=$(grep -l "^DSI-1$" /proc/$K/task/*/comm | cut -d/ -f5)
S sh -c "strace -p $T -e signal=none -ttt -T -o /var/tmp/st-$TAG.txt & echo \$! > /var/tmp/st.pid"
sleep 2; :
echo "menu_start $(M)" >> /var/tmp/marks-$TAG
i=0; while [ $i -lt 8 ]; do qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.activateLauncherMenu >/dev/null; sleep 1.2; i=$((i+1)); done
echo "menu_end $(M)" >> /var/tmp/marks-$TAG
S sh -c 'kill $(cat /var/tmp/st.pid)'
sleep 1; echo "uptime_vs $(M) $(cat /proc/uptime)" >> /var/tmp/marks-$TAG
S rm -f /usr/local/bin/kwin_wayland; rm -f /var/tmp/kwin-env
qdbus6 org.kde.KWin /KWin org.kde.KWin.replace; sleep 8
cp "$F" /var/tmp/kwinperf-$TAG.csv
echo "$TAG rows $(wc -l < /var/tmp/kwinperf-$TAG.csv) st $(grep -c ATOMIC /var/tmp/st-$TAG.txt); shim '$(ls /usr/local/bin)' dbg $(cat /sys/module/mediatek_drm/parameters/cmd_debug) strace $(pgrep -x strace)"
