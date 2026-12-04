#!/bin/bash
# d3d11-run.sh NAME EXE [ARGS...]: run one Windows program through
# Box64 + Wine + DXVK on our PanVK, with the same guards as heaven-run.sh:
# a hard time cap (CAP env, default 180 s), panel switched off and one
# ledger line on any exit. Output goes to /var/tmp/dxvk-NAME.log and the
# DXVK logs to /var/tmp/dxvk-NAME/. Extra environment via ENV="A=1 B=2".
# WINE= and WINEPREFIX= select the Wine build and prefix (default: 64-bit
# Wine 10.0 and /var/tmp/wineprefix-dxvk; WoW64: /var/tmp/wine-10.0-amd64-wow64
# and /var/tmp/wineprefix-wow64). Runs on the Astro.
set -u
BOX64=${BOX64:-box64}  # e.g. /var/tmp/box64-0.4.4/box64 (self-built)
NAME=$1 EXE=$2; shift 2
CAP=${CAP:-180}
LEDGER=/var/tmp/run-ledger.tsv
WINE=${WINE:-/var/tmp/wine-10.0-amd64}
W=$WINE/bin/wine64; [ -x "$W" ] || W=$WINE/bin/wine
X=$(pgrep -a Xwayland | grep -o " :[0-9]*" | head -1 | tr -d " ")
export DISPLAY=${X:-:0} XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 \
       DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus
export XAUTHORITY=$(ls /run/user/1000/xauth_* | head -1)
export WINEPREFIX=${WINEPREFIX:-/var/tmp/wineprefix-dxvk} WINEDEBUG=-all BOX64_LOG=0 \
       PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1 \
       VK_ICD_FILENAMES=/usr/local/share/vulkan/icd.d/panvk-v9-test.json \
       DXVK_LOG_PATH=/var/tmp/dxvk-$NAME DXVK_LOG_LEVEL=info DXVK_HUD=
START=$(date +%s) PID= RESULT=interrupted

cleanup() {
    [ -n "$PID" ] && kill "$PID" 2>/dev/null
    timeout 20 "$BOX64" "$WINE/bin/wineserver" -k >/dev/null 2>&1
    kscreen-doctor --dpms off >/dev/null 2>&1; sleep 2
    kscreen-doctor --dpms off >/dev/null 2>&1
    local end=$(date +%s)
    printf '%s\t%s\tdxvk-%s\t-\t%d\t%s\n' "$(date -d @$START +%H:%M:%S)" \
        "$(date -d @$end +%H:%M:%S)" "$NAME" $(( end - START )) "$RESULT" >> "$LEDGER"
    echo "dxvk-$NAME: $(( end - START )) s, $RESULT, panel=$(cat /sys/class/drm/card*-DSI-1/dpms)"
}
trap cleanup EXIT
trap 'RESULT=killed; exit 1' INT TERM

rm -rf "/var/tmp/dxvk-$NAME"; mkdir -p "/var/tmp/dxvk-$NAME"
kscreen-doctor --dpms on >/dev/null 2>&1
env ${ENV:-} timeout -k 5 "$CAP" "$BOX64" "$W" "$EXE" "$@" \
    > "/var/tmp/dxvk-$NAME.log" 2>&1 &
PID=$!
wait $PID; rc=$?
case $rc in 0) RESULT=ok ;; 124|137) RESULT=capped ;; *) RESULT=exit-$rc ;; esac
cat "/var/tmp/dxvk-$NAME.log" | grep -v '^\[BOX64\]' | tail -20
