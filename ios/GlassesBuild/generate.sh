#!/bin/bash
# Makes NutraVisionGlasses.xcodeproj: the app's own Info.plist and entitlements plus the two *-extra.plist files here,
# merged into GlassesBuild/generated/ (git-ignored). NutraVision.xcodeproj, the App Store project, isn't touched.
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p GlassesBuild/generated
python3 - <<'EOF'
import plistlib
def merge(base, extra, out):
    with open(base, "rb") as f: merged = plistlib.load(f)
    with open(extra, "rb") as f: more = plistlib.load(f)
    both = sorted(merged.keys() & more.keys())
    if both: raise SystemExit(f"{base} and {extra} both set {', '.join(both)}. Keep each in one of them.")
    merged.update(more)
    with open(out, "wb") as f: plistlib.dump(merged, f, sort_keys=False)
merge("NutraVision/Info.plist", "GlassesBuild/Info-extra.plist", "GlassesBuild/generated/Info.plist")
merge("NutraVision/NutraVision.entitlements", "GlassesBuild/Entitlements-extra.plist",
      "GlassesBuild/generated/NutraVision.entitlements")
EOF
"${XCODEGEN:-xcodegen}" generate --quiet --spec project-glasses.yml
