#!/bin/bash
# Wait for the Cosmo, then: version check, copy, gpufill baseline (stock),
# install patched Mesa (held), sync, gpufill again (new process = new Mesa).
H=atzero@192.168.0.216; S=${WORK:?set WORK}
SSH="ssh -o BatchMode=yes -o ConnectTimeout=5 $H"
until $SSH true 2>/dev/null; do sleep 15; done
echo "== Cosmo up $(date +%T)"
$SSH 'uname -r; dpkg-query -W -f="\${Package} \${Version} \${db:Status-Abbrev}\n" mesa-libgallium libgl1-mesa-dri libegl-mesa0 libgbm1'
V=$($SSH 'dpkg-query -W -f="\${Version}" mesa-libgallium')
if [ "$V" != "26.1.6-1~bpo13+1" ]; then echo "!! Cosmo Mesa is $V, not stock 26.1.6-1~bpo13+1: stopping before install"; exit 1; fi
$SSH 'mkdir -p /var/tmp/mesa-astro /var/tmp/ft' && \
scp -q ~/Build/gemini-debian/out/mesa-astro/*.deb ~/Build/gemini-debian/bin/mesa-upgrade.sh $H:/var/tmp/mesa-astro/ && \
scp -q $S/gf/gpufill $H:/var/tmp/ft/gpufill || { echo "!! copy failed"; exit 1; }
L=$(cd ~/Build/gemini-debian/out/mesa-astro && sha256sum *.deb | sort -k2)
R=$($SSH 'cd /var/tmp/mesa-astro && sha256sum *.deb' | sort -k2)
[ "$L" = "$R" ] && echo "== debs copied, sha256 match (16)" || { echo "!! sha256 mismatch"; exit 1; }
run_gf() {
$SSH 'G=$(ls -d /sys/class/devfreq/*.gpu | head -1); C=""; for c in /dev/dri/card*; do d=$(basename $(readlink -f /sys/class/drm/$(basename $c)/device/driver)); [ "$d" = mediatek-drm ] && C=$c; done
MX=$(tr " " "\n" < $G/available_frequencies | sort -n | tail -1); MN=$(tr " " "\n" < $G/available_frequencies | sort -n | head -1)
echo "${SUDO_PW:?set SUDO_PW}" | sudo -S -p "" sh -c "echo $MX > $G/max_freq; echo $MX > $G/min_freq"
echo "gpu $(($(cat $G/cur_freq)/1000000)) MHz, target $C"; /var/tmp/ft/gpufill 1080 2160 60 $C 2>&1 | tail -12
echo "${SUDO_PW:?set SUDO_PW}" | sudo -S -p "" sh -c "echo $MN > $G/min_freq; echo $MX > $G/max_freq"'
}
echo "== gpufill, stock Mesa"; run_gf
echo "== installing patched Mesa"
$SSH 'echo "${SUDO_PW:?set SUDO_PW}" | sudo -S -p "" bash /var/tmp/mesa-astro/mesa-upgrade.sh /var/tmp/mesa-astro 2>&1 | tail -4; sync; dpkg-query -W -f="\${Package} \${Version}\n" mesa-libgallium libgl1-mesa-dri libegl-mesa0 libgbm1; apt-mark showhold | tr "\n" " "; echo'
echo "== gpufill, patched Mesa"; run_gf
echo "== done $(date +%T)"
