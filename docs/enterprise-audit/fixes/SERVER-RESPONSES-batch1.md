# Server response comparison, before and after

583 URLs requested from both copies (every page in its three address forms, every asset, and special paths).

## Headers present only after the change

- `content-security-policy` on 583 of 583 responses
- `permissions-policy` on 583 of 583 responses
- `referrer-policy` on 583 of 583 responses
- `strict-transport-security` on 583 of 583 responses
- `x-content-type-options` on 583 of 583 responses
- `x-frame-options` on 583 of 583 responses
- `x-robots-tag` on 69 of 583 responses

## Headers lost by the change

None.

## Status, redirect, content type or cache policy differences (19)

- `/4-countries-tour`: redirect is now path-only: `http://127.0.0.1:8188/package/4-countries-tour` -> `/package/4-countries-tour` (no more http:// hop)
- `/52c52b2f1fcc1f2dd6e57e528aed4fbb.txt`: status 404 -> 200; content-type `text/html` -> `text/plain`
- `/about-mavensfly`: redirect is now path-only: `http://127.0.0.1:8188/about` -> `/about` (no more http:// hop)
- `/assets/fonts/montserrat-cyrillic-ext.woff2`: status 404 -> 200; content-type `text/html` -> `font/woff2`; cache-control `no-cache` -> `public, max-age=31536000, immutable`
- `/assets/fonts/montserrat-cyrillic.woff2`: status 404 -> 200; content-type `text/html` -> `font/woff2`; cache-control `no-cache` -> `public, max-age=31536000, immutable`
- `/assets/fonts/montserrat-latin-ext.woff2`: status 404 -> 200; content-type `text/html` -> `font/woff2`; cache-control `no-cache` -> `public, max-age=31536000, immutable`
- `/assets/fonts/montserrat-latin.woff2`: status 404 -> 200; content-type `text/html` -> `font/woff2`; cache-control `no-cache` -> `public, max-age=31536000, immutable`
- `/assets/fonts/montserrat-vietnamese.woff2`: status 404 -> 200; content-type `text/html` -> `font/woff2`; cache-control `no-cache` -> `public, max-age=31536000, immutable`
- `/assets/fonts/nunito-cyrillic-ext.woff2`: status 404 -> 200; content-type `text/html` -> `font/woff2`; cache-control `no-cache` -> `public, max-age=31536000, immutable`
- `/assets/fonts/nunito-cyrillic.woff2`: status 404 -> 200; content-type `text/html` -> `font/woff2`; cache-control `no-cache` -> `public, max-age=31536000, immutable`
- `/assets/fonts/nunito-latin-ext.woff2`: status 404 -> 200; content-type `text/html` -> `font/woff2`; cache-control `no-cache` -> `public, max-age=31536000, immutable`
- `/assets/fonts/nunito-latin.woff2`: status 404 -> 200; content-type `text/html` -> `font/woff2`; cache-control `no-cache` -> `public, max-age=31536000, immutable`
- `/assets/fonts/nunito-vietnamese.woff2`: status 404 -> 200; content-type `text/html` -> `font/woff2`; cache-control `no-cache` -> `public, max-age=31536000, immutable`
- `/baku-tour-azerbaijan-travel`: redirect is now path-only: `http://127.0.0.1:8188/package/baku-tour` -> `/package/baku-tour` (no more http:// hop)
- `/mavensfly`: redirect is now path-only: `http://127.0.0.1:8188/tours` -> `/tours` (no more http:// hop)
- `/nginx.conf`: status 200 -> 404; content-type `application/octet-stream` -> `text/html`
- `/umrah`: redirect is now path-only: `http://127.0.0.1:8188/umrah-packages` -> `/umrah-packages` (no more http:// hop)
- `/umrah?x=1`: redirect is now path-only: `http://127.0.0.1:8188/umrah-packages?x=1` -> `/umrah-packages?x=1` (no more http:// hop)
- `/visa-assistancewith-mavensfly`: redirect is now path-only: `http://127.0.0.1:8188/visas` -> `/visas` (no more http:// hop)

## Files whose content changed, with identical status and headers (503)

These are the edited files themselves (the fixes); listed by type:
- .css: 1
- .html: 167
- .xml: 1
- page: 334
