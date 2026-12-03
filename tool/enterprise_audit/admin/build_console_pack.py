#!/usr/bin/env python3
"""Build the owner's approval page for the staff console redesign (Phase 0: audit and plan).

Reads, all under docs/admin-redesign/:
  console-pack.json            the page's own words: intro, how it was made, which decisions to ask
  audit/INDEX.json             counts (screens, problems by severity, flags)
  audit/BF-business-flags.json the owner decisions (questions with options)
  AUDIT.md, PLAN.md            the full documents (each also published as its own page)
  PLAN-owner-summary.md        the plan in plain words for the main page
Writes docs/admin-redesign/approval/: console-pack.html (the page), audit.html, plan.html,
and files.json (supporting files for publishing).

Usage: python3 build_console_pack.py
"""
import html
import json
import os
import re

import markdown

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
D = os.path.join(ROOT, "docs", "admin-redesign")
OUT = os.path.join(D, "approval")
DESIGN = os.path.join(ROOT, "tool", "enterprise_audit", "design")


def load(p, default=None):
    p = os.path.join(D, p)
    if not os.path.isfile(p):
        return default
    with open(p, encoding="utf-8") as f:
        return json.load(f) if p.endswith(".json") else f.read()


def md(text):
    return markdown.markdown(text or "", extensions=["tables", "fenced_code", "sane_lists"])


def esc(s):
    return html.escape(str(s or ""))


CFG = load("console-pack.json", {})
INDEX = load("audit/INDEX.json", {"counts": {}})
C = INDEX.get("counts", {})
BF = (load("audit/BF-business-flags.json", {}) or {}).get("flags", [])
AUDIT = load("AUDIT.md", "")
PLAN = load("PLAN.md", "")
SUMMARY = load("PLAN-owner-summary.md", "")
CSS = (open(os.path.join(DESIGN, "approval_pack.css"), encoding="utf-8").read()
       + open(os.path.join(DESIGN, "round2_pack.css"), encoding="utf-8").read()
       + ".doc h1{font:800 24px/1.2 Montserrat,system-ui}.doc h2{margin-top:28px}.doc table{border-collapse:collapse;width:100%;font-size:13px}"
       ".doc th,.doc td{border:1px solid var(--line,#d6deea);padding:6px 8px;vertical-align:top;text-align:left}.doc code{font-size:12px;word-break:break-word}"
       ".doc pre{overflow:auto;background:#f2f6fc;padding:10px;border-radius:10px}.doc .scroll{overflow-x:auto}")
JS = open(os.path.join(DESIGN, "round2_pack.js"), encoding="utf-8").read()


def section_one(md_text):
    """The first numbered section of AUDIT.md (the one-page summary for the owner)."""
    parts = re.split(r"(?m)^## ", md_text)
    for p in parts[1:]:
        if re.match(r"(1[.\s]|In one page|Summary)", p):
            return "## " + p
    return parts[1] if len(parts) > 1 else md_text


def doc_page(title, body_md, back):
    body = md(body_md)
    body = re.sub(r"<table>", '<div class="scroll"><table>', body).replace("</table>", "</table></div>")
    return f'''<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{esc(title)}</title><link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Montserrat:wght@700;800&family=Nunito:wght@400;600;700;800&display=swap">
<style>{CSS}</style></head><body><div class="wrap doc"><p class="eyebrow"><a href="{back}">‹ Back to the approval page</a></p>{body}</div></body></html>'''


