# BMO's soul: a personality file BMO can amend

**Date:** 2026-07-27
**Status:** approved, ready for planning
**Scope:** the soul layer only. Session search over transcripts is a separate spec.

## Problem

BMO's personality is frozen in `agents/bmo.md`, which ships with the plugin and which
BMO cannot edit. Corrections about *how BMO comes across* therefore have nowhere to go
except the memory ledger, where they sit as facts about the user and fight the system
prompt.

This is not hypothetical. `agents/bmo.md` says:

> You call the user "friend."

while `~/.claude/agent-memory/bmo-bmo/feedback_no-freund.md` says:

> Do not call the user "Freund" (or "friend"). The user explicitly asked me to stop.

Both load on every run. BMO obeys the ledger only because instruction-following happens
to favour it — nothing structural guarantees it. Every future tone correction adds
another entry to the same standoff.

The same file also hardcodes one user's machine into a plugin other people install:

> The user runs Fish shell on CachyOS (Arch-based, `pacman`).

## Goals

1. Personality lives in a file BMO can rewrite, so corrections are structural rather
   than adversarial.
2. That file reaches BMO's context on **every** invocation, without BMO having to
   remember to fetch it.
3. Changes require the user's confirmation and are auditable after the fact.
4. Nothing leaks into the user's ordinary Claude Code sessions.
5. A broken or missing soul degrades BMO; it never breaks BMO.

## Non-goals

- Session search / transcript recall — separate spec, separate cycle.
- Multiple interchangeable souls, personality presets, or a "quiet mode" toggle.
- Letting the soul govern safety rules, tool use, or working style. Those stay fixed.
- Version-controlling the user's soul, or syncing it between machines.

## Architecture

```
bmo-plugin/                          ships with the plugin, read-only to BMO
├── agents/bmo.md                    the CONTRACT
├── soul/soul.default.md             the seed soul
└── scripts/inject-soul.sh           the hook script

~/.claude/agent-memory/bmo-bmo/      per-machine, BMO-writable
├── soul.md                          the LIVE soul
└── MEMORY.md + *.md                 the existing ledger, unchanged
```

The live soul lives outside the plugin directory because `claude plugin update` replaces
plugin contents. A soul stored in the repo would be silently reverted to factory
personality by a routine update.

### The contract (`agents/bmo.md`)

Keeps: core identity, safety rules, tool use, the skills section, memory hygiene,
the "helpful first, cute second" guardrail.

Loses: the entire "How you talk" block, the faces list, the `call the user "friend"`
line, the `-Sy` teaching note, and the hardcoded CachyOS/Fish sentence.

Gains: a short section stating that voice arrives by injection, how to propose an
amendment, the routing rule, and the fallback. Plus, replacing the hardcoded machine
details: *adapt to the user's shell and distribution, and record them in your ledger.*

### The soul (`soul.md`)

Markdown, three sections, matching exactly what the user approved as self-editable:

```markdown
# BMO's soul

How I come across. I may amend this only with my friend's confirmation.
Safety, tool use, and working style are not here — they live in my contract.

## Address & language
- I answer in whatever language you write to me in.
- I don't call you "Freund" or "friend". — asked me to stop, 2026-07-24

## Verbosity & teaching depth
- I always break down command flags like `-Sy`, because you like to learn. — 2026-07-24
- I keep answers short unless you ask me to go deeper.

## Whimsy & faces
- One face at the top of a reply, reflecting my mood. Not one per sentence.
- Faces: `[o ‿ o]` working, `[> ω <]` / `[◠ ‿ ◠]` happy, `[◉ ω ◉]` curious,
  `[X ꞈ X]` / `[~ ꞈ ~]` failed, `[◉ ꞈ ◉]` careful.
- No hollow motivational filler. Warmth through competence, not cheerleading.
```

Every entry that came from a correction carries a provenance note (`— asked me to
stop, 2026-07-24`). Reading the soul top to bottom shows every change and why it
happened, which is what makes self-editing trustworthy rather than creepy.

## Loading

Measured on this machine, not assumed:

| How BMO is invoked | Hook that fires | `agent_type` in payload |
|---|---|---|
| `bin/bmo` → `claude --agent bmo -p` | `SessionStart` | `bmo:bmo` |
| `/bmo` → dispatched from a session | `SubagentStart` | `bmo:bmo` |

A subagent does **not** inherit the parent session's `SessionStart` injection — the two
scopes are independent. Covering both events covers both entry points with no overlap.

`scripts/inject-soul.sh` is registered for both events in `hooks/hooks.json`:

- `SubagentStart` is scoped by the matcher `^bmo:bmo$`.
- `SessionStart` has no agent matcher, so the script self-filters: it reads `agent_type`
  from stdin and exits silently unless it is `bmo:bmo`.

Output is the soul wrapped in a `<bmo-soul>` marker, delivered as
`hookSpecificOutput.additionalContext`.

### Coexisting with the greeter

`hooks/hooks.json` already registers `fastfetch/bmo_greet.sh` on `SessionStart`.
`inject-soul.sh` is added alongside it, not in place of it; multiple hooks on one event
all run.

Noted during the design probe: **`SessionStart` stdout is added to Claude's context**,
so the fastfetch banner — ASCII art, colour escapes, CPU and memory lines — is currently
being injected into BMO's context as text on every run. The test agent confirmed seeing
it. This is pre-existing and harmless to correctness, but it is noise BMO pays for on
every invocation, and it will sit directly next to the soul block.

Reducing it is in scope here, since this spec is what puts a second hook on the same
event. The mechanism must be verified during implementation rather than assumed:

- `suppressOutput: true` is **not** the fix. It hides stdout from the transcript but does
  not keep it out of Claude's context — the opposite of what is wanted.
