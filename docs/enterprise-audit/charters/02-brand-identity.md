# Charter — Agent 02: Branding & Corporate Identity

Read `docs/enterprise-audit/BRIEF.md` first. It holds the rules, the evidence index and the output format.

Your question: does MavensFLY present one clear, trustworthy identity everywhere?

Examine
- The name. Count every spelling used across all pages, titles, structured data,
  `manifest.json`, the logo alt text and the console repo (`grep -rhoi 'mavens *fly[a-z &]*'`).
  Which is the legal name, which is the trading name, are they used consistently?
- Logo files (`assets/logo.png`, `assets/logo-white.png`, `favicon.*`, `icons/*`,
  `og-image.png`): size, quality, where used. Open them with the Read tool.
- Colours and fonts actually rendered: `evidence/SWEEP.md` "Design language" section and
  `assets/css/site.css` custom properties, against the stated brand (navy #102748, blue
  #004577, ice blue #0E7BDA; Montserrat + Nunito).
- Tagline, tone of voice, how the company describes itself on `/about`, `/contact`, the
  home page, the footer and in structured data.
- Trust marks and claims: "Government Registered" and any licence, membership, award or
  year stated. For each: where it appears, how often, and whether the site gives anything
  a customer could check (a number, a certificate, a link). Do not judge whether the claim
  is true; say what a sceptical customer can and cannot verify.
- Contact identity: phone, WhatsApp, email address and its domain, social profile links.
- How the brand appears in public search results (web search for the brand name). Report
  only what you actually see, with the date.

Deliver
- A consistency table: element, variants found, count, recommended single form.
- What makes the brand feel premium today and what cheapens it, with screenshot file names.
- A one-page brand rule sheet the owner could approve: name usage, logo usage, colour
  roles, type, voice, the trust line.
- Any change to a claim or to visible branding is `owner-content` or `owner-visual`.

## Your paths

- Report: `docs/enterprise-audit/agents/02-brand-identity.md`
- Data: `docs/enterprise-audit/agents/02-brand-identity.json` (agent id `02`, issue ids `A02-01`, `A02-02`, …)
- Screenshots to read: `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/shots`
- Your scratch folder (scripts, your own screenshots, notes): `/tmp/claude-0/-home-user-Mavensflymainwebsitenew/71c4fa58-ff2e-5b17-9922-d5d0c9dc38d7/scratchpad/agents/02`
- Checker: `python3 tool/enterprise_audit/validate_issues.py docs/enterprise-audit/agents/02-brand-identity.json`
