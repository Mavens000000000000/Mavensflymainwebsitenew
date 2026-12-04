# Round-2 release: lab speed of the final build against today (the speed gate)

This note holds the lab speed measurements of the round-2 release against today's site, all on 4 December 2026. It reports them and applies the gate rule set for this check. It does not recommend anything. All figures are Lighthouse lab numbers from Chromium on local copies.

The gate rule: no page's largest-paint median may be more than 0.1 s later than today, and no page's first-paint median more than 0.2 s later.

**Final build `539b8b9` (10:08 to 10:26 UTC, 7 pages, 5 alternated pairs): gate NOT PASSED on 1 of the 7 pages, `/book/umrah-vip-7`.** Details in 'After the third fix round' below.
- Largest paint: met on all 7 pages. The release was sooner than today on every page and in every pair, by 0.15 s (`/book/umrah-executive-10`) to 2.09 s (`/`).
- First paint: `/book/umrah-vip-7` was **+208 ms** (0.96 against 0.75 s), 8 ms over the limit. The other 6 pages were +90 to +154 ms.
- `/book/umrah-vip-7` missed by less than 30 ms, so the extra set of 5 pairs ran straight afterwards: +145 ms there. As in the first measurement, the gate uses the first set; the extra set is reported only.
- Layout shift: 0 in all 35 runs of the final build, including the three booking pages.
- The other eight pages of the 11-page gate below were not measured again on `539b8b9`. Their HTML is unchanged from `dfb076e`; they load the 152 B larger `site.css` and the changed `main.js`.

**Earlier build `dfb076e` (06:27 to 06:51 UTC, 11 pages): gate PASSED**, on the 9 promised pages and on all 11. The sections from 'Copies compared' to 'Per-run values' describe that set:
- Largest paint: the worst page was `/package/umrah-economy-15`, **+76 ms** (2.63 against 2.55 s). The other 10 pages were 0.38 to 2.10 s sooner than today.
- First paint: the worst pages were `/hajj-packages`, `/package/umrah-economy-15` and `/package/turkey-tour`, **+151 ms**. All 11 pages were 91 to 151 ms later than today.
- No page missed the gate, and none came within 30 ms of a limit, so no extra set of pairs was run.

The first measurement of 4 December (build `d5d8bc7`, which did not pass) is kept in short form near the end of this note.

## After the third fix round: the final build against today (4 December 2026, 10:08 to 10:26 UTC)

The final build **`539b8b9`** (tree `fbcbcd56…`, local branch `release-r2`) was measured against today's site on the pages this round changed and two controls. The changes from `dfb076e` are in five files: the three booking pages, `main.js` and `site.css` (see 'Later build' below).

- **Pages (7):** the three booking pages `/book/umrah-economy-15`, `/book/umrah-executive-10` and `/book/umrah-vip-7` (card in the HTML; `site.css`); `/destinations` (the C6 page-note spacing); `/guides/rawdah-permit` (the C6 guide-footer focus rule). Controls: `/` and `/visas`, whose HTML did not change.
- **Copies:** 8201 serves today's site, `/home/user/mavensflyhtml-go4` at `05b058f`, tree `2b723e2a…`, the same as `origin/main` `c00bbbf`. 8270 serves `/home/user/mavensflyhtml-release-r2` at `539b8b9`. Both were clean before and after. Before the runs, the HTML served on each port for all 7 pages, and `site.css` and `main.js`, were byte-identical to the copy's files. `site.css` as sent: today 12,294 B, release 24,957 B. `main.js` as sent: today 12,008 B, release 12,376 B.
- **Tool and settings:** as in 'Method' below. `tool/enterprise_audit/lighthouse_compare.mjs`, unchanged, `LH_DIR=$SP/lh`, Lighthouse 12.8.2, Chrome 158 headless, Node 22.23.5, default mobile settings, performance only. 5 alternated pairs per page, today first in each pair. `HTTPS_PROXY=http://127.0.0.1:9`, so Chrome could reach only 127.0.0.1. In the 14 saved runs, the only request to another host was the tag-manager script, blocked by Lighthouse (status −1, 0 bytes). No run failed.
- **Largest-paint element:** one extra run per page and copy, with its JSON kept (14 runs), after the 70 runs.
- **Extra set:** a page that misses a limit by less than 30 ms gets one more set of 5 pairs straight afterwards. This happened for `/book/umrah-vip-7`. The gate uses the first set.

### Machine load

- **Pause file:** `$SP/console/b01/SPEED_RUNNING` created at 10:07:10, before anything else, and removed by the driver's `trap` at 10:26:32. Confirmed gone afterwards.
- **Waiting for a quiet machine:** 1-minute load 0.62 at 10:07:10 and 0.41 at 10:08:10; the runs started at 10:08:10. Before the extra set: 0.36 at 10:23:42 and 0.13 at 10:24:42.
- **Sampling:** the load every 20 s from 10:07:10 (59 samples), and the five busiest processes every 20 s once the runs started (55 samples). No headless browser other than Lighthouse's Chrome was seen in any sample. The console job did not appear among the busiest processes; apart from Lighthouse's node and Chrome processes, no process was above 15 % of a CPU.

| When (UTC) | Samples | 1-minute load: median [lowest-highest] | Samples at or above 1.0 / 1.5 | Most Chrome processes seen |
|---|---|---|---|---|
| Wait (10:07:10 to 10:08:10) | 3 | 0.45 [0.32-0.62] | 0 / 0 | 0 |
| Main set, 70 runs (10:08:10 to 10:21:07) | 39 | 0.89 [0.38-4.69] | 17 / 7 | 15 |
| of which the `/book/umrah-vip-7` pairs (10:11:51 to 10:13:43) | 5 | 1.47 [1.15-1.70] | 5 / 2 | 14 |
| Saved runs (10:21:07 to 10:23:42) | 8 | 0.56 [0.42-0.74] | 0 / 0 | 14 |
| Extra set, `/book/umrah-vip-7` (10:24:42 to 10:26:32) | 6 | 0.94 [0.27-1.04] | 1 / 0 | 15 |

- **The load peak:** 4.69 at 10:17:11, falling to 1.03 by 10:19:11. It was read just after pair 4 of `/guides/rawdah-permit`, and the load stayed at or above 1.5 through pair 5 of that page and pairs 1 to 3 of `/` (until 10:18:31). The process sample at 10:17:18 showed nothing busy and a single Chrome process; the cause was not found.
- **The `/book/umrah-vip-7` pairs** ran with the load at 1.15 to 1.70, higher than for the other pages apart from the peak. During the extra set it was 0.27 to 1.04.

### Results: today (8201) against the final build (8270), 5 runs each

Median [lowest-highest]. Bytes and requests were the same in all 5 runs of each copy and page.

