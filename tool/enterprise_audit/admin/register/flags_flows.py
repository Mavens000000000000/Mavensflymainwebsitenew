# Owner questions added later from the flow studies: FD (website catalogue
# and content) and FE (campaign pages), then FB (procurement), all on
# 3 December. gen_bf.py appends these AFTER BF-01..BF-144, in this file's
# order: BF-145..BF-159 (FD, FE), BF-160 (FB). Append new ones at the end.
# Each entry carries its own register section in 'sec'; 'src' is empty (no
# group flag) and 'xsource' names the study line that raised the question.
F = []
def add(**k): F.append(dict(**k))

FD = "docs/admin-redesign/audit/FD-flow-catalogue-content.md"
FE = "docs/admin-redesign/audit/FE-flow-campaign-pages.md"

# BF-145  FD F2
add(sec='rest', title="'Office address' in Contact & Footer is saved but shown nowhere",
 src=[], xsource=[{'group': 'FD', 'where': FD + ':354'}],
 xwhere=["lib/features/admin/admin_content_cms.dart:74", "lib/core/widgets/footer.dart:25", "lib/core/widgets/footer.dart:205", FD + ":293", FD + ":329"],
 xrel=["FD F2", "BF-123"],
 today="Website Content › Contact & Footer has an 'Office address' box (admin_content_cms.dart:74), saved into the website settings. Nothing reads it. The old storefront's footer reads those settings for the other contact details (footer.dart:25-27) but prints the address written in the code, AppConstants.officeStreet and officeArea (footer.dart:205-206). On the live website, mavensflytravel.com, the address is typed into each page by hand (BF-123).",
 why="The box may be left over from a plan to make the footer editable, or the address in the code may be meant to win. Nothing on screen says the box does nothing.",
 risk="After an office move, staff correct the address here and believe the website shows the new one; customers keep going to the old address.",
 question="Should \"Office address\" in Contact & Footer drive the footer, or be removed?",
 opts=["Drive the footer and every page that shows the address (the live website would have to read it: see BF-123)", "Remove the box", "Keep it, labelled 'not shown on the website'"])

# BF-146  FD F4
add(sec='money', key='tbc', title="A visa price of 'TBC' is saved as PKR 0, and '32000.50' as PKR 3,200,050",
 src=[], xsource=[{'group': 'FD', 'where': FD + ':354'}],
 xwhere=["lib/features/admin/admin_visas.dart:309", "lib/features/admin/admin_visas.dart:320", "lib/data/content/content_models.dart:105", "lib/features/home/marketplace_section.dart:228", FD + ":289"],
 xrel=["FD F4", "G13-P24", "G13-P27"],
 today="In the visa editor each price tier is typed as 'label | price'. Every character of the price that is not a digit is removed and the rest is read as a number, or 0 when nothing is left (admin_visas.dart:309-312). So '30 days | TBC' or '30 days | on request' saves a PKR 0 tier, and '32000.50' saves PKR 3,200,050; the dialog simply closes (320). A visa's 'from' price is its lowest tier (content_models.dart:105-107), and on the old storefront the lowest of those is the homepage visa 'from' price (marketplace_section.dart:228-236).",
 why="Some visa fees are not known until the embassy confirms them, so 'TBC' may be a real need; but the console has no way to say it and turns it into a price without a word.",
 risk="A visa shows PKR 0 to customers and the homepage says visas 'from PKR 0'; or a fee typed with paisa becomes a hundred times higher.",
 question="Is a visa tier with no price (\"TBC\") allowed, and how should the website show it?",
 opts=["Allowed: the website shows 'Price on request' and the tier does not count towards the 'from' price", "Not allowed: Save refuses a tier without a number and says why"])

