#!/usr/bin/env bash
# Build astro-ovl.ko (+ out-of-tree mainline drivers) against the kernel tree
# in ../../build (run on the build host). Usage: build.sh <overlay.dtso>
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SRC="$ROOT/build/src"; OBJ="$ROOT/build/obj"
DTSO="${1:-$HERE/keys.dtso}"
W="$OBJ/../ovl-test"; rm -rf "$W"; mkdir -p "$W"
cp "$HERE/astro-ovl.c" "$W/astro-ovl-main.c"; cp "$HERE/blob.S" "$HERE/Kbuild" "$W/"
cp "$SRC/drivers/input/keyboard/mt6779-keypad.c" "$W/"
# tcpci_mt6360 from the delta
cp "$ROOT/kernel/delta/drivers/usb/typec/tcpm/tcpci_mt6360.c" "$W/"
# test copy: binds as "mt6360-tcpc-t" (unbind the built-in first; that also
# unbinds the charger, which provides the OTG regulator, by device link), so it
# looks the regulator up by name (TCPC_VBUS) on first use instead of at probe
perl -0pi -e 's/\.name = "mt6360-tcpc",/.name = "mt6360-tcpc-t",/;
	s/mti->vbus = devm_regulator_get_optional\(&pdev->dev, "vbus"\);.*?\n\t}\n/mti->tdata.set_vbus = mt6360_tcpc_set_vbus;\n/s;
	s/(container_of\(tdata, struct mt6360_tcpc_info,\n\t\t\t\t\t\t    tdata\);\n\tint ret;\n)/$1\n\tif (!mti->vbus) {\n\t\tmti->vbus = regulator_get_optional(mti->dev, "'"${TCPC_VBUS:-mt6360-otg-vbus}"'");\n\t\tif (IS_ERR(mti->vbus)) {\n\t\t\tret = PTR_ERR(mti->vbus);\n\t\t\tmti->vbus = NULL;\n\t\t\tdev_err(mti->dev, "test: vbus regulator %d\\n", ret);\n\t\t\treturn ret;\n\t\t}\n\t\tdev_info(mti->dev, "test: vbus regulator found\\n");\n\t}\n/s' "$W/tcpci_mt6360.c"
# rtc-mt6397 with the delta's header (struct mt6397_rtc gained year_offset)
cp "$SRC/drivers/rtc/rtc-mt6397.c" "$W/"
cp "$SRC/include/linux/mfd/mt6397/rtc.h" "$W/mt6397-rtc-local.h"
sed -i 's|#include <linux/mfd/mt6397/rtc.h>|#include "mt6397-rtc-local.h"|' "$W/rtc-mt6397.c"
cp "$ROOT/kernel/delta/drivers/usb/misc/astro-fusb301a.c" "$W/"
# test copy of a built-in driver: bind as "astro-fusb301a-t" (unbind the built-in first)
[[ -n "${FUSB_TEST:-}" ]] && sed -i 's/\.name = "astro-fusb301a",/.name = "astro-fusb301a-t",/' "$W/astro-fusb301a.c"
cpp -nostdinc -undef -x assembler-with-cpp -I "$SRC/include" -I "$SRC/scripts/dtc/include-prefixes" \
	"$DTSO" | "$OBJ/scripts/dtc/dtc" -@ -I dts -O dtb -o "$W/overlay.dtbo" -
"$OBJ/scripts/dtc/dtc" -I dts -O dtb -o "$W/sym.dtbo" "$HERE/sym.dtso"
make -C "$OBJ" ARCH=arm64 LOCALVERSION="${KLOCAL--tr2}" M="$W" CONFIG_KEYBOARD_MT6779=m CONFIG_TYPEC_MT6360=m CONFIG_RTC_DRV_MT6397=m CONFIG_USB_ASTRO_FUSB301A=m modules
for k in "$W"/*.ko; do strip --strip-debug "$k"; done
sha256sum "$W"/*.ko "$W/overlay.dtbo"
