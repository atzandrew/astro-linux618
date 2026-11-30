#!/bin/sh
# kwgpu.sh SECONDS: KWin GPU time (panfrost fdinfo) and atomic commits over SECONDS,
# GPU pinned at its top clock. Optional STIM="command" runs during the window.
T=${1:-5}
sudo() { echo "${SUDO_PW:?set SUDO_PW}" | command sudo -S -p "" "$@"; }
PF=$(ls /sys/bus/platform/devices/*.gpu/profiling); G=$(ls -d /sys/class/devfreq/*.gpu | head -1)
MX=$(tr " " "\n" < $G/available_frequencies | sort -n | tail -1); MN=$(tr " " "\n" < $G/available_frequencies | sort -n | head -1)
sudo sh -c "echo 1 > $PF; echo $MX > $G/max_freq; echo $MX > $G/min_freq"
K=$(pgrep -x kwin_wayland | head -1)
snap() { sudo sh -c "cat /proc/$1/fdinfo/* 2>/dev/null" | awk '/^drm-engine-fragment:/{f+=$2} /^drm-engine-vertex-tiler:/{v+=$2} END{print f+0, v+0}'; }
export XDG_RUNTIME_DIR=/run/user/$(id -u) WAYLAND_DISPLAY=wayland-0 SDL_VIDEODRIVER=wayland DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u)/bus
[ -n "$STIM" ] && { sh -c "$STIM" >/dev/null 2>&1 & SP=$!; sleep 3; }
sudo rm -f /var/tmp/kwin-ioctl.txt
echo "${SUDO_PW:?set SUDO_PW}" | command sudo -S -p "" strace -f -qq -p $K -e trace=ioctl -o /var/tmp/kwin-ioctl.txt & sleep 1
k0=$(snap $K); sleep $T; k1=$(snap $K)
sudo pkill -INT -x strace; sleep 1
[ -n "$STIM" ] && { pkill -P $SP 2>/dev/null; kill $SP 2>/dev/null; pkill -x ffplay; }
sudo sh -c "echo 0 > $PF; echo $MN > $G/min_freq; echo $MX > $G/max_freq"
c=$(sudo grep -c MODE_ATOMIC /var/tmp/kwin-ioctl.txt)
echo "$k0 $k1 $c" | awk -v t=$T '{f=($3-$1)/1e6; v=($4-$2)/1e6; printf "kwin frag %.1f ms, vt %.1f ms over %ss; %d commits; %.2f ms frag/frame\n", f, v, t, $5, ($5? f/$5 : 0)}'
