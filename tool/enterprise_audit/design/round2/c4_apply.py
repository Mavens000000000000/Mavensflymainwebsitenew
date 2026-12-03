#!/usr/bin/env python3
"""Round 2, proposal C4: reading pages on laptops.

On screens 1021 px and wider every page except the home page gets ONE reading column, 34rem (544 px),
set once in the stylesheet: running text is 17 px and never wider than the column (64 to 70 characters
a line); simple price tables, notes and question cards take the same width; inside a column that is
already narrower than 40rem nothing is capped and the 17 px size alone brings the line to length.
The 30 reading pages (26 guides, 4 policies) set each section as heading and text side by side.

What the script writes:
  1. its own block in assets/css/site.css between the C4 markers (replaced if present, appended
     otherwise). Everything in the block sits inside @media (min-width:1021px), is scoped off the
     home page (body[data-page-key="home"]) and never applies inside a page another proposal owns
     ([data-r2]).
  2. one non-breaking space before the dash in 21 headings (1 policy heading, 1 step heading on the
     Lahore page, the same sub-heading on 19 visa pages), so the heading never starts a line with a
     dash. Each heading is asserted exactly; no word changes; <head> is not touched.
No script is edited, nothing else in any HTML file is edited.

Before writing, the script checks that the pages still look the way the CSS expects (fails loudly
otherwise, and then writes nothing): the approved-design block is present, every reading card is
exactly <span class="read-n">, <h2>, <p>, and each of the 49 .fee-table price tables has td.num money
cells (attributes or tables added by other proposals are tolerated).

Idempotent: a second run changes nothing.

Usage: c4_apply.py <site_root> [--dry]
"""
import glob
import gzip
import os
import re
import sys

ID = 'C4'
TITLE = 'Reading pages on laptops'
CSS_START = '/* ==== round 2 %s: %s ==== */' % (ID, TITLE)
CSS_END = '/* ==== end round 2 %s ==== */' % ID

