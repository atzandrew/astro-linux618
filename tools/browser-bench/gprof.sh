#!/bin/sh
# gprof.sh URL OUT.json — Gecko profiler (markers + light sampling, all
# threads) while URL runs work.html-style (waits for window.res).
cd /var/tmp
FFCTX=chrome python3 drive.py ff eval 'Services.profiler.StartProfiler(1<<24, 1, ["markersallthreads","nostacksampling","processcpu"], ["GeckoMain","Compositor","Renderer","WRSceneBuilder","WRRenderBackend","Wayland","Vsync","Canvas","Paint"]), 1' >/dev/null
python3 drive.py ff nav "$1" >/dev/null
python3 drive.py ff wait window.res 60 >/dev/null; python3 drive.py ff eval window.res
FFCTX=chrome python3 drive.py ff eval "Services.profiler.getProfileDataAsync().then(p => IOUtils.writeJSON('$2', p)).then(() => (Services.profiler.StopProfiler(), 1))" >/dev/null
ls -la "$2"
