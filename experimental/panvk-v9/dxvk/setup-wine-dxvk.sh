#!/bin/bash
# setup-wine-dxvk.sh: install x86-64 Wine (Kron4ek build) and DXVK under
# /var/tmp on the Astro and create a prefix with DXVK's DLLs as native
# overrides. Runs on the Astro; uses Box64 from Debian (0.3.4).
#   FLAVOR=amd64 (default): /var/tmp/wine-$WINE_VER-amd64, prefix
#     /var/tmp/wineprefix-dxvk, 64-bit only (Box64 cannot run Wine's 32-bit
#     ELF loader, so the i386 parts are moved aside).
#   FLAVOR=amd64-wow64: /var/tmp/wine-$WINE_VER-amd64-wow64, prefix
#     /var/tmp/wineprefix-wow64; 32-bit Windows code runs inside the 64-bit
#     process (WoW64), DXVK x32 DLLs go to syswow64.
# PREFIX_DIR= overrides the prefix path; BOX64= the Box64 binary.
# WINE_VER defaults to 10.0: Wine >= 10.5 aborts under this Box64
# (virtual.c set_mem_area_state granularity assertion).
set -eu
BOX64=${BOX64:-box64}  # e.g. /var/tmp/box64-0.4.4/box64 (self-built)
WINE_VER=${WINE_VER:-10.0} DXVK_VER=${DXVK_VER:-3.2} FLAVOR=${FLAVOR:-amd64}
WINE=/var/tmp/wine-$WINE_VER-$FLAVOR
DXVK=/var/tmp/dxvk-$DXVK_VER
PFX=/var/tmp/wineprefix-dxvk; [ "$FLAVOR" = amd64 ] || PFX=/var/tmp/wineprefix-wow64
PFX=${PREFIX_DIR:-$PFX}
export WINEPREFIX=$PFX WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml=" BOX64_LOG=0

cd /var/tmp
[ -d "$WINE" ] || curl -sL https://github.com/Kron4ek/Wine-Builds/releases/download/$WINE_VER/wine-$WINE_VER-$FLAVOR.tar.xz | tar xJ
if [ "$FLAVOR" = amd64 ]; then
    for d in i386-unix i386-windows; do
        [ -d "$WINE/lib/wine/$d" ] && mv "$WINE/lib/wine/$d" "$WINE/lib/wine/$d.off"
    done
fi
[ -d "$DXVK" ] || curl -sL https://github.com/doitsujin/dxvk/releases/download/v$DXVK_VER/dxvk-$DXVK_VER.tar.gz | tar xz

# Wine < 10.5 non-WoW64 builds have separate wine (32-bit) and wine64 launchers.
W=$WINE/bin/wine64; [ -x "$W" ] || W=$WINE/bin/wine

if [ ! -f "$WINEPREFIX/system.reg" ]; then
    echo "creating prefix (slow under Box64)..."
    mkdir -p "$WINEPREFIX"  # Wine refuses to create it inside /var/tmp
    timeout 600 "$BOX64" "$W" wineboot -i
    timeout 120 "$BOX64" "$WINE/bin/wineserver" -w
fi

for dll in d3d8 d3d9 d3d10core d3d11 dxgi; do
    cp "$DXVK/x64/$dll.dll" "$WINEPREFIX/drive_c/windows/system32/"
    [ -d "$WINEPREFIX/drive_c/windows/syswow64" ] &&
        cp "$DXVK/x32/$dll.dll" "$WINEPREFIX/drive_c/windows/syswow64/"
    "$BOX64" "$W" reg add 'HKEY_CURRENT_USER\Software\Wine\DllOverrides' \
        /v $dll /d native /f >/dev/null
done
"$BOX64" "$WINE/bin/wineserver" -w
echo "Wine $WINE_VER-$FLAVOR + DXVK $DXVK_VER ready in $WINEPREFIX"