# BF-147  FD F5
add(sec='money', key='fromzero', title="One package or visa tier at PKR 0 makes the homepage say 'from PKR 0'",
 src=[], xsource=[{'group': 'FD', 'where': FD + ':354'}],
 xwhere=["lib/features/home/marketplace_section.dart:219", "lib/features/home/marketplace_section.dart:228", "lib/data/repositories.dart:51", "lib/features/admin/admin_packages.dart:698", FD + ":290"],
 xrel=["FD F5", "G13-P24", "KP-139"],
 today="On the old storefront the homepage Umrah and Tours 'from' prices are the lowest price among visible packages (marketplace_section.dart:219-225; repositories.dart:51), and the visa 'from' price is the lowest tier of any visa, hidden ones included (marketplace_section.dart:228-236). One package saved through 'Save at PKR 0' (admin_packages.dart:698-708), one package imported with a 0 price, or one visa tier saved as 0 ({BF:tbc}) therefore sets the whole category's 'from' price to PKR 0. The guard's words speak only of the one package: 'The public page will show this package at PKR 0.' (The live website has its own typed prices and is not affected: BF-123.)",
 why="A 0 is often a placeholder ('price on request'), which a 'from' price should probably skip; or the owner may want a free item to show.",
 risk="The homepage tells every visitor that Umrah packages or visas start 'from PKR 0'.",
 question="Should the homepage \"from\" price ignore packages and tiers at PKR 0?",
 opts=["Yes: skip zero prices, and the 'Save at PKR 0' message says so", "No: keep it, but the 'Save at PKR 0' message warns that the homepage will say 'from PKR 0'"])

# BF-148  FD F13
add(sec='status', title="'Hide' leaves a visa's pages and a news post's page open, and renaming a post breaks its links",
 src=[], xsource=[{'group': 'FD', 'where': FD + ':354'}],
 xwhere=["lib/features/admin/admin_visas.dart:174", "lib/features/visas/visa_assistance_screen.dart:22", "lib/features/visas/visa_country_screen.dart:23", "lib/features/visas/visa_apply_screen.dart:221", "lib/features/news/news_screens.dart:23", "lib/features/news/news_screens.dart:113", "lib/data/models/cms_models.dart:635", FD + ":306"],
 xrel=["FD F13", "FD F9", "G13-P40"],
 today="Switching a visa's 'Visible' off (admin_visas.dart:174-177) drops it from the old storefront's Visas list only (visa_assistance_screen.dart:22-23). Its country page and its apply page look it up by address with no visibility check, so both still open from a saved link or a search result (visa_country_screen.dart:23-25; visa_apply_screen.dart:221-223), and its tiers still count towards the homepage visa 'from' price (marketplace_section.dart:228-236). A hidden news post leaves the news list (news_screens.dart:23-24) but its page still opens by link (113-115). A post's address is its title's words plus six characters of its id (cms_models.dart:635-640), so after a title change a link already shared shows 'Post not found.' (news_screens.dart:116-120).",
 why="Keeping a page reachable may be deliberate (a customer with a link can still read it); but the console's words 'Hide from site' and 'Visible' promise more than that.",
 risk="A visa hidden because its price is wrong can still be applied for by link and still sets the homepage price; correcting a news headline breaks every link already sent on WhatsApp.",
 question="Should \"Hide\" on a visa or news post also close its page, and should a renamed post keep its old address working?",
 opts=["Hide closes the page (and a hidden visa leaves the 'from' price); a renamed post keeps its old address working", "Hide closes the page (and a hidden visa leaves the 'from' price); a renamed post may change its address, as today", "Keep pages open, and label the switch 'Hide from lists only'; a renamed post keeps its old address working", "Keep pages open, and label the switch 'Hide from lists only'; a renamed post may change its address, as today"])

# BF-149  FD F14
add(sec='rest', title="The first real review or FAQ removes every sample at once",
 src=[], xsource=[{'group': 'FD', 'where': FD + ':354'}],
 xwhere=["lib/features/home/home_screen.dart:883", "lib/features/info/reviews_screen.dart:61", "lib/features/info/faq_screen.dart:20", "lib/features/home/home_sections.dart:812", "lib/features/home/home_sections.dart:935", "lib/features/booking/booking_screen.dart:321", "lib/features/home/home_sections.dart:37", "lib/features/admin/admin_content_cms.dart:301", FD + ":307"],
 xrel=["FD F14", "G13-P45", "BF-74"],
 today="For reviews, FAQs, airlines and booking documents the old storefront shows its built-in samples while no visible item exists. One visible item replaces the whole built-in list, and hiding the last one brings every sample back (home_screen.dart:883-886; reviews_screen.dart:61-64; faq_screen.dart:20-28; home_sections.dart:812-815, 935-938; booking_screen.dart:321-326). Offers have no samples: with none visible the band is not shown (home_sections.dart:37-40). The console says only 'Nothing yet — the site shows its built-in content until you add items here.' (admin_content_cms.dart:301-302), and nothing shows which set the storefront is showing.",
 why="All-or-nothing keeps the pages full before real content exists; but nothing warns that the first real item empties the rest of the section.",
 risk="Staff add one real review and the homepage drops from a full set of sample reviews to one; or they hide every real FAQ and the samples, possibly out of date, come back unnoticed.",
 question="Should the first real review or FAQ replace all the samples at once, or should the samples be switched off by hand?",
 opts=["Replace all at once (as today), and the console says which set the website is showing", "The samples stay until someone switches them off by hand"])

