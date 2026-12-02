# Charter — Agent 05: Technical Architecture & System

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: is the platform built so that it stays correct, safe to change and cheap
to run as the business grows?

Examine
- The public site as a system: 174 hand-written HTML files with no build step. Measure the
  duplication: is the header, footer, `<head>` boilerplate and structured data identical
  across pages or has it drifted (hash the header/footer block of every page and count
  variants)? In how many files does one price live (`grep -rl '285,000'`)? What does it
  take to change a price, a phone number or a menu item?
- `assets/js/`: what each module does, which pages load which, dead or duplicated code,
  the config layering (`mf-config.js`, `mf-production-config.js`, `mf-staging-config.js`),
  the Firebase write paths and the production guard.
- Data flow end to end: public form → Firestore collection → staff console. Read
  `firestore.rules` (this repo) for the collections the public site writes
  (`bookings`, `inquiries`, documents) and `server/` for what reacts to them.
- Deploy and environments: `Dockerfile`, `nginx.conf`, `.dockerignore`, commit history
  (`git -C /home/user/mavensflyhtml log --stat | head -200`), `docs/COOLIFY-DEPLOY.md`,
  `docs/ROLLBACK-RUNBOOK.md`. Staging: is there one that works?
- Leftovers: the old Flutter storefront and `tool/seo` prerender in this repo, the old
  hosts still serving it (`evidence/LIVE.md`), the unused `_redirects` and meta-refresh
  stubs, the empty `README.md` of the site repo.
- Quality gates: this repo runs many build checks (`tool/build/`). What checks does the
  public site have before a change goes live? (Look for any CI config.)

Deliver
- An architecture map in words: components, hosts, data stores, who calls whom.
- Verified structural defects with evidence.
- A recommended target architecture and a migration path in small safe steps, with what
  each step buys. Keep what works: static HTML is fast and crawlable; do not propose a
  rewrite for its own sake.

## Your paths

- Report: `docs/enterprise-audit/agents/05-architecture.md`
- Data: `docs/enterprise-audit/agents/05-architecture.json` (agent id `05`, issue ids `A05-01`, `A05-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/05`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/05-architecture.json`
