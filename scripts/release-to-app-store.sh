#!/bin/bash
# Builds NutraVision for the App Store, checks the result and saves an .ipa. Uploads only if you ask.
#
#   scripts/release-to-app-store.sh            # check, archive, save the .ipa, stop
#   scripts/release-to-app-store.sh --upload   # the same, then send the build to App Store Connect
#   scripts/release-to-app-store.sh --testflight   # send a build that only your own team can test, never the App Store
#   scripts/release-to-app-store.sh --anyway   # build even if scripts/check-release.sh fails (never uploads)
#
# Needs: Xcode signed in to the Apple ID of your paid developer team (Xcode > Settings > Accounts) and
# ios/Config.local.xcconfig (scripts/configure-ios.sh). --upload also needs the app in App Store Connect.
# Uploading doesn't publish anything: you still choose the build and submit it for review there.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IOS="$ROOT/ios"
UPLOAD="" ANYWAY="" TESTFLIGHT=""
for arg in "$@"; do
  case "$arg" in
    --upload) UPLOAD=1 ;;
    --testflight) UPLOAD=1 TESTFLIGHT=1 ;;
    --anyway) ANYWAY=1 ;;
    *) sed -n '2,11p' "$0"; exit 1 ;;
  esac
done
[ -z "$UPLOAD" ] || [ -z "$ANYWAY" ] || { echo "--anyway can't be used with --upload or --testflight." >&2; exit 1; }

# An Xcode that doesn't know the setting could ignore it, and the build wouldn't be limited to your team.
if [ -n "$TESTFLIGHT" ] && ! xcodebuild -help 2>&1 | grep testFlightInternalTestingOnly > /dev/null; then
  echo "This Xcode can't mark a build as internal testing only. Update Xcode in the App Store." >&2; exit 1
fi

if ! "$ROOT/scripts/check-release.sh" ${TESTFLIGHT:+--testflight}; then
  [ -n "$ANYWAY" ] || { echo "Stopped. To build without fixing these, use --anyway." >&2; exit 1; }
fi

# App Store Connect refuses a build number it has seen, so use the UTC time, e.g. 20270131.905.
# 10# drops the leading zero of 0905, as Apple does.
BUILD="$(date -u +%Y%m%d).$((10#$(date -u +%H%M)))"
TEAM="$(sed -n 's/^DEVELOPMENT_TEAM *= *//p' "$IOS/Config.local.xcconfig" | tail -1 | tr -d '[:space:]')"
# Not in the repo folder: if iCloud syncs it, signing fails. Xcode's Organizer lists archives kept here.
ARCHIVE="$HOME/Library/Developer/Xcode/Archives/$(date +%Y-%m-%d)/NutraVision $BUILD.xcarchive"
DD="$HOME/Library/Developer/Xcode/DerivedData/NutraVision-release"
OUT="$ROOT/build/app-store/$BUILD"  # git-ignored
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$(dirname "$ARCHIVE")" "$OUT"

# ---- archive
echo; echo "Archiving build $BUILD (several minutes)..."
XCODEGEN="$(command -v xcodegen || echo "$HOME/.local/xcodegen-dl/xcodegen/bin/xcodegen")"
cd "$IOS"
"$XCODEGEN" generate --quiet
# Frameworks from a build that had the Meta glasses SDK would still be found by canImport.
rm -rf "$DD"/Build
xcodebuild archive -project NutraVision.xcodeproj -scheme NutraVision -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$DD" -archivePath "$ARCHIVE" \
  CURRENT_PROJECT_VERSION="$BUILD" -allowProvisioningUpdates -quiet

# ---- check what was built
echo; echo "Checking the app"
python3 - "$ARCHIVE/Products/Applications/NutraVision.app" "$BUILD" <<'EOF'
import pathlib, plistlib, sys
app, build = pathlib.Path(sys.argv[1]), sys.argv[2]
problems = []
def check(ok, text):
    print(("PASS  " if ok else "FAIL  ") + text)
    if not ok: problems.append(text)
