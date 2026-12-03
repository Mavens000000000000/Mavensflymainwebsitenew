#!/usr/bin/env python3
"""Build the owner's phone-readable audit report page from the same sources as
the Markdown report: register/masters.json (written by build_report.py),
register/agents.json and the Chief Auditor's hand-written content in
report_content.py.

Writes docs/enterprise-audit/audit-report.html and audit-data.json (the list of
findings, fetched by the page).

Usage: python3 tool/enterprise_audit/build_report_page.py
"""
import html
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BASE = os.path.abspath(os.path.join(HERE, "..", "..", "docs", "enterprise-audit"))
REG = os.environ.get("MF_AUDIT_REG") or os.path.join(BASE, "register")
OUT_DIR = os.environ.get("MF_AUDIT_OUT") or BASE
sys.path.insert(0, HERE)
import report_content as C  # noqa: E402

data = json.load(open(os.path.join(REG, "masters.json"), encoding="utf-8"))
agents = json.load(open(os.path.join(REG, "agents.json"), encoding="utf-8"))
COUNTS = data["counts"]
MID_OF = {x["id"]: m["mid"] for m in data["masters"] for x in m["members"]}
problems = []


def mids(ids):
    out = []
    for i in ids or []:
        m = MID_OF.get(i)
        if m is None:
            problems.append(f"reference {i} is not in any master finding")
        elif m not in out:
            out.append(m)
    return out


def ref_links(ids):
    return ", ".join(f'<a href="#{m.lower()}">{m}</a>' for m in mids(ids))


def fmt(text):
    """Escape, then the little markup the content uses: **bold**, `code`, [text](https://…), {{A08-01}}, {{count:x}}."""
    t = html.escape(str(text), quote=False)
    t = re.sub(r"\{\{count:([A-Za-z]+)\}\}", lambda m: str(COUNTS.get(m.group(1), "?")), t)
    t = re.sub(r"\{\{((?:A[0-9A-Z]{2}-\d{2})(?:\s*,\s*A[0-9A-Z]{2}-\d{2})*)\}\}",
               lambda m: ref_links([x.strip() for x in m.group(1).split(",")]), t)
    t = re.sub(r"\*\*([^*]+)\*\*", r"<b>\1</b>", t)
    t = re.sub(r"`([^`]+)`", r"<code>\1</code>", t)
    t = re.sub(r"\[([^\]]+)\]\((https://[^)\s]+)\)", r'<a href="\2" target="_blank" rel="noopener">\1</a>', t)
    return t


def paras(items):
    return "\n".join(f"<p>{fmt(x)}</p>" for x in items)


def ul(items, cls="plain"):
    return f'<ul class="{cls}">' + "".join(f"<li>{fmt(x)}</li>" for x in items) + "</ul>"


PILL = {"Completed": "completed", "Tested": "tested", "Deployed": "completed", "Awaiting approval": "awaiting",
        "Not started": "", "Blocked": "blocked", "In progress": "info", "Partly done": "info"}


def pill(status):
    return f'<span class="pill {PILL.get(status, "")}">{html.escape(status)}</span>'


def refs_line(ids, label="Findings"):
    links = ref_links(ids)
    return f'<span class="refs">{label}: {links}</span>' if links else ""


def kv(pairs):
    return '<dl class="kv">' + "".join(
        f'<div class="{"wide" if wide else ""}"><dt>{html.escape(k)}</dt><dd>{fmt(v)}</dd></div>' for k, v, wide in pairs if v) + "</dl>"


