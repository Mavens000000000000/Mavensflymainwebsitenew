#!/usr/bin/env python3
"""Build the DESIGN PROPOSAL prototype on a scratch copy of the public site.

Start from a copy that already has the bug-fix batches applied
(apply_fixes.py ... crumbs notes dupes umrahvisa), so the proposal shows only
design changes.

This never touches a repository checkout that is deployed. It rewrites four
demo pages in a throw-away copy so the proposed design can be screenshotted at
phone, tablet and desktop width for the owner's approval.

All facts shown (prices, durations, cities, services) are copied from the
existing pages; no new claim is introduced.

Usage: python3 tool/enterprise_audit/design/build_proposal.py <scratch_site_copy>
"""
import os
import re
import shutil
import sys

SITE = None   # set by main() below, or by apply_design.py when these functions build the real site
HERE = os.path.dirname(os.path.abspath(__file__))
CSS_SRC = os.path.abspath(os.path.join(HERE, "..", "..", "..", "docs", "enterprise-audit", "design-proposals", "proposal.css"))

WA_ICON = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M21 12a9 9 0 01-13.2 8L3 21l1.1-4.6A9 9 0 1121 12z"/>'
           '<path d="M8.5 11h.01M12 11h.01M15.5 11h.01"/></svg>')
CHECK = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.2 4.2L19 7"/></svg>'

NAV = [("Umrah", "/umrah-packages"), ("Hajj", "/hajj-packages"), ("Visas", "/visas"), ("Tours", "/tours"),
       ("Flights", "/flights"), ("Hotels", "/hotels"), ("Guides", "/guides"), ("Contact", "/contact")]

MOBILE_NAV = '''  <nav class="mobile-nav" id="mobileNav" aria-label="Mobile">
    <p class="nav-group">Umrah and Hajj</p>
    <div class="nav-cols">
      <a href="/umrah-packages">Umrah packages</a>
      <a href="/ramadan-umrah-packages-2027">Ramadan Umrah 2027</a>
      <a href="/hajj-packages">Hajj</a>
      <a href="/visas/saudi-arabia-umrah">Umrah visa</a>
    </div>
    <p class="nav-group">Visas, flights and tours</p>
    <div class="nav-cols">
      <a href="/visas">Visit visas</a>
      <a href="/tours">International tours</a>
      <a href="/flights">Flights</a>
      <a href="/group-tickets">Group tickets</a>
      <a href="/hotels">Hotels</a>
      <a href="/transport">Transport</a>
    </div>
    <p class="nav-group">Help</p>
    <div class="nav-cols">
      <a href="/track">Track my booking</a>
      <a href="/guides">Umrah guides</a>
      <a href="/faqs">FAQ</a>
      <a href="/about">About us</a>
      <a href="/contact">Contact and office</a>
      <a href="#" data-open-install>Install the app</a>
    </div>
    <div class="nav-actions">
      <a class="wa" href="https://wa.me/923257359610" target="_blank" rel="noopener">WhatsApp us</a>
      <a class="call" href="tel:+923257359610">Call us</a>
    </div>
  </nav>'''

FOOTER = '''<footer>
  <div class="container p-foot">
    <div>
      <img src="/assets/logo-white.png" alt="MavensFLY Travel &amp; Tours" height="40" loading="lazy">
      <p>MavensFLY Travel &amp; Tours — Umrah packages, visas and air ticketing from Lahore, Pakistan. Government Registered.</p>
    </div>
    <div>
      <h4>Umrah and Hajj</h4>
      <a href="/umrah-packages">Umrah packages</a>
      <a href="/ramadan-umrah-packages-2027">Ramadan Umrah 2027</a>
      <a href="/umrah-packages/family-umrah">Family Umrah</a>
      <a href="/hajj-packages">Hajj</a>
      <a href="/visas/saudi-arabia-umrah">Umrah visa</a>
      <a href="/umrah-cost-from-pakistan">Umrah cost from Pakistan</a>
    </div>
    <div>
      <h4>Visas and travel</h4>
      <a href="/visas">Visit visas</a>
      <a href="/tours">International tours</a>
      <a href="/destinations">Destinations</a>
      <a href="/flights">Flights</a>
      <a href="/group-tickets">Group tickets</a>
      <a href="/hotels">Hotels</a>
      <a href="/transport">Transport</a>
    </div>
    <div>
      <h4>Help</h4>
      <a href="/track">Track my booking</a>
      <a href="/guides">Umrah guides</a>
      <a href="/faqs">FAQ</a>
      <a href="/info/payment-methods">How to pay</a>
      <a href="/info/refund-policy">Refund policy</a>
      <a href="/info/terms-and-conditions">Terms</a>
      <a href="/info/privacy-policy">Privacy</a>
      <a href="#" data-open-install>Install the app</a>
    </div>
    <div>
      <h4>Visit or call</h4>
      <a href="tel:+923257359610">+92 325 7359610</a>
      <a href="https://wa.me/923257359610" target="_blank" rel="noopener">WhatsApp</a>
      <a href="/contact">Office and directions</a>
      <a href="/about">About MavensFLY</a>
      <p class="addr">3rd Floor, City Star Centre, 51-B Main Maulana Shaukat Ali Rd, Township Block 1 Sector B1, Lahore 54770</p>
    </div>
  </div>'''


