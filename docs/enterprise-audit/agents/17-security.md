# Agent 17 — Security & Reliability

MavensFLY enterprise audit · 2 December 2026 · written for the owner

**My question:** what could go wrong for the business or its customers, how likely is it, and what is the cheapest fix?

**Short answer:** Nobody outside the business can read your customers' data. That part was built with care and should be kept. The weak side is the other direction: what a stranger can *write* into your system, and what customers are told when something fails. Six things should be fixed this week. Four of them take under two hours each.

How I worked: I read code and settings, and read what the live servers send back. I did not attack anything, sign in anywhere, or submit anything on the live site. Every form test was done on the local copy, where nothing is saved.

Every finding has an ID (A17-01 …). The same findings with exact file and line references are in `17-security.json`.

---

## The six things that matter most

1. **The website sends no browser-protection instructions (A17-01, High, under 2 hours).** Six standard "headers" are missing on every page. One result: any other website can display your real booking and payment page inside its own page. I showed this on the local copy. I have written and tested the fix; it is at the end of this report.
2. **The staff sign-in page has lost its protection (A17-02, High, under 2 hours).** The console's server sends the protective headers on old public pages but not on `/admin` itself. One line in the server settings cancels them. The fix is to repeat five lines.
3. **A stranger can press your server's buttons (A17-03, High, about a day).** The public forms may write any record with any contents. Some contents are switches the server obeys: "send to suppliers again", "notify the customer", the status, the price. A hostile visitor could make your own WhatsApp number and mailbox message suppliers or strangers, fill the console with fake bookings, or burn invoice numbers. I did not try this; it is what the rules and the server code allow.
4. **On a weak signal the booking is lost while the page says "received" (A17-04, High, under 2 hours).** If the database does not answer, the page waits for ever and keeps showing "Booking received!". If the database refuses, the visa page still shows "Application received!" in large letters. If the passport upload fails, the page still says "your documents are with our verification team".
5. **Staff cannot open PDF receipts (A17-05, High, under 2 hours).** The website invites PDF uploads. The console can only draw pictures. A customer who uploads the PDF from their banking app is told it arrived; staff cannot see it.
6. **The privacy page promises more than the system does (A17-06, High, about a day plus your decisions).** It says receipts are "visible only to our verification team". In fact every staff account with booking access can open them, and accounts whose permissions were never saved can open everything. Passports are kept for ever; nothing deletes them.

---

## What I looked at

- What the live servers send back: the public site, the staff console address, the API, and the two old Google addresses. Colleagues had measured most of this; I added 10 read-only requests.
- The server settings of both sites (`nginx.conf`, `docker/nginx.conf`, both Dockerfiles).
- The database rules (`firestore.rules`): every rule that lets the public create or read, the staff permission checks, and the server code that reacts when a new record appears.
- The website scripts that collect and send customer data, and how the console shows uploaded files.
- Every page's source (174 files) for code loaded from other companies.
- What the forms do when the database is unreachable, slow, refusing, or partly failing. Local copy only.
- Known weaknesses in the API server's software parts (`npm audit`).
- The domain's public email-protection records.
- `SECURITY.md`, `docs/COMPLIANCE.md`, `docs/ROLLBACK-RUNBOOK.md`, and the privacy page.

---

## What is working — keep it

- **Outsiders cannot read customer data.** Bookings, enquiries, payments and document scans are readable only by staff with the right permission, or by the customer's own verified login. Passport scans need booking access, not just "is staff".
- **A staff address only counts once the email is verified.** Nobody can register a staff address with a made-up password and get in.
- **The Track page gives away nothing personal.** The answer never contains a name, phone or email. "Found" and "not found" look the same to someone guessing. Lookups are limited to 30 a minute per address.
- **The Track page and the console treat stored data as text or pictures, never as code.** A hostile record cannot run a script in a customer's or a staff member's browser. I tested the Track page with a record containing code; it showed as plain text.
- **No secret is published.** The config files on the site hold only public web settings. `/.env`, `/.git`, `/Dockerfile`, `/README.md` all return "not found".
- **The pages are clean.** One inline script (the Tag Manager snippet, identical on 168 pages), no hidden click handlers, no forms posting to other sites. That is why a strict policy fits without rewriting anything.
- **The secure address is forced.** `http://` and `www.` both redirect in one step.
- **The health check is sound**, and it documents the outage of 25 October that it was written to prevent.
- **Customer documents never go to suppliers.** The supplier sheet is built from an allow-list; the bank receipt is deliberately left out.
- **The API hides its software banner, limits request size and does not run as administrator.**
- **`SECURITY.md` is honest** about what is unfinished. That honesty is worth keeping.

