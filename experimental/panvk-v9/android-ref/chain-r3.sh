#!/bin/bash
# chain-r3.sh: wait for the flush sweep, then round 3 (panvk-v9-x2, HEAVEN=3).
cd /var/tmp
while [ ! -e /var/tmp/aref/xf-r2.done ]; do sleep 10; done
sleep 5
XICD=/var/tmp/panvk-v9-x2/share/vulkan/icd.d/panfrost_icd.aarch64.json HEAVEN=3 \
  /var/tmp/xmatrix.sh r3 /var/tmp/xm-round3.cfg > /var/tmp/aref/xm-r3.out 2>&1