def chrome(s, current, route=None):
    """Header menu, top bar, mobile menu, footer and breadcrumb shared by every page.

    current: the header item this page belongs to; route: the page's own address.
    The item is marked aria-current="page" on the section page itself and "true" on pages inside it."""
    s = s.replace('<link rel="stylesheet" href="/assets/css/site.css">',
                  '<link rel="stylesheet" href="/assets/css/site.css">\n<link rel="stylesheet" href="/assets/css/proposal.css">', 1)
    # top bar: add Track + FAQ on the right, keep the registration line
    s = s.replace('''    <span class="spacer"></span>
    <span class="reg">Government Registered</span>''',
                  '''    <span class="spacer"></span>
    <span class="util"><a class="hide-sm" href="/track">Track my booking</a><a class="hide-sm" href="/faqs">FAQ</a><span class="reg">Government Registered</span></span>''', 1)
    cur = ' aria-current="page"' if route in (None, current) else ' aria-current="true"'
    nav = "\n".join(f'      <a href="{h}"{cur if h == current else ""}>{t}</a>' for t, h in NAV)
    # phone menu: mark the page itself when the menu has it, otherwise the section it belongs to
    if route and f'<a href="{route}">' in MOBILE_NAV:
        mobile = MOBILE_NAV.replace(f'<a href="{route}">', f'<a href="{route}" aria-current="page">', 1)
    elif current:
        mobile = MOBILE_NAV.replace(f'<a href="{current}">', f'<a href="{current}"{cur}>', 1)
    else:
        mobile = MOBILE_NAV
    s = re.sub(r'<nav class="main" aria-label="Primary">.*?</nav>', '<nav class="main" aria-label="Primary">\n' + nav + '\n    </nav>', s, count=1, flags=re.S)
    s = re.sub(r'  <nav class="mobile-nav" id="mobileNav" aria-label="Mobile">.*?</nav>', lambda m: mobile, s, count=1, flags=re.S)
    s = re.sub(r'<footer>\s*<div class="container foot-grid">.*?</div>\s*(?=<div class="foot-bottom">)', FOOTER + "\n  ", s, count=1, flags=re.S)
    # (breadcrumb links and the removal of the 'Live URL' note are bug fixes, applied by apply_fixes.py crumbs)
    return s


def home(s):
    s = chrome(s, "/")
    if 'class="hero p-hero' in s:
        return s          # already applied
    old_hero = re.search(r'<section class="hero" style="padding:0">.*?</section>', s, flags=re.S).group(0)
    new_hero = f'''<section class="hero p-hero" style="padding:0">
  <div class="hero-bg"><img src="/assets/kaaba-hero.jpg" alt="Pilgrims gathered around the Kaaba in Makkah" fetchpriority="high"></div>
  <div class="hero-scrim" aria-hidden="true"></div>
  <div class="hero-in">
    <p class="eyebrow">MavensFLY Travel &amp; Tours — Lahore</p>
    <h1>Umrah Packages, Tours &amp; Visa Assistance from Pakistan</h1>
    <p class="lede">Flights, visa, hotels and transport arranged by one Lahore team, at one price confirmed before you pay.</p>
    <ul class="p-facts" aria-label="At a glance">
      <li><span class="k">Umrah from</span><span class="v">PKR 285,000</span></li>
      <li><span class="k">Length</span><span class="v">5 to 21 days</span></li>
      <li><span class="k">Visit visas</span><span class="v">19 countries</span></li>
    </ul>
    <div class="hero-cta">
      <a class="btn btn-wa" href="https://wa.me/923257359610" target="_blank" rel="noopener">{WA_ICON}WhatsApp us</a>
      <a class="btn btn-ghost" href="/umrah-packages">See packages</a>
    </div>
    <p class="hero-assure">{CHECK}No payment online. Bank transfer or cash at our Lahore office.</p>
  </div>
  <span class="hero-credit">The Kaaba, Makkah — photo: Konevi / Pexels</span>
</section>'''
    s = s.replace(old_hero, new_hero, 1)
    s = s.replace('<div class="container tool-wrap">', '<div class="container tool-wrap p-tool">', 1)
    s = s.replace('<div class="trust">', '<div class="trust p-trust">', 1)
    s = s.replace('<section id="packages">', '<section id="packages" class="p-pkgs">', 1)
    incl = '<ul class="p-incl"><li>Return flights</li><li>Umrah visa</li><li>Hotels</li><li>Transport</li></ul>'
    # each package card: inclusion row after the description, "from" before the price
    def card(m):
        body = m.group(0)
        body = re.sub(r'(<p class="fact">.*?</p>\s*<p>.*?</p>)', r'\1\n          ' + incl, body, count=1, flags=re.S)
        body = re.sub(r'<div class="price-row"><span class="price num"([^>]*)>(PKR [\d,]+)</span><span class="price-note">from · per person</span></div>',
                      r'<div class="price-row"><span class="from">from</span><span class="price num"\1>\2</span><span class="price-note">per person</span></div>', body)
        return body
    s = re.sub(r'<article class="card.*?</article>', card, s, flags=re.S)
    # tours: the same seven tours, as tappable rows instead of a table that cuts off on phones
    rows = re.findall(r'<tr><td><a href="([^"]+)"[^>]*>(.*?)</a></td><td>(.*?)</td><td class="num">from (PKR [\d,]+)</td></tr>', s)
    tours = '<div class="tour-list">\n' + "\n".join(
        f'      <a class="tour-item" href="{h}"><span class="t">{t}</span><span class="d">{d}</span><span class="p"><small>from</small><b>{p}</b></span></a>'
        for h, t, d, p in rows) + '\n    </div>'
    s = re.sub(r'<div class="table-scroll">\s*<table class="fee-table">.*?</table>\s*</div>', tours, s, count=1, flags=re.S)
    return s


