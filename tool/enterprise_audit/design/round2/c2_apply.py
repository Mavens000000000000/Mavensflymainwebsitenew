#!/usr/bin/env python3
"""Round 2, proposal C2: the Umrah packages page.

Usage: c2_apply.py <site_root>

What it changes (and nothing else):
  1. umrah-packages/index.html  the content of <main> is rebuilt and <main> gets data-r2="c2" (this proposal
     owns the page, banner included): the three Umrah packages first, as a comparison sheet; search, filter
     and sort folded away; the dead city filter replaced by links to the twelve city pages; the seven tours
     in their own section, as the approved home tour rows, with a link to /tours. One <script defer> tag for
     assets/js/r2-c2.js is added before </body>. <head> is not touched (checked: byte-identical). Nothing
     else outside <main> is touched, so the bottom bar may already have been rewritten by another proposal.
  2. assets/css/site.css        every C2 rule, in ONE block between the round 2 C2 markers (replaced in place
                                if present, else appended at the end of the file). No other stylesheet, no
                                extra <link>, no extra request. Inside the block, in this order:
                                a. the weightless banner lines (:where), which must sit in the same file as
                                   the shared inner-banner style (C1, later in the fixed order) so that style
                                   wins over them property by property;
                                b. the page's own rules (CSS_PAGE). They come last in the block and, when the
                                   block is appended, last in site.css, so they beat every earlier site.css
                                   rule of equal specificity: the same cascade as the earlier version, where
                                   they were a separate file loaded after site.css. Blocks that proposals
                                   later in the fixed order append after this one follow it; none of their
                                   rules of equal weight takes over a C2 declaration (checked on all eight
                                   combined: computed styles equal to the own-file version).
  3. assets/js/r2-c2.js         written by this script (the page's own filter behaviour).

Leftovers of the earlier version (page rules in assets/css/r2-c2.css, linked from the page's <head>) are
removed: the <link> line goes (the rest of <head> must stay byte-identical) and the file is deleted. The
script stops if any other page still links that file.

No existing script is edited. assets/js/main.js keeps its package-list code; it finds none of its ids on
this page and does nothing there.

The script is idempotent: a second run changes no file. It stops with an error if the page is not the
page it expects. Every check runs before anything is written, so a stop leaves the copy unchanged.
"""
import hashlib
import html
import pathlib
import re
import sys

ID = "C2"
TITLE = "Umrah packages page"
CSS_START = "/* ==== round 2 %s: %s ==== */" % (ID, TITLE)
CSS_END = "/* ==== end round 2 %s ==== */" % ID
PAGE = "umrah-packages/index.html"
# sha256 of the <main>...</main> block of the page this proposal was designed against (branch go-4)
EXPECTED_MAIN_SHA = "618286e7d96d25ec7b1ab2775fc0060ad45686b4ee128bba0a03edab6a3f81b9"
SCRIPT_SRC = "/assets/js/r2-c2.js"
OLD_CSS_FILE = "assets/css/r2-c2.css"   # the earlier version's own stylesheet: removed if present
OLD_LINK_RE = r'\n<link rel="stylesheet" href="/assets/css/r2-c2\.css[^"]*">'
WA_PLAIN = "https://wa.me/923257359610"
MAIN_RE = r'<main id="main"(?: data-r2="c2")?>'


def die(msg):
    sys.stderr.write("c2_apply: STOP: %s\n" % msg)
    sys.exit(1)


def esc(t):
    return html.escape(t, quote=True)


# ----------------------------------------------------------------------------- facts (all already on the site)
# name, id, days, nights, price, image, alt, w, h, fact line, blurb   (from the cards on this page)
# hotels, transport                                                    (from the "Included" list on each package page)
UMRAH = [
    dict(id="umrah-economy-15", name="Economy Umrah", days=15, nights=14, price=285000,
         img="/assets/madinah.jpg", alt="Al-Masjid an-Nabawi in Madinah at golden hour", w=900, h=600,
         fact="15 DAYS · MAKKAH + MADINAH",
         blurb="The full Umrah journey at the most accessible price — flights, visa, hotels and transport included.",
         hotels="Hotels in Makkah & Madinah", transport="Shared transport throughout"),
    dict(id="umrah-executive-10", name="Executive Umrah", days=10, nights=9, price=425000,
         img="/assets/kaaba-card.jpg", alt="The Kaaba in Makkah with pilgrims in the courtyard", w=900, h=600,
         fact="10 DAYS · MAKKAH + MADINAH",
         blurb="Ten focused days with better hotels and a smoother schedule — for travellers short on time.",
         hotels="Better hotel class", transport="Shared transport"),
    dict(id="umrah-vip-7", name="VIP Umrah", days=8, nights=7, price=695000,
         img="/assets/kaaba-vip.jpg", alt="The Kaaba and pilgrims in Makkah", w=540, h=900,
         fact="8 DAYS · 7 NIGHTS · MAKKAH + MADINAH",
         blurb="Closest hotels, private transport and the most comfortable pace — eight days, seven nights, fully handled.",
         hotels="Closest hotels", transport="Private transport"),
]
TOURS = [
    dict(id="baku-tour", name="Baku Tour", days=5, nights=4, price=240000, fact="AZERBAIJAN · TOUR",
         blurb="Baku and beyond — flights, hotels and transfers arranged by our Lahore team."),
    dict(id="4-countries-tour", name="4 Countries Tour", days=10, nights=9, price=475000, fact="MULTI-COUNTRY · TOUR",
         blurb="Four countries in one trip — flights, hotels and transfers arranged together."),
    dict(id="turkey-tour", name="Turkey Tour", days=8, nights=7, price=320000, fact="TURKEY · TOUR",
         blurb="Istanbul and Turkey — flights, hotels and transfers arranged by our Lahore team."),
    dict(id="dubai-tour", name="Dubai Tour", days=5, nights=4, price=245000, fact="UAE · TOUR",
         blurb="Dubai — flights, hotels and transfers arranged by our Lahore team."),
    dict(id="maldives-honeymoon", name="Maldives Honeymoon", days=6, nights=5, price=385000, fact="MALDIVES · HONEYMOON",
         blurb="Maldives honeymoon — flights, resort stay and transfers arranged together."),
    dict(id="malaysia-tour", name="Malaysia Tour", days=7, nights=6, price=265000, fact="MALAYSIA · TOUR",
         blurb="Malaysia — flights, hotels and transfers arranged by our Lahore team."),
    dict(id="thailand-tour", name="Thailand Tour", days=7, nights=6, price=235000, fact="THAILAND · TOUR",
         blurb="Thailand — flights, hotels and transfers arranged by our Lahore team."),
]
# the twelve city pages that exist under /umrah-packages/, in the order the package pages name the cities
CITIES = ["Lahore", "Karachi", "Islamabad", "Faisalabad", "Multan", "Peshawar", "Sialkot", "Rawalpindi",
          "Gujranwala", "Quetta", "Bahawalpur", "Sargodha"]
