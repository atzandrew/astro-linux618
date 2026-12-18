# Session log

## 2026-11-25 — day 0: survey

- Vendor source at `~/Build/astro-kernel`: 4.14.186 MTK BSP, single commit
  `a79860700`. Astro board identified as `k6873v1_64_defconfig` +
  `mt6873.dts` + Aeon `aeon_gpio.dtsi` (grep for `aeon` across the tree).
- MT6873 vs mainline MT8192: 97/102 node addresses equal, pin tables equal
  bar GPIO220–227 (receipts in `docs/hardware-map.md`).
- Repo scaffolded from cosmo-linux618 layout; base pinned to v6.18.58.
- Flashing host Monolith (192.168.0.235): answers ping, but no SSH (port 22
  refused). Device not yet reached; nothing read or written on it.

## 2026-11-25 — Monolith reached; read-only adb survey

- SSH `atzero@192.168.0.235` (EndeavourOS x86_64) works; adb, fastboot,
  mtkclient-git 2.1.4.1.r72 installed. Astro on USB `0e8d:201c`, adb
  authorised (`Astro_Slide_5G_Transformer`).
- Non-root getprop/by-name survey → `docs/p0-findings.md`. Headline: locked
  + green, A/B on slot a, boot + vendor_boot + dtbo, UFS, Android 11.
- Nothing written to the device.

## 2026-11-25 — P0 backup (read-only)

- `mtk printgpt` after `adb reboot`: preloader caught, device unprotected
  (SBC/SLA/DAA off) — `docs/p0-findings.md`.
- `mtk rl p0 --skip userdata` → `~/Build/astro-backup/p0` on Monolith
  (backup stays off git). Needed a hand power-key reset to leave DA mode
  first.
- Backup done (user ran it): 58 partitions, 7.2 GiB, SHA256SUMS written —
  `docs/p0-backup.md`. Preloader LUs still to read.
- Research: no official Planet Linux/Debian release for the Astro found
  (promised Debian/KDE, Kali, Sailfish; Planet's wiki covers Gemini and
  Cosmo only). No reference Linux kernel to borrow from.
- Boot chain decoded from dumps → `docs/p0-findings.md`: boot v2 +
  DTB section, `bootopt=` cmdline, vendor_boot empty, dtbo panel list.
  Panel SH8802B **command mode**; LK FB 0x7dd80000 pitch 4352 BGRA8888.
  First-boot display plan needs a decision (cmd mode ≠ Cosmo).

## 2026-11-25 — bootloader unlocked (stage A)

- User ran `mtk da seccfg unlock` on Monolith: "Detected V4 Lockstate",
  "SecCfgV4 - hwtype found: V4", "Successfully wrote seccfg."
  (`~/Build/astro-backup/unlock.log`). Pre-unlock seccfg: `p0/seccfg.bin`.
- After a power-key reset: LK orange-state warning, then stock Android
  booted. **No userdata wipe** (the wipe belongs to `fastboot flashing
  unlock`; mtkclient rewrites seccfg directly — same as the Cosmo).
- adb: `ro.boot.verifiedbootstate=orange`, `ro.boot.flash.locked=0`,
  `ro.boot.vbmeta.device_state=unlocked`.
- A/B: misc+0x800 bootloader_control decoded (slot a active, successful)
  — `docs/p0-findings.md`.

## 2026-11-25 — try1 built: watchdog escape test — PRE-FLASH CHECK

Images (kernel `6.18.58-astro`, source commit 0511f65 + the build-dtbo
check fix):
- `Image.gz` `5da8edab…6aad`, DTB `76eeca6b…d3a3` (50 KiB, `-@`)
- `dtbo.img` (no-op overlay, 1-entry DT table) `40bdc376…f1d7`
- `boot-wdtest.img` (cmdline + `astro.wdtest=1`) `7e84fff4…7271`
- `boot.img` (same, without wdtest) `4fae0363…c9b5`
Offline checks: packer reproduces stock boot_a/boot_b byte for byte;
our image's header fields equal stock's (addresses, os_version, DT
table); DTB in the image = built DTB; no-op overlay applies (`fdtoverlay`);
kernel image_size 0x28b0000 → ends 0x42930000 < ramdisk 0x47c80000;
ramdisk 0xd61f9 < 64 MiB; `bootopt=` kept; init `sh -n` OK.

**Change:** first image of ours. Flash `dtbo_a` = no-op overlay,
`boot_a` = `boot-wdtest.img`. Nothing else is written.

**Risk flags:**
- New kernel config: yes (first kernel).
- PMIC / power-key reset: **not touchable** — pwrap node disabled,
  `MTK_PMIC_WRAP`/`KEYBOARD_MTK_PMIC` not built, SPMI disabled; the boot
  image build refuses otherwise.
- Display/panel: no DSI, OVL, mmsys, M4U or panel command; simpledrm only
  writes LK's framebuffer memory. No register reads either
  (`astro.dispdump` off). Static image at LK's brightness 255 while the
  test runs: keep the session short (burn-in).
- Watchdog: mtk_wdt (Cosmo delta). This test arms it and never feeds it.
- Reset path: restart handler priority 130 (not exercised by this test).

**Escapes:**
- Power-key ~10 s reset: **observed** today, but only pre-kernel (three
  resets out of mtk DA mode). Linux cannot reach the PMIC in this image.
  Not yet observed with our kernel running.
- Watchdog: LK enables it (mode 0x7d). **Not observed** — this test is
  the observation.

**Expected:** LK orange warning → (keyboard light, slider open)
heartbeat → solid on (init reached, watchdog not fed) → board resets by
itself in ~31-62 s → repeats every boot (`0e8d:2000` re-appears on
Monolith each cycle).

**Failure modes:** LK refuses our image (assert) → LK hang or reset loop
(LK's WDT) → power key, then restore. Kernel hangs early → LK-armed WDT
resets (no "solid on"); if it does not, power key. Keyboard light may
stay dark if it needs a rail we do not turn on: then only the reset
timing tells.

**Restore:** `mtk w boot_a,dtbo_a p0/boot_a.bin,p0/dtbo_a.bin`.

## 2026-11-25 — try1 result: LK asserts before the kernel (AVB footer)

- Flashed by the user: `dtbo_a` = no-op (`40bdc376…`), `boot_a` =
  `boot-wdtest.img` (`7e84fff4…`). Reset loop: on Monolith the preloader
  re-appeared alternately 7 s and 24 s after each LK handoff (09:59:19 →
  10:01:04, six cycles). Too short for the watchdog test.
- `mtk r expdb` (user) → LK log, our boots identified by `dtbo_size : 179`:
  - the no-op overlay applies (`dtb_overlay takes 15 ms`);
  - LK reads its own driver data from **our** DTB: no LED nodes, no
    `i2c_lcd_bias`, no LCM pinctrl ("get idx fail. pinctrl_name:"), so
    it cannot reset/power the panel; both panel ID reads return 0
    (`DSI Read Fail: Polling DSI read ready timeout`), LK falls back to
    `sh8802b_fhdp_dsi_vdo_x900` and sends its init blind
    (`DSI_WaitForNotBusy: 1000`); `fb dump: 0xff000000` (black);
  - `[avb] … boot_a: Error verifying vbmeta image: invalid vbmeta header`,
    `boot state: orange`, 5 s orange wait, then
    **`panic … ASSERT at (platform/common/boot/boot_info.c:554): g_boot_info.hdr_loaded`**
    → WDT reset (`[RGU] rst from: lk`). The kernel never ran.
- Cause: stock `vbmeta_a` chains `boot` (rollback location 3) to
  Planet's key, and AVB is what loads `boot_a`. Unlocked, libavb
  tolerates a rejected key / wrong digest but not missing metadata, so
  with no footer the image is never loaded.
- Fix: `bin/build-boot-img.sh` adds an AVB hash footer as stock
  (`avbtool add_hash_footer`, partition `boot`, SHA256_RSA2048, rollback
  0, 0x2800000), signed with a local dev key (`build/avb/`, not in git).
- Escape observations from try1: **LK's own watchdog reset works** after
  an LK panic (`rst from: lk`, MODE 0x25 → re-armed 0x7d by preloader);
  no power-key or kernel watchdog observation yet.
- Open (display): give LK the vendor panel nodes it looks up in our DTB
  (LCM pinctrl states, `/dsi/panelN`, `i2c_lcd_bias`, LEDs) so it can
  reset and power the panel as stock does — next step after the escapes.

## 2026-11-25 — try1b: AVB passes, LK asserts in its DTB fixups

- Flashed by the user: `boot_a` = `boot-wdtest.img` with AVB footer
  (`eee8a221…f0`). Boots every ~9-27 s (Monolith USB log, 10:11-10:12).
- `mtk r expdb` (agent, quick read; first attempt cut by a reset) →
  `[avb] avb_ret = 0`, `boot state: orange`, `load boot image takes
  5394 ms`, `decompress_kernel takes 797 ms` — **the AVB footer fix
  works**. Then LK's fixups on our DTB: `EMI info incorrect`,
  `[set_fdt_dramc] get_path_offset fail`, `DRAMC info incorrect`,
  `can't find reserved-memory node`, `DRAM dummy read address incorrect`,
  `[SCP] platform_fdt_scp: getting node from dtb fails`,
  `SSPM: no reserved mem found, skip`, `/sleep not found. LINE: 101`,
  `[atf] ATF does not support ram dump`, then
  **`ASSERT at (app/mt_boot/mt_boot.c:991): 0`**. None of these lines
  appears in a stock boot (which logs `[SCP] set core status=okay`,
  `SSPM: set reserved mem status=okay`, `spmfw version: …` there). The
  assert sits before the ssmr step (no "can't find memory-ssmr-features").
- Fix (try1c): carry the vendor nodes from the stock base DTB —
  `/reserved-memory` container + `reserve-memory-sspm_share`,
  `sleep@10006000`, `emicen@10219000`, `dramc@10230000`, `scp-lk`
  (`mediatek,scp`, no reg), `memory-ssmr-features`. No mainline driver
  matches them (grep of drivers/ and sound/).

### try1c PRE-FLASH CHECK

- Images: DTB `9cf8c904…2b8a`, `boot-wdtest.img` `c3b3da0c…e6`,
  `boot.img` `a1dc4f5c…b39` (same kernel `5da8edab…`, same init;
  AVB footer; no-op overlay still applies offline).
- Change vs try1b: DTB only (vendor data nodes above). Writes `boot_a`.
- Risk flags: no new driver, config, PMIC, display, watchdog or reset
  change. New: 5 MiB dynamic `sspm_share` no-map pool in low RAM.
- Escapes: LK panic → WDT reset observed (try1, try1b). Power key observed
  pre-kernel only. Kernel watchdog: not yet observed (this test).
- Expected: as try1 (heartbeat → solid → self-reset 31-62 s after init).

## 2026-11-25 — try1c: LK jumps to our kernel; watchdog reset observed

- Flashed by the user: `boot_a` = try1c `boot-wdtest.img` (`c3b3da0c…`).
  Monolith USB log: boots at 10:18:28 (power key), 10:18:38, 10:19:45
  (+67 s).
- `mtk r expdb` (agent, quick read). Blocks changed since try1b show,
  for our boots: `[SCP] set core status=disabled`, `SSPM: set reserved
  mem status=okay`, `spmfw version: pcm_suspend_v1.43_20200622`, the ssmr
  scenarios + `get ssmr-reserved-cma_memory failed` (as stock),
  `Storage type :2`, our cmdline, **`lk finished --> jump to linux kernel
  64Bit`**, **`[LK]jump to K64 0x40080000`**. Remaining non-fatal:
  `EMI info incorrect`, `/mddriver not found`, `vpu_core0/1 was not
  found, try to create`, `'mediatek,dfd_cache' not found`.
- Two jumps logged: the first with `lk boot reason = 0` (power key), the
  next boot with **`lk boot reason = 4`** (`BR_WDT_BY_PASS_PWK`: watchdog
  reset). **Watchdog escape OBSERVED with our kernel running.** The
  ~67 s cycle fits LK ~12 s + kernel/init + 31-62 s unfed watchdog.
- Not yet known: whether init was reached (keyboard light "solid on"),
  i.e. whether the reset came from init's unfed /dev/watchdog or from an
  earlier kernel hang with LK's watchdog still armed.

## 2026-11-25 — normal image: init reached, feeding the watchdog

- Flashed by the user: `boot_a` = try1c `boot.img` (`a1dc4f5c…b39`).
  Boot 10:23:53 (preloader), LK running from 10:23:55.
- User: **keyboard light blinking fast** = init's `timer 100 100` LED
  pattern, set only after init opened /dev/watchdog and started feeding
  it. First user-visible proof that our 6.18 kernel runs to userspace on
  the Astro: GPIO (pinctrl-mt8192 on MT6873), gpio-leds, initramfs, init.
- Implies the try1c wdtest resets (boot reason 4) were most likely init's
  unfed watchdog, as designed.
- No self-reset for 100 s (10:23:53 → hold; the wdtest image reset every
  ~67 s), with the keyboard light blinking fast throughout.
- **Power-key escape OBSERVED with our kernel running**: user held power
  ~10 s at ~10:25:2x; preloader re-appeared 10:25:33 (Monolith USB log),
  LK 10:25:36, same image booted again. User confirmed the reset came
  with the hold.
- **Rule 5 status: both escapes observed under our kernel** — watchdog
  (try1c wdtest, boot reason 4) and power key (this boot). Screen: black
  throughout ("nothing on the screen"), as expected from LK's blind panel
  init.

## 2026-11-25 — display: LK's board config comes from `dtbo` on LK's own DTB

- Diff of LK-only display messages, stock vs our boots (try1c expdb):
  stock finds `gpio_init_default` ("Found perperty … len 6020"), the
  `/odm/led@0-6` nodes ("backlight hw mode is LCM", `SH8802B backlight:
  level = 255`), the LCM pinctrl ("gpio set lcm rst pin"),
  `/dsi/panel2/port/endpoint`, and reads panel status 0x0A = 156;
  ours: "Fail to found property gpio_init_default", "Cannot find LED node",
  "get idx fail. pinctrl_name:", "get panel node failed", 0x0A = 0.
- All of these are in the **stock dtbo** (gpio_init_default, odm LEDs,
  mtkfb/dispsys_config pinctrl, dsi0 panels), not in the stock base DTB.
- LK applies `dtbo` once per boot at ~350 ms, right after
  `load_lk_dtb(): load lk_main_dtb dtb_img_size=171401` (= the size of
  stock's kernel DTB: LK carries its own copy in `lk`) and seconds before
  the boot image is loaded; stock logs no second overlay pass. Our boots
  log `Found /gpio@10005000 at offset 14984` although our kernel DTB has
  no such node → these lookups run on LK's own DTB + dtbo. Our kernel
  still receives our DTB (its gpio-leds node drives the keyboard light).
- Hypothesis: the no-op dtbo removed LK's own board config. Test: stock
  `dtbo_a` back, our boot.img unchanged.

### display test 1 — PRE-FLASH CHECK

- Change: `dtbo_a` = stock (`p0/dtbo_a.bin`, sha256 in p0/SHA256SUMS).
  `boot_a` stays try1c `boot.img` (`a1dc4f5c…`).
- Panel: LK runs its stock init with stock GPIO/LED config — the same
  sequence every stock Android boot runs. Our kernel sends nothing to the
  panel. Brightness: LK's stock 255 → keep the session short (burn-in).
- Risk: if LK also overlays dtbo onto our kernel DTB, the stock overlay
  cannot resolve its labels → "dconfig DT overlay failed, system not
  bootable" / assert → LK panic → watchdog loop (observed escape).
  Undo: `mtk w dtbo_a dtbo.img` (no-op).
- Escapes: both observed with our kernel (unchanged kernel and config).
- Expected: logo/orange screen visible as on stock; then our kernel; the
  keyboard light blinks fast; the screen most likely freezes on LK's last
  frame (SH8802B command mode, nothing triggers new frames yet).

## 2026-11-25 — display test 1 result: LK applies dtbo twice

- Flashed by the user: `dtbo_a` = stock (`p0/dtbo_a.bin`), `boot_a` =
  try1c boot.img. User: **orange-state screen visible** (first time on
  our boot chain). Then a reset loop (~26-32 s, Monolith USB log).
- `mtk r expdb` (agent): LK's own pass works with the stock dtbo
  (`read from lcm 0x0A: 156`, `SH8802B backlight: level = 255`), then
  `ERROR: ufdt_overlay_do_fixups():Couldn't find 'reserved_memory' symbol
  in main dtb`, `boot image dtb_overlay fail`, … `ASSERT at
  (platform/common/boot/boot_info.c:61): g_boot_info.img_loaded`. So LK
  applies `dtbo` to its own DTB (~350 ms) **and** to the kernel DTB
  (~3 s); the second failure is fatal. Watchdog loop as expected.
- Fix: `dtbo/astro-lk.dts`, the six stock fragments LK's display path
  needs (odm LEDs, pio LCM states, mtkfb, dispsys_config, dsi0 panels,
  gpio_init_default), on labels present in both DTBs. Our DTB gets an
  inert `/lk-sink` (no compatible, disabled) with those labels;
  `bin/build-boot-img.sh` points `__symbols__` pio/dsi0 there, so the
  overlay never lands on the real mainline pinctrl/DSI nodes.
- Offline: astro-lk applies to the stock base DTB (= LK's lk_main_dtb,
  171401 bytes); result equals the stock overlay for led@6,
  lcm_rst_out0_gpio, lcm_dsi_te, panel2@0 (phandles aside);
  gpio_init_default identical (1505 cells). Applies to our boot DTB and
  lands only in /lk-sink; real dsi@14010000 stays disabled, no panels.

### display test 2 — PRE-FLASH CHECK

- Images: `dtbo.img` = astro-lk `a86abc6d…a499`; `boot.img`
  `7c8912d8…a58d` (kernel unchanged `5da8edab…`; DTB + /lk-sink, boot DTB
  with redirected symbols); `boot-wdtest.img` `5cc815f6…0528` (spare).
- Writes: `dtbo_a`, `boot_a`.
- Panel: LK's stock panel/backlight/GPIO config (identical to stock's
  fragments) → stock init sequence. No Linux display driver. Brightness
  255, static frame after handoff → short session, burn-in.
- gpio_init_default: LK now sets every pin to the vendor DWS defaults,
  as on every stock boot (it did not with the no-op dtbo).
- Escapes: kernel and config unchanged → both still observed. A failed
  LK pass ends in LK panic → watchdog loop (observed). Undo:
  `mtk w dtbo_a <no-op dtbo>` (`NOOP=1 bin/build-dtbo.sh`) or stock.
- Expected: LK logo/orange screen, `lk finished --> jump`, keyboard light
  fast blink, no reset loop; the screen most likely stays frozen on LK's
  last frame (command-mode panel).

## 2026-11-25 — display test 2 result; burn-in guard

- Flashed by the user: `dtbo_a` = astro-lk (`a86abc6d…`), `boot_a` =
  `7c8912d8…`. User: **keyboard light blinking fast, screen on the orange
  warning**: LK's own overlay pass and the pass on our DTB both succeed,
  LK runs its stock panel init and hands over; our init runs. The
  command-mode panel keeps LK's last frame (orange warning, brightness
  255) indefinitely.
- Burn-in guard (user request): `gpio-hog` GPIO42 (panel reset) output
  low at pinctrl probe. Vendor lcm_unprepare = DCS 0x28, 0x10, reset low,
  bias low; we do only the reset step (no DSI path yet for DCS); reset
  low is also the state LK's init starts from each boot. GPIO87/88 not
  touched.

