#!/usr/bin/env bash
# Tier-1 tests for inject-soul.sh. No model required; runs in about a second.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/inject-soul.sh"
PASS=0; FAIL=0

setup() {
  TMP=$(mktemp -d)
  export HOME="$TMP"
  export CLAUDE_PLUGIN_ROOT="$ROOT"
  SOUL="$TMP/.claude/agent-memory/bmo-bmo/soul.md"
}
teardown() { rm -rf "$TMP"; }

check() { # check <name> <unused> <actual> <expected>
  if [ "$3" = "$4" ]; then
    PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else
    FAIL=$((FAIL+1)); printf '  FAIL %s\n       expected: %s\n       actual:   %s\n' "$1" "$4" "$3"
  fi
}

run() { printf '%s' "$1" | bash "$SCRIPT" "${2:-SessionStart}"; }

# --- wrong agent stays silent -------------------------------------------------
setup
out=$(run '{"agent_type":"Explore"}')
check "wrong agent emits nothing" "" "$out" ""
run '{"agent_type":"Explore"}' >/dev/null; check "wrong agent exits 0" "" "$?" "0"
teardown

# --- absent agent_type (a plain claude session) stays silent -------------------
setup
out=$(run '{"source":"startup"}')
check "absent agent_type emits nothing" "" "$out" ""
teardown

# --- right agent seeds and injects --------------------------------------------
setup
out=$(run '{"agent_type":"bmo:bmo"}')
check "seeded soul.md exists" "" "$([ -f "$SOUL" ] && echo yes || echo no)" "yes"
check "output is valid JSON" "" \
  "$(printf '%s' "$out" | python3 -c 'import sys,json; json.load(sys.stdin); print("yes")' 2>/dev/null)" "yes"
check "context carries the marker" "" \
  "$(printf '%s' "$out" | python3 -c 'import sys,json; print("yes" if "<bmo-soul>" in json.load(sys.stdin)["hookSpecificOutput"]["additionalContext"] else "no")' 2>/dev/null)" "yes"
check "hookEventName echoes the argument" "" \
  "$(printf '%s' "$out" | python3 -c 'import sys,json; print(json.load(sys.stdin)["hookSpecificOutput"]["hookEventName"])' 2>/dev/null)" "SessionStart"
teardown

# --- SubagentStart event name is passed through -------------------------------
setup
out=$(run '{"agent_type":"bmo:bmo"}' SubagentStart)
check "SubagentStart event name" "" \
  "$(printf '%s' "$out" | python3 -c 'import sys,json; print(json.load(sys.stdin)["hookSpecificOutput"]["hookEventName"])' 2>/dev/null)" "SubagentStart"
teardown

# --- quotes, newlines, unicode and emoji survive serialisation ----------------
setup
mkdir -p "$(dirname "$SOUL")"
printf '# soul\n\n## Whimsy\n- Faces: [> \xcf\x89 <] and "quoted" text\n- Backslash \\ and \x60ticks\x60\n' > "$SOUL"
out=$(run '{"agent_type":"bmo:bmo"}')
check "awkward characters still parse" "" \
  "$(printf '%s' "$out" | python3 -c 'import sys,json; c=json.load(sys.stdin)["hookSpecificOutput"]["additionalContext"]; print("yes" if "\"quoted\"" in c and "ω" in c else "no")' 2>/dev/null)" "yes"
teardown

# --- empty soul stays silent --------------------------------------------------
setup
mkdir -p "$(dirname "$SOUL")"; : > "$SOUL"
out=$(run '{"agent_type":"bmo:bmo"}')
check "empty soul emits nothing" "" "$out" ""
teardown

# --- malformed stdin stays silent and exits 0 ---------------------------------
setup
out=$(printf 'not json at all' | bash "$SCRIPT" SessionStart); rc=$?
check "malformed stdin emits nothing" "" "$out" ""
check "malformed stdin exits 0" "" "$rc" "0"
teardown

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
