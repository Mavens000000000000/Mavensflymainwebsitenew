#!/usr/bin/env python3
"""Round 2, proposal C7: package page.

Usage: c7_apply.py <site_root>

What it changes (and nothing else):
  1. The ten pages package/<name>/index.html (3 Umrah packages, 7 tours).
       <head>    not touched: byte-identical (checked before writing). The earlier version's one stylesheet line
                 (assets/css/r2-c7.css) is removed if present.
       <main>    gets data-r2="c7" (this proposal owns the page; C1 and C4 leave it alone).
       banner    the shared inner banner: headline, the facts as the approved dark chips (duration, place),
                 the price line ("From PKR ... per person"), on tour pages the check-marked line. A banner
                 paragraph longer than 155 characters moves, whole and unchanged, to directly below the banner
                 (the first paragraph of the page's text column). A space before a dash or an ampersand in a
                 headline becomes a no-break space (no word changes). Tablet-only buttons, no arrows.
       summary   the box is removed; its facts are in the banner, its buttons are the tablet banner buttons.
       plan      (Umrah pages) the itinerary is an ordered list with every sentence in full; the route strip
                 moves up under the plan's introduction.
       closing   the second pair of buttons under "Next steps" goes; the words of the sentence that described
                 them become ordinary text links ("Request a quote", "message us on WhatsApp"; tours: "Message
                 us on WhatsApp"). "Other Umrah tiers" becomes the home page's row list after the text column;
                 the tier the page is about is plain text (not a link to itself), marked aria-current.
       card      the booking card moves to straight after the banner in the page, so the keyboard reaches it
                 where it is seen: from 1021 px the banner and the text are two rows of one grid and the card
                 spans both beside the headline (no negative margin); on tablets and phones it sits under the
                 banner with its reassurances (its price and buttons are in the banner or the price strip).
                 On tour pages the guide link closes the card.
       strip     the price strip's content only (price, "from · per person", the button named for what it
                 does): "Book now" (+ a WhatsApp button marked data-r2-generic, which C3 hides where its bar
                 shows) on Umrah pages, "Enquire on WhatsApp" on tour pages. The strip's own tag, position and
                 size are not touched. It accepts the button label as the base has it or as C3 renames it.
     No sentence is removed from any page. Button names changed: see NEW_WORDS at the end.
  2. assets/js/main.js, function fillDetail only (lines 123 to 142 on branch go-4): it no longer cuts the
     itinerary to seven words, writes list items instead of <details>, and skips an element a page does not
     have.
  3. assets/css/site.css: every C7 rule, in ONE block between the round 2 C7 markers (replaced in place if
     present, else appended at the end of the file). No other stylesheet, no extra <link>, no extra request.
     Inside the block, in this order:
       a. the banner lines, written at the weight of the site's own banner rules (.page-hero:where(.c7-hero)
          ...), so that the shared inner banner (C1), which comes later in the same stylesheet, wins property
          by property;
       b. the page's own rules (CSS_PAGE). They close the block and, when it is appended, site.css, so they
          beat every earlier site.css rule of equal specificity: the same cascade as the earlier version, where
          they were a separate file loaded after site.css. Blocks that proposals later in the fixed order
          append after this one follow it; where one of their rules of equal weight would take over a C7
          declaration, that declaration is written one class heavier (.c7-b.c7-b: white-space, against C6's
          .btn{text-wrap:balance}). Checked on all eight combined: computed styles equal to the own-file
          version.
  4. Leftovers of the earlier version: assets/css/r2-c7.css is deleted (the script stops if a page other than
     the ten still links it).

Idempotent: a second run changes no file. Everything is read and checked first; nothing is written unless all
ten pages and main.js match. Works on the base alone and after C3 and C2 (the earlier scripts in the order).
"""
import html as htmllib
import pathlib
import re
import sys

ID = "C7"
TITLE = "Package page"
CSS_START = "/* ==== round 2 %s: %s ==== */" % (ID, TITLE)
CSS_END = "/* ==== end round 2 %s ==== */" % ID
OLD_CSS_FILE = "assets/css/r2-c7.css"   # the earlier version's own stylesheet: removed if present
OLD_LINK_RE = r'\n<link rel="stylesheet" href="/assets/css/r2-c7\.css[^"]*">'

UMRAH = ["umrah-economy-15", "umrah-executive-10", "umrah-vip-7"]
TOURS = ["4-countries-tour", "baku-tour", "dubai-tour", "malaysia-tour", "maldives-honeymoon",
         "thailand-tour", "turkey-tour"]

# A banner paragraph longer than this moves to directly below the banner (the same limit as C1).
LONG_LEDE = 155

# The ten headlines as the base has them: the no-break spaces are only written into these exact texts.
H1 = {
    "4-countries-tour": "4 Countries Tour — 10 days.",
    "baku-tour": "Azerbaijan Tour Package — 5 days.",
    "dubai-tour": "Dubai Tour from Lahore — 5 days.",
    "malaysia-tour": "Malaysia Tour — Kuala Lumpur &amp; Langkawi — 7 days.",
    "maldives-honeymoon": "Maldives Honeymoon Escape — 6 days.",
    "thailand-tour": "Thailand Tour — Bangkok &amp; Phuket — 7 days.",
    "turkey-tour": "Turkey Tour — Istanbul &amp; Cappadocia — 8 days.",
    "umrah-economy-15": "Economy Umrah",
    "umrah-executive-10": "Executive Umrah",
    "umrah-vip-7": "VIP Umrah",
}

# the WhatsApp drawing of the inner banners (C1), one colour (--wa); C3's mark replaces it where C3 is present
WA_SVG = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M21 12a9 9 0 01-13.2 8L3 21l1.1-4.6A9 9 0 1121 12z"/>'
          '<path d="M8.5 11h.01M12 11h.01M15.5 11h.01"/></svg>')

CHECK = ("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 16 16'%3E%3Cpath d='M4.5 8.3l2.2 2.2 4.8-5' "
         "fill='none' stroke='%230052A6' stroke-width='1.8' stroke-linecap='round' stroke-linejoin='round'/%3E%3C/svg%3E")

