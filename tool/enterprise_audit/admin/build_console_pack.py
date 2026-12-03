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


HTML_OK = {"a", "b", "i", "u", "s", "em", "strong", "code", "kbd", "br", "sup", "sub", "span", "div", "p", "details",
           "summary", "img", "table", "thead", "tbody", "tr", "td", "th", "ul", "ol", "li", "hr", "h1", "h2", "h3", "h4",
           "h5", "h6", "blockquote", "pre", "small", "mark", "del", "ins"}
TAGLIKE = re.compile(r"<(/?)([A-Za-z][\w-]*)(:?)")
CODE_SPAN = re.compile(r"(`+)(.+?)\1")


def escape_placeholders(text):
    """Python-Markdown passes anything shaped like a tag straight into the page, so a placeholder written in the text,
    such as Edit "<title>" or <request number>, becomes a real tag: a stray <title> swallows the rest of the page.
    Escape every '<' that does not open a known formatting tag or an autolink, outside code spans and fenced blocks."""
    def fix(seg, fold_line):
        def one(m):
            name = m.group(2).lower()
            ok = m.group(3) or (name in HTML_OK and (fold_line or name not in ("details", "summary")))
            return m.group(0) if ok else "&lt;" + m.group(0)[1:]
        return TAGLIKE.sub(one, seg)
    out, fence = [], False
    for line in (text or "").split("\n"):
        if FENCE.match(line):
            fence = not fence
            out.append(line)
            continue
        if fence or "<" not in line:
            out.append(line)
            continue
        parts, last = [], 0
        fold_line = bool(re.match(r"\s*</?details\b", line))  # a real fold; '<summary>' elsewhere is a placeholder
        for m in CODE_SPAN.finditer(line):
            parts.append(fix(line[last:m.start()], fold_line))
            parts.append(m.group(0))
            last = m.end()
        parts.append(fix(line[last:], fold_line))
        out.append("".join(parts))
    return "\n".join(out)


def prep(text):
    """Markdown source as the page renders it: lists glued, placeholders escaped, and each '<details>' fold marked so
    that the Markdown inside it (the 'Technical' and 'Entries' folds) is rendered instead of printed raw."""
    return re.sub(r"(?m)^<details>", '<details markdown="1">', escape_placeholders(glue_lists(text)))


def unwrap_summary(html_text):
    """md_in_html wraps a fold's <summary> in a paragraph; a summary must be the fold's first child to work."""
    return re.sub(r"<p>\s*(<summary>.*?</summary>)\s*</p>", r"\1", html_text, flags=re.S)


def md(text):
    return unwrap_summary(markdown.markdown(prep(text), extensions=["tables", "fenced_code", "sane_lists", "md_in_html"]))


def gh_slug(value, separator="-"):
    """GitHub's heading anchor: lower case, drop everything but letters, digits, spaces, hyphens and underscores,
    spaces to hyphens (the rule check_section2.py uses for the links into the BF register)."""
    return re.sub(r"[^\w\- ]", "", re.sub(r"<[^>]+>", "", value).strip().lower()).replace(" ", "-")


