# C2 stylesheet: own file or folded into site.css, lab speed re-check

Measured on 3 December 2026, 15:50 to 16:15 UTC. This note only measures and reports. It contains no judgement or recommendation.

Question measured: in Lighthouse's slow-phone lab setting, which way of shipping C2's styles paints sooner? The two ways are C2's own stylesheet `r2-c2.css` (linked from `/umrah-packages` only) and the same rules folded into the shared `site.css`.

## Copies compared

| Port | Copy | Folder and commit | `site.css` | `r2-c2.css` |
|---|---|---|---|---|
| 8201 | Today's live site (go4) | `/home/user/mavensflyhtml-go4`, `05b058f` | 66,212 B | none |
| 8212 | C2 with its own stylesheet | `/home/user/mavensflyhtml-r2-c2`, `64ca782` | 68,123 B | 13,615 B, linked from `/umrah-packages` only |
| 8231 | C2 folded into `site.css` | `/home/user/mavensflyhtml-c2-inline`: `64ca782` plus uncommitted changes to `assets/css/site.css` and `umrah-packages/index.html` | 81,739 B | linked from no page (the file is still in the folder) |

- **Own file vs folded (8212 vs 8231):** two files differ. (1) `site.css`: the folded file is the own-file `site.css` plus one blank line and the 189 lines of `r2-c2.css`, inserted after line 795 (68,123 + 13,615 + 1 = 81,739). (2) `/umrah-packages`: the one line `<link rel="stylesheet" href="/assets/css/r2-c2.css?v=20261203.3">` in `<head>` is removed. `r2-c2.js` and `main.js` are identical.
- **The four other pages:** the HTML of `/`, `/hajj-packages`, `/package/umrah-economy-15` and `/visas` is byte-identical on all three copies (checked with `cmp`).

## Method

- **Tool:** `tool/enterprise_audit/lighthouse_compare.mjs`, unchanged, run from `/home/user/Mavensflymainwebsitenew`. Versions: Lighthouse 12.8.2, Chrome for Testing 158.0.8127.36 (headless), Node 22.23.5.
- **Settings:** Lighthouse's default mobile settings, performance category only.
  - Simulated throttling: 150 ms round trip, 1.6 Mbit/s download, 4x CPU slowdown.
  - Screen: 412 x 823 at 1.75x.
  - Analytics, the tag manager and Firestore were blocked on both copies (5 URL patterns).
  - Every run starts with an empty cache, so these are first visits. Repeat visits with a cached stylesheet were not measured.
- **Alternation:** for each page, run 1 on the first copy was followed immediately by run 1 on the second copy, then run 2 on each, and so on. Machine load therefore falls on both copies.
  - Within each pair the "before" copy always ran first.
  - A short extra control with the order swapped is reported below.
- **Runs:** no run failed (120 of 120 succeeded).

  | Run set | Runs per page per copy | Pages | Total runs | Time (UTC) |
  |---|---|---|---|---|
  | Comparison A | 7 | 5 | 70 | 15:50:46 to 16:04:16 |
  | Comparison B | 5 | 3 | 30 | 16:04:34 to 16:10:20 |
  | Order-swapped control | 5 | 2 | 20 | 16:10:55 to 16:14:49 |

- **Statistics:** median is the middle value of 7 (or 5) runs. The range in brackets is the lowest to highest run.
- **Serving:** three local nginx instances with the same configuration apart from port and folder.
  - Plain HTTP/1.1 without TLS.
  - gzip level 6 for HTML, CSS and JS over 1,024 B.
  - No CDN and no network distance. How the live site's connection behaves (TLS, protocol, CDN) was not measured, because the live site was not touched.
