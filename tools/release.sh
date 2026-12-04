#!/bin/zsh
# Publishes a new Cubby release, start to finish:
#   1. checks: clean tree on master, in sync with GitHub, new version, notes in CHANGELOG.md
#   2. sets CFBundleShortVersionString in Info.plist.in
#   3. ./build.sh --notarize, then runs the unit tests and the self-test
#   4. zips the stapled app with ditto
#   5. commits "Release <version>", tags v<version>, pushes
#   6. creates the GitHub release with Cubby.zip, the CHANGELOG notes, and appcast.xml
#      (the Sparkle feed, signed with the EdDSA key in your Keychain)
#   7. updates version and sha256 in hammadmo/homebrew-tap Casks/cubby.rb
#   8. copies Cubby.zip and the install guide (as Cubby-README.md) to release/
#      in the project, a local copy of the latest published release (not in git)
#
# Usage: tools/release.sh 1.1             publish 1.1
#        tools/release.sh 1.1 --dry-run   do steps 1-4 locally (no notarizing, nothing
#                                         pushed or published), then put the version back.
#                                         It still installs the test build in /Applications:
#                                         run ./build.sh afterwards to put the real version back.
#
# Needs: the Developer ID profile in Signing/, the notarytool keychain profile
# (NOTARY_PROFILE, default cubby-notary), and gh signed in to hammadmo.
set -euo pipefail
here=${0:A:h:h}
cd "$here"

repo="hammadmo/Cubby"
tap="hammadmo/homebrew-tap"
cask="Casks/cubby.rb"
plist="Info.plist.in"

die() { echo "release: $*" >&2; exit 1; }
step() { echo "==> $*"; }

version="${1:-}"
dry=false
[[ " $* " == *" --dry-run "* ]] && dry=true
[[ "$version" =~ '^[0-9]+\.[0-9]+(\.[0-9]+)?$' ]] || die "usage: tools/release.sh <version, like 1.1> [--dry-run]"