# the seven links of today's "Umrah durations" note; the last one now stands alone, so it takes a capital F
DURATIONS = [("5 days", "5-days-umrah"), ("7 days", "7-days-umrah"), ("10 days", "10-days-umrah"),
             ("14 days", "14-days-umrah"), ("15 days", "15-days-umrah"), ("21 days", "21-days-umrah"),
             ("Family Umrah", "family-umrah")]
INCLUDED = ["Umrah visa", "Return airfare from Pakistan", "Hotels in Makkah & Madinah", "Airport transfers",
            "Guided Ziyarat in Makkah & Madinah"]


def pkr(n):
    return "PKR {:,}".format(n)


def build_main():
    o = []
    a = o.append
    a('<main id="main" data-r2="c2">')
    a('<div class="page page-active" id="page-packages" data-route="packages">')
    # ---- banner: every word as before; only a class is added. No button here: the page's WhatsApp link
    #      sits at the foot of the comparison sheet.
    a('  <section class="page-hero c2-hero" style="padding:0">')
    a('    <div class="hero-bg"><img src="/assets/kaaba-hero.jpg" alt="Pilgrims gathered around the Kaaba in Makkah" fetchpriority="high"></div>')
    a('    <div class="hero-scrim" aria-hidden="true"></div>')
    a('    <div class="hero-in">')
    a('      <p class="crumb"><a href="/">Home</a> / Umrah packages <span class="live-url" hidden>Live URL: /umrah-packages</span></p>')
    a('      <h1 style="margin-top:14px">Umrah packages, all-in.</h1>')
    a('      <p class="lede">Return airfare, visa, hotels and transport — one confirmed price before you pay anything. Search, filter and sort below, then enquire on WhatsApp.</p>')
    a('      <div class="hero-facts"><span>From PKR 285,000</span><span>5–21 days</span><span>Departures from 11 cities</span></div>')
    a('    </div>')
    a('  </section>')
    a('  <section class="c2-main" style="padding-bottom:88px">')
    a('    <div class="container">')

    # ---- 1. the comparison sheet: compare, then open a package
    a('      <div class="c2-sheet">')
    a('        <table class="c2-cmp" role="table" aria-label="Umrah packages compared">')
    a('          <thead role="rowgroup"><tr role="row"><td class="c2-x" role="presentation"></td>' + "".join(
        '<th scope="col" role="columnheader">%s</th>' % esc(p["name"]) for p in UMRAH) + '</tr></thead>')
    a('          <tbody role="rowgroup">')
    a('            <tr role="row" class="c2-price"><th scope="row" role="rowheader">From (per person)</th>' + "".join(
        '<td role="cell" class="num"><span class="c2-cur">PKR</span> %s</td>' % "{:,}".format(p["price"]) for p in UMRAH) + '</tr>')
    a('            <tr role="row"><th scope="row" role="rowheader">Duration</th>' + "".join(
        '<td role="cell"><span class="c2-d">%d days</span><span class="c2-sep"> / </span><span class="c2-d">%d nights</span></td>'
        % (p["days"], p["nights"]) for p in UMRAH) + '</tr>')
    a('            <tr role="row"><th scope="row" role="rowheader">Hotels</th>' + "".join(
        '<td role="cell">%s</td>' % esc(p["hotels"]) for p in UMRAH) + '</tr>')
    a('            <tr role="row"><th scope="row" role="rowheader">Transport</th>' + "".join(
        '<td role="cell">%s</td>' % esc(p["transport"]) for p in UMRAH) + '</tr>')
    a('          </tbody>')
    a('          <tfoot role="rowgroup"><tr role="row"><td class="c2-x" role="presentation"></td>' + "".join(
        '<td role="cell"><a class="btn btn-outline" href="/package/%s" aria-label="View package: %s">View package</a></td>'
        % (p["id"], esc(p["name"])) for p in UMRAH) + '</tr></tfoot>')
    a('        </table>')
    a('        <div class="c2-all">')
    a('          <p class="c2-all-k" id="c2AllK">Every package includes</p>')
    a('          <ul class="p-incl" aria-labelledby="c2AllK">' + "".join("<li>%s</li>" % esc(x) for x in INCLUDED) + '</ul>')
    a('          <p class="c2-fine">All prices are “from” rates per person on a quad-sharing basis, confirmed on enquiry.</p>')
    # the phone menu's own link and words
    a('          <a class="c2-wa" href="%s" target="_blank" rel="noopener">WhatsApp us</a>' % WA_PLAIN)
    a('        </div>')
    a('      </div>')

    # ---- 2. the list that search, filter and sort act on
    a('      <div class="c2-browse" id="c2Browse">')
    a('        <div class="c2-tools">')
    a('          <details class="c2-find" id="c2Find">')
    a('            <summary><span>Search, filter and sort</span><svg viewBox="0 0 20 20" aria-hidden="true" focusable="false"><path d="M5 7.5l5 5 5-5"/></svg></summary>')
    a('            <div class="filters" role="search" aria-label="Find a package">')
    a('              <div class="f-row">')
    a('                <div class="f-search"><label for="c2Q">Search packages</label>')
    a('                  <input type="search" id="c2Q" placeholder="Try “Economy”, “Baku” or “Maldives”" autocomplete="off"></div>')
    a('                <div class="f-sort"><label for="c2Sort">Sort by</label>')
    a('                  <select id="c2Sort"><option value="rec">Recommended</option><option value="plo">Price: low to high</option><option value="phi">Price: high to low</option><option value="dlo">Duration: short to long</option><option value="dhi">Duration: long to short</option></select></div>')
    a('              </div>')
    a('              <div class="chips" id="c2Price" role="group" aria-label="Price">')
    a('                <button type="button" class="chip" data-v="all" aria-pressed="true">Any price</button>')
    a('                <button type="button" class="chip" data-v="lt300" aria-pressed="false">Under PKR 300,000</button>')
    a('                <button type="button" class="chip" data-v="b300500" aria-pressed="false">PKR 300,000 – 500,000</button>')
    a('                <button type="button" class="chip" data-v="gt500" aria-pressed="false">PKR 500,000+</button>')
    a('              </div>')
    a('              <div class="chips" id="c2Dur" role="group" aria-label="Duration">')
    a('                <button type="button" class="chip" data-v="all" aria-pressed="true">Any duration</button>')
    a('                <button type="button" class="chip" data-v="le7" aria-pressed="false">Up to 7 nights</button>')
    a('                <button type="button" class="chip" data-v="b8-12" aria-pressed="false">8 – 12 nights</button>')
    a('                <button type="button" class="chip" data-v="ge13" aria-pressed="false">13+ nights</button>')
    a('              </div>')
    a('              <p class="c2-help">Duration filters apply to Umrah packages and tours with a fixed length.</p>')
    a('            </div>')
    a('          </details>')
    # the count (the live line) and the way out; shown while the panel is open or a choice is active
    a('          <div class="c2-status" id="c2Status"><p class="c2-count" id="c2Count" aria-live="polite">10 of 10 packages shown</p>'
      '<button type="button" class="c2-clear" id="c2Clear" hidden>Clear all filters</button></div>')
    a('        </div>')
    a('        <div class="empty" id="c2Empty"><h3>No packages match those filters.</h3><p>Try clearing the duration filter — tours are listed without a fixed length — or widen the price range.</p><p style="margin-top:14px"><button class="btn btn-outline" id="c2EmptyClear" type="button">Clear all filters</button></p></div>')

    # ---- the three Umrah cards: the photograph, the sentence and "Book now"; the name opens the package
    a('        <div class="list-grid c2-list" id="c2Umrah">')
    for p in UMRAH:
        a('          <article class="card" data-c2="%s" data-price="%d" data-nights="%d"><img src="%s" alt="%s" loading="lazy" width="%d" height="%d">'
          '<div class="card-body"><h3><a class="c2-n" href="/package/%s">%s</a></h3><p class="fact c2-f">%s</p><p class="c2-b">%s</p>'
          # today's second duration line stays in the page, hidden from sight and screen readers (it repeats the line above)
          '<p hidden>%d days</p>'
          '<div class="c2-act"><div class="price-row"><span class="price num">%s</span><span class="price-note">from · per person</span></div>'
          '<a class="btn btn-primary" href="/book/%s" aria-label="Book now: %s">Book now</a></div>'
          '</div></article>'
          % (p["id"], p["price"], p["nights"], p["img"], esc(p["alt"]), p["w"], p["h"], p["id"], esc(p["name"]), esc(p["fact"]),
             esc(p["blurb"]), p["days"], pkr(p["price"]), p["id"], esc(p["name"])))
    a('        </div>')

    # ---- 3. the city "filter" becomes links that go somewhere; the durations keep their links
    a('        <div class="c2-jump">')
    a('          <div class="c2-jrow"><p class="c2-jk" id="c2CityK">Departing from</p><ul class="c2-links c2-l6" aria-labelledby="c2CityK">' + "".join(
        '<li><a href="/umrah-packages/%s">%s</a></li>' % (c.lower(), c) for c in CITIES) + '</ul></div>')
    a('          <div class="c2-jrow"><p class="c2-jk" id="c2DurK">Umrah durations</p><ul class="c2-links c2-l7" aria-labelledby="c2DurK">' + "".join(
        '<li><a href="/umrah-packages/%s" data-goto="packages">%s</a></li>' % (slug, esc(t)) for t, slug in DURATIONS) + '</ul></div>')
    a('        </div>')

    # ---- 4. the seven tours: the approved home tour row (name, line, price; the whole row is the link)
    #         plus the tour's one sentence. No thumbnail: seven tours shared four photographs.
    a('        <div class="c2-tours">')
    a('          <div class="c2-th"><h2 id="c2ToursH">International tours.</h2><a class="c2-more" href="/tours">See all tours ›</a></div>')
    a('          <div class="tour-list c2-tl" id="c2Tours">')
    # a line may break after a "·", never before one
    for p in TOURS:
        a('            <a class="tour-item c2-tour" href="/package/%s" data-c2="%s" data-price="%d" data-nights="%d">'
          '<span class="t c2-n" role="heading" aria-level="3">%s</span>'
          '<span class="d"><span class="c2-f">%s</span>&nbsp;· %d&nbsp;days</span>'
          '<span class="p"><small>from · per person</small><b>%s</b></span>'
          '<span class="c2-b">%s</span></a>'
          % (p["id"], p["id"], p["price"], p["nights"], esc(p["name"]), esc(p["fact"]).replace(" ·", "&nbsp;·"), p["days"],
             pkr(p["price"]), esc(p["blurb"])))
    a('          </div>')
    # the caption described the tour photographs; it stays in the page, out of sight with them
    a('          <p class="rep-cap" hidden>Representative photo — not a MavensFLY group.</p>')
    a('        </div>')
    a('      </div>')
    a('    </div>')
    a('  </section>')
    a('</div>')
    a('</main>')
    return "\n".join(o)


