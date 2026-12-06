#!/bin/bash
# chain-r11.sh: after round 10: CTS on panvk-v9-fp (r11-cases.txt: 1/2 of texture.* and
# glsl texture functions/gather, samples of sampler/shader_access/descriptor_buffer,
# 33,222 cases) with PAN_FAU_PAIR off and on; differences in /var/tmp/aref/r11-cts.txt.
cd /var/tmp
while [ ! -e /var/tmp/aref/xm-r10.done ]; do sleep 10; done
sleep 5
O=/var/tmp/aref/r11-cts.txt; : > $O
nf() { journalctl -k | grep -ciE "panfrost.*(fault|timeout)"; }
for m in off on; do
  unset PAN_FAU_PAIR; export MESA_SHADER_CACHE_DISABLE=true
  [ $m = on ] && export PAN_FAU_PAIR=1
  F0=$(nf); T0=$(date +%s); rm -rf /var/tmp/cts-r11-$m
  timeout 5400 /var/tmp/run-cts.sh /var/tmp/cts/r11-cases.txt /var/tmp/cts-r11-$m v9-fp 6 > /var/tmp/cts-r11-$m.log 2>&1
  echo "== $m: $(( $(date +%s) - T0 )) s, faults $(( $(nf) - F0 ))" >> $O
  cat /var/tmp/cts-r11-$m/summary >> $O
done
echo "== differences off -> on" >> $O
join -t, <(sort /var/tmp/cts-r11-off/results.csv | cut -d, -f1,2) \
         <(sort /var/tmp/cts-r11-on/results.csv | cut -d, -f1,2) | awk -F, '$2 != $3' | head -50 >> $O
touch /var/tmp/aref/r11.done
