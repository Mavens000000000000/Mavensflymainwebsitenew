# Charter — Agent 03: UI/UX

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: can a first-time visitor on a phone find the right offer, understand it,
and act, without confusion?

Examine
- Navigation and structure: what the header, the mobile menu, the bottom bar and the
  footer link to, against everything the site has (`evidence/INVENTORY.md`). What can a
  visitor not reach from the menus?
- Each template, on phone and desktop, using the screenshot slices: home, Umrah hub,
  duration page, city page, package detail, booking form, visa hub, visa detail, visa
  application, tours, destination, guide, city agency page, contact, FAQ, track, plan,
  account, travel assistant, policies, 404.
- Real interaction on the local copy at http://127.0.0.1:8188 with Playwright, at 390 px
  and 1440 px: open the menu, open the enquiry sheet, fill and submit forms with good and
  bad input, use the keyboard only, use the browser back button, follow each main journey
  from home to "sent". Screenshot what you find into your scratch folder.
- Accessibility: `evidence/SWEEP.md` axe results, plus focus visibility, labels, error
  messages, colour contrast of real text, heading order.
- States: loading, empty, error, success. What does the visitor see when something fails?

Deliver
- A heuristic review with severity per finding and the screenshot that shows it.
- Journey maps for the three most valuable journeys (Umrah package, visa, general enquiry):
  each step, the friction, the fix.
- A proposed navigation model that covers the whole site.
- Anything a visitor would see changed is `owner-visual`. Broken behaviour (a control that
  does nothing, a form that cannot be submitted, a trap) is a verified functional bug.

## Your paths

- Report: `docs/enterprise-audit/agents/03-ui-ux.md`
- Data: `docs/enterprise-audit/agents/03-ui-ux.json` (agent id `03`, issue ids `A03-01`, `A03-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/03`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/03-ui-ux.json`
