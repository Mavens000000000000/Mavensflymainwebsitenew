# Lab speed comparison: current site against the fix branch

Lighthouse mobile settings (simulated slow 4G, 4x CPU slowdown), 3 runs per page per copy, median shown. Both copies were served by the same local nginx on the test machine, runs alternated between them.
Local copies have no CDN and no network distance: **read the difference between the two columns, not the absolute values.** Analytics was blocked on both. These are lab numbers, not field data.

| Page | Copy | Score | First paint s | Largest paint s | Blocking ms | Layout shift | Speed index s | Requests | Origins contacted | Render-blocking files |
|---|---|---|---|---|---|---|---|---|---|---|
| `/` | before | 72 | 2.61 | 7.44 | 0 | 0.000 | 2.61 | 29 | 4 | 2: fonts.googleapis.com/css2?family=Montserrat:, /assets/css/site.css |
| `/` | after | 80 | 0.76 | 5.26 | 88 | 0.000 | 0.79 | 24 | 2 | 1: /assets/css/site.css |
| `/umrah-packages` | before | 85 | 2.61 | 3.81 | 0 | 0.000 | 2.61 | 21 | 4 | 2: fonts.googleapis.com/css2?family=Montserrat:, /assets/css/site.css |
| `/umrah-packages` | after | 79 | 0.81 | 5.83 | 0 | 0.000 | 0.81 | 19 | 2 | 1: /assets/css/site.css |
| `/package/umrah-economy-15` | before | 91 | 2.45 | 3.05 | 0 | 0.000 | 2.45 | 16 | 4 | 2: fonts.googleapis.com/css2?family=Montserrat:, /assets/css/site.css |
| `/package/umrah-economy-15` | after | 97 | 0.75 | 2.55 | 9 | 0.000 | 0.75 | 14 | 2 | 1: /assets/css/site.css |
| `/visas` | before | 90 | 2.61 | 3.09 | 0 | 0.008 | 2.61 | 16 | 4 | 2: fonts.googleapis.com/css2?family=Montserrat:, /assets/css/site.css |
| `/visas` | after | 96 | 0.81 | 2.76 | 0 | 0.000 | 0.81 | 14 | 2 | 1: /assets/css/site.css |
