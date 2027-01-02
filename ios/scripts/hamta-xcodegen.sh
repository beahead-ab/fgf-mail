#!/usr/bin/env bash
# Bygger XcodeGen ur en fast, namngiven revision. Git kontrollerar innehållet mot
# revisionens avtryck, och paketen det bygger på är låsta i dess Package.resolved.
# Skriver sökvägen till programmet. Byt VERSION och REVISION tillsammans.
set -euo pipefail
VERSION=2.49.1
REVISION=9a5e725b6f576216344d5d8f90e3ecab26672501
mapp="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/xcodegen-$REVISION"
if [ ! -d "$mapp/.git" ]; then
  git init -q "$mapp"
  git -C "$mapp" fetch -q --depth 1 https://github.com/yonaskolb/XcodeGen "$REVISION"
  git -C "$mapp" checkout -q "$REVISION"
fi
[ "$(git -C "$mapp" rev-parse HEAD)" = "$REVISION" ] || { echo "Fel revision av XcodeGen" >&2; exit 1; }
cd "$mapp"
swift build -c release --product xcodegen --force-resolved-versions >&2
echo "XcodeGen $VERSION ($REVISION)" >&2
echo "$(swift build -c release --show-bin-path)/xcodegen"
