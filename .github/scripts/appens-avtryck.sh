#!/usr/bin/env bash
# Ett avtryck av allt som appen byggs och provas av i den utcheckade versionen.
# ios.yml sparar det när alla prov har gått igenom, och testflight.yml letar efter det.
set -euo pipefail
files=$(git ls-tree -r HEAD -- ios .github/workflows/ios.yml)
printf '%s\n' "$files" | sha256sum | cut -c1-40