### display test 3 (reset hold) — PRE-FLASH CHECK

- `boot.img` / `boot-wdtest.img` with the hog (DTB only changed); dtbo
  unchanged (astro-lk). Writes `boot_a`.
- Panel: one GPIO (reset) driven low by Linux after LK's normal init; no
  DSI, no DCS, no rail. Expected: orange screen during LK, then black
  within ~1 s of the kernel starting. Next boot's LK reset+init restores.
- Escapes: kernel/config unchanged → both still observed.
- Result (user ran `mtk w boot_a boot.img`, `c3486e4c…`): **orange
  warning during LK, then blanked**, no garbage or flicker; keyboard
  light blinking fast (init feeding the watchdog). Burn-in guard works.

## 2026-11-25 — usb1: USB gadget network — PRE-FLASH CHECK

- DTS: `ssusb: usb@11201000` (`mediatek,mt8192-mtu3`, mac 0x11201000,
  ippc 0x11203e00, SPI 96, u2port0 only), OTG + role switch defaulting to
  peripheral, high-speed, `u3p-dis-msk = <1>` (Cosmo recipe); T-PHY
  `u3phy0` re-enabled. No vbus/vusb33 supply (PMIC stays out of reach).
- Config: `USB_MTU3=y` (dual role), `USB_LIBCOMPOSITE=y`, `USB_ETH=y`
  (g_ether CDC ECM), RNDIS off. Kernel `92ff386d…`, DTB `fc86347a…`.
- Cmdline: `g_ether.dev_addr=42:00:15:21:01:01
  g_ether.host_addr=42:00:15:21:01:00`. Init: usb0 = 10.15.21.1, udhcpd →
  host 10.15.21.2, `telnetd`, `nc -lk -p 2323 -e /bin/sh`
  (`bin/astro-sh` drives it via Monolith + socat).
- Images: `boot.img` `5bb2631a…48fb`, `boot-wdtest.img` `eb016b91…c41d`;
  dtbo unchanged (astro-lk `a86abc6d…`). Writes `boot_a`.
- Risk flags: **new kernel config** (USB only). New hardware access: SSUSB
  IP (infracfg SSUSB gate, apmixed USBPLL, T-PHY u2 port init). No PMIC,
  watchdog, reset-path or display change (GPIO42 hold kept).
- Escapes: watchdog and power key observed with the previous kernel;
  nothing here touches PMIC keys, watchdog or keyboard input, so they
  stand. Worst case for USB: no usb0 (init logs it and keeps feeding the
  watchdog) or a hang in USB probe (kernel worker keeps the watchdog fed
  only while the kernel lives: a hard hang → watchdog; a soft hang → power
  key).
- Expected: keyboard light fast blink as before; on Monolith a new
  `42:00:15:21:01:00` cdc_ether interface, DHCP 10.15.21.2,
  `telnet 10.15.21.1` works.

## 2026-11-25 — usb1 result: gadget up, link never seen; RAM log channel works

- Flashed by the user: `boot_a` = usb1 boot.img (`5bb2631a…`). Keyboard
  light fast blink (init alive); nothing new on Monolith's USB.
- Blink-code image (`boot-logreset.img`, `6449863e…`, `astro.logreset=1`):
  user saw **3 blinks** = UDC present, usb0 present, state "not attached".
