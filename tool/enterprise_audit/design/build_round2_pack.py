#!/usr/bin/env python3
"""Build the owner's approval page for design round 2.

Reads, under docs/enterprise-audit/round2/:
  results/<id>.json   the builder's final summary of each proposal (c1 ... c7)
  checks/<id>.json    the independent checker's verdict (optional)
  pack.json           owner-facing wording: order, plain titles, rewritten answers, questions, follow-ups
  state.json          the owner's answers and where each item stands (open | approved | built | live)
  shots/              <id>-<what>--current|proposed-<view>.jpg

Writes round2/approval-pack.html and round2/approval-pack.files.json (published path -> source file).

Usage: python3 tool/enterprise_audit/design/build_round2_pack.py
"""
import html
import json
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
R2 = os.path.join(REPO, "docs", "enterprise-audit", "round2")
SHOTS = os.path.join(R2, "shots")
VIEWS = ["mobile", "small", "tablet", "laptop", "desktop"]
VIEW_LABEL = {"mobile": "Phone", "small": "Small phone", "tablet": "Tablet", "laptop": "Laptop", "desktop": "Desktop"}
ANSWERS = [("what_changes", "What changes"), ("why", "Why"), ("what_improves", "What improves"),
           ("for_the_customer", "For the customer"), ("for_the_brand", "For the brand"),
           ("search_and_speed", "Search and speed"), ("existing_functions", "Existing functions")]


def load(path, default=None):
    p = os.path.join(R2, path)
    if not os.path.isfile(p):
        return default
    return json.load(open(p, encoding="utf-8"))


PACK = load("pack.json", {})
STATE = load("state.json", {"updated": "", "decided_on": "", "items": {}})
ST = STATE.get("items", {})
STATUS_WORD = {"open": "Waiting for your answer", "approved": "Approved", "built": "Built, not live yet", "live": "Live"}
# a live item's pictures are the ones the owner approved from; details settled in the release checks are on the release page
LABEL_NEW = {"open": "Proposed", "approved": "Approved", "built": "Built", "live": "As approved"}


def st(i):
    return ST.get(i, {"decision": "", "status": "open"})


def pill(i):
    s = st(i)["status"]
    return f'<span class="state {s}">{STATUS_WORD[s]}</span>'


# ---- small markdown: paragraphs, bullets (two levels), numbered lists, tables, **bold**, `code` -------------
def inline(s):
    s = html.escape(s, quote=False)
    s = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", s)
    s = re.sub(r"`([^`]+)`", r"<code>\1</code>", s)
    return s


def md(text):
    if not text:
        return ""
    lines = text.replace("\r", "").split("\n")
    out, i = [], 0
    while i < len(lines):
        ln = lines[i]
        if not ln.strip():
            i += 1
            continue
        if ln.lstrip().startswith("|"):
            rows = []
            while i < len(lines) and lines[i].lstrip().startswith("|"):
                cells = [c.strip() for c in lines[i].strip().strip("|").split("|")]
                if not all(re.fullmatch(r":?-{2,}:?", c) for c in cells):
                    rows.append(cells)
                i += 1
            head, body = rows[0], rows[1:]
            out.append('<div class="scroll"><table class="mini"><thead><tr>' + "".join(f"<th>{inline(c)}</th>" for c in head) +
                       "</tr></thead><tbody>" + "".join("<tr>" + "".join(f"<td>{inline(c)}</td>" for c in r) + "</tr>" for r in body) +
                       "</tbody></table></div>")
            continue
        m = re.match(r"^(\s*)(-|\d+[.)])\s+(.*)$", ln)
        if m:
            ordered = m.group(2) != "-"
            items = []  # (text, [sub items])
            while i < len(lines):
                m2 = re.match(r"^(\s*)(-|\d+[.)])\s+(.*)$", lines[i])
                if not m2:
                    if lines[i].strip() and items and lines[i].startswith(" "):
                        items[-1][0] += " " + lines[i].strip()   # wrapped line
                        i += 1
                        continue
                    break
                if len(m2.group(1)) >= 2 and items:
                    items[-1][1].append(m2.group(3))
                else:
                    items.append([m2.group(3), []])
                i += 1
            tag = "ol" if ordered else "ul"
            out.append(f'<{tag} class="plain">' + "".join(
                f"<li>{inline(t)}" + (('<ul class="plain sub">' + "".join(f"<li>{inline(s)}</li>" for s in sub) + "</ul>") if sub else "") + "</li>"
                for t, sub in items) + f"</{tag}>")
            continue
        para = [ln.strip()]
        i += 1
        while i < len(lines) and lines[i].strip() and not re.match(r"^\s*(-|\d+[.)])\s+", lines[i]) and not lines[i].lstrip().startswith("|"):
            para.append(lines[i].strip())
            i += 1
        out.append(f"<p>{inline(' '.join(para))}</p>")
    return "\n".join(out)


