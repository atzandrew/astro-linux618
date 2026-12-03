#!/usr/bin/env bash
# Triage CTS failures on the Astro: group them, rerun one case per group
# with images and full logs, collect everything per group.
# Runs ON the Astro (deploy: /var/tmp/cts/bin/).
#   triage.sh FAILURES.csv OUTDIR [variant=v9] [depth=4] [debug]
# FAILURES.csv: deqp-runner's failures.csv (or results.csv; Pass/Skip ignored).
# Groups = first DEPTH dot-separated name components + status. Per group:
#   OUTDIR/<group>/cases.txt        all cases of the group
#   OUTDIR/<group>/run.qpa          dEQP log of the representative (images on)
#   OUTDIR/<group>/img/<case>/...   images + result text (qpa-images.py)
#   OUTDIR/<group>/stderr.txt       driver/assert output
#   OUTDIR/<group>/kernel.txt       panfrost kernel messages during the run
# With "debug": PANVK_DEBUG=sync (wait after each job, decode on fault).
set -uo pipefail
FAIL=$1 OUT=$2 VARIANT=${3:-v9} DEPTH=${4:-4} DEBUG=${5:-}
CTS=/var/tmp/cts
export PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1
export VK_ICD_FILENAMES=/var/tmp/panvk-$VARIANT/share/vulkan/icd.d/panfrost_icd.aarch64.json
[ -n "$DEBUG" ] && export PANVK_DEBUG=sync
mkdir -p "$OUT"

awk -F, -v d="$DEPTH" '$2 != "Pass" && $2 != "Skip" && NF > 1 {
    n = split($1, p, "."); g = p[1]; for (i = 2; i <= d && i <= n; i++) g = g "." p[i]
    print g "," $2 "," $1 }' "$FAIL" | sort > "$OUT/all.csv"

cut -d, -f1,2 "$OUT/all.csv" | sort -u | while IFS=, read -r group status; do
    G="$OUT/${group}__$status"
    mkdir -p "$G"
    grep "^$group,$status," "$OUT/all.csv" | cut -d, -f3 > "$G/cases.txt"
    rep=$(head -1 "$G/cases.txt")
    t0=$(date +%s)
    (cd "$CTS" && timeout 300 ./deqp-vk --deqp-archive-dir="$CTS" --deqp-case="$rep" \
        --deqp-log-filename="$G/run.qpa" --deqp-log-images=enable \
        --deqp-log-shader-sources=disable >/dev/null 2>"$G/stderr.txt")
    journalctl -k --no-pager --since "-$(( $(date +%s) - t0 + 2 ))s" 2>/dev/null \
        | grep -i panfrost > "$G/kernel.txt"
    python3 "$CTS/bin/qpa-images.py" "$G/run.qpa" "$G/img" >/dev/null 2>&1
    printf '%-70s %-8s %5d cases  rep=%s  %s\n' "$group" "$status" \
        "$(wc -l < "$G/cases.txt")" "$(cat "$G"/img/*/result.txt 2>/dev/null | head -1)" \
        "$( [ -s "$G/kernel.txt" ] && echo "[kernel msgs]")"
done | tee "$OUT/summary.txt"
