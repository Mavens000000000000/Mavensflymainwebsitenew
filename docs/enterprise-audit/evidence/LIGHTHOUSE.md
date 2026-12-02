# MavensFLY public website — Lighthouse lab results

Lighthouse 12.8.2, run against the live site https://mavensflytravel.com from a cloud container through an HTTPS proxy.
Mobile runs use the Lighthouse mobile preset (simulated slow 4G, 4x CPU slowdown, 412 px wide). Desktop runs use the desktop preset.
Where a page was run three times the table shows the median. **These are lab numbers, not field data**: real visitors in Pakistan on real phones will differ. Field data (Chrome UX Report) could not be retrieved.
Analytics hit endpoints were blocked so test visits are not counted as visitors; Tag Manager itself still loaded.

| Page | Device | Runs | Perf | A11y | Best pr. | SEO | FCP s | LCP s | TBT ms | CLS | Speed idx s | Weight KB | Requests |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `/` | mobile | 3 | 71 | 98 | 100 | 100 | 2.9 | 7.0 | 69 | 0.000 | 2.9 | 1422 | 31 |
| `/` | desktop | 1 | 93 | 98 | 100 | 100 | 0.9 | 1.7 | 0 | 0.009 | 0.9 | 1422 | 31 |
| `/umrah-packages` | mobile | 3 | 75 | 98 | 100 | 100 | 2.6 | 5.7 | 68 | 0.000 | 2.6 | 1351 | 23 |
| `/umrah-packages` | desktop | 1 | 95 | 98 | 100 | 100 | 0.9 | 1.3 | 0 | 0.001 | 1.0 | 1506 | 25 |
| `/package/umrah-economy-15` | mobile | 3 | 80 | 100 | 100 | 100 | 2.9 | 4.4 | 60 | 0.000 | 2.9 | 458 | 18 |
| `/package/umrah-economy-15` | desktop | 1 | 97 | 100 | 100 | 100 | 0.9 | 1.1 | 0 | 0.001 | 1.0 | 458 | 18 |
| `/visas` | mobile | 3 | 80 | 98 | 100 | 100 | 2.9 | 4.5 | 62 | 0.000 | 2.9 | 483 | 18 |
| `/visas` | desktop | 1 | 96 | 98 | 100 | 100 | 0.9 | 1.1 | 0 | 0.000 | 1.0 | 483 | 18 |
| `/contact` | mobile | 3 | 80 | 100 | 100 | 100 | 2.9 | 4.4 | 55 | 0.000 | 2.9 | 488 | 18 |
| `/contact` | desktop | 1 | 96 | 100 | 100 | 100 | 0.9 | 1.2 | 0 | 0.001 | 1.0 | 488 | 18 |
| `/travel-agency-in-lahore` | mobile | 3 | 79 | 98 | 100 | 100 | 2.9 | 4.4 | 62 | 0.000 | 2.9 | 490 | 18 |
| `/travel-agency-in-lahore` | desktop | 1 | 96 | 98 | 100 | 100 | 0.9 | 1.2 | 0 | 0.001 | 1.0 | 490 | 18 |
| `/book/umrah-economy-15` | mobile | 1 | 77 | 100 | 100 | 100 | 2.9 | 5.0 | 60 | 0.000 | 2.9 | 694 | 27 |
| `/hajj-packages` | mobile | 1 | 74 | 100 | 100 | 100 | 3.0 | 5.6 | 50 | 0.000 | 3.0 | 705 | 18 |
| `/tours` | mobile | 1 | 78 | 98 | 100 | 100 | 3.0 | 4.6 | 53 | 0.000 | 3.0 | 689 | 20 |
| `/guides/ihram-guide` | mobile | 1 | 78 | 100 | 100 | 100 | 2.9 | 4.8 | 63 | 0.000 | 2.9 | 703 | 18 |
| `/umrah-packages/15-days-umrah` | mobile | 1 | 79 | 98 | 100 | 100 | 3.0 | 4.4 | 89 | 0.000 | 3.0 | 457 | 18 |
| `/visas/saudi-arabia-umrah` | mobile | 1 | 73 | 100 | 100 | 100 | 3.0 | 5.7 | 102 | 0.000 | 3.0 | 704 | 18 |
| `/destinations/dubai` | mobile | 1 | 85 | 100 | 100 | 100 | 1.8 | 4.2 | 49 | 0.000 | 2.0 | 543 | 19 |
| `/plan` | mobile | 1 | 79 | 100 | 100 | 100 | 2.9 | 4.4 | 65 | 0.000 | 2.9 | 666 | 27 |
| `/track` | mobile | 1 | 82 | 98 | 100 | 100 | 2.9 | 4.0 | 42 | 0.000 | 2.9 | 478 | 26 |
| `/faqs` | mobile | 1 | 83 | 100 | 100 | 100 | 3.0 | 3.9 | 55 | 0.000 | 3.0 | 460 | 18 |

