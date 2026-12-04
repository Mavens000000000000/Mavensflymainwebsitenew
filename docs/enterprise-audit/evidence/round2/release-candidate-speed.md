# Round-2 release candidate: lab speed against today (the speed gate)

Measured on 4 December 2026, 03:52 to 04:18 UTC. This note measures and reports, and applies the gate rule set for this check. It does not recommend anything.

**Gate result: NOT PASSED.**
- The rule: no page's largest-paint median may be more than 0.1 s later than today, and no page's first-paint median more than 0.2 s later.
- The largest-paint condition held on all nine pages. The worst was `/package/umrah-economy-15`, +74 ms.
- The first-paint condition held on eight pages and failed on one: on `/visas` the first-paint median was **+209 ms**, 9 ms over the limit.
- An extra set of 5 pairs on `/visas`, run straight afterwards, gave +149 ms. It is reported below as extra data. The gate was applied to the set this check called for, not to the extra set.

## Copies compared

| Port | Copy | Folder and commit | `site.css` raw / sent (gzip) |
|---|---|---|---|
| 8201 | Today's live site | `/home/user/mavensflyhtml-go4`, `05b058f`, clean. Its tree `2b723e2a…` is the same as `origin/main` `c00bbbf` | 66,212 / 12,294 B |
| 8270 | Release candidate | `/home/user/mavensflyhtml-release-r2`, branch `release-r2` at **`d5d8bc7`** (tree `f86d2312…`), clean | 122,076 / 24,683 B |
| 8252 | The earlier all-eight copy (used only in a control) | `/home/user/mavensflyhtml-combo-fold` | 120,354 / 24,111 B |

- **Which build was measured:** the release copy measured is the rebuilt one: `6b443ec` (the four small repairs), then `a25158b` (f2), `04792af` (the eight proposals with the four fixes from the release checks) and `d5d8bc7` (version stamp 20261203.4). It is not the earlier build `9fe9624`, which is now kept as `release-r2-build2`.
- **Served files match the trees:** for all nine pages, the HTML served on each port was byte-identical to the file in that copy's folder. `site.css` and `main.js` served on 8270 were byte-identical to `release-r2`.
- **Read-only:** neither copy was changed. Both are clean before and after the runs.

## Method

- **Tool:** `tool/enterprise_audit/lighthouse_compare.mjs`, unchanged, run from `/home/user/Mavensflymainwebsitenew` with `LH_DIR=$SP/lh`. Versions: Lighthouse 12.8.2, Chrome for Testing 158.0.8127.36 (headless), Node 22.23.5.
- **Settings:** Lighthouse's default mobile settings, performance category only.
  - Simulated throttling: 150 ms round trip, 1.6 Mbit/s, 4x CPU slowdown.
  - Screen: 412 x 823 at 1.75x.
  - Every run starts with an empty cache, so these are first visits.
- **Pages (9):** `/`, `/umrah-packages`, `/hajj-packages`, `/package/umrah-economy-15`, `/visas`, `/book/umrah-economy-15`, `/services`, `/visas/canada`, `/umrah-cost-from-pakistan`.
- **Alternation:** for each page, run 1 on today's copy, then run 1 on the release, then run 2 on each, and so on. Today's copy always ran first in a pair.
- **Runs:** 5 per page per copy, 90 in all. No run failed.
- **Outside requests:** analytics, the tag manager and Firestore were blocked inside Chrome by the tool's 5 URL patterns.
  - In the 18 saved runs, the only request to a host other than 127.0.0.1 was the tag-manager script. Lighthouse blocked it (status -1, 0 bytes).
  - No request was sent to the live site or to any other outside site.
- **Largest-paint element:** `compare.json` does not record which element is the largest paint. After the 90 runs, one extra run per page and copy was made with the same flags and its JSON was kept (`$SP/r2/release2/lh/saved/`, 18 runs). The element and the byte breakdown below come from those runs.
- **Statistics:**
  - The median is the middle of the 5 values. The range in brackets is the lowest to highest run.
  - "Pairs later" counts pairs in which the release's value was more than 0.5 ms higher than today's.
  - Bytes and requests were the same in all 5 runs of each copy and page.