---

## Risk register

Likelihood and impact are my judgement, not measurements. "Today" means with the site's current low profile; likelihood rises once adverts run.

| # | Risk | Evidence | Likelihood | Impact | Cheapest fix | Effort |
|---|---|---|---|---|---|---|
| A17-04 | Booking lost on weak signal or when the free database allowance runs out, while the page says "received" | Local test: 6 s after Submit, "Booking received!", 0 records saved | **High** (mobile data) | **High** (paid customer, no record) | 15-second time limit and an honest error with a WhatsApp button | S |
| A17-05 | Staff cannot open a PDF receipt or passport | Site accepts `.pdf`; console draws images only | **High** (banking apps make PDFs) | Medium (delay, repeat request) | "Open PDF" in the lead screen | S |
| A17-03 | Fake records trigger supplier or customer messages, fill the console, burn invoice numbers | `allow create: if true` ×6; server acts on `fanoutRetry`, `notifyCustomerRetry` | Low today, **rising** | **High** (WhatsApp number reputation, lost day of bookings) | List allowed fields in the rules; then App Check | M |
| A17-01 | Real payment page shown inside a fake site; tampered script goes unnoticed | 6 headers absent; framing shown locally | Low–Medium | **High** (payment fraud) | Tested header set (below) | S |
| A17-02 | Staff tricked on a framed sign-in page; stale console after a release | `/admin` returns none of the headers its server sets | Low | **High** (all customer data) | Repeat 5 lines in one block | S |
| A17-06 | Staff account misused; passports kept for ever; privacy promise not kept | Policy text vs rules lines 115–117, 861, 881 | Medium | **High** (trust, legal) | Save permissions; retention job; rewrite page | M |
| A17-08 | Forged email "from" your domain gives customers a different bank account | No DMARC record; SPF soft | Low–Medium | **High** (customer loses money) | One DNS record | S |
| A17-10 | Someone with the Tag Manager login changes what every page runs | Snippet on 168 pages | Low | **High** | Review who can publish; 2-step login; header policy | S–M |
| A17-09 | Old console copy on two Google addresses used for phishing or by mistake | `/admin` 200, dated 2 Oct 2026 | Low | Medium | Disable old hosting | S |
| A17-07 | API stops or is abused through a known fault | 18 advisories; Node 20 unsupported since 30 Apr 2026 | Low–Medium | Medium (supplier messages, tracking, emails stop) | Node 22, `npm audit fix` | M |
| A17-11 | Unreviewed staff account can do everything | Rules fallback, lines 115–117 | Medium | **High** | Press Save on each account; 2-step login | S |
| A17-12 | Slow, confused reaction to an incident | Two `TODO(owner)` lines; no plan found | Certain if an incident occurs | Medium–High | One-page plan | S |
| A17-13 | Track limit counts the wrong address | One trusted hop, two proxies | Unknown | Low | One log line to check | S |
| A05-18 | Customer database lost with no copy | No backup job found (colleague) | Low | **Critical** | Nightly export; test a restore | M |
| A05-10 | The careful rules in the repository are not the ones live | Publishing job failing since 2 Oct (colleague) | Medium | **High** | Compare in Firebase console; publish | S |
| A05-17 | Site or forms down and nobody knows | Only one monitor, runs a few times a day (colleague) | Medium | **High** | Free outside uptime monitor | S |
| A05-11 | A bad change goes straight to customers | No staging; runbook describes the old site (colleague) | Medium | Medium–High | Staging copy; rewrite the runbook | M |
| A05-13 | Server settings and staging details downloadable | `/nginx.conf` returns 200 (colleague) | Certain | Low | Two lines, included in my config below | S |
| A05-08 | Database fills up; lists slow down | Files stored as text inside records (colleague) | Medium over time | Medium | Move files to file storage | L |

---

## What is wrong (verified)

### A17-01 — The public website sends none of the six standard protection headers (High)

