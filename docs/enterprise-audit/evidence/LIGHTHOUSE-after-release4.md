# MavensFLY public website: lab speed after design round 2 (release 4, 4 December 2026)

Lighthouse 12.8.2 against the live site https://mavensflytravel.com from a cloud container through an HTTPS proxy, mobile preset (simulated slow 4G, 4x CPU slowdown, 412 px wide), with the same tool, pages and number of runs as on 3 December: `tool/enterprise_audit/lighthouse_run.mjs` (34 runs) and a second pass of three more phone runs on the last ten pages (30 runs). 64 runs between 12:44:34 and 12:58:18 UTC on 4 December 2026, after release 4 (`main` at `496c0a0`, live since 12:29 UTC). Page loads only: nothing was clicked or submitted; analytics hit endpoints and the database were blocked. 0 runs failed.

"2 Dec" is `LIGHTHOUSE.md` (before the releases, 34 runs), "3 Dec" is `LIGHTHOUSE-after.md` (after releases 1 to 3, 64 runs). Median per page (the lower middle value when the number of runs is even, as the tool computes it); the 2 December value of the last ten pages is a single run.

**These are lab numbers, not field data.** Machine during the runs: the console build work on the same machine was paused by its gate (`SPEED_RUNNING`) for the whole run, and no Flutter or Dart process appeared among the three busiest processes in any of the 42 load samples; 1-minute load median 0.98 (0.65 to 1.65). Lighthouse benchmark index 1,124 to 2,528 (3 December: 1,138 to 2,176). The run times and load samples are in `round2/release4-speed-run.log`.

| Page | Runs 2 Dec > 3 Dec > 4 Dec | Score | First paint s | Main picture (LCP) s | Blocking ms | Layout shift | Weight KB |
|---|---|---|---|---|---|---|---|
| `/` | 3 > 3 > 3 | 71 > 88 > 97 | 2.9 > 1.1 > 1.4 | 7.0 > 3.7 > 2.6 | 69 > 100 > 75 | 0.000 > 0.000 > 0.000 | 1422 > 1114 > 634 |
| `/umrah-packages` | 3 > 3 > 3 | 75 > 88 > 97 | 2.6 > 1.1 > 1.2 | 5.7 > 3.6 > 2.6 | 68 > 115 > 44 | 0.000 > 0.000 > 0.000 | 1351 > 1187 > 652 |
| `/package/umrah-economy-15` | 3 > 3 > 3 | 80 > 98 > 98 | 2.9 > 1.0 > 1.2 | 4.4 > 2.2 > 2.3 | 60 > 92 > 42 | 0.000 > 0.000 > 0.000 | 458 > 391 > 415 |
| `/visas` | 3 > 3 > 3 | 80 > 97 > 99 | 2.9 > 1.0 > 1.2 | 4.5 > 2.4 > 1.9 | 62 > 107 > 42 | 0.000 > 0.000 > 0.000 | 483 > 416 > 334 |
| `/contact` | 3 > 3 > 3 | 80 > 95 > 99 | 2.9 > 1.0 > 1.2 | 4.4 > 2.4 > 1.9 | 55 > 196 > 60 | 0.000 > 0.000 > 0.000 | 488 > 489 > 369 |
| `/travel-agency-in-lahore` | 3 > 3 > 3 | 79 > 98 > 99 | 2.9 > 1.0 > 1.2 | 4.4 > 2.4 > 2.1 | 62 > 91 > 26 | 0.000 > 0.000 > 0.000 | 490 > 423 > 336 |
| `/book/umrah-economy-15` | 1 > 4 > 4 | 77 > 90 > 96 | 2.9 > 1.0 > 1.2 | 5.0 > 3.1 > 2.6 | 60 > 146 > 42 | 0.000 > 0.000 > 0.000 | 694 > 696 > 544 |
| `/hajj-packages` | 1 > 4 > 4 | 74 > 90 > 97 | 3.0 > 1.0 > 1.2 | 5.6 > 3.5 > 2.48 | 50 > 67 > 26 | 0.000 > 0.000 > 0.000 | 705 > 638 > 418 |
| `/tours` | 1 > 4 > 4 | 78 > 97 > 99 | 3.0 > 1.0 > 1.2 | 4.6 > 2.4 > 2.1 | 53 > 107 > 38 | 0.000 > 0.000 > 0.000 | 689 > 622 > 401 |
| `/guides/ihram-guide` | 1 > 4 > 4 | 78 > 79 > 97 | 2.9 > 1.0 > 1.2 | 4.8 > 3.5 > 2.51 | 63 > 413 > 40 | 0.000 > 0.000 > 0.000 | 703 > 703 > 451 |
| `/umrah-packages/15-days-umrah` | 1 > 4 > 4 | 79 > 86 > 99 | 3.0 > 0.9 > 1.2 | 4.4 > 2.2 > 2.0 | 89 > 240 > 26 | 0.000 > 0.000 > 0.000 | 457 > 458 > 362 |
| `/visas/saudi-arabia-umrah` | 1 > 4 > 4 | 73 > 83 > 97 | 3.0 > 1.0 > 1.2 | 5.7 > 3.6 > 2.49 | 102 > 263 > 44 | 0.000 > 0.000 > 0.000 | 704 > 705 > 452 |
| `/destinations/dubai` | 1 > 4 > 4 | 85 > 92 > 99 | 1.8 > 1.0 > 1.2 | 4.2 > 2.4 > 2.1 | 49 > 250 > 26 | 0.000 > 0.000 > 0.000 | 543 > 476 > 380 |
| `/plan` | 1 > 4 > 4 | 79 > 87 > 98 | 2.9 > 1.0 > 1.2 | 4.4 > 2.8 > 2.2 | 65 > 207 > 57 | 0.000 > 0.000 > 0.000 | 666 > 667 > 436 |
| `/track` | 1 > 4 > 4 | 82 > 96 > 97 | 2.9 > 1.0 > 1.2 | 4.0 > 2.5 > 2.2 | 42 > 113 > 53 | 0.000 > 0.000 > 0.000 | 478 > 479 > 384 |
| `/faqs` | 1 > 4 > 4 | 83 > 98 > 99 | 3.0 > 1.0 > 1.2 | 3.9 > 2.2 > 1.8 | 55 > 39 > 30 | 0.000 > 0.000 > 0.000 | 460 > 393 > 331 |

