#!/bin/bash
# xmatrix.sh TAG CONFIGS [samples...]: unattended switch sweep. CONFIGS: one config per
# line, "name ENV=VAL ENV=VAL ..." ("name" alone = no extra env; # comments). For each
# config, vks-busy.sh runs the samples (748 MHz pinned, fdinfo busy time per frame) with
# VKS_ENV set to the config's env and VKS_ICD = XICD (default the panvk-v9-x build).
# HEAVEN=N: also N Heaven quick-FPS windows per config (qfps.sh, 748 MHz, CAP 95 s;
# rows "heaven" in the TSV, fps in the fps column). SAMPLES= (empty, in the environment) for Heaven only.
# Per config also: new panfrost faults / sched timeouts / resets in dmesg. Output:
# /var/tmp/aref/xm-TAG.tsv (config sample fps frag_ms vt_ms faults), progress in
# /var/tmp/aref/xm-TAG.log, xm-TAG.done at the end. Astro, as the user, SUDO_PW set.
set -u
TAG=$1 CFG=$2; shift 2
DEF="shadowmappingcascade gltfscenerendering computeparticles instancing ssao"
[ $# -gt 0 ] && SAMPLES="$*" || SAMPLES=${SAMPLES-$DEF}
HEAVEN=${HEAVEN:-0}
G=/sys/class/devfreq/13000000.gpu
export VKS_ICD=${XICD:-/var/tmp/panvk-v9-x/share/vulkan/icd.d/panfrost_icd.aarch64.json}
O=/var/tmp/aref/xm-$TAG; mkdir -p /var/tmp/aref; : > $O.tsv; : > $O.log; rm -f $O.done
sudo() { echo "${SUDO_PW:?set SUDO_PW}" | command sudo -S -p "" "$@"; }
nfault() { sudo dmesg | grep -ciE "panfrost.*(fault|timeout|reset)|job timed out"; }
grep -v '^\s*#' "$CFG" | grep -v '^\s*$' | while read -r name env; do
  f0=$(nfault)
  echo "$(date +%T) $name: $env" >> $O.log
  : > $O.$name.md
  [ -n "$SAMPLES" ] && VKS_ENV="$env" timeout -k 10 600 /var/tmp/vks-busy.sh xm-$TAG-$name $SAMPLES > $O.$name.md 2>&1 < /dev/null
  for r in $(seq $HEAVEN); do
    MINF=$(cat $G/min_freq); sudo sh -c "echo 748000000 > $G/min_freq"
    hv=$(CAP=95 timeout -k 10 300 /var/tmp/qfps.sh xm-$TAG-$name-$r VK_ICD_FILENAMES=$VKS_ICD $env < /dev/null 2>&1 | tail -1)
    sudo sh -c "echo $MINF > $G/min_freq"
    echo "heaven $r: $hv" >> $O.log
    printf '%s\theaven\t%s\t-\t-\t-\n' $name "$(echo "$hv" | awk '{print $2}')" >> $O.tsv
  done
  f1=$(nfault)
  awk -F'|' -v c=$name -v f=$((f1 - f0)) 'NR>2 && NF>5 {gsub(/ /,""); print c"\t"$2"\t"$3"\t"$5"\t"$6"\t"f}' $O.$name.md >> $O.tsv
  tail -n +3 $O.$name.md >> $O.log
  [ $((f1 - f0)) -gt 0 ] && sudo dmesg | grep -iE "panfrost.*(fault|timeout|reset)|job timed out" | tail -$((f1 - f0)) > $O.$name.faults
done
touch $O.done