# Two parts, both in site.css between the C2 markers, in this order.
# CSS_SITE: only the banner lines. They are written at the weight of the site's own banner rules and no more
# (:where), so the shared inner-banner style (C1), later in the same stylesheet, takes over property by property.
# CSS_PAGE: everything else. It closes the block, so (appended) it is the last thing in site.css and wins every
# tie of specificity against the rules above it, exactly as when it was a separate file loaded after site.css.
CSS_SITE = r"""
/* /umrah-packages banner, weightless so a shared banner style later here wins; the page's rules follow */
.page-hero:where(.c2-hero) .hero-scrim{background:linear-gradient(100deg,rgba(5,16,31,.92) 0%,rgba(10,27,51,.82) 46%,rgba(16,39,72,.42) 100%)}
.page-hero:where(.c2-hero) .hero-in{padding:56px 24px 62px}
.page-hero:where(.c2-hero) .crumb{color:rgba(255,255,255,.88)}
.page-hero:where(.c2-hero) h1{font-size:clamp(32px,3.6vw,48px);line-height:1.06;max-width:28ch;text-wrap:balance}
.page-hero:where(.c2-hero) .lede{max-width:56ch;font-size:18px;line-height:1.6;color:rgba(255,255,255,.95)}
.page-hero:where(.c2-hero) .hero-facts{gap:8px;margin-top:20px}
.page-hero:where(.c2-hero) .hero-facts span{background:rgba(5,16,31,.42);border:1px solid rgba(255,255,255,.26);border-radius:12px;padding:8px 14px;font-size:14px;line-height:1.4;backdrop-filter:blur(6px);-webkit-backdrop-filter:blur(6px)}
@media (min-width:641px) and (max-width:1020px){
  .page-hero:where(.c2-hero) .hero-scrim{background:linear-gradient(100deg,rgba(5,16,31,.92) 0%,rgba(10,27,51,.86) 60%,rgba(16,39,72,.66) 100%)}
  .page-hero:where(.c2-hero) .hero-in{padding:44px 24px 58px}
}
@media (max-width:640px){
  .page-hero:where(.c2-hero) .hero-scrim{background:linear-gradient(180deg,rgba(5,16,31,.78) 0%,rgba(5,16,31,.84) 55%,rgba(10,27,51,.92) 100%)}
  .page-hero:where(.c2-hero) .hero-in{padding:18px 20px 28px}
  .page-hero:where(.c2-hero) h1{font-size:clamp(26px,7.4vw,28px);line-height:1.1;max-width:none}
  .page-hero:where(.c2-hero) .lede{font-size:16px;line-height:1.5;max-width:22em;margin-top:10px}
  .page-hero:where(.c2-hero) .hero-facts{gap:6px;margin-top:14px}
  .page-hero:where(.c2-hero) .hero-facts span{padding:6px 10px;font-size:13px}
}
@media (max-width:360px){.page-hero:where(.c2-hero) .hero-in{padding-left:16px;padding-right:16px}}
"""

