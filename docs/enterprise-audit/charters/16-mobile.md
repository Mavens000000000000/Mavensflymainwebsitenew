# Charter — Agent 16: Mobile & Responsive

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: is the site excellent on the phones Pakistani customers actually use,
at every width from 320 px to tablet?

Examine
- `evidence/SWEEP.md` and `sweep.json` at phone width for every page: horizontal overflow,
  tap targets under 44 px and under 24 px, text under 12 px, how much of the screen fixed
  bars cover, page length, layout shift.
- The phone and tablet screenshot slices for every key template.
- Narrower and wider phones yourself, on the local copy with Playwright: 320, 360, 412 and
  430 px wide, and landscape. Screenshot any break into your scratch folder.
- `assets/css/site.css`: breakpoints, fluid type, safe-area insets, `100vh` use,
  hover-only interactions.
- Forms on a phone: input types, `inputmode`, `autocomplete`, the on-screen keyboard
  covering fields or buttons, sheets and their scroll behaviour.
- The bottom bar, the sticky header and the WhatsApp button: overlap with content and
  with each other, behaviour with the keyboard open.
- The "Install the app" promise: `manifest.json`, icons, what the install sheet does, and
  whether there is a service worker. Say exactly what a visitor gets.
- Tablet (768 px): is it a designed layout or a stretched phone layout?

Deliver
- Verified mobile defects with the page, the width and the screenshot.
- A table of tap-target and small-text offenders by component (one row per component, not
  per page).
- Recommendations split into fixes with no visible change, and visible changes
  (`owner-visual`).

## Your paths

- Report: `docs/enterprise-audit/agents/16-mobile.md`
- Data: `docs/enterprise-audit/agents/16-mobile.json` (agent id `16`, issue ids `A16-01`, `A16-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/16`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/16-mobile.json`
