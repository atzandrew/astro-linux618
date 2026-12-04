#!/bin/bash
# heaven-run.sh NAME FIRST COUNT INTERVAL [env assignments...]
# FIRST = seconds after Heaven logs that its world has loaded (stdout is
# line-buffered via stdbuf so the log line arrives in time; loading takes
# 25-40 s, longer with PANVK_DEBUG=sync).
# One Heaven launch on the Astro with a watchdog, logged to the run ledger.
# Zink on our PanVK, 1280x720 windowed, Medium, no tessellation. Takes COUNT
# screenshots into /var/tmp/hab-NAME/, the first FIRST s after launch, then
# every INTERVAL s. Guarantees:
#   - each screenshot is limited to 15 s (a hung spectacle is killed),
#   - the whole launch is limited to FIRST + COUNT*(INTERVAL+15) + 30 s,
#   - Heaven is killed and the panel switched off on any exit,
#   - one line per launch is appended to /var/tmp/run-ledger.tsv:
#     start end name shots panel_on_s result
# PHORONIX=1: Heaven's timed benchmark (the 10.88 FPS setup); after the
# screenshots the script waits for Heaven to finish (cap 600 s from launch)
# and the ledger result gets fps=<FPS>.
# Runs on the Astro.
set -u
NAME=$1 FIRST=$2 COUNT=$3 INTERVAL=$4; shift 4
LEDGER=/var/tmp/run-ledger.tsv
OUT=/var/tmp/hab-$NAME
X=$(pgrep -a Xwayland | grep -o " :[0-9]*" | head -1 | tr -d " ")
export DISPLAY=${X:-:0} XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 \
       DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus
export XAUTHORITY=$(ls /run/user/1000/xauth_* | head -1)
CAP=$(( 150 + FIRST + COUNT * (INTERVAL + 15) + 30 ))
DEFINES=RELEASE,LANGUAGE_EN,QUALITY_MEDIUM,TESSELLATION_DISABLED
[ "${PHORONIX:-0}" = 1 ] && DEFINES=PHORONIX,$DEFINES CAP=600
START=$(date +%s) PID= RESULT=interrupted

cleanup() {
    [ -n "$PID" ] && kill "$PID" 2>/dev/null && sleep 2 && kill -9 "$PID" 2>/dev/null
    kscreen-doctor --dpms off >/dev/null 2>&1; sleep 2
    kscreen-doctor --dpms off >/dev/null 2>&1
    local end=$(date +%s) shots=$(ls "$OUT"/*.png 2>/dev/null | wc -l)
    printf '%s\t%s\t%s\t%d\t%d\t%s\n' "$(date -d @$START +%H:%M:%S)" \
        "$(date -d @$end +%H:%M:%S)" "$NAME" "$shots" $(( end - START )) \
        "$RESULT${FPS:+ fps=$FPS}" >> "$LEDGER"
    echo "$NAME: $shots shots, $(( end - START )) s, $RESULT, panel=$(cat /sys/class/drm/card*-DSI-1/dpms)"
}
trap cleanup EXIT
trap 'RESULT=killed; exit 1' INT TERM

rm -rf "$OUT"; mkdir -p "$OUT"
kscreen-doctor --dpms on >/dev/null 2>&1
cd /var/tmp/heaven/bin
env LD_LIBRARY_PATH=./x64 MESA_LOADER_DRIVER_OVERRIDE=zink \
    PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1 "$@" \
    stdbuf -oL -eL box64 ./heaven_x64 -project_name Heaven -data_path ../ \
    -engine_config ../data/heaven_4.0.cfg -system_script heaven/unigine.cpp \
    -sound_app null -extern_define $DEFINES \
    -video_app opengl -video_multisample 0 -video_fullscreen 0 -video_mode -1 \
    -video_width 1280 -video_height 720 > /var/tmp/heaven-$NAME.log 2>&1 &
PID=$!

LOG=/var/tmp/heaven-$NAME.log
while ! grep -q 'heaven/heaven.world' "$LOG" 2>/dev/null; do
    kill -0 "$PID" 2>/dev/null || { RESULT=heaven-exited-loading; exit 1; }
    if [ $(( $(date +%s) - START )) -ge 150 ]; then RESULT=load-timeout; exit 1; fi
    sleep 1
done
echo "world loaded after $(( $(date +%s) - START )) s" >&2
sleep "$FIRST"
for i in $(seq 1 "$COUNT"); do
    if [ $(( $(date +%s) - START )) -ge "$CAP" ]; then RESULT=capped; exit 1; fi
    kill -0 "$PID" 2>/dev/null || { RESULT=heaven-exited; exit 1; }
    timeout 15 spectacle -b -n -a -o "$OUT/$i.png" >/dev/null 2>&1 \
        || echo "shot $i: spectacle failed or timed out" >&2
    [ "$i" -lt "$COUNT" ] && sleep "$INTERVAL"
done
if [ "${PHORONIX:-0}" = 1 ]; then
    while kill -0 "$PID" 2>/dev/null; do
        if [ $(( $(date +%s) - START )) -ge "$CAP" ]; then RESULT=capped; exit 1; fi
        sleep 2
    done
    FPS=$(grep -m1 '^FPS:' "$LOG" | cut -f2)
    grep -E '^(Time|Frames|FPS):' "$LOG"
fi
RESULT=ok
