#!/bin/bash
# chain-r5.sh: after round 4: counters for all samples on the default build (weak kill),
# then Mesa disassembly of shadowmappingcascade's shaders.
cd /var/tmp
while [ ! -e /var/tmp/aref/xm-r4.done ]; do sleep 10; done
sleep 5
timeout 900 /var/tmp/pfcnt-run.sh wk > /var/tmp/aref/pf-wk.out 2>&1
timeout 120 /var/tmp/vks-env.sh shadowmappingcascade 1 BIFROST_MESA_DEBUG=shaders MESA_SHADER_CACHE_DISABLE=true > /dev/null 2>&1
cp /var/tmp/aref/dbg-shadowmappingcascade.log /var/tmp/aref/smc-disasm.log
touch /var/tmp/aref/r5.done
