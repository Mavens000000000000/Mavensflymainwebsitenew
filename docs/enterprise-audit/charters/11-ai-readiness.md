# Charter — Agent 11: AIO & AI Search Readiness

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: can AI crawlers and AI search products reach, read and correctly reuse the
site's content, and is anything worth adding for them?

Examine
- Access: `evidence/live-robots.txt` rule by rule for each AI crawler (retrieval crawlers
  against training crawlers), and `live.json` → `bots` for what those user agents actually
  receive. Note what you cannot see (Cloudflare bot settings).
- Readability without JavaScript: which content exists only after scripts run
  (`sweep.json` `renderedMainWords` against `inventory.json` `words_main`; the visa hub
  cards; anything built with `innerHTML` in `assets/js/main.js` and `group-*.js`).
- Machine-readable facts: structured data per template (`inventory.json`
  `jsonld_types`). Are package prices, durations, inclusions, visa fees and processing
  times available as data, or only as prose? Are breadcrumbs, articles, the organisation
  and the local business described?
- `llms.txt`: it returns 404 today. Assess it honestly. Check current public statements
  from the major AI search providers on whether they read it. Do not assume a benefit.
- Bing: several AI search products draw on Bing's index. Is there any sign of Bing
  Webmaster verification or IndexNow?
- Duplicates an AI crawler could pick up instead of the real site (`evidence/LIVE.md`,
  other hosts).
- Freshness signals: dates on pages, `lastmod`, year in titles.

Deliver
- A readiness scorecard per template with evidence.
- A short, honest list of what is worth doing, ordered by confidence that it helps, and a
  list of fashionable things that are not worth doing, with the reason.

## Your paths

- Report: `docs/enterprise-audit/agents/11-ai-readiness.md`
- Data: `docs/enterprise-audit/agents/11-ai-readiness.json` (agent id `11`, issue ids `A11-01`, `A11-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/11`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/11-ai-readiness.json`
