#!/usr/bin/env python3
"""Build the owner's approval page: bug fixes that are visible and design
proposals, each with today-versus-proposed screenshots, the owner's decision
and where it stands (docs/enterprise-audit/approval-state.json).

Writes docs/enterprise-audit/approval-pack.html and prints the file map to
publish the screenshots alongside it.

Usage: python3 tool/enterprise_audit/design/build_approval_pack.py
"""
import html
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
BASE = os.path.abspath(os.path.join(HERE, "..", "..", "..", "docs", "enterprise-audit"))
FIX, DES, FIN = "fixes/shots", "design-proposals/shots", "final/shots"
PUB = {FIX: "shots", DES: "shots", FIN: "built"}  # published folder for each source folder
VIEW_LABEL = {"mobile": "Phone", "small": "Small phone", "tablet": "Tablet", "laptop": "Laptop", "desktop": "Desktop"}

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
      answers=[("What changes", "Three states. While sending: “Sending your booking… Please keep this page open until you see your booking reference.” Once saved: “Booking received!” with the reference, exactly as today. After 20 seconds with no save: “This is taking longer than usual. Your booking is not confirmed yet. Keep this page open, or send your details to us on WhatsApp now.” If the save is refused: back to the form, everything still filled in, and beside the Submit button “We could not send your booking. Your details are still on this page. Please try again, or send them to us on WhatsApp.” After a save, any document that could not be attached is named, followed by “Only photos (PNG, JPG, WebP) and PDFs under 600 KB can be sent here. Please send it to us on WhatsApp with your reference.” If the payment receipt is the wrong kind of file: “We could not send your booking. Your payment receipt could not be used. Please choose a photo (PNG/JPG/WebP) or a PDF. Your other details are still on this page.” While “Sending…” is showing, a visitor who tries to close the tab or leave the page gets the browser’s own “Leave site?” question; it stops as soon as the booking is saved or refused. The visa forms say “application” in place of “booking”."),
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
               ("What improves", "The price and the two main actions are visible without scrolling on every phone size tested, down to a 320 by 520 screen. On taller phones (from about 700 px of visible height) the payment line and the start of the enquiry form are in the first screen too. An earlier version of this page claimed that for every phone size; the independent check showed it was true only on the taller ones."),
               ("For the customer", "They see what it costs and how to reach you in two seconds."),
               ("For the brand", "Confident and uncluttered, closer to the leading travel brands, with your navy and blue unchanged."),
               ("Search and speed", "The headline text is unchanged, so search wording is kept. The paragraph that leaves the banner contains the sentence “Pakistan sends about 2 million pilgrims for Umrah every year”, which has no source on the page. Speed: not yet measured; it will be measured before release. Option B allows a much smaller banner photo on phones."),
               ("Existing functions", "The WhatsApp button opens the same number. “See packages” goes to the same page. The enquiry form is untouched.")]),
 dict(part="B", id="B2", tag="Design", cls="info", title="Menus and footer that reach every service",
      lead="The menus link to 7 pages. Eighty-eight of the 167 real pages cannot be reached by tapping from the home page, including Hajj, flights, hotels, transport, group tickets, tours, the trip planner and all four policy pages.",
      dir=DES, shot="b2-menu", views=["mobile"], extra_shots=[("b2-header", "Top of the page on a desktop", ["desktop"]), ("b2-footer", "Footer", ["mobile", "desktop"])],
      built_shots=[("f-inner-page", "An inner page with the new menu: Umrah packages", ["mobile", "tablet", "desktop"]), ("f-inner-menu", "The phone menu opened on a visa page", ["mobile"]), ("f-laptop-header", "The menu on a laptop screen", ["laptop"])],
      weak="Five links: Umrah Packages, Visas, Track, FAQ, Contact. Most of what you sell is not in any menu.",
      answers=[("What changes", "Desktop menu: Umrah, Hajj, Visas, Tours, Flights, Hotels, Guides, Contact, with Track my booking and FAQ in the top bar. Phone menu: 16 links in three groups, plus WhatsApp and Call buttons. Footer: 25 links in four columns, including How to pay, Refund policy, Terms and Privacy."),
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


# ---- where each decision stands -------------------------------------------------
# docs/enterprise-audit/approval-state.json is the single record of the owner's answers and of
# what has been released. status: open | approved | built | live
STATE = json.load(open(os.path.join(BASE, "approval-state.json"), encoding="utf-8"))
ST = STATE["items"]
STATUS_WORD = {"open": "Waiting for your answer", "approved": "Approved", "built": "Built, not live yet", "live": "Live"}
LABEL_NEW = {"open": "Proposed", "approved": "Approved", "built": "Built", "live": "Live now"}


def st(i):
    return ST.get(i, {"decision": "", "status": "open"})


def stands(i):
    s = st(i)
    if s["status"] == "live":
        return f'Live on mavensflytravel.com since {s.get("since", STATE["updated"])}.'
    if s["status"] == "built":
        return s.get("note", "Built on every page and tested. Not live yet.")
    if s["status"] == "approved":
        return s.get("note", "Approved. Being prepared for release.")
    return "Waiting for your answer."


def pill(i):
    s = st(i)["status"]
    return f'<span class="state {s}">{STATUS_WORD[s]}</span>'


def decided(i, what):
    """The decision box: the owner's answer and where it stands, or the question if still open."""
    s = st(i)
    if s["status"] == "open":
        return None
    return (f'<p class="decided {s["status"]}"><b>Your decision on {what}, {STATE["decided_on"]}:</b> {html.escape(s["decision"])}.<br>'
            f'<b>Where it stands:</b> {stands(i)}</p>')


def img(d, shot, side, view):
    p = f"{d}/{shot}--{side}-{view}.jpg"
    return p if os.path.isfile(os.path.join(BASE, p)) else None


USED = {}


def pub(p):
    """Published address of a screenshot; remembers which source file it is."""
    d, f = os.path.split(p)
    out = f"{PUB[d]}/{f}"
    USED[out] = f"docs/enterprise-audit/{p}"
    return out


def pair(d, shot, view, label_new="Proposed", hidden=False, group="", label_old="Today", prefer=None):
    src = prefer if (prefer and img(prefer, shot, "proposed", view)) else d
    cur, new = img(src, shot, "current", view), img(src, shot, "proposed", view)
    if not new:
        return ""
    cls = "pair" + (" narrow" if view in ("mobile", "small") else "")
    out = [f'<div class="{cls}" data-view="{view}" data-group="{group}"{" hidden" if hidden else ""}>']
    if cur:
        out.append(f'<figure><figcaption class="today">{label_old}</figcaption><a href="{pub(cur)}" target="_blank" rel="noopener"><img src="{pub(cur)}" alt="{label_old}, {VIEW_LABEL[view].lower()} width" loading="lazy"></a></figure>')
    out.append(f'<figure><figcaption class="new">{label_new}</figcaption><a href="{pub(new)}" target="_blank" rel="noopener"><img src="{pub(new)}" alt="{label_new}, {VIEW_LABEL[view].lower()} width" loading="lazy"></a></figure>')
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
    status = st(g)["status"]
    is_open, live = status == "open", status == "live"
    lab_new, lab_old = LABEL_NEW[status], ("Before" if live else "Today")
    prefer = FIN if (it["part"] == "B" and status in ("built", "live")) else None
    h = [f'<article class="item" id="{g}">',
         f'<div class="item-head"><div class="heads"><span class="tag {it["cls"]}">{it["tag"]}</span>{pill(g)}</div><h3><span class="num">{it["id"]}</span> {it["title"]}</h3></div>',
         f'<p class="lead">{"<b>Before the release.</b> " if live else ""}{it["lead"]}</p>',
         f'<p class="weak"><b>{"The weakness." if live else "Weakness today."}</b> {it["weak"]}</p>']
    if it.get("option_b"):
        h.append('<h4>Option A: words on a darker photograph</h4>' if is_open else '<h4>Option A, the one you chose</h4>')
    h.append(tabs(it["views"], g))
    for i, v in enumerate(it["views"]):
        h.append(pair(it["dir"], it["shot"], v, lab_new + (" · Option A" if it.get("option_b") and is_open else ""), hidden=i > 0, group=g, label_old=lab_old, prefer=prefer))
    if it.get("option_b") and is_open:
        gb = g + "b"
        h.append('<h4>Option B: photograph above, words on navy, green WhatsApp button</h4>')
        h.append(tabs(it["views"], gb))
        for i, v in enumerate(it["views"]):
            h.append(pair(it["dir"], it["option_b"], v, "Proposed · Option B", hidden=i > 0, group=gb))
    extras = it.get("extra_shots", []) + ([(it["extra_shot"][0], it["extra_shot"][1], ["desktop"])] if it.get("extra_shot") else [])
    if prefer:
        extras = extras + it.get("built_shots", [])
    for n, extra in enumerate(extras):
        ge = f"{g}x{n}"
        pairs = [pair(it["dir"], extra[0], v, lab_new, hidden=i > 0, group=ge, label_old=lab_old, prefer=prefer) for i, v in enumerate(extra[2])]
        if any(pairs):
            h.append(f"<h4>{extra[1]}</h4>")
            h.append(tabs(extra[2], ge))
            h.extend(pairs)
    h.append('<dl class="answers">' + "".join(f"<div><dt>{k}</dt><dd>{v}</dd></div>" for k, v in it["answers"]) + "</dl>")
    if st(g).get("built_note"):
        h.append(f'<p class="weak"><b>As built.</b> {st(g)["built_note"]}</p>')
    d = decided(g, it["id"])
    if d:
        h.append(d)
    elif it.get("option_b"):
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


def yes_no(i, what):
    return decided(i, what) or (
        f'<fieldset class="decide"><legend>Your decision on {what}</legend>'
        f'<label><input type="radio" name="d-{i}" id="d-{i}-y" value="put them live"> Put them live</label>'
        f'<label><input type="radio" name="d-{i}" id="d-{i}-n" value="not yet"> Not yet</label></fieldset>')


BLOCKS = {
 "golive": ("Your go-ahead to change the live site", (f'''<section class="block" id="golive">
  <div class="heads"><span class="tag crit">Needed first</span>{pill("golive")}</div>
  <h2>Your go-ahead to change the live site</h2>
  <p>Everything you approved is built and tested, and <b>nothing is live yet</b>. When I tried to put the first step live, a safety rule of this workspace stopped me: I may not change the live branch of the website (it is called <code>main</code>) without your explicit word. “Put them live” was not explicit enough for it. The site is exactly as it was.</p>
  <p>What will happen once you say yes, in this order, with a check of the live site after each step:</p>
  <ol class="plain">
    <li>A small server rule that changes no page. It makes sure a deploy cannot leave an old stylesheet stored for a day.</li>
    <li>The invisible fixes and the six bug fixes, A1 to A6.</li>
    <li>The design, B1 to B5.</li>
  </ol>
  <p>Each step can be undone with one command, and I will watch the site while each one deploys.</p>
  <fieldset class="decide"><legend>Your decision on going live</legend>
   <label><input type="radio" name="d-golive" id="d-golive-y" value="Yes, push to main"> Yes, push to main</label>
   <label><input type="radio" name="d-golive" id="d-golive-p" value="open pull requests and I will press Merge"> Open pull requests, I will press Merge</label>
   <label><input type="radio" name="d-golive" id="d-golive-n" value="not yet"> Not yet</label></fieldset>
</section>''') if st("golive")["status"] == "open" else (f'''<section class="block" id="golive">
  <h2>Going live: the release log</h2>
  <p>You gave the go-ahead on {STATE["decided_on"]} (“Yes, push to main”). Each step is checked on the live site, file by file, before the next one goes out, and each can be undone with one command.</p>
  <div class="scroll"><table class="index"><thead><tr><th>Step</th><th>What</th><th>State</th></tr></thead><tbody>''' +
  "".join(f'<tr><td>{r["step"]}</td><td>{r["what"]}</td><td><span class="state {r["state"]}">{html.escape(r["label"])}</span></td></tr>' for r in STATE.get("releases", [])) +
  '''</tbody></table></div>
</section>''')),
 "batch1": ("The invisible fixes", f'''<section class="block" id="batch1">
  <div class="heads">{pill("batch1")}</div>
  <h2>The invisible fixes</h2>
  <p>Eight changes that alter nothing a visitor can see. Every page was compared before and after at phone and desktop width: 334 of 336 views identical, and the 2 that differ are one repaired “&amp;amp;” in a breadcrumb.</p>
  <ul class="plain">
    <li>Security headers on every response (the site sent none) and the server settings file no longer downloadable.</li>
    <li>Old addresses redirect in one step instead of two; three lost redirects restored.</li>
    <li>Fonts served by your own site and photographs below the first screen loaded only when needed. In the lab the first paint went from about 2.6 seconds to 0.8.</li>
    <li>Share previews no longer print “&amp;amp;”; the logo address given to Google now exists.</li>
    <li>Application and booking forms kept out of search results again; sitemap dates corrected.</li>
  </ul>
  {yes_no("batch1", "the invisible fixes")}
</section>'''),
 "repairs": ("Two buttons that did nothing", f'''<section class="block" id="repairs">
  <div class="heads">{pill("repairs")}</div>
  <h2>Two buttons that did nothing</h2>
  <p>Found by the functional test run, reproduced in a browser, then repaired. Neither changes how a page looks.</p>
  <ul class="plain">
    <li><b>“Copy” beside the bank details, on all 19 visa application pages.</b> Tapping it did nothing: 0 of 228 buttons worked. Now all 228 copy the account detail and show “Copied”, as the same buttons on the booking pages always did.</li>
    <li><b>The Package list in the booking form.</b> Choosing one of the seven tours pointed the address bar at a page that does not exist, so refreshing lost everything the customer had typed. The address now stays on a real page. The booking still records the package chosen. Whether tours should be bookable online at all is a separate decision, in the audit report.</li>
  </ul>
  {yes_no("repairs", "the two repairs")}
</section>'''),
 "repairs2": ("Three more small repairs", f'''<section class="block" id="repairs2">
  <div class="heads">{pill("repairs2")}</div>
  <h2>Three more small repairs</h2>
  <p>Found by the independent re-checks, reproduced in a browser, then repaired. None changes how a page looks: of 336 page views compared, 306 are identical and the other 30 differ only in where one link goes.</p>
  <ul class="plain">
    <li><b>Visa links on 15 destination guides.</b> “Dubai visa for Pakistanis”, “Turkey visa for Pakistanis” and 13 more opened the general Visas page. Each now opens that country’s own page, with its fee and documents.</li>
    <li><b>Six old addresses that answered “Page not found”.</b> Two addresses of your previous site and four old country visa pages now forward to a real page. One destination is a default for you to confirm: <code>/donate-and-apply-umrah-for-free</code> forwards to Umrah packages.</li>
    <li><b>Phone numbers on the hotel, flight, group-ticket and transport forms.</b> A number typed as +92 300 1234567, or any overseas number, was refused. These forms now accept the same numbers as your booking form.</li>
  </ul>
  {yes_no("repairs2", "the three repairs")}
</section>'''),
 "email": ("Visa forms refuse some ordinary email addresses", f'''<section class="block" id="email">
  <div class="heads"><span class="tag warn">New · bug</span>{pill("email")}</div>
  <h2>Visa forms refuse some ordinary email addresses</h2>
  <p>Found by the independent review of the forms, then reproduced in a browser. On all 19 visa application forms and on the sign-in page, an email address with a dot before the @, such as <code>first.last@gmail.com</code>, is answered with “Enter a valid email”. The customer cannot go past the first step unless they delete the address. This is on the live site today; it was not caused by anything in this pack.</p>
  <p>The repair is one word of code: the check now looks at the last dot in the address, not the first. Tested with 24 cases on two visa forms and the sign-in page: ordinary addresses are accepted, and text that is not an email address is still refused. Nothing a visitor sees changes. {"It is written and tested but <b>not live</b>, because you have not seen it." if st("email")["status"] == "open" else "You approved it on " + STATE["decided_on"] + "."}</p>
  {yes_no("email", "the email repair")}
</section>'''),
 "hajj": ("A dated note on the Hajj page", f'''<section class="block" id="hajj">
  <div class="heads"><span class="tag warn">New</span>{pill("hajj")}</div>
  <h2>A dated note on the Hajj page</h2>
  <p>The Hajj page says the private scheme’s selection-and-payment deadline is <b>Monday 30 November 2026</b> and asks visitors to register “now rather than after that window closes”. That date has passed. I do not know what the position is today and I must not guess it, so I have left the page’s own text alone.</p>
  <p>{"What I can offer is one dated line above that paragraph. It is written and tested but <b>not live</b>: these are words your customers will read, and you have not seen them." if st("hajj")["status"] == "open" else "What I could offer was one dated line above that paragraph. You approved it on " + STATE["decided_on"] + "."}</p>
  {pair(FIN, "c1-hajj-note", "mobile", LABEL_NEW[st("hajj")["status"]], label_old=("Before" if st("hajj")["status"] == "live" else "Today"))}
  <p>If the deadline was extended, or you are still taking names for 2027, tell me the right words and I will use those instead. The same date also still appears in two answers lower on the page and in the page’s description for Google; the lasting fix is new text for the whole page, which needs the facts from you.</p>
  {decided("hajj", "the Hajj note") or (
   '<fieldset class="decide"><legend>Your decision on the Hajj note</legend>'
   '<label><input type="radio" name="d-hajj" id="d-hajj-y" value="put it live"> Put it live</label>'
   '<label><input type="radio" name="d-hajj" id="d-hajj-c" value="change the words (I will say how)"> Change the words</label>'
   '<label><input type="radio" name="d-hajj" id="d-hajj-n" value="not now"> Not now</label></fieldset>')}
</section>'''),
}

CSS = open(os.path.join(HERE, "approval_pack.css"), encoding="utf-8").read()
JS = open(os.path.join(HERE, "approval_pack.js"), encoding="utf-8").read()
ALL = ["golive", "batch1", "repairs", "repairs2", "email", "hajj"] + [it["id"].lower() for it in ITEMS]
TITLE = {k: v[0] for k, v in BLOCKS.items()}
TITLE.update({it["id"].lower(): it["title"] for it in ITEMS})
NAME = {"golive": "Go live", "batch1": "Fixes", "repairs": "Repairs", "repairs2": "Repairs", "email": "Email", "hajj": "Hajj"}
TOP = ("golive", "batch1", "email", "repairs", "repairs2", "hajj")
OPEN = [i for i in ALL if st(i)["status"] == "open"]
count = lambda s: sum(1 for i in ALL if st(i)["status"] == s)
nothing_decided = len(OPEN) == len(ALL)

rows = "".join(
    f'<tr><td><a href="#{i}">{i.upper() if i[0] in "ab" and i[1:].isdigit() else NAME[i]}</a></td><td>{TITLE[i]}</td>'
    f'<td>{html.escape(st(i)["decision"]) or "No answer yet"}</td><td>{pill(i)}</td></tr>' for i in ALL)

if nothing_decided:
    intro = ('Eleven changes a visitor would see, each shown as it is today and as proposed. <b>Nothing here is live.</b> '
             'The live site has not been touched. Tap any picture to open it full size.')
else:
    intro = (f'You sent your decisions on {STATE["decided_on"]}. This page now shows where each one stands. '
             + (f'<b>{len(OPEN)} answer{"s are" if len(OPEN) != 1 else " is"} still open</b>, first below. ' if OPEN else 'Nothing is waiting for you. ')
             + 'Tap any picture to open it full size.')
chips = "".join(f"<li><b>{n}</b> {word}</li>" for n, word in (
    (count("live"), "live on the site"), (count("built"), "built and tested, not live yet"),
    (count("approved"), "approved, being prepared"), (len(OPEN), "waiting for your answer")) if n)

open_blocks = "\n".join(BLOCKS[i][1] for i in TOP if i in OPEN)
done_blocks = "\n".join(BLOCKS[i][1] for i in TOP if i not in OPEN)
send = '''<section class="block" id="send">
  <h2>Send me your answers</h2>
  <p>Choose an answer under each open item. The text below fills in as you go. Copy it and paste it into our chat.</p>
  <textarea id="decisions" rows="6" readonly aria-label="Your decisions"></textarea>
  <div class="send-row"><button type="button" id="copy" class="btn">Copy my answers</button><span id="copied" role="status" aria-live="polite"></span></div>
</section>''' if OPEN else ""
note = STATE.get("note_html", "")
undo = STATE.get("undo_html", "")

part_a = ("Fixes are written and tested on a branch. After each change every page was checked again at phone and desktop width: only the intended differences, no new errors."
          if count("live") == 0 else
          "Each fix was tested before release: after every change every page was checked again at phone and desktop width, with only the intended differences and no new errors.")
part_b = ("A working prototype on a private copy, built with your navy, blue, Montserrat and Nunito. No price, policy or claim is changed. Checked at 320, 360, 390, 768 and 1440 px wide: nothing overflows and no script error."
          if all(st(it["id"].lower())["status"] in ("open", "approved") for it in ITEMS if it["part"] == "B") else
          STATE.get("part_b_note", "Built on every page exactly as approved, with your navy, blue, Montserrat and Nunito. No price, policy or claim is changed. The pictures marked Built are the final screenshots."))

page = f'''<title>MavensFLY Approval Pack</title>
<meta name="claude:viewport-fit-sides" content="cover">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Montserrat:wght@700;800&family=Nunito:wght@400;600;700;800&display=swap">
<style>
{CSS}
</style>
<div class="wrap">
<header class="top">
  <p class="eyebrow">MavensFLY Travel &amp; Tours · updated {STATE["updated"]}</p>
  <h1>Approval pack</h1>
  <p class="intro">{intro}</p>
  <ul class="chips">{chips}</ul>
</header>
{f'<section class="block">{note}</section>' if note else ''}
{('<h2 class="part">Still open</h2>' + chr(10) + open_blocks + chr(10) + send) if OPEN and not nothing_decided else open_blocks}

<section class="block">
  <h2>{"What is on this page" if nothing_decided else "Where each decision stands"}</h2>
  <div class="scroll"><table class="index"><thead><tr><th>Item</th><th>Change</th><th>Your decision</th><th>Where it stands</th></tr></thead><tbody>{rows}</tbody></table></div>
  {undo}
</section>
{done_blocks}

<h2 class="part">Part A · Bugs your visitors can see</h2>
<p class="part-note">{part_a}</p>
{chr(10).join(item(it) for it in ITEMS if it["part"] == "A")}

<h2 class="part">Part B · Design</h2>
<p class="part-note">{part_b}</p>
{chr(10).join(item(it) for it in ITEMS if it["part"] == "B")}

{send if nothing_decided else ''}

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
const IDS = {json.dumps(OPEN)};
{JS}
</script>
'''
open(os.path.join(BASE, "approval-pack.html"), "w", encoding="utf-8").write(page)
files = {k: USED[k] for k in sorted(USED) if k in page}
json.dump(files, open(os.path.join(BASE, "approval-pack.files.json"), "w"), indent=0)
print(f"page {len(page)} bytes, {len(files)} screenshots referenced; open: {OPEN}; live {count('live')}, built {count('built')}, approved {count('approved')}")
missing = [f for f in files.values() if not os.path.isfile(os.path.join(BASE, "..", "..", f))]
print("missing:", missing)
