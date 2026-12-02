# Charter — Agent 01: Business Strategy & Model

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: what does this business sell, to whom, through which journey, and where is
money or growth being left on the table?

Examine
- Every offer on the site: `package/*`, `umrah-packages/*`, `hajj-packages`, `visas/*`,
  `apply-visa/*`, `tours`, `flights`, `hotels`, `transport`, `group-tickets`, `services/*`,
  `ramadan-offer`, `ramadan-umrah-packages-2027`, `umrah-cost-from-pakistan`,
  `info/*` (payment, refund, terms). Use `evidence/main_text.json`.
- For each service line: is there a price, a way to buy or book, or only "ask on WhatsApp"?
  What happens after the visitor acts (read `assets/js/mf-booking.js`, `mf-visa.js`,
  `mf-enquiry.js`, `mf-plan.js`, `mf-track.js`, `mf-attribution.js`)?
- The owner's own plans in this repository: `docs/OWNER-TODO.md`, `docs/SEO-PLAN.md`,
  `docs/PROPOSALS/`, `docs/ARCHITECTURE.md`, `README.md`. Treat them as context, not fact
  about the market.
- The calendar. Today is 2 December 2026. Work out, from public sources, when Ramadan 2027
  and Hajj 2027 fall and what that means for what should be on sale now. State your source.

Deliver
- The business model in plain words: customer segments, service lines, how each makes
  money as far as the site shows, the journey from first visit to paid booking, and which
  steps are manual.
- A table of service lines: page(s), price shown or not, booking path, lead capture, what
  is missing.
- The five to eight growth levers you would pull first, each tied to evidence on the site.
- Business risks visible on the site (price statements that can go stale, claims, policy
  gaps, single points of failure).
- The numbers the owner should watch weekly, and which of them the site can already
  produce.
- Questions only the owner can answer.

## Your paths

- Report: `docs/enterprise-audit/agents/01-business-strategy.md`
- Data: `docs/enterprise-audit/agents/01-business-strategy.json` (agent id `01`, issue ids `A01-01`, `A01-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/01`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/01-business-strategy.json`
