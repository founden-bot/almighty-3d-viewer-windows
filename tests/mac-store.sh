#!/bin/bash
# mac-store.sh <the app> <out folder> <site>: the Mac App Store's app on a real Mac, inside its sandbox: a model opened from
# Finder, one that keeps parts beside it (the folder question), saving with the save window, and Apple's price.
APP="/Applications/Almighty 3D.app"; OUT="$2"; SITE="$3"; HERE="$(cd "$(dirname "$0")/.." && pwd)"; FAILED=0
say() { echo "$1  $2"; [ "$1" = FAIL ] && FAILED=1; return 0; }
mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd)"; rm -rf "$APP"; ditto "$1" "$APP"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP"
codesign -d --entitlements - "$APP" 2>/dev/null | grep -c app-sandbox
GL=$(swiftc -O "$HERE/tests/webgl.swift" -o "$OUT/webgl-of" && "$OUT/webgl-of"); rm -f "$OUT/webgl-of"; echo "3D in a page on this Mac: $GL"
M="$HOME/3D models"; mkdir -p "$M/box"; cp -R "$HERE"/tests/models/box/* "$M/box/"
curl -sfL "https://almighty.you/models/knight.glb" -o "$M/Knight.glb"; curl -sfL "https://almighty.you/samples/orc-cook/orc-cook.fbx" -o "$M/Orc cook.fbx"
key() { osascript -e "tell application \"System Events\" to $1" 2>&1 | tail -1; }
run() { # name, file, seconds, what to do once it stands, [keys after seconds]
  : > "$OUT/$1.txt"; open -n -a "$APP" --stdout "$OUT/$1.txt" --stderr "$OUT/$1.err" --env ALMIGHTY3D_SITE="$SITE" --env ALMIGHTY3D_TEST=/dev/null ${CALLS:+--env ALMIGHTY3D_CALLS="$CALLS"} --env ALMIGHTY3D_DO="$4" "$2"
  [ -n "$5" ] && { sleep "$5"; screencapture -x "$OUT/$1-asks.png"; key 'keystroke return'; }
  for i in $(seq "$3"); do grep -q '"state":"\(ready\|error\)"' "$OUT/$1.txt" && break; sleep 1; done
}
stop() { sleep "${2:-5}"; screencapture -x "$OUT/$1.png"; pkill -f "Almighty 3D.app/Contents/MacOS"; sleep 1; tail -1 "$OUT/$1.txt" | cut -c1-500; grep SHOP "$OUT/$1.txt" | head -3 | cut -c1-200; grep LENT "$OUT/$1.txt" | cut -c1-600; }
run knight "$M/Knight.glb" 80 "[...document.querySelectorAll('button')].find((b) => b.innerText.includes('See Unlimited'))?.click()"; stop knight
grep -q '"state":"ready"' "$OUT/knight.txt" && say PASS "Knight.glb: on the stage" || say FAIL "Knight.glb: on the stage"
run box "$M/box/box.gltf" 60 "" 12; stop box
grep -q '"state":"ready"' "$OUT/box.txt" && say PASS "box.gltf: the folder is asked for, and the model stands" || say FAIL "box.gltf"
SAVE="(async () => { const by = (w) => [...document.querySelectorAll('button')].find((b) => b.innerText.trim().startsWith(w)); by('Save as').click(); const until = async (w) => { for (let i = 0; i < 60; i++) { const b = by(w); if (b && !b.disabled) return b; await new Promise((r) => setTimeout(r, 500)); } }; (await until('Convert to'))?.click(); (await until('Download FBX'))?.click(); })()"
run orc "$M/Orc cook.fbx" 80 "${SAVE//Download FBX/Download GLB}"; sleep 14; screencapture -x "$OUT/orc-asks.png"; key 'keystroke return'; stop orc 5; ls -la "$M"
ls "$M" | grep -qi "orc.cook.glb" && say PASS "Orc cook: saved where the person says" || say FAIL "Orc cook: saving"
exit $FAILED