# BF-150  FD F15
add(sec='money', title="Group tickets and imported packages can be published at PKR 0, and prices below zero are accepted",
 src=[], xsource=[{'group': 'FD', 'where': FD + ':354'}],
 xwhere=["lib/features/admin/admin_group_tickets.dart:869", "lib/features/admin/admin_group_tickets.dart:886", "lib/core/utils/export/import_preview.dart:33", "lib/features/admin/admin_packages.dart:395", "lib/features/admin/admin_packages.dart:690", "lib/features/admin/admin_packages.dart:717", "lib/features/admin/admin_services_cms.dart:462", FD + ":308"],
 xrel=["FD F15", "FD F5", "G13-P2", "G13-P3", "KP-139"],
 today="The group-ticket editor has no 'Save with no price?' question: a blank or '0' 'Selling price *' saves PKR 0 under 'Group ticket saved.' (admin_group_tickets.dart:869, 886). The package import accepts '0' as a price (its check only asks for a number, import_preview.dart:33-36) and writes it with no question (admin_packages.dart:395-397). The package editor accepts a minus sign: '-5000' passes the 'not a number' check and skips the zero question (admin_packages.dart:690-698) and is saved as PKR -5,000 (717-719); the rate editor reads it the same way (admin_services_cms.dart:462). Only the package editor asks before saving at PKR 0 (KP-139).",
 why="A 0 fare may be used as 'ask us' while a group is still being priced; a price below zero has no business meaning the code shows.",
 risk="A group appears on the old storefront's Group Tickets page at PKR 0; an imported 0 sets the homepage 'from' price to PKR 0 ({BF:fromzero}); a minus price reaches the storefront and Service Costing.",
 question="May a group ticket or an imported package be published at PKR 0 (or below)?",
 opts=["PKR 0 only after the 'Save with no price?' question packages already ask; below zero refused", "Never: Save and import refuse PKR 0 and below with a message", "No change"])

# BF-151  Q-FE-1 (FE-1)
add(sec='status', title="'Save draft' puts most of a live campaign's changes on the page at once",
 src=[], xsource=[{'group': 'FE', 'where': FE + ':403'}],
 xwhere=["lib/features/admin/admin_marketing.dart:979", "lib/features/admin/admin_marketing.dart:1068", "lib/features/admin/admin_marketing.dart:10", "lib/features/admin/admin_marketing.dart:402", "lib/features/marketing/campaign_screen.dart:139", "lib/features/marketing/campaign_screen.dart:154", FE + ":417"],
 xrel=["FE-1", "FE-13", "G12-P4", "BF-91"],
 today="On a campaign that is live, 'Save draft' writes the ten 'Page content' lines, the trust strip and the old FAQ box to the draft, which waits for Publish (admin_marketing.dart:983; Publish copies it to the live page, 402-407; the page reads the live copy, campaign_screen.dart:139-141). Everything else is on the live page the moment the server confirms: the 34 'Campaign content' fields (fares, booking window, hero headline, terms, FAQ, group tiers), the three switches, the form questions, the 'Page visible from / until' dates and the search settings (admin_marketing.dart:979-991; the page reads them directly, campaign_screen.dart:154-162). The message says 'Saved as draft — verified on the server. Publish from the card when ready' (admin_marketing.dart:1068-1069), and the code's own header promises 'edits land on draft; Publish is the single act that copies draft over published' (10-12). Publish is hidden on a live campaign (BF-91), so the draft lines can go live only through Pause then Publish.",
 why="Some fields may be meant to change at once (a typo in the terms), but today's split follows how the data happens to be stored, not a decision.",
 risk="A staff member tries a new fare in the editor and presses 'Save draft'; paid-ad visitors see the new fare at once, under a message that says it is a draft.",
 question="Should every campaign field wait for Publish, or only some?",
 opts=["Every field waits for Publish, with a 'Publish changes' button on live campaigns (data-shape change: separate approval)", "Only some wait (you name which); the editor marks the others 'goes live at Save'", "No change, but the Save message says which fields are already live"])