# ---------------------------------------------------------------------------------------------------
# site.css, first part of the C7 block: the banner lines. They copy the shared inner-banner recipe (the approved home banner as C1
# extends it) at the weight of the site's own banner rules, so this block beats the old banner rules above it
# and loses, property by property, to the shared banner style (C1) that the fixed order puts after it.
CSS_SITE = r"""
/* package banners: the shared inner-banner recipe, weightless (:where) so a shared banner style later in
   this stylesheet wins; the package pages' own rules follow */
.page-hero:where(.c7-hero) .hero-scrim{background:linear-gradient(100deg,rgba(5,16,31,.92) 0%,rgba(10,27,51,.82) 46%,rgba(16,39,72,.42) 100%)}
.page-hero:where(.c7-hero) .hero-in{padding:56px 24px 62px}
.page-hero:where(.c7-hero) .crumb{color:rgba(255,255,255,.88)}
.page-hero:where(.c7-hero) h1{font-size:clamp(32px,3.6vw,48px);line-height:1.06;max-width:28ch;text-wrap:balance;overflow-wrap:break-word}
.page-hero:where(.c7-hero) .lede{max-width:34rem;font-size:18px;line-height:1.6;color:rgba(255,255,255,.95)}
.page-hero:where(.c7-hero) .hero-facts{gap:8px;margin-top:20px}
.page-hero:where(.c7-hero) .hero-facts span{background:rgba(5,16,31,.42);border:1px solid rgba(255,255,255,.26);border-radius:12px;padding:8px 14px;font-size:14px;line-height:1.4;backdrop-filter:blur(6px);-webkit-backdrop-filter:blur(6px)}
.page-hero:where(.c7-hero) .hero-credit{top:auto;bottom:14px;right:max(24px,calc(50% - var(--wrap)/2 + 24px));font-size:12px;color:rgba(255,255,255,.92);background:rgba(5,16,31,.78)}
@media (min-width:641px) and (max-width:1020px){
  .page-hero:where(.c7-hero) .hero-scrim{background:linear-gradient(100deg,rgba(5,16,31,.92) 0%,rgba(10,27,51,.86) 60%,rgba(16,39,72,.66) 100%)}
  .page-hero:where(.c7-hero) .hero-in{padding:44px 24px 58px}
}
@media (max-width:640px){
  .page-hero:where(.c7-hero) .hero-scrim{background:linear-gradient(180deg,rgba(5,16,31,.78) 0%,rgba(5,16,31,.84) 55%,rgba(10,27,51,.92) 100%)}
  .page-hero:where(.c7-hero) .hero-in{padding:18px 20px 28px}
  .page-hero:where(.c7-hero) h1{font-size:clamp(26px,7.4vw,28px);line-height:1.1;max-width:none}
  .page-hero:where(.c7-hero) .lede{font-size:16px;line-height:1.5;max-width:22em;margin-top:10px}
  .page-hero:where(.c7-hero) .hero-facts{gap:6px;margin-top:14px}
  .page-hero:where(.c7-hero) .hero-facts span{padding:5px 8px;font-size:13px}
  .page-hero:where(.c7-hero) .hero-credit{position:relative;display:block;right:auto;bottom:auto;margin:-14px 20px 10px;padding:0;background:none;border-radius:0;line-height:1.4}
}
@media (max-width:360px){
  .page-hero:where(.c7-hero) .hero-in{padding-left:16px;padding-right:16px}
  .page-hero:where(.c7-hero) .hero-credit{margin-left:16px;margin-right:16px}
}
"""

