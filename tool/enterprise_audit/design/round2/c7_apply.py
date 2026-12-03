#!/usr/bin/env python3
"""Round 2, proposal C7: package page.

Usage: c7_apply.py <site_root>

What it changes (and nothing else):
  1. The ten pages package/<name>/index.html (3 Umrah packages, 7 tours). Only the part between
     <main id="main"> and </main> is touched; <head>, header, footer, bottom bar and the two
     sheets are not. Every replacement is asserted: a page that does not have the shape this
     script was written against stops the run before anything is written.
       hero      the three facts of the summary box (duration, destination, price) move into the
                 hero as one list, above the description; the three pills (the same facts) go; on
                 tour pages the one pill that says something else stays as a check-marked line.
       summary   the box is removed; its two buttons become the hero's buttons (shown on tablets).
       plan      (Umrah pages) the itinerary becomes an ordered list with every sentence in full;
                 the route strip moves up under the plan's introduction.
       closing   the second pair of buttons under "Next steps" is removed (the booking card, or the
                 fixed bar on phones, is on screen there); "Other Umrah tiers" becomes a list after
                 the booking card; the booking card's buttons come before its small print.
       bar       the fixed price bar's content: price, "from · per person", and the action named
                 for what it does ("Book now" plus a WhatsApp button on Umrah pages, "Enquire on
                 WhatsApp" on tour pages). The bar's own tag, position and size are not touched.
     No sentence is removed from any page. Button names changed: see NEW_WORDS at the end.
  2. assets/js/main.js, function fillDetail only (lines 123 to 142 on branch go-4): it no longer
     cuts the itinerary to seven words, writes list items instead of <details>, and skips an
     element a page does not have (the pills and two buttons this proposal removes).
  3. assets/css/site.css: one block between the round 2 C7 markers (replaced if present, else
     appended).

Idempotent: a second run changes no file. Two phases: everything is read and checked first, nothing is
written unless all ten pages and main.js match.
"""
import pathlib
import re
import sys

ID = "C7"
TITLE = "Package page"
CSS_START = "/* ==== round 2 %s: %s ==== */" % (ID, TITLE)
CSS_END = "/* ==== end round 2 %s ==== */" % ID

UMRAH = ["umrah-economy-15", "umrah-executive-10", "umrah-vip-7"]
TOURS = ["4-countries-tour", "baku-tour", "dubai-tour", "malaysia-tour", "maldives-honeymoon",
         "thailand-tour", "turkey-tour"]

# the approved WhatsApp mark (home hero, design B1)
WA_SVG = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M21 12a9 9 0 01-13.2 8L3 21l1.1-4.6A9 9 0 1121 12z"/>'
          '<path d="M8.5 11h.01M12 11h.01M15.5 11h.01"/></svg>')

CHECK = ("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 16 16'%3E%3Cpath d='M4.5 8.3l2.2 2.2 4.8-5' "
         "fill='none' stroke='%23{c}' stroke-width='1.8' stroke-linecap='round' stroke-linejoin='round'/%3E%3C/svg%3E")
DASH = ("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 16 16'%3E%3Cpath d='M5 8h6' "
        "fill='none' stroke='%233F5875' stroke-width='1.8' stroke-linecap='round'/%3E%3C/svg%3E")

