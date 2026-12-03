# C7 stylesheet: own file or folded into site.css, lab speed re-check

Measured on 3 December 2026, 16:44 to 17:06 UTC. This note only measures and reports. It contains no judgement or recommendation.

Question measured: in Lighthouse's slow-phone lab setting, which way of shipping C7's styles paints sooner? The two ways are C7's own stylesheet `r2-c7.css` (linked from the ten `/package/<name>` pages only) and the same rules folded into the shared `site.css`.

## Copies compared

| Port | Copy | Folder and commit | `site.css` | `r2-c7.css` |
|---|---|---|---|---|
| 8201 | Today's live site (go4) | `/home/user/mavensflyhtml-go4`, `05b058f` | 66,212 B | none |
| 8217 | C7 with its own stylesheet | `/home/user/mavensflyhtml-r2-c7`, `c506e68`. `git status`: nothing to commit, working tree clean (before and after the runs) | 68,687 B | 10,798 B, linked from the ten `/package/` pages only |
| 8241 | C7 folded into `site.css` | `/home/user/mavensflyhtml-c7-fold2`: a `cp -a` copy of the 8217 folder (`c506e68`) plus uncommitted changes to `assets/css/site.css` and the ten package pages | 79,486 B | linked from no page (the file is still in the folder) |

- **Own file vs folded (8217 vs 8241):** `diff -r` over the whole folders, nothing excluded, lists 11 files.
  1. `site.css`: the folded file is the own-file `site.css` with one blank line and the 151 lines of `r2-c7.css` appended at the end (68,687 + 1 + 10,798 = 79,486 B; 801 + 1 + 151 = 953 lines). Both parts were checked byte for byte with `cmp`.
  2. The ten package pages (`4-countries-tour`, `baku-tour`, `dubai-tour`, `malaysia-tour`, `maldives-honeymoon`, `thailand-tour`, `turkey-tour`, `umrah-economy-15`, `umrah-executive-10`, `umrah-vip-7`): the one line `<link rel="stylesheet" href="/assets/css/r2-c7.css?v=20261203.3">` (line 41) is removed. Nothing else in them changes.
  - Afterwards no HTML file in the folded copy references `r2-c7.css` (checked with `grep`). The only mention left is a comment on line 775 of `site.css`, unchanged from the own-file copy. `main.js` and every other file are identical.
- **The folded copy's `.git`** is the pointer file copied from the own-file folder, and it names the same git worktree. No git command was run in the folded copy.
- **C7 against today (`05b058f` to `c506e68`):** 13 files change: `r2-c7.css` (new), `site.css` (29 lines added), `main.js`, and the ten package pages.
- **The three other pages measured:** the HTML of `/`, `/umrah-packages` and `/visas` is byte-identical on all three copies (checked with `cmp`).
- **Serving the folded copy:** `local_rig.sh` on port 8241 with its own work folder. `/`, `/package/umrah-economy-15`, `/package/baku-tour`, `/umrah-packages`, `/visas` and `site.css` answered 200.

## Method

- **Tool:** `tool/enterprise_audit/lighthouse_compare.mjs`, unchanged (no difference against `HEAD`), run from `/home/user/Mavensflymainwebsitenew`. Versions: Lighthouse 12.8.2, Chrome for Testing 158.0.8127.36 (headless), Node 22.23.5.
- **Settings:** Lighthouse's default mobile settings, performance category only (read back from a saved report).
  - Simulated throttling: 150 ms round trip, 1.6 Mbit/s download, 4x CPU slowdown.
  - Screen: 412 x 823 at 1.75x.
  - Analytics, the tag manager and Firestore were blocked on both copies (5 URL patterns).
  - Every run starts with an empty cache, so these are first visits. Repeat visits with a cached stylesheet were not measured.
- **Alternation:** for each page, run 1 on the first copy was followed immediately by run 1 on the second copy, then run 2 on each, and so on. Machine load therefore falls on both copies.
  - Within each pair the "before" copy always ran first: the own-file copy in A, today's copy in B.
  - No order-swapped control was run for C7.