| Page | Copy | First paint, s | Largest paint, s | Blocking time, ms | Layout shift | Bytes transferred | Requests | Score |
|---|---|---|---|---|---|---|---|---|
| `/book/umrah-economy-15` | Today | 0.79 [0.75-0.81] | 3.98 [3.98-4.11] | 9 [0-54] | 0.000 [0.000-0.000] | 588,258 | 24 | 88 [87-88] |
| `/book/umrah-economy-15` | Release | 0.90 [0.90-0.90] | 3.23 [3.23-3.53] | 0 [0-49] | 0.000 [0.000-0.000] | 432,651 | 25 | 93 [91-93] |
| `/book/umrah-executive-10` | Today | 0.75 [0.75-0.81] | 3.83 [3.83-3.96] | 0 [0-65] | 0.000 [0.000-0.000] | 516,203 | 23 | 89 [88-89] |
| `/book/umrah-executive-10` | Release | 0.90 [0.90-0.96] | 3.68 [3.68-3.73] | 0 [0-2] | 0.000 [0.000-0.000] | 472,117 | 24 | 90 [89-90] |
| `/book/umrah-vip-7` | Today | 0.75 [0.75-0.81] | 4.20 [4.20-4.33] | 1 [0-67] | 0.000 [0.000-0.000] | 694,030 | 24 | 86 [85-86] |
| `/book/umrah-vip-7` | Release | **0.96** [0.90-0.96] | 3.29 [3.23-3.29] | 0 [0-23] | 0.000 [0.000-0.000] | 538,398 | 25 | 93 [93-93] |
| `/destinations` | Today | 0.75 [0.75-0.81] | 2.93 [2.78-2.98] | 54 [0-85] | 0.000 [0.000-0.000] | 1,068,913 | 19 | 95 [95-96] |
| `/destinations` | Release | 0.90 [0.90-0.90] | 2.18 [2.18-2.18] | 0 [0-0] | 0.000 [0.000-0.000] | 493,640 | 19 | 99 [99-99] |
| `/guides/rawdah-permit` | Today | 0.81 [0.75-0.81] | 2.91 [2.85-2.91] | 0 [0-77] | 0.000 [0.000-0.000] | 485,088 | 17 | 95 [95-96] |
| `/guides/rawdah-permit` | Release | 0.90 [0.90-0.96] | 2.18 [2.18-2.28] | 0 [0-0] | 0.000 [0.000-0.000] | 275,817 | 18 | 99 [98-99] |
| `/` (control) | Today | 0.81 [0.75-0.81] | 5.38 [5.25-5.38] | 10 [0-35] | 0.000 [0.000-0.000] | 1,015,807 | 26 | 80 [80-81] |
| `/` (control) | Release | 0.90 [0.90-0.96] | 3.30 [3.30-3.36] | 0 [0-0] | 0.000 [0.000-0.000] | 524,562 | 27 | 92 [92-92] |
| `/visas` (control) | Today | 0.75 [0.75-0.75] | 2.70 [2.70-2.70] | 0 [0-96] | 0.000 [0.000-0.000] | 299,483 | 14 | 96 [96-96] |
| `/visas` (control) | Release | 0.90 [0.90-0.96] | 2.11 [2.10-2.22] | 0 [0-0] | 0.000 [0.000-0.000] | 215,229 | 14 | 99 [99-99] |

Differences, release minus today (positive means later or heavier):

| Page | First paint | Pairs later | Largest paint | Pairs later | Blocking time | Layout shift | Bytes | Requests | Score |
|---|---|---|---|---|---|---|---|---|---|
| `/book/umrah-economy-15` | +111 ms | 5 of 5 | −749 ms | 0 of 5 | −9 ms | 0 | −155,607 | +1 | +5 |
| `/book/umrah-executive-10` | +150 ms | 5 of 5 | −150 ms | 0 of 5 | 0 ms | 0 | −44,086 | +1 | +1 |
| `/book/umrah-vip-7` | **+208 ms** | 5 of 5 | −916 ms | 0 of 5 | −1 ms | 0 | −155,632 | +1 | +7 |
| `/destinations` | +149 ms | 5 of 5 | −750 ms | 0 of 5 | −54 ms | 0 | −575,273 | 0 | +4 |
| `/guides/rawdah-permit` | +91 ms | 5 of 5 | −734 ms | 0 of 5 | 0 ms | 0 | −209,271 | +1 | +4 |
| `/` (control) | +90 ms | 5 of 5 | −2,085 ms | 0 of 5 | −10 ms | 0 | −491,245 | +1 | +12 |
| `/visas` (control) | +154 ms | 5 of 5 | −592 ms | 0 of 5 | 0 ms | 0 | −84,254 | 0 | +3 |

On every page the two copies' first-paint ranges did not overlap, and neither did their largest-paint ranges.

Per-run values, ms (run order):

| Page | Copy | First paint | Largest paint | Blocking time | Layout shift |
|---|---|---|---|---|---|
| `/book/umrah-economy-15` | Today | 778, 750, 790, 810, 810 | 3976, 3975, 3976, 4110, 4110 | 8, 0, 54, 9, 12 | 0 in all 5 |
| `/book/umrah-economy-15` | Release | 901, 902, 900, 902, 901 | 3526, 3227, 3225, 3227, 3226 | 49, 0, 0, 0, 0 | 0 in all 5 |
| `/book/umrah-executive-10` | Today | 750, 810, 752, 750, 751 | 3825, 3960, 3827, 3825, 3826 | 0, 30, 0, 65, 0 | 0 in all 5 |
| `/book/umrah-executive-10` | Release | 901, 900, 960, 960, 900 | 3676, 3675, 3735, 3735, 3675 | 0, 0, 0, 2, 0 | 0 in all 5 |
| `/book/umrah-vip-7` | Today | 810, 750, 752, 780, 751 | 4335, 4200, 4202, 4200, 4201 | 0, 3, 67, 0, 1 | 0 in all 5 |
| `/book/umrah-vip-7` | Release | 901, 960, 901, 960, 960 | 3226, 3285, 3226, 3285, 3285 | 0, 0, 23, 0, 0 | 0 in all 5 |
| `/destinations` | Today | 810, 751, 751, 777, 751 | 2985, 2926, 2926, 2776, 2926 | 0, 69, 0, 85, 54 | 0 in all 5 |
| `/destinations` | Release | 900, 901, 901, 901, 900 | 2175, 2176, 2177, 2177, 2175 | 0 in all 5 | 0 in all 5 |
| `/guides/rawdah-permit` | Today | 810, 810, 751, 810, 751 | 2910, 2910, 2851, 2910, 2851 | 11, 0, 0, 0, 77 | 0 in all 5 |
| `/guides/rawdah-permit` | Release | 900, 960, 960, 901, 900 | 2176, 2280, 2280, 2176, 2176 | 0 in all 5 | 0 in all 5 |
| `/` | Today | 810, 810, 751, 751, 810 | 5385, 5385, 5251, 5251, 5385 | 0, 22, 10, 35, 0 | 0 in all 5 |
| `/` | Release | 900, 960, 900, 900, 960 | 3300, 3360, 3300, 3300, 3360 | 0 in all 5 | 0 in all 5 |
| `/visas` | Today | 752, 751, 750, 750, 750 | 2702, 2701, 2700, 2700, 2700 | 0, 96, 0, 0, 0 | 0 in all 5 |
| `/visas` | Release | 905, 900, 900, 904, 960 | 2109, 2101, 2101, 2108, 2220 | 0 in all 5 | 0 in all 5 |

### Gate

| Page | First paint later than today (limit +200 ms) | Largest paint later than today (limit +100 ms) | Result |
|---|---|---|---|
| `/book/umrah-economy-15` | +111 ms | −749 ms | Met |
| `/book/umrah-executive-10` | +150 ms | −150 ms | Met |
| `/book/umrah-vip-7` | **+208 ms** | −916 ms | **Not met** (first paint, 8 ms over) |
| `/destinations` | +149 ms | −750 ms | Met |
| `/guides/rawdah-permit` | +91 ms | −734 ms | Met |
| `/` (control) | +90 ms | −2,085 ms | Met |
| `/visas` (control) | +154 ms | −592 ms | Met |
| **7 pages** | | | **NOT PASSED** (1 page) |

