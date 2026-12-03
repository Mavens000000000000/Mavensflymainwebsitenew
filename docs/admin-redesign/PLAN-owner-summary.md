# Staff console redesign: the plan in one page

3 December 2026. Nothing in the console has been changed yet. Every detail is in [the full plan](PLAN.md).

## What changes for your staff
- The same 37 sections and the same permissions, grouped into five folding groups named for the work: Sales, Operations, Website, Accounts, Setup.
- Every page has the same shape: its name, one line saying what it is for, and one main button, always in the same place (top right on a computer, bottom of the screen on a phone).
- Every page and record gets its own web link: refresh, Back and links sent to a colleague open the same place.
- One search box finds a customer, phone number, PNR, quotation, booking, invoice or voucher number in the lists that person may open, and says when it searched only the newest records.
- A quotation links to its booking and voucher, and "Raise invoice" opens the invoice form already filled in with the customer. A booking also links back to its quotation if you say yes to N3, and to its invoice if you say yes to BF-31.
- Every save says "Saved" or why not. Nothing typed is thrown away without asking. Anything that cannot be undone asks first and names the record.
- If you answer yes to D3-Q6, a money box that would save "85,000" as 0 stops and says how to type it; what the boxes accept for good is your answer to BF-18.
- Phones are a working desk: lists become cards, forms fill the screen, the main button is within thumb reach.
- One calm look: navy for action, white working pages, ice blue only where the eye must land, statuses as plain words.

## What never changes
- Quotation, booking, invoice and voucher numbers; prices and how they are worked out; voucher money rules; error codes; what the console asks the server to do, except where one of your answers allows a stored value to change (D3-Q5, BF-142, N3, N8, BF-31, PQ-1, and PQ-3 if you choose (b)).
- The PDF designs (Premium and Simple) and the Urdu or English question before printing.
- Your brand colours and the two fonts; who may open which section.
- Kept and restyled: autosave with restore, the new-quotation popup, the step checklist, the counts above the quotation list, Open / Edit, Download, Print, WhatsApp and Duplicate on every row, the voucher picker, and 164 other behaviours staff rely on. A few move or change on purpose, each listed in section 7.2 of the full plan: the dark-mode switch moves into your account menu, the sidebar names change if you agree (N1), the counts above the quotation list lose their capitals, the notifications window becomes a panel, the Rates tab is hidden from people who cannot use it only if your D3-Q4 answer says hide, the dark-mode switch is removed only if you choose that in D2-Q1, and a new quotation waits for your draft choice before autosaving when an older draft exists.

## How it is delivered and checked
- 65 small batches of work. First a camera that photographs every screen at computer and phone size. Then 5 safety batches that stop money and work being lost today. Then the new look's building blocks (3 batches). Then 55 batches, one screen or one task each, most-used first: quotations, the frame, Home, enquiries, invoices, bookings, supplier requests, accounts, the website screens, setup. Last, a clean-up.
- Each batch is checked by every automatic build check, photographed before and after on a computer and a phone, explained in one plain sentence, and can be undone in one move.
- Nothing is called done until all of that passes. Finished batches wait on a separate copy, not the live one, until you settle D3-Q1. Nothing goes live without your approval.

## What you need to decide first (answer each one below)
1. **D3-Q1** How finished batches reach the live console. Today's release route would also publish two months of unpublished database rules. Recommended: check those rules first, then release batch by batch with your approval.
2. **D3-Q6** Until you choose how money boxes read commas and paisa (**BF-18**): may a box that would save a different number from the one typed stop and say how to type it? Recommended: yes.
3. **D3-Q2** May the "after" pictures use obviously invented sample data marked SAMPLE? Recommended: yes.
4. **D2-Q1** Dark mode: finish it (recommended) or remove the switch.
5. **D3-Q4** A button someone may not use: hide it, or grey it with one line saying why. Recommended: hide what their role can never do; grey with the reason what a permission would allow (which buttons: **BF-54**). Some buttons the automatic tests guard keep today's form unless you name them in BF-54: "Need booking", "Payment received" and the email quotation stay greyed, "Open voucher" stays visible on the desk, and booking changes stay hidden from view-only staff.
6. One answer each, for six held safety repairs: **BF-19** (margins form waits for saved values; recommended yes), **BF-116** (booking dropdowns start empty), **BF-142** (protect supplier counts; recommended yes), **BF-01** (may the screen say a corrected quotation gets a new number; recommended yes), **D3-Q5** (editing a paused lead sheet switches it on: repair; recommended yes), **D3-Q7** (the import window; recommended yes).
7. Also before the start: **D3-Q3** (how to photograph seven screens), **D2-Q2** (where the new colours are recorded), **D2-Q3** and **D2-Q4** (a size limit, and two existing automatic checks widened to see the new parts; recommended yes).

Later, each holding only its own batch: **N2** page links (the plan's batch 9) and **N1** sidebar names (batches 10 and 14), **BF-10** who approves supplier quotes (batch 26), **BF-17** the order of "ask to hold" and "payment received" (batch 27), **BF-19** again (batch 34), and **PQ-4** (batch 56: may the final clean-up touch two shared files outside the console, to make the website's first download a little smaller). Three new questions came out of the two reviewers' check of the plan: **PQ-2** (which amounts go on an invoice raised from a quotation booking; until you answer, it opens with the customer and quotation number and no amounts), **PQ-3** (when the "Cash" account is switched off, may entries still post to it; until you answer, entries keep posting to Cash as today, and the box now says so plainly) and PQ-4 above. All other questions, 154 of the 160 in the list, can wait: their screen keeps today's behaviour, described honestly, until you answer.

## The most important facts about the website
Nothing saved in Packages, Group Tickets, Services & Rates, Visas or Website Content reaches mavensflytravel.com, although those screens say "live now". The redesign removes that claim and draws no "Publish" button until you answer **BF-123**. The same is true of three settings (currency rates, card payments and the website tracking codes); their cards will say so.

Enquiries and bookings made through the website's own forms (enquiry, trip plan, package and visa booking) never appear on the supplier requests desk; they are in Enquiries, and the desk will say so. Campaign-page requests still arrive on the desk. Whether they should come onto the desk is your answer to **BF-160**: bringing them onto the desk, or stopping the server from sending them to suppliers, is a server change with its own approval, and you can also leave things as they are for now. Until you answer, the desk only says where they are.

## In numbers
369 screens become 25 designs. All 855 problems the audit found are given a batch; 46 of the 48 most serious are repaired in the five safety batches: 30 at once, and 16 more once you say yes to the one question that holds each. The other 2 wait for your answers to BF-84 and BF-31.
