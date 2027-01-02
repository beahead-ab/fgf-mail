#!/usr/bin/env bash
# Stannar leveransen om miljön "testflight" saknas eller släpper in något annat än main.
# Utan den kontrollen skapar GitHub en oskyddad miljö av sig själv första gången.
set -euo pipefail
repo="${GITHUB_REPOSITORY:?}"
stopp() { echo "::error::$1 Se README, Leverans till TestFlight."; exit 1; }
egna=$(gh api "repos/$repo/environments/testflight" --jq '.deployment_branch_policy.custom_branch_policies // false') || stopp "Miljön testflight saknas."
[ "$egna" = true ] || stopp "Miljön testflight är inte begränsad till main."
grenar=$(gh api "repos/$repo/environments/testflight/deployment-branch-policies" --jq '[.branch_policies[] | "\(.type // "branch"):\(.name)"] | join(" ")') || stopp "Det gick inte att läsa skyddet för miljön testflight."
[ "$grenar" = "branch:main" ] || stopp "Miljön testflight ska bara släppa in main."
echo "Miljön testflight släpper bara in main."
