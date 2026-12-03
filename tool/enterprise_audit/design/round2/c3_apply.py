#!/usr/bin/env python3
"""Round 2, proposal C3: phone bottom bar, WhatsApp and Call in one tap.

What it changes, and nothing else:

  1. On every page that has the phone bottom bar (168 pages) the bar's five items become
     Home, Packages, WhatsApp (the round centre button), Call, Enquire.
       - Home and Packages are kept byte for byte.
       - WhatsApp is a plain link. Where the page already offers a prepared WhatsApp message of its own
         (a package, a visa, a guide, a city ...) the link carries that same message, copied from the
         page's own link; otherwise it is the plain chat link the phone menu already uses.
       - Call is a plain tel: link to the number already on every page.
       - Enquire keeps its id (fabEnquire) and still opens the same panel; it moves from the round
         centre button to an ordinary tab.
       - Track and Contact leave the bar. The script checks that the phone menu and the footer of the
         same page still link to both before it removes them.
  2. On the ten package pages the button in the price strip is named for what it does (the word
     'Enquire' alone is kept for the enquiry panel): 'Book now' on the 3 Umrah package pages (it opens
     the booking form, link unchanged) and 'WhatsApp enquiry' on the 7 tour pages (it opens WhatsApp,
     link unchanged). Only the words between the tags change.
  3. One CSS block in assets/css/site.css between the C3 markers: the bar, the price strip on the ten
     package pages (stacked above the bar instead of over it), the WhatsApp mark on WhatsApp buttons,
     and two hooks for the other round-2 proposals (see the notes in the block).

No script file and no <head> change. Idempotent: a second run changes nothing. Fails loudly when a page
does not look as expected.

Usage: c3_apply.py <site_root> [--dry] [--list]
"""
import os
import re
import sys

ID = 'C3'
TITLE = 'Phone bottom bar, WhatsApp and Call in one tap'
CSS_START = '/* ==== round 2 %s: %s ==== */' % (ID, TITLE)
CSS_END = '/* ==== end round 2 %s ==== */' % ID

WA_PLAIN = 'https://wa.me/923257359610'
TEL = 'tel:+923257359610'

# The WhatsApp mark: a speech bubble with a handset cut out of it. Drawn for this site (one path).
MARK_D = ('M12 2a10 10 0 0 0-8.6 15.1L2 22l5.1-1.3A10 10 0 1 0 12 2z'
          'M7.9 8.3a1.7 1.7 0 0 1 3.3-.5c.2.6.2 1-.2 1.5-.4.5-.3.9 0 1.3.6.8 1.5 1.6 2.4 2.2.4.3.8.4 1.3 0 '
          '.5-.4.9-.4 1.5-.2a1.7 1.7 0 0 1-.5 3.3 7.8 7.8 0 0 1-7.8-7.6z')
MARK_SVG = '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill-rule="evenodd" d="%s"/></svg>' % MARK_D
CALL_SVG = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M7 4h3l1.6 4.2-2 1.4a10.5 10.5 0 004.8 4.8l1.4-2'
            'L20 14v3a3 3 0 01-3 3A13 13 0 014 7a3 3 0 013-3z"/></svg>')
ENQ_SVG = ('<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="5" y="3" width="14" height="18" rx="2"/>'
           '<path d="M9 8h6M9 12h6M9 16h3"/></svg>')

# Pages that carry no bottom bar at all (old addresses kept as stand-alone pages).
NO_BAR = {'/4-countries-tour', '/about-mavensfly', '/baku-tour-azerbaijan-travel', '/mavensfly', '/umrah',
          '/visa-assistancewith-mavensfly'}

# Pages whose prepared messages are about one item on the page, not about the page: the bar opens a
# plain chat there rather than send the wrong thing.
#   /          its only prepared message is the Flights card ("I need an air ticket")
#   /contact   its only prepared message is the custom-trip-plan link
#   /reviews   its only prepared message is "I want to share my review"
#   /news      two messages (follow the news, ask for an announcement), neither is a general enquiry
#   /visas     nineteen messages, one per country
PLAIN_PAGES = {'/', '/contact', '/reviews', '/news', '/visas'}