# ---- screenshots ---------------------------------------------------------------------------------------------
USED = {}


def pub(fname):
    USED[f"r2/{fname}"] = os.path.join(SHOTS, fname)
    return f"r2/{fname}"


def shot_sets(pid, summary, order=None, captions=None):
    """[(what, caption, [views])] for one proposal, in the order the builder listed them."""
    captions = captions or {}
    found = {}
    for f in sorted(os.listdir(SHOTS)):
        m = re.fullmatch(rf"({re.escape(pid)}-[a-z0-9-]+)--proposed-([a-z]+)\.jpg", f)
        if m and m.group(2) in VIEWS:
            found.setdefault(m.group(1), []).append(m.group(2))
    listed = []
    for line in summary.get("screenshots", []):
        for m in re.finditer(rf"({re.escape(pid)}-[a-z0-9-]+)--", line):
            if m.group(1) not in listed:
                listed.append(m.group(1))
            if m.group(1) not in captions and ": " in line:
                captions[m.group(1)] = line.split(": ", 1)[1].strip()
    names = [n for n in (order or listed) if n in found] + [n for n in sorted(found) if n not in (order or listed)]
    return [(n, captions.get(n, ""), sorted(found[n], key=VIEWS.index)) for n in names]


def pair(what, view, group, hidden, label_new, label_old="Today"):
    cur, new = f"{what}--current-{view}.jpg", f"{what}--proposed-{view}.jpg"
    if not os.path.isfile(os.path.join(SHOTS, new)):
        return ""
    cls = "pair" + (" narrow" if view in ("mobile", "small") else "")
    o = [f'<div class="{cls}" data-view="{view}" data-group="{group}"{" hidden" if hidden else ""}>']
    if os.path.isfile(os.path.join(SHOTS, cur)):
        o.append(f'<figure><figcaption class="today">{label_old}</figcaption><a href="{pub(cur)}" target="_blank" rel="noopener"><img src="{pub(cur)}" alt="{label_old}, {VIEW_LABEL[view].lower()} width" loading="lazy"></a></figure>')
    o.append(f'<figure><figcaption class="new">{label_new}</figcaption><a href="{pub(new)}" target="_blank" rel="noopener"><img src="{pub(new)}" alt="{label_new}, {VIEW_LABEL[view].lower()} width" loading="lazy"></a></figure>')
    o.append("</div>")
    return "\n".join(o)


def tabs(views, group):
    if len(views) < 2:
        return ""
    return ('<div class="tabs" role="group" aria-label="Screen width">' + "".join(
        f'<button type="button" class="tab" data-group="{group}" data-view="{v}" aria-pressed="{"true" if i == 0 else "false"}">{VIEW_LABEL[v]}</button>'
        for i, v in enumerate(views)) + "</div>")


# ---- one proposal --------------------------------------------------------------------------------------------
QUESTIONS = []  # (input id, label used in the answer text)


def decided(i, what):
    s = st(i)
    if s["status"] == "open":
        return None
    stands = {"live": f'Live on mavensflytravel.com since {s.get("since", STATE.get("updated", ""))}.'
                      + (f' {html.escape(s["live_note"])}' if s.get("live_note") else ''),
              "built": s.get("note", "Built and tested. Not live yet."),
              "approved": s.get("note", "Approved. Being prepared for release.")}[s["status"]]
    return (f'<p class="decided {s["status"]}"><b>Your decision on {what}, {s.get("decided_on", STATE.get("decided_on", ""))}:</b> {html.escape(s["decision"])}.<br>'
            f'<b>Where it stands:</b> {stands}</p>')


