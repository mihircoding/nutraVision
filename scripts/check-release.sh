#!/bin/bash
# Checks what App Store Connect or App Review would refuse, before you build. Changes nothing and prints no keys.
#
#   scripts/check-release.sh
#   scripts/check-release.sh --testflight   # for your own testers: the website and policy may still be unfinished
#
# FAIL: fix it before you submit (exit code 1). WARN: read it and decide.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IOS="$ROOT/ios"
LOCAL="$IOS/Config.local.xcconfig"
SITE_URL="https://mihircoding.github.io/nutraVision"  # as in ios/NutraVision/App/AppLinks.swift
FAILS=0
TESTFLIGHT=""
[ "${1:-}" != --testflight ] || TESTFLIGHT=1

pass() { printf 'PASS  %s\n' "$1"; }
warn() { printf 'WARN  %s\n      %s\n' "$1" "$2"; }
fail() { printf 'FAIL  %s\n      To do: %s\n' "$1" "$2"; FAILS=$((FAILS + 1)); }

setting() {  # setting NAME FILE: the last value of NAME in an xcconfig
  sed -n "s/^$1[[:space:]]*=[[:space:]]*//p" "$2" 2>/dev/null | tail -1 | sed 's/[[:space:]]*$//'
}
status() {  # status URL [curl options]: the HTTP status, 000 if there was no answer
  local url="$1"; shift
  curl -sL -o /dev/null -w '%{http_code}' --max-time 20 "$@" "$url" 2>/dev/null || true
}

echo "Tools"
XCODE="$(xcodebuild -version 2>/dev/null | sed -n 's/^Xcode \([0-9]*\).*/\1/p')"
SDK="$(xcrun --sdk iphoneos --show-sdk-version 2>/dev/null | cut -d. -f1)"
if [ -z "$XCODE" ]; then
  fail "Xcode isn't available" "install Xcode 26 or later, open it once, then run: sudo xcode-select -s /Applications/Xcode.app"
elif [ "$XCODE" -lt 26 ] || [ "${SDK:-0}" -lt 26 ]; then
  fail "Xcode $XCODE with iOS SDK ${SDK:-none}" "install Xcode 26 or later with its iOS platform; App Store Connect refuses older builds"
elif [ "$SDK" -lt 27 ]; then
  pass "Xcode $XCODE, iOS SDK $SDK (from April 2027 Apple requires the iOS 27 SDK)"
else
  pass "Xcode $XCODE, iOS SDK $SDK"
fi
if command -v xcodegen > /dev/null || [ -x "$HOME/.local/xcodegen-dl/xcodegen/bin/xcodegen" ]; then pass "xcodegen"
else fail "xcodegen isn't installed" "brew install xcodegen"; fi

echo; echo "App settings (ios/Config.local.xcconfig)"
TEAM="$(setting DEVELOPMENT_TEAM "$LOCAL")"
BUNDLE="$(setting NV_BUNDLE_ID "$LOCAL")"
HOST="$(setting SUPABASE_HOST "$LOCAL")"
KEY="$(setting SUPABASE_ANON_KEY "$LOCAL")"
if printf '%s' "$TEAM" | grep -qE '^[A-Z0-9]{10}$'; then pass "Team $TEAM"
else fail "No valid signing team" "scripts/configure-ios.sh --team <TEAM_ID> (10 characters, developer.apple.com > Membership)"; fi
case "$BUNDLE" in
  "" | com.you.* | com.yourname.* | com.yourcompany.* | com.example.*)
    fail "Bundle ID is a placeholder (${BUNDLE:-not set})" "scripts/configure-ios.sh --bundle-id com.<yourcompany>.nutravision. It can't change after the first upload" ;;
  *)
    if printf '%s' "$BUNDLE" | grep -qE '^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$'; then pass "Bundle ID $BUNDLE"
    else fail "Bundle ID $BUNDLE isn't valid" "use letters, digits, hyphens and dots only"; fi ;;