## Largest element painted (LCP element) per page

- `/` mobile — `div#page-home > section.hero > div.hero-bg > img` — <img src="/assets/kaaba-hero.jpg" alt="Pilgrims gathered around the Kaaba in Makkah" fetchpriority="high">
- `/` desktop — `div#page-home > section.hero > div.hero-bg > img` — <img src="/assets/kaaba-hero.jpg" alt="Pilgrims gathered around the Kaaba in Makkah" fetchpriority="high">
- `/umrah-packages` mobile — `div#page-packages > section.page-hero > div.hero-bg > img` — <img src="/assets/kaaba-hero.jpg" alt="Pilgrims gathered around the Kaaba in Makkah" loading="lazy">
- `/umrah-packages` desktop — `div#page-packages > section.page-hero > div.hero-bg > img` — <img src="/assets/kaaba-hero.jpg" alt="Pilgrims gathered around the Kaaba in Makkah" loading="lazy">
- `/package/umrah-economy-15` mobile — `div#page-detail > section.page-hero > div.hero-bg > img#dHeroImg` — <img id="dHeroImg" src="/assets/madinah.jpg" alt="Al-Masjid an-Nabawi in Madinah at golden hour" loading="lazy">
- `/package/umrah-economy-15` desktop — `div#page-detail > section.page-hero > div.hero-bg > img#dHeroImg` — <img id="dHeroImg" src="/assets/madinah.jpg" alt="Al-Masjid an-Nabawi in Madinah at golden hour" loading="lazy">
- `/visas` mobile — `div#page-visas > section.page-hero > div.hero-bg > img` — <img src="/assets/visa-paris.jpg" alt="The Eiffel Tower in Paris" loading="lazy">
- `/visas` desktop — `div#page-visas > section.page-hero > div.hero-bg > img` — <img src="/assets/visa-paris.jpg" alt="The Eiffel Tower in Paris" loading="lazy">
- `/contact` mobile — `div#page-contact > section.page-hero > div.hero-bg > img` — <img src="/assets/office.jpg" alt="The MavensFLY office in Lahore" loading="lazy">
- `/contact` desktop — `div#page-contact > section.page-hero > div.hero-bg > img` — <img src="/assets/office.jpg" alt="The MavensFLY office in Lahore" loading="lazy">
- `/travel-agency-in-lahore` mobile — `div#page-agency-lahore > section.page-hero > div.hero-bg > img` — <img src="/assets/office.jpg" alt="The MavensFLY office in Lahore" loading="lazy">
- `/travel-agency-in-lahore` desktop — `div#page-agency-lahore > section.page-hero > div.hero-bg > img` — <img src="/assets/office.jpg" alt="The MavensFLY office in Lahore" loading="lazy">
- `/book/umrah-economy-15` mobile — `div#page-book > section.page-hero > div.hero-bg > img` — <img src="/assets/kaaba-card.jpg" alt="The Kaaba in Makkah with pilgrims in the courtyard" loading="lazy">
- `/hajj-packages` mobile — `div#page-hajj > section.page-hero > div.hero-bg > img` — <img src="/assets/kaaba-hero.jpg" alt="Pilgrims gathered around the Kaaba in Makkah" loading="lazy">
- `/tours` mobile — `div#page-tours > section.page-hero > div.hero-bg > img` — <img src="/assets/tour-istanbul.jpg" alt="Galata Tower, Istanbul — representative photo" loading="lazy">
- `/guides/ihram-guide` mobile — `div#page-guide-ihram-guide > section.page-hero > div.hero-bg > img` — <img src="/assets/kaaba-hero.jpg" alt="Pilgrims gathered around the Kaaba in Makkah" loading="lazy">
- `/umrah-packages/15-days-umrah` mobile — `div#page-duration-15-days-umrah > section.page-hero > div.hero-bg > img` — <img src="/assets/madinah.jpg" alt="Al-Masjid an-Nabawi in Madinah at golden hour" loading="lazy">
- `/visas/saudi-arabia-umrah` mobile — `div#page-visa-country > section.page-hero > div.hero-bg > img` — <img src="/assets/kaaba-hero.jpg" alt="Pilgrims gathered around the Kaaba in Makkah" loading="lazy">
- `/destinations/dubai` mobile — `div#page-dest-dubai > section.page-hero > div.hero-bg > img` — <img src="/assets/hotel-resort.jpg" alt="Beach resort pool at sunset — representative photo" loading="lazy">
- `/plan` mobile — `div#page-plan > section.page-hero > div.hero-bg > img` — <img src="/assets/plan-map.jpg" alt="Hands holding a pen and notebook over a world map, planning a journey" loading="lazy">
- `/track` mobile — `div#page-track > section.page-hero > div.hero-bg > img` — <img src="/assets/madinah.jpg" alt="Al-Masjid an-Nabawi in Madinah at golden hour" loading="lazy">
- `/faqs` mobile — `div#page-faqs > section.page-hero > div.hero-bg > img` — <img src="/assets/madinah.jpg" alt="Al-Masjid an-Nabawi in Madinah at golden hour" loading="lazy">

