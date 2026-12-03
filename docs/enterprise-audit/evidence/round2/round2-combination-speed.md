# Round 2, all eight proposals combined: lab speed against today

Measured on 3 December 2026, 18:29 to 19:09 UTC. This note only measures and reports. It contains no judgement or recommendation.

Question measured: in Lighthouse's slow-phone lab setting, what does the combined round-2 release (all eight proposals: C1 to C7 and S1, with C2 and C7 folded into `site.css`) do to speed, compared with today's site? Two versions of the combined release were measured: as built, and with the lean step (`lean_css.py`) applied to `site.css`.

## Copies compared

| Port | Copy | Folder and commit | `site.css` |
|---|---|---|---|
| 8201 | Today's live site (go4) | `/home/user/mavensflyhtml-go4`, `05b058f`, clean | 66,212 B |
| 8252 | combo-fold: all eight proposals, C2 and C7 folded into `site.css` | `/home/user/mavensflyhtml-combo-fold`: `05b058f` plus the changes written by `combine.py` (order C3, C2, C7, C1, C5, C6, C4, S1, each script run twice) | 120,354 B |
| 8253 | combo-lean: combo-fold plus `lean_css.py` | `/home/user/mavensflyhtml-combo-lean`: same as combo-fold, except `site.css` | 119,003 B |

- **What differs between the two combined copies:** only `site.css`. The lean step removed 46 developer notes that lie outside the blocks the apply scripts write. Both parse to the same 838 rules, and the computed styles were identical in the earlier check (40 comparisons, 0 differences).
- **Heads:** on both combined copies all 174 HTML files have a `<head>` byte-identical to today's. Neither copy has `r2-c2.css` or `r2-c7.css` (both answer 404 on all three ports), so `site.css` is the only stylesheet on every page.
- **Not measured here:** the all-eight copy with C2 and C7 in their own files (combo-all, port 8232). That copy is over the first-round-trip figure too: its `site.css` is 18,799 B as sent by nginx (19,435 B with headers), and on 11 pages it adds a second render-blocking file, `r2-c2.css` (3,924 B) or `r2-c7.css` (3,525 B). So the first-paint difference measured below is the price of the combined release, not of folding. This note does not compare folding with own files; for that comparison, the challenger measured combo-all (8232) against a folded copy (8240) and found first paint tied (for example 903 against 902 ms; `$SP/c2_ruling_check.json`, key `evidence`, question 2).

## Method

- **Tool:** `tool/enterprise_audit/lighthouse_compare.mjs`, unchanged, run from `/home/user/Mavensflymainwebsitenew`. Versions: Lighthouse 12.8.2, Chrome for Testing 158.0.8127.36 (headless), Node 22.23.5.
- **Settings:** Lighthouse's default mobile settings, performance category only.
  - Simulated throttling: 150 ms round trip, 1.6 Mbit/s download, 4x CPU slowdown.
  - Analytics, the tag manager and Firestore were blocked on every copy (5 URL patterns).
  - Every run starts with an empty cache, so these are first visits. Repeat visits were not measured.
- **Pages:** `/`, `/umrah-packages`, `/hajj-packages`, `/package/umrah-economy-15`, `/visas`, and the booking page `/book/umrah-economy-15`, which exists on both copies (the booking pages on both are `umrah-economy-15`, `umrah-executive-10` and `umrah-vip-7`).
- **Alternation:** one comparison at a time. For each page, run 1 on today's copy was followed immediately by run 1 on the combined copy, then run 2 on each, and so on. Within each pair today's copy always ran first.
- **Runs:** 5 per page per copy. No run failed.

  | Run set | Copies | Pages | Runs | Time (UTC) |
  |---|---|---|---|---|
  | A | today (8201) vs combo-fold (8252) | 6 | 60 | 18:29:34 to 18:41:31 |
  | B | today (8201) vs combo-lean (8253) | 6 | 60 | 18:41:31 to 18:52:44 |
  | h2 simulation | today, combo-fold, combo-lean | 2 | 30 page loads, each audited twice | 18:52:44 to 19:00:07 |
  | Control C | combo-fold vs combo-lean | 2 | 20 | 19:00:25 to 19:04:08 |
  | Control D (folder `C2`) | combo-fold vs combo-lean | 1 (booking page) | 10 | 19:06:57 to 19:08:47 |

