---
name: delegating-to-scout
description: Use when a task needs a lot of material read or searched before a small answer emerges — scanning many files, sifting logs, repo-wide questions. Hands the reading to a cheap model. Do NOT use for small tasks or where exact numbers matter; measured, it loses money there.
---

# Delegating to the scout

`bmo:bmo-scout` runs on Haiku 4.5 — a fifth of Opus's price — and is read-only. You send
a question, it reads whatever it needs, and returns findings. The material never touches
your context.

**This is not free, and it is not always cheaper.** The two cases below were measured on
this machine, same task, same day.

## When it wins, and when it loses

| Task | You do it | Scout does it | |
|---|---|---|---|
| Count a word across 16 small files | $0.126 | $0.143 | **14% worse** |
| Read 16 files fully (~34k tokens) and summarise each | $2.512 | $0.624 | **75% better** |

Same agent, same files. The difference is how much material has to pass through the
expensive loop.

**The mechanism:** the agentic loop re-sends your whole context on every turn. Sixteen
file reads in your own loop get multiplied by every subsequent turn — that is how the big
task reached 905,000 input tokens. Delegated, the same reads happen once inside the
scout's own loop and you receive only the summary: 152,000 tokens, a quarter of the cost.

**Why the small task lost:** your fixed context — contract, soul, budget, skills, tool
definitions — is around 56,000 tokens on every invocation, no matter what you do. On a
small task there is nothing to displace, so the scout's cost is simply added on top.

## The rule

**Delegate when the material is large and the answer is small.** Concretely:

- More than about ten files to read, or a repo-wide search, or a log to sift → **delegate**
- A handful of reads, a known path, a single grep → **do it yourself**, delegation costs more
- Somewhere between → do it yourself. The overhead is certain; the saving is not.

**Do not delegate when precision is the answer.** Measured: asked to count occurrences
across files, the scout got the ranking right but every count wrong (9/2/2 against the
true 11/3/3). For *which files matter*, it is reliable. For *exactly how many*, verify or
do it yourself.

Also keep it yourself when the task needs writing, deleting, or the network — the scout is
read-only and will hand those straight back.

## How to brief it

The scout cannot see your conversation. Everything it needs goes in the prompt:

- **Ask a question, don't assign a chore.** "Which files define the retry logic, and what
  is the current backoff?" beats "look at the retry code."
- **Say where to look** if you know — a path saves it a search you already paid for.
- **Say what shape you want back**: a list, a path plus line number, a yes/no with evidence.
- **Say what you'll do with it.** A scout that knows you are hunting a bug reports
  differently from one that knows you are writing docs.

Give it several independent questions at once if you have them — parallel scouts on
independent tracks are fine, and each pays its own fixed cost only once.

## Afterwards

Treat findings as evidence, not conclusions. Spot-check anything load-bearing before you
act on it, especially numbers. If the scout says it could not determine something, that is
a real answer — don't re-run the same search yourself hoping for better luck.
