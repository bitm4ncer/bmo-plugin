#!/usr/bin/env bash
# Fixture-based tests for bmo-recall. No model, no real transcripts; runs in ~1s.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/bmo-recall"
PASS=0; FAIL=0

check() { # check <name> <actual> <expected>
  if [ "$2" = "$3" ]; then
    PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else
    FAIL=$((FAIL+1)); printf '  FAIL %s\n       expected: %s\n       actual:   %s\n' "$1" "$3" "$2"
  fi
}
contains() { # contains <name> <haystack> <needle>
  if printf '%s' "$2" | grep -qF -- "$3"; then
    PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else
    FAIL=$((FAIL+1)); printf '  FAIL %s\n       expected to contain: %s\n' "$1" "$3"
  fi
}
lacks() { # lacks <name> <haystack> <needle>
  if printf '%s' "$2" | grep -qF -- "$3"; then
    FAIL=$((FAIL+1)); printf '  FAIL %s\n       expected NOT to contain: %s\n' "$1" "$3"
  else
    PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  fi
}

# --- build the fixture corpus -------------------------------------------------
TMP=$(mktemp -d)
export BMO_RECALL_ROOT="$TMP/projects"
mkdir -p "$BMO_RECALL_ROOT/-test-project" "$BMO_RECALL_ROOT/-test-project/subagents"

A="$BMO_RECALL_ROOT/-test-project/aaaa1111-0000-0000-0000-000000000000.jsonl"
python3 - "$A" <<'PY'
import json, sys
recs = [
  {"type":"ai-title","aiTitle":"Niri setup test","sessionId":"aaaa1111"},
  {"type":"user","timestamp":"2026-07-24T10:00:00Z","cwd":"/home/t","isSidechain":False,
   "message":{"role":"user","content":"install niri please"}},
  {"type":"assistant","timestamp":"2026-07-24T10:00:05Z","isSidechain":False,
   "message":{"role":"assistant","content":[{"type":"text","text":"I will install it with pacman -S niri"}]}},
  # tool output masquerading as a user record - must never count as a human turn
  {"type":"user","timestamp":"2026-07-24T10:00:06Z","isSidechain":False,
   "message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"t1",
   "content":"SECRETTOOLOUTPUT","is_error":False}]}},
  {"type":"user","timestamp":"2026-07-24T10:01:00Z","isSidechain":False,
   "message":{"role":"user","content":[{"type":"text","text":"and a dark theme"}]}},
  {"type":"user","timestamp":"2026-07-24T10:02:00Z","isSidechain":False,
   "message":{"role":"user","content":[{"type":"text","text":"look at this screenshot"},
   {"type":"image","source":{"type":"base64","data":"AAAA"}}]}},
  # subagent chatter inside a main transcript - excluded
  {"type":"user","timestamp":"2026-07-24T10:03:00Z","isSidechain":True,
   "message":{"role":"user","content":"SIDECHAINCHATTER"}},
]
with open(sys.argv[1], "w") as f:
    for r in recs:
        f.write(json.dumps(r) + "\n")
    f.write('{"type":"user","timesta')   # truncated final line: an active session
PY

B="$BMO_RECALL_ROOT/-test-project/bbbb2222-0000-0000-0000-000000000000.jsonl"
python3 - "$B" <<'PY'
import json, sys
recs=[{"type":"user","timestamp":"2026-07-25T09:00:00Z","cwd":"/home/t","isSidechain":False,
       "message":{"role":"user","content":"quick oneshot about wifi"}}]
open(sys.argv[1],"w").write("\n".join(json.dumps(r) for r in recs)+"\n")
PY

: > "$BMO_RECALL_ROOT/-test-project/cccc3333-0000-0000-0000-000000000000.jsonl"
cp "$B" "$BMO_RECALL_ROOT/-test-project/subagents/agent-dddd4444.jsonl"

# --- list ---------------------------------------------------------------------
out=$("$CLI" list 2>&1)
contains "list shows the titled session"        "$out" "Niri setup test"
contains "list shows the untitled one-shot"     "$out" "bbbb2222"
check    "list counts 3 real human turns"       "$(printf '%s' "$out" | grep -c '  3t')" "1"
lacks    "list excludes subagent transcripts"   "$out" "dddd4444"
lacks    "list does not leak tool output"       "$out" "SECRETTOOLOUTPUT"
lacks    "list does not leak sidechain turns"   "$out" "SIDECHAINCHATTER"
"$CLI" list >/dev/null 2>&1; check "list exits 0" "$?" "0"

# --- the truncated final line must not crash anything -------------------------
check "truncated last line does not crash" "$("$CLI" list >/dev/null 2>&1; echo $?)" "0"

# --- search -------------------------------------------------------------------
out=$("$CLI" search niri 2>&1)
contains "search finds the human turn"          "$out" "install niri please"
contains "search searches assistant text too"   "$out" "pacman -S niri"
# tool_result text is not indexed at all, so searching for it must find nothing.
# (Assert the no-match message rather than absence of the string — the error
# message used to echo the query back, which made `lacks` a false positive.)
out=$("$CLI" search SECRETTOOLOUTPUT 2>&1)
contains "search never indexes tool_result text" "$out" "no matches"
out=$("$CLI" search zzzznotfoundzzzz 2>&1)
contains "search reports no matches"            "$out" "no matches"
"$CLI" search zzzznotfoundzzzz >/dev/null 2>&1; check "empty search exits 0" "$?" "0"

# --- read ---------------------------------------------------------------------
out=$("$CLI" read aaaa1111 2>&1)
contains "read shows human turns"               "$out" "and a dark theme"
contains "read shows assistant text"            "$out" "pacman -S niri"
contains "read shows the title"                 "$out" "Niri setup test"
lacks    "read excludes tool output"            "$out" "SECRETTOOLOUTPUT"
lacks    "read excludes sidechain turns"        "$out" "SIDECHAINCHATTER"
out=$("$CLI" read nosuchsession 2>&1)
contains "unknown prefix is reported"           "$out" "no session"
"$CLI" read nosuchsession >/dev/null 2>&1; check "unknown prefix exits 0" "$?" "0"

# --- caps ---------------------------------------------------------------------
out=$("$CLI" list --limit 1 2>&1)
check "list respects --limit" "$(printf '%s' "$out" | grep -cE '^[0-9]{4}-')" "1"
contains "truncation is announced" "$out" "more"

# --- missing corpus -----------------------------------------------------------
BMO_RECALL_ROOT="$TMP/does-not-exist" "$CLI" list >/dev/null 2>&1
check "missing corpus exits 0" "$?" "0"
out=$(BMO_RECALL_ROOT="$TMP/does-not-exist" "$CLI" list 2>&1)
contains "missing corpus explains itself" "$out" "no transcripts"

# --- misuse is the only non-zero exit ----------------------------------------
"$CLI" bogusverb >/dev/null 2>&1; check "unknown verb exits non-zero" "$([ $? -ne 0 ] && echo yes || echo no)" "yes"

rm -rf "$TMP"
printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
