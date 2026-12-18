# Astro bring-up checklist

Every hardware block the Astro Slide 5G needs under mainline 6.18: where
it sits, what mainline offers, what is done, and the order to do the rest.
Written 2026-11-25 (end of day 1) from the stock DTB and `dtbo` overlay
(`backup/`, decompiled), the vendor 4.14 BSP (`astro-kernel`), live stock
values (`docs/p0-findings.md`) and the bring-up so far
(`docs/session-log.md`); rows refreshed 2026-11-26 (desktop, display,
GPU, thermal, PMIC, video decode) and 2026-11-29 (display rate, GPU,
video in Firefox, Bluetooth pairing). Format and many lessons from
`cosmo-linux618/docs/bringup-checklist.md`; the Cosmo row named in Notes
is the closest done equivalent.

Status: ✅ working on our kernel · 🔶 partly / interim · ⬜ not started ·
➖ out of scope for now. Mainline: **yes** = driver upstream (MT8192 /
MT6359 family), **fix** = upstream driver plus a delta, **port** = vendor
or Cosmo code to carry, **new** = nothing usable anywhere, **check** = not
confirmed. Order: the number in the last column is the suggested sequence
(see "Order" at the end); **rule 5** = touches the PMIC or a reset path
and needs a written pre-flash check (no escape re-tests: AGENTS.md rule 5).

## Core platform

