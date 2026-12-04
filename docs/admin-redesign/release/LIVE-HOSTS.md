# Which admin panel is live where (checked 4 December 2026, read-only GET requests)

| Address | Who uses it | Built | How it updates | Admin code it holds |
|---|---|---|---|---|
| `https://admin.mavensflytravel.com` | Staff (BRIEF.md; docker/nginx.conf serves only the admin console there) | `main.dart.js` Last-Modified Wed, 02 Dec 2026 20:32:30 GMT (Cloudflare in front) | The Coolify image of this repository, rebuilt from `main` on push (docs/COOLIFY-DEPLOY.md: GitHub App auto-deploy, branch main); the build time matches the push to `main` at about 20:27 UTC on 2 December | 46 deferred parts; contains the new Quotations section ("Could not load the quotations" present); no S1/S2 strings ("No campaigns match this filter", "Open in new tab", "Continue the draft for": 0) |
| `https://mavensfly.web.app` (Firebase hosting copy) | Old copy | `main.dart.js` Last-Modified Fri, 02 Oct 2026 01:16:56 GMT | GitHub Actions "Deploy to Firebase" (hosting and firestore.rules together); last success 266e489 on 2 October; every run since has failed | 7 deferred parts; no Quotations section |

Consequences:

- A push to `main` reaches staff within minutes through Coolify, whether or not the GitHub deploy succeeds. The GitHub deploy (Firebase hosting and the database rules) stops at the density check today and, with the density repair, would stop at the rule-rig step (gatewaycontract.test.mjs fails, B01-11), before anything is published.
- The earlier statements "the live admin panel is the 2 October build" (owner messages and the progress page of 4 December) were wrong for the staff address and were corrected the same day.
- The database permission for the quotations mirror (24 November, 18 lines) was published only if someone published the rules outside the failing pipeline. If not, the staff panel's Quotations list, reopening and duplicating a saved quotation, and the voucher tab's confirmed-quotation list fail today with a message that blames the connection (release candidate RC1, compatibility probe: 12 refusals, all on `quotations`, under the 2 October rules). The owner was asked whether Quotations opens.
