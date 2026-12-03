# Staff console audit: the consolidated report

Phase 0 of the staff console redesign (admin.mavensflytravel.com). Written 3 December 2026. **Nothing in the console has been changed.** This report is read first; the files in [`audit/`](audit/) stay as the evidence, and every problem number here (for example G03-P1, problem 1 of screen group G03) is written out in full in [PROBLEMS.md](audit/PROBLEMS.md) and in its group report.

**Contents.** 1 The audit on one page · 2 What you need to decide first · 3 Today's build, verified · 4 The console section by section · 5 The work flows end to end · 6 Problems that repeat across the console · 7 The design system today · 8 Ideas worth taking from Linear, Stripe, Notion and HubSpot · 9 Guardrails for the redesign · 10 Appendices · 11 How this report was checked

---

## 1. The audit on one page

**What the console is.** Where sales, operations and accounts staff work all day: 37 sidebar sections, from quotations and leads to supplier requests, vouchers, invoices and the books.

**How it was checked.** Every screen and dialog was read in the code, in 14 groups, each by one auditor and then re-checked against the code by a second. Nine studies covered the design system (two studies), five work flows (sales; procurement; accounts and admin; the website catalogue and content; campaign pages), the safety checks and the best admin products; a final check found no screen missing. Today's console was built and tested.

**The numbers.** 369 screens and parts of screens, 147 of them dialogs. 855 problems: **48 blockers**, 431 major, 376 minor. The two flow studies added last, on the website catalogue (FD) and campaign pages (FE), found 29 more problems that have no screen problem number yet (FD F1 to FD F15, FE-1 to FE-14), 4 of them blockers. 160 questions only you can answer (BF-01 to BF-160). 172 things that must be kept.

**Works well already.** The quotation builder's guidance (a step list that shows what is still missing, autosave with restore, and plain messages when a save or PDF fails); the supplier approval box (price, cost, margin); Booking CRM tiles that match their lists; lists with a loading skeleton and "Try again".

**The ten most important problems.**
1. Correcting a saved quotation and saving gives it a second number (G03-P1).
2. Amounts typed with a comma, like 85,000, are saved as 0: invoices, booking prices, website rates (G11-P61, G08-P4, G13-P2).
3. When anyone outside Accounts approves a supplier quote, the approval stops halfway: no supplier bill is written, and the message wrongly says nothing was changed. By then the price is already on the customer's tracker, and the customer is then emailed and, as for any approval, sent a WhatsApp, which by default waits 15 minutes and is dropped if the customer opens the email first (G06-P1, G06-P2; read from the code and the rules in the repository, to be confirmed once with a real account).
4. "Margins & currency" can save the house margin and every service margin on that form as 0 without a word; any service with no 'Margin %' in the vendor pipeline settings is then quoted at the supplier's cost (G05-P60, G05-P4).
5. A booking never moves on from 'Confirmed': nothing on screen sets Processing, Travelling, Completed or On hold, and only 'Cancel booking' changes the status (G08-P1).
6. "Raise invoice" never links the invoice to its booking (G08-P2).
7. The quotation and booking lists cannot scroll past the first screen (G04-P1, G04-P2).
8. By the code and the database rules, new staff cannot get in and are told it is a connection problem (G01-P1; to be confirmed once with a newly created account).
9. Duplicate always overwrites the one unfinished draft, and so does a new quotation unless 'Restore draft' is pressed first; nothing warns (G03-P3, G04-P5).
10. Many saves fail with no message at all (G08-P5, G12-P2, G14-P2).

**Four more, found by the studies that followed whole tasks from start to finish, and their second reviews (sections 5.1, 5.2, 5.5 and 5.6 of the full audit).**
- Nothing staff save in Packages & Services, Group Tickets, Services & Rates, Visas or Website Content reaches the live website, mavensflytravel.com, while those screens say "Saved — live now." and "customers see changes instantly". The edits reach only the old storefront that still answers at mavensfly.web.app and on the console's own address (FD F1; your decision BF-123).
- On a live campaign page, "Save draft" puts the fares, booking window, headline, terms, FAQ and form questions on the public page at once, under a message that says it was saved as a draft (FE-1; your decision BF-151).
- Enquiries and bookings from the live website never appear on the Procurement Desk. The server sends them to suppliers, but the desk lists only requests typed in the console or sent from the old storefront and campaign pages, so none of the desk's compare, approve and quote steps applies to them (FB step 1b; your decision BF-160, which follows from BF-123).
- "Mark paid › receipt" on an invoice fails for a sales agent outside Accounts: by the rules in the repository only Accounts may post to the books, so the agent who made the sale cannot record the payment (FA F31; BF-22; read from the code and the rules in the repository, to be confirmed once with a real account).

---

## 2. What you need to decide before redesign work starts

While reading the code the auditors marked 283 places where the console does something that **might be a mistake, or might be how you want the business to run**. The redesign rule is to ask, not to fix silently. Merged, they are 144 questions (BF-01 to BF-144); with 16 added later, there are **160 questions** in [BF-business-flags.md](audit/BF-business-flags.md): money and numbering 53; permissions and data loss 31; statuses 17; everything else 59. BF-145 to BF-159 come from the two flow studies FD (website catalogue and content) and FE (campaign pages), and BF-160 from the procurement flow study FB, all added on 3 December; FD also widened BF-123. Each one there says what happens today, why it looks odd, what goes wrong if it is a mistake, and the choices.

**How to answer.** Reply with the number and your choice, for example "BF-01: keep the same number", or "discuss". The rule in each of these areas stays as it is until you answer; meanwhile the redesigned screens only describe it honestly. The one change before you answer, a money box that stops a save that would store a different number from the one typed, needs your yes to D3-Q6. Answers that would need a server or database change are marked in BF; they are outside this redesign, which changes screens only, and would get their own approval.

**The questions, shortest first**: the one-choice confirmations, then the two-choice, three-choice and four-choice questions; inside each group, from the shortest question to the longest. Each line gives the topic, then the question; the link opens the full entry with the choices. The order says nothing about importance; the questions about money and document numbers are BF-01 to BF-50, plus BF-146, BF-147 and BF-150.

