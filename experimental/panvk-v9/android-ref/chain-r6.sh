#!/bin/bash
# chain-r6.sh: after round 5 (counters + disassembly): round 6 on panvk-v9-x4.
cd /var/tmp
while [ ! -e /var/tmp/aref/r5.done ]; do sleep 10; done
sleep 5
XICD=/var/tmp/panvk-v9-x4/share/vulkan/icd.d/panfrost_icd.aarch64.json HEAVEN=3 \
  /var/tmp/xmatrix.sh r6 /var/tmp/xm-round6.cfg shadowmappingcascade gltfscenerendering \
  computeparticles instancing ssao deferred > /var/tmp/aref/xm-r6.out 2>&1
