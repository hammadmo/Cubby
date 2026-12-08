#!/bin/zsh
# Checks a built Cubby.app before anyone gets it. Prints PASS or FAIL per check
# and exits 1 if any check fails. build.sh runs it after every build and
# tools/release.sh before and after publishing.
#
# Usage: tools/check-app.sh <Cubby.app> [--version 1.2] [--notarized]
#   --version X   the app must say version X
#   --notarized   the app must carry a stapled ticket and pass Gatekeeper as
#                 "Notarized Developer ID" (real releases)
#
# What's expected comes from Info.plist.in in this repository: the bundle id,
# minimum macOS, the update feed URL, and the update key.
set -uo pipefail
here=${0:A:h:h}
app="${1:-}"
[[ -d "$app/Contents" ]] || { echo "usage: tools/check-app.sh <Cubby.app> [--version X] [--notarized]"; exit 2; }
shift
want_version=""
notarized=false
while (( $# )); do
  case "$1" in
    --version) want_version="$2"; shift 2 ;;
    --notarized) notarized=true; shift ;;
    *) echo "check-app: unknown option $1"; exit 2 ;;
  esac
done

failures=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; failures=$((failures + 1)); }
check() { local name="$1"; shift; if "$@" >/dev/null 2>&1; then pass "$name"; else fail "$name"; fi; }

plist="$app/Contents/Info.plist"
get() { /usr/libexec/PlistBuddy -c "Print :$1" "$plist" 2>/dev/null; }
source_value() { sed -n "s:.*<key>$1</key><string>\(.*\)</string>.*:\1:p" "$here/Info.plist.in" | head -1; }

# Identity and version.
[[ "$(get CFBundleIdentifier)" == "$(source_value CFBundleIdentifier)" ]] \
  && pass "bundle id $(get CFBundleIdentifier)" || fail "bundle id is '$(get CFBundleIdentifier)', expected '$(source_value CFBundleIdentifier)'"
version=$(get CFBundleShortVersionString)
if [[ -n "$want_version" ]]; then
  [[ "$version" == "$want_version" ]] && pass "version $version" || fail "version is '$version', expected '$want_version'"
else
  [[ -n "$version" ]] && pass "version $version" || fail "no version"
fi
[[ "$(get CFBundleVersion)" =~ '^[0-9]{12}$' ]] && pass "build $(get CFBundleVersion)" \
  || fail "build '$(get CFBundleVersion)' isn't a 12-digit number (Sparkle compares builds)"
[[ "$(get LSMinimumSystemVersion)" == "$(source_value LSMinimumSystemVersion)" ]] \
  && pass "minimum macOS $(get LSMinimumSystemVersion)" || fail "minimum macOS is '$(get LSMinimumSystemVersion)'"
[[ "$(get LSUIElement)" == "true" ]] && pass "menu bar app (LSUIElement)" || fail "LSUIElement isn't set: Cubby would get a Dock icon"

# Updates (fix log 2026-11-30: 1.1 shipped without these).
[[ "$(get SUFeedURL)" == "$(source_value SUFeedURL)" && -n "$(get SUFeedURL)" ]] \
  && pass "update feed $(get SUFeedURL)" || fail "SUFeedURL is '$(get SUFeedURL)', expected '$(source_value SUFeedURL)': the updater won't start"
[[ "$(get SUPublicEDKey)" == "$(source_value SUPublicEDKey)" && -n "$(get SUPublicEDKey)" ]] \
  && pass "update key matches Info.plist.in" || fail "SUPublicEDKey is '$(get SUPublicEDKey)', expected '$(source_value SUPublicEDKey)': updates would be refused"
check "Sparkle.framework is embedded" test -d "$app/Contents/Frameworks/Sparkle.framework"
grep -q "@executable_path/../Frameworks" <<< "$(otool -l "$app/Contents/MacOS/Cubby" 2>/dev/null)" \
  && pass "the binary finds Contents/Frameworks" || fail "no @executable_path/../Frameworks rpath: Cubby can't load Sparkle"

# Other parts the app needs.
check "Focus Filter metadata (Metadata.appintents)" test -f "$app/Contents/Resources/Metadata.appintents/extract.actionsdata"
check "app icon (Assets.car)" test -f "$app/Contents/Resources/Assets.car"

# Signing.
check "code signature (deep, strict)" codesign --verify --deep --strict "$app"
# Read codesign's output once: with pipefail, "codesign | grep -q" can fail
# when grep stops reading early.
signing=$(codesign -dvv "$app" 2>&1)
entitlements=$(codesign -d --entitlements - "$app" 2>/dev/null)
authority=$(sed -n 's/^Authority=//p' <<< "$signing" | head -1)
if [[ "$authority" == "Developer ID Application:"* ]]; then
  pass "signed with $authority"
  grep -q "flags=.*runtime" <<< "$signing" && pass "hardened runtime" || fail "no hardened runtime: notarization would refuse it"
  grep -q "^Timestamp=" <<< "$signing" && pass "secure timestamp" || fail "no secure timestamp: notarization would refuse it"
  check "embedded provisioning profile" test -f "$app/Contents/embedded.provisionprofile"
  grep -q "ubiquity-kvstore-identifier" <<< "$entitlements" \
    && pass "iCloud key-value entitlement" || fail "no iCloud key-value entitlement: Sync sections with iCloud won't work"
else
  echo "note: signed with '${authority:-ad hoc}', not Developer ID: skipped the release signing checks"
fi

# Notarization (real releases).
if $notarized; then
  check "notarization ticket stapled" xcrun stapler validate "$app"
  grep -q "source=Notarized Developer ID" <<< "$(spctl --assess --type execute -vv "$app" 2>&1)" \
    && pass "Gatekeeper: Notarized Developer ID" || fail "Gatekeeper doesn't accept it as Notarized Developer ID"
fi

if (( failures )); then
  echo "CHECK-APP FAIL $failures problem(s) in $app"
  exit 1
fi
echo "CHECK-APP PASS $app"
