# Charter — Agent 04: Creative Director & Visual Design

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: does the site look like a premium international travel brand, and exactly
what would make it so without losing what already works?

Examine
- Every key template in the screenshot slices, phone, tablet and desktop.
- The rendered design language in `evidence/SWEEP.md` and `sweep.json`: font sizes in use,
  weights, colours, background colours, corner radii, shadows. Count how many distinct
  values there are; a premium system uses few.
- `assets/css/site.css`: custom properties, spacing values, breakpoints, component styles.
- Imagery: the 12 photographs in `assets/`. Open each. Quality, relevance, repetition
  across 168 pages (`sweep.json` → `imgs`), cropping, text over images.
- Hierarchy on each template: what the eye lands on first, second, third; whether that is
  what the business wants.
- For reference only, how leading travel brands present packages and trust (describe
  principles; do not copy any design).

Deliver
- An honest verdict per template: what already reads as premium (keep), what reads as
  template-like or dated (change), with screenshot file names.
- A proposed visual direction precise enough to build from: type scale (sizes, weights,
  line heights for h1–h3, body, small), colour roles using the brand colours, spacing
  scale, radius and shadow rules, button and card styles, image treatment, icon style,
  motion rules. Give actual values.
- For the home page, the Umrah hub and the package detail page: a section-by-section
  description of the proposed layout at phone and desktop width.
- Every item here is `owner-visual`: nothing visual ships without approved screenshots.

## Your paths

- Report: `docs/enterprise-audit/agents/04-visual-design.md`
- Data: `docs/enterprise-audit/agents/04-visual-design.json` (agent id `04`, issue ids `A04-01`, `A04-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/04`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/04-visual-design.json`
