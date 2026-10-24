# Security Policy — MavensFly website

## Supported versions

Only the currently deployed `main` branch is supported. There are no
numbered releases to track: a fix lands by merge + deploy (see
`README.md` and `docs/ROLLBACK-RUNBOOK.md`). Older deployed builds
should be treated as unsupported the moment a newer build is live.

## Reporting a vulnerability

If you find a security problem in the MavensFly website, the booking
flow, the admin console, or the `server/` backend, please report it
privately — **do not open a public issue or post details publicly**
until it is fixed.

- **WhatsApp (travel desk):** +92 325 7359610 — say the message is a
  security report so it reaches the right person.
- `TODO(owner)`: add a monitored security email here (e.g.
  security@mavensflytravel.com once the mailbox exists). No address is
  listed until it is real and monitored — an unmonitored inbox is
  worse than none, because a reporter believes they were heard.

What helps a report get fixed fast:

1. What you did, step by step, and what you expected vs. what happened.
2. The URL / screen, and the time (Pakistan time) it happened.
3. Whether customer data was involved, and if so, what kind — names,
   phone numbers, booking references, payment details.
4. Screenshots or a screen recording if you can share them safely.

Please do **not** include full payment card numbers, passwords, or
ID-document photos in a report. If a test needs a booking, use test
details and say so.

## What happens after you report

- `TODO(owner)`: confirm the acknowledgement + fix-time expectations
  here once the owner sets them (for example: acknowledge within 2
  business days, fix critical issues before the next deploy). No
  timeline is promised in this file until the owner commits to one.
- Reports that affect customer data are treated as urgent, whatever
  the severity label.
- You will be told when the fix is deployed, and credited if you want
  to be (or kept anonymous — your choice).

## Known design notes (not vulnerabilities by themselves)

These are deliberate trade-offs, documented so a reporter does not
have to rediscover them — and so a reviewer can challenge them:

- **Public booking/inquiry forms write to Firestore without login.**
  That is how a customer books without an account. Abuse protection
  (rate limiting, validation, App Check) is a standing review item,
  not a finished control — see the review notes in
  `docs/PROPOSALS/` and the audit reports at the repo root.
- **The public booking tracker answers by phone number today.**
  Whether it should require booking reference + phone is an open
  owner decision — see `docs/PROPOSALS/TRACKER-PROPOSAL.md`.
  Do not "fix" it unilaterally: it is a deliberate owner trade-off
  until the owner decides otherwise.
- **The `server/` API allows any origin (CORS `*`) today.**
  Staff endpoints still require a verified staff Firebase ID token
  with a verified email. Tightening origins is proposed, not applied
  — see `docs/PROPOSALS/CORS-PROPOSAL.md`.
- **No secrets are committed to this repo.** API keys, tokens and
  passwords live in Coolify environment variables or the Firestore
  vault. If you ever find something that looks like a live secret in
  git history, report it as above and it will be rotated, not just
  deleted.
- **`functions/` is dead code that must not deploy.** See the banner
  in `functions/index.js` and `README.md`. A report that it deployed
  is a real incident, not a false positive.

## Scope

This policy covers the MavensFly website, its admin console, the
`server/` backend, and the Firebase project `mavensfly` as used by
this site. Third-party services the site links to (payment providers,
WhatsApp, Google, Meta) have their own policies.
