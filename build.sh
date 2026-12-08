#!/bin/zsh
# Builds Cubby and installs it to /Applications/Cubby.app. macOS 27 only
# honors Cubby's allow-list for apps in /Applications (not ~/Applications).
# Build products live in ~/Library/Developer/Cubby, outside the repo
# (and outside Dropbox or iCloud, which would try to sync them).
#
# Usage: ./build.sh            release build, install
#        ./build.sh --debug    debug build, install
#        ./build.sh --open     install, then quit the running copy and open the new one
#        ./build.sh --notarize also notarize with Apple and staple the ticket (needs the
#                              Developer ID profile in Signing/ and a notarytool keychain
#                              profile: NOTARY_PROFILE, default "cubby-notary")
set -euo pipefail
here=${0:A:h}
name="Cubby"
scratch="$HOME/Library/Developer/$name/build"
config=release
[[ " $* " == *" --debug "* ]] && config=debug

# Sign with your Apple Development certificate when you have one (Xcode >
# Settings > Accounts). Otherwise sign ad hoc, which is fine for your own Mac.
identity="${SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
  identity=$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 -o '"Apple Development: [^"]*"' | tr -d '"' || true)
fi
[[ -n "$identity" ]] || identity=-

swift build -c $config --package-path "$here" --scratch-path "$scratch" 2>&1 | grep -E "error|warning|Build complete" | grep -v "^\[" || true
bin="$scratch/$config/$name"
[[ -x "$bin" ]] || { echo "build failed"; exit 1; }
# swift build can report success while an edited file failed to compile. Catch that.
stale=$(find "$here/Sources" -name '*.swift' -newer "$bin" | head -1)
if [[ -n "$stale" ]]; then
  echo "build failed: binary is older than $stale"
  swift build -c $config --package-path "$here" --scratch-path "$scratch" 2>&1 | grep -E "error" | head -20
  exit 1
fi

app="/Applications/$name.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/$name"
# Sparkle (in-app updates) ships as a framework: embed it, and let the binary
# find it in Contents/Frameworks.
sparkle="$scratch/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
[[ -d "$sparkle" ]] || { echo "build failed: Sparkle.framework not found (swift package resolve)"; exit 1; }
mkdir -p "$app/Contents/Frameworks"
ditto "$sparkle" "$app/Contents/Frameworks/Sparkle.framework"
install_name_tool -add_rpath "@executable_path/../Frameworks" "$app/Contents/MacOS/$name"
sed -e "s/__BUILD__/$(date +%Y%m%d%H%M)/" "$here/Info.plist.in" > "$app/Contents/Info.plist"
# The icon: Icon/AppIcon.icon -> Resources/Assets.car + AppIcon.icns, rebuilt when it changed.
if [[ -d "$here/Icon/AppIcon.icon" ]]; then
  car="$here/Resources/Assets.car"
  if [[ ! -f "$car" || -n "$(find "$here/Icon/AppIcon.icon" -newer "$car" | head -1)" ]]; then
    "$here/tools/make_icon.sh"
  fi
  cp -X "$car" "$here/Resources/AppIcon.icns" "$app/Contents/Resources/"
fi
# App Intents metadata (the Focus Filter in System/FocusFilter.swift). SwiftPM
# writes the compiler's const values but not Metadata.appintents, so run the
# step Xcode would run. macOS reads it from Contents/Resources.
consts=$(find "$scratch/out/Intermediates.noindex/$name.build" -ipath "*/${config}/*" -name "*.swiftconstvalues" 2>/dev/null; true)
if [[ -z "$consts" ]]; then
  echo "warning: no .swiftconstvalues found; the Focus Filter won't appear"
else
  meta_tmp=$(mktemp -d)
  find "$here/Sources/$name" -name '*.swift' > "$meta_tmp/sources.txt"
  print -l ${(f)consts} > "$meta_tmp/consts.txt"
  xcrun appintentsmetadataprocessor --output "$app/Contents/Resources" \
    --toolchain-dir "$(xcode-select -p)/Toolchains/XcodeDefault.xctoolchain" --module-name "$name" \
    --sdk-root "$(xcrun --sdk macosx --show-sdk-path)" --xcode-version "$(xcodebuild -version | awk '/Build version/ {print $3}')" \
    --platform-family macOS --deployment-target 26.0 --target-triple arm64-apple-macos26.0 \
    --source-file-list "$meta_tmp/sources.txt" --swift-const-vals-list "$meta_tmp/consts.txt" --force 2>&1 \
    | grep -iE "error" || true
  rm -rf "$meta_tmp"
  [[ -d "$app/Contents/Resources/Metadata.appintents" ]] || echo "warning: no App Intents metadata (Focus Filter won't appear)"
