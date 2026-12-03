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


LIST_ITEM = re.compile(r"^\s*(?:[-*+]|\d+\.)\s")
FENCE = re.compile(r"^\s*(?:```|~~~)")


def glue_lists(text):
    """Python-Markdown starts a list only after a blank line, so a list written straight under a paragraph line
    ('**The ten most important problems.**' then '1. ...') prints as one run-on paragraph. Put a blank line before a
    list item whose run of non-blank lines above it holds no list item (so a list's own continuation lines and nested
    items are left alone), outside fenced code blocks."""
    out, fence, run_has_item, prev_blank = [], False, False, True
    for line in (text or "").split("\n"):
        if FENCE.match(line):
            fence = not fence
        elif not fence:
            if not line.strip():
                run_has_item = False
            elif LIST_ITEM.match(line):
                if not prev_blank and not run_has_item:
                    out.append("")
                run_has_item = True
        out.append(line)
        prev_blank = not line.strip()
    return "\n".join(out)


def md(text):
    return markdown.markdown(glue_lists(text), extensions=["tables", "fenced_code", "sane_lists"])


def gh_slug(value, separator="-"):
    """GitHub's heading anchor: lower case, drop everything but letters, digits, spaces, hyphens and underscores,
    spaces to hyphens (the rule check_section2.py uses for the links into the BF register)."""
    return re.sub(r"[^\w\- ]", "", re.sub(r"<[^>]+>", "", value).strip().lower()).replace(" ", "-")


def md_doc(text):
    return markdown.markdown(glue_lists(text), extensions=["tables", "fenced_code", "sane_lists", "toc"],
                             extension_configs={"toc": {"slugify": gh_slug}})


CODE_REF = re.compile(r"\s*\((?=[^()]*(?:\.(?:dart|js|mjs|cjs|md|json|rules|py|ya?ml|html|css)\b|\.dart:|\.js:))[^()]*\)")
LINE_REF = re.compile(r"\s*\(\d{2,5}(?:-\d{1,5})?(?:,\s*\d{2,5}(?:-\d{1,5})?)*\)(?=[\s.,;:]|$)")


def owner_words(text):
    """The register's text without its code references, for the owner's page: '(admin_visas.dart:43-44)' and bare line
    numbers such as '(225)' go; the register itself keeps them."""
    t = CODE_REF.sub("", text or "")
    t = LINE_REF.sub("", t)
    t = re.sub(r",\s*\d{2,5}(?:-\d{1,5})?\)", ")", t)  # a line number left beside an example: "(... 150050, 400)"
    t = re.sub(r"\btest/\S+?\.dart:\d+(?:-\d+)?", "a test", t)  # a bare test path and line
    t = re.sub(r"\s+([.,;:])", r"\1", t)
    return re.sub(r"([.!?]['\"\u2019\u201d])\.", r"\1", t)  # "... at PKR 0.'." once its reference has gone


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
       ".doc pre{overflow:auto;background:#f2f6fc;padding:10px;border-radius:10px}.doc .scroll{overflow-x:auto}"
       ".decide{min-width:0;max-width:100%}.decide label{overflow-wrap:anywhere}.decide input{flex:none}.qbody,.item h3{overflow-wrap:anywhere}"
       ".part-sub{margin:26px 0 6px;font:800 17px/1.3 Montserrat,system-ui}")
JS = open(os.path.join(DESIGN, "round2_pack.js"), encoding="utf-8").read()


def section_one(md_text):
    """The first numbered section of AUDIT.md (the one-page summary for the owner)."""
    parts = re.split(r"(?m)^## ", md_text)
    for p in parts[1:]:
        if re.match(r"(1[.\s]|In one page|Summary)", p):
            return "## " + p
    return parts[1] if len(parts) > 1 else md_text


QID = re.compile(r"^- \*\*((?:D\d-Q\d+)|(?:BF-\d+)|(?:N\d+)|(?:PQ-\d+))\b")
OPT = re.compile(r"(?:(?<=^)|(?<=[;:?.!)*]\s)|(?<=[;:?.!)*]))\(([a-d])\)")
SENT_END = re.compile(r"[?](?=\s|$)|[.:](?=\s|$)")


