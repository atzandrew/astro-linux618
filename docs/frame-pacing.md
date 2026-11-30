# Plasma frame pacing on the Astro (2026-11-26)

User report after CPU DVFS C4: "smoother but not as buttery as I'd expect";
start menu slower than on the Cosmo. Method and tools from cosmo-linux618
tools/frame-pacing, ported to `tools/frame-pacing/` (README there).

## Setup

- Test kernel `6.18.58-astro-tr1` (`boot-tr1.img` `f6433c43…`): kernel #25 +
  `kernel/config/trace.config` (FTRACE, default tracers, no function tracer),
  own module tree. `uinput` added as a module for the feeders
  (`CONFIG_INPUT_UINPUT=m` now in astro.config; built externally for tr1).
- Device packages: trace-cmd, sysstat, python3-evdev, linux-perf.
- Feeders: `ftpark.py` (pointer onto Konsole), `ftmouse.py` (Meta-drag),
  `ftmenu.sh` (launcher via `org.kde.PlasmaShell.activateLauncherMenu`;
  a uinput Meta tap does not open it on the Astro, Fn = KEY_LEFTMETA).
  `ftwin.py`: per-event window of frames, CPU and GPU time.
- Note: D-Bus toggles are not user activity; powerdevil dimmed the screen
  in one run (backlighthelper). Nudge the pointer before long runs.

## Findings

1. **Display capped at 32.7 Hz (fixed in test).** Window drag: every flip
   30.6 ms apart. Command mode sent the page-flip event at frame done
   (end of the DSI transfer, 15.86 ms for 1080x2340x24 at 4 x 1050 Mbps);
   KWin then waited ~14.7 ms for its next refresh slot before committing,
   so render and transfer never overlapped. Fix: `mtk_crtc.c`
   `cmd_early_flip` (default on): event at trigger, vblank count still at
   frame done (event-less commits wait on it; counting at the trigger made
   `drm_atomic_helper_wait_for_vblanks` time out). Same-session A/B:
   | drag 8 s | early flip off | on |
   |---|---|---|
   | interval median / p90 | 30.60 / 30.83 ms | 15.87 / 16.10 ms |
   | frames | 275 | 515 |
   | input -> next flip median | 15.1 ms | 8.0 ms |
   15.87 ms = the panel's TE (62.9 Hz, modetest G-S2); KWin's mode says
   61 Hz: the panel mode clock should give 62.9 Hz.
2. **CPU frequency churn.** schedutil rate_limit_us 1000: 2323 A55 and 2364
   CCI changes in 9.5 s of dragging; sugov:0 + sugov:4 ~46 % of a core,
   ~1.5 ms CPU per change (SPMI + pwrap voltage tracking, 5 mV/us software
   ramp wait, PLL relock, CCI follows). rate_limit_us 4000: 960 / 1462
   changes, sugov ~28 %, KWin CPU per frame 2.81 -> 1.12 ms, p90 interval
   15.90 ms, max input->flip 30 -> 21 ms. Stock pays none of this (MCUPM).
3. **KWin GL errors on the rotated output.** KWin 6.3.6 runs desktop GL 3.1
   core (Mali-G57 Panfrost, Mesa 25.0.7). ~2000-3000/s
   `GL_INVALID_OPERATION in glVertexAttribPointer(no array object bound)` /
   `glDrawElements` (+ one `glEnable(GL_POINT_SPRITE)`) whenever the
   rotated output repaints; unchanged with blur/contrast/shakecursor/zoom
   unloaded, **none with the output in native portrait**. journald spends 80-136 ms
   CPU per second logging them during animations. Next: KWin on GLES
   (`KWIN_COMPOSE=O2ES`), needs a relogin.
4. **Start menu: full-screen composites ~15-20 ms of GPU each** at 748 MHz
   (blur off, also in portrait), so frames alternate 16/30 ms (8-13 frames
   per toggle). Window drags repaint only damage (KWin GPU job median 0.18
   ms). GPU devfreq (simple_ondemand, 50 ms) swings 461 <-> 748 MHz;
   pinning 748 MHz did not change the menu intervals. Mainline OVL has no
   AFBC for mt8192 (only mt8195): all buffers linear.

