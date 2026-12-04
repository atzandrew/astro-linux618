#!/bin/bash
# heaven-virtual.sh NAME [env assignments...]: one Heaven (Linux, Zink)
# Phoronix-mode benchmark inside a private headless KWin (--virtual, 1280x720,
# Xwayland), so no panel and no logged-in session are needed. Same Heaven
# settings as heaven-run.sh PHORONIX=1. Cap 600 s; one ledger line with FPS.
# Runs on the Astro as the user.
set -u
NAME=$1; shift
LEDGER=/var/tmp/run-ledger.tsv LOG=/var/tmp/heaven-$NAME.log
export XDG_RUNTIME_DIR=/run/user/$(id -u)
START=$(date +%s)
cat > /var/tmp/heaven-virtual-inner.sh <<'INNER'
#!/bin/bash
cd /var/tmp/heaven/bin
exec env LD_LIBRARY_PATH=./x64 MESA_LOADER_DRIVER_OVERRIDE=zink \
    PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1 "$@" \
    box64 ./heaven_x64 -project_name Heaven -data_path ../ \
    -engine_config ../data/heaven_4.0.cfg -system_script heaven/unigine.cpp \
    -sound_app null -extern_define PHORONIX,RELEASE,LANGUAGE_EN,QUALITY_MEDIUM,TESSELLATION_DISABLED \
    -video_app opengl -video_multisample 0 -video_fullscreen 0 -video_mode -1 \
    -video_width 1280 -video_height 720
INNER
chmod +x /var/tmp/heaven-virtual-inner.sh
timeout -k 5 600 dbus-run-session kwin_wayland --virtual --xwayland \
    --width 1280 --height 720 --socket wayland-heaven \
    --exit-with-session "/var/tmp/heaven-virtual-inner.sh $*" > "$LOG" 2>&1
rc=$?
FPS=$(grep -a -m1 '^FPS:' "$LOG" | cut -f2)
printf '%s\t%s\thv-%s\t-\t%d\trc=%s fps=%s virtual\n' "$(date -d @$START +%H:%M:%S)" \
    "$(date +%H:%M:%S)" "$NAME" $(( $(date +%s) - START )) $rc "${FPS:--}" >> "$LEDGER"
grep -aE '^(Time|Frames|FPS):|rror' "$LOG" | head -8
echo "hv-$NAME: rc=$rc fps=${FPS:--}"
