#!/usr/bin/env bash
# Run a Vulkan CTS case list on the Astro against a test PanVK build.
# Runs ON the Astro. Expects deploy layout:
#   /var/tmp/cts/{deqp-vk,vulkan/...}, /var/tmp/cts/bin/deqp-runner
#   /var/tmp/panvk-<variant>/  (driver, from build.sh)
# Usage: run-cts.sh CASELIST OUTDIR [variant=v9] [jobs=4]
# Each case runs in a deqp-vk child process (deqp-runner), so a crash or
# GPU hang fails that case only. Results: OUTDIR/results.csv, OUTDIR/summary.
set -euo pipefail
CASES=$1 OUT=$2 VARIANT=${3:-v9} JOBS=${4:-4}
CTS=/var/tmp/cts
ICD=/var/tmp/panvk-$VARIANT/share/vulkan/icd.d/panfrost_icd.aarch64.json
[ -f "$ICD" ] || { echo "no driver at $ICD"; exit 1; }

export PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1 VK_ICD_FILENAMES=$ICD
mkdir -p "$OUT"
"$CTS/bin/deqp-runner" run \
    --deqp "$CTS/deqp-vk" --caselist "$CASES" --output "$OUT" \
    --jobs "$JOBS" --timeout 120 --tests-per-group 50 --renderer-check Mali-G57 \
    -- --deqp-archive-dir="$CTS" --deqp-log-images=disable \
       --deqp-log-shader-sources=disable || true

python3 - "$OUT/results.csv" > "$OUT/summary" <<'EOF'
import csv, sys, collections
c = collections.Counter(r[1] for r in csv.reader(open(sys.argv[1])) if len(r) > 1)
for k, v in sorted(c.items(), key=lambda kv: -kv[1]):
    print(f"{k:12} {v}")
print(f"{'total':12} {sum(c.values())}")
EOF
cat "$OUT/summary"
