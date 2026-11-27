# Video decode on the Astro: stock reference (V0), plan, V1 pre-flash check (2026-11-26)

Goal (user, 2026-11-26): video playback that works well, with hardware
decode for the codecs sites like YouTube use, and Firefox hardware
acceleration (compositing and video).

Sources: vendor 4.14 tree (`astro-kernel`: `arch/arm64/boot/dts/mediatek/mt6873.dts`,
`drivers/media/platform/mtk-vcodec/`, `drivers/clk/mediatek/clk-mt6873-pg.c`,
`clk-mt6873.c`), mainline v6.18.58 (`build/src`), linux-firmware
`mediatek/mt8192/scp.img` (= Debian `firmware-mediatek` 20250410-2,
sha256 `dca6999e…`), live reads on kernel #29 (single registers, read only).

## Stock vs mainline

| Item | Stock Android | Mainline 6.18 |
|---|---|---|
| Decoder HW | VDEC LAT @0x16010000 (SPI 426) + CORE @0x16025000 (SPI 425), vdecsys_soc @0x1600f000, vdecsys @0x1602f000 | same blocks: `mediatek,mt8192-vcodec-dec` with `mtk-vcodec-lat` / `mtk-vcodec-core` children, same reg/IRQ |
| Control path | **VCU**: `mediatek-vcu` node, the userspace `vpud` daemon with proprietary libraries drives the hardware | **SCP** remoteproc with the ChromeOS firmware (`mtk_scp`, `mtk-vcodec-dec` over SCP IPI) |
| API | V4L2 stateful (vendor) | **V4L2 stateless** (request API): H264_SLICE, VP8_FRAME, VP9_FRAME; capture format MM21 (MediaTek 16x32 tiled NV12) |
| Encoder | VENC @0x17020000, VCU | `mediatek,mt8192-vcodec-enc` over SCP (H.264) — not in V1 |
| IOMMU | M4U, larb4/larb5 ports | `iommus` in mt8192.dtsi; Kconfig needs MTK_IOMMU+MTK_SMI, the driver never calls them |
| VDEC clock | `vdec_sel` top 546 MHz (clk-mt6873.c freq table 546/416/312/218.4) | `vdec_sel` ← mainpll_d4 = 546 MHz |

Codecs the SCP firmware decodes (`asurada_scp_v2.0.20536+a3bcde3e`,
strings): **H.264, VP8, VP9** (lat+core); H.264 encode. No HEVC/AV1 in
this firmware (the MT6873 hardware decodes HEVC under stock VCU, but no
mainline-compatible firmware offers it). The driver reads the codec list
and 4K capability from the firmware at open.

For YouTube: VP9 is the main format (all resolutions); H.264 up to 1080p;
AV1 only when the browser advertises it (then it is software dav1d), so
AV1 is switched off in the browser for YouTube to serve VP9.

## V0 reads (2026-11-26, kernel #29, read only)

- SPM `PWR_STATUS` 0x1000616c / `_2ND` 0x10006170 = `0xF8340BFF`: bits
  15/16/17 (VDEC/VDEC2/VENC) clear. `VDE_PWR_CON` 0x1000633c,
  `VDE2` 0x340, `VEN` 0x344 = `0x1112` each (ISO, CLK_DIS, SRAM_PDN + ack,
  no PWR_ON): **all video domains off at handover** → probe is a first
  power-on.
- SCP: infra CG0 status 0x10001090 bit 4 clear (`infra_scpsys` clock
  running), but SCP SRAM power-down regs 0x1072102C, 0x10721080,
  0x107210C0/C4/C8 = `0xFFFFFFFF` and SRAM 0x10500000.. = 0: **the SCP is
  off and empty** (LK never loads it; the `scp-lk` node only records the
  core status LK writes). mtk_scp's first load is a cold start.
- MT6359P vcore: `BUCK_VCORE_DBG0` 0x1526 = `0x407f`, ELR0 0x152c =
  `0x7f` (encoding not decoded: vcore is SPM/DVFSRC-driven; with no DVFSRC
  driver the DRAM stays at the 4266 Mbps top shuffle, which stock pairs
  with the top vcore level that the 546 MHz VDEC point also uses). Checked
  in practice by bit-exact decode tests (V1 step 4), not assumed.
- 0xa12 = `0x21e0`.

## Register/sequence audit

