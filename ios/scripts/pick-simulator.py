#!/usr/bin/env python3
"""Väljer en simulator: `xcrun simctl list devices available -j | pick-simulator.py <namn som mönster>`.

Skriver id:t. Nyaste iOS vinner."""
import json
import re
import sys

best = None
for runtime, devices in json.load(sys.stdin)["devices"].items():
    version = re.search(r"iOS-(\d+)-(\d+)", runtime)
    if not version:
        continue
    for d in devices:
        if d.get("isAvailable") and re.fullmatch(sys.argv[1], d["name"]):
            score = (int(version[1]), int(version[2]), d["name"])
            if best is None or score > best[0]:
                best = (score, d["udid"])
if best is None:
    sys.exit(f"Ingen simulator passar {sys.argv[1]}.")
print(best[0], file=sys.stderr)
print(best[1])