CSS = r"""
/* Hallmark · redesign inside the approved language (B1 to B5) · tone: utilitarian, calm · anchor hue: navy/blue
   pre-emit critique: P4 H5 E4 S4 R5 V3 */
/* ---------- 1. hero: what the trip is, how long, from what price ------- */
.c7-hero .hero-in{padding:52px 24px 56px}
.c7-hero h1{margin-top:12px;max-width:22ch;font-size:clamp(28px,4.2vw,46px);line-height:1.08;text-wrap:balance;overflow-wrap:break-word}
/* duration and place on one line, split by a hairline; a fact that wraps starts its line clean
   (the list is shifted 13px left and clips the hairline of whatever starts a line) */
.c7-facts{display:flex;flex-wrap:wrap;row-gap:2px;overflow:hidden;margin:14px 0 0 -13px}
.c7-facts>div{min-width:0;margin-left:-1px;padding:0 13px;border-left:1px solid rgba(255,255,255,.5)}
.c7-facts dt{position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%);white-space:nowrap}
.c7-facts dd{font-size:17px;font-weight:700;line-height:1.45;color:#fff;font-variant-numeric:tabular-nums}
.c7-facts .c7-price{flex-basis:100%;margin-top:10px}
.c7-price dd{display:flex;flex-wrap:wrap;align-items:baseline;gap:0 8px;font-size:15px;font-weight:600;color:rgba(255,255,255,.92)}
.c7-price b{font-family:'Montserrat',sans-serif;font-size:32px;font-weight:800;letter-spacing:-.02em;line-height:1.15;color:#fff}
.c7-tag{display:flex;align-items:center;gap:8px;margin-top:12px;font-size:15px;font-weight:700;line-height:1.4;color:#fff}
.c7-tag::before{content:"";width:18px;height:18px;flex:none;border-radius:50%;background:rgba(127,191,246,.24) url("__CHECK_DARK__") center/18px no-repeat}
.c7-hero .lede{margin-top:14px;max-width:54ch;font-size:17px;line-height:1.6;color:rgba(255,255,255,.94)}
.c7-cta{display:flex;flex-wrap:wrap;gap:12px;margin-top:22px}
.c7-cta .c7-go{gap:10px;background:#fff;color:var(--ink800);border-color:#fff}
.c7-cta .c7-go:hover{background:var(--gold100)}
.c7-cta .c7-go svg{width:20px;height:20px;flex:none;fill:none;stroke:var(--wa);stroke-width:2.2;stroke-linecap:round;stroke-linejoin:round}
.c7-hero .hero-credit{position:relative;inset:auto;display:block;width:fit-content;max-width:calc(100% - 48px);margin:-34px 0 16px max(24px,calc((100% - var(--wrap))/2 + 24px));padding:3px 10px;font-size:11.5px;line-height:1.5;border-radius:8px;background:rgba(5,16,31,.6);color:rgba(255,255,255,.9)}

/* ---------- 2. the page below the hero ---------------------------------- */
.c7-body{padding-top:40px}
.c7-body .detail-grid h2{margin:0 0 10px;font-size:clamp(24px,3vw,32px);line-height:1.15;text-wrap:balance}
.c7-body .detail-grid h3{margin:36px 0 12px;padding-top:28px;border-top:1px solid var(--line);font-size:20px}
.c7-body .detail-grid p+p{margin-top:12px}
/* the plan: the route in one glance, then every day in full */
.c7-body .detail-grid h3.c7-sub{margin:22px 0 8px;padding:0;border:0;font-size:15px;font-weight:700;letter-spacing:0;color:var(--ink800)}
.c7-body .route{display:flex;flex-wrap:nowrap;align-items:flex-start;justify-content:space-between;gap:0;margin-top:0;padding:14px 18px;background:#fff;border:1px solid var(--line);border-radius:14px}
.c7-body .route .stop{flex:0 1 auto;min-width:0;text-align:left}
.c7-body .route .stop b{font-size:14.5px;line-height:1.3;color:var(--ink800)}
.c7-body .route .stop span{display:block;font-size:12.5px;line-height:1.35;color:var(--text2)}
.c7-body .route .leg{flex:1 1 12px;min-width:12px;height:auto;margin:0;background:none;text-align:center}
.c7-body .route .leg::after{content:"\203A";position:static;border:0;font-size:17px;font-weight:800;line-height:1.1;color:var(--gold600)}
.c7-body ol.itin{list-style:none;margin:16px 0 0;padding:0}
.c7-body ol.itin li{position:relative;padding:0 0 20px 30px}
.c7-body ol.itin li::before{content:"";position:absolute;left:4px;top:5px;width:12px;height:12px;box-sizing:border-box;border:3px solid var(--gold500);border-radius:50%;background:#fff}
.c7-body ol.itin li::after{content:"";position:absolute;left:9px;top:21px;bottom:-1px;width:2px;border-radius:2px;background:var(--ink100)}
.c7-body ol.itin li:last-child{padding-bottom:0}
.c7-body ol.itin li:last-child::after{content:none}
.c7-body ol.itin .d{display:block;font-family:'Montserrat',sans-serif;font-size:13px;font-weight:700;line-height:1.6;color:var(--ink500);font-variant-numeric:tabular-nums}
.c7-body ol.itin p{margin-top:1px;font-size:16px;line-height:1.55;color:var(--text)}
/* included and not included: one panel, a check mark and a dash */
.c7-body .incl-grid{gap:0;overflow:hidden;background:#fff;border:1px solid var(--line);border-radius:16px}
.c7-body .incl,.c7-body .incl.ok,.c7-body .incl.no{border:0;border-radius:0;padding:20px 22px}
.c7-body .incl.no{border-left:1px solid var(--line)}
.c7-body .incl h4{margin-bottom:12px;font-family:'Montserrat',sans-serif;font-size:14px;font-weight:700;color:var(--ink800)}
.c7-body .incl ul{list-style:none;padding-left:0;gap:10px}
.c7-body .incl li{position:relative;padding-left:30px;font-size:15.5px;line-height:1.45;color:var(--text)}
.c7-body .incl li::before{content:"";position:absolute;left:0;top:1px;width:20px;height:20px;border-radius:50%;background:var(--gold100) url("__CHECK__") center/20px no-repeat}
.c7-body .incl.no li{color:var(--text2)}
.c7-body .incl.no li::before{background:var(--mist) url("__DASH__") center/20px no-repeat}
.c7-more a{display:inline-flex;align-items:center;min-height:44px;font-weight:700;color:var(--ink500);text-underline-offset:3px}
/* other tiers: one row each, this page marked */
.c7-tiers{min-width:0}
.c7-body .detail-grid .c7-tiers h3{margin-top:0}
.c7-tiers ul{list-style:none;display:grid;gap:8px;padding:0}
.c7-tiers a{display:flex;align-items:center;justify-content:space-between;gap:12px;min-height:52px;padding:10px 16px;background:#fff;border:1px solid var(--line);border-radius:12px;box-shadow:var(--shadow-e1);font-size:15.5px;font-weight:700;line-height:1.35;color:var(--ink800);text-decoration:none;font-variant-numeric:tabular-nums;transition:transform var(--dur-normal) var(--ease-out),box-shadow var(--dur-normal) var(--ease-out)}
.c7-tiers a::after{content:"\203A";content:"\203A"/"";flex:none;font-size:20px;line-height:1;color:var(--gold600)}
.c7-tiers a[aria-current]{background:var(--ink50);border-color:var(--ink100);box-shadow:none;color:var(--text2)}
.c7-tiers a[aria-current]::after{content:none}
@media (hover:hover){.c7-tiers a:not([aria-current]):hover{transform:translateY(-2px);box-shadow:var(--shadow-e2)}}
@media (prefers-reduced-motion:reduce){.c7-tiers a:hover{transform:none}}

/* ---------- 3. the booking card: the price at the action ---------------- */
.c7-card .c7-buy{display:grid;gap:10px}
.c7-card .c7-buy>p{margin:0}
.c7-card .price-row{margin:0 0 8px}
.c7-card .c7-buy .btn{width:100%;margin-top:0}
.c7-card .c7-link{justify-self:start;display:inline-flex;align-items:center;min-height:44px;font-size:15px;font-weight:700;color:var(--ink500);text-underline-offset:3px}
.c7-card .fine{color:var(--text2)}
.c7-card .fine a{display:inline-block;padding:11px 0;margin:-11px 0}

/* ---------- 4. the fixed price bar on phones: content only -------------- */
.c7-hero~.sticky-price .sp{min-width:0}
.c7-hero~.sticky-price .sp b{display:block;line-height:1.25;white-space:nowrap}
.c7-hero~.sticky-price .sp span{line-height:1.35;white-space:nowrap;color:var(--text2)}
.c7-hero~.sticky-price .btn{flex:none;gap:8px;padding:0 14px;font-size:15px;white-space:nowrap}
.c7-hero~.sticky-price .btn svg{width:20px;height:20px;flex:none;fill:none;stroke-width:2.2;stroke-linecap:round;stroke-linejoin:round}
.c7-hero~.sticky-price .btn-primary svg{stroke:var(--gold300)}
.c7-hero~.sticky-price .c7-wa{margin:0 -6px 0 -4px;padding:0 11px;background:#fff;border-color:var(--ink800);color:var(--ink800)}
.c7-hero~.sticky-price .sp b{font-size:18px}
.c7-hero~.sticky-price .c7-wa svg{display:none;stroke:var(--ok)}

/* ---------- desktop: the card rides up over the picture ----------------- */
@media (min-width:1021px){
  .c7-hero .hero-in{min-height:330px}
  .c7-hero .hero-in>*{max-width:min(56ch,calc(58.33% - 32px))}
  .c7-hero h1{max-width:min(22ch,calc(58.33% - 32px))}
  /* the booking card beside it carries the price and the action */
  .c7-facts .c7-price,.c7-cta{display:none}
  .c7-body .detail-grid{grid-template-rows:auto 1fr}
  .c7-body .detail-grid>.c7-card{grid-column:2;grid-row:1/span 2;z-index:5;margin-top:-300px;box-shadow:var(--shadow-e2)}
  .c7-tiers{grid-column:1}
}
/* ---------- tablet: one column, the card closes the page ---------------- */
@media (min-width:641px) and (max-width:1020px){
  .c7-card .c7-buy{grid-template-columns:minmax(0,1fr) minmax(0,300px);column-gap:32px;align-items:center}
  .c7-card .c7-buy>p,.c7-card .price-row{grid-column:1}
  .c7-card .c7-buy>p{align-self:end}
  .c7-card .price-row{align-self:start}
  .c7-card .c7-buy .btn,.c7-card .c7-link{grid-column:2}
  .c7-card .c7-buy .btn-primary{grid-row:1}
  .c7-card .c7-buy .btn-primary~*{grid-row:2}
}
/* ---------- phone ------------------------------------------------------- */
@media (max-width:640px){
  .c7-hero .hero-scrim{background:linear-gradient(180deg,rgba(5,16,31,.78) 0%,rgba(5,16,31,.84) 55%,rgba(10,27,51,.92) 100%)}
  .c7-hero .hero-in{padding:20px 16px 22px}
  .c7-hero h1{margin-top:10px;max-width:none;font-size:28px}
  .c7-facts{margin-top:10px}
  .c7-facts dd{font-size:16px}
  .c7-facts .c7-price{margin-top:8px}
  .c7-price b{font-size:clamp(22px,7vw,30px)}
  .c7-tag{margin-top:10px;font-size:14.5px}
  .c7-hero .lede{margin-top:12px;font-size:16px;line-height:1.55}
  /* the fixed bar at the foot of the screen is the action on a phone */
  .c7-cta{display:none}
  .c7-hero .hero-credit{max-width:calc(100% - 32px);margin:-10px 0 14px 16px;font-size:11px}
  .c7-body{padding-top:28px}
  .c7-body .container{padding-left:16px;padding-right:16px}
  .c7-body .detail-grid{gap:28px}
  .c7-body .detail-grid h3{margin-top:30px;padding-top:24px;font-size:19px}
  /* six stops in two rows of three */
  .c7-body .route{display:grid;grid-template-columns:minmax(0,1fr) 16px minmax(0,1fr) 16px minmax(0,1fr);row-gap:12px;padding:14px 14px}
  .c7-body .route .leg:nth-child(6){display:none}
  .c7-body .route .leg{min-width:0;align-self:center}
  .c7-body .incl.no{border-left:0;border-top:1px solid var(--line)}
  .c7-body .incl,.c7-body .incl.ok,.c7-body .incl.no{padding:18px 18px}
  /* the price and the buttons are in the fixed bar: the card keeps its two reassurances */
  .c7-body .detail-grid>.c7-card{margin-top:-14px;padding:0;background:none;border:0;border-radius:0;box-shadow:none}
  .c7-card .c7-buy{display:none}
  .c7-card .fine{font-size:14px;line-height:1.6}
  .c7-card .fine:first-of-type{margin-top:0}
}
/* narrower phones: the bar's WhatsApp button keeps its mark and drops its word (the name stays for screen readers) */
@media (max-width:399px){
  .c7-hero~.sticky-price .c7-wa{width:48px;padding:0}
  .c7-hero~.sticky-price .c7-wa svg{display:block;width:24px;height:24px}
  .c7-hero~.sticky-price .c7-wa span{position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%);white-space:nowrap}
}
@media (max-width:389px){
  .c7-hero~.sticky-price .c7-opt{position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%);white-space:nowrap}
}
@media (max-width:359px){
  .c7-hero h1{font-size:26px}
  .c7-hero~.sticky-price .sp b{font-size:17px}
  .c7-hero~.sticky-price .btn{padding:0 12px}
}
"""
CSS = (CSS.replace("__CHECK_DARK__", CHECK.format(c="BFDFFA"))
          .replace("__CHECK__", CHECK.format(c="0052A6"))
          .replace("__DASH__", DASH))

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


