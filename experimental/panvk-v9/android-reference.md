# Android reference: what can this GPU really do?

Plan (2026-12-05), not started. Goal: measure the Mali-G57 MC4 under ARM's own driver (the
stock Android vendor driver on kbase), on workloads we can also run on our Linux stack
(PanVK v9 on panfrost), so we know how much headroom our driver has left. If anywhere on
this chip is fast, it is ARM's driver.

## Why

After the 2026-12-04 work, Heaven DX11 at 1280x720 is ~10.8-11.2 FPS and fragment work is
~62 ms of GPU time per frame (vertex/tiler ~14 ms). Per-pass profiling finds the heaviest
passes are mostly expensive content (a 492-triangle volumetric pass, 1,600-1,900
instruction post shaders), plus a few smaller driver costs (2 blend-shader draws per frame,
21 of 79 fragment shaders at half occupancy, ~1 ms per full-resolution FP16 target). We can
only say what is slow relative to other passes, not relative to the hardware. A reference
answers: is there 5% left or 50%?

## Constraint: the Astro's Android has no data partition any more

Linux's root filesystem is Android's `userdata` (sdc56, ~111 GiB, user decision
2026-11-25, `docs/rootfs-plan.md`). Stock Android is otherwise intact (slot b: `boot_b`,
`dtbo_b`; `system`/`vendor` in `super`). Booting it would find a Linux ext4 filesystem in
`userdata`; stock Android 11 then offers or forces a factory reset, which **formats
`userdata` and destroys the Linux install**. So "just boot Android" is not free.

Backups: the P0 backup of stock partitions is on Monolith (`~/Build/astro-backup/p0`,
`userdata` was never backed up). Check whether it contains `super` (the vendor driver
blobs live in its `vendor` partition) before relying on it.

## Options

| | What | Risk to the Linux install | Effort | Comparison quality |
|---|---|---|---|---|
| **A** | Second device with the same SoC: any Dimensity 800 (MT6873) phone, stock Android | none | buy/borrow a phone | same GPU, same clocks if same SoC; different thermals |
| **B** | Astro dual-use: full off-device image of Linux, let Android take `userdata`, measure, restore Linux | real (restore must work), hours of copying | medium | best: same unit, same cooling |
| **C** | ARM's blob on Linux: kbase kernel driver + Android `libGLES_mali.so`/Vulkan via libhybris | none to data | high (kbase port to 6.18, libhybris Vulkan) | good, but a lot of engineering before the first number |
| **D** | Look up published numbers for Dimensity 800 / G57 MC4 (GFXBench, 3DMark Wild Life) | none | low | weak: different workloads, can't run them on our stack |

Recommendation: **D now** (an hour, gives a rough ceiling), then **B** (user decision
2026-12-05: losing `userdata` to Android is acceptable, the Linux side gets restored
afterwards), with a verified off-device backup first. A if a second phone turns up, C not
unless the others fail.

Expect stock Android to format `userdata` without asking: a device launched on Android 11
normally uses metadata encryption, so it would "decrypt" our plain ext4 with its old key
from `metadata`, see garbage and format a `formattable` partition (not yet confirmed from
the stock fstab, which is in `vendor_boot` / `vendor` in the P0 backup).

## What to run (same workload on both drivers)

The comparison must use workloads that run on Android *and* on our Linux stack:

1. **Sascha Willems Vulkan samples** (Android APKs and Linux builds; `--benchmark` writes
   per-frame times). Pick ones close to Heaven's costs: deferred shading, HDR/bloom,
   shadow mapping, many draws (`indirectdraw`, `instancing`), compute post-processing.
   Same resolution, same frame count.
2. **glmark2-es2** (Android APK and Linux): GL ES path, panfrost Gallium on Linux vs ARM
   GLES on Android. Checks the hardware path without DXVK or Zink in the way.
3. **GFXReconstruct replay** of our captures on Android (`gfxrecon-replay` Android app).
   Caveats: the Android 11 driver is likely Vulkan 1.1/1.2 without dynamic rendering, and
   without BC formats, so the Zink and DX11 captures may need `--remove-unsupported` or
   may not replay at all. Try after 1 and 2.
4. **Heaven DX11 on Android** (Winlator / Box64 + DXVK) only if 1-3 show a big gap: ARM's
   driver has no BC formats, so DXVK needs an emulation layer there too, which muddies
   the comparison.
5. **GFXBench Aztec Ruins (Vulkan) / Manhattan 3.1 (GLES)** and **3DMark Wild Life**:
   Android only, for a published-number sanity check (option D), not a direct A/B.

## What to record on both sides

- GPU clock: Linux runs the G57 at 748 MHz max here (check the OPP table); read Android's
  (`/proc/gpufreq*` or `/sys/class/misc/mali0/device/...`, root) and whether it boosts
  higher. Compare at the same clock if they differ, or report FPS per MHz.
- Temperature at start and end, charging state (same charger, 3 A input on Linux).
- Per-frame times, not just averages (p50/p90).
- On Android with root: Mali hardware counters (Perfetto `gpu.counters`, or ARM
  Streamline/HWCPipe): fragment, vertex/tiler and memory-bandwidth activity per frame.
  These show what the hardware is bound by under ARM's driver; we compare them with our
  per-pass GPU times (`bench/prof/`).

## Decision rule

- ARM within ~10% of us on the same workloads: we are near the hardware; the remaining gains
  are content-side (resolution, precision, effects) or the small driver items above.
- ARM 20-50% ahead: real driver headroom. The counters show where (fragment rate,
  bandwidth, tiler), and that picks the next PanVK target.
- ARM much further ahead on one workload type only: a specific feature gap (e.g. a fast path
  we lack: transaction elimination, AFBC on more formats, blend or tiler modes).

## Option B procedure (chosen 2026-12-05; nothing here has been done yet)

1. Off-device image of the Linux root: from a running Linux, `tar` the whole filesystem
   (~33 GB used, numeric owners, xattrs/ACLs, excluding /proc /sys /dev /run /tmp) to
   Hydra/Monolith over the LAN, plus `sfdisk`/GPT dumps and the current
   `boot_a`/`dtbo_a`/`vendor_boot_a`. `/var/tmp` (drivers, Wine prefixes, Heaven, the GFXR
   captures, the run ledger, d3-mobile with the user's game files) is in it; game files
   stay on Hydra/Monolith only, never in a repo. Verify the archive (list + checksums)
   **on the other machine** before touching the phone.
2. Rehearse the restore path on paper: boot what? Our initramfs can mount and unpack onto a
   fresh ext4 `userdata`; confirm it has the tools (mkfs.ext4, tar, network) first.
3. Switch to slot b (stock) with mtkclient or the bootloader control block; let Android
   format `userdata` and set up (no Google account needed). Root with Magisk only if
   counters/clocks need it (patch `boot_b`, keep the stock image).
4. Measure (section above).
5. Restore: back to slot a, reformat `userdata` ext4, unpack the archive, boot Linux, verify.
Expected cost: several hours, mostly copying. Risk: a failed restore means rebuilding the
rootfs from gemini-debian plus `/var/tmp` work (drivers, Wine, Heaven, captures are
re-creatable; check nothing unique lives only on the phone first).