CSS = r'''
/* The WhatsApp mark is one shape used as a mask, coloured by token: bright green (--wa) on navy,
   the deeper green (--ok) on white; both above 3 to 1. */
:root{--c3-mark:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'%3E%3Cpath fill-rule='evenodd' d='__MARK__'/%3E%3C/svg%3E")}

/* ---------- 1. bottom bar: Home, Packages, WhatsApp, Call, Enquire ------ */
.tabbar{padding-left:max(8px,env(safe-area-inset-left));padding-right:max(8px,env(safe-area-inset-right))}
/* labels at 12 px (11 px before): no text of this round is under 12 px */
.tabbar a,.tabbar .c3-enq{font-size:12px;line-height:18px;touch-action:manipulation;-webkit-tap-highlight-color:transparent}
.tabbar .c3-enq{display:flex;flex-direction:column;align-items:center;justify-content:center;gap:2px;width:100%;min-height:56px;padding:0;background:none;border:0;border-radius:12px;color:var(--text2);font:inherit;font-size:12px;font-weight:600;cursor:pointer;transition:transform var(--dur-fast) var(--ease-out)}
.tabbar .c3-enq .tab-pill{display:flex;padding:2px 10px}
.tabbar .c3-enq svg{width:24px;height:24px;stroke:currentColor;fill:none;stroke-width:1.8;stroke-linecap:round;stroke-linejoin:round}
.tabbar .c3-enq:active{transform:scale(.97)}
/* one label weight for all five; the two ways to reach a person are ranked by colour alone */
.tabbar .c3-call,.tabbar .c3-wa{color:var(--ink800)}
.tabbar .c3-wa{justify-content:flex-end;padding-bottom:4px}
.tabbar .c3-disc{display:flex;align-items:center;justify-content:center;width:56px;height:56px;margin-top:-25px;border-radius:50%;background:var(--ink800);border:3px solid #fff;box-shadow:var(--shadow-e2);transition:transform var(--dur-fast) var(--ease-out)}
.tabbar .c3-disc svg{width:30px;height:30px;fill:var(--wa);stroke:none}
/* press: the disc gives, not the whole tab; focus: the ring follows the round shape */
.tabbar .c3-wa:active{transform:none}
.tabbar .c3-wa:active .c3-disc{transform:scale(.96)}
.tabbar .c3-wa:focus-visible{outline:0}
.tabbar .c3-wa:focus-visible .c3-disc{outline:3px solid var(--gold500);outline-offset:2px}
@media (hover:hover){
  .tabbar a:hover,.tabbar .c3-enq:hover{color:var(--ink800)}
  .tabbar .c3-wa:hover .c3-disc{background:var(--ink600)}
}
@media (prefers-reduced-motion:reduce){
  .tabbar .c3-wa:active .c3-disc{transform:none;opacity:.8}
}

/* ---------- 2. package pages: the price strip sits on the bar, not over it */
@media (max-width:640px){
  .sticky-price{bottom:calc(53px + env(safe-area-inset-bottom));padding:6px 16px;gap:12px}
  .sticky-price .sp{min-width:0;line-height:1.2}
  .sticky-price .sp b{display:block;line-height:1.15;white-space:nowrap}
  /* the caption keeps every word; where it needs two lines, no word is left alone on the second */
  .sticky-price .sp span{text-wrap:balance;text-wrap:pretty}
  .sticky-price .btn{flex:none;padding-left:16px;padding-right:16px}
  body.page-detail{padding-bottom:calc(120px + env(safe-area-inset-bottom))}
  /* under the strip the bar is slimmer (53 px, tabs 48 px) and the mark sits in line, unfilled */
  body.page-detail .tabbar{padding-top:2px;padding-bottom:calc(2px + env(safe-area-inset-bottom))}
  body.page-detail .tabbar a,body.page-detail .tabbar .c3-enq{min-height:48px;line-height:16px}
  body.page-detail .tabbar .c3-wa{justify-content:center;padding-bottom:0}
  body.page-detail .tabbar .c3-wa .c3-disc{width:auto;height:28px;margin-top:0;border:0;background:none;box-shadow:none;outline:0}
  body.page-detail .tabbar .c3-disc svg{width:26px;height:26px;fill:var(--ok)}
  body.page-detail .tabbar .c3-wa:focus-visible{outline:3px solid var(--gold500);outline-offset:2px}
  body.page-detail .tabbar .c3-wa:active{transform:scale(.97)}
  body.page-detail .tabbar .c3-wa:active .c3-disc{transform:none}
}
@media (max-width:380px){.sticky-price .btn{font-size:15px}}
@media (max-width:340px){
  .sticky-price{padding-left:12px;padding-right:12px;gap:8px}
  .sticky-price .btn{font-size:14px}
}

/* ---------- 3. every WhatsApp button carries the mark, and only one ------ */
@supports ((-webkit-mask-image:none) or (mask-image:none)){
  a.btn[href*="wa.me"]::before,.mobile-nav .nav-actions .wa::before{content:"";display:inline-block;flex:none;width:20px;height:20px;background:var(--c3-ink,var(--wa));-webkit-mask:var(--c3-mark) center/contain no-repeat;mask:var(--c3-mark) center/contain no-repeat}
  /* the mark and its gap take 28 px: the side padding gives the same 28 px back, so no button grows */
  a.btn[href*="wa.me"]:not(.btn-wa){padding-left:12px;padding-right:12px}
  /* phone menu: one line. Under 341 px there is no room for the mark there or in the price strip */
  .mobile-nav .nav-actions .wa{white-space:nowrap;padding:0 6px}
  .mobile-nav .nav-actions .wa::before{width:18px;height:18px;margin-right:6px}
  @media (max-width:340px){.mobile-nav .nav-actions .wa::before,.sticky-price a.btn[href*="wa.me"]::before{display:none}}
  /* .btn-outline fills navy under the pointer (an older rule, not limited to hover screens): the mark follows */
  a.btn-outline[href*="wa.me"],a.btn-wa[href*="wa.me"]{--c3-ink:var(--ok)}
  a.btn-outline[href*="wa.me"]:hover{--c3-ink:var(--wa)}
  /* one mark per button: a drawing inside a WhatsApp button (the home banner's, .btn-wa) gives way */
  a.btn[href*="wa.me"] svg{display:none}
  @media (max-width:352px){.hero.p-hero .btn-wa::before{width:17px;height:17px}}
}

/* ---------- 4. one WhatsApp control where two would say the same -------- */
/* where the bar shows, a banner button marked data-r2-generic (plain "WhatsApp us") is not shown */
@media (max-width:900px){
  a.btn[data-r2-generic]{display:none}
  .hero-cta:has(>[data-r2-generic]:only-child){display:none}
}
'''.replace('__MARK__', MARK_D)