def _plain(t):
    return re.sub(r"\s+", " ", t.replace("**", "").replace("`", "")).strip()


def plan_questions(plan_md, upto=CFG.get("plan_sections_upto", "9.5")):
    """The plan's own decisions, read from PLAN.md section 9 (subsections 9.1 up to `upto`), in the plan's words.

    Returns [(subsection title, [question dict])]. A question dict has: id; note (the batch it holds, or another id it
    equals); title (the question itself, up to its first question mark, or its first sentence); context (the plan's other
    sentences around the options, as Markdown); options [(letter, label, recommended)]. An option marker counts only
    after punctuation, so "(b)" inside an option's own words is not split. Bullets with fewer than two options (a
    withdrawn question, or one that says "as in 9.2") are skipped, and an id is asked only once."""
    m = re.search(r"(?ms)^## 9\..*?(?=^## 10\.|\Z)", plan_md or "")
    if not m:
        return []
    out, seen = [], set()
    for sub in re.split(r"(?m)^### ", m.group(0))[1:]:
        head, _, body = sub.partition("\n")
        num = head.split(" ", 1)[0]
        if num > upto:
            break
        qs = []
        for line in body.splitlines():
            mm = QID.match(line)
            if not mm or mm.group(1) in seen:
                continue
            qid = mm.group(1)
            text = line[2:]
            text = re.sub(r"^\*\*" + re.escape(qid), "", text, count=1)
            note = ""
            pm = re.match(r"^\s*\(([^)]*)\)\.?\s*", text)
            if pm:
                note = pm.group(1)
                text = text[pm.end():]
            text = re.sub(r"^[.\s]*", "", text)
            text = text.replace("**", "\u0001", 1) if text.startswith("**") else text
            marks = [x for x in OPT.finditer(text)]
            letters, seen_l = [], set()
            for x in marks:
                if x.group(1) not in seen_l:
                    seen_l.add(x.group(1))
                    letters.append(x)
            if len(letters) < 2:
                continue
            pre = text[:letters[0].start()]
            opts, post = [], ""
            for i, x in enumerate(letters):
                endpos = letters[i + 1].start() if i + 1 < len(letters) else len(text)
                txt = text[x.end():endpos]
                if i + 1 == len(letters):
                    cut = re.search(r"\.\s+(?=[A-Z*])", txt)
                    if cut:
                        post = txt[cut.end():]
                        txt = txt[:cut.start()]
                rec = bool(re.match(r"\s*\*\*\s*Recommended", txt, re.I))
                lab = _plain(re.sub(r"\*\*\s*Recommended:?\s*", "", txt, flags=re.I)).strip(";,. ")
                opts.append((x.group(1), lab[:1].upper() + lab[1:], rec))
            if "**Now, only:**" in post:
                opts.append(("now", "Not decided yet: for now, only say so under the Save button", "recommended: yes" in post.lower()))
            pre = pre.replace("\u0001", "")
            pre_plain = _plain(pre)
            e = SENT_END.search(pre_plain)
            q_end = pre_plain.find("?")
            if q_end >= 0:
                title, context = pre_plain[:q_end + 1], pre_plain[q_end + 1:].strip()
            elif e:
                title, context = pre_plain[:e.end()].rstrip(":"), pre_plain[e.end():].strip()
            else:
                title, context = pre_plain.rstrip(":"), ""
            context = (context + " " + post.strip()).strip()
            seen.add(qid)
            qs.append({"id": qid, "note": note, "title": title.strip(), "context": context, "options": opts})
        if qs:
            out.append((head.strip(), qs))
    return out


def note_line(note):
    """'batch 56, new' -> 'Holds batch 56 · added while the plan was written'; '= N12' -> 'Also asked as N12'."""
    if note.startswith("="):
        return "Also asked as " + note.lstrip("= ").strip()
    is_new = note.endswith(", new")
    base = note[:-5] if is_new else note
    return ("Holds " + base if base.startswith("batch") else base) + (" · added while the plan was written" if is_new else "")


