# Lab speed comparison: current site against the fix branch

Lighthouse mobile settings (simulated slow 4G, 4x CPU slowdown), 3 runs per page per copy, median shown. Both copies were served by the same local nginx on the test machine, runs alternated between them.
Local copies have no CDN and no network distance: **read the difference between the two columns, not the absolute values.** Analytics was blocked on both. These are lab numbers, not field data.

| Page | Copy | Score | First paint s | Largest paint s | Blocking ms | Layout shift | Speed index s | Requests | Origins contacted | Render-blocking files |
|---|---|---|---|---|---|---|---|---|---|---|
| `/package/umrah-economy-15` | before | 96 | 0.90 | 2.70 | 0 | 0.000 | 0.90 | 17 | 3 | 2: /assets/css/r2-c7.css?v=20261203.3, /assets/css/site.css?v=20261203.3 |
| `/package/umrah-economy-15` | after | 97 | 0.90 | 2.63 | 0 | 0.000 | 0.90 | 16 | 3 | 1: /assets/css/site.css?v=20261203.3 |
| `/package/turkey-tour` | before | 96 | 0.92 | 2.85 | 0 | 0.000 | 0.92 | 17 | 3 | 2: /assets/css/site.css?v=20261203.3, /assets/css/r2-c7.css?v=20261203.3 |
| `/package/turkey-tour` | after | 96 | 0.90 | 2.85 | 0 | 0.000 | 0.90 | 16 | 3 | 1: /assets/css/site.css?v=20261203.3 |
| `/` | before | 80 | 0.78 | 5.33 | 0 | 0.000 | 0.78 | 26 | 3 | 1: /assets/css/site.css?v=20261203.3 |
| `/` | after | 80 | 0.90 | 5.33 | 0 | 0.000 | 0.90 | 26 | 3 | 1: /assets/css/site.css?v=20261203.3 |
