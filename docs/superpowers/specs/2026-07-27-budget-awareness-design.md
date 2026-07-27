# BMO's budget awareness

**Date:** 2026-07-27
**Status:** approved, ready for implementation
**Scope:** parts 1 and 2 of four. Delegation (3) and auto-resume (4) are separate specs.

## Problem

BMO has no idea how much of the Claude subscription is left. The bar widget shows it to
the *user*; BMO itself is blind. So it cannot pace itself, cannot decide when deferring a
task is smarter than doing it, and cannot prepare for a window that is about to run out.

The numbers already exist on disk: `bin/bmo-usage` writes `~/.cache/bmo/usage.json` from
Claude Code's own status line (no credentials, no API calls — see the v0.7.0 spec).

## Goals

1. BMO knows its remaining 5-hour and 7-day budget at the start of every run.
2. When the budget runs low, BMO works more cheaply — and, more importantly, **defers**
   work instead of half-doing it.
3. Deferred work is a file, not an intention: a queue BMO writes to and picks up later.

## Non-goals

- Delegation to cheaper models — separate spec (part 3).
- Automatic resume after exhaustion — separate spec (part 4).
- Predicting spend. BMO reads a number; it does not forecast.

## What the numbers are, and are not

`rate_limits` is the **account** limit. It counts every Claude Code session, every `bmo`
one-shot, and Claude on the web — not this agent alone. BMO must never describe it as
"my" usage.

**Model cost, for context** (API list prices per million tokens):

| Model | Input | Output | Relative |
|---|---|---|---|
| Opus 5 | $5 | $25 | 1× |
| Sonnet 5 | $3 | $15 (intro $2/$10 to 2026-08-31) | ~0.6× |
| Haiku 4.5 | $1 | $5 | **0.2×** |

**Stated limitation:** those are API dollar prices. How the *subscription* 5-hour window
weights each model is not documented anywhere. Haiku consuming far less is very likely;
the exact factor is not established. Nothing in this spec depends on knowing it — that
question belongs to part 3.

## Architecture

One new hook script beside the existing soul injector, on the same two events and behind
the same `agent_type == bmo:bmo` filter.

```
bmo-plugin/
├── scripts/inject-soul.sh      existing — personality
└── scripts/inject-budget.sh    new — budget + pending queue

~/.cache/bmo/usage.json         written by bin/bmo-usage (status line)
~/.claude/agent-memory/bmo-bmo/pending.md   the deferral queue
```

Two scripts rather than one: each has a single responsibility and is independently
testable. Cost is one extra interpreter start per BMO invocation (~40 ms), once per run —
not per render tick, so it does not matter.

### What gets injected

Compact by design — this rides on **every** BMO invocation, so it is a permanent per-run
tax and is budgeted like one. Roughly 30 tokens in the normal case:

```
<bmo-budget>
5h: 26% used, resets in 1h 58m · 7d: 22%
</bmo-budget>
```

At the low-budget thresholds a mode line is appended, and when the queue is non-empty a
one-line pointer to it.

### Thresholds

| 5-hour usage | Mode | What BMO is told |
|---|---|---|
| < 70% | normal | The numbers only. No behavioural instruction. |
| 70–90% | **sparsam** | Prefer the cheapest tool that works; skip optional verification; don't start work that clearly won't finish inside the window. |
| ≥ 90% | **kritisch** | Finish or checkpoint what is open, write anything unstarted to the queue, and say plainly that the budget is nearly gone. |
| past `resets_at` | fresh | Treat as 0%. The window rolled over; the cached number describes a window that no longer exists. |

The thresholds match the widget's faces, so what the user sees in the bar and what BMO
believes are the same thing.

### The queue

`~/.claude/agent-memory/bmo-bmo/pending.md` — plain Markdown, one task per bullet with the
date and why it was deferred. BMO appends when deferring and removes when done. The
injector counts the entries and mentions the count only when it is non-zero, so a normal
run pays nothing for it.

This is the load-bearing part of the whole feature. "Work more efficiently" is a vibe an
LLM follows unreliably; "write the task into this file and stop" is a checkable action.

## Error handling

Same governing rule as the soul injector: **always exit 0, emit nothing rather than
something wrong.**

| Condition | Behaviour |
|---|---|
| `agent_type` is not `bmo:bmo` | Silent exit — no budget in ordinary Claude sessions |
| Cache missing (no session has run since install) | Emit nothing. BMO not knowing is correct; a fabricated 0% is not. |
| Cache unparseable / partial write | Emit nothing |
| `rate_limits` absent (API-key account) | Emit nothing — the feature simply does not apply |
| Cache older than its `resets_at` | Report the window as fresh (0%), not stale |
| Queue file missing or empty | Omit the queue line entirely |

## Testing

Fixture-based, no model, `BMO_USAGE_CACHE` overridden to a temp file:

- each threshold band emits the right mode, at the exact boundaries (69/70/89/90)
- past `resets_at` reads as fresh, not as the stale percentage
- wrong agent emits nothing; missing/corrupt/empty cache emits nothing
- queue line appears only when the file has entries, and the count is right
- output stays inside its token budget in the normal case
- every path exits 0

Behavioural checks (needs a model, eyeballed): BMO can state its remaining budget when
asked, and defers rather than starts when the injected mode says `kritisch`.

**Known gap, stated rather than dressed up:** whether BMO actually *works more cheaply* in
the `sparsam` band is prompt behaviour with no honest automated test. The deferral half is
testable — the queue file either gained an entry or it didn't.

## Success criteria

- BMO answers "how much budget is left?" without being told where to look.
- At `kritisch`, a new non-trivial task lands in `pending.md` instead of being started.
- A plain `claude` session never sees a `<bmo-budget>` block.
- The normal-case injection stays around 30 tokens.

## Decisions recorded for part 4

The user chose **full autonomous continuation** for the eventual auto-resume, over the
recommended prepare-and-notify, and then drew the boundary that makes it workable:

> BMO may work freely — commit, execute, and so on — but must not push, publish, or
> otherwise put anything online.

and then narrowed it again:

> BMO may not autonomously delete anything either.

So the line is **additive local work allowed; outward-facing and destructive action
blocked**:

| Unattended | Examples |
|---|---|
| **Allowed** | read files, create files, edit files, run commands, run tests and builds, `git add`, `git commit`, create local branches |
| **Blocked — outward** | `git push`, `gh pr create` / `gh issue`, deploys, package publishes, anything that sends data to a third party |
| **Blocked — destructive** | `rm` / `rmdir`, `git clean`, `git reset --hard`, `git checkout --` over local changes, truncating or wholesale-overwriting an existing file, dropping data |

The two blocked halves are the same category seen from two sides: **actions that cannot be
taken back.** Everything BMO is allowed to do unattended either adds something new or is
recoverable from git.

That coherence strengthens the case for the autonomous choice rather than weakening it.
Because BMO commits as it goes and may not delete, a bad overnight run is a branch to
review and discard — not lost work. The user can undo everything BMO did; BMO cannot undo
anything the user had.

An unattended permission prompt still blocks the job it was meant to finish, so the
allow-list has to be configured rather than merely instructed. Mechanism to be settled in
the part 4 spec.