HERO_OPEN = '  <section class="page-hero" style="padding:0">\n'
HERO_OPEN_NEW = '  <section class="page-hero c7-hero" style="padding:0">\n'
BODY_OPEN = '  <section style="padding-bottom:88px">\n    <div class="container">\n'
BODY_OPEN_NEW = '  <section class="c7-body" style="padding-bottom:88px">\n    <div class="container">\n'
PRICE_NOTE = '<div style="font-size:13px;color:var(--text3);font-weight:500;margin-top:4px">from · per person</div>'
NAME_STYLE = 'style="font-size:13px;font-weight:700;letter-spacing:.08em;text-transform:uppercase;color:var(--text3)"'
TEL = '<a href="tel:+923257359610" style="font-weight:700;color:var(--ink800)">+92 325 7359610</a>'
CALL = '          <p class="fine">Prefer to talk first? Call ' + TEL + ' or visit our Lahore office.</p>\n'
PRICE_RE = r"PKR \d{3},\d{3}"


def facts(dur, dest, price, dur_id="", price_id=""):
    return ('      <dl class="c7-facts">\n'
            '        <div><dt>Duration</dt><dd%s>%s</dd></div>\n'
            '        <div><dt>Destination</dt><dd>%s</dd></div>\n'
            '        <div class="c7-price"><dt>Starting price</dt><dd><span>From</span> <b class="num"%s>%s</b> <span>per person</span></dd></div>\n'
            '      </dl>\n') % (dur_id, dur, dest, price_id, price)


