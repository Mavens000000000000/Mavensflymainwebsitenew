# Travel agent accounts and booking accounting, for your approval

One screen to open a travel agent's account. Every booking reaching the books once, through its invoice. Every payment matched to the invoices it pays. A statement for each agent with a running balance and a due date on every invoice.

**This is a proposal. Nothing has been built. Nothing in the live system has changed.**

Every name, agency, supplier, amount and reference in the examples is invented. The references use today's numbering, with the word SAMPLE in them, so they can never be mistaken for real records. Numbering stays as today, with one small addition (section 9).

The pictures, in the `proto` folder, use the same sample data as the worked example in section 8:

- `proto/agents-1440.png` (computer) and `proto/agents-390.png` (phone): (a) the Travel agents list and the "Open agent account" form
- `proto/agent-account-1440.png` and `proto/agent-account-390.png`: (b) one agent's account: balance, credit limit, aging, statement, money on account
- `proto/booking-posting-1440.png` and `proto/booking-posting-390.png`: (c) a booking for an agent, with "What goes to the books"
- `proto/agent-receipt-1440.png` and `proto/agent-receipt-390.png`: (d) one payment from an agent, split across two invoices, with the rest on account

Please read section 1. It starts with "How it will work": three short answers to your three questions. Words used are explained after the three answers. Then answer the numbered decisions in section 10. Each has a recommended answer. If you agree with all of them, "approve as recommended" is enough.

This proposal follows the currency proposal (`../multicurrency/PROPOSAL.md`):

- The books stay in rupees.
- An agent in Pakistan gets a rupee invoice. Only an agent abroad can be invoiced in another currency.
- Every exchange difference goes to the one new account "Exchange gain or loss".
- Its locks apply here too, with one addition. The currency proposal locks a booking's ROE when the customer confirms and pays the deposit (its section 6). An agent on credit pays nothing when it confirms, so for an agent the booking ROE locks when the booking is confirmed.

---

## 1. Your question, answered

"How can I open a travel agent account, how will payment post, how will all bookings of the travel agency post?"

### How it will work (after your approval)

**1. Opening an agent account**

1. Accounts & Finance › Travel agents › **Open agent account**.
2. Accounts fills the form: agency, agent code, contact, credit limit, payment days, security deposit and opening balance (section 3.2).
3. Accounts presses **Send for approval**. Your bell shows the request.
4. You press **Approve**. The account is Active: bookings and invoices can now be made for the agent.

**2. A payment from an agent**

1. On the agent's page, Accounts presses **Receive money** and types the amount, the bank, the bank's reference and the slip.
2. The system fills the agent's unpaid invoices, oldest first. What is left stays on the agent's account ("on account"). Accounts can change the split.
3. Accounts presses **Post payment**. One entry: the bank goes up and the agent owes less. Each invoice paid gets its receipt line (section 5.1).

**3. A booking for an agent**

1. The desk makes the booking for the agent: Booking CRM › Add booking, "For: travel agent". The credit check runs.
2. The invoice is raised for that booking (the buttons are in section 4.2). A package (Umrah, tours, hotels, transport) waits as "not yet travelled". A ticket or visa sold on its own counts as a sale at once. A visa's government fee is kept apart (decision 7). An invoice raised by sales staff waits in "To post" until Accounts posts it.
3. Accounts posts each supplier bill against the booking number.
4. On the departure day, Accounts presses **Post departures**. The package's sale and its costs count that day.
5. A cancellation is a credit note, which you approve. For an agent, money given back stays on account unless the agent asks for it.

### Words used

- **Travel agent account:** the agent's page in Accounts & Finance. It holds the agent's details, limit and statement.
- **Receivable:** money owed to us. **Payable:** money we owe a supplier.
- **Entry (voucher):** one line in the books. One account is debited, one is credited, for the same amount, so the books always balance.
- **Voucher number (MF-VCH):** the number of a document Accounts posts, such as a payment that covers several invoices, a supplier bill or a credit note. One voucher number can carry several entries.
- **Receipt line:** the MF-RCP number each paid invoice gets on the receipt. It is a number on the receipt, not a second entry.
- **Void:** an entry marked cancelled. It stays visible, but no longer counts.
- **Debit and credit:** the two sides of an entry. On an agent's account, a debit means the agent owes more and a credit means the agent owes less. On the bank, a debit is money in and a credit is money out. On income accounts and on Bookings not yet travelled, a credit means the account goes up.
- **Asset:** what we own or are owed, such as the bank or Accounts Receivable. **Liability:** what we owe, such as suppliers, agents' deposits or trips paid for but not yet travelled. **Equity:** the owner's own stake in the business.
- **Allocation:** matching a payment to the invoices it pays.
- **On account:** money an agent has paid that is not matched to any invoice yet. It stays on the agent's account until it is used.
- **Credit limit:** the most an agent may owe us at one time.
- **Payment terms:** how many days after the invoice the agent must pay. That day is the **due date**.
- **Aging:** how long each unpaid invoice is past its due date.
- **Security deposit:** money an agent leaves with us as a guarantee. We owe it back. It is never our income.
- **Credit note:** a document that lowers what an agent or customer owes, for a cancellation or a correction.
- **Bookings not yet travelled:** money invoiced for trips that have not started yet.
- **Reversal:** an entry with the same amount on the opposite sides, which cancels an earlier entry without deleting it.
- **Month lock:** once a month is checked and locked, nothing dated in it can be added, changed or voided.
- **B2B:** a booking for a travel agent (sub-agent). **B2C:** a booking for a direct, walk-in customer.
- **ROE** (rate of exchange): how many rupees one riyal is worth, as in the currency proposal.
- **Sale tiles:** the six "… Sale" buttons in the Posting Center (`admin_finance_saas.dart:69-121`). **Seeded:** created by the system itself, once.
- **›** separates the steps of a menu path, as in Accounts & Finance › Travel agents. It is never used for an entry: entries are written as "Debit …, Credit …".

