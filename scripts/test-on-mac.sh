#!/bin/bash
# Runs every automated test on a Mac and writes a summary you can paste to Claude.
#
#   scripts/test-on-mac.sh            # everything; the simulator part takes most of the time
#   scripts/test-on-mac.sh --quick    # without the simulator
#
# Needs Xcode 26 or later, Node 24 or later and XcodeGen. It says what is missing and installs nothing.
# Results: build/mac-tests/<time>/ (git-ignored), with summary.md, screenshots/ and the full logs.
#
# It never uses the live Supabase project or ios/Config.local.xcconfig: the app is built for supabase/local/server.mjs,
# which runs on this Mac with made-up data. It creates its own simulators and deletes them at the end, also after Ctrl-C.
# The test server's throwaway certificate is trusted by those simulators only, never by the Mac.
# Exit code: 0 all passed, 1 something failed or didn't run, 2 a tool is missing, 130 stopped.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IOS="$ROOT/ios"
QUICK=0
case "${1:-}" in
  "") ;;
  --quick) QUICK=1 ;;
  -h|--help) sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) echo "Unknown option: $1 (only --quick)" >&2; exit 2 ;;
esac

# ---------------------------------------------------------------- tools

MISSING=0
missing() { echo "MISSING: $1" >&2; echo "  $2" >&2; MISSING=1; }

# Xcode is installed but the Mac points at the small command line tools: use Xcode for this script only.
if [ -z "${DEVELOPER_DIR:-}" ] && ! xcodebuild -version > /dev/null 2>&1 && [ -d /Applications/Xcode.app/Contents/Developer ]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
XCODE="$(xcodebuild -version 2>/dev/null | tr '\n' ' ' | sed 's/ *$//')"
XCODE_MAJOR="$(printf '%s' "$XCODE" | sed -n 's/^Xcode \([0-9][0-9]*\).*/\1/p')"
if [ -z "$XCODE_MAJOR" ]; then
  missing "Xcode" "Install Xcode 26 or later from the App Store and open it once. Already there? Run: sudo xcodebuild -runFirstLaunch"
elif [ "$XCODE_MAJOR" -lt 26 ]; then
  missing "Xcode 26 or later (this is $XCODE)" "Update Xcode in the App Store."
fi

# The server tests run TypeScript directly in Node; CI uses version 24.
NODE=""
for candidate in "$(command -v node || true)" /opt/homebrew/bin/node /usr/local/bin/node \
                 /opt/homebrew/opt/node@24/bin/node /usr/local/opt/node@24/bin/node; do
  [ -n "$candidate" ] && [ -x "$candidate" ] || continue
  major="$("$candidate" -v 2>/dev/null | sed -n 's/^v\([0-9]*\).*/\1/p')"
  if [ "${major:-0}" -ge 24 ]; then NODE="$candidate"; break; fi
done
if [ -n "$NODE" ]; then
  PATH="$(dirname "$NODE"):$PATH"; export PATH
else
  missing "Node 24 or later" "Run: brew install node"
fi

XCODEGEN="$(command -v xcodegen || echo "$HOME/.local/xcodegen-dl/xcodegen/bin/xcodegen")"
[ "$QUICK" = 1 ] || [ -x "$XCODEGEN" ] || missing "XcodeGen" "Run: brew install xcodegen"
for tool in python3 openssl curl; do
  command -v "$tool" > /dev/null || missing "$tool" "It comes with macOS and Xcode. Run: xcode-select --install"
done
if [ "$MISSING" = 1 ]; then
  echo "Nothing was run. Install what's missing, then run this again. (brew itself: https://brew.sh)" >&2
  exit 2
fi

# ---------------------------------------------------------------- folders, clean-up

