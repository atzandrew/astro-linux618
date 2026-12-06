# PanVK on Valhall v9 (Mali-G57) over panfrost

Goal: a Vulkan driver for the Astro's Mali-G57 MC4 under mainline panfrost.
Upstream Mesa builds no PanVK for arch 9 (`src/panfrost/vulkan/meson.build`
skips it; `panvk_physical_device.c` refuses it). Current upstream GL stays
as it is; this runs side by side through `VK_ICD_FILENAMES`.

## Starting point

[Noysz/panvk-g99-jm](https://github.com/Noysz/panvk-g99-jm) ("FourFectVK"):
45 patches over Mesa 26.3.0-devel `feeadb5f55f4ba14a5c5ddc84ba20177e419cffb`,
target Mali-G57 MC2 on Android **kbase**. Rebuilt with their
`tools/prepare_source.py` (reviewed first: shallow fetch from
gitlab.freedesktop.org + `git apply` of hash-checked patches, hooks off).
Result tree `87622157bda2463dc19cb09becbc067945f2da46` (matches their manifest).

Local trees (not in this repo):

- `~/Build/panvk-v9/panvk-g99-jm` — their patch repo (commit 8dac76f).
- `~/Build/panvk-v9/mesa-fourfectvk` — Mesa, branch `fourfectvk` = one
  baseline commit (b105e70) with the 45 patches; our port goes on top as
  separate commits, exported here as `patches/` when they work.

## What carries over, what does not (read 2026-12-02)

- Carries over: the v9 draw/compute/descriptor work in the shared `jm/`
  files and `panvk_vX_shader.c`; panfrost kmod backend still present
  (`lib/kmod/panfrost_kmod.c`); v9 accepted by device probing without
  `PAN_I_WANT_A_BROKEN_VULKAN_DRIVER`. kbase-only code elsewhere (device
  memory, sparse stub queues, WSI) is keyed on `kbase_node_path`, empty on a
  DRM device.
- Does not: `jm/panvk_vX_gpu_queue.c` is kbase-only (2411 lines: atoms,
  `KBASE_IOCTL_JOB_SUBMIT`, chaining, overlap). Upstream's is 408 lines on
  `DRM_IOCTL_PANFROST_SUBMIT` + syncobjs. Port = restore the panfrost queue,
  keep the v9 batch re-issue resets (vertex job VA, tiler), leave chaining
  and overlap out.

## Build (Hydra, arm64, debian:trixie container)

Vulkan only, panfrost kmod only, prefix `/var/tmp/panvk-v9`, plain meson
build of our git tree (not a Debian package). Separate from gemini-debian's
`bin/build-mesa-astro.sh`, which is unchanged and stays the normal Mesa build.

| File | Runs on | What |
|---|---|---|
| `sync-to-hydra.sh` | LivingWall | rsync the Mesa tree + these scripts to Hydra `~/Build/panvk-v9/` (LAN, 192.168.0.218) |
| `dxvk/setup-wine-dxvk.sh` | Astro | Wine + DXVK + 64-bit prefix under `/var/tmp` (`WINE_VER=10.0`) |
| `dxvk/d3d11-run.sh` | Astro | one guarded Wine/DXVK run (cap, panel off, ledger line) |
| `bench/heaven-virtual.sh` | Astro | Heaven (Zink) benchmark in a private headless KWin, no panel or session needed |
| `bench/prof/` | Astro/any | profiling tools of the night (see its README) |
| `dxvk/heaven-dx11-run.sh` | Astro | one guarded Heaven DX11 Phoronix run (WoW64 Wine), FPS into the ledger |
| `dxvk/d3d11-tri.cpp` | LivingWall | self-checking D3D11 triangle; `x86_64-w64-mingw32-g++`, build line in the file |
| `build.sh` | Hydra | builds the `panvk-v9-build` image once (`Containerfile`), then the build; `clean` arg, `JOBS=` (default 4) |
| `Containerfile` | Hydra | debian:trixie + Mesa build-deps (source from trixie-backports, libraries from trixie, as gemini-debian) |
| `build-in-container.sh` | container | meson setup (first run), `ninja -k 0` (all errors in one log), install to `out/stage` |

Other tooling in this folder:

| Path | What |
|---|---|
| `patches/` | our 16 Mesa commits as `git am` patches (+ README to rebuild the tree), and the temporary Heaven debug hooks |
| `cts/build-cts.sh`, `run-cts.sh`, `compare.py` | Vulkan CTS 1.4.7.1 + deqp-runner on Hydra; run a case list on the Astro; compare per case with FourFectVK's results |
| `cts/triage.sh`, `qpa-images.py` | rerun one case per failure group with images/logs; extract PNGs from `.qpa` |
| `bench/build-vkpeak.sh` | vkpeak (compute throughput) |
| `bench/heaven-run.sh` | one guarded Heaven launch (waits for world load, screenshot timeouts, hard cap, panel off on exit, appends to the ledger) |
| `bench/black-rects.py`, `png-black.py` | detect black rectangles in screenshots (Pillow / stdlib-only) |
| `bench/build-gfxr.sh`, `skiptest.sh`, `draw-bisect.sh` | GFXReconstruct build; headless replay of the Heaven capture with skipped draws; draw bisect |
| `bench/run-ledger.tsv` | every Heaven/CTS/replay launch on the Astro (copy of `/var/tmp/run-ledger.tsv`) |

Outputs on Hydra: `~/Build/panvk-v9/out/build.log`,
`~/Build/panvk-v9/out/stage/var/tmp/panvk-v9/`; incremental build dir
`~/Build/panvk-v9/build/`.

## On the Astro

Driver in `/var/tmp/panvk-v9` (assertions on, the development build) and
`/var/tmp/panvk-v9-ndebug` (`VARIANT=ndebug`); t70 in `/var/tmp/panvk-t70`.
Every run needs `PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1` (v9 is gated like
upstream's experimental archs) and normally
`VK_ICD_FILENAMES=/var/tmp/panvk-<variant>/share/vulkan/icd.d/panfrost_icd.aarch64.json`.
Mesa +astro5 (GL, held) untouched.

**System changes on the Astro (2026-12-03, user approved):**
- `apt install box64 dolphin-emu` (Debian 0.3.4 / 2503; 19 packages, no
  upgrades, Mesa holds intact).
- `/usr/local/share/vulkan/icd.d/panvk-v9-test.json` (copy of the
  `/var/tmp/panvk-v9` manifest). Needed under Box64: there the Vulkan loader
  ignores `VK_ICD_FILENAMES` and `~/.local/share` (secure-getenv mode, cause
  not confirmed), so Zink found no device. Harmless for everything else: our
  driver hides the G57 unless `PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1` is set.
  Remove = delete the file.
- `/usr/local/share/vulkan/explicit_layer.d/gfxr-test.json`: GFXReconstruct
  capture layer (built in `/var/tmp/gfxr`), explicit, so only loaded when an
  app asks for `VK_LAYER_LUNARG_gfxreconstruct`. Same Box64 loader reason.
  Remove = delete the file.
- Wine 10.0 (Kron4ek x86-64 build, i386 parts moved aside) in
  `/var/tmp/wine-10.0-amd64`, DXVK 3.2 in `/var/tmp/dxvk-3.2`, 64-bit prefix
  `/var/tmp/wineprefix-dxvk` (`dxvk/setup-wine-dxvk.sh`). Nothing installed
  system-wide.

Removal of everything else = delete `/var/tmp/panvk-*`, `/var/tmp/cts`,
`/var/tmp/heaven*`, `/var/tmp/bench`, `/var/tmp/gfxr*`, `/var/tmp/hab-*`,
`/var/tmp/skiptest`, `/var/tmp/run-ledger.tsv`, `/var/tmp/wine-*`,
`/var/tmp/dxvk*`, `/var/tmp/wineprefix-dxvk`, `/var/tmp/d3d11-*`,
`/var/tmp/setup-wine-dxvk.sh`.

## Mesa tree changes (on top of b105e70; exported as `patches/`)

Private local work, never submitted to Mesa, so Mesa's in-tree AGENTS.md
contribution rules don't apply (user, 2026-12-02); `src/asahi` stays
untouched anyway.

1. **`src/panfrost/clc/pan_compile.c`: `widen_temp_derefs()`** before both
   `nir_lower_explicit_io(..., 62bit_generic)` calls in the variant loop.
   Cause (gdb, 2026-12-02): `nir_precompiled_build_variant()` builds each
   kernel as `MESA_SHADER_COMPUTE`, and `nir_get_ptr_bitsize()` is 32 for
   anything but `MESA_SHADER_KERNEL`. The inlined library code has 64-bit
   derefs, but variables created later in the variant (here
   `nir_split_struct_vars` on the D3D11 tessellator's
   `TESS_FACTOR_CONTEXT outsideTessFactorCtx[TRI_EDGES]` ->
   `outsideTessFactorCtx_field3`) get 32-bit ones, and the 62-bit generic
   lowering asserts (`nir_build_addr_iadd: addr->bit_size == 64`). The pass
   widens non-cast function/shader-temp derefs to 64 bits and their array
   indices with `u2u64`; NIR validation (per pass, debug build) passes.
   Upstream's own libpan kernels never keep a dynamically indexed local
   array, so they never hit it; FourFectVK's `tessellation.cl` (libpoly
   tessellator) does, and FourFectVK builds with `-Db_ndebug=true`, which
   hides the assertion (their known tessellation failures may be this).
   Not LLVM: LLVM 19 and 21 fail identically.
2. **`src/panfrost/libpan/tessellation.cl`**: `panlib_prefix_sum_tess` uses
   FourFectVK's single-thread scan for `PAN_ARCH <= 9` (was `== 9`). The
   generic version (1024 threads, scan assuming 32-wide subgroups) fails the
   Bifrost packer on v6/v7 (`bi_pack_clause: !(quirks & BIFROST_LIMITED_CLPER)`)
   and its assumptions hold on no JM GPU (Bifrost warps 4/8, G57 16). Their
   comment above the block still says v9 only.

3. **JM queue split by kernel driver.** FourFectVK's kbase-only
   `jm/panvk_vX_gpu_queue.c` moved unchanged to
   `jm/panvk_vX_gpu_queue_kbase.c` (built only when `panfrost-kmds` has
   `kbase`; entry points renamed `kbase_*`, declared in `jm/panvk_queue.h`
   under `HAVE_PAN_KMOD_KBASE`). New `jm/panvk_vX_gpu_queue.c` = upstream's
   panfrost queue (`DRM_IOCTL_PANFROST_SUBMIT` per job chain, syncobjs for
   waits/signals/events, same BO list as FourFectVK) plus, for v9, the
   re-issue reset of each MALLOC_VERTEX_JOB's `Draw.Vertex array` (written by
   the hardware in MallocVertexShader mode; reset to Packet=1, rest 0).
   Each entry point hands over to the kbase one when the physical device has
   a `kbase_node_path`, like `jm/panvk_vX_event.c` already does. Ioctl
   failures mark the device lost instead of `assert`. Queue global
   priorities are accepted and ignored (no JM contexts used yet).
