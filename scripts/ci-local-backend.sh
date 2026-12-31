#!/bin/bash
# CI only: runs supabase/local/server.mjs (real migrations, security rules, demo data and function handlers)
# over HTTPS and points the app at it, so signed-in tests need no secrets and never touch the live project.
# Needs SIM_UDID (scripts/ci-boot-simulator.sh) and a screenshots/ folder for its log.
set -euo pipefail
cd "$(dirname "$0")/.."

npm ci
DIR="$RUNNER_TEMP/tls"; mkdir -p "$DIR" screenshots
# The app only talks HTTPS: make a throwaway certificate authority the simulator trusts.
openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj "/CN=NutraVision CI" -keyout "$DIR/ca.key" -out "$DIR/ca.pem"
openssl req -newkey rsa:2048 -nodes -subj "/CN=localhost" -keyout "$DIR/key.pem" -out "$DIR/cert.csr"
printf 'subjectAltName=DNS:localhost\nextendedKeyUsage=serverAuth\nbasicConstraints=CA:FALSE\n' > "$DIR/ext.cnf"
openssl x509 -req -in "$DIR/cert.csr" -CA "$DIR/ca.pem" -CAkey "$DIR/ca.key" -CAcreateserial -days 30 -extfile "$DIR/ext.cnf" -out "$DIR/cert.pem"
xcrun simctl keychain "$SIM_UDID" add-root-cert "$DIR/ca.pem"
nohup node supabase/local/server.mjs --port 54321 --cert "$DIR/cert.pem" --key "$DIR/key.pem" > screenshots/backend.log 2>&1 &
for _ in $(seq 1 30); do curl -sf --cacert "$DIR/ca.pem" https://localhost:54321/health && break; sleep 1; done
curl -sf --cacert "$DIR/ca.pem" https://localhost:54321/health || { cat screenshots/backend.log; exit 1; }
# The simulator's first HTTPS connection can stall for over a minute; make it here, before a test depends on it.
before=$(grep -c "GET /health" screenshots/backend.log || true)
xcrun simctl openurl "$SIM_UDID" https://localhost:54321/health || true
for _ in $(seq 1 90); do
  [ "$(grep -c "GET /health" screenshots/backend.log || true)" -gt "$before" ] && { warm=1; break; }
  sleep 1
done
[ "${warm:-0}" = 1 ] && echo "The simulator reached the backend." || echo "::warning::The simulator hasn't reached the backend after 90s."
xcrun simctl terminate "$SIM_UDID" com.apple.mobilesafari || true

scripts/configure-ios.sh --supabase-url https://localhost:54321 --anon-key "$(node supabase/local/server.mjs --print-anon-key)"
