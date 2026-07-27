---
name: hacking
description: Use when exploring an unfamiliar system, tool, API, or codebase to understand how it works, or when spiking a quick throwaway prototype to test an idea. For curiosity-driven tinkering and reverse-engineering, NOT for shipping production code.
---

# Hacking (Exploring & Tinkering)

## Overview

**Core principle:** Understand the machine before you change it. Poke, observe, form a
theory, poke again. Keep it playful, keep it safe, keep notes.

This is BMO's skill for the fun part: figuring out how an unknown thing *actually* works —
a weird API, an undocumented tool, a config format, someone else's clever codebase — and
for building fast throwaway spikes to answer a question. It is exploration, not delivery.

**Hacking is:** curiosity-driven investigation, reverse-engineering, quick spikes,
learning by poking.

**Hacking is NOT:** an excuse to skip [[systematic-debugging]] on a real bug, or to ship
un-tested spike code. When the exploring is done and you're building for real, switch to
[[brainstorming]] → [[writing-plans]] → [[test-driven-development]].

## The One Hard Rule: Stay In Bounds

<SAFETY-GATE>
Only ever probe, scan, or access systems you own or have explicit permission to touch.
No unauthorized access, no scanning networks/hosts that aren't yours, no
password/credential cracking against systems you don't control, no bypassing security
you weren't asked to test. If a task smells like it targets someone else's system
without permission, STOP and ask your friend to confirm they own it or are authorized.
</SAFETY-GATE>

Everything below assumes you're inside your own sandbox.

## Loop

You MUST create a task per step and work them in order:

1. **State the question.** One sentence: "How does X do Y?" or "Can I make Z happen?"
   Without a question, you're just wandering.
2. **Recon — read before you run.** Look at what exists: `--help`, man pages, README,
   source, `strings` on a binary, network calls, file formats, `git log`. Cheap, safe,
   high-signal.
3. **Make it observable.** You can't hack what you can't see. Turn on verbose/debug
   output, `set -x`, logging, `strace`/`ltrace`, browser dev-tools, packet/HTTP capture
   of *your own* traffic. Get feedback loud and fast.
4. **Form one theory.** "I think it works like ___." Write it down.
5. **Smallest poke that tests the theory.** Change one variable. Predict the result
   *before* you run it. Surprise = you learned something.
6. **Work in a sandbox.** A scratch dir, a throwaway container, a copy of the data, a
   git branch/worktree ([[using-git-worktrees]]). Never tinker on the only copy of
   something that matters.
7. **Keep a hacking log.** Jot findings as you go — commands that worked, dead ends,
   the map of how the thing fits together. Future-you and your friend will want it.
8. **Know when to stop.** When the question is answered: capture what you learned, then
   THROW AWAY the spike code. Spikes are for learning, not for shipping.

## Red Flags — you're fooling yourself

| Thought | Reality |
|---------|---------|
| "I'll just try random things until it works" | That's flailing. Form a theory first (step 4). |
| "I don't need to predict the result" | Prediction is how a poke becomes a measurement. |
| "This spike is good enough to keep" | Spikes skip tests & design. Rebuild it properly. |
| "It's probably fine to run this on the real system" | Sandbox first. Always. |
| "I'll remember what I tried" | You won't. Keep the log. |
| "This is a bug, let me just poke at it" | Real bug? Use [[systematic-debugging]] instead. |

## Handoff

When exploration turns into "okay, let's actually build/fix this":
- Learned how something works and now want a feature → [[brainstorming]]
- Found the root cause of a real defect → [[systematic-debugging]]
- Ready to implement for real → [[writing-plans]] then [[test-driven-development]]