CSS_PAGE = r"""/* /umrah-packages, the page's own rules (every class is C2's; they match nothing on other pages). Phone first.
   Corners from the approved set: 10, 12, 14, 16, 24. */
/* layout need, full weight: room under the chips for the sheet to rise into the photograph */
.page-hero.c2-hero .hero-in{padding-bottom:46px}
.c2-main{padding-top:0}
/* 2. comparison sheet: a real table; on a phone each row label is a band above its three values */
.c2-sheet{position:relative;z-index:2;margin-top:-28px;background:#fff;border:1px solid var(--line);border-radius:16px;box-shadow:var(--shadow-e2);overflow:hidden}
.c2-cmp{display:block;width:100%;border-collapse:collapse;font-size:13.5px;line-height:1.35;color:var(--ink800)}
.c2-cmp thead,.c2-cmp tbody,.c2-cmp tfoot{display:block}
.c2-cmp tr{display:grid;grid-template-columns:repeat(3,minmax(0,1fr))}
.c2-cmp .c2-x{display:none}
.c2-cmp th,.c2-cmp td{text-align:left;vertical-align:top;padding:9px 10px 10px;font-weight:600;min-width:0;overflow-wrap:break-word}
.c2-cmp th:nth-child(n+3),.c2-cmp td:nth-child(n+3){border-left:1px solid var(--ink50)}
.c2-cmp th[scope="col"]{font-family:'Montserrat',sans-serif;font-size:14px;font-weight:800;letter-spacing:-.01em;line-height:1.2;padding:13px 10px 11px}
.c2-cmp th[scope="row"]{grid-column:1/-1;padding:4px 10px;background:var(--ink50);font-family:'Montserrat',sans-serif;font-size:12px;font-weight:700;letter-spacing:.06em;text-transform:uppercase;color:var(--text3)}
.c2-cmp .c2-price td{font-family:'Montserrat',sans-serif;font-size:17px;font-weight:800;letter-spacing:-.02em;line-height:1.15;white-space:nowrap}
.c2-cmp .c2-cur{display:block;font-family:'Nunito',sans-serif;font-size:12px;font-weight:700;letter-spacing:.04em;color:var(--text2)}
.c2-cmp .c2-d{display:block}
.c2-cmp .c2-d+.c2-sep+.c2-d{color:var(--text2)}
.c2-cmp .c2-sep{display:none}
.c2-cmp tfoot td{padding:4px 6px 12px}
.c2-cmp tfoot .btn{display:flex;width:100%;min-height:44px;padding:4px 4px;font-size:13px;line-height:1.15;text-align:center;border-width:1.5px}
.c2-all{padding:12px 12px 4px;border-top:1px solid var(--ink50)}
.c2-all-k{font-size:13.5px;font-weight:800;color:var(--ink800);line-height:1.3}
.c2-all .p-incl{flex-direction:column;align-items:flex-start;margin:8px 0 0;gap:6px;font-size:13.5px}
.c2-fine{max-width:32em;margin-top:10px;font-size:12.5px;line-height:1.5;color:var(--text2)}
/* the phone menu's own WhatsApp link, with the mark */
.c2-wa{display:inline-flex;align-items:center;gap:8px;min-height:44px;margin-top:2px;font-size:15px}
.c2-main a,.c2-main summary,.c2-clear{-webkit-tap-highlight-color:transparent}
.c2-wa:active,.c2-more:active,.c2-clear:active{opacity:.6}
@supports ((-webkit-mask-image:none) or (mask-image:none)){
  .c2-wa::before{content:"";flex:none;width:20px;height:20px;background:var(--ok);-webkit-mask:var(--c3-mark,var(--c2-mark)) center/contain no-repeat;mask:var(--c3-mark,var(--c2-mark)) center/contain no-repeat;--c2-mark:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='%23000' stroke-width='2.2' stroke-linecap='round' stroke-linejoin='round'%3E%3Cpath d='M21 12a9 9 0 01-13.2 8L3 21l1.1-4.6A9 9 0 1121 12z'/%3E%3Cpath d='M8.5 11h.01M12 11h.01M15.5 11h.01'/%3E%3C/svg%3E")}
}
/* 3. search, filter and sort: folded away until wanted */
.c2-browse [hidden]{display:none!important}
.c2-tools{position:relative;margin-top:28px}
.c2-find summary{display:flex;align-items:center;justify-content:space-between;gap:10px;min-height:48px;padding:0 16px;border:1.5px solid var(--line);border-radius:10px;background:#fff;font-size:15px;font-weight:700;color:var(--ink800);cursor:pointer;list-style:none;scroll-margin-top:96px}
.c2-find summary::-webkit-details-marker{display:none}
.c2-find summary svg{width:18px;height:18px;flex:none;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.c2-find[open] summary svg{transform:rotate(180deg)}
.c2-find[open] summary{border-color:var(--ink800)}
@media (hover:hover){.c2-find summary:hover{border-color:var(--ink400)}}
.c2-find .filters{margin:10px 0 0;padding:16px;border-radius:16px;z-index:auto}
.c2-find .filters label{display:block;font-size:13px;font-weight:700;margin-bottom:6px}
.c2-find .filters input[type="search"],.c2-find .filters select{font-size:16px;text-overflow:ellipsis}
.c2-find .filters input[type="search"]:focus-visible,.c2-find .filters select:focus-visible{outline:3px solid var(--gold500);outline-offset:2px}
.c2-find .f-sort{flex:1 1 180px}
.c2-help{margin-top:14px;font-size:13px;line-height:1.5;color:var(--text3)}
/* the count line: shown while the panel is open or a choice is active; with the panel open it sits right under
   the panel, in the page's flow. It does not float: a floating line covered the panel's button and controls at
   every width while the page scrolled (a tap landed on the line), so it never covers the panel. */
.c2-status{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:0 12px;min-height:44px;margin-top:8px}
.c2-count{font-size:14px;font-weight:600;color:var(--text2);line-height:1.4}
.c2-clear{min-height:44px;padding:6px 4px;border:0;background:none;font:inherit;font-size:14px;cursor:pointer}
.c2-find:not([open])~.c2-status:not(.c2-on){position:absolute;width:1px;height:1px;min-height:0;margin:0;overflow:hidden;clip-path:inset(50%);white-space:nowrap}
.c2-find[open]~.c2-status{position:relative;z-index:3;padding:2px 10px 2px 16px;background:#fff;border:1px solid var(--line);border-radius:16px;box-shadow:var(--shadow-e2)}
.c2-browse .empty{margin-top:16px}
.c2-browse .empty p{max-width:32em;margin-left:auto;margin-right:auto}
/* 4. Umrah cards: photograph, sentence, price once, "Book now"; the name opens the package */
.c2-list{margin-top:16px;gap:12px}
.c2-list .card{display:grid;grid-template-columns:104px minmax(0,1fr)}
.c2-list .card img{grid-column:1;grid-row:1/3;width:104px;height:0;min-height:100%;aspect-ratio:auto}
.c2-list .card-body{display:contents}
.c2-list .card h3{grid-column:2;grid-row:1;padding:8px 8px 0;font-size:17px}
.c2-list .card h3 a{display:flex;align-items:center;min-height:44px;padding:0 6px;color:inherit;text-decoration:none}
.c2-list .card h3 a::after,.c2-links a::after{content:"\203A";content:"\203A"/"";margin-left:6px}
@media (hover:hover){.c2-list .card h3 a:hover{text-decoration:underline;text-underline-offset:3px}}
.c2-list .card .c2-f{grid-column:2;grid-row:2;padding:0 14px 12px;font-size:12px;line-height:1.4}
.c2-list .card .c2-b{grid-column:1/-1;grid-row:3;padding:12px 14px 0;font-size:14.5px;line-height:1.5;color:var(--text2)}
.c2-list .c2-act{grid-column:1/-1;grid-row:4;display:flex;align-items:center;justify-content:space-between;gap:12px;padding:12px 14px 14px}
.c2-list .card .price-row{display:grid;gap:0;margin:0}
.c2-list .card .price{font-size:19px;line-height:1.2}
.c2-list .card .price-note{font-size:12px}
.c2-list .c2-act .btn{flex:none;margin:0;padding:0 22px}
/* 5. cities and durations: links, each grid shaped to its count */
.c2-jump{display:grid;gap:18px;margin-top:28px}
.c2-jk{font-size:13.5px;font-weight:800;color:var(--ink800);line-height:1.3;margin-bottom:8px}
.c2-links{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:8px;list-style:none}
.c2-l7 li:last-child{grid-column:1/-1}
.c2-links a{display:flex;align-items:center;justify-content:center;min-height:44px;padding:4px 6px;border:1px solid var(--line);border-radius:10px;font-size:14px;font-weight:700;line-height:1.2;text-align:center;color:var(--ink500);text-decoration:none}
@media (hover:hover){.c2-links a:hover{border-color:var(--ink500)}}
.c2-find summary:active,.c2-links a:active,.tour-item.c2-tour:active{background:rgba(14,123,218,.14)}
/* 6. tours: the approved home tour row plus one sentence */
.c2-tours{margin-top:44px;padding-top:32px;border-top:1px solid var(--line)}
.c2-th{display:flex;flex-wrap:wrap;align-items:baseline;justify-content:space-between;gap:4px 16px;margin-bottom:14px}
.c2-th h2{font-size:24px;line-height:1.2}
.c2-more{display:inline-flex;align-items:center;min-height:44px;font-size:15px}
.c2-wa,.c2-clear,.c2-more{font-weight:700;color:var(--ink500);text-decoration:underline;text-underline-offset:3px}
.tour-item.c2-tour{align-items:start;align-content:start}
.c2-tour .d{font-size:12.5px;letter-spacing:.02em;text-wrap:balance}
.c2-tour .p small{font-size:12px}
.c2-tour .c2-b{grid-column:1/-1;max-width:32em;margin-top:6px;font-size:14px;font-weight:400;line-height:1.5;color:var(--text2);text-wrap:balance}
/* motion: the arrow turns as the panel fades in; the lists fade once after a chip, the sort menu or Clear */
@media (prefers-reduced-motion:no-preference){
  .c2-find summary svg{transition:transform var(--dur-normal) var(--ease-out)}
  .c2-fade,.c2-find[open] .filters{animation:c2In var(--dur-normal) var(--ease-out)}
}
@keyframes c2In{from{opacity:.3}to{opacity:1}}
/* narrowest phones */
@media (max-width:350px){
  .c2-cmp th,.c2-cmp td{padding-left:7px;padding-right:7px}
  .c2-cmp th[scope="col"]{font-size:13px}
  .c2-cmp .c2-price td{font-size:15.5px}
  .c2-cmp tfoot td{padding-left:4px;padding-right:4px}
  .c2-cmp tfoot .btn{font-size:12.5px}
  .c2-list .card{grid-template-columns:88px minmax(0,1fr)}
  .c2-list .card img{width:88px}
  .c2-links a{font-size:13px;padding:4px 3px}
  .c2-links a::after{margin-left:4px}
}
/* tablet and up */
@media (min-width:700px){
  .page-hero.c2-hero .hero-in{padding-bottom:80px}
  .c2-sheet{margin-top:-44px}
  .c2-cmp{display:table;table-layout:fixed;font-size:15.5px;line-height:1.4}
  .c2-cmp thead{display:table-header-group}
  .c2-cmp tbody{display:table-row-group}
  .c2-cmp tfoot{display:table-footer-group}
  .c2-cmp tr{display:table-row}
  .c2-cmp .c2-x{display:table-cell;width:22%}
  .c2-cmp th,.c2-cmp td{padding:13px 16px}
  .c2-cmp th:nth-child(n+2),.c2-cmp td:nth-child(n+2){border-left:1px solid var(--ink50)}
  .c2-cmp tbody th,.c2-cmp tbody td{border-top:1px solid var(--ink50)}
  .c2-cmp th[scope="col"]{font-size:17px;padding:18px 16px 14px}
  /* label and value share a baseline */
  .c2-cmp th[scope="row"]{background:none;padding:16px 12px 12px 24px;font-family:'Nunito',sans-serif;font-size:13.5px;font-weight:700;letter-spacing:0;text-transform:none;color:var(--text2)}
  .c2-cmp .c2-price td{font-size:20px;padding-top:15px;padding-bottom:15px}
  .c2-cmp .c2-price th[scope="row"]{padding-top:20px}
  .c2-cmp .c2-cur{display:inline;font:inherit;letter-spacing:inherit;color:inherit}
  .c2-cmp .c2-d,.c2-cmp .c2-sep{display:inline}
  .c2-cmp .c2-d+.c2-sep+.c2-d{color:inherit}
  .c2-cmp tfoot td{padding:6px 16px 18px;border-top:0}
  .c2-cmp tfoot .btn{min-height:48px;font-size:15.5px;border-width:2px}
  .c2-all{display:grid;grid-template-columns:22% minmax(0,1fr);padding:16px 20px 8px 0;align-items:start}
  .c2-all-k{padding:1px 12px 0 24px;font-size:13.5px;font-weight:700;color:var(--text2)}
  .c2-all .p-incl{display:grid;grid-template-columns:repeat(2,max-content);margin:0;padding-left:20px;font-size:14px;gap:8px 22px}
  .c2-fine,.c2-wa{grid-column:2;justify-self:start;margin-left:20px}
  .c2-fine{font-size:13px}
  .c2-tools{margin-top:36px}
  .c2-find summary{width:max-content;margin-left:auto}
  .c2-find .filters{padding:20px}
  .c2-status{justify-content:flex-start;gap:0 16px}
  .c2-find:not([open])~.c2-status.c2-on{position:absolute;left:0;top:0;min-height:48px;margin:0}
  .c2-find[open]~.c2-status{width:max-content;max-width:100%}
  .c2-list{grid-template-columns:repeat(3,minmax(0,1fr));gap:16px}
  .c2-list .card{display:flex}
  .c2-list .card img{width:100%;height:auto;min-height:0;aspect-ratio:16/10}
  .c2-list .card-body{display:flex;padding:8px 18px 18px;gap:8px}
  .c2-list .card h3,.c2-list .card .c2-f,.c2-list .card .c2-b{padding:0}
  .c2-list .card h3{font-size:19px}
  .c2-list .card h3 a{padding:0}
  .c2-list .card .c2-f{margin-top:-6px;font-size:13px}
  .c2-list .card .c2-b{flex:1;font-size:15.5px;line-height:1.6;color:inherit}
  .c2-list .c2-act{flex-wrap:wrap;gap:10px 12px;padding:0;margin-top:6px}
  .c2-list .card .price-row{display:flex;gap:2px 8px}
  .c2-list .c2-act .btn{flex:1 1 auto}
  .c2-jump{gap:20px;margin-top:36px}
  .c2-l6{grid-template-columns:repeat(6,minmax(0,1fr))}
  .c2-l7{grid-template-columns:repeat(6,minmax(0,1fr)) minmax(0,1.6fr)}
  .c2-l7 li:last-child{grid-column:auto}
  .c2-tours{margin-top:56px;padding-top:40px}
  .c2-th h2{font-size:28px}
}
@media (min-width:1021px){
  .c2-list{gap:24px}
  .c2-list .card-body{padding:12px 24px 22px;gap:10px}
  .c2-list .card h3{font-size:20px}
  .c2-list .card .price-row{display:grid;gap:0}
  .c2-list .card .price{font-size:20px}
  .c2-list .c2-act .btn{flex:none}
  .c2-cmp th,.c2-cmp td,.c2-cmp th[scope="col"],.c2-cmp tfoot td{padding-left:20px;padding-right:20px}
  .c2-cmp th[scope="row"]{padding-left:24px;padding-right:12px}
  .c2-cmp th[scope="col"]{font-size:20px}
  .c2-cmp .c2-price td{font-size:26px}
  .c2-cmp .c2-price th[scope="row"]{padding-top:25px}
  .c2-all .p-incl{grid-template-columns:repeat(3,max-content)}
}
/* short phone screens: the price row must clear the bottom bar */
@media (max-width:699px) and (max-height:660px){
  .page-hero.c2-hero .hero-in{padding-top:14px}
  .page-hero.c2-hero h1{font-size:26px}
  .page-hero.c2-hero .lede{font-size:15px;line-height:1.45}
}
@media (max-width:350px) and (max-height:600px){
  .page-hero.c2-hero .hero-in{padding-top:10px;padding-bottom:40px}
  .page-hero.c2-hero h1{font-size:22px;margin-top:4px!important}
  .page-hero.c2-hero .lede{margin-top:6px;font-size:14.5px;line-height:1.4}
  .page-hero.c2-hero .hero-facts{margin-top:8px}
  .c2-cmp th[scope="col"]{padding-top:10px;padding-bottom:8px}
}
"""

