# Lab speed comparison: current site against the fix branch

Lighthouse mobile settings (simulated slow 4G, 4x CPU slowdown), 3 runs per page per copy, median shown. Both copies were served by the same local nginx on the test machine, runs alternated between them.
Local copies have no CDN and no network distance: **read the difference between the two columns, not the absolute values.** Analytics was blocked on both. These are lab numbers, not field data.

| Page | Copy | Score | First paint s | Largest paint s | Blocking ms | Layout shift | Speed index s | Requests | Origins contacted | Render-blocking files |
|---|---|---|---|---|---|---|---|---|---|---|
| `/umrah-packages` | before | 79 | 0.97 | 5.40 | 128 | 0.000 | 1.08 | 22 | 3 | 2: /assets/css/r2-c2.css?v=20261203.3, /assets/css/site.css?v=20261203.3 |
| `/umrah-packages` | after | 80 | 0.90 | 5.40 | 0 | 0.000 | 0.90 | 21 | 3 | 1: /assets/css/site.css?v=20261203.3 |
| `/` | before | 79 | 0.80 | 5.25 | 134 | 0.000 | 0.86 | 26 | 3 | 1: /assets/css/site.css?v=20261203.3 |
| `/` | after | 80 | 0.91 | 5.27 | 70 | 0.000 | 0.92 | 26 | 3 | 1: /assets/css/site.css?v=20261203.3 |