## Mesa 26.1.6 and KWin on GLES (2026-11-26, same tr1 kernel)

- Mesa 26.1.6 from trixie-backports (as the Cosmo; gemini-debian d977ca8).
  KWin still desktop GL 3.1 core: pointer motion 0 GL errors (25.0.7:
  ~5000 / 2 s), but full repaints still flood (~35000 lines in 3 min).
- `KWIN_COMPOSE=O2ES` (user env file, test): KWin on OpenGL ES 3.1. **0 GL
  errors** in pointer motion and in the menu run; journald quiet. Drag
  unchanged: 15.87 ms median, input -> flip median 8 ms.
- Start menu still alternates 16 / 31 ms. KWin GPU per menu frame ~15-19
  ms with blur+contrast (3045 jobs in 13 s, KWin queue wait median 13 ms
  behind plasmashell's QSGRenderThread jobs); ~10-11 ms without them (467
  jobs, queue wait 0.12 ms). First open of the session: plasmashell 677-902
  ms of GPU (first-use shader compiles), first frame 100-210 ms after the
  toggle; later opens 45-136 ms.
- Direct scanout of client buffers fails: `mtk_gem_prime_import_sg_table:
  sg_table is not contiguous` / `swiotlb buffer is full` (no display IOMMU),
  so KWin always composites.

## AFBC off, rootfs defaults, and where the menu's GPU time goes

- `PAN_MESA_DEBUG=noafbc` (as the Cosmo): plasmashell's QSGRenderThread
  2536 GPU jobs / 188 ms queue wait -> 164 / 0.26 ms in a 6-toggle menu run.
  KWin unchanged. Now the default with KWIN_COMPOSE=O2ES in gemini-debian
  `overlay-astro/etc/xdg/plasma-workspace/env/astro.sh` and the SDDM
  greeter's CompositorCommand (c1d1ac4).
- The menu frame cost is **one KWin GPU job of 13-25 ms per frame** (the
  main pass; ~50 small jobs around it), also with the GPU pinned at 748 MHz
  (devfreq had only 11 changes in that run).
- `tools/frame-pacing/gpufill.c` (offscreen EGL/GLES, 748 MHz, 1080x2340):
  | test | panfrost texture | GBM scanout surface (mediatek-drm, kmsro) |
  |---|---|---|
  | clear | 0.20 ms (AFBC) / 0.57 ms (noafbc) | 0.57 ms |
  | 1 textured quad | 0.85 / 0.89 ms | 0.89 ms |
  | 1 quad rotated 90 | 0.86 / 0.89 ms | 0.88 ms |
  | 4 blended layers rotated 90 | 2.22 / 2.13 ms | 2.14 ms |
  So the GPU, the scanout buffers, the rotation and AFBC are not it: KWin's
  main pass costs 6-10x the raw work of a 4-layer composite. Next: what
  KWin's passes do (shader variants, number and size of render passes,
  load/store of full-size offscreen targets for blur/contrast).

## Kernel #26 (uname #27, boot-k26.img fed48c13…) result

- Boot: 0xa12 0x21e0, DVFS modules at boot, early flip on, KWin GLES +
  noafbc from /etc/xdg/plasma-workspace/env/astro.sh, kscreen 1080x2340@63.
- Checks with the 12.5 mV/us ramp: steps 32/32 PASS, vfcheck 2 x 40000
  samples 0 LOW, stress 120 s at 2.0 GHz 0 md5 mismatches (runs as C4).
  Transitions 0.46-0.86 ms (5 mV/us: 0.47-1.0 ms).
- Miss: `clock-latency-ns` was on the OPP table node; opp-v2-base.yaml
  defines it per OPP node, so transition_latency stayed 0 (rate limit 1000
  us). Fixed per OPP in boot-k26b.img (DTB only, fcc90910…).

## GPU-side: what makes KWin's pass expensive (gpufill, 748 MHz, GBM scanout target)

| test (1080x2340, rotated 90, noafbc) | ms/frame |
|---|---|
| 4 blended layers, native textures | 2.23 |
| 4 layers sampling linear dmabuf EGLImages (client buffers) | 2.40 |
| 4 layers + 20 scissored partial passes into a full-size offscreen target | 2.92 |
| 4 layers with an sRGB linearise -> 3x3 matrix -> re-encode shader (highp pow) | **9.99** |

