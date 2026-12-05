#!/bin/bash
# glm-virtual.sh NAME [glmark2 args...]: glmark2-es2-wayland inside a private
# headless KWin (no panel/session needed), with a 1 s log of GPU devfreq clock
# and SoC temperatures. Output in /var/tmp/aref/. Runs on the Astro as the user.
set -u
NAME=$1; shift
CAP=${CAP:-600}
OUT=/var/tmp/aref; mkdir -p $OUT
export XDG_RUNTIME_DIR=/run/user/$(id -u)
GPU=/sys/class/devfreq/13000000.gpu
( while sleep 1; do
    printf '%s %s' "$(date +%s)" "$(cat $GPU/cur_freq)"
    for z in /sys/class/thermal/thermal_zone*/temp; do printf ' %s' "$(cat $z)"; done
    printf ' chg=%s\n' "$(cat /sys/class/power_supply/*battery*/status 2>/dev/null | head -1)"
  done ) > $OUT/$NAME.sensors &
SENS=$!
mkdir -p /var/tmp/kwin-headless-config
timeout -k 10 "$CAP" env XDG_CONFIG_HOME=/var/tmp/kwin-headless-config \
    dbus-run-session kwin_wayland --virtual --width 1920 --height 1080 \
    --socket wayland-glm --exit-with-session \
    "env WAYLAND_DISPLAY=wayland-glm glmark2-es2-wayland $*" > $OUT/$NAME.log 2>&1
rc=$?
kill $SENS
printf '%s\t%s\tglm-%s\trc=%s %s\n' "$(date +%H:%M:%S)" "-" "$NAME" $rc \
    "$(grep -a 'glmark2 Score' $OUT/$NAME.log)" >> /var/tmp/run-ledger.tsv
echo "glm-$NAME rc=$rc $(grep -a 'glmark2 Score' $OUT/$NAME.log)"
