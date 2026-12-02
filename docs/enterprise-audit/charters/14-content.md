# Charter — Agent 14: Content Strategy & Copywriting

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: is the writing accurate, useful, persuasive and distinctly MavensFLY's own,
and what should be written next?

Examine
- All page text in `evidence/main_text.json`, by family: home, packages, duration and city
  pages, Hajj, visas, tours, destinations, guides, services, city agency pages, about,
  contact, FAQ, reviews, news, policies.
- Quality per family: does the first screen say what is offered, for whom, at what price,
  and what to do next? Reading level, sentence length, specificity, repetition,
  boilerplate shared across pages, empty phrases.
- Accuracy risk: every price, fee, processing time, date, policy and promise. List where
  each figure appears and whether the same figure differs between pages. You cannot
  confirm a figure is right; flag for the owner.
- Freshness: years, seasons, "new", "2026".
- Thin and placeholder pages (`/reviews`, `/news`, `/account`, service pages under 200
  words).
- Calls to action: wording, variety, relevance to the page.
- Policies (`info/*`): are refund and cancellation terms clear to a customer?

Deliver
- A content scorecard by family.
- Rewrites for five high-value spots (home hero, Umrah hub introduction, one package page
  summary, the visa hub introduction, the about page opening), using only facts already
  on the site. Mark anything that needs a fact from the owner.
- A content plan for the next eight weeks tied to the real season (state your source for
  the dates of Ramadan and Hajj 2027): what to write, for which search need, on which URL.
- A house style sheet: voice, words to use and avoid, how to write prices, dates and
  claims.
- All of this is `owner-content`.

## Your paths

- Report: `docs/enterprise-audit/agents/14-content.md`
- Data: `docs/enterprise-audit/agents/14-content.json` (agent id `14`, issue ids `A14-01`, `A14-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/14`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/14-content.json`
