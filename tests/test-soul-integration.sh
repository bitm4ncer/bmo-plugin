#!/usr/bin/env bash
# Tier-2 integration tests. Requires the `claude` CLI and costs a few model calls.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0; FAIL=0

check() {
  if [ "$2" = "$3" ]; then
    PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else
    FAIL=$((FAIL+1)); printf '  FAIL %s\n       expected: %s\n       actual:   %s\n' "$1" "$3" "$2"
  fi
}

ASK='Answer with exactly one word, YES or NO: does the text "<bmo-soul>" appear anywhere in your context?'

printf 'Entry point 1: claude --agent bmo (the bin/bmo path)\n'
a=$(timeout 180 claude --plugin-dir "$ROOT" --agent bmo -p "$ASK" 2>/dev/null | grep -oiE '\b(YES|NO)\b' | head -1 | tr '[:lower:]' '[:upper:]')
check "soul reaches BMO via --agent" "$a" "YES"

printf 'Entry point 2: dispatched bmo:bmo subagent (the /bmo path)\n'
b=$(timeout 240 claude --plugin-dir "$ROOT" -p "Use the Agent tool with subagent_type 'bmo:bmo' and this exact prompt: '$ASK'. Reply with only the subagent's one-word answer." 2>/dev/null | grep -oiE '\b(YES|NO)\b' | head -1 | tr '[:lower:]' '[:upper:]')
check "soul reaches BMO via dispatch" "$b" "YES"

printf 'Negative case: a plain session must NOT see the soul\n'
c=$(timeout 180 claude --plugin-dir "$ROOT" -p "$ASK" 2>/dev/null | grep -oiE '\b(YES|NO)\b' | head -1 | tr '[:lower:]' '[:upper:]')
check "soul absent from a plain session" "$c" "NO"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