# ---- summary ----------------------------------------------------------------
def view_summary():
    c = COUNTS
    stats = [("", str(C.PAGES_AUDITED), "pages opened and checked"),
             ("", str(c["agents"]), "specialist reports"),
             ("", str(c["masters"]), f"findings, merged from {c['issues']} raised"),
             ("crit", str(c["Critical"]), "critical"),
             ("", str(c["High"]), "high priority"),
             ("ok", str(c["fixed"]), "fixed, waiting for your go-ahead" if c.get("awaiting") else "fixed and live")]
    h = ['<section class="view" id="v-summary">',
         f'<div class="block verdict"><h2>The verdict</h2>{paras(C.VERDICT)}</div>',
         '<div class="stats">' + "".join(f'<div class="stat {k}"><b>{n}</b><span>{html.escape(t)}</span></div>' for k, n, t in stats) + "</div>",
         '<div class="block"><h2>What matters most</h2><ol class="rank">' +
         "".join(f'<li><div class="body"><span class="t">{fmt(t["title"])}</span><span>{fmt(t["text"])}</span>{refs_line(t.get("refs"))}</div></li>' for t in C.TOP) +
         "</ol></div>",
         f'<div class="block"><h2>Already working. Keep it.</h2>{ul(C.KEEP)}</div>',
         f'<div class="block"><h2>{"Already fixed, waiting for your go-ahead" if c.get("awaiting") else "Done and live"}</h2>' +
         f'<p class="sub">{fmt(C.DONE_INTRO)}</p><div class="records">' +
         "".join(f'<div class="rec"><div class="rec-head"><h3>{fmt(d["title"])}</h3>{pill(d["status"])}</div><p>{fmt(d["text"])}</p></div>' for d in C.DONE) +
         "</div></div>",
         '<div class="block"><h2>What could not be checked</h2>' +
         f'<p class="sub">{fmt(C.LIMITS_INTRO)}</p>{ul(C.LIMITS)}</div>',
         f'<div class="block quiet"><h2>How this audit was done</h2>{paras(C.METHOD)}</div>',
         "</section>"]
    return "\n".join(h)


# ---- findings (rendered by the page from audit-data.json) ----------------------
def view_findings():
    return f'''<section class="view" id="v-findings" hidden>
<div class="block"><h2>All findings</h2>
<p class="sub">{fmt(C.FINDINGS_INTRO)}</p>
<div class="filters">
  <div class="chips" id="f-sev" role="group" aria-label="Priority"></div>
  <div class="row">
    <label><span class="sub">Area</span><select id="f-theme"><option value="all">Every area</option></select></label>
    <label><span class="sub">State</span><select id="f-state"><option value="all">Any state</option></select></label>
  </div>
  <label><span class="sub">Search the findings</span><input type="search" id="f-q" placeholder="For example: visa, WhatsApp, price, Hajj" autocomplete="off"></label>
  <div class="row"><span class="count" id="fcount" role="status" aria-live="polite"></span><button type="button" class="chip" id="f-clear" style="flex:none">Clear the filters</button></div>
</div></div>
<div class="flist" id="flist"></div>
</section>'''


# ---- roadmap -----------------------------------------------------------------------
def task_li(t):
    need = f'<span class="need">{fmt(t["need"])}</span>' if t.get("need") else ""
    return (f'<li><span class="task-top">{pill(t["status"])}<span>{fmt(t["text"])}</span></span>{need}{refs_line(t.get("refs"))}</li>')


def view_roadmap():
    h = ['<section class="view" id="v-roadmap" hidden>',
         f'<div class="block quiet"><h2>The seven-day plan</h2>{paras(C.ROADMAP_INTRO)}</div>']
    for d in C.ROADMAP:
        h.append(f'<div class="block day"><div class="day-head"><h3>Day {d["day"]} · {fmt(d["title"])}</h3>{pill(d["status"])}</div>'
                 f'<p class="sub">{fmt(d["goal"])}</p><ul class="tasks">{"".join(task_li(t) for t in d["tasks"])}</ul></div>')
    h.append(f'<div class="block quiet"><h2>The next 30 days</h2>{paras(C.ROADMAP30_INTRO)}</div>')
    for w in C.ROADMAP30:
        h.append(f'<div class="block day"><div class="day-head"><h3>{fmt(w["title"])}</h3></div><p class="sub">{fmt(w["goal"])}</p>'
                 f'<ul class="tasks">{"".join(task_li(t) for t in w["tasks"])}</ul></div>')
    h.append("</section>")
    return "\n".join(h)