def transform_umrah(page, main):
    pid = page
    wa = r'https://wa\.me/923257359610\?text=[^"<> ]+'
    if HERO_OPEN not in main or BODY_OPEN not in main:
        die("%s: hero or body section opening not as expected" % page)
    main = main.replace(HERO_OPEN, HERO_OPEN_NEW, 1).replace(BODY_OPEN, BODY_OPEN_NEW, 1)

    # --- summary box: read it, then drop it
    m = one(r'      <div class="summary">\n'
            r'        <div class="cell"><b>Destination</b><span>(?P<dest>[^<]+)</span></div>\n'
            r'        <div class="cell"><b>Duration</b><span id="dDur">(?P<dur>[^<]+)</span></div>\n'
            r'        <div class="cell"><b>Starting price</b><span class="price num" id="dPrice">(?P<price>' + PRICE_RE + r')</span>' + re.escape(PRICE_NOTE) + r'</div>\n'
            r'        <div class="cta-cell"><a class="btn btn-primary" id="dBook" href="/book/' + re.escape(pid) + r'">Book this package →</a>'
            r'<a class="btn btn-outline" id="dWa" href="(?P<wa>' + wa + r')" target="_blank" rel="noopener">WhatsApp enquiry</a></div>\n'
            r'      </div>\n', main, "summary box", page)
    dest, dur, price, wa_href = m.group("dest", "dur", "price", "wa")
    main = main[:m.start()] + main[m.end():]

    # --- hero: heading, facts, price, sentence, the two buttons
    def hero(h):
        if h.group("f1") != dur or h.group("f2") != dest or h.group("f3") != "From " + price:
            die("%s: the hero pills do not repeat the summary box" % page)
        return ('      <h1 id="dName">%s</h1>\n' % h.group("h1")
                + facts(dur, dest, price, ' id="dDur"', ' id="dPrice"')
                + '      <p class="lede" id="dLede">%s</p>\n' % h.group("lede")
                + '      <div class="c7-cta"><a class="btn c7-go" id="dBook" href="/book/%s">Book now ›</a>'
                  '<a class="btn btn-ghost" id="dWa" href="%s" target="_blank" rel="noopener">WhatsApp enquiry</a></div>\n' % (pid, wa_href))
    main = sub_one(r'      <h1 style="margin-top:14px" id="dName">(?P<h1>[^<]+)</h1>\n'
                   r'      <p class="lede" id="dLede">(?P<lede>[^<]+)</p>\n'
                   r'      <div class="hero-facts"><span id="dFact1">(?P<f1>[^<]+)</span><span>(?P<f2>[^<]+)</span><span id="dFact2">(?P<f3>[^<]+)</span></div>\n',
                   hero, main, "hero text", page)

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

    # --- "Next steps": the paragraph stays, its second pair of buttons goes
    main = sub_one(r'          <div style="display:flex;gap:12px;flex-wrap:wrap;margin-top:16px">\n'
                   r'            <a class="btn btn-primary" id="dQuote" href="/book/' + re.escape(pid) + r'">Request a quote →</a>\n'
                   r'            <a class="btn btn-outline" id="dWa2" href="' + wa + r'" target="_blank" rel="noopener">WhatsApp with package name →</a>\n'
                   r'          </div>\n', "", main, "Next steps buttons", page)

    # --- other tiers: out of the text column, to a list after the booking card
    m = one(r'          <h3>Other Umrah tiers</h3>\n          <p>(?P<links>.*?)</p>\n(?=        </div>\n        <aside)', main, "other tiers", page)
    links = re.findall(r'<a href="(/package/[a-z0-9-]+)" style="font-weight:700;color:var\(--ink500\)">([^<]+)</a>', m.group("links"))
    if len(links) != 3 or " · ".join('<a href="%s" style="font-weight:700;color:var(--ink500)">%s</a>' % l for l in links) != m.group("links"):
        die("%s: the three tier links are not as expected" % page)
    if [h for h, _ in links].count("/package/" + pid) != 1:
        die("%s: this page is not one of the three tiers" % page)
    tiers = ('        <div class="c7-tiers">\n          <h3>Other Umrah tiers</h3>\n          <ul>'
             + "".join('<li><a href="%s"%s>%s</a></li>' % (h, ' aria-current="page"' if h == "/package/" + pid else "", t) for h, t in links)
             + '</ul>\n        </div>\n')
    main = main[:m.start()] + main[m.end():]

    # --- booking card: buttons before the small print, then the tiers
    def card(a):
        return ('        <aside class="side-card c7-card" aria-label="Book this package">\n'
                '          <div class="c7-buy">\n'
                '            <p ' + NAME_STYLE + ' id="dSideName">%s</p>\n' % a.group("name")
                + '            <div class="price-row"><span class="price num" id="dSidePrice">%s</span><span class="price-note">from · per person</span></div>\n' % a.group("price")
                + '            <a class="btn btn-primary" id="dSideBook" href="/book/%s">Book now ›</a>\n' % pid
                + '            <a class="btn btn-outline" id="dSideWa" href="%s" target="_blank" rel="noopener">WhatsApp enquiry</a>\n' % a.group("wa")
                + '          </div>\n'
                + '          <p class="fine">%s</p>\n' % a.group("fine")
                + CALL
                + '        </aside>\n' + tiers)
    main = sub_one(r'        <aside class="side-card" aria-label="Book this package">\n'
                   r'          <p ' + re.escape(NAME_STYLE) + r' id="dSideName">(?P<name>[^<]+)</p>\n'
                   r'          <div class="price-row" style="margin-top:10px"><span class="price num" id="dSidePrice">(?P<price>' + PRICE_RE + r')</span><span class="price-note">from · per person</span></div>\n'
                   r'          <p class="fine">(?P<fine>[^<]+)</p>\n'
                   r'          <a class="btn btn-primary" id="dSideBook" href="/book/' + re.escape(pid) + r'">Book this package →</a>\n'
                   r'          <a class="btn btn-outline" id="dSideWa" href="(?P<wa>' + wa + r')" target="_blank" rel="noopener">WhatsApp enquiry</a>\n'
                   + re.escape(CALL) + r'        </aside>\n', card, main, "booking card", page)

    # --- fixed bar: content only
    def bar(s):
        return ('    <div class="sp"><b class="num" id="dStickyPrice">%s</b><span>from · per person</span></div>\n' % s.group("price")
                + '    <a class="btn c7-wa" id="dWa2" href="%s" target="_blank" rel="noopener">%s<span>WhatsApp</span></a>\n' % (wa_href, WA_SVG)
                + '    <a class="btn btn-primary" id="dStickyBook" href="/book/%s" style="min-height:48px">Book now ›</a>\n' % pid)
    main = sub_one(r'    <div class="sp"><b class="num" id="dStickyPrice">(?P<price>' + PRICE_RE + r')</b><span id="dStickyName">[^<]+ · from · per person</span></div>\n'
                   r'    <a class="btn btn-primary" id="dStickyBook" href="/book/' + re.escape(pid) + r'" style="min-height:48px">Enquire →</a>\n',
                   bar, main, "fixed bar content", page)
    return main


