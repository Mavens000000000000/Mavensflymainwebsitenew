# MavensFLY public site: release runbook

Written 3 December 2026. The public site is the repository `MavensflyHTML`; pushing its `main`
branch deploys it (Coolify builds the Dockerfile, Cloudflare is in front).

**State today: nothing in this file is live.** The live branch is still `8d59e6a`. On 3 December the
push to `main` was refused by this workspace's safety rule, which wants the owner's explicit word.
The owner's choices: say "Yes, push to main", or have pull requests opened and press Merge on each,
in the order below.

## What goes live, in order

| Step | Branch (backup on GitHub) | Commit | What it is |
|---|---|---|---|
| 0 | `claude/stage-a-lceb3b` | `d1f20fd` | One cache rule in `nginx.conf`. No page changes: all 214 published files are served with the same status, headers and bytes as today. |
| 1 | `claude/release-1-lceb3b` | `dadd9e1` | Release 1: the invisible fixes and the bug fixes A1 to A6, with the forms correction found in review. Pages reference `?v=20261203`. |
| 2 | `claude/release-2-lceb3b` | `e513f39` | Release 2: the approved design B1 (Option A) and B2 to B5 on all 168 pages, and gzip level 6. Pages reference `?v=20261203.2`. |

Not in any of these, because the owner has not answered: the two button repairs and the three small
repairs (`claude/visible-bug-fixes-lceb3b`), the email-field repair (`claude/fix-email-lceb3b`) and
the Hajj page note.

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
