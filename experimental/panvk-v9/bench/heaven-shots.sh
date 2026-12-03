#!/bin/bash
# heaven-shots.sh NAME FIRST COUNT INTERVAL [env assignments...]: panel on,
# run Heaven windowed (RELEASE demo loop, Medium, no tessellation), take COUNT
# screenshots, the first after FIRST s then every INTERVAL s, stop, panel off.
NAME=$1 FIRST=$2 COUNT=$3 INTERVAL=$4; shift 4
cd /var/tmp/heaven/bin
export DISPLAY=:0 XDG_RUNTIME_DIR=/run/user/1000 XAUTHORITY=$(ls /run/user/1000/xauth_* | head -1) \
       WAYLAND_DISPLAY=wayland-0 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus LD_LIBRARY_PATH=./x64
kscreen-doctor --dpms on >/dev/null 2>&1
env "$@" box64 ./heaven_x64 -project_name Heaven -data_path ../ -engine_config ../data/heaven_4.0.cfg \
    -system_script heaven/unigine.cpp -sound_app null -extern_define RELEASE,LANGUAGE_EN,QUALITY_MEDIUM,TESSELLATION_DISABLED \
    -video_app opengl -video_multisample 0 -video_fullscreen 0 -video_mode -1 -video_width 1280 -video_height 720 \
    > /var/tmp/heaven-$NAME.log 2>&1 &
PID=$!
mkdir -p /var/tmp/shots-$NAME; rm -f /var/tmp/shots-$NAME/*.png
sleep "$FIRST"
for i in $(seq 1 "$COUNT"); do
    spectacle -b -n -a -o /var/tmp/shots-$NAME/$i.png >/dev/null 2>&1
    [ "$i" -lt "$COUNT" ] && sleep "$INTERVAL"
done
kill $PID; sleep 2; kill -9 $PID 2>/dev/null
kscreen-doctor --dpms off >/dev/null 2>&1; sleep 3; kscreen-doctor --dpms off >/dev/null 2>&1
ls /var/tmp/shots-$NAME; cat /sys/class/drm/card*-DSI-1/dpms
