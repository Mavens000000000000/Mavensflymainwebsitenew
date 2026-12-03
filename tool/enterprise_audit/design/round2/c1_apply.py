#!/usr/bin/env python3
"""Round 2, proposal C1: inner-page banners.

Extends the approved home banner (darker scrim, compact spacing, fact chips, one action) to every
inner banner (section.page-hero). Every edit is small, asserted and reversible:

  1. One action at the end of the banner (146 pages): the page's own WhatsApp link with its prepared
     message, its own form, or its own main link. The visible label comes from a short fixed list.
  2. A banner paragraph longer than LONG_LEDE characters is MOVED (the same element, with its id) to
     directly below the banner. One copy, nothing clamped, nothing hidden.
  3. Fact chips: a chip that repeats the small label above the headline is marked (hidden by CSS);
     a chip much longer than the others is marked so that phones show it last.
  4. Breadcrumb: the current-page item is wrapped so phones can end the trail at the parent page.
  5. Headlines: the space before a dash or an ampersand becomes a non-breaking space.
  6. /contact: the phone-number chip becomes the tel: link the page already uses.
  7. One CSS block in assets/css/site.css between the C1 markers.

Pages owned by another proposal (a data-r2 attribute between <main> and the banner, or a banner that
carries a second class) are left exactly as they are; the CSS still styles their banner.

Idempotent: earlier C1 edits are undone first, then written again; a second run changes nothing.
Fails loudly when a page does not look as expected, and then writes nothing at all.

Usage: c1_apply.py <site_root> [--dry] [--list] [--undo]
"""
import html
import os
import re
import sys

ID = 'C1'
TITLE = 'Inner-page banners'
CSS_START = '/* ==== round 2 %s: %s ==== */' % (ID, TITLE)
CSS_END = '/* ==== end round 2 %s ==== */' % ID

# A banner paragraph longer than this moves below the banner. 155 sits in a natural gap of the site's
# paragraph lengths: every paragraph up to it fits the banner in three lines on a laptop.
LONG_LEDE = 155

WA_SVG = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M21 12a9 9 0 01-13.2 8L3 21l1.1-4.6A9 9 0 1121 12z"/>'
          '<path d="M8.5 11h.01M12 11h.01M15.5 11h.01"/></svg>')
WA_PLAIN = 'https://wa.me/923257359610'
TEL = 'tel:+923257359610'

# The three WhatsApp labels (each already on the site), chosen by page type.
L_APPLY = 'Apply on WhatsApp'
L_QUOTE = 'Get a quote on WhatsApp'
L_PLAIN = 'WhatsApp us'

# No banner action: the page's own form or buttons start directly under the banner, the page is for
# reading (policies, reviews), or it is a package page (its own summary card and price bar act).
NO_ACTION = {'/404.html', '/account', '/track', '/reviews',
             '/book/umrah-economy-15', '/book/umrah-executive-10', '/book/umrah-vip-7',
             '/info/payment-methods', '/info/privacy-policy', '/info/refund-policy', '/info/terms-and-conditions'}
# Quote pages: the action is the page's own form; the label is that form's own button.
FORM_PAGES = {'/flights': 'gcFlightForm', '/hotels': 'gcHotelForm',
              '/transport': 'gcTransportForm', '/group-tickets': 'gcGroupForm'}
# Hub pages with no prepared message of their own: the plain WhatsApp link the site menu already offers.
PLAIN_WA = {'/faqs', '/visas', '/umrah-packages'}
VISA_SERVICES = {'/umrah-visa-assistance', '/services/visit-visas', '/services/umrah-visa-assistance'}
QUOTE_PAGES = {'/umrah-cost-from-pakistan', '/ramadan-umrah-packages-2027'}
QUOTE_PREFIXES = ('/umrah-packages/', '/travel-agency-in-', '/destinations/', '/services/')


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


def sentence_case(label):
    """Capital letters only: 'Plan Your Journey' becomes 'Plan your journey'."""
    words = label.split(' ')
    return ' '.join([words[0]] + [w.lower() if w.istitle() else w for w in words[1:]])