**What I saw.** The live home page and the live booking page return none of: `Strict-Transport-Security`, `X-Content-Type-Options`, `X-Frame-Options`, `Content-Security-Policy`, `Referrer-Policy`, `Permissions-Policy`. On the local copy, a page at another address loaded `/book/umrah-economy-15` in a frame and the form appeared.

**Why it matters.** The booking page shows the bank accounts customers pay into, and collects passports. A fake site can wrap the real page. And if a script were ever tampered with, nothing would stop it sending data elsewhere.

**Fix.** The config at the end of this report. I loaded 36 page types under it and ran the menu, the enquiry form, the booking wizard, the visa wizard, the trip planner and the Track lookup: nothing the site needs was blocked. Nine things that should be blocked were blocked.

**One caution.** My test blocked all outside hosts on purpose, so a real save to the database under the policy was not run. Ship the five simple headers at once. Ship the content policy in "report only" mode for a week, make one real test booking, then enforce it.

### A17-02 — The staff console's own pages have no security headers (High)

**What I saw.** `admin.mavensflytravel.com/umrah-packages` returns the protective headers. `admin.mavensflytravel.com/admin` returns none, and no caching rule.

**Cause.** In nginx, one `add_header` line inside a block cancels every header set above it. The block that serves `/admin` has one such line (`docker/nginx.conf` line 518). A comment in the file says the block keeps "the same server-level headers". The live response shows it does not.

**Fix.** Repeat the five header lines in that block, as the file already does in three other places. Add a check so it cannot come back.

### A17-03 — A stranger can set the server's own switches on a new record (High)

This goes deeper into A05-06 (my colleague found that public forms are unchecked).

**What the rules allow.** Six rules say `allow create: if true`: bookings, booking documents, enquiries, hotel requests, hotel-request documents, payments. Any field, any value, any size up to the database limit, as often as the sender likes.

**What the server then does.**
- A record carrying `fanoutRetry: true` is sent to suppliers "manually", which the code says overrides your hold setting.
- A hotel request carrying `notifyCustomerRetry: true` makes the server email and WhatsApp the "customer". The address, number and price all come from the record. If customer emails are switched on, a stranger could have your mailbox send an "approved offer" at any price to anyone.
- Status and total price come from the browser, so both are whatever the sender says.
- Anyone may add 1 to any counter. The invoice and quotation number series live in the same place.
- Unknown fields are copied into the Central Leads Google Sheet. I found no code that neutralises text starting with `=`. Not tested.

**What does not exist.** No App Check, no CAPTCHA, no hidden trap field. `SECURITY.md` says so itself.

**Fix, cheapest first.**
1. In the rules, list the exact fields each form sends and refuse the rest. The file already does this for one collection (line 337), so the pattern is in house. Split the counters so invoices are staff-only.
2. In the server, obey retry flags only when staff set them, and work out the price from the package.
3. Turn on App Check or Cloudflare Turnstile. Later, move the forms behind the small intake service my colleague recommends (A05-20).

Publishing rules is currently blocked by A05-10. That must be fixed first.

### A17-04 — The booking is lost while the page says "received" (High)

Colleagues reported that "received" shows before the save (A05-02, A15-02). I tested the failure cases they did not.

| Situation | What the customer sees | What is saved |
|---|---|---|
| Database never answers (weak signal) | "Booking received!", a reference, "your payment and documents are with our verification team" | Nothing |
| Database refuses (for example free daily allowance used up), visa page | "Application received!" in large letters, a reference, and one small line "Could not submit — please try WhatsApp." | Nothing |
| Booking saves, all three document uploads fail | "Your payment and documents are with our verification team" | Booking without documents |
| Google's code cannot be downloaded, booking page | Returns to the form with an error. **Correct.** | Nothing |

**Fix.** A 15-second time limit on every save. One clear failure screen: "We could not save your booking. Nothing was received. Send it on WhatsApp", with the details already typed into the WhatsApp message. Hide the "received" headline on the visa page when the save fails. Say how many documents uploaded.

### A17-05 — PDF receipts and documents cannot be opened by staff (High)

**What I saw.** The upload boxes accept `.png, .jpg, .jpeg, .webp, .pdf`. A PDF receipt went through to "Booking received!" on the local copy. In the console, the Receipt button hands the file to a picture viewer, which cannot draw a PDF. In the Documents list a PDF row has no tap action. The second viewer in the console shows a PDF as an icon and a Close button. Read from code; I did not sign in to the console.

