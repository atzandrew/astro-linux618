# Experimental work

Work that is not part of the Astro's supported stack: ports, prototypes and
A/B experiments that may never ship. Nothing here is installed on the device
by default or used by `bin/`, `kernel/` or the gemini-debian image builder.
Each experiment gets its own subfolder with a README covering:

- the goal and the current state;
- where its sources live (large trees such as Mesa stay outside this repo;
  only our own patches, scripts and notes go here);
- how to build it and how to run it on the Astro **without** replacing
  anything installed (own prefix, environment variables), and how to remove it.

When an experiment is ready for normal use, it moves to its proper place
(`tools/`, `kernel/delta/`, gemini-debian patches) in its own change.

| Folder | What | State |
|---|---|---|
| `panvk-v9/` | Vulkan on the Mali-G57 (PanVK, Valhall v9 JM) on the panfrost kernel driver, ported from FourFectVK's kbase work | started 2026-12-02 |
