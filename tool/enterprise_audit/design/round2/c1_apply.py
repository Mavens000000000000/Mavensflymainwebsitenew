#!/usr/bin/env python3
"""Round 2, proposal C1: inner-page banners.

Extends the approved home banner (darker scrim, compact spacing, fact chips, one action) to every
inner banner (section.page-hero). The script only INSERTS: it never edits an existing tag, so other
round-2 proposals can still find their own anchors.

  1. One action at the end of the banner, taken from the page itself (its own WhatsApp link with the
     prepared message, its own form, or its own main button).
  2. Where the banner paragraph is longer than the banner now shows, the full paragraph is repeated
     directly below the banner (the banner copy is clamped by CSS, nothing is removed).
  3. One CSS block in assets/css/site.css between the C1 markers.

Idempotent: earlier C1 insertions are removed first, then written again; a second run changes nothing.
Fails loudly when a page does not look as expected, and then writes nothing at all.

Usage: c1_apply.py <site_root> [--dry] [--list]
"""
import html
import os
import re
import sys

ID = 'C1'
TITLE = 'Inner-page banners'
CSS_START = '/* ==== round 2 %s: %s ==== */' % (ID, TITLE)
CSS_END = '/* ==== end round 2 %s ==== */' % ID

# A banner paragraph longer than this is clamped in the banner (2 lines wide, 3 lines on a phone) and
# repeated in full below it. The clamp holds about 140 characters at most (56ch by 2 lines wide,
# 22em by 3 lines on phones), so every paragraph above the threshold really is cut at every width
# (checked by script from 320 to 1920 px) and none below it is ever clamped. 155 sits in a natural
# gap of the site's paragraph lengths: the three booking pages (147 to 153) stay whole, the nineteen
# application pages (158 to 189) are shortened alike.
LONG_LEDE = 155

WA_SVG = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M21 12a9 9 0 01-13.2 8L3 21l1.1-4.6A9 9 0 1121 12z"/>'
          '<path d="M8.5 11h.01M12 11h.01M15.5 11h.01"/></svg>')
WA_PLAIN = 'https://wa.me/923257359610'

# Pages whose own form or buttons already start directly under the banner: no banner action.
NO_ACTION = {'/404.html', '/account', '/track',
             '/book/umrah-economy-15', '/book/umrah-executive-10', '/book/umrah-vip-7'}
# Quote pages: the action is the page's own form; the label is that form's own button.
FORM_PAGES = {'/flights': 'gcFlightForm', '/hotels': 'gcHotelForm',
              '/transport': 'gcTransportForm', '/group-tickets': 'gcGroupForm'}
# Hub pages with no prepared message of their own: the plain WhatsApp link the site menu already offers.
PLAIN_WA = {'/faqs', '/visas', '/umrah-packages'}


class Fail(Exception):
    pass


def need(cond, msg):
    if not cond:
        raise Fail(msg)


def text_of(fragment):
    return re.sub(r'\s+', ' ', html.unescape(re.sub(r'<[^>]+>', '', fragment))).strip()


def clean_label(inner):
    """The page's own button label without its trailing arrow."""
    label = re.sub(r'\s+', ' ', re.sub(r'<[^>]+>', '', inner)).strip()
    label = re.sub(r'\s*(→|&rarr;|›)\s*$', '', label).strip()
    need(label and '→' not in label and '<' not in label, 'bad label %r' % label)
    return label


def strip_c1(s):
    """Remove everything an earlier run of this script inserted."""
    s = re.sub(r'\n[ \t]*<div class="hero-cta c1-cta">.*?</div>', '', s, flags=re.S)
    s = re.sub(r'\n[ \t]*<div class="hero-more" aria-hidden="true"><div class="container"><p>.*?</p></div></div>', '', s, flags=re.S)
    return s


def anchors(rest):
    """Every <a> after the banner, in page order: (attrs, href, classes, inner)."""
    out = []
    for m in re.finditer(r'<a\b([^>]*)>(.*?)</a>', rest, re.S):
        attrs = m.group(1)
        href = re.search(r'href="([^"]*)"', attrs)
        cls = re.search(r'class="([^"]*)"', attrs)
        out.append((attrs, href.group(1) if href else '', (cls.group(1) if cls else '').split(), m.group(2)))
    return out


def wa_button(href, label):
    need(href.startswith(WA_PLAIN), 'not a WhatsApp link: %s' % href)
    return '<a class="btn c1-btn" href="%s" target="_blank" rel="noopener">%s%s</a>' % (href, WA_SVG, label)


def link_button(href, label):
    return '<a class="btn c1-btn" href="%s">%s</a>' % (href, label)


