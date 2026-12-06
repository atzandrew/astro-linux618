#!/bin/bash
# heaven-trace.sh TAG [env...]: why is the GPU idle a third of the time in Heaven? Same run
# as heaven-busy.sh (qfps.sh, GPU pinned at 748 MHz) but the window starts when PanVK's frame
# log (PANVK_FRAME_PROF, t = s since device creation) reaches START (default 32: inside
# qfps's 30-50 s window, whatever the loading time; a fixed delay after Heaven.exe landed in
# the loading screens on a cold page cache). Records kernel trace events for WIN s:
# gpu_scheduler (job queued = submit ioctl, run = handed to the hardware slot, done = hardware finished) plus CPU scheduling
# (sched_switch/sched_wakeup). Needs a kernel with tracing (-tr2). Output
# /var/tmp/aref/ht-TAG.{dat,txt,qfps}; analyse with heaven-gaps.py. Astro, as the user,
# SUDO_PW for sysfs and trace-cmd. Trace clock is CLOCK_MONOTONIC (-C mono), so it lines
# up with ht-TAG.clk (every 100 ms: /proc/uptime, devfreq cur_freq, mfgpll rate from debugfs, GPU
# temperature, GPU cooling state) and, with PF=1, ht-TAG.pfs (pfcnt per-dump series:
# GPU / fragment / non-fragment queue active cycles every 200 ms).
set -u
TAG=$1; shift
START=${START:-32} WIN=${WIN:-15}
O=/var/tmp/aref/ht-$TAG; mkdir -p /var/tmp/aref
sudo() { echo "${SUDO_PW:?set SUDO_PW}" | command sudo -S -p "" "$@"; }
G=/sys/class/devfreq/13000000.gpu; MINF=$(cat $G/min_freq)
PF=${PF:-0}
sudo sh -c "echo 748000000 > $G/min_freq; [ $PF = 1 ] && echo Y > /sys/module/panfrost/parameters/unstable_ioctls; true"
trap 'sudo sh -c "echo $MINF > $G/min_freq; echo N > /sys/module/panfrost/parameters/unstable_ioctls"' EXIT
TZ=$(grep -l gpu-thermal /sys/class/thermal/thermal_zone*/type | head -1 | xargs dirname)
CD=$(grep -l devfreq-13000000.gpu /sys/class/thermal/cooling_device*/type | head -1 | xargs dirname)

/var/tmp/qfps.sh ht-$TAG "$@" > $O.qfps 2>&1 &
QF=$!
LOG=/var/tmp/dxprof/fp-ht-$TAG.log
for i in $(seq 300); do
  t=$(grep -s '^panvk-frame t=' $LOG | tail -1 | awk '{print int(substr($2, 3))}')
  [ "${t:-0}" -ge $START ] && break; sleep 1
done
echo "trace starts at frame-log t=${t:-?} s, GPU $(cat $G/cur_freq) Hz" > $O.info
sudo sh -c "end=\$(( \$(date +%s) + $WIN )); while [ \$(date +%s) -lt \$end ]; do
  echo \$(cut -d' ' -f1 /proc/uptime) \$(cat $G/cur_freq /sys/kernel/debug/clk/mfgpll/clk_rate $TZ/temp $CD/cur_state | tr '\n' ' '); sleep 0.1; done" > $O.clk &
CLK=$!
[ $PF = 1 ] && PFCNT_SERIES=$O.pfs /var/tmp/pfcnt $WIN 200 > $O.pf 2> /dev/null &
sudo trace-cmd record -q -C mono -b 16384 -e gpu_scheduler -e sched:sched_switch -e sched:sched_wakeup \
  -o $O.dat sleep $WIN > /dev/null 2>&1
wait $CLK
echo "after: GPU $(cat $G/cur_freq) Hz" >> $O.info
sudo chown "$(id -u):$(id -g)" $O.dat
wait $QF
cat $O.qfps $O.info
trace-cmd report -i $O.dat > $O.txt 2> /dev/null
echo "events: $(grep -c drm_sched_job $O.txt) gpu_scheduler, $(grep -c sched_switch $O.txt) sched_switch"
