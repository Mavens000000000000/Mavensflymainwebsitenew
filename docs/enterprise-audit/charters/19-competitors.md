# Charter — Agent 19: Competitor & Market Intelligence

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: who does MavensFLY compete with for a Pakistani customer's Umrah, visa or
tour enquiry online, what do they do better, and where can MavensFLY be clearly different?

Do
- Find the real competitors by searching the way customers search (Umrah packages from
  Pakistan, Umrah packages Lahore, Ramadan Umrah 2027, visa services Lahore, Dubai visa
  from Pakistan, travel agency Lahore). Pick six to ten sites that actually appear,
  including at least two large national players and at least two Lahore-sized agencies.
  Record the date and query for each.
- For each, read the public home page, an Umrah listing and a package page (fetch the
  pages; do not sign up, submit forms or contact them). Note: positioning line, how
  packages are structured and priced, price transparency, what trust proof they display
  (report it as "displayed on their site", you cannot verify it), booking or payment
  options, tools (search, filters, calculators, instalments, chat), content depth,
  structured data types, apparent site quality on a phone.
- Compare with MavensFLY using `evidence/INVENTORY.md`, `main_text.json` and the
  screenshots.

Deliver
- A comparison table: competitor, positioning, offer structure, price transparency,
  trust proof displayed, conversion tools, content, notable strengths, notable weaknesses.
- What customers in this market evidently expect that MavensFLY lacks.
- Where MavensFLY is already ahead (be specific).
- Three to five positioning options the owner could choose between, with the evidence
  for each.
- Describe and compare only. Never copy a competitor's wording, images or layout. Never
  invent a competitor fact; if a page would not load, say so.

## Your paths

- Report: `docs/enterprise-audit/agents/19-competitors.md`
- Data: `docs/enterprise-audit/agents/19-competitors.json` (agent id `19`, issue ids `A19-01`, `A19-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/19`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/19-competitors.json`