4. **Build**: `-Dpanfrost-kmds=panfrost,panthor`: PanVK's v10+ CSF code
   links against the panthor kmod; harmless on the Astro (runtime picks
   panfrost).

Result: every arch's libpan helpers (v6-v14) build with assertions on. The
LLVM 21 toolchain in the Containerfile turned out not to be the fix; whether
to go back to trixie's LLVM 19 (no translator built from source) is open.

## Log

- 2026-12-02: source prepared and reviewed (above). Next: first build on
  Hydra, compile errors in the JM queue = the port list.
- 2026-12-02: builds 1-2 stopped in libpan helper compiles (all archs);
  fixed in pan_compile.c + tessellation.cl (above). Build 5: only
  `jm/panvk_vX_gpu_queue.c` fails (63 errors, v6/v7/v9: kbase-only symbols),
  i.e. the port proper.
- 2026-12-02: queue split built (b0723b0). Two more fixes for the Astro
  (uncommitted): DRM probe path accepts v9 behind
  `PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1` (FourFectVK enabled it only in
  `panvk_physical_device_init_kbase`); tiler heap gets `NO_MMAP` back on
  panfrost (FourFectVK dropped it for a CPU heap dump marked temporary;
  panfrost returns EINVAL for MMAP_BO on heap BOs).
- 2026-12-02: **first run on the Astro** (kernel 6.18.58-astro-di1, Plasma
  session, deployed from Hydra to `/var/tmp/panvk-v9`, run as
  `PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1 VK_ICD_FILENAMES=.../panfrost_icd.aarch64.json`):
  `vulkaninfo --summary` = Mali-G57 MC4, Vulkan 1.3.363, panvk;
  `vkcube --wsi wayland` 300 frames 5.12 s, 600 frames 10.07 s (~60 fps,
  vsync), 0 kernel GPU faults, cube seen on the panel (user).
- 2026-12-02: comparison, t70-pro-multi-os/mesa `panvk-v9` (f68fa3c, Mesa
  27.0.0-devel, built with `VARIANT=t70`, `/var/tmp/panvk-t70`): vulkaninfo
  fine (1.3.368), vkcube 300 frames but 295 `js fault, js=1,
  DATA_INVALID_FAULT` (vertex/tiler job, bad descriptor) in the kernel log.
  Untested on hardware by its author (drm-shim only).

- 2026-12-02: **CTS** (`cts/`: VK-GL-CTS vulkan-cts-1.4.7.1 deqp-vk +
  deqp-runner 0.24.0, built on Hydra, run on the Astro with 4 jobs).
  FourFectVK's 5,658-case list (`evidence/validation/api-2026-10-26/cts`),
  compared per case with their kbase G57 MC2 results (`cts/compare.py`):
  - assertions on (dev build): 2,268 Pass / 1,888 Skip / 1,438 Crash /
    63 Fail. Every crash was an assertion FourFectVK's release builds compile
    out (divergence analysis, mediump IO, LOAD_ATTR stage, TES variant,
    compact GS inputs); fixed in Mesa a314705..b8ad81c.
  - assertions off (`VARIANT=ndebug`, same source as their builds):
    **3,707 Pass / 1,888 Skip / 63 Fail / 0 Crash, 215 s** (theirs 3,754 /
    1,890 / 14, 937 s). All 14 of their fails pass here. Pass->Fail: 62
    `transform_feedback.simple` (`winding_*` for strip/fan/adjacency, which
    go through `panlib_xfb_expand`; `resume_*`, from CTS's June 2026
    "resubmitting cmd buf with xfb" tests; `maintenance5`) and
    `tessellation.misc_draw.tess_factor_barrier_bug`. XFB jobs are chained
    with JM barriers (checked), CTS winding tests unchanged since early 2026:
    cause open, needs a failing case's images.
- 2026-12-03: **Unigine Heaven 4.0** (x86-64 Linux) runs via Box64 -> Zink ->
  PanVK: Heaven needs GL 3.2, panfrost GL is 3.1 (`GLXBadFBConfig`), Zink on
  PanVK gives 3.2 with geometry shaders and tessellation. Phoronix mode
  (`-extern_define PHORONIX,...`), 1280x720 windowed, Medium, tessellation
  off: **10.88 FPS** (2,845 frames / 261.6 s), 0 GPU faults. Mostly correct
  picture (screenshots), but some frames show a black axis-aligned
  rectangle (user also saw black effects). No Zink missing-feature
  warnings. Scissored clears pass in CTS (4,560 sampled
  `api.image_clearing` cases), cause open.
