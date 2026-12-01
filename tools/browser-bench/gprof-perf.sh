#!/bin/sh
# gprof-perf.sh TEST COMPLEXITY TAG — Gecko markers + perf record of the
# WebRender Renderer thread (CLOCK_REALTIME, 5 kHz, fp call graph; needs
# SUDO_PW). Leaves /var/tmp/prof-TAG.json and /var/tmp/perf-TAG.data.
cd /var/tmp
P=$(pgrep -x firefox-esr | head -1); R=$(grep -l "^Renderer$" /proc/$P/task/*/comm | cut -d/ -f5)
FFCTX=chrome python3 drive.py ff eval 'Services.profiler.StartProfiler(1<<24, 1, ["markersallthreads","nostacksampling"], ["GeckoMain","Compositor","Renderer","WRSceneBuilder","WRRenderBackend","Canvas"]), 1' >/dev/null
(sleep 6; python3 -c "import time;print(time.monotonic_ns(),time.time_ns())" > /var/tmp/clk-$3.txt; echo "$SUDO_PW" | sudo -S -p "" perf record -q -t "$R" -F 5000 -g -k monotonic -o /var/tmp/perf-$3.data -- sleep 8 >/dev/null 2>&1; echo "$SUDO_PW" | sudo -S -p "" chmod 644 /var/tmp/perf-$3.data) &
./mm-test.sh ff "$1" "$2" 8
wait
FFCTX=chrome python3 drive.py ff eval "Services.profiler.getProfileDataAsync().then(p => IOUtils.writeJSON('/var/tmp/prof-$3.json', p)).then(() => (Services.profiler.StopProfiler(), 1))" >/dev/null
echo "renderer $R"; ls -la /var/tmp/perf-$3.data