def choose_action(route, rest):
    """Return (kind, html, label) for the banner action, or (None, '', '') for no action."""
    if route in NO_ACTION:
        return (None, '', '')
    A = anchors(rest)
    is_wa_text = lambda a: a[1].startswith(WA_PLAIN + '?text=')
    primary = lambda a: 'btn' in a[2] and 'btn-primary' in a[2]

    if route in FORM_PAGES:
        fid = FORM_PAGES[route]
        m = re.search(r'<form id="%s"[^>]*>(.*?)</form>' % fid, rest, re.S)
        need(m, 'form #%s not found' % fid)
        b = re.search(r'<button class="btn btn-primary" type="submit"[^>]*>(.*?)</button>', m.group(1), re.S)
        need(b, 'submit button of #%s not found' % fid)
        label = clean_label(b.group(1))
        return ('form', link_button('#' + fid, label), label)
    if route.startswith('/apply-visa/'):
        need('<div class="progress" id="avProgress"' in rest and '<form id="avForm"' in rest, 'application form not found')
        return ('form', link_button('#avProgress', 'Start your application'), 'Start your application')
    if route == '/plan':
        # the planner is the page; the label is the one the About page already uses for its link to it
        need('<div class="container wizard" id="gpWizard">' in rest, 'planner not found')
        return ('form', link_button('#gpWizard', 'Plan Your Journey'), 'Plan Your Journey')
    if route == '/visas/saudi-arabia-umrah':
        c = [a for a in A if primary(a) and a[1] == '/apply-visa/saudi-arabia-umrah']
        need(len(c) == 1, 'own application button not found')
        label = clean_label(c[0][3])
        return ('link', link_button(c[0][1], label), label)
    if route == '/about':
        c = [a for a in A if primary(a) and a[1] == '/plan']
        need(len(c) == 1, 'own /plan button not found')
        label = clean_label(c[0][3])
        return ('link', link_button('/plan', label), label)
    if route in PLAIN_WA:
        return ('wa-plain', wa_button(WA_PLAIN, 'WhatsApp us'), 'WhatsApp us')
    if route == '/destinations':
        c = [a for a in A if is_wa_text(a)]
        need(len(c) == 1 and 'custom%20trip%20plan' in c[0][1], 'prepared trip-plan message not found')
        return ('wa', wa_button(c[0][1], 'WhatsApp us'), 'WhatsApp us')
    if route == '/contact':
        c = [a for a in A if is_wa_text(a) and clean_label(a[3]) == 'Plan my trip on WhatsApp']
        need(len(c) == 1, 'own WhatsApp link not found')
        return ('wa', wa_button(c[0][1], 'Plan my trip on WhatsApp'), 'Plan my trip on WhatsApp')
    if route.startswith('/destinations/'):
        c = [a for a in A if is_wa_text(a) and 'btn' in a[2] and clean_label(a[3]) == 'Plan on WhatsApp']
        need(len(c) >= 1, 'own "Plan on WhatsApp" button not found')
        return ('wa', wa_button(c[0][1], 'Plan on WhatsApp'), 'Plan on WhatsApp')
    if route in ('/package/umrah-economy-15', '/package/umrah-executive-10', '/package/umrah-vip-7'):
        c = [a for a in A if primary(a) and a[1] == '/book/' + route.split('/')[-1]]
        need(len(c) >= 1, 'own booking button not found')
        label = clean_label(c[0][3])
        return ('link', link_button(c[0][1], label), label)
    # every other page: its first main WhatsApp button that carries the page's prepared message
    c = [a for a in A if primary(a) and is_wa_text(a)]
    need(len(c) >= 1, 'no main WhatsApp button with a prepared message')
    label = clean_label(c[0][3])
    if route == '/services':
        # 39 characters do not fit one line on a phone; /tours uses the same sentence without the last two words
        need(label == 'Talk to a travel consultant on WhatsApp', 'unexpected /services label %r' % label)
        label = 'Talk to a travel consultant'
    return ('wa', wa_button(c[0][1], label), label)