def md_doc(text):
    return unwrap_summary(markdown.markdown(prep(text), extensions=["tables", "fenced_code", "sane_lists", "toc", "md_in_html"],
                                            extension_configs={"toc": {"slugify": gh_slug}}))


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
       ".doc p,.doc li,.doc h1,.doc h2,.doc h3,.doc h4,.doc summary{overflow-wrap:anywhere}"
       ".qid,.num{white-space:nowrap}.more-link a{display:inline-flex;align-items:center;min-height:44px}"
       ".decide{min-width:0;max-width:100%}.decide label{overflow-wrap:anywhere}.decide input{flex:none}.qbody,.item h3{overflow-wrap:anywhere}"
       ".part-sub{margin:26px 0 6px;font:800 17px/1.3 Montserrat,system-ui}"
       # touch targets: every answer row and every fold at least 44 px tall
       ".decide label{min-height:44px}.bfq{margin:0;font-weight:700;color:var(--ink);max-width:72ch}"
       "details.addnote>summary,details.more>summary,details.later>summary{min-height:44px;display:flex;align-items:center;gap:8px;"
       "cursor:pointer;list-style:none;font-weight:700;color:var(--accent)}"
       "details>summary::-webkit-details-marker{display:none}"
       "details.addnote>summary::before,details.more>summary::before,details.later>summary::before{content:'+';display:inline-flex;"
       "align-items:center;justify-content:center;flex:none;width:22px;height:22px;border:1.5px solid currentColor;border-radius:50%;"
       "font:800 15px/1 system-ui}"
       "details[open].addnote>summary::before,details[open].more>summary::before,details[open].later>summary::before{content:'\\2212'}"
       "details.later>summary{color:var(--ink);margin:10px 0 0;font:800 17px/1.3 Montserrat,system-ui}"
       ".later-body{display:flex;flex-direction:column;gap:24px;margin-top:16px}"
       "details.more .qbody{margin-top:6px}details.addnote .q{margin-top:6px}"
       "summary:focus-visible{outline:3px solid var(--accent);outline-offset:2px}"
       ".doc details>summary{min-height:44px;padding:10px 0;box-sizing:border-box;cursor:pointer;font-weight:700;color:var(--accent)}"
       # the plan summary's own headings sit one level under 'What I propose', smaller than the page's main headings
       "section#plan h3{margin:10px 0 0;font:800 17px/1.3 Montserrat,system-ui}section#plan h3.part-sub{margin:18px 0 0;font-size:19px}"
       "section#how>p{margin:0}.q textarea{font-size:16px;min-height:96px}")