- **Machine:** 4 CPUs, shared with other work. Load was sampled every 20 s during each run set.

  | When | 1-minute load (1 / 5 / 15 min at start and end) |
  |---|---|
  | Before A | 0.22 / 0.16 / 0.48 |
  | After A | 1.74 / 2.05 / 1.53 |
  | After B | 1.52 / 1.56 / 1.47 |
  | After the control | 1.22 / 1.19 / 1.31 |

  - **During A:** the median was 1.74 (range 0.22 to 5.62). From 15:56:47 to 16:00:27 the load stayed between 2.2 and 5.6. That stretch covered all 7 pairs of `/hajj-packages` and pairs 1 to 4 of `/package/umrah-economy-15`. At times more Chrome processes were running than one Lighthouse run uses (up to 21 against at most 15), so other browser work was running then.
  - **During B and the control:** only Lighthouse's own Chrome was seen, and the load stayed between 0.65 and 2.1.
- **Lab numbers on local copies:** only the differences between copies carry meaning. The absolute values are not what a visitor on the live site sees.

Commands (`SP=/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad`):

```
LH_DIR=$SP/lh node tool/enterprise_audit/lighthouse_compare.mjs http://127.0.0.1:8212 http://127.0.0.1:8231 $SP/r2/c2-lh2/A 7 / /umrah-packages /hajj-packages /package/umrah-economy-15 /visas
LH_DIR=$SP/lh node tool/enterprise_audit/lighthouse_compare.mjs http://127.0.0.1:8201 http://127.0.0.1:8212 $SP/r2/c2-lh2/B 5 / /hajj-packages /umrah-packages
LH_DIR=$SP/lh node tool/enterprise_audit/lighthouse_compare.mjs http://127.0.0.1:8231 http://127.0.0.1:8212 $SP/r2/c2-lh2/A/reversed-order 5 / /umrah-packages
```

## Stylesheet bytes on the wire

How the bytes were measured:

- Sent compressed: `curl -s --compressed -o /dev/null -w '%{size_download}' <url>`.
- Raw: the same command without `--compressed`.
- Both count the body only, without headers. URLs were `/assets/css/<file>?v=20261203.3` on each port.

| Copy | `site.css` raw | `site.css` sent (gzip) | `r2-c2.css` raw | `r2-c2.css` sent (gzip) | Pages that link `r2-c2.css` |
|---|---|---|---|---|---|
| Today (8201) | 66,212 | 12,294 | not present (404) | not present | none |
| Own file (8212) | 68,123 | 12,605 | 13,615 | 3,924 | `/umrah-packages` only |
| Folded (8231) | 81,739 | 15,515 | 13,615 | 3,924 | none |

- **nginx gzips CSS on all three local copies.** Asked with `Accept-Encoding: gzip`, every CSS response came back with `Content-Encoding: gzip`, `Vary: Accept-Encoding` and `Content-Type: text/css`. The configuration has `gzip on`, `gzip_comp_level 6`, `gzip_min_length 1024`, and `text/css` in `gzip_types`.
- **Lighthouse's byte totals:**
  - Every page other than `/umrah-packages` is 2,910 B heavier with the folded file. That is exactly 15,515 minus 12,605.
  - `/umrah-packages` is 1,671 B lighter folded than with the own file. Lighthouse counts headers too, and the folded copy has one response fewer.
- **The 14,600-byte figure:** Lighthouse's simulation delivers at most 10 x 1,460 = 14,600 bytes in the first round trip of a new connection (Lantern `TCPConnection`: `INITIAL_CONGESTION_WINDOW = 10`, `TCP_SEGMENT_SIZE = 1460`).
  - As sent, the folded `site.css` (15,515) is above that figure.
  - The own-file `site.css` (12,605) and today's (12,294) are below it.
  - The nginx configuration's own comment says the stylesheet "must stay within the first network round trip (about 14 KB) on a slow phone".
- **Render-blocking files (Lighthouse):** `site.css` was the only render-blocking file on every page and copy, except `/umrah-packages` with the own file. There `r2-c2.css` was listed as well, in every run.

## Comparison A: own file (8212) vs folded (8231), 7 runs

Median [lowest-highest]. Bytes and requests were the same in every run of a copy.

