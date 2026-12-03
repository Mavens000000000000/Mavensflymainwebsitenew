#!/usr/bin/env python3
"""Round 2, proposal C5: price tables readable on phones.

Usage: c5_apply.py <site_root>

What it changes (and nothing else):
  1. Every page that holds a <table class="fee-table"> (49 tables on 46 pages on branch go-4):
     only the tags inside the table are touched. No text, value or order changes.
       <table>        gets role="table" and data-rows="pair" (the simple "name, detail, one short
                      price" tables) or data-rows="ledger" (the others); its class is not touched
       <thead>/<tbody> get role="rowgroup", <tr> gets role="row", <th> gets role="columnheader"
       <td>           gets role="cell"; every cell after the first also gets data-label="<the text of
                      its column heading>", copied from the table's own header row, and data-long when
                      its column holds a long value (that column is then shown label above value)
     The roles restate what the elements already are. They are written out because some browsers stop
     treating a <table> as a table once CSS changes its display, which the phone layout does.
     <head> is not touched.
  2. assets/css/site.css: one block between the round 2 C5 markers (replaced if present, else appended).

No script is added or edited. A table without data-rows keeps today's behaviour, and a table that is
not a fee-table (another proposal's own table, for example) is left alone.

The script is idempotent (a second run changes no file) and works in two phases: every page is read
and checked first; nothing is written unless every table on the site matches the shape it expects.
"""
import html
import pathlib
import re
import sys

ID = "C5"
TITLE = "Price tables readable on phones"
CSS_START = "/* ==== round 2 %s: %s ==== */" % (ID, TITLE)
CSS_END = "/* ==== end round 2 %s ==== */" % ID

# The column headings this proposal was designed against. A table with other headings stops the script:
# its phone layout has not been looked at.
KNOWN_HEADS = {
    ("Airline", "Typical routes", "One-way (indicative)", "Return (indicative)"),
    ("Vehicle", "Seats", "Jeddah ↔ Makkah (~90km)", "Makkah ↔ Madinah (~450km)"),
    ("Distance band", "Representative hotels", "Indicative PKR / night"),
    ("Band", "Representative hotels", "Indicative PKR / night"),
    ("Ramadan period", "Approx. dates (1448 AH)", "Indicative price per person"),
    ("Component", "Indicative cost", "Notes"),
    ("Package", "Duration", "Price per person"),
    ("Package", "Duration", "From (per person)"),
    ("Visa type", "Fee"),
}
PAIR_PRICE_MAX = 18   # characters: "from PKR 285,000" is 16
PAIR_DETAIL_MAX = 24  # characters: "15 days / 14 nights" is 19
# A column holding any value this long is shown label-above-value in every row, so that a column never
# mixes the two forms. Shorter values sit on the label's line and are sure to fit a 320px phone.
LONG_PRICE_MIN = 21   # characters, heavy figures: "PKR 160,000–230,000" is 19
LONG_TEXT_MIN = 25    # characters, plain text: "LHE/KHI/ISB → JED & MED" is 23

CSS = r"""
/* On phones each row of a price table is shown as one row card, in the language of .tour-item.
   The markup stays a real table: the roles are in the HTML, the header row is clipped (not removed)
   so screen readers still read it, and the visible labels come from data-label. Above 640px nothing
   here applies and the tables are the tables they were. */
@media (max-width:640px){
  .table-scroll:has(>[data-rows]){overflow:visible}
  .fee-table[data-rows]{display:block;position:relative;overflow:visible;min-width:0}
  [data-rows] thead{position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%);white-space:nowrap}
  [data-rows] caption{display:block;padding-bottom:10px;text-align:left;font-size:13.5px;font-weight:600;line-height:1.5;color:var(--text2)}
  [data-rows] tbody{display:grid;gap:10px}
  [data-rows] tr{display:block;position:relative;background:#fff;border:1px solid var(--line);border-radius:14px;padding:14px 16px;box-shadow:var(--shadow-e1)}
  /* a row with several values: the name, then one line per value, label left and value right;
     a column of long values (data-long) is shown label above value */
  [data-rows] td{display:grid;grid-template-columns:minmax(0,1fr) auto;column-gap:10px;align-items:baseline;text-align:right;min-width:0;margin-top:5px;padding:0;border:0;font-size:15px;font-weight:600;line-height:1.45;color:var(--text);overflow-wrap:break-word}
  [data-rows] td:first-child{display:block;margin-top:0;text-align:left;text-wrap:balance;font-size:16px;font-weight:800;line-height:1.3;color:var(--ink800)}
  [data-rows] td:first-child+td{margin-top:8px}
  [data-rows] td[data-label]::before{content:attr(data-label);content:attr(data-label)/"";font-size:13px;font-weight:600;font-variant-numeric:normal;text-align:left;color:var(--text2)}
  [data-rows] td[data-long]{display:block;text-align:left}
  [data-rows] td[data-long]::before{display:block}
  [data-rows] td.num{font-size:16px;font-weight:800;color:var(--ink500)}
  /* a row with one short price: name and detail on the left, price on the right under its label */
  [data-rows=pair] tr{display:grid;grid-template-columns:minmax(0,1fr) fit-content(62%);gap:2px 16px;align-items:center}
  [data-rows=pair] td,[data-rows=pair] td:first-child+td{display:block;margin-top:0;text-align:left}
  [data-rows=pair] td:first-child+td:not(:last-child){font-size:13.5px;color:var(--text2)}
  [data-rows=pair] td:first-child+td:not(:last-child)::before{content:none}
  [data-rows=pair] td:last-child{grid-area:1/2/span 2/3;text-align:right;font-size:17px}
  [data-rows=pair] td:first-child+td:last-child{grid-row:1}
  [data-rows=pair] td:last-child::before{display:block;text-align:right;font-size:11.5px;line-height:1.3}
  /* a row whose name is a link: the whole row is the link */
  [data-rows] td:first-child a{text-decoration:none;-webkit-tap-highlight-color:transparent;touch-action:manipulation}
  [data-rows] td:first-child a::before{content:"";position:absolute;inset:-1px;border-radius:14px}
  [data-rows] td:first-child a::after{content:"\203A";content:"\203A"/"";margin-left:6px}
  [data-rows] td:first-child a:focus-visible{outline:0}
  [data-rows] td:first-child a:focus-visible::before{outline:3px solid var(--gold500);outline-offset:2px}
  [data-rows] td:first-child a:active::before{background:rgba(0,69,119,.06)}
}
@media (max-width:640px) and (hover:hover){
  [data-rows] td:first-child a:hover::before{box-shadow:var(--shadow-e2)}
}
@media (max-width:340px){
  [data-rows] tr{padding:12px 14px}
  [data-rows] td.num{font-size:15px}
  [data-rows=pair] td:last-child{font-size:15.5px}
}
"""

