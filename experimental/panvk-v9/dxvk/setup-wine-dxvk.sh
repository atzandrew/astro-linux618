#!/bin/bash
# setup-wine-dxvk.sh: install x86-64 Wine (Kron4ek build) and DXVK under
# /var/tmp on the Astro and create a 64-bit prefix with DXVK's DLLs as
# native overrides. Runs on the Astro; uses Box64 from Debian.
#   /var/tmp/wine-$WINE_VER-amd64/   Wine
#   /var/tmp/dxvk-$DXVK_VER/         DXVK release
#   /var/tmp/wineprefix-dxvk/        prefix (win64)
# 32-bit games would need Box86 or a WoW64 setup; not handled here.
set -eu
WINE_VER=${WINE_VER:-11.23} DXVK_VER=${DXVK_VER:-3.2}
WINE=/var/tmp/wine-$WINE_VER-amd64
DXVK=/var/tmp/dxvk-$DXVK_VER
export WINEPREFIX=/var/tmp/wineprefix-dxvk WINEDEBUG=-all \
       WINEDLLOVERRIDES="mscoree,mshtml=" BOX64_LOG=0

cd /var/tmp
[ -d "$WINE" ] || curl -sL https://github.com/Kron4ek/Wine-Builds/releases/download/$WINE_VER/wine-$WINE_VER-amd64.tar.xz | tar xJ
# Box64 cannot run Wine's 32-bit ELF loader, which prefix creation starts for
# the SysWOW64 half. Moving the i386 parts aside gives a pure 64-bit prefix.
for d in i386-unix i386-windows; do
    [ -d "$WINE/lib/wine/$d" ] && mv "$WINE/lib/wine/$d" "$WINE/lib/wine/$d.off"
done
[ -d "$DXVK" ] || curl -sL https://github.com/doitsujin/dxvk/releases/download/v$DXVK_VER/dxvk-$DXVK_VER.tar.gz | tar xz

# Wine < 10.5 has separate wine (32-bit) and wine64 launchers.
W=$WINE/bin/wine64; [ -x "$W" ] || W=$WINE/bin/wine

if [ ! -f "$WINEPREFIX/system.reg" ]; then
    echo "creating prefix (slow under Box64)..."
    mkdir -p "$WINEPREFIX"  # Wine refuses to create it inside /var/tmp
    timeout 600 box64 "$W" wineboot -i
    timeout 120 box64 "$WINE/bin/wineserver" -w
fi

for dll in d3d8 d3d9 d3d10core d3d11 dxgi; do
    cp "$DXVK/x64/$dll.dll" "$WINEPREFIX/drive_c/windows/system32/"
    box64 "$W" reg add 'HKEY_CURRENT_USER\Software\Wine\DllOverrides' \
        /v $dll /d native /f >/dev/null
done
box64 "$WINE/bin/wineserver" -w
echo "Wine $WINE_VER + DXVK $DXVK_VER ready in $WINEPREFIX"
