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


# --- the pinned topic line ---------------------------------------------------
TOPICED='{"model":{"display_name":"Opus 5"},"session_name":"Radiodock Feedback auswerten",
 "rate_limits":{"five_hour":{"used_percentage":23,"resets_at":9999999999}}}'
line=$(printf '%s' "$TOPICED" | "$CLI" 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g')
check "topic appears on its own row" "$(printf '%s' "$line" | grep -c '^▸ Radiodock Feedback auswerten$')" "1"
check "state stays on the first row"  "$(printf '%s' "$line" | head -1 | grep -c 'Opus 5')" "1"
# grep -c '' counts lines; wc -l counts newlines, and command substitution eats
# the trailing one, so wc would report 1 here for a genuinely two-row output.
check "two rows in total"             "$(printf '%s' "$line" | grep -c '')" "2"

# A missing title must not leave a blank row that looks broken.
NOTOPIC='{"model":{"display_name":"Opus 5"},
 "rate_limits":{"five_hour":{"used_percentage":23,"resets_at":9999999999}}}'
line=$(printf '%s' "$NOTOPIC" | "$CLI" 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g')
check "missing title says so" "$(printf '%s' "$line" | grep -c 'noch kein Thema')" "1"

# Long titles must not wrap the status area.
LONG=$(python3 -c "import json;print(json.dumps({'model':{'display_name':'Opus 5'},'session_name':'x'*250,'rate_limits':{'five_hour':{'used_percentage':5,'resets_at':9999999999}}}))")
line=$(printf '%s' "$LONG" | "$CLI" 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g' | tail -1)
check "long title is truncated" "$([ ${#line} -lt 110 ] && echo yes || echo no)" "yes"
check "truncation is marked"    "$(printf '%s' "$line" | grep -c '…')" "1"


# --- an explicit topic overrides the frozen session title --------------------
export XDG_CACHE_HOME="$TMP/cache"
SID="test-session-1234"
mkdir -p "$XDG_CACHE_HOME/bmo/topics"
printf '{"topic":"Reddit-Feedback auswerten","set_at":1}' > "$XDG_CACHE_HOME/bmo/topics/$SID.json"

WITHBOTH=$(python3 -c "import json;print(json.dumps({'model':{'display_name':'Opus 5'},'session_id':'$SID','session_name':'Alter Titel von ganz frueher','rate_limits':{'five_hour':{'used_percentage':5,'resets_at':9999999999}}}))")
line=$(printf '%s' "$WITHBOTH" | "$CLI" 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g' | tail -1)
check "explicit topic wins over session_name" "$(printf '%s' "$line" | grep -c 'Reddit-Feedback auswerten')" "1"
check "stale session title is not shown"      "$(printf '%s' "$line" | grep -c 'ganz frueher')" "0"

# Another window must keep its own topic.
OTHER=$(python3 -c "import json;print(json.dumps({'model':{'display_name':'Opus 5'},'session_id':'other-session','session_name':'Zweites Fenster','rate_limits':{'five_hour':{'used_percentage':5,'resets_at':9999999999}}}))")
line=$(printf '%s' "$OTHER" | "$CLI" 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g' | tail -1)
check "a different session is unaffected" "$(printf '%s' "$line" | grep -c 'Zweites Fenster')" "1"

# A corrupt topic file must fall back, not break the line.
printf 'kaputt' > "$XDG_CACHE_HOME/bmo/topics/$SID.json"
line=$(printf '%s' "$WITHBOTH" | "$CLI" 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g' | tail -1)
check "corrupt topic file falls back to the title" "$(printf '%s' "$line" | grep -c 'ganz frueher')" "1"
unset XDG_CACHE_HOME

rm -rf "$TMP"
printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