JS = r"""/* Round 2, C2: search, filter and sort on /umrah-packages.
   The ten items are in the page's HTML. This file only hides, shows and orders them,
   with the same rules as the list code in main.js (price bands, nights bands, text search, five sort orders). */
(function(){
  'use strict';
  var d=document, $=function(i){ return d.getElementById(i); };
  var box=$('c2Browse'); if(!box) return;
  var groups=[$('c2Umrah'),$('c2Tours')];
  var items=[].slice.call(box.querySelectorAll('[data-c2]'));
  var qEl=$('c2Q'), sortEl=$('c2Sort'), countEl=$('c2Count'), emptyEl=$('c2Empty'), findEl=$('c2Find');
  var statEl=$('c2Status'), clearEl=$('c2Clear'), sumEl=findEl.querySelector('summary'), vv=window.visualViewport;
  var KEY='mfC2', DEF={q:'',price:'all',dur:'all',sort:'rec'}, st={q:'',price:'all',dur:'all',sort:'rec'}, last='';
  items.forEach(function(el,i){
    function t(c){ var n=el.querySelector(c); return n?n.textContent:''; }
    el._i=i; el._p=+el.getAttribute('data-price'); el._n=+el.getAttribute('data-nights');
    el._s=(t('.c2-n')+' '+t('.c2-b')+' '+t('.c2-f')).replace(/\u00a0/g,' ').toLowerCase();
  });
  function ok(el){
    var p=el._p, n=el._n;
    if(st.q && el._s.indexOf(st.q.toLowerCase())<0) return false;
    if(st.price==='lt300' && p>=300000) return false;
    if(st.price==='b300500' && (p<300000||p>500000)) return false;
    if(st.price==='gt500' && p<=500000) return false;
    if(st.dur==='le7' && n>7) return false;
    if(st.dur==='b8-12' && (n<8||n>12)) return false;
    if(st.dur==='ge13' && n<13) return false;
    return true;
  }
  function cmp(a,b){
    var s=st.sort, r=0;
    if(s==='plo') r=a._p-b._p; else if(s==='phi') r=b._p-a._p;
    else if(s==='dlo') r=a._n-b._n; else if(s==='dhi') r=b._n-a._n;
    return r||a._i-b._i;
  }
  /* the count line shows while a choice is active, and carries the way out; when nothing matches and the
     panel is shut, the message below has its own "Clear all filters" */
  function status(){
    var on=!!(st.q||st.price!=='all'||st.dur!=='all'||st.sort!=='rec');
    statEl.classList.toggle('c2-on',on);
    clearEl.hidden=!on||(emptyEl.classList.contains('show')&&!findEl.open);
  }
  /* quiet: while typing, the lists change without the fade (a fade on every key never settles) */
  function render(quiet){
    var shown=0, sig='';
    groups.forEach(function(g){
      var n=0;
      [].slice.call(g.children).sort(cmp).forEach(function(el){
        var on=ok(el); el.hidden=!on;
        if(on){ n++; sig+=el.getAttribute('data-c2')+','; }
        g.appendChild(el);
      });
      g.hidden=!n; shown+=n;
    });
    countEl.textContent=shown+' of '+items.length+' packages shown';
    emptyEl.classList.toggle('show',shown===0);
    groups.forEach(function(g){
      g.classList.remove('c2-fade');
      if(!quiet && last && sig!==last){ void g.offsetWidth; g.classList.add('c2-fade'); }
    });
    last=sig; status();
    try{ sessionStorage.setItem(KEY,JSON.stringify(st)); }catch(e){}
  }
  function press(id,v){
    [].forEach.call($(id).querySelectorAll('.chip'),function(c){ c.setAttribute('aria-pressed',c.getAttribute('data-v')===v?'true':'false'); });
  }
  function show(){ qEl.value=st.q; sortEl.value=st.sort; press('c2Price',st.price); press('c2Dur',st.dur); }
  function chips(id,key){
    $(id).addEventListener('click',function(e){
      var b=e.target.closest('.chip'); if(!b) return;
      st[key]=b.getAttribute('data-v'); press(id,st[key]); render();
    });
  }
  /* the button that was pressed disappears with the filters: focus goes to "Search, filter and sort"
     (the page does not jump for a tap or a click; a keyboard user is taken to the button) */
  function clear(ev){
    st={q:'',price:'all',dur:'all',sort:'rec'}; show(); render();
    sumEl.focus({preventScroll:!!(ev&&ev.detail)});
  }
  chips('c2Price','price'); chips('c2Dur','dur');
  qEl.addEventListener('input',function(){ st.q=this.value.trim(); render(true); });
  sortEl.addEventListener('change',function(){ st.sort=this.value; render(); });
  clearEl.addEventListener('click',clear);
  $('c2EmptyClear').addEventListener('click',clear);
  findEl.addEventListener('toggle',status);
  /* a phone keyboard covers the bottom of the screen: while the search box has focus the count line
     rides just above the keyboard instead of above the bottom bar */
  function lift(){
    var k=0;
    if(d.activeElement===qEl && vv.scale<1.02) k=window.innerHeight-vv.height-vv.offsetTop;
    if(k>80) statEl.style.setProperty('--c2-kb',Math.round(k+8)+'px'); else statEl.style.removeProperty('--c2-kb');
  }
  if(vv){
    vv.addEventListener('resize',lift); vv.addEventListener('scroll',lift);
    qEl.addEventListener('focus',lift); qEl.addEventListener('blur',lift);
  }
  last=items.map(function(el){ return el.getAttribute('data-c2')+','; }).join('');
  /* Back from a package page: put the visitor's choices back; the count line and "Clear all filters"
     say that a choice is active. A fresh visit always starts clear. */
  window.addEventListener('pageshow',function(ev){
    if(ev.persisted) return;
    var back=false, saved=null, k;
    try{
      var nav=performance.getEntriesByType('navigation')[0];
      back=!!nav && nav.type==='back_forward';
      if(back) saved=JSON.parse(sessionStorage.getItem(KEY)||'null');
    }catch(e){}
    if(saved && typeof saved==='object'){
      for(k in DEF) if(typeof saved[k]==='string') st[k]=saved[k].slice(0,80);
      show();
    }else{
      /* some browsers refill the search box and the sort menu by themselves: follow what the controls show */
      st.q=qEl.value.trim(); st.sort=sortEl.value||'rec';
    }
    if(st.q||st.price!=='all'||st.dur!=='all'||st.sort!=='rec') render(true);
  });
})();
"""


