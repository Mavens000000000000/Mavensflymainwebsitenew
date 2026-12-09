# Travel agent accounts: the four screens

These are the prototype screens for `PROPOSAL.md` in this folder. They are drawn in `proto/`: `proto/build.js` writes the four pages and `proto/shoot.js` takes the eight pictures, each screen on a computer and on a phone. Each screen below gives its layout and the exact sample data in it, as drawn. The data is the worked example in `PROPOSAL.md` section 8, so every figure here must match it.

**Rules for the pictures**

- Every name, agency, supplier, amount, phone number and reference is invented. References carry the word SAMPLE, as in the currency pictures (`../multicurrency/proto/`).
- The words "Design preview · sample data" sit at the top of each picture. The footer says: "Every name, agency, amount and reference on this page is invented. Nothing here is connected to the live system."
- Same shell as the live console and the currency pictures: white side menu headed "MavensFLY / Accounts & Finance", top bar with the breadcrumb, light canvas, Inter type, tabular figures for money.
- The side menu is the whole menu of an Accounts login today (`admin_dashboard.dart:86-118, 176-290`), plus what this proposal adds (below). The live top bar also shows a search pill from 1000 px wide, which cuts a long title short (`lib/features/admin/widgets/admin_topbar.dart:118-126, 198-230`); it is left out of all eight pictures, so the four top bars match.
- Two sizes for each screen: computer (1440 wide) and phone (390 wide). On the phone, tables turn into stacked cards; money stays right-aligned in each card. No text on the phone is smaller than 12px.
- Money in whole rupees with commas: "Rs 1,274,960". Riyals with 2 decimals: "SAR 7,438.00".
- Status colours always come with a word, never colour alone: Active (green), Waiting for your approval (blue), On hold (amber), Closed (grey), Posted (green), In To post (amber), Queued for the departure day (blue). Grey is also used, always with its word, for Not yet due and Pending approval: nothing is late or wrong.
- New menu items, each with a small "New" tag: "Travel agents" between Customers and Vendors, and "To post" under Invoices & Receipts (PROPOSAL 4.3). Under Sales records, the Booking CRM carries a "Read only" tag: Accounts gets it to read only (PROPOSAL 4.2, item 8).
- Signed-in user: Rizwan Ali, Accounts & Finance.

---

## (a) Travel agents list, and the "Open agent account" form

**Moment shown:** Tue 1 Dec 2026, 16:40. Rizwan has just filled the form for Saffron Kiln Travels and is about to press "Send for approval". The list shows the agents that already exist; its first row is Saffron Kiln as it will be once he sends the form.

**Breadcrumb:** Finance › Travel agents

**Page title:** Travel agents. Subtitle: "Each travel agent's account: limit, payment days, deposit and statement."

**Buttons (in the band, under the title):** Open agent account (primary) · Export

### Tiles (left to right)

| Tile | Big figure | Small line |
|---|---|---|
| Agents | 5 | 3 active · 1 on hold · 1 waiting for approval |
| Owed by agents | Rs 1,027,190 | plus Rs 12,640 on old ledgers not yet reviewed |
| Money on account | Rs 38,615 | paid by agents, not yet matched to an invoice |
| Security deposits held | Rs 450,000 cash | and Rs 150,000 in bank guarantees |

Check: 286,315 + 665,895 + 74,980 = 1,027,190. Cash deposits 300,000 + 150,000 = 450,000.

### The list

Columns: Agency · Code · City · Status · Owes · Credit used · Oldest late invoice · Deposit

| Agency | Code | City | Status | Owes | Credit used | Oldest late invoice | Deposit |
|---|---|---|---|---|---|---|---|
| Saffron Kiln Travels | MUL-017 | Multan | Waiting for your approval. Opened by Rizwan Ali today, 16:40 | Rs 0 | Limit asked: Rs 2,000,000 | none | Rs 400,000 cash, to be received |
| Indus Ferry Tours | SUK-004 | Sukkur | On hold: an invoice is 41 days late | Rs 286,315 | 57% of Rs 500,000 | MF-INV-SAMPLE-0133, due Wed 21 Oct, 41 days late | Bank guarantee Rs 150,000, expires Wed 30 Jun 2027 |
| Copper Minaret Travels | JLM-006 | Jhelum | Active | Rs 665,895 | 44% of Rs 1,500,000 | none | Rs 300,000 cash |
| Pine Ridge Pilgrim Desk | ISB-011 | Islamabad | Active | Rs 74,980 | 10% of Rs 750,000 | none | Rs 150,000 cash |
| Thar Lantern Tours | HYD-002 | Hyderabad | Active · prepaid | Rs 38,615 on account | Prepaid (no credit) | none | none |