TABLE_RE = re.compile(r"<table\b[^>]*>.*?</table>", re.S)
# the shape of a table as it is on the site before this proposal
A_RE = r'<a href="[^"<>]+" style="[^"<>]*">[^<]+</a>'
ORIG_RE = re.compile(
    r'<table class="fee-table">'
    r"(?P<caption><caption>[^<]+</caption>)?"
    r"<thead><tr>(?P<ths>(?:<th>[^<]+</th>){2,})</tr></thead>"
    r"<tbody>(?P<body>\s*(?:<tr><td>(?:[^<]+|" + A_RE + r')</td>(?:<td(?: class="num")?>[^<]+</td>)+</tr>\s*)+)'
    r"</tbody></table>"
)
ROW_RE = re.compile(r"<tr>(.*?)</tr>", re.S)
CELL_RE = re.compile(r'<td(?P<num> class="num")?>(?P<inner>.*?)</td>', re.S)


def die(msg):
    sys.stderr.write("c5_apply: STOP: %s\n" % msg)
    sys.exit(1)


def strip(table):
    """Take this proposal's additions out of a table, giving back the table as it was."""
    t = table
    t = re.sub(r'<table class="fee-table"(?: role="table" data-rows="(?:pair|ledger)")?>', '<table class="fee-table">', t, count=1)
    t = re.sub(r'<(thead|tbody) role="rowgroup">', r"<\1>", t)
    t = t.replace('<tr role="row">', "<tr>")
    t = t.replace('<th role="columnheader">', "<th>")
    t = re.sub(r'<td( class="num")? role="cell"(?: data-label="[^"<>]*")?(?: data-long)?>', r"<td\1>", t)
    return t


def text_len(inner):
    return len(html.unescape(re.sub(r"<[^>]+>", "", inner)).strip())