class Fail(Exception):
    pass


def need(cond, msg):
    if not cond:
        raise Fail(msg)


A = r'( class="active")?'
PILL = r'<span class="tab-pill"><svg viewBox="0 0 24 24" aria-hidden="true">.*?</svg></span>'
HOME_RE = r'    <a href="/" data-tab="home"' + A + '>' + PILL + 'Home</a>\n'
PKG_RE = r'    <a href="/umrah-packages" data-tab="packages"' + A + '>' + PILL + 'Packages</a>\n'
OPEN = '<div class="tabbar" role="navigation" aria-label="App">\n  <nav>\n'
CLOSE = '  </nav>\n</div>\n'

# The bar as it is on the site today.
OLD_RE = re.compile(
    re.escape(OPEN) + '(' + HOME_RE + ')(' + PKG_RE + ')'
    + r'    <button class="fab" id="fabEnquire" aria-label="Enquire" aria-haspopup="dialog"><svg viewBox="0 0 24 24" aria-hidden="true">'
    + r'<path d="M21 12a9 9 0 01-13\.2 8L3 21l1\.1-4\.6A9 9 0 1121 12z"/><path d="M8\.5 11h\.01M12 11h\.01M15\.5 11h\.01"/></svg>Enquire</button>\n'
    + r'    <a href="/track" data-tab="track"' + A + '>' + PILL + 'Track</a>\n'
    + r'    <a href="/contact" data-tab="contact"' + A + '>' + PILL + 'Contact</a>\n'
    + re.escape(CLOSE))

