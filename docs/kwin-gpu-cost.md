# KWin GPU cost: Astro vs Cosmo (2026-11-29)

Question: why the Astro's KWin drops frames (start menu, full-screen content,
1080p video) while the Cosmo, with the same gemini-debian KWin 6.3.6 and Mesa
26.1.6, is smooth on a GPU half as fast. Rules for the fix (user,
2026-11-29): custom Mesa allowed; no custom KWin/Plasma except experiments;
blur/contrast stay on (no feature toggling).

## Tools (tools/frame-pacing/)

- `gputime.sh N PERIOD` (PIN=1 pins the top GPU clock, FRAMES=1 counts KWin's
  atomic commits with strace): per-process panfrost GPU time from
  `/proc/<pid>/fdinfo` (`drm-engine-fragment`, `drm-engine-vertex-tiler`;
  needs `/sys/bus/platform/devices/*.gpu/profiling` = 1) around N launcher
  toggles (D-Bus `activateLauncherMenu`).
- `kwgpu.sh SECONDS` with `STIM=...`: same around any stimulus; used with
  `ffplay -fs -f lavfi -i testsrc2=size=1280x720:rate=30` (both devices have
  ffplay; the Cosmo has no GStreamer waylandsink).
- `kwin-shim`: experiment-only `/usr/local/bin/kwin_wayland` that sources
  `/var/tmp/kwin-env` and execs `/usr/bin/kwin_wayland`. kwin_wayland_wrapper
  restarts `kwin_wayland` by PATH lookup on `org.kde.KWin.replace` (exit 133),
  and Plasma's Qt clients have QT_WAYLAND_RECONNECT=1, so KWin restarts with a
  different environment inside the running session (plasmashell survives).
  `kwin_wayland --replace` sends the call NoBlock and sometimes does not
  land; call `qdbus6 org.kde.KWin /KWin org.kde.KWin.replace`. Removed again
  after the experiments on both devices.
- `gpufill.c`: GPUFILL_FMT=XR24/AR24/AB24/XB24 for the scanout surface; new
  tests "4 layers + 2 blur-like reads" (glBlitFramebuffer of a 150-row strip
  out of the output, then the strip drawn back), "... scissored", "1 layer +
  2 blur-like reads". The render-node (pbuffer) mode no longer gets a context
  on Mesa 26.1.6 (no GBM pbuffer configs): always pass the KMS card.
- `cosmo-mesa.sh`: how the Astro Mesa build went onto the Cosmo.

## Results

GPU health (Astro): shader_present 0x50005 = 4 cores (MT6873 = Mali-G57 MC4,
correct); compute-bound gpufill scales 2.04x from 358 to 748 MHz (2.09x
expected); ~1 Gpix/s through a 6-pow shader. No clock or core problem.

**GPU clock: ruled out, closed (2026-11-29, user agreed).** Start menu with
the GPU pinned at 748 MHz vs devfreq (KWin perf log, blur on, 8 toggles):
30.2 vs 30.1 ms per frame, render med 3.2 vs 3.2 ms, max 13.0 vs 14.3 ms.
The half rate was the command-mode flip timing (docs/frame-pacing.md,
cmd_grid), not the clock. Do not re-test.

gpufill, 4 full-screen layers, top clock, AR24 scanout surface:

| | Cosmo stock | Cosmo +astro1 | Astro stock (11-26) | Astro +astro1 |
|---|---|---|---|---|
| plain composite | 4.31 | 4.35 | 2.3 | 2.34 |
| KWin colormanagement.glsl | 70.9 | 32.3 | 27.7 | 12.4 |

The Astro GPU is ~2x the Cosmo's; the +astro1 Mesa patch helps both 2.2x.

KWin, measured (top clock):

