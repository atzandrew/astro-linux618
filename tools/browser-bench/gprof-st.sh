#!/bin/sh
# gprof-st.sh TEST COMPLEXITY TAG — Gecko markers + strace of the WebRender
# Renderer thread only (needs SUDO_PW), one mm-test.sh run; leaves
# /var/tmp/prof-TAG.json and /var/tmp/st-TAG.txt (realtime -ttt).
cd /var/tmp
P=$(pgrep -x firefox-esr | head -1); R=$(grep -l "^Renderer$" /proc/$P/task/*/comm | cut -d/ -f5)
FFCTX=chrome python3 drive.py ff eval 'Services.profiler.StartProfiler(1<<24, 1, ["markersallthreads","nostacksampling"], ["GeckoMain","Compositor","Renderer","WRSceneBuilder","WRRenderBackend","Canvas"]), 1' >/dev/null
(sleep 6; echo "$SUDO_PW" | sudo -S -p "" timeout 9 strace -p "$R" -ttt -T -o /var/tmp/st-$3.txt 2>/dev/null) &
./mm-test.sh ff "$1" "$2" 8
wait
FFCTX=chrome python3 drive.py ff eval "Services.profiler.getProfileDataAsync().then(p => IOUtils.writeJSON('/var/tmp/prof-$3.json', p)).then(() => (Services.profiler.StopProfiler(), 1))" >/dev/null
echo "renderer $R; strace lines $(wc -l < /var/tmp/st-$3.txt)"
