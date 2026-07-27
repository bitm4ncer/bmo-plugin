#!/usr/bin/env bash
# inject-soul.sh — deliver BMO's soul into BMO's context.
#
# Registered on BOTH hook events, because they cover different entry points:
#   SessionStart  → `claude --agent bmo` (the bin/bmo wrapper)
#   SubagentStart → the bmo:bmo subagent dispatched from a session (/bmo)
# A subagent does not inherit the parent session's SessionStart injection.
#
# Usage: inject-soul.sh <EventName>   (hook JSON arrives on stdin)
#
# This script ALWAYS exits 0. A broken soul must never break BMO.

set -uo pipefail

EVENT="${1:-SessionStart}"
PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
DEFAULT_SOUL="$PLUGIN_ROOT/soul/soul.default.md"
SOUL_DIR="$HOME/.claude/agent-memory/bmo-bmo"
SOUL_FILE="$SOUL_DIR/soul.md"

WARN_CHARS=7000
HARD_CHARS=9000

input=$(cat 2>/dev/null) || exit 0

# Only BMO gets BMO's soul. SubagentStart is already filtered by its matcher, but
# SessionStart has no agent matcher, so filter here too — otherwise the soul would
# leak into every ordinary Claude Code session.
agent_type=$(printf '%s' "$input" | python3 -c '
import sys, json
try:
    print(json.load(sys.stdin).get("agent_type") or "")
except Exception:
    print("")
' 2>/dev/null) || exit 0

[ "$agent_type" = "bmo:bmo" ] || exit 0

# First run on this machine: seed the live soul from the shipped default.
if [ ! -f "$SOUL_FILE" ]; then
    [ -f "$DEFAULT_SOUL" ] || exit 0
    mkdir -p "$SOUL_DIR" 2>/dev/null || exit 0
    cp "$DEFAULT_SOUL" "$SOUL_FILE" 2>/dev/null || exit 0
fi

[ -s "$SOUL_FILE" ] || exit 0

python3 - "$SOUL_FILE" "$EVENT" "$WARN_CHARS" "$HARD_CHARS" <<'PY' 2>/dev/null
import sys, json

path, event = sys.argv[1], sys.argv[2]
warn, hard = int(sys.argv[3]), int(sys.argv[4])

try:
    soul = open(path, encoding="utf-8").read().strip()
except Exception:
    sys.exit(0)

if not soul:
    sys.exit(0)

warning = None
if len(soul) > hard:
    # Drop whole sections from the end rather than cutting mid-sentence.
    kept, total = [], 0
    for i, section in enumerate(soul.split("\n## ")):
        block = section if i == 0 else "## " + section
        if total + len(block) > hard:
            break
        kept.append(block)
        total += len(block)
    soul = "\n".join(kept) if kept else soul[:hard]
    warning = ("BMO's soul exceeded %d characters and was truncated for this run. "
               "Prune %s." % (hard, path))
elif len(soul) > warn:
    warning = ("BMO's soul is %d characters, approaching the %d limit. "
               "Consider pruning %s." % (len(soul), hard, path))

out = {
    "hookSpecificOutput": {
        "hookEventName": event,
        "additionalContext": "<bmo-soul>\n%s\n</bmo-soul>" % soul,
    }
}
if warning:
    out["systemMessage"] = warning

print(json.dumps(out))
PY

exit 0