def plist(path):
    try: return plistlib.loads(path.read_bytes())
    except Exception: return {}

info = plist(app / "Info.plist")
check(info.get("CFBundleVersion") == build, f"Build number {info.get('CFBundleVersion')}")
check("$(" not in str(info) and "YOUR-" not in str(info), "No placeholders in Info.plist")
check(int(str(info.get("DTPlatformVersion", "0")).split(".")[0]) >= 26, f"iOS SDK {info.get('DTPlatformVersion')}")
for key in ("NSCameraUsageDescription", "NSMicrophoneUsageDescription", "NSSpeechRecognitionUsageDescription",
            "NSHealthShareUsageDescription", "NSHealthUpdateUsageDescription"):
    check(bool(info.get(key)), key)
check(info.get("ITSAppUsesNonExemptEncryption") is False, "Export compliance answered")
check("CFBundleIconName" in info.get("CFBundleIcons", {}).get("CFBundlePrimaryIcon", {}) and (app / "Assets.car").exists(), "App icon")
privacy = plist(app / "PrivacyInfo.xcprivacy")
check(bool(privacy.get("NSPrivacyCollectedDataTypes")) and bool(privacy.get("NSPrivacyAccessedAPITypes")), "Privacy manifest")
binary = app / info.get("CFBundleExecutable", "NutraVision")
glasses = [p.name for p in app.rglob("*MWDAT*")] + [k for k in info if "Bluetooth" in k or k in ("MWDAT", "UIBackgroundModes")]
if binary.exists() and b"MWDATCore" in binary.read_bytes(): glasses.append("MWDATCore code")
check(binary.exists() and not glasses, "No Meta glasses SDK or permissions" + (": found " + ", ".join(glasses) if glasses else ""))
sys.exit(1 if problems else 0)
EOF

# ---- sign for the App Store
INTERNAL="${TESTFLIGHT:+true}"  # Apple then refuses to release the build or give it to outside testers
options() {  # options DESTINATION FILE
  cat > "$2" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>app-store-connect</string>
	<key>destination</key><string>$1</string>
	<key>teamID</key><string>$TEAM</string>
	<key>signingStyle</key><string>automatic</string>
	<key>manageAppVersionAndBuildNumber</key><false/>
	<key>uploadSymbols</key><true/>
	<key>testFlightInternalTestingOnly</key><${INTERNAL:-false}/>
</dict>
</plist>
EOF
}
echo; echo "Signing for the App Store..."
options export "$TMP/export.plist"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$TMP/export.plist" \
  -exportPath "$OUT" -allowProvisioningUpdates -quiet
IPA="$OUT/NutraVision.ipa"
unzip -q "$IPA" -d "$TMP/ipa"
APP="$TMP/ipa/Payload/NutraVision.app"
codesign --verify --strict "$APP"
codesign -d --entitlements - --xml "$APP" > "$TMP/entitlements.plist" 2>/dev/null
python3 - "$TMP/entitlements.plist" <<'EOF'
import plistlib, sys
with open(sys.argv[1], "rb") as f: signed = plistlib.load(f)
if signed.get("get-task-allow"): sys.exit("FAIL  Signed for development, not for the App Store")
if not signed.get("com.apple.developer.healthkit"): sys.exit("FAIL  HealthKit is missing from the signature")
print("PASS  Signed for the App Store, with HealthKit")
EOF
echo "Saved $IPA"

# ---- upload
if [ -n "$UPLOAD" ]; then
  echo; echo "Uploading to App Store Connect..."
  options upload "$TMP/upload.plist"
  xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$TMP/upload.plist" \
    -exportPath "$TMP/upload" -allowProvisioningUpdates
  echo "Uploaded build $BUILD. Apple emails you when it's processed; then choose it in App Store Connect${TESTFLIGHT:+ > TestFlight}."
else
  echo
  echo "Nothing was uploaded. When you're ready, either run this again with --upload, or:"
  echo "  open -a Xcode \"$ARCHIVE\""
  echo "then in the Organizer choose Distribute App > App Store Connect > Upload."
fi
