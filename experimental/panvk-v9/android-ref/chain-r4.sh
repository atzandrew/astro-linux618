#!/bin/bash
# chain-r4.sh: after round 3: PanVK traces of 4 samples (for fielddiff.py), then round 4.
cd /var/tmp
while [ ! -e /var/tmp/aref/xm-r3.done ]; do sleep 10; done
sleep 5
mkdir -p /var/tmp/trace-r4; cd /var/tmp/trace-r4
for s in instancing ssao gltfscenerendering deferred; do
  timeout 200 /var/tmp/vks-env.sh $s 2 PANVK_DEBUG=trace,sync > /var/tmp/trace-r4/$s.rc 2>&1
done
mv /var/tmp/pandecode.dump.* /var/tmp/trace-r4/ 2>/dev/null
cd /var/tmp
XICD=/var/tmp/panvk-v9-x3/share/vulkan/icd.d/panfrost_icd.aarch64.json HEAVEN=2 \
  /var/tmp/xmatrix.sh r4 /var/tmp/xm-round4.cfg > /var/tmp/aref/xm-r4.out 2>&1
