# MavensFLY enterprise audit — shared brief for every specialist

You are one of 20 specialists auditing the MavensFLY Travel & Tours platform for its owner.
Read this whole file, then your own charter in `docs/enterprise-audit/charters/`.

## 1. The business (only what is established)

- MavensFLY Travel & Tours, a travel agency in Lahore, Pakistan. Sells Umrah packages, Hajj,
  visit visas, air tickets and group tickets, hotels, transport and international tours.
- Customers are in Pakistan. Most enquiries end in a WhatsApp chat or a phone call to
  +92 325 7359610. Payment is by bank transfer or cash at the office, never by card online.
- The owner is not a developer. He reads on a phone.
- Nothing else about the company is established. Licences, memberships, years in business,
  customer counts, review scores, partnerships and guarantees are NOT known. If the website
  states one, that is a claim on the website, not a fact you have verified. Never invent one.

## 2. What is where

| Thing | Where | Notes |
|---|---|---|
| Public website, live at `https://mavensflytravel.com` | `/home/user/mavensflyhtml` (repo `MavensflyHTML`, branch `main`) | 174 hand-written static HTML files, one folder per URL. `assets/css/site.css`, `assets/js/*.js`, images in `assets/`. Served by `nginx:alpine` (see `nginx.conf`, `Dockerfile`) on Coolify behind Cloudflare. No build step. Live pages are byte-identical to this checkout (verified). |
| Staff console, live at `https://admin.mavensflytravel.com/admin` | `/home/user/Mavensflymainwebsitenew` (this repo) | Flutter web app in `lib/features/admin/`, Node backend in `server/`, `firestore.rules`, owner docs in `docs/`. The same repo still holds the OLD Flutter storefront and its SEO prerender (`tool/seo`), which the public site no longer uses. |
| Old properties still answering | `admin.mavensflytravel.com/<public path>`, `mavensfly.web.app`, `mavensfly.firebaseapp.com` | See `evidence/LIVE.md`. |

Read-only rule: **you may not change any file in either repository except your own two
output files** (section 6). You are auditing, not fixing. Never write anything inside
`/home/user/mavensflyhtml` — everything in that folder is published to the internet.

## 3. Evidence already measured for you

All in `docs/enterprise-audit/evidence/`. Use it; do not re-measure what is already there.

| File | What it holds |
|---|---|
| `INVENTORY.md`, `inventory.json` | Every page: URL, title, description, canonical, robots, Open Graph, headings, structured data (parsed), every link, image, form and field, script, word count; plus sitemap coverage, orphans, duplicate titles, near-duplicate bodies, thin pages, asset sizes. `inventory.json` → `pages["/umrah-packages"]`. |
| `main_text.json` | The visible main text of every page, keyed by URL. Read this for content work instead of opening 174 files. |
| `LIVE.md`, `live.json` | What the live server returns for every URL: status, redirects, headers, compression, cache, timings; URL and host variants; files that should not be public; robots and sitemap as served; other hosts serving the site; what crawler user agents receive. |
| `live-robots.txt` | robots.txt exactly as served today. |
| `LIGHTHOUSE.md`, `lighthouse.json`, `lighthouse-raw/` | Lighthouse 12 lab runs of 16 live pages (mobile, plus desktop for six). Lab numbers from a cloud container, not field data. |
| `SWEEP.md`, `sweep.json` | Every page opened in a real browser at 390 px and 1440 px (key templates also 768 px): horizontal overflow, tap-target sizes, small text, fixed bars, first-screen contents, images, layout shift, console errors, axe accessibility results, fonts/colours/radii actually rendered, rendered word count. |
| Screenshots | `SHOTS_DIR` (path in your charter; read its `README.txt`). `<page>--<mobile|tablet|desktop>-fold.jpg` is the first screen of every page. For 43 key templates there is also `-s01.jpg`, `-s02.jpg` … : the page scrolled one screen at a time, with the sticky header and bottom bar where a visitor really sees them. Page name = URL with `/` replaced by `__`, home page = `home`. The enquiry sheet and the "Get the app" sheet are parked off-screen until opened; nothing in these images shows them covering content, and if you believe something overlaps, confirm it on the local copy before reporting it. |
| Finished specialist reports | `docs/enterprise-audit/agents/*.json` and `*.md`, and one line per issue in `docs/enterprise-audit/register/titles.tsv`. Read the titles before you start so you do not re-investigate what a colleague has already documented. |

Not available, and you must say so rather than guess: Google Search Console, Google
Analytics, Google Business Profile, Google Ads, Bing Webmaster and Microsoft Clarity data
(no account is connected); Chrome field data (CrUX); keyword search volumes and
difficulty from a paid tool; server logs; Cloudflare and Coolify dashboards.

## 4. Safety rules (hard)

1. **Never click, tap or submit anything on the live site** (`mavensflytravel.com`,
   `admin.mavensflytravel.com`). On the live host every WhatsApp button and every form
   writes a real lead or booking into the production database. Reading pages with `curl`
   (GET or HEAD) is fine. Keep it light: no loops over hundreds of URLs, the live checks are
   already done.
2. To try a form, a menu or any interaction, use the **local copy** at
   `http://127.0.0.1:8188` (same files, same nginx config; the database wiring is dormant
   there, so nothing is written). Playwright is installed: `require('playwright')` works
   from any folder, `chromium.launch({args:['--no-sandbox']})`. Block analytics in your own
   scripts (`googletagmanager.com`, `google-analytics.com`). Put scripts and screenshots
   you make in your scratch folder (path in your charter), not in a repository.