fi
xattr -cr "$app"
# With a Developer ID profile in Signing/ (S-037, iCloud sections), embed it and
# sign with Developer ID, the hardened runtime, and Cubby.entitlements.
# Without one, sign as before (no iCloud).
profile=$(ls "$here"/Signing/*.provisionprofile 2>/dev/null | head -1 || true)
# Sparkle's helpers are signed inside out with the app's identity (Sparkle's
# "Code Signing" guide), never with --deep. Extra codesign flags come as arguments.
sign_sparkle() {
  local fw="$app/Contents/Frameworks/Sparkle.framework"
  for part in "$fw/Versions/B/XPCServices/Installer.xpc" "$fw/Versions/B/XPCServices/Downloader.xpc" \
              "$fw/Versions/B/Autoupdate" "$fw/Versions/B/Updater.app" "$fw"; do
    local extra=()
    [[ "$part" == *Downloader.xpc ]] && extra=(--preserve-metadata=entitlements)
    codesign --force --sign "$identity" "$@" "${extra[@]}" "$part" 2>&1 | grep -v "replacing existing signature" || true
  done
}
if [[ -n "$profile" ]]; then
  identity=$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 -o '"Developer ID Application: [^"]*"' | tr -d '"' || true)
  [[ -n "$identity" ]] || { echo "build failed: Signing/ has a profile but no Developer ID Application certificate"; exit 1; }
  cp "$profile" "$app/Contents/embedded.provisionprofile"
  sign_sparkle --options runtime --timestamp
  codesign --force --options runtime --timestamp --entitlements "$here/Cubby.entitlements" --sign "$identity" "$app" 2>&1 | grep -v "replacing existing signature" || true
else
  sign_sparkle
  codesign --force --sign "$identity" "$app" 2>&1 | grep -v "replacing existing signature" || true
fi
echo "installed $app (signed: ${identity})"
# The same checks tools/release.sh runs (version, updater keys, Sparkle,
# signing). Only the failures print here; run tools/check-app.sh for all of them.
check=$("$here/tools/check-app.sh" "$app") || { grep -E "^FAIL|^CHECK-APP" <<< "$check"; echo "build failed: the app fails tools/check-app.sh"; exit 1; }

# Notarize: Apple scans the app and issues a ticket, which is stapled to the
# app so Gatekeeper accepts it on any Mac, even offline.
if [[ " $* " == *" --notarize "* ]]; then
  [[ -n "$profile" ]] || { echo "notarize failed: needs the Developer ID profile in Signing/"; exit 1; }
  notary_profile="${NOTARY_PROFILE:-cubby-notary}"
  zip="$scratch/$name-notarize.zip"
  rm -f "$zip"
  ditto -c -k --keepParent "$app" "$zip"
  echo "notarizing with keychain profile \"$notary_profile\" (this takes a few minutes)…"
  if ! xcrun notarytool submit "$zip" --keychain-profile "$notary_profile" --wait --timeout 30m; then
    echo "notarize failed. For details: xcrun notarytool log <submission id> --keychain-profile $notary_profile"
    exit 1
  fi
  xcrun stapler staple "$app"
  spctl --assess --type execute -vv "$app" 2>&1 | grep -E "accepted|rejected|source="
  rm -f "$zip"
  check=$("$here/tools/check-app.sh" "$app" --notarized) || { grep -E "^FAIL|^CHECK-APP" <<< "$check"; echo "notarize failed: the app fails tools/check-app.sh --notarized"; exit 1; }
  echo "checked: stapled, Gatekeeper accepts it as Notarized Developer ID"
fi

if [[ " $* " == *" --open "* ]]; then
  osascript -e "quit app \"$name\"" 2>/dev/null || true
  sleep 0.5
  open "$app"
fi