- **Runs:** no run failed (100 of 100 succeeded). The two run sets ran one after the other, never at the same time.

  | Run set | Runs per page per copy | Pages | Total runs | Time (UTC) |
  |---|---|---|---|---|
  | Comparison A | 7 | 5 | 70 | 16:44:20 to 16:57:51 |
  | Comparison B | 5 | 3 | 30 | 16:58:02 to 17:03:44 |

  - Three single diagnostic runs with the same settings, one per copy on `/package/umrah-economy-15` (17:05:12 to 17:05:40), were kept whole to list each request. They are not in the tables.
- **Statistics:** median is the middle value of 7 (or 5) runs. The range in brackets is the lowest to highest run.
- **Serving:** three local nginx instances with the same configuration apart from port and folder (the generated configurations were compared).
  - Plain HTTP/1.1 without TLS.
  - gzip level 6 for HTML, CSS and JS over 1,024 B.
  - No CDN and no network distance. How the live site's connection behaves (TLS, protocol, CDN) was not measured, because the live site was not touched.
- **Machine:** 4 CPUs, shared with other work. Load and the number of Chrome processes were sampled every 20 s during each run set. During B, the running browser instances were also listed every 10 s.

  | When | Load average (1 / 5 / 15 min) |
  |---|---|
  | Before A (16:44:20) | 0.99 / 1.06 / 0.95 |
  | After A (16:57:51) | 1.38 / 1.71 / 1.41 |
  | Before B (16:58:02) | 1.57 / 1.74 / 1.42 |
  | After B (17:03:44) | 2.18 / 2.21 / 1.75 |

  - **During A:** the 1-minute load had a median of 1.61 (range 0.85 to 2.49). Another measurement running in this workflow at the same time (its files are in `$SP/r2/c2-alt/`) used the browser during most of A. The times come from that measurement's own logs and from the process samples.
    - From before A started until 16:48:07: repeat-visit page loads in their own Chrome (not Lighthouse). This overlapped all 7 pairs of `/package/umrah-economy-15` and pairs 1 to 3 of `/package/baku-tour`. Up to 37 Chrome processes were counted then, against at most 20 when only Lighthouse's own browser was seen.
    - 16:49:26 to 16:55:04: a Lighthouse comparison, so two Lighthouse runs at once. This overlapped part of pair 7 of `/package/baku-tour`, all 7 pairs of `/`, and the 7 pairs of `/umrah-packages` (the last in part). Load 1.38 to 2.47.
    - From about 16:55:25: the repeat-visit page loads again. This overlapped the 7 pairs of `/visas` (the first in part). Load 1.40 to 2.49.
    - Only pairs 4 to 6 of `/package/baku-tour` (16:48:08 to 16:49:16) ran with no other browser seen (load 1.02 to 1.34).
  - **During B:** the median was 2.30 (range 1.57 to 3.19).
    - The repeat-visit page loads ran until 17:01:15. That is alongside all 5 pairs of `/package/umrah-economy-15` and pairs 1 to 4 of `/package/baku-tour` (the 4th in part).
    - A Playwright browser from another check was also seen at 16:58:33 to 16:58:43, 17:00:14 and 17:00:44 to 17:01:04.
    - During the 5 pairs of `/` (17:01:46 to 17:03:44) only Lighthouse's own browser was seen, and the load stayed between 2.18 and 3.19.
- **Lab numbers on local copies:** only the differences between copies carry meaning. The absolute values are not what a visitor on the live site sees.

Commands (`SP=/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad`):

```
# folded copy
cp -a /home/user/mavensflyhtml-r2-c7 /home/user/mavensflyhtml-c7-fold2
cd /home/user/mavensflyhtml-c7-fold2
printf '\n' >> assets/css/site.css && cat assets/css/r2-c7.css >> assets/css/site.css
for f in $(grep -rl --include=index.html 'href="/assets/css/r2-c7.css?v=' package); do sed -i '/^<link rel="stylesheet" href="\/assets\/css\/r2-c7\.css?v=20261203\.3">$/d' "$f"; done
bash /home/user/Mavensflymainwebsitenew/tool/enterprise_audit/local_rig.sh /home/user/mavensflyhtml-c7-fold2 8241 $SP/rig-c7-fold2 start

# runs, from /home/user/Mavensflymainwebsitenew, each through $SP/c7lh2-scripts/run_cmp.sh (adds run.log time stamps and load.log)
LH_DIR=$SP/lh node tool/enterprise_audit/lighthouse_compare.mjs http://127.0.0.1:8217 http://127.0.0.1:8241 $SP/r2/c7-lh2/A 7 /package/umrah-economy-15 /package/baku-tour / /umrah-packages /visas
LH_DIR=$SP/lh node tool/enterprise_audit/lighthouse_compare.mjs http://127.0.0.1:8201 http://127.0.0.1:8217 $SP/r2/c7-lh2/B 5 /package/umrah-economy-15 /package/baku-tour /
```

