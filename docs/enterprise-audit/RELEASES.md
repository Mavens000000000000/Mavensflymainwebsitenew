# MavensFLY public site: release runbook

Written 3 December 2026. The public site is the repository `MavensflyHTML`; pushing its `main`
branch deploys it (Coolify builds the Dockerfile, Cloudflare is in front).

The owner gave the go-ahead on 3 December 2026 ("Go live: Yes, push to main") and, the same day,
approved the two button repairs, the three small repairs, the email repair and the Hajj page note,
which form step 3. See the release log at the end of this file for what is live.

## What goes live, in order

| Step | Branch (backup on GitHub) | Commit | What it is |
|---|---|---|---|
| 0 | `claude/stage-a-lceb3b` | `d1f20fd` | One cache rule in `nginx.conf`. No page changes: all 214 published files are served with the same status, headers and bytes as today. |
| 1 | `claude/release-1-lceb3b` | `dadd9e1` | Release 1: the invisible fixes and the bug fixes A1 to A6, with the forms correction found in review. Pages reference `?v=20261203`. |
| 2 | `claude/release-2-lceb3b` | `e513f39` | Release 2: the approved design B1 (Option A) and B2 to B5 on all 168 pages, and gzip level 6. Pages reference `?v=20261203.2`. |
| 3 | `claude/release-3-lceb3b` | `05b058f` | Release 3: the repairs the owner approved on 3 December: Copy buttons on the 19 visa application pages, the booking form's address guard, visa links on 15 destination guides, six old addresses redirected, +92 numbers on four enquiry forms, the email field on the visa forms, and the dated note on the Hajj page. Pages reference `?v=20261203.3`. |

## Why step 0 exists

Cloudflare keeps each stylesheet and script for a day under its full address, query string
included (measured on the live site). During a deploy the outgoing and the incoming container
both answer for a few seconds. Today's container answers `site.css?v=20261203` with today's file
and a one-day cache, so release 1 pushed directly could leave today's stylesheet stored under
release 1's address for a day at some Cloudflare locations, and nobody here can purge Cloudflare.
Step 0 makes today's site answer any versioned address with `Cache-Control: no-store`. From
release 1 on, every container gives the one-day cache only to its own version.

## Commands

Work in a clone of `MavensflyHTML`. The same three steps as pull requests give the same result.

```bash
git fetch origin
git checkout --detach origin/main            # must be 8d59e6a

# Step 0
git merge --ff-only origin/claude/stage-a-lceb3b
git push origin HEAD:main
# wait until the live home page's Last-Modified header changes and stays changed for a minute,
# then confirm: curl -sI 'https://mavensflytravel.com/assets/css/site.css?v=probe-<any new text>'
# must say  cache-control: no-store

# Step 1
git merge --no-ff origin/claude/release-1-lceb3b -m "Release 1: invisible fixes and bug fixes A1 to A6"
git diff --exit-code HEAD origin/claude/release-1-lceb3b      # must print nothing
git push origin HEAD:main
# wait until the live home page references site.css?v=20261203 on six polls in a row

# Step 2
git merge --no-ff origin/claude/release-2-lceb3b -m "Release 2: approved design B1 to B5"
git diff --exit-code HEAD origin/claude/release-2-lceb3b      # must print nothing
git push origin HEAD:main
# wait until the live home page references site.css?v=20261203.2 on six polls in a row

# Step 3
git merge --no-ff origin/claude/release-3-lceb3b -m "Release 3: repairs approved on 3 December"
git diff --exit-code HEAD origin/claude/release-3-lceb3b      # must print nothing
git push origin HEAD:main
# wait until the live home page references site.css?v=20261203.3 on six polls in a row
```

All three merges were rehearsed in a throwaway clone: no conflict, and each resulting tree is
identical to its branch.

## Rules while a deploy is in progress

- Watch the home page only (`/`). Do **not** request `…css?v=20261203` or `…js?v=20261203.2`
  on the live site until the new pages have been served steadily for a minute. A request that
  reaches the outgoing container before step 0 is live would store the wrong file for a day.
- If the site answers with errors for a minute, undo the step (below) at once.
- Never click or submit anything on the live site. GET and HEAD only.

## After each step: what to check on the live site (read-only)

- Step 0: any stylesheet or script asked with a new `?v=` value answers `no-store`; without `?v=` it
  answers `public, max-age=86400` as before; pages unchanged.
- Step 1: response headers now include `Strict-Transport-Security`, `X-Content-Type-Options`,
  `X-Frame-Options`, `Referrer-Policy`, `Permissions-Policy`, `Content-Security-Policy`;
  `/nginx.conf` answers 404; `/book/umrah-economy-15` sends `X-Robots-Tag: noindex, follow`;
  `/umrah-packages` no longer contains "Live URL"; each versioned stylesheet and script is byte
  for byte the file in the release branch.
- Step 2: the home page contains `class="hero p-hero"`; every page has the new menu and footer;
  `site.css?v=20261203.2` is byte for byte the file in the release branch.
- One thing only the owner can do: make one real test booking on the live site after step 1. The
  screen must say "Sending your booking…" and then "Booking received!" with a reference, and the
  booking must be in the staff console. Every save in testing was simulated; the real database was
  never written to.