- **Serving:** local nginx, one instance per copy, the same configuration apart from port and folder. Plain HTTP/1.1, gzip. No CDN and no network distance. **Only the differences between copies carry meaning.** The absolute values are not what a visitor on the live site sees.
- **Simulated values come in steps:** Lighthouse's simulator (Lantern) returns first-paint values in steps. On these pages they were about 0.75, 0.81, 0.90 and 0.96 s. One run's value moving one step changes a median by about 60 ms.

`SP=/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad`. Commands:

```
LH_DIR=$SP/lh node tool/enterprise_audit/lighthouse_compare.mjs http://127.0.0.1:8201 http://127.0.0.1:8270 $SP/r2/release2/lh 5 \
  / /umrah-packages /hajj-packages /package/umrah-economy-15 /visas /book/umrah-economy-15 /services /visas/canada /umrah-cost-from-pakistan
node $SP/r2/release2/lh-work/saved.mjs $SP/r2/release2/lh/saved            # one kept run per page and copy
LH_DIR=$SP/lh node tool/enterprise_audit/lighthouse_compare.mjs http://127.0.0.1:8201 http://127.0.0.1:8270 $SP/r2/release2/lh/suppl-visas 5 /visas
LH_DIR=$SP/lh node tool/enterprise_audit/lighthouse_compare.mjs http://127.0.0.1:8252 http://127.0.0.1:8270 $SP/r2/release2/lh/suppl-fold-vs-release 5 /visas /book/umrah-economy-15
```

The drivers that waited for the load and sampled it are `$SP/r2/release2/lh-work/run_main.sh` and `run_suppl.sh`.

### Machine load

The machine has 4 CPUs.
- **Before each set:** the drivers waited until the 1-minute load average was under 1.5. It already was at both starts, so nothing was delayed.
- **Sampling:** every 20 s the load average and the number of Chrome processes were recorded. A second sampler recorded the five busiest processes and whether a browser other than Lighthouse's was running.

