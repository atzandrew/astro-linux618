#!/bin/sh
# gprof-ts.sh TEST COMPLEXITY TAG — Gecko markers + /proc state sampling of
# the WebRender Renderer thread (tsamp.py, as root; needs SUDO_PW).
cd /var/tmp
P=$(pgrep -x firefox-esr | head -1); R=$(grep -l "^Renderer$" /proc/$P/task/*/comm | cut -d/ -f5)
FFCTX=chrome python3 drive.py ff eval 'Services.profiler.StartProfiler(1<<24, 1, ["markersallthreads","nostacksampling"], ["GeckoMain","Compositor","Renderer","WRSceneBuilder","WRRenderBackend","Canvas"]), 1' >/dev/null
(sleep 6; echo "$SUDO_PW" | sudo -S -p "" python3 /var/tmp/tsamp.py "$R" 8 /var/tmp/ts-$3.txt) &
./mm-test.sh ff "$1" "$2" 8
wait
FFCTX=chrome python3 drive.py ff eval "Services.profiler.getProfileDataAsync().then(p => IOUtils.writeJSON('/var/tmp/prof-$3.json', p)).then(() => (Services.profiler.StopProfiler(), 1))" >/dev/null
echo "renderer $R; samples $(wc -l < /var/tmp/ts-$3.txt)"
