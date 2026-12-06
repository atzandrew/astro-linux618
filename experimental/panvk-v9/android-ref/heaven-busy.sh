#!/bin/bash
# heaven-busy.sh TAG [env...]: is Heaven DX11 GPU-bound? Runs qfps.sh (Heaven via
# box64/Wine/DXVK on PanVK, headless KWin) with the GPU pinned at 748 MHz (min_freq: the
# kernel has no performance governor) and, once PanVK's frame log reaches t=START s after
# device creation (default 32: inside qfps's 30-50 s window), takes for
# WIN s (default 15): Mali counters (pfcnt), panfrost fdinfo per process, and per-thread
# CPU time of every process (top -H). Output /var/tmp/aref/hb-TAG.*. Astro, as the user,
# SUDO_PW for the sysfs writes.
set -u
TAG=$1; shift
START=${START:-32} WIN=${WIN:-15}
O=/var/tmp/aref/hb-$TAG; mkdir -p /var/tmp/aref
sudo() { echo "${SUDO_PW:?set SUDO_PW}" | command sudo -S -p "" "$@"; }
G=/sys/class/devfreq/13000000.gpu; MINF=$(cat $G/min_freq)
PF=/sys/bus/platform/drivers/panfrost/13000000.gpu/profiling
sudo sh -c "echo Y > /sys/module/panfrost/parameters/unstable_ioctls; echo 1 > $PF; echo 748000000 > $G/min_freq"
trap 'sudo sh -c "echo $MINF > $G/min_freq; echo 0 > $PF; echo N > /sys/module/panfrost/parameters/unstable_ioctls"' EXIT

fdsnap() { # all processes with a panfrost fd: "pid comm frag_ns vt_ns" (max per client id)
  for p in /proc/[0-9]*; do
    pid=${p#/proc/}
    for f in $p/fdinfo/*; do
      grep -qs '^drm-driver:.*panfrost' "$f" || continue
      awk -v pid=$pid -v c="$(cat $p/comm 2>/dev/null)" '/^drm-client-id:/{id=$2} /^drm-engine-fragment:/{fr=$2} /^drm-engine-vertex-tiler:/{vt=$2} END{print pid, c, id, fr+0, vt+0}' "$f"
    done 2>/dev/null
  done | awk '{k=$1" "$2" "$3; if ($4>f[k]) f[k]=$4; if ($5>v[k]) v[k]=$5} END{for (k in f) print k, f[k], v[k]}'
}

/var/tmp/qfps.sh hb-$TAG "$@" > $O.qfps 2>&1 &
QF=$!
LOG=/var/tmp/dxprof/fp-hb-$TAG.log
for i in $(seq 300); do
  t=$(grep -s '^panvk-frame t=' $LOG | tail -1 | awk '{print int(substr($2, 3))}')
  [ "${t:-0}" -ge $START ] && break; sleep 1
done
echo "window starts at frame-log t=${t:-?} s, GPU $(cat $G/cur_freq) Hz" > $O.info
fdsnap > $O.fd0; t0=$(date +%s.%N)
top -b -H -d $WIN -n 2 -w 200 > $O.top &
TOP=$!
/var/tmp/pfcnt $WIN 200 > $O.pf 2> /dev/null
fdsnap > $O.fd1; t1=$(date +%s.%N)
echo "after: GPU $(cat $G/cur_freq) Hz" >> $O.info
wait $TOP
wait $QF
cat $O.qfps $O.info
# GPU time per DRM client over the window
join <(awk '{print $1"/"$3, $2, $4, $5}' $O.fd0 | sort) <(awk '{print $1"/"$3, $4, $5}' $O.fd1 | sort) |
  awk -v w="$(echo "$t1 - $t0" | bc)" '{df=($5-$3)/1e9; dv=($6-$4)/1e9; if (df+dv>0.01) printf "fdinfo %-16s frag %5.1f%%  vertex-tiler %5.1f%%  (window %.1f s)\n", $2, 100*df/w, 100*dv/w, w}'
