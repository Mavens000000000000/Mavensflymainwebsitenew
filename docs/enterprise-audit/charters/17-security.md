# Charter — Agent 17: Security & Reliability

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: what could go wrong for the business or its customers, how likely is it,
and what is the cheapest fix? Passive review only: read code and configuration, read
response headers. No intrusive testing of any kind.

Examine
- Response headers on the public site and the console host (`evidence/LIVE.md`,
  `live.json`): HSTS, content type options, framing, referrer policy, content security
  policy, permissions policy.
- Files served that should not be (`live.json` → `notfound`): `nginx.conf`, config files.
  Say precisely what each exposes; public Firebase web config is not a secret, a staging
  host name may still be worth hiding.
- The public write surface: `firestore.rules` in this repo for every collection the
  public site can create (`bookings`, `inquiries`, booking documents and others). What
  validation, size limits and abuse protection exist? What could a hostile visitor fill
  the database with? Is App Check or any rate limit in place? Read the rules; do not test
  them against the live database.
- Customer data handling in the public flows: what personal data and documents are
  collected (`mf-booking.js`, `mf-visa.js`), how they travel and where they are stored,
  what the privacy policy says against what the code does.
- Third-party code: scripts loaded from other origins, dynamic imports, integrity
  attributes.
- The old hosts still serving the old storefront and what they expose.
- Reliability: single container, health check, rollback (`docs/ROLLBACK-RUNBOOK.md`),
  staging, monitoring and alerting, backups (look for evidence in `docs/` and `server/`),
  what happens to forms when Firebase is unreachable.
- The console repo's `SECURITY.md` and `docs/COMPLIANCE.md` for stated practice.

Deliver
- A risk register: risk, evidence, likelihood, impact, fix, effort.
- The exact security headers you recommend for `nginx.conf`, including a content security
  policy that fits the scripts and fonts the site really loads (list them from the source).
- Never print a key, a token, a customer detail or a full internal host name in your
  report; cite file and line instead.

## Your paths

- Report: `docs/enterprise-audit/agents/17-security.md`
- Data: `docs/enterprise-audit/agents/17-security.json` (agent id `17`, issue ids `A17-01`, `A17-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/17`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/17-security.json`