| When (UTC) | Samples | 1-minute load: median [lowest-highest] | Most Chrome processes seen |
|---|---|---|---|
| Start of the gate set (03:52:28) | 1 | 0.67 (5 min 1.41, 15 min 1.34) | 7 (another job's browser, see below) |
| Gate set, 90 runs (03:52:29 to 04:08:38) | 49 | 0.81 [0.39-2.31] | 21 |
| Saved runs (04:08:38 to 04:11:51) | 10 | 0.76 [0.44-0.90] | 14 |
| Extra sets (04:12:58 to 04:18:20; load 0.35 at the start) | 17 | 0.68 [0.35-1.48] | 13 |

- **Another job was running at the start of the gate set.** A staff-console screenshot job (`node tool/shots/admin_console_browser.mjs --set scratch --passes 390x844-light`) had a headless browser open (7 processes). It was not started by this check and was not stopped by it.
  - It ran from before the start until between 03:59:34 and 03:59:55.
  - It was mostly idle. In 5 of the 21 samples taken while it ran, its browser was among the busiest processes: about 110 % of one CPU together at 03:57:53, and 19 to 68 % at the other four.
  - That period covered all pairs of `/`, `/umrah-packages`, `/hajj-packages` and `/package/umrah-economy-15`.
  - The pages from `/visas` onward, and both extra sets, ran without it.
- **Load at or above 1.5 (4 samples):**
  - 2.31 at 03:55:29 and 1.78 at 03:55:49, during pairs 3 and 4 of `/umrah-packages`.
  - 1.79 at 03:59:29, during pair 5 of `/package/umrah-economy-15`.
  - 1.61 at 04:00:29, during pair 2 or 3 of `/visas`.
  - During the `/visas` pairs (03:59:42 to 04:01:28) the load was 1.04 to 1.61. The busiest-process samples then show only Lighthouse's own node and Chrome processes.

## Results: today (8201) against the release (8270), 5 runs each

Median [lowest-highest].

| Page | Copy | First paint, s | Largest paint, s | Blocking time, ms | Layout shift | Speed index, s | Bytes transferred | Requests | Score |
|---|---|---|---|---|---|---|---|---|---|
| `/` | Today | 0.76 [0.75-0.78] | 5.25 [5.25-5.33] | 21 [0-60] | 0.000 [0.000-0.000] | 0.76 [0.75-0.78] | 1,015,807 | 26 | 81 [80-81] |
| `/` | Release | 0.90 [0.90-0.90] | 3.30 [3.30-3.30] | 0 [0-82] | 0.000 [0.000-0.000] | 0.90 [0.90-1.08] | 524,289 | 27 | 92 [92-92] |
| `/umrah-packages` | Today | 0.81 [0.75-0.81] | 5.46 [5.40-5.46] | 18 [0-162] | 0.000 [0.000-0.000] | 0.81 [0.75-0.81] | 1,088,439 | 18 | 80 [78-80] |
| `/umrah-packages` | Release | 0.90 [0.90-0.96] | 3.30 [3.30-3.36] | 18 [0-43] | 0.000 [0.000-0.000] | 0.91 [0.90-0.96] | 541,533 | 21 | 92 [92-93] |
| `/hajj-packages` | Today | 0.75 [0.75-0.75] | 3.90 [3.90-3.90] | 0 [0-43] | 0.000 [0.000-0.000] | 0.75 [0.75-0.75] | 525,679 | 14 | 88 [88-88] |
| `/hajj-packages` | Release | 0.90 [0.90-0.96] | 2.85 [2.85-2.91] | 0 [0-0] | 0.000 [0.000-0.000] | 0.90 [0.90-0.96] | 300,875 | 15 | 96 [95-96] |
| `/package/umrah-economy-15` | Today | 0.75 [0.75-0.76] | 2.55 [2.55-2.56] | 0 [0-44] | 0.000 [0.000-0.000] | 0.75 [0.75-0.76] | 273,073 | 14 | 97 [97-97] |
| `/package/umrah-economy-15` | Release | 0.90 [0.90-0.96] | 2.63 [2.63-2.69] | 0 [0-0] | 0.000 [0.000-0.000] | 0.90 [0.90-0.96] | 297,681 | 16 | 97 [97-97] |
| `/visas` | Today | 0.75 [0.75-0.79] | 2.70 [2.70-2.70] | 0 [0-9] | 0.000 [0.000-0.000] | 0.75 [0.75-0.79] | 299,483 | 14 | 96 [96-96] |
| `/visas` | Release | 0.96 [0.90-0.96] | 2.22 [2.10-2.22] | 0 [0-0] | 0.000 [0.000-0.000] | 0.96 [0.90-0.96] | 214,956 | 14 | 99 [99-99] |
| `/book/umrah-economy-15` | Today | 0.75 [0.75-0.81] | 3.98 [3.98-4.11] | 0 [0-30] | 0.000 [0.000-0.000] | 0.75 [0.75-0.81] | 588,258 | 24 | 88 [87-88] |
| `/book/umrah-economy-15` | Release | 0.90 [0.90-0.96] | 3.90 [3.90-4.11] | 0 [0-16] | 0.000 [0.000-0.098] | 0.96 [0.90-1.11] | 543,609 | 25 | 88 [84-88] |
| `/services` | Today | 0.75 [0.75-0.81] | 4.88 [4.88-4.93] | 0 [0-23] | 0.000 [0.000-0.000] | 0.75 [0.75-0.81] | 915,050 | 17 | 82 [82-82] |
| `/services` | Release | 0.90 [0.90-0.90] | 3.08 [3.08-3.08] | 0 [0-2] | 0.000 [0.000-0.000] | 0.90 [0.90-0.90] | 457,706 | 19 | 94 [94-94] |
| `/visas/canada` | Today | 0.75 [0.75-0.81] | 2.48 [2.48-2.56] | 0 [0-0] | 0.000 [0.000-0.000] | 0.75 [0.75-0.81] | 313,640 | 15 | 98 [97-98] |
| `/visas/canada` | Release | 0.90 [0.90-0.90] | 2.10 [2.10-2.10] | 0 [0-0] | 0.000 [0.000-0.000] | 0.90 [0.90-0.90] | 231,359 | 16 | 99 [99-99] |
| `/umrah-cost-from-pakistan` | Today | 0.75 [0.75-0.81] | 3.90 [3.90-3.96] | 0 [0-9] | 0.000 [0.000-0.000] | 0.75 [0.75-0.81] | 524,453 | 14 | 88 [88-88] |
| `/umrah-cost-from-pakistan` | Release | 0.90 [0.90-0.96] | 2.85 [2.85-2.91] | 0 [0-0] | 0.000 [0.000-0.000] | 0.90 [0.90-0.96] | 334,990 | 16 | 96 [95-96] |

### Differences, release minus today

Positive means later or heavier. "Overlap" says whether the two copies' ranges of 5 runs overlap.

| Page | First paint | Overlap | Pairs later | Largest paint | Overlap | Pairs later | Blocking time | Layout shift | Bytes | Requests | Score |
|---|---|---|---|---|---|---|---|---|---|---|---|
| `/` | +141 ms | No | 5 of 5 | −1,951 ms | No | 0 of 5 | −21 ms | 0 | −491,518 | +1 | +11 |
| `/umrah-packages` | +91 ms | No | 5 of 5 | −2,159 ms | No | 0 of 5 | 0 ms | 0 | −546,906 | +3 | +12 |
| `/hajj-packages` | +150 ms | No | 5 of 5 | −1,050 ms (text, see below) | No | 0 of 5 | 0 ms | 0 | −224,804 | +1 | +8 |
| `/package/umrah-economy-15` | +149 ms | No | 5 of 5 | **+74 ms** | No | 5 of 5 | 0 ms | 0 | +24,608 | +2 | 0 |
| `/visas` | **+209 ms** | No | 5 of 5 | −480 ms | No | 0 of 5 | 0 ms | 0 | −84,527 | 0 | +3 |
| `/book/umrah-economy-15` | +151 ms | No | 5 of 5 | −74 ms | Yes | 0 of 5 | 0 ms | 0 (median) | −44,649 | +1 | 0 |
| `/services` | +150 ms | No | 5 of 5 | −1,800 ms | No | 0 of 5 | 0 ms | 0 | −457,344 | +2 | +12 |
| `/visas/canada` | +150 ms | No | 5 of 5 | −375 ms | No | 0 of 5 | 0 ms | 0 | −82,281 | +1 | +1 |
| `/umrah-cost-from-pakistan` | +150 ms | No | 5 of 5 | −1,050 ms | No | 0 of 5 | 0 ms | 0 | −189,463 | +2 | +8 |

### Gate

| Condition | Limit | Worst page | Result |
|---|---|---|---|
| Largest-paint median later than today | at most +100 ms | `/package/umrah-economy-15`, +74 ms (2.63 against 2.55 s) | Met on all 9 pages |
| First-paint median later than today | at most +200 ms | `/visas`, +209 ms (0.96 against 0.75 s) | **Not met on `/visas`**; met on the other 8 pages (+91 to +151 ms) |
| **Gate** | | | **NOT PASSED** |

- **The `/visas` release runs:** four of the five first-paint values were 960 ms and one was 901 ms: 960, 960, 960, 901, 960.
- **Today's `/visas` runs:** 751, 786, 750, 752, 750.

### Layout shift on the booking page

- **Release:** the layout-shift median was 0 on every page and copy. One exception in the range: in 2 of the 5 release runs of `/book/umrah-economy-15` (runs 1 and 5) the layout shift was 0.098. The saved release run of that page also had it (0.0976).
  - **What moved:** in that saved run, Lighthouse names the "Package" field of the booking form (`div.book-layout > form#bookForm > div.wstep > div.field`).
  - **Lighthouse's suggested cause:** "Media element lacking an explicit size", pointing at the footer logo (`picture > img`, `logo-white.webp`, `height="40"`, no width).
- **Today:** 0 in all 5 runs.
- **Earlier evidence:** the same value, 0.0976, was already recorded on the earlier combined copies in control D of the all-eight measurement (`$SP/r2/combo-lh/C2/compare.json`: 1 of 5 runs on combo-fold, 2 of 5 on combo-lean). It was not seen in sets A and B there, nor in the 10 runs of this booking page in the extra set below.
- **Not done:** the cause was not investigated further.

## Largest-paint element (one saved run per page and copy)

| Page | Today | Release |
|---|---|---|
| `/` | banner photo `kaaba-hero.jpg` (`div#page-home > section.hero > div.hero-bg > img`) | banner photo `kaaba-hero-960.avif` (`section.hero > div.hero-bg > picture > img`) |
| `/umrah-packages` | banner photo `kaaba-hero.jpg` | banner photo `kaaba-hero-960.avif` (`picture > img`) |
| `/hajj-packages` | banner photo `kaaba-hero.jpg` | **text:** the introduction paragraph `div.c1-intro > p.lede` ("Hajj from Pakistan is allocated under the Ministry of Religious Affairs (MoRA) …") |
| `/package/umrah-economy-15` | banner photo `madinah.jpg` (`img#dHeroImg`) | banner photo `madinah.jpg` (`img#dHeroImg`), the same file |
| `/visas` | banner photo `visa-paris.jpg` | banner photo `visa-paris.avif` (`picture > img`) |
| `/book/umrah-economy-15` | banner photo `kaaba-card.jpg` (`div#page-book > section.page-hero > div.hero-bg > img`) | banner photo `kaaba-card.jpg`, the same element and file |
| `/services` | banner photo `kaaba-hero.jpg` | banner photo `kaaba-hero-960.avif` (`picture > img`) |
| `/visas/canada` | banner photo `flight-wing.jpg` | banner photo `flight-wing.avif` (`picture > img`) |
| `/umrah-cost-from-pakistan` | banner photo `kaaba-hero.jpg` | banner photo `kaaba-hero-960.avif` (`picture > img`) |

So on `/hajj-packages` the largest-paint figures compare a paragraph of text (release) with a photo (today). On the other eight pages both copies' largest paint is the banner photo.

## Sizes

All sizes are in bytes.
- **`site.css` as sent:** today 12,294; release 24,683. This was measured with `curl --compressed` on the versioned address and counts the body only.
- **As Lighthouse counts it (with headers):** today 12,943; release 25,332.
- **The 14,600 B line:** today's file is below the 14,600 B that Lighthouse's simulation delivers in a new connection's first round trip; the release's file is above it.
- **Render-blocking files:** `site.css` was the only render-blocking file on every page and copy.

Page HTML as sent (gzip):

| Page | `/` | `/umrah-packages` | `/hajj-packages` | `/package/umrah-economy-15` | `/visas` | `/book/umrah-economy-15` | `/services` | `/visas/canada` | `/umrah-cost-from-pakistan` |
|---|---|---|---|---|---|---|---|---|---|
| Today | 8,393 | 7,471 | 7,752 | 6,842 | 5,596 | 7,475 | 6,438 | 6,392 | 6,526 |
| Release | 8,701 | 8,570 | 8,069 | 7,052 | 5,853 | 7,621 | 6,923 | 6,721 | 6,948 |

Files that differ, from the saved runs (Lighthouse transfer size with headers; "none" = not loaded):

| File | Today | Release | Pages |
|---|---|---|---|
| `site.css` | 12,943 | 25,332 | all nine |
| `main.js` | 12,670 | 13,039 | all nine |
| `group-e.js` | 11,661 | 11,818 | all nine |
| `logo.png` becomes `logo.webp` | 61,097 | 37,344 | all nine |
| `kaaba-hero.jpg` becomes `kaaba-hero-960.avif` | 323,761 | 109,478 | `/`, `/umrah-packages`, `/hajj-packages`, `/services`, `/umrah-cost-from-pakistan` |
| `kaaba-card.jpg` becomes `.avif` | 218,899 | 107,326 | `/`, `/umrah-packages`, `/services` (on the booking page it stays `kaaba-card.jpg` on both copies) |
| `kaaba-vip.jpg` becomes `.avif` | 177,823 | 75,954 | `/`, `/umrah-packages` |
| `madinah.jpg` becomes `.avif` | 72,065 | 18,802 | `/`, `/umrah-packages`, `/services` (the package page loads `madinah.jpg` on both copies) |
| `visa-paris.jpg` becomes `.avif` | 99,721 | 25,775 | `/visas`, `/services` |
| `flight-wing.jpg` becomes `.avif` | 43,889 | 6,074 | `/visas/canada`, and `/services` (new there, `.avif` only) |
| `logo-white.png` becomes `logo-white.webp` | 69,193 | 35,236 | booking page, `/visas/canada` |
| `logo-white.webp` (new request) | none | 35,236 | `/umrah-packages`, `/package/umrah-economy-15`, `/umrah-cost-from-pakistan` |
| `tour-istanbul.jpg` (no longer loaded) | 94,254 | none | `/umrah-packages` |
| `r2-c2.js` (new request) | none | 2,839 | `/umrah-packages` |

## Extra sets (not part of the gate)

These ran straight after the gate set and the saved runs, from 04:12:58 to 04:18:20 UTC. The load was 0.35 to 1.48, and no other browser was running.

**Today (8201) against the release (8270), `/visas` only, 5 pairs:**

| Copy | First paint, s | Largest paint, s | Per-run first paint, ms |
|---|---|---|---|
| Today | 0.75 [0.75-0.75] | 2.70 [2.70-2.70] | 750, 751, 752, 750, 751 |
| Release | 0.90 [0.90-0.90] | 2.10 [2.10-2.11] | 901, 901, 900, 904, 900 |

The difference was +149 ms first paint (5 of 5 pairs later) and −600 ms largest paint.

**The earlier all-eight copy (combo-fold, 8252) against the release (8270), 5 pairs, combo-fold first:**

| Page | Copy | First paint, s | Largest paint, s | Bytes |
|---|---|---|---|---|
| `/visas` | combo-fold | 0.90 [0.90-0.96] | 2.10 [2.10-2.22] | 213,934 |
| `/visas` | Release | 0.90 [0.90-0.96] | 2.10 [2.10-2.22] | 214,956 |
| `/book/umrah-economy-15` | combo-fold | 0.90 [0.90-0.90] | 3.23 [3.23-3.45] | 431,028 |
| `/book/umrah-economy-15` | Release | 0.90 [0.90-0.96] | 3.96 [3.90-4.13] | 543,609 |

- **`/visas`:** combo-fold and the release gave the same medians, and each had one run at 0.96 s.
- **Booking page:** the release's largest paint was 734 ms later than combo-fold's, in 5 of 5 pairs. The release loaded 112,581 B more.
  - The reason is in the release's S1 change for the booking pages: every package photograph there is a JPEG again (`kaaba-card.jpg`, 218,899 B, as on today's site).
  - On combo-fold the banner was `kaaba-card.avif` (107,326 B).