def transform_tour(page, main):
    wa = r'https://wa\.me/923257359610\?text=[^"<> ]+'
    if HERO_OPEN not in main or BODY_OPEN not in main:
        die("%s: hero or body section opening not as expected" % page)
    main = main.replace(HERO_OPEN, HERO_OPEN_NEW, 1).replace(BODY_OPEN, BODY_OPEN_NEW, 1)

    m = one(r'      <div class="summary">\n'
            r'        <div class="cell"><b>Destination</b><span>(?P<dest>[^<]+)</span></div>\n'
            r'        <div class="cell"><b>Duration</b><span>(?P<dur>[^<]+)</span></div>\n'
            r'        <div class="cell"><b>Starting price</b><span class="price num">(?P<price>' + PRICE_RE + r')</span>' + re.escape(PRICE_NOTE) + r'</div>\n'
            r'        <div class="cta-cell"><a class="btn btn-primary" href="(?P<wa>' + wa + r')" target="_blank" rel="noopener">Enquire on WhatsApp →</a>'
            r'<a class="btn btn-outline" href="/tours">All tours →</a></div>\n'
            r'      </div>\n', main, "summary box", page)
    dest, dur, price, wa_href = m.group("dest", "dur", "price", "wa")
    main = main[:m.start()] + main[m.end():]

    def hero(h):
        if h.group("f1") != dur or h.group("f2") != "From " + price:
            die("%s: the hero pills do not repeat the summary box" % page)
        if not h.group("lede").startswith("From %s per person. " % price):
            die("%s: the description does not open with the price sentence" % page)
        return ('      <h1>%s</h1>\n' % h.group("h1")
                + facts(dur, dest, price)
                + '      <p class="c7-tag">%s</p>\n' % h.group("f3")
                + '      <p class="lede">%s</p>\n' % h.group("lede")
                + '      <div class="c7-cta"><a class="btn c7-go" href="%s" target="_blank" rel="noopener">%sEnquire on WhatsApp ›</a></div>\n' % (wa_href, WA_SVG))
    main = sub_one(r'      <h1 style="margin-top:14px">(?P<h1>[^<]+)</h1>\n'
                   r'      <p class="lede">(?P<lede>[^<]+)</p>\n'
                   r'      <div class="hero-facts"><span>(?P<f1>[^<]+)</span><span>(?P<f2>[^<]+)</span><span>(?P<f3>[^<]+)</span></div>\n',
                   hero, main, "hero text", page)

    main = sub_one(r'          <div style="display:flex;gap:12px;flex-wrap:wrap;margin-top:16px">\n'
                   r'            <a class="btn btn-primary" href="' + wa + r'" target="_blank" rel="noopener">Enquire on WhatsApp →</a>\n'
                   r'            <a class="btn btn-outline" href="/tours">All tours →</a>\n'
                   r'          </div>\n', '          <p class="c7-more"><a href="/tours">All tours ›</a></p>\n', main, "Next steps buttons", page)

    def card(a):
        return ('        <aside class="side-card c7-card" aria-label="%s">\n' % a.group("label")
                + '          <div class="c7-buy">\n'
                + '            <p ' + NAME_STYLE + '>%s</p>\n' % a.group("name")
                + '            <div class="price-row"><span class="price num">%s</span><span class="price-note">from · per person</span></div>\n' % a.group("price")
                + '            <a class="btn btn-primary" href="%s" target="_blank" rel="noopener">Enquire on WhatsApp ›</a>\n' % a.group("wa")
                + '            <a class="c7-link" href="%s">%s ›</a>\n' % (a.group("ghref"), a.group("gtext"))
                + '          </div>\n'
                + '          <p class="fine">%s</p>\n' % a.group("fine")
                + CALL
                + '        </aside>\n')
    main = sub_one(r'        <aside class="side-card" aria-label="(?P<label>[^"]+)">\n'
                   r'          <p ' + re.escape(NAME_STYLE) + r'>(?P<name>[^<]+)</p>\n'
                   r'          <div class="price-row" style="margin-top:10px"><span class="price num">(?P<price>' + PRICE_RE + r')</span><span class="price-note">from · per person</span></div>\n'
                   r'          <p class="fine">(?P<fine>[^<]+)</p>\n'
                   r'          <a class="btn btn-primary" href="(?P<wa>' + wa + r')" target="_blank" rel="noopener">Enquire on WhatsApp →</a>\n'
                   r'          <a class="btn btn-outline" href="(?P<ghref>/destinations/[a-z-]+)" style="margin-top:10px">(?P<gtext>[^<]+) →</a>\n'
                   + re.escape(CALL) + r'        </aside>\n', card, main, "booking card", page)

    def bar(s):
        return ('    <div class="sp"><b class="num">%s</b><span>from · per person</span></div>\n' % s.group("price")
                + '    <a class="btn btn-primary" href="%s" target="_blank" rel="noopener" style="min-height:48px">%s<span><span class="c7-opt">Enquire on </span>WhatsApp</span></a>\n' % (s.group("wa"), WA_SVG))
    main = sub_one(r'    <div class="sp"><b class="num">(?P<price>' + PRICE_RE + r')</b><span>[^<]+ · from · per person</span></div>\n'
                   r'    <a class="btn btn-primary" href="(?P<wa>' + wa + r')" target="_blank" rel="noopener" style="min-height:48px">Enquire →</a>\n',
                   bar, main, "fixed bar content", page)
    return main