| Page | Copy | First paint, s | Largest paint, s | Speed index, s | Blocking time, ms | Bytes transferred | Requests |
|---|---|---|---|---|---|---|---|
| `/` | Own file (8212) | 0.77 [0.75-0.84] | 5.33 [5.33-5.46] | 0.77 [0.75-0.84] | 78 [0-93] | 1,016,118 | 26 |
| `/` | Folded (8231) | 0.90 [0.90-0.90] | 5.33 [5.33-5.33] | 0.90 [0.90-0.90] | 0 [0-47] | 1,019,028 | 26 |
| `/umrah-packages` | Own file (8212) | 0.90 [0.90-0.91] | 5.40 [5.40-5.41] | 0.90 [0.90-1.19] | 0 [0-65] | 1,072,223 | 22 |
| `/umrah-packages` | Folded (8231) | 0.90 [0.90-0.92] | 5.40 [5.25-5.40] | 0.92 [0.90-1.18] | 56 [0-79] | 1,070,552 | 21 |
| `/hajj-packages` | Own file (8212) | 0.77 [0.75-0.81] | 3.90 [3.81-3.96] | 0.77 [0.75-0.81] | 0 [0-52] | 525,990 | 14 |
| `/hajj-packages` | Folded (8231) | 0.90 [0.90-0.96] | 3.90 [3.75-3.96] | 0.90 [0.90-0.96] | 0 [0-0] | 528,900 | 14 |
| `/package/umrah-economy-15` | Own file (8212) | 0.75 [0.75-0.84] | 2.55 [2.55-2.61] | 0.75 [0.75-0.84] | 42 [0-137] | 273,384 | 14 |
| `/package/umrah-economy-15` | Folded (8231) | 0.90 [0.90-0.91] | 2.55 [2.55-2.56] | 0.90 [0.90-0.91] | 0 [0-92] | 276,294 | 14 |
| `/visas` | Own file (8212) | 0.75 [0.75-0.81] | 2.70 [2.70-2.76] | 0.75 [0.75-0.81] | 0 [0-70] | 299,794 | 14 |
| `/visas` | Folded (8231) | 0.90 [0.90-0.90] | 2.70 [2.70-2.70] | 0.90 [0.90-0.90] | 0 [0-0] | 302,704 | 14 |

Differences, folded minus own file (positive = later or heavier when folded). The pairs column counts pairs where first paint was later by more than 0.5 ms.

| Page | First paint, difference of medians | First-paint ranges overlap? | Pairs with later first paint when folded | Largest paint, difference of medians | Bytes, difference |
|---|---|---|---|---|---|
| `/` | +131 ms | No | 7 of 7 | 0 ms | +2,910 |
| `/umrah-packages` | -1 ms | Yes | 2 of 7 | -1 ms | -1,671 |
| `/hajj-packages` | +137 ms | No | 7 of 7 | +2 ms | +2,910 |
| `/package/umrah-economy-15` | +151 ms | No | 7 of 7 | +1 ms | +2,910 |
| `/visas` | +150 ms | No | 7 of 7 | 0 ms | +2,910 |

## Comparison B: today (8201) vs C2 with its own file (8212), 5 runs

This shows what C2, shipped with its own file, changes on pages other than `/umrah-packages`, and on `/umrah-packages` itself.