CSS = r'''
/* Laptops and desktops only (1021 px and wider), never the home page, never a page another proposal
   owns ([data-r2]). ONE reading column, set once: 34rem (544 px) = 32em of the 17 px reading size =
   64 to 70 characters of Nunito on a full line. Text, simple price tables, notes and question cards
   take that width. In a column already narrower than 40rem (the side-by-side pages) nothing is
   capped: the 17 px size alone brings the line to length. Nothing here animates. */
@media (min-width:1021px){
  :root{--col:34rem}
  /* no text runs wider than the column (no specificity: a component's own width still wins) */
  :where(body:not([data-page-key=home]) main section:not(.page-hero,.hero,[data-r2] *)) :where(p:not(.eyebrow,.fact),li,dd,figcaption):not(:where(form,.wstep,.ge-step,.track-card,.filters,.detail-grid,.office-grid,.contact-grid,#svRates) *){max-width:var(--col);text-wrap:pretty}
  /* widths written on the page itself give way; centred text stays centred */
  body:not([data-page-key=home]) main section:not(.page-hero,.hero,[data-r2] *) p[style*="max-width"]{max-width:var(--col)!important}
  body:not([data-page-key=home]) main section:not(.page-hero,.hero,[data-r2] *) :is(p[style*="text-align:center"],[style*="text-align:center"]>p,.empty p){margin-left:auto;margin-right:auto}
  /* reading size: paragraphs and list items standing on the page itself (not in a card, table, form,
     caption or small print) are 17 px; the sub-heading above them keeps its step (21 px) */
  body:not([data-page-key=home]) main section:not(.page-hero,.hero,[data-r2] *) :is(.container,.container>div:not([class],[style*=background]),.section-head,.hub-cat,:is(.detail-grid,.office-grid,.contact-grid)>div:not([class]))>p:is(.lede,:not([class])):is([style*="font-size:15"],:not([style*="font-size"])),
  body:not([data-page-key=home]) main section:not(.page-hero,.hero,[data-r2] *) :is(.container,.container>div:not([class],[style*=background]),.section-head,.hub-cat,:is(.detail-grid,.office-grid,.contact-grid)>div:not([class]))>:is(ul,ol):not([class])>li{font-size:17px!important;line-height:1.55!important}
  body:not([data-page-key=home]) main section:not(.page-hero,.hero,[data-r2] *) :is(.container,.container>div:not([class],[style*=background]),.section-head,.hub-cat,:is(.detail-grid,.office-grid,.contact-grid)>div:not([class]))>h3{font-size:21px}
  /* a banner intro that proposal C1 moves below the banner is reading text like any other */
  body:not([data-page-key=home]) main .page-hero+div:not([data-r2] *) p{max-width:var(--col);font-size:17px;line-height:1.55}
  /* boxes with an edge share the column: notes and question cards... */
  body:not([data-page-key=home]) main section:not(.page-hero,.hero,[data-r2] *) :is(.pay-box,.safety-note,.pay-note,.demo-note,.legal-note,.faq details):not(:where(form,.wstep,.ge-step,.track-card,.filters,.detail-grid,.office-grid,.contact-grid,.article-wrap) *){max-width:var(--col)}
  /* ...and price tables of two or three columns (wider only when their own lines need the room) */
  body:not([data-page-key=home]) main section:not(.page-hero,.hero,[data-r2] *) .fee-table:has(td.num:last-child):not(:has(th:nth-child(4)),:where(.detail-grid,.table-scroll) *){width:auto;min-width:min(100%,var(--col))}
  /* questions and answers at the reading size */
  body:not([data-page-key=home]) main section:not(.page-hero,.hero,[data-r2] *) .faq :is(summary,details>p){font-size:17px;line-height:1.55}
  /* headings: even wraps; a very long section heading folds into two lines instead of running the page's width */
  body:not([data-page-key=home]) main section:not(.page-hero,.hero,[data-r2] *) :is(h2,h3){text-wrap:balance}
  body:not([data-page-key=home]) main section:not(.page-hero,.hero,[data-r2] *) :is(.container,.section-head,.hub-cat,.faq)>h2{max-width:58rem}
  /* guides and policies: heading beside its text, one text edge down the page (the number badge is
     not shown here; phones keep it). The policy note lines up with the cards under it. */
  .article-wrap :is(.read-sec,.legal-note){display:grid;grid-template-columns:minmax(0,1fr) var(--col);column-gap:24px;align-items:baseline;max-width:none}
  .article-wrap .read-sec{padding:30px 28px}
  .article-wrap .legal-note{padding:14px 28px}
  .article-wrap .read-n{display:none}
  .article-wrap .read-sec h2{margin:0;font-size:21px;overflow-wrap:break-word}
  .article-wrap .read-sec p{font-size:17px;line-height:1.55}
  /* tables: money lines up on the right under its heading; the caption sits on the reading edge */
  body:not([data-page-key=home]) main section:not(.page-hero,.hero,[data-r2] *) .fee-table:has(td.num:last-child) :is(th,td):last-child,
  body:not([data-page-key=home]) main section:not(.page-hero,.hero,[data-r2] *) .fee-table:has(td.num:last-child):has(td.num:nth-last-child(2)) :is(th,td):nth-last-child(2){text-align:right}
  body:not([data-page-key=home]) main section:not(.page-hero,.hero,[data-r2] *) .fee-table caption{text-align:left;font-size:13.5px;color:var(--text2);padding-bottom:8px}
}
'''


class Fail(Exception):
    pass


def need(cond, msg):
    if not cond:
        raise Fail(msg)


def check_pages(root):
    """The CSS relies on these shapes. Stop if a page no longer has them."""
    cards = pages = tables = 0
    for path in sorted(glob.glob(os.path.join(root, '**', '*.html'), recursive=True)):
        if os.sep + '.git' + os.sep in path:
            continue
        rel = os.path.relpath(path, root)
        s = open(path, encoding='utf-8').read()
        found = re.findall(r'<article class="read-sec">(.*?)</article>', s, flags=re.S)
        need(s.count('class="read-sec"') == len(found), '%s: a reading card is not an <article class="read-sec">' % rel)
        for inner in found:
            need(re.fullmatch(r'\s*<span class="read-n">\d\d</span>\s*<h2>[^<]+(?:<[^>]+>[^<]*)*</h2>\s*<p>.*?</p>\s*', inner, flags=re.S)
                 and inner.count('<p') == 1 and inner.count('<h2') == 1,
                 '%s: a reading card is not number, heading, one paragraph' % rel)
            cards += 1
        if found:
            pages += 1
            need('<div class="article-wrap">' in s, '%s: reading cards outside .article-wrap' % rel)
        # the site's own price tables (another proposal may add attributes to them, or a table of its own)
        for t in re.findall(r'<table\b[^>]*\bclass="fee-table"[^>]*>.*?</table>', s, flags=re.S):
            need(re.search(r'<td\b[^>]*\bclass="num"', t), '%s: a price table has no td.num money cell' % rel)
            tables += 1
    need(pages == 30 and cards == 118, 'expected 118 reading cards on 30 pages, found %d on %d' % (cards, pages))
    need(tables == 49, 'expected 49 price tables, found %d' % tables)
    return pages, cards, tables