OUT="$ROOT/build/mac-tests/$(date +%Y-%m-%d_%H%M%S)"
LOGS="$OUT/logs"
mkdir -p "$LOGS" "$OUT/screenshots"
# Build files stay out of the repo: codesign fails in a folder iCloud syncs, such as the Desktop. Kept, so the next run is faster.
CACHE="$HOME/Library/Developer/Xcode/DerivedData/NutraVision-tests"
mkdir -p "$CACHE"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/nutravision-tests.XXXXXX")"
# The tests save screenshots here, then they're copied: macOS can stop a simulator from writing to the Desktop.
mkdir -p "$TMP/screenshots" "$TMP/tls"
SIM_NAME="NutraVision tests $$"
SIM_LABEL="none"
SIM=""
BACKEND=""
PORT=""
MADE_SIM=0
FINISHED=0
STOPPED=0

say() { echo "$(date +%H:%M:%S)  $*"; }
note() { echo "$*" >> "$LOGS/notes.txt"; say "Note: $*"; }
not_run() { echo "$2" > "$LOGS/$1.notrun"; say "$1: NOT RUN. $2"; }

family() {  # family PID: the process and everything it started
  local child
  echo "$1"
  for child in $(pgrep -P "$1" 2>/dev/null); do family "$child"; done
}

stop() {  # stop PID...: ends these processes and all they started, by force after 5 seconds
  local all="" pid alive
  for pid in "$@"; do all="$all $(family "$pid" | tr '\n' ' ')"; done
  kill -TERM $all 2>/dev/null
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    alive=""
    for pid in $all; do kill -0 "$pid" 2>/dev/null && alive="$alive $pid"; done
    [ -n "$alive" ] || break
    sleep 0.5
  done
  [ -z "$alive" ] || kill -KILL $alive 2>/dev/null
  wait "$@" 2>/dev/null  # keeps bash from printing "Terminated"
  return 0
}

ids_by_name() {
  python3 -c '
import json, sys
for group in json.load(sys.stdin)["devices"].values():
    for d in group:
        if d["name"] == sys.argv[1]: print(d["udid"])' "$1"
}

delete_simulator() {  # by its unique name, so one whose creation was interrupted is found too
  [ "$MADE_SIM" = 1 ] || return 0
  local id ids
  ids="$(xcrun simctl list devices -j 2>/dev/null | ids_by_name "$SIM_NAME")"
  for id in $ids; do
    xcrun simctl shutdown "$id" > /dev/null 2>&1
    xcrun simctl delete "$id" > /dev/null 2>&1 || echo "Couldn't delete the simulator \"$SIM_NAME\". Run: xcrun simctl delete $id"
  done
  SIM=""; MADE_SIM=0
}

clean_up() {
  trap '' INT TERM HUP
  local children
  children="$(pgrep -P $$ 2>/dev/null | tr '\n' ' ')"
  [ -z "$children" ] || stop $children
  delete_simulator
  cp "$TMP/screenshots/"* "$OUT/screenshots/" 2>/dev/null
  rm -rf "$TMP"
}

finish() {
  local code=$?
  trap - EXIT
  clean_up 2>/dev/null
  write_summary; local result=$?
  [ "$STOPPED" = 0 ] || exit 130
  [ "$FINISHED" = 1 ] || { [ "$code" != 0 ] || code=1; exit "$code"; }
  exit "$result"
}

# ---------------------------------------------------------------- summary

