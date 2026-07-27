# Session search: BMO recalls past work

**Date:** 2026-07-27
**Status:** approved, ready for planning
**Scope:** the session-search layer only. Follows the soul layer shipped in v0.4.0.

## Problem

BMO has one memory layer: a durable ledger of facts. Everything worth remembering has to
be compressed into it, so the ledger grows and BMO still cannot answer "what did we do
about niri last week?" — even though 55 transcripts sit on disk under `~/.claude/projects/`.

This is Hermes memory layer 3. Layer 1 (durable facts) is the existing ledger; layer 2
(procedural skills) is the bundled skills library; layer 3 keeps the ledger small by
making old work discoverable instead of memorised.

## Goals

Four kinds of recall, all requested:

1. *"When did we do X?"* — browse sessions by topic and date.
2. *"What was that command?"* — find a specific detail buried in a session.
3. *"Have we hit this before?"* — search what Claude said and did, not just prompts.
4. *"Continue where we left off"* — reconstruct a past session readably.

## Non-goals

- No index cache, no database, no embeddings.
- No redaction of secrets (see Privacy).
- No cross-machine sync.
- No writing to transcripts. Read-only, always.

## Corpus, as measured

55 transcripts, 14 MB, across 5 project directories.

| Property | Finding |
|---|---|
| Titled sessions | 15 of 55, and they are exactly the substantive work |
| Untitled | one-shot `-p` calls, including every `bmo` terminal invocation |
| Full parse time | 0.11s for all 14 MB |
| Raw substring scan | 0.06s |

**The `tool_result` trap.** Records of `type: "user"` are mostly *not* the user. In the
largest session, 35 of 38 are `tool_result` blocks — machine output — and only 3 are a
human typing. Real turns come in three shapes:

| `message.content` | Is it a human turn? |
|---|---|
| a plain string | yes |
| a list containing `text` blocks | yes (concatenate the `text` values) |
| a list of only `tool_result` blocks | **no** — tool output |

Corrected, the niri session is 26 real turns, not 113. Any naive turn count or search
reads tool output as conversation. This must be solved once, in one shared extractor.

**Exclusions:** records with `isSidechain: true` (subagent chatter inside a main
transcript) and the `subagents/` directories. Internal plumbing, not recallable work.

## Architecture

A single CLI script at `bin/bmo-recall`. `bin/` is added to the Bash tool's PATH when the
plugin is enabled, so BMO invokes it as a bare command with no new tool permissions, no
MCP server, and no plugin surface beyond the file itself.

Python 3, stdlib only. Live scan on every call — at 0.11s a cache would buy milliseconds
and cost staleness bugs. Still under a second at 10× the corpus.

```
bin/bmo-recall                     the CLI (three verbs, one shared extractor)
skills/recalling-past-work/SKILL.md  when and how BMO uses it
agents/bmo.md                      two lines pointing at the skill
tests/test-bmo-recall.sh           fixture-based, no model
```

### The three verbs

```
bmo-recall list   [--limit N] [--since DATE] [--project DIR]
bmo-recall search <query> [--limit N]
bmo-recall read   <session-id-prefix> [--full]
```

- **`list`** → goal 1. One row per session, newest first: date, real human turn count,
  title, project, and the id prefix `read` needs.
- **`search`** → goals 2 and 3. Full text across human turns *and* assistant text,
  returning sessions with excerpts. Assistant output is where answers live; excluding it
  would gut the feature.
- **`read`** → goal 4. Reconstructs one session: human turns plus a trimmed slice of each
  assistant reply. `--full` lifts the trimming.

### Ranking

Arithmetic, no model call:

```
score = (10 if title else 0) + min(human_turns, 20) + recency_bucket
```

Everything stays findable; substantive sessions surface first. A genuine one-shot
`bmo fix my wifi` remains reachable, while probe runs sink.

## Token efficiency

A first-class constraint, enforced in code rather than left to judgement.

| verb | default | hard cap | ≈ tokens |
|---|---|---|---|
| `list` | 15 rows, one line each | 1.4 KB | ~350 |
| `search` | 8 hits, excerpt ≤ 200 chars | 2 KB | ~500 |
| `read` | trimmed assistant turns | 6 KB | ~1.5k |
| `read --full` | untrimmed | 20 KB | ~5k, plus a warning line |

Rules:

- **Truncation is never silent.** One line: `… N more, narrow with --project or a longer query`.
- **Progressive disclosure is the usage contract.** `list`/`search` first (~400 tokens),
  then `read` exactly one session. A full recall costs ~2k tokens; reading the corpus raw
  would be ~3.5M.
- **Plain compact text, not JSON.** Fewer tokens for something a model reads directly.
- **The teaching lives in a skill, not the contract.** `agents/bmo.md` loads on every BMO
  run including one-shots, so every line there is a permanent per-invocation tax. The
  skill loads only when recall is relevant. The contract gets two lines.

## Error handling

Read-only and never crashes. `bmo-recall` exits 0 for "nothing found"; non-zero only for
genuine misuse (unknown verb, missing required argument).

| Condition | Behaviour |
|---|---|
| `~/.claude/projects` missing | One line, exit 0 |
| Unparseable JSON line | Skip silently. **Transcripts are appended to while sessions run**, so an active file's last line can be a partial write. A parser that dies here fails exactly when recalling recent work. |
| Session prefix matches nothing | One line, plus the 3 nearest by date |
| Session prefix ambiguous | List the candidates, do not guess |
| Query matches nothing | One line suggesting a shorter query |
| Unreadable file (permissions) | Skip that file, continue |

## Privacy

Search surfaces anything ever pasted into a session, including secrets. This adds **no
new exposure**: the files are local, and BMO already has `Read` access to them. What
changes is that they become easy to surface rather than merely present.

No redaction is built. Adding a pattern-based scrubber would give false confidence — it
would miss most real secrets while implying the output is safe. If this matters later,
the honest fix is excluding whole sessions from the corpus, not filtering their text.

## Testing

Fixture-based, no model, runs in about a second. Synthetic JSONL covering every shape
found in the real corpus:

- `content` as a plain string → counted as a human turn
- `content` as `text` blocks → counted, text concatenated
- `content` as `image` + `text` → counted, text extracted
- `content` as `tool_result` only → **never** counted or shown as a human turn
- `isSidechain: true` → excluded
- a truncated final line → skipped, no crash
- an empty file, and a missing project dir → no crash

Plus, for each verb: output respects its cap, and truncation emits the "N more" line.

## Success criteria

- BMO answers "when did we set up niri?" from `list` alone, in one call.
- A detail from a past session is findable by `search` without reading the session.
- `tool_result` content never appears as something the user said.
- A recall costing more than ~2k tokens requires an explicit `--full`.
- `agents/bmo.md` grows by no more than two lines.