| Page | Copy | First paint, s | Largest paint, s | Speed index, s | Blocking time, ms | Bytes transferred | Requests |
|---|---|---|---|---|---|---|---|
| `/` | Today (8201) | 0.81 [0.75-0.86] | 5.25 [5.25-5.38] | 0.81 [0.75-1.25] | 2 [0-149] | 1,015,807 | 26 |
| `/` | Own file (8212) | 0.78 [0.75-0.79] | 5.33 [5.33-5.33] | 0.79 [0.75-1.37] | 27 [0-112] | 1,016,118 | 26 |
| `/hajj-packages` | Today (8201) | 0.75 [0.75-0.81] | 3.90 [3.90-3.96] | 0.75 [0.75-0.81] | 0 [0-55] | 525,679 | 14 |
| `/hajj-packages` | Own file (8212) | 0.75 [0.75-0.75] | 3.90 [3.90-3.90] | 0.75 [0.75-0.75] | 0 [0-71] | 525,990 | 14 |
| `/umrah-packages` | Today (8201) | 0.75 [0.75-0.81] | 5.40 [5.40-5.46] | 0.75 [0.75-0.81] | 0 [0-0] | 1,088,439 | 18 |
| `/umrah-packages` | Own file (8212) | 0.90 [0.90-0.90] | 5.40 [5.40-5.40] | 0.90 [0.90-1.21] | 0 [0-66] | 1,072,223 | 22 |

Differences, own file minus today:

| Page | First paint, difference of medians | First-paint ranges overlap? | Pairs with later first paint on the own-file copy | Largest paint, difference of medians | Bytes, difference |
|---|---|---|---|---|---|
| `/` | -34 ms | Yes | 1 of 5 | +74 ms | +311 |
| `/hajj-packages` | 0 ms | Yes | 1 of 5 | 0 ms | +311 |
| `/umrah-packages` | +150 ms | No | 5 of 5 | 0 ms | -16,216 |

## Control: order swapped (folded ran first in each pair), 5 runs

| Page | Copy (run order) | First paint, s | Largest paint, s | Speed index, s |
|---|---|---|---|---|
| `/` | Folded (8231), ran first | 0.90 [0.90-0.90] | 5.33 [5.33-5.33] | 0.90 [0.90-0.90] |
| `/` | Own file (8212), ran second | 0.79 [0.75-0.81] | 5.33 [5.25-5.38] | 0.79 [0.75-0.81] |
| `/umrah-packages` | Folded (8231), ran first | 0.90 [0.90-0.96] | 5.40 [5.33-5.46] | 0.96 [0.90-1.21] |
| `/umrah-packages` | Own file (8212), ran second | 0.90 [0.90-0.96] | 5.40 [5.40-5.54] | 0.90 [0.90-1.19] |

Differences, folded minus own file:

- `/`: first paint +114 ms, later when folded in 5 of 5 pairs, ranges do not overlap. Largest paint 0 ms.
- `/umrah-packages`: first paint 0 ms, ranges overlap. Largest paint 0 ms.

The own-file copy also gave the same first-paint values whether it ran first (A) or second (B).

## Earlier 3-run comparison against this re-check

The earlier comparison is in `docs/enterprise-audit/evidence/round2/c2-own-stylesheet-speed.md` and in `$SP/r2/c2-lh/compare.json`. It finished at 13:37 UTC.

| First paint | Earlier, 3 runs: own file vs folded | This re-check, 7 runs: own file vs folded |
|---|---|---|
| `/umrah-packages` | 0.97 vs 0.90 s (runs 0.975, 0.979, 0.907 vs 0.903, 0.901, 0.902) | 0.90 vs 0.90 s |
| `/` | 0.80 vs 0.91 s | 0.77 vs 0.90 s |

- **Same builds:** the earlier runs have the same byte and request totals as this re-check (1,072,223 B and 22 requests vs 1,070,552 B and 21 on `/umrah-packages`; 1,016,118 B vs 1,019,028 B on `/`).
- **Blocking time and speed index:**
  - In the earlier runs, the own-file copy of `/umrah-packages` showed blocking time of 242, 128 and 0 ms, and speed index of 1.08, 1.34 and 0.98 s.
  - In this re-check, that page's blocking time was 0 to 65 ms and its speed index 0.90 to 1.19 s.

## What the numbers show

On `/umrah-packages`, the two ways of shipping C2's styles gave the same first paint: 0.90 s with the own file and 0.90 s folded into `site.css` (median of 7, ranges overlap). The order-swapped control gave the same tie.

