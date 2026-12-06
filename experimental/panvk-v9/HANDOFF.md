# PanVK v9 performance work: handoff (2026-12-06 midday)

Goal: PanVK v9 on the Astro Slide 5G (Mali-G57 MC4) toward ARM's driver, with data.
History and every number: `android-ref/README.md` ("Switch sweeps" onward) and
`docs/session-log.md` (2026-12-05 evening/night, 2026-12-06).

## Where things stand

Mesa tree: Hydra `~/Build/panvk-v9/mesa-fourfectvk` (working tree also holds uncommitted
experiment/debug hooks; commit only via a clean copy of the file + `git update-index`,
never `git add -p`/`commit -a`). Committed and exported as patches here:

| patch | Mesa | change | effect (748 MHz) |
|---|---|---|---|
| 0031 | aa7bb16 | weak early pixel kill when ZS update is late | smc frag 66 → 43 ms, Sponza 11.1 → 7.9 |
| 0032 | 5784c46 | allow primitive reorder (ARM's rule) | Sponza frag 8.0 → 7.6 (ARM 7.7) |
| 0033 | e5cc8c5 | tight varying layout, PanVK v9 only | vertex/tiler -6 to -18% |
| 0034 | a8bc7d0 | constant texture handles as FAU pairs, PanVK v9 only | ssao pass 174 → 124 instr; particles frag -5.4% |

Controls: `PANVK_V9_NO_REORDER=1`, `PANVK_V9_NO_VARY_PACK=1`, `PANVK_V9_NO_FAU_PAIR=1`
(the last two change compiled shaders: use with `MESA_SHADER_CACHE_DISABLE=true`).
All CTS-identical off/on, screenshots clean. Heaven DX11 flat at ~11.9-12.1 fps.

Astro: `/var/tmp/panvk-v9` -> `panvk-v9-fp2` (all four). Older builds side by side
(`-wk`, `-x*`, `-vp`, `-fp`). Test panfrost module with an `xflush` param (left at 0) is
installed in `/lib/modules/6.18.58-astro-tr2/updates/`; to revert: remove it, `depmod -a`,
reboot. Kernel still `-tr2`.

## Tools (all in `android-ref/`)

- `xmatrix.sh TAG CFG [samples]` + `xm-round*.cfg`: unattended switch sweeps (fdinfo busy
  ms per sample, `HEAVEN=N` quick-FPS windows, faults per config). Chain scripts
  (`chain-r*.sh`) queue rounds behind each other on the phone.
- `kbcap/fielddiff.py`, `kbcap/drawrule.py`: ARM capture vs PanVK trace, field by field /
  per-draw rules. ARM captures on Hydra `~/Build/panvk-v9/kbcap/`.
- `pfcnt/compare.py` (`PFTAG=wk`): hardware counters vs ARM.
- `vk-shot.sh` (headless KWin + spectacle, `VKSHOT_ICD=`) + `shotcmp.py`: visual A/B.
- Build: Hydra `~/Build/panvk-v9/scripts/build.sh` (`VARIANT=rel` = clean HEAD); deploy
  by copying `out/stage/var/tmp/panvk-v9` to the phone under a new name, fixing the ICD
  json `library_path`, then moving the symlink.

## Open leads, in order

1. **Profile Heaven** before more fragment work: none of the four changes moved it, so its
   limit is somewhere these samples don't exercise (frame/queue timeline, its top shaders
   with the new compiler, DXVK submit pattern).
2. Remaining CVT excess (still ~3x ARM on most samples): coordinate copies into staging
   register pairs (2 moves per lookup in ssao's SSAO pass), per-branch rematerialised
   conversions/constants (smc scene shader).
3. Fused `VAR_TEX_BUF_SINGLE` (in `ISA.xml`, unused): ARM uses it in the discarding shadow
   pass; Bifrost's `bi_optimizer_var_tex` is the model.
4. 1.3-1.6x ARM's fragment warps for the same quads (less full warps): not explained yet.
5. Tiler hierarchy mask 0xAA: mixed (computeparticles vertex -10%, deferred worse).

## Rules that bit this session

- Password only via `sudo -S` / `SUDO_PW` in the environment, never in files.
- Don't commit `experimental/README.md`, `experimental/panvk-v9/build.sh`,
  `experimental/d3-mobile/`. Nothing is pushed; push only when the user says so.
- The desktop session is locked: no screenshots of the real panel; use `vk-shot.sh`.
- Faults at Heaven's cap kill are a known teardown artifact; check timestamps before
  blaming a change.
