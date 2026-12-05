# Raw data for ../README.md (2026-12-05)

- `linux/`: PanVK v9 / panfrost runs on the Astro before the switch.
  `vks-lin1-<sample>.txt` (Sascha `-bt` results: fps + per-frame ms) and `.sensors`
  (epoch, GPU devfreq Hz, gpu-thermal m°C), `glmark2-off1080.{log,sensors}`,
  `fp-aref-d32-*`/`fp-aref-d110-*` (Heaven DX11 `PANVK_FRAME_PROF` logs, DXVK 3.2 and 1.10.3).
- `android/`: stock Android 11, ARM DDK r26p0.
  `vkjson.json` (`cmd gpu vkjson`), `vks-pin1-*.txt` (Sascha results, GPU pinned 748 MHz),
  `load1-*.{txt,res}` (MTK clock + `gpu_loading` every 0.25 s and the run result),
  `root-bloom-*.txt` (DVFS vs pinned clock samples), `hwc-arm1-*.{csv,res}` (Mali counters,
  hwcsample, during the Sascha runs), `khr-arm1-*.{csv,log}` (Khronos performance
  samples + counters), `glmark2-arm.log`.
