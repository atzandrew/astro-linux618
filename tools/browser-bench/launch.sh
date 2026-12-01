#!/bin/sh
# launch.sh ff|cr — start a browser in the running Plasma session with a
# fresh profile and its remote-control port (Marionette 2828 / CDP 9222).
# Environment copied from plasmashell (Wayland, D-Bus, PAN_MESA_DEBUG).
set -e
P=$(pgrep -u "$(id -u)" -x plasmashell | head -1)
eval "$(tr '\0' '\n' < /proc/$P/environ | grep -E '^(WAYLAND_DISPLAY|XDG_RUNTIME_DIR|DBUS_SESSION_BUS_ADDRESS|PAN_MESA_DEBUG|XDG_SESSION_TYPE|XDG_CURRENT_DESKTOP|DISPLAY|XAUTHORITY)=' | sed 's/^/export /; s/=\(.*\)$/="\1"/')"
[ -n "$PMD" ] && export PAN_MESA_DEBUG="$PMD"
# MESA=/dir/usr: test Mesa build for this browser only (LD_LIBRARY_PATH + GBM backends)
[ -n "$MESA" ] && export LD_LIBRARY_PATH="$MESA/lib/aarch64-linux-gnu" GBM_BACKENDS_PATH="$MESA/lib/aarch64-linux-gnu/gbm"
D=/var/tmp/bb-profile-$1; rm -rf "$D"; mkdir -p "$D"
# FFBIN=/path/to/firefox: another Firefox build (e.g. Mozilla's tarball) instead of firefox-esr
# FFPREFS="name=value;name=value" -> user.js (Firefox only)
echo "$FFPREFS" | tr ";" "\n" | grep = | sed "s/^\([^=]*\)=\(.*\)$/user_pref(\"\1\", \2);/" > "$D/user.js"
case $1 in
ff) export MOZ_REMOTE_ALLOW_SYSTEM_ACCESS=1; exec "${FFBIN:-firefox-esr}" --marionette -remote-allow-system-access --no-remote --profile "$D" about:blank ;;
cr) exec chromium --remote-debugging-port=9222 --user-data-dir="$D" --no-first-run --no-default-browser-check about:blank ;;
esac
