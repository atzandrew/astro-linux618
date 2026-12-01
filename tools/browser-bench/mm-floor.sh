#!/bin/sh
# mm-floor.sh ff|cr — MotionMark floor tests at fixed complexities (mm-test.sh).
B=$1
for tc in "images 1" "images 5" "images 20" "design 1" "design 5" "design 20" "suits 1" "suits 10" "suits 50" "lines 1" "lines 100" "lines 1000"; do
	set -- $tc; /var/tmp/mm-test.sh "$B" "$1" "$2" 8
done