JS = open(os.path.join(DESIGN, "round2_pack.js"), encoding="utf-8").read()
# This page only: a link to a card inside a closed fold opens the fold first; a note box that holds a saved note starts
# open, and so does every fold around it or around a saved answer, so nothing the owner wrote or chose is hidden.
EXTRA_JS = """function openTo(id) {
  const t = id && document.getElementById(id);
  for (let d = t && t.closest('details'); d; d = d.parentElement && d.parentElement.closest('details')) d.open = true;
}
document.addEventListener('click', (e) => {
  const a = e.target.closest && e.target.closest('a[href^="#"]');
  if (a) openTo(decodeURIComponent(a.getAttribute('href').slice(1)));
});
window.addEventListener('hashchange', () => openTo(decodeURIComponent(location.hash.slice(1))));
if (location.hash) { openTo(decodeURIComponent(location.hash.slice(1))); const t = document.getElementById(decodeURIComponent(location.hash.slice(1))); if (t) t.scrollIntoView(); }
document.querySelectorAll('details.addnote').forEach((d) => { const i = d.querySelector('input'); if (i && i.value) openTo(i.id); });
document.querySelectorAll('details.later input[type=radio]:checked').forEach((r) => openTo(r.id));"""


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
    withdrawn question, or one that says "as in 9.2") are skipped, and an id is asked only once; a repeat that names a
    batch ("BF-19 (batch 34): as in 9.2") is kept on the first one as `also` (the batches it holds as well). A
    "**Now, only:**" sentence after the options is a separate yes/no question about the meantime, kept as `now`
    {title, context, options}, so the owner can choose a, b or c and also answer it."""
    m = re.search(r"(?ms)^## 9\..*?(?=^## 10\.|\Z)", plan_md or "")
    if not m:
        return []
    out, seen, first = [], set(), {}
    for sub in re.split(r"(?m)^### ", m.group(0))[1:]:
        head, _, body = sub.partition("\n")
        num = head.split(" ", 1)[0]
        if num > upto:
            break
        qs = []
        for line in body.splitlines():
            mm = QID.match(line)
            if not mm:
                continue
            qid = mm.group(1)
            if qid in seen:
                rep = re.match(r"^\s*\((batch[^)]*)\)", line[2:].replace("**", "").replace(qid, "", 1))
                if rep and qid in first:
                    first[qid].setdefault("also", []).append(rep.group(1))
                continue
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
            now_q = None
            if "**Now, only:**" in post:
                post, _, now_txt = post.partition("**Now, only:**")
                now_rec = "recommended: yes" in now_txt.lower()
                now_title = _plain(re.sub(r"\(?\**\s*recommended:\s*yes\s*\**\)?\.?", "", now_txt, flags=re.I)).strip()
                now_title = now_title[:1].upper() + now_title[1:]
                # The line the plan means by "say so" (PLAN 6.2, batch S1), quoted from the plan itself when the
                # question does not already quote it.
                line_m = re.search(r'"(Saving these changes gives this quotation a new number)\.?"', plan_md)
                now_ctx = (f'The line would read: "{line_m.group(1)}."' if line_m and "new number" not in now_title else "")
                now_q = {"title": now_title, "context": now_ctx, "options": [("", "Yes", now_rec), ("", "No", False)]}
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
            # A second question asked "either way" (PQ-2: "Either way, say whether the invoice form's own discount and
            # "Tax / fees" boxes start empty, so nothing is counted twice.") gets its own yes/no answer, with no
            # recommendation, so it reaches the answer text instead of only the context.
            either_q = None
            ew = re.search(r"Either way,? (?:say )?whether (.+?)(, so [^.]+)?\.(?=\s|$)", context)
            if ew:
                context = (context[:ew.start()] + context[ew.end():]).strip()
                key = re.search(r"(\w+) (?:start|stay|are|is|be|show)\b", ew.group(1))
                either_q = {"key": key.group(1).lower() if key else "also",
                            "short": " ".join(ew.group(1).split()[-3:]),
                            "title": "Should " + ew.group(1) + (ew.group(2) or "") + "?",
                            "context": "", "options": [("", "Yes", False), ("", "No", False)]}
            seen.add(qid)
            q = {"id": qid, "note": note, "title": title.strip(), "context": context, "options": opts}
            if now_q:
                q["now"] = now_q
            if either_q:
                q["either"] = either_q
            first[qid] = q
            qs.append(q)
        if qs:
            out.append((head.strip(), qs))
    return out


def note_line(note, shapes=False):
    """The grey line under a plan question, from its bracket in PLAN.md section 9.
    9.1 to 9.4 hold work: 'batch 56, new' -> 'Holds batch 56 · added while the plan was written'.
    9.5 only shapes a batch (shapes=True): 'batch 20' -> 'Shapes batch 20; the batch goes ahead without waiting'.
    '= N12' -> 'The plan also calls this question N12' (N12 is not asked separately)."""
    if note.startswith("="):
        return "The plan also calls this question " + note.lstrip("= ").strip()
    is_new = note.endswith(", new")
    base = note[:-5] if is_new else note
    base = re.sub(r"^batch (\S+ and )", r"batches \1", base)
    if base.startswith("batch"):
        go = "the batches go ahead" if base.startswith("batches") else "the batch goes ahead"
        base = ("Shapes " + base + "; " + go + " without waiting for your answer") if shapes else "Holds " + base
    return base + (" · added while the plan was written" if is_new else "")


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


NUM_WORDS = ["No", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten", "Eleven", "Twelve",
             "Thirteen", "Fourteen", "Fifteen", "Sixteen", "Seventeen", "Eighteen", "Nineteen", "Twenty"]
QREF = re.compile(r"\b(BF-\d+|D\d-Q\d+|N\d+|PQ-\d+)\b")


def link_ids(html_text, on_page, self_id=None):
    """Link every question id the page asks (BF-18, D3-Q1, N2, PQ-3 ...) to its card, in text only: never inside a
    tag, inside an existing link, or on the card's own id."""
    out, in_a = [], 0
    for part in re.split(r"(<[^>]+>)", html_text):
        if part.startswith("<"):
            if re.match(r"<a[\s>]", part):
                in_a += 1
            elif part.startswith("</a"):
                in_a = max(0, in_a - 1)
            out.append(part)
        elif in_a:
            out.append(part)
        else:
            out.append(QREF.sub(lambda m: f'<a class="qid" href="#{m.group(1)}">{m.group(1)}</a>'
                                if m.group(1) in on_page and m.group(1) != self_id else m.group(1), part))
    return "".join(out)


