#!/usr/bin/env python3
"""Build the owner's approval page: bug fixes that are visible and design
proposals, each with today-versus-proposed screenshots.

Writes docs/enterprise-audit/approval-pack.html and prints the file map to
publish the screenshots alongside it.

Usage: python3 tool/enterprise_audit/design/build_approval_pack.py
"""
import html
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
BASE = os.path.abspath(os.path.join(HERE, "..", "..", "..", "docs", "enterprise-audit"))
FIX, DES = "fixes/shots", "design-proposals/shots"
VIEW_LABEL = {"mobile": "Phone", "small": "Small phone", "tablet": "Tablet", "desktop": "Desktop"}

# id, tag, tag class, title, lead, shots dir, shot id, views, today's weakness, answers (7), extra html
ITEMS = [
 dict(part="A", id="A1", tag="Critical bug", cls="crit", title="The Umrah visa form that saves nothing",
      lead="On the Umrah visa page, the “Apply — 3 steps” card takes a WhatsApp number, a passport copy and a bank receipt, then shows a reference number and “Your application is with our team”. Nothing is sent and nothing is saved. A customer can pay and believe they have applied while your team receives nothing.",
      dir=FIX, shot="a3-umrah-visa-form", views=["mobile", "desktop"],
      weak="Today’s card looks like a working application. It is the prototype’s demonstration form: the page loads none of the scripts that save an application.",
      answers=[("What changes", "The card becomes two buttons: “Start your application”, which opens the application form that does save (/apply-visa/saudi-arabia-umrah), and “Ask on WhatsApp first”. Fees and requirements on the page stay as they are."),
               ("Why", "Five specialists reported this independently. I confirmed it in the code: the reference number comes from a demo function and no saving script is on the page."),
               ("What improves", "Every Umrah visa application reaches your staff console."),
               ("For the customer", "No one is told “your application is with our team” when it is not."),
               ("For the brand", "Removes the most serious trust risk on the site."),
               ("Search and speed", "No effect."),
               ("Existing functions", "Nothing else changes. The old form stays in the page, hidden, so no script breaks.")]),
 dict(part="A", id="A2", tag="Bug", cls="warn", title="Visa countries and guides are listed twice",
      lead="A script adds the 20 visa cards and the 26 guides to lists that already contain them. The visa page shows 40 cards; the FAQ page lists every guide twice, with a raw web address under each.",
      dir=FIX, shot="a2-visa-list", views=["desktop"], extra_shot=("a2-guide-list", "Guides list on the FAQ page"),
      weak="The page is twice as long as it should be and looks unfinished.",
      answers=[("What changes", "The script fills a list only when the list is empty. Each country and each guide appears once."),
               ("Why", "The duplicates are a leftover from the prototype, where the lists started empty."),
               ("What improves", "The visa page is 1,300 px shorter on desktop and 3,800 px shorter on a phone."),
               ("For the customer", "Less scrolling, no confusion about why a country appears twice."),
               ("For the brand", "Looks finished."),
               ("Search and speed", "Slightly lighter pages. No change to addresses."),
               ("Existing functions", "No link or button is removed.")]),
 dict(part="A", id="A3", tag="Bug", cls="warn", title="“Live URL” note on 166 pages, breadcrumb that cannot be tapped",
      lead="Beside the breadcrumb on 166 pages the site prints a builder’s note, for example “Live URL: /umrah-packages”. The breadcrumb itself (Home / Umrah packages) is plain text.",
      dir=FIX, shot="a1-breadcrumb", views=["mobile", "desktop"],
      weak="A note meant for the developer is shown to every visitor, in the banner of almost every page.",
      answers=[("What changes", "The note is hidden. “Home” and the section name become links."),
               ("Why", "It is debug text. And a breadcrumb people cannot tap is a dead end."),
               ("What improves", "Visitors can step back to the section they came from."),
               ("For the customer", "A cleaner first screen and one more way to move around."),
               ("For the brand", "Removes a visible sign that the site was unfinished."),
               ("Search and speed", "Adds a real link to the section page from every page inside it, which helps search engines understand the structure."),
               ("Existing functions", "None affected. The hidden element stays in the page because scripts write into it.")]),
 dict(part="A", id="A4", tag="Bug", cls="warn", title="Builder’s notes inside customer text",
      lead="Fourteen visa pages say “Indicative fee (live SEO copy): …”. The trip planner says “nothing is saved in this preview”, which is untrue on the live site: the plan, name and WhatsApp number are saved. The booking summary PDF ends with “Preview copy - not a live booking.”",
      dir=FIX, shot="a4-fee-note", views=["mobile"],
      weak="Internal wording inside sentences customers read while deciding to pay.",
      answers=[("What changes", "“(live SEO copy)” is removed from the 14 fee lines. The untrue note on the planner and the last line of the PDF are removed."),
               ("Why", "They are leftovers from building the site."),
               ("What improves", "The text says only what is true for a customer."),
               ("For the customer", "No doubt about whether their plan or booking is real."),
               ("For the brand", "Reads as a finished, professional site."),
               ("Search and speed", "No effect."),
               ("Existing functions", "None affected. No fee, price or policy is changed. Note: those 14 pages still show two different fee figures for the same visa; which one is right is your decision (see the audit report).")]),
 dict(part="A", id="A5", tag="Bug", cls="warn", title="“Book now” disappears from the three Umrah packages",
      lead="The Umrah packages page is written with two buttons on each Umrah package: “View package” and “Book now”. When the page opens, a script rebuilds the list from an older template that has only one button, so “Book now” is removed before a visitor can use it.",
      dir=FIX, shot="a5-book-now", views=["mobile", "tablet", "desktop"],
      weak="The shortest route from the package list to the booking form is missing. The three booking pages exist and work; this page never links to them.",
      answers=[("What changes", "The finished list is no longer rebuilt when the page opens, and the script’s template now carries the same “Book now” button, so it also stays when a visitor filters or sorts."),
               ("Why", "The speed specialist found it while checking what scripts change after a page has loaded. I reproduced it in a browser before fixing it: 0 “Book now” buttons before, 3 after."),
               ("What improves", "One tap from the package list to the booking form for Economy, Executive and VIP Umrah."),
               ("For the customer", "Someone who has already decided can book without opening the package page first."),
               ("For the brand", "The page shows what it was designed to show."),
               ("Search and speed", "Slightly less work for the phone when the page opens. No address changes."),
               ("Existing functions", "Filters, sorting, search and the “no packages match” message were re-tested and behave as before. The seven tours keep one button, because tours have no booking page. If you would rather not offer “Book now” here, choose “Not now”.")]),
 dict(part="A", id="A6", tag="Serious bug", cls="crit", title="“Booking received!” shown before anything is saved",
      lead="The booking form and the 19 visa application forms show “Booking received!” or “Application received!” and a reference number the moment the fields are valid. The record is saved after that. If the connection stalls, the customer keeps that screen while nothing has been saved. If the save is refused, the booking form jumps back to the top of the page with its message far below, and the visa form goes on saying “Application received!”.",
      dir=FIX, shot="a6-sending", views=["mobile", "tablet", "desktop"],
      extra_shots=[("a6-refused", "When the save is refused: booking form", ["mobile"]), ("a6-visa-refused", "When the save is refused: visa application", ["mobile"])],
      weak="A customer who has just paid by bank transfer can be told “received”, with a reference that exists nowhere, for a booking your team never gets. In the first pictures the connection has stalled: nothing is saved on either side.",
      answers=[("What changes", "Three states. While sending: “Sending your booking… Please keep this page open until you see your booking reference.” Once saved: “Booking received!” with the reference, exactly as today. After 20 seconds with no save: “This is taking longer than usual. Your booking is not confirmed yet. Keep this page open, or send your details to us on WhatsApp now.” If the save is refused: back to the form, everything still filled in, and beside the Submit button “We could not send your booking. Your details are still on this page. Please try again, or send them to us on WhatsApp.” After a save, any document that could not be attached is named. The visa forms say “application” in place of “booking”."),
               ("Why", "Four specialists reported it and two independent re-checks reproduced it. I then tested 16 cases on both forms with the site’s own in-memory test switch: normal save, stalled connection, refused save and wrong kinds of file. Nothing touched your database."),
               ("What improves", "Nobody is told “received” for a booking that was not saved, and nobody loses what they typed."),
               ("For the customer", "They always know whether the booking reached you, and what to do if it did not."),
               ("For the brand", "No customer arrives with a reference your staff cannot find."),
               ("Search and speed", "No effect."),
               ("Existing functions", "What is saved is unchanged: same records, same fields, same reference format. The form never sends twice by itself, so it cannot create a second booking. Every page was compared before and after at phone and desktop width: all 336 views identical. These words are new and customers will read them: to reword any of them, choose “Change it” and tell me.")]),
 dict(part="B", id="B1", tag="Design", cls="info", title="Home page: the first screen",
      lead="On the most common Android screen size (360 by 800) today’s first screen shows a headline and a long paragraph. There is no price and no button until the visitor scrolls. The main button is dark navy on a dark photograph.",
      dir=DES, shot="b1-home-first-screen", views=["mobile", "small", "tablet", "desktop"], option_b="b1-home-option-b",
      weak="Seven lines of white text over a detailed crowd photograph, nothing to tap, no price.",
      answers=[("What changes", "The same headline, one sentence instead of a paragraph, three facts already on your site (Umrah from PKR 285,000, 5 to 21 days, visit visas for 19 countries), two clear buttons and the line “No payment online. Bank transfer or cash at our Lahore office.” Option A keeps the words on a darker photograph. Option B puts the photograph above and the words on a navy panel, with a WhatsApp-green button."),
               ("Why", "A visitor decides in the first screen whether to stay. Today that screen gives no price and nothing to do."),
               ("What improves", "Price, the two main actions and the payment reassurance are visible without scrolling on every phone size tested (320 to 430 px wide). The enquiry form starts in the first screen in Option A."),
               ("For the customer", "They see what it costs and how to reach you in two seconds."),
               ("For the brand", "Confident and uncluttered, closer to the leading travel brands, with your navy and blue unchanged."),
               ("Search and speed", "The headline text is unchanged, so search wording is kept. The paragraph that leaves the banner contains the sentence “Pakistan sends about 2 million pilgrims for Umrah every year”, which has no source on the page. Speed: not yet measured; it will be measured before release. Option B allows a much smaller banner photo on phones."),
               ("Existing functions", "The WhatsApp button opens the same number. “See packages” goes to the same page. The enquiry form is untouched.")]),
 dict(part="B", id="B2", tag="Design", cls="info", title="Menus and footer that reach every service",
      lead="The menus link to 7 pages. Eighty-eight of the 167 real pages cannot be reached by tapping from the home page, including Hajj, flights, hotels, transport, group tickets, tours, the trip planner and all four policy pages.",
      dir=DES, shot="b2-menu", views=["mobile"], extra_shots=[("b2-header", "Top of the page on a desktop", ["desktop"]), ("b2-footer", "Footer", ["mobile", "desktop"])],
      weak="Five links: Umrah Packages, Visas, Track, FAQ, Contact. Most of what you sell is not in any menu.",
      answers=[("What changes", "Desktop menu: Umrah, Hajj, Visas, Tours, Flights, Hotels, Guides, Contact, with Track my booking and FAQ in the top bar. Phone menu: 16 links in three groups, plus WhatsApp and Call buttons. Footer: 27 links in four columns, including How to pay, Refund policy, Terms and Privacy."),
               ("Why", "People cannot buy what they cannot find. Search engines also follow links to discover and rank pages."),
               ("What improves", "Every service and every policy is one tap from any page."),
               ("For the customer", "They find flights, hotels or Hajj without asking on WhatsApp first."),
               ("For the brand", "Shows the full range of the agency."),
               ("Search and speed", "The largest search gain in this pack: dozens of pages that have no link today get one from every page. No address changes."),
               ("Existing functions", "All existing links stay. “Install the app” stays in the phone menu.")]),
 dict(part="B", id="B3", tag="Design", cls="info", title="Proof strip and package cards",
      lead="The four trust points take a full phone screen as a loose list. Package cards show the price before saying what is included, and the action is an outline button.",
      dir=DES, shot="b3-packages", views=["mobile", "tablet", "desktop"], extra_shots=[("b3-trust", "Proof strip", ["mobile", "desktop"])],
      weak="Good cards, but the reader has to work out what the price covers.",
      answers=[("What changes", "The trust points become one compact card. Each package card gains a line of what is included (return flights, Umrah visa, hotels, transport: the same four things the section already states), the price reads “from PKR 285,000 per person”, and the button is solid."),
               ("Why", "A price means more once the reader knows what it includes."),
               ("What improves", "The three packages can be compared line by line."),
               ("For the customer", "Fewer questions before enquiring."),
               ("For the brand", "Clear, consistent cards with one strong action each."),
               ("Search and speed", "No effect."),
               ("Existing functions", "Same links, same prices. No price is changed.")]),
 dict(part="B", id="B4", tag="Design", cls="info", title="Tours readable on a phone",
      lead="The seven tours are a table. On a phone the price column is off the screen and the tour names are small links.",
      dir=DES, shot="b4-tours", views=["mobile", "desktop"],
      weak="A phone visitor sees tour names and half a column of durations. The prices are hidden to the right.",
      answers=[("What changes", "Each tour becomes one row that shows its name, length and price together and can be tapped anywhere."),
               ("Why", "Most of your visitors are on phones."),
               ("What improves", "All seven prices are visible without sideways scrolling."),
               ("For the customer", "They can compare tours at a glance."),
               ("For the brand", "Tours look like products, not a spreadsheet."),
               ("Search and speed", "No effect."),
               ("Existing functions", "The same seven tours, the same prices, the same links.")]),
 dict(part="B", id="B5", tag="Design", cls="info", title="Visa cards that open their own page",
      lead="Nineteen of the twenty visa cards only say “Enquire on WhatsApp”. The site already has a page of requirements and fees for each country, and no card links to it.",
      dir=DES, shot="b5-visa-cards", views=["mobile", "desktop"],
      weak="The fees you already publish are hidden behind a WhatsApp chat.",
      answers=[("What changes", "Each country card gets “Requirements and fees”, which opens that country’s page, and keeps “Ask on WhatsApp”."),
               ("Why", "Customers want the fee and the document list before they message anyone."),
               ("What improves", "Nineteen pages that nothing links to today become reachable."),
               ("For the customer", "They read the requirements first and enquire with better questions."),
               ("For the brand", "Open about fees, which several rivals are not."),
               ("Search and speed", "Nineteen visa pages gain a link from the visa hub. This matters for searches such as “Dubai visa price in Pakistan”."),
               ("Existing functions", "The WhatsApp links keep their pre-written message.")]),
]


