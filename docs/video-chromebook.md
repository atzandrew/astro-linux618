# Hardware video decode: what MT8192 Chromebooks do, and how to replicate it on the Astro (2026-11-26)

Research write-up after V1 (`docs/video-stock.md`): mainline `mtk-vcodec-dec`
+ ChromeOS SCP firmware boot on the Astro, but the first decode hangs
because the SCP cannot reach the decoder registers. This file compares
the Chromebook stack layer by layer with the Astro and ranks the ways to
close the gap.

## What an MT8192 Chromebook (Asurada) does

Sources: coreboot `src/soc/mediatek/mt8192/devapc.c` + `include/soc/devapc.h`;
TF-A `plat/mediatek/mt8192/` (`bl31_plat_setup.c`, `drivers/devapc/devapc.c`,
`drivers/emi_mpu/emi_mpu.c`) and commit 8a998b5aca3c (MT8186); Linux
`mt8192.dtsi` / `mt8192-asurada.dtsi`; ChromeOS EC `ec-legacy` branch
`chip/mt_scp/`; Chromium `media/gpu`. Downloads (untrusted) in the session
scratchpad, not in the repo.

| Layer | Chromebook | Notes |
|---|---|---|
| coreboot (in place of preloader) | Sets DEVAPC **domains only**: SCP master `SCP_DOM` (SCP cfg 0x107a5080) = `MAS_DOMAIN_3`, then `ONETIME_LOCK` (0x107a5104) = 0x5; MMSYS slave remap "0 → 0, 1/2/4 → 1, 3 → 3"; TINYSYS remap SCP 3 → 3, DSP 4 → 4, rest → 15. **Writes no slave permission.** | Same registers the Astro preloader logs |
| TF-A BL31 | `bl31_plat_setup` → `emi_mpu_init()` then `devapc_init()`. `devapc.c` writes every slave APC from `INFRA_AO_SYS1_Devices` ("MM_S_S", 256 entries, 4 domains): all `NO_PROTECTION, FORBIDDEN, FORBIDDEN, FORBIDDEN` except **MM_S_S-200, -201, -203 (VDEC) and -302 (VENC): d3 = NO_PROTECTION**. EMI MPU region 2 "SCP protect address" 0x50000000-0x513FFFFF: D0 + D3 only | The SCP (domain 3) gets exactly the decoder/encoder slaves it programs. MT8186 commit 8a998b5aca3c: "Hardware video decoding is not working after enabling EMI MPU protection for SCP … SCP belongs to domain 4" — the same class of bug we hit |
| Kernel DT | `scp@50000000` shared-dma-pool 0x2900000 no-map; `&scp` firmware-name `mediatek/mt8192/scp.img`, `memory-region`, cros-ec-rpmsg child; decoder/encoder **always behind the M4U** (`iommus` on parent, LAT and CORE children; SMI larbs 4/5/7) | We match the SCP part; we run without M4U |
| SCP firmware | Public EC part (`ec-legacy`): remap SCP 0x10000000 → AP DRAM 0x50000000, SCP 0x60000000 → AP 0x10000000 (`SCP_R_REMAP_*` at SCP cfg +0xA5060..0xA506C); RISC-V MPU: SRAM cached, AP regs 256 MiB RW, DRAM window 20 MiB; ULPOSC OPPs 196/260/280 MHz. **vdec/venc = private MTK blob** ("private-mt-scp"); `mt8192/video.c` capability `4K_DISABLED \| MM21 \| H264_SLICE \| VP8_FRAME \| VP9_FRAME` | Same blob on the Astro (`asurada_scp_v2.0.20536`) |
| Userspace | Chrome `V4L2VideoDecoder` stateless backend; MM21 → NV12 by a GL detiling shader (`GLImageProcessorBackend`, `kPreferGLImageProcessor`) or `libyuv::MM21ToNV12`; MDP3 not in that path | For us: GStreamer v4l2codecs, masterxq libva MM21 fork, panfrost MM21 import |

### Chromebook TF-A table vs the Astro ATF table, entry by entry

Both tables have 256 entries in the same order (MM_S_S-0 … ). Parsed from
TF-A `drivers/devapc/devapc.c` and atf.bin 0x2b550; 16 entries differ:

| idx | name | Chromebook d0-d3 | Astro d0-d3 |
|---|---|---|---|
| 84 | MM_S_S-200 | 0 3 3 **0** | 0 0 3 **3** |
| 85 | MM_S_S-201 | 0 3 3 **0** | 0 3 3 **3** |
| 87 | MM_S_S-203 | 0 3 3 **0** | 0 3 3 **3** |
| 94 | MM_S_S-302 | 0 3 3 **0** | 0 3 3 **3** |
| 2, 3, 4, 54, 76, 88, 93, 101, 102, 115, 116, 117 | various | 0 3 3 3 | 0 **0** 3 3 |

The four d3 openings are the whole Chromebook "video" difference. The
other twelve are Android-only openings for remapped domain 1 (preloader
remap: system domain 8 → 1), unrelated to the SCP.


## The Astro today, layer by layer

| Layer | Astro (vendor boot chain, mainline 6.18) | Gap vs Chromebook |
|---|---|---|
| Boot ROM | **SBC, SLA, DAA disabled** (mtkclient, docs/p0-findings.md); BROM download mode always reachable | none — this is what makes firmware changes possible and recoverable |
| Preloader (UFS boot LU) | Vendor `alps_r0mp1` build. Logs "Device APC domain init setup": master domains and remaps (below) | sets the same kind of remaps as coreboot |
| BL31 (`tee_a` partition, "atf" image, TF-A **v1.6(debug)**, runs at 0x4ce00000) | Holds the DEVAPC **slave permission table** and the `DAPC_PERM_GET` SIP call; LK triggers it ("platform_sec_post_init - SMC call to ATF from LK") | **writes "forbidden" for VDECSYS/VENCSYS to the SCP's domain**; the Chromebook TF-A writes the same table with d3 = no protection on four entries (below) |
| LK | Vendor; only kicks the ATF DEVAPC init | — |
| Kernel | mainline 6.18 at **EL2** (`/dev/kvm` present); SCP + vcodec as modules, no M4U/SMI drivers bound (display runs without IOMMU) | Chromebook kernel uses M4U + SMI larbs for the decoder |
| SCP firmware | linux-firmware `mediatek/mt8192/scp.img` (asurada_scp_v2.0.20536, H.264/VP8/VP9 decode, H.264 encode) | same file |
| Userspace | GStreamer v4l2codecs; Firefox needs VA-API | Chrome uses its own V4L2 stateless decoder |

### DEVAPC on the Astro (receipts)

Preloader log (stock boot, `backup/expdb.txt` 6834-6845, identical on the
second boot at 9236):

```
[DEVAPC]Domain Setup: INFRA_AO (0x2000000), (0xE08)
[DEVAPC]MMSYS DOM_REMAP 0:0xFFFDFFFC
[DEVAPC]TINYSYS master DOM_REMAP to: non-EMI:0xFFFFFF3A, EMI:0xFFFFFF3A
[DEVAPC]TINYSYS/MD slave DOM_REMAP 0:0xF9FFFEB8, 1:0xFFFF
```

- TINYSYS master remap (3-bit → 4-bit, one nibble per input domain):
  0xFFFFFF3A → input 0 → 0xA, **input 1 → 3**, the rest → 15. The SCP's own
  domain register (SCP cfg 0x107a5080 = 0x09111011, nibbles of 1) feeds
  input 1, so the SCP is system domain **3** (matches the vendor SCP
  driver's EMI-MPU domain D3, and coreboot's `MAS_DOMAIN_3` for the SCP).