def visas(s):
    s = chrome(s, "/visas")
    slugs = {"Turkey": "turkey", "Azerbaijan": "azerbaijan", "UAE": "uae", "Malaysia": "malaysia", "Thailand": "thailand",
             "Singapore": "singapore", "Indonesia": "indonesia", "Qatar": "qatar", "Egypt": "egypt", "Schengen": "schengen",
             "United Kingdom": "united-kingdom", "United States": "united-states", "Canada": "canada", "China": "china",
             "Italy": "italy", "France": "france", "Spain": "spain", "Germany": "germany", "Greece": "greece"}

    def card(m):
        name, rest = m.group(1), m.group(2)
        slug = slugs.get(name.strip())
        if not slug or not os.path.isdir(os.path.join(SITE, "visas", slug)):
            return m.group(0)
        wa = re.search(r'<a href="(https://wa\.me/[^"]+)"[^>]*>(.*?)</a>', rest, flags=re.S)
        if not wa:
            return m.group(0)
        # the 19 cards share the same two link texts, so each link also names its country for screen readers
        actions = (f'<div class="visa-actions"><a href="/visas/{slug}" aria-label="Requirements and fees: {name.strip()} visa">Requirements and fees</a>'
                   f'<a class="wa-link" href="{wa.group(1)}" target="_blank" rel="noopener" aria-label="Ask on WhatsApp: {name.strip()} visa">Ask on WhatsApp</a></div>')
        return f'<article class="visa-card"><h3>{name}</h3>' + rest.replace(wa.group(0), actions) + '</article>'
    s = re.sub(r'<article class="visa-card"><h3>([^<]+)</h3>(.*?)</article>', card, s, flags=re.S)
    return s


PAGES = {"index.html": home, "visas/index.html": visas,
         "umrah-packages/index.html": lambda s: chrome(s, "/umrah-packages"),
         "package/umrah-economy-15/index.html": lambda s: chrome(s, "/umrah-packages")}
def home_option_b(site):
    """A second version of the home banner for the owner to choose between: the photograph above,
    the words on a navy panel, and a WhatsApp-green main button."""
    s = open(os.path.join(site, "index.html"), encoding="utf-8").read()
    s = s.replace('<section class="hero p-hero" style="padding:0">', '<section class="hero p-hero opt-b" style="padding:0">', 1)
    s = s.replace('<a class="btn btn-wa" href=', '<a class="btn btn-wa green" href=', 1)
    os.makedirs(os.path.join(site, "option-b"), exist_ok=True)
    open(os.path.join(site, "option-b", "index.html"), "w", encoding="utf-8").write(s)
    print("option-b/index.html: written")


def main():
    global SITE
    SITE = sys.argv[1]
    shutil.copy(CSS_SRC, os.path.join(SITE, "assets", "css", "proposal.css"))
    for rel, fn in PAGES.items():
        p = os.path.join(SITE, rel)
        s = open(p, encoding="utf-8").read()
        t = fn(s)
        open(p, "w", encoding="utf-8").write(t)
        print(f"{rel}: {'changed' if t != s else 'UNCHANGED'} ({len(s)} -> {len(t)} bytes)")
    home_option_b(SITE)


if __name__ == "__main__":
    main()