write_summary() {
  QUICK="$QUICK" STOPPED="$STOPPED" FINISHED="$FINISHED" XCODE="$XCODE" SIM_LABEL="$SIM_LABEL" \
  MACOS="$(sw_vers -productVersion 2>/dev/null) $(uname -m)" NODE_VERSION="$(node -v)" \
  COMMIT="$(git -C "$ROOT" log -1 --format=%h 2>/dev/null)$([ -z "$(git -C "$ROOT" status --porcelain 2>/dev/null)" ] || echo ' with local changes')" \
  python3 - "$OUT" "$ROOT" <<'PY'
import glob, os, re, sys
import xml.etree.ElementTree as ET

out, root = sys.argv[1:3]
env = os.environ
quick, stopped = env["QUICK"] == "1", env["STOPPED"] == "1"
logs = os.path.join(out, "logs")

def read(name):
    try:
        with open(os.path.join(logs, name), errors="replace") as f: return f.read()
    except OSError: return None

def clean(text, limit=400):
    """One line, without this Mac's user name (the summary gets pasted elsewhere)."""
    text = text.replace(root + "/", "").replace(env["HOME"], "~")
    text = " ".join(re.sub(r"/Users/[^/\s]+", "~", text).split())
    return text if len(text) <= limit else text[:limit] + "..."

CASE = re.compile(r"Test Case '(?:-\[(?:\w+\.)?(\w+) (\w+)\]|(?:\w+\.)?(\w+)\.(\w+))' (started|passed|failed|skipped)")
ERROR = re.compile(r"([^/\s]+:\d+): error: (?:-\[(?:\w+\.)?(\w+) (\w+)\]|(?:\w+\.)?(\w+)\.(\w+)) : (.*)")
SKIP = re.compile(r"[^/\s]+:\d+: (?:-\[(?:\w+\.)?(\w+) (\w+)\]|(?:\w+\.)?(\w+)\.(\w+)) : Test skipped(.*)")
LISTED = re.compile(r"^\s+(?:-\[)?(?:\w+\.)?(\w+)[. ](test\w+)")
ANY_ERROR = re.compile(r"(?:^|\s)(?:fatal )?error: ", re.I)

def pair(groups): return ".".join(g for g in groups if g)

def parse_xctest(text):
    state, errors, listing = {}, {}, False
    for line in text.splitlines():
        m = CASE.search(line)
        if m:
            name, now = pair(m.groups()[:4]), m.group(5)
            if state.get(name) != "failed": state[name] = now  # a failure stays one, whatever a rerun says
        m = ERROR.search(line)
        if m: errors.setdefault(pair(m.groups()[1:5]), []).append(f"{m.group(1)}: {m.group(6)}")
        m = SKIP.search(line)
        if m: errors.setdefault(pair(m.groups()[:4]), []).append("skipped" + m.group(5))
        if line.startswith("Failing tests:"): listing = True
        elif listing:
            m = LISTED.match(line)
            if m: state[f"{m.group(1)}.{m.group(2)}"] = "failed"
            elif line.strip() and not line.startswith(("\t", " ")): listing = False
    for name in errors:
        if state.get(name) not in ("skipped", "failed"): state[name] = "failed"
    for name, now in state.items():
        if now == "started":
            state[name] = "failed"
            errors.setdefault(name, []).append("started but never finished (a crash, or the run stopped)")
    return state, errors

def parse_junit(name):
    state, errors = {}, {}
    try: tree = ET.parse(os.path.join(logs, name))
    except (OSError, ET.ParseError): return state, errors
    for case in tree.iter("testcase"):
        label, n = case.get("name", "?"), 2
        label = clean(label)
        while label in state: label = f"{clean(case.get('name', '?'))} ({n})"; n += 1
        bad = case.find("failure") if case.find("failure") is not None else case.find("error")
        if bad is not None:
            state[label] = "failed"
            errors[label] = [bad.get("message") or (bad.text or "failed").strip()]
        elif case.find("skipped") is not None:
            state[label] = "skipped"
            errors[label] = ["skipped " + (case.find("skipped").get("message") or "")]
        else: state[label] = "passed"
    return state, errors

def ui_tests(screens):
    """Every UI test in the source, so one that silently didn't run shows up."""
    found = []
    for path in glob.glob(os.path.join(root, "ios/NutraVisionUITests/*.swift")):
        cls = None
        for line in open(path, errors="replace"):
            m = re.match(r"\s*(?:\w+ )*class (\w+)\s*:\s*XCTestCase", line)
            if m: cls = m.group(1)
            m = re.match(r"\s*(?:@\w+ )*(?:\w+ )*func (test\w+)\(\)", line)
            if m and cls and cls != "DemoTour" and (cls == "ScreenTourTests") == screens: found.append(f"{cls}.{m.group(1)}")
    return found

suites = [("core", "NutraCore (calculations)"), ("functions", "Server functions"), ("database", "Database rules, local server"),
          ("build", "App build"), ("ui-accounts", "App: accounts, onboarding, relaunch"), ("ui-screens", "App: all screens")]
rows, details, bad = [], [], False
for key, title in suites:
    if quick and key in ("build", "ui-accounts", "ui-screens"):
        rows.append(f"| {title} | left out (--quick) | | | |"); continue
    log, code, reason = read(key + ".log"), read(key + ".exit"), read(key + ".notrun")
    if reason is not None or log is None:
        bad = True
        rows.append(f"| {title} | **NOT RUN** | | | |")
        details.append(f"### {title}\n\n- {clean(reason or 'The run stopped before this.')}"); continue
    state, errors = ({}, {}) if key == "build" else \
        parse_junit(key + ".xml") if key in ("functions", "database") else parse_xctest(log)
    if key.startswith("ui-") and code is not None:
        for name in ui_tests(key == "ui-screens"):
            if name not in state: state[name] = "failed"; errors[name] = ["did not run"]
    count = {s: sum(v == s for v in state.values()) for s in ("passed", "failed", "skipped")}
    general = []
    if code is None: general.append("Stopped before it finished.")
    elif code.strip() != "0" and not count["failed"]: general.append(f"Ended with exit code {code.strip()}.")
    if key != "build" and not state: general.append("No test ran.")
    if general and code is not None:
        lines = list(dict.fromkeys(clean(l) for l in log.splitlines() if ANY_ERROR.search(l)))
        general += lines[:10] or [clean(l) for l in log.splitlines() if l.strip()][-8:]
    ok = not general and not count["failed"] and not count["skipped"]
    bad = bad or not ok
    word = "passed" if ok else "**STOPPED**" if code is None else "**FAILED**"
    rows.append(f"| {title} | {word} | " + (" | | |" if key == "build" else f"{count['passed']} | {count['failed']} | {count['skipped']} |"))
    if not ok:
        part = [f"### {title}", ""] + [f"- {g}" for g in general]
        for name in sorted(n for n, s in state.items() if s != "passed"):
            part.append(f"- **{name}** ({state[name]})")
            part += [f"  - `{clean(e).replace('`', chr(39))}`" for e in errors.get(name, ["no error line in the log"])[:3]]
        part.append(f"- Full log: `{clean(os.path.join(logs, key + '.log'))}`")
        details.append("\n".join(part))

if env["FINISHED"] != "1": bad = True
result = "STOPPED before the end" if stopped else "FAILED" if bad else "PASSED" + (" (quick: without the simulator tests)" if quick else "")
shots = len(glob.glob(os.path.join(out, "screenshots", "*.png")))
text = [f"# NutraVision tests: {result}", "",
        f"- Code: {env['COMMIT'] or 'unknown'}", f"- macOS {env['MACOS']}, {env['XCODE']}, Node {env['NODE_VERSION']}",
        f"- Simulator: {env['SIM_LABEL']}", f"- Screenshots: {shots} in `{clean(os.path.join(out, 'screenshots'))}`", "",
        "| Tests | Result | Passed | Failed | Skipped |", "|---|---|---|---|---|"] + rows
if details: text += ["", "## What went wrong", "", "\n\n".join(details)]
notes = read("notes.txt")
if notes: text += ["", "## Notes", ""] + ["- " + clean(n) for n in notes.splitlines()]
text = "\n".join(text) + "\n"
with open(os.path.join(out, "summary.md"), "w") as f: f.write(text)
print("\n" + text)
print("Saved as " + os.path.join(out, "summary.md"))
sys.exit(1 if bad else 0)
PY
}