# ---------------------------------------------------------------------------------------------------
# site.css, second part of the C7 block: everything else. It closes the block, so (appended) it is the last thing
# in site.css and wins every tie of specificity against the rules above it, exactly as when it was a separate
# file loaded after site.css. Phone first in reading, corners from the approved set only (10 buttons, 12 chips,
# 14 rows, 16 strips and panels, 24 cards).
CSS_PAGE = r"""/* the ten /package/ pages, their own rules (they match nothing on other pages). The banner itself is the
   shared inner banner; these add the price line, the check line, the tablet buttons and the layout. */
.c7-hero,.c7-body{--c7-ok:url("__CHECK__")}
.c7-sr{position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%);white-space:nowrap}

/* ---------- 1. banner: the price line is C7's one banner idea ---------- */
.c7-price{display:flex;flex-wrap:wrap;align-items:baseline;gap:0 8px;margin-top:14px;font-size:15px;font-weight:600;line-height:1.3;color:rgba(255,255,255,.95)}
.c7-price b{font-family:'Montserrat',sans-serif;font-size:32px;font-weight:800;letter-spacing:-.02em;line-height:1.15;color:#fff}
.c7-tag{display:flex;align-items:center;gap:8px;margin-top:12px;font-size:15px;font-weight:700;line-height:1.4}
.c7-tag::before{content:"";width:18px;height:18px;flex:none;border-radius:50%;background:var(--gold200) var(--c7-ok) center/18px no-repeat}
.c7-cta{display:flex;flex-wrap:wrap;gap:12px;margin-top:22px}
.c7-go{gap:10px;background:#fff;color:var(--ink800);border-color:#fff}
.c7-go svg,.c7-b svg{width:20px;height:20px;flex:none;fill:none;stroke:var(--wa);stroke-width:2.2;stroke-linecap:round;stroke-linejoin:round}
.c7-go,.c7-b,.c7-row{-webkit-tap-highlight-color:transparent;touch-action:manipulation}
.c7-go:focus-visible,.c7-b:focus-visible{border-radius:10px}
.c7-go:active{background:var(--gold100);border-color:var(--gold100)}
@media (hover:hover){.c7-go:hover{background:var(--gold100);border-color:var(--gold100)}}
/* the banner's entrance: what C7 adds after the fourth line arrives with the fourth, in reading order */
.c7-hero .hero-in>*:nth-child(n+5){animation-delay:.24s}
/* a control reached with the keyboard is not left under the fixed header or the bars */
[data-r2="c7"] a{scroll-margin:132px 0 104px}

/* ---------- 2. the page below the banner ------------------------------- */
.c7-body{padding-top:40px}
.c7-body h2{margin:0 0 10px;font-size:clamp(24px,3vw,32px);text-wrap:balance}
.c7-body h3{margin:36px 0 12px;padding-top:28px;border-top:1px solid var(--line);font-size:20px}
.c7-body p+p{margin-top:12px}
/* a long banner paragraph, moved whole: the page's opening paragraph, on the page background */
.c7-text .c7-intro{margin-bottom:28px;font-size:16px;line-height:1.65;color:var(--text);text-wrap:pretty}
/* the plan: the route at a glance, then every day in full */
.c7-body .c7-sub{margin:22px 0 8px;padding:0;border:0;font-size:15px;letter-spacing:0}
.c7-body .route{flex-wrap:nowrap;align-items:flex-start;justify-content:space-between;margin:0;padding:14px 18px;background:#fff;border:1px solid var(--line);border-radius:16px}
.c7-body .stop{min-width:0;text-align:left}
.c7-body .stop b{font-size:14.5px;line-height:1.3}
.c7-body .stop span{display:block;font-size:12.5px;line-height:1.35;color:var(--text2)}
.c7-body .leg{min-width:12px;height:auto;margin:0;background:none;text-align:center}
.c7-body .leg::after{content:"\203A";position:static;border:0;font-size:17px;font-weight:800;line-height:1.1;color:var(--gold600)}
ol.itin{list-style:none;margin-top:16px}
ol.itin li{position:relative;padding:0 0 20px 30px}
/* solid dots on the line: a timeline, not boxes to tick */
ol.itin li::before{content:"";position:absolute;left:5px;top:7px;width:10px;height:10px;border-radius:50%;background:var(--ink500)}
ol.itin li::after{content:"";position:absolute;left:9px;top:21px;bottom:-1px;width:2px;background:var(--ink100)}
ol.itin li:last-child{padding-bottom:0}
ol.itin li:last-child::after{content:none}
ol.itin .d{display:block;font-family:'Montserrat',sans-serif;font-size:13px;font-weight:700;line-height:1.6;color:var(--ink500);font-variant-numeric:tabular-nums}
ol.itin p{margin-top:1px;font-size:16px;line-height:1.55;color:var(--text)}
/* included and not included: one panel, a check mark and a dash */
.c7-body .incl-grid{gap:0;overflow:hidden;background:#fff;border:1px solid var(--line);border-radius:16px}
.c7-body .incl{border:0;border-radius:0;padding:20px 22px}
.c7-body .incl+.incl{border-left:1px solid var(--line)}
.c7-body .incl h4{font-family:'Montserrat',sans-serif;font-size:14px}
.c7-body .incl ul{list-style:none;padding-left:0;gap:10px}
.c7-body .incl li{position:relative;padding-left:30px;line-height:1.45;color:var(--text)}
.c7-body .incl li::before{content:"";position:absolute;left:0;top:1px;width:20px;height:20px;border-radius:50%;background:var(--gold100) var(--c7-ok) center/20px no-repeat}
.c7-body .no li{color:var(--text2)}
.c7-body .no li::before{background:var(--mist)}
.c7-body .no li::after{content:"";position:absolute;left:6px;top:10px;width:8px;height:2px;border-radius:1px;background:var(--text3)}
.c7-more a,.c7-link{display:inline-flex;align-items:center;min-height:44px;font-size:15.5px;font-weight:700;color:var(--ink500);text-underline-offset:3px}
/* other tiers: the home page's row (name, length under it, price in blue on the right); this page is plain text */
.c7-tiers{min-width:0}
.c7-body .c7-tiers h3{margin-top:0}
.c7-tiers ul{list-style:none;display:grid;gap:8px;padding:0}
.c7-row{display:grid;grid-template-columns:1fr auto;gap:2px 16px;align-items:center;padding:14px 18px;background:#fff;border:1px solid var(--line);border-radius:14px;box-shadow:var(--shadow-e1);text-decoration:none;font-variant-numeric:tabular-nums;transition:transform var(--dur-normal) var(--ease-out),box-shadow var(--dur-normal) var(--ease-out),background-color var(--dur-fast) var(--ease-out)}
.c7-row .t{font-size:16px;font-weight:800;line-height:1.3;color:var(--ink800)}
.c7-row .d{grid-column:1;font-size:13.5px;font-weight:600;line-height:1.4;color:var(--text2)}
.c7-row .p{grid-row:1/3;grid-column:2;text-align:right}
.c7-row .p small{display:block;font-size:12px;font-weight:600;line-height:1.2;color:var(--text2)}
.c7-row .p b{font-size:17px;font-weight:800;color:var(--ink500);white-space:nowrap}
.c7-row[aria-current]{background:none;border-color:transparent;box-shadow:none}
.c7-row[aria-current] .t,.c7-row[aria-current] .p b{color:var(--text2)}
a.c7-row:active{background:rgba(14,123,218,.14)}
.c7-row:focus-visible{border-radius:14px}
@media (hover:hover){a.c7-row:hover{transform:translateY(-2px);box-shadow:var(--shadow-e2)}}
@media (prefers-reduced-motion:reduce){.c7-row:hover{transform:none}}

/* ---------- 3. the booking card: the price at the action ---------------- */
.c7-buy{display:grid;gap:10px}
.c7-buy .price-row{margin:0 0 8px}
.c7-buy .btn{margin-top:0}
.c7-card .fine{color:var(--text2)}
.c7-card .c7-link{margin-top:6px}

/* ---------- 4. the price strip on phones: what it says, not where it sits */
:where([data-r2="c7"] .sticky-price) .sp{min-width:0;white-space:nowrap;line-height:1.2}
:where([data-r2="c7"] .sticky-price) .sp b{display:block;line-height:1.2}
.c7-b{flex:none;gap:8px;padding:0 14px;font-size:15px}
/* one line per strip button. The class is doubled so a later rule of one class in site.css (C6's
   .btn{text-wrap:balance}, whose shorthand resets the wrapping) cannot undo it: the same result as when these
   rules were a separate file loaded after site.css */
.c7-b.c7-b{white-space:nowrap}
.c7-wa{margin:0 -6px 0 -4px;padding:0 11px;background:#fff;border-color:var(--ink800);color:var(--ink800)}
.c7-wa svg{display:none;width:24px;height:24px}

/* ---------- reading column: one measure from tablets up (34rem) -------- */
@media (min-width:641px){.c7-text p,.c7-text li{max-width:34rem}}
/* ---------- desktop: the card comes straight after the banner in the page and sits beside the headline:
   the banner and the page below are the two rows of one grid, the card spans both from the top ---------- */
@media (min-width:1021px){
  main[data-r2="c7"] .page.page-active{display:grid;grid-template-columns:minmax(0,1fr)}
  .c7-hero{grid-area:1/1}
  .c7-body{grid-area:2/1}
  .c7-card{grid-area:1/1/3;align-self:start;justify-self:end;z-index:5;width:calc((min(100%,var(--wrap)) - 88px)*5/12);margin:74px max(24px,calc((100% - var(--wrap))/2 + 24px)) 0 0;box-shadow:var(--shadow-e2)}
  .page-hero.c7-hero .hero-in{min-height:330px}
  .page-hero.c7-hero .hero-in>*{max-width:calc(58.33% - 32px)}
  .page-hero.c7-hero .hero-in>.lede{max-width:min(34rem,58.33% - 32px)}
  /* the photo credit moves to the left: the booking card covers the right of the picture */
  .page-hero.c7-hero .hero-credit{right:auto;left:max(24px,calc(50% - var(--wrap)/2 + 24px))}
  /* the booking card beside the headline carries the price, the action and the name */
  .c7-price,.c7-cta{display:none}
  .c7-name{position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%);white-space:nowrap}
  .c7-tiers{grid-column:1}
  .c7-text p,.c7-text li,.c7-text .c7-intro{font-size:17px}
  .c7-text .c7-intro{line-height:1.7}
}
/* ---------- tablet and phone: the price and its buttons are in the banner (tablet) or the price strip
   (phone); straight after the banner the card keeps its reassurances and, on tour pages, the guide link -- */
@media (max-width:1020px){
  .c7-buy{display:none}
  .c7-card{margin:20px auto 0;padding:0 24px;max-width:var(--wrap);background:none;border:0;border-radius:0;box-shadow:none}
  .c7-card .fine{max-width:34rem;font-size:14px}
  .c7-card .fine:first-of-type{margin-top:0}
}
/* ---------- phone ------------------------------------------------------- */
@media (max-width:640px){
  .c7-price{margin-top:12px}
  .c7-price b{font-size:clamp(22px,7vw,30px)}
  .c7-tag{margin-top:10px;font-size:14.5px}
  /* the price strip at the foot of the screen is the action on a phone */
  .c7-cta{display:none}
  .c7-body{padding-top:28px}
  .c7-body .container{padding:0 20px}
  .c7-body .detail-grid{gap:28px}
  .c7-body h3{margin-top:30px;padding-top:24px;font-size:19px}
  .c7-text .c7-intro{margin-bottom:24px}
  /* six stops in two rows of three */
  .c7-body .route{display:grid;grid-template-columns:minmax(0,1fr) 16px minmax(0,1fr) 16px minmax(0,1fr);row-gap:12px;padding:14px}
  .c7-body .leg{min-width:0;align-self:center}
  .c7-body .leg:nth-child(6){display:none}
  .c7-body .incl{padding:18px}
  .c7-body .incl+.incl{border-left:0;border-top:1px solid var(--line)}
  .c7-card{padding:0 20px}
  .c7-row{padding:12px 16px}
}
@media (max-width:360px){.c7-body .container,.c7-card{padding:0 16px}}
/* narrower phones: the strip's WhatsApp button keeps its mark and drops its word, and the tour button drops
   "Enquire on" (the link's name for screen readers is in its aria-label) */
@media (max-width:384px){
  .c7-wa{width:48px;padding:0}
  .c7-wa svg{display:block}
  .c7-wa span{display:none}
}
@media (max-width:389px){.c7-opt{display:none}}
/* under 360 px "from · per person" stays in view: the price is a starting price, and hiding the words would not
   make the strip lower (its height is the 48 px button) */
@media (max-width:359px){.c7-b{padding:0 12px}}
""".replace("__CHECK__", CHECK)

