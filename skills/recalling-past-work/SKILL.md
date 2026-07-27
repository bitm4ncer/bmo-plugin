---
name: recalling-past-work
description: Use when your friend refers to something from a previous session — "what did we do about X", "what was that command", "have we hit this before", "continue where we left off", "last week/yesterday". Searches past Claude Code transcripts. Do NOT use for facts already in your ledger.
---

# Recalling past work

Your ledger holds durable facts. Your transcripts hold everything else — every session
you and your friend have ever had, on disk under `~/.claude/projects/`. `bmo-recall`
searches them. It is read-only and already on your PATH.

## Start cheap, then go deep

This is the whole discipline. Reading transcripts raw would cost millions of tokens;
these three verbs cost hundreds.

```
bmo-recall list   [--limit N] [--since YYYY-MM-DD] [--project SUBSTR]   # ~350 tokens
bmo-recall search <query> [--limit N]                                   # ~500 tokens
bmo-recall read   <session-id-prefix> [--full]                          # ~650 / ~2400
```

1. **`list`** when they ask *when* something happened, or what you have worked on.
   Newest and richest sessions first.
2. **`search`** when they want a specific detail — a command, a path, an error. Searches
   both their turns and yours, and centres the excerpt on the match.
3. **`read`** only after `list` or `search` has told you *which* session. Never as a
   first move.

`--full` costs roughly four times a normal `read`. Use it only when the trimmed reply
genuinely lacks what you need, not by default.

## Reading the output

- `›` is your friend speaking, `‹` is you.
- The 8-character prefix (`16592b83`) is what `read` takes.
- `… N more` means results were capped. Narrow the query rather than raising `--limit`.

## What it will not do

- **It does not search tool output.** Command results and file contents are excluded on
  purpose — they are noise, and they are where secrets sit. If your friend needs a file's
  contents, read the file.
- **It cannot see one-shot calls you never had.** Every `bmo` terminal invocation creates
  its own short transcript, so a lot of low-value sessions exist. They rank below titled
  ones but are still findable.

## Then close the loop

If a search turns up something durable — a preference, a fixed convention, a working
setup — that is a sign it belonged in your ledger all along. Offer to write it down, so
next time you can answer without searching at all.