def main_region(text, page):
    a = text.find('<main id="main">')
    b = text.find('</main>')
    if a < 0 or b < 0 or text.count('<main id="main">') != 1 or text.count('</main>') != 1:
        die("%s: <main> not found once" % page)
    return a, b


def run(root):
    root = pathlib.Path(root)
    css_path = root / "assets/css/site.css"
    js_path = root / "assets/js/main.js"
    writes = {}

    for page in UMRAH + TOURS:
        path = root / "package" / page / "index.html"
        text = path.read_text(encoding="utf-8")
        a, b = main_region(text, page)
        region = text[a:b]
        done = 'class="page-hero c7-hero"' in region
        if done:
            # already applied: must be complete, and is left alone
            for mark in ('<dl class="c7-facts">', 'class="c7-body"', 'side-card c7-card', '<span>from · per person</span></div>'):
                if mark not in region:
                    die("%s: half applied (missing %s); restore the page and run again" % (page, mark))
            continue
        new = (transform_umrah if page in UMRAH else transform_tour)(page, region)
        if "→" in new:
            die("%s: an arrow character is left in the page body: %r" % (page, re.findall(r"[^<>]*→[^<>]*", new)[:3]))
        for gone in ('class="summary"', 'class="hero-facts"', "<details open><summary><span class=\"d\">"):
            if gone in new:
                die("%s: %s still present after the change" % (page, gone))
        writes[path] = text[:a] + new + text[b:]

    js = js_path.read_text(encoding="utf-8")
    if JS_NEW in js:
        pass
    elif js.count(JS_OLD) == 1:
        writes[js_path] = js.replace(JS_OLD, JS_NEW)
    else:
        die("assets/js/main.js: function fillDetail is not the text this script was written against")

    css = css_path.read_text(encoding="utf-8")
    block = CSS_START + CSS.rstrip("\n") + "\n" + CSS_END + "\n"
    if CSS_START in css:
        if css.count(CSS_START) != 1 or css.count(CSS_END) != 1:
            die("site.css: C7 markers are not there exactly once")
        s = css.index(CSS_START)
        e = css.index(CSS_END) + len(CSS_END)
        if css[e:e + 1] == "\n":
            e += 1
        new_css = css[:s] + block + css[e:]
    else:
        new_css = css + ("" if css.endswith("\n") else "\n") + block
    if new_css != css:
        writes[css_path] = new_css

    for path, text in writes.items():
        path.write_text(text, encoding="utf-8")
    print("c7_apply: %d file(s) written" % len(writes))
    for path in sorted(writes):
        print("  " + str(path.relative_to(root)))


NEW_WORDS = [
    "Book now ›  (replaces 'Book this package →' twice and 'Enquire →' in the fixed bar on the 3 Umrah pages; 'Book now →' is already on the Umrah cards)",
    "From PKR … per person  (the summary box said 'PKR …' and 'from · per person'; the tour pages already say 'From PKR … per person.')",
    "WhatsApp  (the new second button in the fixed bar on the 3 Umrah pages)",
    "Enquire on WhatsApp  (replaces 'Enquire →' in the fixed bar on the 7 tour pages; the words are already on the page's other buttons)",
]

if __name__ == "__main__":
    if len(sys.argv) != 2:
        die("usage: c7_apply.py <site_root>")
    run(sys.argv[1])
