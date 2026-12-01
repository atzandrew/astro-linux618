#!/bin/sh
# sweep.sh ff|cr — work.html at fixed complexities; one line per run.
B=$1; cd /var/tmp
for m in "imgs 1" "imgs 20" "imgs 100" "imgs 400" "canvas 1" "canvas 50" "canvas 500" "text 10" "text 100"; do
	set -- $m
	python3 drive.py $B nav "file:///var/tmp/work.html?mode=$1&n=$2&secs=6" >/dev/null
	python3 drive.py $B wait "window.res" 40 >/dev/null && python3 drive.py $B eval "window.res"
done
