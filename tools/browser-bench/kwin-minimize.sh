#!/bin/sh
# kwin-minimize.sh on|off — (un)minimize windows whose resourceClass contains
# "firefox", through a one-shot KWin script (org.kde.kwin.Scripting).
F=/var/tmp/kwin-min-$$.js
cat > $F <<JS
for (const w of workspace.windowList()) {
  if (String(w.resourceClass).toLowerCase().includes("firefox")) w.minimized = $( [ "$1" = on ] && echo true || echo false );
}
JS
id=$(qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.loadScript $F kwinmin$$)
qdbus6 org.kde.KWin /Scripting/Script$id org.kde.kwin.Script.run >/dev/null 2>&1 || qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.start >/dev/null
sleep 1; qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.unloadScript kwinmin$$ >/dev/null; rm -f $F