Row order: waiting for approval first, then on hold, then by what they owe.

### Old agent ledgers to review (a folded panel under the list, open in the picture)

Text above it: "Some were opened by hand on the old Agents screen (removed in August 2026); others were made automatically by B2B invoices. They stay exactly as they are. Choose what each one is; nothing is merged. Each choice comes to you for approval."

| Old ledger | How it was made | Balance | Buttons |
|---|---|---|---|
| Kite Garden Travels | Automatically, from invoice MF-INV-SAMPLE-0077 on Tue 14 Jul 2026 | Rs 12,640 | Open a full account on it · Same agency as… · Not an agent |
| Danish Iqbal | Automatically, from a B2B invoice. Its phone belongs to a traveller. | Rs 0 | Suggested: Not an agent. Buttons as above |

### The form: "Open agent account" (a side sheet on the computer, a full page on the phone)

In both pictures it is drawn below the list, so both can be read. A caption above it says: "Open agent account opens this form: a side sheet over the list on the computer, a full page on the phone. Here it is drawn below the list so both can be read. It is shown as Rizwan filled it, just before he pressed Send for approval at 16:40. The first row of the list above is the result."

**Header:** Open agent account. Small line: "You approve it before the first booking."

**1 · Agency**

- Agency name: Saffron Kiln Travels
- Agent code: MUL-017. Hint under it: "Not in the quotation register. Staff will type this code on B2B quotations."
- City: Multan
- Address: Office 14, Bosan Road, Multan

**2 · Contact**

- Owner or contact person: Imran Siddiqui (owner)
- Phone (WhatsApp): 0300 0000417. Hint: "Statements and reminders go only to this number. Changing it later needs your approval."
- Second phone: empty. E-mail: empty (both optional)

**3 · Identity and papers**

- NTN: 0000417-6. Hint: "Recommended: NTN for a registered agency, otherwise the owner's CNIC (your accountant confirms, decision 15)."
- Travel agency licence (DTS): DTS-SAMPLE-1172, expires Thu 30 Sep 2027. Hint: "Recommended: required (decision 15)."
- Umrah approval: empty (optional)
- Documents attached: CNIC copy.pdf · NTN certificate.pdf · Signed agreement.pdf

**4 · Money terms**

- Credit limit: Rs 2,000,000. Hint: "0 means prepaid: the agent pays before we book."
- Payment terms: 15 days. Hint: "The default."
- Security deposit: Cash · Rs 400,000. Hint: "It is posted when the money arrives. It never counts as income."
- Opening balance: Rs 0, on Tue 1 Dec 2026. Hint: "A new agent: nothing brought in."
- Invoices in: PKR
- Price model: Net B2B rates (no commission)

**5 · Checks (a box with a green tick and the word "Passed" on each line)**

- No customer, agent or supplier has this phone. Passed
- No account has this NTN. Passed
- No account has this code. Passed
- No agency with this name in Multan. Passed

**After sending:** Status "Waiting for your approval". Nothing can be booked or invoiced for this agent until you approve.

**Buttons:** Cancel · Send for approval (primary)

**Who may do what (a card beside the form on the computer, under it on the phone):**

- Open: Accounts, with the right to add customers and suppliers.
- Approve: you. Until then, nothing can be booked or invoiced for the agent.
- Change the limit, days, deposit, phone or opening balance: Accounts proposes, you approve.
- Put on hold: Accounts, or the system by itself when an invoice is more than 30 days late.
- Lift a hold: a hold the system put on lifts by itself once no invoice is more than 30 days late. A hold Accounts put on is lifted by you.
- Close: you. Closing needs a zero balance and the deposit returned or used.

**Small inset (bottom right of the computer picture, last on the phone), headed "Your bell, straight after":** "New agent account to approve. From Rizwan Ali, today 16:40. Saffron Kiln Travels, Multan: limit Rs 2,000,000, 15 days, deposit Rs 400,000 cash. [Approve] [Ask Rizwan]". Under it: "In the worked example you approve at 17:05."

---

## (b) One agent's account

