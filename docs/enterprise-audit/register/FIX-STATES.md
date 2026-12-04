# What has already been done about findings (set by the Chief Auditor)

Use these exact phrases in `fix_status` for a master finding when its fix is one of the following. Anything not listed is `Not started`.

The batch headers below describe the state on 2 December ("Tested. Not live."). Every batch went live on 3 December; the
phrases used since then are in the two sections at the end.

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


## 3 December 2026: the owner's decisions, and the phrases used from now on

The owner approved the invisible fixes, A1 to A6 and B1 (Option A) to B5. The phrases above that end in
"awaiting the owner's approval" are replaced as follows; the count of fixed findings still relies on
the word "Fixed" at the start and the count of findings waiting on the owner on the words "goes live when".

- Release 1 (invisible fixes): "Fixed and tested; approved by the owner on 3 December (release 1, invisible fixes); goes live when the owner gives the go-ahead to change the live branch"
- Release 1 (A1 to A6): "Fixed and tested; approved by the owner on 3 December (release 1, approval pack A<n>); goes live when the owner gives the go-ahead to change the live branch"
- Release 2 (B1 to B5): "Fixed: approved by the owner on 3 December and built on every page (release 2, approval pack B<n>); tested; goes live when the owner gives the go-ahead to change the live branch"
- Also fixed by release 2: the footer text touching the screen edge (M-085); partly, the phone menu on a sideways phone (M-129).
- Unanswered, unchanged: the small repairs and the button repairs ("…goes live when the owner says so").
- New on 3 December: M-182 (email field; "Fixed and tested on branch claude/fix-email-lceb3b; goes live when the owner says so"), M-183 (trip planner; Not started), M-184 to M-187 (issues added by the re-checkers; Not started).

When a release is live, replace "goes live when the owner gives the go-ahead to change the live branch" with "live since <date>".

## 4 December 2026: design round 2 live (release 4)

The owner approved all eight round-2 proposals, the four small follow-ups and the phone hint on 3 December and gave the go-live on
4 December ("GO LIVE AND COMPLETE EVERYTHING AS I MENTIONED"). Release 4 (merge `496c0a0`) has been live since 12:29 UTC. The findings
that round 2 answers now read (corrected after the independent check of the records; each state names what is still open):

- Fixed, live since 4 December (release 4): M-078 (booking form wider than the phone, A03-13; measured in Chromium, not on a real phone),
  M-131 (buttons and fields in the phone's own font, A16-10) and M-183 (the trip planner said "Plan received" before saving, AQC-96).
- Partly fixed, live since 4 December (release 4): M-023 (photographs, A06-01: AVIF for 10 of 12 photographs and a phone-size Kaaba
  banner; still one size each, and the old JPEG banner on 34 pages: 32 where a script sets the picture, and /hotels and /transport, whose photographs have no lighter file), M-074 (logo files, A06-04: lossless WebP,
  71 KB instead of 129 KB, but the same pixel size), M-079 (15 px fields, A16-04: 16 px up to 900 px wide except the visa forms'
  duration list; not tried on an iPhone), M-080 (finger areas, A16-06: 44 px on the main link types, by C6 and C2; not measured again) and M-009
  (error messages, A03-09: only the two early lines on the visa forms, "larger than 600 KB" and the bank-receipt line).