def item(pid, cfg):
    s = load(f"results/{pid}.json")
    if not s:
        return ""
    chk = load(f"checks/{pid}.json") or {}
    ID = pid.upper()
    status = st(pid)["status"]
    lab_new, lab_old = LABEL_NEW[status], ("Before" if status == "live" else "Today")
    get = lambda k: cfg.get(k) or s.get(k, "")
    h = [f'<article class="item" id="{pid}">',
         f'<div class="item-head"><div class="heads"><span class="tag info">{html.escape(cfg.get("tag", "Design"))}</span>{pill(pid)}</div>'
         f'<h3><span class="num">{ID}</span> {inline(get("title"))}</h3></div>',
         f'<div class="lead">{md(get("lead"))}</div>',
         f'<p class="weak"><b>Weakness today.</b> {inline(get("weakness"))}</p>']
    for n, (what, cap, views) in enumerate(shot_sets(pid, s, cfg.get("shot_order"), dict(cfg.get("captions", {})))):
        if what in cfg.get("hide_shots", []):
            continue
        g = f"{pid}x{n}"
        if cap:
            h.append(f"<h4>{inline(cap[0].upper() + cap[1:])}</h4>")
        h.append(tabs(views, g))
        h.extend(pair(what, v, g, i > 0, lab_new, lab_old) for i, v in enumerate(views))
    h.append('<dl class="answers">' + "".join(
        f'<div><dt>{label}</dt><dd>{md(get(key))}</dd></div>' for key, label in ANSWERS if get(key)) + "</dl>")
    words = cfg.get("new_words", s.get("new_words", []))
    if words:
        h.append('<div class="words"><h4>New words your customers would read</h4><ul class="plain">' +
                 "".join(f"<li>{inline(w)}</li>" for w in words) + "</ul></div>")
    know = cfg.get("good_to_know", [])
    if know:
        h.append('<div class="words"><h4>Good to know before you decide</h4><ul class="plain">' +
                 "".join(f"<li>{inline(w)}</li>" for w in know) + "</ul></div>")
    limits = cfg.get("limits", [])
    if limits:
        h.append('<div class="words"><h4>Limits and side effects</h4><ul class="plain">' +
                 "".join(f"<li>{inline(w)}</li>" for w in limits) + "</ul></div>")
    if cfg.get("checked"):
        h.append(f'<p class="weak"><b>Independent check.</b> {inline(cfg["checked"])}</p>')
    elif chk:
        verdict = "passed" if chk.get("ready_for_owner") else "found problems"
        h.append(f'<p class="weak"><b>Independent check.</b> A second reviewer who did not build this re-measured it and {verdict}.</p>')
    skills = cfg.get("skills", s.get("skills_applied", []))
    if skills:
        h.append('<details class="skills"><summary>Design skills used on this proposal, and what each one changed</summary><ul class="plain">' +
                 "".join(f"<li>{inline(x)}</li>" for x in skills) + "</ul></details>")
    qs = cfg.get("questions", s.get("owner_questions", []))
    d = decided(pid, ID)
    if d:
        h.append(d)
    else:
        if qs:
            h.append(f'<div class="ask"><h4>Questions only you can answer (optional)</h4>')
            for n, q in enumerate(qs, 1):
                qid = f"q-{pid}-{n}"
                QUESTIONS.append((qid, f"{ID} question {n}"))
                h.append(f'<label class="q" for="{qid}"><span><b>{n}.</b> {inline(q)}</span>'
                         f'<input type="text" id="{qid}" autocomplete="off" placeholder="Your answer"></label>')
            h.append("</div>")
        h.append(f'<fieldset class="decide"><legend>Your decision on {ID}</legend>'
                 f'<label><input type="radio" name="d-{pid}" id="d-{pid}-y" value="approve"> Approve</label>'
                 f'<label><input type="radio" name="d-{pid}" id="d-{pid}-c" value="change it (I will say how)"> Change it</label>'
                 f'<label><input type="radio" name="d-{pid}" id="d-{pid}-n" value="not now"> Not now</label></fieldset>')
    h.append("</article>")
    return "\n".join(x for x in h if x)


def choice_block(bid, tag, title, body_html, options, what):
    d = decided(bid, what)
    box = d or (f'<fieldset class="decide"><legend>Your decision on {what}</legend>' + "".join(
        f'<label><input type="radio" name="d-{bid}" id="d-{bid}-{n}" value="{html.escape(v)}"> {html.escape(lab)}</label>'
        for n, (v, lab) in enumerate(options)) + "</fieldset>")
    return (f'<section class="block" id="{bid}"><div class="heads">{f"""<span class="tag warn">{tag}</span>""" if tag else ""}{pill(bid)}</div>'
            f"<h2>{title}</h2>{body_html}{box}</section>")


# ---- page ----------------------------------------------------------------------------------------------------
order = PACK.get("order", ["c1", "c2", "c3", "c4", "c5", "c6", "c7"])
props = PACK.get("proposals", {})
items_html = [item(pid, props.get(pid, {})) for pid in order]
present = [pid for pid, h in zip(order, items_html) if h]

extra_blocks, extra_ids, names = [], [], {}
for b in PACK.get("blocks", []):
    extra_blocks.append((b.get("position", "after"), choice_block(b["id"], b.get("tag", ""), b["title"], b["html"], b["options"], b["what"])))
    extra_ids.append(b["id"])
    names[b["id"]] = b["name"]