**Moment shown:** Fri 1 Jan 2027, 10:10, the first working day of January, when the December statement is ready (PROPOSAL 6.4). Nothing has been posted since 31 Dec, so every figure is as at 31 Dec.

**Breadcrumb:** Finance › Travel agents › Saffron Kiln Travels

**Header:** Saffron Kiln Travels · MUL-017 · Multan. Status: Active (approved by you on Tue 1 Dec 2026 at 17:05). Second line: Imran Siddiqui · 0300 0000417 · Net B2B rates · 15 days.

**Buttons:** Receive money (primary) · Security deposit · December statement (PDF) · Send on WhatsApp · Put on hold. (No "New booking" here: bookings are made by the desk in the Booking CRM, and Accounts does not have the booking right by default.)

### Tiles

| Tile | Big figure | Small line |
|---|---|---|
| Owes now | Rs 431,290 | open invoices Rs 619,740 − money on account Rs 188,450 |
| Credit used | 22% | Rs 431,290 of Rs 2,000,000 · Rs 1,568,710 free. A bar with marks at 75% (warning) and 100% (stop) |
| Money on account | Rs 188,450 | paid or credited, not yet matched to an invoice; buttons: Use for MF-INV-SAMPLE-0209 · Pay back to agent |
| Security deposit held | Rs 400,000 | Cash deposit, received Wed 2 Dec by bank transfer (MF-VCH-SAMPLE-0402). Not part of the balance. |
| Late invoices | none | Next due Thu 14 Jan, invoice 0209 |

### Aging, by due date

Line under the title: "Each open invoice sits in one column, by its own due date."

| Not yet due | 1–30 days late | 31–60 | 61–90 | Over 90 | Open in all |
|---|---|---|---|---|---|
| Rs 619,740 | 0 | 0 | 0 | 0 | Rs 619,740 |

Under it: "Money on account, shown apart: −Rs 188,450" and "Net to pay: Rs 431,290".

Open invoices:

| Invoice | Booking | Dated | Due | Amount | Paid | Open | State |
|---|---|---|---|---|---|---|---|
| MF-INV-SAMPLE-0209 | MF-BKG-SAMPLE-209 · Umrah for 2 · travel Wed 10 Feb | Wed 30 Dec | Thu 14 Jan | 619,740 | 0 | 619,740 | Not yet due (13 days) |

Under it: "Money on account can pay this invoice: Rs 188,450. [Use it]"

### Money on account, where it came from

Line under the title: "Using it moves no money in the books: it is matched to the invoice, which gets its receipt line. Paying it back needs your approval."

| From | Date | Amount |
|---|---|---|
| Left over from payment MF-VCH-SAMPLE-0415 | Mon 21 Dec | Rs 24,250 |
| Credit note MF-VCH-SAMPLE-0428 (booking MF-BKG-SAMPLE-204 cancelled) | Wed 23 Dec | Rs 164,200 |
| **Total** | | **Rs 188,450** |

### Statement, 1 to 31 December 2026

Note above the table: "A plus balance means the agent owes us; a minus balance is in the agent's favour. Every service is shown."

| Date | Document | Details | Charges | Payments and credits | Balance |
|---|---|---|---|---|---|
| Tue 1 Dec | | Opening balance | | | 0 |
| Sat 5 Dec | MF-INV-SAMPLE-0201 | Umrah group of 4, MF-BKG-SAMPLE-201. Due Sun 20 Dec. | 1,274,960 | | 1,274,960 |
| Mon 7 Dec | MF-RCP-SAMPLE-0201-P382490 | Payment, bank transfer, for invoice 0201 | | 382,490 | 892,470 |
| Wed 9 Dec | MF-INV-SAMPLE-0204 | 2 air tickets Multan–Dubai, MF-BKG-SAMPLE-204. Due Thu 24 Dec. | 187,640 | | 1,080,110 |
| Mon 21 Dec | MF-VCH-SAMPLE-0415 | Payment: 892,470 to invoice 0201, 187,640 to invoice 0204, 24,250 on account | | 1,104,360 | −24,250 |
| Wed 23 Dec | MF-VCH-SAMPLE-0428 | Credit note: MF-BKG-SAMPLE-204 cancelled. 187,640 less cancellation charge 23,440. | | 164,200 | −188,450 |
| Wed 30 Dec | MF-INV-SAMPLE-0209 | Umrah for 2, MF-BKG-SAMPLE-209. Due Thu 14 Jan. | 619,740 | | 431,290 |
| | | **Totals and closing balance** | **2,082,340** | **1,651,050** | **431,290** |