# ---- search plan ---------------------------------------------------------------------
def view_search():
    h = ['<section class="view" id="v-search" hidden>',
         f'<div class="block"><h2>Search plan</h2>{paras(C.SEARCH_INTRO)}</div>',
         '<div class="block quiet"><h2>Your priority searches</h2><p class="sub">' + fmt(C.KEYWORDS_INTRO) + '</p></div>',
         '<div class="records">']
    for k in C.KEYWORDS:
        h.append(f'<div class="rec"><div class="rec-head"><h3>{fmt(k["topic"])}</h3><span class="pill info">{html.escape(k["intent"])}</span></div>' +
                 kv([("Page that should win it", k["page"], False), ("Where you stand today", k["standing"], False),
                     ("Who fills the results now", k.get("rivals", ""), True), ("What to do", k["do"], True),
                     ("Why it is worth it", k["value"], True)]) + refs_line(k.get("refs")) + "</div>")
    h.append("</div>")
    for sec in C.SEARCH_SECTIONS:
        h.append(f'<div class="block"><h2>{fmt(sec["title"])}</h2>{paras(sec.get("text", []))}{ul(sec["items"]) if sec.get("items") else ""}{refs_line(sec.get("refs"))}</div>')
    h.append("</section>")
    return "\n".join(h)


# ---- status (the final report's 21 items) ------------------------------------------------
def table(t):
    head = "".join(f'<th class="{"num" if i in t.get("num", []) else ""}">{html.escape(x)}</th>' for i, x in enumerate(t["head"]))
    rows = "".join("<tr>" + "".join(f'<td class="{"num" if i in t.get("num", []) else ""}">{fmt(x)}</td>' for i, x in enumerate(r)) + "</tr>" for r in t["rows"])
    cap = f'<p class="sub">{fmt(t["caption"])}</p>' if t.get("caption") else ""
    return f'<div class="scroll"><table class="t"><thead><tr>{head}</tr></thead><tbody>{rows}</tbody></table></div>{cap}'


def view_status():
    h = ['<section class="view" id="v-status" hidden>',
         f'<div class="block quiet"><h2>Where everything stands</h2>{paras(C.STATUS_INTRO)}</div>', '<div class="block">']
    for s in C.STATUS:
        body = paras(s.get("text", [])) + (ul(s["items"]) if s.get("items") else "") + "".join(table(t) for t in s.get("tables", [])) + refs_line(s.get("refs"))
        h.append(f'<div class="srow"><span class="no">{s["n"]}</span><span class="st"><b>{fmt(s["title"])}</b>{pill(s["status"])}</span><div class="dt">{body}</div></div>')
    h.append("</div>")
    h.append('<div class="block"><h2>Task by task</h2><ul class="tasks">' +
             "".join(f'<li><span class="task-top">{pill(t["status"])}<span>{fmt(t["text"])}</span></span></li>' for t in C.TASKS) + "</ul></div>")
    h.append("</section>")
    return "\n".join(h)


# ---- decisions --------------------------------------------------------------------------------
def view_decisions():
    h = ['<section class="view" id="v-decisions" hidden>',
         f'<div class="block"><h2>Waiting for your approval</h2>{paras(C.APPROVALS_INTRO)}{ul(C.APPROVALS)}</div>',
         '<div class="block quiet"><h2>Decisions only you can make</h2><p class="sub">' + fmt(C.DECISIONS_INTRO) + "</p></div>", '<div class="records">']
    for n, d in enumerate(C.DECISIONS, 1):
        h.append(f'<div class="rec"><div class="rec-head"><h3>{n}. {fmt(d["title"])}</h3></div><p>{fmt(d["text"])}</p>{refs_line(d.get("refs"))}</div>')
    h.append("</div>")
    h.append('<div class="block quiet"><h2>Accounts and access</h2><p class="sub">' + fmt(C.ACCESS_INTRO) + "</p></div>")
    h.append('<div class="records">')
    for a in C.ACCESS:
        h.append(f'<div class="rec"><div class="rec-head"><h3>{fmt(a["name"])}</h3>{pill(a["status"])}</div>' +
                 kv([("What I found", a["found"], True), ("Why it matters", a["why"], False), ("What you gain", a["benefit"], False),
                     ("Access I need", a["access"], False), ("Your approval", a["approval"], False)]) + "</div>")
    h.append("</div>")
    h.append('<div class="block quiet"><h2>Every question the specialists raised</h2><p class="sub">Grouped by specialist. Many repeat the decisions above from another angle.</p></div>')
    for a in agents:
        if not a["owner_questions"]:
            continue
        h.append(f'<details class="sp"><summary><h3>{html.escape(a["name"])}</h3><span class="sp-n">{len(a["owner_questions"])} questions</span></summary>'
                 f'<div class="sp-body">{ul(a["owner_questions"])}</div></details>')
    h.append("</section>")
    return "\n".join(h)