ALL = [i for i in extra_ids if any(x["id"] == i and x.get("position") == "before" for x in PACK.get("blocks", []))] + present + \
      [i for i in extra_ids if not any(x["id"] == i and x.get("position") == "before" for x in PACK.get("blocks", []))]
OPEN = [i for i in ALL if st(i)["status"] == "open"]
title_of = {pid: (props.get(pid, {}).get("title") or (load(f"results/{pid}.json") or {}).get("title", "")) for pid in present}
title_of.update({b["id"]: b["title"] for b in PACK.get("blocks", [])})
names.update({pid: pid.upper() for pid in present})
count = lambda s: sum(1 for i in ALL if st(i)["status"] == s)
# the name used in the answer text the owner copies: "C1 (inner-page banners): approve"
short_of = lambda i: (props.get(i, {}).get("short") or title_of[i].split(":")[0].lower()).strip()

rows = "".join(f'<tr><td><a href="#{i}">{html.escape(names[i])}</a></td><td>{inline(title_of[i])}</td>'
               f'<td>{html.escape(st(i)["decision"]) or "No answer yet"}</td><td>{pill(i)}</td></tr>' for i in ALL)
chips = "".join(f"<li><b>{n}</b> {w}</li>" for n, w in (
    (count("live"), "live on the site"), (count("built"), "built and tested, not live yet"),
    (count("approved"), "approved, being prepared"), (len(OPEN), "waiting for your answer")) if n)

send = '''<section class="block" id="send">
  <h2>Send me your answers</h2>
  <p>Choose an answer under each item. The text below fills in as you go. Copy it and paste it into our chat. Answers chosen on an earlier version of this page are not carried over, because several proposals have changed.</p>
  <label class="q" for="note"><span>Anything else you want to tell me, such as the package facts (optional)</span><input type="text" id="note" autocomplete="off" placeholder="Your note"></label>
  <textarea id="decisions" rows="8" readonly aria-label="Your decisions"></textarea>
  <div class="send-row"><button type="button" id="copy" class="btn">Copy my answers</button><span id="copied" role="status" aria-live="polite"></span></div>
</section>''' if OPEN else ""

CSS = open(os.path.join(HERE, "approval_pack.css"), encoding="utf-8").read() + open(os.path.join(HERE, "round2_pack.css"), encoding="utf-8").read()
JS = open(os.path.join(HERE, "round2_pack.js"), encoding="utf-8").read()
before = "\n".join(h for pos, h in extra_blocks if pos == "before")
after = "\n".join(h for pos, h in extra_blocks if pos != "before")

page = f'''<title>MavensFLY Design Round 2</title>
<meta name="claude:viewport-fit-sides" content="cover">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Montserrat:wght@700;800&family=Nunito:wght@400;600;700;800&display=swap">
<style>
{CSS}
</style>
<div class="wrap">
<header class="top">
  <p class="eyebrow">MavensFLY Travel &amp; Tours · design round 2 · updated {html.escape(STATE.get("updated", ""))}</p>
  <h1>Design round 2</h1>
  <div class="intro">{PACK.get("intro_html", "")}</div>
  <ul class="chips">{chips}</ul>
</header>
{PACK.get("how_html", "")}
<section class="block">
  <h2>What is on this page</h2>
  <div class="scroll"><table class="index"><thead><tr><th>Item</th><th>Change</th><th>Your decision</th><th>Where it stands</th></tr></thead><tbody>{rows}</tbody></table></div>
</section>
{before}

<h2 class="part">The proposals</h2>
<p class="part-note">{PACK.get("part_note", "")}</p>
{chr(10).join(h for h in items_html if h)}

{after}
{send}
{PACK.get("closing_html", "")}
</div>
<script>
const IDS = {json.dumps(OPEN)};
const NAMES = {json.dumps({i: (names[i] + (" (" + short_of(i) + ")" if i in present else "")) for i in ALL})};
const QUESTIONS = {json.dumps([list(q) for q in QUESTIONS])};
{JS}
</script>
'''
open(os.path.join(R2, "approval-pack.html"), "w", encoding="utf-8").write(page)
files = {k: USED[k] for k in sorted(USED) if k in page}
json.dump(files, open(os.path.join(R2, "approval-pack.files.json"), "w"), indent=0)
size = sum(os.path.getsize(p) for p in files.values())
print(f"page {len(page)} bytes; {len(present)} proposals {present}; {len(files)} screenshots, {size / 1e6:.1f} MB; open: {OPEN}; questions: {len(QUESTIONS)}")
print("missing:", [p for p in files.values() if not os.path.isfile(p)])