### Closed invoices (folded line under the statement)

- MF-INV-SAMPLE-0201: paid in full on Mon 21 Dec, 1 day after its due date.
- MF-INV-SAMPLE-0204: cancelled with a charge. Net Rs 23,440, paid.

### Footer line (small, with a green tick)

"Books check: Accounts Receivable for this agent in the books is Rs 431,290, the same as this statement. Bookings confirmed but not yet invoiced: Rs 0. Invoices waiting in To post: Rs 0."

### "Statements and reminders" (a card headed "How statements are sent", left of the WhatsApp sheet)

- A statement goes only to the agent's own registered number, taken from the account. It cannot be typed at sending time.
- It holds this agent's entries only. Lines show the booking number, the service and the number of travellers, never passport or phone numbers.
- The system prepares statements and reminders. Nothing goes to an agent until a person presses send (decision 14).
- Reminders: 3 days before the due date, on the due date and 7 days after. For invoice 0209: Mon 11 Jan, Thu 14 Jan and Thu 21 Jan.

### The "Send on WhatsApp" sheet (an inset in the computer picture, last on the phone)

- To: 0300 0000417. Under it: "The account's registered number. It cannot be changed here."
- Attached: Saffron Kiln Travels, statement December 2026.pdf
- Message: "Assalam-o-Alaikum. Your MavensFLY statement for December 2026 is attached. Balance: Rs 431,290, after Rs 188,450 on account. Next due: invoice MF-INV-SAMPLE-0209 on Thu 14 Jan."
- Buttons: Cancel · Open WhatsApp

---

## (c) A booking for an agent, with "What goes to the books"

**Moment shown:** Thu 31 Dec 2026, 18:20.

**Breadcrumb:** Sales records › Booking CRM › MF-BKG-SAMPLE-201. An Accounts login gets no Sales & Operations door (`lib/features/admin/portal/department_portal.dart:101-123`); it opens the Booking CRM from Sales records in its own menu, to read only (PROPOSAL 4.2, item 8).

**Who sees what:** this picture is Rizwan's (Accounts) view; the band's date line ends "Rizwan's view (Accounts)". The "We pay" and "Supplier and bill" columns, the two supplier columns of the Money table and the line under it, the profit box and "What goes to the books" show only to Accounts, under today's `accounts.costing` rule (`booking_detail.dart:366-376`). Each carries an "Accounts only" tag; on the phone the tag sits under the label of each cost row, and of "We pay in all". A note above the Services card says: "Parts marked "Accounts only" are hidden from the desk. They show only to Accounts, under today's rule for cost and margin. The desk sees the selling price, what was received and what is left to pay."

**Header:** MF-BKG-SAMPLE-201 · Umrah group of 4. Badge: For travel agent · Saffron Kiln Travels (MUL-017).

**Facts row:**

- Travel: Thu 14 Jan to Thu 28 Jan 2027
- Quotation: MFLY-UMR-SAMPLE-0201 (B2B, made in Quotations)
- Confirmed: Fri 4 Dec 2026 by Hina Shah
- Credit check on 4 Dec: passed. 64% of the limit used after this booking.
- Invoice: MF-INV-SAMPLE-0201 (the only invoice for this booking)

### Services

| Service | Pilgrims | Agent pays | We pay | Supplier and bill | Invoiced on |
|---|---|---|---|---|---|
| Air tickets Multan–Jeddah–Multan | 4 | 4 × Rs 158,920 = Rs 635,680 | 4 × Rs 151,340 = Rs 605,360 | Ravi Skyline Consolidators, RS-SAMPLE-7786 | MF-INV-SAMPLE-0201, with a green tick and "Invoiced" |
| Visa, hotels (Makkah 8 nights, Madinah 6 nights), transport | 4 | SAR 8,356.60 × 76.50 = Rs 639,280 (booking ROE) | SAR 7,438.00 × 74.86 = Rs 556,809 (rate on the bill day) | Ajyad Crescent Ground Services, AC-SAMPLE-2291 | MF-INV-SAMPLE-0201, with a green tick and "Invoiced" |
| **Total** | | **Rs 1,274,960** | **Rs 1,162,169** | | |

Line under it: "All services are invoiced. 'Raise invoice' is off."

### Money