## Stylesheet bytes on the wire

How the bytes were measured:

- Sent compressed: `curl -s --compressed -o /dev/null -w '%{size_download}' <url>`.
- Raw: the same command without `--compressed`.
- Both count the body only, without headers. URLs were `/assets/css/<file>?v=20261203.3` on each port.

| Copy | `site.css` raw | `site.css` sent (gzip) | `r2-c7.css` raw | `r2-c7.css` sent (gzip) | Pages that link `r2-c7.css` |
|---|---|---|---|---|---|
| Today (8201) | 66,212 | 12,294 | not present (404) | not present | none |
| Own file (8217) | 68,687 | 12,758 | 10,798 | 3,525 | the ten `/package/` pages only |
| Folded (8241) | 79,486 | 15,239 | 10,798 | 3,525 | none |

- **nginx gzips CSS on all three local copies.** Asked with `Accept-Encoding: gzip`, every CSS response came back with `Content-Encoding: gzip`, `Vary: Accept-Encoding` and `Content-Type: text/css`. The configuration has `gzip on`, `gzip_comp_level 6`, `gzip_min_length 1024`, and `text/css` in `gzip_types`.
- **`main.js`**, which every page loads: 12,008 B sent today, 12,072 B on both C7 copies.
- **Lighthouse's byte totals.** Lighthouse counts headers too, about 650 B per CSS response here.
  - `/`, `/umrah-packages` and `/visas` are 2,481 B heavier with the folded file. That is exactly 15,239 minus 12,758.
  - The two package pages are 1,701 B and 1,700 B lighter folded than with the own file. The folded copy has one response fewer (`r2-c7.css`, 4,172 B with headers), 2,481 B more in `site.css`, and an HTML page about 10 B smaller.
- **The 14,600-byte figure:** Lighthouse's simulation delivers at most 10 x 1,460 = 14,600 bytes in the first round trip of a new connection (Lantern `TCPConnection`: `INITIAL_CONGESTION_WINDOW = 10`, `TCP_SEGMENT_SIZE = 1460`, checked in the installed copy).
  - As sent, the folded `site.css` (15,239) is above that figure.
  - The own-file `site.css` (12,758) and today's (12,294) are below it. With the own file, a package page loads two stylesheets: 12,758 + 3,525 = 16,283 B sent.
  - The nginx configuration's own comment says the stylesheet "must stay within the first network round trip (about 14 KB) on a slow phone".
- **Render-blocking files (Lighthouse):** `site.css` was the only render-blocking file on every page and copy, except the two package pages with the own file. There `r2-c7.css` was listed as well, in every run.

## Comparison A: own file (8217) vs folded (8241), 7 runs

Median [lowest-highest]. Bytes and requests were the same in every run of a copy.

| Page | Copy | First paint, s | Largest paint, s | Speed index, s | Blocking time, ms | Bytes transferred | Requests |
|---|---|---|---|---|---|---|---|
| `/package/umrah-economy-15` | Own file (8217) | 0.90 [0.90-0.90] | 2.70 [2.63-2.70] | 0.90 [0.90-0.90] | 0 [0-0] | 346,992 | 17 |
| `/package/umrah-economy-15` | Folded (8241) | 0.90 [0.90-0.96] | 2.63 [2.63-2.71] | 0.90 [0.90-0.96] | 0 [0-29] | 345,291 | 16 |
| `/package/baku-tour` | Own file (8217) | 0.90 [0.90-0.96] | 2.85 [2.85-2.93] | 0.90 [0.90-0.96] | 0 [0-57] | 368,827 | 17 |
| `/package/baku-tour` | Folded (8241) | 0.90 [0.90-1.00] | 2.85 [2.85-2.91] | 0.90 [0.90-1.00] | 0 [0-0] | 367,127 | 16 |
| `/` | Own file (8217) | 0.78 [0.75-0.81] | 5.33 [5.25-5.38] | 0.80 [0.75-1.33] | 55 [0-152] | 1,016,335 | 26 |
| `/` | Folded (8241) | 0.90 [0.90-0.96] | 5.33 [5.25-5.46] | 0.90 [0.90-1.08] | 0 [0-134] | 1,018,816 | 26 |
| `/umrah-packages` | Own file (8217) | 0.75 [0.75-0.81] | 5.40 [5.40-5.46] | 0.75 [0.75-0.81] | 0 [0-117] | 1,088,967 | 18 |
| `/umrah-packages` | Folded (8241) | 0.90 [0.90-0.96] | 5.40 [5.40-5.46] | 0.90 [0.90-0.96] | 0 [0-0] | 1,091,448 | 18 |
| `/visas` | Own file (8217) | 0.75 [0.75-0.81] | 2.70 [2.70-2.76] | 0.75 [0.75-1.11] | 0 [0-37] | 300,011 | 14 |
| `/visas` | Folded (8241) | 0.90 [0.90-0.96] | 2.70 [2.70-2.85] | 0.90 [0.90-0.96] | 0 [0-0] | 302,492 | 14 |

