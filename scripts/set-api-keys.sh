#!/bin/bash
# Stores the photo-AI keys (Anthropic and/or Gemini) and the USDA key as Supabase Edge Function secrets.
# Photo scanning uses Claude when the Anthropic key works and falls back to Gemini (free tier:
# https://aistudio.google.com/apikey). Keys are typed at hidden prompts,
# so they never land in shell history, the chat or a file in the repo.
#
#   scripts/set-api-keys.sh <project-ref>
#
# Press Enter at a prompt to leave that key unchanged.
set -euo pipefail

REF="${1:?usage: scripts/set-api-keys.sh <project-ref>}"
SUPABASE="$(command -v supabase || echo "$HOME/.local/supabase-cli/supabase")"

read -r -s -p "Anthropic API key (sk-ant-..., Enter to skip): " ANTHROPIC; echo
read -r -s -p "Gemini API key, free from aistudio.google.com/apikey (Enter to skip): " GEMINI; echo
read -r -s -p "USDA FoodData Central key, free from api.data.gov/signup (Enter to skip): " FDC; echo

ENV_FILE="$(mktemp)"
chmod 600 "$ENV_FILE"
trap 'rm -f "$ENV_FILE"' EXIT
# One tiny request (a fraction of a cent) to see whether the key works and its organization has API credit.
# The key goes in a private header file, so it never shows up in the process list.
check_anthropic_key() {
  local hdr out code reason
  hdr="$(mktemp)"; chmod 600 "$hdr"
  printf 'x-api-key: %s\n' "$1" > "$hdr"
  out="$(curl -s -m 30 -w '\n%{http_code}' https://api.anthropic.com/v1/messages -H @"$hdr" \
    -H 'anthropic-version: 2026-10-21' -H 'content-type: application/json' \
    -d '{"model":"claude-haiku-5-5","max_tokens":64,"messages":[{"role":"user","content":"Say ok"}]}')" || true
  rm -f "$hdr"
  code="${out##*$'\n'}"
  # The API's own explanation (never the key), shown whenever the check doesn't pass.
  reason="$(printf '%s' "${out%$'\n'*}" | python3 -c 'import sys, json
try: print(json.load(sys.stdin)["error"]["message"])
except Exception: pass' 2>/dev/null || true)"
  case "$code" in
    200) echo "Anthropic key works and has credit: photo scans will use Claude." ;;
    401) echo "Anthropic rejected this key (invalid or deleted): ${reason:-no details}. Not saved." >&2; return 1 ;;
    *)
      if printf '%s' "$out" | grep -q -i 'credit balance\|billing_error'; then
        echo "WARNING: this key's organization has no API credit, so scans will keep using Gemini." >&2
        echo "  Plan credits go to the one Console organization you linked when you claimed them. At" >&2
        echo "  platform.claude.com, switch to that organization (Settings > Billing shows the credit)," >&2
        echo "  create a key there (Settings > API keys) and run this script again. Saving this key anyway." >&2
      else
        echo "Couldn't check the Anthropic key (HTTP ${code:-no answer}: ${reason:-no details}); saving it anyway." >&2
      fi ;;
  esac
}

if [ -n "$ANTHROPIC" ]; then
  case "$ANTHROPIC" in sk-ant-*) ;; *) echo "That doesn't look like an Anthropic key (sk-ant-...)." >&2; exit 1 ;; esac
  check_anthropic_key "$ANTHROPIC" || exit 1
  echo "ANTHROPIC_API_KEY=$ANTHROPIC" >> "$ENV_FILE"
fi
[ -n "$GEMINI" ] && echo "GEMINI_API_KEY=$GEMINI" >> "$ENV_FILE"
[ -n "$FDC" ] && echo "FDC_API_KEY=$FDC" >> "$ENV_FILE"
[ -s "$ENV_FILE" ] || { echo "Nothing to set."; exit 0; }

# --yes: running this script is the confirmation; the CLI otherwise asks again and defaults to No.
"$SUPABASE" secrets set --env-file "$ENV_FILE" --remote="$REF" --yes
echo "Saved. Secret names on the project:"
"$SUPABASE" secrets list --remote="$REF" -o json | grep -o '"name": *"[A-Z_]*"' | cut -d\" -f4
