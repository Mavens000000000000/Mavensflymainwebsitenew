#!/usr/bin/env python3
"""Chief Auditor, step 2b: write the hand-written sections of the Markdown
report from report_content.py (the same source the phone-readable page uses).

Writes register/front-matter.md, back-matter.md, roadmap.src.md and
status.src.md. References such as {{A08-01}} and {{count:masters}} are left in
place; build_report.py resolves them against the cluster map.

Usage: python3 tool/enterprise_audit/render_content.py
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REG = os.environ.get("MF_AUDIT_REG") or os.path.abspath(os.path.join(HERE, "..", "..", "docs", "enterprise-audit", "register"))
sys.path.insert(0, HERE)
import report_content as C  # noqa: E402

# the same rule as build_report.py's {{count:awaiting}}, so the Markdown heading matches the phone page's
_AWAITING = sum(1 for c in C._CLUSTERS if "awaiting" in (c.get("fix_status") or "Not started").lower()
                or "goes live when" in (c.get("fix_status") or "Not started").lower())


def refs(ids, label="Findings"):
    return f" ({label}: {{{{{', '.join(ids)}}}}})" if ids else ""


def cell(s):
    return str(s).replace("|", "/").replace("\n", " ")


def table(t):
    out = ["| " + " | ".join(t["head"]) + " |", "|" + "---|" * len(t["head"])]
    out += ["| " + " | ".join(cell(x) for x in r) + " |" for r in t["rows"]]
    if t.get("caption"):
        out += ["", t["caption"]]
    return out


def tasks(ts):
    out = ["| Status | Task | Waiting for | Findings |", "|---|---|---|---|"]
    for t in ts:
        out.append(f"| {t['status']} | {cell(t['text'])} | {cell(t.get('need', ''))} | {('{{' + ', '.join(t['refs']) + '}}') if t.get('refs') else ''} |")
    return out


def write(name, lines):
    open(os.path.join(REG, name), "w", encoding="utf-8").write("\n".join(lines).rstrip() + "\n")


# ---- front matter ---------------------------------------------------------------
L = ["## Read this first", ""]
for p in C.VERDICT:
    L += [p, ""]
L += ["## What matters most", ""]
for n, t in enumerate(C.TOP, 1):
    L.append(f"{n}. **{t['title']}.** {t['text']}{refs(t.get('refs'))}")
L += ["", "## Already working: keep it", ""] + [f"- {x}" for x in C.KEEP]
L += ["", "## Already repaired, waiting for your go-ahead" if _AWAITING else "## Done and live", "", C.DONE_INTRO, ""]
L += [f"- **{d['title']}** ({d['status']}). {d['text']}" for d in C.DONE]
L += ["", "## What could not be checked", "", C.LIMITS_INTRO, ""] + [f"- {x}" for x in C.LIMITS]
L += ["", "## How this audit was done", ""]
for p in C.METHOD:
    L += [p, ""]
write("front-matter.md", L)

# ---- back matter ------------------------------------------------------------------
L = ["## Search plan", ""]
for p in C.SEARCH_INTRO:
    L += [p, ""]
L += ["### Your priority searches", "", C.KEYWORDS_INTRO, "",
      "| Topic | Intent | Page that should win it | Where you stand today | Who fills the results now | What to do | Why it is worth it | Findings |",
      "|---|---|---|---|---|---|---|---|"]
for k in C.KEYWORDS:
    L.append("| " + " | ".join(cell(x) for x in [k["topic"], k["intent"], k["page"], k["standing"], k.get("rivals", ""), k["do"], k["value"],
                                                ("{{" + ", ".join(k["refs"]) + "}}") if k.get("refs") else ""]) + " |")
L.append("")
for sec in C.SEARCH_SECTIONS:
    L += [f"### {sec['title']}", ""]
    for p in sec.get("text", []):
        L += [p, ""]
    L += [f"- {x}" for x in sec.get("items", [])]
    if sec.get("refs"):
        L += ["", "Findings: {{" + ", ".join(sec["refs"]) + "}}"]
    L.append("")
L += ["## Accounts and access", "", C.ACCESS_INTRO, "",
      "| Account | Status | What I found | Why it matters | What you gain | Access I need | Your approval |", "|---|---|---|---|---|---|---|"]
for a in C.ACCESS:
    L.append("| " + " | ".join(cell(x) for x in [a["name"], a["status"], a["found"], a["why"], a["benefit"], a["access"], a["approval"]]) + " |")
L += ["", "## Decisions only the owner can make", "", C.DECISIONS_INTRO, ""]
for n, d in enumerate(C.DECISIONS, 1):
    L.append(f"{n}. **{d['title']}** {d['text']}{refs(d.get('refs'))}")
L += ["", "## Waiting for approval", ""] + C.APPROVALS_INTRO + [""] + [f"- {x}" for x in C.APPROVALS]
write("back-matter.md", L)

# ---- roadmap -------------------------------------------------------------------------
L = ["# MavensFLY Travel & Tours — implementation roadmap", "", f"{C.DATE}. One roadmap for the whole programme. Finding numbers refer to `AUDIT-REPORT.md`.", ""]
L += ["## The seven-day plan", ""]
for p in C.ROADMAP_INTRO:
    L += [p, ""]
for d in C.ROADMAP:
    L += [f"### Day {d['day']} — {d['title']} ({d['status']})", "", d["goal"], ""] + tasks(d["tasks"]) + [""]
L += ["## The next 30 days", ""] + C.ROADMAP30_INTRO + [""]
for w in C.ROADMAP30:
    L += [f"### {w['title']}", "", w["goal"], ""] + tasks(w["tasks"]) + [""]
write("roadmap.src.md", L)

# ---- status ---------------------------------------------------------------------------
L = ["# MavensFLY Travel & Tours — status report", "", f"{C.DATE}.", ""]
for p in C.STATUS_INTRO:
    L += [p, ""]
for s in C.STATUS:
    L += [f"## {s['n']}. {s['title']} — {s['status']}", ""]
    for p in s.get("text", []):
        L += [p, ""]
    L += [f"- {x}" for x in s.get("items", [])]
    if s.get("items"):
        L.append("")
    for t in s.get("tables", []):
        L += table(t) + [""]
    if s.get("refs"):
        L += ["Findings: {{" + ", ".join(s["refs"]) + "}}", ""]
L += ["## Task by task", "", "| Status | Task |", "|---|---|"] + [f"| {t['status']} | {cell(t['text'])} |" for t in C.TASKS]
write("status.src.md", L)
print("written front-matter.md, back-matter.md, roadmap.src.md, status.src.md")