- **Statistics:** median is the middle value of 5 runs (for the load samples below, with an even count, the mean of the two middle values). The range in brackets is the lowest to highest run. "Pairs later" counts pairs where the combined copy's value was higher by more than 0.5 ms.
- **Serving:** local nginx, one instance per copy, the same configuration apart from port and folder. Plain HTTP/1.1 without TLS, gzip level 6 for HTML, CSS and JS over 1,024 B. No CDN and no network distance.
- **Lab numbers on local copies:** only the differences between copies carry meaning. The absolute values are not what a visitor on the live site sees.

### Machine load

4 CPUs, shared with other work. The 1-minute load average and the number of Chrome processes were sampled every 20 s (one Lighthouse run uses up to about 15 Chrome processes).

| When | Samples | 1-minute load: median [lowest-highest] | Most Chrome processes seen |
|---|---|---|---|
| Just before A (18:29:34) | 1 | 0.82 (5 min 3.21, 15 min 4.80: earlier work still decaying) | 0 |
| During A (after the sample above) | 35 | 1.47 [0.44-8.09] | 15 |
| During B | 34 | 0.89 [0.48-2.55] | 21 |
| During the h2 simulation | 23 | 1.43 [1.05-2.04] | 14 |
| During control C | 12 | 1.40 [0.80-3.42] | 15 |
| During control D (folder `C2`) | 6 | 0.67 [0.44-1.66] | 16 |

- **During A:** from 18:32:34 to 18:34:54 the load was between 4.55 and 8.09 while no more Chrome processes than one Lighthouse run's were running, so other non-browser work was running then. That stretch covered pairs 3 to 5 of `/umrah-packages` and pairs 1 and 2 of `/hajj-packages`. Before it the load was 0.7 to 2.3; after it the load fell back below 2.2 by 18:35:54 and stayed between 0.4 and 2.2.
- **During B:** from 18:44:11 to 18:44:51 there were 19 to 21 Chrome processes, so other browser work ran alongside. That covered pairs 2 to 4 of `/umrah-packages`. The load stayed under 2.6.
- From B onward a sampler recorded the busiest processes whenever the load passed 3.0. It recorded nothing, because the load never passed 3.0 while it ran (it stopped at 19:00).

Commands (`SP=/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad`, `R="/ /umrah-packages /hajj-packages /package/umrah-economy-15 /visas /book/umrah-economy-15"`):

```
LH_DIR=$SP/lh node tool/enterprise_audit/lighthouse_compare.mjs http://127.0.0.1:8201 http://127.0.0.1:8252 $SP/r2/combo-lh/A 5 $R
LH_DIR=$SP/lh node tool/enterprise_audit/lighthouse_compare.mjs http://127.0.0.1:8201 http://127.0.0.1:8253 $SP/r2/combo-lh/B 5 $R
bash $SP/r2/combo-lh/work/h2_whatif.sh $SP/r2/combo-lh/H2 5 http://127.0.0.1:8201 / http://127.0.0.1:8252 / http://127.0.0.1:8253 / \
     http://127.0.0.1:8201 /umrah-packages http://127.0.0.1:8252 /umrah-packages http://127.0.0.1:8253 /umrah-packages
LH_DIR=$SP/lh node tool/enterprise_audit/lighthouse_compare.mjs http://127.0.0.1:8252 http://127.0.0.1:8253 $SP/r2/combo-lh/C 5 / /umrah-packages
LH_DIR=$SP/lh node tool/enterprise_audit/lighthouse_compare.mjs http://127.0.0.1:8252 http://127.0.0.1:8253 $SP/r2/combo-lh/C2 5 /book/umrah-economy-15
```

The driver that ran A, B and the h2 simulation in sequence, with the load sampling, is `$SP/r2/combo-lh/work/run_all.sh`.

## Sizes

### `site.css`

How the bytes were measured: `curl -s -o /dev/null -w '%{size_download}'` on `/assets/css/site.css?v=20261203.3` on each port, with and without `--compressed`. This counts the body only. The "as transferred" column is Lighthouse's own transfer size for the file, which includes the response headers.