- **Layout shift:** 0 in all 20 runs of this set.

## Against the earlier all-eight measurement

The earlier measurement is `round2-combination-speed.md`, set A: today (8201) against combo-fold (8252), 3 December 2026, 5 runs. It covered six of these nine pages. Differences against today in each set, from medians:

| Page | First paint: all-eight (3 Dec) | First paint: release (4 Dec) | Largest paint: all-eight | Largest paint: release | Bytes against today: all-eight | Bytes against today: release |
|---|---|---|---|---|---|---|
| `/` | +114 ms | +141 ms | −1,950 ms | −1,951 ms | −492,540 | −491,518 |
| `/umrah-packages` | +151 ms | +91 ms | −2,100 ms | −2,159 ms | −547,685 | −546,906 |
| `/hajj-packages` | +92 ms | +150 ms | −1,052 ms | −1,050 ms | −225,826 | −224,804 |
| `/package/umrah-economy-15` | +149 ms | +149 ms | +74 ms | +74 ms | +23,586 | +24,608 |
| `/visas` | +150 ms | **+209 ms** | −599 ms | −480 ms | −85,549 | −84,527 |
| `/book/umrah-economy-15` | +120 ms | +151 ms | −754 ms | **−74 ms** | −157,230 | **−44,649** |

- **Same pages, different weight:** on four of the six pages the release is 1,022 B heavier than combo-fold, and on `/umrah-packages` 779 B heavier. The extra bytes are:
  - `site.css` +572 B. The release's `site.css` adds the f2 hint rules, the C1 and C2 fixes and the C6 focus rules.
  - `main.js` +293 B and `group-e.js` +157 B, from the four small repairs. Checked with `curl --compressed`: `group-e.js` is 10,999 B on today's copy and on combo-fold, and 11,156 B on the release.
  - On `/umrah-packages`, `r2-c2.js` is 243 B lighter.