# The bar as this script writes it (so a second run recognises its own work).
NEW_RE = re.compile(
    re.escape(OPEN) + '(' + HOME_RE + ')(' + PKG_RE + ')'
    + r'    <a class="c3-wa" href="(?P<wa>https://wa\.me/923257359610[^"]*)" target="_blank" rel="noopener"><span class="c3-disc">'
    + re.escape(MARK_SVG) + r'</span>WhatsApp</a>\n'
    + r'    <a class="c3-call" href="' + re.escape(TEL) + '"><span class="tab-pill">' + re.escape(CALL_SVG) + r'</span>Call</a>\n'
    + r'    <button class="c3-enq" id="fabEnquire" aria-haspopup="dialog"><span class="tab-pill">' + re.escape(ENQ_SVG)
    + r'</span>Enquire</button>\n'
    + re.escape(CLOSE))


def new_bar(home, pkg, wa_href):
    return (OPEN + home + pkg
            + '    <a class="c3-wa" href="%s" target="_blank" rel="noopener"><span class="c3-disc">%s</span>WhatsApp</a>\n' % (wa_href, MARK_SVG)
            + '    <a class="c3-call" href="%s"><span class="tab-pill">%s</span>Call</a>\n' % (TEL, CALL_SVG)
            + '    <button class="c3-enq" id="fabEnquire" aria-haspopup="dialog"><span class="tab-pill">%s</span>Enquire</button>\n' % ENQ_SVG
            + CLOSE)


def route_of(rel):
    rel = rel.replace(os.sep, '/')
    if rel == 'index.html':
        return '/'
    if rel.endswith('/index.html'):
        return '/' + rel[:-len('/index.html')]
    return '/' + rel


def page_message(route, s):
    """The page's own prepared WhatsApp link (href, copied verbatim), or the plain chat link."""
    m = re.search(r'<main\b.*?</main>', s, re.S)
    need(m, 'no <main>')
    hrefs = []
    for h in re.findall(r'href="(https://wa\.me/923257359610\?text=[^"]+)"', m.group(0)):
        if h not in hrefs:
            hrefs.append(h)
    if route in PLAIN_PAGES or not hrefs:
        return WA_PLAIN, 'plain'
    if route.startswith('/package/'):
        # package pages: the message of the page's main enquiry button (the first one)
        need('interested%20in%20the' in hrefs[0], 'package message not as expected: %s' % hrefs[0][:120])
        return hrefs[0], 'first of %d' % len(hrefs)
    # every other page: the page-level message is the last one (item cards come first)
    return hrefs[-1], ('only one' if len(hrefs) == 1 else 'last of %d' % len(hrefs))


# The button in the price strip of the ten package pages. Only the label (group 2) is rewritten.
STRIP_UMRAH_RE = re.compile(
    r'(<a class="btn btn-primary" id="dStickyBook" href="/book/[a-z0-9-]+" style="min-height:48px">)'
    r'(Enquire →|Book now)(</a>)')
STRIP_TOUR_RE = re.compile(
    r'(<a class="btn btn-primary" href="https://wa\.me/923257359610\?text=[^"]+" target="_blank" rel="noopener" style="min-height:48px">)'
    r'(Enquire →|WhatsApp enquiry)(</a>)')