| Copy | Raw | Sent (gzip -6 by nginx) | As transferred (Lighthouse, with headers) | Against the 14,600 B first-round-trip figure |
|---|---|---|---|---|
| Today (8201) | 66,212 | 12,294 | 12,943 | below |
| combo-fold (8252) | 120,354 | 24,111 | 24,760 | above |
| combo-lean (8253) | 119,003 | 23,570 | 24,219 | above |
| For comparison, not measured here: combo-all, C2 and C7 in own files (8232) | 95,669 | 18,799 | 19,435 | above (and `r2-c2.css` or `r2-c7.css` on 11 pages) |

- The lean step makes `site.css` 1,351 B smaller raw and 541 B smaller as sent.
- **The 14,600-byte figure:** Lighthouse's simulation delivers at most 10 x 1,460 = 14,600 bytes in the first round trip of a new connection (Lantern `TCPConnection`: `INITIAL_CONGESTION_WINDOW = 10`, `TCP_SEGMENT_SIZE = 1460`).
- **Render-blocking files (Lighthouse):** `site.css` was the only render-blocking file on every page and every copy.

### Page HTML (sent, gzip)

| Page | Today | Both combined copies | Difference |
|---|---|---|---|
| `/` | 8,393 | 8,701 | +308 |
| `/umrah-packages` | 7,471 | 8,570 | +1,099 |
| `/hajj-packages` | 7,752 | 8,069 | +317 |
| `/package/umrah-economy-15` | 6,842 | 7,052 | +210 |
| `/visas` | 5,596 | 5,853 | +257 |
| `/book/umrah-economy-15` | 7,475 | 7,635 | +160 |

The two combined copies serve byte-identical HTML.

### What makes up the byte differences

From one saved run per page and copy (the h2-simulation runs for `/` and `/umrah-packages`, one extra saved run each for the other four pages). Transfer sizes in bytes, with headers.

| File | Today | combo-fold | Pages |
|---|---|---|---|
| `site.css` | 12,943 | 24,760 | all six |
| `main.js` | 12,670 | 12,746 | all six |
| home banner photo: `kaaba-hero.jpg` becomes `kaaba-hero-960.avif` | 323,761 | 109,478 | `/`, `/umrah-packages`, `/hajj-packages` |
| `kaaba-card.jpg` becomes `.avif` | 218,899 | 107,326 | `/`, `/umrah-packages`, booking page |
| `kaaba-vip.jpg` becomes `.avif` | 177,823 | 75,954 | `/`, `/umrah-packages` |
| `madinah.jpg` becomes `.avif` | 72,065 | 18,802 | `/`, `/umrah-packages` (the package page still loads `madinah.jpg` as its banner photo) |
| `visa-paris.jpg` becomes `.avif` | 99,721 | 25,775 | `/visas` |
| `logo.png` becomes `logo.webp` | 61,097 | 37,344 | all six |
| `logo-white.png` becomes `logo-white.webp` | 69,193 | 35,236 | booking page |
| `logo-white.webp` (new request) | none | 35,236 | `/umrah-packages`, `/package/umrah-economy-15` |
| `tour-istanbul.jpg` (no longer loaded) | 94,254 | none | `/umrah-packages` |
| `r2-c2.js` (new request) | none | 3,082 | `/umrah-packages` |
| inline SVG `data:` images (new requests, 0 B on the wire) | none | 1 or 2 | five pages |

combo-lean differs from combo-fold only in `site.css` (24,219 instead of 24,760).

## Comparison A: today (8201) vs combo-fold (8252), 5 runs

Median [lowest-highest]. "Main picture" is Lighthouse's largest contentful paint: the banner photo, except on the combined `/hajj-packages`, where it is a text paragraph (see What the numbers show). Bytes and requests were the same in every run of a copy.