def img(d, shot, side, view):
    p = f"{d}/{shot}--{side}-{view}.jpg"
    return p if os.path.isfile(os.path.join(BASE, p)) else None


def pair(d, shot, view, label_new="Proposed", hidden=False, group=""):
    cur, new = img(d, shot, "current", view), img(d, shot, "proposed", view)
    if not new:
        return ""
    cls = "pair" + (" narrow" if view in ("mobile", "small") else "")
    out = [f'<div class="{cls}" data-view="{view}" data-group="{group}"{" hidden" if hidden else ""}>']
    if cur:
        out.append(f'<figure><figcaption class="today">Today</figcaption><a href="shots/{os.path.basename(cur)}" target="_blank" rel="noopener"><img src="shots/{os.path.basename(cur)}" alt="Today, {VIEW_LABEL[view].lower()} width" loading="lazy"></a></figure>')
    out.append(f'<figure><figcaption class="new">{label_new}</figcaption><a href="shots/{os.path.basename(new)}" target="_blank" rel="noopener"><img src="shots/{os.path.basename(new)}" alt="{label_new}, {VIEW_LABEL[view].lower()} width" loading="lazy"></a></figure>')
    out.append("</div>")
    return "\n".join(out)


def tabs(views, group):
    if len(views) < 2:
        return ""
    return ('<div class="tabs" role="group" aria-label="Screen width">' +
            "".join(f'<button type="button" class="tab" data-group="{group}" data-view="{v}" aria-pressed="{"true" if i == 0 else "false"}">{VIEW_LABEL[v]}</button>' for i, v in enumerate(views)) +
            "</div>")