def radio_rows(name, options):
    """Radio rows; the value is what reaches the answer text, so it carries the option letter as well as its words
    ('(a) First compare ...'), as the plan's 'reply with the id and the letter' expects."""
    rows = []
    for i, (ch, lab, rec) in enumerate(options):
        shown = (f"({ch}) " if ch else "") + lab
        rows.append(f'<label><input type="radio" name="d-{name}" id="d-{name}-{i}" value="{esc(shown)}"> '
                    f'<span>{esc(shown)}{" <b>(recommended)</b>" if rec else ""}</span></label>')
    return "".join(rows)


def note_box(nid, qid):
    return (f'<details class="addnote"><summary>Add a note</summary><label class="q" for="{nid}"><span>Your note on '
            f'{esc(qid)} (optional)</span><input type="text" id="{nid}" autocomplete="off" placeholder="Your note"></label></details>')


NUM_SMALL = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]


def held_by_now(qid, context):
    """For a question with a 'for now' answer (BF-01): which of its two answers holds work, from the plan's own batch
    lines ("*Held inside the batch until answered:* G03-P1 (for BF-01).") and its list of held safety items
    ("**BF-01** (the "new number" line)"). Empty when the plan's own words on the card already say it."""
    if re.search(r"for now\W{0,3} answer holds", context, re.I):
        return ""
    held = []
    for line in re.findall(r"(?m)Held inside the batch until answered:\*?\s*(.+)$", PLAN or ""):
        held += [m.group(1) for m in re.finditer(r"([A-Z]\d{2}-P\d+) \(for ([^)]*)\)", line) if qid in m.group(2).split(", ")]
    held = sorted(set(held))
    if not held:
        return ""
    what = re.search(r"\*\*" + re.escape(qid) + r"\*\* \(([^)]*)\)", PLAN or "")
    n = NUM_SMALL[len(held)] if len(held) < len(NUM_SMALL) else str(len(held))
    return (f"Your \u201cfor now\u201d answer holds {n} repair{'s' if len(held) != 1 else ''} ({', '.join(held)}"
            + (f": {what.group(1)}" if what else "") + "); nothing waits for your a, b or c answer")