| Page | Copy | First paint, s | Main picture, s | Blocking time, ms | Bytes transferred | Requests | Score |
|---|---|---|---|---|---|---|---|
| `/` | Today | 0.79 [0.75-0.81] | 5.25 [5.25-5.38] | 0 [0-43] | 1,015,807 | 26 | 81 [80-81] |
| `/` | combo-fold | 0.90 [0.90-0.90] | 3.30 [3.30-3.30] | 0 [0-8] | 523,267 | 27 | 92 [92-92] |
| `/umrah-packages` | Today | 0.75 [0.75-0.81] | 5.31 [5.25-5.40] | 0 [0-5] | 1,088,439 | 18 | 80 [79-81] |
| `/umrah-packages` | combo-fold | 0.90 [0.90-0.96] | 3.21 [3.15-3.36] | 0 [0-0] | 540,754 | 21 | 93 [92-94] |
| `/hajj-packages` | Today | 0.81 [0.75-0.81] | 3.90 [3.81-3.96] | 56 [0-60] | 525,679 | 14 | 88 [88-89] |
| `/hajj-packages` | combo-fold | 0.90 [0.90-0.91] | 2.85 [2.85-2.86] | 0 [0-0] | 299,853 | 15 | 96 [96-96] |
| `/package/umrah-economy-15` | Today | 0.75 [0.75-0.81] | 2.55 [2.55-2.61] | 0 [0-0] | 273,073 | 14 | 97 [97-97] |
| `/package/umrah-economy-15` | combo-fold | 0.90 [0.90-0.90] | 2.63 [2.63-2.63] | 0 [0-0] | 296,659 | 16 | 97 [97-97] |
| `/visas` | Today | 0.75 [0.75-0.75] | 2.70 [2.70-2.70] | 0 [0-0] | 299,483 | 14 | 96 [96-96] |
| `/visas` | combo-fold | 0.90 [0.90-0.91] | 2.10 [2.10-2.11] | 0 [0-65] | 213,934 | 14 | 99 [99-99] |
| `/book/umrah-economy-15` | Today | 0.78 [0.75-0.81] | 3.98 [3.98-4.11] | 41 [0-77] | 588,258 | 24 | 87 [87-88] |
| `/book/umrah-economy-15` | combo-fold | 0.90 [0.90-0.90] | 3.23 [3.23-3.23] | 0 [0-0] | 431,028 | 25 | 93 [93-93] |

Differences, combo-fold minus today (positive = later or heavier):

| Page | First paint, difference of medians | Ranges overlap? | Pairs later | Main picture, difference of medians | Ranges overlap? | Pairs later | Blocking time, difference of medians | Bytes, difference |
|---|---|---|---|---|---|---|---|---|
| `/` | +114 ms | No | 5 of 5 | -1,950 ms | No | 0 of 5 | 0 ms | -492,540 |
| `/umrah-packages` | +151 ms | No | 5 of 5 | -2,100 ms | No | 0 of 5 | 0 ms | -547,685 |
| `/hajj-packages` | +92 ms | No | 5 of 5 | -1,052 ms | No | 0 of 5 | -56 ms | -225,826 |
| `/package/umrah-economy-15` | +149 ms | No | 5 of 5 | +74 ms | No | 5 of 5 | 0 ms | +23,586 |
| `/visas` | +150 ms | No | 5 of 5 | -599 ms | No | 0 of 5 | 0 ms | -85,549 |
| `/book/umrah-economy-15` | +120 ms | No | 5 of 5 | -754 ms | No | 0 of 5 | -41 ms | -157,230 |

## Comparison B: today (8201) vs combo-lean (8253), 5 runs

| Page | Copy | First paint, s | Main picture, s | Blocking time, ms | Bytes transferred | Requests | Score |
|---|---|---|---|---|---|---|---|
| `/` | Today | 0.79 [0.75-0.80] | 5.25 [5.25-5.33] | 21 [0-61] | 1,015,807 | 26 | 81 [80-81] |
| `/` | combo-lean | 0.90 [0.90-0.90] | 3.30 [3.30-3.30] | 0 [0-100] | 522,726 | 27 | 92 [92-92] |
| `/umrah-packages` | Today | 0.75 [0.75-0.81] | 5.40 [5.40-5.46] | 0 [0-11] | 1,088,439 | 18 | 80 [80-80] |
| `/umrah-packages` | combo-lean | 0.96 [0.90-0.97] | 3.30 [3.30-3.36] | 67 [0-94] | 540,213 | 21 | 92 [92-92] |
| `/hajj-packages` | Today | 0.75 [0.75-0.76] | 3.90 [3.90-3.90] | 9 [0-58] | 525,679 | 14 | 88 [88-88] |
| `/hajj-packages` | combo-lean | 0.90 [0.90-0.90] | 2.85 [2.85-2.85] | 0 [0-0] | 299,312 | 15 | 96 [96-96] |
| `/package/umrah-economy-15` | Today | 0.75 [0.75-0.81] | 2.55 [2.55-2.61] | 0 [0-20] | 273,073 | 14 | 97 [97-97] |
| `/package/umrah-economy-15` | combo-lean | 0.90 [0.90-0.90] | 2.63 [2.63-2.63] | 0 [0-0] | 296,118 | 16 | 97 [97-97] |
| `/visas` | Today | 0.75 [0.75-0.75] | 2.70 [2.70-2.70] | 0 [0-33] | 299,483 | 14 | 96 [96-96] |
| `/visas` | combo-lean | 0.90 [0.90-0.96] | 2.10 [2.10-2.22] | 0 [0-0] | 213,393 | 14 | 99 [99-99] |
| `/book/umrah-economy-15` | Today | 0.75 [0.75-0.81] | 3.98 [3.98-4.11] | 0 [0-37] | 588,258 | 24 | 88 [87-88] |
| `/book/umrah-economy-15` | combo-lean | 0.90 [0.90-0.98] | 3.45 [3.23-3.45] | 0 [0-21] | 430,487 | 25 | 91 [91-93] |