def convert(orig, where):
    """The table with roles, labels and the layout class. `orig` must be an untouched table."""
    m = ORIG_RE.fullmatch(orig)
    if not m:
        die("%s: a table does not have the shape this proposal expects:\n%s" % (where, orig[:300]))
    heads = re.findall(r"<th>([^<]+)</th>", m.group("ths"))
    if tuple(html.unescape(h) for h in heads) not in KNOWN_HEADS:
        die("%s: a table has headings this proposal was not designed for: %r" % (where, heads))
    for h in heads:
        if '"' in h or "→" in h:
            die("%s: a heading cannot be used as a label: %r" % (where, h))
    rows = []
    for rm in ROW_RE.finditer(m.group("body")):
        cells = [(c.group("num") or "", c.group("inner")) for c in CELL_RE.finditer(rm.group(1))]
        if len(cells) != len(heads):
            die("%s: a row has %d cells under %d headings" % (where, len(cells), len(heads)))
        rows.append(cells)
    if not rows:
        die("%s: a table has no rows" % where)
    # simple tables (one short price in the last column, at most one short detail) use the pair row
    pair = len(heads) in (2, 3) and all(
        r[-1][0] and text_len(r[-1][1]) <= PAIR_PRICE_MAX
        and all(not c[0] and text_len(c[1]) <= PAIR_DETAIL_MAX for c in r[1:-1])
        for r in rows
    )
    # in the other tables a column with long values is stacked in every row, so a column never mixes
    long_cols = set() if pair else {k for k in range(1, len(heads)) if any(text_len(r[k][1]) >= (LONG_PRICE_MIN if r[k][0] else LONG_TEXT_MIN) for r in rows)}
    out = orig
    out = out.replace('<table class="fee-table">', '<table class="fee-table" role="table" data-rows="%s">' % ("pair" if pair else "ledger"), 1)
    out = out.replace("<thead><tr>", '<thead role="rowgroup"><tr role="row">', 1).replace("<tbody>", '<tbody role="rowgroup">', 1)
    out = out.replace("<th>", '<th role="columnheader">')

    def row_sub(rm):
        i = [0]

        def cell_sub(cm):
            k = i[0]
            i[0] += 1
            label = "" if k == 0 else ' data-label="%s"%s' % (heads[k], " data-long" if k in long_cols else "")
            return '<td%s role="cell"%s>%s</td>' % (cm.group("num") or "", label, cm.group("inner"))

        return '<tr role="row">' + CELL_RE.sub(cell_sub, rm.group(1)) + "</tr>"

    a = out.index("<tbody")
    out = out[:a] + ROW_RE.sub(row_sub, out[a:])
    if strip(out) != orig:
        die("%s: internal check failed: the change to a table cannot be undone cleanly" % where)
    # no text may change: compare the text of the table with and without tags
    if re.sub(r"<[^>]+>", "", out) != re.sub(r"<[^>]+>", "", orig):
        die("%s: internal check failed: text inside a table would change" % where)
    return out, pair


def main():
    if len(sys.argv) != 2:
        die("usage: c5_apply.py <site_root>")
    root = pathlib.Path(sys.argv[1])
    css_path = root / "assets/css/site.css"
    if not css_path.is_file():
        die("%s is not a site root (assets/css/site.css is missing)" % root)

    # ---- phase 1: read and check everything, write nothing
    writes = {}
    n_tables = n_pair = n_pages = n_other = 0
    for page in sorted(root.rglob("*.html")):
        rel = page.relative_to(root).as_posix()
        if rel.startswith((".git/", "node_modules/")):
            continue
        src = page.read_text(encoding="utf8")
        if "<table" not in src:
            continue
        if "</head>" not in src:
            die("%s: no </head>" % rel)
        head_end = src.index("</head>")
        counts = [0, 0, 0]

        def sub(m):
            if m.start() < head_end:
                die("%s: a table inside <head>?" % rel)
            if not re.match(r'<table class="fee-table"[ >]', m.group(0)):
                counts[2] += 1          # not a price table: not this proposal's to touch
                return m.group(0)
            new, pair = convert(strip(m.group(0)), rel)
            counts[0] += 1
            counts[1] += 1 if pair else 0
            return new

        out = TABLE_RE.sub(sub, src)
        if out.count("<table") != counts[0] + counts[2]:
            die("%s: %d <table> tags but %d tables seen" % (rel, out.count("<table"), counts[0] + counts[2]))
        n_other += counts[2]
        if not counts[0]:
            continue
        if out[:head_end] != src[:head_end]:
            die("%s: <head> would change" % rel)
        n_tables += counts[0]
        n_pair += counts[1]
        n_pages += 1
        if out != src:
            writes[page] = out

    css = css_path.read_text(encoding="utf8")
    if "→" in CSS:
        die("an arrow character slipped into the stylesheet block")
    block = CSS_START + CSS.rstrip("\n") + "\n" + CSS_END + "\n"
    if css.count(CSS_START) > 1 or css.count(CSS_END) > 1:
        die("site.css: the C5 markers appear more than once")
    if (CSS_START in css) != (CSS_END in css):
        die("site.css: only one of the two C5 markers is present")
    if CSS_START in css:
        i = css.index(CSS_START)
        j = css.index(CSS_END, i) + len(CSS_END)
        if css[j:j + 1] == "\n":
            j += 1
        new_css = css[:i] + block + css[j:]
    else:
        if "/* ==== end approved design ==== */" not in css:
            die("site.css: the approved design block was not found; this is not the stylesheet C5 builds on")
        if ".fee-table{" not in css or ".tour-item{" not in css:
            die("site.css: .fee-table or .tour-item is missing; this is not the stylesheet C5 builds on")
        new_css = css + ("" if css.endswith("\n") else "\n") + block
    if n_tables == 0:
        die("no table found under %s" % root)

    # ---- phase 2: write
    changed = []
    for page, out in writes.items():
        page.write_text(out, encoding="utf8")
        changed.append(page.relative_to(root).as_posix())
    if new_css != css:
        css_path.write_text(new_css, encoding="utf8")
        changed.append("assets/css/site.css")
    print("c5_apply: %d price tables on %d pages (%d pair rows, %d ledger rows)%s; %s" % (
        n_tables, n_pages, n_pair, n_tables - n_pair,
        (", %d other tables left alone" % n_other) if n_other else "",
        ("changed %d files" % len(changed)) if changed else "nothing to change"))


if __name__ == "__main__":
    main()
