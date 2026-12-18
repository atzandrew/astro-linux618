# AGENTS.md — astro-linux618: mainline Linux 6.18 LTS on the Astro Slide 5G

Read this first, then `docs/bringup-checklist.md`, `docs/hardware-map.md`
and `docs/session-log.md`.

Sister projects (same owner, same methods — reuse their code and lessons):
- `atzandrew/cosmo-linux618` — Cosmo Communicator (MT6771 on MT8183) on
  6.18. **The template for this repo**: build scripts, boot-image checks,
  escape rules, AW9523 keyboard, CONSYS Wi-Fi/BT, simpledrm-first display.
- `atzandrew/gemini-nixos` — Gemini PDA (MT6797) on 6.6. LK behaviour docs.
- `atzandrew/gemini-debian` — Debian 13 + Plasma 6 rootfs builder
  (`DEVICE=cosmo` today; an Astro target will be added).

## Status (2026-11-25, day 1, late)

Mainline 6.18.58-astro boots to our initramfs on the Astro from `boot_a`
(bootloader unlocked, orange). Working: LK handover (AVB footer, LK vendor
nodes, `dtbo_a` = `dtbo/astro-lk.dts`), both reset escapes **observed**,
USB device network + shell (`bin/astro-sh`), RAM log after a watchdog
reset, visible framebuffer console (our buffer at 0x70000000 pushed
through LK's command-mode DSI path by `initramfs/astro-disp` /
`astro-console`, idle blank after 60 s, `fbcon=rotate:1`).
- **UFS** (ufskbd1/2): mainline `ufs-mediatek` on the legacy MT6873 host
  (delta: legacy-IP guards), no VCC regulator (rule 5). SK hynix
  H9HQ15AFAMADAR: sda/sdb boot LUs, sdc 57 stock GPT partitions
  (boot_a sdc30, super sdc55, userdata sdc56). Partition reads verified
  against P0 backups. **Init sets every /dev/sd* read-only** unless
  `astro.ufsrw=1`; no write path decided yet.
- **Keyboard**: AW9523 at i2c8 0x5b, Cosmo driver and keymap, repeat
  delay 500 ms. i2c8 is a multi-channel I2C: the AP channel is at
  base+0x100 (`reg` in the DTS); mainline at base+0 times out.
  Fn = KEY_LEFTMETA; the Fn layer is userspace (gemini-debian, Cosmo).
- Power-key escape re-observed on this kernel (2026-11-25, reboot_longkey).
History and receipts: `docs/session-log.md`.

- **Console Fn layer** (kernel default keymap, Planet US layout =
  gemini-debian `cosmo(us)`).