- **The miss:** three of the five release runs of `/book/umrah-vip-7` gave a first paint of 960 ms and two gave 901 ms, so the median is 0.96 s. Today's runs gave 750 to 810 ms, median 0.75 s. 960 and 900 ms are neighbouring steps of Lighthouse's simulator (see 'Method'); one run on the other step moves the median by about 60 ms.
- **Extra set** (10:24:42 to 10:26:32, straight afterwards): release first paint 901, 960, 901, 900, 902 ms (median 0.90 s); today 752, 756, 810, 750, 838 ms (median 0.76 s); **+145 ms**, 5 of 5 pairs later. Largest paint 3.23 against 4.20 s (−974 ms). Layout shift 0 in all 5 release runs; today 0.001 in two.
- **The same page on the earlier builds:** `dfb076e` in the gate set, first-paint median 0.90 s (+91 ms against today). In the third fix round's pairs (`dfb076e` against `539b8b9`, two other local copies), `dfb076e` gave 960 ms in two of five runs and `539b8b9` 900 or 901 ms in all five.
- **What changed in the files that hold up first paint on this page, against `dfb076e`:** the HTML as Lighthouse counted it, 8,315 to 8,619 B (+304 B, the package card); `site.css` 25,454 to 25,606 B (+152 B). Both copies' `site.css` was the only render-blocking file.
- **Not established:** whether the 960 ms runs come from the larger files or from the machine load during those pairs (1.15 to 1.70). This note does not decide it.

### Largest-paint element (one saved run per page and copy)

| Page | Today | Final build |
|---|---|---|
| `/book/umrah-economy-15` | banner photo `kaaba-card.jpg` (`div#page-book > section.page-hero > div.hero-bg > img`) | banner photo `kaaba-card.avif` (`section.page-hero > div.hero-bg > picture > img`) |
| `/book/umrah-executive-10` | banner photo `kaaba-card.jpg` (`div#page-book > section.page-hero > div.hero-bg > img`) | banner photo `kaaba-card.jpg` (`div#page-book > section.page-hero > div.hero-bg > img`), the same file: S1 keeps this page's banner a JPEG |
| `/book/umrah-vip-7` | banner photo `kaaba-card.jpg` (`div#page-book > section.page-hero > div.hero-bg > img`) | banner photo `kaaba-card.avif` (`section.page-hero > div.hero-bg > picture > img`) |
| `/destinations` | banner photo `madinah.jpg` (`div#page-destinations > section.page-hero > div.hero-bg > img`) | banner photo `madinah.avif` (`section.page-hero > div.hero-bg > picture > img`) |
| `/guides/rawdah-permit` | banner photo `madinah.jpg` (`div#page-guide-rawdah-permit > section.page-hero > div.hero-bg > img`) | banner photo `madinah.avif` (`section.page-hero > div.hero-bg > picture > img`) |
| `/` | banner photo `kaaba-hero.jpg` (`div#page-home > section.hero > div.hero-bg > img`) | banner photo `kaaba-hero-960.avif` (`section.hero > div.hero-bg > picture > img`) |
| `/visas` | banner photo `visa-paris.jpg` (`div#page-visas > section.page-hero > div.hero-bg > img`) | banner photo `visa-paris.avif` (`section.page-hero > div.hero-bg > picture > img`) |

On all 7 pages both copies' largest paint is the banner photograph. The saved runs had no layout shift, except today's `/book/umrah-vip-7` (0.0007, `div.field` in the booking form).

### Against the 11-page measurement of `dfb076e`

Four of these pages were in the 11-page gate set above. Medians, release minus today in each set:

| Page | First paint: dfb076e | First paint: 539b8b9 | Largest paint: dfb076e | Largest paint: 539b8b9 | Layout shift median: dfb076e | 539b8b9 | Bytes: dfb076e | Bytes: 539b8b9 |
|---|---|---|---|---|---|---|---|---|
| `/book/umrah-economy-15` | +114 ms | +111 ms | −601 ms | −749 ms | **0.098** (3 of 5 runs) | 0 (0 of 5) | −156,086 | −155,607 |
| `/book/umrah-vip-7` | +91 ms | **+208 ms** | −1,109 ms | −916 ms | 0 (1 of 5 at 0.093) | 0 (0 of 5) | −156,087 | −155,632 |
| `/` | +150 ms | +90 ms | −2,024 ms | −2,085 ms | 0 | 0 | −491,396 | −491,245 |
| `/visas` | +149 ms | +154 ms | −600 ms | −592 ms | 0 | 0 | −84,405 | −84,254 |

- **Today's copy** gave the same bytes in both sets. Its medians moved between sets: first paint on `/` 0.75 then 0.81 s, on `/book/umrah-vip-7` 0.81 then 0.75 s; largest paint on `/book/umrah-economy-15` 3.98 s both times, on `/book/umrah-vip-7` 4.33 then 4.20 s.
- **The release's medians:** `/book/umrah-economy-15` largest paint 3.38 then 3.23 s, with a narrower spread (3.15-3.58 then 3.23-3.53 s). `/book/umrah-vip-7` 3.23 then 3.29 s (3.15-3.98 then 3.23-3.29 s). `/` and `/visas` within 7 ms.
- **Bytes against `dfb076e`:** +151 B on `/` and `/visas` (the larger `site.css`), +479 B on `/book/umrah-economy-15` and +455 B on `/book/umrah-vip-7` (`site.css` and the card markup). The 'Later build' section gives +310 and +286 B for these two pages, from two other local copies (8271 and 8272); 8272's server sent different cache headers (see 'Later build'), which explains the difference.
- **`/book/umrah-executive-10`, `/destinations` and `/guides/rawdah-permit`** were not in the 11-page set. For `/book/umrah-executive-10`, the third fix round's pairs gave `dfb076e` and `539b8b9` the same medians (first paint 0.90 s, largest paint 3.68 s), with a layout shift of 0.098 in two of five `dfb076e` runs.
- **`/destinations` and `/guides/rawdah-permit`:** their HTML is the same in `dfb076e` and `539b8b9`; only `site.css` differs.

### Not checked in this set

- The other eight pages of the 11-page gate set, on the final build.
- The live site, HTTP/2, the CDN and TLS; repeat visits with a warm cache; real phones and field data; browsers other than Chromium.
- Interactions after load, including choosing a package.
- What made three release runs of `/book/umrah-vip-7` land on the 960 ms step, and what caused the load peak at 10:17.

### Raw data