Line under the title: "For this booking, on Thu 31 Dec 2026." On the phone the five figures are label and figure rows, figures on the right.

| Invoiced | Received | Left to pay | Supplier bills | Supplier bills settled |
|---|---|---|---|---|
| Rs 1,274,960 | Rs 1,274,960 | Rs 0 | Rs 1,162,169 | Rs 1,162,169 |

Line under it, tagged "Accounts only": "Paid at the bank: Rs 1,163,359 at the bank's rates (exchange loss Rs 1,190), plus bank charges Rs 1,265." Check: 605,360 + 557,999 = 1,163,359; 1,163,359 − 1,162,169 = 1,190.

Profit box, "Profit for this booking", tagged "Accounts only", with the line "When the group travels, Thu 14 Jan.": Sale Rs 1,274,960 − Costs Rs 1,162,169 = Sale less costs Rs 112,791 − Exchange loss Rs 1,190 − Bank charges Rs 1,265 = **For this booking Rs 110,336**. One row of boxes on the computer, a list on the phone.

### What goes to the books

Note above the table: "Every entry this booking makes, in date order. The sale is in the books once."

| When | What | Reference | Debit | Credit | Amount | Status |
|---|---|---|---|---|---|---|
| Sat 5 Dec | Invoice. The sale waits for the travel date. | MF-INV-SAMPLE-0201 | Accounts Receivable · Saffron Kiln | Bookings not yet travelled | 1,274,960 | Posted. Raised by Hina Shah 11:20; waited in To post; posted by Rizwan Ali 15:05 |
| Mon 7 Dec | Part payment from the agent | MF-RCP-SAMPLE-0201-P382490 | Bank Account | Accounts Receivable · Saffron Kiln | 382,490 | Posted |
| Thu 10 Dec | Air bill, Ravi Skyline (RS-SAMPLE-7786) | MF-VCH-SAMPLE-0408 | Costs of bookings not yet travelled | Accounts Payable · Ravi Skyline | 605,360 | Posted |
| Thu 10 Dec | Land bill, Ajyad Crescent (AC-SAMPLE-2291), SAR 7,438.00 × 74.86 | MF-VCH-SAMPLE-0409 | Costs of bookings not yet travelled | Accounts Payable · Ajyad Crescent | 556,809 | Posted. Approved on the procurement desk by Bilal Ahmed; waited in To post; posted by Rizwan Ali |
| Tue 15 Dec | Ajyad Crescent paid SAR 7,438.00. This entry is at the bill's rate, × 74.86; the bank's rate, × 75.02, made Rs 557,999 | MF-VCH-SAMPLE-0411 | Accounts Payable · Ajyad Crescent | Bank Account | 556,809 | Posted |
| Tue 15 Dec | Exchange loss on that payment | MF-VCH-SAMPLE-0411 | Exchange gain or loss | Bank Account | 1,190 | Posted |
| Tue 15 Dec | Bank charges on that payment | MF-VCH-SAMPLE-0411 | Bank Charges | Bank Account | 1,265 | Posted |
| Wed 16 Dec | Ravi Skyline paid: Rs 785,280 in all, Rs 605,360 for this booking's bill | MF-VCH-SAMPLE-0413 | Accounts Payable · Ravi Skyline | Bank Account | 605,360 of 785,280 | Posted |
| Mon 21 Dec | Final payment from the agent: Rs 1,104,360 in all, Rs 892,470 for this booking's invoice | MF-VCH-SAMPLE-0415 · receipt line MF-RCP-SAMPLE-0201-P1274960 | Bank Account | Accounts Receivable · Saffron Kiln | 892,470 of 1,104,360 | Posted |
| Thu 14 Jan | Group travels: the sale counts | MF-INV-SAMPLE-0201 · travel | Bookings not yet travelled | Sales — Umrah | 1,274,960 | Queued for the departure day |
| Thu 14 Jan | Group travels: the costs count | MF-BKG-SAMPLE-201 · travel | Cost of Sales — Umrah | Costs of bookings not yet travelled | 1,162,169 | Queued for the departure day |

Check under the table: received 382,490 + 892,470 = 1,274,960; supplier bills 605,360 + 556,809 = 1,162,169.

Types (PROPOSAL.md 4.1, rules), in a small grey line under the check: the invoice is a sale and the agent's payments are receipts, both carrying the agent; the two bills are bills and the two supplier payments are payments, carrying the supplier; the exchange loss, the bank charges and the two departure entries are journals, with no agent or supplier. The three entries under MF-VCH-SAMPLE-0411 post together.

