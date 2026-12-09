# Foreign currency across the money screens, for your approval

Riyals, dollars and dirhams in the main money screens, each with its rate (ROE). The rupee total always shown. One rate table for the whole system.

**This is a proposal. Nothing has been built. Nothing in the live system has changed.**

Every name, hotel, agency, amount, rate and reference in the pictures is invented. The references use today's numbering (MF-QTN, MF-BKG, MF-INV, MF-RCP, MF-VCH). Nothing here changes how documents are numbered.

The pictures, in the `proto` folder:

- `proto/rates-1440.png` (computer) and `proto/rates-390.png` (phone): the one rate table, with its history
- `proto/booking-line-1440.png` and `proto/booking-line-390.png`: a booking line priced in riyals, with its ROE and rupee value
- `proto/invoice-1440.png` and `proto/invoice-390.png`: an invoice with riyal lines and a rupee total
- `proto/payments-1440.png` and `proto/payments-390.png`: a receipt and a supplier payment, each with an exchange difference

One sample booking runs through three of them: the booking line, its invoice and the payment to its Makkah hotel. The receipt is a separate example, from an agent abroad.

Please look at the pictures, then answer the numbered decisions in section 9. Each has a recommended answer. If you agree with all of them, "approve as recommended" is enough.

**Words used**

- **ROE** (rate of exchange): how many rupees one riyal, dollar or dirham is worth.
- **Market rate:** what one riyal costs us at the bank today.
- **Agency ROE:** the rate we charge customers. The market rate plus a small cushion.
- **Exchange gain or loss:** the rupee difference when the same riyals are valued at two different rates.
- **Locked:** saved with the record, so a later rate change does not change it.

