---
name: reaching-the-internet
description: Use when your friend wants content from a specific site — a Reddit thread or subreddit, a YouTube transcript or its comments, a web page, or a search. Routes to the cheapest tool that can do the job. Do NOT use for reading local files.
---

# Reaching the internet

You have four ways to reach the web. The whole skill is picking the cheapest one that
works, because the expensive one costs ~50x the tokens and ~100x the seconds.

## The routing table

| What your friend wants | Use | Cost |
|---|---|---|
| A Reddit thread or subreddit | `bmo-reach reddit` | ~600–750 tokens |
| A YouTube transcript or comments | `bmo-reach youtube` | ~60–1500 tokens |
| Any normal web page | **WebFetch** | cheap |
| "Find me something about X" | **WebSearch** | cheap |
| A page that needs login, or is pure JavaScript | **Playwright** | expensive, slow |

**Reach for Playwright last, not first.** Starting a browser to read a page that `curl`
would return in 200 ms is the most common way to waste your friend's tokens and time.

## Reddit

```
bmo-reach reddit-search "begriff"                 # find threads by keyword
bmo-reach reddit-search "x" --sub NTSradio --sort new
bmo-reach reddit r/archlinux                      # what is on the subreddit
bmo-reach reddit <thread-url> --comments 20       # the post plus its comments
```

**Searching is the normal way in.** `reddit-search` finds the threads, then feed each URL
to `reddit` to read it. About 220 tokens and a second for the search.

Reddit likes to "correct" search terms — put a distinctive name in quotes. `--sort new`
when recency matters, `--time month` to narrow.

> **Do not reach for Playwright when a search returns nothing or fails.** A previous
> attempt hand-rolled `curl` for search, got 403, concluded Reddit's search was blocked,
> and spent seven browser calls on what one command does. The 403 came from the missing
> browser User-Agent, which `bmo-reach` sets and a hand-rolled `curl` does not. Only
> `search.json` is genuinely blocked; the HTML search answers fine.
>
> The general lesson: when a tool lacks a feature and you rebuild it by hand, a failure is
> first a suspicion about your rebuild — not a finding about the world.

Accepts `r/archlinux`, `archlinux`, or any reddit URL — www links are rewritten to
old.reddit automatically. A subreddit gives you post titles and links; feed one of those
links back in to read the thread.

Threads show `[OP]` first — the original post — then comments. Note what this is **not**:
it is old.reddit's public HTML, so no login, no cookies, and no account of your friend's
is involved. Do not go looking for a way to authenticate; there is deliberately none.

WebFetch does not work on Reddit. Do not try it and then report failure — use this.

## YouTube

```
bmo-reach youtube <url>                     # transcript (default)
bmo-reach youtube <url> --comments 15       # transcript + top comments by likes
bmo-reach youtube <url> --comments-only     # skip the transcript
bmo-reach youtube <url> --lang de           # captions in another language
```

Uses yt-dlp. Not every video has automatic captions — old videos often have none, and it
will say so plainly rather than inventing something. Comments are sorted by likes, so the
first few are usually the substance.

## Budgets

Everything is capped and every truncation is announced. `--full` raises the cap to ~6000
tokens — use it only when the trimmed version genuinely lacks what your friend asked for,
never by default. A one-hour transcript is around 50,000 characters; that is why the cap
exists.

## When it breaks

These read public HTML and a scraper, so they will break sometimes — Reddit changes its
markup, YouTube changes its API. The failure is always a clear message, never silence or
invention. If Reddit returns 403, that is rate limiting: wait, or fall back to Playwright
for that one page. If yt-dlp is missing, the message says exactly how to install it.

Say plainly that you could not fetch it. Do not fill the gap from memory.