Differences, combo-lean minus today:

| Page | First paint, difference of medians | Ranges overlap? | Pairs later | Main picture, difference of medians | Ranges overlap? | Pairs later | Blocking time, difference of medians | Bytes, difference |
|---|---|---|---|---|---|---|---|---|
| `/` | +107 ms | No | 5 of 5 | -1,951 ms | No | 0 of 5 | -21 ms | -493,081 |
| `/umrah-packages` | +208 ms | No | 5 of 5 | -2,098 ms | No | 0 of 5 | +67 ms | -548,226 |
| `/hajj-packages` | +150 ms | No | 5 of 5 | -1,049 ms | No | 0 of 5 | -9 ms | -226,367 |
| `/package/umrah-economy-15` | +146 ms | No | 5 of 5 | +71 ms | No | 5 of 5 | 0 ms | +23,045 |
| `/visas` | +150 ms | No | 5 of 5 | -599 ms | No | 0 of 5 | 0 ms | -86,090 |
| `/book/umrah-economy-15` | +152 ms | No | 5 of 5 | -525 ms | No | 0 of 5 | 0 ms | -157,771 |

## Controls: combo-fold vs combo-lean directly

B differs from A on two pages beyond the 541 B of `site.css`: `/umrah-packages` (first paint 0.96 against 0.90 s, blocking time 67 against 0 ms) and the booking page (main picture 3.45 against 3.23 s). The two combined copies were then run against each other, fold first in each pair.

| Page | Copy | First paint, s | Main picture, s | Blocking time, ms | Speed index, s |
|---|---|---|---|---|---|
| `/` | combo-fold | 0.90 [0.90-0.96] | 3.30 [3.23-3.36] | 0 [0-148] | 0.90 [0.90-0.96] |
| `/` | combo-lean | 0.90 [0.90-0.96] | 3.30 [3.30-3.36] | 0 [0-103] | 0.90 [0.90-1.38] |
| `/umrah-packages` | combo-fold | 0.90 [0.90-0.96] | 3.30 [3.30-3.36] | 69 [0-93] | 1.23 [0.90-1.26] |
| `/umrah-packages` | combo-lean | 0.92 [0.90-0.92] | 3.30 [3.30-3.30] | 84 [73-88] | 1.27 [1.25-1.30] |
| `/book/umrah-economy-15` | combo-fold | 0.90 [0.90-0.96] | 3.38 [3.29-3.45] | 0 [0-0] | |
| `/book/umrah-economy-15` | combo-lean | 0.90 [0.90-0.96] | 3.23 [3.15-3.29] | 0 [0-0] | |

- On `/umrah-packages`, combo-fold here showed blocking time of 0 to 93 ms (median 69) and speed index up to 1.26 s, where in A it had 0 ms in all 5 runs and a median speed index of 0.94 s. The blocking time and speed index of the combined `/umrah-packages` vary from set to set by that much.
- On the booking page the main picture ranged from 3.15 to 3.45 s across the combined copies' runs. In this control combo-fold was the slower of the two, the reverse of A against B.
- No difference between fold and lean held in the same direction in both sets.

## h2 simulation (not a live measurement)

