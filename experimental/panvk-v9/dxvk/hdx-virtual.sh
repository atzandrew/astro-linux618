#!/bin/bash
# hdx-virtual.sh NAME [env assignments...]: Heaven DX11 (Wine 10.0 WoW64 +
# DXVK) Phoronix run inside a private headless KWin (--virtual, Xwayland),
# no panel or session needed. CAP (default 240 s) bounds it; reports FPS if
# Heaven finished and the number of new panfrost job timeouts/faults.
# Runs on the Astro as the user.
set -u
NAME=$1; shift
CAP=${CAP:-240}
# Resolution: KWin started with the user's config applies the panel's saved
# portrait orientation to the virtual output, and Heaven then renders 726x720
# windowed or 600x800 fullscreen. With a private empty XDG_CONFIG_HOME the
# output is a plain 1280x720 landscape one and fullscreen renders exactly
# 1280x720 (windowed: 1280x700). README 2026-12-04 11:45.
FS=${FS:-1}
LEDGER=/var/tmp/run-ledger.tsv LOG=/var/tmp/hdxv-$NAME.log
export XDG_RUNTIME_DIR=/run/user/$(id -u)
START=$(date +%s)
F0=$(dmesg | grep -ciE "panfrost.*(fault|timeout)")
cat > /var/tmp/hdxv-inner.sh <<INNER
#!/bin/bash
cd /var/tmp/heaven-win/bin
exec env WINEPREFIX=/var/tmp/wineprefix-wow64 WINEDEBUG=-all BOX64_LOG=0 \
    PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1 "\$@" \
    box64 /var/tmp/wine-10.0-amd64-wow64/bin/wine Heaven.exe -project_name Heaven \
    -data_path ../ -engine_config ../data/heaven_4.0.cfg \
    -system_script heaven/unigine.cpp -sound_app null \
    -extern_define PHORONIX,RELEASE,LANGUAGE_EN,QUALITY_MEDIUM,TESSELLATION_DISABLED \
    -video_app direct3d11 -video_multisample 0 -video_fullscreen $FS \
    -video_mode -1 -video_width 1280 -video_height 720
INNER
chmod +x /var/tmp/hdxv-inner.sh
# Heaven logs the score to log.html before exiting; the exit itself can hang
# in X11 WSI swapchain teardown (README 2026-12-04 10:30), so a watcher
# ends the run 15 s after Heaven logs "quit" and the score comes from there.
HLOG=/var/tmp/wineprefix-wow64/drive_c/users/$(id -un)/Heaven/log.html
rm -f "$HLOG"
( while sleep 5; do
    grep -q "Unigine~# quit" "$HLOG" 2>/dev/null && { sleep 15; pkill -f Heaven.exe; break; }
  done ) &
WATCH=$!
mkdir -p /var/tmp/kwin-headless-config
timeout -k 10 "$CAP" env XDG_CONFIG_HOME=/var/tmp/kwin-headless-config \
    dbus-run-session kwin_wayland --virtual --xwayland \
    --width 1280 --height 720 --socket wayland-hdxv \
    --exit-with-session "/var/tmp/hdxv-inner.sh $*" > "$LOG" 2>&1
rc=$?
timeout 20 box64 /var/tmp/wine-10.0-amd64-wow64/bin/wineserver -k >/dev/null 2>&1
pkill -f hdxv-inner.sh; pkill -f "Heaven.exe"
F1=$(dmesg | grep -ciE "panfrost.*(fault|timeout)")
kill $WATCH 2>/dev/null
FPS=$(tr -d '\r' < "$LOG" | grep -a -m1 '^FPS:' | cut -f2)
[ -z "$FPS" ] && FPS=$(sed 's/&nbsp;//g' "$HLOG" 2>/dev/null | grep -o 'FPS: *[0-9.]*' | head -1 | tr -dc '0-9.')
printf '%s\t%s\thdxv-%s\t-\t%d\trc=%s fps=%s gpu_faults=%s virtual\n' "$(date -d @$START +%H:%M:%S)" \
    "$(date +%H:%M:%S)" "$NAME" $(( $(date +%s) - START )) $rc "${FPS:--}" $((F1-F0)) >> "$LEDGER"
echo "hdxv-$NAME: rc=$rc fps=${FPS:--} new gpu faults/timeouts=$((F1-F0))"