# 1. Checks, before anything changes.
step "Checking"
# A dry run only warns about these, so it can try notes that aren't committed yet.
strict() { if $dry; then echo "    warning: $*"; else die "$*"; fi; }
[[ -z "$(git status --porcelain)" ]] || strict "the working tree has changes; commit or stash them first"
[[ "$(git branch --show-current)" == "master" ]] || strict "release from master"
git fetch -q origin master --tags
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/master)" ]] || strict "master isn't in sync with origin/master; pull or push first"
current=$(sed -n 's:.*<key>CFBundleShortVersionString</key><string>\(.*\)</string>.*:\1:p' "$plist")
[[ "$version" != "$current" ]] || die "Cubby is already $current; pick a new version"
git rev-parse -q --verify "refs/tags/v$version" >/dev/null && die "tag v$version already exists"
gh release view "v$version" --repo "$repo" >/dev/null 2>&1 && die "release v$version already exists on GitHub"
ls Signing/*.provisionprofile >/dev/null 2>&1 || die "no Developer ID profile in Signing/"
sparkle_bin="$HOME/Library/Developer/Cubby/build/artifacts/sparkle/Sparkle/bin"
[[ -x "$sparkle_bin/sign_update" ]] || die "Sparkle's tools are missing; run ./build.sh once"
public_key=$("$sparkle_bin/generate_keys" -p 2>/dev/null | tail -1) || die "no Sparkle signing key in your Keychain (generate_keys)"
# Without these, the release's updater never starts (1.1 shipped that way).
grep -q "<key>SUPublicEDKey</key><string>$public_key</string>" "$plist" \
  || die "$plist has no SUPublicEDKey matching your Keychain's key ($public_key)"
grep -q "<key>SUFeedURL</key><string>https://github.com/$repo/releases/latest/download/appcast.xml</string>" "$plist" \
  || die "$plist has no SUFeedURL for $repo"
notes=$(awk -v v="$version" '
  $0 ~ "^## " v "([ (]|$)" { on = 1; next }
  on && /^## / { exit }
  on { print }' CHANGELOG.md | sed -e '/./,$!d')
[[ -n "$notes" ]] || die "CHANGELOG.md has no \"## $version\" section; write the release notes first"
if ! $dry; then
  gh auth status >/dev/null 2>&1 || die "gh isn't signed in"
  xcrun notarytool history --keychain-profile "${NOTARY_PROFILE:-cubby-notary}" >/dev/null 2>&1 \
    || die "notarytool keychain profile \"${NOTARY_PROFILE:-cubby-notary}\" doesn't work"
fi
echo "    $current -> $version$($dry && echo "  (dry run)")"

# 2. The version. Put the file back exactly as it was (uncommitted edits
# included) if anything fails before the release commit, and after a dry run.
committed=false
plist_backup=$(mktemp)
cp "$plist" "$plist_backup"
restore() { $committed || cp "$plist_backup" "$plist"; rm -f "$plist_backup"; }
trap restore EXIT
sed -i '' "s:<key>CFBundleShortVersionString</key><string>$current</string>:<key>CFBundleShortVersionString</key><string>$version</string>:" "$plist"
grep -q "<string>$version</string>" "$plist" || die "couldn't set the version in $plist"

# 3. Build (notarized for real releases) and check.
app="/Applications/Cubby.app"
if $dry; then
  step "Building (dry run: signed, not notarized)"
  ./build.sh
else
  step "Building and notarizing (a few minutes)"
  ./build.sh --notarize
  xcrun stapler validate "$app" >/dev/null || die "the notarization ticket isn't stapled"
  spctl --assess --type execute "$app" 2>/dev/null || die "Gatekeeper rejects the build"
fi
built=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist")
[[ "$built" == "$version" ]] || die "the installed app says $built, not $version"
for key in SUFeedURL SUPublicEDKey; do
  /usr/libexec/PlistBuddy -c "Print :$key" "$app/Contents/Info.plist" >/dev/null 2>&1 \
    || die "the built app has no $key; its updater wouldn't start"
done
[[ -d "$app/Contents/Frameworks/Sparkle.framework" ]] || die "the built app has no Sparkle.framework"

step "Testing"
swift test --scratch-path ~/Library/Developer/Cubby/test-build 2>&1 | grep -E "Test run with" | tail -1
swift test --scratch-path ~/Library/Developer/Cubby/test-build >/dev/null 2>&1 || die "unit tests failed"
selftest=$(tools/selftest.sh 2>&1 | tail -1)
echo "    $selftest"
[[ "$selftest" == "SELFTEST PASS"* ]] || die "the self-test failed"

# 4. The zip people download.
out="$HOME/Library/Developer/Cubby/release/$version"
zip="$out/Cubby.zip"
mkdir -p "$out"
rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"
sha=$(shasum -a 256 "$zip" | awk '{print $1}')
step "Zipped $zip"
echo "    sha256 $sha"

# The Sparkle feed: one item for this release, signed with the EdDSA key.
build=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$app/Contents/Info.plist")
signature=$("$sparkle_bin/sign_update" "$zip") || die "sign_update failed"
[[ "$signature" == *'sparkle:edSignature="'* ]] || die "sign_update gave no signature"
notes_html=$(print -r -- "$notes" | python3 -c '
import html, re, sys
out, in_list = [], False
for line in sys.stdin.read().splitlines():
    text = html.escape(line.strip())
    text = re.sub(r"`([^`]+)`", r"<code>\1</code>", text)
    text = re.sub(r"\*\*([^*]+)\*\*", r"<b>\1</b>", text)
    if line.startswith("- "):
        if not in_list: out.append("<ul>"); in_list = True
        out.append("<li>" + text[2:] + "</li>")
    else:
        if in_list: out.append("</ul>"); in_list = False
        if text: out.append("<p>" + text + "</p>")
if in_list: out.append("</ul>")
print("\n".join(out))')
appcast="$out/appcast.xml"
cat > "$appcast" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Cubby</title>
    <link>https://github.com/$repo</link>
    <description>Cubby updates</description>
    <item>
      <title>Cubby $version</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>27.0</sparkle:minimumSystemVersion>
      <description><![CDATA[
$notes_html
      ]]></description>
      <enclosure url="https://github.com/$repo/releases/download/v$version/Cubby.zip" $signature type="application/octet-stream"/>
    </item>
  </channel>
</rss>
XML
xmllint --noout "$appcast" || die "appcast.xml isn't valid XML"
step "Wrote $appcast (build $build, signed)"

if $dry; then
  step "Dry run: stopping before anything is committed, pushed, or published"
  echo "    would commit \"Release $version\", tag v$version, and push to $repo"
  echo "    would create release v$version with Cubby.zip, appcast.xml, and these notes:"
  print -r -- "$notes" | sed 's/^/      /'
  echo "    would set version \"$version\" and sha256 \"$sha\" in $tap $cask"
  echo "    putting $plist back to $current; run ./build.sh to reinstall $current"
  exit 0
fi

# 5. Commit, tag, push.
step "Committing and tagging v$version"
git add "$plist"
git commit -q -m "Release $version"
committed=true
git tag -a "v$version" -m "Cubby $version"
git push -q origin master "v$version"

# 6. The GitHub release.
step "Publishing the GitHub release"
gh release create "v$version" "$zip" "$appcast" --repo "$repo" --title "Cubby $version" --notes "$notes" --verify-tag
downloaded=$(curl -sL "https://github.com/$repo/releases/download/v$version/Cubby.zip" | shasum -a 256 | awk '{print $1}')
[[ "$downloaded" == "$sha" ]] || die "the uploaded zip's sha256 doesn't match; check the release before updating the tap"
feed=$(curl -sL "https://github.com/$repo/releases/latest/download/appcast.xml")
[[ "$feed" == *"<sparkle:shortVersionString>$version</sparkle:shortVersionString>"* ]] \
  || die "the live appcast doesn't offer $version yet; check the release"
echo "    the update feed now offers $version"

# 7. The Homebrew tap.
step "Updating $tap"
tapdir=$(mktemp -d)
trap 'rm -rf "$tapdir" "$plist_backup"' EXIT
gh repo clone "$tap" "$tapdir" -- -q
sed -i '' -e "s/^  version \".*\"/  version \"$version\"/" -e "s/^  sha256 \".*\"/  sha256 \"$sha\"/" "$tapdir/$cask"
grep -q "version \"$version\"" "$tapdir/$cask" && grep -q "sha256 \"$sha\"" "$tapdir/$cask" || die "couldn't update $cask"
git -C "$tapdir" add "$cask"
git -C "$tapdir" commit -q -m "Update Cubby to $version"
git -C "$tapdir" push -q origin HEAD

# 8. A local copy of what was just published, in release/ (ignored by git).
step "Copying the release to release/"
mkdir -p "$here/release"
cp "$zip" "$here/release/Cubby.zip"
cp "$here/docs/INSTALL.md" "$here/release/Cubby-README.md"
[[ "$(shasum -a 256 "$here/release/Cubby.zip" | awk '{print $1}')" == "$sha" ]] || die "release/Cubby.zip doesn't match the published zip"
echo "    release/Cubby.zip ($version) and release/Cubby-README.md"

step "Released Cubby $version"
echo "    https://github.com/$repo/releases/tag/v$version"
echo "    brew upgrade --cask hammadmo/tap/cubby"
