#!/usr/bin/env python3
"""guard-unattended.py — the boundary for BMO working while nobody is watching.

A PreToolUse hook, armed only when BMO_UNATTENDED=1 (set by bin/bmo-resume).
In an ordinary interactive session it does nothing at all.

The rule the user drew: BMO may work freely — create, edit, run, commit — but
may not push, publish, or delete. Both blocked halves are the same category seen
from two sides: ACTIONS THAT CANNOT BE TAKEN BACK. What is left either adds
something new or is recoverable from git.

This is a hook and not an instruction on purpose. An instruction is something a
model follows; a hook is something it cannot get around.

Always exits 0. A crash must never become an accidental allow, so the failure
path emits an explicit deny.
"""

import json
import os
import re
import sys

# (pattern, what) — matched against the whole command string, because a blocked
# verb hides just as easily in `cd x && rm -rf y` as at the start of the line.
OUTWARD = [
    (r"\bgit\s+push\b", "pushing"),
    (r"\bgh\s+(pr|issue|release|repo|gist)\s+(create|merge|edit|delete)\b", "publishing via gh"),
    (r"\b(npm|yarn|pnpm)\s+publish\b", "publishing a package"),
    (r"\bcargo\s+publish\b", "publishing a crate"),
    (r"\btwine\s+upload\b", "uploading to PyPI"),
    (r"\bdocker\s+(push|login)\b", "pushing an image"),
    (r"\b(scp|sftp|ssh)\s", "reaching another machine"),
    (r"\brsync\b[^|;]*\s\S+:", "syncing to a remote"),
    (r"\b(kubectl|terraform|ansible-playbook)\s+(apply|destroy)\b", "deploying"),
    (r"\bcurl\b[^|;]*(-X\s*(POST|PUT|PATCH|DELETE)|--upload-file|\s-T\s)", "sending data outward"),
]

DESTRUCTIVE = [
    (r"\brm\s", "deleting files"),
    (r"\brmdir\s", "removing a directory"),
    (r"\b(shred|unlink)\s", "destroying files"),
    (r"\btruncate\s", "truncating a file"),
    (r"\bgit\s+clean\b", "discarding untracked work"),
    (r"\bgit\s+reset\s+--hard\b", "discarding committed work"),
    (r"\bgit\s+checkout\s+--\s", "discarding local changes"),
    (r"\bgit\s+branch\s+-D\b", "force-deleting a branch"),
    (r"\bgit\s+stash\s+(drop|clear)\b", "dropping stashed work"),
    (r"\bdd\s[^|;]*\bof=", "writing over a device"),
    (r"\bmkfs", "formatting"),
    (r"\bdrop\s+(table|database)\b", "dropping data"),
]

OUTWARD_REASON = (
    "Refused: {what} is not allowed while working unattended. Your friend asked that "
    "nothing be pushed or published without them. Do the local part, commit it, and note "
    "what needs sending — they will do that themselves."
)

DESTRUCTIVE_REASON = (
    "Refused: {what} is not allowed while working unattended. Your friend asked that you "
    "never delete on your own. Leave the old thing in place and write alongside it, or "
    "note in pending.md what should be removed and why."
)


def deny(reason):
    print(json.dumps({
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "deny",
            "permissionDecisionReason": reason,
        }
    }))
    sys.exit(0)


def main():
    # Not an unattended run: stay silent, let normal permissions apply.
    if os.environ.get("BMO_UNATTENDED") != "1":
        return 0

    try:
        payload = json.load(sys.stdin)
        if not isinstance(payload, dict):
            raise ValueError
    except Exception:
        deny(
            "Unattended guard could not read this call, so it was refused. "
            "Nothing was run."
        )
        return 0

    if payload.get("tool_name") != "Bash":
        # Read, Write, Edit, Glob, Grep and the rest are additive or reversible.
        # Overwriting a file's contents is deliberately not blocked: BMO commits
        # as it goes, so that stays recoverable — a deletion does not.
        return 0

    command = (payload.get("tool_input") or {}).get("command") or ""
    flat = " ".join(command.split())

    for pattern, what in OUTWARD:
        if re.search(pattern, flat, re.I):
            deny(OUTWARD_REASON.format(what=what))
    for pattern, what in DESTRUCTIVE:
        if re.search(pattern, flat, re.I):
            deny(DESTRUCTIVE_REASON.format(what=what))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except BrokenPipeError:
        sys.exit(0)
    except Exception:
        deny("Unattended guard failed while evaluating this call, so it was refused.")