def banner_span(s):
    """(start, end) of the one banner that carries the h1, or None when another proposal owns the page."""
    spans = []
    for m in re.finditer(r'<section class="page-hero([^"]*)"', s):
        e = s.index('</section>', m.start())
        if '<h1' in s[m.start():e]:
            spans.append((m.start(), e, m.group(1)))
    need(len(spans) == 1, 'expected exactly one banner with an h1, found %d' % len(spans))
    i, j, extra = spans[0]
    main = s.rfind('<main', 0, i)
    need(main >= 0, 'banner is not inside <main>')
    if extra.strip() or re.search(r'\sdata-r2="', s[main:i]):
        return None
    return i, j


# ---------------------------------------------------------------- undo

def undo(s):
    """Remove everything an earlier run of this script wrote. undo(apply(page)) == page."""
    span = banner_span(s)
    if span is None:
        return s
    i, j = span
    hero, rest = s[i:j], s[j:]
    hero = re.sub(r'\n[ \t]*<div class="hero-cta c1-cta">.*?</div>', '', hero, flags=re.S)
    hero = hero.replace(' class="c1-dup"', '').replace(' class="c1-long"', '')
    hero = re.sub(r'<span class="c1-here">(.*?)</span>(?=\s*(?:<span class="live-url"|</p>))', r'\1', hero, flags=re.S)
    hero = re.sub(r'<a class="c1-tel" href="[^"]*">(.*?)</a>', r'\1', hero, flags=re.S)
    hero = re.sub(r'(<h1(?![^>]*\sid=)[^>]*>)(.*?)(</h1>)', lambda m: m.group(1) + m.group(2).replace('&nbsp;', ' ') + m.group(3), hero, flags=re.S)
    m = re.match(r'</section>\n[ \t]*<div class="c1-intro">(<p class="lede"[^>]*>.*?</p>)</div>', rest, re.S)
    if m:
        h = re.search(r'\n([ \t]*)<h1[^>]*>.*?</h1>\n', hero, re.S)
        need(h, 'cannot put the paragraph back: h1 line not found')
        hero = hero[:h.end()] + h.group(1) + m.group(1) + '\n' + hero[h.end():]
        rest = '</section>' + rest[m.end():]
    return s[:i] + hero + rest


# ---------------------------------------------------------------- the action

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
    generic = ' data-r2-generic' if label == L_PLAIN else ''
    return '<a class="btn btn-wa c1-btn" href="%s" target="_blank" rel="noopener"%s>%s%s</a>' % (href, generic, WA_SVG, label)


def link_button(href, label):
    return '<a class="btn c1-btn" href="%s">%s</a>' % (href, label)


def wa_label(route):
    if route.startswith('/visas/') or route in VISA_SERVICES:
        return L_APPLY
    if route in QUOTE_PAGES or route.startswith(QUOTE_PREFIXES):
        return L_QUOTE
    return L_PLAIN


def choose_action(route, rest):
    """Return (kind, html, label) for the banner action, or (None, '', '') for no action."""
    if route in NO_ACTION or route.startswith('/package/'):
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
        label = sentence_case(clean_label(b.group(1)))
        return ('form', link_button('#' + fid, label), label)
    if route.startswith('/apply-visa/'):
        need('<div class="progress" id="avProgress"' in rest and '<form id="avForm"' in rest, 'application form not found')
        return ('form', link_button('#avProgress', 'Start your application'), 'Start your application')
    if route == '/plan':
        # the planner is the page; the label is the one the About page already uses for its link to it
        need('<div class="container wizard" id="gpWizard">' in rest, 'planner not found')
        return ('form', link_button('#gpWizard', 'Plan your journey'), 'Plan your journey')
    if route == '/visas/saudi-arabia-umrah':
        c = [a for a in A if primary(a) and a[1] == '/apply-visa/saudi-arabia-umrah']
        need(len(c) == 1, 'own application button not found')
        label = sentence_case(clean_label(c[0][3]))
        return ('link', link_button(c[0][1], label), label)
    if route == '/about':
        c = [a for a in A if primary(a) and a[1] == '/plan']
        need(len(c) == 1, 'own /plan button not found')
        label = sentence_case(clean_label(c[0][3]))
        need(label == 'Plan your journey', 'unexpected /about label %r' % label)
        return ('link', link_button('/plan', label), label)
    if route in PLAIN_WA:
        return ('wa-plain', wa_button(WA_PLAIN, L_PLAIN), L_PLAIN)
    label = wa_label(route)
    if route == '/destinations':
        c = [a for a in A if is_wa_text(a)]
        need(len(c) == 1 and 'custom%20trip%20plan' in c[0][1], 'prepared trip-plan message not found')
    elif route == '/contact':
        c = [a for a in A if is_wa_text(a) and clean_label(a[3]) == 'Plan my trip on WhatsApp']
        need(len(c) == 1, 'own WhatsApp link not found')
    elif route.startswith('/destinations/'):
        c = [a for a in A if is_wa_text(a) and 'btn' in a[2] and clean_label(a[3]) == 'Plan on WhatsApp']
        need(len(c) >= 1, 'own "Plan on WhatsApp" button not found')
    else:
        # every other page: its first main WhatsApp button that carries the page's prepared message
        c = [a for a in A if primary(a) and is_wa_text(a)]
        need(len(c) >= 1, 'no main WhatsApp button with a prepared message')
    return ('wa', wa_button(c[0][1], label), label)


