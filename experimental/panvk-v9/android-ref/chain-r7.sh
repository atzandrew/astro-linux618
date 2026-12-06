#!/bin/bash
# chain-r7.sh: after round 6: CTS on panvk-v9-x4 (r7-cases.txt: wk-cases + blend 1/6 +
# draw/rasterization/fragment-operations) with the round 6 switches off and on;
# per-case differences against "off" in /var/tmp/aref/r7-cts.txt.
cd /var/tmp
while [ ! -e /var/tmp/aref/xm-r6.done ]; do sleep 10; done
sleep 5
O=/var/tmp/aref/r7-cts.txt; : > $O
nf() { journalctl -k | grep -ciE "panfrost.*(fault|timeout)"; }
for m in off reorder noround; do
  unset PANVK_X_REORDER PANVK_X_NO_ROUND
  [ $m = reorder ] && export PANVK_X_REORDER=1
  [ $m = noround ] && export PANVK_X_NO_ROUND=1
  F0=$(nf); T0=$(date +%s); rm -rf /var/tmp/cts-r7-$m
  timeout 3000 /var/tmp/run-cts.sh /var/tmp/cts/r7-cases.txt /var/tmp/cts-r7-$m v9-x4 6 > /var/tmp/cts-r7-$m.log 2>&1
  echo "== $m: $(( $(date +%s) - T0 )) s, faults $(( $(nf) - F0 ))" >> $O
  cat /var/tmp/cts-r7-$m/summary >> $O
done
for m in reorder noround; do
  echo "== differences off -> $m" >> $O
  join -t, <(sort /var/tmp/cts-r7-off/results.csv | cut -d, -f1,2) \
           <(sort /var/tmp/cts-r7-$m/results.csv | cut -d, -f1,2) | awk -F, '$2 != $3' | head -50 >> $O
done
touch /var/tmp/aref/r7.done
