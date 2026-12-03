#!/bin/bash
# draw-bisect.sh LO HI: bisect driver draw numbers LO..HI for the draw whose
# omission removes the black rectangle in replayed frame 182 (box
# 760,20-1270,690). Uses PANVK_SKIP_DRAWS (temporary debug hook in
# panvk_cmd_draw_v9) and skiptest.sh. Headless. Runs on the Astro.
# Each step is logged to /var/tmp/skiptest/bisect.log and the run ledger.
LO=$1 HI=$2
LOG=/var/tmp/skiptest/bisect.log
mkdir -p /var/tmp/skiptest
black() { python3 /var/tmp/png-black.py "/var/tmp/skiptest/$1.png" 760 20 1270 690; }
echo "bisect $LO-$HI start $(date +%H:%M:%S)" >> $LOG
while [ "$LO" -lt "$HI" ]; do
    MID=$(( (LO + HI) / 2 )); L0=$LO
    T0=$(date +%s)
    /var/tmp/skiptest.sh "$LO-$MID" >/dev/null
    B=$(black "$LO-$MID")
    if awk -v b="$B" 'BEGIN{exit !(b < 0.5)}'; then HI=$MID; verdict=gone; else LO=$((MID + 1)); verdict=present; fi
    echo "skip $L0..$MID -> black=$B rect $verdict; now $LO-$HI" | tee -a $LOG
    printf '%s\t%s\tdraw-bisect\t-\t%s\tskip %s black=%s %s\n' "$(date -d @$T0 +%H:%M:%S)" \
        "$(date +%H:%M:%S)" $(( $(date +%s) - T0 )) "$MID" "$B" "$verdict" >> /var/tmp/run-ledger.tsv
done
echo "culprit draw: $LO" | tee -a $LOG