def main():
    os.makedirs(OUT, exist_ok=True)
    byid = {f.get("id"): f for f in BF}
    PQS = plan_questions(PLAN)
    in_plan = {q["id"] for _, qs in PQS for q in qs}
    ask = [byid[x] for x in CFG.get("ask_flags", []) if x in byid and x not in in_plan] or BF[: CFG.get("max_flags", 12)]
    on_page = in_plan | {f["id"] for f in ask}
    ids, names, questions = ["plan"], {"plan": "The redesign plan"}, []
    plan_q_html = []
    later_open = False
    for head, qs in PQS:
        sub_title = re.sub(r"^9\.\d+\s*", "", head)
        shapes = head.startswith("9.5")
        if shapes:
            n = len(qs)
            word = NUM_WORDS[n] if n < len(NUM_WORDS) else str(n)
            # True for every question in 9.5: some shape two batches, and a rule one of them settles (PQ-3) waits
            # for the answer while its batches go ahead.
            plan_q_html.append(f'<details class="later" id="later"><summary class="part-sub">{word} more question{"s" if n != 1 else ""} '
                               f'that only shape later batches; no batch waits for {"them" if n != 1 else "it"}</summary>'
                               '<div class="later-body">')
            later_open = True
        else:
            plan_q_html.append(f'<h3 class="part-sub">{esc(sub_title)}</h3>')
        for q in qs:
            qid_ = q["id"]
            ids.append(qid_)
            names[qid_] = qid_  # the answer line is "ID: (letter) option words"; the option's words say what was chosen
            note = f"q-{qid_}"
            questions.append([note, f"{qid_} note"])
            sub = note_line(q["note"], shapes) if q["note"] else ""
            also = [a for a in q.get("also", []) if a not in (q["context"] + " " + " ".join(o[1] for o in q["options"]))]
            if also:
                sub = (sub + " · " if sub else "") + "Also holds " + " and ".join(also)
            now_html = ""
            if q.get("now"):
                nq, nid = q["now"], qid_ + "-now"
                ids.append(nid)
                names[nid] = f"{qid_}, for now"
                holds = held_by_now(qid_, q["context"])
                if holds:
                    sub = (sub + " · " if sub else "") + holds
                now_html = (f'<p class="bfq">For now: {esc(nq["title"])}</p>'
                            + (f'<div class="qbody">{md(nq["context"])}</div>' if nq["context"] else "")
                            + f'<fieldset class="decide"><legend>Your answer for now</legend>{radio_rows(nid, nq["options"])}</fieldset>')
            if q.get("either"):
                eq = q["either"]
                eid = f"{qid_}-{eq['key']}"
                ids.append(eid)
                names[eid] = f"{qid_}, {eq['short']}"
                now_html += (f'<p class="bfq">Second question, whichever you choose above: {esc(eq["title"])}</p>'
                             f'<fieldset class="decide"><legend>Your answer to the second question</legend>'
                             f'{radio_rows(eid, eq["options"])}</fieldset>')
            plan_q_html.append(
                f'<article class="item" id="{qid_}"><div class="item-head">'
                f'<h3><span class="num">{esc(qid_)}</span> {link_ids(esc(q["title"]), on_page, qid_)}</h3></div>'
                + (f'<p class="sub">{esc(sub)}</p>' if sub else "")
                + (f'<div class="qbody">{link_ids(md(q["context"]), on_page, qid_)}</div>' if q["context"] else "")
                + f'<fieldset class="decide"><legend>Your answer to {esc(qid_)}</legend>{radio_rows(qid_, q["options"])}</fieldset>'
                + now_html + note_box(note, qid_) + '</article>')
    if later_open:
        plan_q_html.append("</div></details>")
    sev = C.get("by_severity", {})
    chips = "".join(f"<li><b>{v}</b> {w}</li>" for v, w in (
        (C.get("screens"), "screens, panels and dialogs audited"), (sev.get("blocker"), "most serious problems (“blockers”)"),
        (sev.get("major"), "major problems"), (len(BF) or C.get("business_flags"), "questions about business rules")) if v)
    today_words = CFG.get("today_words", {})
    flags_html = []
    for f in ask:
        fid = f["id"]
        ids.append(fid)
        names[fid] = fid
        opts = [(chr(97 + i), o, False) for i, o in enumerate(f.get("options") or ["Yes", "No"])]
        qid = f"q-{fid}"
        questions.append([qid, f"{fid} note"])
        today = today_words.get(fid) or owner_words(f.get("today"))
        flags_html.append(
            f'<article class="item" id="{fid}"><div class="item-head">'
            f'<h3><span class="num">{esc(fid)}</span> {esc(f.get("title"))}</h3></div>'
            f'<dl class="answers"><div><dt>Why it matters</dt><dd>{md(owner_words(f.get("risk")))}</dd></div></dl>'
            f'<details class="more"><summary>What happens today</summary><div class="qbody">{link_ids(md(today), on_page, fid)}</div></details>'
            f'<p class="sub more-link"><a href="audit/BF-business-flags.html#{gh_slug(fid + " " + f.get("title", ""))}">The full entry, with the evidence ›</a></p>'
            f'<p class="bfq">{esc(f.get("question"))}</p>'
            f'<fieldset class="decide"><legend>Your answer to {esc(fid)}</legend>{radio_rows(fid, opts)}</fieldset>'
            + note_box(qid, fid) + '</article>')
    bf_in_plan = [q["id"] for _, qs in PQS for q in qs if q["id"] in byid]
    more = len(BF) - len(ask) - len(bf_in_plan)
    plan_ids = ", ".join(bf_in_plan[:-1]) + (" and " if len(bf_in_plan) > 1 else "") + (bf_in_plan[-1] if bf_in_plan else "")
    more_note = ""
    if bf_in_plan:
        more_note += (f" Another {len(bf_in_plan)} ({link_ids(plan_ids, on_page)}) are asked with the plan's questions above, "
                      "because work waits for them.")
    if more > 0:
        more_note += (f' The other {more} are only in <a href="audit/BF-business-flags.html">the full list</a>; '
                      "none of them holds up any batch either.")
    plan_box = ('<h3 class="part-sub" id="decide-plan">Your decision on the plan</h3>'
                '<fieldset class="decide"><legend>Choose one</legend>' + "".join(
        f'<label><input type="radio" name="d-plan" id="d-plan-{i}" value="{esc(v)}"> <span>{esc(l)}</span></label>'
        for i, (v, l) in enumerate(CFG.get("plan_options", [["approve", "Approve: start with batch 0 and batch 1"],
                                                              ["change it (I will say how)", "Change it"], ["not yet", "Not yet"]]))) + "</fieldset>")
    found_md = re.sub(r"\A## [^\n]*\n", "", section_one(AUDIT)).rstrip()
    found_md = re.sub(r"\n\s*(?:-{3,}|\*{3,}|_{3,})\s*\Z", "", found_md)
    summary_md = re.sub(r"\A# [^\n]*\n", "", SUMMARY or "")
    summary_md = summary_md.replace("(reply with the id and a letter)", "(each is asked below, with its choices)")
    # The summary's list of questions repeats the cards below in its own grouping: on this page it is folded, under one
    # line that sends him to the cards, and the plan box sits just before it, after the plan's key facts (what changes,
    # what never changes, how it is delivered), where a thumb meets it. summary.html keeps the full list open.
    decide = re.search(r"(?ms)^## (What you need to decide[^\n]*)\n(.*?)(?=^## |\Z)", summary_md)
    if decide:
        summary_md = (summary_md[:decide.start()] + "PLAN_BOX_HERE\n\n## " + decide.group(1) + "\n\n"
                      "Every question is asked below, under \u201cThe plan\u2019s questions\u201d, with its choices, in the "
                      "order the work needs the answers.\n\n"
                      '<details class="more" markdown="1"><summary>The same questions as a short list</summary>\n\n'
                      + decide.group(2).strip() + "\n\n</details>\n\n" + summary_md[decide.end():])
    else:
        print("WARNING: no 'What you need to decide' section in PLAN-owner-summary.md; the plan box goes at the end")
    summary_md = re.sub(r"(?m)^## ", "### ", summary_md)  # one level under 'What I propose'
    found_html = link_ids(md(found_md), on_page) if AUDIT else "<p>(the consolidated audit is being written)</p>"
    summary_html = link_ids(md(summary_md), on_page) if SUMMARY else "<p>(the plan is being written)</p>"
    if "<p>PLAN_BOX_HERE</p>" in summary_html:
        summary_html = summary_html.replace("<p>PLAN_BOX_HERE</p>", plan_box)
        plan_box = ""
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
  <div class="intro">{link_ids(CFG.get("intro_html", ""), on_page)}</div>
  <ul class="chips">{chips}</ul>