**This is a simulation.** The live site is served over HTTP/2 behind Cloudflare. The local copies are served over HTTP/1.1. No request was made to the live site. Instead, Lighthouse's own simulator (Lantern) was re-run on recorded page loads with one field changed, in the way the challenger did it (`$SP/r2/c2-alt/work/h2_whatif.sh`, copied unchanged to `$SP/r2/combo-lh/work/h2_whatif.sh`):

1. Lighthouse loads the page once and saves the recording (`--gather-mode`).
2. Lighthouse audits that recording as it is ("as recorded", HTTP/1.1).
3. In a copy of the recording, the `protocol` field of every response from the local copy is set to `h2` (17, 18 or 23 responses per load), and Lighthouse audits that copy (`--audit-mode`).

Both audits use the same page load, so the only input that differs is the protocol. Lantern then models one shared, multiplexed connection to the site instead of HTTP/1.1's several connections. It does not model Cloudflare's edge, TLS (the local copies use plain HTTP, so neither audit includes a TLS handshake), the live network, real HTTP/2 prioritisation or HTTP/3.

Runs: 5 page loads per copy and page. For each run number the loads went in the order today, combo-fold, combo-lean on `/`, then the same on `/umrah-packages`.

| Page | Copy | First paint as recorded (HTTP/1.1), s | First paint, simulated h2, s | Main picture as recorded, s | Main picture, simulated h2, s | Bytes |
|---|---|---|---|---|---|---|
| `/` | Today | 0.77 [0.75-0.81] | 0.77 [0.75-0.80] | 5.25 [5.25-5.38] | 3.90 [3.83-3.94] | 1,015,807 |
| `/` | combo-fold | 0.90 [0.90-0.96] | 0.90 [0.90-0.93] | 3.30 [3.30-3.36] | 2.70 [2.70-2.77] | 523,267 |
| `/` | combo-lean | 0.90 [0.90-0.90] | 0.90 [0.90-0.90] | 3.30 [3.30-3.30] | 2.70 [2.70-2.83] | 522,726 |
| `/umrah-packages` | Today | 0.75 [0.75-0.81] | 0.75 [0.75-0.78] | 5.40 [5.40-5.46] | 3.75 [3.75-3.78] | 1,088,439 |
| `/umrah-packages` | combo-fold | 0.90 [0.90-0.98] | 0.90 [0.90-0.95] | 3.30 [3.30-3.36] | 2.73 [2.70-2.87] | 540,754 |
| `/umrah-packages` | combo-lean | 0.90 [0.90-0.96] | 0.90 [0.90-0.93] | 3.30 [3.30-3.36] | 2.83 [2.70-2.85] | 540,213 |

Differences against today, difference of medians (in every row the combined copy was later on first paint, and earlier on main picture, in 5 of 5 runs, and the ranges did not overlap):

| Page | Copy | First paint, as recorded | First paint, simulated h2 | Main picture, as recorded | Main picture, simulated h2 |
|---|---|---|---|---|---|
| `/` | combo-fold | +136 ms | +135 ms | -1,949 ms | -1,199 ms |
| `/` | combo-lean | +135 ms | +134 ms | -1,951 ms | -1,200 ms |
| `/umrah-packages` | combo-fold | +151 ms | +150 ms | -2,098 ms | -1,020 ms |
| `/umrah-packages` | combo-lean | +150 ms | +150 ms | -2,098 ms | -916 ms |

- Setting the protocol to h2 changed first paint by at most 30 ms on any copy, and left the first-paint difference against today the same (+134 to +150 ms).
- It brought the main picture forward on every copy (today by 1.35 to 1.65 s, the combined copies by 0.47 to 0.60 s), so the main-picture gain of the combined copies over today was smaller under h2 (0.92 to 1.20 s instead of 1.95 to 2.10 s).

## What the numbers show

On all six pages measured, first paint was later on the combined release than today: by 0.09 to 0.15 s with combo-fold and 0.11 to 0.21 s with combo-lean (medians; 0.90 s against 0.75 to 0.81 s in most rows). This happened in every pair of every page, and no ranges overlapped. In the h2 simulation the first-paint difference on `/` and `/umrah-packages` was the same as over HTTP/1.1 (+0.13 to +0.15 s). The differences are about the size of one simulated round trip (0.15 s). Today's `site.css` (12,943 B as transferred) is below the 14,600 bytes that Lighthouse's simulation delivers in a new connection's first round trip, and both combined `site.css` files (24,760 and 24,219 B) are above it. `site.css` is the only render-blocking file on every page and copy.