Differences, folded minus own file (positive = later or heavier when folded). The pairs column counts pairs where first paint was later by more than 0.5 ms.

| Page | First paint, difference of medians | First-paint ranges overlap? | Pairs with later first paint when folded | Largest paint, difference of medians | Bytes, difference |
|---|---|---|---|---|---|
| `/package/umrah-economy-15` | +3 ms | Yes | 6 of 7 | -71 ms | -1,701 |
| `/package/baku-tour` | 0 ms | Yes | 4 of 7 | -1 ms | -1,700 |
| `/` | +120 ms | No | 7 of 7 | +1 ms | +2,481 |
| `/umrah-packages` | +150 ms | No | 7 of 7 | 0 ms | +2,481 |
| `/visas` | +148 ms | No | 7 of 7 | -1 ms | +2,481 |

- **`/package/umrah-economy-15`, first paint:** later when folded in 6 of 7 pairs. In four of them by 2 to 4 ms, in two by 59 ms (960 against 901 ms). The seventh pair was equal.
- **`/package/baku-tour`, first paint:** later when folded in 4 pairs (by 1 to 97 ms) and earlier in 3 (by 1 to 59 ms).
- **`/package/umrah-economy-15`, largest paint:** on both copies the runs fell near 2.63 s (2.626 to 2.629 s) or at 2.685 to 2.706 s. 4 of 7 folded runs and 2 of 7 own-file runs were near 2.63 s. In the pairs, folding was earlier in 4 and later in 3.

## Comparison B: today (8201) vs C7 with its own file (8217), 5 runs

This shows what C7, shipped with its own file, changes on the home page and on the package pages themselves.

| Page | Copy | First paint, s | Largest paint, s | Speed index, s | Blocking time, ms | Bytes transferred | Requests |
|---|---|---|---|---|---|---|---|
| `/package/umrah-economy-15` | Today (8201) | 0.80 [0.75-0.81] | 2.56 [2.55-2.61] | 0.80 [0.75-0.81] | 0 [0-28] | 273,073 | 14 |
| `/package/umrah-economy-15` | Own file (8217) | 0.96 [0.90-0.99] | 2.70 [2.70-2.76] | 0.96 [0.90-0.99] | 0 [0-13] | 346,992 | 17 |
| `/package/baku-tour` | Today (8201) | 0.77 [0.75-0.81] | 2.70 [2.70-2.76] | 0.77 [0.75-0.81] | 0 [0-57] | 294,892 | 14 |
| `/package/baku-tour` | Own file (8217) | 0.96 [0.90-0.98] | 2.91 [2.85-2.93] | 0.96 [0.90-0.98] | 0 [0-0] | 368,827 | 17 |
| `/` | Today (8201) | 0.75 [0.75-0.78] | 5.25 [5.25-5.33] | 0.75 [0.75-0.78] | 32 [21-40] | 1,015,807 | 26 |
| `/` | Own file (8217) | 0.76 [0.75-0.81] | 5.33 [5.33-5.38] | 0.77 [0.75-0.81] | 12 [0-111] | 1,016,335 | 26 |

Differences, own file minus today:

| Page | First paint, difference of medians | First-paint ranges overlap? | Pairs with later first paint on the own-file copy | Largest paint, difference of medians | Bytes, difference |
|---|---|---|---|---|---|
| `/package/umrah-economy-15` | +164 ms | No | 5 of 5 | +143 ms | +73,919 |
| `/package/baku-tour` | +185 ms | No | 5 of 5 | +207 ms | +73,935 |
| `/` | +10 ms | Yes | 4 of 5 | +78 ms | +528 |

- **Largest paint:** on the two package pages it was later on the own-file copy in 5 of 5 pairs, and the ranges do not overlap. On `/` the ranges overlap.
- **What the package-page rows include:** on these pages C7 changes more than how its styles ship. The diagnostic runs listed the requests on `/package/umrah-economy-15`.
  - Besides `r2-c7.css` (4,172 B with headers), the C7 page also fetched the footer logo `/assets/logo-white.png` (69,193 B) and an inline SVG `data:` image (0 B). The logo is an `<img loading="lazy">` in both copies' HTML, but Chrome fetched it only on the C7 page.
  - With `site.css` (+464 B), `main.js` (+64 B) and the page itself (+26 B), that makes the +73,919 B in the table. The +73,935 B on `/package/baku-tour` matches the same items, with its own page difference (+42 B sent).
  - These rows therefore compare C7 as a whole with today, not the stylesheet alone.
- **`/`:** +528 B is `site.css` (+464 B sent) and `main.js` (+64 B sent). The page's HTML is the same on both copies.
- **The own-file copy in A and in B:** its first paint on the package pages was 0.90 s in A and 0.96 s in B. In A it ran first in each pair. In B it ran second, and the machine load was higher (see Method).

## Earlier 3-run comparison against this re-check

The earlier comparison is in `docs/enterprise-audit/evidence/round2/c7-own-stylesheet-speed.md` and in `$SP/r2/c7-lh/compare.json`. It finished at 14:20 UTC.

| Measure | Earlier, 3 runs: own file vs folded | This re-check, 7 runs: own file vs folded |
|---|---|---|
| First paint, `/package/umrah-economy-15` | 0.90 vs 0.90 s (runs 902, 903, 902 vs 900, 960, 901) | 0.90 vs 0.90 s |
| First paint, `/` | 0.78 vs 0.90 s (runs 779, 750, 812 vs 902, 960, 901) | 0.78 vs 0.90 s |
| Largest paint, `/package/umrah-economy-15` | 2.70 vs 2.63 s | 2.70 vs 2.63 s |

- **Not exactly the same build:** the earlier run finished before commit `c506e68` (14:46 UTC).
  - Its byte totals on `/package/umrah-economy-15` were 346,987 B (17 requests) and 345,261 B (16), against 346,992 B and 345,291 B here.
  - On `/` the own-file total is the same (1,016,335 B). The folded one was 28 B smaller (1,018,788 B against 1,018,816 B).
- **Pages:** the earlier run also measured `/package/turkey-tour` (first paint 0.92 vs 0.90 s). This re-check measured `/package/baku-tour` instead.

## What the numbers show

On the two package pages measured, the two ways of shipping C7's styles gave the same first paint: 0.90 s with the own file and 0.90 s folded into `site.css` (median of 7, ranges overlap). On `/package/umrah-economy-15` folding was later in 6 of 7 pairs, by 2 to 4 ms in four of them and by 59 ms in two. On `/package/baku-tour` it was later in 4 pairs and earlier in 3.

On the three other pages measured (`/`, `/umrah-packages`, `/visas`), folding made first paint later by 0.12 to 0.15 s (0.90 s against 0.75 to 0.78 s). This happened in all 7 pairs on each page, with no overlap between the ranges.

With its own file, C7 left first paint on the home page where it is today (+0.01 s, ranges overlap). On the two package pages it made first paint 0.16 and 0.19 s later than today (0.96 s against 0.80 and 0.77 s, 5 of 5 pairs, no overlap) and largest paint 0.14 and 0.21 s later (5 of 5 pairs, no overlap). That comparison covers all of C7's changes to those pages, including a 69,193 B footer logo that Chrome fetched only on the C7 page, not the stylesheet alone. The same own-file copy gave 0.90 s on the package pages in comparison A, where it ran first in each pair and the machine load was lower.