- MMSYS slave remap (4-bit → 2-bit, two bits per domain): 0xFFFDFFFC →
  domain 0 → 0, domain 8 → 1, **every other domain (SCP's 3 included) →
  3**.
- Permissions read back through the ATF (`MTK_SIP_KERNEL_DAPC_PERM_GET`,
  `tools/devapc-perm`, read only), infra slaves VDECSYS ctrl 84-91 and
  VENCSYS 92-96, remapped domains 0-3:

  | ctrl | d0 | d1 | d2 | d3 |
  |---|---|---|---|---|
  | 84, 88 (VDECSYS) | 0 | 0 | 3 | 3 |
  | 85-87, 89-91 (VDECSYS) | 0 | 3 | 3 | 3 |
  | 93 (VENCSYS) | 0 | 0 | 3 | 3 |
  | 92, 94-96 (VENCSYS) | 0 | 3 | 3 | 3 |

  (0 = no protection, 3 = forbidden.) The SCP, at d3, is forbidden on all
  of them. Observed effect: no SCP write reaches VDECSYS (sentinel test,
  `docs/video-stock.md` "V1 root cause").
- The table itself is a constant in the BL31 image: **atf.bin offset
  0x2b550** (tee_a offset 0x2b750), 256 entries × 4 bytes `[d0 d1 d2 d3]`,
  directly after the string `vio_handler` and before `set_module_apc`.
  Entries 84-96 are byte-for-byte the read-back above (a second, similar
  table at 0x299d0 does not match entry 92/93 and is not the live one).

## How to replicate the Chromebook result

### Common to every option

1. **SCP pool, SCP node, decoder node, VDEC/VDEC2 domains**: done (V1,
   kernel #30).
2. **larb4/5 MMU_EN = 1 at power-on.** The Chromebook answer is the M4U:
   `mtk_iommu` + `mtk-smi` + larbs, decoder `iommus` as in mt8192.dtsi. The
   M4U is shared with the display, which today runs physical (LK leaves
   larb0/1 at MMU_EN = 0, M4U PT_BASE 0), so the proper step is a display +
   video IOMMU stage (mediatek-drm with `iommus` too; command-mode panel
   fetches only on trigger, which makes the switch-over manageable). Test
   runs can clear MMU_EN by hand.
3. **Userspace**: GStreamer `v4l2sl*dec` for tests; Firefox through VA-API =
   masterxq `libva-v4l2_request` (MM21) + RDD-sandbox patch (Mozilla
   2080696, 153-ESR backport in masterxq/pocket-debs #22); panfrost MM21
   (16L32S) import for zero-copy display (pocket-debs #21).

### Options to give the SCP its decoder slaves, ranked

**A. Patch the vendor BL31 table to the Chromebook values (recommended).**
Set d3 = 0 in entries 84, 85, 87, 94 — four bytes:

| entry | atf.bin offset | tee_a offset | old → new |
|---|---|---|---|
| 84 MM_S_S-200 | 0x2b6a3 | 0x2b8a3 | 03 → 00 |
| 85 MM_S_S-201 | 0x2b6a7 | 0x2b8a7 | 03 → 00 |
| 87 MM_S_S-203 | 0x2b6af | 0x2b8af | 03 → 00 |
| 94 MM_S_S-302 | 0x2b6cb | 0x2b8cb | 03 → 00 |

- Why it fits: it is exactly what Chromebook firmware programs; the kernel
  stays pure mainline + DT; nothing runs at Linux runtime.
- Why it is possible here: SBC/SLA/DAA are disabled, so the boot chain
  should not reject a modified `tee_a` (the image carries cert1/cert2
  blocks; with SBC off they are not expected to be checked — **to be
  confirmed by the first boot**). The table is applied every boot (LK's
  `platform_sec_post_init` SMC → BL31 `set_module_apc`).
- Scope on this board: the preloader remaps every non-AP domain except 8
  to MMSYS domain 3 (the Chromebook remaps "others" to 0, i.e. wider
  still), so these four slaves open to all such masters, not only the
  SCP; everything else keeps the vendor table.
- Recovery: BROM mode is always reachable (SBC/SLA/DAA off) and `tee_a`
  is backed up (`backup/boot-chain/tee_a.bin`, sha256 8989b490…); `mtk w
  tee_a` restores it. A pre-flash check will cover: byte diff = exactly the
  four bytes, no header/size change, the backup re-read from the device.
- Distribution: a patch script over the user's own `tee_a`, never the
  patched binary.

**B. Runtime SMC from Linux.** BL31 has `devapc_hyp_set_protect`,
`devapc_hyp_set_master_dom`, `devapc_tee_set_protect` handlers, and our
kernel runs at EL2 (`/dev/kvm`). If the "hyp" SIP calls are accepted from
EL2 they could open the four slaves at runtime with no flash. Unverified:
needs the BL31 SIP dispatcher decompiled properly (the raw-image Ghidra
pass split functions badly), and a wrong call could mis-set permissions
until the next cold boot. Worth knowing; second choice.

**C. Patch the preloader's MMSYS remap** (map the SCP's domain 3 to MMSYS
domain 0). Wider than A (every MM slave), and a preloader flash: no.

**D. AP relay** (patch the SCP firmware's two MMIO accessors so the AP does
the accesses). No boot-chain change, but a patched firmware blob, a
round trip per register access, not mainline.

**E. AP-direct decoder** (masterxq's MT6785 "mode without firmware",
extended to the MT8192 LAT/CORE design). Mainline-shaped but a large
per-codec port with no public register documentation.

## Proposed sequence

1. Pre-flash check for option A (four-byte patch, diff, recovery command),
   user flashes `tee_a`.
2. Boot check: `tools/devapc-perm` shows d3 = 0 on 84/85/87/94 (and the
   rest unchanged); display, Wi-Fi, audio as before.
3. Test decode with larb MMU_EN cleared by hand: GStreamer H.264/VP8/VP9,
   frame-exact against software.
4. Display + video IOMMU stage (proper larb setup).
5. Userspace: GStreamer player + yt-dlp, then Firefox (libva fork +
   sandbox patch), panfrost MM21 import.


## Option A pre-flash check (2026-11-26)

- **Input**: device `tee_a` (sdc33) re-read = sha256 `8989b490…fa2d` = our
  backup = the P0 backup on Monolith (2026-11-25): stock, unchanged.
  `tee_b` (`8162891b…`, a different build) is not touched.
- **Image**: `out/tee_a-devapc.bin` sha256
  `ab0cc80698ec75c2cedabd070b126e9cdc1c9d4dcf4ba7d325d0cdbcab1e87ad`, made by
  `tools/tee-devapc/patch-tee-devapc.py` (pinned input hash, checks the
  MTK headers, the table's neighbour strings, all values 0-3, the four
  entries' old values, and the final diff). On livingwall
  `~/Build/astro-backup/tee_a-devapc.bin`, sha256 checked there.
- **Diff (35 bytes)**: table d3 bytes at tee_a 0x2b8a3, 0x2b8a7, 0x2b8af,
  0x2b8cb: 03 → 00 (MM_S_S-200/201/203/302 → `00 xx 03 00`); cert2's
  SHA-256 of the atf body at 0x34ea3 updated to the new body hash
  (`32f6fdc9…`; 31 of 32 bytes differ). Size, headers, the "tee" secure OS
  and cert1 unchanged.
- **Why the boot chain accepts it**: stock preloader log `[SBC] img vfy
  disabled`, `img_auth_required = 0`, `part: tee_a img: atf cert vfy(0 ms)`
  (hw sbc 0). The hash is updated anyway so the image stays
  self-consistent.
- **What changes at runtime**: BL31 programs four MM slaves open for
  MMSYS domain 3 (the SCP; also any other master the preloader remaps to
  3). No other DEVAPC entry, no EMI MPU, PSCI, PMIC or watchdog code
  touched. Kernel, DTB, rootfs unchanged (boot_a stays boot-v1.img, #30).
- **Risks**: an unknown second integrity check on the atf image (would
  show as a boot stop before LK); the opened slaves are writable by
  non-AP masters in MMSYS domain 3 until the next boot. Escapes: power-key
  reset (PMIC) and watchdog are below and independent of BL31.
- **Checks after the flash (mine, over SSH, no hands)**:
  1. Boots to Debian #30, 0xa12 = 0x21e0; display, Wi-Fi, audio up.
  2. `tools/devapc-perm`: ctrl 84/85/87 (VDECSYS) and 94 (VENCSYS) d3 = 0;
     every other value as before.
  3. `modprobe mtk_scp mtk-vcodec-dec mtk-vcodec-dec-hw`, clear larb4/5
     MMU_EN by hand (test run), GStreamer H.264 / VP8 / VP9 frame-exact
     against software; MISC_SRST/VLD sampling shows the SCP's writes land.
- Pass: 1-3. Fail: no boot (BROM path), permission read-back different,
  any oops.

## Option A result (2026-11-26): accepted by the boot chain; decode gets further, then hard resets

- User flashed `tee_a-devapc.bin`; boots (#30, 0xa12 0x21e0, desktop,
  Wi-Fi, audio up); device tee_a sha256 = ab0cc806…: the modified BL31 is
  accepted (no image check, as the log said).
- `tools/devapc-perm`: ctrl 84, 85, 87 (VDECSYS) and 94 (VENCSYS) now
  `0 x 3 0`; every other entry unchanged. **PASS.**
- H.264 (larb MMU_EN cleared by hand): the SCP's writes now land — LAT
  MISC_SRST released, LAT VLD gets the real bitstream windows (b0
  0xf0900000, then 0xf0c00000 for the next frame). LAT IRQ ×2, CORE IRQ ×1,
  then "core decode timeout: pic_1", SCP watchdog, and the whole VDEC
  space reads 0x0688c001 (hung subsystem) until reboot.
- VP8 (core only), after a clean reboot: CORE IRQ ×1, SCP watchdog on the
  next message. **The board then hard-reset twice** (once during an SCP
  SRAM read after the crash, once during a VP8 decode with core-side
  register sampling); no pstore record, LK cmdline
  `androidboot.bootreason=lk_crash`. Cause unknown: candidates are a
  decoder DMA to a wrong physical address (no IOMMU), a DEVAPC violation
  by the SCP on a still-closed VDEC sub-slave (202, 204-207) handled in
  BL31 (`vio_handler`), or an AP access into the hung subsystem.
- Decode tests stopped until the reset is understood (rootfs-safety).

## Stage I1 pre-flash check (2026-11-26): decoder behind the M4U

**Image** `boot-i1.img` sha256
`96ac4cc63ed93a19c21ce253fa3389987db3e75ef21e1b1cb61be24a55412253` (on
livingwall `~/Build/astro-backup/`, sha256 checked there). **DTB-only
change**: Image.gz `d416c3f3…` = #30 (uname stays #30, module tree
unchanged); DTB `e3bdd822…`. tee_a stays the option-A image.

DT changes vs boot-v1:
- `&iommu0` (m4u@1401d000) and `&smi_common` okay; `&larb4` (VDEC2, core)
  and `&larb5` (VDEC, LAT) okay; every other larb stays disabled
  (mtk_iommu skips disabled entries of `mediatek,larbs`).
- `&vcodec_dec`: the `iommus` of mt8192.dtsi are no longer deleted
  (parent + LAT + CORE ports).
- Display nodes in use (ovl0, ovl_2l0, rdma0, …) still have no `iommus`;
  the only enabled M4U user is the decoder.

Audit (unmodified v6.18.58 `mtk_iommu.c` 1b12302b…, `mtk-smi.c`
d4d05152…, both pinned in the guard):

| When | Writes | Display impact |
|---|---|---|
| boot/probe (iommu, SMI common, larbs) | none (clocks, runtime PM, component bind) | none |
| decoder's first attach: `mtk_iommu_hw_init` + PT base | M4U bank0: CTRL_REG \|= TF_PROT_TO_PROGRAM_ADDR (0x20), DCM_DIS = 0, WR_LEN_CTRL write-throttle on, MISC_CTRL clear STANDARD_AXI/IN_ORDER_WR, INT_CONTROL0/MAIN enables, IVRP protect page, PT_BASE | display ports stay MMU_EN = 0 (bypass); its traffic goes through an M4U tuned to Chromebook values |
| SMI common first runtime resume | SMI_BUS_SEL = 0x1414 (larb1/2/5/6 → MMU1; stock Android's value) | **larb1 (OVL_2L0) changes M4U path**, once, when the decoder first resumes |
| larb4/5 runtime resume | OSTD per port (= vendor smi_conf values), MMU_EN + bank select on the decoder's ports | none |
| suspends | clocks disabled | CLK_MM_SMI_* also held by the DISP domain: stay on |

Guard: M4U allowed only with MTK_IOMMU/MTK_SMI `=m` and pinned sources,
SMI common okay, enabled larbs exactly larb5/larb4, enabled M4U users
exactly the decoder; decoder must have `iommus`. Negative test (mutated
DTB with larb0 okay): refused.

Rootfs: `/etc/modprobe.d/astro-video.conf` now also blacklists `mtk_iommu`
and `mtk_smi` (sync done); load order by hand: `mtk_smi`, `mtk_iommu`,
`mtk_scp`, `mtk-vcodec-dec`, `mtk-vcodec-dec-hw`.

Risks: the one-time BUS_SEL switch of the display's larb1 under live
traffic; the M4U global re-tune under the display; a secure-world claim on
M4U registers (none seen: all bank0 registers read/write from Linux in V1).
Boot itself changes nothing until the modules are loaded by hand. A bad
DMA now raises an M4U fault (logged) instead of hitting memory.

Checks after the flash (mine, over SSH; no hands):
1. Boot #30, 0xa12 = 0x21e0, display/desktop, Wi-Fi, audio up; DEVAPC
   read-back as after option A.
2. Load mtk_smi + mtk_iommu: larbs bound, M4U probed, no register change
   (M4U regs, SMI_BUS_SEL still 0 until a decoder resume).
3. sync; load SCP + decoder: M4U attach log, region-1 IOVAs; display still
   updating (vblank/flip counters move on a desktop redraw).
4. Decode: VP8, then H.264, VP9, frame-exact against software; stop at
   the first failure and read M4U fault registers / dmesg.

## Stage I1 result (2026-11-26)

- boot-i1.img booted (#30, 0xa12 0x21e0, desktop, Wi-Fi; DEVAPC
  read-back as option A). PASS.
- `modprobe mtk_smi mtk_iommu`: larb4/5 bound to the M4U. **Correction to
  the audit:** the decoder device joins iommu group 0 when the M4U probes,
  so `mtk_iommu_hw_init` + PT base run at `mtk_iommu` load, not at decoder
  load (M4U after: PT_BASE 0x42c00000, MISC 0, DCM_DIS 0, WR_LEN 0xa000a,
  CTRL 0x1020, INT0 0x6f, INT_MAIN 0x3fff). SMI_BUS_SEL went to 0x1414
  when the decoder bound. No M4U fault, no display error, KWin running.
- SCP + decoder: LAT/CORE in iommu group 0, larb4/5 port config 0x5501
  (MMU_EN + region-1 bank).
- VP8: CORE IRQ ×1, then SCP watchdog; **no M4U fault, board stays up.**
  SCP latch LR 0x196dc = `FUN_1964e` state 5: poll MISC 0x44-0x4f (CORE
  MISC 0x16025110-0x1602513c) for 0 — the AP reads 0x40a438f9 in every
  VDEC register (gcons, larbs, MISC) at that point: the subsystem stops
  answering after the first frame (same as the 0x0688c001 pattern before
  I1). SPM says VDEC/VDEC2 on (0x33c = 0xd); writing the gcon ACTIVE bits
  does not bring it back. Not a DMA fault (the M4U would report it).
- Timeline (boot-i1, VP8, 1 ms sampling, `sample3.py`): t=0.825 s firmware
  releases CORE MISC_SRST; larb4 status (+0x0) toggles busy for ~6 ms;
  t=0.832 s **every VDEC register reads 0x40a438f9 at once**. Unchanged
  throughout: SPM PWR_STATUS/2ND 0xf8358bff, VDE/VDE2 PWR_CON 0xd, infra MM
  bus-protect STA1 0xf4fd4bf5, topckgen CLK_CFG 0xf0 (vdec_sel parent 13,
  gate on). One CORE IRQ.
- EMI MPU violation registers (emicen 0x10219000 +0x160..0x16c, 0x1f0,
  0x1f8, 0x1fc, 0x200) all 0 while wedged: no DRAM protection hit.
- vdec_sel lowered by hand to parent 4 (mainpll_d5_d2, 218.4 MHz, stock
  bottom point; CLK_CFG 0x2040e) after the decoder probed: same wedge.
  Not the clock rate (and likely not vcore).
- Ruled out so far: M4U translation, EMI MPU, SPM power/bus protect, the
  vdec_sel mux, the VDEC clock rate. Next discriminator: open all VDECSYS
  sub-slaves (84-91) and VENCSYS (92-96) to d3 (diagnostic tee_a).

## Diagnostic tee_a "all video" pre-flash check (2026-11-26)

- Image `out/tee_a-devapc-all.bin` sha256
  `c7da66e764f83db632b8db8b2fe3b880a9a90b230dc280ee6399680b8b4b7b01`
  (`patch-tee-devapc.py … --all-video`, from the stock tee_a, same checks;
  default mode still reproduces `ab0cc806…`). On livingwall
  `~/Build/astro-backup/tee_a-devapc-all.bin`, sha256 checked there.
- Diff vs stock: 44 bytes = d3 03 → 00 on idx 84-96 (MM_S_S-200..207
  VDECSYS, -300..304 VENCSYS; every d0 stays 0, d1/d2 untouched) + cert2
  atf hash (`053bbb62…`). Everything else as option A.
- Purpose: diagnostic only — does the MT6873 decode need a VDEC/VENC
  sub-slave beyond the Chromebook three? Not the target configuration.
- Boot image stays boot-i1.img (#30). Same risk profile as option A
  (accepted image format), slightly wider opening for MMSYS domain 3.
- Checks after the flash (mine): boot, 0xa12; devapc-perm shows d3 = 0 on
  84-96 and the rest unchanged; then the I1 load order and VP8 → H.264 →
  VP9 frame-exact tests with the 1 ms timeline.

## Diagnostic "all video" result (2026-11-26): HARDWARE DECODE WORKS

- User flashed tee_a-devapc-all.bin; device tee_a sha256 c7da66e7…; boots
  #30 (boot-i1), 0xa12 0x21e0; devapc-perm: d3 = 0 on idx 84-96, d0-d2
  unchanged.
- I1 load order (mtk_smi, mtk_iommu, mtk_scp, mtk-vcodec-dec, -hw), no
  hand pokes. GStreamer v4l2codecs vs software, per-frame checksums
  (I420), 1920x1080 30 fps testsrc2 clips, 150 frames each:
  **VP8 0 mismatches, H.264 0 mismatches, VP9 0 mismatches.** IRQs: LAT
  312, CORE 462; no SCP watchdog, no timeout, no M4U fault.
- Throughput 1080p (fakesink, incl. pipeline start): H.264 ~257 fps,
  VP9 ~307 fps, VP8 ~153 fps.
- So the V1/I1 wedge was a DEVAPC permission: the MT6873 SCP firmware path
  needs at least one VDEC sub-slave beyond Chromebook's MM_S_S-200/201/203.
  Next: find the minimal set (bisect 86, 88-91; VENC 92/93/95/96 can go
  back for decode-only), then V2 (modules at boot), userspace, Firefox.

## DEVAPC bisect (2026-11-26)

Candidates beyond the Chromebook set (84, 85, 87 + VENC 94): VDEC 86,
88, 89, 90, 91. Hint: the vendor opens 84 and 88 to domain 1 (first entry
of two VDEC sub-blocks?); VP8 (CORE only) failed with the Chromebook set.
Images (`patch-tee-devapc.py … --idx`, from stock tee_a):
- b1 = 84, 85, 87, **88**, 94: `tee_a-devapc-b1.bin` sha256
  `fab6f22007269a2e71c7ead52b7c3d7bb4924d7718ace1fc89f32318da2358a9`.
Test per image: `/var/tmp/vt/alltests.sh` (root): read-back, I1 load
order, VP8 → H.264 → VP9 frame-exact, stop at the first failure.
- b1 result: read-back as intended; **VP8 FAIL** (CORE IRQ ×1, SCP
  watchdog). 88 alone is not the missing slave.
- b2 = 84, 85, **86**, 87, 88, **89**, 94: `tee_a-devapc-b2.bin`.
- b2 result: **PASS** (VP8, H.264, VP9 150/150 bit-exact; LAT 312 / CORE
  462 IRQs; 0xa12 0x21e0). Missing slave ∈ {86, 89} (88 possibly with it).
- b3 = 84, 85, **86**, 87, 94 (no 88/89): `tee_a-devapc-b3.bin`.
- b3 result: **VP8 FAIL** → 86 alone is not enough; 89 is required
  (b2 passed with 86+88+89, b1 failed with 88).
- b4 = 84, 85, 87, **89**, 94: `tee_a-devapc-b4.bin`.
- b4 result: **PASS** (VP8, H.264, VP9 150/150 bit-exact; LAT 312 /
  CORE 462 IRQs; 0xa12 0x21e0).

### Bisect result: the Astro DEVAPC set

| image | d3 opened (idx) | VP8 | H.264 / VP9 |
|---|---|---|---|
| option A (Chromebook) | 84 85 87 94 | fail | fail |
| b1 | 84 85 87 88 94 | fail | — |
| b2 | 84 85 86 87 88 89 94 | pass | pass |
| b3 | 84 85 86 87 94 | fail | — |
| **b4 (= Astro set)** | **84 85 87 89 94** | **pass** | **pass** |
| all-video | 84-96 | pass | pass |

**Minimal set = Chromebook (MM_S_S-200, -201, -203, VENC -302) + MM_S_S-205
(idx 89).** On the MT6873 the SCP's CORE-side decode needs -205 (the CORE
stage hangs after its first frame without it; VP8 is CORE-only, which is
why it failed first). The VENC entry (94) is kept for Chromebook parity
(encoder work later); decode does not use it.

`tools/tee-devapc/patch-tee-devapc.py` now defaults to this set
(`--chromebook`, `--all-video`, `--idx` remain); the default reproduces the
flashed b4 image `d01b6ad7…` byte for byte (also saved as
`out/tee_a-devapc-astro.bin`). The device runs it now.

## V2/V3 (2026-11-26): autoload, real content, on-screen playback

- Blacklist removed (`/etc/modprobe.d/astro-video.conf` deleted): mtk_smi,
  mtk_iommu, mtk_scp, mtk-vcodec-dec, -hw autoload (decoder defers until
  SCP/M4U); SCP running, /dev/video0 at ~8 s; frame-exact suite PASS on
  the autoloaded boot. gemini-debian: firmware-mediatek, v4l-utils
  (astro-base.list), gstreamer1.0-plugins-bad/-libav/-tools
  (astro-plasma.list); not committed.
- Idle power: all decoder/larb/SMI/M4U devices runtime-suspended, but the
  VDEC/VDEC2 (and MFG) domains stay on: the power controller's
  sync_state() never runs (pending on 1400d000.postmask, 1400e000.dither,
  which no driver binds). Pre-existing (docs/gpu-stock.md follow-up);
  candidate fix `fw_devlink.sync_state=timeout`, to test on its own.
- Real content: yt-dlp 2026.10.26 (trixie-backports), Big Buck Bunny
  (Blender, CC-BY, aqz-KE-bpKQ) first 60 s: VP9 1080p60 (fmt 303) 3600/3600
  and H.264 1080p60 (fmt 299) 3601/3601 frames bit-exact vs software; 60 s
  decodes in 10.3 s (VP9) / 12.0 s (H.264); software VP9 14.6 s using all
  cores.
- Decoder output: NV12_16L32S, or DMA-BUF `NV12:0x0b00000000000001`
  (DRM_FORMAT_MOD_MTK_16L_32S_TILE).
- On screen, `waylandsink` (zero-copy DMA-BUF to KWin 6.3.6): 60 fps, 1
  drop / 1500, ~12 % CPU, **but a dark-green picture** (NV12 sampled as
  zeros). Headless GL import (GStreamer glupload, EGL surfaceless,
  external-OES texture → RGBA 2D) of the same DMA-BUF is correct (channel
  means within ~1 of the CPU-detiled frame). KWin 6.3.6 imports the whole
  buffer as one EGLImage (external-only per Mesa → OES), so the KWin
  green is not a per-plane import; open (Mesa's detile converts the
  imported resource to a linear shadow on first sampling — interaction
  with KWin's per-buffer EGLImage reuse is the leading suspect).
  **Root cause (2026-11-29):** that reading was wrong. KWin 6.3 splits
  every NV12 wl_buffer into R8 + GR88 planes (`s_drmConversions`) and
  samples them with `sampler2D` in its YUV shader; panfrost reported every
  emulated-modifier import external-only, so KWin created the plane
  textures on GL_TEXTURE_EXTERNAL_OES, the sampler2D units had nothing
  bound and read zeros: Y=0, U=V=0 -> dark green. tools/video/mtktile-test
  reproduces it: `MODE=kwin-ext` FAIL (898486 bad pixels), `MODE=kwin`
  (2D textures, imported once, new content every frame) PASS. Mesa fix
  (gemini-debian patches/mesa-panfrost-mtk-tiled-planes-not-external-only
  -26.1.6.patch, +astro3): only YUV images are external-only; the detile
  runs at sampler-view creation for any target.
- On screen, `glupload ! glcolorconvert ! glimagesink` (GPU detile in
  GStreamer, KWin composites RGBA): **user: plays** (small window);
  60 fps, 2 drops / 1200, ~12-14 % CPU.