**Fix.** Add "Open PDF" or "Download" in both viewers. Until then, consider removing `.pdf` from the upload boxes and asking for a photo or screenshot.

### A17-06 — The privacy page promises things the system does not do (High)

| The page says | What happens |
|---|---|
| "Payment receipts you upload are visible only to our verification team." | The receipt is stored inside the booking record. Every staff account with booking access can open it. There is no "verification team" group in the rules. |
| "Access limited to authorized staff." | True, but a staff account whose permissions were never saved passes every check (rules lines 115–117; the file calls this temporary). |
| "Stored on secured systems." | Stored on Google's cloud database. The page does not say so, or in which country, or for how long. |
| "You may request deletion." | Only the owner account can delete. No routine deletes old documents. |
| Shared with "airlines, hotels, visa authorities and licensed partners". | Leads are also copied to a Google Sheet, and supplier confirmations with passenger names are read by an outside AI service. Neither is named. |

The page also tells readers its wording is a placeholder (A01-08). Which law applies is a question for a lawyer; I make no legal claim.

**Fix.** Decide how long to keep documents and who may see them. Save permissions for every staff account. Add a monthly clean-up job. Rewrite the page to match, and have a lawyer read it.

### A17-07 — The API server is on unsupported software with 18 known weaknesses (Medium)

`npm audit` on 2 December 2026: 18 vulnerable packages (2 critical, 5 high, 11 moderate). Most are ways to make the server stop responding, not ways in. The server is built on Node 20, which stopped receiving security fixes on 30 April 2026. The build switches the audit off, and nothing alerts anyone to new fixes.

**Fix.** Move to Node 22. Run `npm audit fix`. Add a weekly automatic update check (Dependabot).

### A17-08 — Anyone can send email that looks like it is from your domain (Medium)

The domain has no DMARC record and a soft SPF record. It has no mail server record at all, so it cannot receive mail. For a business paid by bank transfer, a forged "our bank details have changed" email is the classic fraud.

**Fix.** One DNS record in Cloudflare. Start in monitoring mode for two weeks, then enforce. If you never send email from this domain, enforce at once. Add one sentence to the payment page: "Our bank details are only on this website. We never change them by message."

### A17-09 — An old copy of the staff console still works on two Google addresses (Medium)

`mavensfly.web.app/admin` and `/account` both answer, dated 2 October 2026. Colleagues reported the old storefront there (A05-12, A07-07). The security point: it is a second and third staff sign-in address that nobody maintains.

**Fix.** Disable hosting on the old addresses in the Firebase console. Trim the list of authorised sign-in domains. If customer accounts are not in use, switch off public sign-up.

---

## What I recommend

### A17-10 — Control the outside code on your pages (Medium)

Three Google services supply code or styles: Tag Manager (168 pages), the Firebase library (loaded when a customer submits), and Google Fonts. No other outside script was found. Tag Manager exists to let someone add scripts without touching the website. Whoever holds that login controls what every visitor's browser runs, including on the page that shows your bank accounts.

- Check who can publish in Tag Manager. Keep it to one or two people with 2-step login.
- Ship the content policy from A17-01. It stops even a rogue tag sending data to an unknown server.
- Copy the two Firebase files onto your own site, so a booking does not depend on a third address at the moment of Submit.

### A17-11 — Staff access needs 30 minutes of your time (Medium, needs your input)

- Open the Staff screen. Press Save on each account's permissions, even if nothing changes. That ends the "can do everything" fallback for that person.
- Disable anyone who has left.
- Turn on 2-step verification for the two owner Google accounts and for staff.

Then the developer can delete the fallback from the rules.

### A17-12 — Write a one-page "if something goes wrong" sheet (Low)

`SECURITY.md` has two unfinished owner tasks: a contact address and response times. I found no plan for exposed data, a lost staff phone or a hijacked Google account. One page: who decides, how to sign everyone out, how to pause the public forms, how to roll back, who to call, which customers to tell.

### A17-13 — Check which address the API's limits count (Low)

The API trusts one proxy in front of it. There are two (Cloudflare, then the hosting proxy). The 30-a-minute Track limit may be counting Cloudflare's address, not the customer's. One temporary log line settles it.

