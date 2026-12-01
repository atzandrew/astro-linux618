#!/bin/sh
# mm-cr.sh — MotionMark 1.3 in Chromium (launch.sh cr running), page untouched
# for 330 s, then polled for the results.
cd /var/tmp
python3 drive.py cr nav "https://browserbench.org/MotionMark1.3/" >/dev/null; sleep 8
python3 drive.py cr eval "(benchmarkController.startBenchmark(), 1)" >/dev/null
sleep 330
i=0; while [ $i -lt 30 ]; do
	python3 drive.py cr eval "document.querySelector('#results').classList.contains('selected')" | grep -q true && break
	sleep 10; i=$((i + 1))
done
python3 drive.py cr eval "document.querySelector('#results .score').textContent + ' | ' + document.querySelector('#results-score').innerText.replace(/\\s+/g,' ')"