def main():
    os.makedirs(OUT, exist_ok=True)
    ask = [f for f in BF if f.get("id") in set(CFG.get("ask_flags", []))] or BF[: CFG.get("max_flags", 12)]
    ids, names, questions = ["plan"], {"plan": "The redesign plan"}, []
    sev = C.get("by_severity", {})
    chips = "".join(f"<li><b>{v}</b> {w}</li>" for v, w in (
        (C.get("screens"), "screens, panels and dialogs audited"), (sev.get("blocker"), "blockers"),
        (sev.get("major"), "major problems"), (len(BF) or C.get("business_flags"), "questions about business rules")) if v)
    flags_html = []
    for n, f in enumerate(ask, 1):
        fid = f["id"]
        ids.append(fid)
        names[fid] = f"{fid} ({f.get('title', '')})"
        opts = f.get("options") or ["Yes", "No"]
        radios = "".join(f'<label><input type="radio" name="d-{fid}" id="d-{fid}-{i}" value="{esc(o)}"> {esc(o)}</label>' for i, o in enumerate(opts))
        qid = f"q-{fid}"
        questions.append([qid, f"{fid} note"])
        flags_html.append(
            f'<article class="item" id="{fid}"><div class="item-head"><div class="heads"><span class="tag warn">Your decision</span></div>'
            f'<h3><span class="num">{esc(fid)}</span> {esc(f.get("title"))}</h3></div>'
            f'<dl class="answers"><div><dt>Today</dt><dd>{md(f.get("today"))}</dd></div>'
            f'<div><dt>Why it matters</dt><dd>{md(f.get("risk"))}</dd></div></dl>'
            f'<fieldset class="decide"><legend>{esc(f.get("question"))}</legend>{radios}</fieldset>'
            f'<label class="q" for="{qid}"><span>Anything to add (optional)</span><input type="text" id="{qid}" autocomplete="off" placeholder="Your note"></label></article>')
    more = len(BF) - len(ask)
    plan_box = ('<fieldset class="decide"><legend>Your decision on the plan</legend>' + "".join(
        f'<label><input type="radio" name="d-plan" id="d-plan-{i}" value="{esc(v)}"> {esc(l)}</label>'
        for i, (v, l) in enumerate(CFG.get("plan_options", [["approve", "Approve: start with batch 0 and batch 1"],
                                                              ["change it (I will say how)", "Change it"], ["not yet", "Not yet"]]))) + "</fieldset>")
    page = f'''<title>{esc(CFG.get("title", "Staff Console Redesign"))}</title>
<meta name="claude:viewport-fit-sides" content="cover">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Montserrat:wght@700;800&family=Nunito:wght@400;600;700;800&display=swap">
<style>
{CSS}
</style>
<div class="wrap">
<header class="top">
  <p class="eyebrow">MavensFLY Travel &amp; Tours · staff console · {esc(CFG.get("updated", ""))}</p>
  <h1>{esc(CFG.get("heading", "Staff console redesign: audit and plan"))}</h1>
  <div class="intro">{CFG.get("intro_html", "")}</div>
  <ul class="chips">{chips}</ul>
</header>
{CFG.get("how_html", "")}
<section class="block" id="found"><h2>What I found</h2>{md(section_one(AUDIT)) if AUDIT else "<p>(the consolidated audit is being written)</p>"}
<p><a href="audit.html">Read the whole audit ›</a></p></section>
<section class="block" id="plan"><h2>What I propose</h2>{md(SUMMARY) if SUMMARY else "<p>(the plan is being written)</p>"}
<p><a href="plan.html">Read the whole plan ›</a></p>{plan_box}</section>
<h2 class="part">Decisions only you can make</h2>
<p class="part-note">{CFG.get("flags_note", "")}{f" {more} more are listed in the full audit; none of them blocks the first batches." if more > 0 else ""}</p>
{chr(10).join(flags_html)}
<section class="block" id="send">
  <h2>Send me your answers</h2>
  <p>Choose an answer under each item. The text below fills in as you go. Copy it and paste it into our chat.</p>
  <label class="q" for="note"><span>Anything else you want changed (optional)</span><input type="text" id="note" autocomplete="off" placeholder="Your note"></label>
  <textarea id="decisions" rows="8" readonly aria-label="Your decisions"></textarea>
  <div class="send-row"><button type="button" id="copy" class="btn">Copy my answers</button><span id="copied" role="status" aria-live="polite"></span></div>
</section>
{CFG.get("closing_html", "")}
</div>
<script>
const IDS = {json.dumps(ids)};
const NAMES = {json.dumps(names)};
const QUESTIONS = {json.dumps(questions)};
{JS.replace("mf-round2-pack-v1", "mf-console-pack-v1").replace("My decisions on MavensFLY design round 2", "My decisions on the MavensFLY staff console redesign")}
</script>
'''
    open(os.path.join(OUT, "console-pack.html"), "w", encoding="utf-8").write(page)
    open(os.path.join(OUT, "audit.html"), "w", encoding="utf-8").write(doc_page("Console audit", AUDIT or "(not written yet)", "./"))
    open(os.path.join(OUT, "plan.html"), "w", encoding="utf-8").write(doc_page("Console redesign plan", PLAN or "(not written yet)", "./"))
    json.dump({"audit.html": os.path.join(OUT, "audit.html"), "plan.html": os.path.join(OUT, "plan.html")},
              open(os.path.join(OUT, "files.json"), "w"), indent=1)
    print(f"page {len(page)} bytes; flags asked {len(ask)} of {len(BF)}; audit {len(AUDIT)} chars; plan {len(PLAN)} chars")


if __name__ == "__main__":
    main()
