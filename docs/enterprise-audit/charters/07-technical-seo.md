# Charter — Agent 07: Technical SEO

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: can search engines crawl, understand and index every page correctly, with
one clear URL per page?

Examine (all measured in `evidence/INVENTORY.md`, `inventory.json`, `LIVE.md`, `live.json`)
- Sitemap against reality: real pages missing from `sitemap.xml`, `lastmod` accuracy
  against git history, anything in the sitemap that should not be.
- Internal linking: pages with no inbound link at all, pages reachable only through
  JavaScript or only through WhatsApp links, link depth from the home page (compute it
  from `inventory.json` anchors), the visa hub linking to WhatsApp instead of its own
  country pages.
- Canonicals, `robots` meta, `X-Robots-Tag`, the 404 page status, soft 404s.
- Redirects: chains, the protocol of the `Location` header on the six legacy routes,
  www, http, trailing slash, `/index.html`, upper-case and query-string variants.
- Duplicate hosts: the old storefront on `admin.mavensflytravel.com`, `mavensfly.web.app`
  and `mavensfly.firebaseapp.com` — status, canonical, robots, sitemap on each.
- robots.txt as served. Structured data: types per template, validity, required and
  recommended properties, consistency with visible content.
- `<head>` hygiene: the double-escaped `&amp;amp;` in social tags, `hreflang`, `lang`,
  viewport, meta keywords, title and description lengths.
- Near-duplicate page bodies and what they mean for indexing.

Deliver
- Verified technical SEO defects, each with the count of pages and example URLs.
- A crawl-map summary: how many pages at each click depth, how many unreachable.
- The exact corrected `sitemap.xml` rules, redirect rules and header rules you recommend,
  described precisely enough to implement.
- Do not claim anything about Google's index: you have no Search Console access.

## Your paths

- Report: `docs/enterprise-audit/agents/07-technical-seo.md`
- Data: `docs/enterprise-audit/agents/07-technical-seo.json` (agent id `07`, issue ids `A07-01`, `A07-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/07`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/07-technical-seo.json`