The largest paint came sooner on five of the six pages, in every pair: by about 1.95 s on `/`, 2.1 s on `/umrah-packages`, 0.6 s on `/visas` and 0.5 to 0.75 s on the booking page, where it is the banner photo on both copies, and by 1.05 s on `/hajj-packages`, where on the combined copy it is a paragraph of text, not a picture (see below). On `/package/umrah-economy-15` it appeared 0.07 s later, in every pair. That page still loads its banner photo as `madinah.jpg`, and it loads 23 KB more in total than today (the larger `site.css` and a new `logo-white.webp`). In the h2 simulation the main-picture gain on `/` and `/umrah-packages` was smaller (0.9 to 1.2 s) but kept its direction.

On `/hajj-packages` the element Lighthouse reported as the largest paint changed: today it is the banner photo (`section.page-hero > div.hero-bg > img`), and on combo-fold (checked in one saved run per copy; `compare.json` does not record the element) it is the introduction paragraph that C1 moves below the banner (`div.c1-intro > p.lede`). The figures in the "Main picture" column for that page therefore compare text with a photo, and only four pages show a picture arriving sooner.

Bytes transferred fell on five of the six pages, by 86 KB on `/visas` up to 548 KB on `/umrah-packages`, nearly all from photographs and logos sent in smaller formats. They rose by 23 KB on `/package/umrah-economy-15`. The Lighthouse score went up on five pages (by 3 to 13 points) and stayed at 97 on the package page.

Blocking time was 0 ms in the median on most rows. Single runs reached 77 ms on today's copy and 148 ms on the combined copies. Medians above 0 ms were seen on today's `/hajj-packages` (56 and 9 ms), today's booking page in A (41 ms) and today's `/` in B (21 ms), and on the combined `/umrah-packages` in set B and control C (67 to 84 ms). In set A the combined `/umrah-packages` had 0 ms in all 5 runs, so on that page the direction against today was not the same in A and B.

The lean step changed `site.css` by 541 B as sent. Between combo-fold and combo-lean no difference held in the same direction across sets, and both crossed the 14,600-byte line by a similar margin.

During set A the machine was busy with other work between 18:32:34 and 18:34:54 (load 4.55 to 8.09), and during set B other browser work ran from 18:44:11 to 18:44:51. The rows for those pages (`/umrah-packages`, `/hajj-packages`) gave the same directions as the rest.

These are lab numbers from local copies, first visits only. The h2 figures are a simulation on recorded loads, not a measurement of the live site.

## Per-run values, ms (in run order)