- **Booking page:** it is 112,581 B heavier than combo-fold, for the reason given in the extra sets.
- **The two booking-page differences are not the same kind:**
  - The largest-paint difference against today shrank from −754 to −74 ms. That follows the byte change: the release's booking banner is the same JPEG as today's, and the extra set measured the release 734 ms later than combo-fold on that page.
  - The first-paint differences moved between sets by up to 60 ms in either direction (`/umrah-packages` −60, `/visas` +59, `/hajj-packages` +58). One simulated step is about 60 ms. In the extra sets, `/visas` gave +149 ms against today, and the release and combo-fold gave the same `/visas` medians.

## What the numbers show

- **First paint:** on all nine pages the release showed its first content later than today's site. This happened in every pair of every page, and the two copies' ranges never overlapped.
  - On eight pages the median was 0.09 to 0.15 s later.
  - On `/visas` it was 0.21 s later, which is just over the gate's 0.2 s limit. On that page four of the five release runs landed on the simulator's 0.96 s step instead of 0.90 s.
  - A second set of five pairs on `/visas`, run a few minutes later on a quieter machine, gave 0.15 s later. In a direct comparison, the release and the earlier all-eight copy gave the same `/visas` medians.
  - The release's `site.css` is above the amount Lighthouse's simulation delivers in a connection's first round trip, and today's is below it. `site.css` is the only file that holds up the first paint.