def process(route, s):
    s = strip_c1(s)
    # one banner per page carries the h1 (the news page also holds a second, script-filled banner
    # for a single announcement: that one has no h1 and gets the CSS only)
    spans = []
    for m in re.finditer(r'<section class="page-hero"', s):
        e = s.index('</section>', m.start())
        if '<h1' in s[m.start():e]:
            spans.append((m.start(), e))
    need(len(spans) == 1, 'expected exactly one banner with an h1, found %d' % len(spans))
    i, j = spans[0]
    hero = s[i:j]
    need(hero.count('<div class="hero-in">') == 1, 'banner inner block not found')
    need(hero.count('<h1') == 1, 'expected one h1 in the banner')
    ledes = re.findall(r'<p class="lede"[^>]*>(.*?)</p>', hero, re.S)
    need(len(ledes) == 1, 'expected one banner paragraph')
    need('hero-cta' not in hero, 'banner already has an action row')
    # the inner block is the last <div> of the banner; an optional photo credit <span> follows it
    tail = re.search(r'\n([ \t]*)</div>(\s*<span class="hero-credit">[^<]*</span>)?\s*$', hero)
    need(tail, 'unexpected banner ending')
    main_end = s.index('</main>')
    rest = s[j:main_end]

    kind, button, label = choose_action(route, rest)
    out_hero = hero
    if kind:
        indent = tail.group(1) + '  '
        cta = '\n%s<div class="hero-cta c1-cta">%s</div>' % (indent, button)
        out_hero = hero[:tail.start()] + cta + hero[tail.start():]

    lede_html = ledes[0].strip()
    lede_len = len(text_of(lede_html))
    more = ''
    if lede_len > LONG_LEDE:
        need('<a' not in lede_html and ' id="' not in lede_html, 'banner paragraph holds a link or an id')
        more = '\n  <div class="hero-more" aria-hidden="true"><div class="container"><p>%s</p></div></div>' % lede_html
    s = s[:i] + out_hero + '</section>' + more + s[j + len('</section>'):]
    return s, kind, label, lede_len, bool(more)


CSS = r'''
/* Extends the approved home banner (p-hero) to every inner banner: the same darker scrim, compact
   spacing, fact chips and white action button. Insert-only: .c1-cta, .c1-btn and .hero-more are new. */
.page-hero .hero-scrim{background:linear-gradient(100deg,rgba(5,16,31,.92) 0%,rgba(10,27,51,.82) 46%,rgba(16,39,72,.42) 100%)}
.page-hero .hero-in{padding:56px 24px 62px}
.page-hero .crumb{color:rgba(255,255,255,.88);white-space:nowrap;overflow:hidden;text-overflow:ellipsis;padding:12px 0;margin:-12px 0}
.page-hero .crumb a{display:inline-block;padding:12px 0;margin:-12px 0}
.page-hero .eyebrow{color:var(--gold300)}
.page-hero h1{font-size:clamp(32px,3.6vw,48px);line-height:1.06;max-width:28ch;text-wrap:balance;overflow-wrap:break-word}
.page-hero .lede{max-width:56ch;font-size:18px;line-height:1.6;color:rgba(255,255,255,.95)}
/* a long paragraph is shortened in the banner only where its full text follows directly below */
.page-hero:has(+ .hero-more) .lede{display:-webkit-box;-webkit-box-orient:vertical;-webkit-line-clamp:2;line-clamp:2;overflow:hidden}
.page-hero .hero-facts{gap:8px;margin-top:20px}
.page-hero .hero-facts span{background:rgba(5,16,31,.42);border:1px solid rgba(255,255,255,.26);border-radius:12px;padding:8px 14px;font-size:14px;line-height:1.4;backdrop-filter:blur(6px);-webkit-backdrop-filter:blur(6px)}
.page-hero .hero-cta{margin-top:24px}
/* the action joins the banner's existing entrance after the chips, not before them */
.hero-in>.c1-cta{animation-delay:.24s}
.c1-btn{background:#fff;color:var(--ink800);border-color:#fff;gap:10px;white-space:nowrap;touch-action:manipulation;-webkit-tap-highlight-color:rgba(14,123,218,.18)}
.c1-btn svg{width:20px;height:20px;flex:none;fill:none;stroke:var(--wa);stroke-width:2.2;stroke-linecap:round;stroke-linejoin:round}
.c1-btn:hover{background:var(--gold100);border-color:var(--gold100)}
.page-hero .hero-credit{top:auto;bottom:14px;right:24px;font-size:11px;color:rgba(255,255,255,.92);background:rgba(5,16,31,.78)}
.hero-more{background:var(--surface);border-bottom:1px solid var(--line)}
.hero-more p{max-width:70ch;padding:22px 0;font-size:17px;line-height:1.7;color:var(--text2);text-wrap:pretty}
/* a banner action that jumps to the page's own form lands below the fixed header, with the form's title in view */
#avProgress,#gpWizard{scroll-margin-top:96px}
#gcFlightForm,#gcHotelForm,#gcTransportForm,#gcGroupForm{scroll-margin-top:190px}
/* tablets: text reaches further across the photograph, so the scrim stays dark further right */
@media (min-width:641px) and (max-width:1020px){
  .page-hero .hero-scrim{background:linear-gradient(100deg,rgba(5,16,31,.92) 0%,rgba(10,27,51,.86) 60%,rgba(16,39,72,.66) 100%)}
  .page-hero .hero-in{padding:44px 24px 58px}
}
@media (max-width:640px){
  .page-hero .hero-scrim{background:linear-gradient(180deg,rgba(5,16,31,.78) 0%,rgba(5,16,31,.84) 55%,rgba(10,27,51,.92) 100%)}
  .page-hero .hero-in{padding:18px 20px 28px}
  .page-hero h1{font-size:clamp(26px,7.4vw,28px);line-height:1.1;max-width:none}
  .page-hero .lede{font-size:16px;line-height:1.5;max-width:22em;margin-top:10px}
  .page-hero:has(+ .hero-more) .lede{-webkit-line-clamp:3;line-clamp:3}
  .page-hero .eyebrow{font-size:11px;letter-spacing:2.4px}
  .page-hero .hero-facts{gap:6px;margin-top:14px}
  .page-hero .hero-facts span{padding:6px 10px;font-size:13px}
  .page-hero .hero-cta{margin-top:16px}
  .page-hero .c1-btn{width:100%;padding:0 12px}
  /* the photo credit leaves the corner and sits in the flow under the action, so a long credit can wrap */
  .page-hero .hero-credit{position:relative;display:block;right:auto;bottom:auto;margin:-14px 20px 10px;padding:0;background:none;border-radius:0;text-align:right;line-height:1.4}
  /* package pages keep their fixed price bar with its own Enquire button on phones */
  body.page-detail .page-hero .hero-cta{display:none}
  .hero-more p{padding:16px 0;font-size:16px;line-height:1.65}
}
/* very short phones (320 by 568): the action moves above the chips so it stays in the first screen */
@media (max-width:640px) and (max-height:600px){
  .page-hero .hero-in{display:flex;flex-direction:column;padding-top:14px;padding-bottom:20px}
  .page-hero .lede{font-size:15px;line-height:1.45}
  .page-hero .hero-cta{order:1}
  .page-hero .hero-facts{order:2}
}
@media (max-width:360px){
  .page-hero .hero-in{padding-left:16px;padding-right:16px}
  .page-hero .hero-credit{margin-left:16px;margin-right:16px}
  .page-hero .c1-btn{font-size:15px;padding:0 8px;gap:8px}
}
'''


