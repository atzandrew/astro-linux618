# panfrost from mainline v7.4-rc5, as a module for our 6.18 kernel

Source: torvalds/linux v7.4-rc5 `drivers/gpu/drm/panfrost/` (driver 1.7) and
`include/uapi/drm/panfrost_drm.h` (here `uapi_panfrost_drm.h`, including
`<uapi/drm/drm.h>`). Installed on the Astro as
`/lib/modules/6.18.58-astro/updates/panfrost.ko` (test install; revert with
`/var/tmp/pf74/pf74.sh revert`, which puts the v6.19 module back).

Changes from upstream:
- `mediatek,shader-core-mask` (panfrost_gpu.c): same delta as
  kernel/delta/drivers/gpu/drm/panfrost (MT6873 = 4 cores, mask 0x50005).
- 6.18 compat: `panfrost_compat.h` (forced in by the Makefile) maps the 7.x
  `kzalloc_obj`/`kvmalloc_objs`/`devm_kzalloc_obj(s)` helpers to the 6.18
  allocators; `drm_timeout_abs_to_jiffies()` from `<drm/drm_utils.h>`; the
  transparent-hugepage tmpfs mount is off (no `drm_gem_huge_mnt_create()` in
  the 6.18 DRM core).
- `job_trace` (debug, module param, default off; `job-trace.diff`): per-job
  push / dependency / run_job / hardware submit / IRQ / done timestamps in a
  16k-entry ring, read (and cleared) through debugfs `dri/1/job_trace`. Used by
  tools/frame-pacing/kwin/menu-jobtrace.sh.

Build (module against our tree):

    make -C build/src O=$PWD/build/obj ARCH=arm64 LOCALVERSION= M=$PWD/kernel/extmod/panfrost-v7.4-rc5 modules

Result (docs/frame-pacing.md, 2026-11-29): no change in KWin frame rate vs
v6.19 by itself; kept as the current-mainline base. Kernel hand-off measured
at ~10 us (scheduler) and ~9 us (IRQ thread) per job.