- **VDEC/VDEC2 power domains**: mainline `mt8192-pm-domains.h` =
  vendor `spm_mtcmos_ctrl_vde/vde2`: PWR_CON 0x33c/0x340, status bits
  15/16, SRAM_PDN bit 8 / ack bit 12, bus protect INFRA MM
  SET 0x2d4 / CLR 0x2d8 / STA1 0x2ec bit 24 then bit 25 for VDE; VDE2 has
  no bus protect in either. VENC (0x344, bit 17, bits 26/27) also equal,
  left out of V1.
- **SCP**: mainline MT8192 SCP = stock SCP (SRAM 0x10500000 1 MiB
  `scp_sramSize`, cfg 0x10720000, IPC SPI 435: stock DTB). `mtk_scp`
  (unmodified v6.18.58, pinned) on load: core 0 reset assert
  (cfg+0x10004), SCP2SPM IPC clear (cfg+0x4094 = 0xff), L2TCM/L1TCM/CPU0
  SRAM power-on (cfg+0x10C0/C4/C8, 0x102C, 0x1080), firmware ELF copied to
  SRAM and DRAM, reset release. Stop: SRAM off, SCP watchdog off. All SCP
  internal registers.
- **SCP DRAM**: the firmware's `.image.RW.dram` segment is linked at
  **physical 0x50000000** (readelf), so the pool must be exactly there
  (Asurada: `scp@50000000` 0x2900000 no-map). Free in LK's map: mblocks
  in `/reserved-memory` on #29 leave 0x4d100000-0x5feff000 untouched
  (ram_console/pstore/minirdump end at 0x4d100000; next is the CONSYS EMI
  at 0x60000000); LK scratch 0x4e000000-0x56000000 is boot-time only and
  the kernel/ramdisk/DTB load areas end at 0x4bcfffff; the Cosmo carries
  the same reservation and LK accepted a new no-map reservation here
  before (dispfb1).
- **Firmware behaviour**: a ChromeOS black box. On Asurada it runs on the
  same SoC family with the same MT6359P PMIC. It calibrates its own
  ULPOSC (`clock_ulposc_process_cali`) and hosts VDEC/VENC/MDP services
  and a cros-ec rpmsg channel (no child node here, so unused).
- **No IOMMU**: as the display (Stage 3): larbs at power-on bypass,
  `iommus` dropped, vb2-dma-contig buffers from CMA (256 MiB at
  0xed800000, below 4 GiB; the driver sets no DMA mask → 32-bit). 4K
  VP9 needs ~13 MiB per MM21 frame plus references: ~200 MiB worst case;
  1080p needs ~50 MiB. If CMA runs short, `cma=` goes up later.
- **Kconfig**: `VIDEO_MEDIATEK_VCODEC` depends on `MTK_IOMMU` and
  `MTK_SMI`; both are built as modules that never bind (m4u, smi_common,
  all 15 larbs disabled). Nothing outside `drivers/iommu` and
  `drivers/memory` tests either symbol. `mtk_jpeg` gets built alongside
  (defconfig); the DT has no JPEG node.

## Plan

- **V1 (kernel)**: SCP + VDEC/VDEC2 domains + decoder, modules
  blacklisted, loaded by hand. Pass = SCP boots the firmware, `/dev/video*`
  + `/dev/media*` appear, `v4l2-ctl` lists H264/VP8/VP9 and MM21, and
  GStreamer `v4l2slh264dec` / `v4l2slvp9dec` / `v4l2slvp8dec` decodes are
  bit-exact against software decodes.
- **V2 (rootfs)**: blacklist off (autoload), firmware and GStreamer in
  gemini-debian, CMA sizing for 4K, power check (VDEC off when idle).
- **V3 (player)**: a GStreamer path to the screen (KWin, dmabuf/GL),
  YouTube through yt-dlp; frame-drop and CPU measurements at
  720p/1080p VP9 and H.264.