def write_css(root, dry):
    path = os.path.join(root, 'assets', 'css', 'site.css')
    css = open(path, encoding='utf-8').read()
    need('/* ==== end approved design ==== */' in css, 'approved design block not found in site.css')
    block = CSS_START + CSS.rstrip('\n') + '\n' + CSS_END
    if CSS_START in css:
        need(css.count(CSS_START) == 1 and css.count(CSS_END) == 1, 'C1 markers are not unique')
        a = css.index(CSS_START)
        b = css.index(CSS_END) + len(CSS_END)
        new = css[:a] + block + css[b:]
    else:
        new = css.rstrip('\n') + '\n' + block + '\n'
    if new != css and not dry:
        open(path, 'w', encoding='utf-8').write(new)
    return new != css, len(block.encode('utf-8'))


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    dry = '--dry' in sys.argv
    show = '--list' in sys.argv
    if len(args) != 1:
        sys.exit(__doc__)
    root = os.path.abspath(args[0])
    need(os.path.isfile(os.path.join(root, 'assets', 'css', 'site.css')), 'not a site root: %s' % root)
    pages = []
    for d, _dirs, files in os.walk(root):
        if os.sep + '.git' in d:
            continue
        for f in files:
            if f.endswith('.html'):
                pages.append(os.path.join(d, f))
    pages.sort()
    changed = 0
    writes = []
    stats = {'banners': 0, 'actions': 0, 'more': 0}
    kinds = {}
    for p in pages:
        s = open(p, encoding='utf-8').read()
        if '<section class="page-hero"' not in s:
            continue
        rel = '/' + os.path.relpath(p, root).replace(os.sep, '/')
        route = rel[:-len('/index.html')] if rel.endswith('/index.html') else rel
        try:
            new, kind, label, lede_len, more = process(route, s)
        except Fail as e:
            sys.exit('C1 FAILED on %s: %s' % (route, e))
        stats['banners'] += 1
        stats['actions'] += 1 if kind else 0
        stats['more'] += 1 if more else 0
        kinds[kind or 'none'] = kinds.get(kind or 'none', 0) + 1
        if show:
            print('%-44s %-9s %-34s intro %3d%s' % (route, kind or '-', label, lede_len, ' +full text below' if more else ''))
        if new != s:
            changed += 1
            writes.append((p, new))
    # nothing is written until every page has passed its checks
    css_changed, css_bytes = write_css(root, dry)
    if not dry:
        for p, new in writes:
            open(p, 'w', encoding='utf-8').write(new)
    print('C1: %d banners, %d with an action %s, %d with the full paragraph below; %d pages %s; site.css %s (C1 block %d bytes)'
          % (stats['banners'], stats['actions'], kinds, stats['more'], changed,
             'would change' if dry else 'changed', 'changed' if css_changed else 'unchanged', css_bytes))


if __name__ == '__main__':
    try:
        main()
    except Fail as e:
        sys.exit('C1 FAILED: %s' % e)
