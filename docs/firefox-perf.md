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

## Finding 3: MotionMark floor tests and Panfrost texture uploads (2026-12-01)

Floor tests at fixed complexity (tools/browser-bench/mm-test.sh, mm-floor.sh;
`controller=fixed`, page untouched while it runs): Firefox holds 55-60 fps in
Images, Design and Suits (Suits c=50: Firefox 56.3, Chromium 46.3), so the
scores of 1 are not throughput. Every Firefox run has scattered 33-90 ms
frames even at complexity 1 (Chromium: flat 16.7 ms), and MotionMark's ramp
reads "over budget at the lowest complexity" as 1. Canvas Lines c=1000 is a
real throughput gap (43.6 vs 60 fps).

Why Firefox is late, Images c=1 (gprof-perf.sh = Gecko markers + perf of
the WebRender Renderer thread; debug Mesa via launch.sh MESA=):

- Render times bimodal: p50 3.8 ms, but 36 % over 7 ms (8-14 ms cluster).
- Not core placement (taskset big-only: same misses), not CPU frequency
  (performance governor: same), not blocking in the kernel (strace,
  /proc state sampling: running in user space).
- perf: 42 % of the render thread in `_mesa_memcpy_texture` <-
  `_mesa_store_texsubimage` <- `st_TexSubImage`. Panfrost sets
  `texture_transfer_modes = 0`, so st never tries the GPU PBO upload; the CPU
  fallback reads Firefox's PBO through its write-combined mapping (no
  PANFROST_BO_WB_MMAP in 6.18).
- `gfx.webrender.pbo-uploads=false`: 36 % -> 1 % renders over 7 ms
  (workaround only).

Upstream (checked 2026-12-01): Mesa main removed the flush-all around blits
(4fd93a00, MR !40124); MR !42613 "panfrost: enable blit-based texture
transfers" (open) adds the GPU path with fragment-position TXF coordinates
(Mali's varying interpolation is off by ~2^-10, so a naive enable fetches
wrong texels past ~1000). Backported both to 26.1.6 as Mesa **+astro5**
(gemini-debian patches/mesa-panfrost-blit-texture-transfers-26.1.6.patch,
mesa-panfrost-blit-feedback-loops-26.1.6.patch). Prototype results:

| | 26.1.6+astro4 | prototype |
|---|---|---|
| full-screen coordinate pattern (pattern.html) | reference | pixel-identical, 0/67080 wrong |
| render thread in st_TexSubImage | 44.6 % | 13.5 % (GPU path: st_pbo_draw) |
| renders > 7 ms (Images c=1) | 36 % | 4 % |
| rotating text n=10 / n=100, blit copies | 4.6 / 0.7 fps | 50.8 / 17.3 fps |
| "flush due to Blit" | 28892 | 0 |

Missed frames did not drop (Images c=1: ~45 vs ~60 per 10 s run, wide
spread): in the remaining misses the render is short and the content
process does not tick on a vsync the parent received. Open: vsync delivery.
Other per-frame Mesa costs on the render thread: panfrost_bo_create ~16-19 %
(fresh BOs every frame: shmem alloc, page clearing, dcache clean),
panfrost_flush from glFenceSync/swap ~15-20 %.

Tools: mm-test.sh / mm-floor.sh (fixed-complexity MotionMark tests),
gprof-mm.sh, gprof-st.sh, gprof-ts.sh (+ tsamp.py), gprof-perf.sh (Gecko
markers + strace / proc sampling / perf of the Renderer thread),
pmiss.py (marker timeline around missed frames), pattern.html +
shot-pattern.sh (upload correctness), launch.sh MESA=/dir/usr (test Mesa for
the test browser only).

## Finding 4: Firefox's Wayland vsync drops frames (2026-12-01)

The misses left after Finding 3 (short renders, a content tick missing for a
vsync the parent saw) come from Firefox's Wayland vsync source
(widget/gtk/WaylandVsyncSource.cpp, same on Firefox main): frame callbacks
are handled on the **parent main thread**, and a callback repeating the
previous timestamp is dropped as redundant. In the misses the parent main
thread was busy 31 ms on average (normal frames 1.8 ms): major GC (87 ms +
47 ms slice), chrome ESM imports; the rest had an idle main thread (repeated
callback times: KWin sends one when it composites without a new buffer).

`widget.wayland.vsync.enabled=false` (Firefox's own SoftwareVsyncSource, on
its own thread), Images c=1, 6 runs each, fresh instances alternating:

| | Wayland vsync (default) | software vsync |
|---|---|---|
| missed frames / run | 42 76 55 30 59 46 | 2 1 2 1 3 1 |
| fps | 52-57 | 59.6-59.9 |

MotionMark 1.3 (mm-quiet.sh, Mesa +astro4): **150.63** (Multiply 120,
Canvas Arcs 335, Leaves 189, Paths 2146, Canvas Lines 18, Images 93,
Design 48, Suits 202); was 13.6-26.5. Chromium 331 (Images 29, Suits 17).