- 2026-12-03: clear/scissor CTS (5,335 cases): after fixes, 24 real
  failures `pipeline.*.extended_dynamic_state.*.2_scissors_switch_clean`:
  2 viewports selected by a geometry shader writing `gl_ViewportIndex`,
  scissors swapped so nothing should draw; we draw. Path: libpoly GS +
  FourFectVK's per-viewport replay (`lower_gs_viewport_writes`, jm draw
  `vp_count` loop).

- 2026-12-03 02:19: **1-in-20 sample of the Vulkan mustpass**
  (`mustpass/main/vk-default`, 84,672 of 1,693,423 cases, 75 min, assertion
  build b8ad81c): **26,299 Pass / 58,293 Skip / 41 Fail / 28 Crash /
  10 Timeout / 1 Warn**, i.e. 99.7% of the cases the driver supports pass.
  Clusters: 23 `glsl.texture_functions.*offset*.mirrored_repeat` = **Arm
  waiver 4936** (CTS waivers.xml; upstream `src/panfrost/ci/panvk-skips.txt`
  skips them for all PanVK GPUs), not a bug; 13 XFB winding/resume; 12
  clipping + 14 compact-IO asserts (stage changes, partly fixed); 11
  dynamic-rendering/depth-stencil-resolve crashes (4 = stencil plane of a
  non-stencil format in `panvk_vX_cmd_draw.c:594`, upstream code); 6
  multiview crashes (fixed: f62fb01); 7 `spirv_assembly.constant_data`
  timeouts (slow compiles in the assertion build?); 3 `wsi.wayland`
  timeouts = artifact of the panel being off (no frame callbacks).
  Rerun of the 77 non-WSI problems on f62fb01: 9 more pass, 3 XFB now flaky.
- 2026-12-03: **compute was running on one shader core.** The v9 JM
  `COMPUTE_JOB` payload left `task_axis`/`task_increment` at 0, so a dispatch
  was one task on one core (gallium's GL JM compute has the same Z/1 split,
  `pan_jm.c`; Brunux found it on MT8192). 25325ce uses the CSF heuristic.
  vkpeak (`bench/build-vkpeak.sh`), 748 MHz pinned, off/on/off:
  fp32 57.3 -> **180.5 GFLOPS** (~94% of the ~191 peak), fp32 vec4 46.5 ->
  177.2, int32 21 -> 48 GIOPS, int8 dot 271 -> **721 GIOPS**, d2d copy
  unchanged. CTS compute/subgroups/atomic_operations 1-in-5 (23,443 cases):
  identical results, run time 257 -> 97 s. Default on;
  `PANVK_JM_TASK_SPLIT=0` disables. vkpeak's int64 test hits panfrost's job
  timeout (64-bit integer emulation; ~12 "gpu sched timeout" per run, both
  modes); the fp32/int32/int8 figures are unaffected (timestamps checked).
  No fp16 in vkpeak: `shaderFloat16` is not exposed on v9 (Brunux enables
  it).
- 2026-12-03: `cts/triage.sh` + `cts/qpa-images.py` (group failures, rerun a
  representative with images, extract PNGs and kernel messages per group),
  deployed in `/var/tmp/cts/bin`, not yet run on the open groups.

- 2026-12-03 (last run): FourFectVK's list on the **assertion build** at
  f62fb01: **3,565 Pass / 1,888 Skip / 140 Crash / 64 Fail** (first run of
  the night: 2,268 / 1,438 Crash / 63). All 140 crashes are one assert
  (`nir_validate` compact IO) in `clipping.user_defined.*` with tess/geom;
  326 s, 2 GPU messages. Assertions off it is 3,707 Pass / 0 Crash (above).

- 2026-12-03 07:30: **XFB triage** (`cts/triage.sh` on one case per failing
  family + passing list controls). Winding cases captured all zeros; a
  `PANVK_DEBUG=trace,sync` run showed only the `xfb_begin` job submitted (no
  XFB vertex job, no expand; the passing list case has 3 jobs). Cause: the
  XFB variant's `xfb_stride[]` was not serialized, so shaders from the disk
  shader cache had zero strides, the strip/fan/adjacency scratch was sized 0,
  the zero-sized allocation returned nothing without an error and
  `launch_xfb_v9` dropped the whole draw. Confirmed: the same cases pass with
  `MESA_SHADER_CACHE_DISABLE=true`. Fixed in Mesa 09693f4 (serialize the
  strides; no capture -> draw without XFB). The GS-based XFB crashes
  (`lines_or_triangles_*`, `multistreams_*`) were `xfb_info` left on libpoly's
  compute parts; fixed in 317149e. **All 570 XFB cases of FourFectVK's list:
  433 Pass / 137 Skip / 0 Fail / 0 Crash, cold and warm cache.**
  Lesson: CTS runs share `~/.cache/mesa_shader_cache`, so cache-dependent
  bugs show up as "flaky" or as differences from other people's results;
  test with the cache both cold and warm.

- 2026-12-03 07:45: **scissor triage.** The 24
  `extended_dynamic_state.*.2_scissors_switch_clean` failures (cache-
  independent) drew a single 1-px column at x = 32 (images via
  `cts/qpa-images.py`, which now also reads `CompressionMode="PNG"`). The
  inclusive scissor maximum turned an empty viewport/scissor intersection
  into a one-pixel one; fixed in Mesa (empty = min 1 / max 0, as gallium).
  Clear/scissor list 3,155 Pass / 0 Fail / 0 Crash. FourFectVK's list,
  assertion build: **3,641 Pass / 1 Fail / 128 Crash** (the 1 Fail is
  `tessellation.misc_draw.tess_factor_barrier_bug`; the 128 crashes are the
  one remaining compact-IO assertion in `clipping.user_defined.*`).

- 2026-12-03 08:00-09:30: **Heaven black rectangles, investigation.**
  First 16 launches flipped switches (AFBC, CRC, cache, sync, Zink
  noreorder/norp/nogeneral): all still showed rectangles, cause unknown
  (lesson: capture first). Then capture/replay (`bench/build-gfxr.sh`,
  GFXReconstruct 1.0.4): one capture launch with
  `PANVK_NO_HOST_IMAGE_COPY=1` (GFXR 1.0.4 records `pHostPointer` but not
  its data, so host-image-copy captures crash on replay; Mesa 026afdb) ->
  `/var/tmp/gfxr-cap/heaven.gfxr`, 244 frames. Headless replay on PanVK:
  black rectangles in 63 of 244 frames, deterministic. Replay on lavapipe:
  frames 164-170 and 182 clean -> **PanVK bug**, not Zink/Box64/Heaven.
  Frame 182 (`gfxrecon-convert` JSON): deferred renderer, 49 dynamic-rendering
  passes, all with full-size render areas; lighting passes use no partial
  scissors. Rectangle edges are at multiples of 16 px (+-2 px post blur):
  **whole 16x16 tiles**. Draw-skip bisect over frame 182 (debug hooks,
  `bench/draw-bisect.sh`): no single draw removes them (skipping the 30
  light volumes changes nothing); the black is already there after the
  first half of the frame. Forcing colour preload ALWAYS
  (`PANVK_PRELOAD_ALWAYS`, `patches/debug-hooks-heaven.diff`) changed
  nothing, i.e. probably no colour preload is emitted at all for the
  affected pass. Next: log per render pass the load ops vs the preload
  decisions (`cmd_get_frame_shaders`, `pan_fb_load_shader_key_fill`) in a
  replay of frame 182 and compare with the capture's 49 passes.
  Run count and timing: `bench/run-ledger.tsv`.