# BF-152  Q-FE-2 (FE-2)
add(sec='status', title="'Pause', 'Archive' and an unpublished draft can leave a campaign page open with its form",
 src=[], xsource=[{'group': 'FE', 'where': FE + ':404'}],
 xwhere=["lib/features/marketing/campaign_screen.dart:501", "lib/features/marketing/campaign_screen.dart:751", "lib/features/marketing/campaign_screen.dart:248", "lib/features/admin/admin_marketing.dart:365", "lib/features/admin/admin_marketing.dart:1140", "firestore.rules:395", FE + ":418"],
 xrel=["FE-2", "G12-P5", "G12-P30", "BF-91"],
 today="The public page draws the 'ended' screen only when the campaign is not live AND has no future 'Page visible from' AND no future 'Booking OPENS at' moment (campaign_screen.dart:501-505); the form shows whenever the page is drawn and 'Show the ticket requirement form' is on (751-753). So 'Pause (page shows \"promotion ended\")' (admin_marketing.dart:363-368) and 'Archive' do not take a page off while its booking-open moment is in the future; a never-published draft with such a moment shows its draft wording and form to anyone with the link (campaign_screen.dart:139-141); and a published campaign past its 'Page visible until' date stays up the same way, though the editor says 'After this the page shows the campaign-ended message.' (admin_marketing.dart:1140-1141). In the repository's database rules anyone may read a campaign by its address, whatever its status (firestore.rules:395). The card says 'PAUSED' or 'DRAFT' meanwhile, and the renderer's own comment says 'paused/archived/out-of-window pages never leak their content' (campaign_screen.dart:248-250).",
 why="The 'booking opens later' rule was added so a page waiting for its booking window never says 'ended' (campaign_screen.dart:492-500); it was not meant to overrule Pause or a draft.",
 risk="Staff pause a campaign because its fare is wrong; advert visitors keep seeing the wrong fare and sending enquiries. A half-written draft is public, with a working form.",
 question="Should 'Pause' always take the page off, even when booking opens later? Should an unpublished draft ever be visible by link?",
 opts=["Pause, Archive and draft always hide the page (a published page waiting for its window still shows 'opens soon')", "Pause and Archive always hide the page; a draft may be opened by link for review, marked 'DRAFT'", "Keep today's rule, but the card says 'Still visible: booking opens <date>'"])

# BF-153  Q-FE-3 (FE-6)
add(sec='rest', key='campname', title="Campaign leads and results are filed under the page headline, not the campaign",
 src=[], xsource=[{'group': 'FE', 'where': FE + ':405'}],
 xwhere=["lib/features/marketing/campaign_screen.dart:373", "lib/features/marketing/campaign_screen.dart:470", "lib/features/marketing/marketing_lead_form.dart:193", "lib/features/flights/flight_inquiry_section.dart:687", "lib/features/admin/admin_leads.dart:685", "lib/features/admin/admin_leads.dart:235", "lib/features/admin/admin_crm_insights.dart:44", "lib/features/admin/marketing_perf.dart:122", FE + ":422"],
 xrel=["FE-6", "FE-5", "FE-11", "G02-P14", "BF-112"],
 today="Both public campaign forms stamp the lead's campaign name with the page's hero headline ('Hero title', or 'Main heading' when that is empty) (campaign_screen.dart:373-385, 470). The internal name on the card is never on the lead. The lead also carries the campaign address (marketing_lead_form.dart:193; flight_inquiry_section.dart:687), but Leads & CRM builds its 'Campaign' filter from the names (admin_leads.dart:685-689) and matches them exactly (235-236), and CRM Insights groups by the same name (admin_crm_insights.dart:44; marketing_perf.dart:122-123).",
 why="The headline is what the visitor saw, so it may have been chosen on purpose; but it is not the campaign: it changes, and two campaigns can share it.",
 risk="Renaming a running campaign's headline splits its leads into two names in the filter and in CRM Insights; a duplicated campaign, or a new one left on the Saudi headline, merges two campaigns' leads into one; nobody can go from a card to its leads with certainty.",
 question="What is a campaign's name in reports: the internal name, the page headline, or the address?",
 opts=["The internal name, with leads grouped by the address behind it", "The page headline (as today)", "The address (/promo/<address>)"])