---

## Opportunities

None that are not already in the recommendations. Security here is about removing risk, not adding features. The one thing that would pay back twice is the intake service my colleague proposes (A05-20): it fixes A17-03 and A17-04 at the root.

---

## What I could not check, and what would be needed

| Not checked | Why | What is needed |
|---|---|---|
| The rules actually live in the database | I read the file only; publishing has been failing since 2 October (A05-10) | A look at Firebase console → Firestore → Rules |
| App Check, API key limits, authorised domains, sign-in methods, database region, plan, backups | No account access | Firebase and Google Cloud console |
| Cloudflare settings and the hosting server (proxy, firewall, who has access) | No dashboard access | Cloudflare and Coolify access, or screenshots |
| Whether the server can be reached without going through Cloudflare | Would mean contacting the server directly, which I did not do | The person who manages the server |
| Whether a form entry starting with `=` becomes a formula in your Google Sheets | Not tested | A test row in a copy of the sheet |
| Any live test of forms, rules or sign-in | Not allowed, and not done | A staging site (A05-11) |
| A real database save under the new content policy | My test blocked outside hosts on purpose | One test booking in report-only mode |
| The Flutter console's code beyond how it shows uploads | Out of time for this lane | A separate console review |
| Past incidents or abuse | No server logs | Log access |

---

## Questions for you

1. Who can publish in the Google Tag Manager account? Is 2-step verification on for them and for the two owner accounts?
2. Does every staff account have its permissions saved? Has anyone who left been disabled?
3. How long do you want to keep passport, CNIC and receipt images after a customer has travelled?
4. Who exactly should be able to open payment receipts and identity documents?
5. Does the business send any email from an `@mavensflytravel.com` address? Through which service?
6. Are customer logins (`/account`) still wanted? If not, public sign-up can be switched off.
7. Is the Firebase project on the free plan, and is any backup taken? (Also asked in A05-18.)
8. Who manages the hosting server and Cloudflare? Can they confirm the server only accepts traffic from Cloudflare?
9. Is "email the customer on approval" switched on in the console settings?
10. Who should be the named contact if someone reports a security problem?

---

## Deliverable: the recommended `nginx.conf` for the public site

Tested on a private local port with nginx 1.24 and a real browser. Not deployed. The same file is in my scratch folder as `recommended-nginx.conf`. Lines that differ from today's file are marked `[A17]`.

**Where the site really loads things from** (read from all 174 pages and 15 scripts):

| What | From | Used for |
|---|---|---|
| Scripts | the site itself (`/assets/js`, 15 files) | everything |
| One inline script | in each page (identical on 168 pages) | starts Tag Manager |
| Script and hidden frame | `www.googletagmanager.com` | Tag Manager |
| Script (on Submit only) | `www.gstatic.com`, Firebase 10.14.1 | saving bookings and enquiries |
| Stylesheet | `fonts.googleapis.com` | font list |
| Font files | `fonts.gstatic.com` | Montserrat, Nunito |
| Data | `firestore.googleapis.com` | saving bookings and enquiries |
| Data | `api.mavensflytravel.com` | the Track page |
| Styles in the page | 4,667 `style=""` attributes | layout (this is why styles keep `'unsafe-inline'`) |

Google Analytics hosts are included because a GA4 tag will be added through Tag Manager (A18-01). When any other tag is added (Meta Pixel, Google Ads), add its host to the policy in the same change, or the tag will be blocked.