- 2026-12-03 21:00: **DXVK step 1, plumbing.** Box64 0.3.4 + Wine + DXVK 3.2
  (`dxvk/`). Wine 11.23 aborts at start under this Box64
  (`virtual.c: set_mem_area_state: Assertion !(size & granularity_mask)`;
  Wine >= 10.5 aligns to the host page size, which emulators of this age
  trip over), so Wine 10.0. Box64 cannot run Wine's 32-bit ELF loader, so
  the prefix is pure win64 (32-bit games need Box86/WoW64 later). DXVK 3.2
  then skips the G57: `textureCompressionBC` is a **required** feature and
  this G57's TEXTURE_FEATURES_0 (0xf7fe03fe, read via
  DRM_PANFROST_PARAM_TEXTURE_FEATURES0) has BC1-BC3 but not BC4-BC7
  (ETC2 and ASTC LDR/HDR complete), and Vulkan's feature means all of
  BC1-BC7. With
  `PANVK_FAKE_BC=1` (debug flag, Mesa patch 0017) DXVK starts:
  `dxvk/d3d11-tri.exe` (own test, no BC, runtime-compiled HLSL) at
  D3D_FEATURE_LEVEL_11_0, immediate present, 300 frames 225 fps, read-back
  pixels correct (PASS). 2 device runs (`dxvk-tri1` failed on BC, `dxvk-tri2`
  ok). DXVK lists the G57 twice (two manifests reach the loader); harmless.
- 2026-12-03 21:15: **BC1-BC7 emulation** (Mesa a2a3c3e, patch 0018): port
  of zenithblue-oss csf-v11/022+039+040+108 and jm-v9/031 (compute decode
  into a decoded plane; emulates all BC while any BC format is non-native,
  so BC1-BC3 are emulated too for now). Most hunks applied with offsets;
  fixed by hand: the vX feature line, the debug option they placed after the
  list terminator under fuzz, no DRM modifiers for emulated BC.
  `bench/bc-test.sh` (their `tests/dxvk/vulkan/bc`): 16/16 formats pass on
  device (raw/copy/blit) and against the reference decoders (BC1-3 within
  1 LSB, BC4/5 ~1e-3, BC6H and BC7 UNORM exact, BC7 SRGB 0.35 LSB).
  DXVK 3.2 accepts the G57 without `PANVK_FAKE_BC` (`dxvk-tri3` PASS).
  CTS, every BC case outside copy_and_blit plus 1 in 20 of those (9549):
  1905 pass, 7642 not supported, **2 fail**, 0 crash. Both fails are
  `image.host_image_copy.query.optimal.bc*`: emulated BC is sampleable but
  has no HOST_IMAGE_TRANSFER (all 16 BC formats would fail it; harmless for
  DXVK).
- 2026-12-03 21:30: **Heaven 4.0 DX11** (Windows build is 32-bit only:
  innoextract of `Unigine_Heaven-4.0.exe` into `/var/tmp/heaven-win`; Wine
  10.0 WoW64 build `/var/tmp/wine-10.0-amd64-wow64`, prefix
  `/var/tmp/wineprefix-wow64`, DXVK 3.2 x32; 32-bit `d3d11-tri` PASS first).
  `dxvk/heaven-dx11-run.sh`, same settings as the Zink run (Phoronix mode,
  1280x720 windowed, Medium, tessellation off): **8.59 FPS** (2,251 frames /
  261.9 s) vs Zink 10.88; one run, cold DXVK pipeline cache, 0 GPU faults.
  **Same black rectangles** as under Zink (user watched; screenshot t120):
  independent of the GL->VK layer, consistent with the capture finding
  (PanVK tile load/store). Native panfrost GL cannot run Heaven (GL 3.1).
- 2026-12-03 22:00: **Heaven black rectangles: root cause narrowed**
  (`patches/debug-hooks-fblog-dump.diff`, temporary, not in the tree's
  commits: `PANVK_FB_LOG=<file>` logs every render pass and fragment batch,
  `PANVK_DUMP_DRAWS=lo-hi` dumps each stored colour target after its
  fragment job, untiled, to `/var/tmp/fbdump`; needs `PANVK_DEBUG=no_afbc`).
  Replays of the capture on the BC-emulation build need
  `PANVK_DEBUG=no_bc_emul`: the capture has BC1-BC3 images (Zink used them
  natively at capture time), emulated BC images have another size, GFXR
  binds at the captured offsets -> ~3-4k GPU faults and a garbage frame.
  With it: 17 s, 0 faults, black box as before (0.94).
  Frame 182 = 50 render passes; G-buffer and lighting passes are split into
  5 and 8 batches by the tiler-heap budget, but turning that off
  (`PANVK_TILER_BATCH_BUDGET=0`, 0 continuation batches) keeps the black:
  not the split. Dumps (42 targets): lighting buffer clean; **Inf appears in
  pass 48** (1 draw, 1280x360 RGBA16F, 3 isolated pixels, R channel = inf
  where neighbours have R~0.55, G~6e-4), spreads to NaN in the following
  passes (68-132 px in the 1280x720 HDR buffer, up to 18,963 px in the
  half-res blur chain), the 1x1 luminance becomes Inf and the bloom chain
  all 0/Inf. The final composite samples the NaN low-res texels: the
  "16x16 tiles" are upscaled low-res texels, not GPU tiles. **Cause: one
  fragment shader (pass 48) computes Inf where lavapipe does not.** Next:
  extract that draw's fragment shader (`gfxrecon-convert`/`-extract`),
  compare our compile with lavapipe's (precision: fp16 lowering, rcp/rsq).
- 2026-12-03 22:25: **Heaven black rectangles FIXED** (Mesa 38ee9d6, patch
  0019). Pass 48 is pipeline 8307 (frame 182 via `gfxrecon-convert --format
  jsonl --include-binaries --file-per-frame`), fragment module 8306: a
  depth-aware blur, R = sum(w_i*v_i)/sum(w_i) if sum > 0 else 1, weights
  exp2(-(dz*k)^2), FPFastMathDefault 0x7000F (AllowRecip), no denorm mode.
  At depth edges all weights underflow to subnormals; PanVK ran shaders
  without a denorm mode in PRESERVE_SUBNORMALS, so "sum > 0" passed while
  a*rcp(sum) overflowed -> Inf/NaN (lavapipe flushes: 1.0). Fix: on v9+,
  FP32 subnormals are flushed (DX11 mode) unless the shader requests
  preserve (`pan_shader_update_info`, `bi_compile_variant_nir`).
  Replay: frames 164-170 and 182 0 black pixels, 49 fp16 targets of frame
  182 without Inf/NaN, 0 faults. CTS float_controls/denorm/div subset
  (13,932): 4,182 pass, 9,750 not supported, 0 fail, 0 crash. Live:
  **Zink 10.72 FPS** (was 10.88), **DXVK 8.69 FPS** (was 8.59), no black
  boxes (screenshots; user watched), bloom/exposure correct, 0 faults.
  Debug hooks removed from the tree (kept as
  `patches/debug-hooks-fblog-dump.diff`); Astro runs clean git-38ee9d6.
- 2026-12-03 22:30: **BC1-BC3 native, BC4-BC7 emulated** (Mesa 3d1e041,
  patch 0020): `panvk_bc_format_emulated()` decides per format; natively
  sampled BC formats take the normal image path (no decoded plane,
  tiled/AFBC, linear allowed). `bench/bc-test.sh` (now patches out the
  upstream test's "every BC format optimal-only" rule, which only holds
  for emulated formats): 16/16 device and reference checks pass. Capture
  replay **without** `no_bc_emul`: 20 s, 0 faults, 0 black, GFXR's 159
  format-query mismatch warnings gone. BC CTS sample (9,549): 3,112 pass
  (+1,207 that were not supported before), same 2 fails
  (`host_image_copy.query` on emulated BC5/BC7), 0 regressions.
  Astro runs git-3d1e041.