# ---------------------------------------------------------------- chips

def chip_rows(widths, avail, gap=6):
    rows, x = 1, 0
    for w in widths:
        w = min(w, avail)
        if x == 0:
            x = w
        elif x + gap + w <= avail:
            x += gap + w
        else:
            rows, x = rows + 1, w
    return rows


def mark_chips(hero):
    """Mark the chip that repeats the small label, and the chip that phones should show last."""
    f = re.search(r'(<div class="hero-facts">)(.*?)(</div>)', hero, re.S)
    if not f:
        return hero, False, False
    chips = re.findall(r'<span([^>]*)>(.*?)</span>', f.group(2), re.S)
    need(''.join('<span%s>%s</span>' % c for c in chips) == f.group(2), 'unexpected markup between the fact chips')
    need(all('class=' not in a and '<' not in t for a, t in chips), 'unexpected fact chip')
    cls = [''] * len(chips)
    eyebrow = re.search(r'<p class="eyebrow"[^>]*>(.*?)</p>', hero, re.S)
    if eyebrow and chips and text_of(chips[0][1]).lower() == text_of(eyebrow.group(1)).lower():
        cls[0] = 'c1-dup'
    shown = [k for k in range(len(chips)) if not cls[k]]
    # estimated chip width on a phone: 13 px bold Nunito, 8 px side padding, 1 px border
    est = {k: 6.6 * len(text_of(chips[k][1])) + 18 for k in shown}
    if len(shown) >= 2:
        longest = max(shown, key=lambda k: est[k])
        if longest != shown[-1]:
            moved = [k for k in shown if k != longest] + [longest]
            now = [chip_rows([est[k] for k in shown], a) for a in (328, 350)]
            then = [chip_rows([est[k] for k in moved], a) for a in (328, 350)]
            if all(t <= n for t, n in zip(then, now)) and then != now:
                cls[longest] = 'c1-long'
    out = ''.join('<span%s%s>%s</span>' % (a, ' class="%s"' % c if c else '', t) for (a, t), c in zip(chips, cls))
    return hero[:f.start(2)] + out + hero[f.end(2):], 'c1-dup' in cls, 'c1-long' in cls


# ---------------------------------------------------------------- one page