# ---------------------------------------------------------------------------------------------------
# assets/js/main.js: function fillDetail (lines 123 to 142 on go-4)
JS_OLD = """  function fillDetail(id){
    var d=DETAIL[id]; if(!d) return;
    $('dName').textContent=d.name; $('dCrumb').textContent=d.name; $('dUrl').textContent='Live URL: '+d.url;
    $('dLede').textContent=d.lede; $('dHeroImg').src=d.img;
    $('dFact1').textContent=d.dur; $('dFact2').textContent='From '+d.price;
    $('dDur').textContent=d.dur; $('dPrice').textContent=d.price;
    $('dSuits').textContent=d.suits; $('dInclExtra').textContent=d.extra;
    var wa='https://wa.me/923257359610?text='+encodeURIComponent('Assalam-o-Alaikum, I am interested in the '+d.name+' package ('+d.dur+', from '+d.price+'). Please share the confirmed plan and price.');
    ['dWa','dWa2','dSideWa'].forEach(function(i){ $(i).href=wa; });
    ['dBook','dQuote','dSideBook','dStickyBook'].forEach(function(i){ $(i).href='/book/'+id; });
    $('dSideName').textContent=d.name+' · '+d.dur; $('dSidePrice').textContent=d.price;
    $('dStickyPrice').textContent=d.price; $('dStickyName').textContent=d.name+' · from · per person';
    var it=$('dItin'); it.innerHTML='';
    d.itin.forEach(function(pair,i){
      var det=document.createElement('details'); if(i===0) det.open=true;
      var t=pair[1].split(' ').slice(0,7).join(' ')+' …';
      det.innerHTML='<summary><span class="d">'+pair[0]+'</span><span>'+t+'</span></summary><p>'+pair[1]+'</p>';
      it.appendChild(det);
    });
  }
"""
JS_NEW = """  function fillDetail(id){
    var d=DETAIL[id]; if(!d) return;
    /* a page may leave an element out: write only into what is there */
    function put(i,v,p){ var e=$(i); if(e) e[p||'textContent']=v; }
    put('dName',d.name); put('dCrumb',d.name); put('dUrl','Live URL: '+d.url);
    put('dLede',d.lede); put('dHeroImg',d.img,'src');
    put('dFact1',d.dur); put('dFact2','From '+d.price);
    put('dDur',d.dur); put('dPrice',d.price);
    put('dSuits',d.suits); put('dInclExtra',d.extra);
    var wa='https://wa.me/923257359610?text='+encodeURIComponent('Assalam-o-Alaikum, I am interested in the '+d.name+' package ('+d.dur+', from '+d.price+'). Please share the confirmed plan and price.');
    ['dWa','dWa2','dSideWa'].forEach(function(i){ put(i,wa,'href'); });
    ['dBook','dQuote','dSideBook','dStickyBook'].forEach(function(i){ put(i,'/book/'+id,'href'); });
    put('dSideName',d.name+' · '+d.dur); put('dSidePrice',d.price);
    put('dStickyPrice',d.price); put('dStickyName',d.name+' · from · per person');
    /* the day plan in full: one list item per step, nothing cut and nothing to open */
    var it=$('dItin'); if(!it) return;
    it.innerHTML='';
    d.itin.forEach(function(pair){
      var li=document.createElement('li');
      li.innerHTML='<span class="d">'+pair[0]+'</span><p>'+pair[1]+'</p>';
      it.appendChild(li);
    });
  }
"""



def die(msg):
    sys.stderr.write("c7_apply: STOP: %s\n" % msg)
    sys.exit(1)


def one(pattern, text, what, page, flags=re.S):
    """The single match of pattern in text, or stop."""
    found = list(re.finditer(pattern, text, flags))
    if len(found) != 1:
        die("%s: expected exactly one %s, found %d" % (page, what, len(found)))
    return found[0]


def sub_one(pattern, repl, text, what, page, flags=re.S):
    m = one(pattern, text, what, page, flags)
    new = repl(m) if callable(repl) else repl
    return text[:m.start()] + new + text[m.end():]


def text_of(s):
    return htmllib.unescape(re.sub(r"<[^>]+>", "", s))


