#!/bin/bash
# qfps.sh TAG [env...]: quick Heaven DX11 FPS. Runs hdx-virtual.sh for CAP
# seconds (default 125) with PANVK_FRAME_PROF and averages the 2 s FPS lines
# between T0 and T1 seconds after device creation (default 30-110: past
# loading, the same stretch of the time-driven benchmark camera every run).
# Prints the window FPS and its spread. Runs on the Astro.
TAG=$1; shift
T0=${T0:-30} T1=${T1:-110}
LOG=/var/tmp/dxprof/fp-$TAG.log
mkdir -p /var/tmp/dxprof; rm -f "$LOG"
sleep 15   # let the previous run's Wine/Box64 exit fully
CAP=${CAP:-125} /var/tmp/hdx-virtual.sh q-$TAG PANVK_FRAME_PROF=$LOG "$@" > /dev/null 2>&1
awk -v a="$T0" -v b="$T1" -v tag="$TAG" '
  /^panvk-frame t=/ { t = substr($2, 3) + 0; f = $4 + 0
    if (t >= a && t <= b) { n++; s += f; q += f * f } }
  END { if (!n) { print tag ": no samples"; exit }
        m = s / n; printf "%s: %.2f fps (window %d-%d s, %d samples, sd %.2f)\n",
        tag, m, a, b, n, sqrt(q / n - m * m) }' "$LOG"
