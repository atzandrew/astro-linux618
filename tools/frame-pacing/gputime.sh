#!/bin/sh
# gputime.sh N PERIOD: per-process panfrost GPU time (fdinfo) for KWin and
# plasmashell around N launcher toggles. Run as the desktop user; uses sudo.
N=${1:-6}; P=${2:-1.5}
PF=$(ls /sys/bus/platform/devices/*.gpu/profiling)
sudo() { echo "${SUDO_PW:?set SUDO_PW}" | command sudo -S -p "" "$@"; }
sudo sh -c "echo 1 > $PF"
G=$(ls -d /sys/class/devfreq/*.gpu | head -1)
MX=$(tr " " "\n" < $G/available_frequencies | sort -n | tail -1); MN=$(tr " " "\n" < $G/available_frequencies | sort -n | head -1)
[ -n "$PIN" ] && sudo sh -c "echo $MX > $G/max_freq; echo $MX > $G/min_freq"
snap() { # pid -> "frag_ns vt_ns"
	sudo sh -c "cat /proc/$1/fdinfo/* 2>/dev/null" | awk '/^drm-engine-fragment:/{f+=$2} /^drm-engine-vertex-tiler:/{v+=$2} END{print f+0, v+0}'
}
K=$(pgrep -x kwin_wayland | head -1); S=$(pgrep -x plasmashell | head -1)
if [ -n "$FRAMES" ]; then
	sudo rm -f /var/tmp/kwin-ioctl.txt
	echo "${SUDO_PW:?set SUDO_PW}" | command sudo -S -p "" strace -f -qq -p $K -e trace=ioctl -o /var/tmp/kwin-ioctl.txt &
	sleep 1
fi
k0=$(snap $K); s0=$(snap $S); t0=$(date +%s.%N)
export DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u)/bus
Q=$(command -v qdbus6 || command -v qdbus || echo /usr/lib/qt6/bin/qdbus)
i=0; while [ $i -lt $N ]; do $Q org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.activateLauncherMenu >/dev/null; sleep $P; i=$((i+1)); done
k1=$(snap $K); s1=$(snap $S); t1=$(date +%s.%N)
[ -n "$FRAMES" ] && { sudo pkill -INT -x strace; sleep 1; sudo chmod a+r /var/tmp/kwin-ioctl.txt; }
sudo sh -c "echo 0 > $PF"
[ -n "$PIN" ] && sudo sh -c "echo $MN > $G/min_freq; echo $MX > $G/max_freq"
echo "$k0 $k1" | awk -v n=$N '{printf "kwin       fragment %7.1f ms  vertex/tiler %6.1f ms  (%.1f ms frag per toggle)\n", ($3-$1)/1e6, ($4-$2)/1e6, ($3-$1)/1e6/n}'
echo "$s0 $s1" | awk -v n=$N '{printf "plasmashell fragment %7.1f ms  vertex/tiler %6.1f ms\n", ($3-$1)/1e6, ($4-$2)/1e6}'
echo "window $(echo "$t1 - $t0" | bc) s, gpu $(cat /sys/class/devfreq/*.gpu/cur_freq)"
if [ -n "$FRAMES" ]; then
	a=$(grep -c "MODE_ATOMIC" /var/tmp/kwin-ioctl.txt); t=$(grep "MODE_ATOMIC" /var/tmp/kwin-ioctl.txt | grep -c "TEST_ONLY")
	echo "atomic commits: $a total, $t test-only, $((a-t)) real, $(( (a-t)/N )) per toggle"
	grep -m1 MODE_ATOMIC /var/tmp/kwin-ioctl.txt | cut -c1-220
fi
