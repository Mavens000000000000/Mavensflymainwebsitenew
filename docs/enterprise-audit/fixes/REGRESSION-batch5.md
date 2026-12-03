# Before/after regression check

Compared `the visible-fix branch before the three repairs (commit 36bb94a)` (before) with `the same branch with the three repairs (commit 91ac287)` (after).
336 page views compared (every page at 390 px and 1440 px, full page). **306 identical, 30 with a difference.**

| Page | Width | Result | What differs |
|---|---|---|---|
| `/destinations/abu-dhabi` | mobile | CHANGED | links changed (43 -> 43; e.g. ['/visas/uae'] / []) |
| `/destinations/abu-dhabi` | desktop | CHANGED | links changed (43 -> 43; e.g. ['/visas/uae'] / []) |
| `/destinations/baku` | mobile | CHANGED | links changed (43 -> 43; e.g. ['/visas/azerbaijan'] / []) |
| `/destinations/baku` | desktop | CHANGED | links changed (43 -> 43; e.g. ['/visas/azerbaijan'] / []) |
| `/destinations/bangkok` | mobile | CHANGED | links changed (44 -> 44; e.g. ['/visas/thailand'] / []) |
| `/destinations/bangkok` | desktop | CHANGED | links changed (44 -> 44; e.g. ['/visas/thailand'] / []) |
| `/destinations/cairo` | mobile | CHANGED | links changed (44 -> 44; e.g. ['/visas/egypt'] / []) |
| `/destinations/cairo` | desktop | CHANGED | links changed (44 -> 44; e.g. ['/visas/egypt'] / []) |
| `/destinations/cappadocia` | mobile | CHANGED | links changed (43 -> 43; e.g. ['/visas/turkey'] / []) |
| `/destinations/cappadocia` | desktop | CHANGED | links changed (43 -> 43; e.g. ['/visas/turkey'] / []) |
| `/destinations/doha` | mobile | CHANGED | links changed (44 -> 44; e.g. ['/visas/qatar'] / []) |
| `/destinations/doha` | desktop | CHANGED | links changed (44 -> 44; e.g. ['/visas/qatar'] / []) |
| `/destinations/dubai` | mobile | CHANGED | links changed (44 -> 44; e.g. ['/visas/uae'] / []) |
| `/destinations/dubai` | desktop | CHANGED | links changed (44 -> 44; e.g. ['/visas/uae'] / []) |
| `/destinations/istanbul` | mobile | CHANGED | links changed (44 -> 44; e.g. ['/visas/turkey'] / []) |
| `/destinations/istanbul` | desktop | CHANGED | links changed (44 -> 44; e.g. ['/visas/turkey'] / []) |
| `/destinations/kuala-lumpur` | mobile | CHANGED | links changed (44 -> 44; e.g. ['/visas/malaysia'] / []) |
| `/destinations/kuala-lumpur` | desktop | CHANGED | links changed (44 -> 44; e.g. ['/visas/malaysia'] / []) |
| `/destinations/langkawi` | mobile | CHANGED | links changed (43 -> 43; e.g. ['/visas/malaysia'] / []) |
| `/destinations/langkawi` | desktop | CHANGED | links changed (43 -> 43; e.g. ['/visas/malaysia'] / []) |
| `/destinations/london` | mobile | CHANGED | links changed (44 -> 44; e.g. ['/visas/united-kingdom'] / []) |
| `/destinations/london` | desktop | CHANGED | links changed (44 -> 44; e.g. ['/visas/united-kingdom'] / []) |
| `/destinations/paris` | mobile | CHANGED | links changed (44 -> 44; e.g. ['/visas/france'] / []) |
| `/destinations/paris` | desktop | CHANGED | links changed (44 -> 44; e.g. ['/visas/france'] / []) |
| `/destinations/phuket` | mobile | CHANGED | links changed (43 -> 43; e.g. ['/visas/thailand'] / []) |
| `/destinations/phuket` | desktop | CHANGED | links changed (43 -> 43; e.g. ['/visas/thailand'] / []) |
| `/destinations/singapore` | mobile | CHANGED | links changed (44 -> 44; e.g. ['/visas/singapore'] / []) |
| `/destinations/singapore` | desktop | CHANGED | links changed (44 -> 44; e.g. ['/visas/singapore'] / []) |
| `/destinations/switzerland` | mobile | CHANGED | links changed (44 -> 44; e.g. ['/visas/schengen'] / []) |
| `/destinations/switzerland` | desktop | CHANGED | links changed (44 -> 44; e.g. ['/visas/schengen'] / []) |

Text anti-aliasing noise: on 15 views a few glyph-edge pixels differ between two renders of the same layout (at most 0.098% of a page). Every element on those views has the same colour, font and size and sits within one pixel of the same position, and the same text; two captures of an unchanged page show the same noise, so it is not counted as a change.