def doc_page(title, body_html, back):
    body = re.sub(r"<table>", '<div class="scroll"><table>', body_html).replace("</table>", "</table></div>")
    return f'''<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{esc(title)}</title><link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Montserrat:wght@700;800&family=Nunito:wght@400;600;700;800&display=swap">
<style>{CSS}</style></head><body><div class="wrap doc"><p class="eyebrow"><a href="{back}">‹ Back to the approval page</a></p>{body}</div></body></html>'''


SPECIAL = {"AUDIT.md": "audit.html", "PLAN.md": "plan.html", "PLAN-owner-summary.md": "summary.html"}


def out_name(rel_md):
    """docs/admin-redesign-relative .md path -> published page path."""
    return SPECIAL.get(rel_md, rel_md[:-3] + ".html")


def render_docs(seeds=("AUDIT.md", "PLAN.md", "PLAN-owner-summary.md"), depth=2):
    """Render AUDIT.md, PLAN.md and every .md file they link to (up to `depth` links away, inside docs/admin-redesign)
    as pages of the published artifact, with their links rewritten: .md to the published page (anchors kept), data
    files (.json) and folders to plain text, anything outside docs/admin-redesign to plain text."""
    pages, queue, seen = {}, [(x, 0) for x in seeds], set(seeds)
    while queue:
        rel, d = queue.pop(0)
        src = os.path.join(D, rel)
        if not os.path.isfile(src):
            continue
        html_body = md_doc(open(src, encoding="utf-8").read())
        here = os.path.dirname(rel)

        def fix(m):
            href, text = m.group(1), m.group(2)
            if re.match(r"^(https?:|mailto:|#)", href):
                return m.group(0)
            path, _, anchor = href.partition("#")
            target = os.path.normpath(os.path.join(here, path)).replace(os.sep, "/")
            if target.startswith("..") or not target.endswith(".md") or not os.path.isfile(os.path.join(D, target)):
                return text
            if target not in seen and d + 1 <= depth:
                seen.add(target)
                queue.append((target, d + 1))
            if target not in seen:
                return text
            link = os.path.relpath(out_name(target), os.path.dirname(out_name(rel)) or ".").replace(os.sep, "/")
            return f'<a href="{link}{"#" + anchor if anchor else ""}">{text}</a>'

        html_body = re.sub(r'<a href="([^"]+)">(.*?)</a>', fix, html_body, flags=re.S)
        title = re.search(r"(?m)^#\s+(.+)$", open(src, encoding="utf-8").read())
        back = "../" * out_name(rel).count("/") or "./"
        pages[out_name(rel)] = doc_page(title.group(1) if title else rel, html_body, back)
    return pages


