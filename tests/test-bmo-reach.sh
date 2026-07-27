#!/usr/bin/env bash
# Tests for bmo-reach. Fully offline: the parsers are exercised against fixtures,
# the CLI against its error paths. Nothing here touches the network.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/bmo-reach"
PASS=0; FAIL=0

check() {
  if [ "$2" = "$3" ]; then
    PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else
    FAIL=$((FAIL+1)); printf '  FAIL %s\n       expected: %s\n       actual:   %s\n' "$1" "$3" "$2"
  fi
}

# --- parser tests, driven through importlib so production code stays clean ----
out=$(python3 - "$CLI" <<'PY' 2>&1
import importlib.util, sys, json

spec = importlib.util.spec_from_loader(
    "reach", importlib.machinery.SourceFileLoader("reach", sys.argv[1]))
reach = importlib.util.module_from_spec(spec)
spec.loader.exec_module(reach)

results = []
def t(name, actual, expected):
    results.append(f"{'PASS' if actual == expected else 'FAIL'}|{name}|{actual!r}|{expected!r}")

# --- URL normalisation ---
t("bare subreddit becomes an old.reddit url",
  reach.normalize_reddit_url("r/archlinux"),
  "https://old.reddit.com/r/archlinux/")
t("plain name is treated as a subreddit",
  reach.normalize_reddit_url("archlinux"),
  "https://old.reddit.com/r/archlinux/")
t("www is rewritten to old",
  reach.normalize_reddit_url("https://www.reddit.com/r/x/comments/1/t/"),
  "https://old.reddit.com/r/x/comments/1/t/")
t("old.reddit url is left alone",
  reach.normalize_reddit_url("https://old.reddit.com/r/x/"),
  "https://old.reddit.com/r/x/")

# --- reddit thread parsing ---
# Mirrors real old.reddit markup: the sidebar's <div class="md"> comes FIRST,
# before any comment, and is only distinguishable by the data-type marker.
html = '''
<html><body>
<a class="title may-blank " data-event-action="title" href="/r/x/comments/1/t/" tabindex="1" >Btrfs appreciation post</a>
<div class="side"><div class="titlebox">
  <div class="md"><p>Quick Links Rules Home Installation Guide Wiki Forums Arch Packages AUR</p></div>
</div></div>
<div class=" thing id-t1_aaa comment " data-type="comment">
  <div class="md"><p>Short.</p></div></div>
<div class=" thing id-t1_bbb comment " data-type="comment">
  <div class="md"><p>I have been running Btrfs &amp; Limine for <em>months</em> now.</p></div></div>
<div class=" thing id-t1_ccc comment " data-type="comment">
  <div class="md"><p>hourly seems like a lot but glad it helped you</p></div></div>
</body></html>
'''
parsed = reach.parse_reddit(html)
t("reddit title extracted", parsed["title"], "Btrfs appreciation post")
t("sidebar boilerplate is excluded",
  any("Quick Links" in c for c in parsed["comments"]), False)
t("short comments are dropped as noise", len(parsed["comments"]), 2)
t("html entities are unescaped",
  "Btrfs & Limine" in parsed["comments"][0], True)
t("inline tags are stripped",
  "<em>" not in parsed["comments"][0], True)

# --- reddit listing parsing ---
listing = '''
<div id="siteTable">
<p class="title"><a class="title may-blank " data-event-action="title" href="/r/x/comments/1/faq/" tabindex="1" >FAQ - Read before posting</a></p>
<p class="title"><a class="title may-blank " data-event-action="title" href="/r/x/comments/2/aur/" tabindex="1" >AUR registration reopened</a></p>
<p class="title"><a class="title may-blank " data-event-action="title" href="/r/x/comments/2/aur/" tabindex="1" >AUR registration reopened</a></p>
</div>
<div class="side"><div class="md"><p>Quick Links Rules Home Installation Guide</p></div></div>
'''
posts = reach.parse_reddit_listing(listing)
t("listing returns posts, not comments", len(posts), 2)
t("listing keeps post titles", posts[0]["title"], "FAQ - Read before posting")
t("listing absolutises links", posts[0]["url"], "https://old.reddit.com/r/x/comments/1/faq/")
t("listing deduplicates repeats", posts[1]["title"], "AUR registration reopened")

# --- reddit search parsing ---
# Markup copied from a real old.reddit /search response. Note the class is
# "search-title may-blank", not a bare "search-title" — an earlier regex that
# anchored on the closing quote matched nothing and made search look broken.
search_html = '''
<div class="contents">
<div class=" search-result search-result-link has-thumbnail no-linkflair " data-fullname="t3_1uqo6yk">
  <div><header class="search-result-header">
    <a href="https://old.reddit.com/r/NTSradio/comments/1uqo6yk/i_made_a_radio_webapp/" class="search-title may-blank" >I made a radio webapp to listen to all your favorite community radios.</a>
  </header>
  <div class="search-result-meta">
    <span class="search-score">144 points</span>
    <time class="search-time" datetime="2026-07-08">19 days ago</time>
    <a href="#" class="search-comments may-blank">51 comments</a>
  </div>
  <div class="search-result-body md-container">Built this over a few weekends.</div>
  </div></div>
<div class=" search-result search-result-link " data-fullname="t3_1muo6dn">
  <div><header class="search-result-header">
    <a href="https://old.reddit.com/r/tunein/comments/1muo6dn/best_alternative/" class="search-title may-blank" >Best alternative?</a>
  </header>
  <div class="search-result-meta">
    <span class="search-score">12 points</span>
    <time class="search-time">11 months ago</time>
    <a href="#" class="search-comments may-blank">14 comments</a>
  </div></div></div>
</div>
'''
hits = reach.parse_reddit_search(search_html)
t("search finds both hits", len(hits), 2)
t("search extracts the title", hits[0]["title"],
  "I made a radio webapp to listen to all your favorite community radios.")
t("search extracts the score", hits[0]["score"], "144 points")
t("search extracts the comment count", hits[0]["comments"], "51 comments")
t("search extracts the age", hits[0]["when"], "19 days ago")
t("search derives the subreddit from the url", hits[0]["subreddit"], "r/NTSradio")
t("search keeps the thread url",
  hits[0]["url"].endswith("/i_made_a_radio_webapp/"), True)
t("search reads the second subreddit too", hits[1]["subreddit"], "r/tunein")
t("search survives a hit with no body", hits[1]["snippet"], "")
t("search on empty markup returns nothing", reach.parse_reddit_search("<html></html>"), [])

# --- vtt parsing: auto-subs repeat lines across cues, dedup matters ---
vtt = """WEBVTT
Kind: captions
Language: en

00:00:01.000 --> 00:00:03.000
the quick brown fox

00:00:03.000 --> 00:00:05.000
the quick brown fox
jumps over

00:00:05.000 --> 00:00:07.000
jumps over
the lazy dog
"""
transcript = reach.parse_vtt(vtt)
t("vtt drops headers and timestamps", "-->" not in transcript and "WEBVTT" not in transcript, True)
t("vtt deduplicates repeated lines", transcript.count("the quick brown fox"), 1)
t("vtt keeps every distinct line", transcript.count("the lazy dog"), 1)
t("vtt preserves order",
  transcript.index("quick brown") < transcript.index("lazy dog"), True)

# --- youtube info.json parsing ---
info = {"title": "Big Buck Bunny", "uploader": "Blender", "comment_count": 2774,
        "comments": [{"text": "low", "like_count": 3},
                     {"text": "high", "like_count": 486},
                     {"text": "mid", "like_count": 8}]}
y = reach.parse_yt_info(info)
t("youtube title extracted", y["title"], "Big Buck Bunny")
t("comments sorted by likes, highest first", y["comments"][0]["text"], "high")
t("total comment count preserved", y["comment_count"], 2774)

# --- output clamping ---
body, truncated = reach.clamp(["x" * 100 for _ in range(50)], 500)
t("clamp truncates past the cap", truncated, True)
t("clamp stays under the cap", len(body.encode()) <= 500, True)
body, truncated = reach.clamp(["short"], 500)
t("clamp leaves small output alone", truncated, False)

print("\n".join(results))
PY
)
while IFS='|' read -r status name actual expected; do
  [ -z "${status:-}" ] && continue
  if [ "$status" = "PASS" ]; then
    PASS=$((PASS+1)); printf '  ok   %s\n' "$name"
  elif [ "$status" = "FAIL" ]; then
    FAIL=$((FAIL+1)); printf '  FAIL %s\n       expected: %s\n       actual:   %s\n' "$name" "$expected" "$actual"
  else
    FAIL=$((FAIL+1)); printf '  FAIL parser harness crashed:\n%s\n' "$out"; break
  fi
done <<< "$out"

# --- CLI error paths, no network needed ---------------------------------------
"$CLI" bogusverb >/dev/null 2>&1; check "unknown verb exits non-zero" "$([ $? -ne 0 ] && echo yes || echo no)" "yes"

# The message mentions yt-dlp more than once (error line + install hint), so
# assert on the message itself rather than counting occurrences.
msg=$(BMO_REACH_YTDLP=/nonexistent/yt-dlp "$CLI" youtube "https://youtu.be/abc" 2>&1)
check "missing yt-dlp is reported clearly" "$(printf '%s' "$msg" | grep -c 'yt-dlp not found')" "1"
check "missing yt-dlp explains the fix"    "$(printf '%s' "$msg" | grep -c 'pip install yt-dlp')" "1"
BMO_REACH_YTDLP=/nonexistent/yt-dlp "$CLI" youtube "https://youtu.be/abc" >/dev/null 2>&1
check "missing yt-dlp exits 0" "$?" "0"

msg=$("$CLI" youtube "https://example.com/not-a-video" 2>&1)
check "non-youtube url is rejected" "$(printf '%s' "$msg" | grep -ci 'youtube')" "1"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