esac
HOST_OK=""
if printf '%s' "$HOST" | grep -qE '^[a-z0-9-]+(\.[a-z0-9-]+)+$'; then pass "Supabase host $HOST"; HOST_OK=1
else fail "No Supabase project" "scripts/configure-ios.sh --supabase-url <Project URL>"; fi
# A legacy key is a token that names its role. The service_role key in an app would open the whole database to anyone.
KEY_KIND=$(printf '%s' "$KEY" | python3 -c '
import base64, json, sys
k = sys.stdin.read().strip()
if k.startswith("sb_publishable_"): print("anon")
elif k.startswith("sb_secret_"): print("secret")
elif k.count(".") == 2:
    p = k.split(".")[1]
    try: role = json.loads(base64.urlsafe_b64decode(p + "=" * (-len(p) % 4))).get("role")
    except Exception: role = None
    print("anon" if role == "anon" else "secret" if role else "bad")
else: print("bad")' 2>/dev/null)
case "$KEY_KIND" in
  anon) pass "Supabase key is the public one" ;;
  secret) fail "The Supabase key is a SECRET key" "don't ship it. Set the anon or publishable key with scripts/configure-ios.sh --anon-key, and replace the secret key in Supabase if a build with it left this Mac" ;;
  *) fail "No valid Supabase key" "scripts/configure-ios.sh --anon-key <anon or publishable key>" ;;
esac