- **Largest paint:** it came sooner than today on eight of the nine pages, and on seven of them in every pair. It was 0.4 to 2.2 s sooner where the banner photo is now sent as AVIF: `/`, `/umrah-packages`, `/services`, `/umrah-cost-from-pakistan`, `/visas`, `/visas/canada`.
  - **`/hajj-packages`:** 1.05 s sooner. There the largest paint on the release is a paragraph of text, not the photo.
  - **`/package/umrah-economy-15`:** 0.07 s later in every pair, inside the gate's 0.1 s. Its banner photo is the same JPEG on both copies, and the release loads 25 KB more in total there.
  - **`/book/umrah-economy-15`:** 0.07 s sooner in the median, and the ranges overlap. Its banner is the same JPEG as today's. This page kept most of its gain in the earlier all-eight measurement. It lost that gain when the release checks made every package photograph on the booking pages a JPEG again.
- **Bytes transferred:** they fell on eight pages, from 45 KB (booking page) to 547 KB (`/umrah-packages`). They rose by 25 KB on `/package/umrah-economy-15`.
- **Lighthouse score:** it went up by 1 to 12 points on seven pages and stayed the same on the package page (97) and the booking page (88).
- **Blocking time:** the median was 0 ms on most rows on both copies. Single runs reached 162 ms on today's copy and 82 ms on the release. No page showed a higher release median.
- **Layout shift:** it was 0 in the median everywhere. On the booking page, 2 of the 5 release runs and the saved release run showed a shift of 0.098, just under the 0.1 that Lighthouse calls good. Today's copy showed none. The earlier all-eight copies showed the same value in 3 of 10 runs of one control set. The extra set of 10 runs of that page showed none.
- **Machine load:** while the first four pages ran, another job's browser was open and sometimes busy. Those pages gave the same directions as the rest, and as the earlier measurement.
- **What these numbers are:** lab numbers from local copies served over HTTP/1.1, first visits only. They are not the live site's timings.