def main():
    if len(sys.argv) != 2:
        die("usage: c2_apply.py <site_root>")
    root = pathlib.Path(sys.argv[1])
    page = root / PAGE
    css_path = root / "assets/css/site.css"
    js_path = root / "assets/js/r2-c2.js"
    for p in (page, css_path, root / "assets/js/main.js"):
        if not p.is_file():
            die("missing %s" % p)
    changed = []

    # ---- the page
    src = page.read_text(encoding="utf8")
    opens = list(re.finditer(MAIN_RE, src))
    if len(opens) != 1 or src.count("<main") != 1 or src.count("</main>") != 1:
        die("%s: expected exactly one <main id=\"main\"> ... </main>" % PAGE)
    a = opens[0].start()
    b = src.index("</main>") + len("</main>")
    old_main = src[a:b]
    new_main = build_main()
    if any("\u2192" in t for t in (new_main, CSS_SITE, CSS_PAGE, JS)):
        die("an arrow character slipped into the new markup")
    if old_main != new_main:
        sha = hashlib.sha256(old_main.encode("utf8")).hexdigest()
        if sha != EXPECTED_MAIN_SHA and 'data-r2="c2"' not in old_main[:160]:
            die("%s: <main> is not the block this proposal was built against (sha256 %s). "
                "Rebuild the proposal on the new page before applying." % (PAGE, sha))
    out = src[:a] + new_main + src[b:]
    # the script tag: after the page's last existing script, with the same version stamp
    m = re.search(r'<script src="/assets/js/main\.js(\?v=[0-9.]+)?"></script>', out)
    if not m:
        die("%s: the main.js script tag was not found" % PAGE)
    ver = m.group(1) or ""
    tag = '<script defer src="%s%s"></script>' % (SCRIPT_SRC, ver)
    out = re.sub(r'\n<script defer src="/assets/js/r2-c2\.js[^"]*"></script>', "", out)
    if out.count("</body>") != 1:
        die("%s: expected exactly one </body>" % PAGE)
    out = out.replace("\n</body>", "\n" + tag + "\n</body>")
    if tag not in out:
        die("%s: could not place the script tag" % PAGE)
    # <head> is not touched. The earlier version's one stylesheet line (r2-c2.css) is removed if present;
    # everything else in <head> must stay byte-identical.
    if out.count("</head>") != 1:
        die("%s: expected exactly one </head>" % PAGE)
    if len(re.findall(OLD_LINK_RE, src[: src.index("</head>")])) > 1:
        die("%s: <head> links r2-c2.css more than once; this script removes only the one line it added" % PAGE)
    out = re.sub(OLD_LINK_RE, "", out)
    head_old = re.sub(OLD_LINK_RE, "", src[: src.index("</head>")])
    head_new = out[: out.index("</head>")]
    if head_new != head_old or "r2-c2.css" in head_new:
        die("%s: <head> would change beyond removing the earlier version's stylesheet line" % PAGE)
    if len(re.findall(r'<link rel="stylesheet" href="/assets/css/site\.css(\?v=[0-9.]+)?">', head_new)) != 1:
        die("%s: expected exactly one site.css link in <head>" % PAGE)
    # the earlier version's own stylesheet may go only if no other page links it
    old_css_path = root / OLD_CSS_FILE
    for h in sorted(root.rglob("*.html")):
        if ".git" in h.relative_to(root).parts or h == page:
            continue
        if "/assets/css/r2-c2.css" in h.read_text(encoding="utf8", errors="replace"):
            die("%s links /assets/css/r2-c2.css; this script removes that file" % h.relative_to(root))

    # ---- the stylesheet block: banner lines, then the page's own rules, all between the C2 markers
    css = css_path.read_text(encoding="utf8")
    block = CSS_START + CSS_SITE.rstrip("\n") + "\n" + CSS_PAGE.rstrip("\n") + "\n" + CSS_END + "\n"
    if css.count(CSS_START) > 1 or css.count(CSS_END) > 1:
        die("site.css: the C2 markers appear more than once")
    if (CSS_START in css) != (CSS_END in css):
        die("site.css: one C2 marker without the other")
    if CSS_START in css:
        i = css.index(CSS_START)
        j = css.index(CSS_END, i) + len(CSS_END)
        if css[j:j + 1] == "\n":
            j += 1
        new_css = css[:i] + block + css[j:]
    else:
        if "/* ==== end approved design ==== */" not in css:
            die("site.css: the approved design block was not found; this is not the stylesheet C2 builds on")
        new_css = css + ("" if css.endswith("\n") else "\n") + block

    # ---- every check has passed: only now is anything written
    if out != src:
        page.write_text(out, encoding="utf8")
        changed.append(PAGE)
    if new_css != css:
        css_path.write_text(new_css, encoding="utf8")
        changed.append("assets/css/site.css")

    # ---- the earlier version's own stylesheet: its rules are now in site.css
    if old_css_path.is_file():
        old_css_path.unlink()
        changed.append(OLD_CSS_FILE + " (removed)")

    # ---- the script file
    if not js_path.is_file() or js_path.read_text(encoding="utf8") != JS:
        js_path.write_text(JS, encoding="utf8")
        changed.append("assets/js/r2-c2.js")

    print("c2_apply: " + ("changed " + ", ".join(changed) if changed else "nothing to change"))


if __name__ == "__main__":
    main()
