#!/bin/bash
# build.sh: mac/out/Almighty 3D Viewer.app for both kinds of Mac, signed for this machine alone. The platform signs it for the
# world (Developer ID), and Apple notarizes it.
set -e
cd "$(dirname "$0")"; OUT=out; V=$(cat ../VERSION | tr -d '[:space:]'); MIN=13.3; APP="$OUT/Almighty 3D Viewer.app"
rm -rf "$APP" $OUT/plists; mkdir -p $OUT/obj $OUT/plists "$APP/Contents/MacOS" "$APP/Contents/Resources"
python3 plists.py "$V" $OUT/plists
BOTH="-arch arm64 -arch x86_64 -mmacosx-version-min=$MIN"
export BOTH OUT
cat > $OUT/one.sh <<'S'
o="$OUT/obj/$(basename "$1").o"; [ "$o" -nt "$1" ] && exit 0
case "$1" in *other/*) W="-w";; *) W="-Wall -Wextra -Werror";; esac
exec clang++ $BOTH -std=c++20 -O2 -fvisibility=hidden $W -isystem ../thumbnails/other -c "$1" -o "$o"
S
{ find ../thumbnails/other \( -name '*.cc' -o -name '*.cpp' \); ls ../thumbnails/draw.cpp ../thumbnails/read-*.cpp; } | xargs -P 6 -n 1 sh $OUT/one.sh
appex() { # name, frameworks
  B="$APP/Contents/PlugIns/$1.appex/Contents"; mkdir -p "$B/MacOS"; cp $OUT/plists/$1.plist "$B/Info.plist"; SRC=$2; shift 2
  clang++ $BOTH -std=c++20 -O2 -fobjc-arc -fapplication-extension -Wall -Wno-deprecated-declarations -isystem ../thumbnails/other finder/$SRC finder/decode.mm $OUT/obj/*.o -o "$B/MacOS/$(basename "$(dirname "$B")" .appex)" -Wl,-e,_NSExtensionMain -Wl,-dead_strip -framework Foundation -framework CoreGraphics -framework ImageIO "$@"
}
appex Pictures Thumbnail.mm -framework QuickLookThumbnailing
appex Preview Preview.mm -framework Cocoa -framework Quartz -framework SceneKit
for a in arm64 x86_64; do swiftc -O -target $a-apple-macos$MIN app/main.swift app/Companions.swift -module-name Almighty3D -o $OUT/app-$a & done; wait
lipo -create $OUT/app-arm64 $OUT/app-x86_64 -output "$APP/Contents/MacOS/Almighty 3D Viewer"
cp $OUT/plists/app.plist "$APP/Contents/Info.plist"; cp AppIcon.icns ../store/licenses.txt "$APP/Contents/Resources/"; printf 'APPL????' > "$APP/Contents/PkgInfo"
for e in Pictures Preview; do codesign --force --sign - --entitlements finder/finder.entitlements "$APP/Contents/PlugIns/$e.appex"; done
codesign --force --sign - "$APP"; codesign --verify --deep --strict "$APP" && du -sh "$APP" && lipo -archs "$APP/Contents/MacOS/Almighty 3D Viewer"
