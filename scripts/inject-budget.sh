#!/usr/bin/env bash
# inject-budget.sh — tell BMO how much of the Claude subscription is left.
#
# Registered on the same two hook events as inject-soul.sh, behind the same
# agent filter. Reads the cache that bin/bmo-usage writes from Claude Code's
# own status line — no credentials, no network.
#
# This rides on EVERY BMO invocation, so it stays small: ~30 tokens normally.
#
# Always exits 0. Emitting nothing is correct when the numbers are unknown;
# emitting a wrong number is not.

set -uo pipefail

EVENT="${1:-SessionStart}"
CACHE="${BMO_USAGE_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/bmo/usage.json}"
QUEUE="$HOME/.claude/agent-memory/bmo-bmo/pending.md"

input=$(cat 2>/dev/null) || exit 0

agent_type=$(printf '%s' "$input" | python3 -c '
import sys, json
try:
    print(json.load(sys.stdin).get("agent_type") or "")
except Exception:
    print("")
' 2>/dev/null) || exit 0

[ "$agent_type" = "bmo:bmo" ] || exit 0
[ -s "$CACHE" ] || exit 0

python3 - "$CACHE" "$QUEUE" "$EVENT" <<'PY' 2>/dev/null
import json, sys, time

cache_path, queue_path, event = sys.argv[1], sys.argv[2], sys.argv[3]

WARN = 70   # sparsam
CRIT = 90   # kritisch

try:
    data = json.load(open(cache_path, encoding="utf-8"))
except Exception:
    sys.exit(0)
if not isinstance(data, dict):
    sys.exit(0)

now = int(time.time())


def window(limit):
    """(percent, seconds_to_reset) for a limit, or None if it isn't usable.

    A cached percentage only describes the window it was captured in. Once
    resets_at has passed that window is gone and the budget is full again, so a
    stale cache reads as 0 rather than as a number that is simply wrong.
    """
    if not isinstance(limit, dict):
        return None
    pct = limit.get("used_percentage")
    if not isinstance(pct, (int, float)):
        return None
    resets_at = limit.get("resets_at") or 0
    if resets_at and now >= resets_at:
        return 0, 0
    return int(pct), max(0, int(resets_at) - now) if resets_at else 0


five = window((data.get("rate_limits") or data).get("five_hour"))
week = window((data.get("rate_limits") or data).get("seven_day"))

if five is None:
    sys.exit(0)   # an API-key account never gets rate_limits; the feature just doesn't apply

pct, remaining = five


def countdown(seconds):
    if seconds <= 0:
        return "gerade zurückgesetzt"
    hours, minutes = divmod(seconds // 60, 60)
    if hours >= 24:
        return f"{hours // 24}d {hours % 24}h"
    if hours:
        return f"{hours}h {minutes}m"
    return f"{max(1, minutes)}m"


line = f"5h: {pct}% verbraucht, Reset in {countdown(remaining)}"
if week is not None:
    line += f" · 7d: {week[0]}%"

parts = [line]

if pct >= CRIT:
    parts.append(
        "MODUS kritisch: Das Kontingent ist fast aufgebraucht. Bringe Angefangenes zu "
        "einem sauberen Zwischenstand oder schreibe es in ~/.claude/agent-memory/bmo-bmo/"
        "pending.md — mit genug Notizen, dass du kalt wieder einsteigen kannst. Fange "
        "nichts Neues an. Sag deinem Freund offen, dass das Fenster gleich zu ist. "
        "Wenn Arbeit offen bleibt, stell dir den Wecker: `bmo-resume schedule`. Du wachst "
        "beim Reset auf und arbeitest weiter — anlegen, ändern, ausführen, committen sind "
        "dann erlaubt, pushen und löschen nicht."
    )
elif pct >= WARN:
    parts.append(
        "MODUS sparsam: Nimm das billigste Werkzeug, das reicht. Lass optionale "
        "Absicherung weg. Fang nichts an, das erkennbar nicht mehr ins Fenster passt — "
        "schreib es lieber nach ~/.claude/agent-memory/bmo-bmo/pending.md."
    )

# The queue costs nothing on a normal run: mentioned only when it has content.
#
# Deliberately no count. A deferred task is free-form notes — findings, tables,
# a resume plan — so counting bullets counts detail lines, not tasks. Measured:
# one deferred task with four finding bullets reported as "4 Aufgaben". Signal
# that something is waiting; let BMO read the file for what and how many.
try:
    with open(queue_path, encoding="utf-8") as handle:
        has_content = any(
            line.strip() and not line.lstrip().startswith("#")
            for line in handle
        )
    if has_content:
        parts.append(
            "In ~/.claude/agent-memory/bmo-bmo/pending.md liegt aufgeschobene Arbeit — "
            "lies sie, wenn Budget und Auftrag es zulassen."
        )
except OSError:
    pass

print(json.dumps({
    "hookSpecificOutput": {
        "hookEventName": event,
        "additionalContext": "<bmo-budget>\n" + "\n".join(parts) + "\n</bmo-budget>",
    }
}))
PY

exit 0
