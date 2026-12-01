#!/bin/sh
# shot-pattern.sh TAG — load pattern.html in the running test Firefox, wait,
# screenshot the whole screen to /var/tmp/pat-TAG.png.
cd /var/tmp
python3 drive.py ff nav "file:///var/tmp/pattern.html" >/dev/null
python3 drive.py ff wait window.res 20 >/dev/null; python3 drive.py ff eval window.res
sleep 2
timeout 20 spectacle -b -n -f -o /var/tmp/pat-$1.png >/dev/null 2>&1; ls -la /var/tmp/pat-$1.png | awk '{print $5, $NF}'
