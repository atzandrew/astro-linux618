# Firefox vs Chromium on the Astro (2026-11-30, kernel #31, Mesa +astro4)

Both browsers from Debian 13: firefox-esr 153.8.0esr, chromium 156.0.8078.114.
Fresh profiles, launched into the Plasma session over SSH with the session
environment (PAN_MESA_DEBUG=noafbc). Tools: tools/browser-bench/ (launch.sh,
drive.py = Marionette/CDP driver, threads.py = per-thread CPU by cluster,
work.html = fixed-complexity animations, sweep.sh, raf.html).

## Setup facts

- Firefox: hardware WebRender (Mali-G57 MC4 (Panfrost), Mesa 26.1.6), native
  Wayland, partial present available, WEBRENDER_COMPOSITOR blocklisted.
- Debian builds firefox-esr without PGO and without C++ LTO (Rust LTO only;
  debian/rules 153.5.1esr-1~deb13u1). Mozilla's own builds have both.
  Not A/B'd: the JS gap below is small.
- Thread placement is fine: the content main thread (Speedometer) and the
  Chromium renderer main thread run ~100 % on the A76s.

## Results

| | Firefox | Chromium |
|---|---|---|
| Speedometer 3.1 (5 iterations) | 4.04 ± 0.39 | 4.86 ± 0.71 |
| MotionMark 1.3 | 13.80 (8.94 with the pref below) | 330.92 |

MotionMark per test, Firefox / Chromium: Multiply 74 / 527, Canvas Arcs
332 / 357, Leaves 3 / 333, Paths 2213 / 8252, Canvas Lines 1 / 7155,
Images 1 / 29, Design 2 / 82, Suits 4 / 17.

Fixed complexity (work.html, fps):

| | FF default | FF + draw-calls pref | Chromium |
|---|---|---|---|
| imgs n=1 / 100 / 400 | 52 / 54 / 38 | 53 / 43 / 38 | 60 / 60 / 56 |
| canvas n=1 / 500 | 55 / 40 | 43 / 46 | 60 / 60 |
| rotating text n=10 | **4.2** | **53** | 60 |
| rotating text n=100 | **0.6** | **16.3** | 11.8 |

## Finding 1: WebRender treats Panfrost as ARM's blob driver

gfx/wr/webrender/src/device/gl.rs matches `renderer_name.starts_with("Mali")`
/ `"Mali-G"`; Panfrost's string is "Mali-G57 MC4 (Panfrost)", so it gets
the proprietary-driver workarounds: glCopyImageSubData off (bugs 1669494,
1677757) and batched texture uploads forced on. On Linux the default
`gfx.webrender.draw-calls-for-texture-copy` is false, so every batched
upload (each newly rasterised glyph, e.g. under a changing rotation) is
copied staging -> texture cache with one glBlitFramebuffer.

Panfrost's panfrost_blit (pan_blit.c) calls panfrost_flush_all_batches
before and after every blit. Rotating text n=10: 10728 "Flushing everything
due to: Blit" (PAN_MESA_DEBUG=perf) in ~25 frames, ~400 full flushes per
frame, GPU pinned at 748 MHz, CPU mostly idle, 250 ms per frame.

`gfx.webrender.draw-calls-for-texture-copy=true` (live pref) removes the
blits: text n=10 4.2 -> 53 fps, n=100 0.6 -> 16.3 fps.

Proper fixes (upstream): WebRender should key the Mali workarounds on the
ARM driver, not on Panfrost (vendor/version string has "Mesa"/"Panfrost");
Panfrost's flush-all around blits is worth raising with Mesa.

## Finding 2: command-mode flips completed early with stale timestamps (fixed)

Firefox's Wayland vsync is KWin's frame callback (WaylandVsyncSource.cpp),
timestamped with the last presentation time; a callback whose time equals
the previous one is dropped as redundant. One-line canvas run (KWin perf
log + Firefox WAYLAND_DEBUG, tools/browser-bench/ff-wldebug.sh +
wl-ff-timeline.py): 56 of 489 KWin flips carried the previous flip's
timestamp (each followed by a 2-refresh jump), 14 % of Firefox's frame
callbacks repeated their time and were dropped -> 33 ms frames. Chromium
paces on its own timer and does not see it.

Cause (mtk_crtc.c, `cmd_debug=1`): with `cmd_early_flip` the event is meant
to go out at the frame trigger, but mtk_crtc_update_config() for frame N
polls the same transfer-done status as frame N-1's frame-done interrupt and
clears config_updating before the interrupt takes config_lock; the
interrupt then completed N's flip before N was triggered, with N-1's
vblank time: 152 of 173 flips. When the trigger won (21 of 173) the next
interrupt-sent event repeated that trigger's time. Fix: with
cmd_early_flip the frame-done interrupt never completes a flip.

| | before | after |
|---|---|---|
| triggers carrying their own event | 21 / 173 | 159 / 159 |
| KWin flips with a repeated timestamp | 56 / 489 | 0 / 477 |
| KWin flip interval p90 | 33.3 ms | 16.7 ms |
| Firefox buffer interval p90 | 32.2 ms | 18.5 ms |
| one-line canvas | 48-53 fps | 57.9 fps |
| rotating text n=10 (with the pref) | 53 fps | 59.5 fps |

MotionMark 1.3, Firefox, pref + fix, run without touching the page
(mm-quiet.sh: passive fdinfo GPU-time watchdog; a watchdog injecting a
script every 20 s cut the score to 3.15): **26.51** (Multiply 62, Canvas
Arcs 348, Leaves 102, Paths 2317, Canvas Lines 8, Images 1, Design 1,
Suits 6). Single runs vary a lot on this device.

Still at the floor (cannot hold 60 fps at the lowest complexity): Images,
Design, Suits, Canvas Lines. Next: each test alone, profiled without page
probes.

Caveats: the KWin perf-log capture restarts KWin via the experiment shim
(`org.kde.KWin.replace`); on Plasma 6.3.6 that kills powerdevil,
ksmserver, kaccess, kglobalaccel and the tray proxies (battery applet
gone, session locks); restart the user units, ksmserver needs a re-login.
Marionette allows one session: do not query the page while a run waits on
it. The first boot with the rebuilt module oopsed at 7.6 s in probe
(backtrace lost, journal cut); the next boot was clean; not reproduced.