`$SP/r2/release4/lh/`: `compare.json` (the 70 runs), `COMPARE.md` (the tool's own table), `run.log` (time-stamped pairs), `load.log` (load every 20 s), `procs.log` (busiest processes), `analysis.txt` (the tables above and the saved-run details), `saved/` (14 Lighthouse JSON files) and `extra/book_umrah-vip-7/` (the extra set). Scripts in `$SP/r2/release4/lh-work/`: `run_all.sh` (driver, pause file and `trap`), `wait.log`, `driver.log`, `sampler.sh`, `sampler2.sh`, `saved.mjs`, `nearmiss.mjs`, `analyze.mjs`, `vsb4.mjs`. `$SP` is the session scratchpad named under 'Method'.

Command (run by the driver):

```
HTTPS_PROXY=http://127.0.0.1:9 LH_DIR=$SP/lh node tool/enterprise_audit/lighthouse_compare.mjs \
  http://127.0.0.1:8201 http://127.0.0.1:8270 $SP/r2/release4/lh 5 \
  /book/umrah-economy-15 /book/umrah-executive-10 /book/umrah-vip-7 /destinations /guides/rawdah-permit / /visas
node $SP/r2/release4/lh-work/saved.mjs $SP/r2/release4/lh/saved <the same 7 pages>   # one kept run per page and copy
```

## Later build: the booking pages measured again (third fix round, 4 December 09:15 to 09:20 UTC)

The gate above measured `dfb076e`. The next build, **`539b8b9`** (tree `fbcbcd56…`, local branch `release-r2`; `dfb076e` is kept as `release-r2-build4`), differs from it in five files only: the three booking pages (the package card is in the page from the start), `main.js` (the card photograph gets `loading="lazy"`) and `site.css` (C6 focus and spacing rules; 24,805 to 24,957 B as sent, +152 B). Only the three booking pages were measured again; the other eight pages of the gate were not.

- **Tool and settings:** Lighthouse 12.8.2, default mobile settings, performance only, `$SP/r2/fix3/lh/lhpair.mjs` (Chrome resolves no host but 127.0.0.1; the same 5 analytics patterns blocked). 5 alternated pairs per page, `dfb076e` (port 8271) first in each pair, `539b8b9` (port 8272, serving the same files, but with its server set up from an `nginx.conf` that still named release version 20261203.3, so it sent the versioned stylesheet and scripts with `Cache-Control: no-store`; this explains the byte differences against the final measurement on 8270) second.
- **Quiet machine:** pause file `$SP/console/b01/SPEED_RUNNING` created at 09:11:00 and removed at 09:20:27; the runs started after two 1-minute load readings under 1.0 (0.40 and 0.15).

| Page | Largest paint, median: dfb076e / 539b8b9 | Per run, dfb076e | Per run, 539b8b9 | First paint, median | Layout shift per run, dfb076e | Layout shift per run, 539b8b9 |
|---|---|---|---|---|---|---|
| `/book/umrah-economy-15` | 3.23 / 3.23 s | 3226, 3225, 3151, 3451, 3226 | 3231, 3226, 3226, 3226, 3285 | 0.90 / 0.90 s | 0, 0, 0.098, 0, 0 | 0 in all 5 |
| `/book/umrah-vip-7` | 3.23 / 3.23 s | 3225, 4125, 3150, 4095, 3226 | 3226, 4051, 4050, 3226, 3226 | 0.90 / 0.90 s | 0, 0.093, 0.093, 0, 0 | 0 in all 5 |
| `/book/umrah-executive-10` | 3.68 / 3.68 s | 3677, 3526, 3676, 3675, 3525 | 3676, 3675, 3676, 3676, 3675 | 0.90 / 0.90 s | 0, 0.098, 0, 0, 0.098 | 0 in all 5 |

- **Largest paint:** the median is the same on all three pages (+1 ms on `/book/umrah-executive-10`). On `/book/umrah-economy-15` single runs of `539b8b9` were 1 to 75 ms later in four pairs and 225 ms sooner in one. The largest-paint element is the banner photograph on both builds.
- **Without `loading="lazy"`** (the first try of this round, same tool, 08:36 to 08:42 UTC): the card photograph in the page was fetched beside the banner photograph and the largest paint came later than on `dfb076e`: 3.53 against 3.23 s on `/book/umrah-economy-15` (+0.30 s, every pair) and 3.98 against 3.23 s on `/book/umrah-vip-7` (+0.75 s). That is why the card photograph is lazy.
- **Layout shift:** the shift of 0.098 and 0.093 in the gate set above (the 'Package' field pushed down when `main.js` draws the card after the first paint) did not occur in any of the 15 runs of `539b8b9`. Outside Lighthouse, in Chromium with `main.js` held back 0.6 s, `dfb076e` shifted in 61 of 72 loads (three booking pages, eight screen sizes from 320 to 1440 px, 3 loads each; up to 0.148 at 768 x 1024) and `539b8b9` in none.
- **Bytes:** 310 B more on `/book/umrah-economy-15` (432,172 to 432,482), 286 B more on `/book/umrah-vip-7` and 272 B more on `/book/umrah-executive-10` (the card markup and the larger `site.css`). The same images on both builds.
- **Raw data:** `$SP/r2/fix3/lh/` (`eco.log`, `more.log`, the Lighthouse JSON in `eco/` and `more/`, `driver.log`, `wait.log`, `load.log`); the first try in `$SP/r2/fix3/lh/nolazy/`. `$SP` is the session scratchpad named in the method section below.

## Copies compared

| Port | Copy | Folder and commit | `site.css` raw / sent (gzip) |
|---|---|---|---|
| 8201 | Today's live site | `/home/user/mavensflyhtml-go4`, `05b058f`, clean. Its tree `2b723e2a…` is the same as `origin/main` `c00bbbf` | 66,212 / 12,294 B |
| 8270 | Final release build | `/home/user/mavensflyhtml-release-r2`, local branch `release-r2` at **`dfb076e`** (tree `c8da4767…`), clean | 122,355 / 24,805 B |

- **Which build was measured:** `dfb076e`, the rebuild from the second fix round: `6b443ec` (the four small repairs), then `a5736bb` (f2), `f8bbd8e` (the eight proposals) and `dfb076e` (version stamp 20261203.4). It is not `d5d8bc7`, which is now kept as `release-r2-build3`.
- **Served files match the trees:** before the runs, the HTML served on each port for all 11 pages was byte-identical to the file in that copy's folder. `site.css` and `main.js` served on each port were byte-identical to the copy's files.
- **Read-only:** neither copy was changed. Both were clean before and after the runs. `origin/main` was still `c00bbbf` afterwards.

## Method

- **Tool:** `tool/enterprise_audit/lighthouse_compare.mjs`, unchanged, run from `/home/user/Mavensflymainwebsitenew` with `LH_DIR=$SP/lh`. Versions: Lighthouse 12.8.2, Chrome for Testing 158 (headless), Node 22.23.5. The same versions as the first measurement.
- **Settings:** Lighthouse's default mobile settings, performance category only.
  - Simulated throttling: 150 ms round trip, 1.6 Mbit/s, 4x CPU slowdown.
  - Screen: 412 x 823 at 1.75x, mobile.
  - Every run starts with an empty cache, so these are first visits.
- **Pages (11):**
  - The 9 promised pages: `/`, `/umrah-packages`, `/hajj-packages`, `/package/umrah-economy-15`, `/visas`, `/book/umrah-economy-15`, `/services`, `/visas/canada`, `/umrah-cost-from-pakistan`.
  - Added for this release: `/book/umrah-vip-7` and `/package/turkey-tour`.
- **Alternation:** for each page, run 1 on today's copy, then run 1 on the release, then run 2 on each, and so on. Today's copy always ran first in a pair.
- **Runs:** 5 per page per copy, 110 in all. No run failed.
- **No outside requests:**
  - The tool passes `HTTPS_PROXY` to Chrome as its proxy and leaves 127.0.0.1 and localhost out of it. For this measurement `HTTPS_PROXY` was set to `http://127.0.0.1:9`, a closed local port. Chrome could therefore reach only 127.0.0.1; any request to another host would have failed at once.
  - This is the one difference from the first measurement, which used the session's real proxy. It does not touch local requests.
  - The tool's 5 URL patterns also blocked analytics, the tag manager and Firestore inside Chrome.
  - In the 22 saved runs, the only request to a host other than 127.0.0.1 was the tag-manager script, blocked by Lighthouse (status -1, 0 bytes). The same as in the first measurement.
- **Largest-paint element:** `compare.json` does not record which element is the largest paint. After the 110 runs, one extra run per page and copy was made with the same flags and its JSON was kept (22 runs). The element and the file sizes below come from those runs.
- **Statistics:**
  - The median is the middle of the 5 values. The range in brackets is the lowest to highest run.
  - "Pairs later" counts pairs in which the release's value was more than 0.5 ms higher than today's.
  - Bytes and requests were the same in all 5 runs of each copy and page.
- **Serving:** local nginx, one instance per copy, the same configuration apart from port and folder. Plain HTTP/1.1, gzip. No CDN and no network distance. **Only the differences between copies carry meaning.** The absolute values are not what a visitor on the live site sees.
- **Simulated values come in steps:** Lighthouse's simulator returns first-paint values in steps, here about 0.75, 0.81, 0.90 and 0.96 s. One run moving one step changes a median by about 60 ms.

`SP=/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad`. Command (run by the driver `$SP/r2/release3/lh-work/run_all.sh`):

```
HTTPS_PROXY=http://127.0.0.1:9 LH_DIR=$SP/lh node tool/enterprise_audit/lighthouse_compare.mjs \
  http://127.0.0.1:8201 http://127.0.0.1:8270 $SP/r2/release3/lh 5 \
  / /umrah-packages /hajj-packages /package/umrah-economy-15 /visas /book/umrah-economy-15 /services \
  /visas/canada /umrah-cost-from-pakistan /book/umrah-vip-7 /package/turkey-tour
node $SP/r2/release3/lh-work/saved.mjs $SP/r2/release3/lh/saved     # one kept run per page and copy
```

### Machine load

The machine has 4 CPUs. A staff-console job also runs on it and pauses itself while the file `$SP/console/b01/SPEED_RUNNING` exists.
- **Pause file:** created at 06:23 before anything else. The driver removed it on exit (a shell `trap`) at 06:50:50, and it was confirmed gone afterwards.
- **Waiting for a quiet machine:** at 06:23 the console job was running a command (`node tool/build/precompress.mjs`, about 100 % of one CPU) and the 1-minute load was 2.53. The driver read the load once a minute and started only after two readings in a row were under 1.0: 1.24 at 06:25:15, 0.45 at 06:26:15 and 0.16 at 06:27:15. It started at 06:27:15.
- **Sampling:** every 20 s the load average and the number of Chrome processes were recorded. A second sampler recorded the five busiest processes and whether a browser other than Lighthouse's was running.

| When (UTC) | Samples | 1-minute load: median [lowest-highest] | Samples at or above 1.0 / 1.5 | Most Chrome processes seen |
|---|---|---|---|---|
| Start (06:27:15) | 1 | 0.16 (5 min 1.01, 15 min 1.67) | | 0 |
| Gate set, 110 runs (06:27:15 to 06:46:53) | 59 | 0.63 [0.16-2.36] | 12 / 3 | 15 |
| Saved runs (06:46:53 to 06:50:50) | 12 | 0.77 [0.41-1.32] | 2 / 0 | 15 |

- **No other browser** was running in any of the 70 process samples, and the console job did not appear among the busiest processes.
- **Load at or above 1.5 (3 samples):** 2.36 at 06:30:35 and 1.89 at 06:30:55, during pairs 4 and 5 of `/umrah-packages`; 1.68 at 06:35:55, during pair 4 or 5 of `/visas`. At those times the busiest processes were Lighthouse's own node and Chrome processes.
- Apart from Lighthouse, the only process seen above 15 % of a CPU was this session's own Claude process, twice (at most 37.6 %, at 06:33:40).

## Results: today (8201) against the release (8270), 5 runs each

Median [lowest-highest].

| Page | Copy | First paint, s | Largest paint, s | Blocking time, ms | Layout shift | Speed index, s | Bytes transferred | Requests | Score |
|---|---|---|---|---|---|---|---|---|---|
| `/` | Today | 0.75 [0.75-0.81] | 5.33 [5.25-5.38] | 25 [0-90] | 0.000 [0.000-0.000] | 0.75 [0.75-0.81] | 1,015,807 | 26 | 80 [80-81] |
| `/` | Release | 0.90 [0.90-0.90] | 3.30 [3.30-3.30] | 0 [0-84] | 0.000 [0.000-0.000] | 0.90 [0.90-1.29] | 524,411 | 27 | 92 [92-92] |
| `/umrah-packages` | Today | 0.75 [0.75-0.75] | 5.40 [5.40-5.40] | 0 [0-0] | 0.000 [0.000-0.000] | 0.75 [0.75-0.75] | 1,088,439 | 18 | 80 [80-80] |
| `/umrah-packages` | Release | 0.90 [0.90-0.96] | 3.30 [3.30-3.36] | 0 [0-44] | 0.000 [0.000-0.000] | 0.90 [0.90-1.19] | 541,655 | 21 | 92 [92-93] |
| `/hajj-packages` | Today | 0.75 [0.75-0.81] | 3.90 [3.90-3.96] | 24 [0-127] | 0.000 [0.000-0.000] | 0.75 [0.75-0.81] | 525,679 | 14 | 88 [87-88] |
| `/hajj-packages` | Release | 0.90 [0.90-0.96] | 2.85 [2.85-2.91] | 0 [0-0] | 0.000 [0.000-0.000] | 0.90 [0.90-0.96] | 300,997 | 15 | 96 [95-96] |
| `/package/umrah-economy-15` | Today | 0.75 [0.75-0.77] | 2.55 [2.55-2.55] | 0 [0-0] | 0.000 [0.000-0.000] | 0.75 [0.75-0.77] | 273,073 | 14 | 97 [97-97] |
| `/package/umrah-economy-15` | Release | 0.90 [0.90-0.96] | 2.63 [2.63-2.69] | 0 [0-0] | 0.000 [0.000-0.000] | 0.90 [0.90-0.96] | 297,803 | 16 | 97 [97-97] |
| `/visas` | Today | 0.75 [0.75-0.81] | 2.70 [2.70-2.76] | 0 [0-0] | 0.000 [0.000-0.000] | 0.75 [0.75-0.81] | 299,483 | 14 | 96 [96-96] |
| `/visas` | Release | 0.90 [0.90-0.96] | 2.10 [2.10-2.28] | 0 [0-6] | 0.000 [0.000-0.000] | 0.90 [0.90-1.07] | 215,078 | 14 | 99 [98-99] |
| `/book/umrah-economy-15` | Today | 0.79 [0.75-0.81] | 3.98 [3.98-4.11] | 23 [0-45] | 0.000 [0.000-0.001] | 0.81 [0.75-1.23] | 588,258 | 24 | 88 [87-88] |
| `/book/umrah-economy-15` | Release | 0.90 [0.90-0.96] | 3.38 [3.15-3.58] | 0 [0-0] | **0.098** [0.000-0.098] | 0.90 [0.90-0.96] | 432,172 | 25 | 90 [89-93] |
| `/services` | Today | 0.75 [0.75-0.84] | 4.88 [4.88-4.93] | 0 [0-26] | 0.000 [0.000-0.000] | 0.75 [0.75-0.84] | 915,050 | 17 | 82 [82-82] |
| `/services` | Release | 0.90 [0.90-0.90] | 3.08 [3.08-3.08] | 0 [0-0] | 0.000 [0.000-0.000] | 0.90 [0.90-0.90] | 457,828 | 19 | 94 [94-94] |
| `/visas/canada` | Today | 0.75 [0.75-0.81] | 2.48 [2.48-2.56] | 0 [0-66] | 0.000 [0.000-0.000] | 0.75 [0.75-0.81] | 313,640 | 15 | 97 [97-98] |
| `/visas/canada` | Release | 0.90 [0.90-0.90] | 2.10 [2.10-2.10] | 0 [0-0] | 0.000 [0.000-0.000] | 0.90 [0.90-0.90] | 231,481 | 16 | 99 [99-99] |
| `/umrah-cost-from-pakistan` | Today | 0.75 [0.75-0.75] | 3.90 [3.90-3.90] | 0 [0-31] | 0.000 [0.000-0.000] | 0.75 [0.75-0.75] | 524,453 | 14 | 88 [88-88] |
| `/umrah-cost-from-pakistan` | Release | 0.90 [0.90-0.96] | 2.85 [2.85-2.91] | 0 [0-0] | 0.000 [0.000-0.000] | 0.90 [0.90-0.96] | 335,112 | 16 | 96 [95-96] |
| `/book/umrah-vip-7` | Today | 0.81 [0.75-0.81] | 4.33 [4.20-4.33] | 0 [0-0] | 0.000 [0.000-0.000] | 0.81 [0.75-0.81] | 694,030 | 24 | 85 [85-86] |
| `/book/umrah-vip-7` | Release | 0.90 [0.90-0.90] | 3.23 [3.15-3.98] | 0 [0-1] | 0.000 [0.000-0.093] | 0.90 [0.90-0.90] | 537,943 | 25 | 93 [88-93] |
| `/package/turkey-tour` | Today | 0.75 [0.75-0.81] | 2.70 [2.70-2.76] | 1 [0-42] | 0.000 [0.000-0.000] | 0.75 [0.75-0.81] | 294,988 | 14 | 96 [96-96] |
| `/package/turkey-tour` | Release | 0.90 [0.90-0.96] | 2.25 [2.25-2.35] | 0 [0-0] | 0.000 [0.000-0.000] | 0.90 [0.90-0.96] | 256,197 | 17 | 99 [98-99] |

### Differences, release minus today

Positive means later or heavier. "Overlap" says whether the two copies' ranges of 5 runs overlap.

| Page | First paint | Overlap | Pairs later | Largest paint | Overlap | Pairs later | Blocking time | Layout shift | Bytes | Requests | Score |
|---|---|---|---|---|---|---|---|---|---|---|---|
| `/` | +150 ms | No | 5 of 5 | −2,024 ms | No | 0 of 5 | −25 ms | 0 | −491,396 | +1 | +12 |
| `/umrah-packages` | +150 ms | No | 5 of 5 | −2,100 ms | No | 0 of 5 | 0 ms | 0 | −546,784 | +3 | +12 |
| `/hajj-packages` | +151 ms | No | 5 of 5 | −1,049 ms (text, see below) | No | 0 of 5 | −24 ms | 0 | −224,682 | +1 | +8 |
| `/package/umrah-economy-15` | **+151 ms** | No | 5 of 5 | **+76 ms** | No | 5 of 5 | 0 ms | 0 | +24,730 | +2 | 0 |
| `/visas` | +149 ms | No | 5 of 5 | −600 ms | No | 0 of 5 | 0 ms | 0 | −84,405 | 0 | +3 |
| `/book/umrah-economy-15` | +114 ms | No | 5 of 5 | −601 ms | No | 0 of 5 | −23 ms | **+0.098** | −156,086 | +1 | +2 |
| `/services` | +149 ms | No | 5 of 5 | −1,801 ms | No | 0 of 5 | 0 ms | 0 | −457,222 | +2 | +12 |
| `/visas/canada` | +149 ms | No | 5 of 5 | −377 ms | No | 0 of 5 | 0 ms | 0 | −82,159 | +1 | +2 |
| `/umrah-cost-from-pakistan` | +150 ms | No | 5 of 5 | −1,050 ms | No | 0 of 5 | 0 ms | 0 | −189,341 | +2 | +8 |
| `/book/umrah-vip-7` | +91 ms | No | 5 of 5 | −1,109 ms | No | 0 of 5 | 0 ms | 0 (median) | −156,087 | +1 | +8 |
| `/package/turkey-tour` | +151 ms | No | 5 of 5 | −449 ms | No | 0 of 5 | −1 ms | 0 | −38,791 | +3 | +3 |

### Gate

The gate was applied to this set of 5 pairs per page. No extra set was needed or run.

| Set | Condition | Limit | Worst page | Result |
|---|---|---|---|---|
| 9 promised pages | Largest-paint median later than today | at most +100 ms | `/package/umrah-economy-15`, +76 ms (2.63 against 2.55 s) | Met on all 9 |
| 9 promised pages | First-paint median later than today | at most +200 ms | `/hajj-packages` and `/package/umrah-economy-15`, +151 ms | Met on all 9 (+114 to +151 ms) |
| **9 promised pages** | **Gate** | | | **PASSED** |
| All 11 pages | Largest-paint median later than today | at most +100 ms | `/package/umrah-economy-15`, +76 ms | Met on all 11 |
| All 11 pages | First-paint median later than today | at most +200 ms | `/hajj-packages`, `/package/umrah-economy-15`, `/package/turkey-tour`, +151 ms | Met on all 11 (+91 to +151 ms) |
| **All 11 pages** | **Gate** | | | **PASSED** |

- **Margins:** the closest page to the largest-paint limit was 24 ms inside it (+76 of +100 ms). The closest to the first-paint limit was 49 ms inside it (+151 of +200 ms). The extra-set rule (a miss by less than 30 ms) did not apply.
- **`/visas`, the page that failed the first measurement:** release first paint 901, 901, 900, 900 and one 960 ms this time (median 0.90 s, +149 ms). In the first measurement four of the five release runs were 960 ms.

### Layout shift on the booking pages

The gate does not cover layout shift. It is reported here because it changed in the median.
- **`/book/umrah-economy-15`:** 3 of the 5 release runs had a shift of 0.098 (runs 2, 3 and 4), so the median is 0.098. Today: 0 in four runs and 0.001 in one.
- **`/book/umrah-vip-7`:** 1 of the 5 release runs had 0.093 (run 3); median 0. Today: 0 in all 5.
- All other pages: 0 in every run on both copies.
- **Saved runs:** the release's saved runs of both booking pages had no shift (0.000).
- **Not recorded here:** the tool deletes each run's JSON, so this set does not name the element that moved. The second fix round traced the 0.098 under the same emulation to the booking form's Package field moving when `main.js` draws the package card (`#bkPkgCard`) after the first paint, which today's site also does at other screen sizes. That tracing was not repeated in this measurement.
- 0.098 and 0.093 are just under 0.1, the value Lighthouse calls good.
- **Fixed in the next build** (`539b8b9`): see 'Later build' near the top of this note.

## Largest-paint element (one saved run per page and copy)

| Page | Today | Release |
|---|---|---|
| `/` | banner photo `kaaba-hero.jpg` (`div#page-home > section.hero > div.hero-bg > img`) | banner photo `kaaba-hero-960.avif` (`section.hero > div.hero-bg > picture > img`) |
| `/umrah-packages` | banner photo `kaaba-hero.jpg` | banner photo `kaaba-hero-960.avif` (`picture > img`) |
| `/hajj-packages` | banner photo `kaaba-hero.jpg` | **text:** the introduction paragraph `div.c1-intro > p.lede` ("Hajj from Pakistan is allocated under the Ministry of Religious Affairs (MoRA) …") |
| `/package/umrah-economy-15` | banner photo `madinah.jpg` (`img#dHeroImg`) | banner photo `madinah.jpg` (`img#dHeroImg`), the same file |
| `/visas` | banner photo `visa-paris.jpg` | banner photo `visa-paris.avif` (`picture > img`) |
| `/book/umrah-economy-15` | banner photo `kaaba-card.jpg` (`div#page-book > section.page-hero > div.hero-bg > img`) | banner photo `kaaba-card.avif` (`section.page-hero > div.hero-bg > picture > img`) |
| `/services` | banner photo `kaaba-hero.jpg` | banner photo `kaaba-hero-960.avif` (`picture > img`) |
| `/visas/canada` | banner photo `flight-wing.jpg` | banner photo `flight-wing.avif` (`picture > img`) |
| `/umrah-cost-from-pakistan` | banner photo `kaaba-hero.jpg` | banner photo `kaaba-hero-960.avif` (`picture > img`) |
| `/book/umrah-vip-7` | banner photo `kaaba-card.jpg` (`div#page-book > section.page-hero > div.hero-bg > img`) | banner photo `kaaba-card.avif` (`picture > img`) |
| `/package/turkey-tour` | banner photo `tour-istanbul.jpg` (`div#page-tour-turkey > section.page-hero > div.hero-bg > img`) | banner photo `tour-istanbul.avif` (`picture > img`) |

So on `/hajj-packages` the largest-paint figures compare a paragraph of text (release) with a photo (today). On the other ten pages both copies' largest paint is the banner photo.

## Sizes

All sizes are in bytes.
- **`site.css` as sent:** today 12,294; release 24,805 (`curl --compressed` on the versioned address, body only). As Lighthouse counts it, with headers: today 12,943; release 25,454.
- **The 14,600 B line:** today's file is below the 14,600 B that Lighthouse's simulation delivers in a new connection's first round trip; the release's file is above it.
- **Render-blocking files:** `site.css` was the only render-blocking file on every page and copy.

Page HTML as sent (gzip):

| Page | Today | Release |
|---|---|---|
| `/` | 8,393 | 8,701 |
| `/umrah-packages` | 7,471 | 8,570 |
| `/hajj-packages` | 7,752 | 8,069 |
| `/package/umrah-economy-15` | 6,842 | 7,052 |
| `/visas` | 5,596 | 5,853 |
| `/book/umrah-economy-15` | 7,475 | 7,635 |
| `/services` | 6,438 | 6,923 |
| `/visas/canada` | 6,392 | 6,721 |
| `/umrah-cost-from-pakistan` | 6,526 | 6,948 |
| `/book/umrah-vip-7` | 7,489 | 7,648 |
| `/package/turkey-tour` | 6,568 | 6,820 |

Files that differ, from the saved runs (Lighthouse transfer size with headers; "none" = not loaded):

| File | Today | Release | Pages |
|---|---|---|---|
| `site.css` | 12,943 | 25,454 | all eleven |
| `main.js` | 12,670 | 13,039 | all eleven |
| `group-e.js` | 11,661 | 11,818 | all eleven |
| `logo.png` becomes `logo.webp` | 61,097 | 37,344 | all eleven |
| `kaaba-hero.jpg` becomes `kaaba-hero-960.avif` | 323,761 | 109,478 | `/`, `/umrah-packages`, `/hajj-packages`, `/services`, `/umrah-cost-from-pakistan` |
| `kaaba-card.jpg` becomes `.avif` | 218,899 | 107,326 | `/`, `/umrah-packages`, `/services`, and the banner of both booking pages |
| `kaaba-vip.jpg` becomes `.avif` | 177,823 | 75,954 | `/`, `/umrah-packages` (on `/book/umrah-vip-7` the package photo stays `kaaba-vip.jpg` on both copies) |
| `madinah.jpg` becomes `.avif` | 72,065 | 18,802 | `/`, `/umrah-packages`, `/services` (the package page and `/book/umrah-economy-15` load `madinah.jpg` on both copies) |
| `visa-paris.jpg` becomes `.avif` | 99,721 | 25,775 | `/visas`, `/services` |
| `flight-wing.jpg` becomes `.avif` | 43,889 | 6,074 | `/visas/canada`, and `/services` (new there, `.avif` only) |
| `tour-istanbul.jpg` becomes `.avif` | 94,254 | 30,691 | `/package/turkey-tour` (on `/umrah-packages` it is no longer loaded) |
| `logo-white.png` becomes `logo-white.webp` | 69,193 | 35,236 | both booking pages, `/visas/canada` |
| `logo-white.webp` (new request) | none | 35,236 | `/umrah-packages`, `/package/umrah-economy-15`, `/umrah-cost-from-pakistan`, `/package/turkey-tour` |
| `r2-c2.js` (new request) | none | 2,839 | `/umrah-packages` |

## What the numbers show

- **First paint:** on all 11 pages the release showed its first content later than today's site, in every pair, and the two copies' ranges never overlapped. The median was 0.09 to 0.15 s later, inside the 0.2 s limit everywhere. The release's `site.css` is about twice today's size and above the amount Lighthouse's simulation delivers in a connection's first round trip; it is the only file that holds up the first paint.
- **Largest paint:** it came sooner than today on 10 of the 11 pages, in every pair.
  - 0.38 to 2.10 s sooner where the banner photo is now sent as AVIF.
  - The booking pages: 0.60 s sooner on `/book/umrah-economy-15` and 1.11 s sooner on `/book/umrah-vip-7`. Their banner is now `kaaba-card.avif` (107 KB) instead of `kaaba-card.jpg` (219 KB). The release's runs on these two pages spread more than other pages (3.15 to 3.58 s and 3.15 to 3.98 s).
  - `/hajj-packages`: 1.05 s sooner. There the release's largest paint is a paragraph of text, not the photo.
  - `/package/umrah-economy-15`: 0.08 s later in every pair, inside the 0.1 s limit. Its banner photo is the same JPEG on both copies, and the release loads 25 KB more in total there.
- **Bytes transferred:** they fell on 10 pages, from 39 KB (`/package/turkey-tour`) to 547 KB (`/umrah-packages`), and by 156 KB on each booking page. They rose by 25 KB on `/package/umrah-economy-15`.
- **Lighthouse score:** it went up by 2 to 12 points on ten pages and stayed at 97 on `/package/umrah-economy-15`.
- **Blocking time:** the release's median was 0 ms on every page. Single release runs reached 84 ms; single runs on today's copy reached 127 ms.
- **Layout shift:** 0 on every page except the booking pages. On `/book/umrah-economy-15` three of five release runs shifted by 0.098, which makes that page's median 0.098. On `/book/umrah-vip-7` one of five shifted by 0.093. Today's copy did not shift on these pages (one run at 0.001). The gate does not include layout shift.
- **Machine load:** the runs started on a quiet machine (load 0.16), with the console job paused and no other browser running. The load rose above 1.5 three times, during pairs of `/umrah-packages` and `/visas`, from Lighthouse's own processes. On those two pages the largest-paint differences were close to the first measurement's (−2,100 against −2,159 ms and −600 against −480 ms), but the first-paint differences were not: +150 against +91 ms on `/umrah-packages` and +149 against +209 ms on `/visas` (see the comparison table at the end).
- **What these numbers are:** lab numbers from local copies served over HTTP/1.1, first visits only. They are not the live site's timings.

## Per-run values, ms (gate set, run order)

| Page | Copy | First paint | Largest paint | Blocking time | Layout shift |
|---|---|---|---|---|---|
| `/` | Today | 750, 751, 763, 810, 751 | 5325, 5251, 5329, 5385, 5251 | 25, 17, 90, 45, 0 | 0, 0, 0, 0, 0 |
| `/` | Release | 901, 901, 902, 901, 901 | 3301, 3301, 3302, 3301, 3301 | 0, 56, 0, 84, 0 | 0, 0, 0, 0, 0 |
| `/umrah-packages` | Today | 750, 750, 751, 750, 753 | 5400, 5400, 5401, 5400, 5403 | 0, 0, 0, 0, 0 | 0, 0, 0, 0, 0 |
| `/umrah-packages` | Release | 901, 960, 901, 900, 900 | 3301, 3360, 3301, 3300, 3300 | 0, 0, 0, 0, 44 | 0, 0, 0, 0, 0 |
| `/hajj-packages` | Today | 752, 751, 750, 810, 750 | 3902, 3901, 3900, 3960, 3900 | 0, 24, 0, 28, 127 | 0, 0, 0, 0, 0 |
| `/hajj-packages` | Release | 903, 900, 960, 902, 900 | 2853, 2850, 2910, 2852, 2850 | 0, 0, 0, 0, 0 | 0, 0, 0, 0, 0 |
| `/package/umrah-economy-15` | Today | 770, 751, 751, 750, 752 | 2552, 2551, 2551, 2550, 2552 | 0, 0, 0, 0, 0 | 0, 0, 0, 0, 0 |
| `/package/umrah-economy-15` | Release | 960, 900, 901, 902, 900 | 2685, 2625, 2626, 2627, 2625 | 0, 0, 0, 0, 0 | 0, 0, 0, 0, 0 |
| `/visas` | Today | 751, 752, 810, 750, 810 | 2701, 2702, 2760, 2700, 2760 | 0, 0, 0, 0, 0 | 0, 0, 0, 0, 0 |
| `/visas` | Release | 960, 901, 901, 900, 901 | 2276, 2102, 2102, 2101, 2102 | 6, 0, 0, 0, 0 | 0, 0, 0, 0, 0 |
| `/book/umrah-economy-15` | Today | 810, 752, 810, 750, 786 | 4035, 3977, 4110, 3975, 3975 | 0, 23, 0, 45, 45 | 0.001, 0, 0, 0, 0 |
| `/book/umrah-economy-15` | Release | 960, 901, 900, 900, 901 | 3585, 3451, 3150, 3375, 3226 | 0, 0, 0, 0, 0 | 0, 0.098, 0.098, 0.098, 0 |
| `/services` | Today | 810, 750, 750, 844, 752 | 4935, 4875, 4875, 4935, 4877 | 1, 26, 0, 0, 0 | 0, 0, 0, 0, 0 |
| `/services` | Release | 900, 901, 900, 901, 900 | 3075, 3076, 3075, 3076, 3075 | 0, 0, 0, 0, 0 | 0, 0, 0, 0, 0 |
| `/visas/canada` | Today | 810, 751, 810, 752, 750 | 2565, 2477, 2565, 2478, 2476 | 0, 0, 0, 66, 0 | 0, 0, 0, 0, 0 |
| `/visas/canada` | Release | 900, 901, 901, 902, 901 | 2100, 2101, 2102, 2102, 2101 | 0, 0, 0, 0, 0 | 0, 0, 0, 0, 0 |
| `/umrah-cost-from-pakistan` | Today | 752, 750, 750, 751, 750 | 3902, 3900, 3900, 3901, 3900 | 0, 0, 0, 0, 31 | 0, 0, 0, 0, 0 |
| `/umrah-cost-from-pakistan` | Release | 900, 900, 960, 903, 901 | 2850, 2850, 2910, 2853, 2851 | 0, 0, 0, 0, 0 | 0, 0, 0, 0, 0 |
| `/book/umrah-vip-7` | Today | 750, 810, 810, 810, 751 | 4200, 4335, 4335, 4335, 4201 | 0, 0, 0, 0, 0 | 0, 0, 0, 0, 0 |
| `/book/umrah-vip-7` | Release | 901, 901, 900, 901, 901 | 3226, 3226, 3150, 3226, 3977 | 0, 0, 0, 0, 1 | 0, 0, 0.093, 0, 0 |
| `/package/turkey-tour` | Today | 810, 750, 750, 750, 750 | 2760, 2700, 2700, 2700, 2700 | 1, 0, 42, 9, 0 | 0, 0, 0, 0, 0 |
| `/package/turkey-tour` | Release | 960, 900, 902, 901, 901 | 2355, 2250, 2253, 2251, 2251 | 0, 0, 0, 0, 0 | 0, 0, 0, 0, 0 |

## For comparison: the first measurement of 4 December (build `d5d8bc7`)

Measured 03:52 to 04:18 UTC with the same tool, settings and alternation, 5 pairs on the 9 promised pages, today (8201) against `d5d8bc7` on 8270. The driver waited only for a load under 1.5, and a staff-console screenshot browser was open during the first four pages. Outside requests went to the session's proxy, where the tool's patterns blocked the tag manager.

**Result then: NOT PASSED.** `/visas` first paint was +209 ms (release runs 960, 960, 960, 901, 960 ms), 9 ms over the limit. An extra set of 5 pairs on `/visas` straight afterwards gave +149 ms; the gate used the first set. Largest paint was within the limit on all nine pages (worst `/package/umrah-economy-15`, +74 ms).

Differences against today, medians, first measurement (`d5d8bc7`) and this one (`dfb076e`):

| Page | First paint: d5d8bc7 | First paint: dfb076e | Largest paint: d5d8bc7 | Largest paint: dfb076e | Bytes: d5d8bc7 | Bytes: dfb076e | Layout shift median: d5d8bc7 | dfb076e |
|---|---|---|---|---|---|---|---|---|
| `/` | +141 ms | +150 ms | −1,951 ms | −2,024 ms | −491,518 | −491,396 | 0 | 0 |
| `/umrah-packages` | +91 ms | +150 ms | −2,159 ms | −2,100 ms | −546,906 | −546,784 | 0 | 0 |
| `/hajj-packages` | +150 ms | +151 ms | −1,050 ms | −1,049 ms | −224,804 | −224,682 | 0 | 0 |
| `/package/umrah-economy-15` | +149 ms | +151 ms | +74 ms | +76 ms | +24,608 | +24,730 | 0 | 0 |
| `/visas` | **+209 ms** | +149 ms | −480 ms | −600 ms | −84,527 | −84,405 | 0 | 0 |
| `/book/umrah-economy-15` | +151 ms | +114 ms | −74 ms | **−601 ms** | −44,649 | **−156,086** | 0 (2 of 5 runs at 0.098) | **0.098** (3 of 5 runs) |
| `/services` | +150 ms | +149 ms | −1,800 ms | −1,801 ms | −457,344 | −457,222 | 0 | 0 |
| `/visas/canada` | +150 ms | +149 ms | −375 ms | −377 ms | −82,281 | −82,159 | 0 | 0 |
| `/umrah-cost-from-pakistan` | +150 ms | +150 ms | −1,050 ms | −1,050 ms | −189,463 | −189,341 | 0 | 0 |

- **Bytes:** the final build is 122 B heavier than `d5d8bc7` on every page but the booking page. That is the larger `site.css` (24,805 against 24,683 B sent), from this round's C1 and C4 fixes.
- **Booking page:** 111,437 B lighter than `d5d8bc7`. The second fix round put the banner back to `kaaba-card.avif` (107,326 B) where `d5d8bc7` sent `kaaba-card.jpg` (218,899 B); its largest paint moved from 3.90 to 3.38 s (median).
- **`/visas` first paint:** +209 ms then, +149 ms now. The release's `/visas` HTML and the files that hold up first paint differ from `d5d8bc7` only by those 122 B of `site.css`. Both values sit on the simulator's 0.90 and 0.96 s steps; the difference between the two sets is how many release runs landed on 0.96 s (four then, one now).
- **`/umrah-packages` first paint:** +91 ms then, +150 ms now. Today's copy gave 0.81 s in three runs then and 0.75 s in all five now.

## Not checked

- The live site, HTTP/2, Cloudflare and TLS.
- Repeat visits with a warm cache.
- Real phones and field data.
- Browsers other than Chromium.
- Pages other than the eleven listed.
- Interactions after load, including choosing a package on the booking page.
- Which element moved in the booking-page layout shifts of this set (the tool does not keep the per-run JSON; the saved runs did not shift).

## Raw data

These files are in the session scratchpad, which can be cleared. The per-run values above are copied here so that this note stands on its own.

- **Gate set:** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/release3/lh/compare.json`. In the same folder: `COMPARE.md` (the tool's own table), `run.log` (time-stamped pairs), `load.log` (load every 20 s), `procs.log` (busiest processes and other browsers), `analysis.txt` (the tables of this note).
- **Saved runs:** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/release3/lh/saved/` (22 Lighthouse JSON files).
- **Scripts and the quiet-machine wait:** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/release3/lh-work/`: `run_all.sh` (driver, pause file and trap), `wait.log`, `driver.log`, `sampler.sh`, `sampler2.sh`, `saved.mjs`, `nearmiss.mjs`, `analyze.mjs`.
- **First measurement (4 December, `d5d8bc7`):** `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/r2/release2/lh/` (`compare.json`, `saved/`, logs) and the extra `/visas` set in `suppl-visas/`.