HERO_OPEN = '  <section class="page-hero" style="padding:0">\n'
HERO_OPEN_NEW = '  <section class="page-hero c7-hero" style="padding:0">\n'
BODY_OPEN = '  <section style="padding-bottom:88px">\n    <div class="container">\n'
BODY_OPEN_NEW = '  <section class="c7-body" style="padding-bottom:88px">\n    <div class="container">\n'
GRID_OPEN = '      <div class="detail-grid">\n        <div>\n'
GRID_OPEN_NEW = '      <div class="detail-grid">\n        <div class="c7-text">\n'
PRICE_NOTE = '<div style="font-size:13px;color:var(--text3);font-weight:500;margin-top:4px">from · per person</div>'
NAME_STYLE = 'style="font-size:13px;font-weight:700;letter-spacing:.08em;text-transform:uppercase;color:var(--text3)"'
TEL = '<a href="tel:+923257359610" style="font-weight:700;color:var(--ink800)">+92 325 7359610</a>'
CALL = '          <p class="fine">Prefer to talk first? Call ' + TEL + ' or visit our Lahore office.</p>\n'
LINK_STYLE = 'style="font-weight:700;color:var(--ink500)"'
PRICE_RE = r"PKR \d{3},\d{3}"
WA_RE = r'https://wa\.me/923257359610\?text=[^"<> ]+'
# the strip's button, as the base has it and as C3 (which runs first) renames it
# C3 writes the tour label as one inline span whose first words hide on narrow phones
STRIP_LABELS = r'(?:Enquire →|Book now|WhatsApp enquiry|Enquire on WhatsApp|WhatsApp|<span><span class="c3-opt">Enquire on </span>WhatsApp</span>)'


def headline(page, h1):
    """No-break space before a dash or an ampersand, on the exact base text only."""
    if h1 != H1[page]:
        die("%s: the headline is not the text this script was written against: %r" % (page, h1))
    new = h1.replace(" — ", "&nbsp;— ").replace(" &amp; ", "&nbsp;&amp; ")
    if text_of(new).replace("\xa0", " ") != text_of(h1):
        die("%s: the headline's words would change" % page)
    return new


def price_line(price, price_id=""):
    return '      <p class="c7-price"><span>From</span> <b class="num"%s>%s</b> <span>per person</span></p>\n' % (price_id, price)


def lede_split(lede_html):
    """True when the banner paragraph is short enough to stay in the banner."""
    return len(text_of(lede_html)) <= LONG_LEDE


def strip(main, page, kind, pid):
    """The price strip's content: anchored to its price line and its one button, whatever C3 named it."""
    m = one(r'    <div class="sp"><b class="num"(?: id="dStickyPrice")?>(?P<price>' + PRICE_RE + r')</b>'
            r'<span(?: id="dStickyName")?>[^<]+ · from · per person</span></div>\n'
            r'    <a (?P<attrs>[^>]*)>' + STRIP_LABELS + r'</a>\n', main, "price strip content", page)
    attrs = m.group("attrs")
    if 'class="btn btn-primary' not in attrs:
        die("%s: the price strip's button is not the site's primary button" % page)
    href = re.search(r'href="([^"]+)"', attrs).group(1)
    price = m.group("price")
    if kind == "umrah":
        if href != "/book/" + pid or 'id="dStickyBook"' not in attrs:
            die("%s: the price strip's button does not open this package's booking form" % page)
        return main[:m.start()] + (
            '    <div class="sp"><b class="num" id="dStickyPrice">%s</b><span>from · per person</span></div>\n' % price
            + '    <a class="btn btn-wa c7-b c7-wa" href="%s" target="_blank" rel="noopener" aria-label="WhatsApp enquiry" data-r2-generic>%s<span>WhatsApp</span></a>\n'
            % (UMRAH_WA[0], WA_SVG)
            + '    <a class="btn btn-primary c7-b" id="dStickyBook" href="/book/%s" style="min-height:48px">Book now</a>\n' % pid) + main[m.end():]
    if not re.fullmatch(WA_RE, href):
        die("%s: the price strip's button does not open WhatsApp" % page)
    return main[:m.start()] + (
        '    <div class="sp"><b class="num">%s</b><span>from · per person</span></div>\n' % price
        + '    <a class="btn btn-primary c7-b" href="%s" target="_blank" rel="noopener" style="min-height:48px" aria-label="Enquire on WhatsApp">'
          '%s<span><span class="c7-opt">Enquire on </span>WhatsApp</span></a>\n' % (href, WA_SVG)) + main[m.end():]


UMRAH_WA = [None]


def open_page(main, page):
    if HERO_OPEN not in main or BODY_OPEN not in main or GRID_OPEN not in main:
        die("%s: banner, body or text column opening not as expected" % page)
    return (main.replace(HERO_OPEN, HERO_OPEN_NEW, 1).replace(BODY_OPEN, BODY_OPEN_NEW, 1)
            .replace(GRID_OPEN, GRID_OPEN_NEW, 1))


def place_intro(main, page, lede_attrs, lede):
    """A long banner paragraph: the same paragraph, first in the text column."""
    p = '          <p class="c7-intro"%s>%s</p>\n' % (lede_attrs, lede)
    if main.count(GRID_OPEN_NEW) != 1:
        die("%s: the text column is not there once" % page)
    return main.replace(GRID_OPEN_NEW, GRID_OPEN_NEW + p, 1)


HERO_END = '  </section>\n  <section class="c7-body"'


def card_after_banner(main, page, card):
    """The booking card goes straight after the banner, before the page's text, so the keyboard reaches it where
    it is seen (beside the headline from 1021 px; just under the banner on tablets and phones)."""
    one(re.escape(HERO_END), main, "end of the banner", page)
    return main.replace(HERO_END, '  </section>\n' + card + '  <section class="c7-body"', 1)


