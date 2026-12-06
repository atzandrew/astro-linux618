# Android reference: ARM's driver vs PanVK v9 on the same G57 MC4

Started 2026-12-05. Plan and decision rule: `../android-reference.md` (option D, then
option B on the Astro itself). Status (2026-12-05 ~04:30 PST): option D done; Linux
baseline done; stock Android 11 measured (rooted, GPU pinned at 748 MHz), Mali counters
and job captures taken; Heaven DX11 could not run on Android. The phone is still on
Android; the Linux restore and the Linux-side counter runs are next (end of this file).
Raw data: `data/`.

## Option D: published numbers and the stock GPU clock

### Stock clock: 748 MHz, the same as ours

MediaTek's vendor kernel uses one 39-entry OPP table (950-358 MHz) for MT6873/MT6875
and caps the top OPP per chip variant in `__mt_gpufreq_init_table()`:

| Chip | Top OPP | Shader cores |
|---|---|---|
| **MT6873 (Dimensity 800)** | **index 17 = 748 MHz**, 693.75 mV | 4 |
| MT6875 (Dimensity 820) | index 12 = 807 MHz | 5 |
| MT6875T | index 4 = 902 MHz | 5 |

The variant comes from efuse `devinfo[30]`. Battery overcurrent and low-battery limits
drop the GPU to 485 MHz, and thermal/power-budget limiters apply on top. Source: the
MT6873-platform vendor kernel, e.g.
[mtk_gpufreq_internal_plat.h](https://github.com/jianyi520/android_kernel_xiaomi_mt6873/blob/cezanne-r-oss/drivers/misc/mediatek/base/power/include/gpufreq_v1/mt6873/mtk_gpufreq_internal_plat.h)
and [mtk_gpufreq_plat.c](https://github.com/jianyi520/android_kernel_xiaomi_mt6873/blob/cezanne-r-oss/drivers/misc/mediatek/base/power/gpufreq_v1/mt6873/mtk_gpufreq_plat.c).
Our Linux OPP table also ends at 748 MHz (`/sys/class/devfreq/13000000.gpu`), so no
per-MHz correction is needed. Whether Planet changed the cap in the Astro's build gets
checked on the device (root).

Third-party spec pages that list 650 MHz or 950 MHz for the Dimensity 800 are wrong:
950 MHz is the MT6875T / Dimensity 800U top OPP.

### Published results (ARM/MediaTek stock driver)

GFXBench was discontinued in Nov 2025 (gfxbench.com returns 404). Kishonti published a
results snapshot, [GFXBench_and_CompuBench_results](https://github.com/Kishonti-Opensource/GFXBench_and_CompuBench_results)
(`GFXBench-5.0-results.csv`), and the
[benchmark source](https://github.com/Kishonti-Opensource/gfxbench) (BSD, includes
`app_android`).

Dimensity 800 (MT6873, G57 MC4), fps unless noted:

| Test | Result | Device | Source |
|---|---|---|---|
| Aztec Ruins Normal, offscreen 1080p, GL | 22.06 | Oppo A92s (PDKM00), 1 run | snapshot (checked 2026-12-05) |
| Aztec Ruins High, offscreen 1440p, GL | 8.00 | Oppo PDKM00 | snapshot (checked) |
| Aztec Ruins High, onscreen 2288x1080 | GL 11.65, Vulkan 11.06 | Oppo PDKM00 | snapshot (checked) |
| Aztec Ruins Normal / High offscreen, API not labelled | 22 / 8.2 | Oppo Reno4 Z 5G, Blackview BL6000 Pro | [Notebookcheck G57 MP4](https://www.notebookcheck.net/ARM-Mali-G57-MP4-GPU-Benchmarks-and-Specs.512475.0.html), [Reno4 Z review](https://www.notebookcheck.net/Oppo-Reno4-Z-5G-smartphone-Review-5G-phone-with-good-main-camera.512869.0.html) |
| Manhattan 3.1 offscreen 1080p | 34 | Oppo Reno4 Z 5G | Notebookcheck G57 MP4 |
| Manhattan 3.0 offscreen 1080p | 50 | Oppo Reno4 Z 5G | Notebookcheck G57 MP4 |
| Car Chase offscreen 1080p | 20 | Oppo Reno4 Z 5G | Notebookcheck G57 MP4 |
| T-Rex offscreen 1080p | 86 | Oppo Reno4 Z 5G | Notebookcheck G57 MP4 |
| 3DMark Wild Life (Unlimited) | 1620 / 1641 points | Reno4 Z / BL6000 Pro | Notebookcheck G57 MP4 |

The only Vulkan offscreen reference is the Dimensity 800U (MT6853V, G57 MC3 at up to
950 MHz, roughly the same throughput: 3 x 950 vs 4 x 748 core-MHz), Realme RMX2173:
Aztec Normal offscreen Vulkan 18.9 vs GL 21.9, High offscreen Vulkan 7.33 vs GL 7.94
(snapshot, checked). So ARM's Vulkan driver was ~10-15% behind its own GL driver on
Aztec in that generation.

For scale: Dimensity 820 (G57 MC5, 807 MHz; Redmi 10X 5G) Aztec Normal offscreen 32,
Manhattan 3.1 52 ([Notebookcheck G57 MP5](https://www.notebookcheck.net/ARM-Mali-G57-MP5-GPU-Benchmarks-and-Specs.494518.0.html));
Dimensity 720 (G57 MC3) Aztec Normal offscreen 17-18, Wild Life 1207-1339
([Notebookcheck G57 MP3](https://www.notebookcheck.net/ARM-Mali-G57-MP3-GPU-Benchmarks-and-Specs.506068.0.html)).

These workloads can't run on our stack as they are (GFXBench from source might: open
question), so they bound nothing directly. They are a sanity check for the on-device
Android numbers.

## Android drivers and DXVK frontends for this GPU (survey 2026-12-05)

- ARM's Android 11 driver is probably Vulkan 1.1 without BC formats. **DXVK 3.2 does
  not run on it**, with or without wrappers. Mali users run DXVK 1.10.x async builds
  (or 2.6.x "GPLALL" for drivers without maintenance5). So the DX11 comparison uses
  **DXVK 1.10.3 on both sides**.
- Rendering on ARM's driver, no root:
  - [WinlatorMali](https://github.com/Fcharan/WinlatorMali) and
    [Bannerlator](https://github.com/The412Banner/Bannerlator) with the
    [leegao wrapper](https://github.com/leegao/bionic-vulkan-wrapper) and
    [bcn_layer](https://github.com/leegao/bcn_layer) (BC decoded on the GPU).
    Shown working on a G57 MC2 (Helio G99, driver r32p1, Vulkan 1.1.177).
  - [Winlator](https://github.com/brunodev85/winlator) 11.x with Vortek (BC decoded on
    the CPU).
- PanVK on kbase (user-space alternatives to ARM's driver):
  - [FourFectVK](https://github.com/Noysz/panvk-g99-jm) (our port's starting point,
    loaded as a Winlator "Wrapper" driver).
  - [zenithblue panvk-kbase-android](https://github.com/zenithblue-oss/panvk-kbase-android)
    (PanPlay app or standalone ICD; no native BC on v9).

  Both were tested against kbase r54p1 / UAPI 11.46 (Android 16). A kbase from the
  Astro's 4.14 kernel is likely older, so they may not load: check the UAPI version on
  the device first.
- Not usable here: [MaliSX2](https://github.com/bmdhacks/malisx2) (PS2-emulator subset
  only); Mobox (no BC, refuses DXVK); newer ARM blobs (no update channel on MTK
  Android 11).
- No published DXVK/Heaven numbers for Dimensity 800-class phones. Nearest: G57 MC2,
  MiSide 1280x720 25-40 fps on the wrapper + bcn_layer
  ([Bannerlator #70](https://github.com/The412Banner/Bannerlator/issues/70)).

## Method

Same workloads, same builds where possible, on the same phone:

- **Sascha Willems Vulkan samples**, commit 4415c09 (2026-11-26), for both sides.
  - Linux build on Hydra (debian:trixie container, Wayland WSI, Release).
  - Android APKs on LivingWall (AGP 8.12.3, NDK 27.0.12077973, arm64, release native
    code, debuggable so `run-as` can read the results).
  - The samples' Android build ignores command-line args, so
    `vks-android-bench.py` (this folder) patches the base. Args come from `debug.vks.args` (`adb shell
    setprop`), relative result files go to the app's data dir, and the benchmark waits
    for the window. This is Android-only code; Linux is unaffected.
  - Run: `-b -bw 3 -br 20 -bt` (3 s warmup, 20 s measured, per-frame times),
    fullscreen.
  - Samples: deferred, hdr, bloom, ssao, shadowmappingcascade, indirectdraw,
    instancing, computeparticles, gltfscenerendering (Sponza), pbrtexture. None needs
    geometry or tessellation shaders, and none picks its texture format per device.
- **glmark2 2023.01**, GLES 2.0 on both sides: Debian `glmark2-es2-wayland` on panfrost
  GL; F-Droid `org.linaro.glmark2_2.apk` on Android (sha256 `45bb2451…57d6ae`).
  - The Android build ignores `--off-screen` but calls `eglSwapInterval(0)`.
  - It defaults to RGB565/depth 16, so it gets
    `--visual-config red=8:green=8:blue=8:alpha=8:depth=24` to match Linux.
- **Heaven DX11**, 1280x720 Medium (Phoronix settings), with **DXVK 1.10.3** on both
  sides. DXVK 3.2 is Linux-only, see above.
  - Linux: `qfps.sh` (20 s window, 30-50 s).
  - Android: Winlator-family frontend on ARM's driver. Did not run; see "Heaven DX11
    on Android" below.
- Logged on both sides: GPU clock and GPU temperature every second (Linux: devfreq +
  `gpu-thermal`; Android: as root allows), and charging state. Linux runs were at
  748 MHz throughout, charging at 3 A input.
- Linux runs: headless private KWin (`kwin_wayland --virtual`), the panel off, PanVK v9
  working-tree build in `/var/tmp/panvk-v9` (Mesa 87c25ae defaults + env-gated debug
  hooks), panfrost GL = Mesa 26.1.6 +astro5.

### Getting Android onto the phone (2026-12-05)

Not the slot switch planned in `../android-reference.md` (`bcb-slot.py` was written
and checked against the real `misc` for that, then not used). Instead, slot a was made
stock again, with LivingWall as the USB host:

1. Copies first, read from Linux (read-only) and kept on Hydra and LivingWall
   (`~/Build/aref/backup/`): Linux `boot_a` (sha256 `58847af0…`, identical to
   `out/boot-di1.img`), Linux `dtbo_a` (`9c2f926b…`, partition dump), `misc`
   (`ee725125…`).
2. `mtk w boot_a,dtbo_a stock-boot_a.bin,stock-dtbo_a.bin` (P0 stock images,
   `2cc8964b…` / `2b9da4d7…`), run by the user. `userdata` was not wiped first; stock
   Android 11 formatted it by itself on first boot (110 GB `/data`, FBE).
3. Root: Magisk v31.1 (`Magisk-v31.1.apk` `89cefac0…`), `boot_patch.sh` run over adb
   (`KEEPVERITY=true KEEPFORCEENCRYPT=true`), `mtk w boot_a magisk-boot_a.bin`
   (`5b91cf5b…`). SELinux stays enforcing; root scripts are pushed to
   `/data/local/tmp` and run with `su -c`.

Way back: `mtk w boot_a,dtbo_a linux-boot_a.bin,linux-dtbo_a.bin`, then the
Debian `userdata` image and the documented rebuild.

### Android-side tools

- `android-vks.sh`: the Sascha APKs over adb (`setprop debug.vks.args`, `am start`,
  `run-as` for the result), thermal service temperatures every second.
- `gpupin.sh` (on the phone): `echo 748000 > /proc/gpufreq/gpufreq_opp_freq` pins the
  GPU to OPP 0 (`0` = back to DVFS). `gpusample.sh`: clock and `gpu_loading` from
  `/proc/gpufreq/gpufreq_var_dump` every 0.25 s.
- `hwcsample/`: a command-line Mali counter sampler on ARM's libGPUCounters (HWCPipe
  2.x, from Vulkan-Samples' `third_party/hwcpipe` e4cfb55), NDK build. 238 counters on
  this kbase. `android-hwc.sh` runs it during the Sascha benchmarks (12 s window from
  6 s in), `hwc-summary.py` turns the CSVs into per-frame numbers.
- `android-khr.sh`: Khronos Vulkan-Samples (65d2ec5) performance samples with counters.
  Built with `-DVKB_VULKAN_DEBUG=OFF`: the default demands `VK_EXT_debug_utils`, which
  Android 11's loader doesn't have.
- The samples patch pumps Android input/lifecycle events each benchmark frame (else
  Android shows "isn't responding" after 5 s). Side effect: a window recreated during
  the run (screen wake or keyguard dismissal at launch) crashes the sample in
  `vkAcquireNextImageKHR`, so the runners wake and unlock the screen 3 s before launch.
  The screen is off between runs (AMOLED).

Scripts in this folder: `glm-virtual.sh`, `vks-virtual.sh` (Astro, Linux),
`android-vks.sh`, `android-hwc.sh`, `android-khr.sh`, `hwc-summary.py`, `hwcsample/`
(Android), `bcb-slot.py` (unused slot switch), `vks-android-bench.py` (samples patch),
`samples-gradle.diff` (APK build settings).

## Results

### Linux (PanVK v9 / panfrost, 2026-12-05 00:45-01:15)

Vulkan samples, 2340x1080 (the panel's native size, landscape), 20 s:

| Sample | FPS | p50 ms | p90 ms |
|---|---|---|---|
| pbrtexture | 157.2 | 5.75 | 6.77 |
| bloom | 142.3 | 6.41 | 7.12 |
| gltfscenerendering | 57.8 | 16.76 | 17.81 |
| instancing | 53.1 | 18.06 | 19.19 |
| deferred | 43.8 | 22.73 | 24.49 |
| hdr | 31.8 | 31.21 | 32.87 |
| computeparticles | 31.3 | 31.59 | 32.96 |
| shadowmappingcascade | 14.1 | 70.07 | 73.15 |
| ssao | 9.1 | 109.4 | 112.4 |
| indirectdraw | 2.7 | 506.5 | 600.6 |

GPU 36-39 °C at the start of each sample, 43-49 °C at the end. `indirectdraw` at
~0.5 s per frame is far off everything else (multiDrawIndirect path?); `ssao` and
`shadowmappingcascade` look slow too. Android decides whether these are driver costs.

glmark2-es2 (panfrost GL), 1920x1080 off-screen: **score 1025**. The heavy scenes:
terrain 48, refract 126, desktop blur 249, effect2d 5x5 279, buffer 286-319,
ideas 414, shadow 496, jellyfish 597 fps; the rest are 700-1940 fps. To be repeated at
the Android window size.

Heaven DX11, 1280x720, 20 s windows:

| DXVK | run 1 | run 2 |
|---|---|---|
| 3.2 | 10.80 | 10.99 |
| 1.10.3 | 10.47 | 10.48 |

Both 1.10.3 runs logged panfrost page faults about 3 s after the 75 s cap killed Heaven,
none during the window: the known kill-in-flight artifact (README 2026-12-04 08:40).

### Android (ARM driver), 2026-12-05 09:30-11:50 phone time (01:30-03:50 PST)

Device: `Planet/Astro_Slide_5G_Transformer/Astro:11/RP1A.200720.011/1733015923`, kernel
4.14.186, verified boot orange. ARM DDK **r26p0**: Vulkan **1.1.131** (`v1.r26p0-01eac0`),
GLES 3.2, EGL 1.4. Vulkan features missing compared with PanVK v9:
`textureCompressionBC`, `multiDrawIndirect`, `shaderClipDistance`, `shaderCullDistance`,
`fillModeNonSolid`, `dualSrcBlend`, `multiViewport`, `logicOp`, `depthBounds`,
`shaderInt64`; no robustness2, depth_clip_enable, vertex_attribute_divisor, dynamic
rendering or maintenance5 (`android/vkjson.json` from `cmd gpu vkjson`). `/dev/mali0` is
mode 0666. GPU OPP table on the device: 748 MHz top (OPP 0, 681 mV), the same as Linux.

**The clock matters.** Under MediaTek's DVFS the samples ran mostly at **358 MHz** (the
lowest OPP; 97 of 100 samples during `bloom`, ~38% GPU load), so unpinned Android
numbers understate the GPU by about half. All numbers below are with the GPU pinned to
748 MHz unless marked. Pinning the CPU clusters to 2 GHz changed nothing (`bloom` 53 vs
56 fps), so the CPU is not the limit.

**Android does not keep the GPU busy in these samples.** Present is FIFO through
SurfaceFlinger (60 Hz panel). Even at 748 MHz the GPU load is 23-71%, so Android FPS
understates the GPU. The comparison therefore uses **GPU time per frame**: Mali GPU
active cycles per frame from the hardware counters / 748 MHz (`android-hwc.sh`; MTK's
own `gpu_loading` x frame time gives the same picture, within ~15%).

Sascha samples at 2340x1080 (same swapchain size as Linux, rotation by the display
hardware, HWC composition):

| Sample | ARM fps, DVFS | ARM fps, 748 MHz | ARM GPU load | ARM GPU ms/frame (counters) | PanVK ms/frame (Linux) | PanVK / ARM |
|---|---|---|---|---|---|---|
| hdr | 13.7 | 21.2 | 54% | 30.2 | 31.4 | **1.04** |
| deferred | 20.2 | 28.6 | 45% | 18.3 | 22.8 | 1.25 |
| pbrtexture | 37.3 | 45.0 | 25% | 4.9 | 6.4 | 1.31 |
| bloom | 37.3 | 50.5 | 23% | 4.8 | 7.0 | 1.46 |
| gltfscenerendering | 28.1 | 37.0 | 38% | 9.5 | 17.3 | 1.82 |
| instancing | 32.4 | 43.4 | 28% | 7.1 | 18.8 | 2.65 |
| ssao | 13.2 | 15.3 | 71% | 37.1 | 109.8 | 2.96 |
| computeparticles | 28.4 | 39.3 | 34% | 9.6 | 32.0 | 3.33 |
| shadowmappingcascade | 18.6 | 29.4 | 45% | 17.7 | 70.9 | **4.0** |
| indirectdraw | 7.6 | 7.6 | 71% | 113 | 374 | (different path: ARM has no multiDrawIndirect) |

**Correction (2026-12-05 08:25 PST): the last five rows are not like for like.** These
samples do less work when built for Android (`#if defined(__ANDROID__)` in the sample
source), so ARM ran a lighter workload than PanVK did on Linux:

| Sample | Android build | Linux build |
|---|---|---|
| instancing | 4096 instances | 8192 |
| ssao | SSAO pass at half resolution (1170x540, seen in the kbcap capture), 4x4 noise | full resolution, 8x8 noise |
| computeparticles | 128k particles | 256k |
| shadowmappingcascade | 2048² cascades | 4096² (4x the texels) |
| indirectdraw | 1024 instances per object | 2048 |

hdr, bloom and pbrtexture have no Android branch. deferred's only changes the camera
start, and gltfscenerendering's only changes asset loading, so those five rows stand.
The five are rebuilt with the desktop workload (`samples-desktop-workload.diff`) and
re-measured below.

Re-measured with the desktop workload (2026-12-05 08:38-08:42 PST, 748 MHz pinned,
`android-hwc.sh dwl`; data `data/hwc-dwl-*`):

| Sample | ARM fps, 748 MHz | ARM GPU load | ARM GPU ms/frame (counters) | was (Android workload) | PanVK ms/frame (Linux) | PanVK / ARM |
|---|---|---|---|---|---|---|
| ssao | 8.2 | 78% | 95.2 | 37.1 | 109.8 | **1.15** |
| instancing | 25.4 | 33% | 12.8 | 7.1 | 18.8 | 1.47 |
| computeparticles | 23.0 | 49% | 21.5 | 9.6 | 32.0 | 1.49 |
| shadowmappingcascade | 15.7 | 62% | 39.4 | 17.7 | 70.9 | **1.80** |
| indirectdraw | - | 0.3% | - | 113 | 374 | no valid run: GPU almost idle for 12 s and no result after 60 s; stays excluded |

**Corrected picture: across all nine like-for-like samples PanVK needs 1.04-1.82x ARM's
GPU time per frame**, not 2.5-4x.

The PanVK column is the Linux frame time, which equals GPU time only if PanVK kept the
GPU fully busy there (likely: no vsync on the headless output, CPU cost small). Not yet
verified; to do after the restore with panfrost's fdinfo/perf counters. If PanVK was
less than fully busy, its ratios shrink.

Mali counters per frame on ARM's driver (748 MHz; `hwc-summary.py android arm1`;
fragment cycles are summed over the 4 cores; external = DRAM traffic): The instancing, ssao, computeparticles, shadowmappingcascade and indirectdraw rows here are the lighter Android workload; `hwc-summary.py android dwl` gives the desktop-workload rows.

| sample | fps | GPU act Mcy | frag act Mcy | nonfrag act Mcy | tiler act Mcy | ext rd MB | ext wr MB | Mpix | frag thr M | nonfrag thr M | tris k | tex samples M | TE kill % | early ZS kill % | full warp % | exec util % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| bloom | 45.5 | 3.59 | 12.80 | 1.53 | 0.39 | 4.21 | 3.60 | 2.42 | 4.76 | 0.06 | 29.56 | 22.84 | 0.0 | 0.9 | 97.8 | 95.7 |
| computeparticles | 37.8 | 7.15 | 16.87 | 11.35 | 2.17 | 27.80 | 25.88 | 2.39 | 9.88 | 0.36 | 0.00 | 19.62 | 0.1 | 0.0 | 97.5 | 84.7 |
| deferred | 25.9 | 13.72 | 48.55 | 5.99 | 1.50 | 115.29 | 87.18 | 6.41 | 4.71 | 0.49 | 54.62 | 11.65 | 0.0 | 2.9 | 98.3 | 88.8 |
| gltfscenerendering | 25.5 | 7.14 | 22.96 | 5.48 | 1.37 | 83.01 | 15.52 | 2.49 | 5.21 | 0.26 | 252.42 | 8.96 | 0.0 | 7.7 | 92.8 | 97.3 |
| hdr | 19.9 | 22.56 | 89.67 | 0.23 | 0.07 | 149.63 | 121.82 | 7.45 | 9.87 | 0.02 | 8.83 | 126.62 | 0.0 | 0.1 | 99.6 | 99.6 |
| indirectdraw | 7.6 | 84.82 | 139.59 | 199.19 | 49.80 | 349.54 | 242.83 | 2.53 | 35.30 | 18.50 | 8993.79 | 31.70 | 0.0 | 53.1 | 92.2 | 93.3 |
| instancing | 41.4 | 5.29 | 8.41 | 12.37 | 3.09 | 21.77 | 32.58 | 2.33 | 3.55 | 1.12 | 669.75 | 1.11 | 0.0 | 5.4 | 88.7 | 96.6 |
| pbrtexture | 42.7 | 3.69 | 13.03 | 1.45 | 0.36 | 40.58 | 6.39 | 2.59 | 2.75 | 0.08 | 33.75 | 6.09 | 0.1 | 2.5 | 98.3 | 97.8 |
| shadowmappingcascade | 28.3 | 13.21 | 50.79 | 4.28 | 1.07 | 20.94 | 41.15 | 18.23 | 38.14 | 0.28 | 132.34 | 43.74 | 0.0 | 4.6 | 97.9 | 96.7 |
| ssao | 15.5 | 27.74 | 106.25 | 4.11 | 1.04 | 275.80 | 50.15 | 6.66 | 7.25 | 0.21 | 208.60 | 94.58 | 0.0 | 3.3 | 97.5 | 99.0 |

(The fps here is with the sampler running, a few % below the pinned run.) Transaction
elimination ("unchanged tile kill") is 0% in every sample, so it is not where ARM wins.
These are the numbers to put next to panfrost's counters for the same runs.

glmark2 on ARM GLES (748 MHz pinned, window **1080x2009**, 5% more pixels than the
Linux 1920x1080): **score 421**, but most scenes sit at ~500 fps, a presentation floor
(~1.9 ms per frame), so the score is not comparable. Heavy scenes:

| scene | ARM GLES fps | panfrost GL fps |
|---|---|---|
| terrain | **81** | 48 |
| effect2d 5x5 | **335** | 279 |
| desktop blur | 237 | 249 |
| refract | 88 | **126** |
| buffer (3 variants) | 89-95 | **286-319** |

`terrain` (ALU-heavy fragment shaders) is 1.7x faster on ARM: a compiler/fragment-rate
question for Mesa's compiler, which PanVK shares. Linux to be repeated at 1080x2009.

Counters for `terrain` on ARM (2026-12-05 09:21 PST, 748 MHz, 79 fps, 8 s window,
`data/hwc-glm-terrain.csv`), per frame: GPU active 8.97 Mcycles (12.0 ms, so the GPU is
~95% busy), 11.4 Mpixels (about 5 full-window passes), 15.7 M fragment threads,
arithmetic issue 16.8 Mcycles, texture filtering 17.8 Mcycles. Window means: execution
core 96%, **texture unit 52%, arithmetic unit 37%**, varying 16%, load/store 4%. So
ARM's `terrain` is closer to texture-bound than ALU-bound, which weakens the
"compiler" reading. On Linux, compare the same counters (panfrost perfcnt): if Mesa's
arithmetic issue cycles per frame are much higher, it is the compiler; if texture
filtering cycles are, it is sampling (formats, filtering, AFBC on the inputs).
The Android surface here is RGB565 (glmark2's default config); Linux used RGBA8888.

Khronos Vulkan-Samples performance samples on ARM's driver (default settings, FIFO so
~60 fps where light; `hwc-summary.py android arm1 khr`; fps 0.0 = completion line not
seen within the runner's wait, counters still valid but not normalised per frame):

| sample | fps | GPU act Mcy | frag act Mcy | nonfrag act Mcy | tiler act Mcy | ext rd MB | ext wr MB | Mpix | TE kill % |
|---|---|---|---|---|---|---|---|---|---|
| afbc | 58.1 | 2.25 | 4.51 | 4.21 | 1.05 | 9.15 | 8.47 | 2.72 | 0.0 |
| command_buffer_usage | 46.8 | 6.40 | 9.52 | 15.33 | 3.94 | 33.25 | 3.54 | 2.67 | 99.4 |
| layout_transitions | 60.7 | 3.17 | 8.54 | 3.87 | 0.97 | 15.66 | 16.64 | 5.21 | 49.7 |
| msaa | 60.8 | 2.26 | 6.89 | 1.85 | 0.48 | 6.54 | 3.35 | 2.60 | 99.4 |
| pipeline_barriers | 37.8 | 19.44 | 73.51 | 3.93 | 0.99 | 22.23 | 16.70 | 5.20 | 49.0 |
| render_passes | 61.0 | 2.26 | 4.82 | 3.93 | 0.98 | 9.59 | 7.36 | 2.59 | 0.0 |
| specialization_constants | 61.3 | 2.57 | 6.31 | 3.83 | 0.96 | 7.82 | 2.49 | 2.58 | 99.4 |
| swapchain_images | 61.0 | 1.98 | 3.90 | 3.88 | 0.97 | 8.06 | 2.96 | 2.60 | 100.0 |
| texture_compression_comparison | 55.3 | 2.44 | 5.30 | 4.30 | 1.08 | 17.60 | 3.29 | 2.86 | 99.9 |
| wait_idle | 60.2 | 3.35 | 8.16 | 4.92 | 1.26 | 14.47 | 3.38 | 2.64 | 99.8 |

`multi_draw_indirect` refuses to run (no `multiDrawIndirect`); `subpasses`,
`descriptor_management`, `16bit_arithmetic`, `constant_data` ran but finished after
the runner's wait. **Transaction elimination works on ARM's driver**: 99-100% of tiles
are killed as unchanged in the static Khronos scenes, while the (also static) Sascha
benchmark frames get 0%, so it depends on how the app's attachments are set up. Static
benchmark scenes flatter a driver with TE; Heaven's moving camera would not.

### ARM's driver at work: job capture (kbcap)

`kbcap/` captures what ARM's userspace driver hands the GPU, decoded with Mesa's own
`pandecode`, so it reads like our `PANVK_DEBUG=trace` output:

- `libkbcap.so` (NDK) wraps `mmap`/`mmap64`/`munmap`/`ioctl` in the app. It recognises the
  Mali fd through `/proc/self/fd`, records every CPU-readable mapping with its GPU VA
  (SAME_VA cookie offsets 0x40000-0x80000 map at CPU VA == GPU VA; other offsets are the
  GPU VA), and at the chosen `KBASE_IOCTL_JOB_SUBMIT`s writes the atom list (r26 layout:
  72-byte `base_jd_atom`, jc at +8, core_req at +52, raw bytes kept) and a snapshot of
  all mappings.
- Loading: user builds ignore `wrap.<package>`, so the APK carries
  `lib/arm64-v8a/wrap.sh` (`exec env LD_PRELOAD=$(dirname $0)/libkbcap.so "$@"`) and the
  library (debuggable app, legacy JNI packaging). Settings: `setprop debug.kbcap "FIRST
  COUNT MAXMB"`. Runner: `kbcap/android-kbcap.sh SAMPLE FIRST COUNT`.
- `kbdecode` (Hydra, `kbcap/build-kbdecode.sh`, links the PanVK build tree's
  `libpanfrost_decode.a` etc.): injects the snapshot with `pandecode_inject_mmap` and
  decodes each non-soft atom (`core_req & 0x200` = soft job, jc is a CPU pointer) with
  `pandecode_jc(..., 0x90930000)`, shaders disassembled with `pan_disassemble`.

Captured (dumps in `~/Build/aref/kbcap/<sample>/` on LivingWall, 70-170 MB per submit,
not in git): computeparticles (8 submits), shadowmappingcascade (12), ssao, instancing,
deferred, gltfscenerendering (3 each). All of these were captured with the Android-workload
builds (see the correction above). Decoded so far:

- **computeparticles**, the particle simulation dispatch (256x1x1 x 512 workgroups):
  `Task axis: X`, `Task increment: 1`, **`Allow merging workgroups: true`**, WLS 0.
  Our tree already splits along X (Mesa 25325ce, increment from thread capacity), but
  the v9 **JM** compute payload never sets `allow_merging_workgroups`
  (`jm/panvk_vX_cmd_dispatch.c:264-291`), while the CSF path passes the shader's
  `cs->info.cs.allow_merging_workgroups` (`csf/panvk_vX_cmd_dispatch.c:248`) and the
  compiler already prepares merge-safe shaders (`valhall_can_merge_workgroups`). A
  one-line candidate; not changed tonight.
- **shadowmappingcascade**, one frame = one submit with 5 render passes (4 cascades +
  main), each a vertex/tiler chain (core_req 0x4e) + fragment job (0x1). Each cascade:
  2048x2048 **D32 written as AFBC Tiled** (clean tile write on), colour target present
  but write disabled, effective tile size 256, tiler hierarchy mask 170 (0xAA), tiler
  heap chunk 2 MiB, dynamic partitioning. To check against PanVK's descriptors for the
  same sample (`PANVK_FB_LOG` / trace) after the restore: is our shadow map AFBC
  (Mesa supports AFBC for Z32F, `pan_afbc.h:598`), and which hierarchy mask we pick.
- **ssao, deferred, gltfscenerendering, instancing** (decoded 2026-12-05 morning; summary
  per fragment job from `kbdecode` + an awk filter): every RGBA8 offscreen colour target
  is written **AFBC Tiled**, and the swapchain image is written **AFBC** (the display's
  non-tiled AFBC). That includes ssao's R8 SSAO/blur targets (internal RGBA8, written as R8
  AFBC). The only non-AFBC targets are formats AFBC cannot hold: ssao's RGBA32F position
  buffer is RAW128 **Tiled U-Interleaved**, and deferred has two Tiled U-Interleaved
  G-buffer targets. All passes use effective tile size 256 and hierarchy mask 0xAA. Each
  frame also has small 1x2/2x2/14x2 fragment jobs with writes off; their purpose is not
  identified. instancing draws through 3 Malloc-vertex (IDVS) jobs, with nothing unusual.
  ARM keeps shader code in the GPU-only exec zone (0x7f00000000) and unmaps the CPU view
  well before frame 600, so these dumps have no shader binaries
  (`KBDECODE_EXEC_FILL=1` decodes the descriptors anyway). To check on Linux: does PanVK
  pick AFBC for the same targets, and is the Wayland swapchain linear (it is not AFBC
  unless the compositor negotiates the modifier)?

### Heaven DX11 on Android: did not run

| Path (ARM DDK r26p0 unless noted) | DXVK | Outcome |
|---|---|---|
| Winlator 11.2, Vortek over ARM's driver | 1.10.3 | features filled in (BC, clip/cull distance...); `vkMapMemory` -> `VK_ERROR_MEMORY_MAP_FAILED` on the first allocation, no D3D11 device |
| Bannerlator 3.3.1, Wayland, wrapper over ARM's driver | 3.2 | `Skipping: Device does not support required feature 'shaderInt64'`: DXVK 3.x cannot run on this driver |
| Bannerlator, `wrapper-gamenative` over ARM's driver, BCn emulation auto | 1.10.3 | features fine; the same `vkMapMemory` failure |
| Bannerlator, FristOneRR PanVK 3.0 (kbase PanVK, Mesa 26.2.99) | 1.10.3 | the same `vkMapMemory` failure; Mesa also logs `KBASE_IOCTL_MEM_EXEC_INIT failed: Operation not permitted` |

Since a completely different Vulkan driver fails at the same place, the cause is in the
layers all three share on this Android 11 build (the Vulkan wrappers / Wine's arm64ec
memory mapping), not in ARM's GPU driver. Not pursued: it would not tell us anything
about GPU drivers. (An earlier guess in this session that ARM's missing features were the
cause was wrong: the first attempts ran without DXVK installed at all.)

## Linux GPU busy time, measured (2026-12-05 11:40 PST, fresh root)

`vks-busy.sh lin2`: the same Sascha build settings as the Linux baseline (desktop
workload; rebuilt on Hydra in a trixie container, `4415c09`), 2340x1080, GPU pinned at
748 MHz, panfrost fdinfo (`profiling=1`) per engine, window 14-2 s before exit
(`data/linux-busy/`). ARM per queue: "Fragment queue active cycles" and "Non-fragment
queue active cycles" / 748 MHz from the same counter runs as above (arm1, or dwl for
the five corrected samples). All ms per frame:

| Sample | ARM GPU | ARM frag queue | ARM non-frag queue | PanVK frag | PanVK vertex/tiler/compute | PanVK frame | **frag PanVK/ARM** | non-frag PanVK/ARM | (PanVK frag+vt) / ARM GPU |
|---|---|---|---|---|---|---|---|---|---|
| hdr | 30.2 | 30.0 | 0.1 | 30.2 | 0.5 | 31.0 | **1.01** | - | 1.02 |
| pbrtexture | 4.9 | 4.4 | 0.5 | 4.9 | 1.1 | 6.5 | **1.11** | 2.1 | 1.21 |
| ssao | 95.2 | 93.5 | 1.7 | 105.4 | 2.6 | 108.2 | **1.13** | 1.5 | 1.13 |
| deferred | 18.3 | 16.3 | 2.1 | 18.5 | 3.7 | 22.4 | **1.14** | 1.8 | 1.21 |
| bloom | 4.8 | 4.5 | 0.6 | 5.3 | 1.0 | 7.0 | **1.19** | 1.7 | 1.32 |
| computeparticles | 21.5 | 13.6 | 7.9 | 21.3 | 11.6 | 31.2 | **1.57** | 1.47 | 1.53 |
| instancing | 12.8 | 4.5 | 8.3 | 7.2 | 10.6 | 18.3 | **1.59** | 1.27 | 1.38 |
| gltfscenerendering | 9.5 | 7.7 | 1.9 | 12.8 | 3.5 | 16.9 | **1.66** | 1.8 | 1.71 |
| shadowmappingcascade | 39.4 | 38.4 | 2.5 | 66.1 | 3.4 | 70.0 | **1.72** | 1.4 | 1.77 |

Reading:

- **Neither driver overlaps fragment and non-fragment work much.** ARM's two queues add
  up to its GPU active time (e.g. instancing 4.5 + 8.3 = 12.8). PanVK's two engines add up
  to within 0.3-1.7 ms of its frame time. So the GPU is essentially always busy on Linux,
  and the earlier frame-rate column was only slightly pessimistic.
- **Fragment work**: parity to 1.2x in hdr, pbrtexture, ssao, deferred and bloom;
  **1.6-1.7x** in the shadow depth passes (26.7 ms/frame lost, the largest single item),
  Sponza, instancing and the particles' point sprites. That fits the capture leads:
  ARM writes depth (and colour) as AFBC, and its effective tile size and tiler hierarchy
  may differ from ours.
- **Vertex/tiler/compute work** is 1.3-2x slower almost everywhere. It is small in most
  frames but matters in instancing (+2.3 ms) and computeparticles (+3.7 ms; candidate:
  `allow_merging_workgroups` in the JM dispatch).
- Caveat: panfrost's fdinfo time runs from job submission to the hardware until
  completion, so a job waiting in the second job slot is counted as busy. That can
  inflate PanVK's numbers a little; hdr (30.2 vs 30.0) suggests the effect is small.

## Shadow pass: PanVK vs ARM descriptors (2026-12-05 12:00 PST)

`shadowmappingcascade` loses the most fragment time (66 vs 38 ms/frame). One cascade's
fragment job and its draws, from a PanVK trace (`PANVK_DEBUG=trace,sync`, `vks-env.sh`)
and ARM's kbcap capture, compared field by field (`kbcap/fragjob.awk`, addresses
stripped):

- **Same on both**: depth D32 written as **AFBC Tiled** with clean-tile writes, stencil
  not written, depth cleared (`PAN_FB_LOAD_CLEAR`, not preloaded) and stored; effective
  tile size 256; tiler heap 2 MiB chunks, dynamic partitioning; 11 draws per cascade,
  each Malloc-vertex (IDVS), depth Lequal with writes, ZS update "Force Late" (the
  shader discards); textures RGBA8 stored as AFBC (16x16 superblocks, tiled headers,
  the same YTR share); samplers 8x anisotropic with the same mip modes. All the samples'
  textures are RGBA8 KTX on both platforms, so BC emulation plays no part.
- **Different**: tiler hierarchy mask (PanVK 0x1FE at 4096², 0xFF at 2340x1080; ARM
  0xAA); pixel kill "Force Early" (PanVK) vs "Weak Early" (ARM); the unused colour
  target (PanVK RAW8 U-interleaved, ARM linear RGBA8; writes off on both); tie-break
  rule; blend suppress Inf/NaN.
- **Hierarchy mask tested and ruled out**: `PANVK_HIERARCHY_MASK=0xaa` (debug knob, test
  build `/var/tmp/panvk-v9-hm`, verified in a trace: all 1200 tiler descriptors 0xAA):
  shadowmappingcascade 66.08 → 65.93 ms frag/frame, gltfscenerendering 12.77 → 12.79.
  No effect.

So the pass setup is essentially ARM's. The remaining candidates are the shader code
(the depth pass FS is one texture fetch + discard; the vertex shaders) and per-tile
behaviour the descriptors do not show. Next: hardware counters on Linux. Mesa's
`panquick` has no Mali-G57 layout (`perf/database/hardwarelayout` has G77/G78), so it needs
one (HWCPipe/libGPUCounters knows the G57) before PanVK's fragment time can be split into
texture, ALU, load/store and external bandwidth like ARM's.

## Hardware counters on Linux (pfcnt), compared counter by counter (2026-12-05 13:00 PST)

`pfcnt/`: a static tool on panfrost's perfcnt ioctls (`unstable_ioctls=Y`; 200 ms dumps,
the hardware clears on each sample, 64-bit sums), the dump layout from our kernel's
panfrost (job manager, tiler, 2 L2, 19 core slots for shader_present 0x50005), and the
Mali-G57 counter map generated from HWCPipe's own table (`make-g57-map.py` →
`g57-counters.csv`, 151 counters, the names the Android runs print). `pfcnt-run.sh`
mirrors `android-hwc.sh` (12 s window, 748 MHz); `compare.py SAMPLE` prints per-frame
ARM vs PanVK. Data: `data/linux-pfcnt/`. Check: on hdr (parity) GPU active, fragment
active, texture and bandwidth counters agree within 1-12%.

Findings:

1. **Same work, more shader instructions everywhere**: CVT-pipe instructions 3.1-8.4x
   ARM's in every sample (hdr 0.9x is the exception), FMA 1.1-1.9x, and texture-filter
   stall cycles 1.6-10x (the texture unit waiting for the shader). Static stats agree for
   the limiting unit (malioc vs `BIFROST_MESA_DEBUG=statsfull`, cache off:
   shadowmappingcascade's `scene.frag` LS 4.0 both, `depthpass.frag` V/T 0.25 both), but
   Mesa spends extra CVT-pipe work (moves, selects, the discard as compare + branch +
   `DISCARD` + `ATEST`). A compiler-quality item, spread thinly.
2. **Render passes split by PanVK's tiler-heap budget** (the big one for instancing and
   Sponza): instancing's single render pass is cut into two fragment batches every frame;
   the second reloads colour and depth with a full-screen preload shader (FB log
   `modes=2,3`, `ld2`). That is where 2.7x the rasterized quads, the late-ZS quads ARM
   does not have, and the extra writes come from. The cut is `panvk_limit_tiler_batch`
   (estimate vertices x instances x stride against half the heap plan; ARM's heap grows on
   demand). A/B at 748 MHz, 0 GPU faults:

   | Setting | instancing fps / frag ms | Sponza fps / frag ms | Heaven qfps |
   |---|---|---|---|
   | default (heap/2) | 47.4 / 7.12 | 58.7 / 12.82 | 11.13, 11.06 |
   | `PANVK_TILER_BATCH_DIV=1` | 54.8 / 7.24 | 66.6 / 11.11 | 11.24 |
   | `PANVK_TILER_BATCH_BUDGET=0` | **58.9 / 5.40** | **66.1 / 11.13** | **11.57** |

   Without the split, instancing's fragment time is 1.2x ARM's (was 1.6x) and Sponza's
   1.44x (was 1.66x). Heaven +4% is within one run's noise (sd ~1.2 fps per window).
   Turning the budget off risks a heap overflow on heavier frames; a fix would make the
   estimate tighter or let the heap grow (panfrost heap BOs grow on fault).

   **Fixed (Mesa 5bffe19, 2026-12-05 13:20 PST)**: the heap already grows on fault
   (`ALLOC_ON_FAULT`, 2 MiB steps, as ARM's per-submission heap), so the budget is now the
   whole heap VA (estimate unchanged, still pessimistic) and the heap VA is 512 MiB
   (only used memory is committed). Instancing renders one batch per pass, like ARM
   (FB log: 291 passes, 291 batches). Old → new build, same session, 0 faults during runs:

   | | old | new |
   |---|---|---|
   | instancing fps / frag ms | 54.7 / 7.23 | **59.4 / 5.36** |
   | Sponza fps / frag ms | 58.8 / 12.85 | **66.2 / 11.14** |
   | other 7 Sascha samples | | unchanged (computeparticles 28.5 once, repeats 32.0 / 31.2 vs 32.0 / 32.0) |
   | Heaven quick FPS (alternated) | 11.17, 11.14, 11.15 | **11.47, 11.38, 11.21** (+1.8%) |

   The faults in the Heaven session (17) all fall at a run's cap kill, on both builds, at
   the same object as this morning's teardown fault (VA shifted by the 256 MiB the heap
   grew), outside the tiler heap.
3. The shadow pass (1.72x) is neither of these alone: same descriptors as ARM (section
   above), not split, same static shader cost; its counters show the extra CVT work and
   4x texture-filter stalls.

## Heaven: GPU-bound, the two queues serialised (trace, 2026-12-05 16:40 PST)

Question: Heaven's GPU looked only ~66% busy (`heaven-busy.sh` run hb1: GPU-active
cycles / 748 MHz over 15 s). Is the rest CPU/DXVK starvation or driver serialisation?
Tracing kernel `6.18.58-astro-tr2` (`KFRAG=kernel/config/trace.config`: event tracing
only), `heaven-trace.sh` (gpu_scheduler + sched events, `trace-cmd -C mono`), with PF=1
also the pfcnt counters per 200 ms dump and a 100 ms clock/thermal log in the same run;
`heaven-gaps.py` classifies idle gaps (summaries and counter/clock series in
`data/linux-heaven/`; raw traces `ht-ht{1,2,3}.dat` on LivingWall in `~/Build/aref/trace/`).
Run ht3, 12 s, Heaven 11.44 fps:

| | |
|---|---|
| GPU-active cycles (pfcnt, 59 dumps) | **93.8%** of 748 MHz (min 74%, max 96%) |
| fragment / non-fragment queue active | 72.4% / 21.8% |
| a job in a hardware slot (trace, run → done) | **97.1%** |
| fragment / vertex-tiler slot time (trace) | 74.5% / 24.8%, never at the same time |
| clock (devfreq, mfgpll from debugfs), GPU temperature, GPU cooling state | 748 MHz throughout, 43.6-45.7 °C, 0 |
| idle: next job queued, dependencies already signalled (drm_sched turnaround) | 2.9% (13,684 gaps, 96% under 50 µs) |
| idle: CPU had not submitted the next job (starved) | **0.1%** (1 gap) |

**Heaven is GPU-bound; the CPU is not starving it.** The 66% was a measurement error:
hb1's window started a fixed 38 s after Heaven.exe appeared, which on a cold page cache
lands in the loading screens (run ht1: 12.7% busy, bursts every 0.5 s, then 3 s with no
jobs), and a second run (hb2, 56%) ran into qfps's 75 s cap kill. Both scripts now start
from PanVK's frame log (t = 32 s after device creation) and heaven-trace runs with CAP=95.
IRQ-thread latency (hard IRQ wakeup → job_done) is 8 µs median, 0.26 s per 15 s, and the
trace and counters agree within 3%.

Per frame (~172 frames in 15 s): **~51 fragment jobs and ~92 vertex/tiler/compute jobs**.
Every Heaven job depends on the previous job of the other slot (add_dep: each fragment
job on a vertex/tiler fence and vice versa), so the two job slots run strictly in turn:
PanVK JM chains each submission on one queue syncobj. Fragment-job sizes: 58% of jobs
are under 0.5 ms but they are 7% of fragment time; the time is in the 8% of jobs over 5 ms.

Consequences:
- Overlapping vertex/tiler with fragment work is **not** the lever it looks like. The
  24.8% vertex/tiler share is mostly vertex shading on the same shader cores, so overlap
  only fills idle cores. Measured (2026-12-05 17:00, alternated, 748 MHz pinned): default
  11.66 / 11.60, `PANVK_JM_OVERLAP=1 PANVK_OQ_FOLD=1` 11.74 / 11.80 fps (+1.2%; 12-04
  before the batch fix: +3.5%, and +4.6% even ignoring barriers, `../README.md`). Faults
  and sched timeouts in the session fell only at the cap kills, with overlap off (A2) as
  well as on (B2): the known kill-while-in-flight artifact, not an overlap race.
- The rest is fragment work itself (compiler: CVT, textures), as in the Sascha samples.
- Per-job overhead (2.9%) and the CPU are not worth chasing for Heaven.

Clock caveat for all Linux runs: the kernels (`-di1`, `-tr2`) have no `performance`
devfreq governor (arm64 defconfig: only simple_ondemand and userspace), so the scripts'
"pin at 748 MHz" write failed silently. The Sascha measurements still ran at 748 MHz:
vks-busy logged cur_freq every second (all in-window samples 748 MHz), and for the pfcnt
runs, queue-active cycles / fdinfo busy time gives 751-766 MHz for the GPU-bound samples.
The scripts now pin with `min_freq` (works with simple_ondemand).

## Heaven's fragment shaders vs Arm's compiler (2026-12-05 18:00 PST)

Which fragment shaders take Heaven's time, and would Arm's compiler do better on them?
One live Heaven DX11 run on a debug build (`patches/debug-draw-stats-src.diff`) with
`PANVK_FB_LOG` + `PANVK_DRAW_STATS` (every draw: FS, its SPIR-V hash, Mesa's static
stats) + `PANVK_GPU_TIME` (serialized GPU time per batch), ranked with
`../bench/prof/fs-time.py` (529 frames after 30 s, 63.6 ms fragment time per frame,
serialized); a second run dumped the SPIR-V (`MESA_SPIRV_DUMP_PATH`), compiled for
Mali-G57 with malioc 2026.5 (driver r51p0), compared by `../bench/prof/malioc-compare.py`.
Tables: `data/linux-heaven/sh1-fs-time.md`, `sh1-malioc-compare.md`.

| shader | share of frag time | what | Mesa vs Arm (static) |
|---|---|---|---|
| `eef85a15` | 12.1% (7.7 ms) | 640x360 RGBA16F, 1 full-screen draw, 1916 instrs (SSAO-like) | FMA 44.7 vs 45.8 cycles; Mesa 37 regs/1 thread, Arm 64 regs/50% + 34 B spill |
| `0199c470` | 10.1% (6.4 ms) | 640x360 RGBA16F, 1 draw of ~400 blended sprites | equal (varying-bound 2.8) |
| `572c39c9` | 9.1% (5.8 ms) | 1280x720 RGBA16F, 76 draws/frame, depth loaded | A equal; Mesa LS 11 vs Arm 0 (UBO loads) |
| `1eabfffc` | 5.5% (3.5 ms) | 2048x2048 shadow map, 383 depth-only draws/frame, 7 instrs | equal |
| no draws | 4.8% | clears, resolves, preload-only batches | - |
| next 25 | 46% | | arithmetic within ±10%; LS-bound ones: Mesa 5-18 vs Arm 0-1 |

- **Arithmetic is at parity.** Mesa's FMA cycles match Arm's to a few percent on every
  heavy shader; Mesa's extra CVT instructions (e.g. 9.7 vs 0.9) are not on the bound pipe.
  Occupancy is the same or better than Arm's (Arm also runs the big shaders at 50%).
- **The one static difference, UBO loads, does not cost real time.** Mesa pushes 32 words
  of UBO data, Arm up to ~98 uniform registers. `PANVK_UBO_PUSH=128` brings Mesa to Arm's
  level (572c39c9 LS 11 → 1, 4547df3a/29b1d5d5 13 → 3 and two threads, dad5dfb7 18 → 7) but
  Heaven moves 11.58 → 11.72 fps (+1.2%, 2 alternated runs each, within noise), as
  `PANVK_UBO_PUSH=64` did on 12-04. The static model over-weights these loads.
- Static "if Arm's cycles" estimate for the top 30: 53.1 → 43.7 ms/frame, but almost all of
  that is the LS term just measured to be worth ~1%. **The compiler is not where Heaven's
  remaining fragment time is.**
- What the time is: half-resolution RGBA16F effects (the SSAO-like pass runs 2.4x over its
  static ALU bound at one thread per core; the sprite pass is overdraw plus fixed-function
  RGBA16F blending, `bs=0` in the blend-path log), 76 lighting draws at 720p, and a
  2048² depth-only shadow map. Next questions are memory-side: AFBC on the shadow-map
  depth (ARM's choice in the kbcap captures), RGBA16F blend bandwidth, and the 4.8% of
  batches that only clear/resolve/preload.

## Heaven's shadow map: AFBC already, but split by query ends (2026-12-05 18:15 PST)

FB log with depth/stencil formats and modifiers (debug patch above, `zf= sf= zmod=`):
- Heaven's 2048² shadow map is **Z24S8, written as AFBC** (modifier `0x800000000000341`:
  16x16 superblocks, sparse, tiled, solid-colour), like ARM's shadow depth in the Sascha
  captures. Nothing to change there. DXVK asks for depth CLEAR and stencil LOAD each
  frame, so the stencil half is read back (same on any driver).
- But PanVK ran the pass as **two fragment jobs per frame**: all ~687 draws (depth
  cleared, 4.3 ms), then an **empty batch** that reloads depth and stencil and stores them
  again (1.44 ms, ~2% of fragment time). Nothing between the two in the log: the batch is
  closed after the last draw by a query end (`vkCmdEndQuery` closes the JM batch unless
  `PANVK_OQ_FOLD=1`), and `CmdEndRendering` then opens a new batch for the final store
  (it allocates an FB descriptor when a load is "always"), which spills a full reload.
- With `PANVK_OQ_FOLD=1` the shadow pass is one batch (632 of 632 `first=1 last=1`), and
  draw-less batches drop from 3.03 to 1.00 ms/frame; serialized fragment time 63.6 →
  61.6 ms/frame. Live, alternated, 748 MHz pinned: default 11.57 / 11.49, OQ_FOLD alone
  **11.90 / 12.00 fps (+3.6%)**.

`PANVK_OQ_FOLD` is opt-in since 12-04 (Mesa b6b73d9, patch 0028): sampled CTS was clean
apart from one non-reproducing flake, and the soak before making it default was cut
short. Making it default needs that soak (query_pool, pipeline statistics, conditional
rendering). Without folding, `CmdEndRendering` could also skip the extra batch when the
current one already stored everything (its spill store is the final store when no
draws follow); that would fix the shadow pass for any query pattern.

## Switch sweeps (2026-12-05 evening and night)

Method: one test build carries every candidate change behind an environment switch, and
`xmatrix.sh TAG CONFIGS` runs every config unattended on the Astro: the 5 Sascha samples
with the largest gaps (vks-busy.sh, 748 MHz, fragment and vertex/tiler ms per frame from
fdinfo) and, with `HEAVEN=N`, N Heaven quick-FPS windows, plus new panfrost faults per
config. Candidates come from ARM's captures; `kbcap/fielddiff.py ARM_DUMP PANVK_DUMP`
lists every descriptor field whose values differ between the two drivers' dumps of the
same sample. Data: `data/sweeps/`.

**Round 1** (`xm-round1.cfg`, build `panvk-v9-x`, 16 configs, 0 faults):

| config | shadowmappingcascade frag ms | Sponza frag ms | others |
|---|---|---|---|
| base (3 repeats) | 66.05-66.17 | 11.09-11.13 | |
| `PANVK_X_WEAK_KILL=1` | **42.68** | **7.90** | unchanged |
| `PANVK_V9_NO_FPK=1` (control) | 98.63 | 15.26 | ssao +3% |
| `PANVK_JM_OVERLAP=1` | 66.85 | 11.04 | ssao frag +7% |
| `BIFROST_MESA_DEBUG=nopsched` | 68.37 | 11.84 | |
| `BIFROST_MESA_DEBUG=noidvs` | broken (nothing drawn) | | |

Within noise (±1%): JM compute `allow_merging_workgroups` (`PANVK_X_MERGE_WG`), weak
early ZS *update*, `PANVK_UBO_PUSH=128`, `PANVK_TLS_PER_BATCH`, incremental tiler heap,
shader cache off, `nopreload`, `PAN_RA_SPILL32=8`.

**Weak early pixel kill (Mesa aa7bb16, default since 21:10).** For draws whose ZS update
is force late (discard or coverage writes), PanVK set the pixel kill to force early, which
has to wait for the pending late updates of earlier fragments at the pixel. ARM's captures
use weak early kill on every such draw and force early otherwise (smc: 55 of 55
discarding draws; gltf, deferred, instancing, ssao: same rule). `pan_earlyzs.c` now does
the same; `PAN_EARLYZS_FORCE_KILL=1` restores the old choice. Fragment ms per frame vs
ARM: shadowmappingcascade 66.1 → 42.7 (ARM 38.4), Sponza 11.1 → 7.9 (ARM 7.7); fps 14.3 →
21.5 and 67 → 86. CTS, 38,847 depth/stencil/discard/demote/occlusion/early-fragment cases
(`wk-cases.txt`), off vs on: identical per case (15,182 pass, 110 crash = the existing
`pan_image_view_get_s_plane` stencil-resolve assertion), 0 GPU faults. Heaven
(alternated): 11.45 / 11.71 → 11.81 / 11.97 fps (+2.7%).

**Round 2: kernel L2 flushes** (test panfrost module from the -tr2 tree with a runtime
`xflush` parameter, installed in `/lib/modules/6.18.58-astro-tr2/updates/`; 0 = upstream
clean+invalidate at job start and end, 1 = end clean only, 2 = 1 + start invalidates the
shader-core caches only, 3 = no end flush). All 5 samples within ±1% in every mode;
Heaven 11.83 / 11.90 / 11.84 / 12.07 / 11.76 fps (modes 0, 1, 2, 3, 0), inside the
run-to-run spread. Not a lever (the counters' flush-wait cycles were already small). The
faults in this session fall at Heaven's cap kill in every mode, mode 0 included (the
known teardown artifact), more often after the unsafe modes.

**Field diff, ARM vs PanVK** (computeparticles and shadowmappingcascade): besides the
pixel kill, ARM differs on every draw or framebuffer in: colour RT dithering (ARM off),
AFBC reverse issue order (ARM off, same 256-pixel tiles and 16x16 superblocks), blend
suppress Inf/NaN (ARM on), tie-break rule (ARM `0_IN_180_OUT`), allow rotating primitives
(ARM off; gallium's panfrost decides per draw, PanVK v9 JM leaves the genxml default on),
flush-to-zero mode (ARM preserves subnormals). computeparticles' remaining fragment gap is
its alpha blend (`src_alpha + dst_alpha`, no fixed-function form): both drivers use a blend
shader, ARM folds the blend into the fragment shader in fp16 (`LD_TILE` + `BLEND`). Heaven's
blends are all fixed-function, so that is parked.

**Round 3** (`xm-round3.cfg`, build `panvk-v9-x2` = weak kill default + switches +
`PAN_ATEST_EARLY`, 3 Heaven windows per config, run 1 warms the config's own shader cache):

| config | Heaven fps (runs 2, 3) | samples |
|---|---|---|
| base / base2 | 11.63, 11.76 / 11.74, 11.80 | smc 42.9, Sponza 8.0, particles 21.4 / 11.6, instancing 5.4 / 10.9, ssao 105.6 ms |
| `PAN_ATEST_EARLY=1` (ATEST at shader start when nothing later changes coverage) | 11.79, 11.93 | all within ±0.5% |
| `PAN_RA_SPILL32=8` / `32` | 11.69, 11.84 / 11.86, 11.88 | instancing vertex/tiler 10.9 → 12.4-12.5 ms (worse) |
| `PANVK_UBO_PUSH=128` | 11.72, 11.84 | within noise |
| `PANVK_JM_OVERLAP=1` | 11.77, 11.61 | ssao frag 105.6 → 111.9, Sponza fps 85 → 73 (worse) |
| `DXVK_CONFIG=d3d11.relaxedBarriers=True` | 12.00, 11.54 | (Vulkan samples unaffected) |

No winner: every Heaven mean sits within 0.15 fps of base (the per-window sd is 1.1 fps).
shadowmappingcascade is bimodal on every build (42.9 or 39.7 ms frag, fps 21.1 or 22.7),
which is why some rows show 39.7. Faults: the Heaven cap-kill page faults/resets in all
configs, base included.

**Round 4** (`xm-round4.cfg`, build `panvk-v9-x3`, the five field-diff switches, 2 Heaven
windows each): no effect. Heaven base 11.80 / 11.80, base2 11.72 / 12.04; no dither 12.02 /
11.78, AFBC reverse order off 11.72 / 11.69, tie-break `0_IN_180_OUT` 11.92 / 11.86, blend
suppress Inf/NaN 11.69 / 11.72, rotating primitives off 11.90 / 11.84, all five 11.75 /
11.87. Every sample's fragment and vertex/tiler ms within ±1% of base. (The fps column jumps
between pacing modes, e.g. instancing 51 or 59 and Sponza 73 or 84, with the same busy ms.)
These descriptor differences are not where ARM's time goes.

**Round 5: counters on the weak-kill default** (`pfcnt-run.sh wk`, data
`data/linux-pfcnt/pf-wk-*`, `PFTAG=wk pfcnt/compare.py SAMPLE`). Per frame, PanVK / ARM:

| sample | exec core cycles | FMA instr | CVT instr | SFU instr | fragment warps |
|---|---|---|---|---|---|
| shadowmappingcascade | 1.16 | 1.37 | **2.95** | 1.36 | 1.05 |
| gltfscenerendering | 1.17 | 1.20 | **2.73** | 1.06 | 1.40 |
| computeparticles | 1.47 | 1.41 | **8.46** | 1.07 | 1.17 |
| instancing | 1.28 | 1.33 | **3.11** | 1.41 | 1.58 |
| ssao | 1.13 | 1.00 | **3.41** | 1.62 | 1.34 |
| deferred | 1.24 | 1.08 | **3.69** | 1.60 | 1.53 |
| bloom | 1.27 | 1.88 | **5.51** | 1.40 | 1.33 |
| hdr | 1.01 | 1.07 | 0.91 | 1.16 | 1.28 |
| pbrtexture | 1.19 | 1.10 | 1.66 | 1.14 | 1.33 |

Two patterns. (1) The CVT pipe (moves, immediates, conversions) runs 3-8x ARM's count
on 7 of 9 samples, even where FMA counts are equal (ssao 173.3 M both). (2) 1.3-1.6x the
fragment warps for about the same early-ZS quads: PanVK's warps are less full.

**Where the CVT instructions come from** (`data/sweeps/smc-disasm.log`, Mesa's
shadowmappingcascade shaders vs ARM's in `kbcap/smc`). Every texture lookup in Mesa's
code carries 5-7 extra CVT-pipe instructions: the constant texture handle is built with
`IADD_IMM r, 0x0, #0x8010802` and moved with a zero into a register pair for the
descriptor operand, the layer index is reconverted (`U32_TO_F32`) inside every unrolled
PCF branch, and the coordinates are copied into staging registers with `MOV.i32`. ARM's
compiler passes the descriptor as a 64-bit FAU pair (`TEX_SINGLE ... @r52:r53:r54, u6`,
no moves), and fuses the discarding depth pass's varying load and texture lookup into
one `VAR_TEX_BUF_SINGLE` instruction, which Mesa's Valhall backend has in `ISA.xml` but
never emits (`unused="true"`). Both are compiler features rather than switches: the
first needs the driver to push per-shader constant descriptor handles into FAU (or a
way for the compiler to request constant FAU slots), the second new Valhall codegen
plus a fusion pass (Bifrost's `bi_optimizer_var_tex` is the model). These are the
largest remaining leads for the fragment gap.

**Round 6** (`xm-round6.cfg`, build `panvk-v9-x4`, candidates from `fielddiff.py` on
instancing/ssao/gltf/deferred, `data/sweeps/fielddiff-r4.md`; 3 Heaven windows):

- `PANVK_X_REORDER=1`: **allow primitive reorder** with ARM's rule, read off its draws
  (`kbcap/drawrule.py`): set exactly on opaque (FPK-allowed) draws that write depth with
  a real depth test and resolve ZS force early; off for no-depth-write, depth-always and
  discard/coverage draws. No Mesa driver sets this bit. Sponza fragment 8.06 → **7.69 ms**
  (ARM 7.7; repeated in the combined config, 7.71), fps 84 → 87; other samples and Heaven
  (11.74 / 11.59 / 11.93 vs base 11.49-11.92) unchanged.
- `PANVK_X_NO_ROUND=1` (blend "round to FB precision" off, as ARM): no effect.
- `PANVK_TILER_HMASK=0xaa` (ARM's mask): computeparticles vertex/tiler 11.4 → 10.25 ms,
  but deferred's frame time 22.6 → 25.6 ms with the same busy times; Heaven 11.83 / 11.91.
  Mixed, left off.

**Round 7: CTS for round 6** (`chain-r7.sh`, `r7-cases.txt` = the weak-kill depth cases +
1/6 of `pipeline.monolithic.blend`/`logic_op` + draw/rasterization/fragment-operations,
44,793 cases): off, reorder and no-round identical per case (19,822 pass, 27 fail,
110 crash, 3 missing in all three), 0 GPU faults. **Primitive reorder is now the default:
Mesa 5784c46** (`PANVK_V9_NO_REORDER=1` restores the old behaviour).

**Round 8: tight varying packing** (`PAN_VARY_PACK=1`, build `panvk-v9-x5`, working tree
only, not committed). `pan_build_varying_layout_compact` aligns each generic varying to
the next power of two of its size, so a vec3 fp32 takes 16 bytes: instancing writes
76 bytes of varyings per vertex where ARM writes 60 (`Vertex attribute stride` in the
dumps). The switch aligns to the component size instead (the 92-byte vertex stride was
never 16-aligned anyway). CTS (`r8-cases.txt`: linkage, interpolation, interface
matching, 1/10 vertex input, transform feedback, instanced/basic draws, 9,149 cases):
identical per case, 0 faults. Vertex/tiler ms per frame, base → vpack (→ vpack + reorder):
instancing 10.87 → 10.17 (9.97), Sponza 3.15 → 2.80 (2.74), deferred 3.75 → 3.17 (3.11),
ssao 2.88 → 2.55, smc 4.00 → 3.90 (3.47); instancing fragment 5.39 → 5.12. Heaven 11.92 /
11.77 (vpack), 11.91 / 11.90 (both) vs base 11.75 / 11.76, base2 11.89 / 11.57: about +1%,
at the edge of the noise. Candidate for the next default.

**Screenshots** (`vk-shot.sh NAME DELAY SAMPLE [env]`: one sample, or Heaven DX11, in a
private headless KWin, spectacle of the virtual output; `shotcmp.py` makes old | new | diff
strips): 9 samples and Heaven, x5 build without and with reorder + tight varyings. Sponza,
deferred, ssao, hdr, pbrtexture identical or nearly (mean |diff| <= 1); the others differ
only where things move (rotating rocks, particles, bobbing ship, swaying leaves). No
artifacts in any, Heaven included.

**New default (2026-12-06 09:06): weak kill + primitive reorder + tight varyings.**
Mesa 5784c46 (patch 0032) and e5cc8c5 (patch 0033, `pan_build_varying_layout_tight`, PanVK
v9 only; gallium keeps the compact layout); Astro `/var/tmp/panvk-v9` -> `panvk-v9-vp`.
Round 9 (`xm-round9.cfg`), default vs its own control (`PANVK_V9_NO_REORDER=1
PANVK_V9_NO_VARY_PACK=1`): Sponza fragment / vertex 7.34-7.63 / 2.62-2.74 vs 8.03 / 3.13
ms, instancing 5.15 / 10.14 vs 5.39 / 10.99, deferred vertex 3.08 vs 3.78; Heaven 12.18,
11.99, 11.96, 11.90 vs 11.84, 12.18 (flat). Faults only at Heaven cap kills (timestamps
match the window ends).

**Constant texture handles as FAU pairs** (`PAN_FAU_PAIR=1`, build `panvk-v9-fp`,
experiment in `va_lower_constants.c`): when both 32-bit halves of a split 64-bit source
(the TEX descriptor handle) are constants, they go to an aligned FAU pair, which
`va_lower_split_64bit` takes as is: `TEX_SINGLE ... [r12^:r13^]` plus 2-3 moves becomes
`TEX_SINGLE ... u4`, ARM's form. Instructions over all shaders of a sample: ssao 804 →
729 (the SSAO pass 174 → 124), shadowmappingcascade 981 → 946, Sponza 686 → 678,
instancing 801 → 797 (`data/sweeps/fp-disasm/`). Timing (round 10) and CTS (round 11,
33,222 texture/sampler cases) queued.

Round 10 (`xm-round10.cfg`): fragment ms base → FAU pairs: computeparticles 21.41 → 20.24,
ssao 104.94 → 103.23, Sponza 7.63 → 7.53, instancing and deferred unchanged (smc landed in
its faster mode, 39.5 ms, not comparable); Heaven 11.87 / 11.94 / 12.17 vs base 12.02 /
12.11 / 12.07 and base2 11.67 / 11.65 / 11.79 (noise). Round 11 CTS (`chain-r11.sh`, 33,222
cases: half of `texture.*` and the GLSL texture functions/gather, samples of sampler,
shader_access, descriptor_buffer): identical per case (12,466 pass, 255 fail both), no
faults with the change (1 in the control run). Screenshots (`VKSHOT_ICD=... vk-shot.sh`,
8 samples + Heaven, `PANVK_V9_NO_FAU_PAIR=1` vs default): identical where nothing moves,
no artifacts. **Default since 2026-12-06 11:47: Mesa a8bc7d0 (patch 0034)**, gated by a new
compiler input `fau.promote_immediate_pairs` that only PanVK v9 sets (gallium unchanged);
Astro `/var/tmp/panvk-v9` -> `panvk-v9-fp2`.

What remains in the SSAO pass: 2 moves per lookup that copy the (x, y) coordinate into a
consecutive register pair for the staging source, since the same offsets are combined in
a grid (`data/sweeps/fp-disasm/`). Removing those means computing each coordinate pair in
place (RA/scheduling), a larger job; the fused `VAR_TEX` path is the other open lead.

## Conclusion (updated 2026-12-05 11:45 PST with the Linux busy times)

Per the decision rule in `../android-reference.md`, at the same 748 MHz clock:

- **Pure fragment/texture work is at parity**: `hdr` 1.04x, and `deferred`, `pbrtexture`,
  `bloom` within 1.25-1.5x. Heaven DX11 is fragment-bound (README 2026-12-04), so for
  the bulk of Heaven's frame there is limited driver headroom left, on the order of
  10-30%, most likely in bandwidth (AFBC on more targets, TE) and compiler quality
  rather than job handling.
- **No workload type is far behind** (corrected 2026-12-05 morning; the overnight
  version said 2.5-4x, but the Android builds of those samples ran a lighter workload).
  Like for like: SSAO 1.15x, instancing 1.47x, compute (`computeparticles`) 1.49x,
  depth-only/shadow passes (`shadowmappingcascade`) 1.80x, Sponza 1.82x. The largest
  remaining gaps are shadow/depth and Sponza. The job capture gives concrete leads: JM
  compute never sets `allow_merging_workgroups`; ARM writes shadow depth, every RGBA8
  target and the swapchain as AFBC.
- **Compiler or texturing**: glmark2 `terrain` runs 1.7x faster on ARM's
  GLES. ARM's counters show it texture-heavy (texture 52%, arithmetic 37%), so this is
  either Mesa's Valhall compiler or texture sampling; the Linux counters will decide.
- **Heaven itself could not be run on Android** (table above), so there is no direct
  DX11 number for ARM's driver on this phone.

The busy-time measurement (section above) confirms these ratios: the GPU is fully
busy on Linux. Split per queue, the clearest targets are **fragment work in depth-only
passes and Sponza (1.7x)** and the vertex/tiler/compute queue (1.3-2x).

## After the restore (Linux side, to complete the comparison)

1. ~~GPU busy time per frame on Linux~~ done (2026-12-05, section above). Still open:
   the same hardware counters as `hwc-summary.py` on panfrost (perfcnt), to split the
   fragment gap into bandwidth, texture and ALU.
2. `PANVK_FB_LOG`/trace for `shadowmappingcascade` and `computeparticles`: compare
   AFBC on the shadow map, hierarchy mask, compute task split and merging with the
   captured ARM descriptors (`kbdecode` output on Hydra in `~/Build/panvk-v9/kbcap/`).
3. Try `cfg.allow_merging_workgroups = cs->info.cs.allow_merging_workgroups` in the JM
   dispatch; measure `computeparticles` and vkpeak.
4. glmark2 at 1080x2009 off-screen; dump terrain's shaders (`MESA_SHADER_DUMP_PATH`,
   `BIFROST_MESA_DEBUG=shaders,statsfull`) and compile them with `malioc` (Arm
   Performance Studio 2026.5, `~/Build/aref/arm-perfstudio`, Mali-G57 target) to compare
   cycles/registers with Mesa's compiler. Same for Heaven's DXVK shaders
   (`DXVK_SHADER_DUMP_PATH`, the earlier capture was on the old root).
5. Khronos Vulkan-Samples performance samples on Linux with the same counters, keeping
   in mind TE flatters static scenes.
