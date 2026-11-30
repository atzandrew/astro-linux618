#!/bin/sh
# menu-wldebug.sh TAG: KWin perf log (experiment shim) + plasmashell WAYLAND_DEBUG=client (experiment),
# normal desktop settings, 45 s settle, 8 start-menu toggles. Restores stock KWin and plasmashell.
TAG=$1
S() { echo "${SUDO_PW:?set SUDO_PW}" | sudo -S -p "" "$@"; }
M() { python3 -c "import time;print(time.monotonic_ns(),time.time_ns())"; }
export DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u)/bus XDG_RUNTIME_DIR=/run/user/$(id -u) WAYLAND_DISPLAY=wayland-0
U=plasma-plasmashell.service
F="$HOME/kwin perf statistics DSI-1.csv"; rm -f /var/tmp/marks-$TAG
echo "export KWIN_LOG_PERFORMANCE_DATA=1" > /var/tmp/kwin-env
S install -m 755 /var/tmp/kwin-shim /usr/local/bin/kwin_wayland
qdbus6 org.kde.KWin /KWin org.kde.KWin.replace; sleep 5
systemctl --user set-environment WAYLAND_DEBUG=client
systemctl --user restart $U; sleep 45
T0=$(date "+%Y-%m-%d %H:%M:%S")
echo "menu_start $(M)" >> /var/tmp/marks-$TAG
i=0; while [ $i -lt 8 ]; do qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.activateLauncherMenu >/dev/null; sleep 1.2; i=$((i+1)); done
echo "menu_end $(M)" >> /var/tmp/marks-$TAG; sleep 2
journalctl --user -u $U --since "$T0" -o cat --no-pager | grep -E '^\[ *[0-9]+\.[0-9]+\]' > /var/tmp/wl-$TAG.txt
systemctl --user unset-environment WAYLAND_DEBUG
systemctl --user restart $U
S rm -f /usr/local/bin/kwin_wayland; rm -f /var/tmp/kwin-env
qdbus6 org.kde.KWin /KWin org.kde.KWin.replace; sleep 8
cp "$F" /var/tmp/kwinperf-$TAG.csv
echo "$TAG rows $(wc -l < /var/tmp/kwinperf-$TAG.csv) wl $(wc -l < /var/tmp/wl-$TAG.txt); shim '$(ls /usr/local/bin)'; env $(systemctl --user show-environment | grep -c WAYLAND_DEBUG); plasmashell $(pgrep -x plasmashell)"
