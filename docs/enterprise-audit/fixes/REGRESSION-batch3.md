# Before/after regression check

Compared `the visible-fix branch before the repairs (commit 87b8b02)` (before) with `the same branch with the three repairs (commit de12287)` (after).
336 page views compared (every page at 390 px and 1440 px, full page). **334 identical, 2 with a difference.**

| Page | Width | Result | What differs |
|---|---|---|---|
| `/umrah-packages` | mobile | CHANGED | page size 390x8888 -> 390x9062; number of visible elements 274 -> 277; layout/style differs on 213 elements, first main#main: height '7510' -> '7684'; visible text changed (removed [], added ['Book now →', 'Book now →']); links changed (51 -> 54; e.g. ['/book/umrah-economy-15', '/book/umrah-executive-10'] / []) |
| `/umrah-packages` | desktop | CHANGED | page size 1440x3978 -> 1440x4036; number of visible elements 252 -> 255; layout/style differs on 187 elements, first main#main: height '3405' -> '3463'; visible text changed (removed [], added ['Book now →', 'Book now →']); links changed (51 -> 54; e.g. ['/book/umrah-economy-15', '/book/umrah-executive-10'] / []) |

Text anti-aliasing noise: on 19 views a few glyph-edge pixels differ between two renders of the same layout (at most 0.077% of a page). Every element on those views has the same colour, font and size and sits within one pixel of the same position, and the same text; two captures of an unchanged page show the same noise, so it is not counted as a change.
