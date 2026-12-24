#!/bin/bash
# mac.sh <the app> <out folder> [site]: the installed app on a real Mac. Finder's pictures and the space-bar preview of every
# kind of file; the hand-over of a model with what lies beside it; with a site, the viewer itself on real models.
APP="/Applications/Almighty 3D Viewer.app"; OUT="$2"; SITE="$3"; HERE="$(cd "$(dirname "$0")/.." && pwd)"; FAILED=0
say() { echo "$1  $2"; [ "$1" = FAIL ] && FAILED=1; return 0; }
mkdir -p "$OUT/pictures"; OUT="$(cd "$OUT" && pwd)"
rm -rf "$APP"; ditto "$1" "$APP"; xattr -dr com.apple.quarantine "$APP" 2>/dev/null
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP"
for e in Pictures Preview; do pluginkit -a "$APP/Contents/PlugIns/$e.appex"; done; sleep 3
pluginkit -m -i you.almighty.viewer.pictures; pluginkit -m -i you.almighty.viewer.preview

node "$HERE/tests/picture-files.mjs" "$HERE/picture-files"; cp "$HERE"/tests/packed/* "$HERE/picture-files/"
MODELS="$HOME/3D models"; mkdir -p "$MODELS"
while IFS='|' read -r name from; do curl -sfL "https://almighty.you/$from" -o "$MODELS/$name"; done <<L
Elephant.glb|models/elephant.glb
Knight.glb|models/knight.glb
Cactus.glb|models/cactus.glb
Duck.glb|models/duck.glb
Orc cook.fbx|samples/orc-cook/orc-cook.fbx
Fox avatar.vrm|samples/avatars/fox.vrm
Orc miniature.3mf|samples/miniatures/orc-32mm.3mf
Teapot.glb|models/teapot.glb
L
# The pictures as Finder asks for them, all at once (qlmanage -t asks for no extension's picture on a machine without a person).
swiftc -O "$HERE/tests/pictures.swift" -o "$OUT/pictures-of" && "$OUT/pictures-of" "$OUT/pictures" "$HERE"/picture-files/*.{glb,3mf,off,gcode,fcstd,blend} "$MODELS"/* || FAILED=1; rm -f "$OUT/pictures-of"

run() { # file, folder, site
  mkdir -p "$2"; open -n -a "$APP" --env ALMIGHTY3D_SITE="$3" --env ALMIGHTY3D_TEST="$2" --env ALMIGHTY3D_SAVE="$2" "$1"
  for i in $(seq 220); do [ -f "$2/done.txt" ] && break; sleep 0.5; done
  screencapture -x "$2/screen.png" 2>/dev/null; pkill -f "Almighty 3D Viewer.app/Contents/MacOS" ; sleep 1; cat "$2/done.txt" 2>/dev/null; echo; cut -c1-700 "$2/page.json" 2>/dev/null; echo
}
(cd "$HERE/tests" && python3 -m http.server 8123 --bind 127.0.0.1 > /dev/null 2>&1 & echo $! > "$OUT/server.pid"); sleep 1; mkdir -p "$HERE/tests/open" "$HERE/tests/served"; cp "$HERE/tests/page.html" "$HERE/tests/open/index.html"
check() { # file, the paths the page should get
  d="$OUT/hand-$(basename "$1")"; run "$HERE/tests/models/$1" "$d" http://localhost:8123
  python3 - "$d/page.json" "$HERE/tests/models/$1" "$2" <<'P' && say PASS "$1: the page gets the file and what belongs to it" || say FAIL "$1: the hand-over"
import json, os, sys
got = (json.load(open(sys.argv[1])) or {}).get('result') or {}; files = got.get('files', [])
print([f['path'] for f in files]); sys.exit(0 if sorted(f['path'] for f in files) == sorted(sys.argv[3].split('|')) and files and files[0]['size'] == os.path.getsize(sys.argv[2]) else 1)
P
  [ "$(cat "$d/made here.stl" 2>/dev/null)" = "saved by the page" ] && say PASS "$1: what the page makes is saved" || say FAIL "$1: saving"
}
check box/box.gltf "box.gltf|box.bin|textures/wood.png"; check crate.obj "crate.obj|crate.mtl|crate-colour.png"; check part.stl "part.stl"
kill "$(cat "$OUT/server.pid")" 2>/dev/null

GL=$(swiftc -O "$HERE/tests/webgl.swift" -o "$OUT/webgl-of" && "$OUT/webgl-of"); rm -f "$OUT/webgl-of"; echo "3D in a page on this Mac: $GL"
[ "$GL" = none ] && { say SKIP "the viewer's window: this Mac has no graphics chip a page can draw with"; SITE=; }
if [ -n "$SITE" ]; then for f in "$MODELS/Orc cook.fbx" "$MODELS/Knight.glb"; do
  d="$OUT/live-$(basename "$f")"; run "$f" "$d" "$SITE"; grep -q '"state":"ready"' "$d/page.json" && say PASS "$(basename "$f"): on the stage" || say FAIL "$(basename "$f"): on the stage"
done; fi

# As a person sees it: a folder in Finder, then the space bar on a model.
osascript -e 'tell application "Finder"' -e "open (POSIX file \"$MODELS\")" -e 'set the bounds of front window to {60, 60, 1240, 800}' -e 'set current view of front window to icon view' -e 'set o to icon view options of front window' -e 'set icon size of o to 160' -e 'set arrangement of o to arranged by name' -e 'activate' -e 'end tell' 2>&1 | tail -1
sleep 6; screencapture -x "$OUT/finder.png"
for n in "Orc cook.fbx" "Fox avatar.vrm" "Orc miniature.3mf"; do
  osascript -e 'tell application "Finder"' -e 'activate' -e "select (POSIX file \"$MODELS/$n\" as alias)" -e 'end tell' -e 'delay 1' -e 'tell application "System Events" to keystroke space' 2>&1 | tail -1
  sleep 7; screencapture -x "$OUT/space-$n.png"; osascript -e 'tell application "System Events" to keystroke space' > /dev/null 2>&1; sleep 1
done
exit $FAILED