- dmabuf imports and partial passes are cheap (panfrost limits fragment
  work to the scissor). A per-pixel colour transform costs 4x and matches
  KWin's ~10-11 ms base per full-screen frame.
- Display side offers what KWin would need to avoid shader work: CRTC
  CTM, GAMMA_LUT (+size); backlight 14010000.dsi.0 (raw, DBV 114/1023)
  under the DSI panel. KWin: Color profile source sRGB, brightness 37 %,
  "dimming to 30%", Color power preference "prefer accuracy",
  allowSdrSoftwareBrightness false.
- Next: confirm KWin's fragment shaders (panfrost `PAN_MESA_DEBUG=shaders`
  in one debug login) and whether brightness/dimming or colour management
  puts the transform in every pixel; then the GPU-side fix (CRTC colour
  offload or the shader path).
- tr2 (6.18.58-astro-tr2, boot-tr2.img 8b0479bb…) menu run: KWin's GPU time
  is fragment work: fence context 43 (fragment) 1548 jobs / 1200 ms, all
  39 jobs > 5 ms (max 21.5 ms); context 45 (vertex/tiler) 1621 jobs / 107
  ms, max 0.93 ms. First shader-dump session got nothing: Mesa's disk
  shader cache served every shader (no compiles).

## KWin's fragment shaders (tr2, one debug login, BIFROST_MESA_DEBUG=shaders)

Note: on Mesa 26.1.6 the panfrost shader dump is `BIFROST_MESA_DEBUG=shaders`
(not PAN_MESA_DEBUG/NIR_DEBUG), with MESA_SHADER_CACHE_DISABLE=true.
16 fragment shaders compiled (`docs/kwin-fs-summary-tr2.txt`,
`tools/frame-pacing/fsplit.py`): FS1/FS2 = KWin's colour-management shader
(uniforms colorimetryTransform, destinationNamedTransferFunction,
destinationTransferFunctionParams, destinationToLMS/lmsToDestination,
destinationReferenceLuminance, maxDestinationLuminance,
maxTonemappingLuminance, primaryBrightness, modulation), each 40 fpow in
NIR -> ~160 FEXP.f32 + 164 FLOGD.f32. The other 14 (blur, contrast,
gradients, copies) have none. Matches gpufill: a per-pixel colour transform
costs 4x on this GPU (9.99 vs 2.38 ms for 4 full-screen layers).

## Colour power preference and TE (2026-11-26, tr2)

