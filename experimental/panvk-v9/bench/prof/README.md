# Heaven profiling tools (2026-12-03 night)

Driver-side hooks are in `../../patches/debug-hooks-fblog-dump.diff` (not in
the committed tree): `PANVK_FB_LOG` (render passes, fragment batches, per-draw
shader stats in the `PANVK_DUMP_DRAWS` range), `PANVK_GPU_TIME` (serialized
per-batch vertex/tiler and fragment GPU time), `PANVK_DUMP_DRAWS` (colour
target dumps), plus `panquick <seconds>`.

| File | Runs on | What |
|---|---|---|
| `measure-replay.sh TAG [ENV=..]` | Astro | headless replay of the Heaven capture, FPS over frames 104-244 (steady rendering), replay CPU cores, GPU engine busy (needs panfrost `profiling`=1, root) |
| `pass-gpu-time.py LO HI` | anywhere | join `gt.log` (PANVK_GPU_TIME) with `fbt.log` (PANVK_FB_LOG): GPU ms per pass slot per frame |
| `pass-shader-stats.py` | anywhere | same join for one frame with the per-draw shader stats ("D" lines) |
| `shader-report.py` | anywhere | parse `BIFROST_MESA_DEBUG=shaders,statsfull` output: bound unit, occupancy, LD_PKA etc. |

Use the shader cache off (`MESA_SHADER_CACHE_DISABLE=true`) when an env var
changes compilation, or the cached binaries hide the change.
