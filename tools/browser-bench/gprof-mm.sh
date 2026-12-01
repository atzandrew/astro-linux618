#!/bin/sh
# gprof-mm.sh TEST COMPLEXITY OUT.json — Gecko profiler markers (no stack
# sampling) over one mm-test.sh run in Firefox.
cd /var/tmp
FFCTX=chrome python3 drive.py ff eval 'Services.profiler.StartProfiler(1<<24, 1, ["markersallthreads","nostacksampling"], ["GeckoMain","Compositor","Renderer","WRSceneBuilder","WRRenderBackend","Canvas","Paint","Vsync","Wayland"]), 1' >/dev/null
./mm-test.sh ff "$1" "$2" 8
FFCTX=chrome python3 drive.py ff eval "Services.profiler.getProfileDataAsync().then(p => IOUtils.writeJSON('$3', p)).then(() => (Services.profiler.StopProfiler(), 1))" >/dev/null
ls -la "$3"