def item(it):
    g = it["id"].lower()
    h = [f'<article class="item" id="{g}">',
         f'<div class="item-head"><span class="tag {it["cls"]}">{it["tag"]}</span><h3><span class="num">{it["id"]}</span> {it["title"]}</h3></div>',
         f'<p class="lead">{it["lead"]}</p>',
         f'<p class="weak"><b>Weakness today.</b> {it["weak"]}</p>']
    if it.get("option_b"):
        h.append('<h4>Option A: words on a darker photograph</h4>')
    h.append(tabs(it["views"], g))
    for i, v in enumerate(it["views"]):
        h.append(pair(it["dir"], it["shot"], v, "Proposed" + (" · Option A" if it.get("option_b") else ""), hidden=i > 0, group=g))
    if it.get("option_b"):
        gb = g + "b"
        h.append('<h4>Option B: photograph above, words on navy, green WhatsApp button</h4>')
        h.append(tabs(it["views"], gb))
        for i, v in enumerate(it["views"]):
            h.append(pair(it["dir"], it["option_b"], v, "Proposed · Option B", hidden=i > 0, group=gb))
    for n, extra in enumerate(it.get("extra_shots", []) + ([(it["extra_shot"][0], it["extra_shot"][1], ["desktop"])] if it.get("extra_shot") else [])):
        ge = f"{g}x{n}"
        h.append(f"<h4>{extra[1]}</h4>")
        h.append(tabs(extra[2], ge))
        for i, v in enumerate(extra[2]):
            h.append(pair(it["dir"], extra[0], v, hidden=i > 0, group=ge))
    h.append('<dl class="answers">' + "".join(f"<div><dt>{k}</dt><dd>{v}</dd></div>" for k, v in it["answers"]) + "</dl>")
    if it.get("option_b"):
        h.append(f'<fieldset class="decide"><legend>Your decision on {it["id"]}</legend>'
                 f'<label><input type="radio" name="d-{g}" id="d-{g}-a" value="approve Option A"> Approve Option A</label>'
                 f'<label><input type="radio" name="d-{g}" id="d-{g}-b" value="approve Option B"> Approve Option B</label>'
                 f'<label><input type="radio" name="d-{g}" id="d-{g}-c" value="change it (I will say how)"> Change it</label>'
                 f'<label><input type="radio" name="d-{g}" id="d-{g}-n" value="not now"> Not now</label></fieldset>')
    else:
        h.append(f'<fieldset class="decide"><legend>Your decision on {it["id"]}</legend>'
                 f'<label><input type="radio" name="d-{g}" id="d-{g}-y" value="approve"> Approve</label>'
                 f'<label><input type="radio" name="d-{g}" id="d-{g}-c" value="change it (I will say how)"> Change it</label>'
                 f'<label><input type="radio" name="d-{g}" id="d-{g}-n" value="not now"> Not now</label></fieldset>')
    h.append("</article>")
    return "\n".join(x for x in h if x)