def transform_umrah(page, main):
    pid = page
    main = open_page(main, page)

    # --- summary box: read it, then drop it
    m = one(r'      <div class="summary">\n'
            r'        <div class="cell"><b>Destination</b><span>(?P<dest>[^<]+)</span></div>\n'
            r'        <div class="cell"><b>Duration</b><span id="dDur">(?P<dur>[^<]+)</span></div>\n'
            r'        <div class="cell"><b>Starting price</b><span class="price num" id="dPrice">(?P<price>' + PRICE_RE + r')</span>' + re.escape(PRICE_NOTE) + r'</div>\n'
            r'        <div class="cta-cell"><a class="btn btn-primary" id="dBook" href="/book/' + re.escape(pid) + r'">Book this package →</a>'
            r'<a class="btn btn-outline" id="dWa" href="(?P<wa>' + WA_RE + r')" target="_blank" rel="noopener">WhatsApp enquiry</a></div>\n'
            r'      </div>\n', main, "summary box", page)
    dest, dur, price, wa_href = m.group("dest", "dur", "price", "wa")
    UMRAH_WA[0] = wa_href
    main = main[:m.start()] + main[m.end():]

    # --- banner: headline, sentence (if short), facts as chips, price, the two tablet buttons
    moved = []

    def hero(h):
        if h.group("f1") != dur or h.group("f2") != dest or h.group("f3") != "From " + price:
            die("%s: the banner facts do not repeat the summary box" % page)
        out = '      <h1 style="margin-top:14px" id="dName">%s</h1>\n' % headline(page, h.group("h1"))
        if lede_split(h.group("lede")):
            out += '      <p class="lede" id="dLede">%s</p>\n' % h.group("lede")
        else:
            moved.append(h.group("lede"))
        return (out
                + '      <div class="hero-facts"><span id="dDur">%s</span><span>%s</span></div>\n' % (dur, dest)
                + price_line(price, ' id="dPrice"')
                + '      <div class="c7-cta"><a class="btn c7-go" id="dBook" href="/book/%s">Book now</a>'
                  '<a class="btn btn-ghost" id="dWa" href="%s" target="_blank" rel="noopener">WhatsApp enquiry</a></div>\n' % (pid, wa_href))
    main = sub_one(r'      <h1 style="margin-top:14px" id="dName">(?P<h1>[^<]+)</h1>\n'
                   r'      <p class="lede" id="dLede">(?P<lede>[^<]+)</p>\n'
                   r'      <div class="hero-facts"><span id="dFact1">(?P<f1>[^<]+)</span><span>(?P<f2>[^<]+)</span><span id="dFact2">(?P<f3>[^<]+)</span></div>\n',
                   hero, main, "banner text", page)
    if moved:
        main = place_intro(main, page, ' id="dLede"', moved[0])

    # --- route strip: taken out here, put back under the plan's introduction
    m = one(r'          <h3>Your route</h3>\n(?P<route>          <div class="route" aria-label="[^"]+">\n.*?\n          </div>\n)(?=          <h3>Next steps</h3>)',
            main, "route strip", page)
    route = m.group("route")
    main = main[:m.start()] + main[m.end():]

    # --- itinerary: every sentence in full, as a list
    def itin(i):
        rows = re.findall(r'<details(?: open)?><summary><span class="d">([^<]+)</span><span>([^<]+)</span></summary><p>([^<]+)</p></details>', i.group("rows"))
        rebuilt = "".join('<details%s><summary><span class="d">%s</span><span>%s</span></summary><p>%s</p></details>'
                          % (" open" if n == 0 else "", d, s, p) for n, (d, s, p) in enumerate(rows))
        if not rows or rebuilt != i.group("rows"):
            die("%s: itinerary rows not as expected" % page)
        for d, s, p in rows:
            if not s.endswith(" …") or not p.startswith(s[:-2]):
                die("%s: an itinerary row's short text is not the start of its full text" % page)
        return ('          <h3 class="c7-sub">Your route</h3>\n' + route
                + '          <ol class="itin" id="dItin">'
                + "".join('<li><span class="d">%s</span><p>%s</p></li>' % (d, p) for d, s, p in rows)
                + '</ol>\n')
    main = sub_one(r'          <div class="itin" id="dItin" style="margin-top:18px">(?P<rows>.*?)</div>\n(?=          <h3>What is included)',
                   itin, main, "itinerary", page)

    # --- "Next steps": the sentence's own words become the two links; its second pair of buttons goes
    nxt = ('          <p>Request a quote and our Lahore team replies with the confirmed plan and price — free, no obligation. '
           'Or message us on WhatsApp with the package name already filled in.</p>\n')
    m = one(re.escape(nxt)
            + r'          <div style="display:flex;gap:12px;flex-wrap:wrap;margin-top:16px">\n'
            r'            <a class="btn btn-primary" id="dQuote" href="/book/' + re.escape(pid) + r'">Request a quote →</a>\n'
            r'            <a class="btn btn-outline" id="dWa2" href="(?P<wa>' + WA_RE + r')" target="_blank" rel="noopener">WhatsApp with package name →</a>\n'
            r'          </div>\n', main, "Next steps sentence and buttons", page)
    new_nxt = (nxt.replace("<p>Request a quote ", '<p><a id="dQuote" href="/book/%s" %s>Request a quote</a> ' % (pid, LINK_STYLE), 1)
               .replace(" Or message us on WhatsApp ", ' Or <a id="dWa2" href="%s" target="_blank" rel="noopener" %s>message us on WhatsApp</a> '
                        % (m.group("wa"), LINK_STYLE), 1))
    if text_of(new_nxt) != text_of(nxt) or new_nxt.count("<a ") != 2:
        die("%s: the Next steps sentence would change" % page)
    main = main[:m.start()] + new_nxt + main[m.end():]

    # --- other tiers: out of the text column, to the home page's row list after the booking card
    m = one(r'          <h3>Other Umrah tiers</h3>\n          <p>(?P<links>.*?)</p>\n(?=        </div>\n        <aside)', main, "other tiers", page)
    links = re.findall(r'<a href="(/package/[a-z0-9-]+)" style="font-weight:700;color:var\(--ink500\)">([^<]+)</a>', m.group("links"))
    if len(links) != 3 or " · ".join('<a href="%s" style="font-weight:700;color:var(--ink500)">%s</a>' % l for l in links) != m.group("links"):
        die("%s: the three tier links are not as expected" % page)
    if [h for h, _ in links].count("/package/" + pid) != 1:
        die("%s: this page is not one of the three tiers" % page)
    rows = []
    for href, label in links:
        m2 = re.fullmatch(r'(\S+) (\d.*) — from (' + PRICE_RE + ')', label)
        if not m2:
            die("%s: a tier link is not 'name length — from price': %r" % (page, label))
        name, length, tprice = m2.groups()
        inner = ('<span class="t">%s</span> <span class="d">%s</span>'
                 '<span class="c7-sr"> — </span><span class="p"><small>from</small> <b>%s</b></span>' % (name, length, tprice))
        if href == "/package/" + pid:
            # the tier you are on: plain text (no link to this same page), marked as the current one
            row = '<span class="c7-row" aria-current="page">%s</span>' % inner
        else:
            row = '<a class="c7-row" href="%s">%s</a>' % (href, inner)
        if text_of(row) != label:
            die("%s: a tier row's words would change: %r" % (page, label))
        rows.append("<li>%s</li>" % row)
    tiers = ('        <div class="c7-tiers">\n          <h3>Other Umrah tiers</h3>\n          <ul>'
             + "".join(rows) + '</ul>\n        </div>\n')
    main = main[:m.start()] + main[m.end():]

    # --- booking card: buttons before the small print; it moves to straight after the banner, the tiers take
    # its old place after the text column
    cards = []

    def card(a):
        cards.append('  <aside class="side-card c7-card" aria-label="Book this package">\n'
                     '    <div class="c7-buy">\n'
                     '      <p class="c7-name" ' + NAME_STYLE + ' id="dSideName">%s</p>\n' % a.group("name")
                     + '      <div class="price-row"><span class="price num" id="dSidePrice">%s</span><span class="price-note">from · per person</span></div>\n' % a.group("price")
                     + '      <a class="btn btn-primary" id="dSideBook" href="/book/%s">Book now</a>\n' % pid
                     + '      <a class="btn btn-outline" id="dSideWa" href="%s" target="_blank" rel="noopener">WhatsApp enquiry</a>\n' % a.group("wa")
                     + '    </div>\n'
                     + '    <p class="fine">%s</p>\n' % a.group("fine")
                     + CALL[6:]
                     + '  </aside>\n')
        return tiers
    main = sub_one(r'        <aside class="side-card" aria-label="Book this package">\n'
                   r'          <p ' + re.escape(NAME_STYLE) + r' id="dSideName">(?P<name>[^<]+)</p>\n'
                   r'          <div class="price-row" style="margin-top:10px"><span class="price num" id="dSidePrice">(?P<price>' + PRICE_RE + r')</span><span class="price-note">from · per person</span></div>\n'
                   r'          <p class="fine">(?P<fine>[^<]+)</p>\n'
                   r'          <a class="btn btn-primary" id="dSideBook" href="/book/' + re.escape(pid) + r'">Book this package →</a>\n'
                   r'          <a class="btn btn-outline" id="dSideWa" href="(?P<wa>' + WA_RE + r')" target="_blank" rel="noopener">WhatsApp enquiry</a>\n'
                   + re.escape(CALL) + r'        </aside>\n', card, main, "booking card", page)
    main = card_after_banner(main, page, cards[0])

    return strip(main, page, "umrah", pid)


