# What has already been done about findings (set by the Chief Auditor)

Use these exact phrases in `fix_status` for a master finding when its fix is one of the following. Anything not listed is `Not started`.

## Batch 1 — invisible fixes. Branch `claude/homepage-travel-redesign-lceb3b` of the site repository. Tested. Not live.
`fix_status`: "Fixed and tested on the fix branch (batch 1); goes live when the owner says so"
- No security headers on the public site (public site only; the staff console's headers are NOT fixed).
- Old-address redirects pass through http:// first.
- The server config file /nginx.conf can be downloaded.
- Share-preview tags print `&amp;amp;` on 64 pages.
- The logo address in structured data returns 404.
- Banner image marked "lazy" on 167 pages; below-the-fold images loaded eagerly.
- Fonts loaded from Google's servers through a render-blocking stylesheet.
- The "noindex" rule on 23 form pages was lost (application forms, booking forms, sign-in).
- Three lost redirects (/mavensfly-umrah-packages, /28-days-umrah-packages, /ramadan-umrah-package). The two promo addresses still need a destination from the owner.
- sitemap.xml dates older than the pages; /reviews listed while empty.
- IndexNow key file missing (the file is restored; sending the notification on publish is not automated).

## Batch 2 — visible bug fixes. Branch `claude/visible-bug-fixes-lceb3b`. Tested. Not live. In the approval pack as A1 to A4.
`fix_status`: "Fixed and tested on the visible-fix branch (approval pack A1/A2/A3/A4); awaiting the owner's approval"
- A1: Umrah visa page form shows a reference and saves nothing (the page now sends visitors to the application form that saves).
- A2: Visa cards and guide rows listed twice.
- A3: "Live URL" note on 166 pages; breadcrumb is plain text.
- A4: "(live SEO copy)" on 14 visa pages; "nothing is saved in this preview" on the trip planner; "Preview copy - not a live booking" in the booking PDF.
  (NOT fixed: "placeholder wording" on the four policy pages; the dead sign-in page; the two different fee figures on 14 visa pages.)

## Batch 3 — functional repairs. Three further commits on the same branch as batch 2 (`claude/visible-bug-fixes-lceb3b`). Tested. Not live.
- A5 in the approval pack: the script removes "Book now" from the three Umrah package cards on /umrah-packages (A06-06).
  `fix_status`: "Fixed and tested on the visible-fix branch (approval pack A5); awaiting the owner's approval"
- The 228 "Copy" buttons beside the bank details on the 19 visa application pages do nothing (AQC-03).
  `fix_status`: "Fixed and tested on the visible-fix branch (button repairs); goes live when the owner says so"
- Choosing a tour in the booking form's Package list points the address bar at a page that does not exist (AQC-04).
  `fix_status`: "Partly fixed on the visible-fix branch (button repairs): the address no longer points at a missing page; whether tours can be booked online is the owner's decision"
  (NOT fixed: the seven tours are still offered in that list; no /book/<tour> pages exist.)

## Form change. One further commit on the same branch (`claude/visible-bug-fixes-lceb3b`). Tested. Not live. In the approval pack as A6.
- Booking and visa forms say 'received' and show a reference before anything is saved; a stalled or failed save is not reported (A05-02 and the issues merged with it).
  `fix_status`: "Fixed and tested on the visible-fix branch (approval pack A6); awaiting the owner's approval"
- Files of the wrong kind get a green tick, then are dropped or saved empty when the booking is sent (AQC-01).
  `fix_status`: "Partly fixed on the visible-fix branch (approval pack A6): after a save the customer is told which documents were not attached, and a wrong kind of receipt is refused with the reason; a wrong kind of file still gets a tick when it is chosen"
  (NOT fixed: the 600 KB limit; PDFs the staff console cannot open; checking the file kind at the moment it is chosen.)

## Three more small repairs. Three further commits on the same branch (`claude/visible-bug-fixes-lceb3b`). Tested. Not live.
`fix_status`: "Fixed and tested on the visible-fix branch (small repairs); goes live when the owner says so"
- 15 destination guides link '<Country> visa for Pakistanis' to the general Visas page (A08-91).
- Six old-site addresses return 'Page not found' with no redirect (A13-14, A12-92). The destination of /donate-and-apply-umrah-for-free is a default the owner should confirm.
- Hotel, flight, group-ticket and transport forms reject a number typed as +92... and every overseas number (A03-16).

## Design proposals — working prototype, in the approval pack as B1 to B5. Not on any branch that deploys.
`fix_status`: "Design proposal B1/B2/B3/B4/B5 in the approval pack; awaiting the owner's approval"
- B1: Home page first screen (no price or button in the first screen on a 360 px phone; main button dark on dark; long paragraph over a photograph).
- B2: Menus and footer reach only 7 pages; 88 of 167 pages unreachable from the home page; policies linked from nowhere.
- B3: Proof strip and package cards (what is included, price wording, solid button).
- B4: Home page tours table cut off on phones.
- B5: Visa hub cards only open WhatsApp and do not link to the country pages.