- 2026-12-03 22:40: **host image copy for emulated BC** (Mesa 8f257cc,
  patch 0021): emulated formats get HOST_IMAGE_TRANSFER; after host
  memory->image / image->image copies the written region is decoded on the
  CPU into the decoded plane (util_format unpack through the linear twin,
  same encodings as the bc/ shaders). Also fixed an upstream bug (a2c51fe,
  patch 0022): host image->image copies used the source layout for the
  destination and vice versa. CTS host_image_copy sample (all 1,406 BC
  cases + 1 in 10 of the rest, 5,514): 2,572 pass, 0 fail, 0 crash; the
  512 `draw_r8g8b8a8_unorm_bc7_unorm_block` cases (host upload, then draw)
  pass. BC sample (9,549): **3,678 pass, 0 fail** (+566 vs 22:30: the 2
  query fails fixed, 564 newly supported). Astro runs git-a2c51fe.
- 2026-12-03 22:40-03:00: **Heaven performance, overnight** (user away;
  approved: pushes at checkpoints, <= 10 panel-on Heaven runs, root for
  profiling; no CPU/GPU governor changes). Tools: `bench/prof/`.
  - Box64 0.4.4 and main built (`/var/tmp/box64-0.4.4`, `/var/tmp/box64-main`,
    wrapper scripts, Debian 0.3.4 untouched). Wine 11.23 needs Box64 main
    ("Allows wine 11.21+ to start"); with it Heaven DX11 runs but Wine 11's
    shader compiler fails 15 lighting shaders (`D3D11Shader::loadFragment`
    errors) and gives 8.37 FPS: **Wine 10.0 stays the Heaven setup**.
  - **Where the time goes** (headless replay of the Zink capture, frames
    104-244, `measure-replay.sh`): 9.7 FPS, replay CPU 0.37 cores, GPU at
    its 748 MHz max -> **GPU-bound**. Per-batch GPU timing: fragment ~76 ms
    and vertex/tiler ~34 ms per frame, and the panfrost queue ran them
    strictly in turn (each batch's vertex/tiler chain waited for the
    previous fragment job; panfrost also adds implicit write dependencies
    on every listed BO).
  - Costliest passes per frame (fragment ms): SSAO-like 640x360 pass
    (1 draw, 1,840-instruction shader, 51 registers -> half occupancy) 9.0;
    particle/overdraw pass (492 triangles, 80-instr shader) 8.8; deferred
    lighting (395 light volumes) 8.4 + 8.8 vtc; G-buffer 7.3 + 6.0 vtc;
    shadow map 2048^2 depth-only 5.1 + 7.4 vtc (its main FS is correctly
    skipped: no colour attachment; 54 alpha-tested draws run one).
  - Lighting shaders are LD_PKA-bound in the compiler model (UBO loads past
    the 32-word push budget); `PANVK_UBO_PUSH=64` removes most LD_PKA and
    restores full occupancy but changes nothing measurable (not the real
    bound). Tile size: v9 hardware maximum is already 16x16. Hierarchy
    masks (0xaa, 0x55, 0x0f): no gain; 0xf0: 3.98 FPS. AFBC off: no change.
  - **Fix 1, batch budget heap/8 -> heap/2** (Mesa 36257d9, patch 0023):
    10.17 -> 11.17 FPS, sampled frames bit-identical, 0 faults.
  - **Fix 2, JM batch overlap on panfrost** (`PANVK_JM_OVERLAP`, design
    from FourFectVK's kbase queue): eligible batches alternate between two
    banks (tiler heap + TLS); a batch's vertex/tiler chain waits only for
    the last fragment job of its bank and is submitted without a BO list
    (no implicit dependency); fragment jobs keep the full list. 11.16 ->
    12.38 FPS; frames 100-244 byte-identical with it on/off, 0 faults.
    A full mustpass-sample run with it on was cut at ~90% by a requested
    power-off at 00:31 (`systemd-logind: The system will power off now!`,
    not a crash; no GPU faults before it; partial counts in line with the
    last full run). CTS A/B on the synchronization, render pass, draw,
    query, transform feedback and copy groups (23,234 cases): identical
    with it on and off (7,624 pass, 11 crash in both). **Committed on by
    default** (Mesa fdc914c, patch 0024; `PANVK_JM_OVERLAP=0` disables).
    Replay with both fixes (shader cache off): 12.16 FPS vs 9.7 at the
    start of the night (+25%).
  - Rejected: spilling to keep 32 registers / full occupancy
    (`PAN_SPILL_FOR_OCCUPANCY`, experiment only): 7.87 FPS, much worse.
  - Live check after the reboot: no desktop session (greeter only), so
    `bench/heaven-virtual.sh` runs Heaven inside a private headless KWin
    (`--virtual`, Xwayland, no panel). Old behaviour
    (`PANVK_JM_OVERLAP=0 PANVK_TILER_BATCH_DIV=8`): 10.61 FPS, matching the
    10.72 measured on the panel. **The same run with the new defaults was
    not done**: stopped at 05:07, past the agreed 03:00 (a commit+push
    command sat on a permission prompt from 00:33 to 04:57).
  - **Live confirmation (2026-12-04 05:20, panel, user logged in):** Heaven
    via Zink, same Phoronix settings, Astro on git-fdc914c: **13.13 FPS**
    (3,432 frames / 261.4 s) vs 10.72 before the night's changes (+22%);
    screenshots clean (lighting, bloom, fog, no black blocks), 0 GPU faults.
    The scripts now take the X display from the running Xwayland (it was
    :1 after this login; they assumed :0).
  - **Heaven DX11 after the fixes (2026-12-04 05:23-06:10): GPU hang with
    the overlap on.** Live run: `gpu sched timeout, js=1 ... Soft-stop
    failed` 17 s in, no frames. Headless repro (`dxvk/hdx-virtual.sh`,
    private KWin, no panel): overlap on, 1 of 2 full runs hung the same way,
    same job address (0x1aa60e80); overlap off, 0 of 2 (and 0 in the two
    DX11 runs on the old driver). Completed runs: overlap on 13.16 FPS,
    overlap off 12.74 FPS (was 8.69). Separately, every DX11 run right after
    a completed one stalled to the cap (with or without the overlap, with or
    without a GPU timeout), so the Wine/DXVK setup has a stateful stall of
    its own; open.
  - **Overlap now off by default** (Mesa 87c25ae, patch 0025;
    `PANVK_JM_OVERLAP=1` opts in) until the race is found. Replay, same
    conditions (profiling off): old behaviour 9.69, new default (heap/2)
    10.58 (+9%), with the overlap 12.17 (+26%). The earlier 10.17/11.16
    figures were measured with panfrost profiling on, which raised them.
  - System state at the end: panfrost `profiling`=0 and `unstable_ioctls`=N
    (reset by the reboot), Astro on git-fdc914c (no debug hooks; they are in
    `patches/debug-hooks-fblog-dump.diff` and a Mesa stash). Panel-on
    Heaven runs tonight: 1 (w11-dx, Wine 11 test).

- 2026-12-04 08:40-10:15: **DX11 hang chase, clean measurements.**
  - The morning's hang rates (`/var/tmp/hang-rate.sh`, 50 s runs killed by
    a cap) were mostly artifacts: killing Heaven while jobs are in flight
    frees its BOs under the GPU, and the next run's first seconds show the
    fault. All "fixes" tried that way (no UBO-gather compute in overlapped
    chains, kbase-style pairs, committed bank heaps, no WB mmap, emulate
    all BC) gave 1-5 of 5 with no consistent pattern; the overlap-off
    control gave 2 of 5 and 5 of 6.
  - New harness `/var/tmp/clean-rate.sh` (copy in the next commit): full
    Phoronix runs that end on their own, 20 s apart, events timed from the
    run start. Defaults (overlap off): 6 runs, **0 GPU faults/timeouts**,
    5 finished at 12.95-13.11 FPS. Overlap on: 4 runs, **0 faults**,
    3 finished at 12.78/13.04/13.18. The first run of each batch stalled
    to the cap without a GPU event (log shows it got into device teardown
    and stopped after a few BO frees: a Wine/Box64 exit stall, not the
    driver).
  - Memory hooks (`M`/`P` alloc/free lines in `PANVK_FB_LOG`,
    `bench/prof/fault-owner.py`): the recurring fault VA 0x1AB4A0xx is a
    16 KiB driver BO allocated 2.8 s after device creation and freed only at
    device destroy, so those faults are teardown-time, which fits the
    kill artifact.
  - **The overlap gives nothing on DX11** (13.0 vs 13.05), unlike the Zink
    replay (+15%). Not CPU-bound though: fdinfo during a run (profiling=1,
    30 s mid-benchmark, summed over all panfrost fds) shows **fragment
    ~100% busy, vertex/tiler 86%**; the busiest CPU thread (Heaven main)
    ~55%, dxvk-cs 36%, 8 cores ~45% used overall. DX11 Heaven is GPU-bound
    (fragment), so the overlap has no idle gaps to fill; gains now have to
    come from GPU work per frame (shaders, passes, bandwidth).
  - **Exit stall explained:** stack dump of a stalled run at 340 s: main
    thread in futex (thrd_join), the X11 WSI "WSI swapchain event" thread in
    poll (`x11_manage_event_queue` -> `xcb_wait_for_special_event`, waiting
    for a Present event the headless Xwayland never sends), 15 Wine threads
    in pipe reads. So `vkDestroySwapchainKHR` hangs in Mesa's X11 WSI, after
    the benchmark; the score is already in Heaven's `log.html`.
    `dxvk/hdx-virtual.sh` now reads the score from there and ends the run 15
    s after Heaven logs `quit`. Not fixed in WSI (generic Mesa code).