Minimized window (hidden-cost.sh, KWin script minimize): no GPU work in
either mode, same CPU, so software vsync costs nothing extra when hidden.
(Both modes keep ~1 core busy for a minimized animating page: separate,
open.)

Upstream fix is Firefox's: deliver Wayland vsync off the main thread and
do not drop callbacks with a repeated timestamp. Set system-wide on the Astro
(gemini-debian overlay-astro/etc/firefox-esr/astro-webrender.js, 2026-12-01):
fresh profile reads it, Images c=1 1/644 missed, 59.9 fps.

## Finding 5: 2D canvas, and Firefox 161 (2026-12-01)

Canvas Lines (Mesa +astro5, software vsync, ESR 153) still missed 37-47
frames per run at complexity 1: the CanvasRenderer picks up content's
canvas commands late (rAF end -> CanvasTranslator p50 8.5 ms, after the next
vsync in 21 % of normal and 61 % of missed frames). `gfx.canvas.accelerated
.async-present=false`: no change; `gfx.canvas.accelerated=false`: 1-2 missed,
but CPU canvas (MotionMark 225: Canvas Lines 677, Paths 2241 -> 1261).

Mozilla's Firefox 161.0 (official aarch64 tarball, PGO/LTO, run from
/var/tmp/ff161 via launch.sh FFBIN=; its main process is `firefox-bin`, and
Marionette needs MOZ_REMOTE_ALLOW_SYSTEM_ACCESS=1), Mesa +astro5:

| | ESR 153 + prefs | 161 defaults | 161 + prefs |
|---|---|---|---|
| Images c=1 missed / run | 1-3 | 18, 25 | 8, 1 |
| Canvas Lines c=1 missed | 35-43 | 13, 2 | 0, 0 |
| Canvas Lines c=1000 fps | 43.9-44.5 | 59.3 | 60.0 (0 missed) |
| rotating text n=10 fps | 59.5 | 45.8 | 58.8 |

(prefs = draw-calls-for-texture-copy, wayland vsync off.) Firefox 161
fixes the canvas path (throughput and handoff); software vsync still matters.
MotionMark 1.3, 161 + prefs + Mesa +astro5: **305.51** (Multiply 177,
Canvas Arcs 402, Leaves 206, Paths 1958, Canvas Lines 1659, Images 108,
Design 53, Suits 277). Chromium 156: 331. Firefox ESR 153 this morning: 13.8.

WebRender on Firefox main still applies the "Mali" workarounds to Panfrost
(gl.rs `starts_with("Mali")`), and WaylandVsyncSource is unchanged.

## Switch to Mozilla's Firefox (2026-12-01)

The Astro now runs Mozilla's Firefox (161.0~build1 from packages.mozilla.org,
pinned, as the Cosmo) instead of Debian's firefox-esr (removed; it diverted
/usr/bin/firefox). Prefs: /usr/lib/firefox/defaults/pref/astro-webrender.js
and astro-media.js (gemini-debian overlay-astro). The user's ESR profile
(5dt8jvhp.default-esr) is the default for the new install (profiles.ini /
installs.ini edited after one headless run; backups *.bak-2026-12-01 in
~/.config/mozilla/firefox), opened by 161 with history intact.
youtube-hw launcher now runs /usr/bin/firefox (icon `firefox`).
Hardware decode on 161: RDD sandbox on -> libva finds no decoder (bug
2080696 still open), software decode; sandbox off (youtube-hw) -> VP9 1080p60
on /dev/video0, 130 decoder IRQs/s, 3 dropped in 13 s.

## Cosmo Communicator (2026-12-01)

Same fixes on the Cosmo (MT6771, Mali-G72 MP3 / Panfrost, Bifrost arch 6,
video-mode panel: the Finding 2 command-mode flip fix does not apply).
Mozilla Firefox 161, fresh instance per config, page untouched, screen held
awake by `kde-inhibit --power --screenSaver` (the session auto-locks
mid-run otherwise). Test Mesa via launch.sh MESA=; each instance's
libgallium (/proc/PID/maps of the parent) and pref values (chrome context)
checked before the runs (tools/browser-bench/ab-config.sh).

| | +astro1, no prefs | +astro1 + prefs | +astro5 + prefs |
|---|---|---|---|
| rotating text n=10 | 1.9 fps | 11.2 fps | 11.1 fps |
| rotating text n=100 | 0.4 fps | 1.0 fps | 1.1 fps |
| Images c=1, missed (>25 ms) per run | 9, 47 | 4, 0 | 5, 4 |
| Canvas Lines c=1 | 25.9 fps | 27.7 fps | 50.7 / 49.1 fps |
| pattern.html wrong pixels (of 1896480) | 0 | 0 | 0 |