- [**BF-137** Request intake shapes the suppliers' sheets read](audit/BF-business-flags.md#bf-137-request-intake-shapes-the-suppliers-sheets-read). Keep? _(Everything else; 1 choice)_
- [**BF-135** Stored codes and time limits that look arbitrary but are fixed](audit/BF-business-flags.md#bf-135-stored-codes-and-time-limits-that-look-arbitrary-but-are-fixed). Keep (also on the keep list)? _(Everything else; 1 choice)_
- [**BF-130** A quote cannot be approved without a currency rate](audit/BF-business-flags.md#bf-130-a-quote-cannot-be-approved-without-a-currency-rate). Keep (it is also on the keep list)? _(Everything else; 1 choice)_
- [**BF-143** Technical shortcuts with no business effect](audit/BF-business-flags.md#bf-143-technical-shortcuts-with-no-business-effect). May the redesign tidy these without asking again? _(Everything else; 1 choice)_
- [**BF-120** Campaign save checks only five fields with the server](audit/BF-business-flags.md#bf-120-campaign-save-checks-only-five-fields-with-the-server). Keep? _(Everything else; 2 choices)_
- [**BF-107** Every notification is written twice from the browser](audit/BF-business-flags.md#bf-107-every-notification-is-written-twice-from-the-browser). Accept as is? _(Everything else; 2 choices)_
- [**BF-108** Shell behaviours that look odd but are intended](audit/BF-business-flags.md#bf-108-shell-behaviours-that-look-odd-but-are-intended). Keep all four? _(Everything else; 2 choices)_
- [**BF-60** A System Admin reads every department's notifications](audit/BF-business-flags.md#bf-60-a-system-admin-reads-every-departments-notifications). Is that intended? _(Permissions and data loss; 2 choices)_
- [**BF-28** Imported bookings post the sale net of tax; old bookings post everything as revenue](audit/BF-business-flags.md#bf-28-imported-bookings-post-the-sale-net-of-tax-old-bookings-post-everything-as-revenue). Keep this rule as it is? _(Money and numbering; 2 choices)_
- [**BF-102** WhatsApp and email messages never include the price](audit/BF-business-flags.md#bf-102-whatsapp-and-email-messages-never-include-the-price). Keep messages price-free? _(Everything else; 2 choices)_
- [**BF-67** Staff screen rules that look odd but are intended](audit/BF-business-flags.md#bf-67-staff-screen-rules-that-look-odd-but-are-intended). Keep all four as they are? _(Permissions and data loss; 2 choices)_
- [**BF-40** Expenses are always paid from cash or bank; an unpaid bill cannot be booked as an expense](audit/BF-business-flags.md#bf-40-expenses-are-always-paid-from-cash-or-bank-an-unpaid-bill-cannot-be-booked-as-an-expense). Keep expenses as paid-only? _(Money and numbering; 2 choices)_
- [**BF-127** Google Sheets screen also syncs from the browser every 5 minutes](audit/BF-business-flags.md#bf-127-google-sheets-screen-also-syncs-from-the-browser-every-5-minutes). Keep the browser safety net? _(Everything else; 2 choices)_
- [**BF-34** Home-screen money tiles leave out disabled customers and unapproved vouchers](audit/BF-business-flags.md#bf-34-home-screen-money-tiles-leave-out-disabled-customers-and-unapproved-vouchers). Keep both rules as they are? _(Money and numbering; 2 choices)_
- [**BF-33** A booking cannot be saved with a selling price of zero](audit/BF-business-flags.md#bf-33-a-booking-cannot-be-saved-with-a-selling-price-of-zero). Keep 'no zero-price bookings'? _(Money and numbering; 2 choices)_
- [**BF-47** The package list shows every price as PKR even when the package is in another currency](audit/BF-business-flags.md#bf-47-the-package-list-shows-every-price-as-pkr-even-when-the-package-is-in-another-currency). Are all package prices in PKR? _(Money and numbering; 2 choices)_
- [**BF-92** Supplier WhatsApp template states: switched off blocks sends, deleted falls back](audit/BF-business-flags.md#bf-92-supplier-whatsapp-template-states-switched-off-blocks-sends-deleted-falls-back). Keep 'switched off = no messages'? _(Statuses; 2 choices)_
- [**BF-126** The AI model is a free text box](audit/BF-business-flags.md#bf-126-the-ai-model-is-a-free-text-box). Offer a fixed list of allowed models? _(Everything else; 2 choices)_
- [**BF-112** CRM Insights counting rules](audit/BF-business-flags.md#bf-112-crm-insights-counting-rules). Keep these rules, explained on screen? _(Everything else; 2 choices)_
- [**BF-62** The two owner accounts are written into the code](audit/BF-business-flags.md#bf-62-the-two-owner-accounts-are-written-into-the-code). Keep the owner accounts fixed in code? _(Permissions and data loss; 2 choices)_
- [**BF-66** Any editor can mark a supplier's WhatsApp as verified without a code](audit/BF-business-flags.md#bf-66-any-editor-can-mark-a-suppliers-whatsapp-as-verified-without-a-code). Keep 'Mark verified' as a manual tick? _(Permissions and data loss; 2 choices)_
- [**BF-118** Lead department choices differ between screens](audit/BF-business-flags.md#bf-118-lead-department-choices-differ-between-screens). Remove HR from the lead detail list too? _(Everything else; 2 choices)_
- [**BF-113** Hajj bookings are called 'Umrah package' and miss the per-service reports](audit/BF-business-flags.md#bf-113-hajj-bookings-are-called-umrah-package-and-miss-the-per-service-reports). Should Hajj have its own name and report? _(Everything else; 2 choices)_
- [**BF-38** Vouchers cannot be edited; a mistake is voided and entered again](audit/BF-business-flags.md#bf-38-vouchers-cannot-be-edited-a-mistake-is-voided-and-entered-again). Keep vouchers permanent (void and re-enter)? _(Money and numbering; 2 choices)_
- [**BF-42** Bank reconciliation lists only approved entries](audit/BF-business-flags.md#bf-42-bank-reconciliation-lists-only-approved-entries). Keep reconciliation to approved entries only? _(Money and numbering; 2 choices)_
- [**BF-43** Custom charges are saved but never charged](audit/BF-business-flags.md#bf-43-custom-charges-are-saved-but-never-charged). Should custom charges be applied to invoices? _(Money and numbering; 2 choices)_
- [**BF-45** Customer statements open showing visa transactions only](audit/BF-business-flags.md#bf-45-customer-statements-open-showing-visa-transactions-only). Should statements open showing all departments? _(Money and numbering; 2 choices)_
- [**BF-103** Rates cannot be edited in the console; sample rates appear if the live read is off](audit/BF-business-flags.md#bf-103-rates-cannot-be-edited-in-the-console-sample-rates-appear-if-the-live-read-is-off). Keep rate editing in the Google Sheets workbook? _(Everything else; 2 choices)_
- [**BF-69** Several fields typed in the quotation builder are never saved](audit/BF-business-flags.md#bf-69-several-fields-typed-in-the-quotation-builder-are-never-saved). For remarks, document title and B2B agent details: _(Permissions and data loss; 2 choices)_
- [**BF-124** Two currency tables with different numbers](audit/BF-business-flags.md#bf-124-two-currency-tables-with-different-numbers). Keep two tables, each labelled with what it is for? _(Everything else; 2 choices)_
- [**BF-134** Supplier priority: the console and the server sort in opposite directions](audit/BF-business-flags.md#bf-134-supplier-priority-the-console-and-the-server-sort-in-opposite-directions). Should a higher priority number mean 'asked first'? _(Everything else; 2 choices)_
- [**BF-97** The Procurement Desk's customer quotation PDF is a different document from the Quotations module's](audit/BF-business-flags.md#bf-97-the-procurement-desks-customer-quotation-pdf-is-a-different-document-from-the-quotations-modules). Keep the desk's quotation PDF as a separate design? _(Everything else; 2 choices)_
- [**BF-07** Quotation validity is always '3 days from the save date'](audit/BF-business-flags.md#bf-07-quotation-validity-is-always-3-days-from-the-save-date). Is a fixed 3-day validity right for every quotation? _(Money and numbering; 2 choices)_
- [**BF-129** One-click 'Send to vendors now' skips the preview](audit/BF-business-flags.md#bf-129-one-click-send-to-vendors-now-skips-the-preview). Should this icon ask 'Send to suppliers now?' first? _(Everything else; 2 choices)_
- [**BF-90** Group ticket status follows the seats left](audit/BF-business-flags.md#bf-90-group-ticket-status-follows-the-seats-left). Keep the rule and explain it next to the status box? _(Statuses; 2 choices)_
- [**BF-98** 'Remarks' print on the Simple PDF but not on the Premium PDF](audit/BF-business-flags.md#bf-98-remarks-print-on-the-simple-pdf-but-not-on-the-premium-pdf). Is 'Remarks' meant for the customer or for the desk? _(Everything else; 2 choices)_
- [**BF-74** 'Sync website content' re-creates sample group tickets](audit/BF-business-flags.md#bf-74-sync-website-content-re-creates-sample-group-tickets). Should the seed skip group tickets after first setup? _(Permissions and data loss; 2 choices)_
- [**BF-133** The supplier form says 'no service ticked = hears about every request'; the server sends such a supplier nothing](audit/BF-business-flags.md#bf-133-the-supplier-form-says-no-service-ticked--hears-about-every-request-the-server-sends-such-a-supplier-nothing). What should a supplier with no service ticked receive? _(Everything else; 2 choices)_
- [**BF-20** A supplier deal of exactly 0% cannot be set, and a typo removes the deal](audit/BF-business-flags.md#bf-20-a-supplier-deal-of-exactly-0-cannot-be-set-and-a-typo-removes-the-deal). Do you ever need a supplier deal of exactly 0% margin? _(Money and numbering; 2 choices)_
- [**BF-44** Tax % and Discount % can be changed in two places](audit/BF-business-flags.md#bf-44-tax--and-discount--can-be-changed-in-two-places). Which screen should keep the tax and discount setting? _(Money and numbering; 2 choices)_
- [**BF-94** Delivery health shows red for suppliers that are merely not set up](audit/BF-business-flags.md#bf-94-delivery-health-shows-red-for-suppliers-that-are-merely-not-set-up). Should 'not set up' be shown separately from 'failed'? _(Statuses; 2 choices)_
- [**BF-125** Push notifications are on by default though there is no app](audit/BF-business-flags.md#bf-125-push-notifications-are-on-by-default-though-there-is-no-app). Show push as 'not available yet' until the app is live? _(Everything else; 2 choices)_
- [**BF-46** Imported bookings use only the first matching cost line](audit/BF-business-flags.md#bf-46-imported-bookings-use-only-the-first-matching-cost-line). Should all of a package's cost lines be used on import? _(Money and numbering; 2 choices)_
- [**BF-61** The daily work report shows entries with no department to every department](audit/BF-business-flags.md#bf-61-the-daily-work-report-shows-entries-with-no-department-to-every-department). Should entries with no department be shown to everyone? _(Permissions and data loss; 2 choices)_
- [**BF-96** Reopening a quotation forgets that it was in Urdu](audit/BF-business-flags.md#bf-96-reopening-a-quotation-forgets-that-it-was-in-urdu). Should a quotation remember its language when reopened? _(Everything else; 2 choices)_
- [**BF-30** Cancelled service legs still count in cost and still show on the calendar](audit/BF-business-flags.md#bf-30-cancelled-service-legs-still-count-in-cost-and-still-show-on-the-calendar). For a cancelled service leg, should its cost still count? _(Money and numbering; 2 choices)_
- [**BF-53** Some sections are given by department, not by permission ticks](audit/BF-business-flags.md#bf-53-some-sections-are-given-by-department-not-by-permission-ticks). Should these department-only sections stay department-only? _(Permissions and data loss; 2 choices)_
- [**BF-142** Supplier counters drift](audit/BF-business-flags.md#bf-142-supplier-counters-drift). Should the counts be protected from re-syncs and form saves? _(Everything else; 2 choices)_
- [**BF-72** A deleted supplier can come back from the old supplier list](audit/BF-business-flags.md#bf-72-a-deleted-supplier-can-come-back-from-the-old-supplier-list). Should deleting a supplier also remove it from the old list? _(Permissions and data loss; 2 choices)_
- [**BF-87** A cancelled booking still gets a numbered voucher stamped CANCELLED](audit/BF-business-flags.md#bf-87-a-cancelled-booking-still-gets-a-numbered-voucher-stamped-cancelled). Keep cancelled vouchers (and change the sentence on screen)? _(Statuses; 2 choices)_
- [**BF-109** 'My notifications' offers fewer choices than the owner's matrix, and misreports the owner's WhatsApp](audit/BF-business-flags.md#bf-109-my-notifications-offers-fewer-choices-than-the-owners-matrix-and-misreports-the-owners-whatsapp). Should staff also be able to switch Email off for themselves? _(Everything else; 2 choices)_
- [**BF-117** Booking documents are limited to 600 KB each](audit/BF-business-flags.md#bf-117-booking-documents-are-limited-to-600-kb-each). Keep the 600 KB limit (and tell staff how to shrink a photo)? _(Everything else; 2 choices)_
- [**BF-70** Two staff editing one booking overwrite each other](audit/BF-business-flags.md#bf-70-two-staff-editing-one-booking-overwrite-each-other). Is it acceptable that the last person to save a booking wins? _(Permissions and data loss; 2 choices)_
- [**BF-91** A campaign's life cycle: restore goes to draft, live edits cannot be republished](audit/BF-business-flags.md#bf-91-a-campaigns-life-cycle-restore-goes-to-draft-live-edits-cannot-be-republished). Should a live campaign get 'Publish changes' without pausing? _(Statuses; 2 choices)_
- [**BF-101** WhatsApp links assume Pakistani numbers written with a leading 0](audit/BF-business-flags.md#bf-101-whatsapp-links-assume-pakistani-numbers-written-with-a-leading-0). Should a 10-digit number starting with 3 also get 92 in front? _(Everything else; 2 choices)_
- [**BF-86** A lead is marked 'Won' only when the booking is saved with 'Save & Open'](audit/BF-business-flags.md#bf-86-a-lead-is-marked-won-only-when-the-booking-is-saved-with-save--open). Should every save from 'Convert to booking' mark the lead Won? _(Statuses; 2 choices)_
- [**BF-136** New request form accepts almost anything](audit/BF-business-flags.md#bf-136-new-request-form-accepts-almost-anything). Should a phone number (or email) be required on a desk request? _(Everything else; 2 choices)_
- [**BF-93** Service switches the console writes but does not read](audit/BF-business-flags.md#bf-93-service-switches-the-console-writes-but-does-not-read). Should the desk honour a disabled service and its display name? _(Statuses; 2 choices)_
- [**BF-100** Quotation vouchers have a number but no PDF yet](audit/BF-business-flags.md#bf-100-quotation-vouchers-have-a-number-but-no-pdf-yet). Is a printable quotation voucher needed before the redesign ships? _(Everything else; 2 choices)_
- [**BF-64** A new package goes live on the website without the 'publish' right](audit/BF-business-flags.md#bf-64-a-new-package-goes-live-on-the-website-without-the-publish-right). Should a new package start hidden unless its creator has 'publish'? _(Permissions and data loss; 2 choices)_
- [**BF-147** One package or visa tier at PKR 0 makes the homepage say 'from PKR 0'](audit/BF-business-flags.md#bf-147-one-package-or-visa-tier-at-pkr-0-makes-the-homepage-say-from-pkr-0). Should the homepage "from" price ignore packages and tiers at PKR 0? _(Money and numbering; 2 choices)_
- [**BF-121** Group ticket import guesses the trip type](audit/BF-business-flags.md#bf-121-group-ticket-import-guesses-the-trip-type). Should unclear rows be shown as errors in the import preview instead? _(Everything else; 2 choices)_
- [**BF-138** Messaging setup safety rules](audit/BF-business-flags.md#bf-138-messaging-setup-safety-rules). Keep, but let the CEO number be changed without re-entering the keys? _(Everything else; 2 choices)_
- [**BF-89** Quotation KPI cards count some quotations twice](audit/BF-business-flags.md#bf-89-quotation-kpi-cards-count-some-quotations-twice). Keep the counts, and make the tap show the same rows the card counts? _(Statuses; 2 choices)_
- [**BF-156** With 'Notify the team' off and no supplier routing, nobody hears of a campaign lead](audit/BF-business-flags.md#bf-156-with-notify-the-team-off-and-no-supplier-routing-nobody-hears-of-a-campaign-lead). With 'Notify the team' off, should anyone be told of a campaign lead? _(Everything else; 2 choices)_
- [**BF-111** Dashboard tiles whose words and counts differ](audit/BF-business-flags.md#bf-111-dashboard-tiles-whose-words-and-counts-differ). Keep these definitions and add a one-line explanation under each tile? _(Everything else; 2 choices)_
- [**BF-106** Opening the console sends follow-up reminders](audit/BF-business-flags.md#bf-106-opening-the-console-sends-follow-up-reminders). Should follow-up reminders be sent by the server on a schedule instead? _(Everything else; 2 choices)_
- [**BF-132** A re-quote request is never confirmed as sent](audit/BF-business-flags.md#bf-132-a-re-quote-request-is-never-confirmed-as-sent). Should the quote show 'message sent / failed' once the server has tried? _(Everything else; 2 choices)_
- [**BF-140** Testing a supplier template can send the wrong service's sample](audit/BF-business-flags.md#bf-140-testing-a-supplier-template-can-send-the-wrong-services-sample). Which should win when testing: the template's own service or the picker? _(Everything else; 2 choices)_
- [**BF-39** Date limits differ between vouchers, journals and reports](audit/BF-business-flags.md#bf-39-date-limits-differ-between-vouchers-journals-and-reports). Should reports allow future dates so forward-dated vouchers can be seen? _(Money and numbering; 2 choices)_
- [**BF-37** Deleting a booking file or a cost line leaves no trace and reverses nothing](audit/BF-business-flags.md#bf-37-deleting-a-booking-file-or-a-cost-line-leaves-no-trace-and-reverses-nothing). Should money records be voided (kept, struck through) instead of deleted? _(Money and numbering; 2 choices)_
- [**BF-65** The supplier sheet token is sent from the browser in a test link](audit/BF-business-flags.md#bf-65-the-supplier-sheet-token-is-sent-from-the-browser-in-a-test-link). Should 'Test connection' go through the server like the vendor form's test? _(Permissions and data loss; 2 choices)_
- [**BF-80** Quotations with missing data are hidden from the list](audit/BF-business-flags.md#bf-80-quotations-with-missing-data-are-hidden-from-the-list). Should the list show 'N records could not be shown' with a way to see them? _(Permissions and data loss; 2 choices)_
- [**BF-104** A new row briefly shows today's date after saving](audit/BF-business-flags.md#bf-104-a-new-row-briefly-shows-todays-date-after-saving). May the redesign show a blank date ('date not recorded') where it is missing? _(Everything else; 2 choices)_
- [**BF-139** Supplier reminder and pull timers accept odd values](audit/BF-business-flags.md#bf-139-supplier-reminder-and-pull-timers-accept-odd-values). May the redesign refuse out-of-range hours and correct the '15 minutes' text? _(Everything else; 2 choices)_
- [**BF-78** Invoice and journal authors are not kept](audit/BF-business-flags.md#bf-78-invoice-and-journal-authors-are-not-kept). Should the original author be kept, with 'last edited by' recorded separately? _(Permissions and data loss; 2 choices)_
- [**BF-35** Approvers' own entries are approved automatically](audit/BF-business-flags.md#bf-35-approvers-own-entries-are-approved-automatically). Should an entry need a second person's approval even when its author can approve? _(Money and numbering; 2 choices)_
- [**BF-48** Bank details saved under 'website checkout' also print on quotation PDFs and emails](audit/BF-business-flags.md#bf-48-bank-details-saved-under-website-checkout-also-print-on-quotation-pdfs-and-emails). Should the card say plainly that these bank details print on customer quotations? _(Money and numbering; 2 choices)_
- [**BF-73** 'Reset to defaults' on a visa deletes it entirely when there is no built-in version](audit/BF-business-flags.md#bf-73-reset-to-defaults-on-a-visa-deletes-it-entirely-when-there-is-no-built-in-version). For a visa with no built-in version, should the button say 'Delete visa' instead? _(Permissions and data loss; 2 choices)_
- [**BF-146** A visa price of 'TBC' is saved as PKR 0, and '32000.50' as PKR 3,200,050](audit/BF-business-flags.md#bf-146-a-visa-price-of-tbc-is-saved-as-pkr-0-and-3200050-as-pkr-3200050). Is a visa tier with no price ("TBC") allowed, and how should the website show it? _(Money and numbering; 2 choices)_
- [**BF-76** Resetting the notification matrix and then changing one event keeps the old settings](audit/BF-business-flags.md#bf-76-resetting-the-notification-matrix-and-then-changing-one-event-keeps-the-old-settings). May the redesign make 'Reset all' clear every stored override (same stored shape)? _(Permissions and data loss; 2 choices)_
- [**BF-144** Negative balances are shown in brackets](audit/BF-business-flags.md#bf-144-negative-balances-are-shown-in-brackets). Keep brackets on accounts screens, and add 'credit' / 'owed' words for sales staff? _(Everything else; 2 choices)_
- [**BF-26** Deleting a receipt removes its voucher but the invoice stays 'paid'](audit/BF-business-flags.md#bf-26-deleting-a-receipt-removes-its-voucher-but-the-invoice-stays-paid). When a receipt is deleted, should its invoice go back to 'unpaid' (or 'part paid')? _(Money and numbering; 2 choices)_
- [**BF-32** A booking's refund cannot be corrected, and 'Mark refund paid' moves no money](audit/BF-business-flags.md#bf-32-a-bookings-refund-cannot-be-corrected-and-mark-refund-paid-moves-no-money). Should staff be able to correct a booking's refund amount before it is marked paid? _(Money and numbering; 2 choices)_
- [**BF-59** Supplier cost is hidden by department in one place and by permission in another](audit/BF-business-flags.md#bf-59-supplier-cost-is-hidden-by-department-in-one-place-and-by-permission-in-another). Should both screens use the same rule (Accounts, owner, or the costing permission)? _(Permissions and data loss; 2 choices)_
- [**BF-12** After approval, failures to save the selling price and the private costing are hidden](audit/BF-business-flags.md#bf-12-after-approval-failures-to-save-the-selling-price-and-the-private-costing-are-hidden). If the selling price could not be saved after an approval, should the screen say so? _(Money and numbering; 2 choices)_
- [**BF-141** A settings save can report 'Nothing was saved' when it did save](audit/BF-business-flags.md#bf-141-a-settings-save-can-report-nothing-was-saved-when-it-did-save). May the message say 'Saved, but the activity log could not be written' in that case? _(Everything else; 2 choices)_
- [**BF-49** A duplicated quotation keeps the old rates and exchange rate](audit/BF-business-flags.md#bf-49-a-duplicated-quotation-keeps-the-old-rates-and-exchange-rate). When a quotation is duplicated, should the rates be refreshed from today's rate list? _(Money and numbering; 2 choices)_
- [**BF-04** Child and infant visa lines are priced at the adult rate from the rate list](audit/BF-business-flags.md#bf-04-child-and-infant-visa-lines-are-priced-at-the-adult-rate-from-the-rate-list). When an agent picks a visa rate for a child or infant line, which rate should fill in? _(Money and numbering; 2 choices)_
- [**BF-16** Cancelling a procurement request tells no supplier and leaves the bill in the books](audit/BF-business-flags.md#bf-16-cancelling-a-procurement-request-tells-no-supplier-and-leaves-the-bill-in-the-books). When a request is cancelled after a supplier was approved, what should the console do? _(Money and numbering; 2 choices)_
- [**BF-50** Quotation list rounds totals differently on screen and in search](audit/BF-business-flags.md#bf-50-quotation-list-rounds-totals-differently-on-screen-and-in-search). May the redesign use one rounding for display and search (no change to stored totals)? _(Money and numbering; 2 choices)_
- [**BF-115** Times and days are counted in different time zones](audit/BF-business-flags.md#bf-115-times-and-days-are-counted-in-different-time-zones). Should deadlines be stored in the time zone they were quoted in (Makkah, Pakistan, UTC)? _(Everything else; 2 choices)_
- [**BF-56** Accounts staff with no Finance Users record get full finance rights](audit/BF-business-flags.md#bf-56-accounts-staff-with-no-finance-users-record-get-full-finance-rights). Should a new Accounts member start with limited finance rights until the owner sets them? _(Permissions and data loss; 2 choices)_
- [**BF-08** Pressing 'Issue voucher' again on a quotation booking takes a new voucher number every time](audit/BF-business-flags.md#bf-08-pressing-issue-voucher-again-on-a-quotation-booking-takes-a-new-voucher-number-every-time). Should pressing 'Issue voucher' again for the same quotation booking give a new voucher number? _(Money and numbering; 2 choices)_
- [**BF-36** Opening balances and account type can be changed at any time](audit/BF-business-flags.md#bf-36-opening-balances-and-account-type-can-be-changed-at-any-time). Should opening balances and account types be locked once the books are live (owner can unlock)? _(Money and numbering; 2 choices)_
- [**BF-13** With no price comparison, the selling price is the supplier's cost with no margin](audit/BF-business-flags.md#bf-13-with-no-price-comparison-the-selling-price-is-the-suppliers-cost-with-no-margin). If no margin applies, should approval stop and ask for a selling price instead of selling at cost? _(Money and numbering; 2 choices)_
- [**BF-114** Booking reports include or leave out the wrong rows](audit/BF-business-flags.md#bf-114-booking-reports-include-or-leave-out-the-wrong-rows). May the redesign fix these report selections to match their descriptions (no change to money figures)? _(Everything else; 2 choices)_
- [**BF-158** A campaign enquiry held on the Procurement Desk notifies nobody](audit/BF-business-flags.md#bf-158-a-campaign-enquiry-held-on-the-procurement-desk-notifies-nobody). When a campaign enquiry is held on the Procurement Desk, should the campaign's people still be told at once? _(Everything else; 2 choices)_
- [**BF-159** 'Duplicate' drops the campaign's own questions, and can drop its routing without a word](audit/BF-business-flags.md#bf-159-duplicate-drops-the-campaigns-own-questions-and-can-drop-its-routing-without-a-word). Should 'Duplicate' copy the original's own questions, or should every copy start from the standard questions? _(Permissions and data loss; 2 choices)_
- [**BF-41** 'Bank Book' picks accounts by 'bank' in their name or group, so it also lists Cash in Hand](audit/BF-business-flags.md#bf-41-bank-book-picks-accounts-by-bank-in-their-name-or-group-so-it-also-lists-cash-in-hand). Should the Bank Book use a 'this is a bank account' tick instead of the words in the account's name or group? _(Money and numbering; 2 choices)_
- [**BF-24** Part payments cannot be recorded; 'Mark paid' always takes the full balance](audit/BF-business-flags.md#bf-24-part-payments-cannot-be-recorded-mark-paid-always-takes-the-full-balance). May the redesign add 'Record payment' (amount, method, account) on an invoice, using the existing receipt posting? _(Money and numbering; 2 choices)_
- [**BF-116** Small booking rules that would break if services could be removed](audit/BF-business-flags.md#bf-116-small-booking-rules-that-would-break-if-services-could-be-removed). May the redesign make service dropdowns start empty (staff must choose) so the voucher prints only what was chosen? _(Everything else; 2 choices)_
- [**BF-149** The first real review or FAQ removes every sample at once](audit/BF-business-flags.md#bf-149-the-first-real-review-or-faq-removes-every-sample-at-once). Should the first real review or FAQ replace all the samples at once, or should the samples be switched off by hand? _(Everything else; 2 choices)_
- [**BF-128** Central Leads and Booking Data: connecting a sheet switches the register back on; slow writes are reported as refused](audit/BF-business-flags.md#bf-128-central-leads-and-booking-data-connecting-a-sheet-switches-the-register-back-on-slow-writes-are-reported-as-refused). May the redesign say 'the register will be switched on' before connecting, and report a slow write as still running? _(Everything else; 2 choices)_
- [**BF-27** Cancelling a part-paid invoice always refunds everything paid](audit/BF-business-flags.md#bf-27-cancelling-a-part-paid-invoice-always-refunds-everything-paid). When an invoice is cancelled, should Accounts be able to enter how much is refunded (with the rest kept as a penalty)? _(Money and numbering; 2 choices)_
- [**BF-31** 'Raise invoice' on a booking never links the invoice, so the booking always shows the estimate](audit/BF-business-flags.md#bf-31-raise-invoice-on-a-booking-never-links-the-invoice-so-the-booking-always-shows-the-estimate). When an invoice is raised from a booking, should the booking remember the invoice number (no posting from the booking)? _(Money and numbering; 2 choices)_
- [**BF-119** Campaign supplier sheets: wrong tab fallback and a name that can differ from the page address](audit/BF-business-flags.md#bf-119-campaign-supplier-sheets-wrong-tab-fallback-and-a-name-that-can-differ-from-the-page-address). Should the console refuse to create a campaign sheet for a service with no tab, and use the cleaned address for its name? _(Everything else; 2 choices)_
- [**BF-155** On air-ticket campaigns the question editor changes nothing on the page](audit/BF-business-flags.md#bf-155-on-air-ticket-campaigns-the-question-editor-changes-nothing-on-the-page). Should air-ticket campaigns be able to change their form questions, or should the editor say the air-ticket form is fixed? _(Everything else; 2 choices)_
- [**BF-19** The Margins & currency form can delete stored rates or save zero margins](audit/BF-business-flags.md#bf-19-the-margins--currency-form-can-delete-stored-rates-or-save-zero-margins). May the redesign make this form wait for the stored values before it can be saved, and ask before deleting a currency rate? _(Money and numbering; 2 choices)_
- [**BF-77** Supplier messaging credentials: rotating, cancelling and blank boxes](audit/BF-business-flags.md#bf-77-supplier-messaging-credentials-rotating-cancelling-and-blank-boxes). May the redesign mark suppliers at the moment of rotation and guard the master sheet address like the token (no server change)? _(Permissions and data loss; 2 choices)_
- [**BF-88** Status filters and colours group things differently from what the words say](audit/BF-business-flags.md#bf-88-status-filters-and-colours-group-things-differently-from-what-the-words-say). May the redesign split 'Completed' and 'Cancelled' into two filters and give each working status its own colour (no change to stored statuses)? _(Statuses; 2 choices)_
- [**BF-22** Invoices raised by sales staff are never posted to the books, and nothing lists them](audit/BF-business-flags.md#bf-22-invoices-raised-by-sales-staff-are-never-posted-to-the-books-and-nothing-lists-them). May the redesign add a 'Not yet in the books' list and a 'Post to ledger' button for Accounts that runs the existing posting (no new calculation)? _(Money and numbering; 2 choices)_
- [**BF-09** Booking, invoice and request numbers are made in the browser and can clash or skip](audit/BF-business-flags.md#bf-09-booking-invoice-and-request-numbers-are-made-in-the-browser-and-can-clash-or-skip). Is the small risk of two bookings or invoices clashing acceptable, or should a developer add a check that refuses a number already in use (format unchanged)? _(Money and numbering; 2 choices)_
- [**BF-52** Re-creating a staff login that already exists shows a password that does not work](audit/BF-business-flags.md#bf-52-re-creating-a-staff-login-that-already-exists-shows-a-password-that-does-not-work). When the email already has a login, should the 'User created' box say 'This person already has a password; send them a reset link' instead of showing a new password? _(Permissions and data loss; 2 choices)_
- [**BF-110** 'Follow-ups due' means 'overdue or due within 24 hours'](audit/BF-business-flags.md#bf-110-follow-ups-due-means-overdue-or-due-within-24-hours). What should 'Follow-ups due' count? _(Everything else; 3 choices)_
- [**BF-29** Four different profit figures, none labelled as the one in the books](audit/BF-business-flags.md#bf-29-four-different-profit-figures-none-labelled-as-the-one-in-the-books). Which profit figure is the official one? _(Money and numbering; 3 choices)_
- [**BF-105** Records with no department are treated as Umrah](audit/BF-business-flags.md#bf-105-records-with-no-department-are-treated-as-umrah). Where should records with no department go? _(Everything else; 3 choices)_
- [**BF-55** Many permission ticks change nothing](audit/BF-business-flags.md#bf-55-many-permission-ticks-change-nothing). For the permission screens, which do you want? _(Permissions and data loss; 3 choices)_
- [**BF-02** Payments typed into a quotation never reach invoices, receipts or the books](audit/BF-business-flags.md#bf-02-payments-typed-into-a-quotation-never-reach-invoices-receipts-or-the-books). Should the quotation keep its own 'Payments' list? _(Money and numbering; 3 choices)_
- [**BF-21** Which screen owns a service's margin is unclear](audit/BF-business-flags.md#bf-21-which-screen-owns-a-services-margin-is-unclear). Which one screen should own each service's margin? _(Money and numbering; 3 choices)_
- [**BF-05** The exchange rate starts at 77 and any agent can change it, even to 0](audit/BF-business-flags.md#bf-05-the-exchange-rate-starts-at-77-and-any-agent-can-change-it-even-to-0). Where should the quotation exchange rate come from? _(Money and numbering; 3 choices)_
- [**BF-122** Hotel directory: no 1-star, new hotels published at once, and the page may no longer read it](audit/BF-business-flags.md#bf-122-hotel-directory-no-1-star-new-hotels-published-at-once-and-the-page-may-no-longer-read-it). Does the public website still show this hotel directory? _(Everything else; 3 choices)_
- [**BF-84** Booking stages never move except to 'Cancelled', and every new booking starts as 'Confirmed'](audit/BF-business-flags.md#bf-84-booking-stages-never-move-except-to-cancelled-and-every-new-booking-starts-as-confirmed). Should staff be able to move a booking through its stages? _(Statuses; 3 choices)_
- [**BF-06** A discount has no upper limit and can make the total negative](audit/BF-business-flags.md#bf-06-a-discount-has-no-upper-limit-and-can-make-the-total-negative). Should the console refuse a discount larger than the total? _(Money and numbering; 3 choices)_
- [**BF-151** 'Save draft' puts most of a live campaign's changes on the page at once](audit/BF-business-flags.md#bf-151-save-draft-puts-most-of-a-live-campaigns-changes-on-the-page-at-once). Should every campaign field wait for Publish, or only some? _(Statuses; 3 choices)_
- [**BF-95** Most PDF buttons do not ask 'Urdu or English?' first](audit/BF-business-flags.md#bf-95-most-pdf-buttons-do-not-ask-urdu-or-english-first). Which PDFs must ask 'Urdu or English?' before they are made? _(Everything else; 3 choices)_
- [**BF-157** A new campaign starts on the Saudi promo's headline, fares and group rewards](audit/BF-business-flags.md#bf-157-a-new-campaign-starts-on-the-saudi-promos-headline-fares-and-group-rewards). Should a new campaign start blank, or from a chosen template? _(Everything else; 3 choices)_
- [**BF-75** The Saudi campaign seed publishes at once and wipes counters, routing and dates](audit/BF-business-flags.md#bf-75-the-saudi-campaign-seed-publishes-at-once-and-wipes-counters-routing-and-dates). Should the seed refuse to run when the campaign already exists? _(Permissions and data loss; 3 choices)_
- [**BF-51** New staff cannot get in until their email is verified, and nothing tells them](audit/BF-business-flags.md#bf-51-new-staff-cannot-get-in-until-their-email-is-verified-and-nothing-tells-them). How should a new staff member confirm their email before first use? _(Permissions and data loss; 3 choices)_
- [**BF-63** Staff password rule: 8 characters, may equal the temporary password](audit/BF-business-flags.md#bf-63-staff-password-rule-8-characters-may-equal-the-temporary-password). Should the new password be required to differ from the temporary one? _(Permissions and data loss; 3 choices)_
- [**BF-18** Amounts typed with decimals or commas are saved as a different number](audit/BF-business-flags.md#bf-18-amounts-typed-with-decimals-or-commas-are-saved-as-a-different-number). When staff type an amount with paisa or with commas, what should happen? _(Money and numbering; 3 choices)_
- [**BF-85** A cancelled booking stays fully editable](audit/BF-business-flags.md#bf-85-a-cancelled-booking-stays-fully-editable). Should a cancelled booking become read-only apart from 'Mark refund paid'? _(Statuses; 3 choices)_
- [**BF-71** Deleting a request or a category leaves records behind](audit/BF-business-flags.md#bf-71-deleting-a-request-or-a-category-leaves-records-behind). When a request or category is deleted, should its dependent records go too? _(Permissions and data loss; 3 choices)_
- [**BF-150** Group tickets and imported packages can be published at PKR 0, and prices below zero are accepted](audit/BF-business-flags.md#bf-150-group-tickets-and-imported-packages-can-be-published-at-pkr-0-and-prices-below-zero-are-accepted). May a group ticket or an imported package be published at PKR 0 (or below)? _(Money and numbering; 3 choices)_
- [**BF-11** Changing the approved supplier rewrites the bill already in the books](audit/BF-business-flags.md#bf-11-changing-the-approved-supplier-rewrites-the-bill-already-in-the-books). After a supplier has been approved, may the desk switch to another supplier? _(Money and numbering; 3 choices)_
- [**BF-58** Who sees other agents' quotations](audit/BF-business-flags.md#bf-58-who-sees-other-agents-quotations). Should staff be able to open other agents' quotations from the bookings tab? _(Permissions and data loss; 3 choices)_
- [**BF-145** 'Office address' in Contact & Footer is saved but shown nowhere](audit/BF-business-flags.md#bf-145-office-address-in-contact--footer-is-saved-but-shown-nowhere). Should "Office address" in Contact & Footer drive the footer, or be removed? _(Everything else; 3 choices)_
- [**BF-123** Prices, words and settings saved in the console never reach mavensflytravel.com](audit/BF-business-flags.md#bf-123-prices-words-and-settings-saved-in-the-console-never-reach-mavensflytravelcom). Should prices and words changed in the console appear on mavensflytravel.com? _(Everything else; 3 choices)_
- [**BF-01** Correcting a saved quotation and pressing Save gives it a second number](audit/BF-business-flags.md#bf-01-correcting-a-saved-quotation-and-pressing-save-gives-it-a-second-number). When an agent corrects a saved quotation and presses Save, should it keep its number? _(Money and numbering; 3 choices)_
- [**BF-03** Lines on steps hidden by a type change still count in the price and print](audit/BF-business-flags.md#bf-03-lines-on-steps-hidden-by-a-type-change-still-count-in-the-price-and-print). When the quotation type changes, what should happen to lines on steps that disappear? _(Money and numbering; 3 choices)_
- [**BF-14** Bills for services the console does not recognise are booked as Hotels cost](audit/BF-business-flags.md#bf-14-bills-for-services-the-console-does-not-recognise-are-booked-as-hotels-cost). Which department should ground-handling bills (and any unknown service) be booked to? _(Money and numbering; 3 choices)_
- [**BF-79** Totals count only the newest 250, 300 or 400 records](audit/BF-business-flags.md#bf-79-totals-count-only-the-newest-250-300-or-400-records). Should every total that counts a partial window say so on screen ('of the newest 300')? _(Permissions and data loss; 3 choices)_
- [**BF-83** A procurement request's status can jump anywhere, and 'Set final rate' reopens a confirmed request](audit/BF-business-flags.md#bf-83-a-procurement-requests-status-can-jump-anywhere-and-set-final-rate-reopens-a-confirmed-request). Should the desk be allowed to move a request backwards, or to Confirmed without payment? _(Statuses; 3 choices)_
- [**BF-131** Customer PDF and WhatsApp are offered on rejected or unavailable quotes](audit/BF-business-flags.md#bf-131-customer-pdf-and-whatsapp-are-offered-on-rejected-or-unavailable-quotes). Should customer PDF and WhatsApp be limited to approved (or at least not rejected) quotes? _(Everything else; 3 choices)_
- [**BF-153** Campaign leads and results are filed under the page headline, not the campaign](audit/BF-business-flags.md#bf-153-campaign-leads-and-results-are-filed-under-the-page-headline-not-the-campaign). What is a campaign's name in reports: the internal name, the page headline, or the address? _(Everything else; 3 choices)_
- [**BF-81** Saving someone else's quotation moves it into the saver's name and back to 'Draft'](audit/BF-business-flags.md#bf-81-saving-someone-elses-quotation-moves-it-into-the-savers-name-and-back-to-draft). When someone corrects another agent's quotation, whose name and which status should it keep? _(Statuses; 3 choices)_
- [**BF-25** Lowering the advance on a paid invoice keeps it marked 'paid'](audit/BF-business-flags.md#bf-25-lowering-the-advance-on-a-paid-invoice-keeps-it-marked-paid). If an edit leaves money owed on a paid invoice, should its status change back to 'part paid'? _(Money and numbering; 3 choices)_
- [**BF-57** Who sees company-wide sales and money figures](audit/BF-business-flags.md#bf-57-who-sees-company-wide-sales-and-money-figures). Should ordinary staff see only their own department's money figures and not colleagues' performance? _(Permissions and data loss; 3 choices)_
- [**BF-17** 'Need booking' and 'Payment received' can be sent in any order, and twice](audit/BF-business-flags.md#bf-17-need-booking-and-payment-received-can-be-sent-in-any-order-and-twice). Should 'Payment received' be possible only after 'Need booking', and each only once per approved quote? _(Money and numbering; 3 choices)_
- [**BF-154** Two 'leads' and two 'conversion' figures for the same campaign](audit/BF-business-flags.md#bf-154-two-leads-and-two-conversion-figures-for-the-same-campaign). Which "leads" and which "conversion" should the business use for advert decisions; show both, labelled? _(Everything else; 3 choices)_
- [**BF-10** Approving a supplier quote posts a vendor bill that the approver may not be allowed to post, and the message always says 'vendor bill posted'](audit/BF-business-flags.md#bf-10-approving-a-supplier-quote-posts-a-vendor-bill-that-the-approver-may-not-be-allowed-to-post-and-the-message-always-says-vendor-bill-posted). Who should be able to approve a supplier quote, given that approval also writes a bill into the accounts? _(Money and numbering; 3 choices)_
- [**BF-54** Buttons are shown to people whom the database will then refuse](audit/BF-business-flags.md#bf-54-buttons-are-shown-to-people-whom-the-database-will-then-refuse). Should the console hide (or grey out with the reason) any action the person's rights will be refused for? _(Permissions and data loss; 3 choices)_
- [**BF-15** Automatic approval sends the customer a price with nobody checking and posts no vendor bill](audit/BF-business-flags.md#bf-15-automatic-approval-sends-the-customer-a-price-with-nobody-checking-and-posts-no-vendor-bill). If auto-send is switched on, should an automatic approval also record the supplier bill like a manual one? _(Money and numbering; 3 choices)_
- [**BF-23** A sale can be posted six ways and a receipt three ways, with no cross-check](audit/BF-business-flags.md#bf-23-a-sale-can-be-posted-six-ways-and-a-receipt-three-ways-with-no-cross-check). Should every sale go through an invoice, with the other sale routes kept only for corrections by Accounts? _(Money and numbering; 3 choices)_
- [**BF-99** A saved quotation with unsaved edits prints under its real number](audit/BF-business-flags.md#bf-99-a-saved-quotation-with-unsaved-edits-prints-under-its-real-number). When a saved quotation has unsaved changes, should printing be blocked until it is saved (or carry a 'NOT SAVED' mark)? _(Everything else; 3 choices)_
- [**BF-152** 'Pause', 'Archive' and an unpublished draft can leave a campaign page open with its form](audit/BF-business-flags.md#bf-152-pause-archive-and-an-unpublished-draft-can-leave-a-campaign-page-open-with-its-form). Should 'Pause' always take the page off, even when booking opens later? Should an unpublished draft ever be visible by link? _(Statuses; 3 choices)_
- [**BF-68** The quotation autosave is tied to the staff member's display name on one computer](audit/BF-business-flags.md#bf-68-the-quotation-autosave-is-tied-to-the-staff-members-display-name-on-one-computer). Should the autosave be tied to the staff login (email) instead of the display name, and also cover edits of saved quotations? _(Permissions and data loss; 3 choices)_
- [**BF-160** Enquiries and bookings from the forms on mavensflytravel.com never appear on the Procurement Desk](audit/BF-business-flags.md#bf-160-enquiries-and-bookings-from-the-forms-on-mavensflytravelcom-never-appear-on-the-procurement-desk). Should enquiries and bookings from the forms on mavensflytravel.com appear on the Procurement Desk, like requests typed in the console? _(Everything else; 3 choices)_
- [**BF-148** 'Hide' leaves a visa's pages and a news post's page open, and renaming a post breaks its links](audit/BF-business-flags.md#bf-148-hide-leaves-a-visas-pages-and-a-news-posts-page-open-and-renaming-a-post-breaks-its-links). Should "Hide" on a visa or news post also close its page, and should a renamed post keep its old address working? _(Statuses; 4 choices)_
- [**BF-82** A quotation's status can be set to anything, and 'Paid Closed' creates no booking](audit/BF-business-flags.md#bf-82-a-quotations-status-can-be-set-to-anything-and-paid-closed-creates-no-booking). Should 'Paid Closed' create a booking like the other confirmed statuses, and should the console stop backwards moves (for example Cancelled to Confirmed)? _(Statuses; 4 choices)_

---

## 3. Today's build, verified

From [BL-baseline.md](audit/BL-baseline.md). Run on 3 December 2026 on branch `claude/homepage-travel-redesign-lceb3b`, console code as of commit `6e315e1` (2 December 23:58 +0500), with Flutter 3.50.1 / Dart 3.14.0. Nothing was changed to make these pass.

**In plain words:** the console compiles cleanly, every test the deploy pipeline runs passes, the source checks pass except one spacing check (below), and the release build is under its size limit with about 4% to spare.

| Check | What was run | Result |
|---|---|---|
| Code analyser | `flutter analyze` | No issues found |
| Tests | `flutter test` (all tests; the pipeline excludes the `golden` tag) | 1,318 passed, 13 failed. All 13 are pixel-comparison "golden" tests in three files tagged `golden`, which the pipeline does not run: 9 have no reference images in the repository, 4 differ in pixels on this Flutter version. With the pipeline's exclusion, nothing fails. |
| Characters (`check_glyphs`) | `node tool/build/check_glyphs.mjs` | Pass |
| Contrast (`check_contrast`) | `node tool/build/check_contrast.mjs` | Pass (weakest pair: dark `lineStrong` #6D8FBB at 3.75:1, borders only) |
| Motion (`check_motion`) | `node tool/build/check_motion.mjs` | Pass |
| Package consistency | `node tool/build/check_package_consistency.mjs` | Pass (10 packages, 5 matched, 2 notes) |
| Toolbars (`check_toolbars`) | `node tool/build/check_toolbars.mjs` | Pass (350 Rows in `lib/features/admin`) |
| Route parity | `node tool/build/check_routes_parity.mjs` | Pass (145 manifest routes, 53 router paths) |
| Page fallback | `node tool/build/check_spa_fallback.mjs` | Pass |
| Release build | `flutter build web --release --no-web-resources-cdn` | Built in 94 s |
| Bundle size | `node tool/build/precompress.mjs && node tool/build/check_bundle_size.mjs` | **Pass: `main.dart.js.br` is 1,007,011 bytes against the 1,050,000 byte budget, 42,989 bytes (4.1%) of headroom.** |

**Added while writing this report (3 December 2026, read-only, by me):** the GitHub pipeline also runs guards the baseline did not list. I ran them on the same checkout:

| Guard | Result |
|---|---|
| `node tool/build/check_density.mjs` | **Fails** (exit 1): `lib/features/admin/quotation/quotation_new_flow.dart:139` uses `EdgeInsets.all(AppSpace.lg)` without the `// density: generous` marker. DS1 and GR found the same line failing; GR notes it also fails on `main`. A one-line fix is ready but held back (see the note below the table). |
| `node tool/build/check_dialog_actions.mjs` | Pass (109 actions lists) |
| `node tool/build/check_glossary.mjs` | Pass (10 vendor, 7 customer statuses) |
| `node tool/build/check_owner_docs.mjs` | Pass (63 navigation labels against 37 sections) |
| `node tool/build/check_deadfields.mjs` | Pass (75 stored fields, 4 models) |
| `node tool/build/check_vouchers.mjs` | Pass (3 companion vouchers: -TAX, -ADV, -REFUND) |

**The deploy pipeline today (read from GitHub with `gh api`, 3 December).** The console's deploy workflow ("Deploy to Firebase") last succeeded on `main` on 2 October 2026 (commit 266e489); every run since has failed or been cancelled, and the latest three stop at the density check above. This is the main audit's finding A05-10. Passing that check would not only unblock the build: the workflow then deploys Firebase Hosting and **publishes the Firestore rules to production**, which have not been published since 2 October. A one-line repair (a `// density: generous` marker, no change to the compiled code) is ready on the working branch (`f99db3c`), but it reaches `main` only when the owner has decided about publishing the rules, after a comparison with the live rules and a test away from the live database (A05-10, A17-03). See [BL](audit/BL-baseline.md).

**Not run, on purpose** (per BL): the API smoke test `tool/build/smoke_server.sh` (server code, outside scope); the public-site SEO steps `tool/seo/prerender.mjs`, `check_links`, `check_meta`, `check_schema` (outside scope); `tool/seo/indexnow.mjs` (it contacts an outside service). Not run by me: any `flutter` command (the machine is shared), so the analyser, test and build results above are BL's.

**What the size limit covers.** The budget covers only `main.dart.js.br`, the code every visitor downloads first. The console itself loads later, at `/admin`, as a deferred part: `main.dart.js_1.part.js` is 394,518 bytes compressed, and **no budget covers it**. BL proposes a budget for the console part at today's size so that the redesign can only make it smaller; that changes a build check, so it is your decision. (GR quoted 1,014,180 bytes from the last recorded CI build; BL's 1,007,011 is the figure measured on this checkout.)

**Screenshots.** There is no screenshot of any console screen at 390 px (phone width) and none of the whole frame. The 17 images in `docs/admin-redesign/screenshots/before/` are test goldens; only 5 are true 1440×900 renders of real screens (GR §4.2). The plan's first batch builds the screenshot rig GR §4.6 proposes.

---

## 4. The console section by section

In sidebar order (`admin_dashboard.dart:115-251`, with Quotations inserted after Dashboard at `:479`). For each section: what it is for, its screens and dialogs (with a link to their rows in [INVENTORY.md](audit/INVENTORY.md)), its main button today, its worst problems, what is good, and the direction the group report recommends. "Entries" counts every screen, tab, panel, dialog, menu, banner and notable widget; problem counts are those recorded against them in INDEX.json. Counts by section across all problems are in the technical note at the end of this section.

### Console frame (not a sidebar entry)

#### Shell

**24 entries, 3 dialogs · problems: 1 blocker, 22 major, 26 minor** · inventory rows: [G01](audit/INVENTORY.md#g01--console-shell-sign-in-navigation-sidebar-top-bar-notifications) · [G02](audit/INVENTORY.md#g02--dashboard-home-crm-insights-system-health-logs-and-delivery) · [G03](audit/INVENTORY.md#g03--quotations--creation-flow-and-builder) · [G07](audit/INVENTORY.md#g07--vendor-pipeline-new-request-dialog-procurement-settings-and-messaging-setup) · report: [G01](audit/G01-shell-navigation-login.md) · [G02](audit/G02-dashboard-insights-system.md) · [G03](audit/G03-quotations-builder.md) · [G07](audit/G07-procurement-support-messaging.md)

- **Purpose:** Hosts the navigation, the top bar and whichever section is selected.
- **Main button today:** none for the frame itself; staff move with the sidebar and the top bar
- **Worst problems:** G01-P1 a new staff member is locked out and told it is 'a connection problem' (blocker); G01-P6 and G01-P7 the whole console is one address, so refresh returns to Dashboard and switching section throws away what was open; G01-P8 on a 390 px phone the section title in the top bar is squeezed to about 5 pixels, so a phone user sees no page name; G01-P11 37 sidebar entries with no search, folding or favourites; G01-P40 'Switch to dark' drops the console's own button, field and dialog styling.
- **What is good:** Sign-in messages are written for people and never reveal whether an email exists; three separate access states (checking, could not check, no access), each with a way out; the sidebar only lists sections the person may open; every icon button in the seven shell files has a tooltip.
- **Direction (from the group report):** One app shell with a real address per section (a query or fragment on /admin works with today's server; /admin/&lt;section> needs a server-config change, docker/nginx.conf:171), browser Back/Forward working inside the console, a 'you have unsaved changes' check before leaving a form, and section state kept when switching.

<details><summary>Entries (24)</summary>

G01-S1 Opening the MavensFly console…, G01-S2 The console failed to load, G01-S3 The console failed to render, G01-S4 Connecting to the backend… / Could not reach the backend, G01-S5 Session check (bare spinner) / Auth error, G01-S6 Sign in, G01-S7 STAFF PORTAL (left panel of Sign in), G01-S8 Set your own password, G01-S9 Checking your access…, G01-S10 Could not check your access, G01-S11 Awaiting access, G01-S12 Console frame (rail + top bar + the selected section), G01-S13 CONSOLE (navigation rail, expanded), G01-S14 Collapsed icon rail and 'Collapse' toggle, G01-S15 Navigation drawer (phone and tablet), G01-S16 Signed-in person card (foot of the rail), G01-S17 Top bar (back / forward, group › section title, date, bell, dark mode, View website, account), G01-S18 Account menu, G01-S19 Notifications, G01-S20 My notifications, G01-S21 Cannot reach the database (red banner), G02-S20 Connection warning banner ('Cannot reach the database…'), G03-S2 Quotation (navy shortcut button), G07-S19 My notifications

</details>

### OPERATIONS

#### Dashboard

**12 entries, 0 dialogs · problems: 0 blocker, 8 major, 14 minor** · inventory rows: [G02](audit/INVENTORY.md#g02--dashboard-home-crm-insights-system-health-logs-and-delivery) · report: [G02](audit/G02-dashboard-insights-system.md)

- **Purpose:** Home screen: a greeting, lead counts, optional procurement and money tiles, team performance, follow-ups due and today's activity.
- **Main button today:** none: a read-only view; its tiles and lists cannot be clicked (G02-P8)
- **Worst problems:** G02-P1 'Outstanding Rs 0' and 'Bank & cash Rs 0' while the figures are still loading or have failed; G02-P45 a System Admin who is not in the Accounts department sees a permanent 'Could not load the books' panel; G02-P2 'Sync website content' writes sample packages and fares into empty lists on one click, with no confirmation; G02-P7 lead totals count only the newest 250 enquiries and 250 bookings, and do not say so; G02-P8 nothing on the home screen can be clicked.
- **What is good:** The KPI grid changes from 5 to 4, 3 or 2 columns by the real width; the red connection banner waits for three failures before it shows.
- **Direction (from the group report):** A calm home page: one-line greeting, a 'what needs me today' block first (follow-ups due, payments to chase), then role-specific KPI strips and summaries. Every block loads, fails and empties on its own; same providers and counts.

<details><summary>Entries (12)</summary>

G02-S1 Dashboard, G02-S2 Greeting banner ('Good morning, &lt;first name>'), G02-S3 Leads Pulse, G02-S4 Pipeline & Payments, G02-S5 Procurement Pulse, G02-S6 Accounts Pulse, G02-S7 Staff performance, G02-S8 Campaign & source performance, G02-S9 Follow-ups due, G02-S10 Daily work report, G02-S15 Dashboard empty state (_DashboardEmpty), G02-S30 KPI row (_KpiWrap)

</details>

#### Quotations

**43 entries, 3 dialogs · problems: 8 blocker, 51 major, 47 minor** · inventory rows: [G03](audit/INVENTORY.md#g03--quotations--creation-flow-and-builder) · [G04](audit/INVENTORY.md#g04--quotations-list-quotation-bookings-masters-pdf-actions-and-vouchers) · report: [G03](audit/G03-quotations-builder.md) · [G04](audit/G04-quotations-list-bookings-vouchers.md)

- **Purpose:** Wrapper that puts the quotation list, the bookings and vouchers tab and the rate masters tab under one sidebar entry.
- **Main button today:** 'New quotation' on the QUOTATIONS tab (G04-S1); 'Issue voucher' on BOOKINGS & VOUCHERS (G04-S8, G04-S9); the builder's 'Next' and 'Save quotation' (G03-S5)
- **Worst problems:** G03-P1 correcting a saved quotation and saving gives a new number (blocker, owner question BF-01); G03-P2 the save result appears only at the bottom of the last step (blocker); G03-P3 and G04-P5 one autosave slot, overwritten by a new quotation or by Duplicate (blockers); G03-P4 edits to a saved quotation are never autosaved and leaving is not guarded (blocker); G04-P1 and G04-P2 the quotation and booking tables do not scroll down (blockers); G04-P29 issued vouchers disappear when staff leave the tab (blocker); G04-P30 and G04-P31 a voucher is issued on one click with no confirmation, and on the new quotation engine no voucher PDF can be opened (on the Sheets engine only if the Sheets system returns a link; section 5.1).
- **What is good:** The builder is the best screen in the console: a step rail that shows what is still missing, 'To save, still needed: …' on every step, autosave and restore, staged save progress with seconds, a same-number retry, and plain messages when a save, PDF or status change fails. The list has a delayed skeleton and 'Try again'; PDF buttons are disabled with the reason; the voucher 'not ready' case lists what to fix.
- **Direction (from the group report):** Keep the three areas but name them in sentence case with plain words ('Quotations', 'Bookings and vouchers', 'Rates'), as the section's standard sub-navigation that scrolls on a phone; the tab contents and their data calls stay as they are.

<details><summary>Entries (43)</summary>

G03-S1 Quotations (tabs: QUOTATIONS / BOOKINGS & VOUCHERS / MASTERS), G03-S3 New quotation — what are you quoting?, G03-S4 Who is this quotation for?, G03-S5 New quotation — &lt;service>  /  &lt;MFLY number> — &lt;service> (the builder page), G03-S6 Quotation actions (three-dot menu in the builder's top bar), G03-S7 Step rail (numbered steps with the validity indicator), G03-S8 You have an autosaved draft for &lt;customer> … (restore banner), G03-S9 Saved-quotation load banner (loading bar / could not load / saved in the Sheets system), G03-S10 Type & customer (step 1), G03-S11 Hotels (step: Hotel lines), G03-S12 Visas (step: Visa lines), G03-S13 Transport & Ziyarat (step), G03-S14 Flights / Tours / Other (step), G03-S15 Price summary (step), G03-S16 Payments & review (last step), G03-S17 Proforma theme and Document language (pickers on the last step), G03-S18 Readiness check (checklist card on the last step), G03-S19 Change status (on the last step), G03-S20 Save PDF to Drive and stored-PDF actions (on the last step), G03-S21 Sticky action bar (bottom of the builder), G03-S22 Document (drop-down in the action bar, tooltip 'Document actions'), G03-S23 Date picker (Material calendar), G03-S24 Pick from masters (rate picker on every line card), G03-S25 Autosave chip ('Autosave on' / 'Autosaved 14:32'), G03-S26 Masters could not load (…). You can still type each line by hand. (note above the line cards), G03-S27 Save result box ('Not saved. …' with 'Retry save with the SAME number' / 'Saved. Quotation number: …'), G04-S1 Quotations, G04-S2 KPI strip (Drafts / Sent to customer / Confirmed / Follow-up needed), G04-S3 Continue where you left off, G04-S4 Numbering notice ('Numbers are issued by the web app on save…'), G04-S5 Quotation row actions (Open / Edit, Download PDF, Print PDF, Share on WhatsApp, Duplicate, More actions, Open), G04-S6 More actions (Preview PDF / Copy link / Email), G04-S7 Bookings & vouchers, G04-S8 CONFIRMED BOOKINGS, G04-S9 VOUCHERS, G04-S10 Pick a confirmed quotation (voucher picker), G04-S11 Issued this session, G04-S12 Rate masters, G04-S13 HOTEL / VISA / TRANSPORT + ZIYARAT / SERVICE CATALOG (rate master tabs), G04-S14 QUOTATION TYPES, G04-S15 RATE CHANGE LOG, G04-S16 Masters are admin-only, G04-S22 Sample rows notice ('Sample rows for now — the live masters need the approved script update…')

</details>

#### Leads & CRM

**19 entries, 13 dialogs · problems: 2 blocker, 12 major, 14 minor** · inventory rows: [G12](audit/INVENTORY.md#g12--leads-crm-and-marketing-pages) · report: [G12](audit/G12-leads-marketing.md)

- **Purpose:** The working list of every inquiry and booking lead, with KPIs, filters, export, import and manual entry.
- **Main button today:** New Lead
- **Worst problems:** G12-P2 and G12-P20 changes in Lead detail (department, assignee, payment, documents, requirements, deal value) fail silently (blockers); G12-P3 the status change closes the dialog before the save lands; G12-P12 on a phone the header is taller than the screen and the table gets no room; G12-P46 deleting one booking lead also deletes the customer's passport and CNIC scans without saying so; G12-P49 'Add Lead' pressed twice creates two leads.
- **What is good:** The bulk delete confirmation counts inquiries and bookings and warns that scans go too; the New Lead dialog stays open when a save fails; the notes box clears only after the note is saved; loading uses the shared skeleton and errors offer 'Try again'.
- **Direction (from the group report):** One scrolling page: compact header with 'New lead' as the single primary button and Import/Export in an overflow menu, a horizontally scrollable KPI strip, one search box and a filter drawer, then the table (card list under 600px). Same providers, same repo calls.

<details><summary>Entries (19)</summary>

G12-S1 Leads & CRM, G12-S2 Leads KPI strip (Today's leads, New / untouched, Follow-ups due, Converted, Lost, Payment pending), G12-S3 Leads filter bar and 'Select all in view' row, G12-S4 Leads table (with quick-view peek), G12-S5 Bulk action bar (Assign department, Assign staff, Set status, Delete), G12-S6 Assign selection to department, G12-S7 Assign selection to staff member, G12-S8 Set status for selection, G12-S9 Delete N leads?, G12-S10 New Lead, G12-S11 Import Leads, G12-S12 Lead detail (customer name as title, 'booking'/'inquiry' pill), G12-S13 Receipt image viewer, G12-S14 Customer documents, G12-S15 Convert to booking (opens the New Booking form prefilled), G12-S16 CUSTOMER REQUIREMENTS / DEAL VALUE (PKR) / FINAL RESULT inline fields, G12-S17 Delete lead?, G12-S29 Set follow-up date picker, G12-S30 Document image zoom view

</details>

#### CRM Insights

**4 entries, 0 dialogs · problems: 0 blocker, 3 major, 5 minor** · inventory rows: [G02](audit/INVENTORY.md#g02--dashboard-home-crm-insights-system-health-logs-and-delivery) · report: [G02](audit/G02-dashboard-insights-system.md)

- **Purpose:** Management view of all leads: seven KPI cards, four performance tables with export, and today's team activity.
- **Main button today:** none: a read-only view with exports
- **Worst problems:** G02-P23 'Total leads' and every table count only the newest 250 enquiries and 250 bookings; G02-P24 four 13-column tables with 9.5px headings, no sorting and no search; G02-P26 anything with a blank or unknown department is counted as 'Umrah Packages'.
- **What is good:** The table and its two exports are built from one list, so they cannot disagree.
- **Direction (from the group report):** One page header with a period filter and a single Export menu; KPI strip; the four tables become tabs (Campaign | Source | Department | Staff) of one shared table; activity as a side card.

<details><summary>Entries (4)</summary>

G02-S16 CRM Insights, G02-S17 CRM Insights KPI cards, G02-S18 Campaign performance / Source performance / Department performance / Staff performance, G02-S19 TEAM ACTIVITY — TODAY

</details>

#### Booking CRM

**38 entries, 13 dialogs · problems: 10 blocker, 47 major, 48 minor** · inventory rows: [G08](audit/INVENTORY.md#g08--booking-crm--list-detail-quick-add-services) · [G09](audit/INVENTORY.md#g09--booking-crm--documents-calendar-costing-and-reports) · report: [G08](audit/G08-booking-crm-core.md) · [G09](audit/G09-booking-crm-docs-calendar-reports.md)

- **Purpose:** Shows every confirmed booking the user may see and what needs doing on each before the customer travels.
- **Main button today:** Add booking
- **Worst problems:** G08-P1 a booking never moves on from 'Confirmed'; only 'Cancel booking' changes its status (blocker); G08-P2 'Raise invoice' never links the invoice to the booking (blocker); G08-P3 and G08-P4 a refund or selling price typed with a comma is saved as 0 (blockers); G08-P5 and G08-P6 saving a service or cancelling a booking fails silently (blockers); G08-P8 a second save from a lead writes nothing but shows 'saved' (blocker); G08-P20 unanswered dropdowns are saved as their first option and printed on the voucher (blocker); G09-P1 an uploaded PDF cannot be opened (blocker); G09-P2 a cost line is deleted on one click (blocker); G09-P7 a 23:59 Makkah deadline shows as '01:59 AST'.
- **What is good:** The count on each tile always equals the list it opens; the 'Needs doing' column states the problem in words; one search box finds a PNR or a hotel confirmation number; a designed empty state; a lasting 'saved 14:02' line instead of a toast; cost and margin are properly hidden; documents are never deleted, only replaced.
- **Direction (from the group report):** One page: header with the single primary button 'Add booking', a wrapping KPI strip that also acts as the saved-view selector, one filter bar with 'Clear filters', then the table. Same streams, same lens function, same permissions.

<details><summary>Entries (38)</summary>

G08-S1 Booking CRM, G08-S2 Morning board tiles (DEPARTING TODAY, TOMORROW, OVERDUE TASKS, AWAITING SUPPLIER, CHECK-INS TODAY, NEXT 7 DAYS, PAYMENT OUTSTANDING, REFUND OWED, READY TO TRAVEL), G08-S3 Filter row (View, Service, Status, Payment, Travel), G08-S4 Bookings table (search 'Booking, customer, PNR, invoice…', Columns, Export), G08-S5 Quick view, G08-S6 Booking detail (title is the customer name, with booking number and status pills), G08-S7 Booking detail — loading / 'That booking could not be loaded.' / 'is not there any more', G08-S8 Alert lines at the top of a booking, with 'Mark refund paid', G08-S9 MONEY, G08-S10 SERVICES, G08-S11 WORK, G08-S12 Task menu 'Change state' (Pending, Blocked, Completed, Not required), G08-S13 Why is this not required?, G08-S14 CUSTOMER & LINKS, G08-S15 HISTORY, G08-S16 Refund handed back?, G08-S17 Cancel this booking?, G08-S18 Add a service / Edit &lt;service, in lower case> (e.g. 'Edit air ticket'), G08-S19 Add a deadline, G08-S20 Add booking, G08-S21 ADDED IN THIS SITTING, G08-S22 Service detail fields and date field (shared inputs: one per field the service asks for; 'Not set' date row), G08-S23 Date picker, then time picker (Material pop-ups behind every calendar icon and 'Pick the moment'), G09-S1 DOCUMENTS, G09-S2 Required document row (e.g. 'Passport copy' / 'Passport copy (optional)'), G09-S3 ALSO ON FILE, G09-S4 Upload a document (system file chooser 'Images & PDF'), G09-S5 Document viewer (dialog titled with the file name), G09-S6 Booking CRM > Calendar, G09-S7 Calendar toolbar ('Day' / 'Week' / 'Month', Previous, Next, 'Today'), G09-S8 Event-type chips ('Service starts', 'Service ends', 'Deadline', 'Task due', 'Show everything'), G09-S9 Month / week grid with event chips, G09-S10 Day list (e.g. 'Wed 3 December 2026'), G09-S11 COSTING & PROFIT, G09-S12 Add a cost, G09-S13 Booking reports, G09-S14 Report picker ('OPERATIONS' / 'MONEY' / 'BY SERVICE'), G09-S15 Report preview and export (report title, 'Booked: …' filter, 'N rows', 'Excel / CSV', 'PDF')

</details>

#### Marketing Pages

**11 entries, 3 dialogs · problems: 1 blocker, 17 major, 14 minor** · inventory rows: [G12](audit/INVENTORY.md#g12--leads-crm-and-marketing-pages) · report: [G12](audit/G12-leads-marketing.md)

- **Purpose:** List of /promo campaign landing pages with status, routing and form health, and their actions.
- **Main button today:** New campaign
- **Worst problems:** G12-P1 on a filtered empty list, 'Create Saudi Promo campaign' overwrites the live Saudi promo page with no confirmation (blocker); G12-P4 'Publish' is hidden after editing a live campaign; G12-P6 'Cancel' throws away the 60-field editor without asking; G12-P59 removing a form question can hide a later question on the live form; G12-P13 and G12-P14 cards and question rows break at phone width.
- **What is good:** 'Publish' asks first and names the campaign and its dates; the editor cannot be closed by a stray click; a save is acknowledged by the server and read back; the routing banner says plainly when supplier routing is not set up.
- **Direction (from the group report):** Table/list of campaigns with plain status chips, a filter segmented control with counts, 'New campaign' as the single primary button, and row actions in an overflow menu. Same Firestore reads and writes.

<details><summary>Entries (11)</summary>

G12-S18 Marketing Pages, G12-S19 Campaign card (name, status pill, routing pill, form pill, stats line, icon actions), G12-S20 No campaigns yet, G12-S21 Publish /promo/&lt;slug>?, G12-S22 Duplicate campaign, G12-S23 New campaign / Edit — &lt;slug>, G12-S24 Campaign routing, G12-S25 Campaign Google Sheet, G12-S26 The questions this page asks, G12-S27 Question row (Question, Example answer, field key, Required, move up/down, remove, 'Only ask when'), G12-S28 Add back: (question chips)

</details>

#### Google Sheets

**7 entries, 5 dialogs · problems: 1 blocker, 4 major, 9 minor** · inventory rows: [G14](audit/INVENTORY.md#g14--staff-settings-emailai-setup-and-google-sheets) · report: [G14](audit/G14-people-settings-integrations.md)

- **Purpose:** List the campaign Google Sheets that feed Leads & CRM, sync them and manage each connection.
- **Main button today:** Connect Sheet
- **Worst problems:** G14-P40 editing a paused connection silently switches its importer back on (blocker); G14-P44 the on/off icon acts at once with no confirmation and no error handling; G14-P41 six unlabelled icons per row, which break at phone width; G14-P42 'Column mapping' reads the sheet before anything appears on screen.
- **What is good:** A designed empty state with an action; a dry-run 'Test connection'; health pills based on verified results.
- **Direction (from the group report):** Integration list page: header with count and one primary 'Connect a sheet', secondary 'Sync all' with a progress state, the legacy API key moved into an Advanced/overflow menu; rows as table on desktop and cards on phone with a status badge and a labelled overflow menu. Same gateway and Firestore calls.

<details><summary>Entries (7)</summary>

G14-S21 Google Sheets Integration, G14-S22 Sheet connection row, G14-S23 Connection OK / Connection test failed — &lt;name>, G14-S24 Google Sheets API key, G14-S25 Connect Google Sheet / Edit "&lt;name>", G14-S26 Column mapping — &lt;name>, G14-S27 Remove sheet connection?

</details>

#### Invoices & Receipts

**7 entries, 5 dialogs · problems: 0 blocker, 7 major, 7 minor** · inventory rows: [G11](audit/INVENTORY.md#g11--accounting--invoices-statements-journal-reconciliation-finance-admin) · report: [G11](audit/G11-finance-documents.md)

- **Purpose:** List every customer invoice and receipt with what is still owed, and start a new invoice.
- **Main button today:** New Invoice
- **Worst problems:** G11-P61 a price typed as 85,000 is saved and posted to the books as 0, under a green 'saved and posted' message (blocker; the invoice form is listed under Shared below); G11-P11 and G11-P12 the 'Outstanding' and 'Collected' tiles ignore the list's scope and filters and cover only the newest 250 documents; G11-P13 'Save invoice' with no name or line does nothing; G11-P10 every user sees a Delete icon that only the Super Admin can use; G11-P16 'Mark paid › receipt' always takes the full balance (owner question BF-24).
- **What is good:** Delete, cancel and mark-paid are carefully guarded and their confirmations explain the effect on the books in plain words; the save message tells 'saved and posted' apart from 'saved but not posted'; one number per form and a double-submit guard; the shared skeleton and table.
- **Direction (from the group report):** A list page with one 'New invoice' button top right, a KPI strip that follows the department scope and filters, one search and one Export menu, and a table that becomes stacked cards on a phone. Same invoicesProvider window, deleteInvoiceDoc and PDF calls.

<details><summary>Entries (7)</summary>

G11-S1 Invoices & Receipts, G11-S2 Delete invoice &lt;number>? / Delete receipt &lt;number>?, G11-S3 Invoice quick view (peek), G11-S4 Invoice / Official Receipt, G11-S5 Payment received via, G11-S6 Cancel &lt;number>?, G11-S7 Delete &lt;number>?

</details>

#### Packages & Services

**6 entries, 3 dialogs · problems: 1 blocker, 10 major, 2 minor** · inventory rows: [G13](audit/INVENTORY.md#g13--packages-services-visas-group-tickets-site-content-and-csv-import) · report: [G13](audit/G13-catalog-content.md)

- **Purpose:** List every sellable package or service on the website, filter it, reorder it, publish/hide it, and open it to edit.
- **Main button today:** New Package / Service
- **Worst problems:** G13-P4 'Save' fails silently for the roles that are offered the editor but may not save (blocker); G13-P6 'Hide from website' / 'Show on website' gives no result message; G13-P12 a filter with no match says 'No packages in the backend yet'; G13-P29 the editor breaks at phone width.
- **What is good:** A 'Save with no price?' check stops a package going live at PKR 0; the editor cannot be closed by a stray click; cost price is hidden from staff who may not see costs, in the list, the editor and both exports.
- **Direction (from the group report):** Standard catalogue list page: title + count, one primary 'New package', an overflow menu holding Import and Export, a search + type filter bar, and a responsive table/card list whose row actions collapse into a menu on phones. Separate 'no packages at all' from 'no results for this filter'. Same Firestore writes.

<details><summary>Entries (6)</summary>

G13-S1 Packages & Services, G13-S2 Package row (title, type pill, price, Move up / Move down / Download PDF / Hide from website / Delete), G13-S3 New Package / Service  (edit: Edit "&lt;title>"), G13-S4 Delete "&lt;title>"?, G13-S5 Save with no price?, G13-S38 Service type suggestions (autocomplete list under 'Service type (any — e.g. Honeymoon Tour)')

</details>

#### Group Tickets

**4 entries, 2 dialogs · problems: 2 blocker, 6 major, 2 minor** · inventory rows: [G13](audit/INVENTORY.md#g13--packages-services-visas-group-tickets-site-content-and-csv-import) · report: [G13](audit/G13-catalog-content.md)

- **Purpose:** Manage blocked-seat group fares: seats left, status, selling price, and what the website shows.
- **Main button today:** New Group Ticket
- **Worst problems:** G13-P3 prices and seats typed with a comma are saved as 0, and 0 seats shows the group as Sold Out on the website (blocker); G13-P8 the show/hide eye is offered to roles the database refuses, and fails silently (blocker); G13-P49 the editor closes on a stray click and loses everything typed; G13-P50 dates and times are free text.
- **What is good:** A KPI strip; the shared skeleton, plain error and 'Try again'.
- **Direction (from the group report):** List page with header + one primary 'New group ticket', overflow menu for Import / Export Excel / Export PDF, the KPI strip kept (Active groups, Seats available, Filling fast, Sold out) and clickable as filters, search + type + status filters, and a filtered-empty state distinct from first-use empty. Same Firestore calls.

<details><summary>Entries (4)</summary>

G13-S6 Group Tickets, G13-S7 Group ticket row (airline · route, status pill, trip-type pill, seats, price, Fare sheet PDF / Show-Hide / Delete), G13-S8 New Group Ticket  (edit: Edit Group Ticket), G13-S9 Delete group ticket?

</details>

#### Services & Rates

**6 entries, 4 dialogs · problems: 1 blocker, 4 major, 1 minor** · inventory rows: [G13](audit/INVENTORY.md#g13--packages-services-visas-group-tickets-site-content-and-csv-import) · report: [G13](audit/G13-catalog-content.md)

- **Purpose:** Manage the three-level price list shown on the website: category, then service, then rate options with prices.
- **Main button today:** unclear: an icon-only 'Add' on each of the three panels (G13-S11)
- **Worst problems:** G13-P2 a rate typed as 32,000 is saved as PKR 0 under 'Rate saved.' and shows on the website at once (blocker); G13-P10 every row action gives no result message; G13-P11 no loading or error state, so a slow read looks like an empty price list; G13-P30 three side-by-side columns that do not fit a phone.
- **What is good:** Service dialogs stay open with the reason when a save is refused.
- **Direction (from the group report):** Master-detail page: header with Import/Export in a menu, then three panels side by side on desktop that become a drill-down (Categories, then Services, then Rates with a back link) on phones; proper loading and error states; one '+ Add' per panel. Same collections and writes.

<details><summary>Entries (6)</summary>

G13-S10 Services & Rates, G13-S11 Categories / Services / Rate options panel, G13-S12 New Category  (edit: Edit Category), G13-S13 New Service  (edit: Edit Service), G13-S14 New Rate  (edit: Edit Rate), G13-S15 Delete "&lt;label>"?  (Services & Rates)

</details>

#### Visas

**3 entries, 2 dialogs · problems: 1 blocker, 2 major, 2 minor** · inventory rows: [G13](audit/INVENTORY.md#g13--packages-services-visas-group-tickets-site-content-and-csv-import) · report: [G13](audit/G13-catalog-content.md)

- **Purpose:** List every visa country (built-in plus saved overrides) with its day-rate tiers, and open one to edit.
- **Main button today:** New Visa
- **Worst problems:** G13-P25 a 'New Visa' whose web address is already taken (for example 'uae') silently overwrites that visa's prices (blocker); G13-P26 'Reset to defaults' deletes a visa that was added by hand.
- **What is good:** The shared skeleton, plain error and 'Try again'; the reset confirmation is strongly worded.
- **Direction (from the group report):** List page with search, a 'Live / Hidden' badge per visa and a marker for 'customised' vs 'built-in default', one primary 'New visa'. Same visaProductsProvider.

<details><summary>Entries (3)</summary>

G13-S16 Visas, G13-S17 New Visa  (edit: Edit &lt;country>), G13-S18 Reset &lt;country> to defaults?

</details>

#### Procurement Desk

**67 entries, 43 dialogs · problems: 10 blocker, 128 major, 72 minor** · inventory rows: [G02](audit/INVENTORY.md#g02--dashboard-home-crm-insights-system-health-logs-and-delivery) · [G05](audit/INVENTORY.md#g05--procurement-desk-part-1-of-2-desk-shell-request-queue-registers-diagnostics-margins-and-the-request-dialog) · [G06](audit/INVENTORY.md#g06--procurement-desk-part-2-of-2-request-decision-area-quotation-tiles-vendors-tab-vendor-form-hotels-tab) · [G07](audit/INVENTORY.md#g07--vendor-pipeline-new-request-dialog-procurement-settings-and-messaging-setup) · report: [G02](audit/G02-dashboard-insights-system.md) · [G05](audit/G05-procurement-desk-1.md) · [G06](audit/G06-procurement-desk-2.md) · [G07](audit/G07-procurement-support-messaging.md)

- **Purpose:** The supplier-request desk: page title, one toolbar of desk chips and action buttons, a KPI strip, and four tabs (REQUESTS, VENDORS, DELIVERY, HOTELS).
- **Main button today:** New request
- **Worst problems:** G06-P1 and G06-P2 approving a supplier quote is a chain of separate saves; for anyone outside Accounts the last step (the supplier bill) is always refused, and the message says nothing was changed when it was (blockers; owner question BF-10); G05-P60, G05-P4 and G05-P5 'Margins & currency' can save the house margin and every service margin on the form as 0 and delete currency rates (blockers); G05-P6 'Set final rate' publishes a price to the customer with no checks or messages, and '185000.50' becomes Rs 18,500,050 (blocker); G06-P3 'Revise', 'Reject' and 'Reopen' fail silently (blocker); G06-P4 'Save' on Edit vendor wipes the vendor's sync history (blocker); G06-P79 (blocker) and G06-P80 the vendor form says the opposite of what the server does about services and priority: a supplier saved with no service ticked receives no requests at all; G07-P19 a failed load of 'Vendor pipeline' opens a blank form whose Save wipes the real token and addresses (blocker); G05-P20 'Refresh this row in the vendor sheets' can no longer be reached; G06-P52 a correctly connected supplier is shown as 'NOT CONFIGURED'.
- **What is good:** 'Approve this quotation?' states selling price, cost, margin and the difference from the cheapest quote; 'Send to vendors' lists the suppliers it expects to reach (the server's real choice can differ: section 5.2, step 3), shows a result per vendor and stops honestly after 45 seconds; the queue never shows 'empty' while loading; the vendor form's pinned status strip with a seconds counter; delete and cancel confirm and say exactly what happens.
- **Direction (from the group report):** A page header with the title and ONE primary button ('New request'); desk chips become a segmented filter under the header; Settings, Diagnostics, Central Leads, Booking Data, Guides and the legacy sync move into one overflow menu; KPI strip and tabs stay, in a scrolling page so the table always has height.

<details><summary>Entries (67)</summary>

G02-S26 DELIVERY (Procurement Desk tab), G02-S27 Supplier health, G02-S28 Recent distributions, G02-S29 Recent pulls, G05-S1 Procurement Desk, G05-S2 Guides (menu: Staff guide (PDF) / Supplier guide (PDF)), G05-S3 KPI strip (TODAY, AWAITING VENDORS, QUOTES IN, AVAILABLE, NOT AVAILABLE, UNDER REVIEW, AWAITING CUSTOMER, CONFIRMED, CANCELLED, VENDORS, Availability rate, Typical reply, Quote range), G05-S4 REQUESTS (tab), G05-S5 Quick view (request peek), G05-S6 More actions (request row menu), G05-S7 Central Leads register, G05-S8 Confirmed Booking Data, G05-S9 Connect existing sheet, G05-S10 Diagnostics, G05-S11 Sheet codes, G05-S12 Margins & currency, G05-S13 Send &lt;request number> to vendors / Re-send &lt;request number> to vendors?, G05-S14 Communications — &lt;request number>, G05-S15 Delete &lt;request number>?, G05-S16 &lt;request number> — &lt;customer name> (request dialog), G05-S17 &lt;request number> — complete submission, G05-S18 Document image viewer (no title), G05-S19 Final confirmed rate (PKR), G05-S20 Cancel &lt;request number>?, G05-S21 Supplier booking card ('Booking filed by &lt;vendor>' / 'ISSUED by &lt;vendor>') with voucher row, G05-S22 Ask the vendor to book / Tell the vendor to issue, G05-S23 Approve this quotation?, G05-S24 Ask &lt;vendor> to re-quote / Reject this quote / Reopen this quote, G05-S25 Quotation tile (vendor, BEST VALUE / CHEAPEST, price, PDF / email / WhatsApp, Revise / Reject / Approve), G05-S26 Remove media?, G05-S27 Quotation emailed / Email not sent, G06-S1 Request dialog footer: 'Set final rate', 'Need booking', 'Payment received', 'Move to:', G06-S2 Cancel {request number}?, G06-S3 Booking filed by {vendor} / ISSUED by {vendor}, G06-S4 No customer voucher issued yet / Voucher {number}, G06-S5 Ask the vendor to book / Tell the vendor to issue, G06-S6 Approve this quotation?, G06-S7 Ask {vendor} to re-quote / Reject this quote / Reopen this quote, G06-S8 Quotation tile (one supplier's quote in the request dialog), G06-S9 Remove media?, G06-S10 Quotation emailed / Email not sent, G06-S11 Ticket details — {request number}, G06-S12 {n} supplier(s) still in the old list, G06-S13 VENDORS, G06-S14 Connection test — {vendor}, G06-S15 Delete {vendor}?, G06-S16 {vendor name} (vendor details), G06-S17 {vendor} — connection test, G06-S18 Add vendor / Edit vendor — {name}, G06-S19 Sheet Gateway (sheet tools and status strip inside the vendor form), G06-S20 Vendor's code, G06-S21 Revoke this vendor's access?, G06-S22 Turn off "{setting}" for {vendor}?, G06-S23 HOTELS, G06-S24 Add hotel / Edit {hotel name}, G06-S25 RECENT SYNC FAILURES / No sync failures recorded., G06-S26 Vendor row status line: '{n} quotes · {n}% accepted · pull … · tabs …' with expandable 'error: …', G07-S1 Procurement settings (tab 'Where things live'), G07-S2 Procurement settings (tab 'What the words mean'), G07-S3 Vendor pipeline, G07-S4 Rotate the sheet token?, G07-S5 Services registry, G07-S6 Vendor notification pipelines, G07-S7 &lt;Service> — sample message, G07-S8 New procurement request, G07-S9 'To suppliers' and 'To customer' status labels, G07-S20 Date picker (opened by 'Pick a date')

</details>

### ACCOUNTING

#### Finance Dashboard

**3 entries, 0 dialogs · problems: 0 blocker, 1 major, 4 minor** · inventory rows: [G10](audit/INVENTORY.md#g10--accounting--core-finance-screens) · report: [G10](audit/G10-finance-core.md)

- **Purpose:** Shows the agency's money position at a glance: cash and bank, what customers owe, what is owed to vendors, this month's income, expenses and profit, and booking-file margin.
- **Main button today:** none: a read-only view
- **Worst problems:** G10-P52 the two panels stay side by side and break at phone width; see also G02-P1 for the home-screen money tiles.
- **What is good:** Nothing specific recorded for this screen beyond what is listed for the accounting group in G10.
- **Direction (from the group report):** A titled overview page with a wrapping KPI strip whose tiles drill into the matching screen, and the two panels stacked on phones. Same providers and the same one-time chart-of-accounts seeding, but with every stream (accounts, parties, files) gated by a skeleton, not only the ledger.

<details><summary>Entries (3)</summary>

G10-S1 Finance Dashboard, G10-S25 KPI card, G10-S29 Dashboard panel ('CASH & BANK BALANCES' / 'SALES BY DEPARTMENT · THIS MONTH')

</details>

#### Chart of Accounts

**2 entries, 1 dialog · problems: 0 blocker, 2 major, 1 minor** · inventory rows: [G10](audit/INVENTORY.md#g10--accounting--core-finance-screens) · report: [G10](audit/G10-finance-core.md)

- **Purpose:** Lists every enabled account grouped by Asset / Liability / Equity / Income / Expense with its balance, and opens its ledger.
- **Main button today:** New Account
- **Worst problems:** G10-P25 'New Account' and edit are shown to every accounts user although a separate permission exists, and the server accepts the save; G10-P26 a free-text group decides whether an account counts in 'Sales by department'.
- **What is good:** Nothing specific recorded for this screen.
- **Direction (from the group report):** Grouped table with type headers that hide when empty, balance right-aligned, actions (Ledger, Edit) per row, 'New account' as the single primary gated on 'coa'.

<details><summary>Entries (2)</summary>

G10-S18 Chart of Accounts, G10-S19 New Account / Edit Account

</details>

#### Journal Entry

**4 entries, 1 dialog · problems: 0 blocker, 3 major, 2 minor** · inventory rows: [G11](audit/INVENTORY.md#g11--accounting--invoices-statements-journal-reconciliation-finance-admin) · report: [G11](audit/G11-finance-documents.md)

- **Purpose:** Post a multi-line double-entry journal that only saves when debits equal credits.
- **Main button today:** Post journal
- **Worst problems:** G11-P64 a poster without the approve right is told 'Journal JV-… posted' when the entry is waiting for approval; G11-P37 a line with no account shows 'OUT BY PKR 0'; G11-P38 account lists are empty, unexplained, while loading.
- **What is good:** A live BALANCED / OUT BY badge; after posting, a success page shows the new reference.
- **Direction (from the group report):** A form page with a lines table (Account, Debit, Credit columns rather than a toggle), running totals in a sticky footer with the reason Post is disabled, and a draft kept while you navigate. Same WriteBatch to finTxns.

<details><summary>Entries (4)</summary>

G11-S25 Compound Journal Entry, G11-S26 Journal &lt;ref> posted, G11-S27 Journal posting is restricted, G11-S30 Journal date (date picker)

</details>

#### Bank Reconciliation

**1 entry, 0 dialogs · problems: 0 blocker, 4 major, 2 minor** · inventory rows: [G11](audit/INVENTORY.md#g11--accounting--invoices-statements-journal-reconciliation-finance-admin) · report: [G11](audit/G11-finance-documents.md)

- **Purpose:** Tick each ledger entry on a cash or bank account that appears on the bank statement until the difference is zero.
- **Main button today:** none: staff tick entries one by one
- **Worst problems:** G11-P2 a refused tick silently reverts; G11-P3 the difference has no sign, so the accountant cannot tell which way to look; G11-P4 '1,250,000.50' is read as 125,000,050; G11-P5 empty account list, unexplained, while loading.
- **What is good:** Nothing specific recorded; the flow study (FC A6) proposes a reconciliation session with a statement date and a saved result.
- **Direction (from the group report):** A two-pane workspace: account, statement date and closing balance in a header with a signed difference; the entries as a table with date filter and tick column; save feedback per tick. Same saveDoc('finTxns', reconciled).

<details><summary>Entries (1)</summary>

G11-S28 Bank Reconciliation

</details>

#### Customers

**1 entry, 0 dialogs · problems: 0 blocker, 2 major, 5 minor** · inventory rows: [G10](audit/INVENTORY.md#g10--accounting--core-finance-screens) · report: [G10](audit/G10-finance-core.md)

- **Purpose:** Lists customers with what each owes, and opens their ledger, statement or edit form.
- **Main button today:** New Customer
- **Worst problems:** G10-P22 each customer has two different statements; G10-P53 the import silently imports nothing when headings differ in capitals, and cannot pick an .xlsx.
- **What is good:** Party search finds people by name or phone; a new customer can be created from inside the voucher form and is then selected.
- **Direction (from the group report):** Standard list page shared with Vendors: header with one primary 'New customer', search and an overflow menu for Import / Export; table with balance column; one 'Statement' row action instead of two; designed empty state with the add button.

<details><summary>Entries (1)</summary>

G10-S9 Customers

</details>

#### Vendors

**1 entry, 0 dialogs · problems: 0 blocker, 0 major, 0 minor** · inventory rows: [G10](audit/INVENTORY.md#g10--accounting--core-finance-screens) · report: [G10](audit/G10-finance-core.md)

- **Purpose:** Lists vendors (airlines, consolidators, hotels, operators) with what the agency owes each.
- **Main button today:** New Vendor
- **Worst problems:** No problem is recorded against this screen itself (it shares the Customers screen's code); see Customers. The "Account statement (PDF)" icon on a vendor's row opens the statement with "Visas only" on, so the vendor's bills outside Visas are hidden until the chip is switched off (FC A8; the same default as G11-P31, BF-45).
- **What is good:** As Customers.
- **Direction (from the group report):** Same list pattern as Customers (one component, type parameter), 'we owe' column, same import/export and statement actions.

<details><summary>Entries (1)</summary>

G10-S10 Vendors

</details>

#### Statements

**4 entries, 3 dialogs · problems: 0 blocker, 5 major, 4 minor** · inventory rows: [G11](audit/INVENTORY.md#g11--accounting--invoices-statements-journal-reconciliation-finance-admin) · report: [G11](audit/G11-finance-documents.md)

- **Purpose:** Build a customer's (or historical agent's) account statement for a period and download or open it as PDF; import visa sales in bulk.
- **Main button today:** Download statement
- **Worst problems:** G11-P30 the on-screen statement has no column headings; G11-P28 and G11-P29 the header and the lines overflow at phone width; G11-P32 the visa CSV import posts to the books with no preview or count; G11-P31 statements open on 'Visas only' (minor; an owner directive, question BF-45).
- **What is good:** The visa import removes duplicates by a stable reference.
- **Direction (from the group report):** A report page: party picker, period and scope in a filter bar, a KPI strip (Opening, Invoiced, Received, Closing), a real table with column headers that becomes cards on phone, and one 'Download statement' primary with 'Open PDF' and 'Export' in a menu. Same statement math and PDF functions.

<details><summary>Entries (4)</summary>

G11-S21 Account Statements, G11-S23 Import Visa Entries (bulk), G11-S24 Import finished — <summary>, G11-S29 Statement period (date range picker)

</details>

#### Posting Center

**1 entry, 0 dialogs · problems: 0 blocker, 0 major, 2 minor** · inventory rows: [G11](audit/INVENTORY.md#g11--accounting--invoices-statements-journal-reconciliation-finance-admin) · report: [G11](audit/G11-finance-documents.md)

- **Purpose:** Pick the kind of business transaction to record; each tile opens the voucher form preset to it.
- **Main button today:** none: each tile opens the voucher form for that kind of transaction
- **Worst problems:** Two minor problems only. The larger issue is in the flow study: a sale can be posted six ways and a receipt three ways, with no cross-check (owner question BF-23).
- **What is good:** One launcher for every kind of business transaction.
- **Direction (from the group report):** A launcher grid of transaction types grouped as today, using the shared page header and card component; each tile opens the same showVoucherDialog presets.

<details><summary>Entries (1)</summary>

G11-S9 Posting Center

</details>

#### Vouchers

**7 entries, 3 dialogs · problems: 0 blocker, 6 major, 6 minor** · inventory rows: [G04](audit/INVENTORY.md#g04--quotations-list-quotation-bookings-masters-pdf-actions-and-vouchers) · [G10](audit/INVENTORY.md#g10--accounting--core-finance-screens) · report: [G04](audit/G04-quotations-list-bookings-vouchers.md) · [G10](audit/G10-finance-core.md)

- **Purpose:** The register of every voucher (sale, receipt, bill, payment, expense, transfer, journal) with type, date and text filters and exports.
- **Main button today:** New Voucher
- **Worst problems:** G10-P7 'Approve' is one tap with no confirmation, message or error handling; G10-P11 after 'Save Voucher' the dialog just closes and the MF-VCH reference is never shown (listed under Shared); G10-P17 and G10-P18 the toolbar and the rows break at phone width; G04-P55 the per-row voucher PDF gives no sign it is building or saved.
- **What is good:** 'Void' asks first and keeps the voucher for audit; the currency helper checks the arithmetic as you type.
- **Direction (from the group report):** Standard list page: header with title and one 'New voucher' split button, a wrapping filter bar (type, date range chip with clear, search, Pending/Void quick filters), a table on desktop and stacked cards on phones with the row actions in an overflow menu. Same Firestore writes, same MF-VCH numbering, same per-row PDF download.

<details><summary>Entries (7)</summary>

G04-S21 Download voucher PDF (finance row button), G10-S3 Vouchers, G10-S4 New Voucher (type menu), G10-S5 Voucher row, G10-S6 Void this voucher?, G10-S7 Attached document viewer, G10-S27 Filter by date range (voucher register)

</details>

#### Bank & Cash

**1 entry, 0 dialogs · problems: 0 blocker, 1 major, 2 minor** · inventory rows: [G10](audit/INVENTORY.md#g10--accounting--core-finance-screens) · report: [G10](audit/G10-finance-core.md)

- **Purpose:** Lists every enabled cash or bank account with its balance and a total, and opens each account's ledger.
- **Main button today:** Transfer
- **Worst problems:** G10-P19 the header row overflows at phone width.
- **What is good:** Nothing specific recorded for this screen.
- **Direction (from the group report):** Page header with title, total and the single primary 'Transfer' button in a wrapping header; account cards; a designed empty state with an 'Add a bank or cash account' button that opens the existing account dialog. Same transfer voucher dialog and ledger dialog.

<details><summary>Entries (1)</summary>

G10-S2 Bank & Cash Accounts

</details>

#### File Costing

**4 entries, 3 dialogs · problems: 3 blocker, 7 major, 1 minor** · inventory rows: [G10](audit/INVENTORY.md#g10--accounting--core-finance-screens) · report: [G10](audit/G10-finance-core.md)

- **Purpose:** One file per booking with sell price and vendor costs, showing each file's margin and the total sell/cost/margin.
- **Main button today:** New File
- **Worst problems:** G10-P2 if the sale voucher fails after the file is written, importing again says 'nothing was posted again' and the sale is never posted (blocker); G10-P6 a cost line of '12,000' with no description is dropped on save (blocker); G10-P8 'From Booking' can do nothing at all, with no spinner or message (blocker); G10-P5 'Save File' failures are silent.
- **What is good:** Delete asks first with an honest message; the toolbar already wraps; booking import can be repeated without posting twice.
- **Direction (from the group report):** List page with header (title, 'From booking' secondary, 'New file' primary), KPI strip (Sell / Cost / Margin for the filter), status segment plus search, table/cards; skeleton and error states from the bookingFiles stream.

<details><summary>Entries (4)</summary>

G10-S14 File Costing, G10-S15 Create file from booking, G10-S16 New Booking File / File &lt;file no>, G10-S17 Delete file &lt;file no>?

</details>

#### Service Costing

**2 entries, 1 dialog · problems: 0 blocker, 2 major, 3 minor** · inventory rows: [G11](audit/INVENTORY.md#g11--accounting--invoices-statements-journal-reconciliation-finance-admin) · report: [G11](audit/G11-finance-documents.md)

- **Purpose:** Record the private back-end cost of each package and service rate so margins can be reported.
- **Main button today:** none on the page; 'Save Costing' in the 'Costing — &lt;item>' dialog (G11-S12)
- **Worst problems:** G11-P6 'No packages or rates found.' while loading or refused; G11-P7 the margin summary adds every selling price but only the costed items' costs.
- **What is good:** Nothing specific recorded for this screen.
- **Direction (from the group report):** A searchable table (Item, Type, Sell, Cost, Margin, Margin %) with a costed/uncosted filter and a correct summary; row opens the costing editor. Same providers and saveDoc('serviceCosts').

<details><summary>Entries (2)</summary>

G11-S11 Service Costing, G11-S12 Costing — &lt;item>

</details>

#### Reports & Statements

**3 entries, 2 dialogs · problems: 0 blocker, 2 major, 0 minor** · inventory rows: [G10](audit/INVENTORY.md#g10--accounting--core-finance-screens) · report: [G10](audit/G10-finance-core.md)

- **Purpose:** A grid of fifteen report cards (P&L, Balance Sheet, Trial Balance, Cash Book, Bank Book, sales, profit, aging, outstanding).
- **Main button today:** none: each of fifteen report cards opens a report
- **Worst problems:** G10-P1 reports are a one-time snapshot that treat 'not loaded' or 'failed' as empty books and never refresh; G10-P31 report date limits do not match voucher date limits (owner question BF-39).
- **What is good:** Nothing specific recorded for this screen.
- **Direction (from the group report):** Reports index grouped by purpose (Financial statements / Sales / Profit / Receivables & payables), each opening a full report page with its own date range and export toolbar.

<details><summary>Entries (3)</summary>

G10-S21 Reports & Statements, G10-S22 Report date range picker, G10-S23 Report dialog (title per report, e.g. 'Trial Balance', 'Profit & Loss (1 Dec 26 – 3 Dec 26)')

</details>

#### Tax & Charges

**5 entries, 3 dialogs · problems: 1 blocker, 2 major, 4 minor** · inventory rows: [G11](audit/INVENTORY.md#g11--accounting--invoices-statements-journal-reconciliation-finance-admin) · report: [G11](audit/G11-finance-documents.md)

- **Purpose:** Set the live tax and discount percentages and named extra charges used by the booking calculator.
- **Main button today:** Save
- **Worst problems:** G11-P1 a mistyped 'Tax %' or 'Discount %' is saved to live pricing as 0 under 'Saved — live now.' (blocker); G11-P60 'CUSTOM CHARGES' are saved but no code charges them (owner question BF-43); G11-P47 two save models on one page.
- **What is good:** The tax posting repair runs a dry run first, states the consequence in plain words, asks, then shows the result in place.
- **Direction (from the group report):** A settings page with one form card (Tax %, Discount %, charges table) and one save model with inline number validation; the tax-repair card moves to a separate 'Maintenance' panel. Same saveSettings('pricing').

<details><summary>Entries (5)</summary>

G11-S13 Tax & Charges, G11-S14 New Charge / Edit Charge, G11-S15 Remove charge?, G11-S16 Tax posting repair, G11-S17 Move Rs &lt;amount> out of Sales?

</details>

#### Document Branding

**1 entry, 0 dialogs · problems: 0 blocker, 0 major, 1 minor** · inventory rows: [G11](audit/INVENTORY.md#g11--accounting--invoices-statements-journal-reconciliation-finance-admin) · report: [G11](audit/G11-finance-documents.md)

- **Purpose:** Set the wording printed on invoices, receipts, statements and quotations (terms, footers, signature label, validity).
- **Main button today:** Save
- **Worst problems:** One minor problem only; G11-P8 (listed under Shared) is that this screen and Tax & Charges appear in every Accounts user's sidebar but open only for the Super Admin.
- **What is good:** Helpful helper text on each field.
- **Direction (from the group report):** A settings page split into three cards (Invoices & receipts, Quotations, Footer on every PDF) with a sticky save bar and an unsaved-changes guard. Same saveSettings('docs'); PDF layouts untouched.

<details><summary>Entries (1)</summary>

G11-S18 Document Branding

</details>

#### Finance Users

**2 entries, 1 dialog · problems: 0 blocker, 4 major, 3 minor** · inventory rows: [G11](audit/INVENTORY.md#g11--accounting--invoices-statements-journal-reconciliation-finance-admin) · report: [G11](audit/G11-finance-documents.md)

- **Purpose:** List accounts-department staff who have finance roles and permissions, and add or change them.
- **Main button today:** Add Finance User
- **Worst problems:** G11-P62 7 of the 14 permissions offered are checked nowhere; G11-P42 'Account enabled' off changes nothing; G11-P41 the header overflows on a phone; G11-P43 'No finance sub-users configured yet.' while loading.
- **What is good:** Nothing specific recorded for this screen.
- **Direction (from the group report):** A people table (email, role, permissions count, status) with 'Add finance user' as the one primary button and the two-step explanation as an inline help panel. Same saveDoc('financeUsers').

<details><summary>Entries (2)</summary>

G11-S19 Finance Users & Permissions, G11-S20 Add Finance User / &lt;email>

</details>

### MANAGE

#### Website Content

**17 entries, 5 dialogs · problems: 1 blocker, 7 major, 5 minor** · inventory rows: [G13](audit/INVENTORY.md#g13--packages-services-visas-group-tickets-site-content-and-csv-import) · report: [G13](audit/G13-catalog-content.md)

- **Purpose:** Edit customer-facing website content in ten tabs: Reviews, FAQs, Offers, News/Blog, Airlines, Booking Docs, Pricing, AI Bot, Hero, Contact & Footer.
- **Main button today:** unclear: 'Add' or 'Save' depending on the tab
- **Worst problems:** G13-P21 the website-assistant switch is shown to content editors whose change the database refuses, silently (blocker); G13-P20 four settings tabs open for content editors but save only for the Super Admin; G13-P9 delete and show/hide give no result message; G13-P48 a failed list shows a database collection name.
- **What is good:** Every delete asks first; dialogs stay open with the reason when a save is refused; lists show the shared skeleton.
- **Direction (from the group report):** Split into a 'Website lists' area (Reviews, FAQs, Offers, News, Airlines, Booking documents) sharing one list pattern, and a 'Website settings' area (Homepage headline, Contact & footer, Booking calculator, Assistant) shown read-only with a note to non-Super-Admins. Same collections and settings documents.

<details><summary>Entries (17)</summary>

G13-S19 Website Content, G13-S20 Reviews (tab), G13-S21 New Review  (edit: Edit Review), G13-S22 FAQs (tab) and New FAQ / Edit FAQ dialog, G13-S23 Offers (tab) and New Offer / Edit Offer dialog, G13-S24 News/Blog (tab) and New Post / Announcement dialog, G13-S25 Airlines (tab), G13-S26 New Airline  (edit: Edit Airline), G13-S27 Booking Docs (tab) and New Required Document / Edit Required Document dialog, G13-S28 Pricing (tab) — Booking price calculator, G13-S29 AI Bot (tab) — Assistant on the website / Automation rules, G13-S30 New Rule  (edit: Edit Rule), G13-S31 Hero (tab) — Homepage hero text, G13-S32 Contact & Footer (tab) — Contact, footer & socials, G13-S33 Content list (generic: Add button, rows with Hide from site / edit / delete icons), G13-S34 Delete this item?, G13-S35 Generic form dialog (New FAQ, New Offer, New Post / Announcement, New Rule)

</details>

#### User Management

**7 entries, 5 dialogs · problems: 2 blocker, 7 major, 6 minor** · inventory rows: [G14](audit/INVENTORY.md#g14--staff-settings-emailai-setup-and-google-sheets) · report: [G14](audit/G14-people-settings-integrations.md)

- **Purpose:** List every staff login, search it, create accounts and reach each person's editor and row actions.
- **Main button today:** Create User
- **Worst problems:** G14-P1 re-creating a deleted user shows a temporary password that does not work (blocker; owner question BF-52); G14-P2 a failed save in the user editor is silent and can leave a half-created login (blocker); G14-P3 'Suspend' acts on one click; G14-P5 choosing a permission preset silently wipes the ticked permissions; G14-P7 the delete confirmation tells office staff to use the Firebase console.
- **What is good:** Delete asks first; a password reset reports success only when it worked; the phone number is checked inline; Department Admins can grant only permissions they hold.
- **Direction (from the group report):** Standard people list: page header with count and one primary 'Add staff member', search + department/status filters, a responsive table (cards on phone) with a status column and a row overflow menu; separate 'no staff yet' from 'no match for this search'. Same Firestore staff writes and Auth calls.

<details><summary>Entries (7)</summary>

G14-S1 User Management, G14-S2 User row (name, department, role, status pills, row icons), G14-S3 Apply department defaults, G14-S4 Delete &lt;email>?, G14-S5 Create development test users?, G14-S6 Create User / Edit &lt;email>, G14-S7 User created

</details>

#### WhatsApp Templates

**2 entries, 1 dialog · problems: 0 blocker, 5 major, 4 minor** · inventory rows: [G07](audit/INVENTORY.md#g07--vendor-pipeline-new-request-dialog-procurement-settings-and-messaging-setup) · report: [G07](audit/G07-procurement-support-messaging.md)

- **Purpose:** The wording of the WhatsApp message staff receive for each of twenty kinds of event, each with an on/off switch and a live preview.
- **Main button today:** Save all templates
- **Worst problems:** G07-P63 a failed load fills every message with the default wording as if it were saved; G07-P64 a failed save shows nothing.
- **What is good:** A live WhatsApp preview bubble for each message.
- **Direction (from the group report):** A two-pane editor: the list of events on the left (name, on/off, 'edited' marker), the selected message on the right with insert-placeholder chips and the phone preview. A sticky bar appears when there are unsaved changes ('3 unsaved changes — Save / Discard'). Same settings/waTemplates document.

<details><summary>Entries (2)</summary>

G07-S14 WhatsApp Templates, G07-S15 Reset all templates?

</details>

#### Vendor WA Templates

**4 entries, 3 dialogs · problems: 0 blocker, 6 major, 10 minor** · inventory rows: [G07](audit/INVENTORY.md#g07--vendor-pipeline-new-request-dialog-procurement-settings-and-messaging-setup) · report: [G07](audit/G07-procurement-support-messaging.md)

- **Purpose:** The list of approved WhatsApp message templates used for supplier messages, with a check of which service and event has one and whether Meta has approved it.
- **Main button today:** Register template
- **Worst problems:** G07-P49 'Save' has no error handling or busy state; G07-P51 rows break at phone width; G07-P52 six unlabelled 16px icons per row.
- **What is good:** A coverage check that shows which service and event has a template; the reason line on the row; skeleton and 'Try again'.
- **Direction (from the group report):** A page header with one primary button ('Add template') and an overflow for 'Create missing templates' and 'Check all'; a coverage grid (events down, services across) that shows gaps at a glance; a table of templates with one clear status per row and a row menu (Preview, Check, Send test, Copy ID, Edit, Delete); results shown in place, not in a snackbar. Same collection and gateway actions.

<details><summary>Entries (4)</summary>

G07-S10 Vendor WhatsApp Templates, G07-S11 Register template / Edit template, G07-S12 Template preview, G07-S13 Delete this template?

</details>

#### Twilio / WhatsApp Setup

**2 entries, 1 dialog · problems: 0 blocker, 4 major, 4 minor** · inventory rows: [G07](audit/INVENTORY.md#g07--vendor-pipeline-new-request-dialog-procurement-settings-and-messaging-setup) · report: [G07](audit/G07-procurement-support-messaging.md)

- **Purpose:** Where the owner stores the WhatsApp provider's account details and the sending number, sends a test message and reads a setup guide.
- **Main button today:** Save to secure vault
- **Worst problems:** G07-P73 'not configured' is shown while loading or when the load fails; G07-P74 'WhatsApp is armed' only means credentials were saved once; G07-P72 every save asks for both secret values again; G07-P76 a half-failed save prints the raw error.
- **What is good:** The test verdict is printed inside its card; the sender-change confirmation shows the old and new sender.
- **Direction (from the group report):** A 'WhatsApp connection' page built from one shared connection-card pattern: a status header (Connected / Not connected / Checking…, sending number, whether WhatsApp is switched on company-wide), a 'Send test message' button with its result underneath, a 'Replace account details' form with inline validation, a separate 'Owner's WhatsApp number' field that saves on its own, and the setup guide collapsed behind 'How to set this up'. Same vault and settings writes.

<details><summary>Entries (2)</summary>

G07-S16 Twilio / WhatsApp Setup, G07-S17 Change the WhatsApp sender?

</details>

#### Email & AI Setup

**5 entries, 0 dialogs · problems: 0 blocker, 0 major, 9 minor** · inventory rows: [G14](audit/INVENTORY.md#g14--staff-settings-emailai-setup-and-google-sheets) · report: [G14](audit/G14-people-settings-integrations.md)

- **Purpose:** Store the company mailbox and the AI key in the write-only vault and show whether the server is using them.
- **Main button today:** Save to secure vault (twice, one per panel)
- **Worst problems:** Nine minor problems only (wording, layout, small validation gaps).
- **What is good:** Secrets go into a write-only vault; a live server status strip; the email test result shows in place.
- **Direction (from the group report):** Integrations page with a status header (Email: Connected via company mailbox / Fallback; AI reading: On / Off), then two setup cards each with its own clear Save and a Test button, technical fields behind 'Advanced'. Same saveSecret/saveSettings/testEmail/healthz calls.

<details><summary>Entries (5)</summary>

G14-S16 Email & AI Setup, G14-S17 Live server status, G14-S18 COMPANY MAILBOX (SMTP), G14-S19 AI TICKET EXTRACTION, G14-S20 HOW DELIVERY CHOOSES A CHANNEL

</details>

#### System Logs

**5 entries, 0 dialogs · problems: 0 blocker, 4 major, 5 minor** · inventory rows: [G02](audit/INVENTORY.md#g02--dashboard-home-crm-insights-system-health-logs-and-delivery) · report: [G02](audit/G02-dashboard-insights-system.md)

- **Purpose:** Read-only record of emails, Google Sheets actions, staff alerts and the office WhatsApp queue, with a 'Failures only' filter.
- **Main button today:** none: a read-only view
- **Worst problems:** G02-P32 anything that has not failed gets a green tick, including 'running', 'queued' and 'HELD'; G02-P33 'Failures only' hides some rows drawn in red; G02-P34 only the newest 120 records, with no 'load older', search or date filter; G02-P35 tab names and rows in system vocabulary.
- **What is good:** Loading, no access and empty are told apart properly (skeleton, plain error, 'Try again'); staff phone numbers are masked.
- **Direction (from the group report):** One log page with plain tab names, a status pill per row (Sent / Waiting / Held / Failed), search and date filter, 'Showing latest 120 · Load older', technical detail collapsed.

<details><summary>Entries (5)</summary>

G02-S21 System Logs, G02-S22 EMAIL (System Logs tab), G02-S23 GATEWAY JOBS (System Logs tab), G02-S24 NOTIFICATIONS (System Logs tab), G02-S25 INTERNAL QUEUE (System Logs tab)

</details>

#### Settings

**10 entries, 2 dialogs · problems: 0 blocker, 15 major, 16 minor** · inventory rows: [G01](audit/INVENTORY.md#g01--console-shell-sign-in-navigation-sidebar-top-bar-notifications) · [G07](audit/INVENTORY.md#g07--vendor-pipeline-new-request-dialog-procurement-settings-and-messaging-setup) · [G14](audit/INVENTORY.md#g14--staff-settings-emailai-setup-and-google-sheets) · report: [G01](audit/G01-shell-navigation-login.md) · [G07](audit/G07-procurement-support-messaging.md) · [G14](audit/G14-people-settings-integrations.md)

- **Purpose:** One long page of six unrelated cards: logo, bank details, currency rates, notifications, tracking, and a 'Coming next' note.
- **Main button today:** none for the page; five of the six cards have their own save or upload button
- **Worst problems:** G14-P22, G14-P23 and G14-P55 three cards let 'Save' write blanks over real bank details, tracking IDs and the CEO WhatsApp number before or after a failed load; G14-P15 and G14-P18 failed saves are silent; G07-P93 'Reset all to defaults' then any other change resets nothing; G01-P44 the notification matrix cannot be used on a phone; G14-P25 'Reset to default' throws away the logo on one click.
- **What is good:** Marketing & Tracking confirms a save only after reading it back from the server; the muted-events chips say 'MUTED' / 'on' in words.
- **Direction (from the group report):** Settings shell with a left (or top on phone) sub-navigation: Branding, Payment details, Notifications, Website tracking, Currency; each sub-page has its own header, one Save in a sticky footer and an unsaved-changes guard. Same Firestore settings docs.

<details><summary>Entries (10)</summary>

G01-S23 Notification events, G07-S18 Notification events, G14-S8 Settings, G14-S9 Brand Logo, G14-S10 Bank Transfer Details, G14-S11 Currency Rates, G14-S12 WhatsApp & Push Notifications, G14-S13 Muted-events warning banner, G14-S14 Marketing & Tracking, G14-S15 Coming next

</details>

### Shared pieces used by many sections

#### Shared

**24 entries, 13 dialogs · problems: 3 blocker, 21 major, 14 minor** · inventory rows: [G01](audit/INVENTORY.md#g01--console-shell-sign-in-navigation-sidebar-top-bar-notifications) · [G02](audit/INVENTORY.md#g02--dashboard-home-crm-insights-system-health-logs-and-delivery) · [G04](audit/INVENTORY.md#g04--quotations-list-quotation-bookings-masters-pdf-actions-and-vouchers) · [G10](audit/INVENTORY.md#g10--accounting--core-finance-screens) · [G11](audit/INVENTORY.md#g11--accounting--invoices-statements-journal-reconciliation-finance-admin) · [G13](audit/INVENTORY.md#g13--packages-services-visas-group-tickets-site-content-and-csv-import) · report: [G01](audit/G01-shell-navigation-login.md) · [G02](audit/G02-dashboard-insights-system.md) · [G04](audit/G04-quotations-list-bookings-vouchers.md) · [G10](audit/G10-finance-core.md) · [G11](audit/G11-finance-documents.md) · [G13](audit/G13-catalog-content.md)

- **Purpose:** shared dialogs, menus and widgets that open from many sections (voucher form, party forms and ledgers, invoice form, import wizard, PDF actions).
- **Worst problems:** G11-P61 the invoice form saves 85,000 as 0 (blocker); G10-P4 the voucher form's cash or bank box can show one account while the voucher posts to 'cash' (blocker); G13-P1 the import template downloads as .xlsx but the import accepts only .csv (blocker); G04-P52 and G10-P15 raw exception text in messages; G04-P53 the voucher opens in a new tab only after a wait, which browsers may block; G10-P58 one click outside a finance form, or Esc, discards everything typed; G02-P4 in dark mode the dashboard cards stay white under near-white text.
- **What is good:** The shared table (search, sort, column chooser, bulk select, export, quick view), the shared skeleton with 'Try again', the shared confirmation dialog and the import preview that lists every bad row by number.
- **Direction (from the group reports):** build each once as a shared component (money input, guarded save, confirmation, table) and use it everywhere; see section 6.

<details><summary>Entries (24)</summary>

G01-S22 Layout helpers (AdaptiveRow, DualPane, ResponsivePage, MoneyText), G02-S11 KPI card (DashboardKpiCard), G02-S12 Dashboard panel (DashboardPanel), G02-S13 Section header (DashboardSectionHeader), G02-S14 Progress bar (DashboardProgressBar), G04-S17 Stored-PDF actions (Preview PDF / Print PDF / Download PDF / WhatsApp / Copy link / Email), G04-S18 PDF actions (compact menu), G04-S19 Issue-and-open voucher (snackbar 'Voucher &lt;number> for &lt;subject>'), G04-S20 &lt;subject> is not ready for a voucher, G10-S8 New &lt;voucher type> (e.g. 'New Sale Invoice'), G10-S11 Import customers? / Import vendors?, G10-S12 New Customer / New Vendor / Edit &lt;name>, G10-S13 &lt;party name> — Ledger, G10-S20 &lt;account name> — Ledger, G10-S24 Report table, G10-S26 Voucher date picker, G10-S28 Party search suggestions, G10-S30 Attach document (system file picker), G10-S31 Import file picker (system), G11-S8 New B2C Invoice / Edit &lt;number>, G11-S10 Accounts Admin only, G11-S22 Statement — &lt;party name>, G13-S36 Import &lt;module> (step 1: Sample template / Choose file), G13-S37 Preview — &lt;module title>

</details>

<details><summary>Technical: problems by section, all of INDEX.json</summary>

| Section | Problems |
|---|---|
| Procurement Desk | 10 blocker, 128 major, 72 minor |
| Quotations | 8 blocker, 51 major, 47 minor |
| Booking CRM | 10 blocker, 47 major, 48 minor |
| Shell | 1 blocker, 22 major, 26 minor |
| Shared | 3 blocker, 21 major, 14 minor |
| Marketing Pages | 1 blocker, 17 major, 14 minor |
| Settings | 0 blocker, 15 major, 16 minor |
| Leads & CRM | 2 blocker, 12 major, 14 minor |
| Dashboard | 0 blocker, 8 major, 14 minor |
| Vendor WA Templates | 0 blocker, 6 major, 10 minor |
| User Management | 2 blocker, 7 major, 6 minor |
| Google Sheets | 1 blocker, 4 major, 9 minor |
| Invoices & Receipts | 0 blocker, 7 major, 7 minor |
| Packages & Services | 1 blocker, 10 major, 2 minor |
| Website Content | 1 blocker, 7 major, 5 minor |
| Vouchers | 0 blocker, 6 major, 6 minor |
| File Costing | 3 blocker, 7 major, 1 minor |
| Group Tickets | 2 blocker, 6 major, 2 minor |
| Email & AI Setup | 0 blocker, 0 major, 9 minor |
| Statements | 0 blocker, 5 major, 4 minor |
| System Logs | 0 blocker, 4 major, 5 minor |
| WhatsApp Templates | 0 blocker, 5 major, 4 minor |
| CRM Insights | 0 blocker, 3 major, 5 minor |
| Twilio / WhatsApp Setup | 0 blocker, 4 major, 4 minor |
| Customers | 0 blocker, 2 major, 5 minor |
| Finance Users | 0 blocker, 4 major, 3 minor |
| Tax & Charges | 1 blocker, 2 major, 4 minor |
| Bank Reconciliation | 0 blocker, 4 major, 2 minor |
| Services & Rates | 1 blocker, 4 major, 1 minor |
| Finance Dashboard | 0 blocker, 1 major, 4 minor |
| Journal Entry | 0 blocker, 3 major, 2 minor |
| Service Costing | 0 blocker, 2 major, 3 minor |
| Visas | 1 blocker, 2 major, 2 minor |
| Bank & Cash | 0 blocker, 1 major, 2 minor |
| Chart of Accounts | 0 blocker, 2 major, 1 minor |
| Posting Center | 0 blocker, 0 major, 2 minor |
| Reports & Statements | 0 blocker, 2 major, 0 minor |
| Document Branding | 0 blocker, 0 major, 1 minor |

'Shell' is the console frame; 'Shared' are pieces used by several sections. Vendors has no problem of its own.

</details>

---

## 5. The work flows end to end

From the five flow studies: [FA (sales)](audit/FA-flow-sales.md), [FB (procurement)](audit/FB-flow-procurement.md), [FC (accounts and admin)](audit/FC-flow-accounts-admin.md), [FD (website catalogue and content)](audit/FD-flow-catalogue-content.md) and [FE (campaign pages)](audit/FE-flow-campaign-pages.md). FD and FE were added on 3 December to close the two flows this report first listed as unmapped. All five were read again against the code by a second reviewer, who corrected the study in place (section 11). Where a break has no screen problem number, the flow study's own reference is given (for example "FA F2", "FD F1", "FE-1").

### 5.1 Sales: lead › quotation › send › booking › voucher › payment

The flow is five separate islands (Leads, Quotations, Booking CRM, Invoices, the books) joined by the agent's memory. The console cannot open one section from another with the customer already filled in: each section starts blank and knows nothing about what the agent was just looking at (technical: `admin_dashboard.dart:569`). For one Umrah Full Package from lead to paid, FA counts at least 43 clicks before any service line is entered, 4 sidebar sections and 16 separate surfaces; the customer's name and phone are typed up to 3 times and the price up to 3 times.

**Which quotation server answers is not known from the code.** A setting on the live server chooses between the new quotation engine and the old Google Sheets one; when the setting is not made, the Sheets one answers. The setting is not in the repository, so this audit cannot say which engine is live today. Every blocker FA found holds on both engines except the missing voucher PDF in step 10, which is certain only on the new engine. On the Sheets engine the rate lists in the builder show sample rows marked as samples (BF-103). (Technical: `QUOTATION_ENGINE`, `functions/quotation-native.js:13-18`; `server/app.js:2229-2255`.)

1. **An enquiry arrives (Leads & CRM).** The lead pop-up closes after every small change (FA F14); department, assignee, payment and documents changes fail silently (G12-P2, G12-P20); the status change closes before the save lands (G12-P3).
2. **The agent starts a quotation.** There is no "Create quotation" on a lead; six facts are retyped (FA F5). The first popup breaks on a phone (G03-P27).
3. **The builder.** Step 1 asks again what the popup asked (FA F18). Number boxes silently keep an old value they cannot read (G03-P10); picked rates do not show in the boxes (G03-P9); lines on hidden steps still count in the price (G03-P12, owner question BF-03).
4. **Autosave and restore.** One slot per staff name, overwritten by a new quotation or by Duplicate (G03-P3, G04-P5); "Discard draft" acts on one click (G04-P6); edits to a saved quotation are never autosaved and leaving is not guarded (G03-P4).
5. **Save.** A correction gets a new number, and so does a second press of "Save quotation" in the same sitting, because the button stays on after a save; this happens on both quotation engines (G03-P1, BF-01). The save result shows only on the last step (G03-P2). Document title, remarks, agent and agent code are never saved (G03-P44, BF-69).
6. **Preview, print, download.** Language and theme are chosen on the last step, after the payments form (FA F16). "Preview", "Print" and "Download" do the same thing (G04-P14).
7. **Send to the customer.** WhatsApp and Email from the list open with no recipient (G04-P58). Sending does not mark the quotation Sent (FA F7), and the "Sent to customer" tile counts something different from what it opens (G04-P7).
8. **Follow-up and expiry.** "Valid until" is a fixed sentence, not a date (G03-P36, BF-07).
9. **The customer accepts.** Choosing Confirmed, Partially Paid or Fully Paid creates a booking number at once, with no confirmation (G03-P8). That booking lives in a second register the Booking CRM never sees (G04-P40, FA F2).
10. **Vouchers.** One click issues a numbered voucher with no confirmation (G04-P30); on the new quotation engine no voucher PDF can be opened at all, and on the Sheets engine only if the Sheets system sends a PDF link back, which the code here cannot show (G04-P31, BF-100); the list of vouchers issued vanishes when staff leave the tab (G04-P29); a slow request is reported as a connection error, inviting another press and another number (G04-P59, BF-08).
11. **Payment.** Payments typed in the builder reach no invoice, receipt or ledger (G03-P37, BF-02). The invoice is retyped from scratch (FA F10). "Raise invoice" from a booking is never linked back (G08-P2). An invoice price typed as 85,000 is saved as 0 (G11-P61). Invoices raised by sales staff are never posted to the books and nothing lists them (FC A1, BF-22). "Mark paid › receipt" always takes the full balance (G11-P16, BF-24). For a sales agent outside Accounts it does not work at all: it posts to the books first, which the rules in the repository allow only Accounts to do, so the button ends in a red "… not marked paid" message and the invoice stays unpaid. The agent who ran the whole sale cannot record the payment (FA F31, BF-22; the live rules may differ, section 3). (Technical: `admin_providers.dart:1822-1833`, `firestore.rules:736-748`.)
12. **Close the lead.** "Convert to booking" marks the lead Won, except when staff leave with "Done" after "Save & New" or "Save & Duplicate" (G08-P60).

**Hand-offs that exist and must be kept:** lead › Booking CRM booking ("Convert to booking"), lead › invoice ("Create invoice"), quotation booking › "Open quotation" and "Issue voucher", invoice › "Mark paid › receipt" (today it works only for Accounts; for sales agents it fails, step 11), the voucher picker, autosave with "Continue where you left off". **Hand-offs FA recommends making one click:** create quotation from a lead; after save, "Send on WhatsApp" that also marks it Sent; "Customer accepted" with a confirmation that shows the booking created; issue voucher there; raise an invoice prefilled from the quotation; record payment on the invoice; every record linking to its relatives.

### 5.2 Procurement: request › suppliers › quotes › approval › booking › issue › voucher

One request passes 14 hand-offs and 4 screens; after it appears on the desk, the request dialog is the whole working surface (FB).

1. **A request arrives (New request).** Unless staff choose not to contact suppliers, the form says the request "fans out to the … suppliers now", whatever the owner's switches say (G07-P91, G07-P92). A half-saved request reads "Could not save" and gets raised twice (G07-P2); the "did NOT reach Leads & CRM" warning is usually lost (G07-P1). Enquiries and bookings sent from the live website, mavensflytravel.com, never reach this desk: the website saves them as enquiries and bookings, which the server sends to suppliers itself, while the desk lists only requests typed here or sent from the old storefront and campaign pages. They do appear in Leads & CRM, but none of the desk's compare, approve, quote and issue steps applies to them (FB step 1b; the live website is a separate site, BF-123; your decision BF-160). Where the suppliers' replies to them end up was not followed.
2. **It appears on the desk.** The page does not scroll at phone width (G05-P9); two search boxes on one tab (G05-P13); zeros everywhere while loading (G05-P10).
3. **Sent to suppliers.** The send preview checks only that a supplier is active, is in the automatic send and covers the service. The server also stops at a set number of suppliers (5 unless changed, or the campaign's own limit), keeps Backup suppliers in reserve and follows the campaign's routing, so the preview can name suppliers who get nothing. When the preview finds nobody, Send is switched off, even for a campaign whose own suppliers the server would use (FB step 3a). Correctly connected suppliers show as "NOT CONFIGURED" (G06-P52); "Sync all vendor sheets" does nothing for them (G05-P8). "Refresh this row in the vendor sheets (no messages sent)" can no longer be reached (G05-P20).
4. **Quotes come back.** "Sync this sheet now" reports "Synced 0 quotations" for current suppliers (G06-P46).
5. **Compare and approve.** Approval is a chain of browser saves that stops at the vendor bill for anyone outside Accounts, with a false message and nothing to retry with (G06-P1, G06-P2, BF-10). It also emails the customer, sends the customer a WhatsApp, and marks every supplier who was asked as won or lost in their sheet. By default the WhatsApp waits 15 minutes and is not sent at all if the customer opens the email first; a customer with no email address gets it at once. The confirmation says none of this, and for staff outside Accounts it all still happens although the screen has just said "nothing was changed" (FB step 5c, friction 1 and 2; by the rules in the repository). An approval cannot be undone on screen (G06-P87). Approving a different supplier later rewrites the one bill already in the books to the new supplier, amount and today's date, even if Accounts has paid it, and a bill Accounts voided silently stops the new one (BF-11). The success message always ends "vendor bill posted", whatever the books did, and three of the saves behind it can fail unseen (BF-10, BF-12). When the screen has no price comparison for the quote, the customer is quoted the supplier's cost with no margin (BF-13). A re-quote can send an internal note to the supplier (G06-P24, G05-P65). "Revise", "Reject", "Reopen" fail silently (G06-P3). Margins may be 0 (G05-P60, BF-19). With auto-send on, the server approves the first quote but leaves the others pending with "Approve" still live, so a later click changes the supplier the customer was already quoted; nothing on the desk shows that a quote was sent, or held, automatically (FB step 5d; BF-15).
6. **The customer is quoted.** The email icon sends at once, with no busy state (G06-P31, G05-P55).
7. **The customer confirms.** Status chips publish to the customer's tracker on one tap (G06-P8). "Set final rate" has no checks; "185000.50" becomes Rs 18,500,050 (G05-P6). It also always moves the request to "Rate selected", so pressing it on a "Confirmed" or "Payment pending" request moves that request back (BF-83).
8. **"Need booking" and "Payment received".** No busy sign for up to two minutes and can be sent twice (G05-P53, BF-17); results appear behind the dialog (G06-P5); a slow job is reported as "failed: Still running … It has NOT failed" (G06-P82). On a request whose suppliers were not asked through the automatic send (for example one quoted through "Copy for vendor sheets"), both buttons fail with "no selected vendor recorded — approve a quotation first", although the approved quote is on screen (FB step 8).
9. **Issued and voucher.** "Open voucher" is offered to staff the server refuses (G06-P81); the voucher tab opens only after a wait that browsers may block (G04-P53).
10. **Booking register.** Nothing on the desk creates a Booking CRM booking (FB step 14).

**Supplier set-up.** "Save" on Edit vendor wipes the sync history (G06-P4); the form says the opposite of the server about services and priority (G06-P79, G06-P80, BF-133, BF-134); a failed "Vendor pipeline" load lets Save wipe the token and addresses (G07-P19). **Keep:** the send dialog's per-supplier result and honest 45-second stop; the approval box; the booking and issued card; the voucher button and its "not ready" list; the vendor form's status strip with seconds; Diagnostics with "Copy report". FB lists eight hand-offs to make one click, starting with "Approve and send to customer" with a preview of every message.

### 5.3 Accounts: bill › collect › pay › close the month

Accounts is 16 entries in ACCOUNTING plus Invoices & Receipts. FC recommends grouping by four jobs, not 17 screens.

1. **Bill (invoice).** A price typed as 85,000 is posted as 0 (G11-P61). An empty name or line does nothing (G11-P13). Invoices raised outside Accounts are saved but never posted, and no screen lists them (FC A1, BF-22). Delete is offered to everyone (G11-P10).
2. **Collect.** Only full-balance "Mark paid › receipt" (G11-P16, BF-24); a sale can be posted six ways and a receipt three ways, and in practice no route checks the others (FC A3, BF-23); the only overlap is by accident, when a visa import row's "Ref" is typed as the invoice number.
3. **Pay and post (vouchers, journal).** "Save Voucher" shows nothing, not even the reference (G10-P11); if a later step fails after the voucher is saved, it says "Voucher failed", and pressing Save again posts the voucher twice under a new MF-VCH number (G10-P3); "Approve" is one silent tap (G10-P7); checks appear behind the dialog (G10-P12); raw error text (G10-P15). A pending journal is reported as "posted" (G11-P64).
4. **Close the month.** Reconciliation: unsigned difference (G11-P3), decimals lost (G11-P4), refused ticks revert silently (G11-P2), no statement date or finish step (FC A6). Statements open on "Visas only" (G11-P31, BF-45) and have no column headings (G11-P30); the visa import posts with no preview (G11-P32). Reports are a one-time snapshot (G10-P1); there are four profit figures and none says which matches the books (G09-P11, FC A10-A13, BF-29). File Costing can lose a sale or a cost line (G10-P2, G10-P6), and its "From Booking" list offers the newest 100 website bookings of any status without showing the status, so a pending or cancelled booking can be picked and its sale posted (FC A11).
5. **Settings that change money.** "Tax %" mistyped is saved live as 0 (G11-P1); custom charges are never charged (G11-P60, BF-43). Finance Users: 7 of 14 permissions are enforced nowhere and "Account enabled" changes nothing (G11-P62, G11-P42).

**Keep and spread** (FC): the tax repair card (dry run, plain consequence, confirm, result in place); the voucher dialog's live currency check; test results shown inside the card; the journal's success page with its reference (its wording fixed first: today it says "posted" for an entry waiting for approval, G11-P64); System Logs telling loading, no access and empty apart.

### 5.4 Admin: sign-in, staff, settings, notifications

1. **Sign-in and first login.** New staff are refused because their email is unverified and told it is a connection problem, with no way to sign out (G01-P1, G01-P38, BF-51); a failed second step of "Set your own password" shows nothing (G01-P2); suspended staff, like new staff, are by the rules shown 'Could not check your access … This is a connection problem', because the database will not let a switched-off account read its own staff record; the 'Awaiting access' card written for them is not reached (G01-P10 needs re-checking against firestore.rules:1008).
2. **Adding a staff member.** Two screens and two permission systems (58 chips, then 14 finance boxes; FC B2). Re-creating a login shows a password that does not work (G14-P1, BF-52); a failed save is silent (G14-P2); a preset wipes the ticks (G14-P5); the delete message sends staff to the Firebase console (G14-P7).
3. **Settings.** Three cards can save blanks over real data (G14-P22, G14-P23, G14-P55); "Reset to default" discards the logo on one click (G14-P25). Three settings reach only the old storefront, not mavensflytravel.com: currency rates feed its "≈" prices, "Card payments" switches "Coming soon" at its checkout, and the Meta Pixel and GTM IDs are loaded only by the Flutter app, which today serves the old storefront and the staff console (BF-123, FC B3).
4. **Notifications.** One WhatsApp event can be switched off in three places (FC item 13); "Reset all to defaults" does not reset (G07-P93); the matrix is unusable on a phone (G01-P44).
5. **"Did it go out?"** is answered in five places (FC item 14). System Logs puts a green tick on anything not failed (G02-P32); DELIVERY says "nothing yet" while loading (G02-P39) and tells staff to press a resend that does not exist (G02-P41).
6. **Google Sheets.** Connect, map and test are three unconnected actions (FC B9); editing a paused connection switches it back on (G14-P40).

### 5.5 Website catalogue and content: package, fare, rate, visa or wording › save › the website

Five sidebar entries (Packages & Services, Group Tickets, Services & Rates, Visas, Website Content) and 38 screens and dialogs (G13-S1 to G13-S38) keep the packages, group fares, service rates, visa fees and the website's words. FD maps 54 steps.

**The decisive fact: none of it reaches mavensflytravel.com** (FD F1, blocker). The live website is 174 hand-written files in a separate repository, with its own prices typed into its own scripts and pages; it reads none of the 13 collections and 4 settings documents these screens write, at no time and by no button. The screens promise the opposite: "Everything here shows live on the public site", "customers see changes instantly", "Saved — live now.", "It disappears from the public website immediately." The edits reach only the old Flutter storefront, which still answers at mavensfly.web.app, mavensfly.firebaseapp.com and on the console's own address (for example admin.mavensflytravel.com/umrah-packages). A booking made on the live site carries the live site's own typed price, so it can arrive in the console at a price the console no longer shows. **Before the redesign draws any "Publish" button, you decide which website should show what staff save here** (BF-123, widened by FD: add a publish step, label these screens internal only, or retire them).

1. **Change a price.** The editors read a typed number in four different ways. A rate typed "32,000" is saved as PKR 0 under "Rate saved." (G13-P2); a group fare or seat count typed with a comma becomes 0, and 0 seats turns the group Sold Out (G13-P3); a visa tier keeps only the digits, so "32000.50" becomes PKR 3,200,050 and "TBC" becomes PKR 0 (FD F4, BF-146); package and rate editors accept a minus price, group tickets have no "Save with no price?" guard, and the package import writes a 0 price without asking (FD F15, BF-150). On the old storefront one zero price becomes the homepage "from" price for its whole category (FD F5, BF-147).
2. **Save.** Package Save fails with no message for the roles that are offered the editor but may not save (G13-P4). "New Visa" with an address already in use silently replaces that visa (G13-P25).
3. **Show, hide, reorder, delete.** Most row actions give no result message (G13-P6, G13-P7, G13-P9, G13-P10). The group-ticket eye and the "Assistant on the website" switch are shown to people the rules refuse, and do nothing (G13-P8, G13-P21). A hidden visa or news post still opens by its link, and renaming a news post breaks links already shared (FD F13, BF-148). Reorder works inside the current filter and new items all get position 0 (FD F7). There is no undo and no record of the old value (FD F8). "Reset to defaults" deletes a hand-made visa (G13-P26, BF-73).
4. **Many items at once.** The import template is .xlsx but only .csv can be picked (G13-P1). Re-importing adds duplicates instead of updating prices, and the old price stays beside the new one (G13-P17, G13-P18, FD F6).
5. **Website words and settings.** "Office address" is saved and read by nothing (FD F2, BF-145). The WhatsApp number has no check and, on the old storefront, re-points every WhatsApp button (FD F3). The four settings tabs open for content editors, but only the Super Admin can save (G13-P20); a mistyped percent saves 0 (G13-P22). Publishing the first review, FAQ, airline or booking document replaces every built-in one, and hiding the last brings them all back (FD F14, BF-149).
6. **The seed buttons.** "Import website content" and "Sync website content" publish sample group fares (40 seats, no dates) to the old storefront (G13-P14, G02-P2, BF-74); they never overwrite real data (KP-144).
7. **Knock-on.** Service Costing reads these selling prices, so a rate saved as 0 shows a selling price of 0 there (FD F10).

**Keep** (KP-135 to KP-144): the per-row brochure and fare-sheet PDFs, the Group Tickets KPI strip, cost hidden from staff without the cost right, seats following status, the "Save with no price?" guard, delete confirmations, the import preview, the fixed visa address, the gates that match the rules, and the seed's never-overwrite rule. **Hand-offs FD recommends making one click**, once BF-123 is answered: "Publish to website" with a status per item (draft, on the website, changed since published); one money box everywhere that shows the number it understood; "Preview on the website"; "Update prices from file" with old and new prices side by side; "Undo" on show, hide, reorder and delete; one labelled assistant switch; "Mark sold out"; seed per section; and an office address that either drives the footer or is removed.

### 5.6 Campaign pages: create › route › save › publish › leads › results › pause

One sidebar entry, "Marketing Pages": one card per campaign (G12-S19) and a pop-up editor of about sixty fields (G12-S23) with the supplier routing and the form questions (G12-S24 to G12-S28). The enquiries then live in Leads & CRM and the results in CRM Insights, and nothing links the three (FE-11). FE maps 14 steps (E1 to E14).

1. **New campaign.** It opens on the Saudi promo's headline and fares (FE-5, BF-157). Dates are typed as text in two formats (G12-P16); labels are developer words ("Slug", "H1", "ISO date-time", G12-P15). "Cancel" throws the whole editor away without asking, and there is no autosave (G12-P6).
2. **Routing and questions.** An editor opened before the routing has loaded may save blank routing over the real one (FE-8, possible). "Back to the default" does not reset saved questions (FE-3). On air-ticket campaigns, the default type and the live Saudi page, the question editor changes nothing on the page (FE-4, BF-155).
3. **"Save draft".** On a live campaign most edits go public at once (fares, booking window, headline, terms, FAQ, questions, dates, search settings), under "Saved as draft — verified on the server. Publish from the card when ready" (FE-1, blocker, BF-151). A Save from an editor opened before a colleague's Pause or Publish puts the old status and wording back (FE-13).
4. **Preview and publish.** There is no draft preview: "Preview" opens the public page (G12-P44). A live campaign cannot publish changes without being paused first (G12-P4, blocker, BF-91).
5. **Pause, archive, copy, seed.** Pause and Archive are one click on a paid-ads page (G12-P5) and do not take the page off when "Booking OPENS at" is still in the future; a never-published draft with such a date is public by its link (FE-2, blocker, BF-152). "Create Saudi Promo campaign" on an empty filter overwrites the live Saudi page (G12-P1, blocker, BF-75). Duplicate drops the edited questions, and the routing too when it cannot read it (FE-14, BF-159).
6. **A visitor sends the form.** The visitor is told "received" before the lead is written to Leads & CRM, and a failed write is ignored (FE-7, blocker). With "Notify the team" off and no supplier routing nobody is told (FE-9, BF-156); a campaign enquiry held on the Procurement Desk notifies nobody even with it on (FE-12, possible, BF-158).
7. **Leads and results.** Leads are filed under the page headline, not the campaign, so a renamed headline splits a campaign and a shared one merges two (FE-6, BF-153). The card and CRM Insights give two different "leads" and two different "conversion" figures (FE-10, BF-112, BF-154). Totals count only the newest 250 (G02-P23, BF-79). Lead changes fail silently (G12-P2, G12-P20).

**Keep** (KP-130, KP-131, KP-132, and on the leads side KP-124 to KP-127 and KP-129): the page-content draft kept apart from what is published, the Publish confirmation that names the campaign and dates, the server-acknowledged Save with read-back, Duplicate asking for the new address, locked question keys, the fare-mismatch hint, the lead performance arithmetic and its exports. **Hand-offs FE recommends making one click:** card › "Leads (N)"; lead › "Create quotation" prefilled with the campaign answers; "Publish changes" with a before-and-after summary, and a "Save draft" that is really a draft; "Preview draft"; card › "Results"; lead › "Open campaign"; card › "Supplier requests"; "End now" and "Extend to"; "Start from" a chosen campaign or a blank page.

---

## 6. Problems that repeat across the console

Counts by problem type come from INDEX.json (`counts.by_category`). Where a pattern cuts across types, the count is a text search over the 855 problems, stated in the technical note below, or a count from a cited study. Each pattern lists three representative problems.

| Pattern | How many | Three examples |
|---|---|---|
| **Saves and actions that fail with no message.** The screen does not wait to hear whether the save worked, or never checks; or the result appears behind the open window, where nobody sees it. | 85 problems by text search (18 blocker, 45 major, 22 minor). Problem type "error-state": 113 (15 blocker, 70 major, 28 minor). FC: 18 actions in the accounts and admin screens (among them Save Voucher, Save File, the currency-rate save and the notification-settings save) give no message on success, failure or both. | G08-P5 (service save), G12-P2 (lead changes), G06-P5 (results behind the dialog) |
| **Numbers typed normally are read or saved as 0 or as another number.** Commas, decimals, "%" or a word are not understood, and nothing is said. | 27 problems, read one by one (10 blocker, 9 major, 8 minor). Owner question BF-18 asks for one rule for every money box. | G11-P61 (invoice 85,000 › 0), G08-P3 (refund 25,000 › 0), G13-P2 (website rate 32,000 › 0) |
| **Actions that cannot be undone, with no confirmation.** | Problem type "destructive-confirm": 42 (3 blocker, 32 major, 7 minor). DS2: 11 destructive actions act immediately; 30 confirm, through two implementations and 11 button wordings. | G09-P2 (cost line), G04-P6 (discard draft), G14-P3 (suspend a colleague) |
| **Status words and system words.** Statuses that mean something else, counts that do not match, permission keys and engineering terms on screen. | Type "status-clarity": 117 (3 blocker, 64 major, 50 minor); type "label-jargon": 110 (0 blocker, 39 major, 71 minor). DS2: 223 strings carry technical words, 49 of them on everyday screens. | G02-P32 (green tick on "queued"), G04-P7 ('Sent to customer' counts Sent and Follow-up, but tapping it lists Sent only), G12-P9 ("bookings.update" shown to agents) |
| **Raw error text.** Technical exception text such as `[cloud_firestore/permission-denied]` shown to staff. | 57 problems by text search (3 blocker, 34 major, 20 minor). DS2: 48 of 157 snackbars print the raw exception; the shared helper itself shows `'Failed: $e'` (`admin_ui.dart:769`). | G04-P52, G10-P15, G08-P47 |
| **Narrow screens.** Rows and dialogs that do not fit a phone or a small laptop. | Type "responsive": 77 (2 blocker, 45 major, 30 minor). Of 369 inventory entries, 48 break and 110 are at risk at narrow width (208 fine, 3 unknown). DS2: 26 of 63 UI files have no responsive logic. | G04-P1 (list cannot scroll), G12-P12 (Leads header taller than the phone), G06-P6 (request dialog footer) |
| **Empty, loading and error look the same.** A slow or failed read shows "nothing yet", false zeros, or a blank form whose Save then overwrites real data; a filtered list says the whole list is empty. | Type "empty-state": 20 (1 blocker, 9 major, 10 minor); type "loading-state": 17 (1 blocker, 12 major, 4 minor). DS2: 106 data reads fall back to "empty" silently; 25 places use the designed skeleton and "Try again". GR §5 counts 83 list call sites that turn an error into an empty list. | G02-P39 (DELIVERY says nothing happened), G05-P60 (blank margins saved as 0), G04-P13 (filtered list reads "No quotations") |
| **Dead ends.** A message or button that leads nowhere. | Type "navigation-dead-end": 38 (3 blocker, 25 major, 10 minor). | G08-P1 (status cannot change), G09-P1 (PDF cannot be opened), G02-P41 ("press resend" with no resend) |
| **Two design systems, in practice one plus hand-made values.** | Inventory: 347 entries are marked "old" (the older console kit) and 22 "mixed" (the newer "Mavens Live" look, painted from the same older tokens: DS1 §0.1); none uses the newer token file. Type "consistency": 84 (0 blocker, 33 major, 51 minor). DS2: 29% of visual values are hand-typed. See section 7. | G01-P40 (dark mode drops the console's styling), G02-P4 (white cards under near-white text), G11-P9 (two search boxes, three export buttons) |

<details><summary>Technical: how the cross-cutting counts were made</summary>

- Text search over `quote`, `experience` and `fix` of every problem in `audit/INDEX.json`, case-insensitive.
- Silent failures: `silent|nothing (at all )?is shown|shows nothing|no error handling|fire-and-forget|no try/catch|not awaited|un-awaited|says nothing`.
- Raw error text: `raw (exception|error|text)|\$e\b|Failed: |exception text|\[cloud_firestore`.
- Numbers changed on save: candidates found by searching for `comma|tryParse|unreadable|does not parse|saved as 0|saves 0|stores 0` (30 problems, 24 kept), plus three found by reading the form-validation and error-state problems (G03-P10, G05-P6, G11-P4); each was read and kept only if a typed number is silently read or stored as a different value. The 27 kept: G03-P10, G05-P4, G05-P5, G05-P6, G06-P58, G06-P80, G07-P12, G07-P25, G08-P3, G08-P4, G10-P6, G10-P34, G11-P1, G11-P4, G11-P49, G11-P54, G11-P61, G11-P65, G12-P38, G12-P55, G13-P2, G13-P3, G13-P22, G13-P28, G13-P37, G14-P16, G14-P37.
- A text search over-counts and under-counts at the edges; the problem-type counts are exact.

</details>

**What these patterns mean for the redesign.** Most of them are not screen-by-screen bugs but missing shared parts: one money input that understands "85,000" and refuses words, one guarded save that always reports its result inside the dialog that started it, one confirmation with an Undo where the action can really be undone, one way to show loading, empty, filtered-empty and failed, and one table that collapses to cards on a phone. These shared parts, built once, would deal with the silent saves, the misread number boxes, the missing confirmations, the raw error text, the lists that break on a phone and the empty/loading confusion counted in this table; the status words, technical labels and dead ends still need screen-by-screen wording and routing work. Where the "fix" would change what is stored (for example the comma rule), it waits for your answer to BF-18.

---

## 7. The design system today

From [DS1](audit/DS1-design-system-tokens-components.md) (tokens and components) and [DS2](audit/DS2-design-system-usage-drift.md) (how they are used). DS1 counts over the 84 console files; DS2 over its 63 UI files, so their totals differ slightly.

**In plain words.** The console looks like two systems but is painted from one set of colours and type sizes. The newer "Mavens Live" token file was never connected: nothing uses it. What actually varies is the hundreds of sizes, spacings and widths typed by hand on each screen, and the many home-made versions of the same card, tile, pill and empty message.

**Two kits, and where they drift**
- **The live system** is the older console kit: the `cc` palette over `AppColors`, plus `AppSpace`, `AppRadius`, `AppShadows`, `AppMotion`, `AppType` and the `AppTheme.console` theme. DS2 counts `cc.*` 1,115 uses, `AppSpace.*` 971, `AppType.*` 830, `AppRadius.*` 128.
- **The newer "Mavens Live" tokens** (`lib/features/admin/design/admin_tokens.dart`: `AdminColors`, `AdminSpacing`, `AdminRadius`, `AdminShadow`, `AdminType`) are imported by no file in `lib/` or `test/`: 0 uses (DS1 §0.1, DS2 item 2). Four of its colour pairs fail the contrast rule the build enforces, for example `textTertiary` #98A2B6 at 2.57:1 on white. Its `md`, `lg`, `xl` mean different numbers from the live kit's. Treat it as an unused proposal.
- **Drift:** 29% of visual values are hand-typed (1,241 raw against 3,057 token uses). Two files hold 28% of them: `admin_hotel_desk.dart` (218) and the quotation builder (131). The screens built in the "Mavens Live" redesign (sidebar, top bar, dashboard cards, quotations) are the furthest from any system; the sidebar is 80% raw values (DS2 items 3-4).

**Colour**
- Brand navy #102748 is `ink800`, brand blue #004577 is `ink500`, ice blue #0E7BDA is `gold500` (DS1 §1.1). The "gold" names are a leftover: since the owner directive of 2026-07-07 the gold ramp is blue.
- Ice blue measures 4.32:1 on white, so it cannot carry body text or small white labels. The console's working accent is #0063BE (`gold600`, 5.95:1, 75 uses) and #0052A6 (`gold700`, 58 uses); ice blue is used 9 times (DS1 item 3, DS2 item 22).
- Borders come in two strengths at once: theme-drawn controls at 3.31:1, hand-drawn panels and tables at 1.46:1 (DS1 item 10).
- Dark mode is half built: it is made from Flutter's stock dark theme and loses the console's button, field and dialog settings; dashboard cards stay white under light text (1.16:1) (DS1 item 12, DS2 item 12). Decide: finish it or remove the toggle.

**Type**
- Montserrat for headings, labels, buttons and money; Nunito for body. Weights 400 to 800 of each are bundled; no monospace face is bundled, though one screen asks for one (`admin_wa_vendor_templates.dart:209`) (DS1 item 8).
- The scale is the marketing site's: 12 styles, with `bodySmall` (Nunito 14.5 px) in 503 of 822 calls (DS1 item 6). Sizes are typed by hand 375 times in 28 sizes from 8 to 40 px; 179 are below 12 px and 62 below 11 px (DS2 item 9). The smallest: 8 px (the role under the user name, `admin_topbar.dart:363`), 8.5 px (every status pill, `admin_ui.dart:174`), 9 px (table headers and pager) (DS1 item 7). Screen titles are 19, 22 or 24 px depending on the screen.

**Spacing, radius, motion**
- Spacing steps 2/4/6/8/10/12/16/24/32/48, used mostly as 16 (454) and 8 (357); 253 raw padding numbers remain. Radius 8/12/16/24/32/40/pill. Shadows e1/e2/e3 (DS1 item 9).
- Motion: 110 ms and 160 ms durations exist but only the theme's buttons use them; screens hard-code 160 ms; the motion guard skips the console folder (DS1 item 11).
- Breakpoints: 10 different widths in use and two classes both named `AdminBreakpoints`; 19 different dialog widths (DS1 item 19, DS2 item 24).

**Components**
- Shared and used: `dialogWidth` (70 call sites), `DetailRow` (59), `StatusPill` (45), `runGuarded` (40), `AdminPanel` (29), `StatCard` (25), `AsyncSection` (25), `FilterDropdown` (21), `confirmDialog` (20), `SectionToolbar` (17), `EmptyState` (14), `AppTable` (6 screens). Unused: `AppMeter`, `MoneyText`, `ResponsivePage`, `AdminQuotationButton` (DS1 item 14).
- **Missing entirely:** a shared button, text field, select, dialog frame, tabs, toast, page header or form-validation component. Screens call Material directly: 139 filled, 99 outlined and 155 text buttons, 147 icon buttons, 238 text fields, 112 `showDialog`, about 150 snackbars (DS1 item 15).
- **Duplicates:** 3 card recipes plus 136 hand-drawn boxes, 10 KPI-tile builders, 11 status-pill builders, 6 empty-state builders, 107 dialogs in 3 shells (DS2 item 13).
- Feedback and forms: 157 snackbars, 126 with no success or error colour, 48 printing the raw exception, 0 with Undo; 257 text inputs with 10 validators and 6 inline error texts (DS2 items 6, 8; DS1 counts 253, 11 and 5). 148 icon buttons, 22 without a tooltip, tap targets down to 32 px, 1 semantic label in the whole console (DS2 item 11).
- **The strongest asset is `AppTable`**: search with debounce, sort, column chooser, honest bulk select, export of what is on screen, 50-row pages, quick-view panel at 1180 px and wider, per-session memory. Only 6 screens use it (DS1 item 17).

**Decisions the plan must take first** (DS2 items 21-24, DS1 §9.1): one token source (delete `admin_tokens.dart` or adopt it); one accent blue; a console type scale with real steps at 11, 12, 13, 14 px and a 24 px page title; one set of breakpoints; finish or drop dark mode. DS1's cheapest path: keep `cc` and `AppType` as the engine, add a semantic layer that aliases them, fix the theme once, build about 12 missing components, then move screen by screen.

---

## 8. Ideas worth taking from Linear, Stripe, Notion and HubSpot

From [RS](audit/RS-best-in-class-patterns.md). Verdicts: ADOPT = take as is, ADAPT = take with a MavensFLY change. Each is tied to a console problem it would solve.

| Pattern | Seen in | Verdict (RS §) | Console problem it solves |
|---|---|---|---|
| Every screen and record has its own address; refresh, Back and shared links work | Stripe | ADAPT, owner decides how (§1.6) | G01-P6: the whole console is `/admin`; refresh returns to Dashboard |
| Quick find (Ctrl+K) for customers, phones, numbers, PNRs and sections; pinned and recent items; folding groups | Linear, Notion, Stripe | ADAPT (§1.4), ADOPT (§1.5, §1.2) | G01-P11: 37 entries, no search, no favourites |
| Breadcrumb names the list and the record, not the group | Stripe | ADAPT (§1.3) | G01-P8: the only "where am I" title is squeezed to a few pixels |
| Filter chips that show their value, with "Clear filters"; a filtered-empty message different from a first-use one | Stripe, HubSpot | ADOPT (§2.1, §6) | G04-P13 and G13-P12: a filter with no match says there are no records at all |
| Saved views as tabs | HubSpot | ADAPT (§2.2) | G04-P61: filters reset on every tab switch |
| The number on a tile is the number of rows it opens | Stripe; already right in Booking CRM | ADOPT (§2.7) | G04-P7: "Sent to customer" counts Sent and Follow-up quotations, but tapping it lists only Sent ones |
| Row overflow menu, keeping Open, Edit, Download, Print, WhatsApp and Duplicate one click away | Stripe, HubSpot | ADAPT within the keep rule (§2.5) | G04-P3 and G04-P17: a 560 px action block and a filled button on every row |
| Record header with status and one primary action; facts, activity and related items side by side | HubSpot, Stripe | ADOPT (§3.1, §3.3) | G08-P31: the booking is a 760 px pop-up whose footer offers only a red "Cancel booking" and "Close" |
| Ask before closing a form with unsaved changes | Stripe | ADOPT (§4.5) | G03-P4, G12-P6, G10-P58: Esc or a stray click discards the work |
| Result toast, with Undo when the undo is real | Stripe, Notion | ADAPT (§5.1) | G04-P6 and G09-P2: one-click deletes with no way back |
| Error messages that give the reason and the next step, technical text behind "Details" | Stripe | ADOPT (§5.3) | G04-P52 and G10-P15: raw exception text |
| Progress with elapsed time for long jobs, on the pressed button | Stripe; the builder's "Rendering PDF… (12s)" | ADOPT (§5.4) | G05-P53 and G06-P82: two-minute waits with no sign, then "failed" when it has not |
| Empty, loading and error as three separate states; skeletons | Stripe | ADOPT (§6, §7) | G06-P42 and G02-P39: "No vendors yet" while loading |
| Six status meanings, written as words, at 11-12 px | Stripe, Primer | ADOPT (§8) | G02-P32 (green tick on "queued") and G05-P11 (8.5-9 px status pills) |
| Confirmation proportional to damage: Undo, a named dialog, or type-to-confirm | HubSpot, Primer | ADOPT (§10) | G04-P30 (voucher issued on one click), G14-P3 (suspend on one click) |
| Hide what a role can never open; explain the rest in business words | HubSpot, Stripe | ADOPT (§11) | G12-P9 (permission keys on screen), G11-P8 (sections that lock their own users out) |
| 390 px is a working width: lists become cards, edits open full-screen | Material width classes | ADOPT (§12) | G04-P1, G12-P12: lists that cannot be used on a phone |
| Dark mode only with a full dark set, or no toggle | owner decision | ADAPT (§14) | G01-P40, G02-P4 |

RS's twelve console principles (§16) turn these into rules a designer can apply screen by screen; for example "the number on a tile is the number of rows it opens" and "friction matches damage".

---

## 9. Guardrails the redesign must stay inside

From [GR](audit/GR-guardrails-tests-screenshots.md), the [keep list](audit/KP-keep-list.md) and the request itself.

**Never change** (request): quotation, booking and voucher numbering formats; pricing math; voucher money rules; error codes; any POST /admin/gateway action or payload; the PDF designs and themes (Premium and Simple); the Urdu/English pre-print language gate. UI layer only: not `server/`, `firestore.rules`, `tool/seo`, the public routes or the staff Android app. Brand navy #102748, blue #004577, ice blue #0E7BDA; Montserrat and Nunito; English only.

**Keep, restyled, never removed.** [KP](audit/KP-keep-list.md) merges 404 keep entries into 172 items (Quotation 32, Booking 24, Voucher 7, Procurement 38, Accounts 22, Leads and marketing 11, Catalogue 10, Staff and settings 10, Shell 18). The eight the request names: autosave drafts with restore (KP-001), popup-guided quotation creation (KP-002), the validity indicator (KP-003), PDF themes (KP-008), the Urdu/English gate (KP-009), the list KPI strip (KP-017), per-row Open/Edit, Download, Print, WhatsApp, Duplicate (KP-018), and the voucher picker (KP-057). **64 items have no test protecting them**; they need extra care or a new test.

**Build checks that must stay green** (GR §1):
- *Characters* (`check_glyphs`): only characters present in both Montserrat and Nunito. Safe: `› ‹ » « – — · • … × ≈ ≤ ≥` and curly quotes. Not safe: every arrow (never U+2192, use U+203A "›"), ticks, crosses, stars, the rupee sign, warning and info signs. Use Material icons. Emoji pass the check but need a runtime font download: do not use them.
- *Contrast* (`check_contrast`) reads only `lib/core/design/tokens.dart`, by token name; renaming or removing any of about 45 token names breaks the build. Margins are thin. Ice blue fails for body text and for white labels on an ice-blue button. The newer `AdminColors` palette is not measured at all.
- *Toolbars* (`check_toolbars`) and *dialog actions*: no `Row` with a `Spacer` and two buttons and nothing that can shrink; no `Spacer` or `Expanded` inside any `actions:` list. Both scan text and miss custom button components, so 390 px must also be checked by eye.
- *Motion* (`check_motion`) skips the console folder, so the 100-200 ms "feedback only" rule must be held by hand.
- *Density* (`check_density`) fails today on one line (section 3) and only sees `AppSpace` names; moving to new spacing names would bypass it. Decide to extend or retire it in the same batch.
- *Package consistency*, *route parity* and *page fallback* guard the public site and the shared router; per-screen console addresses must stay inside `/admin` unless the server configuration changes, which is outside the UI layer (`docker/nginx.conf:168-171`, G01).
- Where they run: the server image runs glyphs, contrast, motion, package consistency, toolbars, links and bundle size; the GitHub workflow and `deploy.sh` also run density, dialog actions, glossary, dead fields, vouchers, owner docs, the analyser and the tests. A batch must be green in both.

**Size.** `main.dart.js.br` at most 1,050,000 bytes; 42,989 bytes are left (BL). No new packages or font weights; delete the old visual pieces as the new ones land. The console's own deferred part (394,518 bytes) has no budget yet (owner decision, section 3).

**Byte-locked files.** `tokens.dart` and `typography.dart` are locked by owner directive (2026-07-03), not by a checksum. New tokens go beside them, in a console-only file, unless you approve otherwise (GR item 8, DS1 item 5).

**What the tests pin** (GR §2-3): 35 test files import console code. About 60 exact labels are pinned, including the whole quotation keep list ("Restore draft", "Continue where you left off", "Open / Edit", "Issue voucher", "Preview PDF", "Print PDF", "Download PDF", "Payments & review", "Save quotation"). Widget types are pinned (Material buttons, `PopupMenuButton<String>`, text fields with keys), so new components must wrap the Material widget or the tests must move to keys first. Navigation is pinned by source text in four places, including `check_owner_docs.mjs` and the owner's two instruction documents; one "re-point the pins" change must update them together. 16 rule rigs under `tool/rules/` read console source as text; 13 read `admin_hotel_desk.dart`. Their required strings must be extracted before each file is touched.

**Wire values.** Status, client type, discount type, rate basis and voucher scope are sent to the server as their display labels, so their on-screen wording can only change through a separate display map (G04, FA). Server error codes such as `pii_in_payload` stay; only the words around them change (G02).

**Earlier decisions to honour** (GR §5): a row click peeks, never navigates; Save / Save & New / Save & Duplicate; one export per screen; list state remembered per session only; skeletons, not spinners; permission messages different from connection messages; delete confirmations that name the record; cost and margin hidden in Booking CRM but shown in Procurement. To revisit on purpose: the dropped sidebar search, hidden versus disabled for actions a role cannot use, and the density numbers.

**Screenshots.** No business figure may be invented for screenshots (`test/admin_redesign_golden_test.dart:5-6`); populated screenshots need your approval of obviously sample data (GR item 20).

---

## 10. Appendices

**Group reports** (each a Markdown report and a JSON data file):

- [G01 Console shell: sign-in, navigation, sidebar, top bar, notifications](audit/G01-shell-navigation-login.md) ([data](audit/G01-shell-navigation-login.json)): 23 entries, 45 problems
- [G02 Dashboard home, CRM insights, system health, logs and delivery](audit/G02-dashboard-insights-system.md) ([data](audit/G02-dashboard-insights-system.json)): 30 entries, 50 problems
- [G03 Quotations — creation flow and builder](audit/G03-quotations-builder.md) ([data](audit/G03-quotations-builder.json)): 27 entries, 50 problems
- [G04 Quotations list, quotation bookings, masters, PDF actions and vouchers](audit/G04-quotations-list-bookings-vouchers.md) ([data](audit/G04-quotations-list-bookings-vouchers.json)): 22 entries, 62 problems
- [G05 Procurement Desk (part 1 of 2): desk shell, request queue, registers, diagnostics, margins and the request dialog](audit/G05-procurement-desk-1.md) ([data](audit/G05-procurement-desk-1.json)): 27 entries, 64 problems
- [G06 Procurement Desk (part 2 of 2): request decision area, quotation tiles, VENDORS tab, vendor form, HOTELS tab](audit/G06-procurement-desk-2.md) ([data](audit/G06-procurement-desk-2.json)): 26 entries, 90 problems
- [G07 Vendor pipeline, new-request dialog, procurement settings and messaging setup](audit/G07-procurement-support-messaging.md) ([data](audit/G07-procurement-support-messaging.json)): 20 entries, 97 problems
- [G08 Booking CRM — list, detail, quick add, services](audit/G08-booking-crm-core.md) ([data](audit/G08-booking-crm-core.json)): 23 entries, 63 problems
- [G09 Booking CRM — documents, calendar, costing and reports](audit/G09-booking-crm-docs-calendar-reports.md) ([data](audit/G09-booking-crm-docs-calendar-reports.json)): 15 entries, 42 problems
- [G10 Accounting — core finance screens](audit/G10-finance-core.md) ([data](audit/G10-finance-core.json)): 31 entries, 61 problems
- [G11 Accounting — invoices, statements, journal, reconciliation, finance admin](audit/G11-finance-documents.md) ([data](audit/G11-finance-documents.json)): 30 entries, 65 problems
- [G12 Leads, CRM and marketing pages](audit/G12-leads-marketing.md) ([data](audit/G12-leads-marketing.json)): 30 entries, 60 problems
- [G13 Packages, services, visas, group tickets, site content and CSV import](audit/G13-catalog-content.md) ([data](audit/G13-catalog-content.json)): 38 entries, 49 problems
- [G14 Staff, settings, email/AI setup and Google Sheets](audit/G14-people-settings-integrations.md) ([data](audit/G14-people-settings-integrations.json)): 27 entries, 57 problems

**Indexes made from the group files:** [INVENTORY.md](audit/INVENTORY.md) (one row per screen, 369 rows) · [PROBLEMS.md](audit/PROBLEMS.md) (every problem, blockers first) · [INDEX.json](audit/INDEX.json) (all counts, screens, problems, flags, keep entries and 503 backend calls). Regenerate with `python3 tool/enterprise_audit/admin/aggregate_audit.py` after changing any group file.

**Foundation studies:** [DS1 design-system tokens and components](audit/DS1-design-system-tokens-components.md) · [DS2 design-system usage and drift](audit/DS2-design-system-usage-drift.md) · [GR guardrails, tests and screenshots](audit/GR-guardrails-tests-screenshots.md) · [FA sales flow](audit/FA-flow-sales.md) · [FB procurement flow](audit/FB-flow-procurement.md) · [FC accounts and admin flows](audit/FC-flow-accounts-admin.md) · [RS best-in-class patterns](audit/RS-best-in-class-patterns.md).

**Owner lists and checks:** [BF business-logic questions](audit/BF-business-flags.md) ([data](audit/BF-business-flags.json)) · [KP keep list](audit/KP-keep-list.md) ([data](audit/KP-keep-list.json)) · [GX completeness check](audit/GX-gaps.md) ([data](audit/GX-gaps.json)): nothing was missing; the aggregator now reads GX too (it adds no screens or problems) · [BL verified baseline](audit/BL-baseline.md).

---

## 11. How this report was checked

**Two skeptics.** After this report was written, two skeptics read it against its own evidence: the code under `lib/`, the database rules, the server's supplier selection (`functions/request-fanout.js`), INDEX.json, the owner-question data (BF-business-flags.json) and the three flow studies. They re-counted lists and orderings (for example the order of the 144 questions in section 2 and the text search behind the 27 misread-number problems), checked each of the ten most important problems against the lines of code it rests on, and looked for wording that goes further than the evidence, made-up example figures, programmer language outside the technical notes, and gaps against the Phase 0 brief.

**What they found.** 23 corrections: 2 wrong, 3 missing, 9 overstated, 3 unsupported and 6 unclear.

**What was done.** Each correction was checked again against the code or INDEX.json before it was used. **All 23 were applied; none was rejected.** Where the same corrected claim also appeared elsewhere in the report (Booking CRM and Procurement Desk "Worst problems", and step 5 of the procurement flow), the same correction was made there too: 4 follow-on edits. The report's structure is unchanged apart from this section.

**Closed after this check.** The two group findings this report corrects (G01-P10 and G04-P7) were corrected in their group files on 3 December, and INDEX.json, INVENTORY.md and PROBLEMS.md were regenerated. The two flows this report first listed as unmapped now have their studies, FD (website catalogue and content) and FE (campaign pages), added as sections 5.5 and 5.6. Each was read again against the code by a second reviewer, who corrected the study in place and marked every change: FD, 430 statements confirmed, 9 errors corrected (in 19 places) and 11 findings added; FE, 280 confirmed, 6 corrected and 20 added. Neither reviewer ran or built anything, and both quote the database rules as they are in the repository, which may differ from the live rules (not published since 2 October, section 3). Their owner questions are BF-145 to BF-159, and FD widens BF-123.

**The first three flow studies, verified too.** On 3 December FA (sales), FB (procurement) and FC (accounts and admin) were read again against the code in the same way, each by a second reviewer who corrected the study in place and marked every change: FA, 256 of about 265 references confirmed, 9 errors corrected (in 17 places) and 22 findings added; FB, 147 of 163 cited statements confirmed, 12 errors corrected (in 16 places) and 16 findings added; FC, 279 of 289 cited lines confirmed, 10 errors corrected (in 20 places), and added 4 major problems, 10 minor ones, 2 screen facts, 3 silent actions, the answer to its Settings question (from BF-123) and a cross-reference section. All five flow studies are now verified. Sections 1, 4, 5.1 to 5.4 and 6 follow the corrected studies. Again nothing was run or built, and findings that depend on the database rules quote the rules in the repository, which may differ from the live ones. Two results were then carried into the owner questions: BF-41 now says, as FC found, that the Bank Book picks accounts by 'bank' in their name or their group, so with the default chart it lists Cash in Hand as well (its question stands); and FB's finding that enquiries and bookings from the live website's forms never reach the Procurement Desk is now BF-160.

The full list of corrections, with the check made on each, is in [AUDIT-corrections.md](audit/AUDIT-corrections.md).