| | Astro | Cosmo |
|---|---|---|
| start menu, KWin fragment per frame (blur+contrast on Astro) | 15.7-17.3 ms | 3.9 ms |
| start menu, Astro blur+contrast unloaded | 9.3 ms | - |
| ffplay full screen, per commit | 5.7-6.7 ms | 1.5-1.7 ms |
| ffplay full screen, Astro blur+contrast unloaded | 1.9 ms | - |
| `PAN_MESA_DEBUG=perf` "Flushing everything due to: Blit" | ~2 per commit | 0 |

Ruled out (each A/B on the Astro): GL vs GLES (desktop GL 3.1 via the shim:
6.28 vs 6.71 ms per commit), brightness (KWin only scales in the shader
without a backlight device; both have one: 14010000.dsi.0 379/1023 = 0.37,
mt6370-backlight), Night Light (off on both), output config (kscreen JSON
identical except rotation 90 vs 270), scanout format (Astro display offers
no AB24, KWin uses AR24; rendering to AR24 does not blit), direct scanout (the
Cosmo composites too: all scanout fbs are KWin's 1080x2160 swapchain).
Both KWins compile the colour-management shader, but a full-screen window
costs the Astro 1.9 ms with blur off (< one colour-shader pass, 3.1 ms):
KWin takes the identity path for ordinary sRGB windows. The "never
identity" source reading in docs/frame-pacing.md was wrong for this case.

**Main cost: blur + background contrast.** gdb on KWin during ffplay:
`glBlitFramebuffer <- GLFramebuffer::blitFromFramebuffer <- (plugin) <-
EffectsHandler::drawWindow` (background contrast, contrast.cpp:463; blur does
the same via blitFromRenderTarget, blur.cpp:635). The panel's blur/contrast
regions are refreshed every frame while the content behind them changes,
and each read of the live framebuffer makes panfrost end the render pass
mid-frame. The Cosmo has blur and contrast off in its kwinrc.

Cost of one mid-frame read (gpufill, top clock):

| | Astro | Cosmo |
|---|---|---|
| 4 layers -> + 2 reads | 2.36 -> 3.85 ms | 4.44 -> 6.78 ms |
| same, draw-back scissored to the strip | 3.87 ms | 6.12 ms |
| 1 layer -> + 2 reads | 0.97 -> 2.63 ms | 1.35 -> 3.93 ms |
| Astro at 540x1170: 4 layers -> + 2 reads | 0.74 -> 1.70 ms | |

Mostly a fixed per-flush cost (~0.4 ms per read at a quarter of the
pixels, ~0.75 ms at full size), not a full-frame reload: panfrost reloads
colour with the INTERSECT pre-frame mode (only tiles that geometry
touches) and does not write back clean tiles, which is also why the
scissor changes nothing. (An earlier reading of this as a full-frame
reload + store was wrong.)

Blur vs contrast (ffplay stimulus): both 6.08 ms per commit, blur only
5.14, contrast only 1.99, neither 1.9. Blur strength does not matter
(start menu 16.6 / 16.8 / 17.3 ms per frame at default / 8 / 3): the cost
is the frame structure, not the number of Kawase passes. During the ffplay
test the screen showed only ffplay (screenshot), so KWin was blurring
windows hidden behind it (ffplay sets no opaque region, so nothing is
culled): a test artefact; in real use the panel and menu blur are visible.

Per-batch GPU time inside KWin frames (`PAN_MESA_DEBUG=sync` + `strace -T`
on the SYNCOBJ_WAIT after each batch, start menu, blur on, 748 MHz): 13-20
batches per frame, ~7 ms of GPU per frame in total (final composite and
post-flush passes ~2.0 + 0.8 + 1.2 ms, blur/contrast passes 0.05-0.9 ms
each). Some frames start with a 10-15 ms wait: KWin queued behind other
clients' jobs (plasmashell drawing the menu). Caveat: panfrost's fdinfo
engine time counts jobs waiting in the 2-deep hardware slot queue, so the
fdinfo "per frame" figures above overstate GPU time when clients overlap
(the Astro/Cosmo direction still holds).

Start menu frame intervals (KWin atomic commits, normal governor): median
12-14 ms, p90 26-38 ms; pinning 748 MHz: p90 24-31 ms (small, noisy). The
Cosmo's log already shows its start menu limited by plasmashell's CPU
(KSvg mask rebuilds); on the Astro the menu may be plasmashell-bound as
well (not measured: the session locked).

Firefox video (bbb 1080p60, VA-API, windowed, test profile): Firefox's
own fragment work 345 ms/s = ~5.7 ms per frame (WebRender redraws its
window each frame, then KWin composites it again). panfrost untiles the
decoder's MM21 frames twice per frame (Y and UV images: 130
"mtk_detile pre-barrier" flushes per second at 61 fps), each with a
full flush and a newly created linear shadow resource
(pan_resource_modifier_convert). gfx.webrender.compositor.force-enabled
(video handed to KWin as a subsurface) could only be tried with the
session locked: Firefox drew nothing and decoded 8 fps (no frame
callbacks); needs an unlocked screen.

