#!/bin/zsh
# Golden-file test for tools/appcast.swift: rebuilding the 1.2 feed from
# CHANGELOG.md and 1.2's build, signature, and date must give the published
# feed byte for byte (tools/golden/appcast-1.2.xml).
set -euo pipefail
here=${0:A:h:h}
golden="$here/tools/golden/appcast-1.2.xml"
out=$(mktemp)
trap 'rm -f "$out"' EXIT
signature=$(sed -n 's/.*\(sparkle:edSignature="[^"]*" length="[^"]*"\).*/\1/p' "$golden")
swift "$here/tools/appcast.swift" feed --changelog "$here/CHANGELOG.md" --version 1.2 \
  --build 202612080349 --signature "$signature" --repo hammadmo/Cubby \
  --date "Tue, 08 Dec 2026 01:50:35 +0000" --out "$out"
if cmp -s "$out" "$golden"; then
  echo "PASS appcast.swift rebuilds the published 1.2 feed byte for byte"
else
  echo "FAIL appcast.swift differs from the published 1.2 feed:"
  diff "$golden" "$out" | head -20
  exit 1
fi