Largest paint differed by about 1 ms or less between own file and folded on every page except `/package/umrah-economy-15`. There the folded copy was 0.07 s earlier (median 2.63 against 2.70 s, ranges overlap), with both copies' runs falling near 2.63 s or at 2.685 to 2.706 s. Between today and C7 on the home page, largest paint was 0.08 s later (5.33 against 5.25 s, ranges overlap). Speed index followed first paint. Blocking time varied between 0 and 152 ms from run to run, with no consistent direction between copies.

The first-paint differences of medians on the three other pages (0.12 to 0.15 s) are about the size of one simulated network round trip (0.15 s). As sent, the folded `site.css` (15,239 B) is above the 14,600 bytes that Lighthouse's simulation delivers in a new connection's first round trip. The own-file `site.css` (12,758 B) and today's (12,294 B) are below it. With the own file, a package page loads two render-blocking stylesheets (12,758 + 3,525 B sent).

The earlier 3-run figures were reproduced: the same first paint both ways on `/package/umrah-economy-15`, +0.12 s folded on the home page, and largest paint 2.70 against 2.63 s on `/package/umrah-economy-15`.

The C2 re-check (`c2-own-stylesheet-speed-recheck.md`) found differences of the same size: folding added 0.13 to 0.15 s of first paint on the pages without C2's own file, and the own file added 0.15 s on its own page against today.

Other browser work from the same workflow ran during most pairs of both run sets (see Method). These are lab numbers from local copies, first visits only.

## Per-run first paint, ms (in run order)

| Set | Page | Copy | Runs |
|---|---|---|---|
| A | `/package/umrah-economy-15` | Own file (8217) | 901, 900, 901, 903, 900, 901, 901 |
| A | `/package/umrah-economy-15` | Folded (8241) | 960, 902, 901, 906, 904, 903, 960 |
| A | `/package/baku-tour` | Own file (8217) | 901, 902, 960, 903, 901, 903, 902 |
| A | `/package/baku-tour` | Folded (8241) | 998, 903, 901, 907, 903, 902, 901 |
| A | `/` | Own file (8217) | 810, 751, 755, 810, 750, 804, 782 |
| A | `/` | Folded (8241) | 901, 902, 902, 901, 903, 960, 900 |
| A | `/umrah-packages` | Own file (8217) | 810, 751, 752, 753, 810, 752, 752 |
| A | `/umrah-packages` | Folded (8241) | 901, 902, 901, 960, 902, 906, 900 |
| A | `/visas` | Own file (8217) | 810, 753, 751, 750, 776, 810, 752 |
| A | `/visas` | Folded (8241) | 903, 901, 960, 902, 943, 901, 901 |
| B | `/package/umrah-economy-15` | Today (8201) | 796, 750, 810, 810, 750 |
| B | `/package/umrah-economy-15` | Own file (8217) | 900, 964, 990, 902, 960 |
| B | `/package/baku-tour` | Today (8201) | 810, 751, 753, 775, 810 |
| B | `/package/baku-tour` | Own file (8217) | 960, 901, 960, 901, 981 |
| B | `/` | Today (8201) | 750, 778, 750, 750, 765 |
| B | `/` | Own file (8217) | 810, 759, 751, 761, 789 |

## Raw data

These files are in this session's scratchpad, which can be cleared. The per-run first-paint values above are copied here so that this note stands on its own.

- **Comparison A:** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/c7-lh2/A/compare.json`, with `COMPARE.md`, `run.log` (time-stamped pairs) and `load.log` in the same folder.
- **Comparison B:** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/c7-lh2/B/compare.json`, with the same companion files and `browsers.log` (browser instances every 10 s).
- **Summary:** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/c7-lh2/summary.json`, produced by `analyze.py` in the same folder (the C2 re-check's script, unchanged), with `tables.md`.
- **Diagnostic runs (request lists):** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/c7-lh2/diag/lhr-8201-umrah-economy-15.json`, with `lhr-8217-umrah-economy-15.json` and `lhr-8241-umrah-economy-15.json` in the same folder.
- **Scripts:** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/c7lh2-scripts/run_cmp.sh` (one comparison with time-stamped `run.log` and `load.log`), with `loadsum.py` and `note_tables.py` in the same folder.
- **Folded copy:** `/home/user/mavensflyhtml-c7-fold2`, still served on port 8241 (rig folder `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/rig-c7-fold2`).