trap finish EXIT
trap 'STOPPED=1; echo; say "Stopping and cleaning up..."; exit 130' INT TERM HUP

# ---------------------------------------------------------------- steps

suite() {  # suite NAME COMMAND...: runs it with its output in logs/NAME.log and its exit code in logs/NAME.exit
  local name="$1" code; shift
  "$@" > "$LOGS/$name.log" 2>&1; code=$?
  echo "$code" > "$LOGS/$name.exit"
  if [ "$code" = 0 ]; then say "$name: done"; else say "$name: FAILED"; fi
  return "$code"
}

core_tests() { cd "$IOS/NutraCore" && swift test --scratch-path "$CACHE/NutraCore"; }

node_tests() {  # node_tests NAME FILES...
  local name="$1"; shift
  cd "$ROOT" && node --test --test-reporter=spec --test-reporter-destination=stdout \
    --test-reporter=junit --test-reporter-destination="$LOGS/$name.xml" "$@"
}

in_use() {  # in_use PORT
  python3 -c '
import socket, sys
for family, host in ((socket.AF_INET, "127.0.0.1"), (socket.AF_INET6, "::1")):
    try:
        s = socket.socket(family); s.settimeout(1); s.connect((host, int(sys.argv[1]))); sys.exit(0)
    except OSError: pass
sys.exit(1)' "$1"
}

