#!/bin/bash
# chain-r10.sh: after round 9: Mesa disassembly of 4 samples on panvk-v9-fp with
# PAN_FAU_PAIR off/on (/var/tmp/aref/fp-SAMPLE-{off,on}.log), then round 10.
cd /var/tmp
while [ ! -e /var/tmp/aref/xm-r9.done ]; do sleep 10; done
sleep 5
J=/var/tmp/panvk-v9-fp/share/vulkan/icd.d/panfrost_icd.aarch64.json
for s in shadowmappingcascade ssao gltfscenerendering instancing; do
  for m in off on; do
    E=; [ $m = on ] && E=PAN_FAU_PAIR=1
    timeout 120 /var/tmp/vks-env.sh $s 1 VK_ICD_FILENAMES=$J BIFROST_MESA_DEBUG=shaders MESA_SHADER_CACHE_DISABLE=true $E > /var/tmp/aref/fp-$s-$m.rc 2>&1
    cp /var/tmp/aref/dbg-$s.log /var/tmp/aref/fp-$s-$m.log
  done
done
touch /var/tmp/aref/fp-disasm.done
XICD=$J HEAVEN=3 /var/tmp/xmatrix.sh r10 /var/tmp/xm-round10.cfg shadowmappingcascade \
  gltfscenerendering computeparticles instancing ssao deferred > /var/tmp/aref/xm-r10.out 2>&1