+astro5's GPU upload path (arch >= 6) is on for the G72 and pixel-exact.
Installed on the Cosmo: Mesa +astro5 (held) and
/usr/lib/firefox/defaults/pref/cosmo-webrender.js (gemini-debian
overlay-cosmo; both images now install out/mesa-astro = +astro5).

### Cosmo: rotating text is glyph rasterization (profiled, 2026-12-01)

Rotating text n=10 then ran 10-18 fps (Astro 59). Profiled with
tools/browser-bench/glyph-perf.sh (fresh instance, perf of the
WrGlyphRasterizer thread; at perf_event_paranoid 2 use
`--all-user -e cpu-clock:u -g --user-callchains` on own processes):

- Not the GPU: Renderer thread 26 %; PAN_MESA_DEBUG=perf shows only normal
  "Gallium flush" (578 in 14 s), no blit flushes.
- Not the power profile: cosmo-saver and Balanced both give 17.6-18.5 fps.
- WrGlyphRasterizer uses 80 % of one big core: 60 % FreeType, 30 % libxul,
  7 % libc.
- The lever is the fontconfig hint style (test instance via
  FONTCONFIG_FILE; DPR 2, viewport 1080x439):

  | hintstyle / rgba | fps n=10 | glyph-thread samples in 8 s |
  |---|---|---|
  | slight / none (Cosmo default then) | 17.6 | 12552 |
  | slight / rgb | 9.9 | 14364 |
  | full / none | 49.8 | 5429 |
  | full / rgb (the Astro's Plasma setting) | 37.8 | 6887 |

  Same font (Noto Sans Regular) and libfreetype6 2.13.3+dfsg-1+deb13u2 on
  both devices. WebRender (gfx/wr/wr_glyph_rasterizer/src/platform/unix/
  font.rs:486) turns hinting off for rotated/skewed transforms, so hint style
  mattering means the glyphs are rasterized hinted and untransformed, and
  rasterized again as the text moves.

Installed: full hinting system-wide (gemini-debian 5cf50ad,
/etc/fonts/conf.d/11-cosmo-hinting-full.conf + /etc/xdg/kdeglobals).
Rotating text n=10 17.6 -> 49.6 fps, n=100 ~1 -> 11.3 fps.

### Cosmo: MotionMark 1.3 (2026-12-01)

cosmo-balanced, battery 46 %, page untouched; Firefox 161 with Mesa +astro5
and the prefs checked in the instance; Chromium 156. Run without
mm-quiet.sh's GPU watchdog (it reads panfrost fdinfo engine times, which
stay 0 unless .../13040000.gpu/profiling = 1, and killed a healthy run).

| | Firefox 161 | Chromium 156 | Astro FF / Cr ratio |
|---|---|---|---|
| **Score** | **209.70** | **212.54** | 0.92 |
| Multiply | 139.43 | 352.85 | 0.34 |
| Canvas Arcs | 335.31 | 421.09 | 1.13 |
| Leaves | 80.19 | 190.28 | 0.62 |
| Paths | 2166.08 | 4269.79 | 0.24 |
| Canvas Lines | 1150.38 | 5622.12 | 0.23 |
| Images | 68.68 | 13.42 | 3.7 |
| Design | 33.14 | 35.18 | 0.65 |
| Suits | 175.87 | 12.99 | 16 |

(Astro ratios: Finding 5's Firefox 161 run over the Results table's
Chromium run.) The Firefox gaps are the same tests as on the Astro, so they
are probably Firefox-side; that is inferred from the pattern, not profiled
on the Cosmo. Leaves is relatively worse on the Cosmo (0.42 vs 0.62).

### Cosmo: still open

- Why the glyph cache keeps rasterizing moving text again (both devices;
  matters more on the Cosmo's slower CPU). Rotating text n=10 is 49.6 fps
  vs the Astro's 59.
- Canvas Lines c=1 has ~1 in 5 frames over 25 ms (33 ms p90) on Firefox
  161 + prefs; the Astro has 0 missed with the same setup. Not profiled.
  Candidates: GPU devfreq (simple_ondemand swings 300-900 MHz; clock
  changes, not low clock, caused KWin drag drops, cosmo-linux618
  session-log "Plasma frame pacing"), CPU power profile.
- Display memory QoS not checked: the Astro's RDMA ultra/urgent thresholds
  left by LK starved the GPU (AGENTS.md); whether the Cosmo's LK leaves
  similar OVL/RDMA settings is unknown.
- Side bug: after suspend/resume CPUs 4-7 come back with scaling_max_freq
  2106 MHz while tuned still says cosmo-saver (limits not reapplied);
  check the profile before benchmark runs.

Mistake to avoid: Mozilla's Firefox main process is `firefox-bin`
(`pkill -x firefox` misses it); a leftover instance keeps Marionette port
2828 and a new launch.sh instance never gets it, so every "config" ran in
the old browser. Check the parent PID's maps and prefs per run.