newest_iphone() {  # from simctl's list of runtimes: device type, runtime and a readable name, tab-separated
  python3 -c '
import json, re, sys
number = lambda text: [int(n) for n in re.findall(r"\d+", text)]
best = []
for r in json.load(sys.stdin)["runtimes"]:
    if not r.get("isAvailable") or ".iOS-" not in r["identifier"] or number(r["version"]) < [17, 2]: continue
    phones = [t for t in r.get("supportedDeviceTypes", []) if re.fullmatch(r"iPhone \d+ Pro", t["name"])]
    if phones:
        t = max(phones, key=lambda t: number(t["name"]))
        best.append((number(r["version"]), t["identifier"], r["identifier"], t["name"] + ", iOS " + r["version"]))
if best: print("\t".join(max(best)[1:]))'
}

create_simulator() {  # a new iPhone Pro on the newest iOS this Mac has; sets SIM and SIM_LABEL
  local pick type runtime label
  pick="$(xcrun simctl list runtimes -j 2>> "$LOGS/simulator.log" | newest_iphone)"
  if [ -z "$pick" ]; then
    echo "Xcode has no iPhone simulator. Run: xcodebuild -downloadPlatform iOS"; return 1
  fi
  IFS=$'\t' read -r type runtime label <<< "$pick"
  MADE_SIM=1
  SIM="$(xcrun simctl create "$SIM_NAME" "$type" "$runtime" 2>> "$LOGS/simulator.log")"
  [ -n "$SIM" ] || { echo "Couldn't create a simulator. See logs/simulator.log."; return 1; }
  SIM_LABEL="$label"
  xcrun simctl boot "$SIM" >> "$LOGS/simulator.log" 2>&1  # it starts up while the app builds
  return 0
}

ready_simulator() {
  xcrun simctl bootstatus "$SIM" -b >> "$LOGS/simulator.log" 2>&1 & wait $! || return 1
  # The tests look for English text and US units, whatever language this Mac uses.
  xcrun simctl spawn "$SIM" defaults write "Apple Global Domain" AppleLanguages -array en-US >> "$LOGS/simulator.log" 2>&1
  xcrun simctl spawn "$SIM" defaults write "Apple Global Domain" AppleLocale -string en_US >> "$LOGS/simulator.log" 2>&1
  xcrun simctl ui "$SIM" appearance light >> "$LOGS/simulator.log" 2>&1
  xcrun simctl status_bar "$SIM" override --time "9:41" --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 \
    >> "$LOGS/simulator.log" 2>&1
  # add-root-cert changes this simulator only, not the Mac's keychain.
  xcrun simctl keychain "$SIM" add-root-cert "$TMP/tls/ca.pem" >> "$LOGS/simulator.log" 2>&1
}

make_certificate() {  # the app only talks HTTPS. Own settings file: the one macOS ships makes no proper authority.
  cd "$TMP/tls" || return 1
  cat > tls.cnf <<'CNF'
[req]
distinguished_name = dn
prompt = no
[dn]
CN = NutraVision local tests
[ca]
basicConstraints = critical,CA:TRUE
keyUsage = critical,keyCertSign,cRLSign
subjectKeyIdentifier = hash
[server]
basicConstraints = CA:FALSE
extendedKeyUsage = serverAuth
subjectAltName = DNS:localhost
CNF
  openssl req -x509 -newkey rsa:2048 -nodes -sha256 -days 2 -config tls.cnf -extensions ca -keyout ca.key -out ca.pem &&
  openssl req -newkey rsa:2048 -nodes -sha256 -config tls.cnf -subj "/CN=localhost" -keyout key.pem -out cert.csr &&
  openssl x509 -req -sha256 -in cert.csr -CA ca.pem -CAkey ca.key -CAcreateserial -days 2 -extfile tls.cnf -extensions server -out cert.pem
}

