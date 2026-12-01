#!/bin/sh
# mm-test.sh ff|cr TEST COMPLEXITY [SECS] — one MotionMark 1.3 core test at a
# fixed complexity, untouched while it runs; prints rAF fps and interval
# percentiles. TEST: multiply arcs leaves paths lines images design suits.
B=$1; T=$2; C=$3; S=${4:-8}; cd /var/tmp
case $T in
multiply) U=core/multiply.html? ;; arcs) U="core/canvas-stage.html?pathType=arcs&" ;;
leaves) U=core/leaves.html? ;; paths) U="core/canvas-stage.html?pathType=linePath&" ;;
lines) U="core/canvas-stage.html?pathType=line&lineCap=square&" ;; images) U=core/image-data.html? ;;
design) U=core/design.html? ;; suits) U=core/suits.html? ;; esac
P="test-interval=$S&display=minimal&tiles=big&controller=fixed&complexity=$C&kalman-process-error=1&kalman-measurement-error=4&time-measurement=performance&warmup-length=2000&warmup-frame-count=30&first-frame-minimum-length=0&system-frame-rate=60&frame-rate=60"
python3 drive.py $B nav "https://browserbench.org/MotionMark1.3/tests/$U$P" >/dev/null; sleep 4
python3 drive.py $B eval "(window.__iv = [], window.__last = 0, (function f(t){ if (window.__last) window.__iv.push(t - window.__last); window.__last = t; requestAnimationFrame(f); })(0), new benchmarkClass(Utilities.parseParameters()).run().then(() => window.__done = 1), 1)" >/dev/null
sleep $((S + 4))
python3 drive.py $B eval "(() => { const iv = window.__iv.slice(90), s = iv.slice().sort((a,b)=>a-b), q = p => s[Math.floor(p*(s.length-1))].toFixed(1), tot = iv.reduce((a,b)=>a+b,0);
  return '$T c=$C: ' + (1000*iv.length/tot).toFixed(1) + ' fps p50 ' + q(.5) + ' p90 ' + q(.9) + ' max ' + q(1) + ' miss>25ms ' + iv.filter(x => x > 25).length + '/' + iv.length + ' done=' + !!window.__done; })()"
