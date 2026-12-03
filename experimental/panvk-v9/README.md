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
| `build.sh` | Hydra | builds the `panvk-v9-build` image once (`Containerfile`), then the build; `clean` arg, `JOBS=` (default 4) |
| `Containerfile` | Hydra | debian:trixie + Mesa build-deps (source from trixie-backports, libraries from trixie, as gemini-debian) |
| `build-in-container.sh` | container | meson setup (first run), `ninja -k 0` (all errors in one log), install to `out/stage` |

Outputs on Hydra: `~/Build/panvk-v9/out/build.log`,
`~/Build/panvk-v9/out/stage/var/tmp/panvk-v9/`; incremental build dir
`~/Build/panvk-v9/build/`.

## On the Astro

Not installed system-wide. Test prefix under `/var/tmp/panvk-v9`, used with
`VK_ICD_FILENAMES=/var/tmp/panvk-v9/.../panfrost_icd.aarch64.json`. Removal =
delete the directory. Mesa +astro5 (GL, held) untouched.

## Log

- 2026-12-02: source prepared and reviewed (above). Next: first build on
  Hydra, compile errors in the JM queue = the port list.