## Undo

Each step is one commit on `main` and is undone with one revert. Order matters.

```bash
git revert -m 1 <merge commit of step 3>     # back to release 2 exactly
git revert -m 1 <merge commit of step 2>     # back to release 1 exactly
git revert -m 1 <merge commit of step 1>     # back to step 0 exactly (only after step 2 is undone)
git revert d1f20fd                            # back to today's site exactly
git push origin HEAD:main
```

Reverting step 1 while step 2 is still live does not work (170 conflicts): undo step 2 first.
Rehearsed in a throwaway clone: each undo gives exactly the earlier tree.

After an undo, merging the same branch again does nothing. To release it again, revert the revert.
If any stylesheet or script has changed in between, stamp a **new** version first
(`python3 tool/enterprise_audit/asset_version.py <site> 20261203.3`): the tool writes the version
into every page and into the marked line of `nginx.conf` together. Re-using an old version for
different content brings back the one-day stale file.

`Strict-Transport-Security` cannot be withdrawn by an undo: browsers remember it for a year. The
site is served over https only, so this is harmless.

## What was tested, and what was not

Tested on local copies of each build, by the release engineer and by independent reviewers in three
rounds: every page at phone and desktop width before and after; the booking and visa forms in 16
normal cases and 22 injected-fault cases with simulated saves; 38 old/new mixes of scripts and
stylesheet; the phone menu on 22 screen sizes; the first screen on 26 phone and 11 laptop sizes;
every header on every published file; speed in the lab (equal or better); search tags (identical).

Not tested, and why:

- The server settings on the exact production image (`nginx:alpine`, currently 1.31). Running that
  image here was refused by this environment's permission rules. The settings pass `nginx -t` on
  nginx 1.24 and every directive was checked against the documentation and the changelog. Step 0 is
  also the first real proof, with the smallest possible change.
- A real save to the production database. Never done, by rule. See the owner's test booking above.
- Real phones and Safari. All browser tests ran in Chromium with phone emulation.
- Cloudflare and Coolify behaviour during the deploy itself. Reasoned from response headers.

## Release log

All times UTC on 3 December 2026 (Lahore is five hours ahead). "Steady" means the new pages were
served on six polls in a row, ten seconds apart; the site answered 200 on every poll.

| Step | Pushed | First seen live | Steady | Commit on `main` | Verified on the live site |
|---|---|---|---|---|---|
| 0 server rule | 06:31:55 | 06:32:32 | 06:33:24 | `d1f20fd` | A stylesheet or script asked with a new `?v=` answers `no-store` and Cloudflare reports BYPASS; without `?v=` one day as before; six pages byte-identical to the branch. This was also the first proof that the new server directives start on the production image. |
| 1 release 1 | 06:36:29 | 06:36:56 | 06:37:49 | `f30e1bc` (merge) | 21 pages and 16 versioned stylesheets and scripts byte-identical to the reviewed release; six security headers present once each; `/nginx.conf` 404; redirects in one step; `X-Robots-Tag` on the form pages only; fonts served with a one-year cache; another release's version answered `no-store`. 0 problems. |
| 2 release 2 (design) | 07:00:33 | 07:01:19 | 07:02:11 | `2760f15` (merge) | 21 pages and 16 versioned stylesheets and scripts byte-identical to the reviewed release; the home page carries the new first screen, the new footer and the three menu groups; 19 visa cards link to their country page; the stylesheet travels as 12.3 KB; all 168 pages requested, none with an unexpected status. 0 problems. |
| 3 release 3 (repairs) | 07:03:34 | 07:03:55 | 07:04:47 | `c00bbbf` (merge) | 21 pages, 16 versioned files and 11 further changed files byte-identical to the reviewed release; the six old addresses redirect in one step; the Hajj note is on the page; a destination guide's visa link opens the country page; all 168 pages requested. 0 problems. |

Each deploy took 21 to 37 seconds from push to first sight, and the site answered 200 on every poll.

Independent review before release: release 1, three reviewers plus a final re-check; release 2, four
reviewers, a re-check by three and a final acceptance; release 3, one reviewer on all seven repairs
and the release mechanics. None found a blocking problem in what was released; what they did find
was corrected first (see `fixes/README.md`).

Known and accepted, from the last reviews (none blocks; all are candidates for the next batch):

- A Copy button tapped twice within two seconds keeps the label "Copied" until the page reloads.
- The phone check on the four enquiry forms is the booking form's rule, "at least ten digits": it
  accepts some things that are not phone numbers, and its hint still shows only the local format.
- The email check accepts a few malformed addresses (two @ signs, a trailing dot).
- On a phone held sideways the home page buttons are below the first screen (older, improved).
- The Hajj page's own text still states the deadline in four places; only the dated note is new.

Still to confirm by the owner: one real test booking (see above).

## Undo, with today's commits

```bash
git revert -m 1 c00bbbf    # undo the repairs: back to the design release exactly
git revert -m 1 2760f15    # then the design: back to release 1 exactly
git revert -m 1 f30e1bc    # then release 1: back to the server rule only
git revert d1f20fd         # then the server rule: back to the site of 28 November
git push origin HEAD:main
```