def main():
    os.makedirs(OUT, exist_ok=True)
    byid = {f.get("id"): f for f in BF}
    PQS = plan_questions(PLAN)
    in_plan = {q["id"] for _, qs in PQS for q in qs}
    ask = [byid[x] for x in CFG.get("ask_flags", []) if x in byid and x not in in_plan] or BF[: CFG.get("max_flags", 12)]
    ids, names, questions = ["plan"], {"plan": "The redesign plan"}, []
    plan_q_html = []
    for head, qs in PQS:
        sub_title = re.sub(r"^9\.\d+\s*", "", head)
        plan_q_html.append(f'<h3 class="part-sub">{esc(sub_title)}</h3>')
        for q in qs:
            qid_ = q["id"]
            ids.append(qid_)
            names[qid_] = f"{qid_} ({q['title']})"
            radios = "".join(
                f'<label><input type="radio" name="d-{qid_}" id="d-{qid_}-{i}" value="{esc(lab)}"> '
                f'<span>{"" if ch == "now" else f"({ch}) "}{esc(lab)}{" <b>(recommended)</b>" if rec else ""}</span></label>'
                for i, (ch, lab, rec) in enumerate(q["options"]))
            note = f"q-{qid_}"
            questions.append([note, f"{qid_} note"])
            plan_q_html.append(
                f'<article class="item" id="{qid_}"><div class="item-head"><div class="heads"><span class="tag warn">Your decision</span></div>'
                f'<h3><span class="num">{esc(qid_)}</span> {esc(q["title"])}</h3></div>'
                + (f'<p class="sub">{esc(note_line(q["note"]))}</p>' if q["note"] else "")
                + (f'<div class="qbody">{md(q["context"])}</div>' if q["context"] else "") +
                f'<fieldset class="decide"><legend>Your answer to {esc(qid_)}</legend>{radios}</fieldset>'
                f'<label class="q" for="{note}"><span>Anything to add (optional)</span><input type="text" id="{note}" autocomplete="off" placeholder="Your note"></label></article>')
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
        radios = "".join(f'<label><input type="radio" name="d-{fid}" id="d-{fid}-{i}" value="{esc(o)}"> <span>{esc(o)}</span></label>' for i, o in enumerate(opts))
        qid = f"q-{fid}"
        questions.append([qid, f"{fid} note"])
        flags_html.append(
            f'<article class="item" id="{fid}"><div class="item-head"><div class="heads"><span class="tag warn">Your decision</span></div>'
            f'<h3><span class="num">{esc(fid)}</span> {esc(f.get("title"))}</h3></div>'
            f'<dl class="answers"><div><dt>Today</dt><dd>{md(owner_words(f.get("today")))}</dd></div>'
            f'<div><dt>Why it matters</dt><dd>{md(owner_words(f.get("risk")))}</dd></div></dl>'
            f'<p class="sub"><a href="audit/BF-business-flags.html#{gh_slug(fid + " " + f.get("title", ""))}">The full entry, with the evidence ›</a></p>'
            f'<fieldset class="decide"><legend>{esc(f.get("question"))}</legend>{radios}</fieldset>'
            f'<label class="q" for="{qid}"><span>Anything to add (optional)</span><input type="text" id="{qid}" autocomplete="off" placeholder="Your note"></label></article>')
    more = len(BF) - len(ask) - len([x for x in in_plan if x in byid])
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
<h2 class="part">The plan's questions</h2>
<p class="part-note">{CFG.get("plan_q_note", "")}</p>
{chr(10).join(plan_q_html)}
<h2 class="part">Business rules to settle</h2>
<p class="part-note">{CFG.get("flags_note", "")}{f" {more} more are listed in the full audit; none of them holds up any batch: each batch keeps today's behaviour, described honestly, until you answer." if more > 0 else ""}</p>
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
    def fix_main(m):
        href, text = m.group(1), m.group(2)
        if re.match(r"^(https?:|mailto:|#)", href) or not re.search(r"\.md(#|$)", href):
            return m.group(0)
        path, _, anchor = href.partition("#")
        target = os.path.normpath(path).replace(os.sep, "/")
        if target.startswith("..") or not os.path.isfile(os.path.join(D, target)):
            return text
        return f'<a href="{out_name(target)}{"#" + anchor if anchor else ""}">{text}</a>'
    page = re.sub(r'<a href="([^"]+)">(.*?)</a>', fix_main, page, flags=re.S)
    open(os.path.join(OUT, "console-pack.html"), "w", encoding="utf-8").write(page)
    pages = render_docs()
    files = {}
    for name, html_text in pages.items():
        dest = os.path.join(OUT, name)
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        open(dest, "w", encoding="utf-8").write(html_text)
        files[name] = dest
    json.dump(files, open(os.path.join(OUT, "files.json"), "w"), indent=1)
    print(f"document pages: {len(pages)}")
    print(f"page {len(page)} bytes; plan questions {sum(len(q) for _, q in PQS)} in {len(PQS)} groups "
          f"({', '.join(q['id'] for _, qs in PQS for q in qs)}); BF asked {len(ask)} ({', '.join(f['id'] for f in ask)}) "
          f"+ {len([x for x in in_plan if x in byid])} inside the plan's questions, of {len(BF)}; "
          f"audit {len(AUDIT)} chars; plan {len(PLAN)} chars")


if __name__ == "__main__":
    main()