- **V4 (Firefox)**: (a) WebRender on panfrost (HW, not software) and
  the dmabuf/GL paths; (b) video: Firefox on Linux decodes in hardware only
  through VA-API, so a VA-API driver over V4L2 stateless is needed:
  `libva-v4l2-request` (megi's, with masterxq's MM21 fork for the
  mtk-vcodec-dec: MM21 export, vaGetImage detile) and Mozilla bug 2080696
  (RDD sandbox: broker `/dev/media*` for M2M decoders, allow the four
  request-API ioctls; not landed upstream, backported to 153 ESR in
  masterxq/pocket-debs#22). Disabling the sandbox
  (`MOZ_DISABLE_RDD_SANDBOX=1`) is only for test runs. Open: whether
  Firefox can display MM21 dmabufs (a DRM modifier) or needs the copy path.
- **V5**: encoder (VENC), optional.

## V1 pre-flash check (2026-11-26)

Image `boot-v1.img` sha256
`d42450bda5915d578c3267cf78c8dbf8efd669e782d775cd42b3cca644349021`
(on livingwall `~/Build/astro-backup/boot-v1.img`, sha256 checked
there). Image.gz `d416c3f3…`, DTB `881a5cce…`. Release `6.18.58-astro`
(uname will show #30). Config vs #29 (`/proc/config.gz`, `diffconfig`):
modules only — `MTK_IOMMU` n→m, `MTK_SCP` n→m, +`MTK_SMI` m,
+`RPMSG_MTK_SCP` m, +`VIDEO_MEDIATEK_VCODEC` m (+`_SCP` y),
+`VIDEO_MEDIATEK_JPEG` m; no built-in change.

Rootfs (done, synced): this build's module tree at
`/lib/modules/6.18.58-astro` (depmod), #29's tree kept as `.k29`;
`/etc/modprobe.d/astro-video.conf` blacklists `mtk_scp`,
`mtk_vcodec_dec`, `mtk_vcodec_dec_hw`; apt: `firmware-mediatek`
(`/lib/firmware/mediatek/mt8192/scp.img` = linux-firmware, sha256
matches), `gstreamer1.0-plugins-bad`, `gstreamer1.0-tools`, `v4l-utils`.

Changes:
- DT: `/reserved-memory/scp@50000000` (0x2900000, no-map,
  shared-dma-pool); `&scp` okay, `firmware-name =
  "mediatek/mt8192/scp.img"`, `memory-region`, no pinctrl, no cros-ec
  child; spm: VDEC (15) + VDEC2 (16) under DISP (VENC still deleted);
  `&vcodec_dec` okay with `iommus` deleted on the node and both children.
- Guard (`bin/build-boot-img.sh`): spm domains exactly AUDIO, CONN,
  MFG0-6, DISP, VDEC, VDEC2 (DISP's only child VDEC, VDEC's only child
  VDEC2, no domain-supply there); SCP and decoder only `=m`; `mtk_scp.c`
  pinned; SCP firmware name and pool (0x50000000 +0x2900000 no-map)
  checked; decoder needs the SCP and has no `iommus`; m4u, smi_common,
  every larb and the encoder must be disabled.

What runs at boot that did not before:
- scpsys powers VDEC and VDEC2 on at probe (vendor-equal sequence, first
  power-on) and enables their clocks (`vdec_sel`, vdecsys_soc/vdecsys
  gates). They stay on until the decoder module binds (pd_ignore_unused),
  then follow its runtime PM.
- The kernel reserves 41 MiB at 0x50000000.
Nothing else: SCP and decoder are blacklisted.

What runs when I load the modules by hand (after the boot checks):
- `modprobe mtk_scp`: SCP clock, SCP SRAM power-on, firmware load,
  core 0 release; the firmware starts on the SCP and answers the IPI
  init.
- `modprobe mtk-vcodec-dec`: VDEC/VDEC2 clock and power via runtime PM,
  `/dev/video0` + `/dev/media0`.

Risk flags: a new firmware running on a coprocessor that has never run
under Linux here (ChromeOS black box: ULPOSC calibration, SCP-to-SPM
IPC); two new power domains on at boot; a new no-map reservation
(accepted before at 0x70000000 and on the Cosmo at 0x50000000). If
scpsys fails to power VDEC, its probe error removes every domain
(display, GPU, Wi-Fi, audio) for that boot: SSH over USB still works.
No PMIC write from Linux, no rail, no regulator, no watchdog change, no
panel change.

Escapes: power-key reset (STRUP_CON12 untouched: 0xa12 read after) and
watchdog (unchanged).

Checks after the flash (mine, over SSH; nothing needs hands):
1. 0xa12 = 0x21e0; uname #30; `dmesg`: no oops, `scpsys` with no
   error, genpd shows `vdec`/`vdec2` on; Wi-Fi, desktop, audio up.
2. `modprobe mtk_scp`: remoteproc `running`, firmware version line, no
   SCP watchdog IRQ; 0xa12 again.
3. `modprobe mtk-vcodec-dec`: `/dev/video*`, `/dev/media*`;
   `v4l2-ctl --list-formats-out` / `--list-formats`; vdec domains off
   when idle.
4. Decode tests (no display): H.264, VP8, VP9 clips through
   `v4l2sl*dec`, per-frame MD5 against the software decoder (`avdec_*`
   / libvpx), 1080p and 4K VP9 timing.
Pass: 1-4. Fail: no boot / hang (escapes), 0xa12 changed, scpsys error,
SCP crash or watchdog, decode mismatches, any oops.

## V1 result (2026-11-26): kernel side up, first decode hangs the SCP

Flashed `boot-v1.img` (uname #30), user: booted.
- PASS: 0xa12 = 0x21e0 (after boot, after each module load); pool at
  0x50000000 (41 MiB, nomap); scpsys: VDEC/VDEC2 on, no error; Wi-Fi,
  desktop, audio up.
- PASS: `modprobe mtk_scp` → "SCP is ready. FW version
  asurada_scp_v2.0.20536+a3bcde3e", remoteproc running, cros-ec-rpmsg
  channel announced (no driver).
- PASS: `modprobe mtk-vcodec-dec` + `mtk-vcodec-dec-hw` (the blacklist
  also stops the hw module, which the LAT/CORE children need: open gave
  EINVAL until it was loaded) → `/dev/video0` "MT8192 video decoder",
  `/dev/media0`; OUTPUT S264 / VP8F / VP9F 64x64-2048x1088 (firmware
  says no 4K), CAPTURE MM21.
- FAIL: first decode (GStreamer v4l2slh264dec, 1080p H.264). Init IPI
  works, the decode-start IPI (msg A001) never returns: "SCP watchdog
  timeout", remoteproc recovers the SCP, then "scp ipi 14 ack time out",
  "Unrecoverable error on buffer". Host unaffected (no oops, 0xa12 same).
  Repeatable.

Where the SCP stops (recovery disabled, SCP SRAM read via /dev/mem mmap,
`tools`-less: /var/tmp/vt/memdump.py):
- SCP console (SRAM 0x58ad0): clean boot only ("Inits done", "idle task
  started"), no panic line.
- core0 cfg 0x10730000: MON_PC 0x26fae = idle task wfi; **PC_LATCH
  0x18e0 / LR_LATCH 0x19724** = a register-read helper called from a poll
  loop (0x19716: up to 0x100000 reads of unit register 0x3a, bit 0, after
  a write to register 6 of the same unit; a timeout path exists but the
  SCP watchdog expires first).
- Register map from the firmware's runtime struct (SRAM 0x592d8): base
  0x66000000 = SCP view of AP 0x16000000 (+0x28 = 0x6602f000 vdecsys),
  unit table at +0x88; the polled unit is offset 0x11000 → **AP
  0x160110e8 = VDEC_LAT_VLD + 0xe8** (vendor DT names 0x16011000
  VDEC_LAT_VLD; vendor GCE events include `vdec_lat_ini_fetch_rdy`): the
  LAT VLD never reports ready.

Findings on the way:
- **larb4/larb5 come up with MMU_EN = 1 on every port**
  (`SMI_LARB_NON_SEC_CON(p)` 0x380+4p = 0x1 after the VDEC power-on;
  OSTD 0x3f3f defaults). LK cleared the display larb (larb0 = 0) and the
  M4U is unconfigured (PT_BASE 0, interrupts off, no fault recorded).
  Test run: cleared MMU_EN on larb4 (11 ports) and larb5 (8 ports) by
  hand, restarted the SCP: **same hang** at the same loop. So MMU_EN is a
  real gap (mainline expects the M4U) but not the only one.
- After the hang the LAT VLD registers 0x80-0x140 all read 0 and LAT/CORE
  MISC hold reset-like values (MISC_SRST 0xf4 = 1): no sign that the
  firmware's writes reached the block. An AP write to VDEC_SYS 0x16000018
  (DCM_CON) did not read back either (VDEC_SYS reads all zero).
- Infra DEVAPC PD (0x10207000) VIO_STA/MASK and DBG all read 0
  (likely secure-only from the normal world): inconclusive.
- Leading hypothesis: the SCP cannot write the VDEC registers on this
  board's secure configuration (DEVAPC set by the vendor preloader/ATF;
  stock never needed SCP→VDEC because the VCU programs the decoder from
  the AP), or the decoder needs a block enable we do not do. Not proven.
- Follow-up tests (same boot, test pokes only, all on the decoder):
  LAT MISC 0x160100c8 takes AP writes; LAT VLD 0x160110b0 ignores them
  while LAT MISC 0xf4 (MISC_SRST, mainline vdec_vp8_if.c name) = 1 and
  takes them once 0xf4 = 0. With LAT and CORE MISC_SRST released by hand
  (and larb MMU_EN still cleared) the decode still hangs in the same loop
  (LR_LATCH 0x19724), but now the LAT VLD holds values the firmware wrote
  (b8, d0, e8 = 0x411, f4, 140-148, 188, ...): **SCP writes do reach the
  decoder**, so the DEVAPC hypothesis is weak. The polled register's unit
  is not settled (the unit table also has 0x20000 = core VLD 0x16020000,
  which stays all zero). SRST restored to 1 afterwards.
- Open: what the firmware polls (unit index: read the caller's s2/s4 in
  the hang window), who releases MISC_SRST on a Chromebook, and whether
  the full M4U/SMI path (Chromebook layout) is what the firmware
  assumes.

## V1 root cause (2026-11-26): the SCP may not touch VDECSYS (vendor DEVAPC)

- Firmware decompiled (Ghidra headless on livingwall, pyghidra; no symbols).
  Decode path: `FUN_28f8e` (LAT decode) → `FUN_1a2f2` → `FUN_19f58` (HW
  init: CKEN 0x111, **MISC_SRST 0x3d = 0**, MISC 0x3b = 1, 0x32/0x33/0x5e/
  0x21 …) → `FUN_199e2` (VLD init: 0x2d/0x2e = bitstream start/end >> 6,
  0x2c = read pointer, 0x42 pulse) → `FUN_19950` → `FUN_1964e` state 6:
  poll VLD 0x3a bit 0 (unit 3 = LAT VLD 0x16011000; caller's saved s2 = 3,
  s4 = 0). The firmware's bitstream descriptor (SRAM 0x66018) holds the
  right addresses (0xf0900000 / 0xf090a000, size 0x907e = the buffer).
  Register access = plain MMIO (`sw` / `lr.w`) at SCP 0x66000000 = AP
  0x16000000.
- Clean boot, live sampling at 1 ms during a decode: nothing in
  vdecsys_soc gcon, LAT MISC or LAT VLD changes; MISC_SRST stays 1 and
  MISC 0xec stays 0 although the init writes them. Sentinels written by
  the AP into VLD 0xb0/0xb4/0xb8 (with SRST released) survive a decode
  untouched. **No SCP write reaches VDECSYS.** (The VLD values seen in the
  earlier test were its reset defaults after the AP released SRST.)
- DEVAPC permissions read through the vendor ATF
  (`MTK_SIP_KERNEL_DAPC_PERM_GET`, test module tools/devapc-perm, read
  only): infra slaves VDECSYS ctrl 84-91 / VENCSYS 92-96, domains 0-3
  (ATF answers DEAD above 3): domain 0 (AP) 0 = no protection everywhere;
  domain 1: 84, 88 (and VENC 93) open, rest 3 = forbidden; domains 2, 3
  forbidden everywhere. Vendor SCP driver gives the SCP EMI-MPU domain D3;
  coreboot (MT8192 Chromebooks) assigns the SCP master domain 3 and opens
  the multimedia slaves to it — the vendor preloader/ATF here does not.
- SCP-side domain register (coreboot `SCP_DOM`, SCP cfg 0x107a5080 =
  0x09111011, ONETIME_LOCK 0x107a5104 = 0, unlocked): set to 0x09000000
  and to 0, SCP restarted: no change (the effective master domain is in
  the secure DEVAPC AO, coreboot's infra `MAS_DOM_1` SCP_SSPM_DOM).
  Restored to 0x09111011.
- Also needed in any route: larb4/5 MMU_EN = 1 at power-on (M4U or clear).
- Conclusion: the mainline SCP route cannot drive the decoder on this
  board's secure firmware (no normal-world SMC sets DEVAPC; only GET).