def strip_label(route, s):
    """Package pages: name the price strip's button for what it does. Returns (page, kind)."""
    a = s.find('<div class="sticky-price"')
    need(a >= 0 and s.count('<div class="sticky-price"') == 1, 'price strip not found exactly once')
    b = s.find('</main>', a)
    need(b > a, 'price strip is not inside <main>')
    part = s[a:b]
    need(part.count('<a ') == 1, 'price strip should hold exactly one button')
    if 'id="dStickyBook"' in part:
        rx, label, kind = STRIP_UMRAH_RE, 'Book now', 'umrah'
        need('>Book now' in open(os.path.join(ROOT[0], 'umrah-packages', 'index.html'), encoding='utf-8').read(),
             'the label "Book now" is not on /umrah-packages')
    else:
        rx, label, kind = STRIP_TOUR_RE, 'WhatsApp enquiry', 'tour'
        # the tour pages' own buttons say 'Enquire on WhatsApp'; 'WhatsApp enquiry' is the label of the
        # same kind of button on the 3 Umrah package pages (the lead designer's decision B3)
        need('>WhatsApp enquiry</a>' in open(os.path.join(ROOT[0], 'package', 'umrah-economy-15', 'index.html'), encoding='utf-8').read(),
             'the label "WhatsApp enquiry" is not on the Umrah package pages')
    need(len(rx.findall(part)) == 1, 'price strip button is not as expected')
    part = rx.sub(lambda m: m.group(1) + label + m.group(3), part)
    return s[:a] + part + s[b:], kind


ROOT = [None]


def process(route, s):
    old = OLD_RE.search(s)
    new = NEW_RE.search(s)
    need(bool(old) != bool(new), 'bottom bar is neither today\'s nor C3\'s (old %s, new %s)' % (bool(old), bool(new)))
    m = old or new
    need(s.count('class="tabbar"') == 1, 'more than one bottom bar')
    # Track and Contact leave the bar: the menu and the footer must still have both
    nav = re.search(r'<nav class="mobile-nav" id="mobileNav".*?</nav>', s, re.S)
    foot = re.search(r'<footer\b.*?</footer>', s, re.S)
    need(nav and foot, 'no phone menu or footer')
    for href in ('/track', '/contact'):
        need('href="%s"' % href in nav.group(0), 'phone menu has no link to %s' % href)
        need('href="%s"' % href in foot.group(0), 'footer has no link to %s' % href)
    need('href="%s"' % TEL in s, 'page does not carry the phone number')
    need("getElementById" not in m.group(0), 'unexpected script in the bar')
    if new:
        # a second run keeps the link the first run copied: other proposals that run after C3 may move
        # the page's own WhatsApp buttons around, and the bar must not follow them on a re-run
        wa_href, why = new.group('wa'), 'kept'
        rest = s[:m.start()] + s[m.end():]
        need(wa_href == WA_PLAIN or ('href="%s"' % wa_href) in rest, 'bar link is not one of the page\'s own')
    else:
        wa_href, why = page_message(route, s)
    need('"' not in wa_href and '<' not in wa_href and ' ' not in wa_href, 'bad WhatsApp link')
    bar = new_bar(m.group(1), m.group(3), wa_href)
    need(NEW_RE.fullmatch(bar), 'generated bar does not match its own pattern')
    out = s[:m.start()] + bar + s[m.end():]
    need(out.count('id="fabEnquire"') == 1, 'Enquire button id not exactly once')
    kind = None
    if route.startswith('/package/'):
        out, kind = strip_label(route, out)
    else:
        need('class="sticky-price"' not in out, 'price strip on a page that is not a package page')
    return out, wa_href, why, kind


