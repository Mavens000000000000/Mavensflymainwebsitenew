# Before/after regression check

Compared `the current site (main @ 8d59e6a)` (before) with `the fix branch (559cf2a)` (after).
336 page views compared (every page at 390 px and 1440 px, full page). **334 identical, 2 with a difference.**

| Page | Width | Result | What differs |
|---|---|---|---|
| `/umrah-packages/short-umrah-packages` | mobile | CHANGED | 933 pixels differ (0.05% of the page, area 125,216-328,229); layout/style differs on 1 elements, first span.live-url: width '309' -> '280'; visible text changed (removed ['Home / Umrah packages / Short Umrah Packages from Pakistan — 5, 7 &amp; 10 Days \xa0·\xa0 Live URL: /umrah-packages/short-umrah-packages'], added ['Home / Umrah packages / Short Umrah Packages from Pakistan — 5, 7 & 10 Days \xa0·\xa0 Live URL: /umrah-packages/short-umrah-packages']) |
| `/umrah-packages/short-umrah-packages` | desktop | CHANGED | 1922 pixels differ (0.05% of the page, area 600,212-995,225); layout/style differs on 1 elements, first span.live-url: x '698' -> '669'; visible text changed (removed ['Home / Umrah packages / Short Umrah Packages from Pakistan — 5, 7 &amp; 10 Days \xa0·\xa0 Live URL: /umrah-packages/short-umrah-packages'], added ['Home / Umrah packages / Short Umrah Packages from Pakistan — 5, 7 & 10 Days \xa0·\xa0 Live URL: /umrah-packages/short-umrah-packages']) |

Text anti-aliasing noise: on 101 views a few glyph-edge pixels differ between two renders of the same layout (at most 0.671% of a page). Every element on those views has the same colour, font and size and sits within one pixel of the same position, and the same text; two captures of an unchanged page show the same noise, so it is not counted as a change.