- 2026-12-04 10:30-12:00: **DX11 resolution, capture, per-pass and
  per-shader cost.**
  - **All headless DX11 numbers before 11:45 were at reduced resolution.**
    KWin started with the user's config gives its virtual output the
    panel's saved portrait orientation: Heaven's 1280x720 window became
    726x720 (57% of the pixels; the 12.8-13.2 FPS above), fullscreen 600x800
    (13.69/13.77). `dxvk/hdx-virtual.sh` now gives KWin an empty
    `XDG_CONFIG_HOME` and runs fullscreen: exactly 1280x720. The Zink
    capture and live Zink runs were at 1280x720 (checked: 1280x720 HDR
    buffer), so earlier Zink-vs-DX11 comparisons were unfair to Zink.
  - GFXReconstruct capture of DX11 works (`dxvk/hdx-capture.sh`, frames
    2000-2239, 1.5 GB, 218 pipelines) but **does not replay**: DXVK uses
    buffer device addresses, and without `bufferDeviceAddressCaptureReplay`
    (PanVK exposes it only on v10+ with a large VA; panfrost places BOs
    itself) replayed addresses differ: replay waits forever on a syncobj,
    or with `--sync` page-faults (VA 0x27BFA048). DX11 is profiled live
    instead.
  - Live per-pass GPU time (`PANVK_GPU_TIME` + `PANVK_FB_LOG`,
    `pass-gpu-time.py`, 726x720 run, serialized so absolute ms are
    inflated): fragment 44.6 ms + vertex/tiler 24.4 ms per frame. Heaviest:
    2048x2048 shadow depth (4.1 frag + 4.9 vtc), G-buffer (3 RT + z, 3.2 +
    3.4), forward HDR + z (3.6 + 4.1), half-res post passes 5.3 / 3.9 ms.
  - Per-draw shader stats over one frame (`pass-shader-stats.py LO HI
    fbt gt`, 600x800 run):
    - **Forward HDR pass (761 draws, 23 FS): load/store-bound.** Top FS
      (155 draws): 255 instrs, LS 13.0 cycles vs FMA 4.3, 32 regs, 1 thread;
      second (83 draws) the same; a third (21 draws, other pass) LS 11.0 vs
      FMA 3.7. Vertex/tiler of that pass 19 ms serialized. Suspect DXVK
      constant buffers read with LD from memory instead of pushed to FAU.
    - **Two full-screen post shaders at half occupancy:** 1,916 instrs
      (44.7 FMA cycles, T 20.5, 37 regs, 1 thread; 5.5 ms at 300x400) and
      1,589 instrs (40.6 cycles, 34 regs, 1 thread). Just over the 32
      register limit for 2 threads.
    - These are compiler/driver targets (UBO push, register pressure), not
      Vulkan conformance fixes.
  - **Real 1280x720 DX11 baseline: 9.74 / 9.41 FPS** (0 faults, clean
    exits), vs live Zink 13.13 at the same resolution: DX11 is ~27% slower.
  - `PANVK_UBO_PUSH=64` (default 32 words): 9.76 / 9.54, i.e. noise.
  - Shader dump (`BIFROST_MESA_DEBUG=shaders,statsfull`, cache off, 576
    shaders): in every LS-bound fragment shader the LS cycles are all
    `LD_PKA` (= UBO/SSBO load on v9), 11-18 per shader, ~1 per texture
    sample. In the hottest one (LS 13, 32 regs) the loads look like
    `LD_PKA.i96 rN, u23[1]` (handle from a FAU uniform, offset in a
    register) and `LD_PKA.i128 0x0, r4` (constant offset, handle in a
    register). The push pass (`push_ubo_instr`, `panvk_vX_shader.c`) only
    takes loads whose handle and offset are both NIR constants, so none of
    these qualify, which is why a bigger budget changes nothing. Next: find
    why the handles are not constant (DXVK dynamic UBOs? panvk's dynamic
    buffer lowering?) and whether uniform-offset loads can be pushed or at
    least turned into one load per warp. Needs builds (Hydra).
  - Correction to the above, same dump, NIR side: those 13 loads have
    **constant handles and offsets** (cb0-cb4 = set 1 bindings 7-11, vec3/
    vec4 at 0x0-0x70). The push pass did run: the shader already has 10
    vec3 cbuffer loads pushed (31 words, budget 32 exhausted); the 13
    `LD_PKA` are the overflow. `PANVK_UBO_PUSH=64` pushes most of them and
    FPS does not move, so the fragment LS estimate is not the limiter.
  - **Vertex/tiler load is as large as fragment**: serialized per frame
    38.7 ms vtc vs 37.4 ms frag (600x800 profile). The forward pass alone:
    761 draws, **2.02 M vertices per frame** (indexed count x instances),
    one 78-instruction VS (8 cycles, 23 regs) for nearly all of it; JM v9
    uses IDVS (MALLOC_VERTEX_JOB). So DX11 Heaven is geometry-heavy: the
    vertex shader (LS-bound too: cbuffer matrices), the tiler, and the
    varying traffic are the next things to look at, not only fragment
    shaders. `vs.py`-style per-pass vertex counts: `/var/tmp/dxprof/vs.py`
    on the Astro (copy in `bench/prof/pass-vertex-stats.py`).
  - Shader dump, vertex side (IDVS splits each VS into POSITION and VARYING
    shaders; 178 of each): **every common position shader is LS-bound.**
    The forward pass's one (44 variants): A 1.06 cycles vs LS 8.0; its LS
    work is 2 attribute loads, 3 `LD_PKA.i128` at a register offset (the
    per-instance matrix rows, offset from the instance index) and the
    position store. A skinned/instanced one (17 variants): 62 registers
    (50% occupancy), LS 40, eleven dynamic-offset `LD_PKA.i128` plus
    `STORE.tl` / `.force` to thread-local storage: **register spills**
    (5 spills / 15 fills, 64-byte stack; the NIR has no scratch arrays).
    The scheduler issues all the matrix loads up front, which pushes the
    position-only shader to 62 registers. Varying shaders: LS 17 for the
    larger ones. Ideas: pressure-aware pre-RA scheduling so such shaders
    fit in 32 registers without spilling (2x occupancy, no TLS traffic);
    check whether warp-uniform instance-matrix loads can take a cheaper
    path; the compiler's `PAN_LATE_VECTORIZE` (off by default).
  - Overlap at true 1280x720: 9.74 / 9.41 FPS, identical to off (and 2 more
    fault-free overlap runs, 6 in total today).
  - `PAN_LATE_VECTORIZE=true`: 9.76 / 9.29 FPS, noise.
  - State at 12:15: Hydra still offline since 09:35, so nothing rebuilt
    since 09:06. The Astro runs a debug build of the working tree (debug
    hooks incl. the new memory log, `PANVK_BC_EMUL_ALL`, overlap
    experiments; all env-gated, defaults = Mesa 87c25ae behaviour); the full
    diff is `patches/debug-hooks-fblog-dump.diff`. panfrost `profiling` back
    to 0.
  - Hydra dropped off the LAN at 09:35 (no route to host); work continued
    over direct ssh to the Astro, no builds possible meanwhile.