3. No destructive or intrusive security testing: no fuzzing, no brute force, no attempts to
   log in, no writes to Firebase, no scanning of ports or of hosts other than those named
   in section 2.
4. Do not print secrets or keys in your report. Refer to where a value lives
   (file and line) instead of copying it. Customer personal data must never appear.
5. Do not contact anyone, send anything, post anything or sign up for anything.
6. Web research: use web search and public pages only. Do not copy competitors' text,
   images or designs; describe and compare.
7. Never invent a fact: no made-up rankings, search volumes, traffic, scores, licences,
   reviews, prices or policies. If you cannot measure it, write "not measured" and say
   what would be needed.

## 5. How to judge

- Separate three things and label each issue with one `status`:
  - `verified` — a problem you can show with evidence (a quoted line, a measured value in
    an evidence file, a command and its output).
  - `recommendation` — a change you advise on professional judgement; the current state is
    not broken.
  - `opportunity` — a growth idea, new page, new feature, new channel.
  - `needs-owner-data` — cannot be decided without information only the owner has.
- Do not report an assumption as a bug. If you suspect something but could not confirm it,
  say exactly that and classify it as `recommendation` or `needs-owner-data`.
- Say what is already good (`strengths`). The owner asked to preserve what works. Do not
  recommend replacing something that works because a different approach is fashionable.
- Severity:
  - `Critical` — loses enquiries or money today, breaks a core journey, a real security or
    legal exposure, or blocks Google from the site.
  - `High` — clearly costs visibility, trust or conversions; should be in this week's work.
  - `Medium` — worth fixing soon; limited or indirect impact.
  - `Low` — polish.
  - `Enhancement` — a new capability rather than a defect.
- Effort: `S` under 2 hours, `M` half a day to a day, `L` 2–5 days, `XL` more than a week.
- Approval:
  - `none` — safe technical fix, no visible change, no claim changed.
  - `owner-visual` — anything a visitor would notice visually. Always needs screenshots
    approved first.
  - `owner-content` — wording, prices, claims, policies, new pages.
  - `owner-account` — needs the owner's Google, Cloudflare, Coolify, Meta or other account.
  - `owner-decision` — a business choice.
- Be specific. "Improve SEO" is useless. "The 19 `/apply-visa/<country>` pages are not in
  `sitemap.xml` and no page links to them" is an issue.
- Quality over quantity: 12 solid issues beat 40 thin ones. Merge repeats of one cause
  into one issue and list the affected pages.

## 6. What you hand in (two files, nothing else)

`docs/enterprise-audit/agents/<NN>-<slug>.md` — your report, written for the owner:
plain English, short sentences, no jargon without a five-word explanation, most important
finding first. Sections: what I looked at, what is working (keep it), what is wrong
(verified), what I recommend, opportunities, what I could not check and what the owner
would need to provide, questions for the owner.

`docs/enterprise-audit/agents/<NN>-<slug>.json` — the same findings as data:

```json
{
  "agent": "07",
  "agent_name": "Technical SEO",
  "summary": "Three or four sentences: the state of this area and the two or three things that matter most.",
  "scope_covered": ["what you actually examined"],
  "not_covered": ["what you could not examine, and why"],
  "strengths": [{"what": "…", "evidence": "…"}],
  "owner_questions": ["…"],
  "issues": [{
    "id": "A07-01",
    "title": "Short, specific, under 140 characters",
    "affected": "Pages or component, e.g. 'All 19 /apply-visa/<country> pages' or 'nginx.conf'",
    "evidence": "The actual evidence in words: what you ran or read and what it showed, with numbers.",
    "quotes": [{"root": "site", "file": "visas/index.html", "line": 212, "text": "exact text copied from that file near that line"}],
    "current": "What happens today.",
    "why": "Why it is a problem, in business terms where possible.",
    "solution": "The specific change you recommend.",
    "severity": "High",
    "status": "verified",
    "business_benefit": "What the owner gains.",
    "technical_benefit": "Technical or search benefit.",
    "effort": "S",
    "approval": "none",
    "change_type": "technical",
    "fix_repo": "MavensflyHTML"
  }]
}
```

Allowed values — `severity`: Critical, High, Medium, Low, Enhancement. `status`: verified,
recommendation, opportunity, needs-owner-data. `effort`: S, M, L, XL. `approval`: none,
owner-visual, owner-content, owner-account, owner-decision. `change_type`: technical,
content, visual, external-account, process. `fix_repo`: MavensflyHTML,
Mavensflymainwebsitenew, Cloudflare, Coolify, Google, Firebase, Other, None.

`quotes[].root` is `site` (file path inside `/home/user/mavensflyhtml`), `console` (path
inside this repository) or `evidence` (path inside `docs/enterprise-audit/evidence`).
`text` must be copied exactly from that file within 40 lines of `line`; a checker opens the
file and fails your report if the text is not there. A `verified` issue needs at least one
quote, or evidence that names the URL, command or evidence file that shows it.

Before you finish, run and fix until it prints `OK`:

```
python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/<NN>-<slug>.json
```

Run it from `/home/user/Mavensflymainwebsitenew`. Do not weaken a finding to make the
checker pass; fix the citation instead.
