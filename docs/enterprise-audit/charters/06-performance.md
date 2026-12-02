# Charter — Agent 06: Pre-rendering, SSR & Frontend Performance

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: how fast is the site for a visitor on a mid-range Android phone in
Pakistan, what makes it slow, and what fixes buy the most?

Examine
- `evidence/LIGHTHOUSE.md` and `lighthouse.json` (and the raw JSON in `lighthouse-raw/`
  for request-level detail: `audits["network-requests"]`, `render-blocking-resources`,
  `largest-contentful-paint-element`, `lcp-lazy-loaded`, `uses-responsive-images`,
  `modern-image-formats`, `unused-css-rules`, `unused-javascript`, `font-display`,
  `third-party-summary`, `mainthread-work-breakdown`, `bootup-time`).
- Rendering method: confirm from the source that each template is complete HTML before
  JavaScript runs. Find content that only appears after JS (`sweep.json` →
  `renderedMainWords` against `inventory.json` → `words_main`; `main.js`, `group-*.js`
  `innerHTML`).
- The critical path of the home page and a package page: what blocks first paint (Google
  Fonts stylesheet, `site.css`, scripts in `<head>`), in what order, what the largest
  element is and why it is late.
- Images: format, pixel size against displayed size, missing `width`/`height`, lazy
  loading, the hero image (`evidence/SWEEP.md` image sections, `inventory.json` assets).
- Delivery: `evidence/LIVE.md` — compression per type, cache headers at the origin and at
  Cloudflare, `cf-cache-status`, HTML never cached at the edge, assets not fingerprinted,
  HTTP version, time to first byte.
- JavaScript: bytes and execution per page, what is loaded on pages that do not need it.
- Fonts: families, weights requested, `font-display`, preconnect, self-hosting option.

Deliver
- Measured lab results against the targets (LCP 2.5 s, INP 200 ms, CLS 0.1) per template,
  with the test conditions stated every time. INP cannot be measured in the lab; say so and
  give the Total Blocking Time and the risk instead. Never present lab numbers as field
  data, never invent a score.
- The causes of slow LCP, ranked, each with evidence.
- A fix list ordered by gain for effort. For each: what changes, where, the expected
  effect (qualitative unless you measured it), and whether it changes anything visible.

## Your paths

- Report: `docs/enterprise-audit/agents/06-performance.md`
- Data: `docs/enterprise-audit/agents/06-performance.json` (agent id `06`, issue ids `A06-01`, `A06-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/06`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/06-performance.json`