def apply_css(root, dry):
    path = os.path.join(root, 'assets', 'css', 'site.css')
    css = open(path, encoding='utf-8', newline='').read()
    need('/* ==== end approved design ==== */' in css, 'approved design block not found in site.css')
    for token in ('--wa:', '--ok:', '--ink800:', '--ink600:', '--text2:', '--gold500:', '--shadow-e2:', '--dur-fast:', '--ease-out:'):
        need(token in css, 'token %s missing from site.css' % token)
    need('.tabbar{display:none;position:fixed' in css and '.sticky-price{display:none;position:fixed' in css,
         'bottom bar or price strip rules not as expected')
    # the bar is 1 + 6 + 56 + 6 = 69 px today and shows from 900 px down: sections 2 and 4 rely on both
    need('padding:6px 8px calc(6px + env(safe-area-inset-bottom))' in css and '.tabbar a{display:flex;flex-direction:column;align-items:center;gap:2px;min-height:56px' in css,
         'bottom bar sizes not as expected')
    need(re.search(r'@media \(max-width:900px\)\{[^@]*?\.tabbar\{display:block\}', css), 'bottom bar breakpoint not as expected')
    block = CSS_START + CSS.rstrip('\n') + '\n' + CSS_END + '\n'
    need('→' not in block, 'arrow character in CSS')
    if CSS_START in css:
        need(css.count(CSS_START) == 1 and css.count(CSS_END) == 1, 'C3 markers not exactly once')
        a = css.index(CSS_START)
        b = css.index(CSS_END) + len(CSS_END)
        if css[b:b + 1] == '\n':
            b += 1
        new = css[:a] + block + css[b:]
    else:
        new = css + ('' if css.endswith('\n') else '\n') + block
    changed = new != css
    if changed and not dry:
        open(path, 'w', encoding='utf-8', newline='').write(new)
    return changed, len(block.encode('utf-8'))


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    dry = '--dry' in sys.argv
    show = '--list' in sys.argv
    if len(args) != 1:
        print(__doc__)
        return 2
    root = os.path.abspath(args[0])
    ROOT[0] = root
    pages = []
    for d, dirs, files in os.walk(root):
        dirs[:] = sorted(x for x in dirs if x not in ('.git', 'assets', 'icons', 'node_modules'))
        for f in sorted(files):
            if f.endswith('.html'):
                pages.append(os.path.relpath(os.path.join(d, f), root))
    changed = 0
    done = 0
    with_msg = 0
    skipped = []
    strips = {'umrah': 0, 'tour': 0}
    try:
        for rel in pages:
            route = route_of(rel)
            path = os.path.join(root, rel)
            s = open(path, encoding='utf-8', newline='').read()
            if 'class="tabbar"' not in s:
                need(route in NO_BAR, '%s: page without a bottom bar that is not on the known list' % route)
                skipped.append(route)
                continue
            try:
                out, wa_href, why, kind = process(route, s)
            except Fail as e:
                raise Fail('%s: %s' % (route, e))
            if kind:
                strips[kind] += 1
            head_a = s[:s.index('</head>')]
            need(out[:out.index('</head>')] == head_a, '%s: <head> would change' % route)
            done += 1
            if wa_href != WA_PLAIN:
                with_msg += 1
            if show:
                print('%-52s %-12s %s' % (route, why, wa_href[len(WA_PLAIN):][:150]))
            if out != s:
                changed += 1
                if not dry:
                    open(path, 'w', encoding='utf-8', newline='').write(out)
        need(done == 168, 'expected 168 pages with a bottom bar, found %d' % done)
        need(sorted(skipped) == sorted(NO_BAR), 'pages without a bar: %s' % skipped)
        need(strips == {'umrah': 3, 'tour': 7}, 'expected 3 Umrah and 7 tour price strips, found %s' % strips)
        css_changed, css_bytes = apply_css(root, dry)
    except Fail as e:
        print('FAILED: %s' % e)
        return 1
    print('%s: %d pages with the bar (%d carry the page\'s own message, %d open a plain chat); '
          '%d page files %s; stylesheet block %d bytes, %s'
          % (ID, done, with_msg, done - with_msg, changed, 'would change' if dry else 'changed',
             css_bytes, 'changed' if css_changed else 'unchanged'))
    return 0


if __name__ == '__main__':
    sys.exit(main())
