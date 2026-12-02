# Charter — Agent 15: Conversion Rate Optimization

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: of the people who arrive, why would some not enquire or book, and what
changes would turn more of them into leads?

Examine
- The first screen of every key template on a phone: `evidence/SWEEP.md` "First screen"
  section and the `-fold.jpg` screenshots. Is there one obvious next step? How many
  competing actions?
- Every conversion path on the local copy (http://127.0.0.1:8188) with Playwright: the
  home enquiry form, the enquiry sheet, the package → book flow, the visa application,
  the plan wizard, WhatsApp buttons, phone links. Count fields, steps and required
  inputs; trigger every validation message; record what the visitor sees on success and
  on failure. Read `assets/js/mf-enquiry.js`, `mf-booking.js`, `mf-visa.js`, `mf-plan.js`
  to learn what happens on the live site: which actions create a lead for staff and which
  only open WhatsApp (see `MF.config.enquiryWriteEnabled`).
- Trust at the moment of decision: price clarity, what is included, policies, bank
  details, who the company is, real proof. What is present, what is missing.
- Friction: page length (`screens` in `sweep.json`), speed (`evidence/LIGHTHOUSE.md`),
  dead ends, pages with no call to action, links that leave the site.
- Measurement: which conversions are tracked as events (`assets/js/mf-analytics.js` and
  every `MF.analytics.event` / `dataLayer.push` call). Which important actions are not.
- You have no analytics access: no conversion rate can be stated. Do not invent one.

Deliver
- A funnel description per journey with the leak at each step and its evidence.
- A ranked test backlog: change, hypothesis, expected direction, effort, how to measure.
- Quick wins that need no visual redesign, separated from those that do
  (`owner-visual`).

## Your paths

- Report: `docs/enterprise-audit/agents/15-cro.md`
- Data: `docs/enterprise-audit/agents/15-cro.json` (agent id `15`, issue ids `A15-01`, `A15-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/15`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/15-cro.json`
