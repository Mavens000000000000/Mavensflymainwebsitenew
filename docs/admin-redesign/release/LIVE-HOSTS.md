# Which admin panel is live where (checked 4 December 2026, read-only GET requests)

| Address | Who uses it | Built | How it updates | Admin code it holds |
|---|---|---|---|---|
| `https://admin.mavensflytravel.com` | Staff (BRIEF.md; docker/nginx.conf serves only the admin console there) | `main.dart.js` Last-Modified Wed, 02 Dec 2026 20:32:30 GMT (Cloudflare in front) | The Coolify image of this repository, rebuilt from `main` on push (docs/COOLIFY-DEPLOY.md: GitHub App auto-deploy, branch main); the build time matches the push to `main` at about 20:27 UTC on 2 December | 46 deferred parts; contains the new Quotations section ("Could not load the quotations" present); no S1/S2 strings ("No campaigns match this filter", "Open in new tab", "Continue the draft for": 0) |
| `https://mavensfly.web.app` (Firebase hosting copy) | Old copy | `main.dart.js` Last-Modified Fri, 02 Oct 2026 01:16:56 GMT | GitHub Actions "Deploy to Firebase" (hosting and firestore.rules together); last success 266e489 on 2 October; every run since has failed | 7 deferred parts; no Quotations section |

Second read-only check, 4 December 14:23 UTC: the staff host runs the head of `main`, `ea65b25`. `GET https://admin.mavensflytravel.com/` answers `301` to the absolute `https://admin.mavensflytravel.com/admin`, which `ea65b25` ("Admin root redirect: absolute https URL", committed 21:50:37 UTC on 2 December) introduced; `version.txt` has Last-Modified 21:53:20 UTC on 2 December, about three minutes after that commit, and its body is `unknown` (the commit stamp is not wired); `main.dart.js` still has Last-Modified 20:32:30 UTC (the Flutter build layer was not rebuilt for that nginx-only commit). A rebuild three minutes after a commit to `main`, while every GitHub deploy run fails before its Coolify step, fits the GitHub App auto-deploy; a manual redeploy at that moment is not ruled out.

Third check, 8 December 02:50 UTC, after release 5: the staff host and the API both run `35104102` (image tags in the hosting panel; Coolify started both builds two seconds after the push to `main`, which settles the open point above: the GitHub App auto-deploy is on for both apps). Details in `RELEASE-5-2026-12-08.md`.

Fourth check, 8 December 10:53 UTC, after release 6: the staff host and the API both run `56036470` (image tags in the hosting panel). Details in `RELEASE-6-2026-12-08.md`.

Consequences:

- A push to `main` reaches staff within minutes through Coolify, whether or not the GitHub deploy succeeds. The GitHub deploy (Firebase hosting and the database rules) stops at the density check today and, with the density repair, would stop at the rule-rig step (gatewaycontract.test.mjs fails, B01-11), before anything is published.
- The earlier statements "the live admin panel is the 2 October build" (owner messages and the progress page of 4 December) were wrong for the staff address and were corrected the same day.
- The database permission for the quotations mirror (24 November, 18 lines) was published only if someone published the rules outside the failing pipeline. If not, the staff panel's Quotations list, reopening and duplicating a saved quotation, and the voucher tab's confirmed-quotation list fail today with a message that blames the connection (release candidate RC1, compatibility probe: 12 refusals, all on `quotations`, under the 2 October rules). The owner was asked whether Quotations opens.