# ---- specialists ---------------------------------------------------------------------------------
def view_specialists():
    h = ['<section class="view" id="v-specialists" hidden>',
         f'<div class="block quiet"><h2>What each specialist found</h2>{paras(C.SPECIALISTS_INTRO)}</div>']
    for a in agents:
        t = a["tally"]
        if a.get("verified_by_skeptic"):
            chk = (f'Re-checked by an independent skeptic: {t["confirmed"]} confirmed, {t["corrected"]} corrected, {t["reclassified"]} relabelled, '
                   f'{t["refuted"]} thrown out, {t["added"]} added.')
        else:
            chk = "Not yet re-checked by an independent skeptic."
        strengths = "".join(f"<li>{fmt(s['what'])}</li>" for s in a["strengths"][:8])
        missing = "".join(f"<li>{fmt(x)}</li>" for x in a["not_covered"][:6])
        over = f'<p><b>The skeptic on this report:</b> {fmt(a["skeptic_overall"])}</p>' if a.get("skeptic_overall") else ""
        h.append(f'<details class="sp"><summary><h3>Agent {html.escape(a["agent"])} · {html.escape(a["name"])}</h3>'
                 f'<span class="sp-n">{a["issues_reported"]} issues raised · {html.escape(chk)}</span></summary><div class="sp-body">'
                 f'<p>{fmt(a["summary"])}</p>{over}'
                 + (f'<h4>Working well, keep it</h4><ul class="plain">{strengths}</ul>' if strengths else "")
                 + (f'<h4>Could not check</h4><ul class="plain">{missing}</ul>' if missing else "")
                 + f'<p class="sub">Full report in the repository: <code>docs/enterprise-audit/agents/{html.escape(a["slug"])}.md</code></p></div></details>')
    h.append("</section>")
    return "\n".join(h)


TABS = [("summary", "Summary", None), ("findings", "Findings", COUNTS["masters"]), ("roadmap", "Roadmap", None), ("search", "Search plan", None),
        ("status", "Status", None), ("decisions", "Your decisions", None), ("specialists", "Specialists", COUNTS["agents"])]
nav = "".join(f'<a class="view-tab" data-view="{k}" href="#{k}">{html.escape(label)}{f" <span class=n>{n}</span>" if n is not None else ""}</a>' for k, label, n in TABS)
body = "\n".join([view_summary(), view_findings(), view_roadmap(), view_search(), view_status(), view_decisions(), view_specialists()])
CSS = open(os.path.join(HERE, "report_page.css"), encoding="utf-8").read()
JS = open(os.path.join(HERE, "report_page.js"), encoding="utf-8").read()
page = "\n".join([
    "<title>MavensFLY Audit Report</title>",
    '<meta name="claude:viewport-fit-sides" content="cover">',
    '<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Montserrat:wght@700;800&family=Nunito:wght@400;600;700;800&display=swap">',
    "<style>", CSS, "</style>",
    '<div class="wrap">',
    f'<header class="top"><p class="eyebrow">MavensFLY Travel &amp; Tours · {html.escape(C.DATE)}</p><h1>Audit report</h1><p class="intro">{fmt(C.INTRO)}</p></header>',
    f'<nav class="views" aria-label="Sections of this report"><div class="views-in">{nav}</div></nav>',
    "<main>", body, "</main>", "</div>",
    "<script>", JS, "</script>", ""])
if "TODO_" in page and not os.environ.get("MF_ALLOW_TODO"):
    problems.append("an unfinished TODO_ marker is still in the content")
if problems:
    for p in sorted(set(problems)):
        print("CONTENT", p)
    print(f"{len(set(problems))} content problems; page not written")
    sys.exit(1)
open(os.path.join(OUT_DIR, "audit-report.html"), "w", encoding="utf-8").write(page)
json.dump({"masters": data["masters"]}, open(os.path.join(OUT_DIR, "audit-data.json"), "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
print(f"written audit-report.html ({len(page)} bytes) and audit-data.json ({os.path.getsize(os.path.join(OUT_DIR, 'audit-data.json'))} bytes)")