# BF-154  Q-FE-4 (FE-10)
add(sec='rest', title="Two 'leads' and two 'conversion' figures for the same campaign",
 src=[], xsource=[{'group': 'FE', 'where': FE + ':406'}],
 xwhere=["lib/features/admin/admin_marketing.dart:317", "lib/features/marketing/campaign_screen.dart:303", "lib/data/models/marketing_page.dart:143", "lib/features/admin/admin_crm_insights.dart:44", FE + ":426"],
 xrel=["FE-10", "FE-2", "G02-P23", "G12-P31", "BF-112", "BF-79"],
 today="The campaign card shows '· N leads · X% conv' (admin_marketing.dart:317-319): 'leads' is a counter the visitor's browser adds to after a submit (campaign_screen.dart:303-311), and '% conv' is leads divided by page views (marketing_page.dart:143). CRM Insights counts the CRM lead records, grouped by headline ({BF:campname}), and its 'conversion' is won leads divided by all leads, open ones included (BF-112); it counts only the newest 250 (BF-79). No screen says which figure the business should use.",
 why="Both are useful, one measures the page and the other the sales desk, but they share the same words.",
 risk="A marketing person compares the card with CRM Insights, sees different numbers under the same words, and moves advert money on the wrong one.",
 question="Which \"leads\" and which \"conversion\" should the business use for advert decisions; show both, labelled?",
 opts=["Show both, labelled: 'enquiries per page visit' (page) and 'enquiries that became sales' (CRM)", "Use the CRM figures only; the card links to them", "Use the page counters only"])

# BF-155  Q-FE-5 (FE-4)
add(sec='rest', title="On air-ticket campaigns the question editor changes nothing on the page",
 src=[], xsource=[{'group': 'FE', 'where': FE + ':407'}],
 xwhere=["lib/features/marketing/campaign_form_spec.dart:669", "lib/features/marketing/campaign_screen.dart:411", "lib/features/marketing/campaign_screen.dart:460", "lib/data/models/marketing_page.dart:331", "lib/features/admin/admin_marketing.dart:577", FE + ":420"],
 xrel=["FE-4", "FE-3", "G12-P36"],
 today="'Air ticket' has a built-in question list (campaign_form_spec.dart:669), so the campaign editor shows editable questions and, once they are changed, 'EDITED FOR THIS CAMPAIGN'. But the public page always mounts the fixed flight enquiry form for air-ticket campaigns and never reads the campaign's questions (campaign_screen.dart:411-414; the questions are read only on the other branch, 460). Air ticket is the default campaign type (marketing_page.dart:331) and the type of the live Saudi page (admin_marketing.dart:577).",
 why="The flight form may be fixed on purpose, because it feeds the ticketing desk's own fields; but the editor was never told.",
 risk="A staff member rewords or removes a question on the Saudi page, sees 'EDITED FOR THIS CAMPAIGN' and believes the page asks it; customers still see the old questions.",
 question="Should air-ticket campaigns be able to change their form questions, or should the editor say the air-ticket form is fixed?",
 opts=["They can change them like other campaigns (the flight form would have to read them: separate approval)", "The editor says the air-ticket form is fixed and does not offer to edit it"])