Status legend (small, under the table): Posted (green) · In To post (amber) · Queued for the departure day (blue) · Pending approval (grey).

---

## (d) A payment from the agent, split across two invoices, with the rest on account

**Moment shown:** Mon 21 Dec 2026, 11:15. Rizwan has typed the payment; the split is shown just before he presses "Post payment".

**Breadcrumb:** Finance › Travel agents › Saffron Kiln Travels › Receive money

**Header:** Receive money from Saffron Kiln Travels · MUL-017 · Multan

**Tiles:**

| Tile | Big figure | Small line |
|---|---|---|
| Owes before this payment | Rs 1,080,110 | 2 open invoices; 0201 is 1 day late |
| Amount received | Rs 1,104,360 | cash, at our bank's Multan branch |
| Left on account | Rs 24,250 | after both invoices are paid in full |
| Bank's charge | Rs 150 | borne by MavensFLY |

Check: 892,470 + 187,640 = 1,080,110 owed before; 1,104,360 − 1,080,110 = 24,250 left on account.

### The payment

Line under the title: "Typed by Rizwan Ali. The split below is shown before he presses Post payment."

- Date: Mon 21 Dec 2026
- Amount received: Rs 1,104,360
- How: cash deposited at our bank's Multan branch
- Into: Bank Account
- Bank's reference: DS-SAMPLE-88213. Slip picture attached.
- Bank charges kept by the bank: Rs 150 (inter-city fee). Hint: "Borne by MavensFLY. The agent is credited the full Rs 1,104,360."

### Split across invoices

Line above the table: "Oldest first. You can change the amounts." (They are not changed in this picture.)

| Invoice | Booking | Due | Invoice amount | Paid before | Open | This payment | Left after |
|---|---|---|---|---|---|---|---|
| MF-INV-SAMPLE-0201 | MF-BKG-SAMPLE-201 · Umrah group of 4 | Sun 20 Dec · 1 day late | 1,274,960 | 382,490 | 892,470 | 892,470 | 0 |
| MF-INV-SAMPLE-0204 | MF-BKG-SAMPLE-204 · 2 air tickets | Thu 24 Dec · not yet due | 187,640 | 0 | 187,640 | 187,640 | 0 |
| On account | | | | | | 24,250 | |
| **Total** | | | | | | **1,104,360** | |

Check: 892,470 + 187,640 + 24,250 = 1,104,360.

### Numbers and what goes to the books (one card)

- Posted once as **MF-VCH-SAMPLE-0415**.
- Receipt lines: **MF-RCP-SAMPLE-0201-P1274960** (invoice 0201, now paid in full) and **MF-RCP-SAMPLE-0204-P187640** (invoice 0204, paid in full).

The entries:

| Debit | Credit | Amount |
|---|---|---|
| Bank Account | Accounts Receivable · Saffron Kiln | 1,104,360 |
| Bank Charges | Bank Account | 150 |

Line under it: "Into the bank, after its charge: Rs 1,104,210."

Small grey line: "The payment is a receipt carrying Saffron Kiln. The bank charge is a journal with no agent, so the agent is credited the full Rs 1,104,360. Both post together under MF-VCH-SAMPLE-0415."

### After this payment (a summary card)

- Owes: Rs 0
- Money on account: Rs 24,250
- Credit used: 0% (the agent is in credit)
- Both invoices: paid

### Buttons

Cancel · Post payment (primary). Note beside the button: "Rizwan has the approve right, so it counts at once."

### The receipt the agent gets (a PDF preview beside the form on the computer, below it on the phone)

- Title: Payment receipt MF-VCH-SAMPLE-0415. Date: Mon 21 Dec 2026, 11:16. Recorded by: Rizwan Ali.
- Received from: Saffron Kiln Travels, agent code MUL-017, Multan.
- Amount: Rs 1,104,360. In words: Rupees eleven lakh four thousand three hundred and sixty only.
- Paid by: cash deposit at our bank's Multan branch, slip DS-SAMPLE-88213, into our Bank Account.
- Table: the two invoices with their receipt lines, booking numbers, invoice amounts, paid before, paid now, left to pay (as above).
- Money on account after this payment: Rs 24,250.
- Bank charges of Rs 150 were paid by MavensFLY and are not taken from this payment.
- Footer: "Sample. Not a real receipt."