## Per-run values, ms (gate set, run order)

| Page | Copy | First paint | Largest paint | Blocking time | Layout shift |
|---|---|---|---|---|---|
| `/` | Today | 751, 751, 761, 778, 759 | 5251, 5251, 5326, 5251, 5250 | 41, 60, 0, 0, 21 | 0, 0, 0, 0, 0 |
| `/` | Release | 900, 901, 900, 901, 901 | 3300, 3301, 3300, 3301, 3301 | 0, 0, 0, 82, 0 | 0, 0, 0, 0, 0 |
| `/umrah-packages` | Today | 751, 750, 810, 810, 810 | 5401, 5400, 5460, 5460, 5460 | 18, 162, 0, 0, 59 | 0, 0, 0, 0, 0 |
| `/umrah-packages` | Release | 960, 901, 901, 900, 900 | 3360, 3301, 3301, 3300, 3300 | 0, 0, 30, 18, 43 | 0, 0, 0, 0, 0 |
| `/hajj-packages` | Today | 750, 750, 750, 750, 750 | 3900, 3900, 3900, 3900, 3900 | 0, 0, 43, 0, 43 | 0, 0, 0, 0, 0 |
| `/hajj-packages` | Release | 900, 901, 960, 901, 902 | 2850, 2851, 2910, 2851, 2852 | 0, 0, 0, 0, 0 | 0, 0, 0, 0, 0 |
| `/package/umrah-economy-15` | Today | 751, 751, 755, 751, 750 | 2551, 2551, 2555, 2551, 2550 | 5, 0, 0, 0, 44 | 0, 0, 0, 0, 0 |
| `/package/umrah-economy-15` | Release | 960, 900, 900, 900, 960 | 2685, 2625, 2625, 2625, 2685 | 0, 0, 0, 0, 0 | 0, 0, 0, 0, 0 |
| `/visas` | Today | 751, 786, 750, 752, 750 | 2701, 2700, 2700, 2702, 2700 | 0, 0, 0, 0, 9 | 0, 0, 0, 0, 0 |
| `/visas` | Release | 960, 960, 960, 901, 960 | 2220, 2220, 2220, 2102, 2220 | 0, 0, 0, 0, 0 | 0, 0, 0, 0, 0 |
| `/book/umrah-economy-15` | Today | 750, 750, 766, 751, 810 | 3975, 3975, 3975, 3976, 4110 | 1, 0, 0, 30, 0 | 0, 0, 0, 0, 0 |
| `/book/umrah-economy-15` | Release | 901, 901, 960, 901, 960 | 3901, 3901, 3960, 3901, 4110 | 0, 0, 0, 16, 0 | 0.098, 0, 0, 0, 0.098 |
| `/services` | Today | 810, 752, 751, 750, 751 | 4935, 4877, 4876, 4875, 4876 | 0, 0, 0, 0, 23 | 0, 0, 0, 0, 0 |
| `/services` | Release | 900, 901, 900, 901, 902 | 3075, 3076, 3075, 3076, 3077 | 0, 0, 0, 2, 0 | 0, 0, 0, 0, 0 |
| `/visas/canada` | Today | 750, 750, 810, 752, 751 | 2475, 2475, 2565, 2478, 2477 | 0, 0, 0, 0, 0 | 0, 0, 0, 0, 0 |
| `/visas/canada` | Release | 900, 901, 902, 901, 902 | 2100, 2101, 2102, 2102, 2103 | 0, 0, 0, 0, 0 | 0, 0, 0, 0, 0 |
| `/umrah-cost-from-pakistan` | Today | 752, 751, 750, 810, 750 | 3902, 3901, 3900, 3960, 3900 | 0, 9, 0, 0, 0 | 0, 0, 0, 0, 0 |
| `/umrah-cost-from-pakistan` | Release | 901, 901, 900, 900, 960 | 2851, 2851, 2850, 2850, 2910 | 0, 0, 0, 0, 0 | 0, 0, 0, 0, 0 |

