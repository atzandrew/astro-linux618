# frame-pacing (Astro)

Ported from cosmo-linux618 tools/frame-pacing (its README explains each
tool). Needs the tracing kernel (`KLOCAL=-tr1 KFRAG=kernel/config/trace.config
bin/build-kernel.sh`), `trace-cmd`, `sysstat`, `python3-evdev`, `linux-perf`.

Astro differences: GPU devfreq is `13000000.gpu`; one vblank event per
refresh (`VPF=1`, the default; the Cosmo needs `VPF=2`); the panel is a
DSI command-mode panel, so check the vblank rate in `ftanalyze.py` before
trusting sequence gaps and use the wall-clock intervals in `fttimeline.py`.

New: `ftkey.py COUNT PERIOD_S [KEY]` taps Meta (start menu) COUNT times.

    sudo FT_ROOT=1 ./astro-frametrace drag1 'python3 ftmouse.py 8 6'
    sudo FT_ROOT=1 ./astro-frametrace menu1 'python3 ftkey.py 6 2.5'
    python3 ftanalyze.py /var/tmp/ft/drag1.txt

## kwin/ (2026-11-29): the KWin half-rate hunt

What found the RDMA priority bug (docs/frame-pacing.md "Root cause found").
All `menu-*.sh` run on the Astro as the desktop user with `SUDO_PW` set, use
the experiment shim (`../kwin-shim` -> `/usr/local/bin/kwin_wayland`,
removed again at the end), wait 45 s for KWin's render-time estimate to
settle, toggle the start menu 8 times and leave `/var/tmp/kwinperf-TAG.csv`
+ `/var/tmp/marks-TAG` (+ the tool's own log). Copy those to one directory
and run the analysers there.

| Script | Adds | Analyser |
|---|---|---|
| menu-perflog.sh | KWin perf log only (+ 8 s windowed es2gears) | perflog-intervals.py |
| menu-wldebug.sh | plasmashell `WAYLAND_DEBUG=client` (restarts plasmashell) | wl-timeline.py |
| menu-committhread.sh | strace of KWin's DRM commit thread only | committhread-timeline.py |
| menu-gpusample.sh | ~1 kHz panfrost fdinfo sampling (gpusamp.py) | gpusample-timeline.py, gpusample-span.py |
| menu-jobtrace.sh | panfrost `job_trace` (kernel/extmod/panfrost-v7.4-rc5) | jobtrace-breakdown.py, xfer-overlap.py |
| menu-batchlog.sh | test Mesa with `PAN_BATCHLOG` + shader capture in an uncapped KWin copy | batchlog-rank.py |

- The uncapped copy must be named `kwin_wayland` (KWin's QPA plugin checks
  the binary name); `kwin_wayland` itself has `cap_sys_nice`, so the loader
  ignores `LD_LIBRARY_PATH` for it. menu-batchlog.sh drops the shim if the
  experiment KWin is not up within 8 s.
- Test Mesa: `mesa-panfrost-batchlog-26.1.6.patch` on top of +astro1 and
  +astro2 (gemini-debian patches), built panfrost-only by
  `mesa-batchlog-build.sh` in a debian:trixie container, unpacked to
  `/var/tmp/mesablog` on the device. Debug only, never installed.
- `regrd.py` / `regwr.py BASE OFF[=VAL]`: register read / TEST-ONLY write
  through /dev/mem (as root). Display RDMA0 on MT6873 is 0x14007000
  (GMC_SETTING_0/1/3 at +0x30/+0x34/+0xe8, FIFO_CON +0x40).
