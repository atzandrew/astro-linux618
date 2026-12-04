#!/bin/bash
# heaven-dx11-run.sh NAME [SHOT_S...]: one Unigine Heaven 4.0 (Windows,
# 32-bit) Phoronix-mode run through Box64 + Wine WoW64 + DXVK (D3D11) on our
# PanVK. Same settings as the Zink run (README 2026-12-03: 10.88 FPS):
# 1280x720 windowed, Medium, tessellation off, sound off.
# Screenshots at the given seconds after launch (default 120 180) into
# /var/tmp/hdx-NAME/. Guards as heaven-run.sh: hard cap (CAP, default
# 600 s), Wine killed and panel off on any exit, one ledger line.
# Heaven itself: /var/tmp/heaven-win (innoextract of Unigine_Heaven-4.0.exe,
# app/ contents). WINE=, WINEPREFIX= and BOX64= override the Wine build,
# prefix and Box64 binary. Runs on the Astro.
set -u
BOX64=${BOX64:-box64}  # e.g. /var/tmp/box64-0.4.4/box64 (self-built)
NAME=$1; shift
SHOTS=${*:-120 180}
CAP=${CAP:-600}
LEDGER=/var/tmp/run-ledger.tsv OUT=/var/tmp/hdx-$NAME LOG=/var/tmp/hdx-$NAME.log
WINE=${WINE:-/var/tmp/wine-10.0-amd64-wow64}
X=$(pgrep -a Xwayland | grep -o " :[0-9]*" | head -1 | tr -d " ")
export DISPLAY=${X:-:0} XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 \
       DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus
export XAUTHORITY=$(ls /run/user/1000/xauth_* | head -1)
export WINEPREFIX=${WINEPREFIX:-/var/tmp/wineprefix-wow64} WINEDEBUG=-all BOX64_LOG=0 \
       PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1 \
       DXVK_LOG_PATH=$OUT DXVK_LOG_LEVEL=info
START=$(date +%s) PID= RESULT=interrupted

cleanup() {
    [ -n "$PID" ] && kill "$PID" 2>/dev/null
    timeout 20 "$BOX64" "$WINE/bin/wineserver" -k >/dev/null 2>&1
    kscreen-doctor --dpms off >/dev/null 2>&1; sleep 2
    kscreen-doctor --dpms off >/dev/null 2>&1
    local end=$(date +%s) shots=$(ls "$OUT"/*.png 2>/dev/null | wc -l)
    local fps=$(grep -a -m1 '^FPS:' "$LOG" 2>/dev/null | tr -d '\r' | cut -f2)
    printf '%s\t%s\thdx-%s\t%d\t%d\t%s fps=%s\n' "$(date -d @$START +%H:%M:%S)" \
        "$(date -d @$end +%H:%M:%S)" "$NAME" "$shots" $(( end - START )) \
        "$RESULT" "${fps:--}" >> "$LEDGER"
    echo "hdx-$NAME: $shots shots, $(( end - START )) s, $RESULT, fps=${fps:--}, panel=$(cat /sys/class/drm/card*-DSI-1/dpms)"
}
trap cleanup EXIT
trap 'RESULT=killed; exit 1' INT TERM

rm -rf "$OUT"; mkdir -p "$OUT"
kscreen-doctor --dpms on >/dev/null 2>&1
cd /var/tmp/heaven-win/bin
timeout -k 5 "$CAP" "$BOX64" "$WINE/bin/wine" Heaven.exe -project_name Heaven \
    -data_path ../ -engine_config ../data/heaven_4.0.cfg \
    -system_script heaven/unigine.cpp -sound_app null \
    -extern_define PHORONIX,RELEASE,LANGUAGE_EN,QUALITY_MEDIUM,TESSELLATION_DISABLED \
    -video_app direct3d11 -video_multisample 0 -video_fullscreen 0 \
    -video_mode -1 -video_width 1280 -video_height 720 > "$LOG" 2>&1 &
PID=$!

for t in $SHOTS; do
    while [ $(( $(date +%s) - START )) -lt "$t" ]; do
        kill -0 "$PID" 2>/dev/null || break 2
        sleep 1
    done
    timeout 15 spectacle -b -n -a -o "$OUT/t$t.png" >/dev/null 2>&1 \
        || echo "shot t$t: spectacle failed or timed out" >&2
done
wait "$PID"; rc=$?
case $rc in 0) RESULT=ok ;; 124|137) RESULT=capped ;; *) RESULT=exit-$rc ;; esac
grep -a -vE '^\[BOX64\]' "$LOG" | tr -d '\r' | grep -aE 'Phoronix|Time:|Frames:|FPS:|rror|Renderer' | head -12