def transform_tour(page, main):
    main = open_page(main, page)

    m = one(r'      <div class="summary">\n'
            r'        <div class="cell"><b>Destination</b><span>(?P<dest>[^<]+)</span></div>\n'
            r'        <div class="cell"><b>Duration</b><span>(?P<dur>[^<]+)</span></div>\n'
            r'        <div class="cell"><b>Starting price</b><span class="price num">(?P<price>' + PRICE_RE + r')</span>' + re.escape(PRICE_NOTE) + r'</div>\n'
            r'        <div class="cta-cell"><a class="btn btn-primary" href="(?P<wa>' + WA_RE + r')" target="_blank" rel="noopener">Enquire on WhatsApp →</a>'
            r'<a class="btn btn-outline" href="/tours">All tours →</a></div>\n'
            r'      </div>\n', main, "summary box", page)
    dest, dur, price, wa_href = m.group("dest", "dur", "price", "wa")
    main = main[:m.start()] + main[m.end():]

    moved = []

    def hero(h):
        if h.group("f1") != dur or h.group("f2") != "From " + price:
            die("%s: the banner facts do not repeat the summary box" % page)
        if not h.group("lede").startswith("From %s per person. " % price):
            die("%s: the description does not open with the price sentence" % page)
        out = '      <h1 style="margin-top:14px">%s</h1>\n' % headline(page, h.group("h1"))
        if lede_split(h.group("lede")):
            out += '      <p class="lede">%s</p>\n' % h.group("lede")
        else:
            moved.append(h.group("lede"))
        return (out
                + '      <div class="hero-facts"><span>%s</span><span>%s</span></div>\n' % (dur, dest)
                + price_line(price)
                + '      <p class="c7-tag">%s</p>\n' % h.group("f3")
                + '      <div class="c7-cta"><a class="btn btn-wa c7-go" href="%s" target="_blank" rel="noopener">%sEnquire on WhatsApp</a></div>\n' % (wa_href, WA_SVG))
    main = sub_one(r'      <h1 style="margin-top:14px">(?P<h1>[^<]+)</h1>\n'
                   r'      <p class="lede">(?P<lede>[^<]+)</p>\n'
                   r'      <div class="hero-facts"><span>(?P<f1>[^<]+)</span><span>(?P<f2>[^<]+)</span><span>(?P<f3>[^<]+)</span></div>\n',
                   hero, main, "banner text", page)
    if moved:
        main = place_intro(main, page, "", moved[0])

    # --- "Next steps": "Message us on WhatsApp" becomes the link; the two buttons go, "All tours" stays a link
    m = one(r'          <p>Message us on WhatsApp (?P<rest>with the tour name and your dates — [^\n]*)</p>\n'
            r'          <div style="display:flex;gap:12px;flex-wrap:wrap;margin-top:16px">\n'
            r'            <a class="btn btn-primary" href="(?P<wa>' + WA_RE + r')" target="_blank" rel="noopener">Enquire on WhatsApp →</a>\n'
            r'            <a class="btn btn-outline" href="/tours">All tours →</a>\n'
            r'          </div>\n', main, "Next steps sentence and buttons", page)
    main = (main[:m.start()]
            + '          <p><a href="%s" target="_blank" rel="noopener" %s>Message us on WhatsApp</a> %s</p>\n'
            % (m.group("wa"), LINK_STYLE, m.group("rest"))
            + '          <p class="c7-more"><a href="/tours">All tours ›</a></p>\n' + main[m.end():])

    # --- booking card: moves to straight after the banner; the guide link closes it (seen at every width)
    cards = []

    def card(a):
        cards.append('  <aside class="side-card c7-card" aria-label="%s">\n' % a.group("label")
                     + '    <div class="c7-buy">\n'
                     + '      <p class="c7-name" ' + NAME_STYLE + '>%s</p>\n' % a.group("name")
                     + '      <div class="price-row"><span class="price num">%s</span><span class="price-note">from · per person</span></div>\n' % a.group("price")
                     + '      <a class="btn btn-primary" href="%s" target="_blank" rel="noopener">Enquire on WhatsApp</a>\n' % a.group("wa")
                     + '    </div>\n'
                     + '    <p class="fine">%s</p>\n' % a.group("fine")
                     + CALL[6:]
                     + '    <a class="c7-link" href="%s">%s ›</a>\n' % (a.group("ghref"), a.group("gtext"))
                     + '  </aside>\n')
        return ""
    main = sub_one(r'        <aside class="side-card" aria-label="(?P<label>[^"]+)">\n'
                   r'          <p ' + re.escape(NAME_STYLE) + r'>(?P<name>[^<]+)</p>\n'
                   r'          <div class="price-row" style="margin-top:10px"><span class="price num">(?P<price>' + PRICE_RE + r')</span><span class="price-note">from · per person</span></div>\n'
                   r'          <p class="fine">(?P<fine>[^<]+)</p>\n'
                   r'          <a class="btn btn-primary" href="(?P<wa>' + WA_RE + r')" target="_blank" rel="noopener">Enquire on WhatsApp →</a>\n'
                   r'          <a class="btn btn-outline" href="(?P<ghref>/destinations/[a-z-]+)" style="margin-top:10px">(?P<gtext>[^<]+) →</a>\n'
                   + re.escape(CALL) + r'        </aside>\n', card, main, "booking card", page)
    main = card_after_banner(main, page, cards[0])

    return strip(main, page, "tour", page)