def process(route, s):
    if banner_span(s) is None:
        return s, 'owned', '', 0, False, {}
    s = undo(s)
    i, j = banner_span(s)
    hero = s[i:j]
    need('c1-' not in hero and '&nbsp;' not in hero and ' ' not in hero, 'banner holds unexpected C1 or no-break markup')
    need(hero.count('<div class="hero-in">') == 1, 'banner inner block not found')
    need(hero.count('<h1') == 1, 'expected one h1 in the banner')
    need('hero-cta' not in hero, 'banner already has an action row')
    # the inner block is the last <div> of the banner; an optional photo credit <span> follows it
    need(re.search(r'\n[ \t]*</div>(\s*<span class="hero-credit">[^<]*</span>)?\s*$', hero), 'unexpected banner ending')
    rest = s[j:s.index('</main>')]
    flags = {}

    # 1. the action (chosen before anything moves)
    kind, button, label = choose_action(route, rest)

    # 2. headline: no line may start with a dash or an ampersand (h1 filled by a script is left alone)
    h = re.search(r'<h1(?![^>]*\sid=)[^>]*>(.*?)</h1>', hero, re.S)
    if h and (' —' in h.group(1) or ' &amp;' in h.group(1)):
        need('<' not in h.group(1), 'markup inside the h1')
        fixed = h.group(1).replace(' —', '&nbsp;—').replace(' &amp;', '&nbsp;&amp;')
        hero = hero[:h.start(1)] + fixed + hero[h.end(1):]
        flags['h1'] = True

    # 3. breadcrumb: wrap the current-page item (the last " / ..." before the hidden address note)
    c = re.search(r'<p class="crumb">(.*?)</p>', hero, re.S)
    need(c, 'breadcrumb not found')
    body = c.group(1)
    live = re.search(r'\s*<span class="live-url"[^>]*>[^<]*</span>\s*$', body)
    trail = body[:live.start()] if live else body.rstrip()
    cut = trail.rfind(' / ')
    need(cut > 0 and '<a' not in trail[cut:] and text_of(trail[cut + 3:]), 'unexpected breadcrumb: %s' % body[:80])
    body = trail[:cut] + '<span class="c1-here">' + trail[cut:] + '</span>' + body[len(trail):]
    hero = hero[:c.start(1)] + body + hero[c.end(1):]

    # 4. fact chips
    hero, flags['dup'], flags['long'] = mark_chips(hero)

    # 5. /contact: the phone-number chip is the page's own tel: link
    if route == '/contact':
        need(hero.count('<span>+92 325 7359610</span>') == 1 and ('href="%s"' % TEL) in rest, 'phone chip or tel link not found')
        hero = hero.replace('<span>+92 325 7359610</span>', '<span><a class="c1-tel" href="%s">+92 325 7359610</a></span>' % TEL)

    # 6. a long paragraph moves, whole, to directly below the banner
    p = re.findall(r'<p class="lede"[^>]*>.*?</p>', hero, re.S)
    need(len(p) == 1, 'expected one banner paragraph')
    lede_len = len(text_of(p[0]))
    more = ''
    if lede_len > LONG_LEDE:
        m = re.search(r'(\n([ \t]*)<h1[^>]*>.*?</h1>\n)([ \t]*)(<p class="lede"[^>]*>.*?</p>)\n', hero, re.S)
        need(m and m.group(2) == m.group(3) and '</div>' not in m.group(4), 'banner paragraph is not directly under the h1')
        hero = hero[:m.end(1)] + hero[m.end():]
        more = '\n  <div class="c1-intro">%s</div>' % m.group(4)

    # 7. the action row, last in the banner's inner block
    if kind:
        tail = re.search(r'\n([ \t]*)</div>(\s*<span class="hero-credit">[^<]*</span>)?\s*$', hero)
        hero = hero[:tail.start()] + '\n%s  <div class="hero-cta c1-cta">%s</div>' % (tail.group(1), button) + hero[tail.start():]

    s = s[:i] + hero + '</section>' + more + s[j + len('</section>'):]
    return s, kind, label, lede_len, bool(more), flags


