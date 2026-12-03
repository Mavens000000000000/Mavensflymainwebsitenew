#!/usr/bin/env python3
"""Round 2, proposal C4: reading pages on laptops.

On screens 1021 px and wider, running text keeps to one reading measure (about 68 characters a line)
on every page; the 30 reading pages (26 guides, 4 policies) set each section as number, heading and
text side by side; notes hug their text; headings wrap evenly; money columns in tables line up.

This proposal is STYLESHEET ONLY. It edits no HTML file and no script, so no word, no content order
and no <head> can change, and it cannot collide with another proposal's page edits. The one thing it
writes is its own block in assets/css/site.css between the C4 markers (replaced if present, appended
otherwise). Everything in the block sits inside @media (min-width:1021px): phones and tablets are
not touched.

Before writing, the script checks that the pages still look the way the CSS expects (fails loudly
otherwise): the approved-design block is present, every reading card is exactly
<span class="read-n">, <h2>, <p>, and every price table marks its money cells with td.num.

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
/* Laptops and desktops only (1021 px and wider, where the site's own layouts become columns).
   One measure for running text: 32em of Nunito holds 64 to 70 characters on a full line (measured).
   Cards, tables and forms keep their width. Nothing here animates. */
@media (min-width:1021px){
  :root{--measure:32em}
  /* running text: paragraphs and list items outside the banner and outside forms (no specificity, so a
     component that already sets its own width keeps it) */
  :where(main section:not(.page-hero):not(.hero)) :where(p:not(.eyebrow):not(.fact),li,dd,figcaption):not(:where(form,.wstep,.ge-step,.track-card) *){max-width:var(--measure);text-wrap:pretty}
  /* widths written on the page itself (760, 720 and 620 px) give way to the measure */
  main section:not(.page-hero):not(.hero) p[style*="max-width"]{max-width:var(--measure)!important}
  .guide-row span,.ramadan-in .lede{max-width:var(--measure)}
  .why-fact span{display:block;max-width:var(--measure)}
  /* centred text stays centred */
  main section:not(.page-hero) :is(p[style*="text-align:center"],[style*="text-align:center"]>p,.empty p){margin-left:auto;margin-right:auto}
  /* notes hug their text */
  main section :is(.pay-box,.safety-note,.pay-note,.demo-note,.legal-note):not(:where(form,.wstep,.ge-step,.track-card) *){max-width:calc(var(--measure) + 44px)}
  /* headings: even wraps */
  main section:not(.page-hero):not(.hero) :is(h2,h3){text-wrap:balance}
  /* reading pages: number, heading and text side by side, one text edge down the page */
  .article-wrap .read-sec{display:grid;grid-template-columns:auto 226px minmax(0,1fr);align-items:baseline;padding:30px 28px}
  .article-wrap .read-sec .read-n{margin-right:14px}
  .article-wrap .read-sec h2{margin:0 30px 0 0;font-size:19px;overflow-wrap:break-word}
  .article-wrap .read-sec>:not(.read-n):not(h2){grid-column:3}
  .article-wrap .read-sec p{font-size:17px}
  .article-wrap .read-sec p+p{margin-top:12px}
  /* tables: money lines up on the right under its heading; the caption sits on the reading edge */
  .fee-table:has(td.num:last-child) :is(th,td):last-child{text-align:right}
  .fee-table:has(td.num:last-child):has(td.num:nth-last-child(2)) :is(th,td):nth-last-child(2){text-align:right}
  .fee-table caption{text-align:left;font-size:13.5px;color:var(--text2);padding-bottom:8px}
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
        for t in re.findall(r'<table[^>]*>.*?</table>', s, flags=re.S):
            need('class="fee-table"' in t and 'class="num"' in t, '%s: a table is not a .fee-table with td.num cells' % rel)
            tables += 1
    need(pages == 30 and cards == 118, 'expected 118 reading cards on 30 pages, found %d on %d' % (cards, pages))
    need(tables == 49, 'expected 49 price tables, found %d' % tables)
    return pages, cards, tables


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
    changed, raw, gz = write_css(root, dry)
    print('C4: %d reading cards on %d pages and %d price tables look as expected; 0 HTML files edited; site.css %s '
          '(C4 adds %d bytes raw, %d bytes gzip -6)'
          % (cards, pages, tables, ('would change' if dry else 'written') if changed else 'unchanged', raw, gz))


if __name__ == '__main__':
    try:
        main()
    except Fail as e:
        sys.stderr.write('C4 FAILED: %s\n' % e)
        sys.exit(1)
