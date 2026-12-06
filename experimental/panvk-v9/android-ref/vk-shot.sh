#!/bin/bash
# vk-shot.sh NAME DELAY SAMPLE [env...]: one Sascha sample (x5 build, shader cache off)
# in a private headless KWin (2340x1080, like vks-env.sh), spectacle screenshot of that
# virtual output after DELAY s. SAMPLE=heaven: Heaven DX11 (DXVK, Xwayland, 1280x720,
# time-driven benchmark camera). The private KWin skips its screenshot permission check
# (KWIN_SCREENSHOT_NO_PERMISSION_CHECKS; its private config has no menu for KService). Output /var/tmp/shots/NAME.png. No panel, no session.
NAME=$1 DELAY=$2 S=$3; shift 3
mkdir -p /var/tmp/shots /var/tmp/kwin-headless-config
export XDG_RUNTIME_DIR=/run/user/$(id -u)
ICD=${VKSHOT_ICD:-/var/tmp/panvk-v9-x5/share/vulkan/icd.d/panfrost_icd.aarch64.json}
ENVS="PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1 VK_ICD_FILENAMES=$ICD MESA_SHADER_CACHE_DISABLE=true $*"
rm -f /var/tmp/shots/$NAME.png
if [ "$S" = heaven ]; then
  W=1280 H=720 XW=--xwayland
  APP="cd /var/tmp/heaven-win/bin; env WINEPREFIX=/var/tmp/wineprefix-wow64 WINEDEBUG=-all BOX64_LOG=0 $ENVS box64 /var/tmp/wine-10.0-amd64-wow64/bin/wine Heaven.exe -project_name Heaven -data_path ../ -engine_config ../data/heaven_4.0.cfg -system_script heaven/unigine.cpp -sound_app null -extern_define PHORONIX,RELEASE,LANGUAGE_EN,QUALITY_MEDIUM,TESSELLATION_DISABLED -video_app direct3d11 -video_multisample 0 -video_fullscreen 1 -video_mode -1 -video_width 1280 -video_height 720"
else
  W=2340 H=1080 XW=
  APP="env WAYLAND_DISPLAY=wayland-shot $ENVS /var/tmp/vks/bin/$S -rp /var/tmp/vks/ -w 2340 -h 1080 -f"
fi
cat > /var/tmp/shots/inner.sh <<INNER
#!/bin/bash
( $APP ) > /var/tmp/shots/$NAME.log 2>&1 &
sleep $DELAY
WAYLAND_DISPLAY=wayland-shot QT_QPA_PLATFORM=wayland timeout 30 spectacle -b -n -f -o /var/tmp/shots/$NAME.png > /var/tmp/shots/$NAME.spec 2>&1
pkill -f "vks/bin/$S"; pkill -f Heaven.exe
sleep 2
INNER
chmod +x /var/tmp/shots/inner.sh
timeout -k 10 $((DELAY + 90)) env KWIN_SCREENSHOT_NO_PERMISSION_CHECKS=1 XDG_CONFIG_HOME=/var/tmp/kwin-headless-config \
  dbus-run-session kwin_wayland --virtual $XW --width $W --height $H \
  --socket wayland-shot --exit-with-session /var/tmp/shots/inner.sh > /var/tmp/shots/$NAME.kwin 2>&1
[ "$S" = heaven ] && timeout 20 box64 /var/tmp/wine-10.0-amd64-wow64/bin/wineserver -k >/dev/null 2>&1
echo "$NAME: $(stat -c %s /var/tmp/shots/$NAME.png 2>/dev/null || { echo none; tail -2 /var/tmp/shots/$NAME.spec; })"