| Set | Page | Copy | First paint | Main picture |
|---|---|---|---|---|
| A | `/` | Today | 810, 776, 788, 791, 751 | 5385, 5326, 5251, 5251, 5251 |
| A | `/` | combo-fold | 902, 903, 902, 903, 901 | 3302, 3303, 3302, 3303, 3301 |
| A | `/umrah-packages` | Today | 751, 750, 751, 810, 810 | 5251, 5400, 5251, 5310, 5310 |
| A | `/umrah-packages` | combo-fold | 960, 900, 960, 902, 901 | 3360, 3150, 3210, 3302, 3151 |
| A | `/hajj-packages` | Today | 810, 810, 754, 750, 810 | 3810, 3960, 3904, 3900, 3960 |
| A | `/hajj-packages` | combo-fold | 900, 900, 902, 903, 909 | 2850, 2850, 2852, 2853, 2859 |
| A | `/package/umrah-economy-15` | Today | 752, 752, 810, 751, 810 | 2552, 2552, 2610, 2551, 2610 |
| A | `/package/umrah-economy-15` | combo-fold | 901, 904, 902, 901, 903 | 2626, 2629, 2627, 2626, 2628 |
| A | `/visas` | Today | 751, 751, 755, 751, 751 | 2701, 2701, 2705, 2701, 2701 |
| A | `/visas` | combo-fold | 907, 901, 901, 901, 902 | 2114, 2102, 2101, 2102, 2103 |
| A | `/book/umrah-economy-15` | Today | 781, 752, 810, 810, 759 | 3977, 3977, 4110, 4110, 3980 |
| A | `/book/umrah-economy-15` | combo-fold | 904, 901, 900, 901, 903 | 3229, 3226, 3225, 3226, 3228 |
| B | `/` | Today | 795, 750, 794, 782, 804 | 5251, 5325, 5250, 5252, 5252 |
| B | `/` | combo-lean | 902, 901, 903, 901, 901 | 3302, 3301, 3303, 3301, 3301 |
| B | `/umrah-packages` | Today | 810, 751, 810, 750, 752 | 5460, 5401, 5460, 5400, 5402 |
| B | `/umrah-packages` | combo-lean | 902, 904, 971, 960, 973 | 3302, 3304, 3305, 3360, 3301 |
| B | `/hajj-packages` | Today | 752, 751, 762, 751, 752 | 3902, 3901, 3900, 3901, 3902 |
| B | `/hajj-packages` | combo-lean | 900, 905, 902, 902, 902 | 2850, 2855, 2852, 2852, 2852 |
| B | `/package/umrah-economy-15` | Today | 755, 750, 810, 750, 810 | 2555, 2550, 2610, 2550, 2610 |
| B | `/package/umrah-economy-15` | combo-lean | 903, 901, 900, 901, 901 | 2628, 2626, 2625, 2626, 2626 |
| B | `/visas` | Today | 750, 751, 754, 752, 751 | 2700, 2701, 2704, 2702, 2701 |
| B | `/visas` | combo-lean | 900, 902, 901, 901, 960 | 2101, 2105, 2101, 2102, 2220 |
| B | `/book/umrah-economy-15` | Today | 750, 751, 750, 810, 750 | 3975, 3976, 3975, 4110, 3975 |
| B | `/book/umrah-economy-15` | combo-lean | 983, 902, 909, 901, 900 | 3285, 3453, 3234, 3451, 3450 |
| h2 sim | `/` | Today, as recorded / h2 | 801, 810, 766, 750, 762 / 801, 780, 766, 750, 762 | 5251, 5385, 5250, 5250, 5326 / 3942, 3855, 3900, 3825, 3900 |
| h2 sim | `/` | combo-fold, as recorded / h2 | 960, 960, 902, 903, 901 / 930, 930, 901, 901, 900 | 3360, 3360, 3302, 3303, 3301 / 2730, 2773, 2701, 2701, 2700 |
| h2 sim | `/` | combo-lean, as recorded / h2 | 902, 900, 901, 901, 901 / 901, 900, 900, 900, 900 | 3302, 3300, 3301, 3301, 3301 / 2747, 2832, 2700, 2700, 2700 |
| h2 sim | `/umrah-packages` | Today, as recorded / h2 | 810, 750, 770, 750, 752 / 780, 750, 770, 750, 751 | 5460, 5400, 5400, 5400, 5402 / 3780, 3750, 3750, 3750, 3751 |
| h2 sim | `/umrah-packages` | combo-fold, as recorded / h2 | 960, 902, 981, 901, 902 / 930, 901, 951, 900, 901 | 3360, 3302, 3360, 3301, 3302 / 2730, 2724, 2865, 2700, 2807 |
| h2 sim | `/umrah-packages` | combo-lean, as recorded / h2 | 960, 905, 902, 902, 901 / 930, 902, 901, 901, 901 | 3360, 3305, 3302, 3302, 3301 / 2845, 2839, 2701, 2834, 2814 |

## Raw data

These files are in this session's scratchpad, which can be cleared. The per-run values above are copied here so that this note stands on its own.

- **Set A:** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/combo-lh/A/compare.json`, with `COMPARE.md`, `run.log` (time-stamped pairs) and `load.log` in the same folder.
- **Set B:** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/combo-lh/B/compare.json`, with the same companion files.
- **h2 simulation:** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/combo-lh/H2/` (`h1-*.json` as recorded, `h2-*.json` with the protocol set to h2, `h2_whatif.log`, `load.log`).
- **Controls:** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/combo-lh/C/compare.json` and `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/combo-lh/C2/compare.json`, each with `run.log` and `load.log`.
- **Saved single runs for the byte breakdown:** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/combo-lh/R/`.
- **Scripts and summaries:** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/combo-lh/work/` (`run_all.sh`, `h2_whatif.sh`, `analyze.py`, `resdiff.py`, `sizes.py`). The summary tables are in `analysis.txt`, and the load before the runs is in `load_before.txt`, both in `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/combo-lh/`.