# One non-breaking space before the dash, so a wrapped heading never starts a line with the dash.
# (file, tag, exact heading text today). The words do not change.
NBSP_HEADINGS = [('info/refund-policy/index.html', 'h2', 'Cancellation by you — the 15-day rule'),
                 ('umrah-packages/lahore/index.html', 'h3', 'Passports by courier — or in person')] + [
    ('visas/%s/index.html' % c, 'h3', 'Common refusal reasons — and how we avoid them') for c in (
        'azerbaijan canada china egypt france germany greece indonesia italy malaysia qatar schengen '
        'singapore spain thailand turkey uae united-kingdom united-states').split()]


def plan_headings(root):
    """Returns [(path, new_text)] for the files that still need the edit. Asserts every heading first."""
    out = []
    for rel, tag, text in NBSP_HEADINGS:
        path = os.path.join(root, rel)
        need(os.path.isfile(path), '%s: file not found' % rel)
        s = open(path, encoding='utf-8').read()
        old = '<%s>%s</%s>' % (tag, text, tag)
        new = old.replace(' — ', '&nbsp;— ')
        need(old.count(' — ') == 1, 'heading %r does not have exactly one dash' % text)
        n_old, n_new = s.count(old), s.count(new)
        need(n_old + n_new == 1, '%s: expected the heading %r exactly once, found %d' % (rel, text, n_old + n_new))
        head_end = s.index('</head>')
        need(s.index(old if n_old else new) > head_end, '%s: the heading match is inside <head>' % rel)
        if n_old:
            out.append((path, s.replace(old, new)))
    return out


def write_css(root, dry):
    path = os.path.join(root, 'assets', 'css', 'site.css')
    css = open(path, encoding='utf-8').read()
    need('/* ==== approved design, December 2026 (B1 to B5) ==== */' in css
         and '/* ==== end approved design ==== */' in css, 'approved design block not found in site.css')
    for sel in ('.article-wrap{max-width:860px', '.read-sec{', '.read-n{', '.fee-table{', '.pay-box{', '.legal-note{', '--wrap:1160px'):
        need(sel in css, 'site.css no longer has %r' % sel)
    block = CSS_START + CSS.rstrip('\n') + '\n' + CSS_END
    if CSS_START in css:
        need(css.count(CSS_START) == 1 and css.count(CSS_END) == 1, 'C4 markers are not unique')
        a = css.index(CSS_START)
        b = css.index(CSS_END) + len(CSS_END)
        new = css[:a] + block + css[b:]
    else:
        need(CSS_END not in css, 'C4 end marker without a start marker')
        new = css + ('' if css.endswith('\n') else '\n') + block + '\n'
    changed = new != css
    if changed and not dry:
        open(path, 'w', encoding='utf-8').write(new)
    # bytes this proposal adds: the stylesheet with the block against the stylesheet without it
    a = new.index(CSS_START)
    b = new.index(CSS_END) + len(CSS_END)
    without = new[:a] + new[b:].lstrip('\n')
    raw = len(new.encode()) - len(without.encode())
    gz = len(gzip.compress(new.encode(), 6)) - len(gzip.compress(without.encode(), 6))
    return changed, raw, gz


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    dry = '--dry' in sys.argv
    need(len(args) == 1, 'usage: c4_apply.py <site_root> [--dry]')
    root = args[0]
    need(os.path.isfile(os.path.join(root, 'assets', 'css', 'site.css')), 'not a site root: %s' % root)
    pages, cards, tables = check_pages(root)
    todo = plan_headings(root)          # every assertion runs before anything is written
    changed, raw, gz = write_css(root, True)
    if not dry:
        for path, text in todo:
            open(path, 'w', encoding='utf-8').write(text)
        write_css(root, False)
    print('C4: %d reading cards on %d pages and %d price tables look as expected; headings: %d of %d %s; site.css %s '
          '(C4 adds %d bytes raw, %d bytes gzip -6)'
          % (cards, pages, tables, len(todo), len(NBSP_HEADINGS), 'would be edited' if dry else 'edited now',
             ('would change' if dry else 'written') if changed else 'unchanged', raw, gz))


if __name__ == '__main__':
    try:
        main()
    except Fail as e:
        sys.stderr.write('C4 FAILED: %s\n' % e)
        sys.exit(1)