A reference like `admin_providers.dart:1515` means file admin_providers.dart, line 1515, in the live code. Full paths are in section 13. The background is in `map-finance.md`, `map-agents.md` and `map-bookings.md` (today's picture) and `practice.md` (good practice for travel agencies), all in this folder.

### Today, in short

You cannot open an agent account. A payment posts against one invoice at a time. A booking's sale posts through its invoice, but four other doors can post a sale too, and some money never reaches the books. The rest of this section shows today in detail.

**Not covered yet: group tickets** (blocks of seats bought in advance and resold). Today they never reach the books (section 12). Decision 16 asks whether they come into this proposal or a separate one. **Hajj** is covered only for now: it posts as Umrah until the accountant answers (decisions 8 and 15).

**First, a decision from August.** In August 2026 the business was set to "B2C only", and the agent screens were taken out (`admin_dashboard.dart:242-252`, `admin_finance_saas.dart:133-136`, `admin_invoices.dart:1-4, 508-518`). Your question brings agents back. Decision 1 asks you to confirm that.

**A separate agent system.** The code says the agent portal and its accounts live in a separate project, mavensflyagents.com (`docs/ARCHITECTURE.md:5`; `b2cspeed.test.mjs:17-19, 236-237`). It was not opened or contacted. Decision 1b asks whether agents still book or pay there, so that no agent ever has two ledgers.

### Opening an agent account, today

- There is no screen for it. The finance menu has Customers and Vendors, but no Agents (`admin_dashboard.dart:242-252`).
- An agents screen still exists in the code, with the text "Add your B2B sub-agents here", but nothing opens it (`admin_finance.dart:88-96, 2244-2247`; search in section 13). Until August 2026 the Agents menu opened it (git commit 75f1bedf).
- An agent account is only made by itself, when Accounts saves, marks paid or records a payment on a B2B invoice (`admin_providers.dart:1515-1519, 1879-1883, 1994-1998`). When sales staff save one, no account is made: only Accounts may write accounts, and no one is told (`firestore.rules:800-803`, `admin_providers.dart:1148-1150`). The system looks for a match by phone, then by name. It ignores whether the match is a customer, an agent or a supplier (`admin_providers.dart:1097-1151`).
- A new B2B invoice can only start from a B2B quotation (`admin_invoices.dart:508-518`). The agent name and agent code typed on the quotation are not saved (`quotation_draft_store.dart:19-25`). The invoice gets the traveller's phone, not the agent's (`quotation_to_invoice.dart:245-247`). So an "agent" can end up filed under a traveller's phone number.
- An agent account has no agent code, credit limit, payment terms or security deposit (`finance_models.dart:112-141`).

### A payment, today

- Money in posts as: Debit Cash or Bank, Credit Accounts Receivable, on the payer's account (`admin_providers.dart:1884-1895`).
- There are three ways in:
  1. On one invoice: "Mark paid" or "Record payment". This also makes the MF-RCP receipt (`admin_providers.dart:1810-1929, 1951-2054`).
  2. An advance typed on a new invoice. It always goes to Cash in Hand, even for a bank transfer, because a new invoice has no payment method yet (`admin_invoices.dart:1960`, `invoice_cancel.dart:61-65`).
  3. A receipt typed by hand in Vouchers. It reaches the agent's account but no invoice (`admin_finance.dart:2001-2030`).
- One payment cannot be split across several invoices. Money not matched to an invoice ("on account") has no place.

### A booking, today

- An invoice posts a booking's sale: Debit Accounts Receivable, Credit Sales of that department (`admin_providers.dart:1506-1538`).
- Four other routes can post a sale too:
  - File Costing "From Booking" (`admin_finance.dart:3084-3140`);
  - the Posting Center's sale tiles (`admin_finance_saas.dart:66-122`);
  - Vouchers › New Voucher › Sale Invoice, open to any receivable account, agents included (`admin_dashboard.dart:264-266`; `admin_finance.dart:681-701, 1277-1283, 2002`);
  - Statements › Import Visa Entries, onto customer or agent accounts (`finance_statement.dart:199-206, 670-672, 740-747, 776-779`).
- There are two booking registers. The Booking CRM numbers its bookings MF-BKG (`doc_numbers.dart:60-74`). A quotation set to a confirmed status in Quotations makes its own booking, MFLY-BKG, in a separate register that carries the B2B agent (`admin_quotation_builder.dart:1248-1256`; `quotation-native.js:151-155, 889-924, 1420`; `firestore.rules:750-760`). It opens from the "Bookings & Vouchers" menu (`admin_dashboard.dart:682-687`). Whether it is used live was not checked: the database rules in the code mark it "not yet deployed" (`firestore.rules:726-731`).
- Neither register posts money, by design (`booking_providers.dart:3-11`, `booking_crm.dart:359-365`; `admin_quotation_bookings.dart:1-12`).
- The sale counts on the invoice date. Invoices have no due date (`cms_models.dart:687-750`).

### The gaps that matter most

**Money that never reaches the books**

- Invoices saved by sales staff are refused by the books, because only Accounts may write them (`firestore.rules:884-907`). The system tries to mark the invoice "not posted", but for sales staff that mark is usually refused too, and nothing reads it anyway (`admin_providers.dart:1336-1348`; `firestore.rules:696, 118-125`; search in section 13).
- Payments typed on a quotation stay on the quotation (`admin_quotation_builder.dart:4775-4800`; no posting code in the quotation screens, search in section 13).
- A cancelled booking's charge and refund are written on the booking only (`booking_repo.dart:149-194`).
- A supplier bill approved on the procurement desk by desk staff is refused by the books after the approval has gone through. The message then says nothing changed (`admin_hotel_desk.dart:6184-6214`).

**A sale that can post twice**

- File Costing "From Booking" posts its own sale, MF-VCH-BK-… (`admin_finance.dart:3084-3141`). The same booking can also be invoiced. The duplicate check only compares references, so both count (`admin_providers.dart:1190-1196`). A sale typed in Vouchers, or imported from a visa sheet, can repeat an invoiced sale in the same way.
- A booking never learns its invoice number: nothing in the staff app, or in the server code that was searched, writes it (`booking_crm.dart:765-772`; search in section 13). So "Raise invoice" stays on the booking for ever (`booking_detail.dart:348-363`).
- A quotation can be turned into an invoice again and again. Nothing checks for an earlier one (`admin_quotation_list.dart:481-527`). The invoice keeps the quotation number only in its notes (`quotation_to_invoice.dart:248-257`).

**A payment that does not reach its invoice**

- A hand receipt leaves the invoice "unpaid" (`admin_finance.dart:2001-2030`). A later "Mark paid" then posts the same money again, because it works from the invoice's own paid figure (`admin_providers.dart:1828, 1884-1895`).

**Also**

- Cancelling an invoice always pays back everything received. A cancellation charge cannot be kept (`admin_invoices.dart:998, 1023-1024`).
- Unpaid amounts are aged per person, oldest first, not per invoice (`finance_providers.dart:172-220`).
- No month is ever locked (search in section 13).

This proposal closes these gaps.

---

## 2. What it is for

- Open a proper account for each travel agent: code, credit limit, payment days and security deposit, approved by you.
- Every booking reaches the books once, through its invoice, whoever raised it.
- Every payment reaches the books once, matched to the invoices it pays. What is left shows as "on account".
- Each agent gets a statement with a running balance and a due date on every invoice.
- New bookings for an agent who is over the limit or more than 30 days late are stopped (decision 3).
- You see profit per booking, sales per agent, and who owes what.

---

## 3. Opening a travel agent account

### 3.1 One screen: Accounts & Finance › Travel agents

Pictures: `proto/agents-1440.png`, `proto/agents-390.png`.

- A new menu item, **Travel agents**, between Customers and Vendors.
- At the top: agents by status, total owed by agents, money on account, deposits held.
- One row per agent: agency, code, city, status, what it owes, credit used, oldest overdue invoice, deposit.
- Buttons: **Open agent account** and **Export**.
- Below the list: **Old agent ledgers to review** (section 3.7).

### 3.2 The form

| Field | Notes |
|---|---|
| Agency name | Required. |
| Agent code | Required, never used twice. The same code staff type on B2B quotations. If the quotation register already has this code, the form fills what it finds there (section 3.6). |
| Owner or contact person | Required. |
| City, address | City required. |
| Phone (WhatsApp) | Required. Statements and reminders go only to this number. Changing it needs your approval. |
| Second phone, e-mail | Optional. |
| NTN, or the owner's CNIC | Recommended: NTN for a registered agency, otherwise the owner's CNIC. The accountant confirms (decision 15). |
| Travel agency licence (DTS) number and expiry; Umrah approval | Recommended: the DTS licence number and expiry required; Umrah approval optional. The accountant confirms (decision 15). |
| Credit limit (PKR) | 0 means prepaid: the agent pays before we book. |
| Payment terms (days) | Starts at the default in decision 4. |
| Security deposit | None, cash (amount), or bank guarantee (bank, amount, expiry date). See decision 5. |
| Opening balance, with its date | What the agent owed us (or we owed the agent) on that date, agreed with the agent's own ledger. |
| Invoices in | PKR. Another currency only for an agent abroad (currency proposal, decision 11). |
| Price model | Net B2B rates (decision 6). |
| Status | Waiting for your approval, then Active, On hold or Closed (section 3.4). |
| Documents | CNIC copy, NTN certificate, signed agreement. |
| Filled by the system | Opened by, approved by, dates. Every later change is kept with its old and new value. |

**The opening balance becomes a real entry.** After you approve, it posts once: Debit Accounts Receivable (the agent), Credit **Opening balances brought in** (a new account, section 7). If we owe the agent, the sides swap. It is dated on its own date, unless that month is locked (decision 11). Then it is dated on the first day of the open month, with the agreed date in its description. Today an opening balance is only a figure on the account, outside the books (`finance_models.dart:138-139`, `finance_providers.dart:119-126`).

- **It lives only in its entry,** not as a figure on the account. A statement adds the account's figure and every entry for the agent, so keeping both would count the opening balance twice (`finance_providers.dart:119-126`).
- **It covers only money not already in the books.** Accounts first lists any old ledger for this agency (section 3.7), and the opening balance leaves out what is already there. If agents still use the separate agent system (decision 1b), the figure is agreed from it.

### 3.3 Who may do what

- **Open:** Accounts, with the right to add customers and suppliers. That is today's rule for new customers and vendors (`admin_finance.dart:2193, 2217`).
- **Approve:** you (decision 2). Until then, nothing can be booked or invoiced for the agent.
- **Change the limit, days, deposit, phone or opening balance:** Accounts proposes, you approve. Today any finance user can edit an account, opening balance included, with no permission check (`admin_finance.dart:2335-2341`).
- **Put on hold:** Accounts, or the system by itself when an invoice is more than 30 days late (decision 3).
- **Lift a hold:** a hold the system put on lifts by itself once no invoice is more than 30 days late. A hold Accounts put on is lifted by you.
- **Close:** you. Closing needs a zero balance and the deposit returned or used.

### 3.4 Statuses

| Status | What it means |
|---|---|
| Waiting for your approval | Nothing can be booked or invoiced. |
| Active | Normal. |
| On hold | No new bookings. Payments are still received. Bookings confirmed before the hold go ahead, and their invoices are still raised, so their sales reach the books. |
| Closed | Nothing new. Kept for ever, read only. |

### 3.5 Duplicate protection

- **Same phone as another agent account, same NTN or CNIC, or same agent code:** the form stops and shows the account that already exists. Phones are compared on their last 10 digits, as the system does today (`finance_models.dart:155-167`).
- **Same agency name in the same city:** a warning.
- **A phone that belongs to a customer or a supplier:** a warning. Accounts must write a reason to go on.

### 3.6 The link to quotations (nothing in quotations changes)

- The B2B choice in quotations stays exactly as it is: the client type, the "Agent / Agency" and "Agent code" boxes, and the B2B rates (`admin_quotation_builder.dart:2773-2792`, `admin_quotation_models.dart:54-61, 661-690`).
- Today the agent name and code typed there never reach the server (`quotation_draft_store.dart:19-25`; the saved quotation carries no agent: `quotation_adapter.dart:246-256`). So the link is made on the Accounts side, when the invoice is raised:
  - The B2B invoice gets a required **Agent account** box. It suggests the account whose name or code matches what the quotation passes in. That is the agency name, and the agent code written in the notes (`quotation_to_invoice.dart:248-264`). Staff confirm. From the quotation list the agent boxes arrive empty, because they were never saved, so staff pick the account by hand.
  - The invoice then posts to that account directly. It never searches by phone or name, so it cannot land on a traveller, a customer or a supplier. Today it can (`admin_providers.dart:1120-1147`).
- Quotations keep their own list of agents, the quotation register (`agents`). The form only reads it, to fill details. Nothing writes to it, and the database already forbids that (`firestore.rules:767-772`). Whether the live register holds any agents was not checked: the tool that fills it writes only to a test area (`quotation-migrate.js:1-16`).
- Today's "Pick from registered travel agents" list on a B2B invoice fills only the name, phone and e-mail (`admin_invoices.dart:1533-1565`). The new Agent account box replaces it.

### 3.7 Agent accounts that exist today

- They stay exactly as they are: name, phone, opening balance and every entry. Some were opened by hand on the old Agents screen, removed in August 2026 (git commit 75f1bedf). Others were made automatically by B2B invoices.
- They appear under **Old agent ledgers to review**. For each one, Accounts proposes one of three answers, and you approve:
  - **Open a full account on it.** Code, limit, days and status go on the new account record. The old ledger and its entries stay where they are.
  - **Same agency as…** It is linked to another agent account. The agent's page shows both ledgers, each with its own lines. Nothing is moved or merged.
  - **Not an agent.** For example a traveller's phone that became an "agent" by mistake (`quotation_to_invoice.dart:245-247` with `admin_providers.dart:1144-1147`). It is left as it is and hidden from the agent list.
- Nothing is ever merged automatically.

### 3.8 What sales staff see

- Sales staff cannot read the books (`firestore.rules:800-803, 884-891`). That stays.
- Each agent account shows them a short summary: status and credit left. It is refreshed every time Accounts posts for that agent. That is enough to stop a booking for an agent on hold, without opening the books to them.
- The credit check also adds the agent's invoices still waiting in "To post", which sales staff can see (section 6.3). So several invoices on one day cannot slip past the limit.

---

## 4. How every booking posts

### 4.1 A booking's life, event by event

Pictures: `proto/booking-posting-1440.png`, `proto/booking-posting-390.png`.

Names used in the table:

- **Receivable** = Accounts Receivable, on the agent's or the customer's own account. It is the account agents use today (`finance_providers.dart:148-160`).
- **Bookings not yet travelled** and **Costs of bookings not yet travelled**: new (section 7). They hold a package's sale and its costs until the trip starts.
- **Sales — dept / Cost of Sales — dept** = the department's own accounts, as today (`finance_providers.dart:558-577`).
- **Payable** = Accounts Payable, on the supplier's own account. **Bank** = any of your bank or cash accounts.
- **Deposits** = Agent security deposits (new). **Cancellation charges earned**, **Cancellation charges paid to suppliers**, **Opening balances brought in**, **Bad debts**: new (section 7). **Exchange** = Exchange gain or loss (from the currency proposal).
- "Package" means Umrah, tours, hotels and transport. Their sale counts on the travel date (decision 8). Air tickets and visas count on the invoice date.
- Hajj posts as Umrah until the accountant answers the Hajj question in decision 15: a package whose sale counts on the travel date. That is how the procurement desk already files Hajj bills (`admin_hotel_desk.dart:6157`). There is no Hajj sales account today (`finance_providers.dart:559-566`).
- **Visa government fees collected** and **Visa government fees paid**: new (section 7). They hold the government or embassy fee of a visa sold on its own (decision 7).

| # | Event, document, reference | Agent booking (B2B) | Direct customer (B2C) | Who presses what |
|---|---|---|---|---|
| 1 | Quotation accepted. Quotation, unchanged: MFLY-… when made in Quotations, MF-QTN when sent from a customer request. | No entry. | No entry. | Sales desk, in Quotations, as today. |
| 2 | Booking confirmed. Booking MF-BKG, in the Booking CRM. A quotation confirmed in Quotations also makes its own MFLY-BKG booking; Accounts only reads it (section 6.3). | No entry. The credit check runs. The booking is tied to the agent account. | No entry. | Sales or operations desk: Booking CRM › Add booking › Save & Open, choosing "For: travel agent". |
| 3 | Invoice issued. Invoice (MF-INV), with booking number, quotation number and due date. | Package: Debit Receivable, Credit Bookings not yet travelled. Ticket or visa: Debit Receivable, Credit Sales — dept. A visa sold on its own: its government or embassy fee, on its own invoice line, Debit Receivable, Credit Visa government fees collected; only our own fee goes to Sales — Visas. Tax, if any: Debit Receivable, Credit Taxes Payable, as today. | The same, on the customer's account. | Sales desk, with one of the buttons in section 4.2. An Accounts user's invoice posts at once. Others wait in "To post" until Accounts presses Post (section 4.3). |
| 4 | Deposit received. Receipt MF-RCP (all of it for one invoice) or MF-VCH (any other payment). | Debit Bank, Credit Receivable. | Debit Bank, Credit Receivable, as today. | Accounts. Agent: Agent page › Receive money. Customer: Invoice › Record payment. |
| 5 | Balance received. As 4. | Debit Bank, Credit Receivable. | Debit Bank, Credit Receivable. | As 4. |
| 6 | Supplier bill posted. Supplier bill (MF-VCH), with the supplier's own bill number and the booking number. | Package: Debit Costs of bookings not yet travelled, Credit Payable. Ticket or visa: Debit Cost of Sales — dept, Credit Payable. A visa sold on its own: the government or embassy fee on its bill, Debit Visa government fees paid, Credit Payable; the rest to Cost of Sales — Visas. | The same. | Accounts: Supplier bills › New bill. A bill approved on the procurement desk goes to "To post". |
| 7 | Supplier paid. Payment (MF-VCH). | Debit Payable, Credit Bank. A riyal bill: the difference goes to Exchange (currency proposal, section 5.6). | The same. | Accounts: Supplier page › Pay, choosing the bills. |
| 8 | Group departs. Two entries, under the invoice number and the booking number. | Debit Bookings not yet travelled, Credit Sales — dept. Debit Cost of Sales — dept, Credit Costs of bookings not yet travelled. | The same. | The system prepares the two entries each morning. Accounts presses "Post departures" that day. |
| 9 | Cancellation without charges. Credit note (MF-VCH) for the full amount. Supplier's credit note. | Debit Bookings not yet travelled, Credit Receivable. Supplier: Debit Payable, Credit Costs of bookings not yet travelled. A ticket or visa already counted reverses its own accounts instead: Sales and Cost of Sales of its department, and the two visa fee accounts. | The same. What is given back is then paid back (row 11). | Operations: Booking › Cancel. Accounts prepares the credit note. You approve. |
| 10 | Cancellation with charges. Credit note (MF-VCH) for the total minus the charge. | Debit Bookings not yet travelled, Credit Receivable (the part given back). Debit Bookings not yet travelled, Credit Cancellation charges earned (the charge kept). Supplier: Debit Payable, Credit Costs of bookings not yet travelled (refund); Debit Cancellation charges paid to suppliers, Credit Costs of bookings not yet travelled (penalty). A ticket or visa already counted reverses its own accounts instead: Sales and Cost of Sales of its department, and the two visa fee accounts. | The same. What is given back is then paid back (row 11). | As 9. For an agent, what is given back stays on account (decision 12). |
| 11 | Refund. Payment (MF-VCH). | Debit Receivable, Credit Bank, only when the agent asks for the money back. | Debit Receivable, Credit Bank. | Accounts prepares. You approve. Accounts pays. |
| 12 | Credit note for a price correction. Credit note (MF-VCH). | Debit Bookings not yet travelled (or Sales — dept, if already counted), Credit Receivable. | The same. | Accounts prepares. You approve. |
| 13 | Agent commission, if any. On the invoice. | Net rates (recommended): no entry. With commission, tickets and visas: Debit Agent commission and discounts, Credit Receivable. With commission, packages: on the invoice, Debit Bookings not yet travelled, Credit Receivable, so only the net amount waits; on the departure day, Debit Agent commission and discounts, Credit Bookings not yet travelled, so the commission counts in the same month as the sale. | Not used. | Accounts, from the agent's terms. |
| 14 | Security deposit received. Deposit voucher (MF-VCH), posted as a journal, never as a receipt. | Debit Bank, Credit Deposits. It does not change what the agent owes. | Not used. | Accounts: Agent page › Security deposit › Received. |
| 15 | Security deposit returned, or used. Deposit voucher (MF-VCH), a journal. | Returned: Debit Deposits, Credit Bank. Used for unpaid invoices: Debit Deposits, Credit Receivable. | Not used. | Accounts prepares. You approve. |
| 16 | Bank charges. On the receipt or payment. | Debit Bank Charges, Credit Bank. The agent is credited the full amount it sent. | The same. | Accounts types them on the receipt or payment. |
| 17 | Write-off of what an agent will never pay, after its deposit is used. Credit note (MF-VCH). | Debit Bad debts, Credit Receivable. | The same. | Accounts prepares. You approve. |
| 18 | A supplier keeps an advance (for example a deposit it keeps when we cancel before any bill), or charges a penalty with no bill. Supplier note (MF-VCH), with the booking number. | Debit Cancellation charges paid to suppliers, Credit Payable (the supplier). | The same. | Accounts prepares. You approve. |

The opening balance of a new agent account (section 3.2) is one more entry, a journal: Debit Receivable, Credit Opening balances brought in, or the reverse.

**Rules for every row**

- **Type and party.** Each entry has a type. Statements and aging count a sale, receipt, bill or payment by its type alone, and any other entry by its Receivable or Payable side. The sales reports count only sales (`finance_providers.dart:148-169, 342-368`). A wrong type would misstate what an agent or supplier owes, so the type is fixed:
  - the invoice's sale side is a sale; money in is a receipt; a supplier bill is a bill; a supplier payment is a payment;
  - a refund to an agent or customer is a payment, as today's refund is (`admin_providers.dart:1759-1765`); a statement calls it "Refund" (`finance_providers.dart:140-146`);
  - everything else is a journal: credit notes, the charge kept, departure entries, exchange, bank charges, deposits received, used or returned, opening balances, write-offs, supplier refunds and penalties.
  - An entry carries the agent or the supplier only when it debits or credits Receivable or Payable.
- **One document, several entries.** All the entries of one MF-VCH document post together, in one batch. One check first makes sure the document is not already in the books, as compound journals do today (`admin_journal.dart:130-190`). So two entries of one document never overwrite each other. (Today a second post with the same reference and type rewrites the first: `admin_providers.dart:1206-1249`.)
- **Tax on a credit note.** A credit note splits like its invoice. Its tax part posts Debit Taxes Payable, Credit Receivable. Only the revenue part comes off Bookings not yet travelled or Sales. Whether a kept charge carries tax is for the accountant (decision 15).
- **After departure.** A package invoice, supplier bill or credit note dated on or after its booking's departure day posts straight to Sales — dept or Cost of Sales — dept. The two holding accounts are only for trips not yet started. Anything that reaches a holding account after its booking's departure entries are posted is moved to Sales or Cost of Sales by the next Post departures.
- **Every cancellation is a credit note** (rows 9-10), for agents and direct customers alike, followed by a refund (row 11) if money goes back. A credit note never changes the invoice's own lines or total.
- **A credit note settles its own invoice first.** It is matched to what is still open on that invoice, as a payment is, and the invoice shows it as credited. Only what is left over goes on account (an agent) or is paid back (a direct customer, row 11). Mark paid and Record payment offer only what is still open after credit notes. So aging, the credit check and the automatic hold never count an amount already credited.
- **Today's "Cancel invoice" button** voids every automatic entry under the invoice number and refunds everything received (`admin_invoices.dart:989-1029`, `admin_providers.dart:1711-1807`, `invoice_cancel.dart:36-54`). It cannot keep a charge, and next to a credit note it would reverse the sale twice. So it is withdrawn for posted invoices: a full cancellation with a full refund is row 9, then row 11.

Where the table says "as today":

- Quotations and bookings post nothing (search in section 13; `booking_providers.dart:3-11`).
- An invoice posts its sale and its tax (`admin_providers.dart:1527-1576`).
- A receipt on an invoice posts Debit Bank, Credit Receivable (`admin_providers.dart:1884-1895, 1999-2014`).
- A hand bill posts Debit Cost of Sales, Credit Payable. A hand payment posts Debit Payable, Credit Bank (`admin_finance.dart:2001-2009`).

### 4.2 One sale = one entry

**Which button, for which sale.** Five buttons make an invoice or post a sale today. After your approval:

| Button | Today | After approval |
|---|---|---|
| Quotations › Create invoice (list or builder) | Opens the invoice editor with the quotation's priced lines, B2B for a B2B quotation, with no booking (`admin_quotation_list.dart:514-527`, `admin_quotation_builder.dart:1207-1220`). | Stays the door for an agent's quotation. Quotations do not change. The invoice asks for the Agent account and for the booking: pick it, or make it from this invoice. |
| Booking CRM › the booking › Raise invoice | A B2C invoice with the name, phone, department and service names only (`booking_detail.dart:348-361`, `admin_invoices.dart:1312`). | A B2B invoice when the booking is for an agent, with the booking number and only the services not yet invoiced. |
| Leads & CRM › the lead › Create invoice | An invoice with the lead's name, phone, department and service (`admin_leads.dart:1519-1534`). | Picks a booking, or makes one first. |
| Invoices & Receipts › New Invoice | A B2C invoice with no booking (`admin_invoices.dart:515-518`). | Picks a booking, or makes one first. |
| File Costing › From Booking | Posts a sale for a website booking (`admin_finance.dart:2927-2947, 3084-3140`). | Makes the costing file only. The website booking first becomes a booking, from its lead with Convert to booking, as today (`admin_leads.dart:1505, 2133`; `booking_detail.dart:516-521`). It is then invoiced with Raise invoice. |

What changes for staff: every invoice names its booking. For an agent's quotation, the desk also makes the booking in the Booking CRM, or lets the invoice make it. File Costing no longer posts sales.

A booking, its invoice and its entries are tied together, so a sale cannot post twice:

1. **The invoice belongs to a booking.** The booking and the invoice point at each other. Each service on the booking is invoiced once. "Raise invoice" takes only the services not yet invoiced, and disappears when all are. Today it stays for ever (`booking_detail.dart:348-363`, `booking_crm.dart:765-772`).
2. **The invoice keeps the booking number and the quotation number in their own boxes.** Today the quotation number is only in the notes, and there is no booking number (`quotation_to_invoice.dart:248-257`, `cms_models.dart:687-750`). The quotation number is read from the line the quotation already writes in the notes, so quotations do not change.
3. **Before saving, the invoice checks for an earlier one** for the same booking services or the same quotation. If one is live, it stops and shows it.
4. **Every entry that belongs to one invoice or booking carries its numbers.** A payment for several invoices is tied to them through its allocation lines. The invoice link exists today (`finance_models.dart:270-284`); the booking number is new. Supplier bills carry the booking number too. That is how profit per booking is found.
5. **Only invoices and credit notes post sales** (decision 13). File Costing "From Booking" keeps making the costing file but stops posting a sale (today it does: `admin_finance.dart:3084-3141`). Three other doors become corrections-only, with your approval: the Posting Center's sale tiles (today open to anyone with the post right: `admin_finance_saas.dart:66-122`), Vouchers › New Voucher › Sale Invoice (`admin_finance.dart:681-701, 2002`) and Statements › Import Visa Entries (`finance_statement.dart:199-206, 740-779`). Old entries stay as they are.
6. **Payments go against invoices** (section 5), never loose.
7. **Today's safety net stays, per document:** a document already in the books never posts again (`admin_providers.dart:1190-1196`). A document of several entries is checked once, as a whole (section 4.1, rules).
8. **Who sees what on a booking.** The cost columns, the profit box and "What goes to the books" show only to Accounts, under today's rule for cost and margin (`accounts.costing`: `booking_detail.dart:366-376`). The desk sees the selling price, what was received and what is left to pay. Accounts gets the Booking CRM to read only, so it can open a booking and see its costs and entries. It cannot change a booking. Today an Accounts login has no Booking CRM in its menu (`admin_dashboard.dart:189-191`, `permissions.dart:346-353`).

### 4.3 Invoices raised by sales staff: the "To post" list (recommended)

- **What it is.** A list in Accounts & Finance of everything saved but not yet in the books:
  - invoices raised by sales staff;
  - supplier bills approved on the procurement desk;
  - cancellations prepared by operations;
  - money typed on quotations (section 5.1);
  - the day's departures.
- **How it is found.** By checking each saved invoice against the books. Not by the "not posted" mark. Writing that mark needs the invoice-edit right (`firestore.rules:696`). The selling departments do not have it by default (`firestore.rules:118-125`), and the failure is ignored (`admin_providers.dart:1342-1345`). So for sales staff the mark may never be written.
- **What Accounts does.** Opens each item, checks the agent or customer, the amount and the booking, and presses **Post**, or ticks several and posts them together. The entries are the same as if Accounts had saved the invoice, dated on the invoice's own date (`admin_providers.dart:1537`).
- **Invoices saved before go-live** that never reached the books are listed apart. Each posts only with your OK, dated in the open month, because the months before go-live are locked (decision 11).
- **What others see.** Sales staff see "Waiting for Accounts" on their invoice. The dashboard shows how many wait and the oldest. The bell reminds when something waits more than one working day.
- **Why not automatic posting.**
  1. The database lets only Accounts write the books, on purpose (`firestore.rules:884-907`). Automatic posting would need a new writer on the server. No function or server file that could be opened writes the books today (search in section 13).
  2. A second person checks each invoice before it counts.
  3. No database rule for the books has to change.
- Invoices raised by Accounts post at once, as today.

### 4.4 Which sales account

- An invoice must name one of the six service departments (Umrah, Tours, Visas, Ticketing, Hotels, Transport). Today any other department, for example the Sales desk or Group Tickets, posts its sale to Other Income (`finance_providers.dart:558-567`). A Hajj invoice names Umrah until the accountant answers decision 15 (section 4.1).
- Sales — Ticketing and Cost of Sales — Ticketing hold only single tickets bought on request. Tickets inside a package post with the package. Group seats wait for decision 16 and then get their own accounts. So if the accountant later says "only the fee" for tickets on request (decision 7), only the reports change, not the entries.

---

## 5. How payments post

### 5.1 Money from an agent

Pictures: `proto/agent-receipt-1440.png`, `proto/agent-receipt-390.png`.

**Receive money** on the agent's page:

- Date and amount.
- How it came: bank transfer, cash, online or cheque.
- Which bank or cash account it went into, and the bank's reference.
- A picture of the slip, and any bank charges the bank kept.
- Any of your bank accounts can be chosen. Today automatic receipts can only use the two built-in accounts, Cash in Hand and Bank Account (`invoice_cancel.dart:61-65`).

**Allocation:**

- The screen lists the agent's open invoices, oldest first, each with its due date and what is still open.
- It fills them oldest first. Staff can change the split, for example when the agent says which invoices it is paying.
- What is left is **on account**.

**What goes to the books:**

- One entry for the whole amount: Debit Bank, Credit Receivable (the agent). The agent's statement shows one line for one payment.
- Bank charges: Debit Bank Charges, Credit Bank. The agent is credited the full amount it sent.
- Each invoice's paid figure and status move to "partial" or "paid", as today (`invoice_payment.dart:74-83`).

**Numbers (no new numbering):**

- A payment that goes wholly to one invoice takes that invoice's receipt number, as today: MF-RCP, with the part-payment ending when needed (`invoice_payment.dart:26-38`).
- Any other payment posts once under a voucher number (MF-VCH), as a hand receipt does today (`admin_finance.dart:1948`). That covers a payment for several invoices, a payment with some money left on account, and money paid before any invoice. Each invoice it pays still gets its own MF-RCP receipt line.

**Money on account:**

- Shown on the agent's page and statement.
- When a new invoice is raised for the agent, the screen offers to use it. Accounts confirms with one click. Using it moves no money in the books, because the money is already on the agent's account. It only marks the invoice paid or part-paid and issues its receipt line.
- Money paid before any invoice (an advance) is the same: it waits on account.

**Security deposit:** a separate button, "Security deposit", with Received as the step inside it (row 14). It posts to Agent security deposits as a journal, never as a receipt, and never touches the running balance.

**An agent abroad paying a foreign-currency invoice:** exactly as in the currency proposal, section 5.4: the foreign amount, the bank's rate, the rupees credited, and the difference to Exchange gain or loss. Money such a payment leaves on account: the accountant decides whether it is kept in rupees or in the agent's currency, and whether month end values it again (decision 15).

**Money typed on a quotation:**

- Quotations stay as they are, so this money does not post by itself. The quotation keeps each payment: date, method, reference, amount and who recorded it (`quotation_adapter.dart:343-352`). The invoice made from a quotation carries no payment (`quotation_to_invoice.dart:259-275`).
- The "To post" list reads each saved quotation payment, read only.
- Accounts records it with Receive money: against the invoice if there is one, otherwise on account. The list then marks it done on the Accounts side, never on the quotation.

**A wrong allocation:** fixed by Accounts with your OK. The receipt line already issued stays, marked "moved". The money goes back on account and is matched again. Nothing is deleted.

### 5.2 Money from a direct customer

- "Mark paid" and "Record payment" on the invoice work as today, with today's MF-RCP numbers (`admin_providers.dart:1810-2054`).
- Two repairs:
  - The advance typed on a new invoice goes to the account the money really went into. Today it always lands in Cash in Hand (`admin_invoices.dart:1960`, `invoice_cancel.dart:61-65`).
  - A receipt typed in the Posting Center must name its invoice, or go on account. Today it touches no invoice, and a later "Mark paid" posts the same money again (`admin_finance.dart:2001-2030`, `admin_providers.dart:1828, 1884-1895`).

### 5.3 Supplier bills

- A new **Supplier bill** record: supplier, the supplier's own bill number and date, booking number, due date, amount, attachment. A riyal, dollar or dirham bill keeps its amount and rate, as in the currency proposal.
- It posts once, under a voucher number (MF-VCH), as hand bills do today (`admin_finance.dart:1948, 2004`):
  - package: Debit Costs of bookings not yet travelled, Credit Payable (the supplier);
  - ticket or visa: Debit Cost of Sales — dept, Credit Payable;
  - a visa sold on its own: the government or embassy fee on its own bill line, Debit Visa government fees paid, Credit Payable; the rest as above.
- A bill approved on the procurement desk goes to the "To post" list instead of failing for desk staff (today: `admin_hotel_desk.dart:6184-6214`).

### 5.4 Supplier payments

- **Pay** on the supplier's page: amount, bank account, bank reference, bank charges.
- The screen lists the supplier's open bills, oldest first, and allocates the payment. What is left is "paid in advance", shown on the supplier's page.
- An advance the supplier keeps, or a penalty it charges with no bill, is row 18 of the table in section 4.1, with your approval. It never sits as "paid in advance" for ever.
- Entries: Debit Payable (the supplier), Credit Bank. Bank charges: Debit Bank Charges, Credit Bank. A riyal bill paid at a different rate: the difference goes to Exchange gain or loss (currency proposal, section 5.6).
- On a riyal bill, the Payable side carries the bill's own rate, so the riyals and the rupees owed reach zero together. The bank's rate is kept on the payment and in the exchange entry's description. The database refuses a riyal entry whose rupees differ from riyals × rate by more than one rupee (`firestore.rules:873-882`), so the Payable side cannot carry the bank's rate.
- A riyal advance keeps its own rate. When its bill comes, the part already paid makes no exchange difference (currency proposal, section 5.6).
- Today a supplier payment is tied to no bill (`admin_finance.dart:2004-2030`).

### 5.5 What the receipt shows

- The receipt number (MF-RCP when all of it goes to one invoice, otherwise MF-VCH), date and time, who recorded it.
- Received from: agency name, agent code, city.
- Amount in figures and in words. How it was paid, the bank's reference, and which of our accounts it went into.
- A table: each invoice paid, its booking number, invoice amount, paid before, paid now, left to pay.
- Money on account after this payment.
- Bank charges borne by MavensFLY, not taken from the agent.
- For a foreign-currency invoice: the foreign amount and the rate, as in the currency proposal.

---

## 6. Agent statement and controls

### 6.1 The agent's page

Pictures: `proto/agent-account-1440.png`, `proto/agent-account-390.png`.

- **At the top:** what the agent owes now, open invoices, money on account, credit used against the limit, security deposit held, and the oldest overdue invoice.
- **Statement:** opening balance, each invoice, payment and credit note, and the running balance after each line, in rupees. An agent abroad also gets a column in its own currency (currency proposal, section 5.7).
- **All services shown.** Today the Statements screen starts with "Visas only" switched on, which hides an agent's Umrah and ticket sales (`finance_statement.dart:71, 92-98`). Agent statements show every department.

### 6.2 Aging per invoice, with due dates

- Every invoice has a due date: its date plus the agent's payment days (decision 4).
- Each open invoice is placed in one column: not yet due, 1–30 days late, 31–60, 61–90, over 90.
- Money on account is shown apart and taken off for "net to pay".
- Today aging is per person, oldest first, by entry date, with no due dates (`finance_providers.dart:172-220`).

### 6.3 Credit check before a new booking

- **Credit used** = what the agent owes now (after money on account) + invoices waiting in "To post" + bookings confirmed but not yet invoiced.
- Bookings confirmed in Quotations (MFLY-BKG) count too, at their quotation's price, unless the same quotation already has a booking or an invoice here. Accounts only reads that register and the quotation (`firestore.rules:711-724, 750-760`). Quotations do not change.
- The check runs when a booking for an agent is confirmed:
  - the account must be Active;
  - credit used plus this booking must stay within the limit: a warning at 75%, a stop at 100% (decision 3);
  - no invoice may be more than 30 days late.
- It runs again when the invoice is raised, on any amount above what its booking already counted. The invoice of a booking that passed its check is always raised, even when the account is now on hold, so its sale reaches the books (section 3.4). If the invoice is larger than the booking and goes over the limit, it comes to you.
- Only you can let one booking through a stop, with a reason. It is recorded.
- The quotation screens do not change, so a B2B quotation itself is not checked. The check comes at the booking and the invoice.

### 6.4 Monthly statement and reminders

- On the first working day of each month, a PDF statement is ready for every agent with a balance or any movement.
- It is sent by WhatsApp to the agent's own registered number only. The number is taken from the account and cannot be typed at sending time.
- A statement holds that one agent's entries only. It never carries another agent's bookings or customers. Lines show the booking number, the service and the number of travellers, never passport or phone numbers.
- Reminders: 3 days before the due date, on the due date, and 7 days after.
- The system prepares statements and reminders. Accounts sends them with one tap (decision 14). Today the Statements and Invoices screens have no WhatsApp button (search in section 13).
- The PDF keeps today's heading, "AGENT ACCOUNT STATEMENT" (`statement_pdf.dart:175-176`).

### 6.5 Reports

- **Agent-wise sales:** per agent, per month and department: invoiced, credit notes, and sales counted.
- **Receivables:** per agent, each open invoice with its due date and aging column.
- **Profit by booking:** sale, costs, exchange result, cancellation result and bank charges, per booking number. Today's profit reports come from File Costing margins, not from the books (`admin_finance.dart:4296-4307`).
- **Bookings not yet travelled:** invoiced and paid for trips still to come, by month of travel.
- **Money on account and deposits held,** with bank guarantee expiry dates.
- **The "To post" list and the day's departures.**
- Today's sales tiles and the Daily, Monthly and Department sales reports add up every sale entry, from whichever route it was posted (`finance_providers.dart:342-368`). So does the B2B vs B2C report (`admin_finance.dart:4652-4672`). They will read the Sales accounts instead, net of credit notes, and show two figures: **invoiced** and **counted** (decision 8). The profit and loss already uses the accounts, so it shows sales counted (`finance_providers.dart:253-277`).

### 6.6 Checks that keep the books honest

- **Books against statements:** Accounts Receivable in the books must equal all customer and agent statements together. The dashboard shows a mark when they differ. Today the dashboard adds up the statements, not the books (`admin_finance.dart:280-285`), and none of the 15 reports compares the two (`admin_finance.dart:4241-4332`).
  - The first run will show the opening balances typed on old accounts (section 12). Before go-live, the accountant brings them into the books with one entry each that names no customer or agent, so statements do not count them twice.
- **Maker and checker:** someone without the approve right posts PENDING entries, which count only after approval, as today (`admin_finance.dart:2027`, `finance_providers.dart:87`).
- **Month-end routine, then lock** (decision 11):
  - bank reconciliation;
  - "To post" list empty;
  - departures posted, and no departed booking left with a balance in either holding account;
  - no booking that has started travel is left without an invoice (today's "No invoice raised" report, which works once bookings carry their invoice number: `booking_reports.dart:221-227`). The day's departures also mark such a booking "No invoice";
  - Agent security deposits in the books equal the deposits held on all the agents' pages, with a mark when they differ;
  - the currency month-end check;
  - balances more than 90 days late reviewed for likely losses (row 17 of the table in section 4.1);
  - agent statements ready;
  - for the balance sheet, money on account and customer credits shown as a liability, and supplier advances as an asset. Today the balance sheet shows each account's net figure only (`finance_providers.dart:318-340`), so one party's credit hides inside another's debt;
  - then the month is locked.
- **Audit trail:** who opened, approved, allocated, reversed or locked, and when, with old and new values. Today finance writes leave a sentence in the activity log without old and new values (`admin_finance.dart:2102-2104`).

---

## 7. Chart of accounts

Nothing existing is renamed or deleted. Today's 30 accounts are seeded once and never overwritten (`finance_providers.dart:387-556`).

### Accounts to add

| Account | Type | What goes in it |
|---|---|---|
| Bookings not yet travelled | Liability | Package invoices until the trip starts (decision 8). |
| Costs of bookings not yet travelled | Asset | Supplier bills for those packages until the trip starts. |
| Agent security deposits | Liability | Cash deposits from agents. We owe them back. Never income. |
| Cancellation charges earned | Income | Charges kept when an agent or customer cancels. |
| Cancellation charges paid to suppliers | Expense | Penalties suppliers keep when we cancel. |
| Opening balances brought in | Equity | The other side of each new agent's opening balance, once, and of the entries that bring old typed opening balances into the books (section 6.6). |
| Agent commission and discounts | Income, shown as a minus | Only if you choose commission (decision 6). |
| Income tax deducted by customers and agents | Asset | Only if the accountant asks (decision 15). |
| Bad debts | Expense | What an agent or customer will never pay, written off with your approval (row 17). |
| Visa government fees collected | Income | The government or embassy part of a stand-alone visa, kept apart from Sales — Visas until the accountant answers decision 7. |
| Visa government fees paid | Expense | The same fee, paid onward. With the account above, a later switch to "fee only" changes the reports, not the entries. |

**Shared with the currency proposal:** Exchange gain or loss. It is added there, used here too, and not added twice.

**No separate "agents receivable" account.** Agents keep using Accounts Receivable, as today (`finance_providers.dart:148-160`). Their old entries already sit there, so a new account would split one agent's balance in two. Reports and the dashboard show "owed by agents" and "owed by customers" separately, from whether each account belongs to an agent or a customer.

### Accounts that stay

- **Assets:** Cash in Hand; Bank Account (and any bank accounts you added); Accounts Receivable (Customers), which also holds agents, as today; Advances to Vendors.
- **Liabilities:** Accounts Payable (Vendors); Customer Advances (unearned); Taxes Payable.
- **Equity:** Owner Capital; Owner Drawings; Journal Clearing (the system account for multi-line journals). Journal Clearing is not one of the 30 seeded accounts: it is made the first time a multi-line journal is saved, so it may not exist yet on live (`admin_journal.dart:87-92, 155-167`).
- **Income:** Sales — Umrah, Tours, Visas, Ticketing, Hotels, Transport; Commission Income; Other Income.
- **Expenses:** Cost of Sales — Umrah, Tours, Visas, Ticketing, Hotels, Transport; Salaries & Staff; Office Rent; Utilities; Marketing & Ads; Communication & Internet; Bank Charges; Miscellaneous Expense.

References: `finance_providers.dart:387-540`.

**Three seeded accounts are still used by no automatic posting**, as today: Advances to Vendors, Customer Advances (unearned) and Commission Income (search in section 13). They stay available for hand entries. Money paid before a bill, or received before an invoice, sits on the supplier's or the payer's own account instead: "paid in advance" or "on account". So it can be matched later without an extra entry. At month end the balance sheet shows these amounts on their own lines (section 6.6).

---

## 8. Worked example

Everything here is invented. The same figures appear in the four pictures (top of this proposal).

### The people and the deal

- **Agent:** Saffron Kiln Travels, Multan. Agent code MUL-017. Owner Imran Siddiqui.
- **Terms:** credit limit Rs 2,000,000; payment terms 15 days; cash security deposit Rs 400,000 (20% of the limit, decision 5); invoices in rupees; net B2B rates.
- **Suppliers:** Ravi Skyline Consolidators, Lahore (air tickets, bills in rupees). Ajyad Crescent Ground Services, Makkah (visas, hotels and transport, bills in riyals).
- **Staff:** Rizwan Ali (Accounts), Hina Shah (Umrah desk), Bilal Ahmed (Hotels desk).
- **Three bookings for the agent:**
  - **A.** MF-BKG-SAMPLE-201: Umrah group of 4. Travel Thu 14 Jan to Thu 28 Jan 2027. Quotation MFLY-UMR-SAMPLE-0201 (B2B, made in Quotations). Price Rs 318,740 per pilgrim, Rs 1,274,960 in all:
    - air tickets 4 × Rs 158,920 = Rs 635,680;
    - visa, hotels (Makkah 8 nights, Madinah 6 nights) and transport: SAR 8,356.60 × 76.50 = Rs 639,280.
    - 76.50 is the booking ROE, copied from the quotation. It locked when the agent confirmed, because an agent on credit pays nothing then (the currency line at the top; currency proposal, sections 5.2 and 6).
  - **B.** MF-BKG-SAMPLE-204: 2 return air tickets Multan–Dubai, travel Sat 26 Dec. Rs 187,640.
  - **C.** MF-BKG-SAMPLE-209: Umrah for 2, travel Wed 10 Feb to Wed 24 Feb 2027. Rs 619,740.
- **Costs of A:** air 4 × Rs 151,340 = Rs 605,360. Land package SAR 7,438.00, recorded at 74.86 (the market rate on the bill day) = Rs 556,809. Total Rs 1,162,169.

### Step by step

**1 · Tue 1 Dec · Account opened.** Rizwan fills the form and sends it for approval. You approve at 17:05. The opening balance is Rs 0, so there is no entry.

**2 · Wed 2 Dec · Security deposit received** by bank transfer. Voucher MF-VCH-SAMPLE-0402. What the agent owes does not change.

| Debit | Credit | Amount |
|---|---|---|
| Bank Account | Agent security deposits | 400,000 |

**3 · Fri 4 Dec · Booking A confirmed** by Hina in the Booking CRM, "For: travel agent". Credit check: Rs 1,274,960 used after this booking, 64% of the limit. Passed. No entry.

**4 · Sat 5 Dec · Invoice MF-INV-SAMPLE-0201**, Rs 1,274,960, raised by Hina at 11:20 from the quotation (Create invoice), with booking MF-BKG-SAMPLE-201 picked in the Booking box. It waits in "To post". Rizwan posts it at 15:05. Due Sun 20 Dec (15 days; earlier than 15 days before departure). A package, so the sale waits for the travel date.

| Debit | Credit | Amount |
|---|---|---|
| Accounts Receivable · Saffron Kiln | Bookings not yet travelled | 1,274,960 |

**5 · Mon 7 Dec · Part payment from the agent**, Rs 382,490, for invoice 0201 only. Receipt MF-RCP-SAMPLE-0201-P382490.

| Debit | Credit | Amount |
|---|---|---|
| Bank Account | Accounts Receivable · Saffron Kiln | 382,490 |

**6 · Wed 9 Dec · Booking B confirmed and invoiced** by Rizwan, so it posts at once. Credit check: Rs 1,080,110 used, 54%. Passed. Invoice MF-INV-SAMPLE-0204, 2 × Rs 93,820 = Rs 187,640, due Thu 24 Dec. Air tickets count on the invoice date (decisions 7 and 8).

| Debit | Credit | Amount |
|---|---|---|
| Accounts Receivable · Saffron Kiln | Sales — Ticketing | 187,640 |

**7 · Wed 9 Dec · Ticket bill for B** from Ravi Skyline, their bill RS-SAMPLE-7781, 2 × Rs 89,960. Voucher MF-VCH-SAMPLE-0406.

| Debit | Credit | Amount |
|---|---|---|
| Cost of Sales — Ticketing | Accounts Payable · Ravi Skyline | 179,920 |

**8 · Thu 10 Dec · Two bills for A.** Air from Ravi Skyline, their bill RS-SAMPLE-7786, voucher MF-VCH-SAMPLE-0408. Land package from Ajyad Crescent, their bill AC-SAMPLE-2291, SAR 7,438.00 × 74.86 = Rs 556,809, voucher MF-VCH-SAMPLE-0409. Bilal approved the land package on the procurement desk; it waited in "To post" until Rizwan posted it.

| Debit | Credit | Amount |
|---|---|---|
| Costs of bookings not yet travelled | Accounts Payable · Ravi Skyline | 605,360 |
| Costs of bookings not yet travelled | Accounts Payable · Ajyad Crescent | 556,809 |

**9 · Tue 15 Dec · Ajyad Crescent paid** SAR 7,438.00 at the bank's rate of 75.02 = Rs 557,999, bank advice BA-SAMPLE-5602. Exchange loss Rs 1,190. The bank's charges Rs 1,265. Voucher MF-VCH-SAMPLE-0411. Total out of the bank: Rs 559,264.

| Debit | Credit | Amount |
|---|---|---|
| Accounts Payable · Ajyad Crescent | Bank Account | 556,809 |
| Exchange gain or loss | Bank Account | 1,190 |
| Bank Charges | Bank Account | 1,265 |

- The Payable entry carries the bill's rate: SAR 7,438.00 × 74.86 = Rs 556,809. So the riyals and the rupees owed to Ajyad Crescent reach zero together, and the database's one-rupee check passes (`firestore.rules:873-882`). The bank's rate, 75.02, stays on the payment and in the exchange entry's description.
- Types (section 4.1, rules): the first entry is a payment carrying Ajyad Crescent. The other two are journals with no supplier. The three post together under one voucher number.

**10 · Wed 16 Dec · Ravi Skyline paid** for two bills at once: Rs 605,360 (A) + Rs 179,920 (B) = Rs 785,280. Voucher MF-VCH-SAMPLE-0413.

| Debit | Credit | Amount |
|---|---|---|
| Accounts Payable · Ravi Skyline | Bank Account | 785,280 |

**11 · Mon 21 Dec · Final payment from the agent**, Rs 1,104,360, cash deposited at our bank's Multan branch, slip DS-SAMPLE-88213. Our bank kept Rs 150. Posted once as MF-VCH-SAMPLE-0415. Allocated oldest first (picture (d)):

- MF-INV-SAMPLE-0201: Rs 892,470, now paid in full (receipt line MF-RCP-SAMPLE-0201-P1274960). It was due Sun 20 Dec, so it was 1 day late.
- MF-INV-SAMPLE-0204: Rs 187,640, paid in full (receipt line MF-RCP-SAMPLE-0204-P187640).
- On account: Rs 24,250.

| Debit | Credit | Amount |
|---|---|---|
| Bank Account | Accounts Receivable · Saffron Kiln | 1,104,360 |
| Bank Charges | Bank Account | 150 |

Types: the first entry is a receipt carrying the agent. The bank charge is a journal with no agent, so the statement shows the full Rs 1,104,360.

**12 · Wed 23 Dec · Booking B cancelled with a charge.** The family cannot travel. Ravi Skyline refunds the tickets less the airline's penalty of 2 × Rs 8,450 = Rs 16,900: their credit note RS-SAMPLE-7790 for Rs 163,020. We charge the agent the airline's penalty plus our fee of 2 × Rs 3,270: Rs 23,440 in all. Credit note to the agent MF-VCH-SAMPLE-0428: Rs 187,640 less Rs 23,440 = Rs 164,200. Rizwan prepares it; you approve. Invoice 0204 was already paid, so the Rs 164,200 goes on account (decision 12). Supplier side: voucher MF-VCH-SAMPLE-0429.

| Debit | Credit | Amount |
|---|---|---|
| Sales — Ticketing | Accounts Receivable · Saffron Kiln | 164,200 |
| Sales — Ticketing | Cancellation charges earned | 23,440 |
| Accounts Payable · Ravi Skyline | Cost of Sales — Ticketing | 163,020 |
| Cancellation charges paid to suppliers | Cost of Sales — Ticketing | 16,900 |

Types: all four are journals. Only the first carries the agent, and only the third carries Ravi Skyline, because only they touch Receivable or Payable. The two credit notes (0428 to the agent, 0429 from Ravi Skyline) each post their two entries together.

After this, Sales — Ticketing and Cost of Sales — Ticketing for booking B are both back to zero. The cancellation leaves Rs 23,440 − Rs 16,900 = **Rs 6,540** of profit, our fee. Ravi Skyline now owes us Rs 163,020, kept against its next bill.

**13 · Tue 29 Dec · Booking C confirmed.** Credit check: the agent is Rs 188,450 in credit, so Rs 431,290 is used after this booking, 22%. Passed.

**14 · Wed 30 Dec · Invoice MF-INV-SAMPLE-0209**, 2 × Rs 309,870 = Rs 619,740, raised by Hina, posted by Rizwan the same day. Due Thu 14 Jan. A package, so it waits for the travel date. The screen offers to use the Rs 188,450 on account.

| Debit | Credit | Amount |
|---|---|---|
| Accounts Receivable · Saffron Kiln | Bookings not yet travelled | 619,740 |

### The agent's December statement

Saffron Kiln Travels, MUL-017. 1 to 31 Dec 2026. A plus balance means the agent owes us; a minus balance means it is in the agent's favour.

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

- 0 + 2,082,340 − 1,651,050 = **431,290** owed by the agent on 31 Dec.
- Open invoice: MF-INV-SAMPLE-0209, Rs 619,740, not yet due. Money on account: Rs 24,250 + Rs 164,200 = Rs 188,450. Net to pay: Rs 431,290.
- Security deposit held: Rs 400,000. It is not on the statement's running balance.
- Credit used: Rs 431,290 of Rs 2,000,000, 22%.

### After December

**15 · Mon 4 Jan · Money on account used for invoice 0209.** Rizwan confirms the screen's offer: Rs 188,450 is matched to invoice 0209. Receipt line MF-RCP-SAMPLE-0209-P188450. **No entry**: the money is already on the agent's account. Invoice 0209 now shows Rs 431,290 left to pay, and the agent's balance stays Rs 431,290. A later save of invoice 0209 must not post this Rs 188,450 again (section 11, item 7).

**16 · Thu 14 Jan · Group A departs.** That morning the system has prepared the two entries in the "To post" list; Rizwan presses "Post departures". The two entries go under the invoice and the booking numbers (like today's tax and advance entries: `admin_providers.dart:1568, 1624`). Both are journals with no agent, so the agent's statement does not change.

| Debit | Credit | Amount |
|---|---|---|
| Bookings not yet travelled | Sales — Umrah | 1,274,960 |
| Cost of Sales — Umrah | Costs of bookings not yet travelled | 1,162,169 |

### Does it all add up?

**Every entry balances.** Each has one debit and one credit of the same amount. The 20 entries above (18 in December, 2 on 14 January) move Rs 9,460,662 on each side: Rs 7,023,533 in December and Rs 2,437,129 on 14 January.

**The books on 31 December (these entries only):**

| Account | Debit balance | Credit balance |
|---|---|---|
| Bank Account | 542,156 | |
| Accounts Receivable · Saffron Kiln | 431,290 | |
| Costs of bookings not yet travelled | 1,162,169 | |
| Accounts Payable · Ravi Skyline (owes us back) | 163,020 | |
| Accounts Payable · Ajyad Crescent | 0 | |
| Exchange gain or loss | 1,190 | |
| Bank Charges | 1,415 | |
| Cancellation charges paid to suppliers | 16,900 | |
| Sales — Ticketing and Cost of Sales — Ticketing | 0 | 0 |
| Agent security deposits | | 400,000 |
| Bookings not yet travelled (A 1,274,960 + C 619,740) | | 1,894,700 |
| Cancellation charges earned | | 23,440 |
| **Total** | **2,318,140** | **2,318,140** |

- Bank: in 400,000 + 382,490 + 1,104,360 = 1,886,850. Out 559,264 + 785,280 + 150 = 1,344,694. Left 542,156.
- Accounts Receivable for Saffron Kiln = 431,290 = the statement's closing balance.
- Each statement worked out from the entries' types (section 4.1, rules) equals its account in the books: Saffron Kiln 431,290 owed to us; Ravi Skyline 163,020 in our favour (785,280 billed − 785,280 paid − 163,020 credit note); Ajyad Crescent 0 (556,809 billed − 556,809 paid).

**Profit:**

- December: Rs 23,440 − 16,900 − 1,190 − 1,415 = **Rs 3,935**. Booking A's sale is not in December, because the group has not travelled. Its exchange loss and bank charges are, because the supplier was paid in December (currency proposal, section 6).
- January, booking A travels: Rs 1,274,960 − 1,162,169 = **Rs 112,791**.
- Profit by booking:
  - A: 1,274,960 − 1,162,169 − 1,190 exchange − 1,265 bank charges = **Rs 110,336**.
  - B: cancellation charge 23,440 − airline penalty 16,900 = **Rs 6,540**.
  - Bank charge on the agent's payment, not tied to one booking: Rs 150.
  - Together: 110,336 + 6,540 − 150 = **Rs 116,726** = 3,935 + 112,791.

---

## 9. What stays exactly as today

- **Quotations,** all of `lib/features/admin/quotation/`: the B2B choice, the agent boxes, the B2B rates, the PDFs, and the way a quotation opens the invoice editor (`admin_quotation_list.dart:514-527`, `admin_quotation_builder.dart:1207-1220`). Accounting only reads what a quotation passes in.
- **Numbering:** no new series. Credit notes and supplier bills use MF-VCH. The new automatic travel entries follow today's pattern for tax and advance entries. The numbers stay as they are:
  - MFLY-…: a quotation made in Quotations (`admin_quotation_models.dart:166-178`), and the booking it makes (`quotation-native.js:151-155`);
  - MF-QTN: the quotation sent from a customer request (`doc-number.js:1-9`);
  - MF-BKG, MF-INV and MF-VCH (`admin_finance.dart:1948`);
  - MF-RCP: the invoice number with INV swapped for RCP. A part-payment ends in -P and the amount paid so far (`invoice_payment.dart:26-38`).
  - One addition: a receipt line that would repeat a number already used (after a moved allocation, section 5.1) gets a short ending such as -2.
- **Pricing math:** quotation totals (`admin_quotation_models.dart:560-621`), invoice totals and discounts (`cms_models.dart:754-782`), and the tax split (`admin_providers.dart:1520-1576`).
- **Voucher money rules:** one debit, one credit, one rupee amount per entry (`finance_models.dart:217`); entries are voided, never deleted (`finance_models.dart:324-325`); an entry counts only when approved and not voided (`finance_providers.dart:87`); the one-rupee check on foreign entries (`finance_models.dart:314-319`, `firestore.rules:873-882`).
- **Old records:** every existing invoice, receipt, entry, account and opening balance stays exactly as it is. Nothing is re-posted, renumbered or merged. Old agent ledgers are linked, not changed.
- **Old entries are protected by the go-live lock.** Today, editing an invoice rewrites its own automatic entries: amount, accounts, party, department and date (`admin_invoices.dart:837-847`, `admin_providers.dart:1326-1337, 1206-1249`). So on go-live day every earlier month is locked, with your OK (decision 11). After that, an old invoice's entries can no longer be rewritten. A later correction to an old invoice is a credit note, or a reversal, in the open month.
- **How the app talks to the server,** including its error codes and the request for the next invoice number (`admin_api.dart:181-224`).
- **Direct customers:** the invoice screen, Mark paid, Record payment and receipts look and work as today, with today's receipt numbers (`admin_providers.dart:1810-2054`). What changes for them:
  - a package's sale counts on the travel date (decision 8);
  - the invoice must name one of the six departments (section 4.4) and its booking (section 4.2);
  - an invoice from sales staff waits in "To post" (section 4.3);
  - a cancellation is a credit note, never today's Cancel invoice, and the credit note settles its own invoice first (section 4.1, rules).
- **Bookings stay money-free.** The Booking CRM stores no money of its own; its money panel reads the linked invoice (`booking_providers.dart:3-11`).
- **Statement PDF headings** (`statement_pdf.dart:175-176`).
- **The currency proposal's rules:** rupee books, foreign invoices only for agents abroad, Exchange gain or loss, locks, with the one addition for agents on credit (top of this proposal).

---

## 10. Decisions for you

1. **Bring travel agents back?** In August 2026 the business was set to B2C only (`admin_dashboard.dart:242-246`).
   Recommended: yes, as accounts in Accounts & Finance only. Quotations stay as they are. This proposal adds no agent login or agent portal. The code checks that guard "B2C only" are changed on purpose (section 11).
   - **1b. Do agents still book or pay on mavensflyagents.com,** the separate agent system (`docs/ARCHITECTURE.md:5`)? Please tell us before anything is built. Recommended: if yes, each agent's balance there becomes its opening balance here, and from go-live agents' bookings and payments are recorded here only. So no agent ever has two ledgers. What happens to the portal itself is a separate decision for you.

2. **Who opens, approves, holds and closes an agent account?**
   Recommended: Accounts opens. You approve before the first booking. Accounts or the system can put an account on hold. A hold the system put on lifts by itself once no invoice is more than 30 days late. Only you lift a hold Accounts put on, or close an account. Any change to the limit, days, deposit, phone or opening balance needs your approval.

3. **Credit limit: warn or stop?**
   Recommended: a warning at 75% of the limit; a stop at 100%. Also a stop when any invoice is more than 30 days late. Only you can let one booking through a stop, with a reason.
   - The system puts the account on hold when any invoice is more than 30 days late. The hold lifts by itself once no invoice is more than 30 days late. A hold stops new bookings only (section 3.4).

4. **Default payment terms?**
   Recommended: 15 days from the invoice. For packages, never later than 15 days before departure, so the Saudi side can be paid on time. Each agent can have its own days, which you approve (decision 2); more than 30 is not recommended.
   - If that day has already passed when the invoice is raised, the invoice is due on its own date. It is then paid before tickets and visas are issued.

5. **Security deposits?**
   Recommended: for agents who buy on credit, at least 20% of the limit, in cash or as a bank guarantee. Prepaid agents need none. Credit opens when the deposit or guarantee is received; until then the agent is prepaid. Cash deposits sit in "Agent security deposits", never in income. They are used for unpaid invoices only with your approval, and returned (or used) once the balance is settled, before you close the account. Guarantees are kept in a list with a reminder 30 days before expiry.

6. **Net rates or commission for agents?**
   Recommended: net rates, no commission. Quotations already hold one B2B price per item (`admin_quotation_models.dart:661-690`), so the agent's price is the sale. A special discount for one agent lowers the sale on the invoice. If you choose commission instead, it also lowers the sale, through the account "Agent commission and discounts", and the accountant checks the tax on it.

7. **Air tickets and visas: the full price as the sale, or only our fee?**
   Recommended: inside a package, the full price is the sale; group seats bought in advance wait for decision 16. Single tickets bought on request: the full fare, as today (`admin_providers.dart:1527-1538`), until your accountant answers. They sit in Sales — Ticketing and Cost of Sales — Ticketing, which hold nothing else (section 4.4).
   - Visas: the government or embassy fee may be money collected for the government, not our sale (`practice.md` section 2.3). Until the accountant answers, it posts to its own pair of accounts (section 7), apart from our processing fee.
   - If the accountant says "only the fee" for either, a short follow-up proposal comes first. Because these amounts are already kept apart, only the reports change, not the entries.

8. **When does a sale count?**
   Recommended: packages (Umrah, tours, hotels, transport) on the travel date; air tickets and visas on the invoice date. Until the trip starts, the invoiced amount waits in "Bookings not yet travelled" and its supplier costs in "Costs of bookings not yet travelled". Each month's profit then matches the trips that really happened. Until the accountant answers decision 15, Hajj posts as Umrah, as the procurement desk already does, and counts on the travel date.
   - The other choice: everything on the invoice date, as today (`admin_providers.dart:1537`). Then row 8 of the table in section 4.1 posts nothing, and a month can show a sale whose costs arrive the next month.

9. **Invoices raised by sales staff: "To post" list or automatic?**
   Recommended: the "To post" list (section 4.3). Accounts checks and posts. Nothing in the database rules for the books has to change.

10. **Fixing a posted entry: void, or reversal?**
    Recommended: while the month is open, void and post again, as today (`admin_finance.dart:1147-1172`) and as the currency proposal says. You can also still correct an issued invoice with a reason, as the currency proposal says (its section 6). Once a month is locked, it never changes. Post a reversal and the right entry in the open month. Correct an invoice with a credit note or a further invoice. Credit notes use the voucher number MF-VCH, so no new numbering is added.

11. **Lock each month?**
    Recommended: yes. After the month-end checks in section 6.6, by the 10th of the next month. Only you can unlock, with a reason, and it is recorded.
    - On go-live day, every earlier month is locked, with your OK. Today an invoice edit rewrites its own old entries (`admin_providers.dart:1206-1249`); the lock stops that, so old records stay exactly as they are.

12. **Money given back on a cancellation: refund, or keep on the agent's account?**
    Recommended: for agents, what is left after the charge stays on account, for the next booking, unless the agent asks for it back. A refund then needs your approval. For direct customers, it is paid back through the credit note and the refund (rows 10-11 of the table in section 4.1), less any charge. Today's refund pays back everything (`admin_providers.dart:1729-1776`).

13. **Close the side doors for sales?**
    Recommended: yes. Only invoices and credit notes post sales. File Costing "From Booking" stops posting a sale. The Posting Center's sale tiles, Vouchers › New Voucher › Sale Invoice and Statements › Import Visa Entries stay for corrections only, with your approval. Old entries stay.

14. **Statements and reminders: one tap, or sent automatically?**
    Recommended: one tap. The system prepares them; Accounts sends each one, and WhatsApp opens already addressed to the agent's registered number. Nothing goes to an agent without a person pressing send. Sending automatically would need a new sender on the server and your separate OK.

15. **Taxes and other questions for the accountant.**
    Recommended: ask the accountant before go-live, using `practice.md` section 8. The system keeps each tax on its own line, as today (`admin_providers.dart:1555-1576`). The questions:
    - Punjab sales tax on travel agent services, and its Hajj and Umrah exemption.
    - Tax withheld on any commission.
    - Tax deducted by corporate customers (the account "Income tax deducted by customers and agents").
    - Taxes inside air tickets.
    - Whether a cancellation charge we keep carries tax.
    - If you sell Hajj: what part is your own income, and which accounts Hajj money uses (`practice.md` section 2.3).
    - Which identity an agent must give: recommended, NTN for a registered agency, otherwise the owner's CNIC. And the DTS licence: recommended, its number and expiry required.
    - Money on account from an agent abroad: kept in rupees or in its currency, and whether month end values it again.

16. **Group tickets: in this proposal, or a separate one?**
    Today group tickets never reach the books, and their purchase cost is readable by anyone (section 12). A block of seats has no booking number, which a supplier bill here needs (section 5.3).
    Recommended: a separate short proposal, after this one. Its seats get their own sales and cost accounts, and unsold seats and forfeited deposits go to a loss account (`practice.md` section 1.2). Until then, group seats stay as today.

17. **When you are away, who approves?**
    Recommended: you name one senior Accounts person. That person may approve credit notes and refunds up to an amount you set, but never one they prepared. Every such approval is recorded, and you see the list the next day. Everything else waits for you. Until you name the person and the amount, credit notes and refunds wait for you too.

**What will come to you to approve**

| What | How often |
|---|---|
| A new agent account; a change to its limit, days, deposit, phone or opening balance | Once per agent, then rarely |
| Lifting a hold Accounts put on; closing an account | Rarely |
| An answer for each old agent ledger (section 3.7) | Once each, before go-live |
| One booking let through a credit stop, or an invoice over the limit (section 6.3) | Only when it happens |
| A cancellation credit note; a price-correction credit note | Every cancellation or correction |
| A refund; a security deposit used or returned | Every time |
| A wrong allocation moved (section 5.1) | Rarely |
| A write-off; a supplier keeping an advance (rows 17-18) | Rarely |
| A sale typed by hand as a correction (decision 13) | Rarely |
| Old invoices posted after go-live (section 4.3); the go-live lock | Once, at go-live |
| Reversing a sale found twice in the books (section 11) | Once, at go-live |
| Unlocking a month | Rarely |

**One check, not a decision:** ask the accountant to confirm decisions 7 and 8 under the accounting rules MavensFLY follows (`practice.md`, sections 2 and 3).

---

## 11. If you approve

1. **Nothing goes live until you have seen it.**
2. **Four checks first,** on a test copy, before anything is built:
   - **Can a B2B and a B2C invoice get the same number on the same day?** A code test expects both to start at 0001 each day in the same format (`staffparity.test.mjs:176-193`; `admin_api.dart:193-194`). If they can repeat, a B2B invoice's sale would overwrite a B2C invoice's sale in the books. Posting treats the same number as the same entry (`admin_providers.dart:1190-1249`). The number is given out by a server file that was not opened, so this is not confirmed.
     - If so, B2B invoices take their numbers from the same daily counter as B2C, so no two share a number (`admin_api.dart:195-207`). Nothing on the server changes (`staffparity.test.mjs:185-186, 191-192`). Any change on the server would be a separate decision for you.
   - **How many old agent ledgers and B2B invoices exist.** A read-only count, with your OK.
   - **How many saved invoices never reached the books.** A read-only count, with your OK.
   - **How many sales may already be in the books twice.** A read-only count, with your OK. It counts bookings that have both a File Costing sale (MF-VCH-BK-…) and an invoice (`admin_finance.dart:3086-3140`, `admin_providers.dart:1527-1538`). It also counts quotations invoiced more than once. The accountant then reverses each confirmed duplicate in the open month, with your approval. Nothing is deleted.
3. **Then five build steps,** each tested away from live, on a test copy with sample data marked SAMPLE. The live database is never used for testing.
   - Step 1: the Travel agents screen (open, approve, hold, close, duplicate checks, old ledgers to review), opening balances as entries, the short summary for sales staff, agent statements showing every department.
   - Step 2: booking, invoice and quotation tied together; one invoice per service; the Agent account box on B2B invoices; a visa's government fee as its own invoice line; due dates; the credit check; the "To post" list, including desk bills; the Booking CRM for Accounts, to read only.
   - Step 3: Receive money (allocation, on account, any bank account, bank charges); security deposits; supplier bills and payments with allocation. Foreign-currency receipts and bills arrive with the currency proposal's step 3.
   - Step 4: sales counted on the travel date (the new accounts), "Post departures", cancellations with charges, credit notes, refunds, the side doors closed.
   - Step 5: the agent page with aging per invoice; monthly statements and the daily list of reminders to send; the reports; the books-against-statements check; the month lock.
4. **Existing records are never rewritten.** Old invoices, receipts, entries, accounts and opening balances keep their figures exactly. Because today an invoice edit rewrites its own entries, every month before go-live is locked on go-live day, with your OK (decision 11).
5. **New database rules** (agent accounts, allocations, supplier bills, locks) are compared with the live rules first. The rules in the code and the rules on the live database differ (`firestore.rules:706-710`). They are published only with your go-ahead.
6. **The code checks that guard "B2C only"** (no Agents menu entry, new invoices B2C only: `b2cspeed.test.mjs:261-272`) are changed on purpose, only after you answer decision 1. The check that keeps the Posting Center's sale tiles for customers (`partymatch.test.mjs:127-136`) can stay as it is. An agent's payments are received on its own page, and its invoices come from its bookings (section 4.2).
7. **In every step, all of today's tests still pass.** New tests cover each rule, including these risks found in today's code:
   - saving an invoice again never posts its money a second time. That covers a payment for several invoices, money on account (from a payment or a credit note) and a security deposit used. Today it would (`cms_models.dart:807-808`; `admin_providers.dart:1470-1504, 1618-1633`): in the worked example, saving invoice 0209 after step 15 would post Rs 188,450 that never arrived;
   - a credit note on an unpaid or part-paid invoice first settles what is open on that invoice. Mark paid and Record payment then offer only what is left. An amount already credited never counts in aging or towards a hold. Without this rule, Mark paid would post the credited amount as money received (`admin_providers.dart:1828, 1884-1895`);
   - a receipt number never repeats after a correction. Today's part-payment number is the amount paid so far (`invoice_payment.dart:26-31`), which can come back after money is moved;
   - a security deposit never changes what the agent owes. Today every receipt entry counts against the payer (`finance_providers.dart:148-153`), so deposits must not be posted as receipts;
   - a B2B invoice never lands on a customer or supplier with the same phone (`admin_providers.dart:1120-1147`);
   - each new entry takes the type and party set in section 4.1, and two entries of one document never overwrite each other (`admin_providers.dart:1206-1249`);
   - a sale posts once per booking service; a locked month cannot change; every entry balances; Accounts Receivable equals the statements.
8. **The accountant checks one sample month** on the test copy.
9. **You see each step,** in pictures and on the test copy, before anything goes live.

---

## 12. Found while checking (not part of this proposal)

Each can be fixed on its own.

- **Possible clash of B2B and B2C invoice numbers.** See section 11, first check. Not confirmed.
- **Opening balances typed on customers, suppliers and old agents are outside the books.** A customer's or agent's balance adds the opening figure typed on it (`finance_providers.dart:119-126`). The books' own accounts, such as Accounts Receivable, never see that figure: they add only their own opening and the entries (`finance_providers.dart:89-100`). So Accounts Receivable in the books and the statements can differ by those amounts. The accountant can bring them in with one new entry each; old records stay as they are. That entry names no customer, agent or supplier, because the statement already includes the typed figure (section 6.6).
- **Deleting an invoice also deletes its automatic entries for ever** (`admin_providers.dart:1681-1702`). Only the owner accounts can do it (`firestore.rules:697, 906`). With credit notes and reversals, delete is no longer needed for posted invoices.
- **Group tickets never reach the books,** and their purchase cost is readable by anyone. The group tickets screen has no posting code (search in section 13). The cost is meant for Accounts only (`group_ticket.dart:119-120`), but the database lets anyone read those records (`firestore.rules:293-294`).
- **An error message sends staff to an "Un-void" button that does not exist** (`admin_providers.dart:1540-1544`). Voiding is one way only (`admin_finance.dart:1147-1172`).
- **One "B2C only" code check probably no longer matches the code.** It expects the old wording of the New invoice action (`b2cspeed.test.mjs:270-272`); the code now reads differently (`admin_invoices.dart:515-518`). Reading only; the test was not run.
- **The cancel code's own note says it debits Sales, but it debits Accounts Receivable** (`admin_providers.dart:1704-1710` against `1759-1765`). Wording only; the entry is right.

---

## 13. Code references (all read only)

Code: `/home/user/mf-acct`, commit 2f8aa30c, the code that is live now. Nothing there was changed, built or run.

**Files (short name = full path)**

- `admin_dashboard.dart` = `lib/features/admin/admin_dashboard.dart`
- `permissions.dart` = `lib/data/models/permissions.dart`
- `admin_finance.dart` = `lib/features/admin/admin_finance.dart`
- `admin_finance_saas.dart` = `lib/features/admin/admin_finance_saas.dart`
- `admin_invoices.dart` = `lib/features/admin/admin_invoices.dart`
- `admin_providers.dart` = `lib/features/admin/admin_providers.dart` (only lines 1097-1370 and 1459-2060 were read)
- `admin_journal.dart` = `lib/features/admin/admin_journal.dart`
- `admin_hotel_desk.dart` = `lib/features/admin/admin_hotel_desk.dart`
- `admin_group_tickets.dart` = `lib/features/admin/admin_group_tickets.dart` (searched only)
- `finance_statement.dart` = `lib/features/admin/finance_statement.dart`
- `booking_providers.dart` = `lib/features/admin/booking_providers.dart`
- `booking_detail.dart` = `lib/features/admin/booking_detail.dart`
- `booking_repo.dart` = `lib/features/admin/booking_repo.dart`
- `booking_reports.dart` = `lib/features/admin/booking_reports.dart`
- `finance_providers.dart` = `lib/data/finance_providers.dart`
- `finance_models.dart` = `lib/data/models/finance_models.dart`
- `cms_models.dart` = `lib/data/models/cms_models.dart`
- `booking_crm.dart` = `lib/data/models/booking_crm.dart`
- `group_ticket.dart` = `lib/data/models/group_ticket.dart`
- `invoice_payment.dart` = `lib/data/invoice_payment.dart`
- `invoice_cancel.dart` = `lib/data/invoice_cancel.dart`
- `doc_numbers.dart` = `lib/data/doc_numbers.dart`
- `admin_api.dart` = `lib/data/admin_api.dart`
- `statement_pdf.dart` = `lib/core/utils/export/statement_pdf.dart`
- `admin_quotation_models.dart` = `lib/features/admin/quotation/admin_quotation_models.dart`
- `admin_quotation_builder.dart` = `lib/features/admin/quotation/admin_quotation_builder.dart`
- `admin_quotation_list.dart` = `lib/features/admin/quotation/admin_quotation_list.dart`
- `quotation_to_invoice.dart` = `lib/features/admin/quotation/quotation_to_invoice.dart`
- `quotation_adapter.dart` = `lib/features/admin/quotation/quotation_adapter.dart`
- `quotation_draft_store.dart` = `lib/features/admin/quotation/quotation_draft_store.dart`
- `admin_quotation_bookings.dart` = `lib/features/admin/quotation/admin_quotation_bookings.dart`
- `admin_leads.dart` = `lib/features/admin/admin_leads.dart`
- `quotation-migrate.js` = `functions/quotation-migrate.js`
- `quotation-native.js` = `functions/quotation-native.js`
- `doc-number.js` = `functions/doc-number.js`
- `ARCHITECTURE.md` = `docs/ARCHITECTURE.md`
- `b2cspeed.test.mjs` = `tool/rules/b2cspeed.test.mjs`
- `partymatch.test.mjs` = `tool/rules/partymatch.test.mjs`
- `staffparity.test.mjs` = `tool/rules/staffparity.test.mjs`
- `firestore.rules` = `firestore.rules`

**What each reference shows**

- Added in this revision:
  - The separate agent system — `docs/ARCHITECTURE.md:5`, `b2cspeed.test.mjs:17-19, 236-237`. The Agents menu was removed by git commit 75f1bedf (17 Aug 2026).
  - Two booking registers: the Booking CRM's MF-BKG — `doc_numbers.dart:60-74`; a booking is born confirmed — `booking_crm.dart:62-65`. Quotations' own MFLY-BKG, made on a confirmed status — `admin_quotation_builder.dart:1225-1256`, `quotation-native.js:151-155, 889-950, 1420`; its rules and the "not yet deployed" note — `firestore.rules:726-731, 750-760`; its menu — `admin_dashboard.dart:682-687`; no money on it — `admin_quotation_bookings.dart:1-12`. Quotation numbers MFLY-… — `admin_quotation_models.dart:166-178`; MF-QTN is the request quotation — `doc-number.js:1-9`.
  - Other sale doors: the Vouchers menu and every voucher type — `admin_dashboard.dart:264-266`, `admin_finance.dart:681-701`; any receivable party — `admin_finance.dart:1277-1283`; Import Visa Entries — `finance_statement.dart:199-206, 670-672, 740-779`.
  - Invoice doors: the lead's Create invoice — `admin_leads.dart:1519-1534`; Convert to booking — `admin_leads.dart:1505, 2133`; a booking made from a website booking — `booking_detail.dart:516-521`; cost and margin behind `accounts.costing` — `booking_detail.dart:366-376`.
  - Agent party made on Mark paid and Record payment — `admin_providers.dart:1879-1883, 1994-1998`; a refused write returns nothing — `admin_providers.dart:1148-1150`.
  - Same reference and type: a hand voucher refuses or lands on the same document — `admin_finance.dart:2039-2092`; a compound journal posts in one batch after one check — `admin_journal.dart:130-190`; Journal Clearing made on first use — `admin_journal.dart:155-167`.
  - How a type decides a statement line — `finance_providers.dart:148-169`; "Refund" label — `finance_providers.dart:140-146`; the refund is a payment — `admin_providers.dart:1759-1765`; the balance sheet nets each account — `finance_providers.dart:318-340`; no Hajj department — `finance_providers.dart:559-566`.
  - Quotation payments kept on the quotation — `quotation_adapter.dart:343-352`; the invoice prefill has none — `quotation_to_invoice.dart:259-275`.
  - Totals: quotation — `admin_quotation_models.dart:560-621`; invoice — `cms_models.dart:754-782`; advance = paid figure less settled — `cms_models.dart:807-808`.
  - The next-number request sends "b2b" — `admin_api.dart:195-207`; the test of the separate B2B counter — `staffparity.test.mjs:185-186, 191-192`.
  - The Cancel invoice button — `admin_invoices.dart:989-1029`.
- Added in the fix round: the Booking CRM menu entry needs the bookings view — `admin_dashboard.dart:189-191`; Accounts' default rights, without it — `permissions.dart:346-353`; Hajj bills filed under Umrah on the procurement desk — `admin_hotel_desk.dart:6157`; Mark paid posts the invoice total less its paid figure — `admin_providers.dart:1828`; the "No invoice raised" report — `booking_reports.dart:221-227`.
- No Agents menu entry, with the "B2C only (owner decision, Aug 2026)" note — `admin_dashboard.dart:242-252`. No Agent Receipt tile; sale tiles limited to customers — `admin_finance_saas.dart:66-136`. New invoices go straight to B2C — `admin_invoices.dart:1-4, 508-518`.
- The unreachable agents screen: `FinPartiesScreen` — `admin_finance.dart:88-96`; its agent wording — `admin_finance.dart:2134-2150, 2244-2247`. New party and import need the "parties" permission — `admin_finance.dart:2193, 2217`; the edit pencil has no check — `admin_finance.dart:2335-2341`.
- The party matcher: phone, then name, type ignored when looking, used only when creating — `admin_providers.dart:1097-1151` (`1120-1147`). Invoice posting asks for type agent if B2B — `admin_providers.dart:1515-1519`. Phone normalised to the last 10 digits — `finance_models.dart:155-167`.
- An account's fields: no code, limit, terms or deposit; opening balance a plain figure — `finance_models.dart:112-141`. Customers and agents both on the receivable side — `finance_models.dart:176-177`.
- Automatic posting: duplicate check by reference and type — `admin_providers.dart:1190-1196`; an existing entry re-synced in place — `admin_providers.dart:1206-1249`; a voided entry blocks posting — `admin_providers.dart:1219-1225`; the "Un-void" message — `admin_providers.dart:1540-1544`.
- Invoice save, then posting; the "not posted" mark and its ignored failure — `admin_providers.dart:1306-1356` (`1336-1348`, `1342-1345`); the refusal text for non-Accounts staff — `admin_providers.dart:1358-1365`. The red "SAVED, but NOT posted" message — `admin_invoices.dart:1990-2001`.
- Invoice posting: sale at total minus tax, dated on the invoice date — `admin_providers.dart:1506-1538`; tax entry — `admin_providers.dart:1555-1576` (reference `1568`); advance entry — `admin_providers.dart:1587-1644` (reference `1624`); what counts as already settled — `admin_providers.dart:1459-1504`.
- A new invoice has no payment method, so its advance goes to Cash in Hand — `admin_invoices.dart:1927-1961`, `invoice_cancel.dart:56-65`.
- Delete removes automatic entries — `admin_providers.dart:1663-1702`. Cancel: comment, refund of everything received, voids — `admin_providers.dart:1704-1807` (`1759-1765`); the button refunds the full paid figure — `admin_invoices.dart:983-1029` (`998`, `1023-1024`); which entries a cancel voids — `invoice_cancel.dart:36-54`.
- Mark paid — `admin_providers.dart:1810-1929` (receipt number `1842`, entry `1884-1895`). Record payment — `admin_providers.dart:1951-2054`. Receipt numbers, refusals and status — `invoice_payment.dart:26-38, 44-68, 74-83`.
- Hand vouchers: debit and credit by type, no invoice link, approved only with the approve right — `admin_finance.dart:2001-2030`; MF-VCH number and "never edited or deleted" — `admin_finance.dart:1944-1966`; one-way void — `admin_finance.dart:1147-1172`; party list filter — `admin_finance.dart:1274-1284`; New Voucher menu — `admin_finance.dart:681-701`; activity line without old and new values — `admin_finance.dart:2086-2104`.
- File Costing "From Booking": website bookings, sale ticked by default, its own MF-VCH-BK reference, always a customer — `admin_finance.dart:2912-2960, 3080-3141`.
- Dashboard receivable = sum of statements — `admin_finance.dart:276-285`. The 15 reports — `admin_finance.dart:4241-4332`; B2B vs B2C, by whether the account belongs to an agent or a customer — `admin_finance.dart:4652-4672`; profit from File Costing — `admin_finance.dart:4296-4307`.
- The one-rupee check on foreign entries — `finance_models.dart:314-319`, `firestore.rules:873-882`.
- Booking CRM: money not here — `booking_providers.dart:1-11`; money panel reads the linked invoice — `booking_providers.dart:122-140`; lines for margin only — `booking_crm.dart:359-365`; no agent on a booking — `booking_crm.dart:706-745`; the invoice link field — `booking_crm.dart:765-772`; travel dates — `booking_crm.dart:826-827`; "Raise invoice" — `booking_detail.dart:343-363`; cancel and refund paid recorded only — `booking_repo.dart:149-194`; the "No invoice raised" report — `booking_reports.dart:221-227`.
- Invoice fields: no due date, booking, quotation, account id or agent code — `cms_models.dart:682-752`. Entry fields; the invoice link — `finance_models.dart:236-329` (`270-284`); one pair per entry — `finance_models.dart:217-233`; never deleted — `finance_models.dart:324-325`.
- Counting rule — `finance_providers.dart:80-87`. Account balance — `finance_providers.dart:89-100`. Statement balance — `finance_providers.dart:115-170`. Aging per person — `finance_providers.dart:172-220`. Profit and loss by account — `finance_providers.dart:253-262`. Sales reports add sale entries — `finance_providers.dart:342-368`. Built-in ids — `finance_providers.dart:374-385`. The 30 seeded accounts and seeding — `finance_providers.dart:387-556`. Department mapping — `finance_providers.dart:558-577`.
- Journal Clearing — `admin_journal.dart:87-92`.
- Statements: "Visas only" on by default, customers first — `finance_statement.dart:21-24, 64-98`; agents list — `finance_statement.dart:121-123`; Customers / B2B Agents — `finance_statement.dart:311-326`. PDF heading — `statement_pdf.dart:175-176`.
- B2B invoice editor: signature used by quotations — `admin_invoices.dart:1309-1324`; number asked of the server, then fallback — `admin_invoices.dart:1325-1345, 39-44`; agent pick-list — `admin_invoices.dart:1533-1565`; edit button — `admin_invoices.dart:837-847`.
- Server number request; separate B2B counter, same format — `admin_api.dart:181-224` (`193-194`). The test that expects both to start at 0001 — `staffparity.test.mjs:148-193`. Booking number prefix rules — `doc_numbers.dart:36-74`.
- Procurement desk bill, vendor found by name, the misleading message — `admin_hotel_desk.dart:6154-6215`.
- Quotations (read only): client type — `admin_quotation_models.dart:54-61`; agent boxes in the header — `admin_quotation_models.dart:198-235`; B2B and B2C rates — `admin_quotation_models.dart:661-690`; agent boxes on screen — `admin_quotation_builder.dart:2773-2792`; Payments block — `admin_quotation_builder.dart:4775-4800`; invoice doors — `admin_quotation_builder.dart:1186-1221`, `admin_quotation_list.dart:481-540`; B2B mapping, traveller's phone, quotation number and agent code in the notes — `quotation_to_invoice.dart:242-276`; saved payload without the agent — `quotation_adapter.dart:227-260`; agent boxes never reach the server — `quotation_draft_store.dart:17-25`.
- Agent register: fields, including limit and terms — `quotation-migrate.js:1114-1180`; offline, test area only — `quotation-migrate.js:1-16`; read with `quotations.view`, no browser writes — `firestore.rules:767-772`.
- Rules: invoices — `firestore.rules:692-698`; repository and live rules differ — `firestore.rules:706-710`; Accounts only for accounts, parties and entries — `firestore.rules:789-803, 884-907`; department defaults — `firestore.rules:113-128`; group tickets readable by anyone — `firestore.rules:293-294`. Group ticket cost meant for Accounts only — `group_ticket.dart:119-120`.
- "B2C only" guards — `b2cspeed.test.mjs:233-275` (`261-272`); the Posting Center sale tiles kept for customers — `partymatch.test.mjs:127-136`.

**Searches run (read only)**

- `grep -rn "invoiceNumber:" lib functions` and `grep -rn "'invoiceNumber'" lib functions`: only the booking model's own mapping (`booking_crm.dart:956, 990`), the model's own copy method (`booking_crm.dart:1119`), which nothing calls with an invoice number, and an unrelated argument (`admin_providers.dart:1792`). Nothing writes a booking's invoice number.
- `grep -rn "FinPartiesScreen(" lib`: Customers and Vendors only (`admin_dashboard.dart:248, 251`).
- `grep -rn "finTxns\|autoPost\|partyIdFor" lib/features/admin/quotation/`: no results.
- `grep -rln "collection('agents')" lib`: no results.
- `grep -n "agent" lib/features/admin/quotation/quotation_adapter.dart`: no results.
- `grep -c "finTxns" functions/*.js server/crons.js server/log.js server/sheets-import.js server/triggers.js`: 0 in every file.
- `grep -rniE "periodLock|lockDate|closedUntil|booksClosed|closePeriod|lockedUntil" lib functions firestore.rules`: no results.
- `grep -rniE "exchange (gain|loss|difference)|fx ?(gain|loss)|revaluat" lib functions`: no results.
- `grep -rniE "creditLimit|credit_limit|paymentTerms|dueDate|due_date" lib`: only booking task dates and campaign wording; nothing on invoices or accounts.
- `grep -rn "customer_advances\|vendor_advances\|commission_income" lib functions`: only the seed (`finance_providers.dart:405, 415, 465`).
- `grep -c "finTxns\|autoPost\|partyIdFor" lib/features/admin/admin_group_tickets.dart`: 0.
- `grep -n -i "whatsapp" lib/features/admin/finance_statement.dart lib/features/admin/admin_invoices.dart`: a comment and a field label only; no sending button.
- `grep -rn "ledgerPending" lib test tool functions scripts firestore.rules`: only the two lines that write it (`admin_providers.dart:1343, 1351`). Nothing reads the "not posted" mark.

**Limits of this check**

- `server/app.js` and `server/index.js` were not opened, as instructed. So the invoice number counter, and anything else that lives only there, is not confirmed.
- The live database was not opened. The number of old agent ledgers, unposted invoices and register entries is not known. Whether the Quotations booking register (MFLY-BKG) is used live is not known.
- The separate agent system, mavensflyagents.com, was not opened or contacted.
- The rules quoted are the repository's `firestore.rules`. The live rules were not compared.
- No test was run. Statements about tests come from reading them.