Kernel: panfrost in 6.18 has no JM contexts. v6.19 adds them with
priorities (DRM_IOCTL_PANFROST_JM_CTX_CREATE, PARAM_ALLOWED_JM_CTX_
PRIORITIES; HIGH needs CAP_SYS_NICE, which kwin_wayland has as a file
capability). Mesa 26.1.6 already uses them: with them EGL exposes
EGL_IMG_context_priority and KWin creates a high-priority context, so its
frames no longer queue behind clients' jobs. v6.19 panfrost (plus our
mediatek,shader-core-mask delta) builds cleanly as a module against our
#30 tree (build/panfrost-v6.19, vermagic 6.18.58-astro, sha256
0fa23b4e...); 6.18 -> 6.19 panfrost = JM contexts + version bump, an
error-handling series (2025-10-20), queue naming. Staged on the Astro as
/var/tmp/pf619/{panfrost.ko,pf619.sh} (install|revert into
/lib/modules/.../updates, takes effect at reboot); not installed.

## Mesa test patch: MTK untile in its own batch (+astro2)

`panfrost_mtk_detile_compute` flushed every batch ("mtk_detile
pre-barrier") and launched the untile compute on the current FBO batch;
`pan_resource_modifier_convert` then flushed the shadow's writer, i.e. that
same FBO batch: up to two render-pass splits per untile, two untiles per
video frame. Patch (ref/mesa, gemini-debian scratch build +astro2 on top of
the transcendental-branch patch): flush only the sources' writers and run
the untile in a compute-only batch (`panfrost_get_compute_only_batch`, an
empty framebuffer key); a context's batches run in submission order, so the
FBO batch sees the untiled data.

Test: `tools/video/mtktile-test.c` builds a synthetic MM21 frame in a
mediatek-drm dumb buffer, imports Y (R8) and UV (GR88) with the MTK
modifier as Firefox does (panfrost: external-only), and per iteration
clears an FBO, draws a constant quad, then samples Y and UV mid-pass, and
checks every pixel. +astro1: PASS, 0.925 ms per frame, 2 "mtk_detile
pre-barrier" + 2 writer flushes per frame. Runs against another Mesa with
LD_LIBRARY_PATH/GBM_BACKENDS_PATH (not KWin: kwin_wayland has a file
capability, so the loader ignores those).

+astro2 result (/var/tmp/mesa2 on the Astro, 200 frames, two runs): PASS,
0 bad pixels; 0.605 / 0.676 ms per frame vs +astro1 0.823 / 0.870 (-22 to
-26 %); "mtk_detile pre-barrier" full flushes 2 per frame -> 0 (the writer
flushes left only submit the untile batch). Patch:
gemini-debian patches/mesa-panfrost-mtk-detile-compute-batch-26.1.6.patch,
debs in gemini-debian out/mesa-astro2 (build script
build/mesa-astro2-in-container.sh, both patches); not installed anywhere.
Firefox A/B pending: with the session locked Firefox no longer maps a
window or plays (it did right after the lock).

## Next

1. With the user (screen unlocked): v6.19 panfrost (pf619.sh install,
   reboot, log in), check KWin's context in debugfs (JM context list),
   then start menu intervals + Firefox video panel fps, A/B against the
   6.18 module.
2. Firefox native compositor (gfx.webrender.compositor.force-enabled):
   panel fps and KWin + Firefox GPU, windowed and full screen.
3. Mesa: MTK untile path (reuse the shadow resource instead of creating
   one per convert; untile Y and UV in one dispatch; avoid the full
   pre-barrier flush), and out-of-band CRC for imported scanout buffers.
4. Blur/contrast: the user's call (on here, off on the Cosmo); the cost is
   per blurred window per frame, not the blur strength.

Rebuild: gemini-debian bin/build-mesa-astro.sh (~30-60 min, full Debian
package); the Cosmo now runs the same +astro1 build (installed and held by
hand on 2026-11-29, not in the Cosmo image builder).

## Firefox full-screen video: where the GPU time goes (2026-11-30, DI1 kernel)

Same clip three ways (bbb 1080p60, full screen, panel 60 Hz):

| Path | Dropped |
|---|---|
| GStreamer v4l2slh264dec -> waylandsink fullscreen | 2 / ~1290 (0.2 %) |
| Firefox, hardware decode (VA-API), defaults | 8-20 % (varies by run) |
| Firefox, `gfx.webrender.compositor.force-enabled` | 34 % (worse; dropped) |

KWin never direct-scans a full-screen client here: the output is rotated
90 degrees and OVL supports only 0/180 + reflect (mtk_disp_ovl.c), so
the primary plane always holds KWin's buffer. KWin compositing the
rotated GStreamer video still holds 60 fps.

Per-client panfrost GPU time (`tools/frame-pacing/gpusample.sh`, fdinfo
drm-engine-*, profiling on), Firefox full screen:

| | hardware decode | software decode |
|---|---|---|
| Firefox vertex-tiler (compute) | 336 ms/s (5.6 ms/frame) | 7 ms/s |
| Firefox fragment | 148 ms/s | 157 ms/s |
| KWin fragment | 436 ms/s | 362 ms/s |
| KWin vertex-tiler | 122 ms/s | 44 ms/s |

The GPU is not saturated (job slots ~46 % / ~58 % busy), but per frame
Firefox compute (~5.6 ms) -> Firefox draw (~2.5 ms) -> KWin composite
(~7-9 ms) is about one refresh, so frames miss their slot in bursts.
Firefox's compute time is the MTK untile of the decoder's MM21 frames:
without hardware decode (no MTK-tiled buffers) it drops from 5.6 to
0.12 ms per frame.

Untiles per frame (`PAN_MESA_DEBUG=perf`, one "Flushing writer due to:
AFBC/AFRC decompressing blit" per pan_resource_modifier_convert): 1120 in
10 s against 600 frames, 40 dropped = exactly 2 per shown frame (Y and
UV imported separately). Not repeated sampling. The +astro2 synthetic
test (0.6 ms) used a 256x256 frame; 1920x1088 is 32x the pixels, so
~2.8 ms per plane is the untile itself at full size. Each convert of an
imported (modifier_constant) buffer also allocates a new shadow resource.

The shader (pan_mod_conv_cso.c panfrost_create_mtk_tiled_detile_shader)
copies 4 bytes per invocation with image load/store as RGBA8_UINT,
workgroups of 4x16: ~520k invocations for a 1080p Y plane. MM21 tiles
are 16 bytes wide, so every 16-byte tile row is contiguous in source and
destination: one invocation per row with a 128-bit global load/store is
4x fewer invocations and no image path. Expected several times faster;
~1-1.5 ms per frame would put Firefox's chain well inside 16.7 ms.

## Mesa +astro4: untile by 16-byte tile rows (2026-11-30)

Patch gemini-debian patches/mesa-panfrost-mtk-detile-16b-rows-26.1.6.patch
(after the three +astro3 patches): one invocation per 16-byte tile row,
128-bit global load/store, 16x8 workgroups, BOs tracked with
panfrost_batch_read/write_rsrc. Debs: gemini-debian out/mesa-astro4
(container script build/mesa-astro4-in-container.sh, not tracked, as
+astro3); installed and held on the Astro (same 8 packages as +astro3).

`tools/video/mtktile-test.c` now builds at other sizes (-DW= -DH=;
built in a debian:trixie container, the device has no compiler):

| | +astro3 | +astro4 |
|---|---|---|
| 256x256 | 0.80 ms | 0.63 ms |
| 1920x1088 | 5.80 ms | 3.42 ms |

Both 0 bad pixels. (MODE=kwin at 1080p ~75 ms on both: the CPU refill of
the frame each iteration, not the GPU.)

Firefox drop page, full screen, +astro4: untile compute 5.6 -> 2.69 ms
per frame (Firefox vertex-tiler), Firefox fragment 2.66, KWin fragment
6.75 ms per frame. Drops: 7 % in a 20 s window (+astro3: 19-20 %), 7.6 %
over 98 s (+astro3 long run C: 8 %). 39 of 98 seconds had no drop; most
of the loss is a few bursts of 27-40 drops in one second. Visibly
smoother, a few hitches left. Next: what stalls in the bursts.

## YouTube at half rate: Ambient mode (2026-11-30, +astro4)

YouTube in the youtube-hw launcher dropped ~50 % while the drop page ran
near full rate. Hardware decode was active (130 decoder IRQs/s, MM21
1920x1088), so the loss is after decode. Per-client GPU (gpusample.sh):
Firefox ~11 ms and KWin ~11 ms fragment per frame (drop page: 2.7 /
6.8). Not the Stats overlay or player controls (same with both hidden).

- Wayland log (WAYLAND_DEBUG=client): Firefox is native Wayland, window
  opaque (1170x540 logical = 2340x1080), a new 2340x1080 dmabuf per
  frame, damage only the video rect (210,0 1920x1080); no video
  subsurface (WebRender compositor off). ~44 frames/s handed to KWin.
- Gecko profiler (MOZ_PROFILER_STARTUP + MOZ_PROFILER_SHUTDOWN, quit with
  Ctrl+Q): WebRender in the parent process; full-screen window 32.6
  composites/s, intervals bimodal ~16 ms / ~40 ms; 9 picture-cache tiles
  invalidated per frame (the page is re-rasterised, not just the video).
- `gfx.webrender.debug.surface-promotion-logging`: full-screen RGB Image
  prims at (0,0)-(2340,1080) and (-750,-540)-(3090,1620) "waiting for all
  YuvImage prims to be considered for promotion": YouTube's Ambient mode
  canvas (blurred, enlarged copy of the video, redrawn every frame).
- Ambient mode off (YouTube settings gear): Firefox 2.6 ms, KWin 6.8 ms
  per frame, same as the drop page; visibly smooth. **Fix: Ambient mode
  off** (YouTube remembers it per profile).

AFBC (one variable, Ambient mode on, both launched over SSH):

| | noafbc | AFBC |
|---|---|---|
| Firefox fragment | 601 ms/s | 448 ms/s (-25 %) |
| KWin fragment | 599 ms/s | 616 ms/s |

AFBC helps the blur passes but the pair still needs >1 s of fragment
time per second; still drops. With Ambient mode off AFBC makes no
difference (Firefox 2.6 ms either way). Session default stays noafbc.

Note: Firefox started over SSH does not inherit the Plasma session's
`PAN_MESA_DEBUG=noafbc` (/etc/xdg/plasma-workspace/env/astro.sh). All
drop-page runs above (A-D, +astro4) and the Wayland-log / profiler runs
ran with AFBC on; the menu-launched YouTube with noafbc.