healthy() { curl -sf -m 5 --noproxy '*' --cacert "$TMP/tls/ca.pem" "https://localhost:$PORT/health" > /dev/null; }

start_backend() {  # start_backend LOG
  local log="$1" before
  in_use "$PORT" && return 1  # someone else's server: never run the tests against it
  (cd "$ROOT" && exec node supabase/local/server.mjs --port "$PORT" --cert "$TMP/tls/cert.pem" --key "$TMP/tls/key.pem") > "$log" 2>&1 &
  BACKEND=$!
  for _ in $(seq 1 60); do
    kill -0 "$BACKEND" 2>/dev/null || return 1
    healthy && break
    sleep 1
  done
  healthy || return 1
  # A new simulator's first HTTPS connection can take over a minute; make it now, before a test depends on it.
  before="$(grep -c "GET /health" "$log")"
  xcrun simctl openurl "$SIM" "https://localhost:$PORT/health" >> "$LOGS/simulator.log" 2>&1
  for _ in $(seq 1 90); do
    if [ "$(grep -c "GET /health" "$log")" -gt "$before" ]; then
      xcrun simctl terminate "$SIM" com.apple.mobilesafari > /dev/null 2>&1
      return 0
    fi
    sleep 1
  done
  xcrun simctl terminate "$SIM" com.apple.mobilesafari > /dev/null 2>&1
  note "The simulator hadn't reached the test server after 90 seconds. If the app tests fail at sign-in, this is why."
}

# These settings win over every xcconfig file, so the user's own project and team play no part.
app_xcodebuild() {
  xcodebuild "$@" -project NutraVision.xcodeproj -scheme NutraVision -destination "id=$SIM" \
    -derivedDataPath "$CACHE/App" CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= \
    NV_BUNDLE_ID=com.nutravision.app SUPABASE_HOST="localhost:$PORT" SUPABASE_ANON_KEY="$ANON_KEY"
}

build_app() { cd "$IOS" && "$XCODEGEN" generate && app_xcodebuild build-for-testing; }

uses_test_server() {  # reads the built app, so a wrong setting can't send the tests to the live project
  python3 - "$CACHE/App/Build/Products/Debug-iphonesimulator/NutraVision.app/Info.plist" "localhost:$PORT" <<'PY'
import plistlib, sys
with open(sys.argv[1], "rb") as f: values = [v for v in plistlib.load(f).values() if isinstance(v, str)]
sys.exit(0 if sys.argv[2] in values and not any("supabase.co" in v for v in values) else 1)
PY
}

ui_xcodebuild() {  # ui_xcodebuild NAME TEST-CHOICE...
  local name="$1"; shift
  cd "$IOS" && TEST_RUNNER_SCREENSHOT_DIR="$TMP/screenshots" TEST_RUNNER_DEMO_BACKEND=1 \
    app_xcodebuild test-without-building -parallel-testing-enabled NO -resultBundlePath "$OUT/$name.xcresult" "$@"
}