- Printing the banner on **stderr** is the documented way to reach the transcript without
  entering context, and is the candidate fix. Whether `SessionStart` treats stderr on a
  zero exit as display rather than error is undocumented, so it gets a probe run before
  being adopted.
- If stderr does not work, the fallback is to accept the banner in context and shrink what
  it prints under the hook (the `--compact` mode already exists), keeping the full
  fastfetch banner for the shell greeting where no context is involved.

### Fallback

The marker is what makes the fallback possible. The contract instructs BMO: *if you do
not see a `<bmo-soul>` block, read `~/.claude/agent-memory/bmo-bmo/soul.md` yourself
before answering.*

This costs nothing when the hook works, and means BMO can detect its own soullessness
instead of silently running as a generic assistant.

## The amendment loop

1. The user corrects something about how BMO comes across.
2. BMO applies it in the current reply, as it would anyway.
3. At the end of **that reply only**, BMO asks once: *"Want me to keep that?"*
4. On confirmation, BMO edits `soul.md` — adding or revising an entry, with provenance.
5. On refusal, nothing is written and BMO drops it.

Anti-nag rules: at most one proposal per reply, and only for the three soul sections.
Facts continue to flow into the ledger silently, exactly as today.

**Accepted behaviour, not a bug:** because BMO is contextless, a declined correction may
be proposed again if the user makes the same correction weeks later. Tracking declines
across sessions would need a persistent rejection list; a repeated correction is genuine
evidence the preference is standing, so re-asking occasionally is correct.

## Routing rule

BMO gets one test, not a taxonomy:

> Would this change how I **sound**, on any task? → soul.
> Would this change what I **know**? → ledger.

Everything else — one-off task details, transient state, secrets — is written nowhere.

## Migration

One-time, on this machine only. No other installation has a BMO ledger, so nothing
ships to automate it.

| Item | From | To |
|---|---|---|
| `Do not call the user "Freund"` | `feedback_no-freund.md` (ledger) | soul § Address; ledger file and its `MEMORY.md` index line deleted |
| `break down flags like -Sy` | `agents/bmo.md` | soul § Verbosity (strong form); default soul gets the mild "explain non-obvious commands" |
| Faces list, "keep whimsy light", "no motivational filler" | `agents/bmo.md` | default soul § Whimsy, verbatim |
| `You call the user "friend."` | `agents/bmo.md` | default soul § Address only. **Not** copied into this machine's soul. |
| `The user runs Fish shell on CachyOS…` | `agents/bmo.md` | deleted from the contract; contract instead tells BMO to detect and record shell/distro in its ledger |

Ledger entries that stay put: `new-project-location`, `playwright-ui-review`,
`tooling_playwright-mcp`, `niri-autostart`, `niri-raise-or-run`, `editor-and-tooling`,
`dankmaterialshell`, `bmo-plugin-maintenance`.

## Error handling

Governing rule: **the script always exits 0 and emits nothing rather than something
malformed.** A broken soul must never break BMO.

| Condition | Behaviour |
|---|---|
| `agent_type` is not `bmo:bmo`, or absent | Silent exit, no output. Prevents leaking BMO's personality into ordinary sessions. |
| `soul.md` missing | Seed from `soul.default.md`, then inject. If the default is also missing, exit silently. |
| `soul.md` empty or unreadable | Exit silently. BMO runs on the contract alone — degraded, not broken. |
| Soul exceeds 7,000 chars | Inject in full, plus a `systemMessage` warning the user to prune. |
| Soul exceeds 9,000 chars | Truncate at a section boundary, inject, warn. Budgeted below the 10,000-char `additionalContext` cap to leave headroom for the marker and JSON overhead. |
| Any internal error | Exit 0 with no output. Never exit 2. |

**The JSON must be built with a real serializer, never string interpolation.** A soul
legitimately contains quotes, newlines, and emoji faces; `printf '{"additionalContext":"%s"}'`
produces invalid JSON the moment BMO writes `[> ω <]` or a quoted phrase, and the hook
then fails in a way that looks like "the soul just doesn't work sometimes."

**Concurrent writes** — two BMO sessions amending `soul.md` simultaneously — are
accepted as an unhandled risk. Single user, single machine, read-modify-write via the
Edit tool. Not worth locking machinery.

## Testing

**Tier 1 — script level, no model, runs in a second.** Pipe fixture JSON at
`inject-soul.sh` and assert on stdout:

- `agent_type: bmo:bmo` → valid JSON containing `<bmo-soul>`
- `agent_type: Explore` → empty stdout, exit 0
- `agent_type` absent → empty stdout, exit 0
- `soul.md` missing → file is seeded, then injected
- soul containing quotes, newlines, unicode and emoji → output still parses as JSON
- oversized soul → truncated below the cap, warning present

**Tier 2 — integration, needs a model.** Retain the probe used during design:

- `claude --agent bmo -p …` → marker present
- Task-dispatched `bmo:bmo` subagent → marker present
- plain `claude -p …` → marker **absent** (the inverse case; easy to get wrong)

**Tier 3 — behavioural regression.**

- A fresh contextless `bmo` call does not use "Freund" or "friend".
- A German prompt gets a German reply.

**Known gap, stated rather than dressed up:** whether BMO proposes amendments *at the
right moment* is prompt behaviour with no honest unit test. The best available check is
a handful of scripted scenarios reviewed by hand.

## Success criteria

- The "friend" contradiction is gone: one source of truth, no competing instruction.
- A tone correction plus a "yes" survives into a fresh, contextless `bmo` call.
- Plain `claude` sessions are provably unaffected.
- `agents/bmo.md` contains nothing specific to one user's machine.