On the four other pages measured, folding made first paint later by 0.13 to 0.15 s (0.90 s against 0.75 to 0.77 s). This happened in all 7 pairs, with no overlap between the ranges, and the control repeated it on the home page with the order swapped (+0.11 s, 5 of 5 pairs).

With its own file, C2 left first paint on the home page and `/hajj-packages` where it is today (within 0.04 s, ranges overlap). It made first paint on `/umrah-packages` 0.15 s later than today (0.90 against 0.75 s, 5 of 5 pairs, no overlap).

Largest paint did not move by more than 2 ms between own file and folded on any page. Between today and C2 it moved only on the home page (+0.07 s median, ranges overlap). Speed index followed first paint, and blocking time varied between 0 and 149 ms from run to run with no consistent direction between copies.

The first-paint differences of medians found here (0.11 to 0.15 s) are about the size of one simulated network round trip (0.15 s). As sent, the folded `site.css` (15,515 B) is above the 14,600 bytes that Lighthouse's simulation delivers in a new connection's first round trip. The own-file `site.css` (12,605 B) and today's (12,294 B) are below it.

The earlier 3-run figure of +0.07 s first paint for the own file on `/umrah-packages` was not reproduced here. The earlier +0.11 s for the folded file on the home page was (+0.13 s here).

These are lab numbers from local copies, first visits only.

## Per-run first paint, ms (in run order)

| Set | Page | Copy | Runs |
|---|---|---|---|
| A | `/` | Own file (8212) | 752, 751, 810, 770, 844, 794, 762 |
| A | `/` | Folded (8231) | 902, 900, 900, 902, 901, 904, 901 |
| A | `/umrah-packages` | Own file (8212) | 902, 902, 902, 900, 905, 901, 900 |
| A | `/umrah-packages` | Folded (8231) | 901, 901, 900, 900, 906, 921, 902 |
| A | `/hajj-packages` | Own file (8212) | 765, 810, 750, 810, 810, 750, 750 |
| A | `/hajj-packages` | Folded (8231) | 901, 902, 960, 903, 902, 901, 902 |
| A | `/package/umrah-economy-15` | Own file (8212) | 751, 816, 752, 750, 751, 752, 836 |
| A | `/package/umrah-economy-15` | Folded (8231) | 909, 901, 904, 900, 905, 900, 903 |
| A | `/visas` | Own file (8212) | 751, 752, 751, 810, 751, 752, 810 |
| A | `/visas` | Folded (8231) | 902, 901, 903, 901, 901, 904, 900 |
| B | `/` | Today (8201) | 862, 810, 810, 752, 764 |
| B | `/` | Own file (8212) | 785, 751, 776, 793, 751 |
| B | `/hajj-packages` | Today (8201) | 810, 750, 810, 750, 751 |
| B | `/hajj-packages` | Own file (8212) | 751, 755, 751, 751, 751 |
| B | `/umrah-packages` | Today (8201) | 810, 750, 751, 753, 751 |
| B | `/umrah-packages` | Own file (8212) | 902, 901, 901, 900, 900 |
| Control | `/` | Folded (8231), first | 902, 902, 900, 903, 900 |
| Control | `/` | Own file (8212), second | 752, 757, 810, 796, 788 |
| Control | `/umrah-packages` | Folded (8231), first | 903, 960, 960, 901, 900 |
| Control | `/umrah-packages` | Own file (8212), second | 960, 946, 902, 901, 900 |

## Raw data

These files are in this session's scratchpad, which can be cleared. The per-run first-paint values above are copied here so that this note stands on its own.

- **Comparison A:** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/c2-lh2/A/compare.json`, with `COMPARE.md`, `run.log` (time-stamped pairs) and `load.log` in the same folder.
- **Comparison B:** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/c2-lh2/B/compare.json`, with the same companion files.
- **Control:** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/c2-lh2/A/reversed-order/compare.json`.
- **Summary:** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/c2-lh2/summary.json`, produced by `analyze.py` in the same folder.