CSS = r'''
/* Extends the approved home banner (p-hero) to every inner banner: the same darker scrim, compact
   spacing, fact chips and white action button. New names: .c1-cta .c1-btn .c1-intro .c1-here .c1-dup .c1-long .c1-tel */
.page-hero .hero-scrim{background:linear-gradient(100deg,rgba(5,16,31,.92) 0%,rgba(10,27,51,.82) 46%,rgba(16,39,72,.42) 100%)}
.page-hero .hero-in{padding:56px 24px 62px}
.page-hero .crumb{color:rgba(255,255,255,.88);white-space:nowrap;overflow:hidden;text-overflow:ellipsis;padding:12px 0;margin:-12px 0}
.page-hero .crumb a{display:inline-block;padding:12px 0;margin:-12px 0}
.page-hero .eyebrow{color:var(--gold300)}
.page-hero h1{font-size:clamp(32px,3.6vw,48px);line-height:1.06;max-width:28ch;text-wrap:balance;overflow-wrap:break-word}
.page-hero .lede{max-width:34rem;font-size:18px;line-height:1.6;color:rgba(255,255,255,.95)}
.page-hero .hero-facts{gap:8px;margin-top:20px}
.page-hero .hero-facts span{background:rgba(5,16,31,.42);border:1px solid rgba(255,255,255,.26);border-radius:12px;padding:8px 14px;font-size:14px;line-height:1.4;backdrop-filter:blur(6px);-webkit-backdrop-filter:blur(6px)}
/* a chip that only repeats the small label above the headline */
.hero-facts .c1-dup{display:none}
/* /contact: the phone chip is a link; it fills the chip, and its finger area is 44 px or more */
.hero-facts .c1-tel{position:relative;display:block;margin:-8px -14px;padding:8px 14px;border-radius:11px;color:inherit;text-underline-offset:3px;-webkit-tap-highlight-color:transparent}
.hero-facts .c1-tel::after{content:"";position:absolute;inset:-9px 0}
.hero-facts .c1-tel:active{background:rgba(255,255,255,.16)}
.page-hero .hero-cta{margin-top:24px}
/* the action joins the banner's existing entrance after the chips, not before them */
.hero-in>.c1-cta{animation-delay:.24s}
.page-hero .c1-btn{background:#fff;color:var(--ink800);border-color:#fff;gap:10px;white-space:nowrap;touch-action:manipulation;-webkit-tap-highlight-color:transparent}
.page-hero .c1-btn:focus-visible{border-radius:10px}
.c1-btn svg{width:20px;height:20px;flex:none;fill:none;stroke:var(--wa);stroke-width:2.2;stroke-linecap:round;stroke-linejoin:round}
.page-hero .c1-btn:active{background:var(--gold100);border-color:var(--gold100)}
@media (hover:hover){.page-hero .c1-btn:hover{background:var(--gold100);border-color:var(--gold100)}}
/* photo credit: bottom corner, its right edge on the content column */
.page-hero .hero-credit{top:auto;bottom:14px;right:max(24px,calc(50% - var(--wrap)/2 + 24px));font-size:12px;color:rgba(255,255,255,.92);background:rgba(5,16,31,.78)}
/* a long intro paragraph sits below the banner as the page's opening paragraph: one reading column,
   on the page background, hanging from the same left edge as the headline */
.c1-intro{max-width:var(--wrap);margin:0 auto;padding:40px 24px 0}
.c1-intro p{max-width:34rem;font-size:17px;line-height:1.7;text-wrap:pretty}
.c1-intro+section{padding-top:36px}
/* a summary card or card grid that used to tuck up under the banner starts on its own line under the paragraph */
.c1-intro+section .summary,.c1-intro+section>.container>.list-grid:first-child{margin-top:0!important}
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
  /* the trail ends at the parent page: the headline directly below names this page (still read out) */
  .c1-here{position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%)}
  .page-hero h1{font-size:clamp(26px,7.4vw,28px);line-height:1.1;max-width:none}
  .page-hero .lede{font-size:16px;line-height:1.5;max-width:22em;margin-top:10px}
  .page-hero .eyebrow{font-size:12px;letter-spacing:2.4px}
  .page-hero .hero-facts{gap:6px;margin-top:14px}
  .page-hero .hero-facts span{padding:5px 8px;font-size:13px}
  .hero-facts .c1-long{order:1}
  .hero-facts .c1-tel{margin:-5px -8px;padding:5px 8px}
  .page-hero .hero-cta{margin-top:16px}
  .page-hero .c1-btn{width:100%;padding:0 12px}
  /* the photo credit leaves the corner and reads as a caption under the action, on the text edge */
  .page-hero .hero-credit{position:relative;display:block;right:auto;bottom:auto;margin:-14px 20px 10px;padding:0;background:none;border-radius:0;line-height:1.4}
  .c1-intro{padding:22px 20px 0}
  .c1-intro p{font-size:16px;line-height:1.65}
  .c1-intro+section{padding-top:26px}
}
/* very short phones (320 by 568): the action moves above the chips so it stays in the first screen */
@media (max-width:640px) and (max-height:600px){
  .page-hero .hero-in{display:flex;flex-direction:column;padding-top:14px;padding-bottom:20px}
  .page-hero .lede{font-size:15px;line-height:1.45}
  .page-hero .hero-cta{order:1}
  .page-hero .hero-facts{order:2}
}
@media (max-width:360px){
  .page-hero .hero-in,.c1-intro{padding-left:16px;padding-right:16px}
  .page-hero .hero-credit{margin-left:16px;margin-right:16px}
}
'''


