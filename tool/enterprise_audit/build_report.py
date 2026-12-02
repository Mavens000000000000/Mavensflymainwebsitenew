#!/usr/bin/env python3
"""Chief Auditor, step 3: render the one consolidated audit report from the
register (step 1, merge_register.py) and the cluster map (step 2, the Chief
Auditor's decisions in register/clusters.json).

clusters.json is a list of master findings:
  {"mid": "M-001", "theme": "Security", "title": "...", "primary": "A17-01",
   "members": ["A17-01", "A07-09"], "severity": "High", "status": "verified",
   "approval": "none", "note": "Chief Auditor's ruling", "fix_status": "…"}
Every accepted issue must belong to exactly one master finding or be listed in
register/dropped.json with the reason.

Usage: python3 tool/enterprise_audit/build_report.py
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BASE = os.path.abspath(os.path.join(HERE, "..", "..", "docs", "enterprise-audit"))
REG = os.path.join(BASE, "register")
SEV = ["Critical", "High", "Medium", "Low", "Enhancement"]
STATUS_LABEL = {"verified": "Verified problem", "recommendation": "Recommendation", "opportunity": "Opportunity",
                "needs-owner-data": "Needs information from the owner"}
APPROVAL_LABEL = {"none": "No approval needed to prepare it (safe technical fix); merging to the live site still needs your say-so",
                  "owner-visual": "Yes: visible change, screenshots must be approved first",
                  "owner-content": "Yes: wording, prices, claims or new pages",
                  "owner-account": "Yes: needs your Google, Cloudflare, Coolify, Firebase or other account",
                  "owner-decision": "Yes: a business decision"}
EFFORT_LABEL = {"S": "Small (under 2 hours)", "M": "Medium (half a day to a day)", "L": "Large (2 to 5 days)", "XL": "Very large (over a week)"}


def load(name, default=None):
    p = os.path.join(REG, name)
    return json.load(open(p, encoding="utf-8")) if os.path.isfile(p) else default


def main():
    raw = load("raw.json")
    agents = load("agents.json")
    rejected = load("rejected.json", [])
    clusters = load("clusters.json")
    dropped = load("dropped.json", [])
    front = open(os.path.join(REG, "front-matter.md"), encoding="utf-8").read() if os.path.isfile(os.path.join(REG, "front-matter.md")) else ""
    back = open(os.path.join(REG, "back-matter.md"), encoding="utf-8").read() if os.path.isfile(os.path.join(REG, "back-matter.md")) else ""
    by_id = {i["id"]: i for i in raw}

    # ---- integrity: every accepted issue is accounted for exactly once --------
    seen = {}
    problems = []
    for c in clusters:
        if c["primary"] not in c["members"]:
            problems.append(f"{c['mid']}: primary {c['primary']} is not among its members")
        for m in c["members"]:
            if m not in by_id:
                problems.append(f"{c['mid']}: unknown issue id {m}")
            if m in seen:
                problems.append(f"{m} is in both {seen[m]} and {c['mid']}")
            seen[m] = c["mid"]
        if c["severity"] not in SEV:
            problems.append(f"{c['mid']}: bad severity {c['severity']}")
    for d in dropped:
        if d["id"] in seen:
            problems.append(f"{d['id']} is both clustered and dropped")
        seen[d["id"]] = "dropped"
    for i in raw:
        if i["id"] not in seen:
            problems.append(f"{i['id']} ({i['title'][:60]}) is neither in a master finding nor dropped")
    if problems:
        for p in problems[:60]:
            print("INTEGRITY", p)
        print(f"{len(problems)} integrity problems; report not written")
        sys.exit(1)

    clusters.sort(key=lambda c: (SEV.index(c["severity"]), c["mid"]))
    L = []
    add = L.append
    add("# MavensFLY Travel & Tours — consolidated audit report\n")
    add("One report for the whole platform. Every finding below was raised by a named specialist from evidence in the "
        "project, re-checked by an independent skeptic, then merged, ruled on and prioritised by the Chief Auditor.\n")
    if front:
        add(front.rstrip() + "\n")

    # ---- counts -----------------------------------------------------------------
    add("## Findings at a glance\n")
    add("| Priority | Master findings | Verified problems | Recommendations | Opportunities | Need owner information |")
    add("|---|---|---|---|---|---|")
    for s in SEV:
        cs = [c for c in clusters if c["severity"] == s]
        add(f"| {s} | {len(cs)} | {sum(1 for c in cs if c['status'] == 'verified')} | {sum(1 for c in cs if c['status'] == 'recommendation')} | "
            f"{sum(1 for c in cs if c['status'] == 'opportunity')} | {sum(1 for c in cs if c['status'] == 'needs-owner-data')} |")
    add(f"| **Total** | **{len(clusters)}** | {sum(1 for c in clusters if c['status'] == 'verified')} | {sum(1 for c in clusters if c['status'] == 'recommendation')} | "
        f"{sum(1 for c in clusters if c['status'] == 'opportunity')} | {sum(1 for c in clusters if c['status'] == 'needs-owner-data')} |")
    add("")
    add(f"The {len(agents)} specialists reported {sum(a['issues_reported'] for a in agents)} issues. Skeptics refuted {len(rejected)}, "
        f"corrected {sum(a['tally']['corrected'] for a in agents)}, relabelled {sum(a['tally']['reclassified'] for a in agents)} and added "
        f"{sum(a['tally']['added'] for a in agents)} the specialists had missed. The Chief Auditor merged the {len(raw)} that survived into "
        f"{len(clusters)} master findings and set aside {len(dropped)} (listed at the end with the reason).\n")

    # ---- index --------------------------------------------------------------------
    add("## Index of master findings\n")
    add("| ID | Priority | Kind | Finding | Area | Effort | Your approval | State |")
    add("|---|---|---|---|---|---|---|---|")
    for c in clusters:
        p = by_id[c["primary"]]
        add(f"| {c['mid']} | {c['severity']} | {STATUS_LABEL[c['status']].split(' ')[0]} | {c['title']} | {c['theme']} | {p['effort']} | "
            f"{'no' if c['approval'] == 'none' else 'yes'} | {c.get('fix_status', 'Not started')} |")
    add("")

    # ---- full findings ----------------------------------------------------------------
    for s in SEV:
        cs = [c for c in clusters if c["severity"] == s]
        if not cs:
            continue
        add(f"## {s} priority ({len(cs)})\n")
        for c in cs:
            p = by_id[c["primary"]]
            members = [by_id[m] for m in c["members"]]
            names = []
            for m in members:
                n = f"{m['agent_name']} (Agent {m['agent']})"
                if n not in names:
                    names.append(n)
            add(f"### {c['mid']} — {c['title']}\n")
            add(f"- **1. Issue:** {c['title']}")
            add(f"- **2. Affected page or component:** {p['affected']}")
            add(f"- **3. Responsible specialist:** {'; '.join(names)}")
            add(f"- **4. Actual evidence:** {p['evidence']}")
            for q in (p.get("quotes") or [])[:2]:
                add(f"  - `{q['root']}:{q['file']}:{q['line']}` — \"{q['text'][:220]}\"")
            add(f"- **5. Current condition:** {p['current']}")
            add(f"- **6. Why it is a problem:** {p['why']}")
            add(f"- **7. Recommended solution:** {p['solution']}")
            add(f"- **8. Priority:** {c['severity']} — {STATUS_LABEL[c['status']]}")
            add(f"- **9. Expected business benefit:** {p['business_benefit']}")
            add(f"- **10. Expected technical or SEO benefit:** {p['technical_benefit']}")
            add(f"- **11. Estimated effort:** {EFFORT_LABEL.get(p['effort'], p['effort'])}; fix lives in: {p['fix_repo']}")
            add(f"- **12. Approval required:** {APPROVAL_LABEL[c['approval']]}")
            add(f"- **State:** {c.get('fix_status', 'Not started')}")
            if c.get("note"):
                add(f"- **Chief Auditor's ruling:** {c['note']}")
            if len(members) > 1:
                add("- **Merged from:** " + "; ".join(f"{m['id']} ({m['agent_name']}): {m['title']}" for m in members))
            else:
                add(f"- **Source:** {p['id']}; skeptic verdict: {p.get('verdict', 'n/a')}")
            add("")

    # ---- per-agent ---------------------------------------------------------------------
    add("## What each of the 20 specialists found\n")
    for a in agents:
        add(f"### Agent {a['agent']} — {a['name']}\n")
        add(a["summary"].strip() + "\n")
        t = a["tally"]
        add(f"Reported {a['issues_reported']} issues. Skeptic: {t['confirmed']} confirmed, {t['corrected']} corrected, {t['reclassified']} relabelled, "
            f"{t['refuted']} refuted, {t['added']} added. Full report: `docs/enterprise-audit/agents/{a['slug']}.md`.\n")
        if a.get("skeptic_overall"):
            add(f"Skeptic's view of this report: {a['skeptic_overall'].strip()}\n")
        if a["strengths"]:
            add("Working well, keep it:")
            for sgt in a["strengths"][:8]:
                add(f"- {sgt['what']} ({sgt['evidence'][:200]})")
            add("")
        if a["not_covered"]:
            add("Could not check: " + "; ".join(x[:200] for x in a["not_covered"][:6]) + "\n")

    # ---- owner questions ------------------------------------------------------------------
    add("## Questions only the owner can answer\n")
    seen_q = set()
    for a in agents:
        for q in a["owner_questions"]:
            k = q.strip().lower()[:80]
            if k not in seen_q:
                seen_q.add(k)
                add(f"- ({a['name']}) {q.strip()}")
    add("")

    # ---- rejected -------------------------------------------------------------------------
    add("## Findings that were thrown out\n")
    add("The Chief Auditor does not accept every recommendation. These were raised and rejected.\n")
    add(f"### Refuted by the skeptics ({len(rejected)})\n")
    for r in rejected:
        add(f"- **{r['id']}** ({r['agent_name']}, claimed {r['claimed_severity']}): {r['title']} — rejected because: {r['why_rejected'][:400]}")
    add(f"\n### Set aside by the Chief Auditor ({len(dropped)})\n")
    for d in dropped:
        i = by_id.get(d["id"], {})
        add(f"- **{d['id']}** ({i.get('agent_name', '')}): {i.get('title', '')} — {d['reason']}")
    add("")
    if back:
        add(back.rstrip() + "\n")
    out = os.path.join(BASE, "AUDIT-REPORT.md")
    open(out, "w", encoding="utf-8").write("\n".join(L) + "\n")
    print(f"written {out}: {len(clusters)} master findings from {len(raw)} issues, {len(L)} lines")


if __name__ == "__main__":
    main()
