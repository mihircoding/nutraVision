#!/bin/bash
# CI only (GitHub's macOS runners): boots the newest iPhone Pro simulator and saves its id as SIM_UDID.
set -euo pipefail

UDID=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
d=json.load(sys.stdin)["devices"]
for rt in sorted(d, reverse=True):
    if "iOS" not in rt: continue
    for dev in d[rt]:
        if dev["name"].startswith("iPhone") and "Pro" in dev["name"] and "Max" not in dev["name"]:
            print(dev["udid"]); sys.exit()
')
echo "Simulator: $UDID"
echo "SIM_UDID=$UDID" >> "$GITHUB_ENV"
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 || true
