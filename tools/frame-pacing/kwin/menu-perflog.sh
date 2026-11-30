#!/bin/sh
# menu-perflog.sh TAG: KWin perf log (experiment shim) after a 45 s settle: 8 start-menu toggles,
# then 8 s of windowed es2gears. Restores stock KWin. Works on the Astro and the Cosmo.
TAG=$1
S() { echo "${SUDO_PW:?set SUDO_PW}" | sudo -S -p "" "$@"; }
M() { python3 -c "import time;print(time.monotonic_ns())"; }
export DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u)/bus XDG_RUNTIME_DIR=/run/user/$(id -u) WAYLAND_DISPLAY=wayland-0
F="$HOME/kwin perf statistics DSI-1.csv"; rm -f /var/tmp/marks-$TAG
echo "export KWIN_LOG_PERFORMANCE_DATA=1" > /var/tmp/kwin-env
S install -m 755 /var/tmp/kwin-shim /usr/local/bin/kwin_wayland
qdbus6 org.kde.KWin /KWin org.kde.KWin.replace; sleep 45
echo "menu_start $(M)" >> /var/tmp/marks-$TAG
i=0; while [ $i -lt 8 ]; do qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.activateLauncherMenu >/dev/null; sleep 1.2; i=$((i+1)); done
echo "menu_end $(M)" >> /var/tmp/marks-$TAG; sleep 2
timeout 12 es2gears_wayland >/dev/null 2>&1 & sleep 3; echo "win_start $(M)" >> /var/tmp/marks-$TAG; sleep 8; echo "win_end $(M)" >> /var/tmp/marks-$TAG; wait
S rm -f /usr/local/bin/kwin_wayland; rm -f /var/tmp/kwin-env
qdbus6 org.kde.KWin /KWin org.kde.KWin.replace; sleep 8
cp "$F" /var/tmp/kwinperf-$TAG.csv; echo "$TAG rows $(wc -l < /var/tmp/kwinperf-$TAG.csv); shim $(ls /usr/local/bin)"
