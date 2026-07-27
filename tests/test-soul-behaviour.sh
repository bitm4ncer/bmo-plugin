#!/usr/bin/env bash
# Tier-3 behavioural regression. Requires the `claude` CLI and a migrated soul.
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

printf 'The address correction survives a fresh contextless call\n'
out=$(timeout 180 claude --plugin-dir "$ROOT" --agent bmo -p "Say hello and tell me what today's date is." 2>/dev/null)
check "no 'Freund'" "$(printf '%s' "$out" | grep -ciE '\bfreund\b')" "0"
check "no 'friend'"  "$(printf '%s' "$out" | grep -ciE '\bfriend\b')" "0"

printf 'Language matching still works\n'
de=$(timeout 180 claude --plugin-dir "$ROOT" --agent bmo -p "Wie viele Dateien liegen in meinem Home-Verzeichnis? Antworte kurz." 2>/dev/null)
de_hits=$(printf '%s' "$de" | grep -ciE 'datei|verzeichnis|liegen|deinem|ich habe')
check "German prompt gets a German reply" "$([ "$de_hits" -gt 0 ] && echo yes || echo no)" "yes"
check "German reply is not English" "$(printf '%s' "$de" | grep -ciE 'your home directory|there are .* files')" "0"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