## Checks that did not pass (first run of each page)

### `/` — mobile

- performance: First Contentful Paint (2.9 s)
- performance: Largest Contentful Paint (4.7 s)
- performance: Use efficient cache lifetimes (Est savings of 804 KiB)
- performance: Improve image delivery (Est savings of 697 KiB)
- performance: Network dependency tree
- performance: Render blocking requests (Est savings of 1,110 ms)
- performance: Time to Interactive (4.7 s)
- performance: Eliminate render-blocking resources (Est savings of 910 ms)
- performance: Properly size images (Est savings of 433 KiB)
- performance: Minify JavaScript (Est savings of 2 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 317 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (22 resources found)
- performance: Largest Contentful Paint element (4,730 ms)
- performance: Image elements do not have explicit `width` and `height`
- accessibility: Heading elements are not in a sequentially-descending order

Estimated savings: Initial server response time was short (323 ms, 0 KB); Eliminate render-blocking resources (909 ms, 0 KB); Minify JavaScript (0 ms, 2 KB); Reduce unused JavaScript (0 ms, 77 KB); Serve images in next-gen formats (600 ms, 317 KB); Properly size images (400 ms, 433 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 115 KB, main thread 119 ms; Google Fonts 75 KB, main thread 6 ms; Cloudflare 10 KB, main thread 25 ms

### `/` — desktop

- performance: Largest Contentful Paint (1.7 s)
- performance: Use efficient cache lifetimes (Est savings of 804 KiB)
- performance: Improve image delivery (Est savings of 709 KiB)
- performance: Network dependency tree
- performance: Render blocking requests (Est savings of 180 ms)
- performance: Eliminate render-blocking resources (Est savings of 180 ms)
- performance: Properly size images (Est savings of 606 KiB)
- performance: Minify JavaScript (Est savings of 2 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 317 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (22 resources found)
- performance: Largest Contentful Paint element (1,660 ms)
- performance: Image elements do not have explicit `width` and `height`
- accessibility: Heading elements are not in a sequentially-descending order

Estimated savings: Initial server response time was short (140 ms, 0 KB); Eliminate render-blocking resources (179 ms, 0 KB); Minify JavaScript (0 ms, 2 KB); Reduce unused JavaScript (90 ms, 77 KB); Serve images in next-gen formats (180 ms, 317 KB); Properly size images (270 ms, 606 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 115 KB, main thread 38 ms; Google Fonts 75 KB, main thread 2 ms; Cloudflare 10 KB, main thread 9 ms

### `/umrah-packages` — mobile

- performance: First Contentful Paint (2.6 s)
- performance: Largest Contentful Paint (5.5 s)
- performance: Use efficient cache lifetimes (Est savings of 761 KiB)
- performance: Forced reflow
- performance: Improve image delivery (Est savings of 932 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests (Est savings of 1,690 ms)
- performance: Time to Interactive (5.5 s)
- performance: Max Potential First Input Delay (150 ms)
- performance: Eliminate render-blocking resources (Est savings of 1,690 ms)
- performance: Properly size images (Est savings of 552 KiB)
- performance: Defer offscreen images (Est savings of 67 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 290 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (14 resources found)
- performance: Largest Contentful Paint element (5,490 ms)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`
- accessibility: Heading elements are not in a sequentially-descending order

Estimated savings: Initial server response time was short (94 ms, 0 KB); Defer offscreen images (210 ms, 67 KB); Eliminate render-blocking resources (1693 ms, 0 KB); Reduce unused JavaScript (210 ms, 77 KB); Serve images in next-gen formats (620 ms, 290 KB); Properly size images (1040 ms, 552 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 115 KB, main thread 208 ms; Google Fonts 75 KB, main thread 4 ms; Cloudflare 10 KB, main thread 33 ms

### `/umrah-packages` — desktop

- performance: Largest Contentful Paint (1.3 s)
- performance: Use efficient cache lifetimes (Est savings of 867 KiB)
- performance: Improve image delivery (Est savings of 1,062 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests (Est savings of 190 ms)
- performance: Eliminate render-blocking resources (Est savings of 190 ms)
- performance: Properly size images (Est savings of 935 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 341 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (16 resources found)
- performance: Largest Contentful Paint element (1,330 ms)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`
- accessibility: Heading elements are not in a sequentially-descending order

Estimated savings: Initial server response time was short (69 ms, 0 KB); Eliminate render-blocking resources (189 ms, 0 KB); Reduce unused JavaScript (90 ms, 77 KB); Serve images in next-gen formats (90 ms, 341 KB); Properly size images (270 ms, 935 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 116 KB, main thread 39 ms; Google Fonts 75 KB, main thread 1 ms; Cloudflare 10 KB, main thread 12 ms

### `/package/umrah-economy-15` — mobile

- performance: First Contentful Paint (1.9 s)
- performance: Largest Contentful Paint (4.4 s)
- performance: Use efficient cache lifetimes (Est savings of 155 KiB)
- performance: Improve image delivery (Est savings of 144 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests
- performance: Time to Interactive (4.4 s)
- performance: Max Potential First Input Delay (130 ms)
- performance: Eliminate render-blocking resources (Est savings of 0 ms)
- performance: Properly size images (Est savings of 117 KiB)
- performance: Defer offscreen images (Est savings of 67 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 107 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (9 resources found)
- performance: Largest Contentful Paint element (4,350 ms)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`

Estimated savings: Initial server response time was short (60 ms, 0 KB); Defer offscreen images (400 ms, 67 KB); Reduce unused JavaScript (400 ms, 77 KB); Serve images in next-gen formats (570 ms, 107 KB); Properly size images (570 ms, 117 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 115 KB, main thread 155 ms; Google Fonts 75 KB, main thread 5 ms; Cloudflare 10 KB, main thread 37 ms

### `/package/umrah-economy-15` — desktop

- performance: First Contentful Paint (0.9 s)
- performance: Use efficient cache lifetimes (Est savings of 155 KiB)
- performance: Improve image delivery (Est savings of 155 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests (Est savings of 270 ms)
- performance: Eliminate render-blocking resources (Est savings of 270 ms)
- performance: Properly size images (Est savings of 122 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 107 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (9 resources found)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`

Estimated savings: Initial server response time was short (65 ms, 0 KB); Eliminate render-blocking resources (265 ms, 0 KB); Reduce unused JavaScript (0 ms, 77 KB); Serve images in next-gen formats (60 ms, 107 KB); Properly size images (60 ms, 122 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 116 KB, main thread 33 ms; Google Fonts 75 KB, main thread 2 ms; Cloudflare 10 KB, main thread 9 ms

### `/visas` — mobile

- performance: Largest Contentful Paint (4.6 s)
- performance: Use efficient cache lifetimes (Est savings of 173 KiB)
- performance: Improve image delivery (Est savings of 109 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests
- performance: Time to Interactive (4.6 s)
- performance: Max Potential First Input Delay (160 ms)
- performance: Eliminate render-blocking resources (Est savings of 0 ms)
- performance: Properly size images (Est savings of 117 KiB)
- performance: Defer offscreen images (Est savings of 67 KiB)
- performance: Reduce unused JavaScript (Est savings of 78 KiB)
- performance: Serve images in next-gen formats (Est savings of 112 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (9 resources found)
- performance: Largest Contentful Paint element (4,550 ms)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`
- accessibility: Heading elements are not in a sequentially-descending order

Estimated savings: Initial server response time was short (86 ms, 0 KB); Defer offscreen images (410 ms, 67 KB); Reduce unused JavaScript (610 ms, 78 KB); Serve images in next-gen formats (610 ms, 112 KB); Properly size images (610 ms, 117 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 116 KB, main thread 180 ms; Google Fonts 75 KB, main thread 4 ms; Cloudflare 10 KB, main thread 40 ms

### `/visas` — desktop

- performance: Use efficient cache lifetimes (Est savings of 173 KiB)
- performance: Improve image delivery (Est savings of 179 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests (Est savings of 190 ms)
- performance: Eliminate render-blocking resources (Est savings of 190 ms)
- performance: Properly size images (Est savings of 122 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 112 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (9 resources found)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`
- accessibility: Heading elements are not in a sequentially-descending order

Estimated savings: Initial server response time was short (75 ms, 0 KB); Eliminate render-blocking resources (187 ms, 0 KB); Reduce unused JavaScript (0 ms, 77 KB); Serve images in next-gen formats (20 ms, 112 KB); Properly size images (130 ms, 122 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 115 KB, main thread 32 ms; Google Fonts 75 KB, main thread 1 ms; Cloudflare 10 KB, main thread 12 ms

### `/contact` — mobile

- performance: First Contentful Paint (2.8 s)
- performance: Largest Contentful Paint (4.5 s)
- performance: Use efficient cache lifetimes (Est savings of 176 KiB)
- performance: Improve image delivery (Est savings of 163 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests (Est savings of 970 ms)
- performance: Time to Interactive (4.5 s)
- performance: Eliminate render-blocking resources (Est savings of 970 ms)
- performance: Properly size images (Est savings of 134 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 120 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (9 resources found)
- performance: Largest Contentful Paint element (4,510 ms)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`

Estimated savings: Initial server response time was short (78 ms, 0 KB); Eliminate render-blocking resources (965 ms, 0 KB); Reduce unused JavaScript (420 ms, 77 KB); Serve images in next-gen formats (630 ms, 120 KB); Properly size images (770 ms, 134 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 115 KB, main thread 166 ms; Google Fonts 68 KB, main thread 3 ms; Cloudflare 10 KB, main thread 30 ms

### `/contact` — desktop

- performance: Use efficient cache lifetimes (Est savings of 176 KiB)
- performance: Improve image delivery (Est savings of 168 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests (Est savings of 200 ms)
- performance: Eliminate render-blocking resources (Est savings of 200 ms)
- performance: Properly size images (Est savings of 153 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 120 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (9 resources found)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`

Estimated savings: Initial server response time was short (72 ms, 0 KB); Eliminate render-blocking resources (202 ms, 0 KB); Reduce unused JavaScript (100 ms, 77 KB); Serve images in next-gen formats (30 ms, 120 KB); Properly size images (150 ms, 153 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 116 KB, main thread 35 ms; Google Fonts 75 KB, main thread 1 ms; Cloudflare 10 KB, main thread 9 ms

### `/travel-agency-in-lahore` — mobile

- performance: First Contentful Paint (3.0 s)
- performance: Largest Contentful Paint (4.4 s)
- performance: Use efficient cache lifetimes (Est savings of 176 KiB)
- performance: Improve image delivery (Est savings of 179 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests (Est savings of 1,160 ms)
- performance: Time to Interactive (4.4 s)
- performance: Eliminate render-blocking resources (Est savings of 1,160 ms)
- performance: Properly size images (Est savings of 117 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 120 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (9 resources found)
- performance: Largest Contentful Paint element (4,440 ms)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`
- accessibility: Heading elements are not in a sequentially-descending order

Estimated savings: Initial server response time was short (70 ms, 0 KB); Eliminate render-blocking resources (1161 ms, 0 KB); Reduce unused JavaScript (410 ms, 77 KB); Serve images in next-gen formats (410 ms, 120 KB); Properly size images (410 ms, 117 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 115 KB, main thread 168 ms; Google Fonts 75 KB, main thread 4 ms; Cloudflare 10 KB, main thread 32 ms

### `/travel-agency-in-lahore` — desktop

- performance: Use efficient cache lifetimes (Est savings of 176 KiB)
- performance: Improve image delivery (Est savings of 159 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests (Est savings of 200 ms)
- performance: Eliminate render-blocking resources (Est savings of 200 ms)
- performance: Properly size images (Est savings of 142 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 120 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (9 resources found)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`
- accessibility: Heading elements are not in a sequentially-descending order

Estimated savings: Initial server response time was short (84 ms, 0 KB); Eliminate render-blocking resources (204 ms, 0 KB); Reduce unused JavaScript (100 ms, 77 KB); Serve images in next-gen formats (160 ms, 120 KB); Properly size images (160 ms, 142 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 116 KB, main thread 49 ms; Google Fonts 75 KB, main thread 1 ms; Cloudflare 10 KB, main thread 7 ms

### `/book/umrah-economy-15` — mobile

- performance: First Contentful Paint (2.9 s)
- performance: Largest Contentful Paint (5.0 s)
- performance: Use efficient cache lifetimes (Est savings of 308 KiB)
- performance: Improve image delivery (Est savings of 360 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests (Est savings of 1,080 ms)
- performance: Time to Interactive (5.0 s)
- performance: Eliminate render-blocking resources (Est savings of 1,080 ms)
- performance: Properly size images (Est savings of 188 KiB)
- performance: Minify JavaScript (Est savings of 4 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 150 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (18 resources found)
- performance: Largest Contentful Paint element (4,970 ms)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`

Estimated savings: Initial server response time was short (93 ms, 0 KB); Eliminate render-blocking resources (1077 ms, 0 KB); Minify JavaScript (0 ms, 4 KB); Reduce unused JavaScript (370 ms, 77 KB); Serve images in next-gen formats (370 ms, 150 KB); Properly size images (560 ms, 188 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 116 KB, main thread 132 ms; Google Fonts 75 KB, main thread 4 ms; Cloudflare 10 KB, main thread 33 ms

### `/hajj-packages` — mobile

- performance: First Contentful Paint (3.0 s)
- performance: Largest Contentful Paint (5.6 s)
- performance: Use efficient cache lifetimes (Est savings of 322 KiB)
- performance: Improve image delivery (Est savings of 391 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests (Est savings of 1,110 ms)
- performance: Time to Interactive (5.6 s)
- performance: Eliminate render-blocking resources (Est savings of 1,110 ms)
- performance: Properly size images (Est savings of 117 KiB)
- performance: Defer offscreen images (Est savings of 67 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 132 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (9 resources found)
- performance: Largest Contentful Paint element (5,600 ms)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`

Estimated savings: Initial server response time was short (77 ms, 0 KB); Defer offscreen images (420 ms, 67 KB); Eliminate render-blocking resources (1114 ms, 0 KB); Reduce unused JavaScript (420 ms, 77 KB); Serve images in next-gen formats (840 ms, 132 KB); Properly size images (630 ms, 117 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 115 KB, main thread 115 ms; Google Fonts 75 KB, main thread 4 ms; Cloudflare 10 KB, main thread 34 ms

### `/tours` — mobile

- performance: First Contentful Paint (3.0 s)
- performance: Largest Contentful Paint (4.6 s)
- performance: Use efficient cache lifetimes (Est savings of 312 KiB)
- performance: Improve image delivery (Est savings of 358 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests (Est savings of 1,060 ms)
- performance: Time to Interactive (4.6 s)
- performance: Eliminate render-blocking resources (Est savings of 1,060 ms)
- performance: Properly size images (Est savings of 229 KiB)
- performance: Defer offscreen images (Est savings of 67 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 172 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (11 resources found)
- performance: Largest Contentful Paint element (4,560 ms)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`
- accessibility: Heading elements are not in a sequentially-descending order

Estimated savings: Initial server response time was short (80 ms, 0 KB); Defer offscreen images (370 ms, 67 KB); Eliminate render-blocking resources (1055 ms, 0 KB); Reduce unused JavaScript (370 ms, 77 KB); Serve images in next-gen formats (560 ms, 172 KB); Properly size images (750 ms, 229 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 116 KB, main thread 121 ms; Google Fonts 75 KB, main thread 5 ms; Cloudflare 10 KB, main thread 30 ms

### `/guides/ihram-guide` — mobile

- performance: First Contentful Paint (2.9 s)
- performance: Largest Contentful Paint (4.8 s)
- performance: Use efficient cache lifetimes (Est savings of 322 KiB)
- performance: Improve image delivery (Est savings of 380 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests (Est savings of 1,860 ms)
- performance: Time to Interactive (4.8 s)
- performance: Eliminate render-blocking resources (Est savings of 1,860 ms)
- performance: Properly size images (Est savings of 228 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 132 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (9 resources found)
- performance: Largest Contentful Paint element (4,780 ms)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`

Estimated savings: Initial server response time was short (68 ms, 0 KB); Eliminate render-blocking resources (1856 ms, 0 KB); Reduce unused JavaScript (0 ms, 77 KB); Serve images in next-gen formats (740 ms, 132 KB); Properly size images (1110 ms, 228 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 115 KB, main thread 132 ms; Google Fonts 75 KB, main thread 3 ms; Cloudflare 10 KB, main thread 35 ms

### `/umrah-packages/15-days-umrah` — mobile

- performance: First Contentful Paint (3.0 s)
- performance: Largest Contentful Paint (4.4 s)
- performance: Use efficient cache lifetimes (Est savings of 155 KiB)
- performance: Improve image delivery (Est savings of 159 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests (Est savings of 1,160 ms)
- performance: Time to Interactive (4.4 s)
- performance: Max Potential First Input Delay (140 ms)
- performance: Eliminate render-blocking resources (Est savings of 1,160 ms)
- performance: Properly size images (Est savings of 117 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 107 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (9 resources found)
- performance: Largest Contentful Paint element (4,440 ms)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`
- accessibility: Heading elements are not in a sequentially-descending order

Estimated savings: Initial server response time was short (80 ms, 0 KB); Eliminate render-blocking resources (1159 ms, 0 KB); Reduce unused JavaScript (410 ms, 77 KB); Serve images in next-gen formats (670 ms, 107 KB); Properly size images (670 ms, 117 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 115 KB, main thread 160 ms; Google Fonts 75 KB, main thread 4 ms; Cloudflare 10 KB, main thread 28 ms

### `/visas/saudi-arabia-umrah` — mobile

- performance: First Contentful Paint (3.0 s)
- performance: Largest Contentful Paint (5.7 s)
- performance: Use efficient cache lifetimes (Est savings of 322 KiB)
- performance: Improve image delivery (Est savings of 375 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests (Est savings of 1,080 ms)
- performance: Time to Interactive (5.7 s)
- performance: Max Potential First Input Delay (150 ms)
- performance: Eliminate render-blocking resources (Est savings of 1,080 ms)
- performance: Properly size images (Est savings of 219 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 132 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (9 resources found)
- performance: Largest Contentful Paint element (5,690 ms)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`

Estimated savings: Initial server response time was short (71 ms, 0 KB); Eliminate render-blocking resources (1075 ms, 0 KB); Reduce unused JavaScript (430 ms, 77 KB); Serve images in next-gen formats (640 ms, 132 KB); Properly size images (1070 ms, 219 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 115 KB, main thread 175 ms; Google Fonts 75 KB, main thread 7 ms; Cloudflare 10 KB, main thread 41 ms

### `/destinations/dubai` — mobile

- performance: First Contentful Paint (1.8 s)
- performance: Largest Contentful Paint (4.2 s)
- performance: Use efficient cache lifetimes (Est savings of 212 KiB)
- performance: Improve image delivery (Est savings of 243 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests
- performance: Time to Interactive (4.2 s)
- performance: Eliminate render-blocking resources (Est savings of 0 ms)
- performance: Properly size images (Est savings of 155 KiB)
- performance: Defer offscreen images (Est savings of 67 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 135 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (10 resources found)
- performance: Largest Contentful Paint element (4,250 ms)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`

Estimated savings: Initial server response time was short (70 ms, 0 KB); Defer offscreen images (620 ms, 67 KB); Reduce unused JavaScript (0 ms, 77 KB); Serve images in next-gen formats (990 ms, 135 KB); Properly size images (820 ms, 155 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 115 KB, main thread 118 ms; Google Fonts 75 KB, main thread 4 ms; Cloudflare 10 KB, main thread 33 ms

### `/plan` — mobile

- performance: First Contentful Paint (2.9 s)
- performance: Largest Contentful Paint (4.4 s)
- performance: Use efficient cache lifetimes (Est savings of 290 KiB)
- performance: Improve image delivery (Est savings of 301 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests (Est savings of 1,070 ms)
- performance: Time to Interactive (4.4 s)
- performance: Eliminate render-blocking resources (Est savings of 1,070 ms)
- performance: Properly size images (Est savings of 192 KiB)
- performance: Defer offscreen images (Est savings of 67 KiB)
- performance: Minify JavaScript (Est savings of 2 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 170 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (18 resources found)
- performance: Largest Contentful Paint element (4,400 ms)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`

Estimated savings: Initial server response time was short (73 ms, 0 KB); Defer offscreen images (410 ms, 67 KB); Eliminate render-blocking resources (1066 ms, 0 KB); Minify JavaScript (0 ms, 2 KB); Reduce unused JavaScript (0 ms, 77 KB); Serve images in next-gen formats (820 ms, 170 KB); Properly size images (610 ms, 192 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 116 KB, main thread 134 ms; Google Fonts 75 KB, main thread 7 ms; Cloudflare 10 KB, main thread 36 ms

### `/track` — mobile

- performance: First Contentful Paint (2.9 s)
- performance: Largest Contentful Paint (4.0 s)
- performance: Use efficient cache lifetimes (Est savings of 163 KiB)
- performance: Improve image delivery (Est savings of 168 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests (Est savings of 1,080 ms)
- performance: Time to Interactive (4.0 s)
- performance: Eliminate render-blocking resources (Est savings of 1,080 ms)
- performance: Properly size images (Est savings of 133 KiB)
- performance: Minify JavaScript (Est savings of 4 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 107 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (17 resources found)
- performance: Largest Contentful Paint element (4,030 ms)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`
- accessibility: Heading elements are not in a sequentially-descending order

Estimated savings: Initial server response time was short (76 ms, 0 KB); Eliminate render-blocking resources (1077 ms, 0 KB); Minify JavaScript (0 ms, 4 KB); Reduce unused JavaScript (0 ms, 77 KB); Serve images in next-gen formats (660 ms, 107 KB); Properly size images (810 ms, 133 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 115 KB, main thread 108 ms; Google Fonts 75 KB, main thread 4 ms; Cloudflare 10 KB, main thread 34 ms

### `/faqs` — mobile

- performance: First Contentful Paint (3.0 s)
- performance: Largest Contentful Paint (3.9 s)
- performance: Use efficient cache lifetimes (Est savings of 155 KiB)
- performance: Improve image delivery (Est savings of 94 KiB)
- performance: LCP request discovery
- performance: Network dependency tree
- performance: Render blocking requests (Est savings of 1,160 ms)
- performance: Time to Interactive (3.9 s)
- performance: Max Potential First Input Delay (150 ms)
- performance: Eliminate render-blocking resources (Est savings of 1,160 ms)
- performance: Properly size images (Est savings of 126 KiB)
- performance: Defer offscreen images (Est savings of 67 KiB)
- performance: Reduce unused JavaScript (Est savings of 77 KiB)
- performance: Serve images in next-gen formats (Est savings of 107 KiB)
- performance: Avoid serving legacy JavaScript to modern browsers (Est savings of 10 KiB)
- performance: Serve static assets with an efficient cache policy (9 resources found)
- performance: Largest Contentful Paint element (3,870 ms)
- performance: Largest Contentful Paint image was lazily loaded
- performance: Image elements do not have explicit `width` and `height`

Estimated savings: Initial server response time was short (85 ms, 0 KB); Defer offscreen images (420 ms, 67 KB); Eliminate render-blocking resources (1158 ms, 0 KB); Reduce unused JavaScript (0 ms, 77 KB); Serve images in next-gen formats (600 ms, 107 KB); Properly size images (600 ms, 126 KB); Avoid serving legacy JavaScript to modern browsers (0 ms, 10 KB)

Third parties: Google Tag Manager 115 KB, main thread 174 ms; Google Fonts 75 KB, main thread 5 ms; Cloudflare 10 KB, main thread 42 ms