- KWin "prefer efficiency and performance" (set by the user in System
  Settings): CTM / GAMMA_LUT stay empty, CCORR identity (0x800 = unity in
  Q2.11, matches mainline mt8192 matrix_bits 11 and the vendor's MT6873 <<1),
  GAMMA/AAL relay; KWin fragment work unchanged (1430 ms / 55 jobs > 5 ms in
  6 toggles). No hardware offload because KWin's pipeline for this sRGB
  output is an identity; its colour shader stays.
- Gamma LUT format note: mainline mt8192 uses mt8183 data (512 entries,
  10 bit, lut_diff); the vendor DRM path writes absolute entries, the
  vendor PQ path compares entries 0 and 510 (consistent with diff mode).
  Untested with values. mtk_crtc_atomic_flush writes CTM/gamma before the
  command-mode idle wait (a colour change can hit the frame in flight).
- **No TE synchronisation.** Menu frames came 22.1 / 23.8 ms apart: not a
  multiple of any refresh. The panel gets set_tear_on (0x35 VBLANK) and the
  DSI has EXT_TE_EN (TXRX_CTRL 0x1023C), but the vendor syncs frames by GCE
  `cmdq_pkt_wfe(EVENT_TE)` ("disp_wait_dsi0_te") before each trigger
  (mtk_drm_crtc.c trigger loop); our trigger fires at commit time. So the
  15.87 ms "TE" period measured earlier was the back-to-back transfer time
  (15.86 ms), not the panel refresh, and the 63.00 Hz mode (HFP 21) rests on
  that misreading. Vendor vrefresh: 60.

## TE on the SH8802B: follows our frames (correction, 2026-11-26)

- Tried TE sync (mtk_dsi: wait for EXT_TE_RDY before DSI_START, as the
  vendor GCE wait): every wait hit its 40 ms timeout (greeter frames 15.9 +
  40 = 56 ms apart). Removed again (mtk_dsi.c back to #26).
- `tools/frame-pacing/tetime.c` (clears DSI_INTSTA bit 4, polls 0.5 ms):
  idle panel: one TE edge per **500 ms** (2 Hz self-refresh); frames
  flowing back to back: TE every 15.5-16.6 ms; frames every ~40 ms (slow
  pointer, `ftslow.py`): TE intervals = frame intervals one for one (42 /
  35.9 / 42 ... vs 42.4 / 35.1 / 42.3 ...). The panel refreshes when a frame
  arrives and signals TE for that refresh; there is no free-running refresh
  to wait for.
- So the earlier "no TE sync" concern does not apply to this panel: the
  15.87 ms period is the transfer-limited refresh (63 Hz) and the #26 mode
  (63.00 Hz) stands. Menu intervals of 22-24 ms come from KWin's per-frame
  GPU cost (colour-management shader), not from missing TE.

## Why KWin's colour shader is so expensive here (KWin 6.3.6 / 6.8.3 source, Mesa 26.1.6 source)

**KWin**: every window goes through TransformColorspace because the
pipeline is never an identity. Client default `ColorDescription::sRGB` =
gamma22 with min 0.2 / max 80 nits (`defaultMinLuminanceFor`,
`defaultMaxLuminanceFor`); the SDR output (profile source sRGB) = gamma22
with min 0.01 (`minSdrLuminance`, deliberate) / max 200 nits.
`TransferFunction::operator==` compares those luminances, so
`addInverseTransferFunction` does not cancel decode against encode
(scene/itemrenderer_opengl.cpp: `ColorPipeline::create(node, target)` ->
`!isIdentity()` -> TransformColorspace). Same in KWin 6.8.3. The output
shadow pass (drm_egl_layer_surface.cpp) is off here (gamma22 output, no
channel factors, no ICC).

**Mesa (panfrost)**: KWin's shader picks decode/encode by uniforms
(sourceNamedTransferFunction / destinationNamedTransferFunction; gamma22 =
3). In the compiled NIR (docs/kwin-fs1-tr2.txt) the gamma22 decode block b7
computes both PQ (pow 1/m2, pow 1/m1) and gamma22 (pow 2.2) for 3 channels,
then selects: Bifrost/Valhall `nir_opt_peephole_select` runs with
`.limit = 64, .expensive_alu_ok = true` (bifrost_nir.c; also midgard, panvk),
flattening a uniform branch full of fpow. Decode + encode = 18 fpow per
pixel where the gamma22 path needs 6. NIR's `expensive_alu_ok` covers
fpow/fexp2/flog2/frcp/frsq/fsin/fcos/fdiv/idiv.

gpufill (748 MHz, 1080x2340, 4 full-screen layers): plain 2.37 ms; gamma22
path only 8.43 ms; KWin-style uniform-selected PQ/gamma22 (as compiled now)
**21.91 ms**. The flattening alone is 2.6x, and 21.9 ms matches the 13-25 ms
KWin fragment jobs per menu frame.

Fix candidates: Mesa panfrost `expensive_alu_ok = false` in the Bifrost
peephole-select options (keeps branches with transcendentals; upstreamable,
needs a shader-db / benchmark check), and upstream KWin: SDR sRGB clients on
an SDR gamma22 output differ only in black level (0.2 vs 0.01 nits), so a
cheaper path or treating it as identity would avoid the shader entirely.

## Patched Mesa on the device (2026-11-26, status)

- gemini-debian 6a3bdb9: Mesa 26.1.6-1~bpo13+1+astro1 (panfrost Bifrost
  peephole-select `expensive_alu_ok = false`), 8 packages installed on the
  Astro; deps as Debian's backports build. Stock debs unpacked in
  ~/mesa-stock for side-by-side gpufill runs only.
- gpufill, 4 full-screen layers, 748 MHz, stock -> patched: KWin 6.3.6
  `colormanagement.glsl` verbatim 27.71 -> 12.42 ms; KWin-style imitation
  22.05 -> 9.46 ms; plain/dmabuf/partial unchanged. (Mesa's GL linker also
  flattens with limit 8, expensive_alu_ok = true; not the dominant part.)
- KWin menu trace on patched Mesa: unchanged (fragment jobs > 5 ms: 42 vs
  39, max 24.2 ms, same histogram). Open: either KWin's live shaders differ
  from the verbatim test, or the 13-25 ms per-frame jobs are dominated by
  something other than the colour shader. Not pursued further (user).

## Root cause found (2026-11-29): display memory priority starved the GPU

Symptom: start menu (blur on) at half rate, 31.9 ms per frame (2 refreshes in
46-51 of ~75 intervals); the Cosmo at 16.7 ms. Fixed: 15.9 ms per frame, 96 of
108 intervals one refresh, p90 16.0 ms (KWin perf log, 8 toggles). User: "super
smooth"; Firefox video visibly smoother.

**Cause.** RDMA0 raises its request priority at the memory controller
(pre-ultra, ultra, urgent) while its FIFO fill is below thresholds in
DISP_RDMA_MEM_GMC_SETTING_0/1/3. Mainline programs them only in RDMA memory
mode; in direct link (OVL -> RDMA0 -> DSI, our path) the bootloader's values
stay. LK on the Astro leaves values for the vendor kernel's 2240-unit FIFO
(16-byte units: pre-ultra 888/923, ultra 817/888, urgent 390/426) while mainline
MT8192 sets the FIFO to 5 KiB = 320 units. The fill can never reach them, so the
display held ultra/urgent priority through every 15.9 ms frame transfer and
GPU memory traffic waited behind it. The Cosmo's LK leaves 64/96, 32/64,
urgent off (inside the same 320-unit FIFO): no problem there.

**Fix** (kernel/delta/drivers/gpu/drm/mediatek/mtk_disp_rdma.c,
mtk_disp_rdma_set_gmc, mediatek-drm module d816d169...): thresholds as fixed
fractions of the configured FIFO, written in every mode: pre-ultra 30/40 %,
ultra 20/30 %, urgent 10/15 % (MT8192 data, has_urgent; new
"mediatek,mt8192-disp-rdma" match). 320 units -> 96/128, 64/96, 32/48. No RDMA
underflow seen.

**How it was found** (tools in the session scratchpad, to be moved into
tools/frame-pacing/):
- KWin commit-thread strace: frames missed the deadline because KWin's own
  render fence was not signalled ~25 ms after render start ("poll fence not
  ready"); KWin's GL timestamp render times (3 ms) are wrong on panfrost.
- panfrost job_trace (debug ring in our v7.4-rc5 panfrost module, debugfs
  dri/1/job_trace): kernel hand-off is not the cost (scheduler ~10 us, IRQ
  thread ~9 us); KWin's ~23 fragment jobs per frame took 7 ms on some frames
  and 15-45 ms on others with the same job sequence, at 748 MHz.
- Mesa PAN_BATCHLOG test build (ref/mesa, experiment KWin only): the slow
  jobs are full-screen 1080x2340 passes, e.g. a 1-draw wallpaper copy
  (trivial texture shader) at 0.3 ms or ~15.2 ms, and 0-draw flushes up to
  16.5 ms.
- Slow jobs overlapped a panel frame transfer 98 % of their run time,
  normal jobs 26 %. Test write of the three registers -> full rate.

Ruled out on the way: GPU clock (pinned 748 MHz: same), panfrost 6.19 vs 7.4,
kernel job scheduling, blur shader cost (blur passes 0.02-0.5 ms each),
plasmashell.

Also from this session (stay in): mtk_crtc.c `cmd_grid` (command-mode frames
start on a fixed refresh grid, so KWin's grid does not move by its safety
margin and queued frames are not held a refresh), commit-tail fix (no 1 s
vblank timeout at boot), panfrost v7.4-rc5 module (build/panfrost-v7.4-rc5,
6.18 compat header, transparent-hugepage mount off).
