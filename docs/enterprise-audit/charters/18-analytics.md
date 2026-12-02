# Charter — Agent 18: Analytics, Tracking & MarTech

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: can the owner see where leads come from and what they are worth, and is
anything double-counted, missing or broken?

Examine
- Tags on the page: Google Tag Manager container id and where it loads (every page? the
  404 page? the old hosts in `evidence/LIVE.md`?). Any other pixel or tag in the HTML or
  JS (`grep -rhoiE 'gtag|fbq|ttq|clarity|hotjar|G-[A-Z0-9]{6,}|AW-[0-9]+' `).
- What the container itself contains: fetch the public container script once
  (`curl -s 'https://www.googletagmanager.com/gtm.js?id=<the id>'`) and list the tag
  types, measurement ids and triggers you can identify in it. Reading it is passive; do
  not load it in a browser against the live site and do not change anything.
- Events the site sends: every `MF.analytics.event`, `gtag(` and `dataLayer.push` call in
  `assets/js/`, when it fires, and whether the container has a matching trigger. Which
  conversions fire only after a database write succeeds?
- Attribution: `assets/js/mf-attribution.js` — what is captured, what is stored on a lead,
  what is not stored on a booking.
- Click tracking on WhatsApp and phone links: is each click an event?
- Search engine verification tags, consent handling, cross-host pollution (the same
  container firing on other hosts).
- You have no access to Google Analytics, Ads, Search Console, Business Profile, Bing or
  Clarity. For each, say "access not available" and list exactly what the owner should
  check and send back. Do not guess whether an integration works.

Deliver
- A tracking map: action, event name, where it fires, whether it reaches a tag, verdict.
- An integration status table (connected in code / visible in the container / cannot
  verify without access).
- A measurement plan: the events, conversions and reports the owner needs, in priority
  order.
- Hard rules: never recommend installing a tag that already exists, never invent an id,
  never touch advertising campaigns or budgets.

## Your paths

- Report: `docs/enterprise-audit/agents/18-analytics.md`
- Data: `docs/enterprise-audit/agents/18-analytics.json` (agent id `18`, issue ids `A18-01`, `A18-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/18`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/18-analytics.json`