A reference like `fx.dart:83` means file fx.dart, line 83, in the live code. Full paths are in section 12. The background is in `money-map.md` (today's picture) and `practice.md` (good practice and the accounting rule), both in this folder.

---

## 1. Your question, answered

"Did you add multi currency in all the system, with an ROE system for the PKR total?"

**Not yet in all of it.** Foreign money works today in three places, each on its own:

1. **Quotations.** Riyal lines, one ROE per quotation (it starts at 77), and the rupee total worked out from it. The ROE is saved with the quotation (`admin_quotation_models.dart:523-541`, `quotation_adapter.dart:325-341`).
2. **Procurement desk.** Supplier quotes in SAR, USD or AED are turned into rupees with the desk's own rate table (`fx.dart:38-57`). The server falls back to SAR 74, USD 278 and AED 76 when no rate is set (`vendor-pull.js:74`).
3. **Finance vouchers typed by hand.** They can record "billed in SAR, at this rate" beside the rupee amount (`admin_finance.dart:1622-1662`, `finance_models.dart:288-319`).

Everywhere else, money is **rupees only, with no rate**:

- Booking CRM lines: cost and selling in rupees only (`booking_detail.dart:1154-1159`, `booking_crm.dart:359-365`).
- Invoices and receipts: rupee fields only (`cms_models.dart:661-750`). From a quotation, the ROE travels only as a sentence in the notes (`quotation_to_invoice.dart:248-250`).
- Bills posted by the procurement desk: rupees, with the riyal figure only in the description text (`admin_hotel_desk.dart:6178-6195`).
- The step that posts invoices and bills to the books has no currency at all (`admin_providers.dart:1160-1189, 1258-1271`).
- Ledgers, statements and reports add the rupee amount only (`finance_providers.dart:96-101`).
- The Sheets register: rupee columns only (`booking-mirror.js:42-58`).

Two more gaps:

- **Four riyal rates, with nothing linking them:** 77 for every new quotation; the desk's own table (the server uses 74 when that table has no rate); the website's display table (74.5 when it has none); and a rate typed by hand on each voucher (`admin_quotation_models.dart:541`, `vendor-pull.js:74`, `app_currency.dart:20-26`, `admin_finance.dart:1655-1662`). The rates actually saved in the two tables were not checked (section 12).
- **No exchange gain or loss anywhere.** There is no such account, and no code works one out (`finance_providers.dart:387-540`; a search finds nothing, see section 12).

This proposal closes these gaps. Three smaller places that also take money in rupees only are listed in section 11.

---

## 2. What it is for

- Quotations, booking lines, invoices, receipts, supplier bills, payments and journals can take **PKR, SAR, USD or AED**.
- Every foreign amount shows its **rate** and its **rupee value**: "SAR 1,800.00 × 76.50 = PKR 137,700".
- The **rupee total is always the main number.** The books stay in rupees.
- The rate behind every rupee is **kept for ever**. Months later, anyone can see how a price was made.
- When a riyal bill is paid at a different rate, the difference shows as **exchange gain or loss**. It is never hidden inside a hotel cost or a sale.

---

## 3. What changes, for whom

**Sales staff**

- A new quotation starts at today's agency ROE, not a fixed 77.
- A line can be in SAR, USD, AED or PKR. Each currency on the quotation has its own ROE.
- Quoting below the agency ROE needs your OK (decision 5).

**Operations staff (Booking CRM)**

- Each service line keeps its currency, its amounts in that currency, the ROE and the rupee value.
- No more converting in their heads.

**Accounts**

- Supplier bills in riyals keep three numbers: riyal amount, rate, rupees.
- A supplier payment records the bank's real rate. The system works out the exchange gain or loss and posts it to a new account.
- Supplier statements show riyals beside rupees, so they match the Saudi supplier's own statement.
- A month-end check of unpaid foreign bills and foreign invoices (decision 12).

**Customers**

- Nothing changes in what they pay: rupees.
- Their invoice shows the riyal amount and the rate on each riyal line, and one line with the rate. The total payable is in rupees only.
- A customer in Pakistan gets the same rupee receipt as today.

**You**

- One screen to set the rates.
- One page each month: the total exchange gain or loss, and the bookings where the rate we paid was worse than the rate we sold at.

---

## 4. One rate table: Settings › Currencies and rates

Pictures: `proto/rates-1440.png`, `proto/rates-390.png`.

**What it holds**

- One row each for SAR, USD and AED. Rupees are the base and are always 1.
- Two numbers on each row, each with one job:
  - **Market rate** (for costs): what one unit costs at our bank today. Used for supplier bills, cost estimates on bookings, invoices in a foreign currency and the month-end check.
  - **Agency ROE** (for prices): the market rate plus your cushion, rounded up to the next Rs 0.50 (decision 3). Used for quotations, booking lines and rupee invoices.
- An invoice in dirhams or dollars (decision 11) goes into the books at the **market rate** of its day, not the agency ROE. Its foreign amount is already the price. Booking it at the cushioned rate would make the sale look bigger, and the cushion would come back later as a false exchange loss.
- Why two numbers? If the cushioned rate is also used for costs, the cushion hides inside "cost". Then nobody sees the real currency result (decision 15).
- Each number shows since when, and who set it.

**History**

- Every change adds a new line: date and time, old rate, new rate, who, and a short reason.
- A saved rate is never edited or deleted.
- Today a save overwrites the old rate, and the log says only "settings/currencyRates updated" (`admin_hotel_desk.dart:2428-2439`, `admin_providers.dart:2082-2095`).

**Who may change it**

- Agency ROE: you, or one deputy you name (decision 1).
- Market rate: you, or the accounts manager.
- Everyone else can see the rates but cannot change them.
- Today only the Super Admin account can change any setting (`firestore.rules:980-983`).

**Safety rules**

- **A new rate never re-prices anything already saved.** It applies to new quotations and new bookings from the minute it is saved. The only figure that follows today's market rate is the cost estimate on a booking line that has no bill yet, and it is marked "estimate".
- **No hidden rates.** If a currency has no rate, the screen stops and asks. Today some parts quietly use a built-in number: 77 for new quotations, 74, 278 and 76 on the server (`admin_quotation_models.dart:540-541`, `vendor-pull.js:74`). The desk screen already refuses to guess (`fx.dart:54-57`).
- **Reminders.** A rate older than 7 days turns amber, and the bell reminds you (decision 2).

**The website's "≈" prices stay separate**

- Visitors can switch the website to see rough prices in other currencies. Those display rates are not money. Website bookings stay in rupees (`admin_settings.dart:170-173`).
- The code's own notes say the website table and the money table must never be mixed (`fx.dart:41-52`). So the website keeps its own small table. The new screen links to it, so both are updated on the same day.
- Its card in Settings is called "Currency Rates" today (`admin_settings.dart:160`). It is renamed "Website display rates", as in the picture, so nobody mixes up the two tables.

---

## 5. How each money screen works

### 5.1 Quotation

No picture: it works like today, with these changes.

- **Today:** lines in SAR or PKR only (`admin_quotation_builder.dart:3557, 3811`). One ROE, starting at 77 (`admin_quotation_builder.dart:406`), saved with the quotation (`admin_quotation_models.dart:525-527`).
- **Proposed:**
  - Lines in SAR, USD, AED or PKR. One ROE for each currency used, each starting at today's agency ROE.
  - Rupee total = each currency's subtotal × its ROE, plus the rupee lines. The discount rules do not change (`admin_quotation_models.dart:560-621`).
  - New transport and service lines no longer start as SAR by themselves. Staff pick the currency. Today a new line starts as SAR, so a rupee price typed without changing the currency is multiplied by the ROE (`admin_quotation_models.dart:425, 477`).
  - A dollar or dirham price taken from a price list keeps its own currency and rate. Today it is counted as riyals (`admin_quotation_builder.dart:3403-3411`, `document_wiring.dart:91, 133-141`).
  - "Duplicate" starts at today's ROE, not the old quotation's (`admin_quotation_list.dart:440`).
  - The PDF prints the rate as it is. Today the premium PDF prints 76.50 as 77 (`document_strings.dart:623-625`, `document_pdf_theme.dart:160-170`).
  - The PDF shows one subtotal for each currency, each with its rate. Today it has one riyal total and one "SAR … × ROE" line, which would be wrong once a quotation has dollar lines (`quotation_pdf_premium.dart:477-480, 507-510`).
  - Valid for 3 days, as today (`admin_quotation_models.dart:63-64`).
- **Quotations saved before the change** keep the total they were saved with. One that has a dollar or dirham line (counted as riyals today) shows a warning on that line when it is opened. It is re-priced only if someone edits it and types the rate for that currency.

### 5.2 Booking line (Booking CRM)

Pictures: `proto/booking-line-1440.png`, `proto/booking-line-390.png`.

- **Today:** "Cost (PKR)" and "Selling (PKR)" only. No currency, no rate (`booking_detail.dart:1154-1159`, `booking_crm.dart:359-365`).
- **Proposed:** each line keeps:
  - its currency;
  - what the customer pays, in that currency, × the **booking ROE** for that currency = rupees. The booking ROE is copied from the quotation (or is the agency ROE of the day, when there is no quotation) and locked when the customer confirms;
  - what we pay the supplier, in that currency. Until the bill is posted, its rupee value is an estimate at today's market rate. After that it uses the bill's own rate;
  - when the supplier is paid, the exchange gain or loss, shown for information.
- The margin shows where the profit comes from. Example in the picture: the Makkah hotel sells at SAR 1,800 and costs SAR 1,620.
  - From the price: SAR 180 × 76.50 = PKR 13,770.
  - From the rate: the SAR 1,620 we pay × (76.50 − 74.80) = PKR 2,754. This is the cushion. It stays inside the sale's margin and is never posted as an exchange gain.
  - Margin: PKR 16,524. After the exchange loss on payment: PKR 16,232.
- Booking totals stay in rupees: selling PKR 425,400, cost PKR 383,365, margin PKR 42,035.

### 5.3 Invoice

Pictures: `proto/invoice-1440.png`, `proto/invoice-390.png`.

- **Today:** rupee lines only (`cms_models.dart:661-680`). The PDF columns are in rupees (`invoice_pdf.dart:148`). The ROE is only a sentence in the notes, and only when the invoice came from a quotation (`quotation_to_invoice.dart:248-250`).
- **Proposed:**
  - A line can carry a foreign amount and its rate. Its rupee amount = amount × rate, rounded to whole rupees.
  - The total payable is in **rupees only**. There is no riyal total for customers.
  - One line under the lines: "1 SAR = PKR 76.50, fixed on 3 Dec 2026 when you confirmed. It will not change."
  - From a quotation, lines and rates are copied as numbers, not as a note. Rounding stays as today: any few rupees left over go to the largest line, so the invoice equals the quotation (`quotation_to_invoice.dart:21-28, 213-240`).
  - The books receive the same rupee sale as today.
- Example in the picture: riyal services SAR 3,600.00 × 76.50 = PKR 275,400, plus air tickets PKR 150,000. Total payable PKR 425,400.

### 5.4 Receipts (money in)

Pictures: `proto/payments-1440.png`, `proto/payments-390.png` (the first card).

- **A customer in Pakistan** pays rupees against a rupee invoice. That receipt stays exactly as today, with no exchange line.
- **Today** a receipt holds "Amount received (PKR)" only (`admin_invoices.dart:1190`).
- **Proposed**, only for an invoice in a foreign currency (decision 11), for example for an agent abroad:
  - the foreign amount received, the bank's rate, and the rupees the bank credited;
  - the invoice's own rate and rupee value. That rate is the market rate of the invoice day, not the agency ROE (section 4);
  - the difference, as exchange gain or loss.
- Example in the picture: invoice AED 8,800 recorded at 76.20, the market rate that day, = PKR 670,560. The bank credited PKR 671,968 (at 76.36). Exchange gain: PKR 1,408.

### 5.5 Supplier bills

- **Today:** a voucher typed by hand can record the riyal amount and the rate, but keeps whole riyals only (`admin_finance.dart:1841-1844`, `finance_models.dart:309`). The desk's bill keeps the riyal figure only in its description, sometimes without the rate (`admin_hotel_desk.dart:6178-6195`). The server also drops halalas from a supplier's figure before converting it (`vendor-pull.js:424-429`).
- **Proposed:**
  - Every foreign bill keeps the foreign amount (with halalas or cents), the rate and the rupees. The voucher already has these three fields (`finance_models.dart:288-319`). The database check already accepts halalas (`firestore.rules:873-882`). The voucher form, the voucher record and the server's reading of supplier quotes stop rounding to whole riyals.
  - The rate is the market rate of the bill's day. If the bill is paid the same day, accounts use the rate on the bank advice instead.
  - The desk fills the three fields itself when a supplier quote is approved, at that day's market rate. The rupee figure the server worked out when it read the quote is kept for comparison only. Today that earlier figure is the one that counts (`fx.dart:180-182, 200-204`).
  - The desk uses the one rate table. The server's hidden 74, 278 and 76 go (`vendor-pull.js:74`), but only after the new table has its first rates (section 10).
  - A supplier quote with an empty currency cell is no longer read as rupees (decision 8). Today it is (`vendor-pull.js:468`, `fx.dart:83-86`).

### 5.6 Supplier payments (money out)

Pictures: `proto/payments-1440.png`, `proto/payments-390.png` (the second card).

- Accounts type the foreign amount paid and the bank's rate from the bank advice, and attach the advice.
- The system compares it with the bill's own rate. The difference goes to a new account, **Exchange gain or loss**. Bank charges go to Bank Charges, which exists today (`finance_providers.dart:530-534`). Section 6 explains why a month end in between does not count anything twice.
- Example in the picture: bill SAR 1,620 recorded at 74.80 = PKR 121,176. Paid at 74.98 = PKR 121,468. Exchange loss: PKR 292. Bank charges: PKR 1,250. Total out of the bank: PKR 122,718.
- The supplier's balance is kept in riyals and in rupees. When the riyals reach zero, so do the rupees.
- An advance paid before the service keeps the rate of the day it was paid. It is not checked again at month end. When the bill for that service comes, the part already paid uses the advance's rate, so it makes no exchange gain or loss. Only the rest of the bill uses the bill day's rate.

### 5.7 Ledgers and statements

- **Today:** every balance adds the rupee amount only (`finance_providers.dart:96-101`). An account's currency is a label that is always PKR (`finance_models.dart:69, 101`, `admin_finance.dart:4111-4116`). The voucher export has "Amount PKR" only (`admin_finance.dart:836-853`). A journal line is in rupees only (`admin_journal.dart:464`).
- **Proposed:**
  - The books stay in rupees. Every balance still adds rupees.
  - A new account: **Exchange gain or loss**. The payments picture shows its December lines.
  - Supplier and agent statements get a column in their own currency beside PKR, when they deal in one.
  - The voucher list and its export add the currency, the foreign amount and the rate.
  - A journal line can carry a foreign amount and rate, when needed.
  - A riyal bank account or cash box, if you have one (decision 13), is kept in riyals, with its rupee value.

### 5.8 Reports

- Profit and loss: a new line, **Exchange gain or loss**.
- A monthly one-page currency report for you: the total exchange result, the rates used, and the bookings where the rate we paid was worse than the booking ROE.
- Booking reports stay in rupees, with two new columns: booking ROE and exchange result.

### 5.9 Register (Google Sheet)

- **Today:** Selling, Cost and Margin in PKR. No currency or rate column (`booking-mirror.js:42-58`).
- **Proposed:** the money columns stay in PKR. Four columns are added at the end: main currency, booking ROE, foreign selling, exchange result.
- The sheet fills its columns by name, so new columns do not move the old ones (`booking-mirror.js:285-287`). The column list is also kept in the Gateway sheet script and checked by a test, so all three change together (`booking-mirror.js:42-43`).

---

## 6. What is locked, and when

- **When a rate is saved:** it applies from that minute. The old rate stays in the history. Nobody can edit a saved rate.
- **When a quotation is saved:** its rate for each currency is kept with it, as today. It is valid for 3 days. After that, re-pricing uses the rate of the day.
- **When the customer confirms and pays the deposit:** the booking ROE and every customer price on the booking are locked. Only you can change them, with a reason. The change is recorded.
  - A service added later (for example one more night) is priced at the agency ROE of that day. The prices already confirmed do not move.
  - Today staff can change a booking's prices at any time (`booking_detail.dart:1153-1161`). This lock is new.
- **When the invoice is issued:** its lines, rates and rupee total are locked. Only you can change them, with a reason. The books then follow the corrected invoice, as they do today when an invoice is edited (`admin_providers.dart:1206-1249`).
  - Today any staff member can edit an issued invoice (`admin_invoices.dart:837-847`). This lock is new.
- **When a supplier bill is posted:** its foreign amount, rate and rupees are locked. A mistake is voided and posted again. Vouchers are never deleted, as today (`finance_models.dart:324-325`).
- **When a payment or receipt is posted:** the bank's rate and the exchange difference are locked the same way.
- **At month end** (decision 12): unpaid foreign bills and invoices, and any riyals or dollars you hold (decision 13), are valued again at that day's market rate. The difference is posted as exchange gain or loss. Advances are not valued again.
- **On the 1st of the next month**, that month-end entry is undone. So a later payment is always compared with the bill's own rate, and nothing is counted twice.

**The accounting rule behind this (IAS 21), in plain words**

1. A foreign bill or invoice goes into the books in rupees, at the rate of its day. The foreign amount and the rate are kept with it.
2. When it is paid, any rupee difference is an exchange gain or loss, in the month of payment. It never changes the hotel cost or the sale.
3. At month end, whatever is still unpaid in a foreign currency, and any foreign money held, is valued at that day's rate. Advances are not: they keep their own rate.
4. A rupee price is not foreign money. A customer in Pakistan who pays rupees never makes an exchange difference, whatever the riyal does.
5. Example, with a month end in between (`practice.md`, section 4):
   - 10 Dec: hotel bill SAR 10,000 at 74.60 = PKR 746,000.
   - 31 Dec: still unpaid, rate 75.00. Loss PKR 4,000 in December.
   - 1 Jan: the December entry is undone. Gain PKR 4,000.
   - 8 Jan: paid at 74.80 = PKR 748,000. Against the bill's rate: loss PKR 2,000.
   - December: loss PKR 4,000. January: gain PKR 2,000. In total: loss PKR 2,000, the true figure, counted once.

---

## 7. How rupee totals and exchange gains or losses are shown

- Every foreign amount appears in one order: amount, rate, rupees. "SAR 1,800.00 × 76.50 = PKR 137,700".
- In lists, the rupee figure is bold. The foreign amount and its rate sit under it, in smaller type.
- The **rupee total is always the main number.** A riyal subtotal appears only as detail: "Riyal services: SAR 3,600.00 × 76.50 = PKR 275,400".
- **Rounding:**
  - Rupees: whole rupees, as today.
  - Riyals, dollars and dirhams: 2 decimals (halalas and cents), so our figure matches the supplier's statement.
  - Rates: as the bank gives them.
  - Only the final rupee figure is rounded. The one-rupee check on foreign vouchers stays (`firestore.rules:873-882`).
- **Exchange gain:** green, with "+" and the word "gain". **Exchange loss:** red, with "−" and the word "loss". Never colour alone.
- **Where you see them:**
  - on the payment or receipt that made them;
  - on the booking line, for information;
  - on the supplier's statement;
  - in the new Exchange gain or loss account, and as its own line in the profit and loss;
  - in your monthly currency page.

---

## 8. What stays exactly as today

- Customers see and pay rupees.
- The books are kept in rupees. Every balance, statement and report adds rupees (`finance_models.dart:298-300`).
- A saved quotation keeps its own ROE. Nothing already saved is re-priced (`admin_quotation_models.dart:525-527`). Section 5.1 explains old quotations that have a dollar or dirham line.
- How documents are numbered: MF-INV for invoices, MF-RCP for receipts, MF-VCH for vouchers (`invoice_payment.dart:26-31`, `admin_finance.dart:1948`).
- The quotation's discount rules (`admin_quotation_models.dart:569-621`).
- An invoice made from a quotation equals the quotation, to the rupee (`quotation_to_invoice.dart:21-28`).
- The one-rupee check on foreign vouchers (`finance_models.dart:621-633`).
- Vouchers are voided, never deleted (`finance_models.dart:324-325`).
- The desk never treats an unknown currency as zero, and refuses to approve a quote it cannot convert (`fx.dart:187-213`, `admin_hotel_desk.dart:6020-6024`).
- The website's "≈" display and its own small rate table. Website bookings stay in rupees (`app_currency.dart:6-7, 55-60`).
- Service vouchers for hotels, transport and visas carry no money (`voucher-model.js:15-20`).
- Air tickets sold in Pakistan stay in rupees.

---

## 9. Decisions for you

1. **Who sets the agency ROE?**
   Recommended: you, or one deputy you name. Accounts update the market rate only.

2. **How often?**
   Recommended: every Monday, and the same day if the bank's rate moves more than Rs 0.50. A rate older than 7 days turns amber and the bell reminds you.

3. **How big a cushion above the market rate?**
   Recommended: Rs 1.50 per riyal (about 2%), rounded up to the next Rs 0.50. The same share for the dollar (Rs 5.50) and the dirham (Rs 1.50).
   - Example: market rate 74.92 + 1.50 = 76.42, so the agency ROE is 76.50.
   - Today new quotations start at 77 (`admin_quotation_models.dart:541`).

4. **Which market rate?**
   Recommended: our bank's daily selling rate sheet, always the same bank, for both jobs: the base of the agency ROE and the rate for the books. One source keeps it simple. The accountant should agree. For the books, `practice.md` (decision D5) preferred the State Bank's daily revaluation rate; that is the other good choice.

5. **May staff quote below the agency ROE?**
   Recommended: no, not without your OK in the console. Quoting above it is allowed.

6. **Which currencies?**
   Recommended: PKR, SAR, USD and AED. Add another (for example GBP or EUR) only when a supplier or a customer needs it.

7. **Which rate does the procurement desk use for the customer's price?**
   Recommended: the agency ROE, as quotations do, so riyals turn into rupees at the same rate on both routes. The supplier bill uses the market rate.
   - What this changes: today the desk uses one rate for both the bill and the customer's price; its margin is added to that one rupee cost (`admin_hotel_desk.dart:6026, 6044-6050, 6184-6187`). With the agency ROE, new desk prices carry the cushion as well as the margin: about 2% above a price worked out at the market rate. Prices already approved do not change.
   - If you want the desk's prices not to rise, choose the market rate here. The desk's margin then has to cover a rise in the riyal.

8. **A supplier quote with an empty currency cell?**
   Recommended: an empty cell is never read as rupees on its own. Each supplier gets a usual currency, set once on its record (a Makkah hotel: SAR; a Lahore transporter: PKR). An empty cell takes that currency. If none is set, the desk asks before pricing.
   - Today an empty cell means rupees (`vendor-pull.js:468`). A Saudi hotel that writes 1,500 and forgets "SAR" is priced at PKR 1,500.
   - The Services registry has one currency setting per kind of service, but it starts at PKR for every service and nothing reads it (`service-registry.js:35`, `vendor_pipeline_dialogs.dart:164, 292-306`). On its own it would not catch the Saudi hotel above. One setting for all hotels would also be wrong for a hotel in Dubai or Istanbul.
   - A supplier's record has no currency today (`vendor.dart:62-191`).

9. **If the riyal rises after the customer has confirmed, who pays?**
   Recommended: MavensFLY. The cushion covers normal moves, and we pay Saudi suppliers soon after the deposit. A written rate clause only for bookings made months ahead, such as Hajj or Ramadan groups.

10. **Show the riyal detail on the customer's invoice?**
    Recommended: yes. The riyal amount and rate on each riyal line, and one rate line. The total payable in rupees only.

11. **Who may be invoiced in a foreign currency?**
    Recommended: only an agent or customer abroad who pays by bank transfer from abroad. Everyone in Pakistan, agents included, gets a rupee invoice. Ask the accountant before the first one.

12. **Month-end check: every month, or only at year end?**
    Recommended: every month. It keeps each month's profit true.

13. **Do you keep riyals or dollars anywhere?** For example a Saudi bank account, a cash box, or money left in a Nusuk wallet.
    Recommended: tell us. If yes, that account is kept in its own currency, with its rupee value, checked at month end. If no, nothing is built for it.

14. **Old invoices made from a quotation have the rate in their notes. Copy it into the new rate field?**
    Recommended: no. Old records stay exactly as they are. Staff screens mark them "no rate recorded". Their printed documents stay as they are today.

15. **Two numbers for each currency, or just one ROE?**
    Recommended: two, as in section 4: the market rate for costs and the agency ROE for prices. With one number, supplier bills are recorded at the cushioned rate. Hotel costs then look higher than they are, and the cushion comes back later as a false exchange gain.

**One check, not a decision:** ask the accountant which accounting rulebook MavensFLY follows. The method above is the standard one (`practice.md`, section 4).

---

## 10. If you approve

1. **Nothing goes live until you have seen it.**
2. It is built in four steps. Each step is tested away from the live system, on a test copy with sample data. The live database is never used for testing.
   - Step 1: the rate table with its history. Quotations start from it. The desk reads it. Empty currency cells stop being read as rupees (decision 8). The hidden rates go, once you have typed the first rates.
   - Step 2: booking lines and invoices carry the currency and the ROE. Quotation to invoice copies the rate as a number.
   - Step 3: supplier bills and payments with the bank's rate, the new Exchange gain or loss account, supplier statements in riyals beside rupees, 2 decimals for foreign amounts, and receipts for foreign invoices.
   - Step 4: the month-end check, your monthly page, the new report columns and the register columns.
3. **Existing amounts are never rewritten.** Old quotations, bookings, invoices and vouchers keep their figures exactly. Where no rate was saved, staff screens say "no rate recorded". Old documents print as they do today.
   - Unpaid riyal bills posted before the change have no riyal figure. Before paying one, accounts add the riyal amount from the supplier's invoice, so the exchange line works. Its rupee figure does not change.
4. On day one, you type the first rates. The desk's old rate table is kept, read only, as history.
5. The new table and the locks in section 6 need new database rules: who may change which number. They are compared with the live rules first, and published only with your go-ahead.
6. In every step, all of today's tests still pass. New tests cover each rule: rounding, locking, gain and loss. The accountant checks one sample month.
7. You see each step, in pictures and on the test copy, before anything goes live.

---

## 11. Found while checking (not part of this proposal)

These affect rupee totals, not currency. Each can be fixed on its own.

- **Hotel quotes on the desk.** The supplier sheet says hotels are quoted per room per night (`mavensfly-gateway.gs:135`). The desk never multiplies by rooms or nights, and the code says so itself (`hotel_procurement.dart:380-386`).
- **One booking, different "Selling" figures.** The booking panel uses the invoice total with tax (`booking_providers.dart:152`). The reports use it without tax (`booking_reports.dart:668-671`). The register adds up the booking's own lines (`booking-mirror.js:254-261, 293`).
- **Payments typed on a quotation never reach the books.** There is no posting code in the quotation screens (search in section 12).

**Three more places where a foreign amount can slip in as rupees.** They are not in this proposal yet. Each can be added to step 2, or fixed on its own.

- **Package prices.** A package has a free "Currency" box (`admin_packages.dart:772-776`). The website still shows the number as rupees and the booking charges it as rupees (`package_card.dart:291`, `booking_screen.dart:100`). Typing USD there does not make it dollars.
- **Visa bulk import.** The template asks for "Amount (PKR)" (`finance_statement.dart:615-619`). "USD 160" in that column is read as PKR 160 and posted as a sale, because the letters are dropped (`finance_statement.dart:726, 740-745`, `format.dart:81`).
- **Bank reconciliation.** The bank's closing balance is read as rupees, and "SAR" typed in it is dropped (`admin_reconcile.dart:103-106`, `format.dart:81`). A riyal bank account (decision 13) would need its own reconciliation.

---

## 12. Code references (all read only)

Code: `/home/user/mf-portal`, commit d0ad7486, the live code. Nothing there was changed.

**Files (short name = full path)**

- `admin_quotation_models.dart` = `lib/features/admin/quotation/admin_quotation_models.dart`
- `admin_quotation_builder.dart` = `lib/features/admin/quotation/admin_quotation_builder.dart`
- `admin_quotation_list.dart` = `lib/features/admin/quotation/admin_quotation_list.dart`
- `quotation_adapter.dart` = `lib/features/admin/quotation/quotation_adapter.dart`
- `quotation_to_invoice.dart` = `lib/features/admin/quotation/quotation_to_invoice.dart`
- `document_wiring.dart` = `lib/features/admin/quotation/document/document_wiring.dart`
- `document_strings.dart` = `lib/features/admin/quotation/document/document_strings.dart`
- `document_pdf_theme.dart` = `lib/features/admin/quotation/document/document_pdf_theme.dart`
- `quotation_pdf_premium.dart` = `lib/features/admin/quotation/document/quotation_pdf_premium.dart`
- `fx.dart` = `lib/data/models/fx.dart`
- `vendor.dart` = `lib/data/models/vendor.dart`
- `invoice_payment.dart` = `lib/data/invoice_payment.dart`
- `format.dart` = `lib/core/utils/format.dart`
- `package_card.dart` = `lib/core/widgets/package_card.dart`
- `booking_screen.dart` = `lib/features/booking/booking_screen.dart`
- `admin_packages.dart` = `lib/features/admin/admin_packages.dart`
- `admin_reconcile.dart` = `lib/features/admin/admin_reconcile.dart`
- `finance_statement.dart` = `lib/features/admin/finance_statement.dart`
- `service-registry.js` = `functions/service-registry.js`
- `finance_models.dart` = `lib/data/models/finance_models.dart`
- `booking_crm.dart` = `lib/data/models/booking_crm.dart`
- `cms_models.dart` = `lib/data/models/cms_models.dart`
- `hotel_procurement.dart` = `lib/data/models/hotel_procurement.dart`
- `finance_providers.dart` = `lib/data/finance_providers.dart`
- `app_currency.dart` = `lib/core/currency/app_currency.dart`
- `invoice_pdf.dart` = `lib/core/utils/export/invoice_pdf.dart`
- `admin_finance.dart` = `lib/features/admin/admin_finance.dart`
- `admin_hotel_desk.dart` = `lib/features/admin/admin_hotel_desk.dart`
- `admin_providers.dart` = `lib/features/admin/admin_providers.dart` (only lines 1156-1276 and 2076-2114 were read)
- `admin_invoices.dart` = `lib/features/admin/admin_invoices.dart`
- `admin_settings.dart` = `lib/features/admin/admin_settings.dart`
- `admin_journal.dart` = `lib/features/admin/admin_journal.dart`
- `booking_detail.dart` = `lib/features/admin/booking_detail.dart`
- `booking_providers.dart` = `lib/features/admin/booking_providers.dart`
- `booking_reports.dart` = `lib/features/admin/booking_reports.dart`
- `vendor_pipeline_dialogs.dart` = `lib/features/admin/vendor_pipeline_dialogs.dart`
- `vendor-pull.js` = `functions/vendor-pull.js`
- `booking-mirror.js` = `functions/booking-mirror.js`
- `voucher-model.js` = `functions/voucher-model.js`
- `mavensfly-gateway.gs` = `tool/sheets/mavensfly-gateway.gs`
- `firestore.rules` = `firestore.rules`

**What each reference shows**

- Quotation: riyals are the working currency, rupee lines convert at the quotation's own ROE, rates and ROE freeze on save, default 77 — `admin_quotation_models.dart:523-541`. Totals and discount — `admin_quotation_models.dart:560-621`. Valid for 3 days — `admin_quotation_models.dart:63-64`. New transport and service lines default to SAR — `admin_quotation_models.dart:425, 477`.
- New quotation starts at 77 — `admin_quotation_builder.dart:406`. Line currency choice is SAR or PKR — `admin_quotation_builder.dart:3557, 3811`. A price-list pick keeps the list's currency — `admin_quotation_builder.dart:3403-3411`. Any currency that is not PKR is added up as riyals — `document_wiring.dart:91, 133-141`.
- Saved quotation stores its ROE and totals (rupees 0 decimals, riyals 2) — `quotation_adapter.dart:325-341`. Duplicate copies the old ROE — `admin_quotation_list.dart:440`. Premium PDF rate line in whole rupees — `document_strings.dart:623-625`, `document_pdf_theme.dart:160-170`.
- Quotation to invoice: line rounding with the leftover in the largest line — `quotation_to_invoice.dart:21-28, 213-240`; ROE written only in the notes — `quotation_to_invoice.dart:248-250`.
- Procurement rate table `settings/currencyRates`, no built-in rates on the desk — `fx.dart:38-57`; the two tables must not be crossed — `fx.dart:41-52`; empty currency means rupees — `fx.dart:83-86`; the one conversion, unknown never zero — `fx.dart:187-213`. Server fallback SAR 74, USD 278, AED 76 — `vendor-pull.js:74`; empty cell read as PKR — `vendor-pull.js:468`. Desk rate table save — `admin_hotel_desk.dart:2428-2439`. Approval refused when the cost is unknown — `admin_hotel_desk.dart:6020-6024`. Desk bill in rupees, riyal figure in the description only — `admin_hotel_desk.dart:6178-6195`. Services registry currency setting — `vendor_pipeline_dialogs.dart:292-306`.
- Hand voucher: "Billed in" PKR, SAR, USD, AED, amount and rate typed — `admin_finance.dart:1622-1662`; foreign amount kept whole — `admin_finance.dart:1841-1844`; export "Amount PKR" only — `admin_finance.dart:836-853`; account currency always PKR — `admin_finance.dart:4111-4116`, `finance_models.dart:69, 101`.
- Voucher model: currency, rate and foreign amount record what was converted; the rupee amount is the one number reports read — `finance_models.dart:288-319` (`298-300`); one-rupee agreement — `finance_models.dart:621-633`, `firestore.rules:873-882`; vouchers voided, never deleted — `finance_models.dart:324-325`.
- Posting step without currency — `admin_providers.dart:1160-1189`, writes no currency — `admin_providers.dart:1258-1271`. Settings save overwrites and logs one line — `admin_providers.dart:2082-2095`. Settings writable by the Super Admin only — `firestore.rules:980-983`.
- Balances add rupees only — `finance_providers.dart:96-101`. Chart of accounts with no exchange account — `finance_providers.dart:387-540`; Bank Charges exists — `finance_providers.dart:530-534`.
- Invoice and receipt rupee fields — `cms_models.dart:661-750`; invoice PDF columns — `invoice_pdf.dart:148`; "Amount received (PKR)" — `admin_invoices.dart:1190`.
- Booking lines in rupees, for margin only — `booking_crm.dart:359-365`; cost and selling boxes — `booking_detail.dart:1154-1159`. Booking panel selling = invoice total with tax — `booking_providers.dart:152`; reports = without tax — `booking_reports.dart:668-671`.
- Journal line "Amount (PKR)" — `admin_journal.dart:464`.
- Register columns, pinned by a test and kept in the Gateway script — `booking-mirror.js:42-58`; filled by name — `booking-mirror.js:285-287`; selling from the booking's own lines — `booking-mirror.js:254-261, 293`.
- Website: indicative display rates in `settings/currency` — `app_currency.dart:6-7`; fallbacks USD 280, SAR 74.5, GBP 356, AED 76.3 — `app_currency.dart:20-26`; display only — `app_currency.dart:55-60`; settings card wording — `admin_settings.dart:170-173`.
- Service vouchers carry no price — `voucher-model.js:15-20`.
- Hotels quoted per room per night — `mavensfly-gateway.gs:135`; the desk does not apply it — `hotel_procurement.dart:380-386`.
- Premium quotation PDF: one riyal total and one "SAR … × ROE" line — `quotation_pdf_premium.dart:477-480, 507-510`.
- Desk price = margin on the converted rupee cost, the same figure the bill posts — `admin_hotel_desk.dart:6026, 6044-6050, 6184-6187`. The server's earlier rupee figure wins over today's table — `fx.dart:180-182, 200-204`. The server rounds a supplier's figure to whole units — `vendor-pull.js:424-429`.
- Services registry starts every service at PKR — `service-registry.js:35`; its dialog defaults to PKR — `vendor_pipeline_dialogs.dart:164`. A supplier's record has no currency field — `vendor.dart:62-191`.
- Voucher foreign amount stored as a whole number — `finance_models.dart:309`; the database check accepts decimals — `firestore.rules:876-881`.
- Staff can edit an issued invoice — `admin_invoices.dart:837-847`; the books follow the edit — `admin_providers.dart:1206-1249`. Staff can edit a booking line's cost and selling — `booking_detail.dart:1153-1161`.
- Numbering: a receipt is its invoice number with INV swapped for RCP — `invoice_payment.dart:26-31`; a voucher typed in Vouchers is MF-VCH — `admin_finance.dart:1948`.
- Website rate card titled "Currency Rates" — `admin_settings.dart:160`.
- Package "Currency" box — `admin_packages.dart:772-776`; the website shows and charges rupees — `package_card.dart:291`, `booking_screen.dart:100`. Visa import template and posting — `finance_statement.dart:615-619, 726, 740-745`; letters dropped — `format.dart:81`. Reconciliation closing balance — `admin_reconcile.dart:103-106`.

**Searches run (read only)**

- `grep -rniE "exchange (gain|loss|difference)|fx ?(gain|loss)|revaluat" lib functions` → no results.
- `grep -rn "autoPost\|finTxns" lib/features/admin/quotation/` → no results.
- `grep -c currencyRates lib/features/admin/admin_finance.dart` → 0. The voucher screen reads no rate table.
- `grep -rn rateBasis lib`, outside `hotel_procurement.dart` → no results.

**Limits of this check**

- The rules quoted are those in the code's `firestore.rules` file. The live rules were not compared.
- The live database was not opened, so the rates actually stored are not confirmed. 74 and 74.5 are the built-in fallbacks.
- `server/app.js` and `server/index.js` were not opened, as instructed.
