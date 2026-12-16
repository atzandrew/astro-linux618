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
cp "$SRC/drivers/usb/typec/tcpm/tcpci_mt6360.c" "$W/"
# rtc-mt6397 with the delta's header (struct mt6397_rtc gained year_offset)
cp "$SRC/drivers/rtc/rtc-mt6397.c" "$W/"
cp "$SRC/include/linux/mfd/mt6397/rtc.h" "$W/mt6397-rtc-local.h"
sed -i 's|#include <linux/mfd/mt6397/rtc.h>|#include "mt6397-rtc-local.h"|' "$W/rtc-mt6397.c"
cp "$ROOT/kernel/delta/drivers/usb/misc/astro-fusb301a.c" "$W/"
cpp -nostdinc -undef -x assembler-with-cpp -I "$SRC/include" -I "$SRC/scripts/dtc/include-prefixes" \
	"$DTSO" | "$OBJ/scripts/dtc/dtc" -@ -I dts -O dtb -o "$W/overlay.dtbo" -
"$OBJ/scripts/dtc/dtc" -I dts -O dtb -o "$W/sym.dtbo" "$HERE/sym.dtso"
make -C "$OBJ" ARCH=arm64 LOCALVERSION="${KLOCAL--tr2}" M="$W" CONFIG_KEYBOARD_MT6779=m CONFIG_TYPEC_MT6360=m CONFIG_RTC_DRV_MT6397=m CONFIG_USB_ASTRO_FUSB301A=m modules
for k in "$W"/*.ko; do strip --strip-debug "$k"; done
sha256sum "$W"/*.ko "$W/overlay.dtbo"
