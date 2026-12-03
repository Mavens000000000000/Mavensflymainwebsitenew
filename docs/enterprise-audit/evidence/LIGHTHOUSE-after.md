# MavensFLY public website: lab speed after the releases of 3 December 2026

Lighthouse 12.8.2 against the live site https://mavensflytravel.com from a cloud container through an HTTPS proxy, mobile preset (simulated slow 4G, 4x CPU slowdown, 412 px wide). 64 runs between 08:36 and 08:56 UTC on 3 December 2026, after releases 1 to 3 (`main` at `c00bbbf`). Page loads only: nothing was clicked or submitted; analytics hit endpoints were blocked.
"Before" is `LIGHTHOUSE.md` in this folder (2 December, 34 runs). Median per page; the "before" value of the last ten pages is a single run.
**These are lab numbers, not field data.** The test machine was shared with other work during the after-run (Lighthouse benchmark index 1,138 to 2,176 against 1,500 to 2,016 before), which inflates blocking time; most blocking time on every page belongs to Google Tag Manager, which the releases did not change.

| Page | Runs before > after | Score | First paint s | Main picture (LCP) s | Blocking ms (median; lowest after) | Layout shift | Weight KB |
|---|---|---|---|---|---|---|---|
| `/` | 3 > 3 | 71 > 88 | 2.9 > 1.1 | 7.0 > 3.7 | 69 > 100 (70) | 0.000 | 1422 > 1114 |
| `/umrah-packages` | 3 > 3 | 75 > 88 | 2.6 > 1.1 | 5.7 > 3.6 | 68 > 115 (102) | 0.000 | 1351 > 1187 |
| `/package/umrah-economy-15` | 3 > 3 | 80 > 98 | 2.9 > 1.0 | 4.4 > 2.2 | 60 > 92 (56) | 0.000 | 458 > 391 |
| `/visas` | 3 > 3 | 80 > 97 | 2.9 > 1.0 | 4.5 > 2.4 | 62 > 107 (104) | 0.000 | 483 > 416 |
| `/contact` | 3 > 3 | 80 > 95 | 2.9 > 1.0 | 4.4 > 2.4 | 55 > 196 (150) | 0.000 | 488 > 489 |
| `/travel-agency-in-lahore` | 3 > 3 | 79 > 98 | 2.9 > 1.0 | 4.4 > 2.4 | 62 > 91 (37) | 0.000 | 490 > 423 |
| `/book/umrah-economy-15` | 1 > 4 | 77 > 90 | 2.9 > 1.0 | 5.0 > 3.1 | 60 > 146 (106) | 0.000 | 694 > 696 |
| `/hajj-packages` | 1 > 4 | 74 > 90 | 3.0 > 1.0 | 5.6 > 3.5 | 50 > 67 (62) | 0.000 | 705 > 638 |
| `/tours` | 1 > 4 | 78 > 97 | 3.0 > 1.0 | 4.6 > 2.4 | 53 > 107 (87) | 0.000 | 689 > 622 |
| `/guides/ihram-guide` | 1 > 4 | 78 > 79 | 2.9 > 1.0 | 4.8 > 3.5 | 63 > 413 (77) | 0.000 | 703 > 703 |
| `/umrah-packages/15-days-umrah` | 1 > 4 | 79 > 86 | 3.0 > 0.9 | 4.4 > 2.2 | 89 > 240 (116) | 0.000 | 457 > 458 |
| `/visas/saudi-arabia-umrah` | 1 > 4 | 73 > 83 | 3.0 > 1.0 | 5.7 > 3.6 | 102 > 263 (220) | 0.000 | 704 > 705 |
| `/destinations/dubai` | 1 > 4 | 85 > 92 | 1.8 > 1.0 | 4.2 > 2.4 | 49 > 250 (146) | 0.000 | 543 > 476 |
| `/plan` | 1 > 4 | 79 > 87 | 2.9 > 1.0 | 4.4 > 2.8 | 65 > 207 (188) | 0.000 | 666 > 667 |
| `/track` | 1 > 4 | 82 > 96 | 2.9 > 1.0 | 4.0 > 2.5 | 42 > 113 (86) | 0.000 | 478 > 479 |
| `/faqs` | 1 > 4 | 83 > 98 | 3.0 > 1.0 | 3.9 > 2.2 | 55 > 39 (38) | 0.000 | 460 > 393 |

Main picture within 2.5 s: 9 of 16 pages after (0 of 16 before). Still above: `/` 3.7 s, `/umrah-packages` 3.6 s, `/book/umrah-economy-15` 3.1 s, `/hajj-packages` 3.5 s, `/guides/ihram-guide` 3.5 s, `/visas/saudi-arabia-umrah` 3.6 s, `/plan` 2.8 s.

Why those pages miss: the banner photograph is the largest element painted and its file is heavy (`kaaba-hero.jpg` 315 KB on 33 pages, `kaaba-card.jpg` 213 KB, `plan-map.jpg` 155 KB). On the simulated connection the page needs about 1.35 s plus one second for every 200 KB on the path to that photograph (HTML, stylesheet, two fonts, the photograph).

Accessibility 98 to 100, best practices 100, search 100 on every page except `/book/umrah-economy-15` (69): that page is deliberately kept out of search results since release 1 (`X-Robots-Tag: noindex, follow`), which the search score counts as a failure.

Desktop preset, one run each on six pages: score 100 on all six, main picture 0.5 to 0.7 s (1.1 to 1.7 s before).

Per-run data: `lighthouse-after.json`.
