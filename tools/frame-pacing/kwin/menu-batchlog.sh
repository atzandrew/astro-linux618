#!/bin/sh
# menu-batchlog.sh TAG: labelling run. Experiment KWin = uncapped copy of kwin_wayland with the
# PAN_BATCHLOG test Mesa (/var/tmp/mesablog) + KWin perf log + panfrost job_trace, 45 s settle,
# 8 start-menu toggles. Restores stock KWin (shim removed), job_trace=N.
TAG=$1
S() { echo "${SUDO_PW:?set SUDO_PW}" | sudo -S -p "" "$@"; }
M() { python3 -c "import time;print(time.monotonic_ns(),time.time_ns())"; }
export DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u)/bus XDG_RUNTIME_DIR=/run/user/$(id -u) WAYLAND_DISPLAY=wayland-0
F="$HOME/kwin perf statistics DSI-1.csv"; rm -f /var/tmp/marks-$TAG /var/tmp/blog-$TAG.txt
P=/sys/module/panfrost/parameters/job_trace; D=/sys/kernel/debug/dri/1/job_trace
ML=/var/tmp/mesablog/usr/lib/aarch64-linux-gnu
rm -rf /var/tmp/shcap-$TAG; mkdir -p /var/tmp/kwnocap /var/tmp/shcap-$TAG; cp /usr/bin/kwin_wayland /var/tmp/kwnocap/kwin_wayland  # must be named kwin_wayland (KWin QPA plugin)
cat > /var/tmp/kwin-env <<ENV
export KWIN_LOG_PERFORMANCE_DATA=1
export KWIN_EXEC=/var/tmp/kwnocap/kwin_wayland
export LD_LIBRARY_PATH=$ML
export __EGL_VENDOR_LIBRARY_FILENAMES=/var/tmp/mesablog/usr/share/glvnd/egl_vendor.d/50_mesa.json
export GBM_BACKENDS_PATH=$ML/gbm
export PAN_BATCHLOG=/var/tmp/blog-$TAG.txt
export MESA_SHADER_CAPTURE_PATH=/var/tmp/shcap-$TAG
ENV
S install -m 755 /var/tmp/kwin-shim /usr/local/bin/kwin_wayland
qdbus6 org.kde.KWin /KWin org.kde.KWin.replace
# guard: experiment KWin must be up within 8 s, else drop the shim so the wrapper restarts stock KWin
n=0; K=; while [ $n -lt 16 ] && [ -z "$K" ]; do sleep 0.5; K=$(pgrep -f '^/var/tmp/kwnocap/kwin_wayland' | head -1); n=$((n+1)); done
if [ -z "$K" ]; then S rm -f /usr/local/bin/kwin_wayland; rm -f /var/tmp/kwin-env; echo "ABORT: experiment KWin did not start; shim removed"; exit 1; fi
sleep 45
K=$(pgrep -f '^/var/tmp/kwnocap/kwin_wayland' | head -1); PS=$(pgrep -x plasmashell | head -1)
echo "pids kwin $K plasmashell $PS" >> /var/tmp/marks-$TAG
echo "kwin maps: $(grep -c mesablog /proc/$K/maps) test-Mesa mappings"
S sh -c "echo Y > $P; cat $D > /dev/null"
echo "menu_start $(M)" >> /var/tmp/marks-$TAG
i=0; while [ $i -lt 8 ]; do qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.activateLauncherMenu >/dev/null; sleep 1.2; i=$((i+1)); done
echo "menu_end $(M)" >> /var/tmp/marks-$TAG
S sh -c "echo N > $P; cat $D > /var/tmp/jt-$TAG.txt"
S rm -f /usr/local/bin/kwin_wayland; rm -f /var/tmp/kwin-env
qdbus6 org.kde.KWin /KWin org.kde.KWin.replace; sleep 8
rm -rf /var/tmp/kwnocap
cp "$F" /var/tmp/kwinperf-$TAG.csv
echo "$TAG rows $(wc -l < /var/tmp/kwinperf-$TAG.csv) jobs $(wc -l < /var/tmp/jt-$TAG.txt) batches $(wc -l < /var/tmp/blog-$TAG.txt); shim '$(ls /usr/local/bin)' job_trace $(cat $P); kwin now $(readlink /proc/$(pgrep -x kwin_wayland | head -1)/exe)"
