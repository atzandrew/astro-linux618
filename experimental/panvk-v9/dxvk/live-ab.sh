#!/bin/bash
# live-ab.sh TAG "A flags" "B flags" [env...]: A/B two driver settings inside
# ONE Heaven DX11 run, using the driver's live switches (PANVK_LIVE, see
# panvk_live.h). Flags are space-separated NAME=0/1, e.g.
#   live-ab.sh fold "PANVK_OQ_FOLD=0 PANVK_JM_OVERLAP=0" \
#                   "PANVK_OQ_FOLD=1 PANVK_JM_OVERLAP=1"
# Waits for the benchmark (T0 s after device creation, default 28), then
# alternates A and B every SEG s (default 8) for CYCLES cycles (default 6).
# PANVK_FRAME_PROF writes FPS every 2 s; the first sample after each flip is
# dropped (it straddles the flip). Prints mean FPS per setting and the mean
# of the per-cycle B-A differences. ~T0 + 2*SEG*CYCLES s. Runs on the Astro.
TAG=$1 A=$2 B=$3; shift 3
T0=${T0:-28} SEG=${SEG:-8} CYCLES=${CYCLES:-6}
FL=/var/tmp/live.flags LOG=/var/tmp/dxprof/live-$TAG.log
mkdir -p /var/tmp/dxprof; rm -f "$LOG"
setflags() { tr ' ' '\n' <<< "$1" > "$FL.tmp" && mv "$FL.tmp" "$FL"; }
setflags "$A"
sleep 5
CAP=$((T0 + 2 * SEG * CYCLES + 20)) /var/tmp/hdx-virtual.sh live-$TAG \
    PANVK_LIVE=$FL PANVK_FRAME_PROF=$LOG "$@" > /dev/null 2>&1 &
RUN=$!
# wait for the benchmark: a profiler line with t >= T0
until awk -v a="$T0" '/^panvk-frame t=/ { if (substr($2, 3) + 0 >= a) f = 1 } END { exit !f }' "$LOG" 2>/dev/null; do
    sleep 1
    kill -0 $RUN 2>/dev/null || { echo "$TAG: run ended early"; exit 1; }
done
for c in $(seq 1 "$CYCLES"); do
    setflags "$A"; echo "MARK A $c" >> "$LOG"; sleep "$SEG"
    setflags "$B"; echo "MARK B $c" >> "$LOG"; sleep "$SEG"
done
echo "MARK END" >> "$LOG"
pkill -f Heaven.exe; wait $RUN 2>/dev/null
awk -v tag="$TAG" '
  /^MARK/ { st = $2; cyc = $3; skip = 1; next }
  /^panvk-frame t=/ && st != "" && st != "END" {
    if (skip) { skip = 0; next }
    f = $4 + 0; n[st]++; s[st] += f; cs[st, cyc] += f; cn[st, cyc]++ }
  END {
    if (!n["A"] || !n["B"]) { print tag ": no samples"; exit }
    for (c = 1; c <= 99; c++) if (cn["A", c] && cn["B", c]) {
      d = cs["B", c] / cn["B", c] - cs["A", c] / cn["A", c]; k++; sd += d; sq += d * d }
    m = sd / k
    printf "%s: A %.2f fps (%d samples), B %.2f fps (%d), B-A %+.2f fps (%+.1f%%), per-cycle sd %.2f over %d cycles\n",
      tag, s["A"] / n["A"], n["A"], s["B"] / n["B"], n["B"], m,
      100 * m / (s["A"] / n["A"]), sqrt(sq / k - m * m), k }' "$LOG"
