# astro-linux618

Mainline Linux **6.18 LTS** for the Planet Computers **Astro Slide 5G**
(MediaTek MT6873 / Dimensity 800), replacing Android's vendor 4.14
kernel. The goal is the same as for the Cosmo
([cosmo-linux618](https://github.com/atzandrew/cosmo-linux618)): a
fresh Debian trixie install with a Plasma Wayland desktop, built by
[gemini-debian](https://github.com/atzandrew/gemini-debian).

The approach follows the Cosmo and Gemini PDA projects: a pinned upstream
kernel plus a small tree of changed files. The MT6873 is the phone
sibling of the MT8192 that mainline supports for Chromebooks (97 of
mainline `mt8192.dtsi`'s 102 addressed nodes sit at the same addresses
in the vendor MT6873 tree), so the board rides on `mt8192.dtsi` and the
MT8192 drivers. Where the hardware needs specific values, they are taken
from the stock kernel, device tree and Android images.

## Status

**Bring-up: not for users yet.** There are no images to download. The
kernel boots Debian trixie from the internal UFS (`userdata`) into a
Plasma 6 Wayland desktop with an SDDM login screen: mainline display
driver on the command-mode AMOLED, panfrost GPU, touch, keyboard, Wi-Fi,
speaker, CPU frequency scaling and thermal limits work, and hardware video
decode (H.264, VP8, VP9) runs through the SCP like on MT8192 Chromebooks
(status 2026-11-26). A small rescue initramfs with a USB network shell is
still there for bring-up. Flashing anything from this repository needs
mtkclient, a full backup of the device first, and the ability to recover
it; video decode also needs a patched `tee_a` (secure firmware), made
from your own stock dump by `tools/tee-devapc/` (`docs/video-chromebook.md`).

### Road to Beta 1

The checks the Cosmo's Beta 1 testers went through
([cosmo docs/beta-testing.md](https://github.com/atzandrew/cosmo-linux618/blob/main/docs/beta-testing.md)),
adapted to the Astro. Ticked = works on the Astro today.

**Start and setup**
- [ ] Setup opens on the first start and creates your account
- [x] After the restart, the login screen appears and your password works
      (SDDM on KWin; the account is still made by the image builder)

**Screen and input**
- [x] The picture is right: no flicker, no wrong colours (mainline
      display driver; full-screen animations still ~30 fps, docs/frame-pacing.md)
- [x] Touch works across the whole screen
- [x] Every key on the keyboard types the right character (console and
      desktop, Planet's US layout including the Fn layer)
- [ ] Esc on the power key (short press), power on a long press (Esc
      works; the long-press power menu is not set up yet)
- [ ] The keyboard backlight turns on (today: on/off only, used for boot
      codes)
- [ ] Opening and closing the slide is seen (lock / wake)
- [ ] The volume keys work

**Network**
- [ ] Wi-Fi connects, and Firefox opens a web page (Wi-Fi works, 2.4 and
      5 GHz; the Firefox check is still to do)
- [x] Wi-Fi reconnects by itself after a restart
- [ ] Wi-Fi reconnects by itself after sleep
- [ ] Bluetooth finds and pairs a device (mouse, keyboard or headphones)
- [ ] Bluetooth headphones or a speaker play sound
- [ ] A paired Bluetooth device reconnects by itself after sleep

**Sound**
- [x] The speaker plays sound (stereo, stock gain and filter, measured EQ)
- [ ] Headphones play sound
- [ ] A YouTube video plays smoothly in Firefox (hardware decode works and
      plays 1080p60 in a GStreamer player; Firefox needs the VA-API driver,
      next)

**Sleep and battery**
- [ ] Closing the slide or the power key puts the Astro to sleep; the
      power key or opening the slide wakes it
- [ ] After a night asleep the battery has dropped by only a few percent
- [ ] A wall charger charges it, and the battery percent goes up (battery
      percent works; charging tested from a computer's USB port, 500 mA)

**Ports and cards**
- [ ] A USB stick or mouse works in the **left** port
- [ ] A USB stick or mouse works in the **right** port
- [ ] A microSD card shows up in the file manager

**Apps**
- [ ] Firefox, Thunderbird and LibreOffice open
- [ ] Discover installs an app from Flathub
- [ ] A game (KPatience, KSudoku or KBlocks) runs

**Off and on**
- [x] Shut down from the menu switches the Astro off (with USB plugged
      in, the bootloader shows its charging screen instead)
- [x] Restart from the menu comes back to the login screen

### Under the hood

What the checks above need, in the order planned
(`docs/bringup-checklist.md` has every block with its source and notes).

**Working**
- [x] Boot from `boot_a` through the stock bootloader (unlocked, orange
      state), all 8 CPUs; both recovery escapes (watchdog, 10 s power key)
- [x] UFS storage (HS-G3, 2 lanes, ~990 MB/s); Debian 13 on `userdata`
- [x] Display: mainline mediatek DRM with command-mode DSI and the SH8802B
      panel (stock init, brightness, off), burn-in safe idle blanking
- [x] GPU: panfrost (Mali-G57) with the stock 358-748 MHz table; KWin on
      GLES
- [x] CPU frequency scaling (both clusters to 2.0 GHz, stock tables) and
      LVTS thermal limits
- [x] PMIC (MT6359P): Esc key, power off, battery level and temperature;
      MT6360 charger and regulators
- [x] Built-in keyboard (AW9523) and touchscreen (GT9897)
- [x] Wi-Fi and Bluetooth (CONSYS, vendor WMT/gen4m stack as modules)
- [x] Audio: speaker (stereo) and earpiece on the mainline MT8192 AFE +
      MT6359 codec
- [x] Hardware video decode: H.264, VP8, VP9 up to 1080p through the SCP
      and mtk-vcodec-dec, behind the IOMMU (needs the patched `tee_a`;
      `docs/video-chromebook.md`)
- [x] USB device mode on the right port: network and shell

**To do**
1. [ ] Video in Firefox (VA-API driver over V4L2, sandbox patch), zero-copy
       display in KWin
2. [ ] Volume keys, slide sensor, keyboard backlight levels, RTC
3. [ ] Microphones, headphones and headset detection, Bluetooth audio
4. [ ] Sleep (suspend), idle power gating of unused domains
5. [ ] Left USB-C port, USB host mode, USB-C power delivery, microSD
6. [ ] Charge voltage 4.40 V (stock), battery coulomb counter
7. [ ] Display on the IOMMU, video encoder

**Not planned for Beta 1:** modem (calls, SMS, mobile data), GPS,
cameras, HDMI out, NFC, fingerprint reader, notification LEDs, vibration.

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
- `docs/bringup-checklist.md`: every hardware block, its state and order
- `docs/hardware-map.md`, `docs/p0-findings.md`: hardware and stock facts
- `docs/flashing.md`: mtkclient procedure and restoring stock
- `docs/video-stock.md`, `docs/video-chromebook.md`: hardware video decode
  (SCP, DEVAPC, IOMMU) and how it compares with MT8192 Chromebooks
- `docs/session-log.md`: bring-up history and test results
