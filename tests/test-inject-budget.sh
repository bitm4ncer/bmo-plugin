#!/usr/bin/env bash
# Tests for inject-budget.sh. No model, no network; fixtures only.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/inject-budget.sh"
PASS=0; FAIL=0

check() {
  if [ "$2" = "$3" ]; then
    PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else
    FAIL=$((FAIL+1)); printf '  FAIL %s\n       expected: %s\n       actual:   %s\n' "$1" "$3" "$2"
  fi
}
contains() {
  if printf '%s' "$2" | grep -qF -- "$3"; then
    PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else
    FAIL=$((FAIL+1)); printf '  FAIL %s\n       expected to contain: %s\n       in: %s\n' "$1" "$3" "$2"
  fi
}
lacks() {
  if printf '%s' "$2" | grep -qF -- "$3"; then
    FAIL=$((FAIL+1)); printf '  FAIL %s\n       expected NOT to contain: %s\n' "$1" "$3"
  else
    PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  fi
}

TMP=$(mktemp -d)
export HOME="$TMP"
export BMO_USAGE_CACHE="$TMP/usage.json"
QUEUE="$TMP/.claude/agent-memory/bmo-bmo/pending.md"
mkdir -p "$(dirname "$QUEUE")"

# write_cache <five_hour_pct> <seconds_until_reset> [seven_day_pct]
write_cache() {
  python3 - "$BMO_USAGE_CACHE" "$1" "$2" "${3:-22}" <<'PY'
import json, sys, time
path, pct, offset, week = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
now = int(time.time())
json.dump({
    "five_hour": {"used_percentage": pct, "resets_at": now + offset},
    "seven_day": {"used_percentage": week, "resets_at": now + 400000},
    "captured_at": now,
}, open(path, "w"))
PY
}

run() { printf '%s' "${1:-{\"agent_type\":\"bmo:bmo\"}}" | bash "$SCRIPT" SessionStart; }

# extract the injected context from the hook JSON
ctx() {
  printf '%s' "$1" | python3 -c 'import sys,json
try: print(json.load(sys.stdin)["hookSpecificOutput"]["additionalContext"])
except Exception: print("")' 2>/dev/null
}

# --- the four threshold bands, at their exact boundaries ----------------------
write_cache 26 7080
out=$(ctx "$(run)")
contains "normal band reports the percentage"  "$out" "26%"
contains "normal band reports the countdown"   "$out" "1h 58m"
contains "normal band reports the weekly"      "$out" "22%"
lacks    "normal band gives no mode line"      "$out" "sparsam"
lacks    "normal band gives no mode line"      "$out" "kritisch"

write_cache 69 3600
out=$(ctx "$(run)"); lacks "69% is still normal" "$out" "sparsam"

write_cache 70 3600
out=$(ctx "$(run)"); contains "70% switches to sparsam" "$out" "sparsam"

write_cache 89 3600
out=$(ctx "$(run)"); contains "89% is still sparsam" "$out" "sparsam"
out=$(ctx "$(run)"); lacks   "89% is not yet kritisch" "$out" "kritisch"

write_cache 90 600
out=$(ctx "$(run)"); contains "90% switches to kritisch" "$out" "kritisch"

# --- a rolled-over window reads as fresh, not as the stale number -------------
write_cache 96 -60          # resets_at already passed
out=$(ctx "$(run)")
contains "expired window reports 0%"        "$out" "0%"
lacks    "expired window drops the old 96%" "$out" "96%"
lacks    "expired window is not kritisch"   "$out" "kritisch"

# --- the pending queue --------------------------------------------------------
write_cache 26 7080
out=$(ctx "$(run)")
lacks "no queue line when the file is absent" "$out" "pending.md"

printf '# Pending\n\n- Task one — deferred 2026-07-27\n- Task two — deferred 2026-07-27\n' > "$QUEUE"
out=$(ctx "$(run)")
contains "queue line appears when non-empty" "$out" "pending.md"

# Deliberately NOT a count: a deferred task is free-form notes, so counting
# bullets counts detail lines. Measured in practice: one task with four finding
# bullets was reported as "4 Aufgaben".
printf '# Offen: audit\n\nAuftrag: ...\n\n## Befunde\n- a\n- b\n- c\n- d\n' > "$QUEUE"
out=$(ctx "$(run)")
lacks "one task with four bullets is not called four tasks" "$out" "4 "

printf '# Pending\n\n' > "$QUEUE"
out=$(ctx "$(run)")
lacks "queue line omitted when only a header" "$out" "pending.md"
rm -f "$QUEUE"

# --- scoping and failure modes: emit nothing rather than something wrong ------
write_cache 26 7080
out=$(run '{"agent_type":"Explore"}')
check "wrong agent emits nothing" "$out" ""
out=$(run '{"source":"startup"}')
check "absent agent_type emits nothing" "$out" ""

rm -f "$BMO_USAGE_CACHE"
out=$(run)
check "missing cache emits nothing" "$out" ""

printf 'not json' > "$BMO_USAGE_CACHE"
out=$(run)
check "corrupt cache emits nothing" "$out" ""

printf '{"captured_at":123}' > "$BMO_USAGE_CACHE"
out=$(run)
check "cache without rate_limits emits nothing" "$out" ""

printf '' | bash "$SCRIPT" SessionStart >/dev/null 2>&1
check "empty stdin exits 0" "$?" "0"
printf 'garbage' | bash "$SCRIPT" SessionStart >/dev/null 2>&1
check "malformed stdin exits 0" "$?" "0"
write_cache 26 7080
run >/dev/null 2>&1; check "normal run exits 0" "$?" "0"

# --- token budget: this rides on every invocation -----------------------------
out=$(ctx "$(run)")
check "normal injection stays under 200 bytes" "$([ ${#out} -lt 200 ] && echo yes || echo no)" "yes"

rm -rf "$TMP"
printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