# BF-156  Q-FE-6 (E9 / FE-9)
add(sec='rest', title="With 'Notify the team' off and no supplier routing, nobody hears of a campaign lead",
 src=[], xsource=[{'group': 'FE', 'where': FE + ':408'}],
 xwhere=["lib/features/admin/campaign_routing_panel.dart:191", "functions/request-fanout.js:1312", "functions/request-fanout.js:1786", "functions/request-fanout.js:2021", FE + ":425"],
 xrel=["FE-9", "E9", "FE-12"],
 today="The routing panel's switch 'Notify the team when a lead arrives' says only 'A campaign nobody is watching is how a paid click goes unanswered until the next morning.' (campaign_routing_panel.dart:191-199). When it is off, the server raises no 'New lead — <campaign>' notice (request-fanout.js:1312). Staff then hear of the lead only through the general 'New <service> request' notice (2021-2042), which is raised only on the path where suppliers were contacted; with 'No vendor routing' the request returns before it (1786), so nobody is told. The lead still lands in Leads & CRM and in the Central Leads sheet.",
 why="'Off' may be meant for campaigns whose leads are worked from the sheet; but the switch does not say that off can mean silence.",
 risk="A paid campaign's enquiries sit unseen until someone happens to open Leads & CRM.",
 question="With 'Notify the team' off, should anyone be told of a campaign lead?",
 opts=["Yes: the campaign's department is always told; the switch only stops the named people's alerts (server change: separate approval)", "No: off means nobody, and the switch says so"])

# BF-157  Q-FE-7 (FE-5)
add(sec='rest', title="A new campaign starts on the Saudi promo's headline, fares and group rewards",
 src=[], xsource=[{'group': 'FE', 'where': FE + ':409'}],
 xwhere=["lib/features/admin/admin_marketing.dart:684", "lib/features/admin/admin_marketing.dart:695", "lib/data/models/marketing_page.dart:935", "lib/data/models/marketing_page.dart:945", "lib/data/models/marketing_page.dart:955", FE + ":421"],
 xrel=["FE-5", "FE-6", "G12-P1", "BF-75"],
 today="'New campaign' fills the 'Page content' lines from the Saudi promo's seed (admin_marketing.dart:684-691) and the 'Campaign content' block from the Saudi campaign seed (695-700): hero title 'Saudi Airlines Promo 2026' (marketing_page.dart:935), fares '115,000' and '140,000' (945-946), and the group rewards '1 Umrah visa free' for 20 tickets and '2 Umrah visas free' for 30 (955-958). A hotel or Umrah campaign must find and clear each of these among about sixty fields.",
 why="Starting from a full example shows staff what each field does; but it is always the same campaign, whatever is being sold.",
 risk="A field left unchanged goes out on the new page with the Saudi wording, fare or free-visa promise; a missed hero title files the new campaign's leads under the Saudi campaign ({BF:campname}).",
 question="Should a new campaign start blank, or from a chosen template?",
 opts=["From a campaign the staff member chooses, or blank", "Always blank", "No change (always the Saudi example)"])

# BF-158  Q-FE-8 (FE-12)
add(sec='rest', title="A campaign enquiry held on the Procurement Desk notifies nobody",
 src=[], xsource=[{'group': 'FE', 'where': FE + ':410'}],
 xwhere=["functions/request-fanout.js:1622", "functions/request-fanout.js:1540", "functions/request-fanout.js:1515", FE + ":428"],
 xrel=["FE-12", "FE-9", "E9"],
 today="Before any supplier is chosen, the server holds a request on the Procurement Desk when the pipeline is switched off, the service is switched off, automatic sending is off ('awaiting manual send') or a question the service requires is empty (request-fanout.js:1622-1636). A held request is recorded as not done (1540-1543), and the campaign's 'New lead' notice is raised only for a done record (1515-1517). So nobody is told, even with 'Notify the team' on, until someone releases the request from the desk. The lead's department and owner are still set.",
 why="Holding protects suppliers from unfinished requests; it was probably not meant to silence the sales side as well.",
 risk="A customer from a paid advert waits while the request sits held; nobody in the campaign's team knows it exists.",
 question="When a campaign enquiry is held on the Procurement Desk, should the campaign's people still be told at once?",
 opts=["Yes: tell them on arrival, whatever happens with suppliers (server change: separate approval)", "No: they are told only when the desk releases it (as today)"])