- **Log channel**: after the image's deliberate watchdog reset, `mtk da
  peek 0x4d000000 0x100000` (agent, quick read) → ramoops `DBGC` at
  0x4d010000, console zone 0x4d09f000 (27 KiB of our kernel's log) and
  pmsg zone 0x4d0df000 (init's ASTRO-DIAG). **RAM survives a watchdog
  reset** (power-key reset untested here; it did not on the Cosmo).
- Kernel log: `mtu3 11201000.usb: … IP version 0x1003(U3 IP)`, `dr_mode:
  3`, `u3p_dis_msk: 1`, `max_speed: high-speed`, `g_ether ready`,
  `gadget (high-speed) pullup D+` → controller and gadget fine; the host
  never sees the pull-up. Also `simple-framebuffer … probe … failed with
  error -12` (to look at later).
- Candidates: (1) USB mux — right port = GPIO13 `usb_sw` low and GPIO127
  `hdmi_usb_sw` low (vendor aeonusb.c / uswitch.c usb_gpio_init); the
  stock gpio_init_default LK applies sets both output low; (2) PHY setup
  mainline tphy skips: vendor phy-mtk-mt6873.c phy_init_soc sets
  U2PHYDTM1 FORCE_VBUSVALID/FORCE_AVALID/FORCE_SESSEND and
  RG_SSUSB_VUSB10_ON (U3 PHYA bank, 0x11e40b04 bit 29), mainline only the
  RG values (u2_phy_instance_power_on) and never the u3 bank.

### usb2 — test image (init only)

- `boot-usb2.img` (`7424d09e…`): cmdline `astro.logreset=1
  astro.usbforce=1`. Init dumps PHY/IPPC/MAC/GPIO registers (read only),
  then writes the vendor values (DTM1 forces, then VUSB10_ON if still not
  attached), re-reads the UDC state after each step, blink code from the
  final state, record to pmsg, watchdog reset ~30 s later for the RAM log.
  USB PHY register writes only; the vendor writes them every stock boot.
- `boot.img` (`e7f4e743…`): same init without the flags (to end the loop).

## 2026-11-25 — usb2 result: USB network and shell work

- Flashed by the user: `boot_a` = `boot-usb2.img` (`7424d09e…`). User:
  **5 blinks** (configured), and a new device on Monolith.
- Monolith: `0525:a4a1 Netchip … Linux-USB Ethernet Gadget`,
  `enp0s20f0u6 10.15.21.2/24` (NetworkManager DHCP from the Astro's
  udhcpd). `bin/astro-sh 'uname -a'` → `Linux (none) 6.18.58-astro #2 …
  aarch64`. Full dmesg fetched over the shell (`backup/usb2-dmesg.txt`).
- `/tmp/usbregs.txt`: "udc state: not attached" → **"after
  vbus/avalid/sessend force: configured"**. VUSB10_ON not needed.
- Fix moved into the kernel: delta `drivers/phy/mediatek/phy-mtk-tphy.c`
  adds the u2 port property `mediatek,force-vbus-valid` (sets
  U2PHYDTM1 FORCE_VBUSVALID bit 13, FORCE_SESSEND bit 12, FORCE_AVALID
  bit 10 at power-on, next to mainline's RG values); `&u2port0` sets it.
  Kernel `2ad23ce5…`, DTB `32c2938e…`. Init still dumps the registers
  (read only); `astro.usbforce` stays as a test path.
- Also seen in dmesg: `WARNING … arch/arm64/mm/ioremap.c:27` then
  `simple-framebuffer 7dd80000.framebuffer: probe … failed with error
  -12`: LK reserves the framebuffer mapped (mblock map:1), so ioremap of
  RAM is refused. To fix with the display work.

## 2026-11-25 — usb3: USB fix in the kernel

- Flashed by the user: `boot_a` = `81f18d5d…` (kernel `2ad23ce5…` with
  the tphy delta, no test flags). User: 3 blinks, device on Monolith.
- Shell: UDC `configured` at 67 s; `U2PHYDTM1=0x00003426` →
  FORCE_VBUSVALID=1 FORCE_SESSEND=1 FORCE_AVALID=1 RG_VBUSVALID=1
  RG_SESSEND=0 RG_AVALID=1, set by the kernel. **USB device network works
  from the kernel alone.**
- The blink code (3) was a race: init read the state at 0.67 s, before
  the host enumerated. Init now waits up to 10 s for "configured".

## 2026-11-25 — display: LK's path read back; frame-kick test — PRE-FLASH CHECK

- Read-only over the USB shell (`backup/disp-regs-lk.txt`), after checking
  the mmsys clock gates first (CG0 0xF7FC40E0: mutex0/ovl0/rdma0/ovl0_2l
  and dsi0 ungated; CG2 bit0 ungated):
  - DSI0: START 1, MODE_CTRL 0 (command mode), INTSTA 0x4 (TE_RDY),
    PSCTRL 0x2C030CA8, MEM_CONTI 0x3C, CMDQ_SIZE 1, **CMDQ0 0x002C3909**
    (DCS long write 0x2C write_memory_start).
  - MUTEX0: EN 0, SOF 0, MOD0 0x93F7.
  - OVL0_2L (0x14006000) layer 0 addr **0x7DD80000** (console fb);
    OVL0 (0x14005000) layer 1 addr **0x7E754000** (LK logo/warning,
    pitch 4320) on top; OVL0 DATAPATH_CON BGCLR_SEL_IN (background from
    OVL0_2L). RDMA0 1080x2340.
- simpledrm -12: LK's framebuffer mblock is map:1 (in the linear map);
  arm64 refuses ioremap/WC of mapped RAM, so neither `reg` nor
  `memory-region` works as is; a second reservation over LK's mblock is
  what made the Cosmo's LK refuse to boot. Console fb deferred to a real
  driver (mediatek DRM, command-mode DSI).
- Tooling: `bin/astro-sh` waits for the command's own timeout (socat -t);
  init's regdump loop compared against hex (busybox `[` takes decimal
  only) and printed nothing — fixed.

### dispkick1 — PRE-FLASH CHECK

- DTS: GPIO42 gpio-hog removed; `initramfs/init` blanks first thing via
  `/bin/astro-disp reset-hold` (read-modify-write of GPIO DO1 0x10005110
  bit 10; no SET/CLR alias assumed). Kernel unchanged (`2ad23ce5…`).
- `boot-dispkick.img` (`4b2bb7ac…`, `astro.dispkick=1`): init instead runs
  `astro-disp black`: both OVLs SRC_CON=0, ROI_BGCLR=0xff000000, then one
  frame (DSI INTSTA cleared, MUTEX0_EN=1, DSI_START 0→1, wait CMD_DONE,
  MUTEX0_EN=0). No frame → reset hold. Live panel: blank after 600 s.
  `boot.img` (`79cc1fde…`): default reset hold.
- Panel: register writes to LK's already-running path only; the one DCS
  sent is the write_memory_start LK queued itself; black pixels = OLED
  off. No panel init, no rail.
- Escapes: kernel/config unchanged → both stand. A bus stall from a
  register access → kernel hang → watchdog (kernel worker stops feeding).
- Expected: orange (LK) → **black** within ~1 s of the kernel; then colour
  tests over the shell, each ending in `astro-disp black`.
- Result (user flashed `boot-dispkick.img`): screen orange → black as
  before, but now from **our black frame** (`/tmp/dispkick.txt`: "frame
  done (5 ms, INTSTA 0x00000016)"; GPIO42 still high, `0x10005110 =
  0x400`: panel live, not in reset).
- `astro-disp color 0xff000060` (11:23:08) → user: **"blue!"**; 20 s
  later `astro-disp black` → frame done. **Linux drives the SH8802B
  through LK's command-mode path**: OVL background + MUTEX0_EN +
  DSI_START, CMD_DONE in 5 ms.

### dispfb1 — PRE-FLASH CHECK

- DTS: `/reserved-memory/astro-fb@70000000` (10 MiB, no-map) and
  `chosen/framebuffer@70000000` (simple-framebuffer 1080x2340, stride
  4352, a8r8g8b8) replacing the node on LK's framebuffer. Range checked
  free on the running kernel: `/proc/iomem` 4d100000-77feffff System RAM,
  only 5feff000 reserved inside; LK's mblocks (DT) none near it.
- `astro-disp fb`: OVL0 SRC_CON 0 (LK logo layer off), both BGCLR black,
  OVL0_2L L0 address = 0x70000000 (LK's layer setup otherwise kept: pitch
  0x1100, L0_CON 0x21FF), OVL0_2L SRC_CON 1, one frame. `kick`: frame only.
- Images: `boot-dispkick.img` `a9765ff1…` (dispkick: black frame at
  init), `boot.img` `562f3bb2…` (reset hold). Kernel unchanged.
- Risk: a reservation LK does not know about (non-overlapping; the Cosmo's
  no-map scp_fw_mem at 0x50000000 was accepted). If LK refused it: LK
  panic → watchdog loop (observed escape) → reflash.
- Test plan (shell): write bands with alpha 0xff into /dev/fb0, `astro-disp
  fb`, ~10 s, `astro-disp black`.
- Result (user flashed `boot-dispkick.img` `a9765ff1…`): boots black as
  before; LK accepted the new no-map reservation; `[drm] Initialized
  simpledrm 1.0.0 for 70000000.framebuffer`, `fb0: simpledrmdrmfb` (fbdev
  shadow stride 4320; simpledrm blits to the 4352-stride buffer).
- `astro-disp fb` after writing test bands to /dev/fb0 → user: **the
  kernel boot console with accurately coloured penguins** (fbcon had been
  drawing into our buffer all along; command mode shows it only on a
  frame). First attempt's bands were broken (shell variables drop NUL
  bytes: rows of 2160 bytes); fixed with printf-to-file rows (4320 bytes,
  verified with od).
- With fbcon unbound (`vtcon1/bind = 0`): user sees **white, red, green
  stripes** (bytes ff ff ff ff / 00 00 ff ff / 00 ff 00 ff) with leftover
  console text: **format a8r8g8b8 (BGRA in memory) and stride 4352
  confirmed on glass.** Each exposure ~10 s, then `astro-disp black`.

## 2026-11-25 — console1: visible console with idle blanking — PRE-FLASH CHECK

- LK's `zone-movable-cma-memory` node: empty (only `name`), reserves
  nothing; MemTotal 7386408 kB.
- `initramfs/astro-console`: while active (new kernel message, or
  `astro-disp wake`), ~5 frames/s via `astro-disp kick`; after 60 s idle a
  black frame and no more frames until the next activity. Init's main
  loop blanks the panel (black + reset hold) if the helper dies.
- Default boot now: black frame (not reset hold) + astro-console;
  `astro.noconsole=1` or a failed black frame → reset hold. Init only;
  kernel/DTB unchanged. `boot.img` hash below.
- Burn-in bound: a static console stays lit at most ~60 s after the last
  activity (plus LK's own orange frame during boot, as always).
- Image: `boot.img` `0df962b1…9c39` (writes `boot_a`).
- Result (user flashed `0df962b1…`): **console visible** on a normal boot.
- Orientation: `rotate_all = 1` → user: **upright with the slider open**.
  "Only ~2/5 of the screen": the console is 146x33 (TER16x32, landscape;
  67x73 portrait at boot); full-width ruler rows 1/16/32 → user: fills
  the screen ("fixed!") — the 2/5 was just short kernel lines.
- `fbcon=rotate:1` now on the cmdline (build-boot-img.sh). Image includes
  the blink-code wait (configured) fix.

## 2026-11-25 — ufskbd1: UFS and keyboard — PRE-FLASH CHECK

Read only over the USB shell first (kernel `2ad23ce5…` running):
- infracfg CG2_STA (0x100010ac) = 0x00000100, CG3_STA = 0x0800C800: UFS
  gates (CG2 bits 11/12/13/28/29/30, CG3 bit 5) all ungated (LK uses UFS).
- UFSHCI 0x11270000: CAP 0x3587071F (no MCQ), VER 0x200, HCE 1, HCS
  0x10F, REG_UFS_MTK_IP_VER 0x20160706 = mainline `IP_LEGACY_VER_MT6893`.
  0x144 (XOUFS/REFCLK_CTRL) = 3 (request+ack).
- GPIO: MODE15 0x00111111 (GPIO122/123 = SCL8/SDA8 already), GPIO5 output
  **low** (AW9523 HWEN: chip in shutdown), GPIO2 input high (INT idle).

Vendor vs mainline:
- UFS SiP: vendor `MTK_SIP_KERNEL_UFS_CTL` 0x82000276 with cmd 2 (device
  reset, 0 then 1) and 8 (ref clk) = mainline `MTK_SIP_UFS_CONTROL`
  BIT(1)/BIT(3). Mainline also sends BIT(2) crypto enable (failure only
  clears the crypto cap). Vendor `ufs_mtk_init_mphy` is empty → no phys.
- Mainline bug for legacy IPs: `ip_ver >= IP_VER_MT6989/MT6899` checks
  match 0x20160706 (MMIO_OPT_CTRL_0 DDR_EN write, VS_DEBUGOMC 0x100).
  Delta `drivers/ufs/host/ufs-mediatek.c` adds `!host->legacy_ip_ver`.
- Keyboard: vendor `aw9523_key.c` key_map[] = the Cosmo's matrix exactly
  (8 rows P0, 7 cols P1); Fn → KEY_LEFTMETA as on the Cosmo. Cosmo driver
  `aw9523-keypad.c` + Kconfig/Makefile copied (they differ from base only
  by the AW9523 entry). Stock: i2c8 400 kHz open-drain, EINT2 level-low
  (GPIO2 pull-up), HWEN GPIO5 (driver: reset-gpios active low, same
  5 ms low / 5 ms high pulse as vendor).

Image `boot-ufskbd1.img` = `boot.img` `8d6ec3a0…0d90` (kernel Image.gz
`05085538…`, DTB `c27311f1…`):
- Config: +SCSI_UFS_MEDIATEK (selects PHY_MTK_UFS, RESET_TI_SYSCON; no
  nodes for either), EFI_PARTITION, I2C_MT65XX, KEYBOARD_AW9523.
  pwrap / PMIC keys / DRM_MEDIATEK still off (build-boot-img checks pass).
- DTS: `ufshci@11270000` (4 vendor clocks, 2 lanes, no vcc-supply, no
  phys, no resets), `&i2c8` okay with only keyboard@5b, GPIO2 pull-up.
- Init: every /dev/sd* set read-only (blockdev --setro) in the main loop
  unless `astro.ufsrw=1`; diag record gets ufs/i2c lines.

Rule 5:
- PMIC: unreachable as before (no pwrap). VEMC (UFS VCC) not described,
  so Linux can never turn it off. i2c8 carries only AW9523 + a camera
  EEPROM; the PMIC/charger are on pwrap / other buses.
- Watchdog / power key: kernel config changed → re-observe. Expected
  failure modes: UFS host/UIC hang or an ATF SMC that never returns →
  watchdog (kernel stops feeding / init never starts) → reset; i2c hang →
  only the keyboard. Power key ~10 s is PMIC hardware, unaffected.
- UFS writes: Linux UFS init writes host registers, a device reset, and
  volatile flags (WriteBooster enable); no `ref_clk` clock so bRefClkFreq
  is never written. Nothing mounts or writes any LU; init marks them ro.
- Worst case: board in a reset loop → `mtk w boot_a boot-dispkick.img`
  (`a9765ff1…`, booted 2026-11-25) from download mode. Note: the board
  runs `0df962b1…` (console1; cmdline has no `fbcon=rotate:1`), which is
  not on Monolith; Monolith `boot.img` `836308e4…` (11:38, +rotate) was
  never flashed.

Test plan: shell: dmesg ufs/scsi, `/proc/partitions`, `blkid`-free GPT
names via `/sys/block/sd*/sd*/uevent` (PARTNAME), read 4 KiB from a few
partitions and compare with backup/ hashes; then evdev keypresses
(`hexdump /dev/input/eventN`) while the user types. Then power-key 10 s
escape with this image.
- Result (user flashed `boot-ufskbd1.img` `8d6ec3a0…`): boots.
  - **UFS works**: `ufshcd-mtk … legacy IP version - 0x20160706, is
    legacy : 1`, device reset done, SK hynix H9HQ15AFAMADAR (A102); LU0
    sda 4 MiB, LU1 sdb 4 MiB (preloader boot LUs), LU2 sdc 119 GiB with
    57 GPT partitions, names = stock (boot_a sdc30, super sdc55, userdata
    sdc56, …). One `dme-set: attr-id 0x15d4 val 0x3 failed 0 retries`
    (harmless so far). All /dev/sd* read-only (init).
  - Read check: full-partition sha256 of lk_a, lk_b, vbmeta_a, logo,
    tee_a = the P0 backups (Monolith p0/); dtbo_a = out/dtbo.img
    (`a86abc6d…`, our overlay).
  - **Keyboard failed**: `aw9523-keypad 0-005b: chip id -110`; every
    i2c8 transfer timed out, 0 interrupts. GPIO5 high after probe (HWEN
    released).

## 2026-11-25 — i2c8 is multi-channel: the AP channel is at +0x100

- Hand-ungating i2c8 (topck CLK_CFG_10 bit 15 = i2c_sel gate, infra CG0
  bit 11, imp_iic_wrap_s 0xe00 bit 1) before reading: with any of the
  three gated the block reads 0. Note: mainline gates i2c_sel; the vendor
  clock driver never does (INV_MUX_GATE).
- With clocks on: at base+0 only SLAVE_ADDR/INTR_MASK keep writes;
  CONTROL/TIMING/START read 0 mid-transfer while AP-DMA sits enabled.
  At base+0x100 registers read back what is written; ch1 START = 0x2
  (RESUME_ARBIT). Vendor (i2c-mtk.c, mt6873.dts i2c8 `ch_offset_default
  = <0x100>`) inits on ch0 ("shadow") and programs every transfer on ch1;
  it also asks ATF (SiP 0x820002A0) for MULTI_DMA shadow mode.
- Test module (copy of mainline i2c-mt65xx with knobs, bound by
  driver_override after unbinding the built-in): base+0x100 →
  `input: Integrated keyboard`, IRQs. Knob sweep (chip ID read 0x23):
  ch1 alone works; shadow init and MCH FIFO clear not needed; ch0 times
  out even with them. No SMC needed.
- User typed: **keymap correct, Shift works**, some letters doubled, Fn
  does nothing. Capture (88 events): no phantom press/release; the
  doubles are autorepeat (repeat events 250 ms after press: input-core
  default delay; keystrokes here are held 200-250 ms). Fn = KEY_LEFTMETA
  as on the Cosmo, whose Fn layer is userspace (gemini-debian xkb
  `cosmo`, console remap.inc), so nothing in this initramfs.

### ufskbd2 — PRE-FLASH CHECK

- DTS: `&i2c8` reg = <0x11d01100 0xf00> (+ DMA window unchanged). No
  driver change for I2C.
- Keyboard driver (Astro delta copy): `input_enable_softrepeat(500, 33)`.
- Image `boot-ufskbd2.img` = boot.img `da6b9665…d0da` (Image.gz
  `8e983863…`, DTB `f5397256…`). Config unchanged from ufskbd1; rule 5
  checks pass. Escapes: power key still to be re-observed on this
  kernel family.
- Result (user flashed `boot-ufskbd2.img` `da6b9665…`, kernel #5): boots;
  `input: Integrated keyboard as …/11d01100.i2c/i2c-0/0-005b` at 0.64 s
  with the built-in mainline I2C driver; UFS probes at 0.87 s (10.9 s on
  ufskbd1, after the I2C timeouts). User typed: **no doubles**. Capture:
  96 presses, 26 repeats (keys held > 500 ms only), one re-press 60 ms
  after release (possible bounce, watch).
- **Power key ~10 s: observed** on kernel #5 (ufskbd2): user held power
  with the Astro booted normally, also with USB/power disconnected →
  reset by itself, booted back; LK cmdline `androidboot.bootreason=
  reboot_longkey`. (Watchdog escape not re-run on this kernel; the
  watchdog path is unchanged.)

## 2026-11-25 — ufskbd3: UFS adapt-type fix, blink code once — PRE-FLASH CHECK

- UFS on kernel #5: link HS_GEAR3 / HS_RATE_B / 2 lanes / FAST_MODE,
  idle HIBERN8 (`power_info`). The one error, `dme-set: attr-id 0x15d4
  val 0x3 failed`, is PA_TXHSADAPTTYPE (UniPro 1.8, HS-G4 only) written
  unconditionally by mainline `ufs_mtk_pre_pwr_change`; the vendor
  writes it only on G4 hosts. The failure made the hook return an error
  and ufshcd fell back to the desired mode (same result). Delta: skip it
  on legacy IPs.
- Init: the USB code blinks once, then the keyboard light stays off; a
  USB failure (code 1-4) keeps repeating.
- Image `boot-ufskbd3.img` = boot.img `8c078f41…225f` (Image.gz
  `ccdb8689…`, DTB `f5397256…` unchanged). Config unchanged; rule 5 checks
  pass. UFS power-mode change only; escapes as on ufskbd2.
- Result (user flashed `boot-ufskbd3.img` `8c078f41…`, kernel #6): no
  0x15d4 error; link still HS_GEAR3 / RATE_B / 2 lanes / FAST_MODE. LED:
  user saw ~2 s of rapid blinking (init's fast-feed timer while waiting
  for USB, then the code), then off (brightness 0, diag code 5).
  "Acceptable for now."

## 2026-11-25 — fn1: Fn layer on the console — PRE-FLASH CHECK

- Stock layout source: Android has no device kcm (system/vendor/product
  keylayout + keychars are Generic/qwerty/Virtual only). Planet's layouts
  ship in `system/app/Planet_Keyboard` (IME): res/raw/
  keyboard_layout_*_gemini.kcm, the same set as Gemini/Cosmo. Extracted on
  Monolith (~/Build/astro-extract, lpunpack of p0/super.bin; not in repo).
- `english_us_intl_gemini.kcm` fn: 1-0 = ~ ` £ € < > [ ] { }, I/O/P =
  + - =, J/K/L = _ ; ", APOSTROPHE = :, M = ', arrows = PgUp/Home/PgDn/
  End. Base layer: APOSTROPHE key = \ |, Shift+, = /, Shift+. = ?,
  Shift+Backspace = forward delete. **Identical to gemini-debian's xkb
  `cosmo(us)`** (level 3 = Fn), so the rootfs can reuse the Cosmo layout.
  UK kcm differs (1-3 = | # \, K = @, L = ;, M = `).
- Console: `bin/make-defkeymap.py` writes delta
  `drivers/tty/vt/defkeymap.c_shipped` = base table with only these
  entries changed (Fn = KEY_LEFTMETA = AltGr in all 7 maps; altgr map =
  kcm fn; base/shift differences above). No userspace keymap tools.
- astro-console: a keypress (i2c8 interrupt count) now counts as
  activity, so typing wakes the panel like a kernel message.
- Image `boot-fn1.img` = boot.img `5f3808ef…7d35` (Image.gz `4ebf0215…`).
  Console keymap + init helper only; config/DTB unchanged; escapes as on
  ufskbd2/3.
- Result (user flashed `boot-fn1.img` `5f3808ef…`): **Fn keys working.**
  User: Esc shares the power key; wants Esc for presses up to 1.5 s and
  power beyond, as on the Cosmo.

## 2026-11-25 — Esc/power key: read-only look at the MT6359P

- The key is the PMIC PWRKEY (no Esc in the AW9523 matrix). Read-only
  PMIC reads by hand through pwrap WACS2 (`/tmp/pmicrd`, mainline
  pwrap_read16 ARB protocol: idle → CMD=addr → WFVLDCLR → SWINF_2_RDATA
  → VLDCLR; no PMIC writes). pwrap INIT_DONE2 = 1 (LK/ATF set it up).
  - HWCID 0x8 = 0x5930 (MT6359P).
  - TOPSTATUS 0x2a = 0x000e; bit 1 = PWRKEY debounce, 0 = pressed.
    User pressed 3 taps + a "2 s" hold: 0.26 / 0.22 / 0.26 s and
    **1.59 s** (a deliberate 2 s hold measured 1.6 s).
  - STRUP_CON12 0xa12 = 0x21e0 (bit 13 PWRKEY_RST_EN set: the 10 s escape).
  - TOP_RST_MISC 0x14a = 0x0225; 0x14c reads 0x0000. **Vendor map:
    0x14a = TOP_RST_MISC, 0x14c = its SET alias, 0x14e = CLR.** Mainline
    `MT6359_TOP_RST_MISC 0x14c` is the SET alias; mtk-pmic-keys does a
    read-modify-write there at every probe (lp_reset_setup).
  - PSC_TOP_INT_CON0 0x910 = 0x0025.
- Vendor PMIC interrupt: pio EINT 214 level-high (stock DTB), pwrkey /
  pwrkey_r hwirqs 0x30 / 0x32.
- Mainline pwrap probe on mt6873 (mt6873_regs defines 8 registers):
  skips init when INIT_DONE2 is set, but writes WDT_SRC_EN (undefined
  index → offset 0), TIMER_EN = 3, INT_EN = BIT4|BIT5 and its IRQ handler
  uses undefined INT_FLG/INT_CLR (offset 0). Same as on MT8192
  Chromebooks; unverified against this ATF/SSPM.

## 2026-11-25 — end of session: burn-in bug found

- init's 30 s "alive" kmsg line counts as console activity in
  astro-console, so the idle blank (60 s) never fires and the console has
  been lit all along on every image since console1. To fix first next
  session (AGENTS.md next candidates 00). Blanking the panel from here
  was refused by the session's permission check; handed to the user.

## 2026-11-25 — chg1: i2c5 bus for the MT6360 charger; burn-in fix — PRE-FLASH CHECK

- Goal: stop the battery draining under our kernel. First find out
  whether the MT6360 charges at all with no Linux driver.
- What we know without new writes: MT6359P `CHR_CON0` 0xa88 = 0x0001
  (RGS_CHRDET: VBUS seen, Monolith port). Gauge `FGADC_CUR_CON0` 0xd8a =
  0xfe50 and CAR 0xd16/0xd18 did not move in 5 s: latched values that
  need a PMIC write (FG_SW_READ_PRE) to refresh, so not read further.
- Vendor MT6360 charger DT (mt6360.dtsi): ichg 2.0 A, aicr 3.2 A, mivr
  4.4 V, cv 4.4 V, ieoc 150 mA, safety timer 12 h, **en_wdt = 1** (the
  vendor kernel kicks a charger watchdog; what the charger does when
  nobody kicks it is what to read first).
- DTS: `&i2c5` okay, 400 kHz, no children (single-channel controller,
  vendor reg size 0x1000, no ch_offset). SCL5/SDA5 GPIO202/203 already
  mode 1 (MODE25 0x11111111 read on the running board).
- astro-console ignores init's "astro-init: alive" kmsg lines
  (AGENTS.md item 00): the 60 s idle blank fires again.
- Image `boot-chg1.img` = boot.img `d9df3c73…b06e`. Image.gz `4ebf0215…`
  unchanged from fn1, DTB `ad6a9cfe…`, initramfs `7e27bde1…`.
- Pre-flash check: no PMIC/pwrap/keys/watchdog/reset/display change
  (rule-5 checks in build-boot-img.sh pass). i2c5 probe only resets the
  AP I2C controller; nothing on the bus is written by the kernel.
  Escapes as on fn1 (kernel identical). Plan after boot: read-only
  `i2cget`/`i2cdump` of MT6360 PMU 0x34 (charger status, HZ/CHG_EN,
  AICR/ICHG, watchdog) — no i2cset without a written check.
- Result (user flashed `boot-chg1.img` `d9df3c73…`, kernel #7 as fn1):
  booted; i2c5 = /dev/i2c-1, `i2cdetect -r` finds 0x1a, 0x34, 0x4e,
  0x64. Read-only `i2cdump -f 1 0x34` (no writes), decoded against
  mainline mt6360_charger.c and the vendor mt6360_pmu_chg.h:
  - CHG_CTRL1 0x11 = 0x00: no HZ, no force sleep, no OTG.
  - CHG_CTRL2 0x12 = 0x1b: **CHG_EN = 1**, CFO_EN, TE_EN, IINLMTSEL = AICR.
  - CHG_CTRL3 0x13 = 0x22: **AICR 500 mA** (sel 8), ILIM_EN 0.
  - CHG_CTRL7 0x17 = 0x10: **ICHG 500 mA** (sel 4). CV 0x14 = 0x5a: 4.35 V.
    MIVR 0x16 = 0x0d: 4.5 V. IEOC 0x19 = 0x3c: 250 mA.
  - CHG_CTRL12 0x1c = 0x02: safety timer enabled; timer field 0 (by
    the vendor table {4,6,…} h that is 4 h; field position not checked).
  - CHG_CTRL13 0x1d = 0x52: **charger watchdog off** (bit 7 = 0); nothing
    needs kicking.
  - DEVICE_TYPE 0x22 = 0x50: BC1.2 off (USBCHGEN 0); USB_STATUS1 0x27 =
    0x60 → type 6 = "BC1.2 disabled".
  - **CHG_STAT 0x4a = 0x62: charge in progress, VBAT_LVL = 1 (fast charge).**
  So the MT6360 charges with no Linux driver, at LK's safe defaults
  (500 mA in, 500 mA to the battery). Whether the battery gains net
  charge under our load is not measured (gauge needs a PMIC write;
  MT6360 ADC needs a conversion start = a write).

## 2026-11-25 — chg2: MT6360 on mainline drivers — PRE-FLASH CHECK

- Direction (user): drivers as mainline-ready as possible; shell pokes are
  for learning only. Vendor BSP = reference for values, not code.
- Read-only audit on chg1 (i2ctransfer to 0x1a/0x64, 1-byte CRC reads;
  enable = bit 6 of the CTRL register, vsel via mainline tables):
  | rail | vendor name | en | vsel | V |
  |---|---|---|---|---|
  | BUCK1 | VMDLA | on (0xc4) | 0xa5 | 1.125 V |
  | BUCK2 | VDRAM1 | on (0xc4) | 0x5a | 0.75 V |
  | LDO6 | VMDDR | on (0xc4) | 0x25 | 0.75 V |
  | LDO7 | VDRAM2 | on (0xc4) | 0x10 | 0.60 V |
  | LDO1 | VFP | off (0x80) | 0x40 | 1.8 V |
  | LDO2 | VTP | off (0x80) | 0x40 | 1.8 V |
  | LDO3 | VMC | off (0x80) | 0xb0 | 3.0 V |
  | LDO5 | VMCH | off (0x80) | 0x25 | 2.95 V |
  DRAM rails live on the MT6360: they must stay always-on and in range.
- GPIO24 (IRQB): mode 0, input, SMT, pull-up, **reads 0** (MT6360 holds
  an unserviced interrupt). FOD_STAT 0xe7 = 0x94: CHRDET_EXT = VBUS on
  the right port (vendor aeonusb.c: both ports charge).
- DTS: `pmic@34` "mediatek,mt6360" (IRQB GPIO24 edge-falling as vendor
  and mainline boards; pinctrl = the state LK leaves), `charger`
  (vinovp 6.5 V = LK's CTRL19 value = driver default; OTG boost regulator
  described, not enabled), `regulator` (vendor names/ranges, every range
  contains LK's voltage; BUCK1/BUCK2/LDO6/LDO7 always-on). No adc node
  (bound by MFD cell name; the MFD binding has no adc child). No TCPC,
  no LEDs. Binding nit for upstream: mfd yaml says `regulators`, driver
  and in-tree DTs use `regulator`.
- Config: CHARGER_MT6360=y, MEDIATEK_MT6360_ADC=y (MFD/REGULATOR already
  =y from defconfig), TYPEC_MT6360=n.
- Image `boot-chg2.img` = `85613d6b…5542`; Image.gz `639597f3…`, DTB
  `aebbc537…`; initramfs contents unchanged from chg1 (hash differs by
  cpio mtimes only; init/astro-console/astro-disp compared).
- Pre-flash check — what this kernel writes, all on the MT6360 (i2c5),
  nothing on the MT6359P (pwrap still off, rule-5 checks pass):
  - core: masks and acks all MT6360 interrupts (regmap-irq init).
  - charger probe: CHG_CTRL19 VINOVP (same value), DEVICE_TYPE USBCHGEN
    0 then 1 (BC1.2 detection runs on D+/D- once, VBUS present),
    CHG_CTRL2 IINLMTSEL = AICR (same), CHG_CTRL3 ILIM_EN = 0 (same),
    CHG_CTRL10 OTG OC = 3 A (OTG off). Charging stays enabled; AICR/ICHG
    untouched (500 mA / 500 mA).
  - regulators: no write (in range, always-on ones already on).
  - MT6360 reset functions (QONB/MRSTB/AP-watchdog reset) not touched.
  Risks: BC1.2 may drop the USB shell for a moment (host re-enumerates);
  a regulator surprise could hang the board → watchdog/power-key escape,
  then reflash chg1. New kernel → re-observe the power-key escape.
- After boot: dmesg mt6360; /sys/class/power_supply/mt6360-chg*;
  /sys/bus/iio (VBAT, IBAT); /sys/kernel/debug/regulator/summary; GPIO24
  high again; IRQ count changes on unplug/replug.
- Result (user flashed `boot-chg2.img` `85613d6b…`, kernel #8): boots,
  USB shell up (BC1.2 did not drop it). dmesg: no mt6360 errors (adc/
  led/tcpc "Failed to locate of_node" = MFD cells without a DT node, as
  intended; tcpc/led have no driver).
  - power_supply `mt6360-chg.1.auto`: online 1, **status Charging,
    charge_type Fast**, usb_type **SDP** (BC1.2 ran: attach_i fired once),
    ICHG 500 mA, AICR 500 mA, CV 4.35 V, MIVR 4.5 V, IEOC 250 mA.
  - ADC (iio:device0, raw × scale): **VBAT 4.340 V**, VSYS 4.348 V,
    **IBAT 265 mA** (charge current into the battery), IBUS 398 mA,
    VBUS 4.97 V, junction 25 °C. The battery was not drained: near CV.
  - GPIO24 now reads **1** (IRQB released: interrupts serviced).
  - regulator_summary: vmdla 1125, vdram1 750, vmddr 750, vdram2 600 mV
    on; vfp 1800, vtp 1800, vmc 3000, vmch 2950 mV off; otg 5050 mV off.
    Identical to the pre-flash audit.
- chg1 burn-in fix **confirmed** by the user: the panel blanked after
  about 1 min idle (AGENTS.md item 00 closed).
- Replug test (user unplugged/replugged the right port twice, uptime
  ~238 s): mt-eint 24 = 7, chrdet_ext_evt = 4 (2 × out + in), attach_i
  = 3 (boot + 2), usb_type SDP again, USB shell back by itself. Then
  **status Full** (termination), VBAT 4.277 V, IBAT 0, IBUS 162 mA (the
  board on USB power, battery idle).
- User: the **red charging light** comes on at every boot and on each
  replug. That is the MT6360 LED1 in hardware charge-indicator mode
  (vendor DT rgbled trigger "cc_mode"), no driver involved. When
  leds-mt6360 is enabled, LED1 must stay in hardware/CC mode or the
  charge light is lost.
- Power-key escape **re-observed on chg2** (kernel #8): user held power
  ~10 s, board reset, next boot `androidboot.bootreason=reboot_longkey`,
  charger back to Charging. (Watchdog path unchanged; not re-run.)

## 2026-11-25 — pmicA: pwrap + MT6359P core (step 2, image A) — PRE-FLASH CHECK

- Plan and register audit: `docs/pmic-plan.md` (user approved: Esc/power
  split in userspace as on the Cosmo; clean the WDT_SRC write; image A
  before image B).
- Delta `drivers/soc/mediatek/mtk-pmic-wrap.c` (upstreamable):
  `mt6873_regs` gains `PWRAP_INT_FLG` 0x450 / `PWRAP_INT_CLR` 0x454
  (vendor PMIF IRQ_FLAG_3/IRQ_CLR_3); `pwrap_mt6873.wdt_src = 0` and the
  probe skips the WDT_SRC_EN write when `wdt_src` is 0 (mt6873 has no
  such register; mainline and stock both wrote 0xffffffff to offset 0).
  mt8195_regs has the same gap (not changed, can't test).
- DTS: `&pwrap` okay with one child `pmic` "mediatek,mt6359" (EINT 214
  level high, interrupt-controller), no function nodes.
- Config: MTK_PMIC_WRAP=y, MFD_MT6397=y; off: KEYBOARD_MTK_PMIC,
  REGULATOR_MT6359 (was y from defconfig), RTC_DRV_MT6397,
  MEDIATEK_MT6359_AUXADC, SND_SOC_MT6359 (+ the three Chromebook machine
  drivers that select it), SND_SOC_MT6359_ACCDET, SPMI_MTK_PMIF,
  REGULATOR_MT6315.
- Rule-5 guard narrowed (bin/build-boot-img.sh): pwrap allowed only with
  the delta in the built source, exactly one child `pmic` =
  "mediatek,mt6359" with no children, keys/long-press refused, none of
  the MT6359 function drivers in the config. Negative test: a
  `regulators { };` child under pmic → "REFUSING (mt6359 node has
  children)". Found and fixed on the way: `grep -E` has no `\t`.
- Images: `boot-pmicA.img` `afdbac95…8948`, `boot-pmicA-wdtest.img`
  (`astro.wdtest=1`) `44c35a35…905d`; Image.gz `38591225…`, DTB
  `0eccd504…`.
- Pre-flash check — writes this kernel makes:
  - pwrap MMIO: TIMER_EN 0x3E0 = 3 (is 3), INT_EN 0x448 = 0x30 (is 0),
    clock parent osc_d10 (is osc_d10); handler clears 0x454 only if a
    pwrap interrupt fires. No WDT_SRC write, no pwrap init (INIT_DONE 1).
  - MT6359P: **0 to the 10 interrupt-enable registers** (pmic-plan
    table: LDO_TOP_INT_CON0/1 0xffff/0x3fff and PSC_TOP_INT_CON0 0x25 are
    the only nonzero ones); status W1C only if a PMIC interrupt fires.
    Reads: SWCID. **Nothing touches 0xa12 (STRUP_CON12) or 0x14a/0x14c.**
  - MT6360, USB, UFS, keyboard, display: as chg2.
  Escapes to re-observe: power-key hold (normal image), watchdog
  (`boot-pmicA-wdtest.img`). Rollback: `boot-chg2.img`.
- After boot, first: `/tmp/pmicrd 0xa12 0x14a` (expect 0x21e0, 0x0225)
  before any reset; then the IRQ-enable table, pwrap/PMIC IRQ counts (no
  storm), probe log.
- Result (user flashed `boot-pmicA.img` `afdbac95…`, kernel #9): boots,
  shell up. Probe: mt-pmic-pwrap and mt6397 bound; mt6359 cells without
  DT nodes log "Failed to locate of_node" (intended). Read-only, at 22 s:
  **0xa12 = 0x21e0, 0x14a = 0x0225, 0x14c = 0** (unchanged); HWCID
  0x5930; all 10 IRQ-enable registers 0; TOP_INT_STATUS0 0; PMIF
  INIT_DONE 0x1 (no WDT_SRC write), TIMER_EN 3, INT_EN 0x30, IRQ_FLAG_3
  0. IRQ counts: pwrap (GIC 252) 0, mt6358-irq (EINT 214) 0.
- Power-key escape **observed on pmicA** (kernel #9, pwrap + MT6359P core
  running): user held the power/Esc key, board reset, next boot
  `androidboot.bootreason=reboot_longkey`.
- Watchdog escape **observed on pmicA** (user flashed
  `boot-pmicA-wdtest.img` `44c35a35…`, init never feeds the watchdog):
  the board resets by itself and cycles. Monolith kernel log, Astro
  USB: gadget up 13:37:07 → disconnect 13:37:56 → preloader 13:37:59;
  gadget up 13:38:21 → disconnect 13:39:10 → preloader 13:39:13 (~49 s
  from gadget to reset each time). Shell not reached (reset comes before
  DHCP). Both escapes now observed with pwrap + MT6359P core running.
- Back on `boot-pmicA.img` after the wdtest (user), bootreason PowerKey.

## 2026-11-25 — pmicB: power key on mtk-pmic-keys (step 2, image B) — PRE-FLASH CHECK

- Delta `drivers/input/keyboard/mtk-pmic-keys.c` (upstreamable):
  `mt6359p_regs` with the long-press reset in STRUP_CON12 0xa12
  (RST_EN bit 13, KEY_MODE bit 12 = two-key, TD bits 15:14), chosen when
  `MT6359P_HWCID` ≥ `MT6359P_CHIP_VER` (the check mt6359-regulator.c
  already makes); for it `power-off-time-sec` is real seconds through
  the BSP table {8, 11, 14, 5} (absent/unknown = timeout untouched).
  Plain-MT6359 table unchanged (also wrong, untestable here).
- DTS: `pmic/keys` "mediatek,mt6359-keys", long-press-mode 1,
  power-off-time-sec 8, `power` = KEY_ESC + wakeup-source.
- Config: KEYBOARD_MTK_PMIC=y. Guard: keys allowed only as exactly
  `keys { power { } }` with mode 1 / 8 s and the delta in the built
  source. Negative tests: mode 0 → refused; 5 s → refused.
- Images: `boot-pmicB.img` `e5e1299e…1a44`, `boot-pmicB-wdtest.img`
  `d44e9304…9e75`; Image.gz `167fc6a7…`, DTB `b405c43d…`.
- Pre-flash check — new writes vs pmicA (all MT6359P):
  - HWCID 0x8 read (0x5930 → MT6359P table).
  - PSC_TOP_INT_CON0 0x910: PWRKEY + PWRKEY_R enables (bits 0, 2) set
    (intsel update + IRQ enable); was 0x25 under LK, 0 on pmicA.
  - STRUP_CON12 0xa12: read-modify-write, mask 0xf000, value 0x2000.
    0xa12 = 0x21e0 → bits 15:12 already 0x2 → **no write**
    (regmap_update_bits skips unchanged values).
  - On key events: TOPSTATUS 0x2a read, PSC status W1C (MFD handler).
  Nothing else changes. Esc reaches the console; holding still resets
  the board at ~8–10 s (PMIC hardware). After boot, first: 0xa12 again.
  Escapes: power-key hold, watchdog (wdtest image). Rollback: pmicA.
- Result (user flashed `boot-pmicB.img` `e5e1299e…`, kernel #10): boots;
  `mtk-pmic-keys` = input0/event0 under 10026000.pwrap:pmic/mt6359-keys.
  Read-only at 19 s: **0xa12 = 0x21e0** (driver wrote nothing), 0x14a
  0x0225, 0x14c 0, PSC_TOP_INT_CON0 0x910 = 0x0005, TOPSTATUS 0x000e.
- Key test (user: 3 taps + ~2 s hold, twice). Round 1: keys IRQ 48/50 =
  4/4, EINT 214 = 24, pwrap IRQ 0 (busybox hexdump can't read evdev:
  EINVAL on short reads). Round 2 (dd bs=24): EV_KEY **KEY_ESC** press/
  release ×4, held 0.39 / 0.26 / 0.27 / **1.74 s**; IRQs 8/8; 0xa12 still
  0x21e0.
- Power-key escape **observed on pmicB** (kernel #10, keys driver bound):
  user held the key, board reset, next boot `bootreason=reboot_longkey`.
- Watchdog escape **observed on pmicB** (user flashed
  `boot-pmicB-wdtest.img` `d44e9304…`): Monolith USB log, gadget up
  13:55:23 → reset 13:56:11; gadget up 13:56:36 → reset 13:57:25 (48–49 s,
  as on pmicA; each reset re-enumerates the preloader twice). **Step 2
  done: pwrap + MT6359P core + power key on mainline drivers (two
  upstreamable deltas), both escapes observed on A and B.**
- Back on `boot-pmicB.img` (user), kernel #10, no wdtest, bootreason PowerKey, charger Full.

## 2026-11-25 — Step 3A: battery percentage (AUXADC + adc-battery) — PRE-FLASH CHECK

- Read-only look (kernel #10): MT6360 VBAT 4.27 V, IBAT 0 at Full
  (charge-only). MT6359P FG on (0xd08 = 0x2359, FG_ON); FG_CURRENT_OUT
  0xd8a = 0xfe4c (−266 mA) and CAR 0x0113776f frozen over 20 s: LK's last
  latch, not a live drain. LK /chosen: boot_voltage 4230, fg_swocv_v
  42089 (4.2089 V), fg_swocv_i −2630 (−263 mA), imix_r 214.
- Stock DTB battery profiles = vendor source tables (all five equal).
- Plan, deltas, register audit, guard and images: `docs/pmic-plan.md`
  "Step 3". Guard negative tests: 5/5 refused, control passes.
- Images: `boot-bat3a.img` `b812f105…0b97`, `boot-bat3a-wdtest.img`
  `7d04e984…b4fe`. Pre-flash register snapshot
  `backup/pre-bat3a-auxadc-regs.txt` (0xa12 = 0x21e0). Not flashed yet.
- Result (user flashed `boot-bat3a.img` `b812f105…`, kernel #11): boots,
  bootreason PowerKey. **0xa12 = 0x21e0.** Register diff vs the pre-flash
  snapshot (`backup/post-bat3a-auxadc-regs.txt`): only result registers
  (AUXADC_ADC0/3/19/22 cleared by the reset, ADC30 and IMP3 new
  samples); every config register (AUXADC_CON0–20, DIG_3_ELR trims,
  LBAT, NAG, HK_TOP) unchanged.
- Readings on USB, charger Full: MT6359 VBAT raw 22242 × 0.19226 =
  **4276 mV** vs MT6360 VBAT 4272.5 mV (4 mV apart; mainline scale fix
  confirmed). IBAT −2…+1 mA (charger terminated, system on VBUS).
  adc-battery: **capacity 92 %**, voltage_ocv 4.275 V, status
  "Not charging" (helper's Full needs OCV > CV − 38 mV = 4.312 V).
- Note: rest voltage 4.276 V = 92 % of the stock profile because the
  charger terminates at CV 4.35 V (LK's setting); stock battery_cv is
  4.40 V. Not changed.
- BAT_TEMP raw 826 × 1.0986 = 907 mV → 24 kΩ·V/(2.8 V − V) = 11.5 kΩ ≈
  21–22 °C for a 10 kΩ B≈3435 NTC (plausible room temperature; 3B input).
- LK cmdline `has_battery_removed=1` this boot; also seen on earlier
  boots before any PMIC driver (usb1 logs), so not new.
- Unplug test (user, 90 s off USB, typing; logger every 2 s in /tmp):
  current_now **−187…−253 mA** (mean ≈ −200 mA) with status
  Discharging; replug → **+273…+292 mA**, status Charging, charger
  Charging (recharge after the dip). IBAT sign and scale confirmed.
  Terminal V fell 4.273 → 4.194–4.216 V under load while voltage_ocv
  moved only 4.2551 → 4.2523 V; capacity 91 → 90 → 91 %, no jumps.
  Board stayed up through both unplugs (uptime vs Monolith USB log).
  Idle draw on battery ≈ 200 mA (panel blanked, cpuidle.off=1).
- Earlier "previous boot" ramoops was stale (kernel #10 pmicB wdtest).
- To fix in the next image: stock IR compensation uses profile R +
  R_FG 5 mΩ + FG_METER_RESISTANCE 10 mΩ (0.1 mΩ units, stock DTB 0x64);
  factory-internal-resistance should be ~105 mΩ, not 90 mΩ.
- Power-key escape **observed on bat3a** (kernel #11, AUXADC +
  adc-battery running): user held the key, board reset, next boot
  `bootreason=reboot_longkey`; 0xa12 = 0x21e0; capacity 92 % at boot.
- Watchdog escape **observed on bat3a** (user flashed
  `boot-bat3a-wdtest.img` `7d04e984…`): Monolith USB log, gadget up
  14:43:45 → reset 14:44:33; up 14:44:58 → reset 14:45:47; up 14:46:12
  (48–49 s each, preloader enumerates twice per reset, as on pmicA/B).
  **Step 3A done: battery percentage on mainline drivers (three
  upstreamable deltas), both escapes observed.**

## 2026-11-25 — Step 3B: battery temperature — PRE-FLASH CHECK

- Stock NTC = mainline NCP15XH103 table; formula = ntc_thermistor
  connected-ground. Deltas, audit and images: `docs/pmic-plan.md`
  "Step 3B". Images `boot-bat3b.img` `9328ef42…2e27`,
  `boot-bat3b-wdtest.img` `dbca9572…a62e` (on Monolith). Guard re-pinned
  and re-tested (changed source refused). Not flashed yet.
- Result (user flashed `boot-bat3b.img` `9328ef42…`, kernel #12): boots,
  bootreason PowerKey, **0xa12 = 0x21e0**. `ntc-thermistor` probed
  (iio:device2 ncp15xh103, hwmon1). batt_temp raw 814 × 1.0986 =
  894.3 mV → 11262 Ω → 21.97 °C by hand; driver 21968 m°C (IIO), 21920
  (hwmon), `adc-battery` TEMP **220** (22.0 °C, unit fix confirmed).
  Capacity 92 %, OCV 4.274 V, I −2 mA, Not charging (charger Full).
- Power-key escape **observed on bat3b** (kernel #12): user held the key,
  board reset, next boot `bootreason=reboot_longkey`; 0xa12 = 0x21e0.
- Watchdog escape **observed on bat3b** (user flashed
  `boot-bat3b-wdtest.img` `dbca9572…`): Monolith USB log, gadget up
  14:56:47 → reset 14:57:35; up 14:58:01 → reset 14:58:49; up 14:59:14
  (48 s each). **Step 3B done: battery temperature on mainline drivers,
  both escapes observed.**

## 2026-11-25 — Why the charger stops at 4.35 V

- LK sets it: every saved LK log has `mt6360_chg_init_setting: starts` →
  `mt6360_set_cv: cv = 4350` (expdb/try1*, backup/). LK's built-in
  value: its own embedded DTB (= stock DTB) says `cv = <4400000>` on
  `mediatek,mt6360_pmu_chg` and `battery_cv = <4400000>`.
- Stock Android raises it: `mtk_charger` SW JEITA, normal band 10–45 °C
  → `sw_jeita.cv = 0` → `battery_cv` 4.40 V (`jeita_temp_t2_to_t3_cv`
  4.34 V is never used in that band; 4.24 V above 45 °C and 0–10 °C,
  4.04 V below 0 °C).
- Mainline `mt6360_charger` never writes VOREG (no init, no
  monitored-battery), so LK's 4.35 V stays.

## 2026-11-25 — root1: Debian on userdata — first boot

- User flashed `userdata` (`astro-debian-rootfs.img` `1d745041…`,
  gemini-debian `7785797`) + `boot_a` (`boot-root1.img` `0f0fda93…`).
  Booted to Debian 13 trixie, logged in on the panel; SSH from Hydra via
  `-J` Monolith. Handoff `last state: none` → tripwire **OK** after
  multi-user; `is-system-running` = running, no failed units; root
  /dev/sdc56 grown to 111 GiB (growfs); RuntimeWatchdogUSec 30 s;
  panic_on_oops 1; usb0 10.15.21.1 default via Monolith (NAT profile
  `astro-usb` there, tested from rescue: ping + DNS ok). Battery 92 %.
- **Bug: every sdc partition was writable** under Debian (sysfs `ro` = 0;
  sda/sdb ro = 1). Cause: UFS came up late this boot (4.48 s); the handoff
  found userdata in sysfs and ran 2 ms later, but `ufs_ro` walked /dev/sd*,
  where devtmpfs had not made most sdc nodes yet. Nothing wrote them (no
  tool in the image targets them). Fix (boot-root2): ufs_ro walks
  /sys/class/block (mknod if a node lags), and a gate refuses the handoff
  unless every sd device but sdc + sdc56 reads back ro. Gate dry-run on
  the live system: "REFUSE (sdc1 not read-only)".
- Image `boot-root2.img` `2739e141…153c` (kernel/DTB = bat3b).
- root2 result (user flashed `boot-root2.img`): the gate **refused** the
  handoff ("sdc1 is not read-only: staying in the rescue initramfs") —
  the safe outcome. Real cause (also likely behind root1): a partition's
  sysfs `ro` reads 1 while its disk is read-only, and `ufs_ro` skipped
  devices that already read ro; sdc is visited before sdc1…, so no sdc
  partition got its own flag, and all came back writable with
  `--setrw sdc`. Fix (root3): `blockdev --setro` every sd device
  unconditionally. Tested in rescue (no mount): ufs_ro → setrw sdc, sdc56
  → gate PASS, writable exactly "sdc sdc56"; relock → none writable.
- User reported a power-key hold rebooting the board, but bootreason on the
  current boot was PowerKey (fresh power-on) and root2 never ran Debian:
  the power-key escape under Debian is still to be observed.
- Image `boot-root3.img` `abe341b1…29aa`.
- root3 result (user flashed `boot-root3.img` `abe341b1…`): handoff
  "UFS: only sdc + sdc56 writable (60 sd devices checked)", "booting
  Debian … (last state: OK)"; under Debian exactly sdc + sdc56 have
  sysfs ro = 0, the other 58 sd devices ro = 1. Tripwire OK, running,
  astro-console active.
- **Escapes under Debian (root3, all observed 2026-11-25):**
  - Power key: user held it with Debian running → `bootreason=reboot_longkey`,
    next boot Debian (last state OK).
  - Watchdog after the handoff: `/dev/watchdog0` held by PID 1 (fuser).
    `sudo kill -SEGV 1` at 15:48:37 → journal "systemd[1]: Caught <SEGV>
    … Freezing execution" → board reset 15:49:08 (31 s; Monolith USB log),
    `bootreason=lk_crash`. Next boot went to Debian (correct: that boot had
    reported OK; the tripwire is for boots that never reach multi-user).
  - Tripwire: state set to TRY + `systemctl reboot` → reset in ~2 s →
    rescue "last root boot never reported in (RESCUE; next boot tries
    again)", all 60 sd devices read-only; `reboot -f` from rescue → Debian
    (last state RSC) → OK.
  - `systemctl reboot` and busybox `reboot -f` both work (LK reports
    `lk_crash`: the reset goes through the mtk_wdt restart handler, as on
    the Cosmo).
- Rootfs to-dos: `net.ipv4.ping_group_range` (ping fails for users);
  smaller IMAGE_SIZE (≈1.5 G: 670 MB used, growfs fills the partition).

## 2026-11-25 — Wi-Fi W0/W1: stock research, driver stack builds on 6.18

No flash, no device writes (read-only SSH queries; vendor/nvdata read from
the P0 backup on Monolith with lpunpack + debugfs). Details:
`docs/wifi-stock.md`; provenance and every change:
`kernel/delta/drivers/misc/mediatek-connectivity/README.astro`.
- W0: not in mainline. Stock = WMT/STP over BTIF (like the Cosmo) +
  gen4m `connac2x2` (AXI) + A-die MT6635, built from alps-mp-r0.mp1.
  Firmware `soc2_0_*_3b_1`.
- Base chosen: zinwa-q25-linux (MT6789 = soc2_1x1, gen4m Wi-Fi working on
  mainline 7.3; its tree carries `mt6873.c` and gen4m `soc2_2x2`).
  Stock-module log-format match: Motorola R gen4m 92.8 %, zinwa 89.5 %.
  Protocol headers zinwa vs R: RX descriptors additive only;
  nic_cmd_event.h mostly reserved -> version fields, DFS radar report,
  sched-scan SSID count 16 -> 10 (watch sched scan).
- Firmware names resolve to the stock files: `WIFI_RAM_CODE_soc2_0_3b_1.bin`
  (IP set 3 + flavor 'b'). Load addresses from the headers: patch_mcu
  0x0001c000, ram_mcu 0xf0000000, ram_wifi 0xf01d0000 (= plat Wi-Fi EMI
  offset 0x1D0000), ram_bt 0xf0110000. zinwa had hard-coded MT6789 ones
  (Wi-Fi 0x2a…, BT 0x17…): replaced by an in-kernel launcher that reads
  the headers (Cosmo wcn_launcher + `srh_rom_patch`).
- PMIC audit (rule 5 input for W2): mt6873.c writes the MT6359P through
  the MFD regmap only at 17 addresses 0x188e–0x202e (VS2 buck voter/vosel,
  VCN18/VCN13/VCN33_1/VCN33_2 op-mode, VCN13 VOCAL); all match Planet's
  `include/linux/mfd/mt6359p/registers.h`; none near STRUP_CON12 0xa12.
- W1 build: btif_drv, connadp, wmt_drv, wmt_chrdev_wifi,
  wlan_drv_gen4m_6873 build as modules against kernel #12 (vermagic
  6.18.58-astro, same tree as the running kernel, no modversions/signing)
  out of tree, and in tree (`CONFIG_MTK_WCN_CONSYS=m`, `CONFIG_MTK_WCN_GEN4M=m`,
  `depends on m`) in a separate obj dir: 174 objects, identical set;
  .config differs only by those two symbols. build/obj left at #12.

## 2026-11-25 — Wi-Fi W2: DT + regulators + CONN domain — PRE-FLASH CHECK

- Full check: `docs/wifi-stock.md` "W2 pre-flash check". Not flashed.
- Live reads (kernel #12, read-only): PMIC via pwrap regmap debugfs
  (validated: 0xa12 = 0x21e0, 0x14a = 0x0225); all CONSYS LDOs off, VCN33
  VOSEL 3.5 V, VCN13 1.3 V, VS2 0x2c (`backup/pre-w2-vcn-regs.txt`). SPM
  CONN off (0x304 = 0x12, status bit 1 = 0); bus protect 0x228 bit 18 and
  0x258 bit 10 set.
- Found and avoided: vendor mt6873.c direct-SPM path (compiled out on
  stock) clears ON/ON_2ND while "de-asserting" reset (`&= RST_BIT`): not
  used, mainline genpd instead. mt6873.c regulator_get() checked only for
  NULL: fixed (ERR_PTR, all-or-none).
- Images `boot-w2.img` `b2290457…bf84`, `boot-w2-wdtest.img`
  `50534c4e…7c47` (kernel #13) on Monolith. Guard extended, negative
  tests 5/5 refused, control passes.
- Pre-flash check approved by the user (2026-11-25). Stage A prep on the
  Debian root: #13 module tree installed in /lib/modules/6.18.58-astro
  (#12 kept as /lib/modules/6.18.58-astro.k12),
  /etc/modprobe.d/astro-w2.conf `blacklist mt6359-regulator` (alias
  lookup resolves to nothing; by-name load still works for stage B).
- Stage A result (user flashed `boot-w2.img` `b2290457…`, kernel #13):
  boots to Debian (running), bootreason PowerKey. **0xa12 = 0x21e0.**
  All 35 snapshot PMIC registers identical to the pre-flash read
  (`backup/post-boot-w2-regs.txt`). genpd: only `conn`, **off-0**; "Not
  disabling unused power domains"; no "default off … ON" warning; SPM
  0x304 = 0x12, 0x16c/0x170 unchanged. Reserved: consys-emi
  0x60000000 4 MiB, wifi pool 0xbe000000 6 MiB. sync_state pending on
  consys and afe-pcm (no drivers bound, expected). No CONSYS or
  regulator module loaded. Next: power-key escape on W2.
- Escape re-tests dropped from the workflow (user, 2026-11-25: "they are
  only for making sure we could reboot afterwards"). AGENTS.md rule 5
  rewritten: the established escapes stand; PMIC-touching images are
  checked by reading 0xa12 instead. W2 stage A escapes not run. The
  build-boot-img.sh shape guards stay (they keep 0xa12 out of reach).
- Stage B (kernel #13, 2026-11-25): `modprobe mt6359-regulator` → bound,
  "Not disabling unused regulators"; vcn18 1.8 V, vcn13 1.3 V,
  vcn33_1_bt/_1_wifi/_2_wifi 3.5 V, all disabled, 0 users. 35 snapshot
  PMIC registers identical after probe (0xa12 = 0x21e0): no writes.
- **Stage C (kernel #13, 2026-11-25): Wi-Fi up.** Firmware from the unit's
  vendor (Monolith extraction) in /lib/firmware, NVRAM `WIFI` (2050 bytes,
  nvdata backup) in /var/lib/astro-wifi (root-only, not in the repo).
  modprobe btif_drv, connadp, wmt_drv (launcher: SoC chip id 0x6873, STP
  0x23; EMI 0x60000000 cleared + remapped, CONSYS_EMI_MAPPING 0x6000),
  wmt_chrdev_wifi, wlan_drv_gen4m_6873; NVRAM via "WR-BUF:NVRAM", then "1"
  to /dev/wmtWifi (3 s).
  - Power-on: VCN18/VCN13 on (RC mode), pm_runtime_get_sync → genpd conn
    on, CONSYS HW/FW version 0x8a00, chip 0x6873 E1, A-die 0x6635.
  - ROM patches into EMI at the header offsets (BT 0x110000, Wi-Fi
    0x1d0000, MCU 0x0); MCU ROM patch soc2_0_patch_mcu over STP (22
    frags ok); VCN33_1/_2 on in RC mode (VOSEL 0xd = 3.3 V).
  - gen4m: NVRAM v2/3, 5G on; N9 RAM code `t-neptune-mp-soc2_0-…MT6635
    …20211216123102`, "Ready bit asserted", MAC from NVRAM.
  - wlan0 + wlan1 + p2p0 + ap0 created. NetworkManager scans: 17 BSS on
    2.4 GHz (ch 1–11) and 5 GHz (ch 36/48/149); iw scan EBUSY while NM
    scans.
  - With Wi-Fi on: **0xa12 = 0x21e0**; VS2 0x18b4 0x30 → 0x35 (stock
    voter write); genpd conn on, consys active.
  - Harmless misses: wifi.cfg, wifi_sigma.cfg, txpowerctrl.cfg (optional),
    GPS LNA pinctrl (not used), thermal zone (none in DT).
- First association (2026-11-25): NM tried the saved profile on `ap0`
  (gen4m SoftAP iface) → "association took too long". Fix on the Debian
  root: /etc/NetworkManager/conf.d/90-astro-wifi.conf
  `unmanaged-devices=interface-name:ap0;interface-name:wlan1;interface-name:p2p0`,
  profile pinned to wlan0. Then connected: 5 GHz (5240 MHz), −60 dBm,
  tx bitrate 468 Mbit/s, DHCP v4 + v6, DNS ok, 0 % loss to the internet;
  SSH works directly over Wi-Fi. (gemini-debian Astro target needs that
  NM snippet.)
- **Wi-Fi at boot** (gemini-debian `astro-wifi.service`, 2026-11-25):
  firmware from vendor_a inside super (shell LP-metadata reader: extent
  1702887424 + 550895616 bytes = the lpunpack reference; read-only loop,
  ro=1, debugfs), NVRAM WIFI + BT_Addr from nvdata into
  /mnt/vendor/nvdata. Reboot test with the hand-copied firmware moved
  away: all 7 files + 2 records extracted, byte-identical; wlan0 up in
  4.5 s; NM reconnected; SSH over Wi-Fi ~20 s after reboot; 0xa12 =
  0x21e0. Stage-A regulator blacklist removed.
- Log noise (2026-11-25): gen4m default mask 0x2f gave ~720 lines/min
  (asicFillCmdTxdInfo, wlanTxCmdDoneCb, kalPerMonUpdate,
  wlanLinkQualityMonitor, kalDumpHifStats …). gemini-debian astro-wifi now
  writes `0xFF:0x03` to /proc/net/wlan/dbgLevel (→ 7–10 lines/min, dropped
  gratuitous-ARP warnings) and sysctl `kernel.printk = 4 4 1 7` (console:
  errors only). Remaining console line at boot: mt8192-afe-pcm probe
  -110 (its AUDIO power domain is not in the CONN-only spm node; audio
  not brought up yet).

## 2026-11-25 — Bluetooth (B1/B2): hci_stp on the MT6873

- No flash: modules only on kernel #13 (built-in config unchanged: the
  diff vs #13 is only BT_LE/RFCOMM/BNEP/HCIVHCI inside bluetooth.ko, UHID
  and MTK_WCN_BT_HCI, all =m or bluetooth.ko bools). bluez 5.82 installed
  (gemini-debian astro-base.list).
- hci_stp from cosmo-linux618, unchanged except a new RX fix-up: the
  MT6635 firmware sets LMP page-2 "Synchronization Train" but answers
  0x0c77 with Unknown HCI Command (-56); 6.18 hci_init4_sync() treats it
  as fatal and hci0 never reached mgmt ("Index list with 0 items").
  `hide_sync_train` (default on) clears the bit in the page-2 reply.
- Controller: HCI version 11 (5.2), manufacturer 70 (MediaTek), chip
  default address 00:00:46:67:61:01; firmware lists its LE commands
  (le_cmds fix-up not needed). BR/EDR + LE + SC powered.
- Scans with Wi-Fi associated (no drop): bluetoothctl 30 devices in 15 s;
  btmgmt find -l 68 LE reports (48 random, 20 public), find -b 2 BR/EDR.
- B2: gemini-debian astro-bt.service (from cosmo-bt): BD address from
  nvdata BT_Addr bytes 0-5 (00:03:AA… Planet prefix; record 440 bytes,
  Cosmo layout), set via btmgmt public-addr. Reboot test: hci0 up with
  the unit address, astro-wifi 2.7 s, astro-bt 5.3 s, system running.
- Note: build without LOCALVERSION= gives "-astro-dirty" vermagic and
  "Exec format error"; always build via bin/build-kernel.sh or pass it.
- B3 (2026-11-25): DualSense (PS5 controller) paired over BR/EDR. Two
  userspace snags, no driver issue: non-interactive `bluetoothctl pair`
  has no agent ("Authentication attempt without agent"; pair inside one
  session with `agent NoInputNoOutput` + `default-agent`), and `trust`
  sent while the controller was mid-connect did not stick → bluetoothd
  rejected the HID channel ("Access denied") until trusted. Then PS
  button → reconnects by itself: hid-playstation (new: HID_PLAYSTATION=m,
  PLAYSTATION_FF=y; modules only) registers gamepad, motion sensors and
  touchpad (event2-4, via uhid), hw 0x513 fw 0x0110002a, battery 100 %
  Full, light bar set by the driver. No joydev (js*) built; evdev only.

## 2026-11-25 — D0: display stock research (no flash, no writes)

- Written: `docs/display-stock.md` (stock sequences, NVM hazards, mainline
  gaps, staged plan, 8 open questions). Nothing built, flashed or written.
- LK's SH8802B table decoded from `lk_a.bin` (offset 0xbedf8, stride 0xd0,
  end 0xc15c8): 45 writes byte-identical to vendor `lcm_panel_init`; the
  vendor kernel adds 12 gamma tables (C3–CE), LK adds `51 05 00` and a final
  `51 FF 03` (brightness 0x3FF = max). Stock kernel never inits at probe.
- Sister SH8601A datasheet: 0xD0 = OTP control (MCS_PROG_EN, external 6 V
  VOTP). Stock sends `D0 80` every boot → allowlist-only driver design.
- GPIO87/88 ("bias") default to MIPI0_D_SCLK/SDATA (modem RFFE), LK never
  drives them. No panel supply in any stock source.
- LK DSI: TXRX 0x27C (no EoT, ext TE, continuous clock), CMDQ0 0x002C3909,
  PLL PCW 0x50C4EC4E = mainline's at exactly 1050 Mbps (mode clock 175000);
  mainline D-PHY timings differ from LK's.
- Stage 0 register reads not done: Debian `sudo` needs a password over SSH.
- Decision (user, 2026-11-25): reference = stock Android steady state, not
  LK. Stock kernel: no init at probe or first enable; on idle exit/screen-on
  it programs vendor-formula PHY timings (0D110A0B 1637102C 0F320103
  0016130B at 1050 Mbps) and TXRX 0x1023C, and every screen-on runs the
  57-write table (gamma C3–CE included), GPIO87/88 around reset.
  `docs/display-stock.md` rewritten to that; open questions 7 and 8 remain.
  No mainline or other-device trace of the SH8802B (or any Shenghe part).
- User answers (2026-11-25): Q7 no schematic knowledge of the panel rails;
  user watches every lit test and will turn the panel off if anything looks
  wrong (soft-hang guard deferred to shipping, R5). Q8 `D0 80` approved,
  fixed stock table only, Stage 4 on. No open questions; next = Stage 0.
- Stage 0 done (read-only, 2026-11-25): sudoers drop-in
  `/etc/sudoers.d/astro-devmem` on the Astro (user approved; NOPASSWD for
  `/usr/bin/busybox devmem` only). Reads in `backup/d0-regs.txt`: DISP
  domain fully on (0x350 = 0xD), GPIO87/88 mode 1, GPIO42 GPIO-high, DSI/
  mutex equal to LK's dump except two status registers, mipi-tx equal to
  LK. Bus-protect writes mainline would do at DISP power-on = the vendor
  MT6873 power-on writes (clk-mt6873-pg.c DIS_PROT_STEP*). No writes.
- Stage 1 done (2026-11-25, user approved): `bin/d1-dcs-read.sh` (LK's read
  packets only) under Debian with PATH=/usr/libexec/astro-bb (first run:
  `devmem: not found` under sudo, script stopped before reading, fallback
  black frame sent). Reads: 0x0A = 0x9C, DA = 0x5C, DB = 0, DC = 0; RX words
  identical to LK's log. CMDQ restored, console back. No panel writes but
  black frames; no kernel/DT change.
- Stage 2 (2026-11-25): kernel #16 `boot-d2.img` `813fdf5b…cfacf` (DISP
  domain without children, mmsys + mutex, MTK_MMSYS=y; guard: spm = CONN +
  DISP only, negative test refused). Pre-flash check approved. #16 module
  tree installed on the Debian root (old tree kept as
  /lib/modules/6.18.58-astro.k13bt, depmod done); awaiting the user's flash.
- User preference: no fallback/undo images in checks and handoffs.
- Stage 2 result: flashed by the user, kernel #16 boots to Debian, console
  up (user). genpd disp on (mutex), conn on; SPM/bus-protect/CG/DSI/mutex
  registers identical to Stage 0; 0xa12 = 0x21e0; Wi-Fi up.
- Stage 3 built (2026-11-25): kernel #18 `boot-d3.img` `e34f96a3…3833022`.
  New: panel-shenghe-sh8802b (stock table, takeover, allow_init gate),
  mtk_dsi command mode + mt6873 compatible (stock D-PHY timing), command-mode
  CRTC, mutex DSI0 module bit, mt6873 mipi-tx variant (vendor sequence),
  DT dsi0/panel/mipi_tx/main path without IOMMU, DRM/PHY/panel as modules.
  Guards extended (negative test refused). Staged on Monolith and in
  ~/mod-k18 on the Astro; pre-flash check in docs/display-stock.md.
- Stage 3 first boot (kernel #18, user flashed boot-d3.img): user saw what
  looked like a crash/recovery and reset with the power key. Cause:
  /etc/modprobe.d/astro-d3.conf came back **empty** (written ~1 min before
  the hard reset, not flushed), so udev loaded mediatek-drm + PHY + panel
  at boot while astro-console kept poking LK's path: two drivers on one
  DSI. Driver side as designed (takeover, no init, power mode 0x9C), then
  `polling dsi wait not busy timeout!`; fbcon stayed on simpledrm (fb0)
  because mainline mediatek-drm never removes the firmware framebuffer.
  Panel switched off through the driver (fb1 DPMS off: no off-sequence
  error, GPIO42 low, GPIO87/88 low, PLL off). Fixes: blacklist rewritten
  + sync; mtk_drm_bind removes conflicting framebuffers (as rockchip,
  sun4i); always sync after rootfs writes.
- Stage 3 test 1 (2026-11-25, kernel #18, blacklist fixed, mediatek-drm
  f3dbe5ab with framebuffer removal): takeover as designed (no init, power
  mode 0x9C, TXRX 0x1023C, TIMCON 0D110A0B 1637102C 0F320103 0016130B,
  PLL untouched, GPIO87/88 GPIO high), but no frame ever completed: DSI
  busy, no OVL frame-done, flip_done timeouts. Off path ran (DSI/PLL off,
  GPIO42/87/88 low, no off-sequence error). Cause (mmsys read-back after
  the off): LK's reverse-order OVL routing stays set (OVL_MOUT_EN 0x9 =
  OVL0_GO_BLEND|OVL0_2L_GO_BG, OVL0_MOUT_EN RDMA0, OVL0 BGCLR_SEL_IN) and
  mainline's route writes only add their own bits (0xF while running):
  the two OVLs feed each other's background, nothing flows. Fix: mt8192
  routes write the whole OVL selectors (and clear OVL0's direct RDMA0
  route), first OVL's background input off in mtk_crtc. Needs a new kernel.
- Stage 3 test 2 (kernel #19, routing fixed): frames go through (user:
  white flash, then the console on mediatek-drm's fb), no flip timeouts.
  Panel commands at enable timed out (0x0A read, 51 00 02). Test 3 with a
  DSI state dump on timeout: read: INTSTA 0x80000017 (RD_RDY + CMD_DONE
  set), STATE6 0x0400 "Waiting SW RACK for RX-read data"; write: STATE6
  idle, CMD_DONE set. The commands reach the panel; the DSI interrupt is
  not delivered then (5 DSI IRQs in a whole run), so the IRQ-driven
  mainline wait never sees them and nobody RACKs. Fix: command-mode
  transfers poll INTSTA and RACK by hand, as the vendor
  mtk_dsi_host_send_cmd and LK (module only). Off path ran each time.
- Stage 3 test 4 (polled transfers, mediatek-drm 176067a7): console on
  mediatek-drm, brightness write `51 00 02` completed and the user saw the
  panel get dimmer (first DCS write by Linux: stock byte order confirmed);
  off sequence completed (no timeout; GPIO42/87/88 low, PLL off). Read of
  0x0A still timed out: INTSTA 0x80000015 = RD_RDY without CMD_DONE, state
  "Waiting SW RACK": my poll waited for both before RACK. Fix: RD_RDY ->
  RACK -> CMD_DONE (vendor order). Test output was lost over SSH (script
  ran to completion); next runs log to a file on the Astro.
- **Stage 3 passed** (run 5, mediatek-drm 120c114e): power mode 0x9C read,
  console on mediatek-drm through command mode, 51 00 02 applied (dimmer),
  stock off without timeouts (GPIO42/87/88 low, DSI and PLL off), 0xa12
  0x21e0. Open: DPMS off took ~20 s longer than expected (no log).
- **Stage 4 passed** (2026-11-25): first Linux screen-on of the SH8802B
  with the 54-write stock table (D0 80 included, as approved): power mode
  0x9C, no errors, PHY after power-up equal to LK's, offs 0.21 s each,
  0xa12 0x21e0. The Stage 3 "slow off" was the script reading gated DSI
  registers.
- **Stage 5a** (2026-11-25): mediatek-drm drives the console at boot
  (gemini-debian astro-display.service; astro-console disabled, kept as
  fallback; allow_init=1). Fixed: framebuffers without a dirty callback
  never produced commits, so the command-mode panel froze after a wake
  (module ec1a2330). User: console, 60 s blank, keypress wake, typing, and
  blank while logged in all work.
- **Stage 5b guard** (2026-11-25, mediatek-drm 01e12d0b): command-mode
  idle-off guard in mtk_dsi (`mediatek_drm.idle_off_s`, default 600 s):
  no frame for N s while enabled -> panel driver disable+unprepare (stock
  off); next frame -> stock screen-on first. Test with N = 20, cursor
  blink off: off at 48 s (GPIO42 low, bl_power 4), keypress at 92 s ->
  screen-on, power mode 0x9C, TXRX 0x1023C; user at the login prompt.
  Defaults restored. Next: cma=256M on the cmdline (boot image).
- **Stage 5b done** (2026-11-25): user flashed `boot-d5b.img` `c81d2e19…`
  (kernel #19, + `cma=256M`): CmaTotal 262144 kB (243 MiB free after the
  console fb), console on mediatek-drm, power mode 0x9C, Wi-Fi up, 0xa12
  0x21e0. mediatek-drm 0aa9ec9c (guard, log fix) installed.
- **GPU G-S1 passed** (2026-11-25, kernel #20 `boot-g1.img` `c53b50c7…`):
  SPMI (mainline pmif, AP channel 2) + three bare MT6315s (no constraints),
  read only: CPU big 0.600 V, little 0.71875 V, vgpu 0.750 V on (MFG off),
  MT6315@3 bucks 0.825 V; 0xa12 0x21e0; console and Wi-Fi up.
- **GPU G-S2 passed** (2026-11-25, kernel #21 `boot-g2.img` `3b07432e…`):
  MFG0–6 on at boot, rails untouched, GPU_ID 0x9093, SHADER_PRESENT
  0x50005, panfrost at 358 MHz. kmscube first showed nothing: the tools
  exited on stdin EOF over SSH, and every frame raised two vblanks (LK left
  the frame-done irq on ovl_2l0), losing flip events. Fixed in mtk_crtc
  (vblank off on non-first comps) and mtk_disp_ovl (FME_CPL check);
  mediatek-drm `66274443…`. kmscube ~59 fps, smooth for 15 s (user
  watched); modetest 62.89 Hz; 0xa12 0x21e0. Next: G-S3 (stock OPP table,
  devfreq, vsram rule), then Plasma.
- **Thermal T-S1 passed** (2026-11-25, kernel #22 `boot-t1.img`
  `fac89f85…`, `docs/thermal-stock.md`): G-S3 research found the MT6873
  GPU range 358–748 MHz (OPP 17–38, table 1; the logged "14" is log
  damage), vsram fixed 0.75 V, but no SoC thermal; user chose thermal
  first. Mainline LVTS + an MT6873 variant with the stock device commands
  and sampling (mainline's mt8192 values differ); efuse read-only. All
  controller registers = stock values; read path changed to the vendor's
  (last filtered value) after 12–55 % valid-bit misses. 17 zones
  28.6–30.6 °C idle, CPU +3.5 °C under 30 s all-core load. 0xa12 0x21e0.
  lvts_thermal blacklisted, loaded by hand. Next: G-S3 pre-flash check.
- **GPU G-S3 passed** (2026-11-25, `boot-g3.img` `14454521…`, DT only on
  kernel #22): vgpu constraints 0.5625–0.75 V (no write at boot), MFG0
  domain-supply, stock 22-point OPP table, GPU cooling maps. panfrost
  devfreq: vgpu 0.75 → 0.5625 V at 358 MHz, every point 358–748 MHz
  verified (PLL + vgpu), 748 MHz pinned 20 s fine, 0xa12 0x21e0. Open:
  vgpu stays on at idle (power-controller sync_state pending on
  never-bound devices); MFG1 picks up MFG0's supply via the regulator
  child-node fallback (order unaffected). Next: Plasma on panfrost.
  Correction (same day): the first G-S3 kmscube runs never started (card
  path `.1.auto` vs `.2.auto`); rerun with the path looked up: 748 MHz
  ~60 fps for 22 s and the full sweep under load, user saw the cube.
- **Desktop P1 passed** (2026-11-25, `boot-p1.img` `8a58efbc…`,
  `docs/desktop.md`): panel orientation from the DT (`rotation = <90>`,
  panel get_orientation + mtk_dsi connector property), Plasma 6.3.6
  installed, panfrost and lvts_thermal load at boot. startplasma-wayland
  on tty1: landscape, rendering on panfrost, dim 30 s / off 60 s / wake /
  logout all fine (user). Keyboard only for now (no touchscreen driver).
- **P2 in progress** (2026-11-25/26, kernel #23, `boot-tp2.img`
  `1d6b1655…`): power-off driver (mt6359-poweroff: RG_PWRHOLD, then the
  vendor charger reset without bypass), touch (GT9897 on I2C0 via
  goodix_berlin_i2c + gt9897, VTP fixed 2.6 V, inverted-x), SDDM X11
  greeter (software rendering, 1 min DPMS, touch matrix). Touch maps
  correctly in the greeter; dragging lags ~2 s (suspect synchronous cursor
  updates on the command-mode panel; next: measure the report rate, try
  `-nocursor`). Plasma touch with inverted-x not yet checked. User powered
  off from Plasma at night: the board stayed off (no route after 20 s);
  power-key boot and USB-plugged behaviour still to confirm.
  User (2026-11-26): the greeter lag is the display, not touch: SDDM
  animations are very slow. Cause: X greeter on software rendering
  (AccelMethod none, ShadowFB) at LK CPU clocks (no cpufreq); with glamor
  the Qt greeter's GL frames never reached the panel (Xorg "Failed to make
  import prime FD as pixmap: 22"). Next: Wayland greeter (KWin, as the
  Cosmo) with a verified idle screen-off for burn-in, or fix the X
  DRI3/glamor import.
- **Greeter on KWin** (2026-11-26, rootfs only, gemini-debian `cbf149c`):
  SDDM Wayland greeter with KWin + swayidle idle screen-off at 60 s; user:
  smooth, touch correct, blanks and wakes. Power-key boot after power-off
  confirmed (bootreason PowerKey). Plasma touch correct (corners, drag).
  Open: poweroff with
  USB, text rendering (Plasma uses RGB subpixel AA + hintfull on a rotated
  OLED; console path adds COLOR/CCORR/AAL/GAMMA/POSTMASK/DITHER and stock
  panel gamma after the first off/on).
- **Display quality, G1** (2026-11-26, modules only on kernel #23: panel
  `16129a3f…`, mediatek-drm `0b630611…`; old in /var/tmp/modules-pre-g1 on
  the device): the shipped Android kernel never sent the source's 12 gamma
  tables (binary check), so the panel init now = shipped Android = LK
  (factory OTP gamma). Read-only debugfs `sh8802b/dcs_regs`: 54h 0x20, ACL
  off, SRE off in both states. mtk_dsi: transfers and frame triggers share
  one lock. User: pattern and text much better at 512 and 1023. SoC path
  pixel-exact; Android's MTK PQ/AAL (readability, DRE, colour engine) not
  reproduced (see display-stock.md). Brightness: Plasma/greeter 50% (KWin
  0.5 = DBV 114, perceptual); console 512. Fonts: AA/hinting off in the
  user's session only (by choice; .aa backups); image default unchanged.
  Also: USB-plugged poweroff ends in LK KPOC (boot mode 8), Debian has no
  charger mode yet (later, as on the other devices); power-key boot OK.
  Next session: **cpufreq** (A76 measured 772 MHz; no CPU DVFS = frame
  drops). Queued for the next kernel build: panel reports 8 bpc (dither
  as stock).

## 2026-11-26 — CPU DVFS: stock inventory, C1 (frequency only)

- Stock: hybrid DVFS in the MCUPM (kernel fills CSRAM, IPI INIT_PTBL);
  this unit = FY table (devinfo 7 0x01, 141 ver 5); shipped binary has the
  source tables. Route: kernel-side mediatek-cpufreq as the Cosmo.
  Details, register reads and stages C1-C4: `docs/cpufreq-stock.md`.
- C1 (kernel #24, `boot-c1.img` `a66d505e…`, flashed by the user): CPU
  PLLs on a mt6873 apmixedsys variant, mt6873 mcusys muxes,
  mediatek-cpufreq mt6873 data (module, blacklisted), CPU rails pinned at
  LK's 0.600 / 0.71875 V (narrowed build-boot-img guard). **PASS**: 0xa12
  0x21e0, policy0 500-1181 MHz, policy4 774 MHz, steps 8/8, stress max
  and min with 0 md5 mismatches, stock post dividers. #23 modules kept as
  `.k23`. Next: C2 (VSRAM supplies, Vproc constraints opened, A76 range).
- C2 (DTB only on #24, `boot-c2.img` `cb497ad7…`): Vproc 0.600-0.800 V
  following the stock table, VSRAM_PROC1/2 tracked (+100 mV), A55
  500-1541 MHz, A76 774-1548 MHz. **PASS**: 0xa12 0x21e0, steps 19/19,
  vfcheck 0 samples under the stock voltage (2 x 40000 under schedutil),
  stress max/min 0 md5 mismatches, peak 50.7 °C. Rollback: boot-c1.img.
  Next: C3 (CCI devfreq + stock CCI pairing), then C4 (to 2.0 GHz).
- C3 (kernel #25 = #24 + mtk-cci-devfreq module, `boot-c3.img`
  `59831c2e…`; #24 modules kept as `.k24`): CCI devfreq with the stock
  normal CCI map (exactly min(a[A55], b[A76]) → per-OPP required-opps).
  **PASS**: steps 19/19 with CCI pairing, vfcheck 0 under-voltage samples
  incl. CCIPLL, stress max/min 0 md5 mismatches, A55/CCI rail down to the
  stock 0.600 V floor. Next: C4 (full tables to 2.0 GHz, thermal).
- DRAM / UFS speed check (2026-11-26, read only, kernel #25): DRAM at
  **4266 Mbps** (DDRPHY decode = vendor dramc.c fmeter_v1 with the stock
  DT offsets, `tools/dram-rate.sh`: shuffle 0, PLL 1, SDMPCW 0x5200,
  prediv 1, fbksel 1 -> 4264 -> 4266), i.e. the preloader leaves the top
  shuffle and nothing in Linux changes it (no DVFSRC driver: full speed,
  no idle down-clocking). Single-core read bandwidth (`tools/membw.c`,
  256 MiB): 10.8 GB/s on an A76 at 1548 MHz, 4.9 GB/s on an A55 at 1541
  MHz (the memcpy figure is invalid: the compiler dropped the copy). UFS
  link: HS-G3 rate B, 2 lanes, FAST_MODE (UFS 2.x maximum; device
  descriptor spec 0x0210); O_DIRECT sequential read of super (sdc55, ro)
  933 MB/s. Neither needs a speed pass; a DVFSRC/vcore pass would only
  save power at idle.
- Flashing host is now **livingwall (192.168.0.8)** (user, 2026-11-26);
  key access from the build machine, images in ~/Build/astro-backup.
- C4 (DTB only on #25, `boot-c4.img` `98ad67eb…`): full FY tables, A55
  500-2000 / A76 774-2000 MHz, Vproc 0.600-0.925 V, Vsram 0.75-1.0 V.
  **PASS**: steps 32/32, stock post-divider switch points, vfcheck 0 low
  samples (all OPPs, CCI to 1017 MHz), stress 300 s at 2.0 GHz 0 md5
  mismatches, peak 78.9 °C (no throttling yet). CPU DVFS complete; the
  modules are still blacklisted (loaded by hand).
- DVFS at boot (rootfs only, gemini-debian `69652df`): blacklist removed,
  /etc/modules-load.d/astro-cpufreq.conf loads mediatek-cpufreq and
  mtk-cci-devfreq. After a reboot: both modules loaded, policy0/4 on
  schedutil (500/774-2000 MHz), devfreq cci passive, cooling devices
  cpufreq-cpu0 / cpufreq-cpu4 registered, 0xa12 0x21e0, SDDM up. One
  `mtk-ccifreq cci: failed to add devfreq device: -517` at 7.7 s (passive
  governor not ready yet), retried and bound.
- USB link (2026-11-26, rootfs only, gemini-debian 88edc3a): hosts flapped
  "disconnected" every 45 s because nothing answered DHCP on usb0 after the
  initramfs (design assumed Monolith's NAT/shared profile). Now
  astro-usb-dhcp.service (busybox udhcpd) leases 10.15.21.2 with no router
  or DNS; usb0 static, never-default, no DNS: SSH only, no NAT, internet is
  Wi-Fi. Livingwall got the lease and stays connected. Monolith's
  astro-usb profile is still `shared` (user will change it if needed).


## 2026-11-26 — Audio step 1: stock inventory (no flash, no writes)

- New `docs/audio-stock.md`. Reads only: `super` LP metadata + `vendor_a`
  copied with `dd` (ext4, sha256 28bdfe41…; audio configs kept in
  gitignored `backup/vendor-audio/`), pinctrl + pwrap debugfs single reads.
- Speaker amp answered: stock machine driver `mt6873-mt6359.c:114` drives
  GPIO30 as a plain level (`aeon_spk_en1` high at POST_PMU, `aeon_spk_en0`
  low at PRE_PMD, skipped while HDMI); no pulse mode. `speaker_amp@34`
  (i2c6) is the generic MTK probe that falls back to the dummy codec (no
  smart-PA driver built). Mainline equivalent: `simple-audio-amplifier`.
  GPIO30 reads output-low now (amp off).
- HAL: `SPK_PATH_HP` / `int_hp_buf` (speaker from the HP buffer, as the
  Cosmo), `RCV_PATH_INT`, 2 speakers, 2 mics (AIN0 bottom, AIN3 back),
  headset mic AIN1.
- AUDIO domain data = vendor MTCMOS sequence. Mainline AFE probe pulses
  TOPRGU SWSYSRST bit 17 = vendor `MTK_WDT_SWSYS_RST_AUDIO_RST` (stock
  never does): goes into the A1 pre-flash check.
- Mainline codec/ACCDET register sets resolved: nothing in STRUP, keys,
  regulators or RTC. VAUD18 already on (0x1c9a = 0x0001, 0x1c9e = 0x0003).
  0xa12 = 0x21e0.
- Next: A1 (speaker) as planned in the doc.

## 2026-11-26 — Audio A1: speaker — PRE-FLASH CHECK

- Pre-flash check, changes, guard and test plan: `docs/audio-stock.md`
  "A1 pre-flash check". Image `boot-a1.img`
  f5d4af51384123511478bc89511cd51202253a5a760fe55b89250414fb732c93
  (Image.gz f6375358…, DTB c422d256…), release 6.18.58-astro (#28),
  modules installed on the rootfs (#26 tree kept as .k26), alsa-utils
  installed (apt), sync done. Copied to livingwall, sha256 matches.
- Boot-image packing is not byte-reproducible (initramfs re-gzipped with
  new timestamps each run); kernel and DTB inputs are.

## 2026-11-26 — Audio A1 result: speaker PASS (after an AFE fix)

- boot-a1.img booted (#29, 0xa12 0x21e0), card "Astro Slide" up. First
  playback: EIO / hw_ptr err; AUDIO_TOP_CON0 bit 2 still set with aud_afe
  enabled = the Cosmo A1 regmap cache-only bug, here in mt8192-afe-pcm.c.
  Delta fix (leave cache-only before clocks on, gate before cache-only),
  module only, reboot. Then the tone played from the speakers (user),
  GPIO30 followed the stream. Details: docs/audio-stock.md "A1 result".
- Earpiece PASS (user). Music test: volume folded over at 50 % — mainline
  mt6359.c DL gain controls inverted (code 0 = +8 dB); A1c delta (invert +
  vendor 0 dB default), module only: fixed, ZCD_CON2 0x050a at -2 dB =
  stock. Clean up to ~70 % (= stock -2 dB), thin (no stock HAL
  processing: 300 Hz HPF + 8-band loudness DRC, docs/audio-stock.md).
- A5 part (gemini-debian 3b46829): UCM profile (speaker fixed at stock
  -2 dB, earpiece +8 dB) + stock 300 Hz speaker high-pass as a PipeWire
  smart filter. User: cleaner, no clipping at 100 %.
- Speaker EQ: measured (tools/audio-eq, Blue USB mic on livingwall, 3
  positions): +7..+9 dB driver peak at 4-5 kHz, roll-off below 700 Hz.
  A/B: C (stock HPF + 3 dB @650 Hz, -7 dB @4.8 kHz, -3 dB) clearly best;
  now the gemini-debian default (user), stock-only filter kept.

## 2026-11-26 — Video V0/V1: SCP + stateless decoder — PRE-FLASH CHECK

- New `docs/video-stock.md` (stock VCU vs mainline SCP path, register
  audit, plan V1-V5). Read only: video domains and SCP off at handover
  (SCP SRAM powered down and empty: LK never loads it).
- ChromeOS `mediatek/mt8192/scp.img` (Debian firmware-mediatek, same
  sha256 as linux-firmware): DRAM segment at physical 0x50000000;
  decodes H.264/VP8/VP9 (no HEVC/AV1), encodes H.264.
- V1 image `boot-v1.img` d42450bd… (uname #30 expected): DT scp pool at
  0x50000000, SCP, VDEC/VDEC2 domains, decoder without IOMMU; config
  modules only. Guard extended. Modules installed (#29 tree as .k29),
  blacklist `/etc/modprobe.d/astro-video.conf`, sync done. Copied to
  livingwall, sha256 matches.

## 2026-11-26 — Video: SCP blocked by vendor DEVAPC; Chromebook comparison

- V1 decode hang root-caused (docs/video-stock.md "V1 root cause"): no SCP
  write reaches VDECSYS; vendor BL31 (tee_a, TF-A v1.6) forbids remapped
  domain 3 (SCP) on VDECSYS/VENCSYS (read back via DAPC_PERM_GET,
  tools/devapc-perm). Linux runs at EL2. tee_a backed up
  (backup/boot-chain/tee_a.bin, sha256 8989b490…).
- docs/video-chromebook.md: Chromebook TF-A writes the same 256-entry MM
  table with d3 open on MM_S_S-200/201/203/302 (idx 84/85/87/94); the
  Astro table is a constant at atf.bin 0x2b550. Proposed: four-byte BL31
  patch (option A), pending user decision.

## 2026-11-26 — Video: tee_a DEVAPC patch (option A) — PRE-FLASH CHECK

- `tools/tee-devapc/patch-tee-devapc.py` over stock tee_a (8989b490…):
  out/tee_a-devapc.bin `ab0cc806…87ad`, 35 bytes (four d3 bytes +
  cert2 atf hash). Copied to livingwall, sha256 matches. Astro synced.
  Details and checks: docs/video-chromebook.md "Option A pre-flash check".

## 2026-11-26 — Video I1 (decoder on the M4U) — PRE-FLASH CHECK

- boot-i1.img `96ac4cc6…` (DTB-only on #30): iommu0 + smi_common +
  larb4/5 okay, decoder `iommus` restored, display unchanged (physical).
  Audit, guard, negative test, blacklist: docs/video-chromebook.md
  "Stage I1 pre-flash check". Copied to livingwall, sha256 matches.

## 2026-11-26 — Video: hardware decode WORKS (diagnostic tee_a + I1)

- tee_a-devapc-all (d3 open on VDECSYS 84-91 + VENCSYS 92-96) + boot-i1
  (decoder on the M4U): VP8, H.264, VP9 1080p bit-exact vs software
  (150/150 each), ~150-300 fps. Details: docs/video-chromebook.md.

## 2026-11-26 — Video: DEVAPC bisect done

- Four flashes (b1-b4): minimal SCP set = Chromebook MM_S_S-200/201/203
  (+ VENC -302) + **MM_S_S-205 (idx 89)**. b4 (`d01b6ad7…`) is on the
  device and passes VP8/H.264/VP9 bit-exact; patch script default updated.

## 2026-11-26 — Video: V2/V3 wrap-up

- Autoload (blacklist removed), real YouTube content bit-exact, on-screen
  playback via glimagesink (user: plays). waylandsink → KWin shows green
  (open). gemini-debian package lists updated (uncommitted). AGENTS.md
  status + next session plan (VA-API driver for Firefox) written.

## 2026-11-30 — Display DI1 (display on the M4U) — PRE-FLASH CHECK

- Panel guard: `PANEL_SHA` was still the 63 Hz file after a76a5a4 (mode
  HFP 80, 60 Hz; timing only, init/off/brightness unchanged). Accepted
  by the user as audited: `d0d8fdd3…`.
- Research (stock BSP a79860700, mainline v6.18.58): display ports equal
  in stock `mt6873-larb-port.h` and mainline `mt8192-larb-port.h`
  (L0 OVL_RDMA0_HDR 1, OVL_RDMA0 2, DISP_RDMA0 3; L1 OVL_2L_RDMA0_HDR 0,
  OVL_2L_RDMA0 2). larb0/1 OSTD in mainline = stock `smi_conf.h`
  init_pair. Stock's larb WRR / CMD_THRT_CON 0x370256 / SW_FLAG are not
  written by mainline mt8192 (LK's values stay). mtk_iommu has no
  `iommu-addresses` support (no identity map of LK's buffer); not
  needed: command mode reads memory only on a trigger, and hw_init turns
  every OVL layer off before the first one.
- Gap found: mtk_crtc runtime-resumes only ddp_comp[0] (OVL0, larb0).
  OVL_2L0 (larb1) was never resumed, so larb1 would never set MMU_EN.
  Fix: resume every component with `device_iommu_mapped()` before
  hw_init, put them on disable (0070c6c).
- Changes: DT larb0/1 okay, `iommus` kept on OVL0/OVL_2L0/RDMA0;
  build-boot-img guard: larbs exactly 0/1/4/5, M4U users exactly decoder
  + OVL0/OVL_2L0/RDMA0 (passes). gemini-debian 3670435: no LK-path
  fallback when OVL/RDMA have `iommus` (installed on the device).
  No change to panel, DSI writes, PMIC, watchdog or kernel config.
- Image: boot-di1.img `58847af0eefb5e57b7eb6b77860643d229a56658babda175ec7a8e9d1de8eea0`,
  release 6.18.58-astro-di1 (KLOCAL; #30's tree stays the way back).
  Modules installed in /lib/modules/6.18.58-astro-di1 (depmod; all 65
  loaded modules present).
- Before (#30, live): larb0 NONSEC_CON ports 0-3 and larb1 ports 0/2 =
  0 (MMU_EN off); 13 `sg_table is not contiguous` this boot; no M4U
  faults.
- Pass (fixed in advance): Plasma with a normal picture, no M4U
  translation faults in dmesg; larb0 ports 1-3 and larb1 ports 0/2
  MMU_EN = 1; no `sg_table is not contiguous`; 1080p60 clip full screen,
  dropped frames vs #30; blank/unblank twice; video decode works;
  0xa12 = 0x21e0. Wrong picture: power-key reset, back to #30's image.

## 2026-11-30 — Display DI1 result: PASS

- Flashed boot-di1.img `58847af0…` from Dragon; boots 6.18.58-astro-di1
  to SDDM/Plasma, picture normal.
- larb0 NONSEC_CON ports 1-3 and larb1 ports 0/2 = 0x1 (MMU_EN), port 0
  of larb0 (POSTMASK) 0; iommu group 0 = 14005000.ovl, 14006000.ovl,
  14007000.rdma (decoder in group 1). No M4U faults. 0 `sg_table is not
  contiguous` (13 on #30). 0xa12 = 0x21e0.
- Decode VP8/H.264/VP9 150/150 frame-exact vs software each.
- DPMS off/on twice (kscreen-doctor): larb1 runtime-suspended while off,
  active with MMU_EN = 1 after on; panel power mode 0x9c each time;
  picture normal, UI smooth, no artifacts.
- 60 fps YouTube in Firefox full screen: about half the frames dropped,
  as on #30. Not the display IOMMU; cause open.
- Side note: reading every regmap's `registers` in debugfs hung the board
  (gated clock-controller maps; stuck in SDDM, power-key reset). Read
  only `10026000.pwrap/registers` for 0xa12.

## 2026-11-30 — Firefox 30 Hz: narrowed to the Mesa MTK untile

- GStreamer hardware H.264 1080p60, true full screen: 59.99 fps, 2
  dropped; KWin composites (plane 0 = kwin_wayland buffer; OVL cannot
  rotate 90). Firefox drop page: 20 % (A), native compositor 34 % (B,
  reverted), 8 % over a 2.5 min run (C). Software decode (D): Firefox
  compute 5.6 -> 0.12 ms/frame. Details: docs/kwin-gpu-cost.md
  "Firefox full-screen video". Test prefs removed from the youtube-hw
  profile; panfrost profiling back off.

## 2026-11-30 — Mesa +astro4 (untile by 16-byte rows): installed

- Untile 1080p 5.80 -> 3.42 ms per frame, pixel-exact; Firefox untile
  compute 5.6 -> 2.7 ms per frame; drops 7-7.6 %, mostly short bursts;
  smoother with a few hitches left. Details: docs/kwin-gpu-cost.md
  "Mesa +astro4". Device: +astro4 installed and held (8 packages).

## 2026-11-30 — YouTube half rate = Ambient mode; AFBC A/B

- YouTube ~50 % drops traced to Ambient mode (full-screen blurred canvas
  redrawn every frame; WebRender surface-promotion log + Gecko profile).
  Off: Firefox 2.6 / KWin 6.8 ms per frame, smooth. AFBC on for Firefox:
  -25 % Firefox fragment with Ambient on, still drops; no change with it
  off; session noafbc unchanged. SSH-started Firefox had AFBC on (no
  session env). Details: docs/kwin-gpu-cost.md "YouTube at half rate".
  Test prefs removed from the youtube-hw profile.

## 2026-12-05 — Android reference (ARM driver vs PanVK v9): stock Android on slot a

- Flashed (user, mtk, LivingWall): `boot_a`,`dtbo_a` = P0 stock (`2cc8964b…`,
  `2b9da4d7…`); then `boot_a` = Magisk v31.1 patched stock (`5b91cf5b…`). Linux
  `boot_a` (`58847af0…` = `out/boot-di1.img`) and `dtbo_a` (`9c2f926b…`) read first and
  kept on Hydra + LivingWall (`~/Build/aref/backup/`). `userdata`: formatted by stock
  Android on first boot (Linux root gone, as decided). Slot, GPT, preloader untouched.
- Results, method, captures: experimental/panvk-v9/android-ref/README.md. Same 748 MHz top
  clock on both drivers (MTK gpufreq source + device OPP table); MTK DVFS ran the samples
  at 358 MHz until pinned. Fragment work near parity, compute/shadow/instancing 2.5-4x
  behind (to confirm with Linux-side busy time); Heaven DX11 could not run on Android.
- Way back: `mtk w boot_a,dtbo_a linux-boot_a.bin,linux-dtbo_a.bin`, Debian userdata
  image, docs/rootfs-plan.md + docs/desktop.md, `apt install box64`, unpack
  `astro-heaven-20261205.tar` (sha256 `d2674b03…`), `qfps.sh`.

## 2026-12-05 — Back to Linux after the Android reference

- Root rebuilt from gemini-debian (Hydra) instead of the 11-25 image, whose modules
  (`6.18.58-astro`) did not match `boot-di1`. gemini-debian `00ad8bd`: astro build on the
  `-di1` modules; kate, chromium, box64, glmark2-es2-wayland, vulkan-tools, mesa-utils
  added; four stale image checks fixed (astro-console → astro-display, SDDM env prefix,
  exec bits of astro-display-check/astro-greeter-idle lost by apply-files' 0644);
  parted/partprobe diverted to `*.disabled` (Plasma needs the package via udisks2; user
  decision). Image `a2c40f4f…` (8 GiB); user flashed `userdata` only.
- Boot: SDDM, Wi-Fi 192.168.0.138, usb0 10.15.21.1. Only failed unit: smartmontools.
- Heaven tar (`d2674b03…`, checksum verified on the way in) unpacked to /var/tmp;
  `/usr/local/share/vulkan` installed (needed: under Box64 the Vulkan loader ignores
  `VK_ICD_FILENAMES`, so PanVK is only found through the search path; without it DXVK
  ran on llvmpipe and timed out).
- `qfps.sh restore2`: **11.18 fps** (sd 1.26), DXVK 3.2 on PanVK v9; before the switch
  10.80/10.99. 2 job faults at the 75 s cap kill, as in earlier capped runs.

## 2026-12-05 — Linux counters (pfcnt) and the tiler batch budget fix

- `android-ref/pfcnt/`: Mali-G57 hardware counters on panfrost (perfcnt ioctls, HWCPipe's
  G57 counter map); per-frame comparison with the Android runs (`compare.py`).
- Findings: Mesa issues 3-8x ARM's CVT-pipe instructions in every sample (compiler);
  PanVK's tiler batch budget split instancing's and Sponza's pass in two every frame.
- Mesa `5bffe19`: budget = whole tiler heap VA, heap VA 512 MiB. Instancing 54.7 -> 59.4 fps,
  Sponza 58.8 -> 66.2, Heaven quick FPS 11.15 -> 11.35 (3 each). On the Astro:
  `/var/tmp/panvk-v9` is now a symlink to `panvk-v9-tb` (new); `panvk-v9-base` is the
  previous build, `panvk-v9-hm` a test build (hierarchy-mask knob, superseded by the
  existing `PANVK_TILER_HMASK`).

## 2026-12-05 — Heaven idle-gap trace (tracing kernel -tr2)

- Kernel `6.18.58-astro-tr2` (event tracing, no function tracer; DTB/initramfs as -di1),
  `boot-tr2.img` `ecd6b67f…` flashed to boot_a by the user (first attempt did not land:
  boot_a still hashed as -di1). Modules for both kernels in /lib/modules. Way back:
  `linux-boot_a.bin` (-di1, `58847af0…`).
- `android-ref/heaven-trace.sh` + `heaven-gaps.py`: Heaven is GPU-bound (counters 93.8%,
  slots occupied 97.1%, CPU starvation 0.1%). Step 1's 66% was a window error (loading
  screens / cap kill). Fragment and vertex/tiler slots never overlap: PanVK JM chains
  every job on the queue syncobj. Re-measured the opt-in overlap (`PANVK_JM_OVERLAP=1
  PANVK_OQ_FOLD=1`): +1.2% (11.77 vs 11.63 fps, 2 alternated runs each); vertex work
  shares the shader cores, so overlap is not a real lever. Faults only at cap kills, both
  modes.
- Kernels lack the `performance` devfreq governor: scripts now pin with `min_freq`; the
  earlier Sascha data was at 748 MHz anyway (logged clocks).
- pfcnt: `PFCNT_SERIES=file` per-dump series (rebuilt statically on Hydra, podman).

## 2026-12-05 — Heaven fragment shaders ranked, Mesa vs malioc

- Debug build `/var/tmp/panvk-v9-sh` on the Astro (`patches/debug-draw-stats-src.diff`:
  SPIR-V hash on FB-log draw lines, `PANVK_DRAW_STATS`, SPIR-V dump under Box64);
  `/var/tmp/panvk-v9` stays on `panvk-v9-tb`.
- `bench/prof/fs-time.py` + `malioc-compare.py`: top shaders are the SSAO-like pass (12%),
  a blended-sprite pass (10%), 720p lighting (9%), the 2048² shadow map (5.5%). Mesa's
  arithmetic matches Arm's compiler; only UBO loads differ statically, and
  `PANVK_UBO_PUSH=128` removes them for +1.2% (noise). The compiler is not the limit;
  next leads are memory-side (shadow depth AFBC, RGBA16F blend bandwidth).
- Faults during the session: only at qfps cap kills.

## 2026-12-05 — Heaven shadow map: AFBC yes, split by query ends

- FB log now prints depth/stencil formats and modifiers (debug patch refreshed). Heaven's
  2048² shadow map is Z24S8 AFBC (tiled, sparse, solid colour), as ARM.
- Default PanVK splits the shadow pass into the draws plus an empty reload/store batch
  (1.44 ms/frame): a query end closes the batch, EndRendering opens another for the store.
  `PANVK_OQ_FOLD=1` removes it (and 2 ms/frame of draw-less batches overall): Heaven
  11.53 -> 11.95 fps (+3.6%, 2 alternated runs each). OQ_FOLD is still opt-in pending a CTS
  soak.

## 2026-12-05 — Query folding on by default

- Mesa d7d25d0 (patch 0030, plus 0029 = 5bffe19 exported): `PANVK_OQ_FOLD` default on.
  CTS soak, 28,750 query-related cases: off / on x3 / new default build identical per
  case, 0 GPU faults. Heaven +3.2% with no env (11.89 vs 11.54 fps).
- Astro: CTS redeployed to `/var/tmp/cts` (699 MB, from Hydra `cts/stage`), case list
  `/var/tmp/cts/oqfold-cases.txt`; `/var/tmp/panvk-v9` -> `panvk-v9-oq`. Still on the
  `-tr2` kernel (way back: `linux-boot_a.bin`).


## 2026-12-05 evening/night — Switch sweeps (unattended), weak early kill

- Method: one test build with every candidate behind an env switch; `xmatrix.sh` runs
  configs unattended on the Astro (5-6 Sascha samples, fdinfo busy ms, Heaven windows,
  faults per config). Details and tables: `experimental/panvk-v9/android-ref/README.md`
  "Switch sweeps", data `android-ref/data/sweeps/`.
- **Weak early pixel kill when the ZS update is late** (Mesa aa7bb16, patch 0031, default):
  ARM's rule from its captures. smc fragment 66.1 -> 42.7 ms (ARM 38.4), Sponza 11.1 ->
  7.9 (ARM 7.7), Heaven +2.7%. CTS 38,847 depth/discard cases identical, 0 faults.
  `/var/tmp/panvk-v9` -> `panvk-v9-wk`.
- No effect (within noise): kernel per-job L2 flush modes (test module `xflush` param,
  `/lib/modules/6.18.58-astro-tr2/updates/panfrost.ko`, left at 0; remove + depmod to
  revert), early ATEST, spill limits, UBO push 128, DXVK relaxed barriers, dithering,
  AFBC reverse order, tie-break, blend suppress, rotating primitives, merging workgroups.
- Counters on the new default: CVT-pipe instructions 3-8x ARM's on 7/9 samples (texture
  descriptor handles built in registers instead of FAU pairs; no fused VAR_TEX), and
  1.3-1.6x the fragment warps. Compiler leads for the next session.
- Later the same night: **allow primitive reorder** (ARM's rule) is the default, Mesa
  5784c46: Sponza fragment 8.06 -> 7.69 ms (ARM 7.7); CTS 44,793 cases identical, 0 faults.
  Tight varying packing (`PAN_VARY_PACK=1`, working tree only): vertex/tiler -6 to -15%,
  CTS 9,149 cases identical; candidate default. Astro `/var/tmp/panvk-v9` still ->
  `panvk-v9-wk` (no reorder yet). Overran the 3am stop: work ended ~01:30, report at 08:40.

## 2026-12-06 — Defaults: primitive reorder, tight varyings, FAU-pair texture handles

- Visual check (headless-KWin screenshots, `vk-shot.sh` + `shotcmp.py`): reorder + tight
  varyings and then FAU pairs vs their controls, 9 samples + Heaven DX11: no artifacts.
- Mesa e5cc8c5 (patch 0033): tight varying layout, PanVK v9 only. Mesa a8bc7d0 (patch
  0034): constant texture handles as FAU pairs (`TEX_SINGLE ..., uN` as ARM), PanVK v9 only;
  ssao SSAO pass 174 -> 124 instructions, computeparticles fragment -5.4%, ssao -1.7%.
  CTS 33,222 texture/sampler cases identical. Heaven unchanged by all three (flat at
  ~11.9-12.1 fps in alternated runs).
- Astro `/var/tmp/panvk-v9` -> `panvk-v9-fp2` (weak kill + reorder + tight varyings + FAU
  pairs). Faults only at Heaven cap kills.

## 2026-12-06 midday — Heaven profiled on the current defaults

- State checked: Hydra Mesa HEAD a8bc7d0, Astro `/var/tmp/panvk-v9` -> `panvk-v9-fp2`.
- Profile (fp2, `experimental/panvk-v9/android-ref/README.md` "Heaven profile on the
  current defaults"): fragment 60.9 + vertex/tiler 25.3 ms/frame serialized; Heaven's
  fragment shaders are unchanged by 0033/0034 (identical static stats). Counters: the
  shader cores' execution engines are starved ~78%, texture filtering is the busiest
  unit; vertex/tiler is real geometry (1.5 M triangles/frame). Heaven is texture-latency
  bound at low occupancy; next: 1-thread top shaders (3ccc4e02 at 18 regs), sampler state.
- Debug build `panvk-v9-jc` (fp2 + job census in T lines; Hydra working tree only).
- Under Box64 `VK_ICD_FILENAMES` is ignored: Heaven rows of the XICD sweeps and
  VKSHOT_ICD Heaven shots ran the symlinked build. Device runs: pr1, jc1 (wasted: wrong
  build), mapchk (45 s), jc2; 0 faults. Symlink restored to fp2 after jc2.
- 12:35: occupancy lead closed. 3ccc4e02 & 3 others run 1 thread at <=32 registers because
  of the blend-shader ABI in bi_ra (values live across BLEND avoid r0-r15); dropping it
  (`PAN_RA_NO_BLEND_CLOBBER=1`, build `panvk-v9-nc`) gives them 2 threads but Heaven stays
  flat (11.87 vs 11.80 fps, alternated, pinned). Runs ra1, nc-A1/B1/A2/B2; symlink back on
  fp2, min_freq restored. Next Heaven lead: texture path (sampler state, RGBA16F filtering).

## 2026-12-06 afternoon — broad pass of the release build

r1206 (clean a8bc7d0, rel) vs oq: CTS sample of 73,420 cases with no per-case regression
(3 oq crashes now pass), screenshots clean, faults only at sample kill, Heaven 11.5-12.2 fps.
Details in experimental/panvk-v9/android-ref/README.md "Broad test pass of the release
build r1206". Round 12 (packet0, nocrc, ffblend, noclob, ubo0 on x6) started 15:15.

## 2026-12-06 late afternoon — round 12 stopped, blend folded into the FS

The user asked for combined, wide tests (Heaven only after the samples confirm a gain).
r13 (nocrc+noclob+ubo0 combined): no gain, rejected; packet0 faults (invalid). New
`PANVK_V9_FS_BLEND=1`: computeparticles frag 20.41 -> 16.39 ms (ARM 1.50x -> 1.20x),
other samples flat, Heaven flat. Not default yet: needs CTS + screenshots. README
"Blend folded into the fragment shader".
Later: fold fires in computeparticles/hdr/bloom only; blend CTS + screenshots clean.
Tiled BC decode (PANVK_BC_TILED, -x8): CTS clean, Heaven correct, +0.8% (noise).
Astro died on battery: tcpc unprobed -> 500 mA charge cap; raised to 3 A input by sysfs.
Evening: 0035 (blend fold) committed (323f0b4), release build f35 is the Astro default.
Heaven Basic 720p: DX11 17.03, GL/Zink 16.72, native Panfrost GL (gl3) 17.04 fps.
Session closed 18:30; state in HANDOFF "Session end state".

## 2026-12-15 evening / 12-16 — boot loop: mtk_vcodec_dec vs IOMMU larb bind; keys overlay test

- Symptom (user): "crashing on boot and in rescue mode". Not on Wi-Fi; on USB the gadget
  came up as `6.18.58-astro-tr2` (boot_a = the 12-05 tracing kernel #32). LivingWall's NM
  put the apexq-usb profile (172.16.42.2) on the link: new NM profile `astro-usb` there
  (bound to host MAC 42:00:15:21:01:00, 10.15.21.2/24, autoconnect-priority 10).
- Rescue was healthy (battery 94 %, up 5 min): the tripwire (`RSC`) had sent it there.
  pstore (console-ramoops + dmesg-ramoops Oops/Panic, Debian clock Dec 11): at 17.96 s
  udev loads `mtk_vcodec_dec`; probe -> `pm_runtime_get_suppliers` -> `mtk_smi_larb_resume`
  -> `mtk_smi_larb_config_port_gen2_general` dereferences `larb->mmu` = NULL (set only in
  `mtk_smi_larb_bind`, when the M4U component master has bound every larb) ->
  `oops=panic panic=10` -> reboot -> tripwire -> rescue, alternating.
- Unblock: `/etc/modprobe.d/astro-vcodec-race.conf` (blacklist) written from rescue
  (rescue keeps sdc/sdc56 read-only: `blockdev --setrw` on both, write, back to ro).
  Debian booted; all four larbs bound by 7.76 s; `modprobe mtk_vcodec_dec` by hand clean.
- Fix: `kernel/delta/drivers/memory/mtk-smi.c` (new delta): resume skips config_port while
  `larb->mmu` is NULL (dev_info "resumed before IOMMU bind, ports configured at bind");
  bind configures the larb if it is runtime-active (`pm_runtime_get_if_active`). Only the
  case that used to crash takes the new path. Built on Hydra (module only, vermagic
  6.18.58-astro-tr2), installed by the user: `mtk-smi.ko` `35c01a26…`, old copy
  `/var/tmp/mtk-smi.ko.orig`, blacklist removed. Next boot: tripwire OK, vcodec
  autoloaded, /dev/video0; guard did not fire (bind before vcodec that boot). Up 10 h
  overnight. gemini-debian / the next kernel build must carry it.
- Repos: Hydra's checkout = origin/main 64859a9; LivingWall has 17 unpushed panvk
  commits. Build inputs (kernel/ dtbo/ initramfs/ bin/) identical except the new delta;
  Hydra stays the build host (files copied into its tree), commits on LivingWall.
- Runtime DT overlays (CONFIG_OF_OVERLAY=y, live DT has 247 `__symbols__`):
  `tools/dt-overlay-test/` = astro-ovl.ko (applies built-in dtbos on load, removes on
  unload) + out-of-tree mainline drivers. LK's overlay pass points `pio` (and gpio, dsi0,
  …) at `/lk-sink/*`: the loader first adds `astro_pio` = /soc/pinctrl@10005000.
  - Keypad: LK leaves KP_SEL 0x1c70 (rows 0-2, cols 0-2), KP_DEBOUNCE 0x400 (32 ms),
    KP_MEM all ones; KPROW0/KPCOL0/KPCOL1 = GPIO153/154/155 mode 1 already. Node
    `mediatek,mt6873-keypad` SPI 74 edge-rising (stock), 3x3, 32 ms,
    MATRIX_KEY(0,0,VOLUMEDOWN) MATRIX_KEY(0,1,VOLUMEUP) (stock kpd-hw-init-map):
    mt6779-keypad binds (input "mt6779-keypad").
  - Slide hall: GPIO1, vendor hall.c FCOVER_CLOSE = 0 (low = closed), 64 ms debounce.
    Test maps it to SW_TABLET_MODE (closed = keyboard hidden, screen in use), not
    SW_LID (decision for the user). Vendor "functionkey": GPIO16, idle low, KEY_F10 on
    every change; test maps KEY_PROG1 active-high. gpio-keys binds both.
  - Press test pending (first 150 s capture had no presses).
- Decision for the user: the keyboard backlight boot blinking (DT heartbeat trigger +
  initramfs LED codes) is to be disabled (user, 12-15); needs a boot image.
- Keys press test (12-16 07:25, overlay): VOLUMEUP/VOLUMEDOWN press+release from the
  keypad; slide close -> SW_TABLET_MODE 1, open -> 0. No other side button (user):
  GPIO16 "functionkey" left out. Slide = tablet mode, not lid (user decision).
- **boot-ks1.img** `f602e058…` (kernel #33, release 6.18.58-astro-tr2 with trace.config,
  built on Hydra): DTS keypad node (mt6873-keypad, 3x3, 32 ms, pins GPIO153-155),
  gpio-keys slide (GPIO1 active low, SW_TABLET_MODE, 64 ms, wakeup), led-keyboard without
  the heartbeat trigger; CONFIG_KEYBOARD_MT6779=y; initramfs LED codes only with
  `astro.ledcodes=1`. build-boot-img.sh SMI_SHA now pins the mtk-smi.c delta (c25de7af…).
  Way back saved off-device: `astro-backup/boot_a-running-tr2-20261216.img` `ecd6b67f…`
  (read from boot_a; the old `boot-tr2.img` file there is a different build, 8b0479bb…).
  Flashed by the user 07:40: tripwire OK, 0xa12 0x21e0, LED trigger none, mt6779-keypad
  + gpio-keys from boot, vcodec autoloaded.
- Lock screen power options (user request): Plasma 6.3 LockScreenUi.qml only has
  Sleep/Hibernate (hidden: suspend masked)/Switch User. Added Restart + Shut Down
  (`sessionManagement.requestReboot/Shutdown(SessionManagement.ConfirmationMode.Skip)`;
  Skip because the confirmation would open behind the lock), installed via
  `dpkg-divert --package astro-lockscreen` (original at LockScreenUi.qml.distrib).
  User saw both buttons; Restart from the locked screen rebooted cleanly (08:19).
  To do: carry it in gemini-debian (divert + file), refresh on Plasma upgrades.
- **TCPC (MT6360, i2c5 0x4e)**: VID 0x29cf PID 0x6360 DID 0x3493; mainline
  tcpci_mt6360 tried by runtime overlay (tools/dt-overlay-test/tcpc.dtso, loader
  `attach=mt6360-tcpc,<node>` hands the existing MFD cell the node). Two bugs found:
  1. tcpci_mt6360 never writes TCPC_ALERT_MASK: 6.18 tcpci_init only records it, the
     generic tcpci driver writes it after its IRQ, this glue doesn't (mask stays 0 from
     mt6360_tcpc_init, PD_IRQB never asserts, CC alerts pile up). Same in v7.4-rc7.
     Delta `kernel/delta/drivers/usb/typec/tcpm/tcpci_mt6360.c` writes the tcpci_init bits
     (0x007d) after the IRQ (upstream candidate). Poke test first: mask 0x7d by I2C -> attach.
  2. Without `self-powered` on the connector, tcpm's PORT_RESET keeps Rd, the source never
     detaches, no CC change follows, port stays SNK_UNATTACHED. Battery device: add it.
  With both: attach on load (port0-partner, SNK_READY), LivingWall (Rp default, no PD) and
  the user's Anker USB-A->C cable (Rp default): unplug/replug seen (detach 484.9 s,
  attach 508.6 s). USB gadget link survived.
- **Charging cap is not the TCPC**: AICR (0x313 = 0x22) = 500 mA is LK's value; mainline
  mt6360_charger only reports the BC1.2 type, never sets AICR/ICHG from it. Anker USB-A =
  USB_STATUS1 0x34 = type 3 SDPNSTD (reported as SDP). Stock table (boot DT charger node):
  SDP 500/500 mA, CDP 1.5/1.5 A, DCP input 3.2 A / charge 2.05 A, non-standard 2.0/2.0 A,
  apple 1.0 A 650 mA, battery_cv 4.40 V. mt6360_charger is built in: policy fix needs a
  boot image.
- **Charger policy**: delta `kernel/delta/drivers/power/supply/mt6360_charger.c`: input
  limit (AICR) from the BC1.2 type (stock table: SDP 0.5, CDP 1.5, non-standard 2.0, DCP
  3.2 A), raised by the tcpm supplier's ONLINE/CURRENT_MAX (DT `power-supplies =
  <&mt6360_tcpc>`, `.external_power_changed`); charge current = min(input, 2.05 A);
  back to 500 mA on every VBUS loss. SDPNSTD kept as its own type internally. Temperature
  guard left out (user: battery only gets warm). Type-C stack built in (TYPEC, TCPM,
  TCPCI, TYPEC_MT6360 = y), because the charger defers until the tcpm psy exists.
  DTS: `mt6360_tcpc: tcpc` (GPIO25 level low, pull-up), connector sink-only, data role
  device, self-powered, sink PDO 5 V / 2 A.
- **boot-tc1.img** `c86d7c6a…` (kernel #34): module tree installed first
  (`/var/tmp/modroot-tc1.tar`, depmod; old tree `/var/tmp/modules-tr2-before-tc1.tar`).
  Flashed by the user 08:40. LivingWall: port0-partner, bc12 type 2 (SDP) -> 500/500 mA,
  0xa12 0x21e0, tripwire OK. Anker USB-A: bc12 type 3 (SDPNSTD) -> input 2.0 A, charge
  2.0 A. Battery 91 % at VBAT 4.34 V = LK's CV 4.35 V, so it tapered (IBUS 312 mA, VBUS
  4.78 V): the 2 A draw itself is still to be seen at a low charge level. The 4.40 V CV
  item (0c) matters here.
- **Charge voltage 4.40 V** (to-do 0c): stock `battery_cv` 0x432380 = 4.40 V is what the
  vendor mtk_charger.c uses between 10 and 45 C (line 984; jeita_temp_t2_to_t3_cv 4.34 V
  is never used there); the battery's OCV table rests at 4.379 V when full. Delta: the
  charger reads `constant-charge-voltage-max-microvolt` through `monitored-battery` at
  probe and writes VOREG (mainline never did, LK's 4.35 V stayed). Battery node 4350000 ->
  4400000 (adc-battery-helper's Full threshold follows). No 45 C reduction (user).
  **boot-cv1.img** `4360e51f…` (kernel #35), flashed by the user 09:10: CHG_CTRL4 0x314
  0x5a -> 0x64, constant_charge_voltage 4400000, 0xa12 0x21e0, tripwire OK, TCPC attached.

## 2026-12-16 09:15-  — RTC and left USB-C host (autonomous, no flashes)

- **RTC**: MT6359P RTC at 0x588 (mainline rtc-mt6397, MT6358 layout, MFD cell
  `mt6359-rtc` exists, binds only by DT node). Live TC_YEA 0x3a = 58: years since 1968
  (Astro 4.14 mtk_rtc_common.c RTC_MIN_YEAR 1968, as the Cosmo); UTC; TC_MTH upper bits =
  read-only RTC_MACRO_ID. rtc-mt6397 probe writes nothing; writes = time/alarm/IRQ_EN/
  WRTGR inside 0x588-0x5c8. Cosmo delta (`mediatek,rtc-year-base-1968`) copied:
  `kernel/delta/drivers/rtc/rtc-mt6397.c` + `include/linux/mfd/mt6397/rtc.h`. Runtime
  overlay test (tools/dt-overlay-test/rtc.dtso): rtc0 read 2026-12-16 17:18:02 UTC (41 s
  fast); RTC_SYSTOHC (NTP synced) then wrote it: diff 0, TC_YEA still 0x3a. DTS `rtc` node
  under the PMIC, CONFIG_RTC_DRV_MT6397=y; build-boot-img.sh: RTC rule (pinned sources,
  exact node), RTC removed from the forbidden list.
- **Left USB-C port** (vendor drivers/input/aeonusb, uswitch, typec/fusb302/usb_typec.c,
  aeon_gpio.dtsi): one SSUSB controller; GPIO13 (usb_sw) + GPIO127 (hdmi_usb_sw) high =
  USB 2 data left; FUSB301A on i2c6 0x25 (0x11f01000, 100 kHz, SCL6/SDA6 GPIO200/201 muxed
  by LK), stock mode DRP; left device detect = EINT GPIO94 (usbl_det), left charger =
  EINT GPIO17 (usbl_charger_state); stock host path never starts the MT6360 boost
  (tcpc_otg_enable = mt_usbhost_connect only; MTK_USB_IDDIG off).
  Measured with the FUSB301A VBUSOK bit, nothing plugged in (i2c6 overlay, gpiod):
  **GPIO34 (usbl_chg_en) low connects the left VBUS to the internal VBUS rail** (LK leaves
  it low: the right port's 5 V from LivingWall was on the left port; stock normal boot
  sets it high), and with GPIO34 high **GPIO126 (sil9022_hdmi_pwren) alone puts 5 V on the
  left VBUS**; GPIO99 and GPIO18 do nothing for VBUS. FUSB301A power-on mode = sink only
  (0x04), DEVICE_ID 0x12. (First tests were confounded by the GPIO34 path.)
- New driver `kernel/delta/drivers/usb/misc/astro-fusb301a.c` (Kconfig/Makefile delta,
  CONFIG_USB_ASTRO_FUSB301A=y), after cosmo-fusb301a: FUSB301A reset + DRP, 1 s poll;
  sink attached -> GPIO34 high, GPIO126 on, role host, 200 ms, mux high; detach -> back;
  source (charger) attached -> GPIO34 low while not host. Live test as a module (overlay
  fusb.dtso): probes ("id 0x12, DRP"), GPIO34 high at probe (left backfeed gone), idle.
- mtu3 host role (Cosmo ef81440, host parts only, no sleep re-init):
  `kernel/delta/drivers/usb/mtu3/{mtu3_dr.c,mtu3.h,mtu3_host.c}`: PHY IDDIG via
  phy_set_mode on role switch, VBUS state tracking, no VBUS at OTG probe. tphy unchanged
  (mainline u2_phy_instance_set_mode drives IDDIG). DTS: xHCI child `usb_host: usb@0`
  in ssusb (mt8195 layout, mt8192 xhci clocks, u3p-dis-msk), i2c6 + `usb-c@25`.
- **boot-ur1.img** `7b29b4f4…` staged (RTC + left host), module tree installed on the
  device (`/var/tmp/modroot-ur1.tar`, old `/var/tmp/modules-tr2-before-ur1.tar`). Not
  flashed. Device test needs a USB device in the left port.
- xHCI child preview on the cv1 kernel (tools/dt-overlay-test/xhci.dtso): applying it
  while mtu3 was bound let xhci-mtk probe the new child on its own first; the mtu3 rebind
  then failed ("clks of sts1 are not stable", device enable -110), gadget dead until a
  reboot. A plain mtu3 unbind/bind without the overlay works. In boot order (unbind,
  overlay while unbound, bind: gadget init, then mtu3 populates xHCI) it works: gadget
  configured, xHCI buses 1+2 and root hubs, role host (gadget pullup off) and back to
  device (configured again). USB top clocks already run from univpll_d5_d4 (no reparent).
- Wi-Fi after a remote reboot stays down until a Plasma login: the "Borealis" PSK is an
  agent-owned (KWallet) secret ("no secrets: No agents were available"). Beta item
  "Wi-Fi reconnects after a restart" holds only after login.
- Pre-flash check boot-ur1 `7b29b4f4…`: DTB adds the PMIC rtc node (rtc-mt6397 writes
  only 0x588-0x5c8), i2c6 + usb-c@25 (GPIO13/127/126/34 driven by astro-fusb301a; GPIO34
  high from probe = stock normal boot), xHCI child; kernel: mtu3 host-role deltas, RTC and
  FUSB301A built in. 0xa12/watchdog/display untouched. Expected: rtc0 at boot (hctosys),
  "FUSB301A id 0x12, DRP", gadget configured; a USB stick in the left port -> "left port:
  device attached, host", enumerates; unplug -> device role, USB network back.
  Risk: USB gadget (rescue shell) if the boot-order result does not hold.

## 2026-12-17 boot-ur1 on the device

- boot_a = boot-ur1 (kernel #36). RTC: "mt6397-rtc mt6359-rtc: registered as rtc0",
  "setting system clock to 2026-12-17T04:15:18 UTC" at 0.75 s; matches NTP.
- Left port, 64 GB USB stick: "left port: device attached, host", xhci-mtk high-speed
  device, sdd with 3 partitions; unplug -> "detached, role device"; replug enumerates
  again. As expected the USB network to LivingWall drops while the left port is host
  (one SSUSB controller); Wi-Fi stays up.

## 2026-12-17 right USB-C port as host (in progress, not in an image)

- Code (not built into an image, not flashed):
  - tcpci_mt6360 delta: `set_vbus` from a `vbus` supply (as tcpci_mt6370), alert mask now
    exactly tcpci_init's (adds TCPC_ALERT_POWER_STATUS: 0x7f, was 0x7d).
  - mt6360_charger delta: OTG boost current limit ops (CHG_CTRL10 bits 2:0, vendor
    otg_oc_table); DT `regulator-max-microamp = 1800000` = stock 1.5 A request -> 1.8 A step
    (vendor boost_manager.c usb_otg_set_vbus: OTG on + 1.5 A; mainline init writes 3 A).
  - astro-fusb301a: now the board's USB role arbiter. Registers a role switch for the right
    port's TCPM (MT6360 connector graph -> usb-c@25 port); left host wins, the right port's
    last requested role is applied on left detach (replaces prev_role). Chip init failure
    no longer fails probe (the right port's role path must not depend on it).
  - DTS: connector dual/dual, try sink, source PDO 5 V / 1.5 A, `vbus-supply =
    <&mt6360_otg_vbus>`, graph to the arbiter.
- Live test (tools/dt-overlay-test right.dtso, `FUSB_TEST=1 build.sh`: test builds
  "astro-fusb301a-t" and "mt6360-tcpc-t"): arbiter registers, left stick re-enumerates as
  host after the swap, port0 dual ([dual] source sink), TCPM toggles. Unbinding the TCPC
  also unbinds/re-probes mt6360-chg (device link from power-supplies), so the test TCPC
  looks the OTG regulator up by name on first use; the image uses vbus-supply (normal
  deferral). Not done: a device on the right port (expect SRC_ATTACHED, boost on, host),
  then LivingWall on the right (sink + device, gadget configured).
- Left port, stick in for ~21 h on boot-ur1: 12 USB-level reconnects (some with an FUSB
  detach/attach, recent ones without, 2-3 min apart). Cause not looked at; may be handling.
- Device state at the end: test overlay + test modules loaded (gone at reboot).
