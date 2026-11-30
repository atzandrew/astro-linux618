# astro-linux618

Mainline Linux **6.18 LTS** for the Planet Computers **Astro Slide 5G**
(MediaTek MT6873 / Dimensity 800), replacing Android's vendor 4.14 kernel.
The root filesystem is a fresh Debian trixie install built by
[gemini-debian](https://github.com/atzandrew/gemini-debian)
(`DEVICE=astro`), with a Plasma Wayland desktop.

The approach follows the
[Cosmo](https://github.com/atzandrew/cosmo-linux618): a pinned upstream
kernel plus a small tree of changed files. The MT6873 is the phone sibling
of the MT8192 that mainline supports for Chromebooks, so the board builds
on `mt8192.dtsi` and the MT8192 drivers. Where the hardware needs specific
values, they are taken from the stock kernel and device tree.

## Status

**Bring-up. No images to download yet.** Flashing anything from this
repository needs mtkclient, a full backup and the ability to recover the
device (`docs/flashing.md`). Progress towards Beta 1:
[docs/beta-checklist.md](docs/beta-checklist.md).

**Working**
- Boot through the stock bootloader, all 8 CPUs, UFS storage
- Display (60 Hz, behind the IOMMU), GPU (panfrost, Mesa 26.1 with Astro
  patches), Plasma Wayland, SDDM login
- Touchscreen, keyboard, Esc on the power key
- Wi-Fi (2.4 and 5 GHz), Bluetooth (pairing)
- Speaker (stereo) and earpiece
- Hardware video decode (H.264, VP8, VP9 up to 1080p), also in Firefox
  through VA-API; 1080p60 full screen plays smoothly
- Battery level, charging from a computer's USB port
- CPU frequency scaling, thermal limits, power off and restart
- USB device mode on the right port

**Known issues**
- Firefox can only use hardware video decode with its media sandbox
  switched off (the "YouTube (hardware video)" launcher does this).
- YouTube's **Ambient mode** (player settings, gear icon) halves the frame
  rate of full-screen video on this GPU: switch it off. With it off, 60 fps
  video plays smoothly, with an occasional short hitch.
- Video decode needs a patched secure firmware (`tee_a`), made from your
  own stock dump by `tools/tee-devapc/` (`docs/video-chromebook.md`).
- The charger stops at 4.35 V (stock: 4.40 V).
- The bootloader shows its orange-state warning at every boot.

**Not supported yet**
- Sleep, volume keys, slide sensor, keyboard backlight levels, RTC
- Headphones, microphones, Bluetooth audio
- Left USB-C port, USB host mode, USB-C PD, microSD
- Video encoding; AV1 (the SoC has no AV1 decoder)
- Modem, GPS, cameras, HDMI out, NFC, fingerprint reader, LEDs, vibration

## Build

Needs gcc for arm64 (native on an arm64 host, otherwise the cross
`aarch64-linux-gnu-gcc`), plus `flex`, `bison`, `bc`, `python3`, the
OpenSSL and libelf headers, a static aarch64 busybox for the initramfs,
and `avbtool` for the boot image's AVB footer (the boot and dtbo packers
are in `bin/`):

- Fedora: `flex bison bc openssl-devel elfutils-libelf-devel busybox
  android-tools`
- Debian/Ubuntu: `flex bison bc libssl-dev libelf-dev busybox-static`,
  plus `avbtool` from the Android platform tools

```sh
bin/build-kernel.sh dtbs   # device tree only (fast check)
bin/build-kernel.sh        # Image.gz, DTB, modules → out/
bin/build-dtbo.sh          # bootloader overlay → out/dtbo.img
bin/build-boot-img.sh      # boot.img (refuses unsafe PMIC/display setups)
```

The first run clones the pinned stable tag into `build/src`.
`docs/flashing.md` has the mtkclient procedure and the way back to stock.

## Source code and licences

The kernel and everything in this repository are GPL-2.0 (`LICENSE`).

- **Kernel:** `kernel/BASE` pins the upstream stable tag;
  `kernel/delta/` holds the changed files whole, at their kernel paths;
  `kernel/config/astro.config` is the config fragment.
- **Rescue initramfs** (inside `boot.img`): `initramfs/` and
  `bin/build-boot-img.sh`, plus busybox copied unchanged from Fedora 44
  aarch64 (busybox 1.37.0-7.fc44, GPL-2.0; source in the Fedora source
  package, `dnf download --source busybox`).
- The console keymap (`kernel/delta/drivers/tty/vt/defkeymap.c_shipped`,
  made by `bin/make-defkeymap.py`) follows the layout in Planet's
  Android keyboard app; no Planet file is included.

## Documentation

- `AGENTS.md`: status, rules and how to work on this repository (read first)
- `docs/beta-checklist.md`: progress towards Beta 1
- `docs/bringup-checklist.md`: every hardware block and its state
- `docs/hardware-map.md`, `docs/p0-findings.md`: hardware and stock facts
- `docs/flashing.md`: mtkclient procedure and restoring stock
- `docs/*-stock.md`: each block's stock values and bring-up
- `docs/session-log.md`: bring-up history and test results