CSS = open(os.path.join(HERE, "approval_pack.css"), encoding="utf-8").read()
JS = open(os.path.join(HERE, "approval_pack.js"), encoding="utf-8").read()
ids = [it["id"] for it in ITEMS]
index_rows = "".join(f'<tr><td><a href="#{it["id"].lower()}">{it["id"]}</a></td><td>{it["title"]}</td><td><span class="tag {it["cls"]}">{it["tag"]}</span></td></tr>' for it in ITEMS)
page = f'''<title>MavensFLY Approval Pack</title>
<meta name="claude:viewport-fit-sides" content="cover">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Montserrat:wght@700;800&family=Nunito:wght@400;600;700;800&display=swap">
<style>
{CSS}
</style>
<div class="wrap">
<header class="top">
  <p class="eyebrow">MavensFLY Travel &amp; Tours · updated 3 December 2026</p>
  <h1>Approval pack</h1>
  <p class="intro">Eleven changes a visitor would see, each shown as it is today and as proposed. <b>Nothing here is live.</b> The live site has not been touched. Tap any picture to open it full size.</p>
  <ul class="chips">
    <li><b>6</b> visible bug fixes, ready on a branch</li>
    <li><b>5</b> design proposals, built as a working prototype</li>
    <li><b>1</b> batch of invisible fixes, tested, waiting for your go-ahead</li>
    <li><b>5</b> small repairs, tested</li>
  </ul>
</header>

<section class="block" id="batch1">
  <h2>First: the invisible fixes</h2>
  <p>Eight commits on the fix branch that change nothing a visitor can see. Every page was compared before and after at phone and desktop width: 334 of 336 views identical, and the 2 that differ are one repaired “&amp;amp;” in a breadcrumb.</p>
  <ul class="plain">
    <li>Security headers on every response (the site sent none) and the server settings file no longer downloadable.</li>
    <li>Old addresses redirect in one step instead of two; three lost redirects restored.</li>
    <li>Fonts served by your own site and photographs below the first screen loaded only when needed. In the lab the first paint went from about 2.6 seconds to 0.8.</li>
    <li>Share previews no longer print “&amp;amp;”; the logo address given to Google now exists.</li>
    <li>Application and booking forms kept out of search results again; sitemap dates corrected.</li>
  </ul>
  <fieldset class="decide"><legend>Your decision on the invisible fixes</legend>
    <label><input type="radio" name="d-batch1" id="d-batch1-y" value="put them live"> Put them live</label>
    <label><input type="radio" name="d-batch1" id="d-batch1-n" value="not yet"> Not yet</label>
  </fieldset>
</section>

<section class="block" id="repairs">
  <h2>Also ready: two buttons that did nothing</h2>
  <p>Found by the functional test run, reproduced in a browser, then repaired. Neither changes how a page looks.</p>
  <ul class="plain">
    <li><b>“Copy” beside the bank details, on all 19 visa application pages.</b> Tapping it did nothing: 0 of 228 buttons worked. Now all 228 copy the account detail and show “Copied”, as the same buttons on the booking pages always did.</li>
    <li><b>The Package list in the booking form.</b> Choosing one of the seven tours pointed the address bar at a page that does not exist, so refreshing lost everything the customer had typed. The address now stays on a real page. The booking still records the package chosen. Whether tours should be bookable online at all is a separate decision, in the audit report.</li>
  </ul>
  <fieldset class="decide"><legend>Your decision on the two repairs</legend>
    <label><input type="radio" name="d-repairs" id="d-repairs-y" value="put them live"> Put them live</label>
    <label><input type="radio" name="d-repairs" id="d-repairs-n" value="not yet"> Not yet</label>
  </fieldset>
</section>

<section class="block" id="repairs2">
  <h2>Three more small repairs</h2>
  <p>Found by the independent re-checks, reproduced in a browser, then repaired. None changes how a page looks: of 336 page views compared, 306 are identical and the other 30 differ only in where one link goes.</p>
  <ul class="plain">
    <li><b>Visa links on 15 destination guides.</b> “Dubai visa for Pakistanis”, “Turkey visa for Pakistanis” and 13 more opened the general Visas page. Each now opens that country’s own page, with its fee and documents.</li>
    <li><b>Six old addresses that answered “Page not found”.</b> Two addresses of your previous site and four old country visa pages now forward to a real page. One destination is a default for you to confirm: <code>/donate-and-apply-umrah-for-free</code> forwards to Umrah packages.</li>
    <li><b>Phone numbers on the hotel, flight, group-ticket and transport forms.</b> A number typed as +92 300 1234567, or any overseas number, was refused. These forms now accept the same numbers as your booking form.</li>
  </ul>
  <fieldset class="decide"><legend>Your decision on the three repairs</legend>
    <label><input type="radio" name="d-repairs2" id="d-repairs2-y" value="put them live"> Put them live</label>
    <label><input type="radio" name="d-repairs2" id="d-repairs2-n" value="not yet"> Not yet</label>
  </fieldset>
</section>

<section class="block">
  <h2>What is on this page</h2>
  <div class="scroll"><table class="index"><thead><tr><th>ID</th><th>Change</th><th>Kind</th></tr></thead><tbody>{index_rows}</tbody></table></div>
</section>

<h2 class="part">Part A · Bugs your visitors can see</h2>
<p class="part-note">Fixes are written and tested on the branch <code>claude/visible-bug-fixes-lceb3b</code>. After each change every page was checked again at phone and desktop width: only the intended differences, no new errors.</p>
{chr(10).join(item(it) for it in ITEMS if it["part"] == "A")}

<h2 class="part">Part B · Design proposals</h2>
<p class="part-note">A working prototype on a private copy, built with your navy, blue, Montserrat and Nunito. No price, policy or claim is changed. Checked at 320, 360, 390, 768 and 1440 px wide: nothing overflows and no script error.</p>
{chr(10).join(item(it) for it in ITEMS if it["part"] == "B")}

<section class="block" id="send">
  <h2>Send me your decisions</h2>
  <p>Choose an answer under each item. The text below fills in as you go. Copy it and paste it into our chat.</p>
  <textarea id="decisions" rows="12" readonly aria-label="Your decisions"></textarea>
  <div class="send-row"><button type="button" id="copy" class="btn">Copy my decisions</button><span id="copied" role="status" aria-live="polite"></span></div>
</section>

<section class="block quiet">
  <h2>Not in this pack, because it needs facts only you have</h2>
  <ul class="plain">
    <li>A proof strip with your registration number, the office photograph and real reviews.</li>
    <li>New photography: twelve stock pictures carry 168 pages today.</li>
    <li>Year in titles (37 say 2026), the Hajj page’s passed deadline, the two fee figures on 14 visa pages.</li>
    <li>Saving every enquiry form to the staff console, and counting WhatsApp and phone taps.</li>
  </ul>
  <p>These are in the audit report with the evidence and the decision each one needs.</p>
</section>
</div>
<script>
const IDS = {json.dumps(["batch1", "repairs", "repairs2"] + [i.lower() for i in ids])};
{JS}
</script>
'''
open(os.path.join(BASE, "approval-pack.html"), "w", encoding="utf-8").write(page)
files = {}
for d in (FIX, DES):
    for f in sorted(os.listdir(os.path.join(BASE, d))):
        if f.endswith(".jpg") and f"shots/{f}" in page:
            files[f"shots/{f}"] = f"docs/enterprise-audit/{d}/{f}"
json.dump(files, open(os.path.join(BASE, "approval-pack.files.json"), "w"), indent=0)
print(f"page {len(page)} bytes, {len(files)} screenshots referenced")
missing = [f for f in files.values() if not os.path.isfile(os.path.join(BASE, "..", "..", f))]
print("missing:", missing)
