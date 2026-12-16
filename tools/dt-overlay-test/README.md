# dt-overlay-test — try board DT nodes on the running Astro, no flash

`astro-ovl.ko` applies a built-in device-tree overlay on load and removes it on
unload (`CONFIG_OF_OVERLAY=y`, the live DT has `__symbols__`). Used 2026-12-16 for
the side volume keys, the slide hall sensor and the MT6360 TCPC before they went
into the board DTS (docs/session-log.md).

- `build.sh <overlay.dtso>` (on the build host, kernel tree in `../../build`):
  compiles the overlay, builds `astro-ovl.ko` and out-of-tree copies of mainline
  drivers the config doesn't enable (mt6779-keypad, tcpci_mt6360), for
  `KLOCAL` (default `-tr2`).
- `sym.dtso` is applied first: LK's overlay pass points `pio` (and `gpio`, `dsi0`,
  ...) at `/lk-sink/*`, so test overlays use `&astro_pio` for the real pin
  controller.
- `attach=<platform device name prefix>,<node path>`: hands an existing device
  (an MFD cell created without a node, e.g. `mt6360-tcpc`) the overlay's node
  before its driver is loaded.

```sh
sudo insmod mt6779-keypad.ko; sudo insmod astro-ovl.ko         # keys.dtso
sudo insmod astro-ovl.ko attach=mt6360-tcpc,/soc/i2c@11e00000/pmic@34/tcpc
sudo insmod tcpci_mt6360.ko                                    # tcpc.dtso
```

Test tool only: nothing here is installed by default.
