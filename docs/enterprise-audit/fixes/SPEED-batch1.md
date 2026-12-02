# Lab speed comparison: current site against the fix branch

Lighthouse mobile settings (simulated slow 4G, 4x CPU slowdown), 3 runs per page per copy, median shown. Both copies were served by the same local nginx on the test machine, runs alternated between them.
Local copies have no CDN and no network distance: **read the difference between the two columns, not the absolute values.** Analytics was blocked on both. These are lab numbers, not field data.

| Page | Copy | Score | First paint s | Largest paint s | Blocking ms | Layout shift | Speed index s | Requests | Origins contacted | Render-blocking files |
|---|---|---|---|---|---|---|---|---|---|---|
| `/` | before | 72 | 2.64 | 7.46 | 0 | 0.000 | 2.64 | 29 | 4 | 2: fonts.googleapis.com/css2?family=Montserrat:, /assets/css/site.css |
| `/` | after | 75 | 0.79 | 7.80 | 85 | 0.000 | 0.79 | 28 | 2 | 1: /assets/css/site.css |
| `/umrah-packages` | before | 75 | 2.60 | 6.26 | 0 | 0.000 | 2.60 | 21 | 4 | 2: fonts.googleapis.com/css2?family=Montserrat:, /assets/css/site.css |
| `/umrah-packages` | after | 78 | 0.75 | 6.15 | 54 | 0.000 | 0.81 | 20 | 2 | 1: /assets/css/site.css |
| `/package/umrah-economy-15` | before | 90 | 2.61 | 3.04 | 0 | 0.000 | 2.61 | 16 | 4 | 2: fonts.googleapis.com/css2?family=Montserrat:, /assets/css/site.css |
| `/package/umrah-economy-15` | after | 90 | 0.75 | 3.00 | 230 | 0.000 | 0.75 | 15 | 2 | 1: /assets/css/site.css |
| `/visas` | before | 90 | 2.65 | 3.10 | 0 | 0.008 | 2.65 | 16 | 4 | 2: fonts.googleapis.com/css2?family=Montserrat:, /assets/css/site.css |
| `/visas` | after | 93 | 0.81 | 3.21 | 47 | 0.000 | 0.81 | 15 | 2 | 1: /assets/css/site.css |