ui_group() {  # ui_group NAME TEST-CHOICE...: like CI, each group gets a fresh simulator and fresh data
  local name="$1" run logger problem shown=0 total started=$SECONDS; shift
  if [ -z "$SIM" ]; then
    create_simulator > "$TMP/problem" || { not_run "$name" "$(cat "$TMP/problem")"; return; }
  fi
  say "$name: starting the simulator and the test server"
  ready_simulator || { not_run "$name" "The simulator didn't start. See logs/simulator.log."; delete_simulator; return; }
  if ! start_backend "$LOGS/$name-server.log"; then
    problem="$(tail -n 3 "$LOGS/$name-server.log" 2>/dev/null | tr '\n' ' ')"
    not_run "$name" "The test server didn't start on port $PORT. $problem"
  else
    xcrun simctl spawn "$SIM" log stream --level debug --style compact \
      --predicate 'subsystem == "com.nutravision.app"' > "$LOGS/$name-app.log" 2>&1 &
    logger=$!
    say "$name: running (leave the Mac alone if you can)"
    suite "$name" ui_xcodebuild "$name" "$@" &
    run=$!
    while :; do
      # Each finished test, as it happens.
      total="$(grep -cE "Test Case .*' (passed|failed|skipped)" "$LOGS/$name.log" 2>/dev/null)"
      if [ "${total:-0}" -gt "$shown" ]; then
        grep -E "Test Case .*' (passed|failed|skipped)" "$LOGS/$name.log" | sed -n "$((shown + 1)),${total}p" | sed 's/.*Test Case/          /'
        shown="$total"
      fi
      kill -0 "$run" 2>/dev/null || break
      if [ $((SECONDS - started)) -gt 3600 ]; then
        stop "$run"; echo "timed out" > "$LOGS/$name.exit"
        note "$name was stopped after an hour."
      fi
      sleep 2
    done
    stop "$logger"
  fi
  [ -z "$BACKEND" ] || stop "$BACKEND"
  BACKEND=""
  delete_simulator
}

# ---------------------------------------------------------------- run

say "$XCODE, Node $(node -v). Results go to ${OUT#"$ROOT"/}"
command -v caffeinate > /dev/null && { caffeinate -i & }  # no sleep during the run
suite core core_tests &
CORE=$!

(cd "$ROOT" && npm ci) > "$LOGS/npm.log" 2>&1 & wait $!
NPM=$?
if [ "$NPM" = 0 ]; then
  suite functions node_tests functions "supabase/functions/tests/*.test.ts" &
  FUNCTIONS=$!
  suite database node_tests database "supabase/tests/*.test.mjs" &
  DATABASE=$!
else
  why="npm ci failed: $(grep -v '^ *$' "$LOGS/npm.log" | head -n 3 | tr '\n' ' ')"
  for name in functions database; do not_run "$name" "$why"; done
fi

if [ "$QUICK" = 0 ]; then
  if [ "$NPM" != 0 ]; then
    for name in build ui-accounts ui-screens; do not_run "$name" "The test server needs npm ci, which failed."; done
  elif ! make_certificate > "$LOGS/certificate.log" 2>&1; then
    for name in build ui-accounts ui-screens; do not_run "$name" "Couldn't make the test certificate. See logs/certificate.log."; done
  elif ! create_simulator > "$TMP/problem"; then
    for name in build ui-accounts ui-screens; do not_run "$name" "$(cat "$TMP/problem")"; done
  else
    cd "$ROOT" || exit 1
    if pgrep -x Simulator > /dev/null; then
      note "The Simulator app was open. If typing fails in the app tests, quit it and run this again."
    fi
    PORT=54321
    while in_use "$PORT"; do PORT=$((PORT + 1)); done
    ANON_KEY="$(node supabase/local/server.mjs --print-anon-key)"
    say "build: the first one takes several minutes"
    suite build build_app & wait $!
    BUILT=$?
  fi
fi

# The app tests are sensitive to a busy Mac, so the others finish first.
wait "$CORE"
[ "$NPM" != 0 ] || wait "$FUNCTIONS" "$DATABASE"

if [ -n "${BUILT:-}" ]; then
  if [ "$BUILT" != 0 ]; then
    for name in ui-accounts ui-screens; do not_run "$name" "The app didn't build."; done
  elif ! uses_test_server; then
    for name in ui-accounts ui-screens; do not_run "$name" "The built app doesn't point at the local test server, so the tests were held back."; done
  else
    # Same groups as .github/workflows/ios-simulator.yml: a new test class lands in the first by itself. DemoTour only films a video.
    ui_group ui-accounts -only-testing:NutraVisionUITests -skip-testing:NutraVisionUITests/ScreenTourTests -skip-testing:NutraVisionUITests/DemoTour
    ui_group ui-screens -only-testing:NutraVisionUITests/ScreenTourTests
  fi
fi
FINISHED=1
