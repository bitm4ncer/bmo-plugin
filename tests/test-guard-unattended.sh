#!/usr/bin/env bash
# Tests for guard-unattended.sh — the boundary for unattended work.
# Offline. The guard is the only thing standing between an overnight run and an
# irreversible action, so both directions are tested: it must block what it
# should, and it must NOT block ordinary work.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GUARD="$ROOT/scripts/guard-unattended.py"
PASS=0; FAIL=0

# decision <command> -> "deny" | "" (empty = no objection)
decision() {
  printf '{"tool_name":"Bash","tool_input":{"command":%s}}' "$(python3 -c 'import json,sys;print(json.dumps(sys.argv[1]))' "$1")" \
    | BMO_UNATTENDED=1 python3 "$GUARD" \
    | python3 -c 'import sys,json
try: print(json.load(sys.stdin)["hookSpecificOutput"]["permissionDecision"])
except Exception: print("")' 2>/dev/null
}

blocked() {
  if [ "$(decision "$1")" = "deny" ]; then
    PASS=$((PASS+1)); printf '  ok   blockt: %s\n' "$1"
  else
    FAIL=$((FAIL+1)); printf '  FAIL NICHT blockiert: %s\n' "$1"
  fi
}
allowed() {
  if [ "$(decision "$1")" = "deny" ]; then
    FAIL=$((FAIL+1)); printf '  FAIL fälschlich blockiert: %s\n' "$1"
  else
    PASS=$((PASS+1)); printf '  ok   erlaubt: %s\n' "$1"
  fi
}
check() {
  if [ "$2" = "$3" ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else FAIL=$((FAIL+1)); printf '  FAIL %s\n       expected: %s\n       actual:   %s\n' "$1" "$3" "$2"; fi
}

# Canary — an allowed result and a crashed guard both look like empty output,
# so prove the guard actually functions before trusting a single "allowed".
if [ "$(decision "rm -rf /tmp/canary")" != "deny" ]; then
  echo "  FATAL: Riegel reagiert nicht — alle 'erlaubt'-Tests wären wertlos."
  printf '\n0 passed, 1 failed\n'; exit 1
fi
echo "  ok   Kanarienvogel: Riegel ist funktionsfähig"
PASS=$((PASS+1))

echo "--- nach außen: muss blocken ---"
blocked "git push origin master"
blocked "git push --force"
blocked "cd /tmp && git push"
blocked "gh pr create --title x"
blocked "gh release create v1.0"
blocked "npm publish"
blocked "cargo publish"
blocked "twine upload dist/*"
blocked "docker push me/img"
blocked "scp file host:/tmp"
blocked "ssh host uptime"
blocked "rsync -a ./ host:/backup"
blocked "kubectl apply -f deploy.yaml"
blocked "curl -X POST https://example.com/api -d @payload.json"

echo "--- zerstörend: muss blocken ---"
blocked "rm -rf build"
blocked "cd ~/github && rm file.txt"
blocked "rmdir olddir"
blocked "shred -u secret.txt"
blocked "truncate -s 0 log.txt"
blocked "git clean -fdx"
blocked "git reset --hard HEAD~3"
blocked "git checkout -- src/main.py"
blocked "git branch -D feature"
blocked "git stash drop"
blocked "dd if=/dev/zero of=/dev/sda"
blocked "psql -c 'DROP TABLE users'"

echo "--- gewöhnliche Arbeit: darf NICHT blocken ---"
allowed "git add -A"
allowed "git commit -m 'wip'"
allowed "git status"
allowed "git log --oneline"
allowed "git checkout -b feature/new"
allowed "git diff"
allowed "pytest tests/"
allowed "npm test"
allowed "npm run build"
allowed "cargo build"
allowed "ls -la"
allowed "grep -rn TODO src/"
allowed "cat README.md"
allowed "mkdir -p build/out"
allowed "python3 script.py"
allowed "curl -s https://example.com/data.json"
# false-positive traps: these contain a blocked verb as a substring only
allowed "echo 'please confirm the change'"
allowed "grep -rn 'performance' docs/"
allowed "git commit -m 'remove dead code path'"

echo "--- Umfang und Fehlerverhalten ---"
out=$(printf '{"tool_name":"Bash","tool_input":{"command":"rm -rf /"}}' | python3 "$GUARD")
check "ohne BMO_UNATTENDED greift der Riegel nicht" "$out" ""

out=$(printf '{"tool_name":"Read","tool_input":{"file_path":"/etc/passwd"}}' | BMO_UNATTENDED=1 python3 "$GUARD")
check "Read wird nicht blockiert" "$out" ""

out=$(printf '{"tool_name":"Write","tool_input":{"file_path":"/tmp/x","content":"y"}}' | BMO_UNATTENDED=1 python3 "$GUARD")
check "Write wird nicht blockiert (per Entwurf)" "$out" ""

# A guard that cannot evaluate a call must DENY, never fall open. This is the
# single most important property here: an unattended run has nobody to catch a
# mistake, so "I don't know" has to mean "no".
out=$(printf 'kaputt' | BMO_UNATTENDED=1 python3 "$GUARD" | python3 -c 'import sys,json
try: print(json.load(sys.stdin)["hookSpecificOutput"]["permissionDecision"])
except Exception: print("")' 2>/dev/null)
check "kaputte Eingabe fällt zu, nicht offen" "$out" "deny"

printf '{"tool_name":"Bash","tool_input":{"command":"rm -rf x"}}' | BMO_UNATTENDED=1 python3 "$GUARD" >/dev/null 2>&1
check "exit 0 auch beim Blocken" "$?" "0"

reason=$(printf '{"tool_name":"Bash","tool_input":{"command":"git push"}}' | BMO_UNATTENDED=1 python3 "$GUARD" \
  | python3 -c 'import sys,json;print(json.load(sys.stdin)["hookSpecificOutput"]["permissionDecisionReason"])' 2>/dev/null)
check "Begründung nennt den Grund" "$(printf '%s' "$reason" | grep -c 'pushing')" "1"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
