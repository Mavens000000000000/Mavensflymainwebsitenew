# Server response comparison, before and after

582 URLs requested from both copies (every page in its three address forms, every asset, and special paths).

## Headers present only after the change

- `content-security-policy` on 582 of 582 responses
- `permissions-policy` on 582 of 582 responses
- `referrer-policy` on 582 of 582 responses
- `strict-transport-security` on 582 of 582 responses
- `x-content-type-options` on 582 of 582 responses
- `x-frame-options` on 582 of 582 responses

## Headers lost by the change

None.

## Status, redirect, content type or cache policy differences (18)

- `/4-countries-tour`: redirect is now path-only: `http://127.0.0.1:8188/package/4-countries-tour` -> `/package/4-countries-tour` (no more http:// hop)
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

## Files whose content changed, with identical status and headers (502)

These are the edited files themselves (the fixes); listed by type:
- .css: 1
- .html: 167
- page: 334