- 2026-12-04 18:30-19:00 (Hydra back): **pre-RA scheduler pressure cap.**
  `bi_pressure_schedule` hoists input messages (loads) for latency as long
  as pressure stays at or below the block's *original* peak, so a shader
  that starts at 62 registers stays there. New experiment switch
  `PAN_PSCHED_LIMIT=N` (Mesa working tree, in the shader-cache key) caps
  that hoisting at N. Stats over ~560 DX11 shaders (130 s, cache off):

  | limit | spilling POSITION | spilling VARYING | sum LS POS / VAR | FRAGMENT LS |
  |---|---|---|---|---|
  | old | 23 | 19 | 1917 / 3484 | 427 |
  | 32 | **0** | **3** | **1459 / 2569** | 451 |
  | 28 | 0 | 8 | 1491 / 2642 | 451 |

  Shaders above 32 registers barely change (22-23 POSITION, 67 VARYING).
  **FPS with 32: 9.78 / 9.42 vs 9.74 / 9.41: no gain.** Consistent with the
  fragment engine being the saturated one (100% vs vtc 86%): every
  vertex-side or submission-side change today lands on the same pair.
  Kept as an opt-in switch; next is fragment-side sensitivity
  (resolution, AFBC).
- 2026-12-04 19:00-21:00: **The DX11 vertex/tiler cost: pipeline statistics
  emulation. Fixed, +12-14%.**
  - Sensitivity at 1280x720 (full runs): 960x540 12.41 / 12.03 FPS (+27%
    for 56% of the pixels), AFBC off 9.02 / 8.99 (-5%). Fit: ~53 ms of the
    104 ms frame does not scale with resolution. Serialized per-frame GPU
    time: vertex/tiler 57 ms (720p) vs 55 ms (540p), fragment 76 vs 50.
  - `PANVK_OQ_FOLD` (occlusion query writes kept out of batch splits) and
    `PANVK_DEFER_OQ` changed nothing: the overlap rejection log (`why=` in
    the FB log S lines) showed every draw batch blocked by a query write and
    ~1 standalone query-write batch per pass. The DX11 capture
    (`gfxrecon-convert`) says why: per frame DXVK issues 51
    Begin/EndQuery, **all on one VK_QUERY_TYPE_PIPELINE_STATISTICS pool**
    (all 11 counters), plus 51 vkCmdExecuteCommands, 121 barriers, 93
    vkGetQueryPoolResults, 54 render passes, 3 submits. Even with
    `PANVK_V9_NO_STATS=1` (feature hidden; DXVK logs it off) the submit
    pattern and FPS stay the same.
  - PanVK v9 emulates statistics with a one-thread `panlib_stats_add`
    compute job **per draw, with a JM barrier**, which stalls the
    vertex/tiler chain at every draw (~500 draws/frame). Quick FPS (new
    `dxvk/qfps.sh`, 80 s window via `PANVK_FRAME_PROF`, run-to-run ~0.15):
    `PANVK_V9_STATS_NO_DRAW=1` (skip it) 10.22 / 10.43 vs 9.08 / 9.13.
  - **Mesa cbe8058 (patch 0026), default on:** direct draws without
    tessellation/GS sum their counts on the CPU; EndQuery adds the totals
    with one job (`raw_only` mode of `panlib_stats_add`).
    `PANVK_STATS_GPU=1` restores per-draw jobs. CTS
    `query_pool.statistics_query.*`: 16,182 pass / 2,593 skip, identical
    per case to the old path. Quick FPS 10.24 / 10.39 vs 9.07; **full run
    10.86 FPS** (baseline 9.74 / 9.41), 0 GPU faults.
  - During the second full run the Astro dropped off the network and came
    up in recovery (21:00); cause not yet known (log pending).
  - Also tonight: `PAN_PSCHED_LIMIT` (above), shader-db style stats, and an
    opt-in `PANVK_OQ_FOLD` extension to statistics queries (built, not yet
    tested) so batches become overlap-eligible.

- 2026-12-04 21:05: **Charging was stuck at 500 mA (the 20:59 shutdown was
  the battery at 4%, a clean low-battery power-off, not a crash).** The
  MT6360 charger detects every port as SDP (USB 2.0 host, 500 mA) because
  its Type-C/PD part never probes: `mt6360-tcpc: Failed to locate of_node`
  (no DT node). So no Type-C current advertisement and no PD 9 V. Temporary,
  root, resets on unplug/reboot: `input_current_limit` 3 A and
  `constant_charge_current` 2 A in `/sys/class/power_supply/mt6360-chg.4.auto`
  (Anker 100 W, USB-C): 250 mA -> ~1.3 A into the battery, 23-24 C. A
  watchdog (`/var/tmp/chgwatch.sh`, root, 60 min) drops back to 0.5 A at 42 C.
  Real fix: add the MT6360 TCPC node to the DTS (Type-C detection + PD, ~18 W).