```nginx
# MavensFLY static site — nginx server config.
# RECOMMENDED VERSION from the security audit (Agent 17, 2 Dec 2026).

# [A17] One Cache-Control value per response, chosen by file type, so every
# header can live at server level. (An add_header inside a location silently
# drops ALL server-level headers for that location.) Lifetimes are unchanged:
# HTML no-cache, images 1 hour, CSS/JS 1 day.
map $uri $mf_cache_control {
    default                                  "no-cache";
    ~*\.(jpg|jpeg|png|webp|gif|svg|ico)$     "public, max-age=3600";
    ~*\.(css|js)$                            "public, max-age=86400";
}

server {
    listen 80;
    server_name www.mavensflytravel.com;
    return 301 https://mavensflytravel.com$request_uri;
}

server {
    listen 80 default_server;
    server_name mavensflytravel.com staging.mavensflytravel.com;
    root /usr/share/nginx/html;
    index index.html;

    # [A17] Do not announce the nginx version.
    server_tokens off;
    # [A17] Redirects are written as paths, never as "http://…" (fixes A07-04).
    absolute_redirect off;

    error_page 404 /404.html;
    location = /404.html { internal; }

    # [A17] Headers on EVERY response: pages, files, 404s and redirects.
    add_header Cache-Control $mf_cache_control always;
    add_header Strict-Transport-Security "max-age=31536000" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header X-Frame-Options "SAMEORIGIN" always;
    add_header Referrer-Policy "strict-origin-when-cross-origin" always;
    add_header Permissions-Policy "camera=(), microphone=(), geolocation=(), payment=(), usb=(), browsing-topics=()" always;
    # [A17] Content Security Policy. For the first week use the header name
    # Content-Security-Policy-Report-Only, make one real test booking, then
    # rename it to Content-Security-Policy.
    add_header Content-Security-Policy "default-src 'self'; script-src 'self' 'sha256-VD/1rYPD38bsTnpr/PvOLDptD0DKhHsfGRjD3h1Tjaw=' https://www.googletagmanager.com https://www.gstatic.com; style-src 'self' 'unsafe-inline' https://fonts.googleapis.com; font-src 'self' https://fonts.gstatic.com; img-src 'self' https://www.googletagmanager.com https://*.google-analytics.com; connect-src 'self' https://api.mavensflytravel.com https://firestore.googleapis.com https://www.googletagmanager.com https://*.google-analytics.com https://*.google.com; frame-src https://www.googletagmanager.com; frame-ancestors 'self'; base-uri 'self'; form-action 'self'; object-src 'none'; manifest-src 'self'; upgrade-insecure-requests" always;

    gzip on;
    gzip_vary on;
    gzip_min_length 1024;
    gzip_types text/plain text/css text/xml application/json application/javascript image/svg+xml;

    # Legacy routes (unchanged).
    rewrite ^/4-countries-tour$ /package/4-countries-tour permanent;
    rewrite ^/about-mavensfly$ /about permanent;
    rewrite ^/baku-tour-azerbaijan-travel$ /package/baku-tour permanent;
    rewrite ^/mavensfly$ /tours permanent;
    rewrite ^/umrah$ /umrah-packages permanent;
    rewrite ^/visa-assistancewith-mavensfly$ /visas permanent;

    # [A17] Build files and dot-files are not site content (part of A05-13).
    location = /nginx.conf { return 404; }
    # (.well-known stays reachable for a future security.txt or app links.)
    location ~ /\.(?!well-known/) { return 404; }

    location = /admin { return 301 https://admin.mavensflytravel.com/admin; }
    location /admin/ { return 301 https://admin.mavensflytravel.com$request_uri; }

    location / {
        try_files $uri $uri/index.html =404;
    }
}
```

**Notes for whoever deploys it.**

- The long `sha256-…` value is the fingerprint of the Tag Manager snippet as it is in the pages today. If that snippet is ever edited, the fingerprint must be recalculated or Tag Manager stops loading. Nothing else on the site would break.
- The six old redirect files (`/umrah/index.html` and five others) contain a small inline script the policy would block. It does not matter: nginx answers those addresses with a redirect before the file is ever served.
- `Strict-Transport-Security` here covers the main address only. Do not add `includeSubDomains` until every sub-address (staging, admin, API) is confirmed to work over the secure address.
- If a Tag Manager "Custom HTML" tag is ever needed, it will be blocked by this policy. That is the intended safety. Use built-in tag types, or agree a change to the policy first.
- For the staff console, the fix is different and smaller: see A17-02.

---

## Where my test material is

Scratch folder: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/17`

- `recommended-nginx.conf` — the file above, with fuller comments.
- `out/csp-test.json`, `out/csp-probe2.json`, `out/frame-test.json` — the header and policy tests.
- `out/failure-test.json` and `out/S1…S4*.png` — the failure tests and their screenshots.
- `live-headers.txt`, `live-headers-2.txt`, `dns-checks.txt` — what the live servers and public DNS returned.
- `npm-audit-server/audit.json` — the full `npm audit` output.