</header>
{link_ids(CFG.get("how_html", ""), on_page)}
<section class="block" id="found"><h2>What I found</h2>{found_html}
<p class="more-link"><a href="audit.html">Read the whole audit ›</a></p></section>
<section class="block" id="plan"><h2>What I propose</h2>{summary_html}
<p class="more-link"><a href="plan.html">Read the whole plan ›</a></p>{plan_box}</section>
<h2 class="part">The plan's questions</h2>
<p class="part-note">{link_ids(CFG.get("plan_q_note", ""), on_page)}</p>
{chr(10).join(plan_q_html)}
<h2 class="part">Business rules to settle</h2>
<p class="part-note">{link_ids(CFG.get("flags_note", ""), on_page)}{more_note}</p>
{chr(10).join(flags_html)}
<section class="block" id="send">
  <h2>Send me your answers</h2>
  <p>Choose an answer under each item. The text below fills in as you go. Copy it and paste it into our chat.</p>
  <label class="q" for="note"><span>Anything else you want changed, or how you want the plan changed (optional)</span><textarea id="note" rows="3" autocomplete="off" placeholder="Your note"></textarea></label>
  <textarea id="decisions" rows="8" readonly aria-label="Your decisions"></textarea>
  <div class="send-row"><button type="button" id="copy" class="btn">Copy my answers</button><span id="copied" role="status" aria-live="polite"></span></div>
</section>
{CFG.get("closing_html", "")}
</div>
<script>
const IDS = {json.dumps(ids)};
const NAMES = {json.dumps(names)};
const QUESTIONS = {json.dumps(questions)};
{JS.replace("mf-round2-pack-v1", "mf-console-pack-v2").replace("My decisions on MavensFLY design round 2", "My decisions on the MavensFLY staff console redesign")}
{EXTRA_JS}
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