Main picture within 2.5 s: 12 of 16 pages on 4 December (9 on 3 December, 0 on 2 December). Still above: `/` 2.62 s, `/umrah-packages` 2.57 s, `/book/umrah-economy-15` 2.61 s, `/guides/ihram-guide` 2.51 s.

Against 3 December: the main picture came sooner on 15 of 16 pages, by 0.17 to 1.10 s; `/package/umrah-economy-15` +0.11 s. The first paint came later on every page, by 0.07 to 0.30 s (median 0.18 s across the 16 pages): the shared stylesheet grew from about 12 KB to 25 KB as sent with release 4, and it must arrive before the first text is drawn. The largest difference, on `/`, comes with the widest spread of runs (1.15, 1.36 and 1.69 s).

Per-page first-paint difference against 3 December (ms, medians): `/` +300, `/umrah-packages` +72, `/package/umrah-economy-15` +182, `/visas` +157, `/contact` +198, `/travel-agency-in-lahore` +178, `/book/umrah-economy-15` +146, `/hajj-packages` +160, `/tours` +227, `/guides/ihram-guide` +181, `/umrah-packages/15-days-umrah` +257, `/visas/saudi-arabia-umrah` +187, `/destinations/dubai` +168, `/plan` +193, `/track` +180, `/faqs` +144.

Weight: 15 of 16 pages are lighter than on 3 December; `/package/umrah-economy-15` is 24 KB heavier: one more picture (11 KB), the larger stylesheet (12 KB) and about 1 KB in the page and scripts. On `/hajj-packages` the largest element painted is now the introduction paragraph (C1), not the banner photograph.

Desktop preset, one run each on six pages (2 Dec > 3 Dec > 4 Dec):

- `/`: score 93 > 100 > 98; first paint 0.9 > 0.3 > 0.6 s; main picture 1.7 > 0.7 > 1.0 s
- `/umrah-packages`: score 95 > 100 > 100; first paint 0.9 > 0.3 > 0.4 s; main picture 1.3 > 0.7 > 0.7 s
- `/package/umrah-economy-15`: score 97 > 100 > 100; first paint 0.9 > 0.3 > 0.4 s; main picture 1.1 > 0.6 > 0.6 s
- `/visas`: score 96 > 100 > 100; first paint 0.9 > 0.3 > 0.4 s; main picture 1.1 > 0.6 > 0.5 s
- `/contact`: score 96 > 100 > 100; first paint 0.9 > 0.3 > 0.4 s; main picture 1.2 > 0.5 > 0.6 s
- `/travel-agency-in-lahore`: score 96 > 100 > 100; first paint 0.9 > 0.4 > 0.4 s; main picture 1.2 > 0.6 > 0.5 s

Accessibility, best practices and search scores per run are in the JSON. Per-run data: `lighthouse-after-release4.json` (the same fields as `lighthouse-after.json`); raw Lighthouse reports were kept in the session's scratch folder only.
