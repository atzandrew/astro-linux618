# Mesa patches for PanVK v9 on panfrost

Our changes on top of FourFectVK's November stack, exported from the local
Mesa tree (`~/Build/panvk-v9/mesa-fourfectvk`, branch `fourfectvk`).

Rebuild the tree:

    git clone https://github.com/Noysz/panvk-g99-jm.git     # commit 8dac76f
    python3 -I panvk-g99-jm/tools/prepare_source.py --output mesa-fourfectvk
    cd mesa-fourfectvk
    git -c user.name=... -c user.email=... commit -qm "FourFectVK November stack"
    git am ../path/to/experimental/panvk-v9/patches/0*.patch

Base: Mesa `feeadb5f55f4ba14a5c5ddc84ba20177e419cffb` + FourFectVK's 45
patches (tree `87622157bda2463dc19cb09becbc067945f2da46`). Build with
`../build.sh` on Hydra. What each patch does and why: the commit messages and
`../README.md`.

`debug-hooks-heaven.diff` is not a patch to keep: the temporary, env-gated
hooks used while chasing Heaven's black tiles (`PANVK_DRAW_LOG`,
`PANVK_SKIP_DRAWS` in `panvk_cmd_draw_v9`, `PANVK_PRELOAD_ALWAYS` in the colour
preload). Apply with `git apply` when that investigation resumes.

`debug-draw-stats-src.diff` (2026-12-05, not a patch to keep): the hunks of the Mesa
working tree (on 5bffe19 plus the `debug-hooks-fblog-dump.diff` hooks) that
`../bench/prof/fs-time.py` needs: `fs_src` (first 4 bytes of the SPIR-V BLAKE3, the
`MESA_SPIRV_DUMP_PATH` file name) on the `PANVK_FB_LOG` "D" lines, `PANVK_DRAW_STATS=lo-hi`
(D and blend-path "DB" lines without `PANVK_DUMP_DRAWS` image dumps), depth/stencil
formats and modifiers on the FB lines (`zf= sf= zmod= smod=`), and a plain
`getenv` for `MESA_SPIRV_DUMP_PATH` (the secure variant returns NULL under Box64). The
cmd_draw hunk carries the whole D-line hook, so apply it on that debug tree.