def main_region(text, page):
    if len(re.findall(r'<main id="main"[^>]*>', text)) != 1 or text.count('</main>') != 1:
        die("%s: <main> not found once" % page)
    a = re.search(r'<main id="main"[^>]*>', text).start()
    return a, text.find('</main>')


def head_link(text, page):
    """<head> is not touched: the earlier version's r2-c7.css line goes, everything else stays byte-identical."""
    if text.count("</head>") != 1:
        die("%s: expected exactly one </head>" % page)
    head_end = text.index("</head>")
    old_head = text[:head_end]
    new_head = re.sub(OLD_LINK_RE, "", old_head)
    if "r2-c7.css" in new_head:
        die("%s: <head> still names r2-c7.css in a form this script does not expect" % page)
    if len(re.findall(r'<link rel="stylesheet" href="/assets/css/site\.css(\?v=[0-9.]+)?">', new_head)) != 1:
        die("%s: expected exactly one site.css link in <head>" % page)
    if len(re.findall(OLD_LINK_RE, old_head)) > 1:
        die("%s: <head> links r2-c7.css more than once; this script removes only the one line it added" % page)
    return new_head + text[head_end:]


def run(root):
    root = pathlib.Path(root)
    css_path = root / "assets/css/site.css"
    old_css_path = root / OLD_CSS_FILE
    js_path = root / "assets/js/main.js"
    writes = {}

    for page in UMRAH + TOURS:
        path = root / "package" / page / "index.html"
        text = path.read_text(encoding="utf-8")
        a, b = main_region(text, page)
        region = text[a:b]
        if region.startswith('<main id="main" data-r2="c7">'):
            # already applied: must be complete; only the head line is (re)checked
            for mark in ('class="page-hero c7-hero"', 'class="c7-price"', 'class="c7-body"', 'class="c7-text"',
                         'side-card c7-card', '<span>from · per person</span></div>'):
                if mark not in region:
                    die("%s: half applied (missing %s); restore the page and run again" % (page, mark))
            new_text = head_link(text, page)
            if new_text != text:
                writes[path] = new_text
            continue
        if not region.startswith('<main id="main">'):
            die("%s: <main> carries attributes this script does not expect: %r" % (page, region[:60]))
        # another round 2 proposal (C1, inner-page banners) adds its own button, and a moved description, to
        # banners it owns. On a package page that would put two actions in one banner, so this script stops
        # instead of stacking them (in the fixed order C1 runs after C7 and leaves pages marked data-r2 alone).
        for foreign in ('c1-cta', 'c1-intro', 'class="hero-more"'):
            if foreign in region:
                die("%s: the banner already carries another proposal's addition (%s). Apply C7 before C1" % (page, foreign))
        UMRAH_WA[0] = None
        new = (transform_umrah if page in UMRAH else transform_tour)(page, region)
        new = new.replace('<main id="main">', '<main id="main" data-r2="c7">', 1)
        if "→" in new:
            die("%s: an arrow character is left in the page body: %r" % (page, re.findall(r"[^<>]*→[^<>]*", new)[:3]))
        for btn in re.findall(r'<a [^>]*class="btn[ "][^>]*>(.*?)</a>', new, re.S):
            if "›" in text_of(btn):
                die("%s: a button carries a › mark: %r" % (page, text_of(btn)))
        for gone in ('class="summary"', 'id="dFact1"', "<details open><summary><span class=\"d\">"):
            if gone in new:
                die("%s: %s still present after the change" % (page, gone))
        writes[path] = head_link(text[:a] + new + text[b:], page)

    js = js_path.read_text(encoding="utf-8")
    if JS_NEW in js:
        pass
    elif js.count(JS_OLD) == 1:
        writes[js_path] = js.replace(JS_OLD, JS_NEW)
    else:
        die("assets/js/main.js: function fillDetail is not the text this script was written against")

    css = css_path.read_text(encoding="utf-8")
    block = CSS_START + CSS_SITE.rstrip("\n") + "\n" + CSS_PAGE.rstrip("\n") + "\n" + CSS_END + "\n"
    if CSS_START in css:
        if css.count(CSS_START) != 1 or css.count(CSS_END) != 1:
            die("site.css: C7 markers are not there exactly once")
        s = css.index(CSS_START)
        e = css.index(CSS_END) + len(CSS_END)
        if css[e:e + 1] == "\n":
            e += 1
        new_css = css[:s] + block + css[e:]
    else:
        if "/* ==== end approved design ==== */" not in css:
            die("site.css: the approved design block was not found; this is not the stylesheet C7 builds on")
        new_css = css + ("" if css.endswith("\n") else "\n") + block
    if new_css != css:
        writes[css_path] = new_css

    # the earlier version's own stylesheet: its rules are now in site.css. It may go only if no page other
    # than the ten (whose line is removed above) links it.
    removes = []
    if old_css_path.is_file():
        ten = {root / "package" / p / "index.html" for p in UMRAH + TOURS}
        for h in sorted(root.rglob("*.html")):
            if ".git" in h.relative_to(root).parts or h in ten:
                continue
            if "/assets/css/r2-c7.css" in h.read_text(encoding="utf-8", errors="replace"):
                die("%s links /assets/css/r2-c7.css; this script removes that file" % h.relative_to(root))
        removes.append(old_css_path)

    for path, text in writes.items():
        path.write_text(text, encoding="utf-8")
    for path in removes:
        path.unlink()
    print("c7_apply: %d file(s) written, %d removed" % (len(writes), len(removes)))
    for path in sorted(writes):
        print("  " + str(path.relative_to(root)))
    for path in removes:
        print("  " + str(path.relative_to(root)) + " (removed)")


NEW_WORDS = [
    "Book now  (replaces 'Book this package →' twice and 'Enquire →' in the price strip on the 3 Umrah pages; "
    "'Book now →' is already on the Umrah cards; C3 writes the same strip label)",
    "From PKR … per person  (the banner price line; the tour pages already say 'From PKR … per person.')",
    "WhatsApp  (the second button in the price strip on the 3 Umrah pages; hidden where C3's bar shows)",
    "Enquire on WhatsApp  (the tour price strip; 'WhatsApp' alone under 390 px; the words are already on the page's other buttons)",
    "All tours ›, <guide> ›, Request a quote, message us on WhatsApp, Message us on WhatsApp  (links made of words "
    "already on the page; only the arrow changes from → to ›)",
]

if __name__ == "__main__":
    if len(sys.argv) != 2:
        die("usage: c7_apply.py <site_root>")
    run(sys.argv[1])