- **MT6360 charger/ADC/regulators** (chg2, mainline drivers, DTS only):
  i2c5 `pmic@34`, IRQB GPIO24; power_supply `mt6360-chg.1.auto` (SDP,
  charging at LK's 500 mA / 500 mA), iio VBAT/IBAT/IBUS/VBUS. DRAM rails
  (BUCK2, LDO6, LDO7) and BUCK1 are MT6360 rails: always-on in the DTS,
  ranges audited against LK's voltages (session log "chg2").
- **pwrap + MT6359P + Esc key** (pmicB): see next candidates 0.
**State 2026-12-17 (docs/session-log.md, 12-15..12-17 entries):** boot_a =
boot-ur1 (kernel #36, release 6.18.58-astro-tr2 with trace.config): mtk-smi
bind-race fix (the mtk_vcodec_dec boot loop), volume keys, slide =
SW_TABLET_MODE, keyboard light off at boot (`astro.ledcodes=1` for codes),
MT6360 TCPC (tcpci_mt6360 alert-mask fix), charger current from BC1.2 +
Type-C, CV 4.40 V, RTC (1968 year base, hctosys at boot), left USB-C host
(astro-fusb301a + mtu3 host-role deltas + xHCI child; a USB stick
enumerates, unplug returns to device role). One SSUSB controller: left-port
host drops the USB network to LivingWall (use Wi-Fi). Lock screen Restart/
Shut Down = dpkg-divert on the device (not in gemini-debian yet). In progress
(code committed, not in an image): right-port host (TCPM dual role, MT6360 OTG
boost via tcpci_mt6360 vbus-supply, astro-fusb301a as role arbiter); next: the
live test with a device and then LivingWall on the right port (session log
2026-12-17), then build ur2. Runtime DT overlays
for no-flash tests: tools/dt-overlay-test. Wi-Fi connects only after a Plasma login (KWallet PSK).

- **Driver policy (user, 2026-11-25):** mainline drivers and bindings,
  small upstreamable deltas; vendor BSP is a reference for values only;
  shell register pokes are for learning, never the fix.

Next session plan (written 2026-11-25, end of the Wi-Fi/BT session):
- **Cheap, DT-mostly, mainline drivers or Cosmo code**: RTC (rtc-mt6397
  MT6359 cell), power off (Cosmo mt6358-poweroff pattern on MT6359P),
  slide hall sensor (gpio-keys SW_LID, as the Cosmo lid), volume keys
  (mt6779-keypad), keyboard backlight (gpio-leds GPIO28), microSD (mtk-sd,
  CD GPIO23), joydev; userspace: PipeWire (BT audio), polkit rule for
  nmcli/bluetoothctl, ping_group_range.
- **Not like the Cosmo — CPU DVFS**: Cosmo = mediatek-cpufreq on MT6358
  Vproc. Astro = MT8192 layout: Vproc1/2 and Vgpu on two MT6315 over SPMI
  (stock mt6315@6/@7), and mainline mt8192 uses cpufreq-hw, but the CSRAM
  LUT at 0x11bc10 is not initialised on this LK (read 2026-11-25: random
  values; stock kernel fills it and starts MCUPM). Needs SPMI + MT6315
  first, then a decision (port the stock CSRAM/MCUPM init, or kernel-side
  DVFS).
- **GPU**: Mali-G57 MC5 (Valhall) = MT8192 Chromebook GPU, mainline panfrost
  `mediatek,mt8192-mali` (Cosmo had G72/Bifrost, also panfrost). Needs
  SPMI + MT6315 (vgpu), MT6359 vsram_others, the MFG0-6 power domains
  (removed from the spm node for W2) and the stock gpufreq OPPs. Useful
  once display (DSI panel) is done.
- Shared prerequisite for CPU DVFS and GPU: SPMI (spmi-mtk-pmif) + MT6315
  regulators, a rule-5-style pre-flash check (CPU rails).
- **Decided (user, 2026-11-25): next session = real display first (route C),
  then GPU (route B), towards an accelerated DE.** Why: the panel is
  command mode (frames only on trigger), so simpledrm writes never reach
  it, and Mesa pairs panfrost with a KMS driver (mediatek-drm), not with
  simpledrm. First look (not started): mainline mtk_dsi has CMD_MODE and
  TE flag definitions but its enable path is video-mode shaped (vm_cmd,
  vdo timing, start once); mt8192 main path OVL0 → OVL_2L0 → RDMA0 →
  COLOR0 → CCORR → AAL0 → GAMMA → POSTMASK0 → DITHER0 → DSI0 (LK uses
  OVL0_2L → OVL0 → RDMA0 → DSI0). Start with a D0 research doc like
  wifi-stock.md: vendor panel-sh8802b-vdo.c (init, off, DCS 0x51),
  LK's registers (backup/disp-regs-lk.txt), mainline command-mode DSI
  gaps, the DISP power domain (removed from spm in W2), burn-in plan.
  **Display Stages 0–4 done (2026-11-25, `docs/display-stock.md`)**:
  mainline mediatek-drm drives the SH8802B in command mode (kernel #19 +
  modules, blacklisted at boot): takeover without init, console, DCS
  brightness, stock off, and a full stock screen-on (54-write table) with
  power mode 0x9C. Reference = stock Android behaviour (user decision).
  Stage 5 done too (mediatek-drm by default, 60 s console blank, idle-off
  guard, cma=256M). **GPU G-S1 + G-S2 done (2026-11-25,
  `docs/gpu-stock.md`)**: SPMI + MT6315 read-only, MFG0–6 + panfrost at
  358 MHz with no rail control (blacklisted at boot, `modprobe panfrost`),
  kmscube ~59 fps on the panel. Test tip: modetest/kmscube exit on stdin
  EOF — run `sleep N | timeout N kmscube …` over SSH; the card
  number changes between boots (`mediatek-drm.1.auto` / `.2.auto`): look
  it up (`ls /dev/dri/by-path/platform-mediatek-drm.*-card`) and check
  kmscube's output for the renderer line. Next: G-S3 (stock
  OPP table, devfreq, vsram rule), then Plasma.
  **Thermal T-S1 done (2026-11-25, `docs/thermal-stock.md`)**: mainline
  LVTS with the MT6873 stock sequence (module, blacklisted, `modprobe
  lvts_thermal`), 17 zones, passive 85 °C / critical 100 °C; no HW
  thermal reset yet (stock 117 °C via TOPRGU, optional later). G-S3
  research is in `docs/gpu-stock.md` (stock top 748 MHz on MT6873).
  **GPU G-S3 done (2026-11-25)**: panfrost devfreq over the 22 stock
  points (358–748 MHz, vgpu 0.5625–0.69375 V), GPU thermal throttling;
  vgpu does not yet switch off at idle (sync_state, see gpu-stock.md).
  **Desktop P1 done (2026-11-25, `docs/desktop.md`)**: Plasma 6 Wayland
  on panfrost, landscape via the panel orientation property, powerdevil
  dim 30 s / off 60 s; started by hand (`startplasma-wayland` on tty1),
  keyboard only. Next candidates: touchscreen, login manager, vgpu
  idle-off.

**CPU DVFS done (2026-11-26, `docs/cpufreq-stock.md`)**: kernel-side
mediatek-cpufreq + mtk-cci-devfreq (the Cosmo route; stock runs DVFS in
the MCUPM) with the stock FY tables: A55 500-2000 MHz, A76 774-2000 MHz,
CCI 500-1017 MHz with the stock CCI map, Vproc 0.600-0.925 V on MT6315@6,
Vsram tracked +100 mV on MT6359P VSRAM_PROC1/2, ramp 12.5 mV/us (stock
UP_SRATE). Stages C1-C4 passed. Both modules load at boot (gemini-debian
modules-load.d). Schedutil rate limit 1.5 ms from per-OPP
`clock-latency-ns` (measured 0.46-0.86 ms per change; mediatek-cpufreq
delta reads it as cpufreq-dt does). DRAM already at 4266 Mbps and UFS at
HS-G3B x2 (read only, no speed pass needed).

**Audio A1 (2026-11-26, `docs/audio-stock.md`)**: boot-a1.img (uname #29;
Image/DTB unchanged since, later fixes are modules): AUDIO domain, mainline
mt8192 AFE + MT6359 codec, MT6359-only card variant `mediatek,mt8192-mt6359`
(card "Astro Slide"), speaker = HP buffer into the GPIO30 amp
(`simple-audio-amplifier` as `aux-devs`), earpiece = receiver. Deltas: AFE
runtime-PM clock-gate order (Cosmo bug again), MT6359 DL gain controls
inverted (code 0 = +8 dB), aux-devs in mtk-soundcard-driver. Speaker
stereo + earpiece PASS; stock gain -2 dB = clean max. Guard extended
(AUDIO domain, audio-codec node, pinned codec/machine sources, AFE reset =
TOPRGU bit 17); ACCDET still refused. Next: UCM + stock 300 Hz HPF
filter-chain (gemini-debian), mics, headphones, ACCDET.

**Frame pacing (2026-11-26, `docs/frame-pacing.md`)**: kernel #26
(`boot-k26b.img`, uname #27) = C4 + command-mode early flip (mtk_crtc
`cmd_early_flip`: page-flip event at frame trigger, vblank count at frame
done; 32.7 -> 63 Hz, drag input->flip 15 -> 8 ms median), panel mode
63.00 Hz (HFP 21: the SH8802B refreshes when a frame arrives, TE follows
frames, 2 Hz self-refresh when idle; the 15.86 ms transfer sets the rate;
TE-wait was tried and removed), uinput module. Rootfs (gemini-debian):
KWin on GLES + `PAN_MESA_DEBUG=noafbc` for session and greeter, Mesa 26.1.6
from trixie-backports with an Astro panfrost patch (`expensive_alu_ok =
false`, KWin's colour shader 2.2x faster in isolation), held. Remaining:
full-screen animations (start menu ~30 fps): each frame costs KWin 13-25
ms GPU; KWin 6.3/6.8 never treats sRGB clients on the SDR gamma22 output
as identity (black 0.2 vs 0.01 nits) and runs its colour shader per pixel;
no knob outside KWin; user: no custom KWin, nothing upstream. Why the Mesa
patch did not change KWin's frames is open (not pursued). Tracing test
kernels: KLOCAL=-tr2 KFRAG=kernel/config/trace.config (own module tree);
tools in `tools/frame-pacing/` (README).

**Display IOMMU DI1 PASS (2026-11-30)**: OVL0, OVL_2L0 and RDMA0 behind
the M4U (larb0/1, MMU_EN read back), boot-di1.img `58847af0…`, release
6.18.58-astro-di1. mtk_crtc now runtime-resumes every IOMMU component
(OVL_2L0 on larb1 was never resumed). Handover needs no identity map:
command mode reads memory only on a trigger and hw_init turns every
layer off first. No `sg_table is not contiguous`, no faults, picture and
blank/unblank normal, decode frame-exact, 0xa12 0x21e0. 60 fps video in
Firefox full screen still drops about half its frames (unchanged, so not
the IOMMU). Still to try for that: Firefox native compositor
(gfx.webrender.compositor, page /var/tmp/vt/drops.html +
/var/tmp/drops.sh), KWin painting the hidden panel blur behind
fullscreen video (~5 ms/frame); whether KWin direct-scans the video is
not yet checked.

**Video (2026-11-30, end of session)**: YouTube smooth with Ambient mode
off (it doubled Firefox and KWin GPU work; docs/kwin-gpu-cost.md "YouTube
at half rate"). Open: occasional burst drops (27-40 in one second, most
seconds none) on the drop page; AFBC session-wide (noafbc since
frame-pacing: plasmashell job explosion) as a possible later goal.
Firefox over SSH lacks the session's PAN_MESA_DEBUG=noafbc.

**Video state (2026-11-30)**: Mesa **+astro4** installed and held (untile by 16-byte rows, docs/kwin-gpu-cost.md); before it +astro3
(gemini-debian out/mesa-astro3; +astro2 + single-plane MTK-tiled imports
not external-only): KWin zero-copy MM21 video no longer green,
GStreamer waylandsink VP9 1080p60 6/1492 dropped. No hardware AV1 on
MT6873 (stock codec list, SCP firmware); `media.av1.enabled=false` in
/etc/firefox-esr/astro-media.js. VA-API driver installed system-wide
(/usr/lib/aarch64-linux-gnu/dri/v4l2_request_drv_video.so,
LIBVA_DRIVER_NAME in /etc/environment.d/90-astro-vaapi.conf). Firefox RDD
sandbox still blocks /dev/media (Mozilla 2080696 unconfirmed); user does
not want a custom Firefox: "YouTube (hardware video)" launcher
(~/.local/bin/youtube-hw, own profile, sandbox off in that instance only).
Panel at 60 Hz (htotal 1234). Decoder max 2048x1088 (SCP firmware
4K-disabled bit).

**KWin half rate FIXED (2026-11-29, `docs/frame-pacing.md` "Root cause
found")**: RDMA0 memory-priority thresholds left by LK exceeded our 5 KiB
FIFO, so the display held ultra priority through every frame transfer and
starved the GPU; mtk_disp_rdma.c now sets them from the FIFO size. Menu at
15.9 ms per frame with blur on.

**KWin GPU cost vs the Cosmo (2026-11-29, `docs/kwin-gpu-cost.md`)**: the
Astro's KWin does several times the Cosmo's GPU work per frame on a GPU
twice as fast. Main KWin cost: blur + background contrast (on here, off on
the Cosmo): each blurred window reads the live framebuffer every frame, so
panfrost ends the render pass mid-frame (~0.4-0.75 ms fixed cost per read;
blur strength irrelevant). Ruled out: GL vs GLES, brightness, Night Light,
output config, scanout format, GPU clocks/cores; sRGB windows take KWin's
identity path. Real KWin GPU per menu frame ~7 ms (sync trace); some
frames wait 10-15 ms behind clients' GPU jobs. Staged, not installed:
v6.19 panfrost module with JM-context priorities so KWin gets a
high-priority queue (/var/tmp/pf619, test needs a reboot + login).
Firefox video: ~5.7 ms GPU per frame in WebRender + 2 MTK untiles per
frame in Mesa. Blur stays on (user). The Cosmo now runs the +astro1 Mesa
too (installed by hand, held).

**Video decode (2026-11-26, `docs/video-stock.md`, `docs/video-chromebook.md`)**:
hardware VP8/H.264/VP9 decode WORKS (bit-exact vs software, 1080p60 at
~300 fps). Device state: `boot_a` = `boot-i1.img` (DTB-only on #30: SCP +
pool at 0x50000000, VDEC/VDEC2 domains, decoder behind the M4U with larb4/5,
display still physical); `tee_a` = **patched vendor BL31** (DEVAPC MM table
d3 opened on idx 84, 85, 87, 89 + VENC 94 = Chromebook set + MM_S_S-205;
`tools/tee-devapc/patch-tee-devapc.py` over the stock dump
`backup/boot-chain/tee_a.bin` 8989b490…; device image d01b6ad7…; SBC off, so
the boot chain accepts it). Firmware = linux-firmware mediatek/mt8192/scp.img.
Modules autoload (no blacklist). Why the patch: vendor DEVAPC forbids the
SCP's domain from VDECSYS; the decoder wedges (no SCP write lands, or a
closed sub-slave stalls the CORE) — receipts in the two docs. Display:
GStreamer `glupload ! glcolorconvert ! glimagesink` plays (60 fps, ~13 %
CPU); `waylandsink` zero-copy (DMA-BUF NV12 + DRM_FORMAT_MOD_MTK_16L_32S_TILE)
shows dark green in KWin 6.3.6 although headless GL import is correct (open).
Idle: VDEC/MFG domains stay on (power-controller sync_state blocked by
postmask/dither; try `fw_devlink.sync_state=timeout` as its own test).
**VA-API driver (2026-11-29): works, bit-exact** on all five test clips
(H.264, VP8, VP9; full 3600-frame BBB clips), 262 fps H.264 / 335 fps VP9
at 1080p. Source: masterxq/libva-v4l2_request `lisbon` + one local fix on
branch `astro` in ~/Build/ref/libva-v4l2_request (f97dda3: DPB `pic_num`
must be PicNum/FrameNumWrap, not FrameNum; mtk-vcodec-dec applies
ref-list modification against it, so x264 B-pyramid drifted after the
first frame_num wrap). Upstream candidate. Built in a podman debian:trixie
container against our 6.18 uapi headers (trixie libdrm 2.4.124 lacks
DRM_FORMAT_MOD_MTK_16L_32S_TILE). Test copy on the device:
/var/tmp/va (LIBVA_DRIVERS_PATH=/var/tmp/va LIBVA_DRIVER_NAME=v4l2_request),
not installed system-wide yet. Control diff tool: tools/video/v4l2ctl-log.c
(LD_PRELOAD, logs H.264 stateless controls; diff GStreamer vs VA).
**Was next (user, 2026-11-26): build the VA-API driver** (masterxq
libva-v4l2_request MM21 fork) for Firefox, then the RDD-sandbox patch
(Mozilla 2080696; masterxq/pocket-debs #22 backport for 153 ESR), YouTube in
Firefox, WebRender on panfrost; the KWin green (Mesa MTK-tile detile vs
per-buffer EGLImage reuse) if Firefox hits it too. Test tools on the device:
/var/tmp/vt (alltests.sh, cmp.sh, sample3.py, glimport.sh, BBB clips).
Next candidates:
00. ~~Burn-in bug~~ fixed in chg1 (astro-console ignores init's alive
   lines; user saw the 60 s blank, 2026-11-25).
0. ~~Step 2~~ **done** (pmicB, 2026-11-25): pwrap + MT6359P MFD core +
   `mtk-pmic-keys` (KEY_ESC) on mainline, two upstreamable deltas (pwrap
   mt6873 INT_FLG/INT_CLR + no WDT_SRC write; keys MT6359P reset layout in
   STRUP_CON12). 0xa12 stays 0x21e0; both escapes observed on A and B.
   Plan/audit: `docs/pmic-plan.md`. Next PMIC users: mt6359-auxadc +
   battery gauge (step 3), each through the narrowed rule-5 guard.
0b. **Step 3A + 3B done** (bat3a/bat3b, 2026-11-25; both escapes
   observed on each): battery percentage from mt6359-auxadc VBAT/IBAT +
   generic-adc-battery/adc-battery-helper + stock OCV tables, temperature
   from the stock NCP15XH103 NTC via ntc_thermistor (`docs/pmic-plan.md`
   "Step 3", "Step 3B"). Later: a coulomb-counter FG driver.
0a. **Debian 13 CLI on userdata: running** (root3 + gemini-debian
   `DEVICE=astro`, 2026-11-25): only sdc + sdc56 writable, systemd owns
   the watchdog, tripwire, console on the panel, SSH via Monolith
   (`ssh -J atzero@192.168.0.235 atzero@10.15.21.1`), NAT through
   Monolith's `astro-usb` profile. **Wi-Fi: working** (kernel #13,
   boot-w2.img, 2026-11-25): vendor WMT/BTIF/gen4m stack as modules, CONN
   genpd, five MT6359P rails; gemini-debian astro-wifi.service brings it up
   at boot (`docs/wifi-stock.md`). **Bluetooth: working** (hci_stp +
   astro-bt.service, unit BD address; session log 2026-11-25). Next: pairing/A2DP test, GPS. Rootfs to-dos: ping
   (ping_group_range), smaller image.
0c. ~~**To-do: charge voltage 4.40 V**~~ **done 2026-12-16** (boot-cv1, monitored-battery). (user, 2026-11-25: queued, not
   urgent). LK sets CV 4.35 V every boot (`mt6360_set_cv: cv = 4350`);
   stock Android raises it to `battery_cv` 4.40 V in 10–45 °C. Mainline
   `mt6360_charger` never writes VOREG. Plan: upstreamable delta so it
   reads `monitored-battery` (constant-charge-voltage-max) → battery
   node 4400000 (also the helper's Full threshold). Charger write: needs
   a pre-flash check; verify rest voltage after a full charge. Session
   log "Why the charger stops at 4.35 V".
0d. **Deferred: battery temperature protection while charging** (user,
   2026-11-25: battery only gets slightly warm where it sits; circle back
   later). Stock JEITA: 4.24 V above 45 °C and 0–10 °C, 4.04 V below 0 °C.
1. Root filesystem on UFS (userdata or super) → Debian via gemini-debian
   (Astro target; check the Astro's key legends for the Fn layer). Needs
   a decided write path and lifting the init read-only guard for that LU.
2. Display: mainline mediatek DRM with command-mode DSI + SH8802B panel
   driver (vendor `panel-sh8802b-vdo.c`: mode flags LPM|EOT, timings,
   DCS 0x51 backlight, 0x28/0x10 off). Must keep the burn-in rules below.
3. PMIC (MT6359P via pwrap): only after the power-key reset question in
   rule 5 is settled (STRUP_CON12 vs mainline's 0x14c).
4. Other i2c buses (i2c2/4/9 are multi-channel too: vendor
   ch_offset_default 0x100) — touch, charger.

Display / burn-in rule (AMOLED): never leave a static frame lit for long.
Default boot sends a black frame and the console blanks after 60 s idle;
display experiments must include their own blank-again path.

- `kernel/BASE` pins v6.18.58 (`2926d88bb7fc`), same as the Cosmo.
- Vendor source: Planet's 4.14.186 MTK BSP (`astro-kernel`, one commit
  `a79860700`), board = `k6873v1_64_defconfig` + `mt6873.dts` +
  `aeon_gpio.dtsi`. Vendor drivers worth reading: `drivers/phy/mediatek/
  phy-mtk-mt6873.c`, `drivers/gpu/drm/panel/panel-sh8802b-vdo.c`,
  `drivers/misc/mediatek/aw9523/`, `drivers/input/aeonusb/` (USB mux:
  right port = GPIO13 and GPIO127 low).

## Why this should work: MT6873 ≈ MT8192

The Astro's MT6873 (Dimensity 800) is the phone sibling of the Chromebook
MT8192, as the Cosmo's MT6771 was of MT8183. Mainline has no `mt6873`
anything; the board will ride on `mt8192.dtsi` and MT8192 drivers.
Receipts (2026-11-25, `docs/hardware-map.md`): 97 of mainline
`mt8192.dtsi`'s 102 addressed nodes are at identical addresses in the
vendor `mt6873.dts`; pin tables are 228 pins in both, function lists equal
except mainline's 8 extra GPIO-only entries (GPIO220–227).

## Talking to the running Astro (2026-11-25)

- **USB network + shell** (right-hand port, g_ether): the Astro is
  10.15.21.1, Monolith gets 10.15.21.2 by DHCP. `bin/astro-sh '<cmd>'`
  runs a command through Monolith (socat to the init's `nc` shell on port
  2323); `telnet 10.15.21.1` on Monolith is interactive.
- **RAM log after a reset**: ramoops/pmsg at 0x4d010000 survive a
  **watchdog** reset. Stop feeding the watchdog (or use an image with
  `astro.logreset=1`), then `mtk da peek 0x4d000000 0x100000 --filename
  f.bin` in the preloader window and unpack the zones (console at
  0x4d09f000, pmsg at 0x4d0df000).
- **LK log**: `mtk r expdb` (ring buffer; find a boot by its dtbo_size or
  zimage size).
- **Keyboard light**: heartbeat = kernel, fast blink = init feeding the
  watchdog, solid = wdtest, N blinks = USB diagnosis code (initramfs/init).

## Flashing host

Since 2026-11-26 the Astro is flashed from **livingwall** (192.168.0.8;
`ssh atzero@192.168.0.8`, images in `~/Build/astro-backup`, copy + sha256
check before every handoff), by its **right-hand** USB-C port (the only port
that does ADB/MTP/download mode). The user runs every `mtk w` there. Before
that it was **Monolith** (192.168.0.235), which still holds the older
images and is the route for `bin/astro-sh` / USB networking. This build
machine (aarch64) builds images and copies them over. Day-to-day access is
Wi-Fi SSH: `ssh atzero@192.168.0.138` (DHCP; may change). The USB link is
SSH-only (Astro 10.15.21.1 leases the host 10.15.21.2, no router/DNS/NAT).

## Rules (inherited from cosmo-linux618 — read its AGENTS.md for history)

1. **Base + file-tree delta, no patch files.** Upstream pinned in
   `kernel/BASE`; changed/added kernel files live whole under
   `kernel/delta/` at their kernel-relative path; config fragment in
   `kernel/config/astro.config`.
2. **Record before you forget.** Every fact with a date and a receipt;
   every session in `docs/session-log.md`; every flash logs kernel release
   and image sha256.
3. **Panel rule.** LK initialises the panel. No mediatek DSI/display
   pipeline or panel init until the panel ID and init path are confirmed;
   first boots use LK's framebuffer via simpledrm.
4. **Never flash something you cannot identify or undo.** P0 backups first
   (`backup/` is gitignored: IMEI/NVRAM/seccfg are device-unique and this
   repo is public).
5. **Never flash an image that can strand the device.** The reset escapes
   (power-key reset, watchdog reset) are established, below; they exist so
   a hung board can always be rebooted. **No escape re-tests per image**
   (user, 2026-11-25): their mechanisms are PMIC hardware (STRUP_CON12
   0xa12) and the TOPRGU watchdog, so a change is checked by reading 0xa12
   and by keeping the watchdog path unchanged, not by holding the key.
   Status (2026-11-25, `docs/session-log.md`):
   - **Watchdog: observed** with our kernel (try1c `astro.wdtest=1`, init
     never feeds it: board resets, next boot `lk boot reason = 4`).
   - **Power key ~10 s: observed** with our kernel running (normal image,
     init feeding the watchdog) and before the kernel (mtk DA mode).
   - **LK panic → watchdog reset: observed** (try1, try1b).
   - **Debian root (root3, 2026-11-25): observed** power-key reset with
     Debian running, watchdog reset after the handoff (systemd frozen by
     SIGSEGV → reset in 31 s), tripwire (TRY → rescue → Debian).
     `docs/rootfs-plan.md`.
   These hold only while nothing in Linux reaches the MT6359P: its
   power-key reset lives in `STRUP_CON12` (0xa12) and mainline
   `mtk-pmic-keys` writes 0x14c, a different register on this PMIC.
   `bin/build-boot-img.sh` refuses a DTB with pwrap/mt6359/keys enabled
   and a kernel with the pwrap or PMIC keys driver. Changes touching PMIC
   keys, watchdog, reset path, display/panel or a new kernel config need
   an explicit yes to a written pre-flash check. After such a flash: read
   0xa12 (expect 0x21e0).
6. After an mtk write the board stays in download mode until reset by hand;
   `mtk reset` may power the board off (it did on the Cosmo).

## Open questions blocking first boot (P0 — answer from the device)

1. Bootloader **locked** (green), **A/B** slot a, boot + vendor_boot + dtbo (answered 2026-11-25). Still open: boot header version,
   and what LK does with `dtbo` overlays on
   our DTB.
2. ~~LK framebuffer / panel~~ answered 2026-11-25: 0x7dd80000, pitch 4352, eBGRA8888; panel **SH8802B, DSI command mode** (see p0-findings). Was: (the
   defconfig's `td4330_fhdp_dsi_cmd_auo_rt5081` is the MTK reference).
3. LK-injected `/reserved-memory` and `/chosen` (dump `/proc/device-tree`).
4. ~~Storage~~ **UFS** (answered 2026-11-25, `docs/p0-findings.md`).
5. Power-key reset on MT6359P: control is STRUP_CON12 0xa12 bit 13 (mainline keys driver writes a different reg, 0x14c — keep disabled); preloader value,
   mainline behaviour. Watchdog left running by LK?
6. Console: any UART pad? Otherwise framebuffer + ramoops/expdb.

## Where things live

| Path | What |
|---|---|
| `kernel/BASE` | upstream pin |
| `kernel/delta/` | changed/added kernel files, kernel-relative |
| `kernel/config/astro.config` | config fragment over arm64 defconfig |
| `bin/build-kernel.sh` | build (`dtbs` arg = DTB only) → `out/` |
| `bin/build-dtbo.sh` | `out/dtbo.img` from `dtbo/astro-lk.dts` (NOOP=1: no-op) + both LK overlay passes checked offline |
| `bin/build-boot-img.sh` | `out/boot.img`: boot v2 + DT table + AVB footer; refuses PMIC/display/overlay hazards |
| `bin/astro-sh` | run a shell command on the Astro over USB via Monolith |
| `dtbo/` | LK board-config overlay (`astro-lk.dts`) and the no-op overlay |
| `initramfs/init` | bring-up init: watchdog owner, LED codes, USB network/shell, diagnostics |
| `docs/flashing.md` | mtk procedure and stock restore |
| `docs/bringup-checklist.md` | every hardware block, status and the order to do the rest |
| `docs/hardware-map.md` | SoC/board map and mainline status |
| `docs/session-log.md` | dated log of every session |
| `docs/cpufreq-stock.md` | CPU DVFS: stock reference, stages C1-C4, results |
| `docs/frame-pacing.md` | Plasma frame pacing: early flip, TE, KWin/Mesa GPU cost |
| `kernel/config/trace.config` | tracing fragment for test kernels (`KFRAG=`, with `KLOCAL=-trN`) |
| `tools/cpufreq-tests/` | c-test.sh (steps/stress), vfcheck.c (undervolt sampler), fttrans.py |
| `tools/frame-pacing/` | astro-frametrace + analysis, feeders, gpufill.c, tetime.c |
| `backup/` | P0 partition backups (gitignored, never pushed) |
| `experimental/` | unsupported ports/prototypes (one subfolder each, README per experiment; nothing installed by default) |