# BF-159  Q-FE-9 (FE-14)
add(sec='perm', title="'Duplicate' drops the campaign's own questions, and can drop its routing without a word",
 src=[], xsource=[{'group': 'FE', 'where': FE + ':411'}],
 xwhere=["lib/features/admin/admin_marketing.dart:506", "lib/features/admin/admin_marketing.dart:513", "lib/features/admin/admin_marketing.dart:515", "lib/features/admin/admin_marketing.dart:550", FE + ":430"],
 xrel=["FE-14", "FE-6", "G12-P18"],
 today="'Duplicate as a new campaign' copies the draft (or the live content), the campaign block and the routing, but builds the new page without the edited questions (admin_marketing.dart:515-537), so the copy asks the standard questions for its service. If reading the original's routing fails, the error is swallowed (506) and the copy is saved with unconfigured routing (513-514); the message 'Duplicated as <address> (draft) — edit and publish when ready.' (550-551) shows all the same.",
 why="Starting a copy from the standard questions may be meant as a clean start; losing the routing silently is not explained anywhere.",
 risk="A marketing person copies a campaign whose questions were tuned for an offer, publishes the copy and collects the wrong answers; or the copy has no routing and its enquiries go to no supplier.",
 question="Should 'Duplicate' copy the original's own questions, or should every copy start from the standard questions?",
 opts=["Copy the original's questions, and refuse or warn when the routing cannot be read", "Start from the standard questions, and the message says so"])

# ---- Added later: FB (procurement), 3 December ----
FB = "docs/admin-redesign/audit/FB-flow-procurement.md"

# BF-160  FB step 1b
add(sec='rest', title="Enquiries and bookings from the forms on mavensflytravel.com never appear on the Procurement Desk",
 src=[], xsource=[{'group': 'FB', 'where': FB + ':42'}],
 xwhere=["functions/request-fanout.js:82", "server/triggers.js:274", "lib/features/admin/admin_hotel_desk.dart:62", "lib/features/admin/admin_providers.dart:213", "lib/features/marketing/marketing_lead_form.dart:134", "lib/features/marketing/campaign_submission.dart:58", "mavensflyhtml/assets/js/mf-enquiry.js:76", "mavensflyhtml/assets/js/mf-plan.js:102", "mavensflyhtml/assets/js/mf-attribution.js:156", "mavensflyhtml/assets/js/mf-booking.js:154", "mavensflyhtml/assets/js/mf-visa.js:128", FB + ":42"],
 xrel=["FB step 1b", "BF-123", "A05-91"],
 today="The live website, mavensflytravel.com, is a separate static site (BF-123). Its enquiry and trip-plan forms save to 'inquiries' (mavensflyhtml assets/js/mf-enquiry.js:76, mf-plan.js:102); the site also has code that would save a record there when a visitor taps a WhatsApp button (mf-attribution.js:156), but no page calls it and its package and visa booking forms save to 'bookings' (mf-booking.js:154, mf-visa.js:128); none of its forms writes a procurement request. The server sends both kinds to suppliers, as it does procurement requests (functions/request-fanout.js:82; server/triggers.js:274), and Leads & CRM lists both (admin_providers.dart:213-235), but the Procurement Desk lists only procurement requests (admin_hotel_desk.dart:62-67). So a lead from these forms reaches suppliers and Leads & CRM, but never the desk where quotes are compared, approved and sent to the customer. Requests from campaign pages do reach the desk: the campaign form saves a procurement request (marketing_lead_form.dart:134; campaign_submission.dart:58-60), and campaign pages open today on the console's own address and the old storefront addresses, not on mavensflytravel.com (BF-123; A05-91 in the public-site audit). Where suppliers' replies to a website lead end up was not followed.",
 why="Website leads may be meant to be worked from Leads & CRM, with suppliers contacted only for information; or the desk was built for the old storefront, whose forms write procurement requests (FB step 1b; hotel_request.dart:147, service_request.dart:116), and the new site's forms were never connected to it.",
 risk="A supplier may quote for a website customer, and because the lead is not on the desk, nobody there compares or approves that quote; the customer waits, or staff ask the same suppliers again by hand.",
 question="Should enquiries and bookings from the forms on mavensflytravel.com appear on the Procurement Desk, like requests typed in the console?",
 opts=["Yes: they become desk requests (server change: separate approval)", "No: they are worked from Leads & CRM only, and the server stops sending them to suppliers (server change: separate approval)", "No change for now; the desk says plainly that requests from the website's forms are not listed there"])