echo; echo "Project"
VERSION="$(sed -n 's/^ *MARKETING_VERSION: *"\{0,1\}\([^" ]*\).*/\1/p' "$IOS/project.yml" | head -1)"
if printf '%s' "$VERSION" | grep -qE '^[0-9]+(\.[0-9]+){0,2}$'; then
  pass "Version $VERSION (must match the version in App Store Connect; the release script sets the build number)"
else fail "MARKETING_VERSION '$VERSION' isn't valid" "set it to numbers and dots, such as 1.0, in ios/project.yml"; fi
if grep -qE '^[^#]*MWDAT' "$IOS/project.yml" || grep -qE 'MWDAT<|NSBluetooth|UIBackgroundModes' "$IOS/NutraVision/Info.plist"; then
  fail "Meta glasses settings are back in the project" "version 1 ships without them: undo the steps in docs/GLASSES.md"
else pass "No Meta glasses SDK or permissions"; fi
# The widgets are a second app id, and share a folder with the app through an App Group. Both must follow the bundle id.
if grep -qF 'PRODUCT_BUNDLE_IDENTIFIER: $(NV_BUNDLE_ID).widget' "$IOS/project.yml" &&
   grep -qxF 'NV_APP_GROUP = group.$(NV_BUNDLE_ID)' "$IOS/Config.xcconfig" &&
   grep -qF '$(NV_APP_GROUP)' "$IOS/NutraVision/NutraVision.entitlements" &&
   grep -qF '$(NV_APP_GROUP)' "$IOS/NutraVisionWidget/NutraVisionWidget.entitlements"; then
  pass "Widgets ${BUNDLE:-<bundle ID>}.widget, sharing group.${BUNDLE:-<bundle ID>}"
else fail "The widgets' bundle ID or App Group doesn't follow the app's" "undo the changes to them in ios/project.yml, ios/Config.xcconfig and both .entitlements files"; fi
if [ "$(grep -cE '^ *(MARKETING_VERSION|CURRENT_PROJECT_VERSION):' "$IOS/project.yml")" = 2 ]; then pass "The app and its widgets share one version"
else fail "The version is set more than once in ios/project.yml" "keep only the one at the top: App Store Connect refuses widgets whose version differs from the app's"; fi
# PNG header: width and height (bytes 16-23), then the color type (byte 25): 2 is RGB, 4 and 6 have alpha.
ICON="$IOS/NutraVision/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
ICON_INFO="$(od -An -tu1 -j16 -N10 "$ICON" 2>/dev/null | tr -s ' \n' ' ' | sed 's/^ //;s/ $//')"
if [ "$ICON_INFO" = "0 0 4 0 0 0 4 0 8 2" ]; then pass "App icon is 1024 x 1024 without alpha"
else fail "App icon must be a 1024 x 1024 RGB PNG without alpha" "export it again to ${ICON#"$ROOT"/}"; fi
if [ -n "$(git -C "$ROOT" status --porcelain -- ios 2>/dev/null)" ]; then
  warn "ios/ has changes that aren't committed" "commit them first, so you know what you shipped"
fi

# Only the public App Store release needs the website and policy.
public() { if [ -n "$TESTFLIGHT" ]; then warn "$1" "before the App Store: $2"; else fail "$1" "$2"; fi; }

echo; echo "Website and privacy policy"
TOKENS="$(cd "$ROOT" && grep -rnoE '\[[A-Z][A-Z_]{3,}\]' site docs/app-store/privacy-policy.md)"
if [ -n "$TOKENS" ]; then
  public "Unfinished text:" "fill these in (docs/app-store/submission.md, step 3)"
  printf '%s\n' "$TOKENS" | sed 's/^/        /'
else pass "No unfinished text in site/ or the policy"; fi
for page in privacy support; do
  code="$(status "$SITE_URL/$page.html")"
  if [ "$code" = 200 ]; then pass "$SITE_URL/$page.html loads"
  else public "$SITE_URL/$page.html doesn't load (HTTP $code)" "GitHub repo > Settings > Pages > Source: GitHub Actions, merge to main, then run Actions > Publish website"; fi
done

echo; echo "Backend"
if [ -n "$HOST_OK" ] && [ "$KEY_KIND" = anon ]; then
  ask() {  # ask PATH [curl options]: HTTP status; the key goes through stdin, so it isn't in the process list
    local path="$1"; shift
    printf 'header = "apikey: %s"\n' "$KEY" | status "https://$HOST$path" -K - "$@"
  }
  code="$(ask /auth/v1/settings)"
  case "$code" in
    200)
      pass "Supabase answers and accepts the key"
      # Each answers 404 until its migration has run; for signed-out callers the rest is a refusal, which is right.
      if [ "$(ask '/rest/v1/access_log?select=id&limit=1')" = 404 ]; then
        fail "Migration 0011 hasn't been run" "docs/TEST-ON-MAC.md, step 3: doctors' codes aren't enforced and views aren't recorded until then"
      else pass "Database has the doctor sign-in tables"; fi
      if [ "$(ask /rest/v1/rpc/community_status -X POST -H 'Content-Type: application/json' -d '{}')" = 404 ]; then
        fail "Migration 0012 hasn't been run" "docs/TEST-ON-MAC.md, step 3: the community doesn't work until then"
      else pass "Database has the community"; fi
      for check in "0013 saved_meals favorites and saved meals" "0014 meal_plan_entries the meal planner" "0015 body_measurements fasting, water goals and measurements"; do
        read -r number table what <<< "$check"
        if [ "$(ask "/rest/v1/$table?select=id&limit=1")" = 404 ]; then
          fail "Migration $number hasn't been run" "docs/TEST-ON-MAC.md, step 3: no $what until then"
        else pass "Database has $what"; fi
      done
      if [ "$(ask '/rest/v1/food_logs?select=potassium_mg&limit=1')" = 400 ]; then
        fail "Migration 0010 hasn't been run" "docs/TEST-ON-MAC.md, step 3: potassium and phosphorus aren't saved until then"
      fi
      if [ "$(ask '/rest/v1/profiles?select=goal_settings&limit=1')" = 400 ]; then
        fail "Migration 0016 hasn't been run" "docs/TEST-ON-MAC.md, step 3: no goals by weekday or meal until then"
      fi
      if [ "$(ask '/rest/v1/vital_logs?select=healthkit_uuid&limit=1')" = 400 ]; then
        fail "Migration 0017 hasn't been run" "docs/TEST-ON-MAC.md, step 3: no readings from Apple Health until then"
      fi
      if [ "$(ask '/rest/v1/saved_meals?select=source_url&limit=1')" = 400 ]; then
        fail "Migration 0019 hasn't been run" "docs/TEST-ON-MAC.md, step 3: imported recipes don't keep their link until then"
      fi
      for fn in food-search analyze-food analyze-menu analyze-text; do
        code="$(printf 'header = "Authorization: Bearer %s"\n' "$KEY" | status "https://$HOST/functions/v1/$fn" -K - -X POST -H 'Content-Type: application/json' -d '{}')"
        case "$fn $code" in
          *" 401") pass "$fn is deployed and refuses people who aren't signed in" ;;
          "analyze-food 400" | "analyze-menu 400" | "analyze-text 400") pass "$fn is deployed" ;;  # it refuses an empty photo before it looks at the sign-in
          *" 404") fail "$fn isn't deployed" "npx supabase functions deploy $fn" ;;
          *" 000" | *" 5"*) fail "$fn doesn't work (HTTP $code)" "look at Supabase > Edge Functions > $fn > Logs" ;;
          *) fail "$fn answers people who aren't signed in (HTTP $code), so it's an old version" "npx supabase functions deploy $fn" ;;
        esac
      done ;;
    401 | 403) fail "Supabase refuses the key (HTTP $code)" "copy it again from Supabase > Project Settings > API Keys" ;;
    *) fail "Supabase doesn't answer (HTTP $code)" "open the project in the Supabase dashboard; if it's paused, restore it" ;;
  esac
else
  fail "Not checked" "fix the Supabase settings above, then run this again"
fi

echo
if [ "$FAILS" -gt 0 ]; then echo "$FAILS to fix before you submit."; exit 1; fi
echo "Ready to build: scripts/release-to-app-store.sh${TESTFLIGHT:+ --testflight}"
