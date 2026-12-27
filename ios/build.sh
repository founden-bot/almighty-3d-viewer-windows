#!/bin/bash
# build.sh <build number> [iphonesimulator]: ios/out/Almighty3D.app, and for a device also ios/out/Almighty-3D.ipa with no certificate's
# signature (the platform signs it for the App Store). No Xcode project: everything Xcode would write is written here.
set -e
cd "$(dirname "$0")"; SDK=${2:-iphoneos}; OUT=out/$SDK; V=$(tr -d "[:space:]" < VERSION); APP="$OUT/Almighty3D.app"; MIN=18.4
[ $SDK = iphoneos ] && TARGET=arm64-apple-ios$MIN || TARGET=arm64-apple-ios$MIN-simulator
rm -rf "$APP" $OUT/plists $OUT/Payload; mkdir -p $OUT/obj $OUT/plists "$APP"
ask() { xcodebuild -version -sdk $SDK "$1" 2>/dev/null; }; X=($(xcodebuild -version | awk '/^Xcode/{print $2} /^Build/{print $3}'))
CODE=$(python3 -c 'import sys; p=(sys.argv[1]+".0.0").split("."); print("%02d%s%s" % (int(p[0]), p[1], p[2]))' "${X[0]}"); NAME=$([ $SDK = iphoneos ] && echo iPhoneOS || echo iPhoneSimulator)
ABOUT="{\"CFBundleSupportedPlatforms\":[\"$NAME\"],\"DTPlatformName\":\"$SDK\",\"DTPlatformVersion\":\"$(ask SDKVersion)\",\"DTPlatformBuild\":\"$(ask ProductBuildVersion)\",\"DTSDKBuild\":\"$(ask ProductBuildVersion)\",\"DTSDKName\":\"$SDK$(ask SDKVersion)\",\"DTXcode\":\"$CODE\",\"DTXcodeBuild\":\"${X[1]}\",\"DTCompiler\":\"com.apple.compilers.llvm.clang.1_0\",\"BuildMachineOSBuild\":\"$(sw_vers -buildVersion)\"}"
python3 ../mac/plists.py "$V" $OUT/plists ios "${1:-1}" "$ABOUT"
export OUT SDK TARGET
cat > $OUT/one.sh <<'S'
o="$OUT/obj/$(basename "$1").o"; [ "$o" -nt "$1" ] && exit 0
case "$1" in *other/*) W="-w";; *) W="-Wall -Wextra -Werror";; esac
exec xcrun -sdk $SDK clang++ -target $TARGET -std=c++20 -O2 -fvisibility=hidden $W -isystem ../thumbnails/other -c "$1" -o "$o"
S
{ find ../thumbnails/other \( -name '*.cc' -o -name '*.cpp' \); ls ../thumbnails/draw.cpp ../thumbnails/read-*.cpp; } | xargs -P ${JOBS:-6} -n 1 sh $OUT/one.sh
appex() { # name, source, frameworks
  B="$APP/PlugIns/$1.appex"; mkdir -p "$B"; cp $OUT/plists/$1.plist "$B/Info.plist"; plutil -convert binary1 "$B/Info.plist"; N=$1; SRC=$2; shift 2
  xcrun -sdk $SDK clang++ -target $TARGET -std=c++20 -O2 -fobjc-arc -fapplication-extension -Wall -Wno-deprecated-declarations -isystem ../thumbnails/other ../mac/finder/$SRC ../mac/finder/decode.mm $OUT/obj/*.o -o "$B/$N" -Wl,-e,_NSExtensionMain -Wl,-dead_strip -framework Foundation -framework CoreGraphics -framework ImageIO "$@"
}
appex Pictures Thumbnail.mm -framework QuickLookThumbnailing &
appex Preview Preview.mm -framework UIKit -framework QuickLook -framework SceneKit &
xcrun -sdk $SDK swiftc -O -target $TARGET App.swift Shop.swift ../mac/app/Rating.swift -module-name Almighty3D -o "$APP/Almighty3D" &
wait %1; wait %2; wait %3
xcrun actool Assets.xcassets --compile "$APP" --platform $SDK --minimum-deployment-target $MIN --app-icon AppIcon --target-device iphone --target-device ipad --output-partial-info-plist $OUT/plists/icon.plist --output-format human-readable-text > $OUT/actool.txt 2>&1 || { cat $OUT/actool.txt; exit 1; }
python3 - "$OUT" "$APP" <<'P'
import plistlib, sys
app = plistlib.load(open(sys.argv[1] + '/plists/app.plist', 'rb')); app.update(plistlib.load(open(sys.argv[1] + '/plists/icon.plist', 'rb'))); plistlib.dump(app, open(sys.argv[2] + '/Info.plist', 'wb'), fmt=plistlib.FMT_BINARY)
P
cp PrivacyInfo.xcprivacy ../store/licenses.txt "$APP/"; cp -R Words/*.lproj "$APP/"; printf 'APPL????' > "$APP/PkgInfo"
for e in Pictures Preview; do codesign --force --sign - "$APP/PlugIns/$e.appex"; done; codesign --force --sign - "$APP"
if [ $SDK = iphoneos ]; then mkdir -p $OUT/Payload; cp -R "$APP" $OUT/Payload/; rm -f $OUT/Almighty-3D.ipa; (cd $OUT && zip -qry Almighty-3D.ipa Payload); ls -la $OUT/Almighty-3D.ipa; fi
du -sh "$APP"; ls "$APP"
