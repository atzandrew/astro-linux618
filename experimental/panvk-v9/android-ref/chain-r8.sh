#!/bin/bash
# chain-r8.sh: after round 7: CTS (r8-cases.txt: varyings, linkage, interpolation,
# vertex input 1/10, transform feedback, instanced/basic draws) on panvk-v9-x5 with
# PAN_VARY_PACK off and on (per-case differences in /var/tmp/aref/r8-cts.txt), then
# round 8 sweep.
cd /var/tmp
while [ ! -e /var/tmp/aref/r7.done ]; do sleep 10; done
sleep 5
O=/var/tmp/aref/r8-cts.txt; : > $O
nf() { journalctl -k | grep -ciE "panfrost.*(fault|timeout)"; }
for m in off vpack; do
  unset PAN_VARY_PACK; export MESA_SHADER_CACHE_DISABLE=true
  [ $m = vpack ] && export PAN_VARY_PACK=1
  F0=$(nf); T0=$(date +%s); rm -rf /var/tmp/cts-r8-$m
  timeout 3000 /var/tmp/run-cts.sh /var/tmp/cts/r8-cases.txt /var/tmp/cts-r8-$m v9-x5 6 > /var/tmp/cts-r8-$m.log 2>&1
  echo "== $m: $(( $(date +%s) - T0 )) s, faults $(( $(nf) - F0 ))" >> $O
  cat /var/tmp/cts-r8-$m/summary >> $O
done
unset PAN_VARY_PACK MESA_SHADER_CACHE_DISABLE
echo "== differences off -> vpack" >> $O
join -t, <(sort /var/tmp/cts-r8-off/results.csv | cut -d, -f1,2) \
         <(sort /var/tmp/cts-r8-vpack/results.csv | cut -d, -f1,2) | awk -F, '$2 != $3' | head -50 >> $O
XICD=/var/tmp/panvk-v9-x5/share/vulkan/icd.d/panfrost_icd.aarch64.json HEAVEN=3 \
  /var/tmp/xmatrix.sh r8 /var/tmp/xm-round8.cfg shadowmappingcascade gltfscenerendering \
  computeparticles instancing ssao deferred > /var/tmp/aref/xm-r8.out 2>&1
