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

Hand-written sections (register/front-matter.md, back-matter.md, roadmap.src.md,
status.src.md) may refer to a specialist issue as {{A08-01}} (or a list,
{{A08-01, A07-03}}); it is printed as the master finding that issue was merged
into, so the prose never points at a stale number. {{count:masters}},
{{count:issues}}, {{count:agents}}, {{count:rechecked}}, {{count:refuted}},
{{count:Critical}} ... {{count:Enhancement}}, {{count:verified}},
{{count:fixed}} and {{count:awaiting}} print live counts.

Writes AUDIT-REPORT.md, and ROADMAP.md / STATUS.md when their sources exist,
plus register/masters.json (the resolved master list, for the summary page).

Usage: python3 tool/enterprise_audit/build_report.py
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BASE = os.path.abspath(os.path.join(HERE, "..", "..", "docs", "enterprise-audit"))
REG = os.environ.get("MF_AUDIT_REG") or os.path.join(BASE, "register")   # override only for dry runs
OUT_DIR = os.environ.get("MF_AUDIT_OUT") or BASE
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
    def src(name):
        q = os.path.join(REG, name)
        return open(q, encoding="utf-8").read() if os.path.isfile(q) else ""
    front, back, roadmap, status = src("front-matter.md"), src("back-matter.md"), src("roadmap.src.md"), src("status.src.md")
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
    # ---- references and live counts in the hand-written sections ----------------
    def state_of(c):
        return c.get("fix_status") or "Not started"
    counts = {"masters": len(clusters), "issues": len(raw), "agents": len(agents),
              "rechecked": sum(1 for a in agents if a.get("verified_by_skeptic")), "refuted": len(rejected),
              "reported": sum(a["issues_reported"] for a in agents), "dropped": len(dropped),
              "verified": sum(1 for c in clusters if c.get("status") == "verified"),
              "fixed": sum(1 for c in clusters if state_of(c).lower().startswith("fixed")),
              "awaiting": sum(1 for c in clusters if "awaiting" in state_of(c).lower() or "goes live when" in state_of(c).lower()),
              "notstarted": sum(1 for c in clusters if state_of(c) == "Not started")}
    for sv in SEV:
        counts[sv] = sum(1 for c in clusters if c.get("severity") == sv)

    def resolve(text, where):
        def ref(m):
            out = []
            for i in [x.strip() for x in m.group(1).split(",")]:
                mid = seen.get(i)
                if mid is None or mid == "dropped":
                    problems.append(f"{where}: reference {i} points at an issue that is {'set aside' if mid else 'unknown'}")
                elif mid not in out:
                    out.append(mid)
            return ", ".join(out)
        def cnt(m):
            if m.group(1) not in counts:
                problems.append(f"{where}: unknown count {m.group(1)}")
                return "?"
            return str(counts[m.group(1)])
        text = re.sub(r"\{\{((?:A[0-9A-Z]{2}-\d{2})(?:\s*,\s*A[0-9A-Z]{2}-\d{2})*)\}\}", ref, text)
        return re.sub(r"\{\{count:([A-Za-z]+)\}\}", cnt, text)
    front, back = resolve(front, "front-matter.md"), resolve(back, "back-matter.md")
    roadmap, status = resolve(roadmap, "roadmap.src.md"), resolve(status, "status.src.md")

    if "TODO_" in (front + back + roadmap + status) and not os.environ.get("MF_ALLOW_TODO"):
        problems.append("an unfinished TODO_ marker is still in the hand-written sections")
    if problems:
        for p in problems[:60]:
            print("INTEGRITY", p)
        print(f"{len(problems)} integrity problems; report not written")
        sys.exit(1)

    clusters.sort(key=lambda c: (SEV.index(c["severity"]), c["mid"]))
    VERDICT_WORD = {"confirmed": "confirmed", "corrected": "confirmed with corrections", "reclassified": "confirmed, relabelled",
                    "added by skeptic": "added by the skeptic", "unverified": "not yet re-checked"}

    def recheck(members):
        tally = {}
        for m in members:
            w = VERDICT_WORD.get(m.get("verdict", "unverified"), m.get("verdict", "unverified"))
            tally[w] = tally.get(w, 0) + 1
        return "; ".join(f"{n} {w}" for w, n in sorted(tally.items(), key=lambda kv: -kv[1])) + f" (of {len(members)} specialist finding{'s' if len(members) != 1 else ''} merged here)"
    L = []
    add = L.append
    add("# MavensFLY Travel & Tours — consolidated audit report\n")
    if counts["rechecked"] == counts["agents"]:
        add("One report for the whole platform. Every finding below was raised by a named specialist from evidence in the "
            "project, re-checked by an independent skeptic, then merged, ruled on and prioritised by the Chief Auditor.\n")
    else:
        add("One report for the whole platform. Every finding below was raised by a named specialist from evidence in the "
            f"project, then merged, ruled on and prioritised by the Chief Auditor. {counts['rechecked']} of the {counts['agents']} specialist "
            "reports have also been re-checked line by line by an independent skeptic; each finding says whether it has been.\n")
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
            add(f"- **Independent re-check:** {recheck(members)}")
            if c.get("note"):
                add(f"- **Chief Auditor's ruling:** {c['note']}")
            if len(members) > 1:
                add("- **Merged from:** " + "; ".join(f"{m['id']} ({m['agent_name']}): {m['title']}" for m in members))
            else:
                add(f"- **Source:** {p['id']}")
            add("")

    # ---- per-agent ---------------------------------------------------------------------
    add("## What each of the 20 specialists found\n")
    for a in agents:
        add(f"### Agent {a['agent']} — {a['name']}\n")
        add(a["summary"].strip() + "\n")
        t = a["tally"]
        if a.get("verified_by_skeptic"):
            add(f"Reported {a['issues_reported']} issues. Skeptic: {t['confirmed']} confirmed, {t['corrected']} corrected, {t['reclassified']} relabelled, "
                f"{t['refuted']} refuted, {t['added']} added. Full report: `docs/enterprise-audit/agents/{a['slug']}.md`.\n")
        else:
            add(f"Reported {a['issues_reported']} issues. Not yet re-checked by a skeptic. Full report: `docs/enterprise-audit/agents/{a['slug']}.md`.\n")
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
    out = os.path.join(OUT_DIR, "AUDIT-REPORT.md")
    open(out, "w", encoding="utf-8").write("\n".join(L) + "\n")
    for text, name in ((roadmap, "ROADMAP.md"), (status, "STATUS.md")):
        if text.strip():
            open(os.path.join(OUT_DIR, name), "w", encoding="utf-8").write(text.rstrip() + "\n")
    # the resolved master list, for the summary page
    masters = []
    for c in clusters:
        p = by_id[c["primary"]]
        members = [by_id[m] for m in c["members"]]
        names = []
        for m in members:
            if m["agent_name"] not in names:
                names.append(m["agent_name"])
        masters.append({"mid": c["mid"], "theme": c["theme"], "title": c["title"], "severity": c["severity"], "status": c["status"],
                        "approval": c["approval"], "state": state_of(c), "note": c.get("note", ""), "effort": p["effort"],
                        "repo": p["fix_repo"], "affected": p["affected"], "evidence": p["evidence"], "current": p["current"],
                        "why": p["why"], "solution": p["solution"], "business": p["business_benefit"], "technical": p["technical_benefit"],
                        "quotes": [{"where": f"{q['root']}:{q['file']}:{q['line']}", "text": q["text"][:220]} for q in (p.get("quotes") or [])[:2]],
                        "specialists": names, "recheck": recheck(members),
                        "members": [{"id": m["id"], "by": m["agent_name"], "title": m["title"]} for m in members]})
    json.dump({"counts": counts, "masters": masters}, open(os.path.join(REG, "masters.json"), "w", encoding="utf-8"), indent=1, ensure_ascii=False)
    print(f"written {out}: {len(clusters)} master findings from {len(raw)} issues, {len(L)} lines")


if __name__ == "__main__":
    main()