def write_css(root, dry, remove=False):
    path = os.path.join(root, 'assets', 'css', 'site.css')
    css = open(path, encoding='utf-8').read()
    need('/* ==== end approved design ==== */' in css, 'approved design block not found in site.css')
    block = CSS_START + CSS.rstrip('\n') + '\n' + CSS_END
    if CSS_START in css:
        need(css.count(CSS_START) == 1 and css.count(CSS_END) == 1, 'C1 markers are not unique')
        a = css.index(CSS_START)
        b = css.index(CSS_END) + len(CSS_END)
        new = css[:a].rstrip('\n') + '\n' + css[b:].lstrip('\n') if remove else css[:a] + block + css[b:]
    else:
        new = css if remove else css.rstrip('\n') + '\n' + block + '\n'
    if new != css and not dry:
        open(path, 'w', encoding='utf-8').write(new)
    return new != css, len(block.encode('utf-8'))


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    dry = '--dry' in sys.argv
    show = '--list' in sys.argv
    only_undo = '--undo' in sys.argv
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
    writes = []
    stats = {'banners': 0, 'actions': 0, 'moved': 0, 'owned': 0, 'h1': 0, 'dup': 0, 'long': 0}
    kinds = {}
    labels = {}
    for p in pages:
        s = open(p, encoding='utf-8').read()
        if '<section class="page-hero' not in s:
            continue
        rel = '/' + os.path.relpath(p, root).replace(os.sep, '/')
        route = rel[:-len('/index.html')] if rel.endswith('/index.html') else rel
        try:
            if only_undo:
                new, kind, label, lede_len, more, flags = undo(s), None, '', 0, False, {}
            else:
                new, kind, label, lede_len, more, flags = process(route, s)
        except Fail as e:
            sys.exit('C1 FAILED on %s: %s' % (route, e))
        stats['banners'] += 1
        if kind == 'owned':
            stats['owned'] += 1
        else:
            stats['actions'] += 1 if kind else 0
            kinds[kind or 'none'] = kinds.get(kind or 'none', 0) + 1
        stats['moved'] += 1 if more else 0
        for k in ('h1', 'dup', 'long'):
            stats[k] += 1 if flags.get(k) else 0
        if label:
            labels[label] = labels.get(label, 0) + 1
        if show:
            print('%-44s %-9s %-26s intro %3d%s%s' % (route, kind or '-', label, lede_len, ' moved below' if more else '',
                                                       ''.join(' +' + k for k in ('h1', 'dup', 'long') if flags.get(k))))
        if new != s:
            writes.append((p, new))
    # nothing is written until every page has passed its checks
    css_changed, css_bytes = write_css(root, dry, remove=only_undo)
    if not dry:
        for p, new in writes:
            open(p, 'w', encoding='utf-8').write(new)
    if show:
        for k in sorted(labels, key=lambda k: -labels[k]):
            print('%4d  %s' % (labels[k], k))
    print('C1: %d banners (%d owned by another proposal, untouched), %d with an action %s, %d intros moved below, '
          '%d headlines, %d repeated chips, %d chips ordered last; %d pages %s; site.css %s (C1 block %d bytes)'
          % (stats['banners'], stats['owned'], stats['actions'], kinds, stats['moved'], stats['h1'], stats['dup'], stats['long'],
             len(writes), 'would change' if dry else 'changed', 'changed' if css_changed else 'unchanged', css_bytes))


if __name__ == '__main__':
    try:
        main()
    except Fail as e:
        sys.exit('C1 FAILED: %s' % e)