| | Block | Part / location | Mainline | Notes | Order |
|---|---|---|---|---|---|
| ✅ | Boot via LK | `boot_a` v2 (Image.gz + DTB), `dtbo_a` = `dtbo/astro-lk.dts` | — | LK contract in AGENTS.md and session log | — |
| ✅ | CPUs, GIC, timers | MT6873 on `mt8192.dtsi`, 4×A76 + 4×A55 | yes | all 8 online; cpufreq see below; cpuidle off (WFI only) | — |
| ✅ | Watchdog / reboot | TOPRGU `mtk_wdt` | fix | escape observed (wdtest) | — |
| ✅ | Power-key 10 s reset | MT6359P STRUP_CON12 bit 13 (0x21e0) | (hardware) | observed on kernels #3 and #5; Linux never writes it | — |
| ✅ | USB device (gadget) | mtu3 `11201000`, t-phy, right-hand port | fix | U2 force bits (tphy delta); CDC-ECM + shell | — |
| ✅ | Console | fbcon on mediatek-drm (early boot: own buffer at 0x70000000 through LK's DSI path, `astro-console`) | — | idle blank 60 s; display driver default since Stage 5 | 6 |
| ✅ | UFS | `11270000.ufshci`, SK hynix H9HQ15AFAMADAR | fix | G3B ×2, 991 MB/s read; legacy-IP and adapt-type guards; **read-only in init** | — |
| ✅ | Esc/power key | MT6359P PWRKEY (TOPSTATUS bit 1) | fix (`mtk-pmic-keys` MT6359P delta) | pmicB: KEY_ESC press/release; reset layout STRUP_CON12, stock one-key 8 s stated in DT, nothing written (docs/pmic-plan.md). Hold-for-power = rootfs userspace, as on the Cosmo | **1** rule 5 |
| ✅ | PMIC core (pwrap + MT6359P MFD) | `pwrap@10026000`, EINT 214 | fix (pwrap mt6873 delta) | pmicB; regulators (CONSYS rails, VSRAM_PROC), AUXADC, codec, keys, power-off bound, each audited (docs/pmic-plan.md) | **1** rule 5 |
| ✅ | Volume keys | keypad `kp@10010000` (stock `kpd-hw-init-map` = VOLDOWN, VOLUP) | yes (`mt6779-keypad`, `mediatek,mt6873-keypad`) | 3x3, 32 ms = LK's KP_SEL/debounce; boot-ks1 2026-12-16 | 3 |
| ✅ | Slide sensor (hall) | GPIO1, low = closed (vendor `hall.c`) | yes (`gpio-keys`) | SW_TABLET_MODE, not SW_LID (closed = phone mode; user 2026-12-16); boot-ks1 | 3 |
| ✅ | Root filesystem | UFS `userdata` (sdc56) | — | Debian 13 + Plasma via gemini-debian `DEVICE=astro`; only sdc + sdc56 writable | **2** |
| ✅ | RTC | MT6359P RTC (0x588) | yes + Cosmo delta (year base 1968) | read + NTP write, TC_YEA 58 kept; built in, rtc0 sets the clock at boot (boot-ur1, 2026-12-17) | 4 rule 5 |
| ⬜ | Regulators audit | MT6359P + MT6315 (CPU/GPU bucks via SPMI) | yes | every rail vs stock before any regulator driver binds; Cosmo: regulators row (VEMC lesson) | 4 rule 5 |
| ✅ | cpufreq / DVFS | MT6315@6 Vproc, MT6359P VSRAM_PROC1/2, ARMPLL/CCIPLL | mediatek-cpufreq + mtk-cci-devfreq (mt6873 data), clk deltas | stock FY tables to 2.0 GHz, CCI map; C1-C4 passed 2026-11-26 (`docs/cpufreq-stock.md`) | 5 |
| ✅ | Thermal | LVTS (MT6873 stock sequence) | fix (lvts delta) | 17 zones, passive 85 °C / critical 100 °C; GPU throttling (docs/thermal-stock.md) | 5 |
| ⬜ | cpuidle / suspend | SPM, MCUPM / SSPM | port | Cosmo: deep-sleep row (vendor ATF/SPM quirks) | 8 |
| ✅ | Power off | MT6359P | new (`mt6359-poweroff`, Cosmo pattern) | P2; USB plugged in → LK charging mode (KPOC) (docs/poweroff.md) | 4 rule 5 |
| ⬜ | Other multi-channel I2C | i2c2/4/9 (`ch_offset_default 0x100`) | yes (DT `reg` +0x100) | same fix as i2c8 | with each device |
| ⬜ | microSD | msdc1, card-detect GPIO23 (active low, stock DTB) | yes (`mtk-sd`) | PMIC rails VMCH/VMC (rule 5); Cosmo: microSD row | 7 rule 5 |
| ➖ | Debug UART | UART0 | yes | no pads known | — |

## Power and USB

| | Block | Part / location | Mainline | Notes | Order |
|---|---|---|---|---|---|
| ✅ | Charger | MT6360 PMU `@34` (i2c5), INT GPIO24 | fix (`mt6360-charger` delta: input/charge current from BC1.2 type + Type-C/PD supplier, stock table) | non-standard 2.0 A, DCP 3.2 A in / 2.05 A, SDP 0.5 A (boot-tc1 2026-12-16); CV 4.40 V = stock battery_cv via monitored-battery (boot-cv1); no temperature guard (user) | 4 |
| ✅ | Battery level | MT6359P AUXADC VBAT/IBAT + BAT_TEMP NTC (bat3b: generic-adc-battery + adc-battery-helper, stock OCV tables) | yes + deltas (`docs/pmic-plan.md` step 3) | coulomb-counter FG driver later (new); 5–20 % band coarse | 5 |
| 🔶 | Type-C / PD | MT6360 TCPC `@4e` (i2c5), INT GPIO25 | fix (`tcpci_mt6360` never wrote the alert mask; connector `self-powered`) | sink + data device only (boot-tc1 2026-12-16); PD charger not tried yet; DRP/host mode with the USB host work | 5 |
| 🔶 | Second USB-C port | FUSB301A `@25` (i2c6), mux GPIO13+127, left 5 V GPIO126, left VBUS to charger rail GPIO34 (low) | new (`astro-fusb301a`, after cosmo-fusb301a) | boot-ur1 (2026-12-17): USB stick enumerates as host, unplug -> device role; charger/hub passthrough on this port untested; HDMI not handled | 7 |
| 🔶 | USB host mode | SSUSB xHCI as mtu3 child | fix (mtu3 host-role deltas from the Cosmo) | left port works (boot-ur1, 2026-12-17); one controller, so host on the left drops the gadget; right-port host coded (TCPM dual role, OTG boost, astro-fusb301a arbiter), live test incomplete, not in an image | 7 |
| ⬜ | Wireless charging | Aeon enable GPIO | check | | later |

## Display and input

| | Block | Part / location | Mainline | Notes | Order |
|---|---|---|---|---|---|
| ✅ | Keyboard | AW9523 `@5b` (i2c8 at +0x100) | port (Cosmo driver) | keymap = stock; repeat 500 ms | — |
| ✅ | Console Fn layer | kernel default keymap | — | Planet US layout = gemini-debian `cosmo(us)`; UK variant possible | — |
| 🔶 | Keyboard backlight | GPIO28 (vendor PWM0 at 100 %) | yes (`gpio-leds`) | on/off only; off at boot (codes only with `astro.ledcodes=1`, 2026-12-16) | later |
| ✅ | Panel (DSI) | SH8802B AMOLED 1080×2340, **command mode**, 4 lanes | new (`panel-shenghe-sh8802b`, stock tables) | Stages 0–5: stock screen-on/off, DCS brightness, default at boot; 60 Hz mode (HFP 80) since frames start on the mode's period (docs/display-stock.md, frame-pacing.md) | **6** |
| ✅ | Display pipeline | OVL/RDMA/DSI (mt8192), IOMMU, mmsys, SCPSYS domains | fix (cmd-mode DSI/CRTC, early flip, mt6873 DSI + mipi-tx, mutex DSI0, routing, resume every IOMMU component) | works at full rate: RDMA memory-priority thresholds set from the FIFO size (LK's starved the GPU), command-mode frames on a fixed grid (`cmd_grid`); **on the M4U since DI1 (2026-11-30)**: OVL0/OVL_2L0/RDMA0 through larb0/1, client buffers import without contiguity errors; `cma=256M` still on the cmdline (trim later) | **6** |
| ✅ | Touch | GT9897 `@5d` (i2c0) | yes (`goodix-berlin` + gt9897 id) | VTP 2.6 V (stock), `touchscreen-inverted-x` (docs/touch-stock.md) | 7 |
| ⬜ | HDMI out | LT8912B `@48` (i2c6), det GPIO98; SiI9022 also listed | yes (`lontium-lt8912b`) | needs DSI | later |
| ⬜ | Notification LEDs | red/green/blue (`mediatek,red` …) | check (MT6359 ISINK?) | | later |
| ⬜ | Vibrator | `mediatek,vibrator` (PMIC LDO) | check (`regulator-haptic`) | rule 5 | later |

## Graphics, media

| | Block | Part / location | Mainline | Notes | Order |
|---|---|---|---|---|---|
| ✅ | GPU | Mali-G57 MC5 (Valhall JM), 4 cores (stock mask) | yes (panfrost, `mt8192-mali`) | stock 22-point OPP table 358–748 MHz, devfreq, thermal throttling; vgpu not off at idle (sync_state) (docs/gpu-stock.md); panfrost from v7.4-rc5 as a module (test install, `kernel/extmod/`); Mesa 26.1.6 + Astro patches (gemini-debian) | 8 |
| 🔶 | Video decode/encode | VDEC LAT+CORE, VENC; SCP | yes (mt8192 + ChromeOS scp.img) | **decode ✅** H.264/VP8/VP9 ≤ 2048×1088, bit-exact, behind the M4U; needs the patched `tee_a` DEVAPC table (docs/video-chromebook.md); no AV1 hardware on MT6873; VA-API (libva-v4l2-request + PicNum fix) for Firefox; KWin zero-copy MM21 fixed in Mesa (+astro3); untile by 16-byte rows (+astro4, 5.8 -> 3.4 ms per 1080p frame); 1080p60 full screen smooth in Firefox with YouTube's Ambient mode off (docs/kwin-gpu-cost.md); stock Firefox's RDD sandbox blocks /dev/media (launcher with it off); encoder later | later |
| ⬜ | Front camera | GC5035 (sub) | port (Cosmo) | Cosmo: front camera row | later |
| ⬜ | Rear cameras | IMX586 main, + EEPROM/AF (i2c2/i2c4) | new | | — |

## Connectivity, audio, other

| | Block | Part / location | Mainline | Notes | Order |
|---|---|---|---|---|---|
| 🔶 | Wi-Fi / BT / GPS | CONSYS 6873 (CONNAC2X2, A-die MT6635) | port: zinwa-q25-linux gen4m + WMT, Cosmo launcher | **Wi-Fi ✅** (2.4 + 5 GHz, at boot via gemini-debian astro-wifi); **BT ✅** (hci_stp, BR/EDR + LE scans, unit address; DualSense paired over BR/EDR, reconnects by itself; A2DP to test); GPS to do (`docs/wifi-stock.md`) | 9 |
| 🔶 | Audio | MT8192 AFE + MT6359 codec, GPIO30 analog amp | yes + deltas | speaker (stereo) + earpiece PASS on boot-a1 #29; UCM profile, stock 300 Hz HPF + measured speaker EQ (gemini-debian) (`docs/audio-stock.md`); next mics, headphones, ACCDET, BT audio | 9 |
| ⬜ | NFC | `nfc@28` (i2c3) | check | | later |
| ⬜ | Fingerprint | cdfinger FPS1098 (SPI) | new | | — |
| ➖ | Modem (5G) | md1img | — | | — |

## Order

1. **Esc/power key = first PMIC step** (pwrap + MT6359P MFD + fixed
   keys). Re-observe both escapes. Opens everything else on the PMIC.
2. **Root filesystem on UFS** → Debian (gemini-debian Astro target, Fn
   layer = cosmo xkb). After this, work moves off the initramfs.
3. Volume keys, slide sensor (small, DT mostly).
4. Regulator audit, then RTC, power off, charger (MT6360 on i2c5; i2c5
   is not multi-channel in the vendor DT, so mainline's base is right).
5. Battery gauge, Type-C PD, cpufreq/thermal.
6. **Display**: SCPSYS/IOMMU/mmsys, mediatek DRM with command-mode DSI,
   SH8802B panel; retires `astro-disp`.
7. Touch, second USB-C port and host mode.
8. GPU (panfrost), suspend.
9. Wi-Fi/BT, audio.
Later: HDMI, LEDs, vibrator, NFC, cameras, video encoder.

Step 3 done 2026-12-16 (volume keys, slide; plus TCPC and charger current).
Done out of order since: display (6), GPU (8), Wi-Fi/BT and audio
speaker (9), cpufreq/thermal (5), video decode. Display IOMMU
done 2026-11-30 (DI1). Next: the small DT items of step 3.
Image builder: panfrost v7.4, the display module fixes, Mesa +astro4, the
VA-API driver and the Firefox settings are test installs on the device;
gemini-debian still has to carry them (and add Firefox, Thunderbird,
LibreOffice, Discover and games to the Astro image).