- 2026-12-04 21:10-22:30: **Folding query writes, the barrier ceiling, and
  faster tools.**
  - `PANVK_OQ_FOLD` now covers statistics queries too (Mesa b6b73d9, patch
    0028, opt-in): resets begun with no batch open go at the start of the
    next batch, EndQuery no longer closes the batch, and the CPU-summed
    statistics plus availability writes go in one batch at the end of the
    command buffer. Overlap-eligible batches in Heaven DX11: 361 -> 19,081
    of 20,000. Quick FPS with `PANVK_JM_OVERLAP=1`: 11.20 / 11.12 vs 10.82 /
    10.75 (+3.5%). Sampled CTS (query_pool occlusion + 1/10 statistics,
    2,318 cases): identical to default apart from one flake that did not
    reproduce in 20 repeats (the shader-db replay was running at the same
    time). A soak before making it default was cut short (Astro needed for
    something else); still opt-in.
  - **Barriers are not the main limit.** Overlap chains still restart at
    nearly every batch (18,036 starts vs 1,045 continuations): DXVK's pass
    barriers name every shader stage as destination (render target ->
    sampled: `src=COLOR_ATTACHMENT_OUTPUT dst=VS|TCS|TES|GS|FS|CS|TRANSFER`,
    ~3,100/min, plus FS-read -> all and all -> all). Diagnostic
    `PANVK_OVL_IGNORE_BARRIERS=1` (unsafe, debug diff only) measures the
    ceiling: 12.13 / 12.25 vs 11.62 / 11.66 (+4.6%, 20 s windows), with
    one GPU fault in one run. Not worth a riskier barrier rule now.
  - So after the statistics fix the frame is dominated by **fragment work**
    (~76 ms serialized at 720p). Shader-db: of 79 fragment shaders 21 run
    at 1 thread, only 8 of them above 32 registers: the 2-thread attempt
    uses two 16-register windows (r0-r15, r48-r63, preloads at r57-r63) and
    fails without trying to spill. Experiment `PAN_RA_SPILL32=N` (debug
    diff, built, untested) lets it spill N values first.
  - Tools: `dxvk/qfps.sh` now measures a 20 s window (30-50 s, ~75 s per
    run, repeatable to ~0.1 FPS). `bench/prof/sdb.sh` + `sdb-compare.py`:
    shader-db over the DX11 capture (the replay compiles all 218 pipelines
    while loading state, ~11 s, then stops), per-shader stats compared in
    ~25 s per compiler experiment. `dxvk/live-ab.sh` + `PANVK_LIVE`
    (debug diff): A/B inside one Heaven run by flipping driver switches
    from a file. Works, but the benchmark camera makes 8 s segments too
    noisy (per-cycle sd 1.4 FPS); useful only with a static scene.
  - Mesa: cbe8058 (0026, statistics on CPU, default), c4e2e44 (0027,
    `PAN_PSCHED_LIMIT`, opt-in), b6b73d9 (0028, `PANVK_OQ_FOLD`, opt-in),
    each built clean from the committed tree. Astro still runs a working-
    tree build (same defaults plus env-gated debug hooks).

- 2026-12-05 (after the Android reference, `android-ref/README.md` has the
  measurements): **tiler batch budget and query folding on by default.**
  - Mesa 5bffe19 (patch 0029): tiler batch budget = whole tiler heap VA,
    heap VA 512 MiB (the heap grows on fault, as ARM's). Instancing +9%,
    Sponza +13%, Heaven +1.8%.
  - Mesa d7d25d0 (patch 0030): `PANVK_OQ_FOLD` default on (`=0` disables).
    Without it a query end closed the batch after a pass's last draws, and
    the end of the pass then ran an empty batch reloading and storing the
    whole framebuffer: in Heaven every frame on the 2048² shadow map
    (1.44 ms) and elsewhere (draw-less batches 3.03 -> 1.00 ms/frame).
  - CTS soak (`cts/oqfold-cases.txt` on Hydra: all of query_pool and
    conditional_rendering, the query cases of api/multiview/pipeline/
    fragment_operations/shader_object, 1/20 of transform_feedback's; 28,750
    cases, 6 jobs, ~2.3 min): folding off, on x3 and the new default build
    all 18,411 Pass / 10,300 Skip / 29 Fail / 10 Crash, **identical per
    case**, 0 GPU faults. The 39 fails/crashes are the same with it off
    (multiview, 2 query_pool.concurrent_queries).
  - Heaven DX11 quick FPS on the new build, no env (alternated, 748 MHz
    pinned): 11.78 / 12.00 vs 11.46 / 11.62 (+3.2%). `/var/tmp/panvk-v9` ->
    `panvk-v9-oq` (working tree at d7d25d0 plus env-gated debug hooks);
    `panvk-v9-tb` (5bffe19) and `panvk-v9-base` kept.

## Where things stand (2026-12-03 03:00, updated 22:25)

Working: vulkaninfo/vkcube, Heaven via Box64+Zink (13.13 FPS 720p Medium, was 10.88),
CTS: FourFectVK's list at parity with their kbase results (assertions off),
1-in-20 mustpass 99.7% of supported cases, compute at ~94% of peak.

Open, in rough priority order:
1. ~~XFB winding/resume~~: fixed 2026-12-03 (shader-cache strides, above).
2. ~~Multi-viewport scissor~~ fixed 2026-12-03 (empty scissor off-by-one); was: Multi-viewport scissor (`extended_dynamic_state.*.2_scissors_switch_clean`,
   GS writes `gl_ViewportIndex`, libpoly + per-viewport replay).
3. ~~Heaven's black rectangles~~ fixed 2026-12-03 (FP32 subnormals flushed
   by default, log 22:25). Was: (not scissored clears; maybe
   occlusion queries/conditional rendering or a specific post effect).
4. Remaining assertion paths: compact IO in clipping tess/geom cases (all
   140 crashes of the assertion build),
   stencil plane in depth/stencil resolve, the 7 spirv constant_data
   timeouts.
5. Expose `shaderFloat16` on v9 (Brunux), then fp16 in vkpeak.
6. Dolphin: waiting for game content / FIFO logs from the user.
7. DXVK: D3D11 (64- and 32-bit) runs, BC emulation works, Heaven DX11
   8.69 FPS vs Zink 10.72 (log 22:25); BC1-BC3 native (log 22:30).
   Heaven DX11 with the heap/2 budget: 12.74 FPS (overlap off).
   Host image copy for emulated BC done (log 22:40). Follow-up: newer
   Box64 for Wine >= 10.5.

## Related work (checked 2026-12-02)

- [Brunux/libvulkan_panfrost](https://github.com/Brunux/libvulkan_panfrost):
  v9 PanVK over drm/panfrost on MT8192 (G57 MC5, same GPU ID), compute
  focus (llama.cpp), one patch on Mesa 5a07217f (2026-09-18). Fixes to look
  at for us: compute dispatch used `task_axis = Z, task_increment = 1`
  (1-D/2-D grids on one shader core); WLS sized for `core_id_range` 19 with
  sparse SHADER_PRESENT (Astro 0x50005 too); per-cmdbuf TLS/WLS -> device
  singletons.
- [t70-pro-multi-os/mesa `panvk-v9`](https://github.com/t70-pro-multi-os/mesa):
  clean 11-commit series on Mesa main 2026-11-30, upstream queue; faults on
  the Astro (above).
- [zenithblue-oss/panvk-kbase-android](https://github.com/zenithblue-oss/panvk-kbase-android)
  (checked 2026-12-03): universal v6-v14 kbase PanVK for Android, Mesa
  5a07217f (2026-09-18), DXVK/vkd3d-proton focus. Its `jm-v9/` (31 patches)
  is also FourFectVK lineage, kbase only, "experimental and partly broken".
  **BC emulation to reuse:** `csf-v11/022` (BC1-7 compute decode into a
  decoded plane next to the raw blocks; GLSL decoders from Granite/bcn_layer,
  MIT), `039`/`040` (default on, ZERO_INITIALIZED), `108` (emulate unless
  all BC formats are native; tested on a G57 MC2, which reports BC1-3 like
  ours), `jm-v9/031` (JM barrier hook, build-only). v9 always takes the
  compute path (`bc_gfx` needs v10+). Their lowmem transcoders (`197`/`206`
  BC1-5 -> ETC2/EAC, `202` BC6H -> ASTC 4x4 HDR) are gated to v10+ but our
  G57 has all those target formats natively. AFRC shadows (`151`, `180`,
  `185`) are v10+ hardware only. Device test: `tests/dxvk/vulkan/bc/`.
- Upstream: no open v9 JM PanVK MR. Relevant merged: !37969 (JM poly_heap),
  !44535 (Kraid compiler on all Valhall), !43414 (G68 model).
