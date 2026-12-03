# Before/after regression check

Compared `the visible-fix branch before the form change (commit de12287)` (before) with `the same branch with the form change (commit 36bb94a)` (after).
336 page views compared (every page at 390 px and 1440 px, full page). **336 identical, 0 with a difference.**

No page differs in layout, style, visible text, title, links, images or console output.

Text anti-aliasing noise: on 17 views a few glyph-edge pixels differ between two renders of the same layout (at most 0.077% of a page). Every element on those views has the same colour, font and size and sits within one pixel of the same position, and the same text; two captures of an unchanged page show the same noise, so it is not counted as a change.