Extra-set per-run values, combo-fold then release:

| Page | Copy | First paint | Largest paint |
|---|---|---|---|
| `/visas` | combo-fold | 902, 902, 900, 960, 900 | 2105, 2103, 2100, 2220, 2101 |
| `/visas` | Release | 960, 900, 900, 901, 901 | 2220, 2100, 2100, 2103, 2102 |
| `/book/umrah-economy-15` | combo-fold | 902, 901, 901, 901, 900 | 3227, 3226, 3452, 3226, 3225 |
| `/book/umrah-economy-15` | Release | 900, 960, 900, 900, 924 | 4125, 3960, 4125, 3900, 3900 |

## Not checked

- The live site, HTTP/2, Cloudflare and TLS. The h2 simulation of the earlier note was not repeated.
- Repeat visits with a warm cache.
- Real phones and field data.
- Browsers other than Chromium.
- Pages other than the nine listed.
- Interactions after load. In particular, choosing a package on the booking page was not measured.
- The cause of the 0.098 layout shift on the booking page.

## Raw data

These files are in the session scratchpad, which can be cleared. The per-run values above are copied here so that this note stands on its own.

- **Gate set:**
  - `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/release2/lh/compare.json`.
  - In the same folder: `COMPARE.md` (the tool's own table), `run.log` (time-stamped pairs), `load.log` (load every 20 s), `procs.log` (busiest processes and other browsers) and `analysis.txt`.
- **Saved runs:** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/release2/lh/saved/` (18 Lighthouse JSON files), summarised in `saved-summary.json` one folder up.
- **Extra sets:**
  - `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/release2/lh/suppl-visas/compare.json`.
  - `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/release2/lh/suppl-fold-vs-release/compare.json`.
  - Their logs: `suppl-run.log`, `suppl-load.log` and `suppl-procs.log`, one folder up.
- **Scripts:** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/release2/lh-work/`: `run_main.sh`, `run_suppl.sh`, `sampler.sh`, `sampler2.sh`, `saved.mjs`, `saved_an.mjs` and `analyze.py`.
