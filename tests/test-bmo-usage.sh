#!/usr/bin/env bash
# Tests for bmo-usage: the status line that feeds BMO's bar widget.
# Fully offline. Nothing here reads credentials or touches the network,
# because the script itself does neither.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/bmo-usage"
PASS=0; FAIL=0

check() {
  if [ "$2" = "$3" ]; then
    PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else
    FAIL=$((FAIL+1)); printf '  FAIL %s\n       expected: %s\n       actual:   %s\n' "$1" "$3" "$2"
  fi
}

TMP=$(mktemp -d)
export BMO_USAGE_CACHE="$TMP/usage.json"

PAYLOAD='{"model":{"display_name":"Opus 5"},
 "context_window":{"used_percentage":25},
 "rate_limits":{"five_hour":{"used_percentage":23,"resets_at":9999999999},
                "seven_day":{"used_percentage":22,"resets_at":9999999999}}}'

# --- pure functions ------------------------------------------------------------
out=$(python3 - "$CLI" <<'PY'
import importlib.util, importlib.machinery, sys
spec = importlib.util.spec_from_loader(
    "u", importlib.machinery.SourceFileLoader("u", sys.argv[1]))
u = importlib.util.module_from_spec(spec); spec.loader.exec_module(u)

r = []
def t(name, actual, expected):
    r.append(f"{'PASS' if actual == expected else 'FAIL'}|{name}|{actual!r}|{expected!r}")

t("0% is the happy face",      u.face_for(0),   "[> ω <]")
t("49% still happy",           u.face_for(49),  "[> ω <]")
t("50% switches to working",   u.face_for(50),  "[o ‿ o]")
t("70% switches to careful",   u.face_for(70),  "[◉ ꞈ ◉]")
t("90% switches to spent",     u.face_for(90),  "[X ꞈ X]")
t("100% stays spent",          u.face_for(100), "[X ꞈ X]")
t("over 100 does not crash",   u.face_for(140), "[X ꞈ X]")

t("countdown in hours",  u.countdown(1000 + 4*3600 + 12*60, now=1000), "4h 12m")
t("countdown in days",   u.countdown(1000 + 3*86400 + 3600, now=1000), "3d 1h")
t("countdown in minutes",u.countdown(1000 + 300, now=1000),            "5m")
t("elapsed reset says now", u.countdown(500, now=1000),                "now")
t("missing reset is unknown", u.countdown(None),                       "?")

print("\n".join(r))
PY
)
while IFS='|' read -r status name actual expected; do
  [ -z "${status:-}" ] && continue
  if [ "$status" = "PASS" ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "$name"
  elif [ "$status" = "FAIL" ]; then FAIL=$((FAIL+1)); printf '  FAIL %s\n       expected: %s\n       actual:   %s\n' "$name" "$expected" "$actual"
  else FAIL=$((FAIL+1)); printf '  FAIL harness crashed:\n%s\n' "$out"; break; fi
done <<< "$out"

# --- cache writing -------------------------------------------------------------
printf '%s' "$PAYLOAD" | "$CLI" >/dev/null 2>&1
check "cache file is created" "$([ -f "$BMO_USAGE_CACHE" ] && echo yes || echo no)" "yes"
check "five_hour percentage cached" \
  "$(python3 -c "import json;print(json.load(open('$BMO_USAGE_CACHE'))['five_hour']['used_percentage'])" 2>/dev/null)" "23"
check "seven_day percentage cached" \
  "$(python3 -c "import json;print(json.load(open('$BMO_USAGE_CACHE'))['seven_day']['used_percentage'])" 2>/dev/null)" "22"
check "captured_at is stamped" \
  "$(python3 -c "import json;print(json.load(open('$BMO_USAGE_CACHE'))['captured_at']>0)" 2>/dev/null)" "True"
check "no leftover temp file" "$(ls "$TMP" | grep -c 'tmp')" "0"

# --- an API-key account gets no rate_limits: don't clobber a good cache --------
printf '{"model":{"display_name":"Opus 5"}}' | "$CLI" >/dev/null 2>&1
check "cache survives a payload without rate_limits" \
  "$(python3 -c "import json;print(json.load(open('$BMO_USAGE_CACHE'))['five_hour']['used_percentage'])" 2>/dev/null)" "23"

# --- rendering -----------------------------------------------------------------
# Strip ANSI: the line is colourised, so escapes sit between the words.
line=$(printf '%s' "$PAYLOAD" | "$CLI" 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g')
check "status line shows the model"   "$(printf '%s' "$line" | grep -c 'Opus 5')" "1"
check "status line shows context"     "$(printf '%s' "$line" | grep -c 'ctx 25%')" "1"
check "status line shows the face"    "$(printf '%s' "$line" | grep -c '> ω <')" "1"
check "status line shows the percent" "$(printf '%s' "$line" | grep -c '23%')" "1"

# --- robustness: this runs on every render tick --------------------------------
printf 'not json' | "$CLI" >/dev/null 2>&1; check "malformed stdin exits 0" "$?" "0"
printf '' | "$CLI" >/dev/null 2>&1;         check "empty stdin exits 0" "$?" "0"
printf '[]' | "$CLI" >/dev/null 2>&1;       check "non-object json exits 0" "$?" "0"
BMO_USAGE_CACHE=/proc/nope/usage.json sh -c "printf '%s' '$PAYLOAD' | '$CLI' >/dev/null 2>&1"
check "unwritable cache still exits 0" "$?" "0"

rm -rf "$TMP"
printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
