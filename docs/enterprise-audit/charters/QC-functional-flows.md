# Charter — Agent QC: Chief Auditor QC: functional flow testing

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: does every interactive thing on the site work, at phone and desktop width,
and what does a visitor see when it does not?

Work only on the local copy at http://127.0.0.1:8188 with Playwright (block
`googletagmanager.com` and `google-analytics.com`). On the local host the database wiring
is dormant, so you are exercising the same code a visitor runs, on the "could not save"
path. Read the JavaScript to establish what happens on the live "saved" path, since you
must not exercise it.

Test, at 390 px and 1440 px, with screenshots into your scratch folder
- Header menu, mobile menu (open, close, escape key, link works, focus), bottom bar, every
  footer link, the skip link if any.
- Home enquiry form `#enquiryForm` and the enquiry sheet from each button that opens it:
  empty submit, bad input, good input, what the visitor sees afterwards, where the data
  goes (read `mf-enquiry.js`, `main.js`).
- Package page → Book: `/package/umrah-economy-15` → `/book/umrah-economy-15`. Every
  field, every validation message, file upload with a wrong type and an oversized file
  (make test files in your scratch folder), submit, the result screen, the reference
  number shown, what the visitor is told to do next.
- Visa application `/apply-visa/uae` (and one more country): same.
- `/plan` wizard, `/track` (with a wrong reference; the track API is blocked on the local
  copy, so also read `mf-track.js`), `/account`, `/travel-assistant`, shortlist or compare
  if present, the install sheet, FAQ accordions, any tabs, filters or carousels.
- Deep links and edge cases: `/book/<unknown id>`, a page opened with a `?utm_source=`
  query, the 404 page's links, the browser back button after opening a sheet, double
  submit, JavaScript disabled (does the page still show its content and a way to
  contact?).
- Console errors on every page are already in `evidence/SWEEP.md`; explain any you find.

Deliver
- A test matrix: flow, viewport, steps, expected, actual, pass or fail, screenshot.
- Each failure as a verified issue with exact reproduction steps.
- A list of what could not be exercised locally and how to test it safely on staging.
Your agent id is `QC` and your issue ids look like `AQC-01`.

## Your paths

- Report: `docs/enterprise-audit/agents/QC-functional-flows.md`
- Data: `docs/enterprise-audit/agents/QC-functional-flows.json` (agent id `QC`, issue ids `AQC-01`, `AQC-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/QC`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/QC-functional-flows.json`
