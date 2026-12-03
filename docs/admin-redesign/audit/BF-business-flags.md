# Business-logic flags: questions for the owner (BF)

Phase 0 of the staff console redesign. Read-only: nothing here has been changed in the console.

## What this is

While auditing every screen of the staff console, the auditors marked 283 places where the console does something that **might be a mistake, or might be how you want the business to run**. The redesign rule is: if it could be a business rule, do not fix it silently, ask. Many places were marked by more than one auditor, so they are merged here into **144 questions** (BF-01 to BF-144). Later, the flow studies, each re-read against the code by a second reviewer, added **16 more** on 3 December (BF-145 to BF-160): 6 from FD (website catalogue and content), 9 from FE (campaign pages) and 1 from FB (procurement). So there are **160 questions** in all; FD also widened BF-123. Each one says what the console does today, why it looks odd, what goes wrong for staff or customers if it is a mistake, and the question to answer.

Order: money and numbering first (50), then permissions and data loss (30), then statuses (14), then everything else (50). The 16 questions added later from the flow studies (BF-145 to BF-160) follow in a part of their own, each naming its section; with them the sections hold 53, 31, 17 and 59.

**How to answer.** Reply with the number and your choice, for example "BF-01: keep the same number". Where you are not sure, say "discuss". Nothing in this list will be changed until you answer. Answers that need a server or database change are marked; those are outside the redesign (which changes the screens only) and would get their own approval.

Each flag lists, in a part marked **Technical**, the exact places in the code and the related problem numbers from the audit (for example G03-P1 is problem 1 of screen group G03; FA (sales), FB (procurement), FC (accounts and admin), FD (website catalogue and content) and FE (campaign pages) are the flow studies, whose own finding numbers read, for example, FD F2, FE-1 or FB step 1b).

## Answer sheet (all questions, short form)

### Money and numbering

- **BF-01** When an agent corrects a saved quotation and presses Save, should it keep its number?  
  Choices: (a) Yes: keep the same number and update the saved quotation / (b) No: a new number each time (as today), and the screen must say so before saving / (c) New number, but the old quotation is marked as replaced by the new one
- **BF-02** Should the quotation keep its own 'Payments' list?  
  Choices: (a) Keep it as a note only, clearly labelled 'not in the accounts' / (b) Replace it with a 'Record payment' button that goes through the invoice and receipt (no new posting route) / (c) Remove it from the quotation
- **BF-03** When the quotation type changes, what should happen to lines on steps that disappear?  
  Choices: (a) Keep them, but show them and warn 'these lines are still in the price' / (b) Leave them out of the price and the PDF (kept in case the type is changed back) / (c) Ask the agent to delete them before the type changes
- **BF-04** When an agent picks a visa rate for a child or infant line, which rate should fill in?  
  Choices: (a) The child or infant rate from the rate list / (b) The adult rate, as today (agent corrects by hand)
- **BF-05** Where should the quotation exchange rate come from?  
  Choices: (a) Fixed starting value 77, agents may change it (as today), but 0 is refused / (b) A rate the owner sets once in Settings, agents may change it per quotation / (c) A rate the owner sets once, agents may not change it
- **BF-06** Should the console refuse a discount larger than the total?  
  Choices: (a) Yes: refuse it with a message / (b) Warn but allow / (c) No change
- **BF-07** Is a fixed 3-day validity right for every quotation?  
  Choices: (a) Yes, always 3 days / (b) Default 3 days, agent may change it per quotation (needs a stored field: backend decision)
- **BF-08** Should pressing 'Issue voucher' again for the same quotation booking give a new voucher number?  
  Choices: (a) No: return the voucher already issued (same as the other two routes) / (b) Yes, as today, but ask 'Issue a replacement voucher?' first
- **BF-09** Is the small risk of two bookings or invoices clashing acceptable, or should a developer add a check that refuses a number already in use (format unchanged)?  
  Choices: (a) Add a 'number already used' check, keep the format / (b) Accept the risk as it is
- **BF-10** Who should be able to approve a supplier quote, given that approval also writes a bill into the accounts?  
  Choices: (a) Desk staff approve; the bill is queued for Accounts to post, and the message says so / (b) Only Accounts or the owner may approve / (c) Desk staff approve and the bill is posted for them (needs a server change)
- **BF-11** After a supplier has been approved, may the desk switch to another supplier?  
  Choices: (a) Yes, but only before Accounts has paid or approved the bill, and Accounts is told / (b) Yes, any time (as today) / (c) No: cancel and start a new request
- **BF-12** If the selling price could not be saved after an approval, should the screen say so?  
  Choices: (a) Yes: show a clear warning and a 'Try again' (no change to what is written) / (b) No change
- **BF-13** If no margin applies, should approval stop and ask for a selling price instead of selling at cost?  
  Choices: (a) Yes: ask for a selling price / (b) No: sell at cost as today, but show 'no margin applied' in the approval box
- **BF-14** Which department should ground-handling bills (and any unknown service) be booked to?  
  Choices: (a) Hotels, as today / (b) Umrah / (c) A separate 'Other' line the owner names
- **BF-15** If auto-send is switched on, should an automatic approval also record the supplier bill like a manual one?  
  Choices: (a) Yes (needs a server change) / (b) No: Accounts records it by hand, and the desk shows 'bill not posted' on those requests / (c) Keep auto-send off and hide the switch
- **BF-16** When a request is cancelled after a supplier was approved, what should the console do?  
  Choices: (a) Offer to message the supplier and to reverse the bill, both confirmed by staff / (b) Only warn, as today
- **BF-17** Should 'Payment received' be possible only after 'Need booking', and each only once per approved quote?  
  Choices: (a) Yes: enforce the order and once only (screen only, no server change) / (b) Order not enforced, but a second press asks 'already sent at <time>, send again?' / (c) No change
- **BF-18** When staff type an amount with paisa or with commas, what should happen?  
  Choices: (a) Accept commas, round paisa to whole rupees, refuse words (same rule on every money box) / (b) Refuse anything that is not a plain whole number, with a message / (c) No change
- **BF-19** May the redesign make this form wait for the stored values before it can be saved, and ask before deleting a currency rate?  
  Choices: (a) Yes (no change to the maths) / (b) No
- **BF-20** Do you ever need a supplier deal of exactly 0% margin?  
  Choices: (a) Yes: 0% must be possible (needs a different stored value: developer decision) / (b) No: 0 means 'no deal' (as today), but the screen should say so
- **BF-21** Which one screen should own each service's margin?  
  Choices: (a) The Margins & currency form only (the registry box becomes read-only) / (b) The vendor pipeline 'Margin %' only / (c) Keep both, but each shows which value is actually used
- **BF-22** May the redesign add a 'Not yet in the books' list and a 'Post to ledger' button for Accounts that runs the existing posting (no new calculation)?  
  Choices: (a) Yes / (b) No: Accounts keeps re-saving invoices by hand
- **BF-23** Should every sale go through an invoice, with the other sale routes kept only for corrections by Accounts?  
  Choices: (a) Yes: one route per job (invoice for sales, receipt on the invoice), others limited to Accounts with a warning / (b) Keep all routes, but untick 'Also post the Sale voucher' by default and warn when the same customer and amount were already posted / (c) No change
- **BF-24** May the redesign add 'Record payment' (amount, method, account) on an invoice, using the existing receipt posting?  
  Choices: (a) Yes / (b) No: part payments stay as edits of 'Paid amount (advance)'
- **BF-25** If an edit leaves money owed on a paid invoice, should its status change back to 'part paid'?  
  Choices: (a) Yes / (b) No: keep 'paid' but show the balance in red / (c) No change
- **BF-26** When a receipt is deleted, should its invoice go back to 'unpaid' (or 'part paid')?  
  Choices: (a) Yes / (b) No: only warn in the confirmation
- **BF-27** When an invoice is cancelled, should Accounts be able to enter how much is refunded (with the rest kept as a penalty)?  
  Choices: (a) Yes / (b) No: always a full refund
- **BF-28** Keep this rule as it is?  
  Choices: (a) Yes, keep / (b) No: discuss with Accounts
- **BF-29** Which profit figure is the official one?  
  Choices: (a) The ledger (P&L); the others are labelled 'estimate' / (b) Keep all, each labelled with where it comes from / (c) Merge into one profit view (bigger change, later phase)
- **BF-30** For a cancelled service leg, should its cost still count?  
  Choices: (a) Yes (it is the penalty), and the leg is shown as cancelled; calendar hides its events / (b) No: leave it out of cost and the calendar
- **BF-31** When an invoice is raised from a booking, should the booking remember the invoice number (no posting from the booking)?  
  Choices: (a) Yes (a stored field on the booking record) / (b) No; and rename the tile to 'No invoice yet'
- **BF-32** Should staff be able to correct a booking's refund amount before it is marked paid?  
  Choices: (a) Yes / (b) No change
- **BF-33** Keep 'no zero-price bookings'?  
  Choices: (a) Yes, keep / (b) Allow zero with a 'complimentary' tick
- **BF-34** Keep both rules as they are?  
  Choices: (a) Yes, keep (the tiles get a short note saying what they count) / (b) No: include disabled customers who still owe money
- **BF-35** Should an entry need a second person's approval even when its author can approve?  
  Choices: (a) Yes: nobody approves their own entry / (b) No: keep self-approval (as today), but record who posted every journal
- **BF-36** Should opening balances and account types be locked once the books are live (owner can unlock)?  
  Choices: (a) Yes / (b) No: keep open, but record the old and new value
- **BF-37** Should money records be voided (kept, struck through) instead of deleted?  
  Choices: (a) Yes / (b) No: keep delete, but log what was deleted and by whom
- **BF-38** Keep vouchers permanent (void and re-enter)?  
  Choices: (a) Yes; remove 'Edit entries' from the permission list / (b) No: allow edit before approval
- **BF-39** Should reports allow future dates so forward-dated vouchers can be seen?  
  Choices: (a) Yes / (b) No change
- **BF-40** Keep expenses as paid-only?  
  Choices: (a) Yes / (b) No: allow an unpaid expense owed to a vendor
- **BF-41** Should the Bank Book use a 'this is a bank account' tick instead of the words in the account's name or group?  
  Choices: (a) Yes / (b) No: keep the naming rule and tell Accounts
- **BF-42** Keep reconciliation to approved entries only?  
  Choices: (a) Yes / (b) No: show pending entries greyed with 'approve first'
- **BF-43** Should custom charges be applied to invoices?  
  Choices: (a) Yes: wire them in (a pricing change, separate approval) / (b) No: remove the list from the screen
- **BF-44** Which screen should keep the tax and discount setting?  
  Choices: (a) Tax & Charges only / (b) Website Content only
- **BF-45** Should statements open showing all departments?  
  Choices: (a) Yes: all departments by default, 'Visas only' still one tap away / (b) No: keep 'Visas only' as the default
- **BF-46** Should all of a package's cost lines be used on import?  
  Choices: (a) Yes (pricing change, separate approval) / (b) No: one line per package is the rule
- **BF-47** Are all package prices in PKR?  
  Choices: (a) Yes: remove the 'Currency' box / (b) No: show the package's own currency in the list
- **BF-48** Should the card say plainly that these bank details print on customer quotations?  
  Choices: (a) Yes (wording only) / (b) No
- **BF-49** When a quotation is duplicated, should the rates be refreshed from today's rate list?  
  Choices: (a) No: keep the old rates (as today) but show 'rates copied from <date>' / (b) Yes: refresh rates (pricing change, separate approval)
- **BF-50** May the redesign use one rounding for display and search (no change to stored totals)?  
  Choices: (a) Yes / (b) No

### Permissions and data loss

- **BF-51** How should a new staff member confirm their email before first use?  
  Choices: (a) The console sends a confirmation link at sign-up and shows a 'Confirm your email' step / (b) They use 'Forgot password?' (admin tells them), and the console explains this / (c) Add Google sign-in (bigger change, outside the UI layer)
- **BF-52** When the email already has a login, should the 'User created' box say 'This person already has a password; send them a reset link' instead of showing a new password?  
  Choices: (a) Yes / (b) No change
- **BF-53** Should these department-only sections stay department-only?  
  Choices: (a) Yes; the permission editor should show which sections a tick cannot open / (b) No: move them to permission ticks (needs database rule changes, outside the UI layer)
- **BF-54** Should the console hide (or grey out with the reason) any action the person's rights will be refused for?  
  Choices: (a) Yes, for all of these / (b) Yes, except the ones you name in your note / (c) No change
- **BF-55** For the permission screens, which do you want?  
  Choices: (a) Show only the ticks that really work, and list the rest as 'not enforced yet' / (b) Make every tick work (screen checks now; server checks are a separate backend job) / (c) Leave as is
- **BF-56** Should a new Accounts member start with limited finance rights until the owner sets them?  
  Choices: (a) Yes: start as 'Posting User' (or another preset the owner names) / (b) No: keep full rights by default
- **BF-57** Should ordinary staff see only their own department's money figures and not colleagues' performance?  
  Choices: (a) Yes: own department only, performance for managers and owner / (b) Department totals yes, colleagues' performance no / (c) No change
- **BF-58** Should staff be able to open other agents' quotations from the bookings tab?  
  Choices: (a) Yes: operations need it (as today) / (b) View the booking only; opening the priced quotation needs a manager / (c) No
- **BF-59** Should both screens use the same rule (Accounts, owner, or the costing permission)?  
  Choices: (a) Yes / (b) No change
- **BF-60** Is that intended?  
  Choices: (a) Yes / (b) No: System Admin sees only their department
- **BF-61** Should entries with no department be shown to everyone?  
  Choices: (a) Yes (company-wide) / (b) No: only to the owner
- **BF-62** Keep the owner accounts fixed in code?  
  Choices: (a) Yes / (b) No (needs rules and server change)
- **BF-63** Should the new password be required to differ from the temporary one?  
  Choices: (a) Yes / (b) Yes, and require a number or symbol / (c) No change
- **BF-64** Should a new package start hidden unless its creator has 'publish'?  
  Choices: (a) Yes / (b) No change
- **BF-65** Should 'Test connection' go through the server like the vendor form's test?  
  Choices: (a) Yes / (b) No
- **BF-66** Keep 'Mark verified' as a manual tick?  
  Choices: (a) Yes / (b) No: remove the badge
- **BF-67** Keep all four as they are?  
  Choices: (a) Yes / (b) No: discuss
- **BF-68** Should the autosave be tied to the staff login (email) instead of the display name, and also cover edits of saved quotations?  
  Choices: (a) Login only / (b) Login, and cover edits too / (c) No change
- **BF-69** For remarks, document title and B2B agent details:  
  Choices: (a) Mark them on screen as 'PDF only, not saved' (no contract change) / (b) Store them with the quotation (backend contract change, separate approval)
- **BF-70** Is it acceptable that the last person to save a booking wins?  
  Choices: (a) No: warn 'changed by <name> since you opened it' (developer to design) / (b) Yes, accepted
- **BF-71** When a request or category is deleted, should its dependent records go too?  
  Choices: (a) Yes, delete them (after a confirmation that lists them) / (b) Keep the costing record only; delete the rest / (c) No change
- **BF-72** Should deleting a supplier also remove it from the old list?  
  Choices: (a) Yes / (b) No
- **BF-73** For a visa with no built-in version, should the button say 'Delete visa' instead?  
  Choices: (a) Yes / (b) No
- **BF-74** Should the seed skip group tickets after first setup?  
  Choices: (a) Yes / (b) No
- **BF-75** Should the seed refuse to run when the campaign already exists?  
  Choices: (a) Yes / (b) Ask first and say what will be reset / (c) No change
- **BF-76** May the redesign make 'Reset all' clear every stored override (same stored shape)?  
  Choices: (a) Yes / (b) No
- **BF-77** May the redesign mark suppliers at the moment of rotation and guard the master sheet address like the token (no server change)?  
  Choices: (a) Yes / (b) No
- **BF-78** Should the original author be kept, with 'last edited by' recorded separately?  
  Choices: (a) Yes / (b) No
- **BF-79** Should every total that counts a partial window say so on screen ('of the newest 300')?  
  Choices: (a) Yes, and add a 'Load all' for reports / (b) Yes, wording only / (c) No change
- **BF-80** Should the list show 'N records could not be shown' with a way to see them?  
  Choices: (a) Yes / (b) No

### Statuses

- **BF-81** When someone corrects another agent's quotation, whose name and which status should it keep?  
  Choices: (a) Keep the original agent and the current status / (b) Move to whoever saved it, keep the status / (c) As today (saver's name, Draft)
- **BF-82** Should 'Paid Closed' create a booking like the other confirmed statuses, and should the console stop backwards moves (for example Cancelled to Confirmed)?  
  Choices: (a) Yes to both (server change for the first) / (b) Only stop backwards moves (screen only) / (c) Only explain on screen which statuses create a booking / (d) No change
- **BF-83** Should the desk be allowed to move a request backwards, or to Confirmed without payment?  
  Choices: (a) Yes, as today / (b) Allowed, but ask first and say what the customer will see / (c) No: only forward, in order
- **BF-84** Should staff be able to move a booking through its stages?  
  Choices: (a) Yes (and alerts will follow the stage) / (b) Only 'Completed' by hand / (c) No: keep stages as they are
- **BF-85** Should a cancelled booking become read-only apart from 'Mark refund paid'?  
  Choices: (a) Yes / (b) Read-only except refunds, notes and documents / (c) No change
- **BF-86** Should every save from 'Convert to booking' mark the lead Won?  
  Choices: (a) Yes / (b) No change
- **BF-87** Keep cancelled vouchers (and change the sentence on screen)?  
  Choices: (a) Yes / (b) No: refuse vouchers for cancelled bookings (server change)
- **BF-88** May the redesign split 'Completed' and 'Cancelled' into two filters and give each working status its own colour (no change to stored statuses)?  
  Choices: (a) Yes / (b) No
- **BF-89** Keep the counts, and make the tap show the same rows the card counts?  
  Choices: (a) Yes / (b) Keep exactly as today
- **BF-90** Keep the rule and explain it next to the status box?  
  Choices: (a) Yes / (b) No
- **BF-91** Should a live campaign get 'Publish changes' without pausing?  
  Choices: (a) Yes / (b) No: pause first, as today
- **BF-92** Keep 'switched off = no messages'?  
  Choices: (a) Yes, and fix the delete advice and the two coverage counts to agree / (b) No: switched off should fall back to plain text
- **BF-93** Should the desk honour a disabled service and its display name?  
  Choices: (a) Yes / (b) No: correct the sentences
- **BF-94** Should 'not set up' be shown separately from 'failed'?  
  Choices: (a) Yes (amber, with 'set up' link) / (b) No: red for anything that reached nobody

### Everything else

- **BF-95** Which PDFs must ask 'Urdu or English?' before they are made?  
  Choices: (a) Only customer quotations, through the builder's 'Document language' picker (as today) / (b) Every customer-facing PDF (quotation, desk quotation, voucher) / (c) Every PDF in the console, as print_language.dart says
- **BF-96** Should a quotation remember its language when reopened?  
  Choices: (a) Yes (needs the language stored with the quotation: backend decision) / (b) No, but warn 'language reset to English' on reopen
- **BF-97** Keep the desk's quotation PDF as a separate design?  
  Choices: (a) Yes, keep both designs as they are / (b) No: discuss a later change (outside this redesign)
- **BF-98** Is 'Remarks' meant for the customer or for the desk?  
  Choices: (a) For the customer (label it 'Printed on the Simple PDF') / (b) For the desk only (label it 'internal'; the Simple PDF design question goes to a later decision)
- **BF-99** When a saved quotation has unsaved changes, should printing be blocked until it is saved (or carry a 'NOT SAVED' mark)?  
  Choices: (a) Block until saved / (b) Allow, with a warning on screen (PDF design unchanged) / (c) No change
- **BF-100** Is a printable quotation voucher needed before the redesign ships?  
  Choices: (a) Yes (server work, separate approval) / (b) No: later
- **BF-101** Should a 10-digit number starting with 3 also get 92 in front?  
  Choices: (a) Yes / (b) No change
- **BF-102** Keep messages price-free?  
  Choices: (a) Yes / (b) No: add the total to quotation messages only
- **BF-103** Keep rate editing in the Google Sheets workbook?  
  Choices: (a) Yes / (b) No: plan a console editor later
- **BF-104** May the redesign show a blank date ('date not recorded') where it is missing?  
  Choices: (a) Yes / (b) No
- **BF-105** Where should records with no department go?  
  Choices: (a) Sales / (b) Refuse in the import preview and ask / (c) Umrah, as today
- **BF-106** Should follow-up reminders be sent by the server on a schedule instead?  
  Choices: (a) Yes (server work, separate approval) / (b) No: keep as is; the redesign keeps the behaviour
- **BF-107** Accept as is?  
  Choices: (a) Yes / (b) No: server work later
- **BF-108** Keep all four?  
  Choices: (a) Yes / (b) No: discuss the four-minute delay
- **BF-109** Should staff also be able to switch Email off for themselves?  
  Choices: (a) Yes / (b) No (as today)
- **BF-110** What should 'Follow-ups due' count?  
  Choices: (a) Overdue only / (b) Overdue and due today / (c) Overdue and next 24 hours (as today), labelled so
- **BF-111** Keep these definitions and add a one-line explanation under each tile?  
  Choices: (a) Yes / (b) No: discuss
- **BF-112** Keep these rules, explained on screen?  
  Choices: (a) Yes / (b) No: discuss
- **BF-113** Should Hajj have its own name and report?  
  Choices: (a) Yes / (b) No
- **BF-114** May the redesign fix these report selections to match their descriptions (no change to money figures)?  
  Choices: (a) Yes / (b) No: change only the descriptions
- **BF-115** Should deadlines be stored in the time zone they were quoted in (Makkah, Pakistan, UTC)?  
  Choices: (a) Yes (developer to design) / (b) No: keep Pakistan time and say so on screen
- **BF-116** May the redesign make service dropdowns start empty (staff must choose) so the voucher prints only what was chosen?  
  Choices: (a) Yes / (b) No
- **BF-117** Keep the 600 KB limit (and tell staff how to shrink a photo)?  
  Choices: (a) Yes / (b) No: larger files need a storage change (separate approval)
- **BF-118** Remove HR from the lead detail list too?  
  Choices: (a) Yes / (b) No
- **BF-119** Should the console refuse to create a campaign sheet for a service with no tab, and use the cleaned address for its name?  
  Choices: (a) Yes / (b) No
- **BF-120** Keep?  
  Choices: (a) Yes / (b) No: check every field
- **BF-121** Should unclear rows be shown as errors in the import preview instead?  
  Choices: (a) Yes / (b) No
- **BF-122** Does the public website still show this hotel directory?  
  Choices: (a) Yes: keep, start new hotels hidden / (b) No: remove the tab (later) / (c) Not sure: developer to check
- **BF-123** Should prices and words changed in the console appear on mavensflytravel.com?  
  Choices: (a) Yes, add a Publish step (server work, separate approval) / (b) No, the static site stays hand-edited and the console's catalogue screens are labelled 'internal only' / (c) Retire the catalogue screens
- **BF-124** Keep two tables, each labelled with what it is for?  
  Choices: (a) Yes / (b) No: merge (developer decision)
- **BF-125** Show push as 'not available yet' until the app is live?  
  Choices: (a) Yes / (b) No
- **BF-126** Offer a fixed list of allowed models?  
  Choices: (a) Yes / (b) No
- **BF-127** Keep the browser safety net?  
  Choices: (a) Yes / (b) No: server only
- **BF-128** May the redesign say 'the register will be switched on' before connecting, and report a slow write as still running?  
  Choices: (a) Yes / (b) No
- **BF-129** Should this icon ask 'Send to suppliers now?' first?  
  Choices: (a) Yes / (b) No
- **BF-130** Keep (it is also on the keep list)?  
  Choices: (a) Yes
- **BF-131** Should customer PDF and WhatsApp be limited to approved (or at least not rejected) quotes?  
  Choices: (a) Approved only / (b) Hide on rejected and 'NOT available' only / (c) No change
- **BF-132** Should the quote show 'message sent / failed' once the server has tried?  
  Choices: (a) Yes / (b) No
- **BF-133** What should a supplier with no service ticked receive?  
  Choices: (a) Nothing (as the server does today); fix the words / (b) Every request (server change)
- **BF-134** Should a higher priority number mean 'asked first'?  
  Choices: (a) Yes (server change) / (b) No: lower number first; fix the form's words
- **BF-135** Keep (also on the keep list)?  
  Choices: (a) Yes
- **BF-136** Should a phone number (or email) be required on a desk request?  
  Choices: (a) Yes / (b) No (as today)
- **BF-137** Keep?  
  Choices: (a) Yes
- **BF-138** Keep, but let the CEO number be changed without re-entering the keys?  
  Choices: (a) Yes / (b) Keep exactly as today
- **BF-139** May the redesign refuse out-of-range hours and correct the '15 minutes' text?  
  Choices: (a) Yes / (b) No
- **BF-140** Which should win when testing: the template's own service or the picker?  
  Choices: (a) The template's own service / (b) The picker (as today)
- **BF-141** May the message say 'Saved, but the activity log could not be written' in that case?  
  Choices: (a) Yes / (b) No
- **BF-142** Should the counts be protected from re-syncs and form saves?  
  Choices: (a) Yes / (b) No
- **BF-143** May the redesign tidy these without asking again?  
  Choices: (a) Yes
- **BF-144** Keep brackets on accounts screens, and add 'credit' / 'owed' words for sales staff?  
  Choices: (a) Yes / (b) Brackets only, as today

### Added later from the flow studies

- **BF-145** Should "Office address" in Contact & Footer drive the footer, or be removed? _(Everything else)_  
  Choices: (a) Drive the footer and every page that shows the address (the live website would have to read it: see BF-123) / (b) Remove the box / (c) Keep it, labelled 'not shown on the website'
- **BF-146** Is a visa tier with no price ("TBC") allowed, and how should the website show it? _(Money and numbering)_  
  Choices: (a) Allowed: the website shows 'Price on request' and the tier does not count towards the 'from' price / (b) Not allowed: Save refuses a tier without a number and says why
- **BF-147** Should the homepage "from" price ignore packages and tiers at PKR 0? _(Money and numbering)_  
  Choices: (a) Yes: skip zero prices, and the 'Save at PKR 0' message says so / (b) No: keep it, but the 'Save at PKR 0' message warns that the homepage will say 'from PKR 0'
- **BF-148** Should "Hide" on a visa or news post also close its page, and should a renamed post keep its old address working? _(Statuses)_  
  Choices: (a) Hide closes the page (and a hidden visa leaves the 'from' price); a renamed post keeps its old address working / (b) Hide closes the page (and a hidden visa leaves the 'from' price); a renamed post may change its address, as today / (c) Keep pages open, and label the switch 'Hide from lists only'; a renamed post keeps its old address working / (d) Keep pages open, and label the switch 'Hide from lists only'; a renamed post may change its address, as today
- **BF-149** Should the first real review or FAQ replace all the samples at once, or should the samples be switched off by hand? _(Everything else)_  
  Choices: (a) Replace all at once (as today), and the console says which set the website is showing / (b) The samples stay until someone switches them off by hand
- **BF-150** May a group ticket or an imported package be published at PKR 0 (or below)? _(Money and numbering)_  
  Choices: (a) PKR 0 only after the 'Save with no price?' question packages already ask; below zero refused / (b) Never: Save and import refuse PKR 0 and below with a message / (c) No change
- **BF-151** Should every campaign field wait for Publish, or only some? _(Statuses)_  
  Choices: (a) Every field waits for Publish, with a 'Publish changes' button on live campaigns (data-shape change: separate approval) / (b) Only some wait (you name which); the editor marks the others 'goes live at Save' / (c) No change, but the Save message says which fields are already live
- **BF-152** Should 'Pause' always take the page off, even when booking opens later? Should an unpublished draft ever be visible by link? _(Statuses)_  
  Choices: (a) Pause, Archive and draft always hide the page (a published page waiting for its window still shows 'opens soon') / (b) Pause and Archive always hide the page; a draft may be opened by link for review, marked 'DRAFT' / (c) Keep today's rule, but the card says 'Still visible: booking opens <date>'
- **BF-153** What is a campaign's name in reports: the internal name, the page headline, or the address? _(Everything else)_  
  Choices: (a) The internal name, with leads grouped by the address behind it / (b) The page headline (as today) / (c) The address (/promo/<address>)
- **BF-154** Which "leads" and which "conversion" should the business use for advert decisions; show both, labelled? _(Everything else)_  
  Choices: (a) Show both, labelled: 'enquiries per page visit' (page) and 'enquiries that became sales' (CRM) / (b) Use the CRM figures only; the card links to them / (c) Use the page counters only
- **BF-155** Should air-ticket campaigns be able to change their form questions, or should the editor say the air-ticket form is fixed? _(Everything else)_  
  Choices: (a) They can change them like other campaigns (the flight form would have to read them: separate approval) / (b) The editor says the air-ticket form is fixed and does not offer to edit it
- **BF-156** With 'Notify the team' off, should anyone be told of a campaign lead? _(Everything else)_  
  Choices: (a) Yes: the campaign's department is always told; the switch only stops the named people's alerts (server change: separate approval) / (b) No: off means nobody, and the switch says so
- **BF-157** Should a new campaign start blank, or from a chosen template? _(Everything else)_  
  Choices: (a) From a campaign the staff member chooses, or blank / (b) Always blank / (c) No change (always the Saudi example)
- **BF-158** When a campaign enquiry is held on the Procurement Desk, should the campaign's people still be told at once? _(Everything else)_  
  Choices: (a) Yes: tell them on arrival, whatever happens with suppliers (server change: separate approval) / (b) No: they are told only when the desk releases it (as today)
- **BF-159** Should 'Duplicate' copy the original's own questions, or should every copy start from the standard questions? _(Permissions and data loss)_  
  Choices: (a) Copy the original's questions, and refuse or warn when the routing cannot be read / (b) Start from the standard questions, and the message says so
- **BF-160** Should enquiries and bookings from the forms on mavensflytravel.com appear on the Procurement Desk, like requests typed in the console? _(Everything else)_  
  Choices: (a) Yes: they become desk requests (server change: separate approval) / (b) No: they are worked from Leads & CRM only, and the server stops sending them to suppliers (server change: separate approval) / (c) No change for now; the desk says plainly that requests from the website's forms are not listed there

---

## Money and numbering

### BF-01. Correcting a saved quotation and pressing Save gives it a second number

**What the console does today.** An agent opens a saved quotation with 'Open / Edit', changes something and presses 'Save quotation' (or Ctrl+S). The builder sends no quotation number on that save: the number is passed only on the retry path (`retryQuotationNo: retryNo`, admin_quotation_builder.dart:641) and the save body has no number field (quotation_adapter.dart:236). The server issues a new MFLY number whenever none is sent (functions/quotation-native.js:1084). So every correction, and every payment added after the first save, produces a new quotation number.

**Why it may be a mistake, or may be intended.** It may be intended: in the old Google Sheets system each save may have been a new frozen version. But the screen's own warnings speak of 'replacing' and 'saving over' the saved quotation, and the server has an update path this screen never reaches.

**If it is a mistake, what goes wrong.** The customer can hold two quotations with different numbers and different prices for one trip. The list and the KPI strip count the trip twice. A booking or voucher can be raised against the old number while the agent works on the new one.

**Question for you.** When an agent corrects a saved quotation and presses Save, should it keep its number?

- (a) Yes: keep the same number and update the saved quotation
- (b) No: a new number each time (as today), and the screen must say so before saving
- (c) New number, but the old quotation is marked as replaced by the new one

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/admin_quotation_builder.dart:641`; `functions/quotation-native.js:1084`; `docs/admin-redesign/audit/FA-flow-sales.md:268`
- Related: G03, G03-P1, FA F1
- Merged from: G03 `lib/features/admin/quotation/admin_quotation_builder.dart:641`

</details>

### BF-02. Payments typed into a quotation never reach invoices, receipts or the books

**What the console does today.** On the builder's 'Payments & review' step an agent records a payment (date, one of 'Bank transfer' / 'Cash at office' / 'Other', reference, PKR amount); it is saved inside the quotation (admin_quotation_builder.dart:2443), can be removed with one click, and 'Remaining Balance (PKR)' can go below zero. Nothing copies it to Invoices & Receipts or to the ledger; only Invoices & Receipts posts money to the books (booking_detail.dart:264-267, see FA 'Ledger money rule'). Storing a payment added later needs a re-save, which issues a new number (BF-01).

**Why it may be a mistake, or may be intended.** It mirrors the old Sheets form, where the quotation carried its own payment list. It may be meant as a sales-side note only. But it is a second place to record money, beside receipts and vouchers, and the agent is not told it is not in the accounts.

**If it is a mistake, what goes wrong.** An agent records PKR 100,000 received on the quotation and believes the customer is marked as paid; Accounts never sees it, the customer's statement shows the full amount owed, and the customer may be chased for money already paid (or the money may never be banked against the right sale).

**Question for you.** Should the quotation keep its own 'Payments' list?

- (a) Keep it as a note only, clearly labelled 'not in the accounts'
- (b) Replace it with a 'Record payment' button that goes through the invoice and receipt (no new posting route)
- (c) Remove it from the quotation

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/admin_quotation_builder.dart:2443`; `lib/features/admin/booking_detail.dart:264`
- Related: G03, FA F4
- Merged from: G03 `lib/features/admin/quotation/admin_quotation_builder.dart:2443`

</details>

### BF-03. Lines on steps hidden by a type change still count in the price and print

**What the console does today.** Totals, the saved quotation and the PDFs use all four line lists whatever the current quotation type; the type only decides which builder steps are visible (admin_quotation_builder.dart:569, steps at 1315-1330). An agent who starts an 'Umrah Full Package', adds hotels, then switches the type to 'Visa only' still has the hotel lines in the total and on the PDF, but can no longer see the step that holds them.

**Why it may be a mistake, or may be intended.** It may be deliberate so that nothing an agent typed is deleted silently. It may also be an oversight.

**If it is a mistake, what goes wrong.** A customer receives a visa-only quotation whose total includes hidden hotel nights, and the agent cannot see why the price is high.

**Question for you.** When the quotation type changes, what should happen to lines on steps that disappear?

- (a) Keep them, but show them and warn 'these lines are still in the price'
- (b) Leave them out of the price and the PDF (kept in case the type is changed back)
- (c) Ask the agent to delete them before the type changes

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/admin_quotation_builder.dart:569`
- Related: G03
- Merged from: G03 `lib/features/admin/quotation/admin_quotation_builder.dart:569`

</details>

### BF-04. Child and infant visa lines are priced at the adult rate from the rate list

**What the console does today.** When an agent picks a rate from the rate master, the ADULT rate for the quotation's client type is filled into every line (`_masterRate`, admin_quotation_builder.dart:564, used at 1742), including visa lines created as 'Child' or 'Infant'. The master's child and infant rate columns are not used. Rates already picked do not change when the client type is switched between B2C and B2B.

**Why it may be a mistake, or may be intended.** The desk may price children by hand on purpose. Or the child and infant columns were never wired in. Pricing math is a hard constraint, so the redesign must not change it without the owner.

**If it is a mistake, what goes wrong.** A family of two adults and two children is quoted four adult visa fees; the customer is overcharged or the agent must remember to correct each child line by hand.

**Question for you.** When an agent picks a visa rate for a child or infant line, which rate should fill in?

- (a) The child or infant rate from the rate list
- (b) The adult rate, as today (agent corrects by hand)

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/admin_quotation_builder.dart:1742`
- Related: G03
- Merged from: G03 `lib/features/admin/quotation/admin_quotation_builder.dart:1742`

</details>

### BF-05. The exchange rate starts at 77 and any agent can change it, even to 0

**What the console does today.** Each quotation's exchange rate starts at a fixed 77 (`QuotationPricing.defaultRoe`, admin_quotation_models.dart:530) and any staff member can change it on the quotation (admin_quotation_builder.dart:2246). Unreadable input keeps the old value; 0 is accepted.

**Why it may be a mistake, or may be intended.** A fixed default that agents adjust per quotation may be the agreed rule. It may also be a placeholder waiting for a daily rate from Settings.

**If it is a mistake, what goes wrong.** When the market rate moves, quotations go out at 77 unless every agent remembers to change it; a typed 0 can make foreign-currency lines worth nothing.

**Question for you.** Where should the quotation exchange rate come from?

- (a) Fixed starting value 77, agents may change it (as today), but 0 is refused
- (b) A rate the owner sets once in Settings, agents may change it per quotation
- (c) A rate the owner sets once, agents may not change it

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/admin_quotation_builder.dart:2246`
- Related: G03
- Merged from: G03 `lib/features/admin/quotation/admin_quotation_builder.dart:2246`

</details>

### BF-06. A discount has no upper limit and can make the total negative

**What the console does today.** A blank discount means no discount (admin_quotation_builder.dart:2317). There is no upper limit, so the net total can go below zero (admin_quotation_models.dart:578), and the value typed for one discount type is kept when the agent switches to another type.

**Why it may be a mistake, or may be intended.** 'Blank means none' is a documented sheet rule (V-19 D1). The missing limit and the carried value look like gaps, but they touch pricing math.

**If it is a mistake, what goes wrong.** A typing slip (50000 instead of 5000) produces a quotation with a negative or near-zero total that can be sent to the customer.

**Question for you.** Should the console refuse a discount larger than the total?

- (a) Yes: refuse it with a message
- (b) Warn but allow
- (c) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/admin_quotation_builder.dart:2317`
- Related: G03
- Merged from: G03 `lib/features/admin/quotation/admin_quotation_builder.dart:2317`

</details>

### BF-07. Quotation validity is always '3 days from the save date'

**What the console does today.** The builder shows 'Valid until' as the fixed text '3 days from the save date' and never sets a validity date on the quotation (admin_quotation_builder.dart:1479). The save body carries no `validUntil` (see BF-69).

**Why it may be a mistake, or may be intended.** Three days may be the agency's policy, applied by the server or the PDF. Agents cannot change it for one customer.

**If it is a mistake, what goes wrong.** A group quotation that needs a week for the customer to decide shows an expiry in three days; agents may promise a longer hold verbally that the document contradicts.

**Question for you.** Is a fixed 3-day validity right for every quotation?

- (a) Yes, always 3 days
- (b) Default 3 days, agent may change it per quotation (needs a stored field: backend decision)

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/admin_quotation_builder.dart:1479`
- Related: G03, G03-P36
- Merged from: G03 `lib/features/admin/quotation/admin_quotation_builder.dart:1479`

</details>

### BF-08. Pressing 'Issue voucher' again on a quotation booking takes a new voucher number every time

**What the console does today.** Each press of 'Issue voucher' on the quotation BOOKINGS / VOUCHERS tab calls the server, which allocates a new MFLY-VCH number every time and marks it 'Re-issued' (functions/quotation-native.js:1453-1460; caller admin_quotation_bookings.dart:525). The other two voucher routes (Procurement Desk and Booking CRM) are deliberately idempotent: 'every press after the first returns the same number' (admin_api.dart:119-122).

**Why it may be a mistake, or may be intended.** Re-issue with a new number may be the Sheets system's rule for a corrected voucher. But it is the opposite of the rule on the other two voucher routes.

**If it is a mistake, what goes wrong.** A double click, or a second agent pressing the button, gives the same customer two hotel vouchers with different numbers; the hotel may treat them as two bookings.

**Question for you.** Should pressing 'Issue voucher' again for the same quotation booking give a new voucher number?

- (a) No: return the voucher already issued (same as the other two routes)
- (b) Yes, as today, but ask 'Issue a replacement voucher?' first

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/admin_quotation_bookings.dart:525`; `lib/data/admin_api.dart:119`
- Related: G04
- Merged from: G04 `lib/features/admin/quotation/admin_quotation_bookings.dart:525`

</details>

### BF-09. Booking, invoice and request numbers are made in the browser and can clash or skip

**What the console does today.** Booking CRM numbers are made in the browser as MF-BKG-YYMMDD-SSSSSR, the seconds of the day plus one random digit (booking_quick_add.dart:620; doc_numbers.dart:49-74), and used as the record id, saved with merge. Invoice numbers use the same scheme, `docNumber('MF-INV')` (admin_invoices.dart:38). Procurement request numbers MF-REQ are taken from a counter before the request is written (new_request_dialog.dart:145), so a failed save leaves a gap.

**Why it may be a mistake, or may be intended.** Numbering formats are a hard constraint and must not change. The scheme avoids a server round trip. But two bookings saved in the same second by two agents collide one time in ten, and the second is merged into the first.

**If it is a mistake, what goes wrong.** Two agents saving at the same second: the second customer's booking silently overwrites fields of the first. Accountants see invoice numbers that are not in order and request numbers with gaps, and may ask whether documents were deleted.

**Question for you.** Is the small risk of two bookings or invoices clashing acceptable, or should a developer add a check that refuses a number already in use (format unchanged)?

- (a) Add a 'number already used' check, keep the format
- (b) Accept the risk as it is

<details><summary>Technical</summary>

- Where: `lib/features/admin/booking_quick_add.dart:620`; `lib/features/admin/admin_invoices.dart:38`; `lib/features/procurement/new_request_dialog.dart:145`; `lib/data/doc_numbers.dart:49`
- Related: G08, G11, G07
- Merged from: G08 `lib/features/admin/booking_quick_add.dart:620`; G11 `lib/features/admin/admin_invoices.dart:38`; G07 `lib/features/procurement/new_request_dialog.dart:145`

</details>

### BF-10. Approving a supplier quote posts a vendor bill that the approver may not be allowed to post, and the message always says 'vendor bill posted'

**What the console does today.** 'Approve' on the Procurement Desk posts a vendor bill (cost of sales debit, Accounts Payable credit) through `autoPost` (admin_hotel_desk.dart:5270). The result `autoPost` returns (posted / resynced / unchanged / nothingToPost / blockedByVoid, admin_providers.dart:469-488) is not read; the success message always ends 'vendor bill posted.' Approval is offered to anyone with procurement.manage, while the ledger accepts writes only from the owner or the Accounts department (firestore.rules:641-647, 743-744).

**Why it may be a mistake, or may be intended.** Either approval is meant for Accounts or the owner only (then the button's gate is wrong), or desk staff are meant to approve and the bill is meant to be posted another way (then the posting step and its message are wrong). When a bill for this reference was voided, nothing is posted by design, yet staff are told it was.

**If it is a mistake, what goes wrong.** Desk staff approve a hotel quote, read 'vendor bill posted', and the supplier is never recorded as owed in the books; the supplier is paid late or not at all, and the profit report overstates profit.

**Question for you.** Who should be able to approve a supplier quote, given that approval also writes a bill into the accounts?

- (a) Desk staff approve; the bill is queued for Accounts to post, and the message says so
- (b) Only Accounts or the owner may approve
- (c) Desk staff approve and the bill is posted for them (needs a server change)

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:5270`; `firestore.rules:641`; `lib/features/admin/admin_providers.dart:469`
- Related: G05, G06, G06-P2, FB 5c
- Merged from: G05 `lib/features/admin/admin_hotel_desk.dart:5270`; G06 `lib/features/admin/admin_hotel_desk.dart:5270`

</details>

### BF-11. Changing the approved supplier rewrites the bill already in the books

**What the console does today.** The vendor bill is keyed on voucher type plus request number (admin_providers.dart:1125-1215). A rejected quote can be put back with 'Reopen' and approved after another supplier was approved (admin_hotel_desk.dart:5086-5094); the approval batch flips the first supplier to rejected (5162-5172) and the one bill is re-pointed to the new supplier (5270). The first supplier's acceptance count stays raised. A bill that Accounts has already paid or voided is rewritten or skipped without a message.

**Why it may be a mistake, or may be intended.** Switching supplier after approval may be a normal desk action. But rewriting a bill that may already be paid is an accounting decision.

**If it is a mistake, what goes wrong.** Accounts paid supplier A; the desk switches to supplier B; the bill now names B with B's amount, and the payment to A has no bill behind it.

**Question for you.** After a supplier has been approved, may the desk switch to another supplier?

- (a) Yes, but only before Accounts has paid or approved the bill, and Accounts is told
- (b) Yes, any time (as today)
- (c) No: cancel and start a new request

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:5270`
- Related: G06
- Merged from: G06 `lib/features/admin/admin_hotel_desk.dart:5270`

</details>

### BF-12. After approval, failures to save the selling price and the private costing are hidden

**What the console does today.** After the approve batch, three writes end in `.catchError((_) {})`: the supplier's acceptance tally (admin_hotel_desk.dart:5180-5185), the private costing record (5212-5222) and the selling price on the request (5223-5228). The success message 'approved — selling … published to the customer tracker, vendor bill posted.' is shown whether they landed or not.

**Why it may be a mistake, or may be intended.** The comment treats the tally as a statistic that must not undo an approval, which is reasonable. For the selling price it is less clear: the quotation PDF and email read that price first (234-239). The write shape is pinned by tool/rules/costingprivacy.test.mjs.

**If it is a mistake, what goes wrong.** The selling price write is refused; the desk is told the price was published; the customer's tracker and the quotation PDF keep the old price.

**Question for you.** If the selling price could not be saved after an approval, should the screen say so?

- (a) Yes: show a clear warning and a 'Try again' (no change to what is written)
- (b) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:5222`; `tool/rules/costingprivacy.test.mjs:57`
- Related: G05, G06
- Merged from: G05 `lib/features/admin/admin_hotel_desk.dart:5222`; G06 `lib/features/admin/admin_hotel_desk.dart:5222`

</details>

### BF-13. With no price comparison, the selling price is the supplier's cost with no margin

**What the console does today.** When no comparison result exists for a quote, approval sets the selling price to `applyMargin(costPkr, const MarginRule())`, the supplier's cost with an empty margin rule (admin_hotel_desk.dart:5148).

**Why it may be a mistake, or may be intended.** The comment at 117-119 says an empty policy means selling at the supplier's own rate, so this may be the intended fallback. Pricing math is a hard constraint.

**If it is a mistake, what goes wrong.** A quote approved in this state is sold to the customer at cost; the agency earns nothing on it and nobody is warned.

**Question for you.** If no margin applies, should approval stop and ask for a selling price instead of selling at cost?

- (a) Yes: ask for a selling price
- (b) No: sell at cost as today, but show 'no margin applied' in the approval box

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:5148`
- Related: G06
- Merged from: G06 `lib/features/admin/admin_hotel_desk.dart:5148`

</details>

### BF-14. Bills for services the console does not recognise are booked as Hotels cost

**What the console does today.** The vendor bill's department is chosen from the request's service: transport to Transport; flight and groupTicket to Ticketing; umrah and hajj to Umrah; visa to Visas; tour to Tours; anything else, including groundHandling, to Hotels (admin_hotel_desk.dart:5240).

**Why it may be a mistake, or may be intended.** A safe default may have been intended. It decides which cost-of-sales account is debited.

**If it is a mistake, what goes wrong.** Ground-handling and any new service's costs appear as hotel costs; hotel profit looks worse and ground-handling profit cannot be seen.

**Question for you.** Which department should ground-handling bills (and any unknown service) be booked to?

- (a) Hotels, as today
- (b) Umrah
- (c) A separate 'Other' line the owner names

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:5240`
- Related: G05, G06
- Merged from: G05 `lib/features/admin/admin_hotel_desk.dart:5240`; G06 `lib/features/admin/admin_hotel_desk.dart:5240`

</details>

### BF-15. Automatic approval sends the customer a price with nobody checking and posts no vendor bill

**What the console does today.** The vendor pipeline setting 'autoSendQuote' lets the server approve and deliver the first usable supplier quote with the service margin applied; 'Held visibly if no margin is configured' (vendor_pipeline_dialogs.dart:996). It is off by default. The automatic approval posts no ledger entry; only the desk's own 'Approve' does (admin_hotel_desk.dart:5270-5281; FB step 5d).

**Why it may be a mistake, or may be intended.** It is a stated business option. But a customer price with no human review, and an approval that leaves no supplier bill, differ from the manual path.

**If it is a mistake, what goes wrong.** With auto-send on, sales go out with no supplier bill in the books; the payable is missing until someone notices.

**Question for you.** If auto-send is switched on, should an automatic approval also record the supplier bill like a manual one?

- (a) Yes (needs a server change)
- (b) No: Accounts records it by hand, and the desk shows 'bill not posted' on those requests
- (c) Keep auto-send off and hide the switch

<details><summary>Technical</summary>

- Where: `lib/features/admin/vendor_pipeline_dialogs.dart:996`; `docs/admin-redesign/audit/FB-flow-procurement.md:127`
- Related: G07, G07-P33, FB 5d
- Merged from: G07 `lib/features/admin/vendor_pipeline_dialogs.dart:996`

</details>

### BF-16. Cancelling a procurement request tells no supplier and leaves the bill in the books

**What the console does today.** 'Move to:' › 'Cancelled' asks first and says it 'does not notify vendors — release any held space separately' (admin_hotel_desk.dart:4177). It updates the customer's tracker only. The supplier status 'REQUEST CANCELLED' exists (procurement_settings.dart:105) but nothing in the console sends it, and cancelling does not reverse the vendor bill posted at approval.

**Why it may be a mistake, or may be intended.** Stated openly on screen, so it may be a known manual step. It is a place where money can be lost.

**If it is a mistake, what goes wrong.** A hotel held after 'Need booking' is never released and charges a no-show; the cancelled request's bill stays owed in the books.

**Question for you.** When a request is cancelled after a supplier was approved, what should the console do?

- (a) Offer to message the supplier and to reverse the bill, both confirmed by staff
- (b) Only warn, as today

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:4177`; `docs/admin-redesign/audit/FB-flow-procurement.md:213`; `lib/features/admin/procurement_settings.dart:105`
- Related: G06, G06-P8, G06-P12, FB Cancel
- Merged from: G06 `lib/features/admin/admin_hotel_desk.dart:4177`

</details>

### BF-17. 'Need booking' and 'Payment received' can be sent in any order, and twice

**What the console does today.** Both buttons are enabled whenever a quote is approved and the user holds procurement.manage (admin_hotel_desk.dart:4109-4112, 4131-4134): before a booking is filed, after one is filed, and after the document is issued. They are not in the server's one-at-a-time list (server/app.js:179-196) and the button stays live while the call runs (4455). The confirmation calls the issue step not reversible (4411-4412).

**Why it may be a mistake, or may be intended.** Freedom for an experienced desk may be intended. Whether the server refuses a repeat was not checked.

**If it is a mistake, what goes wrong.** The supplier is told 'payment received, issue now' before being asked to hold, or twice, and issues two tickets or two hotel confirmations that must be paid.

**Question for you.** Should 'Payment received' be possible only after 'Need booking', and each only once per approved quote?

- (a) Yes: enforce the order and once only (screen only, no server change)
- (b) Order not enforced, but a second press asks 'already sent at <time>, send again?'
- (c) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:4455`; `lib/features/admin/admin_hotel_desk.dart:4109`; `server/app.js:179`
- Related: G05, G06, G05-P53, G05-P55, G06-P9
- Merged from: G05 `lib/features/admin/admin_hotel_desk.dart:4455`; G06 `lib/features/admin/admin_hotel_desk.dart:4109`

</details>

### BF-18. Amounts typed with decimals or commas are saved as a different number

**What the console does today.** 'Set final rate' removes every non-digit, so '185000.50' is saved as 18500050 and '185,000.00' as 18500000, and the result is published to the customer's tracker (admin_hotel_desk.dart:4078). The manual vendor-sheet sync strips every non-digit from a rate ('1,500.50' becomes 150050, 400). A lead's deal value does the same: '1.5 lakh' saves 15 and 'Rs 450,000.50' saves 45000050 (admin_leads.dart:1354). Elsewhere the opposite happens: invoice 'Price PKR' typed as '85,000' is read as 0 (G11-P61).

**Why it may be a mistake, or may be intended.** Whole rupees are intended and the vendor-sheet rule is a documented legacy contract. But a decimal point turns a price into one a hundred times larger, and a comma can turn it into nothing.

**If it is a mistake, what goes wrong.** A customer's tracker shows Rs 18,500,050 for a Rs 185,000 hotel; marketing ROI uses a deal value 100 times too high; an invoice line is saved at zero.

**Question for you.** When staff type an amount with paisa or with commas, what should happen?

- (a) Accept commas, round paisa to whole rupees, refuse words (same rule on every money box)
- (b) Refuse anything that is not a plain whole number, with a message
- (c) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:4078`; `lib/features/admin/admin_hotel_desk.dart:373`; `lib/features/admin/admin_leads.dart:1354`
- Related: G05, G12, G10, G11, G10-P6, G10-P34, G11-P4, G11-P54, G11-P61
- Merged from: G05 `lib/features/admin/admin_hotel_desk.dart:4078`; G05 `lib/features/admin/admin_hotel_desk.dart:373`; G12 `lib/features/admin/admin_leads.dart:1354`

</details>

### BF-19. The Margins & currency form can delete stored rates or save zero margins

**What the console does today.** In 'Margins & currency', a blank or unreadable currency box is saved as a deletion (`FieldValue.delete()`, admin_hotel_desk.dart:2099); SAR, USD and AED are pre-filled with 74, 278 and 76 when nothing is stored (1873-1879). The saved rules are read once (1726); if they have not loaded when the form opens, the form is blank and Save writes 0 for the house default and every service.

**Why it may be a mistake, or may be intended.** 'Blanked = REMOVED' is deliberate. The zero-save looks like a loading bug, not a pricing decision. The conversion and margin maths must not change.

**If it is a mistake, what goes wrong.** An owner opens the form on a slow connection and presses Save: every service margin becomes 0 and the next quotations go out at cost; or a stored SAR rate is deleted and SAR quotes cannot be approved (see keep list: no rate, no approval).

**Question for you.** May the redesign make this form wait for the stored values before it can be saved, and ask before deleting a currency rate?

- (a) Yes (no change to the maths)
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:2099`; `lib/features/admin/admin_hotel_desk.dart:1726`
- Related: G05, G05-P5, G05-P60
- Merged from: G05 `lib/features/admin/admin_hotel_desk.dart:2099`; G05 `lib/features/admin/admin_hotel_desk.dart:1726`

</details>

### BF-20. A supplier deal of exactly 0% cannot be set, and a typo removes the deal

**What the console does today.** Removing a supplier deal writes `{'kind': 'percent', 'value': 0, 'roundTo': 0}` instead of deleting it, and a margin of 0 is treated as 'no rule' (admin_hotel_desk.dart:2087); unreadable text is also turned into 0 (1846).

**Why it may be a mistake, or may be intended.** Deliberate per the comment. But a real 0% deal cannot be expressed, and a typo silently removes a rule.

**If it is a mistake, what goes wrong.** An agreed 'sell at cost' deal for a partner falls back to the house margin; a mistyped deal quietly disappears.

**Question for you.** Do you ever need a supplier deal of exactly 0% margin?

- (a) Yes: 0% must be possible (needs a different stored value: developer decision)
- (b) No: 0 means 'no deal' (as today), but the screen should say so

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:2087`
- Related: G05
- Merged from: G05 `lib/features/admin/admin_hotel_desk.dart:2087`

</details>

### BF-21. Which screen owns a service's margin is unclear

**What the console does today.** The margin used is: the supplier's deal, else the Margins panel's service rule, else the service registry's 'Margin %', else the house default (margin.dart:205-216). The Margins form is pre-filled from that combined result, and 'Save' writes every service row back as an explicit rule (admin_hotel_desk.dart:1746, 2078-2080). After one Save, later edits to 'Margin %' in the vendor pipeline panel (vendor_pipeline_dialogs.dart:145) no longer apply to that service. An unreadable 'Margin %' is stored as 0.

**Why it may be a mistake, or may be intended.** The order of precedence is intentional and tested; the screens do not show it. The Save turning a registry value into an explicit rule may be unnoticed.

**If it is a mistake, what goes wrong.** The owner changes Umrah's 'Margin %' in the pipeline panel to 12%; quotations keep using the 10% the Margins form saved months ago.

**Question for you.** Which one screen should own each service's margin?

- (a) The Margins & currency form only (the registry box becomes read-only)
- (b) The vendor pipeline 'Margin %' only
- (c) Keep both, but each shows which value is actually used

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:1746`; `lib/features/admin/vendor_pipeline_dialogs.dart:145`; `lib/data/models/margin.dart:205`
- Related: G05, G07, G07-P12, G07-P16, G07-P18
- Merged from: G05 `lib/features/admin/admin_hotel_desk.dart:1746`; G07 `lib/features/admin/vendor_pipeline_dialogs.dart:145`

</details>

### BF-22. Invoices raised by sales staff are never posted to the books, and nothing lists them

**What the console does today.** Every selling department may create invoices, but only the Accounts department may write ledger entries (admin_providers.dart:1267-1271). A sales, Umrah, visa or ticketing agent's invoice is saved with the red message 'Your account can raise invoices but cannot post to the ledger — only the Accounts department can. The invoice is saved; ask Accounts to post it.' (admin_providers.dart:1320-1322) and stamped `ledgerPending: true` (1300-1303). No screen reads that stamp; there is no 'Unposted' filter and no 'Post to ledger' button. The same agents are shown 'Mark paid › receipt', which always fails for them (admin_invoices.dart:721-723).

**Why it may be a mistake, or may be intended.** Keeping ledger writes with Accounts is a sound control. But the instruction 'ask Accounts to post it' has no button behind it; the only workaround is for an accountant to open the invoice, press 'Edit' and 'Save invoice' unchanged.

**If it is a mistake, what goes wrong.** Accounts posts the sale by hand through another route (Posting Center), then someone re-saves the invoice and its own sale voucher posts too: revenue and the customer's balance are doubled (see BF-23). Or the sale is never posted and the customer's statement shows nothing owed.

**Question for you.** May the redesign add a 'Not yet in the books' list and a 'Post to ledger' button for Accounts that runs the existing posting (no new calculation)?

- (a) Yes
- (b) No: Accounts keeps re-saving invoices by hand

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_providers.dart:1267`; `lib/features/admin/admin_providers.dart:1300`; `lib/features/admin/admin_providers.dart:1320`; `lib/features/admin/admin_invoices.dart:721`; `docs/admin-redesign/audit/FC-flow-accounts-admin.md:105`
- Related: FC A1
- Merged from: flow study only (FA / FB / FC), not a group flag

</details>

### BF-23. A sale can be posted six ways and a receipt three ways, with no cross-check

**What the console does today.** Sales reach the ledger through the invoice's own posting, the invoice advance (-ADV), File Costing 'From Booking' with 'Also post the Sale voucher (updates ledgers, P&L and receivables)' ticked by default (admin_finance.dart:2125), Vouchers 'Sale Invoice', the six '<Dept> Sale' tiles in Posting Center (admin_finance_saas.dart:69-118) and the visa CSV import (finance_statement.dart:625). Receipts: 'Mark paid › receipt', Vouchers 'Customer Receipt' (not linked to any invoice, admin_finance.dart:1424) and Posting Center 'Customer Receipt'. Each route stops its own duplicates only. booking_costing.dart:5-8 says it in its own words: 'two references for a single sale do not collide — they double the revenue.'

**Why it may be a mistake, or may be intended.** Several entry points may have grown up for different staff. Removing routes changes how Accounts works, which is a business decision.

**If it is a mistake, what goes wrong.** The same Umrah sale is posted by the agent's invoice (MF-INV-…) and again by File Costing (MF-VCH-BK-…): revenue and the customer's balance double, and the customer may be sent a statement for twice the amount. A receipt typed in Vouchers leaves the invoice 'unpaid', so a second accountant presses 'Mark paid › receipt' and the cash is counted twice.

**Question for you.** Should every sale go through an invoice, with the other sale routes kept only for corrections by Accounts?

- (a) Yes: one route per job (invoice for sales, receipt on the invoice), others limited to Accounts with a warning
- (b) Keep all routes, but untick 'Also post the Sale voucher' by default and warn when the same customer and amount were already posted
- (c) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_finance.dart:2125`; `lib/features/admin/admin_finance.dart:1424`; `lib/features/admin/admin_finance_saas.dart:69`; `lib/features/admin/finance_statement.dart:625`; `lib/features/admin/booking_costing.dart:5`; `docs/admin-redesign/audit/FC-flow-accounts-admin.md:170`
- Related: G10, G10-P2, G10-P9, FC A3, FC A11
- Merged from: flow study only (FA / FB / FC), not a group flag

</details>

### BF-24. Part payments cannot be recorded; 'Mark paid' always takes the full balance

**What the console does today.** 'Mark paid › receipt' posts a receipt for the whole remaining balance (`amountPkr: remaining`, admin_providers.dart:1826), creates a receipt document numbered by replacing INV with RCP, and sets the invoice's paid amount to the full total (admin_invoices.dart:713; admin_providers.dart:1780). An invoice saved with a paid amount that covers the balance becomes 'paid' at once with no receipt document (admin_invoices.dart:1204). The receipt rule is pinned by test/invoice_ledger_test.dart.

**Why it may be a mistake, or may be intended.** The full-balance receipt is intended (the advance was already posted as -ADV). But customers of a travel agency usually pay in parts, and there is no action for 'received PKR 50,000 of 200,000'.

**If it is a mistake, what goes wrong.** An accountant receiving a part payment either edits the invoice's advance (a separate posting route) or presses 'Mark paid' and records money not yet received; the customer is shown as fully paid.

**Question for you.** May the redesign add 'Record payment' (amount, method, account) on an invoice, using the existing receipt posting?

- (a) Yes
- (b) No: part payments stay as edits of 'Paid amount (advance)'

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_invoices.dart:713`; `lib/features/admin/admin_invoices.dart:1204`; `lib/features/admin/admin_providers.dart:1826`
- Related: G11, G11-P16, G11-P26, FC A1
- Merged from: G11 `lib/features/admin/admin_invoices.dart:713`; G11 `lib/features/admin/admin_invoices.dart:1204`

</details>

### BF-25. Lowering the advance on a paid invoice keeps it marked 'paid'

**What the console does today.** Saving an edit of an invoice whose status is 'paid' keeps 'paid' even if 'Paid amount (advance)' is lowered (admin_invoices.dart:1191).

**Why it may be a mistake, or may be intended.** May be deliberate so an edit never un-pays a receipted invoice.

**If it is a mistake, what goes wrong.** An invoice shows PAID while a balance is still owed; nobody chases the customer.

**Question for you.** If an edit leaves money owed on a paid invoice, should its status change back to 'part paid'?

- (a) Yes
- (b) No: keep 'paid' but show the balance in red
- (c) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_invoices.dart:1191`
- Related: G11
- Merged from: G11 `lib/features/admin/admin_invoices.dart:1191`

</details>

### BF-26. Deleting a receipt removes its voucher but the invoice stays 'paid'

**What the console does today.** Deleting a receipt document deletes its automatic receipt voucher, but the invoice it paid keeps status 'paid' with paid amount equal to the total (admin_invoices.dart:357). The confirmation only warns the other way round (deleting an invoice leaves its receipt).

**Why it may be a mistake, or may be intended.** Deletion is Super Admin only and may be meant for test data. The two records then disagree.

**If it is a mistake, what goes wrong.** The ledger says the customer owes the money; the invoice says paid; the customer is never chased.

**Question for you.** When a receipt is deleted, should its invoice go back to 'unpaid' (or 'part paid')?

- (a) Yes
- (b) No: only warn in the confirmation

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_invoices.dart:357`
- Related: G11
- Merged from: G11 `lib/features/admin/admin_invoices.dart:357`

</details>

### BF-27. Cancelling a part-paid invoice always refunds everything paid

**What the console does today.** 'Cancel invoice' refunds the full paid amount (`refundPkr: doc.paidPkr`) dated today (admin_invoices.dart:758). There is no partial refund or credit note.

**Why it may be a mistake, or may be intended.** May be policy (a cancellation always refunds in full). Travel cancellations often carry penalties.

**If it is a mistake, what goes wrong.** A customer who cancels with a PKR 20,000 penalty is shown a full refund owed in the books; Accounts must post a correction by hand.

**Question for you.** When an invoice is cancelled, should Accounts be able to enter how much is refunded (with the rest kept as a penalty)?

- (a) Yes
- (b) No: always a full refund

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_invoices.dart:758`
- Related: G11, G11-P17
- Merged from: G11 `lib/features/admin/admin_invoices.dart:758`

</details>

### BF-28. Imported bookings post the sale net of tax; old bookings post everything as revenue

**What the console does today.** File Costing 'From Booking' posts the sale net of tax (sell minus bookingTax) and the tax as a separate journal to Taxes Payable with reference '<ref>-TAX'; bookings without a stored tax post the whole amount to revenue and show a 10-second warning (admin_finance.dart:2277). Tested by test/booking_tax_split_test.dart.

**Why it may be a mistake, or may be intended.** A documented money rule. It looks inconsistent for older bookings.

**If it is a mistake, what goes wrong.** If it is a bug: tax on older bookings is reported as income and under-declared.

**Question for you.** Keep this rule as it is?

- (a) Yes, keep
- (b) No: discuss with Accounts

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_finance.dart:2277`; `test/booking_tax_split_test.dart:1`
- Related: G10
- Merged from: G10 `lib/features/admin/admin_finance.dart:2277`

</details>

### BF-29. Four different profit figures, none labelled as the one in the books

**What the console does today.** Ledger profit ('Profit & Loss', 'Sales by Department') comes from vouchers; 'Department-wise Profit' and 'Service-wise Profit' come from File Costing files, whose costs never post (admin_finance.dart:2231, 3376); the Booking CRM costing panel uses the invoice total including tax as 'Selling' (booking_costing.dart:68) while the booking reports use revenue net of tax (booking_reports.dart:654); the margin report's 'Invoiced' is net of tax while 'Received' and 'Outstanding' are gross (483-512), and its blurb says 'Where an invoice exists its total is the selling figure.' (242-243); Service Costing adds the selling price of every item but the cost of costed items only (admin_finance_saas.dart:327).

**Why it may be a mistake, or may be intended.** Each may be meant as a separate management view. They will not agree, and nothing says which one matches the accounts.

**If it is a mistake, what goes wrong.** The owner reads 'Margin on all files' on the finance dashboard, a different margin in Booking reports and a third in P&L, and cannot tell which is true; a booking's gross profit in its own panel is higher than the same booking in the report.

**Question for you.** Which profit figure is the official one?

- (a) The ledger (P&L); the others are labelled 'estimate'
- (b) Keep all, each labelled with where it comes from
- (c) Merge into one profit view (bigger change, later phase)

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_finance.dart:2231`; `lib/features/admin/booking_costing.dart:68`; `lib/features/admin/booking_reports.dart:483-512`; `lib/features/admin/booking_reports.dart:242-243`; `lib/features/admin/admin_finance_saas.dart:327`; `docs/admin-redesign/audit/FC-flow-accounts-admin.md:320`
- Related: G10, G09, G11, G09-P13, G09-P14, G09-P38, G11-P7, FC A10
- Merged from: G10 `lib/features/admin/admin_finance.dart:2231`; G09 `lib/features/admin/booking_costing.dart:68`; G09 `lib/features/admin/booking_reports.dart:483-512`; G09 `lib/features/admin/booking_reports.dart:242-243`; G11 `lib/features/admin/admin_finance_saas.dart:327`

</details>

### BF-30. Cancelled service legs still count in cost and still show on the calendar

**What the console does today.** The costing panel's PER SERVICE list includes cancelled legs, and the booking's total cost sums every leg's cost (booking_costing.dart:103-108; booking_crm.dart:856). The calendar adds check-in, check-out and deadline events for every leg without checking whether it was cancelled (booking_calendar.dart:99-143), whereas document slots skip cancelled legs (booking_documents.dart:137).

**Why it may be a mistake, or may be intended.** A cancelled leg's cost may be the penalty actually paid, so counting it may be right. Nothing on screen marks them as cancelled.

**If it is a mistake, what goes wrong.** A cancelled hotel leg's free-cancellation deadline keeps appearing on the calendar; staff chase a hotel that was already released. Margin looks lower than it is if the cost was refunded.

**Question for you.** For a cancelled service leg, should its cost still count?

- (a) Yes (it is the penalty), and the leg is shown as cancelled; calendar hides its events
- (b) No: leave it out of cost and the calendar

<details><summary>Technical</summary>

- Where: `lib/features/admin/booking_costing.dart:103-108`; `lib/features/admin/booking_calendar.dart:99-143`; `lib/features/admin/booking_documents.dart:137`
- Related: G09
- Merged from: G09 `lib/features/admin/booking_costing.dart:103-108`; G09 `lib/features/admin/booking_calendar.dart:99-143`

</details>

### BF-31. 'Raise invoice' on a booking never links the invoice, so the booking always shows the estimate

**What the console does today.** 'Raise invoice' in the Booking CRM opens the invoice editor with name, phone, department and item only (booking_detail.dart:292). Nothing in lib/, server/ or functions/ writes the booking's `invoiceNumber`, so MONEY falls back to the estimate. The 'Payment outstanding' tile counts live bookings with no invoice number, not money owed (admin_booking_crm.dart:181), deliberately, and test/booking_lifecycle_test.dart:343 pins it.

**Why it may be a mistake, or may be intended.** The Booking CRM is meant to post nothing; not linking may be caution about a second posting path. Or it is a missing step.

**If it is a mistake, what goes wrong.** Every booking stays under 'Payment outstanding' even after it is invoiced and paid; staff stop trusting the tile and chase paid customers.

**Question for you.** When an invoice is raised from a booking, should the booking remember the invoice number (no posting from the booking)?

- (a) Yes (a stored field on the booking record)
- (b) No; and rename the tile to 'No invoice yet'

<details><summary>Technical</summary>

- Where: `lib/features/admin/booking_detail.dart:292`; `lib/features/admin/admin_booking_crm.dart:181`; `test/booking_lifecycle_test.dart:343`
- Related: G08, G08-P2, G08-P35
- Merged from: G08 `lib/features/admin/booking_detail.dart:292`; G08 `lib/features/admin/admin_booking_crm.dart:181`

</details>

### BF-32. A booking's refund cannot be corrected, and 'Mark refund paid' moves no money

**What the console does today.** Cancelling a booking needs its own permission (bookings.cancel), cannot be undone from the console, and the refund figure cannot be edited afterwards. 'Mark refund paid' records the date only and posts no money (booking_detail.dart:120).

**Why it may be a mistake, or may be intended.** Deliberate separation from the ledger, per the comments.

**If it is a mistake, what goes wrong.** A mistyped refund amount stays wrong for ever; Accounts must remember to post the refund separately, or the customer is paid twice.

**Question for you.** Should staff be able to correct a booking's refund amount before it is marked paid?

- (a) Yes
- (b) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/booking_detail.dart:120`
- Related: G08
- Merged from: G08 `lib/features/admin/booking_detail.dart:120`

</details>

### BF-33. A booking cannot be saved with a selling price of zero

**What the console does today.** Add booking refuses a selling price of zero; the message says it is deliberate ('a booking saved with no price is one nobody chases for money') (booking_quick_add.dart:599).

**Why it may be a mistake, or may be intended.** Stated as intended. It also blocks a complimentary service, or a booking whose price is not yet agreed.

**If it is a mistake, what goes wrong.** Staff enter a fake price of Rs 1 for a free service, which then appears in reports.

**Question for you.** Keep 'no zero-price bookings'?

- (a) Yes, keep
- (b) Allow zero with a 'complimentary' tick

<details><summary>Technical</summary>

- Where: `lib/features/admin/booking_quick_add.dart:599`
- Related: G08, G08-P50
- Merged from: G08 `lib/features/admin/booking_quick_add.dart:599`

</details>

### BF-34. Home-screen money tiles leave out disabled customers and unapproved vouchers

**What the console does today.** 'Outstanding' sums balances of enabled customer parties only; 'Bank & cash' sums enabled cash accounts (admin_dashboard_home.dart:822). 'Sales today' and 'Received today' count only approved, not-voided vouchers dated today (814), pinned by test/dashboard_and_aging_test.dart.

**Why it may be a mistake, or may be intended.** Both are money rules that look deliberate.

**If it is a mistake, what goes wrong.** A customer switched off while still owing money disappears from 'Outstanding'; today's sales entered by a junior and not yet approved do not show.

**Question for you.** Keep both rules as they are?

- (a) Yes, keep (the tiles get a short note saying what they count)
- (b) No: include disabled customers who still owe money

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_dashboard_home.dart:822`; `lib/features/admin/admin_dashboard_home.dart:814`; `test/dashboard_and_aging_test.dart:1`
- Related: G02
- Merged from: G02 `lib/features/admin/admin_dashboard_home.dart:822`; G02 `lib/features/admin/admin_dashboard_home.dart:814`

</details>

### BF-35. Approvers' own entries are approved automatically

**What the console does today.** A voucher is approved on creation when its creator has 'approve' (`approved: perms.can('approve')`, admin_finance.dart:1452; same at 2280, 2307, admin_journal.dart:101 and the visa import, finance_statement.dart:619). Only users without 'approve' create PENDING entries. Approving is one click with no confirmation (admin_finance.dart:801-808). Compound journal lines are written without `createdBy` (admin_journal.dart:107), so an approver cannot see who posted a pending journal.

**Why it may be a mistake, or may be intended.** Likely intended for a small team. It means there is no second pair of eyes on the approvers' own entries.

**If it is a mistake, what goes wrong.** An approver posts a wrong or improper payment and it counts immediately, with no review; a pending journal cannot be traced to its author.

**Question for you.** Should an entry need a second person's approval even when its author can approve?

- (a) Yes: nobody approves their own entry
- (b) No: keep self-approval (as today), but record who posted every journal

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_finance.dart:1452`; `lib/features/admin/finance_statement.dart:619`; `lib/features/admin/admin_journal.dart:107`; `lib/features/admin/admin_journal.dart:101`; `lib/features/admin/admin_finance.dart:2280`
- Related: G10, G11, G10-P7, G11-P64, FC A2, FC A16
- Merged from: G10 `lib/features/admin/admin_finance.dart:1452`; G11 `lib/features/admin/finance_statement.dart:619`; G11 `lib/features/admin/admin_journal.dart:107`

</details>

### BF-36. Opening balances and account type can be changed at any time

**What the console does today.** Editing a customer, vendor or account lets anyone with access change its opening balance (admin_finance.dart:1934, 2955) and the account type, which restates every past balance. The activity log records only the name, not the old value.

**Why it may be a mistake, or may be intended.** May be intentionally open while the books are being set up. Opening balances are usually locked after go-live.

**If it is a mistake, what goes wrong.** A changed opening balance silently alters every statement already sent to that customer.

**Question for you.** Should opening balances and account types be locked once the books are live (owner can unlock)?

- (a) Yes
- (b) No: keep open, but record the old and new value

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_finance.dart:1934`
- Related: G10
- Merged from: G10 `lib/features/admin/admin_finance.dart:1934`

</details>

### BF-37. Deleting a booking file or a cost line leaves no trace and reverses nothing

**What the console does today.** Booking files in File Costing are hard-deleted while vouchers are only voided; the confirmation admits postings are not reversed (admin_finance.dart:2703). Removing a cost line in the Booking CRM costing panel deletes it and saves the booking; the timeline says only 'Booking updated' (booking_costing.dart:210-214). The documents module states 'nothing in this system deletes' (booking_documents.dart:17-18).

**Why it may be a mistake, or may be intended.** Acknowledged in a code comment as a stopgap.

**If it is a mistake, what goes wrong.** A cost of PKR 80,000 disappears with no record of what it was or who removed it; the margin jumps and nobody can explain why.

**Question for you.** Should money records be voided (kept, struck through) instead of deleted?

- (a) Yes
- (b) No: keep delete, but log what was deleted and by whom

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_finance.dart:2703`; `lib/features/admin/booking_costing.dart:210-214`; `lib/features/admin/booking_documents.dart:17`
- Related: G10, G09
- Merged from: G10 `lib/features/admin/admin_finance.dart:2703`; G09 `lib/features/admin/booking_costing.dart:210-214`

</details>

### BF-38. Vouchers cannot be edited; a mistake is voided and entered again

**What the console does today.** There is no edit action for a voucher; the finance 'edit' permission ('Edit entries') is never checked in this file. Corrections are void plus re-post (admin_finance.dart:798).

**Why it may be a mistake, or may be intended.** May be a deliberate accounting control (vouchers are permanent).

**If it is a mistake, what goes wrong.** If it is a gap: staff must re-type every voucher to fix a typo, and the 'Edit entries' permission promises something that does not exist.

**Question for you.** Keep vouchers permanent (void and re-enter)?

- (a) Yes; remove 'Edit entries' from the permission list
- (b) No: allow edit before approval

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_finance.dart:798`
- Related: G10
- Merged from: G10 `lib/features/admin/admin_finance.dart:798`

</details>

### BF-39. Date limits differ between vouchers, journals and reports

**What the console does today.** A voucher may be dated up to two years ahead (admin_finance.dart:959); report and filter date pickers stop at tomorrow (3214, 562). A journal may be dated up to 30 days ahead and no earlier than 1 Jan 2023 (admin_journal.dart:226).

**Why it may be a mistake, or may be intended.** Forward-dating vouchers is deliberate (deposits for next month's departures, comment at 956-958). The report cap and the journal limits may be oversights or a rule against back-dating into closed years.

**If it is a mistake, what goes wrong.** A voucher forward-dated for next month cannot be found in any report until that day comes.

**Question for you.** Should reports allow future dates so forward-dated vouchers can be seen?

- (a) Yes
- (b) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_finance.dart:959`; `lib/features/admin/admin_journal.dart:226`
- Related: G10, G11, G10-P31
- Merged from: G10 `lib/features/admin/admin_finance.dart:959`; G11 `lib/features/admin/admin_journal.dart:226`

</details>

### BF-40. Expenses are always paid from cash or bank; an unpaid bill cannot be booked as an expense

**What the console does today.** Expense vouchers always credit a cash or bank account (admin_finance.dart:1427).

**Why it may be a mistake, or may be intended.** Simplified cash-basis expenses; may be deliberate.

**If it is a mistake, what goes wrong.** An office bill received but not yet paid cannot be recorded until it is paid; month-end costs are understated.

**Question for you.** Keep expenses as paid-only?

- (a) Yes
- (b) No: allow an unpaid expense owed to a vendor

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_finance.dart:1427`
- Related: G10
- Merged from: G10 `lib/features/admin/admin_finance.dart:1427`

</details>

### BF-41. 'Bank Book' picks accounts by 'bank' in their name or group, so it also lists Cash in Hand

**What the console does today.** 'Bank Book', described on screen as 'Bank-account movements only' (admin_finance.dart:3099-3100), lists the cash accounts whose name or group contains 'bank' (3291-3296). The default chart of accounts puts 'Cash in Hand' in the group 'Cash & Bank' (finance_providers.dart:388-392), like 'Bank Account', so with the default chart the Bank Book also lists cash in hand and repeats the Cash Book. An account is left out only when neither its name nor its group contains 'bank'.

**Why it may be a mistake, or may be intended.** Matching on the words may be an accepted naming convention, but the default group 'Cash & Bank' contains 'bank', so the rule cannot tell cash from bank there.

**If it is a mistake, what goes wrong.** Accounts reads the Bank Book as bank movements only and finds cash receipts and payments in it, so its totals do not match the bank statement; a bank account whose name and group both lack 'bank' is missing from it.

**Question for you.** Should the Bank Book use a 'this is a bank account' tick instead of the words in the account's name or group?

- (a) Yes
- (b) No: keep the naming rule and tell Accounts

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_finance.dart:3294`; `lib/data/finance_providers.dart:388`; `docs/admin-redesign/audit/FC-flow-accounts-admin.md:329`
- Related: G10, FC A10
- Merged from: G10 `lib/features/admin/admin_finance.dart:3294`

</details>

### BF-42. Bank reconciliation lists only approved entries

**What the console does today.** Reconciliation lists only approved, not-voided vouchers; the book balance is opening plus approved entries (admin_reconcile.dart:47).

**Why it may be a mistake, or may be intended.** Probably intended.

**If it is a mistake, what goes wrong.** A pending receipt that has already reached the bank cannot be ticked; the difference does not clear until someone approves it.

**Question for you.** Keep reconciliation to approved entries only?

- (a) Yes
- (b) No: show pending entries greyed with 'approve first'

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_reconcile.dart:47`
- Related: G11, G11-P57
- Merged from: G11 `lib/features/admin/admin_reconcile.dart:47`

</details>

### BF-43. Custom charges are saved but never charged

**What the console does today.** Tax & Charges saves custom charges to settings/pricing.charges (admin_finance_saas.dart:750), but no code in lib/ reads them: the invoice editor never reads settings/pricing, and the booking calculator reads only taxPct and discountPct (booking_screen.dart:328-332). The page says 'Applied live in the booking calculator and available for invoices' and the remove confirmation says the charge 'will stop being applied to new invoices immediately'.

**Why it may be a mistake, or may be intended.** Either the charges were meant to be wired in and never were, or the list is left over.

**If it is a mistake, what goes wrong.** The owner adds 'Service Fee 2%', reads 'Charges saved.', and believes customers are being charged it; they are not.

**Question for you.** Should custom charges be applied to invoices?

- (a) Yes: wire them in (a pricing change, separate approval)
- (b) No: remove the list from the screen

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_finance_saas.dart:750`; `lib/features/booking/booking_screen.dart:328`
- Related: G11, G11-P60
- Merged from: G11 `lib/features/admin/admin_finance_saas.dart:750`

</details>

### BF-44. Tax % and Discount % can be changed in two places

**What the console does today.** settings/pricing taxPct and discountPct are edited in Tax & Charges (Super Admin) and in the 'Pricing' tab of Website Content (admin_content_cms.dart:37, 792), whose success message says 'Saved — live now.'

**Why it may be a mistake, or may be intended.** Two editors for one live setting; probably an accident of history.

**If it is a mistake, what goes wrong.** Two people set different values and the last save wins without either knowing.

**Question for you.** Which screen should keep the tax and discount setting?

- (a) Tax & Charges only
- (b) Website Content only

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_content_cms.dart:792`
- Related: G11, G13
- Merged from: G11 `lib/features/admin/admin_content_cms.dart:792`; G13 `lib/features/admin/admin_content_cms.dart:792`

</details>

### BF-45. Customer statements open showing visa transactions only

**What the console does today.** Statements open with 'Visas only' switched on (`bool _visasOnly = true;`, finance_statement.dart:69), recorded as the owner's directive in the file header. In that view receipts, payments and journals with no department are still included (86).

**Why it may be a mistake, or may be intended.** It is a documented owner directive. But an Umrah, ticket or tour customer's statement then shows their payments and none of their sales, and the PDF carries the label 'Visa services' (247-248).

**If it is a mistake, what goes wrong.** An accountant who does not notice the switch sends a non-visa customer a statement with a wrong, possibly negative, balance.

**Question for you.** Should statements open showing all departments?

- (a) Yes: all departments by default, 'Visas only' still one tap away
- (b) No: keep 'Visas only' as the default

<details><summary>Technical</summary>

- Where: `lib/features/admin/finance_statement.dart:69`; `lib/features/admin/finance_statement.dart:86`; `docs/admin-redesign/audit/FC-flow-accounts-admin.md:290`
- Related: G11, G11-P31, FC A8
- Merged from: G11 `lib/features/admin/finance_statement.dart:69`; G11 `lib/features/admin/finance_statement.dart:86`

</details>

### BF-46. Imported bookings use only the first matching cost line

**What the console does today.** On 'From Booking', the backend cost is the first matching Service Costing line for the package, times travellers (admin_finance.dart:2229).

**Why it may be a mistake, or may be intended.** May be by design (one cost line per package).

**If it is a mistake, what goes wrong.** A package with separate hotel, visa and transport cost lines is imported with only one of them; margin looks far higher than it is.

**Question for you.** Should all of a package's cost lines be used on import?

- (a) Yes (pricing change, separate approval)
- (b) No: one line per package is the rule

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_finance.dart:2229`
- Related: G10
- Merged from: G10 `lib/features/admin/admin_finance.dart:2229`

</details>

### BF-47. The package list shows every price as PKR even when the package is in another currency

**What the console does today.** The list always shows `formatPkr(p.pricePkr)` (admin_packages.dart:243), although the editor has a free 'Currency' field saved with the package (568).

**Why it may be a mistake, or may be intended.** May be fine if all prices are PKR in practice.

**If it is a mistake, what goes wrong.** A package priced in USD shows as PKR in the console, and staff quote the wrong amount.

**Question for you.** Are all package prices in PKR?

- (a) Yes: remove the 'Currency' box
- (b) No: show the package's own currency in the list

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_packages.dart:243`
- Related: G13
- Merged from: G13 `lib/features/admin/admin_packages.dart:243`

</details>

### BF-48. Bank details saved under 'website checkout' also print on quotation PDFs and emails

**What the console does today.** The bank details card in Settings (admin_settings.dart:149) is described as checkout settings, but the same values fill the payment block of quotation PDFs (quotation_pdf.dart:403) and server-sent quotation emails (server/app.js:876, 2026).

**Why it may be a mistake, or may be intended.** Sharing one source may be intended. The card's description hides the effect on customer documents.

**If it is a mistake, what goes wrong.** Someone changes the account for website payments and every quotation starts showing the new account to customers.

**Question for you.** Should the card say plainly that these bank details print on customer quotations?

- (a) Yes (wording only)
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_settings.dart:149`; `lib/core/utils/export/quotation_pdf.dart:403`; `server/app.js:876`
- Related: G14
- Merged from: G14 `lib/features/admin/admin_settings.dart:149`

</details>

### BF-49. A duplicated quotation keeps the old rates and exchange rate

**What the console does today.** Duplicate keeps the original's frozen rates, exchange rate and discount, clears payments, sets status Draft and no number, sets the draft's preparer to the viewer but leaves the header's 'prepared by' as the original agent (admin_quotation_list.dart:351, header copy at 354-357).

**Why it may be a mistake, or may be intended.** Snapshot pricing is a stated rule of the system, so frozen rates may be intended. The two 'prepared by' values look like a slip.

**If it is a mistake, what goes wrong.** An agent duplicates last season's quotation for a new customer and sends last season's prices and exchange rate.

**Question for you.** When a quotation is duplicated, should the rates be refreshed from today's rate list?

- (a) No: keep the old rates (as today) but show 'rates copied from <date>'
- (b) Yes: refresh rates (pricing change, separate approval)

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/admin_quotation_list.dart:351`
- Related: G04, G04-P19
- Merged from: G04 `lib/features/admin/quotation/admin_quotation_list.dart:351`

</details>

### BF-50. Quotation list rounds totals differently on screen and in search

**What the console does today.** The Net Total cell prints `rs(r.netTotalPkr.toInt())` (decimals cut, admin_quotation_list.dart:570) while search and sort use `toStringAsFixed(0)` (rounded, 564). Stored totals are already whole rupees (quotation_adapter.dart:349).

**Why it may be a mistake, or may be intended.** Probably never differs in practice.

**If it is a mistake, what goes wrong.** Small: a total of Rs 373,450.60 shows as 373,450 but is found by searching 373451.

**Question for you.** May the redesign use one rounding for display and search (no change to stored totals)?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/admin_quotation_list.dart:570`
- Related: G04
- Merged from: G04 `lib/features/admin/quotation/admin_quotation_list.dart:570`

</details>

## Permissions and data loss

### BF-51. New staff cannot get in until their email is verified, and nothing tells them

**What the console does today.** Every staff read and write requires a verified email (`verifiedEmail()` inside `isStaff()`, firestore.rules:26); the rule's comment says 'Staff sign in with Google'. The sign-in page offers only email and password (admin_screen.dart:230) and there is no Google sign-in in lib/. Accounts created in User Management (admin_staff.dart:40) start unverified. The API gateway refuses the same account and tells it to sign in with Google (server/app.js:740-743). The new person sees 'Could not check your access … This is a connection problem, not a permission one' (G01-P1).

**Why it may be a mistake, or may be intended.** The security rule is deliberate (commit f528cf6). How new staff are meant to become verified is not shown anywhere in the console.

**If it is a mistake, what goes wrong.** Every new hire is locked out on day one with a message that blames the connection; 'Try again' repeats the refusal for ever.

**Question for you.** How should a new staff member confirm their email before first use?

- (a) The console sends a confirmation link at sign-up and shows a 'Confirm your email' step
- (b) They use 'Forgot password?' (admin tells them), and the console explains this
- (c) Add Google sign-in (bigger change, outside the UI layer)

<details><summary>Technical</summary>

- Where: `firestore.rules:26`; `lib/features/admin/admin_screen.dart:230`; `lib/features/admin/admin_staff.dart:40`; `server/app.js:740`
- Related: G01, G01-P1, FC B1
- Merged from: G01 `firestore.rules:26`

</details>

### BF-52. Re-creating a staff login that already exists shows a password that does not work

**What the console does today.** `createAuthAccount` returns success when the email already has a login, so the staff record is saved and a new temporary password is shown although it was never applied (admin_staff.dart:46).

**Why it may be a mistake, or may be intended.** Intended so an existing login can be given access again by a staff record. Combined with 'delete user leaves the login', it hands out wrong credentials.

**If it is a mistake, what goes wrong.** An admin re-adds a former employee, sends them the shown password, and they cannot sign in.

**Question for you.** When the email already has a login, should the 'User created' box say 'This person already has a password; send them a reset link' instead of showing a new password?

- (a) Yes
- (b) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_staff.dart:46`
- Related: G14, G14-P1, FC B2
- Merged from: G14 `lib/features/admin/admin_staff.dart:46`

</details>

### BF-53. Some sections are given by department, not by permission ticks

**What the console does today.** The 16 ACCOUNTING sections need department = Accounts and accounts.view (or the owner) (admin_dashboard.dart:111). 'WhatsApp Templates', 'Twilio / WhatsApp Setup', 'Email & AI Setup', 'System Logs' and 'Settings' are for the two owner addresses only (87). 'Services & Rates' goes by department (Visa, Hotels, Ticketing, Transport, owner) and 'Visas' by department (Visa, owner) (91). 'Vendor WA Templates' is open to anyone with procurement.manage while 'WhatsApp Templates' is owner-only (237-238).

**Why it may be a mistake, or may be intended.** Each gate follows the database rules, per the comments. But a person with the 'System Admin' role holds every permission and still cannot open Settings or Accounting, and Umrah or Tours staff cannot be given 'Services & Rates' however their ticks are set.

**If it is a mistake, what goes wrong.** An admin ticks a permission for a person, the person still cannot see the section, and nobody can tell why.

**Question for you.** Should these department-only sections stay department-only?

- (a) Yes; the permission editor should show which sections a tick cannot open
- (b) No: move them to permission ticks (needs database rule changes, outside the UI layer)

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_dashboard.dart:111`; `lib/features/admin/admin_dashboard.dart:87`; `lib/features/admin/admin_dashboard.dart:91`; `lib/features/admin/admin_dashboard.dart:237`; `lib/features/admin/admin_dashboard.dart:238`; `firestore.rules:595`
- Related: G01, G07
- Merged from: G01 `lib/features/admin/admin_dashboard.dart:111`; G01 `lib/features/admin/admin_dashboard.dart:87`; G01 `lib/features/admin/admin_dashboard.dart:91`; G01 `lib/features/admin/admin_dashboard.dart:237`; G07 `lib/features/admin/admin_dashboard.dart:238`

</details>

### BF-54. Buttons are shown to people whom the database will then refuse

**What the console does today.** Tax & Charges and Document Branding are in every Accounts user's sidebar but open only for the owner, with a lock that says 'Accounts Admin only' (admin_finance_saas.dart:39, 658-662). 'Accounts Pulse' is offered to the System Admin role, which the ledger rules refuse (admin_dashboard_home.dart:393; firestore.rules:641-647). Leads 'Delete' is offered to Accounts overseers but the rules allow the owner only (admin_leads.dart:599). 'Cancel booking' shows for bookings.cancel alone, while the rule needs bookings.update too (booking_detail.dart:120; firestore.rules:915). 'Pause' / 'Resume' on Central Leads and Booking Data are offered with crm.edit but write a setting only the owner may write (admin_hotel_desk.dart:749-753, 897-901; firestore.rules:834). 'Open voucher' is shown without the two voucher rights, which the server checks (admin_hotel_desk.dart:4341; server/app.js:926-927), and a test pins it visible (tool/rules/voucherperm.test.mjs:96-98).

**Why it may be a mistake, or may be intended.** Some may be meant to let the database be the single gate; some are leftovers.

**If it is a mistake, what goes wrong.** Staff press a button, get a silent failure or a raw permission error, and conclude the console is broken; in the bookings case a cancellation they believe they made never happened.

**Question for you.** Should the console hide (or grey out with the reason) any action the person's rights will be refused for?

- (a) Yes, for all of these
- (b) Yes, except the ones you name in your note
- (c) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_finance_saas.dart:658`; `lib/features/admin/admin_dashboard_home.dart:393`; `lib/features/admin/admin_leads.dart:599`; `firestore.rules:915`; `lib/features/admin/admin_hotel_desk.dart:2238`; `lib/features/admin/admin_hotel_desk.dart:4341`; `firestore.rules:834`; `server/app.js:926`; `tool/rules/voucherperm.test.mjs:96`
- Related: G11, G02, G12, G08, G05, G06, G02-P45, G06-P17, G06-P19, G06-P81, G08-P6, G11-P8, FC A14
- Merged from: G11 `lib/features/admin/admin_finance_saas.dart:658`; G02 `lib/features/admin/admin_dashboard_home.dart:393`; G12 `lib/features/admin/admin_leads.dart:599`; G08 `firestore.rules:915`; G05 `lib/features/admin/admin_hotel_desk.dart:2238`; G06 `lib/features/admin/admin_hotel_desk.dart:4341`

</details>

### BF-55. Many permission ticks change nothing

**What the console does today.** Seven of the 14 finance permissions in Finance Users are checked by no screen and no rule: 'view', 'invoice', 'reports', 'coa', 'costingView', 'edit', 'users' (finance_models.dart:483). The others are enforced only by hiding buttons; the database lets every Accounts member write accounts, parties and booking files (firestore.rules:648-655, 760-762); only 'approve' and 'void' are enforced by the server. A 'Posting User' without 'reports' still sees P&L (admin_finance.dart:3067); 'journal' is not checked on 'New Voucher › Journal' (489); 'export' is checked on two exports but not on ledgers and reports (2060, 3040, 3581); File Costing ignores 'costing' (2345); the voucher form creates parties without 'parties' (1070). The 'Account enabled' switch is saved but never read (admin_finance_saas.dart:1453). 'Finance Manager' and 'Accounts Admin' grant the same rights (1373). In User Management, 'notifications.view' is in every default but the bell ignores it (permissions.dart:353).

**Why it may be a mistake, or may be intended.** Some may be meant ('statements are routine', 'never block posting'); together they mean the permission screen promises controls that do not exist.

**If it is a mistake, what goes wrong.** The owner sets an accountant to 'View Only' and believes they cannot post or see costs; they can. A 'DISABLED' finance user keeps working.

**Question for you.** For the permission screens, which do you want?

- (a) Show only the ticks that really work, and list the rest as 'not enforced yet'
- (b) Make every tick work (screen checks now; server checks are a separate backend job)
- (c) Leave as is

<details><summary>Technical</summary>

- Where: `lib/data/models/permissions.dart:353`; `lib/data/models/finance_models.dart:483`; `lib/features/admin/admin_finance.dart:2804`; `lib/features/admin/admin_finance.dart:489`; `lib/features/admin/admin_finance.dart:2060`; `lib/features/admin/admin_finance.dart:3067`; `lib/features/admin/admin_finance.dart:2345`; `lib/features/admin/admin_finance.dart:1070`; `lib/features/admin/admin_finance_saas.dart:1453`; `lib/features/admin/admin_finance_saas.dart:1373`; `firestore.rules:648`
- Related: G01, G11, G10, G10-P25, G10-P61, G11-P42, G11-P46, G11-P62, FC A16
- Merged from: G01 `lib/data/models/permissions.dart:353`; G11 `lib/data/models/finance_models.dart:483`; G10 `lib/features/admin/admin_finance.dart:2804`; G10 `lib/features/admin/admin_finance.dart:489`; G10 `lib/features/admin/admin_finance.dart:2060`; G10 `lib/features/admin/admin_finance.dart:3067`; G10 `lib/features/admin/admin_finance.dart:2345`; G10 `lib/features/admin/admin_finance.dart:1070`; G11 `lib/features/admin/admin_finance_saas.dart:1453`; G11 `lib/features/admin/admin_finance_saas.dart:1373`

</details>

### BF-56. Accounts staff with no Finance Users record get full finance rights

**What the console does today.** The Finance Users help text says Accounts staff without a record get full finance access; `finPermsProvider` returns full admin when there is no record or while the list loads (admin_providers.dart:104-123; admin_finance_saas.dart:1306).

**Why it may be a mistake, or may be intended.** Documented as the deliberate 'first hire' bridge in firestore.rules. It is a security-relevant default.

**If it is a mistake, what goes wrong.** An owner who never visits Finance Users has no separation of duties: every accountant can approve, void and change the chart of accounts.

**Question for you.** Should a new Accounts member start with limited finance rights until the owner sets them?

- (a) Yes: start as 'Posting User' (or another preset the owner names)
- (b) No: keep full rights by default

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_finance_saas.dart:1306`; `lib/features/admin/admin_providers.dart:104`
- Related: G11, G11-P44, FC A16
- Merged from: G11 `lib/features/admin/admin_finance_saas.dart:1306`

</details>

### BF-57. Who sees company-wide sales and money figures

**What the console does today.** Accounts staff see every department's leads on their home screen (admin_dashboard_home.dart:49). 'Staff performance' (each colleague's leads, wins and win-rate bar) is shown to every staff login, narrowed to their department (410); its comment calls it 'the Main Admin's view' (400-401). CRM Insights is never narrowed: anyone with crm.insights sees every department's 'Won (PKR)' and 'Pipeline (PKR)' (admin_crm_insights.dart:46). On Invoices & Receipts the 'Outstanding' and 'Collected' tiles sum all loaded documents while the table shows only the user's department (admin_invoices.dart:147); the department filter runs on the device after every department's invoices are loaded (117).

**Why it may be a mistake, or may be intended.** Some may be intended (Accounts chase payments everywhere; agents see company progress). Whether ordinary staff should see colleagues' win rates and company totals is a management decision.

**If it is a mistake, what goes wrong.** A Umrah agent sees company-wide outstanding money and colleagues' sales; the tiles disagree with the list beneath them.

**Question for you.** Should ordinary staff see only their own department's money figures and not colleagues' performance?

- (a) Yes: own department only, performance for managers and owner
- (b) Department totals yes, colleagues' performance no
- (c) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_dashboard_home.dart:49`; `lib/features/admin/admin_dashboard_home.dart:410`; `lib/features/admin/admin_crm_insights.dart:46`; `lib/features/admin/admin_invoices.dart:147`; `lib/features/admin/admin_invoices.dart:117`
- Related: G02, G11, G11-P11
- Merged from: G02 `lib/features/admin/admin_dashboard_home.dart:49`; G02 `lib/features/admin/admin_dashboard_home.dart:410`; G02 `lib/features/admin/admin_crm_insights.dart:46`; G11 `lib/features/admin/admin_invoices.dart:147`; G11 `lib/features/admin/admin_invoices.dart:117`

</details>

### BF-58. Who sees other agents' quotations

**What the console does today.** 'Quotations' is shown to every signed-in staff member, after 'Dashboard' (owner order of 2026-10-30, admin_dashboard.dart:479). On the Quotations tab staff see their own, by comparing the row's 'prepared by' text with their display name after the whole list is downloaded (admin_quotation_list.dart:176; quotation_adapter.dart:924-927). The BOOKINGS tab and the voucher picker list every booking and confirmed quotation to everyone (admin_quotation_bookings.dart:225, 486-494), and 'Open quotation' opens anyone's quotation with prices (251-266).

**Why it may be a mistake, or may be intended.** Operations may need all bookings. The 'own quotations' rule is enforced on screen only, by name.

**If it is a mistake, what goes wrong.** An agent who cannot see a colleague's quotation on one tab opens it, with prices, from the next tab; a renamed agent, or two agents with the same name, see the wrong list.

**Question for you.** Should staff be able to open other agents' quotations from the bookings tab?

- (a) Yes: operations need it (as today)
- (b) View the booking only; opening the priced quotation needs a manager
- (c) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_dashboard.dart:479`; `lib/features/admin/quotation/admin_quotation_list.dart:176`; `lib/features/admin/quotation/admin_quotation_bookings.dart:225`; `lib/features/admin/quotation/quotation_adapter.dart:924`
- Related: G01, G04, G04-P22
- Merged from: G01 `lib/features/admin/admin_dashboard.dart:479`; G04 `lib/features/admin/quotation/admin_quotation_list.dart:176`; G04 `lib/features/admin/quotation/admin_quotation_bookings.dart:225`

</details>

### BF-59. Supplier cost is hidden by department in one place and by permission in another

**What the console does today.** In the Booking CRM, cost and margin show only to Accounts, the owner / System Admin and anyone given accounts.costing (booking_providers.dart:206), pinned by tests. In Group Tickets, cost price shows to the owner or Accounts by department only, not by a permission (admin_group_tickets.dart:54), while the import template offers a 'Cost price' column to everyone (406).

**Why it may be a mistake, or may be intended.** Both are deliberate secrecy rules; they use different tests.

**If it is a mistake, what goes wrong.** A sales manager given accounts.costing sees cost in bookings but not in group tickets; an agent can type a cost through the import.

**Question for you.** Should both screens use the same rule (Accounts, owner, or the costing permission)?

- (a) Yes
- (b) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/booking_providers.dart:206`; `lib/features/admin/admin_group_tickets.dart:54`
- Related: G08, G13
- Merged from: G08 `lib/features/admin/booking_providers.dart:206`; G13 `lib/features/admin/admin_group_tickets.dart:54`

</details>

### BF-60. A System Admin reads every department's notifications

**What the console does today.** The owner and anyone with the System Admin role see every department's notifications; other staff see their own, their department's, or unaddressed ones (notifications.dart:76; matches firestore.rules:563-571).

**Why it may be a mistake, or may be intended.** Matches the server rule.

**If it is a mistake, what goes wrong.** A System Admin in Sales reads Accounts alerts that may contain customer payments.

**Question for you.** Is that intended?

- (a) Yes
- (b) No: System Admin sees only their department

<details><summary>Technical</summary>

- Where: `lib/data/notifications.dart:76`; `firestore.rules:563`
- Related: G01
- Merged from: G01 `lib/data/notifications.dart:76`

</details>

### BF-61. The daily work report shows entries with no department to every department

**What the console does today.** 'Daily work report' for a department user shows that department's entries plus every entry with a blank department (admin_dashboard_home.dart:571). The comment above says a visa operator must not read other departments' day.

**Why it may be a mistake, or may be intended.** Blank-department entries may be meant as company-wide.

**If it is a mistake, what goes wrong.** Entries that carry customer names but no department are visible to every department.

**Question for you.** Should entries with no department be shown to everyone?

- (a) Yes (company-wide)
- (b) No: only to the owner

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_dashboard_home.dart:571`
- Related: G02, G02-P16
- Merged from: G02 `lib/features/admin/admin_dashboard_home.dart:571`

</details>

### BF-62. The two owner accounts are written into the code

**What the console does today.** The two owner addresses get a made-up staff record named 'CEO' or 'Super Admin' without reading the database (admin_providers.dart:55), so the forced password change, the enabled switch and personal details never apply to them. The same two addresses are written into firestore.rules:32-35.

**Why it may be a mistake, or may be intended.** Deliberate pairing with the rules.

**If it is a mistake, what goes wrong.** The owner's phone number is unknown to the console (see the notifications flag), and the owner accounts cannot be suspended from the console.

**Question for you.** Keep the owner accounts fixed in code?

- (a) Yes
- (b) No (needs rules and server change)

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_providers.dart:55`; `firestore.rules:32`
- Related: G01
- Merged from: G01 `lib/features/admin/admin_providers.dart:55`

</details>

### BF-63. Staff password rule: 8 characters, may equal the temporary password

**What the console does today.** The forced new password only has to be 8 characters and match its confirmation; it may equal the temporary password (admin_screen.dart:647).

**Why it may be a mistake, or may be intended.** Password policy is a business decision.

**If it is a mistake, what goes wrong.** Staff keep the temporary password the admin chose; anyone who saw it can sign in to a system holding passports and payments.

**Question for you.** Should the new password be required to differ from the temporary one?

- (a) Yes
- (b) Yes, and require a number or symbol
- (c) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_screen.dart:647`
- Related: G01
- Merged from: G01 `lib/features/admin/admin_screen.dart:647`

</details>

### BF-64. A new package goes live on the website without the 'publish' right

**What the console does today.** A new package is saved switched on (`enabled: true`, admin_packages.dart:756), and the create rule does not check packages.publish (firestore.rules:136). For existing packages, showing or hiding needs packages.publish.

**Why it may be a mistake, or may be intended.** Publishing is a separate permission for existing packages, so this looks like a gap.

**If it is a mistake, what goes wrong.** A junior with 'create' but not 'publish' puts an unchecked package with a wrong price on the live site.

**Question for you.** Should a new package start hidden unless its creator has 'publish'?

- (a) Yes
- (b) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_packages.dart:756`; `firestore.rules:136`
- Related: G13, G13-P4
- Merged from: G13 `lib/features/admin/admin_packages.dart:756`

</details>

### BF-65. The supplier sheet token is sent from the browser in a test link

**What the console does today.** The row icon 'Test connection' reads the shared sheet token from settings/integrations in the browser and sends it as part of the address to the supplier's Apps Script (admin_hotel_desk.dart:5861). Elsewhere the file treats sheet addresses and tokens as credentials (5831-5834).

**Why it may be a mistake, or may be intended.** May be an accepted trade-off for a quick test. The vendor form's own notes say verification moved to the server (6469-6475).

**If it is a mistake, what goes wrong.** The token appears in browser history and network logs; anyone who gets it can write to supplier sheets.

**Question for you.** Should 'Test connection' go through the server like the vendor form's test?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:5861`
- Related: G06, G06-P48
- Merged from: G06 `lib/features/admin/admin_hotel_desk.dart:5861`

</details>

### BF-66. Any editor can mark a supplier's WhatsApp as verified without a code

**What the console does today.** 'Mark verified' sets the vendor's WhatsApp as verified with no code sent; 'Clear' removes it (admin_hotel_desk.dart:7497). The comment says this is deliberate for suppliers staff talk to daily, and that verification is not a gate on sending (7452-7455).

**Why it may be a mistake, or may be intended.** Stated as intended.

**If it is a mistake, what goes wrong.** Small, since sending is not gated on it; the 'verified' badge may be trusted more than it deserves.

**Question for you.** Keep 'Mark verified' as a manual tick?

- (a) Yes
- (b) No: remove the badge

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:7497`
- Related: G06
- Merged from: G06 `lib/features/admin/admin_hotel_desk.dart:7497`

</details>

### BF-67. Staff screen rules that look odd but are intended

**What the console does today.** Department admins see only their own department's users (admin_staff.dart:88). 'Create test users (dev)' uses a shared password and exists only in debug builds (450, 153). Saving a user adds prerequisite rights and sets `permsConfigured: true` even for an empty set (887), pinned by test/permission_prereq_test.dart and test/permissions_test.dart:202. On Google Sheets, people with only 'sync' rights may pause an importer (admin_sheets.dart:44, 379-381), pinned by tool/rules/apigates.test.mjs:84-93.

**Why it may be a mistake, or may be intended.** All four are stated as deliberate in code and pinned by tests.

**If it is a mistake, what goes wrong.** Low. Listed so the redesign keeps them.

**Question for you.** Keep all four as they are?

- (a) Yes
- (b) No: discuss

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_staff.dart:88`; `lib/features/admin/admin_staff.dart:450`; `lib/features/admin/admin_staff.dart:887`; `lib/features/admin/admin_sheets.dart:44`; `test/permission_prereq_test.dart:1`; `test/permissions_test.dart:202`; `tool/rules/apigates.test.mjs:84`
- Related: G14
- Merged from: G14 `lib/features/admin/admin_staff.dart:88`; G14 `lib/features/admin/admin_staff.dart:450`; G14 `lib/features/admin/admin_staff.dart:887`; G14 `lib/features/admin/admin_sheets.dart:44`

</details>

### BF-68. The quotation autosave is tied to the staff member's display name on one computer

**What the console does today.** The autosave slot is keyed by the staff member's display name in lower case, one slot per name, in this browser only; an edit of a saved quotation is never autosaved (quotation_draft_store.dart:68, 11-14).

**Why it may be a mistake, or may be intended.** Single slot and new-quotations-only are documented design choices.

**If it is a mistake, what goes wrong.** Two agents with the same display name on a shared office computer overwrite each other's draft; an agent renamed by the admin loses theirs; edits to a saved quotation are lost if the tab closes.

**Question for you.** Should the autosave be tied to the staff login (email) instead of the display name, and also cover edits of saved quotations?

- (a) Login only
- (b) Login, and cover edits too
- (c) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/quotation_draft_store.dart:68`; `test/quotation_phase2_test.dart:172`
- Related: G03
- Merged from: G03 `lib/features/admin/quotation/quotation_draft_store.dart:68`

</details>

### BF-69. Several fields typed in the quotation builder are never saved

**What the console does today.** The save body (`QuotationDraft.toJson()`, quotation_adapter.dart:235) carries no remarks, document title, agent or agency, agent code, validity or language. The builder collects all of them and requires the agent pair before a B2B quotation can be saved (document_wiring.dart:165-172). Only the PDF built on this computer sees the title and (Simple theme) the remarks; the agent pair is printed by no PDF. The server, finding no agent, records the customer's name as the agent (functions/quotation-native.js:795). The autosave keeps them in the browser only (quotation_draft_store.dart:85).

**Why it may be a mistake, or may be intended.** The save body is a backend contract and must not change in the redesign. They may be meant as PDF-only fields.

**If it is a mistake, what goes wrong.** An agent types the B2B agent details and remarks, saves, and reopens the next day to find them empty; the stored PDF and the server's record name the customer as the agent.

**Question for you.** For remarks, document title and B2B agent details:

- (a) Mark them on screen as 'PDF only, not saved' (no contract change)
- (b) Store them with the quotation (backend contract change, separate approval)

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/quotation_adapter.dart:235`; `lib/features/admin/quotation/document/document_wiring.dart:165`; `functions/quotation-native.js:795`
- Related: G03
- Merged from: G03 `lib/features/admin/quotation/quotation_adapter.dart:235`

</details>

### BF-70. Two staff editing one booking overwrite each other

**What the console does today.** Every booking edit writes the whole booking (all tasks and services) from the copy in that browser, with merge (booking_repo.dart:134). Saving the service dialog builds a new service from the form; supplierId and the time-zone label are not carried over, and any stored field the form does not show is dropped (booking_detail.dart:1150).

**Why it may be a mistake, or may be intended.** Possibly accepted for a small desk. supplierId is unused and the time zone is always PKT today, so nothing is lost yet.

**If it is a mistake, what goes wrong.** Two staff tick different tasks on one booking; the last save wins and the other person's work disappears without a message.

**Question for you.** Is it acceptable that the last person to save a booking wins?

- (a) No: warn 'changed by <name> since you opened it' (developer to design)
- (b) Yes, accepted

<details><summary>Technical</summary>

- Where: `lib/features/admin/booking_repo.dart:134`; `lib/features/admin/booking_detail.dart:1150`
- Related: G08
- Merged from: G08 `lib/features/admin/booking_repo.dart:134`; G08 `lib/features/admin/booking_detail.dart:1150`

</details>

### BF-71. Deleting a request or a category leaves records behind

**What the console does today.** Deleting a procurement request removes the request, its documents, public status, delivery record and quotes, but not its private costing record (written at admin_hotel_desk.dart:5212) or its vendor messages (3796). Deleting a category or service in Services & Rates deletes only that record; its services or rates keep pointing at it (admin_services_cms.dart:598).

**Why it may be a mistake, or may be intended.** The costing record may be kept on purpose as a finance record. Nothing in the screens can re-attach orphaned services.

**If it is a mistake, what goes wrong.** Orphaned supplier costs and margins stay in the database with no request; orphaned rates may still appear on any public page that does not check their parent.

**Question for you.** When a request or category is deleted, should its dependent records go too?

- (a) Yes, delete them (after a confirmation that lists them)
- (b) Keep the costing record only; delete the rest
- (c) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:3796`; `lib/features/admin/admin_services_cms.dart:598`
- Related: G05, G13, G13-P10, G13-P35
- Merged from: G05 `lib/features/admin/admin_hotel_desk.dart:3796`; G13 `lib/features/admin/admin_services_cms.dart:598`

</details>

### BF-72. A deleted supplier can come back from the old supplier list

**What the console does today.** Deleting a vendor removes only the `vendors` record (admin_hotel_desk.dart:5954). If the same supplier is still in the old `hotelVendors` list, the VENDORS tab banner counts it as 'still in the old list' and 'Move them across' recreates it (5621-5624; admin_providers.dart:590-599).

**Why it may be a mistake, or may be intended.** Probably an oversight from the migration.

**If it is a mistake, what goes wrong.** A supplier removed for poor service is brought back by the next 'Move them across' and starts receiving requests.

**Question for you.** Should deleting a supplier also remove it from the old list?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:5954`; `lib/features/admin/admin_providers.dart:590`
- Related: G06, G06-P50
- Merged from: G06 `lib/features/admin/admin_hotel_desk.dart:5954`

</details>

### BF-73. 'Reset to defaults' on a visa deletes it entirely when there is no built-in version

**What the console does today.** 'Reset to defaults' deletes the visas/{slug} record (admin_visas.dart:242). For a visa that has no built-in entry, this removes the visa completely.

**Why it may be a mistake, or may be intended.** Override-by-slug is a deliberate design (cms_providers.dart:103). The same button means 'restore' or 'delete' depending on the visa.

**If it is a mistake, what goes wrong.** An editor resets a visa added by staff and it disappears from the website.

**Question for you.** For a visa with no built-in version, should the button say 'Delete visa' instead?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_visas.dart:242`
- Related: G13, G13-P26
- Merged from: G13 `lib/features/admin/admin_visas.dart:242`

</details>

### BF-74. 'Sync website content' re-creates sample group tickets

**What the console does today.** 'Sync website content' / 'Import website content' seeds sample group tickets (40 seats, status 'available', placeholder note) whenever the group ticket list is empty (seed_frontend_data.dart:120).

**Why it may be a mistake, or may be intended.** The seed is idempotent and meant for first setup.

**If it is a mistake, what goes wrong.** After a season's tickets are all deleted, one click from an unrelated screen creates sample fares in a list anyone can read (firestore.rules:209), which may show as bookable.

**Question for you.** Should the seed skip group tickets after first setup?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/data/seed_frontend_data.dart:120`; `firestore.rules:209`
- Related: G02, G13
- Merged from: G02 `lib/data/seed_frontend_data.dart:120`; G13 `lib/data/seed_frontend_data.dart:120`

</details>

### BF-75. The Saudi campaign seed publishes at once and wipes counters, routing and dates

**What the console does today.** The Saudi seed writes status 'published' straight away (both draft and published = saudiPromoSeed), sets views, WhatsApp clicks and leads to 0 and writes an unconfigured routing record, all with merge (admin_marketing.dart:570); it also writes start and end dates as empty (583; marketing_page.dart:200-201). Publishing 'saudi-promo-tickets' with an empty draft publishes the built-in seed (405).

**Why it may be a mistake, or may be intended.** Meant for first-run only. The comment says merge never overwrites configured routing, but the written fields do overwrite.

**If it is a mistake, what goes wrong.** Pressing the seed again on a live campaign resets its counters and supplier routing and clears its visibility window, with one unconfirmed click.

**Question for you.** Should the seed refuse to run when the campaign already exists?

- (a) Yes
- (b) Ask first and say what will be reset
- (c) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_marketing.dart:570`; `lib/features/admin/admin_marketing.dart:405`; `lib/features/admin/admin_marketing.dart:583`; `tool/rules/campaignlead.test.mjs:1`
- Related: G12, G12-P19
- Merged from: G12 `lib/features/admin/admin_marketing.dart:570`; G12 `lib/features/admin/admin_marketing.dart:405`; G12 `lib/features/admin/admin_marketing.dart:583`

</details>

### BF-76. Resetting the notification matrix and then changing one event keeps the old settings

**What the console does today.** 'Reset all to defaults' empties the local list of overrides; Save then writes the remaining overrides with merge (admin_notify_matrix.dart:160; admin_providers.dart:1888). An empty list replaces the stored one; a non-empty list only adds or changes the events it names.

**Why it may be a mistake, or may be intended.** The stored shape must not change; the effect looks unintended.

**If it is a mistake, what goes wrong.** The owner resets everything, turns one event back on, saves, and every old override is still in force.

**Question for you.** May the redesign make 'Reset all' clear every stored override (same stored shape)?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_notify_matrix.dart:160`
- Related: G07, G07-P82, G07-P93
- Merged from: G07 `lib/features/admin/admin_notify_matrix.dart:160`

</details>

### BF-77. Supplier messaging credentials: rotating, cancelling and blank boxes

**What the console does today.** 'Generate new token' changes the token at once on the server (vendor_pipeline_dialogs.dart:568); suppliers are marked as needing the new token only on a later 'Save' (751-764), in one batch read of every supplier, outside the error handling (756). A blank 'Sheet token' or Gateway URL never overwrites the stored value, but the master sheet address is written as typed, blank included (785); after a failed load the guard protects nothing (779-782).

**Why it may be a mistake, or may be intended.** Atomic rotation is intended. The flagging step and the unguarded master sheet look misplaced.

**If it is a mistake, what goes wrong.** An owner rotates the token, presses Cancel, and every supplier sheet stops working with nobody told; a blank form wipes the master sheet address.

**Question for you.** May the redesign mark suppliers at the moment of rotation and guard the master sheet address like the token (no server change)?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/vendor_pipeline_dialogs.dart:568`; `lib/features/admin/vendor_pipeline_dialogs.dart:756`; `lib/features/admin/vendor_pipeline_dialogs.dart:785`
- Related: G07, G07-P19, G07-P20, G07-P21
- Merged from: G07 `lib/features/admin/vendor_pipeline_dialogs.dart:568`; G07 `lib/features/admin/vendor_pipeline_dialogs.dart:756`; G07 `lib/features/admin/vendor_pipeline_dialogs.dart:785`

</details>

### BF-78. Invoice and journal authors are not kept

**What the console does today.** Editing an invoice overwrites `createdBy` with the editor's email (admin_invoices.dart:1198). Compound journal lines are written without `createdBy` (admin_journal.dart:107).

**Why it may be a mistake, or may be intended.** 'Last edited by' may be intended for invoices.

**If it is a mistake, what goes wrong.** Nobody can tell who raised an invoice once it has been edited, or who posted a journal.

**Question for you.** Should the original author be kept, with 'last edited by' recorded separately?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_invoices.dart:1198`; `lib/features/admin/admin_journal.dart:107`
- Related: G11
- Merged from: G11 `lib/features/admin/admin_invoices.dart:1198`

</details>

### BF-79. Totals count only the newest 250, 300 or 400 records

**What the console does today.** Leads load the newest 250 inquiries and 250 bookings for everyone; Leads & CRM widens this by 250 by itself up to 1,000 for a department user (admin_providers.dart:205; admin_leads.dart:297-303). The Dashboard uses the same window with no reach-back (admin_dashboard_home.dart:53). The Booking CRM holds the 300 most recently updated bookings (booking_providers.dart:31); reports use those 300 and the newest 250 invoices (booking_reports_panel.dart:68-70). The 'Load older' button compares the department count with 300, so department users rarely see it (admin_booking_crm.dart:437-438).

**Why it may be a mistake, or may be intended.** A performance and database-cost trade-off, stated in code. It makes totals partial without saying so.

**If it is a mistake, what goes wrong.** 'Total leads' and 'Converted' are wrong on a busy month; a booking made months ago and not touched since is missing from the list on the day the customer travels; a booking whose invoice is outside the window shows 0 received.

**Question for you.** Should every total that counts a partial window say so on screen ('of the newest 300')?

- (a) Yes, and add a 'Load all' for reports
- (b) Yes, wording only
- (c) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_providers.dart:205`; `lib/features/admin/admin_dashboard_home.dart:53`; `lib/features/admin/admin_leads.dart:297`; `lib/features/admin/booking_providers.dart:31`; `lib/features/admin/booking_reports_panel.dart:68-70`; `lib/features/admin/admin_booking_crm.dart:437-438`; `lib/features/admin/admin_hotel_desk.dart:2460`
- Related: G02, G12, G08, G09, G09-P15
- Merged from: G02 `lib/features/admin/admin_providers.dart:205`; G02 `lib/features/admin/admin_dashboard_home.dart:53`; G12 `lib/features/admin/admin_leads.dart:297`; G08 `lib/features/admin/booking_providers.dart:31`; G09 `lib/features/admin/booking_reports_panel.dart:68-70`; G09 `lib/features/admin/admin_booking_crm.dart:437-438`

</details>

### BF-80. Quotations with missing data are hidden from the list

**What the console does today.** Bookings without both a take-off and a return date are skipped; quotations with an unknown type, client type or status, or no date, are skipped too (quotation_adapter.dart:1367, 1269-1300). The skipped counts are kept but never shown.

**Why it may be a mistake, or may be intended.** The stated rule is 'skipped, never invented'.

**If it is a mistake, what goes wrong.** A quotation saved in Sheets with a typo in its status never appears in the console; the agent thinks it was lost.

**Question for you.** Should the list show 'N records could not be shown' with a way to see them?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/quotation_adapter.dart:1367`
- Related: G04
- Merged from: G04 `lib/features/admin/quotation/quotation_adapter.dart:1367`

</details>

## Statuses

### BF-81. Saving someone else's quotation moves it into the saver's name and back to 'Draft'

**What the console does today.** The builder's save never sends a status, so every save carries the default 'Draft' (quotation_adapter.dart:199), and 'prepared by' is always the person pressing Save (admin_quotation_builder.dart:606-620). The server takes these values first (functions/quotation-native.js:322-323). The list shows staff only rows whose 'prepared by' is their name (admin_quotation_list.dart:176, 245-246). 'Open quotation' from the bookings tab also hands the builder the viewer's name as preparer (admin_quotation_bookings.dart:262).

**Why it may be a mistake, or may be intended.** 'The last person to save owns it' may be intended, and if every save is a new quotation (BF-01) it does less harm. It looks wrong if saves are meant to update the original.

**If it is a mistake, what goes wrong.** A manager corrects an agent's Confirmed quotation: it now shows 'Draft', moves to the manager's name, and disappears from the agent's own list.

**Question for you.** When someone corrects another agent's quotation, whose name and which status should it keep?

- (a) Keep the original agent and the current status
- (b) Move to whoever saved it, keep the status
- (c) As today (saver's name, Draft)

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/admin_quotation_builder.dart:606`; `lib/features/admin/quotation/admin_quotation_list.dart:245`; `lib/features/admin/quotation/admin_quotation_bookings.dart:262`; `functions/quotation-native.js:322`
- Related: G03, G04
- Merged from: G03 `lib/features/admin/quotation/admin_quotation_builder.dart:606`; G04 `lib/features/admin/quotation/admin_quotation_list.dart:245`; G04 `lib/features/admin/quotation/admin_quotation_bookings.dart:262`

</details>

### BF-82. A quotation's status can be set to anything, and 'Paid Closed' creates no booking

**What the console does today.** The status dropdown offers all nine statuses and sends whichever is chosen; the screen enforces no order (Draft straight to 'Paid Closed', 'Cancelled' back to 'Confirmed', 'Expired' by hand) (admin_quotation_builder.dart:2821). The server creates a booking for 'Confirmed', 'Partially Paid' and 'Fully Paid' (functions/quotation-native.js:486). 'Paid Closed' (admin_quotation_models.dart:72) is not in that list, so it creates no booking, while the console calls all four the 'confirmed family' (80) and the note says only 'A confirmed status creates the booking'.

**Why it may be a mistake, or may be intended.** Free movement may be intended, or the order may be checked on the server. The server is documented as copying the live sheet exactly. The status words are sent to the server and must not change.

**If it is a mistake, what goes wrong.** An agent moves a quotation straight to 'Paid Closed'; no booking number is created and no voucher can be issued; or a cancelled quotation is moved back to 'Confirmed' and a second booking appears.

**Question for you.** Should 'Paid Closed' create a booking like the other confirmed statuses, and should the console stop backwards moves (for example Cancelled to Confirmed)?

- (a) Yes to both (server change for the first)
- (b) Only stop backwards moves (screen only)
- (c) Only explain on screen which statuses create a booking
- (d) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/admin_quotation_builder.dart:2821`; `functions/quotation-native.js:486`; `lib/features/admin/quotation/admin_quotation_models.dart:72`
- Related: G03
- Merged from: G03 `lib/features/admin/quotation/admin_quotation_builder.dart:2821`; G03 `functions/quotation-native.js:486`

</details>

### BF-83. A procurement request's status can jump anywhere, and 'Set final rate' reopens a confirmed request

**What the console does today.** 'Move to:' offers Under review, Rate selected, Awaiting customer, Payment pending, Confirmed, Completed and Cancelled at all times; only Cancelled asks first (admin_hotel_desk.dart:4155). 'Rate selected' can be set without a rate, 'Confirmed' or 'Completed' without payment, and 'Completed' can go back to 'Under review'. Three delivery statuses are kept for the system (4148-4154). 'Set final rate' always moves the request to 'Rate selected' and overwrites the selling price, whatever the current status and with no permission check on screen (4087).

**Why it may be a mistake, or may be intended.** Freedom for the desk may be intended (a re-price). It means the customer's tracker can show a state the request has not reached.

**If it is a mistake, what goes wrong.** A customer whose booking is Confirmed sees their tracker go back to 'Rate selected' after a re-price; a request marked Completed without payment drops out of every 'needs attention' list.

**Question for you.** Should the desk be allowed to move a request backwards, or to Confirmed without payment?

- (a) Yes, as today
- (b) Allowed, but ask first and say what the customer will see
- (c) No: only forward, in order

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:4155`; `lib/features/admin/admin_hotel_desk.dart:4087`
- Related: G05, G06
- Merged from: G05 `lib/features/admin/admin_hotel_desk.dart:4155`; G06 `lib/features/admin/admin_hotel_desk.dart:4155`; G05 `lib/features/admin/admin_hotel_desk.dart:4087`

</details>

### BF-84. Booking stages never move except to 'Cancelled', and every new booking starts as 'Confirmed'

**What the console does today.** `BookingRepo.setStage` is the only way to move a booking between Confirmed, Processing, Ready for travel, Travelling, Travel completed, Completed and On hold, and nothing calls it (booking_repo.dart:142). Every booking is created with stage Confirmed, service 'On request', the creator as assignee and confirmed time = now (booking_quick_add.dart:641).

**Why it may be a mistake, or may be intended.** It reads as unfinished. But the booking alerts (functions/booking-alerts.js) and the sheet mirror key on stage, so adding a stage control changes what alerts fire. 'Confirmed by the customer, not yet by the supplier' is the stated meaning of a new booking.

**If it is a mistake, what goes wrong.** Every booking stays 'Confirmed' through travel and after the customer returns; nothing can be marked 'Travelling' or 'Completed', so lists never shrink.

**Question for you.** Should staff be able to move a booking through its stages?

- (a) Yes (and alerts will follow the stage)
- (b) Only 'Completed' by hand
- (c) No: keep stages as they are

<details><summary>Technical</summary>

- Where: `lib/features/admin/booking_repo.dart:142`; `lib/features/admin/booking_quick_add.dart:641`
- Related: G08
- Merged from: G08 `lib/features/admin/booking_repo.dart:142`; G08 `lib/features/admin/booking_quick_add.dart:641`

</details>

### BF-85. A cancelled booking stays fully editable

**What the console does today.** After cancellation, 'Add service', service edits, task ticks and 'Raise invoice' are all still offered, because the only check is bookings.update (booking_detail.dart:354). Only the voucher is refused, by the server (functions/booking-voucher.js:167).

**Why it may be a mistake, or may be intended.** A refund or penalty may still need recording, so it may be deliberate. Nothing on screen says the booking is closed apart from the CANCELLED pill.

**If it is a mistake, what goes wrong.** Staff add a service or raise an invoice on a cancelled booking by mistake and the customer is billed.

**Question for you.** Should a cancelled booking become read-only apart from 'Mark refund paid'?

- (a) Yes
- (b) Read-only except refunds, notes and documents
- (c) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/booking_detail.dart:354`; `functions/booking-voucher.js:167`
- Related: G08, G08-P33
- Merged from: G08 `lib/features/admin/booking_detail.dart:354`

</details>

### BF-86. A lead is marked 'Won' only when the booking is saved with 'Save & Open'

**What the console does today.** 'Convert to booking' marks the lead Won only after Add booking returns a booking, which happens only on 'Save & Open' (admin_leads.dart:1651, 1656). 'Save & New' or 'Save & Duplicate' followed by 'Done' creates the booking and leaves the lead open. The Won write is a second step; if it fails, the booking exists while the lead stays open. When a booking already exists for the same lead or request reference, `create()` returns it flagged `alreadyExisted` (booking_repo.dart:87) and the form ignores the flag, so later saves in a 'Save & New' sitting opened from a lead write nothing.

**Why it may be a mistake, or may be intended.** The rule 'a lead converts once, and becomes Won through its own method' is sound; two of the three exits skip it.

**If it is a mistake, what goes wrong.** Converted leads stay open and keep appearing in follow-ups; conversion figures understate sales.

**Question for you.** Should every save from 'Convert to booking' mark the lead Won?

- (a) Yes
- (b) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_leads.dart:1651`; `lib/features/admin/admin_leads.dart:1656`; `lib/features/admin/booking_repo.dart:87`
- Related: G08, G12, G08-P8, G08-P60, G12-P42
- Merged from: G08 `lib/features/admin/admin_leads.dart:1651`; G12 `lib/features/admin/admin_leads.dart:1656`; G08 `lib/features/admin/booking_repo.dart:87`

</details>

### BF-87. A cancelled booking still gets a numbered voucher stamped CANCELLED

**What the console does today.** The voucher form says 'Vouchers are price-free with an APPROVED stamp' (admin_quotation_bookings.dart:617). The server stamps the voucher CANCELLED when the booking is cancelled, and refuses a booking that is neither confirmed nor cancelled (functions/quotation-native.js:1396-1404).

**Why it may be a mistake, or may be intended.** Written as a rule ('a cancelled booking prints a CANCELLED voucher'); the sentence on screen is then not always true.

**If it is a mistake, what goes wrong.** Small: staff are surprised by a CANCELLED voucher, or send one to a hotel by mistake.

**Question for you.** Keep cancelled vouchers (and change the sentence on screen)?

- (a) Yes
- (b) No: refuse vouchers for cancelled bookings (server change)

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/admin_quotation_bookings.dart:617`
- Related: G04, G04-P34
- Merged from: G04 `lib/features/admin/quotation/admin_quotation_bookings.dart:617`

</details>

### BF-88. Status filters and colours group things differently from what the words say

**What the console does today.** On the Procurement Desk the 'Completed' filter includes cancelled requests; 'Approved' covers Rate selected up to Confirmed; 'Open' stops before Quotations received (admin_hotel_desk.dart:561). The desk's status pills are red for Cancelled, green for Completed and Confirmed, and the same gold for the ten other statuses (3827). In the quotation list, Partially Paid shares a colour with Sent, and Cancelled is a quieter grey than Expired's red (admin_quotation_list.dart:203; decision written at 191-202).

**Why it may be a mistake, or may be intended.** 'Completed' may mean 'done' to the desk; the quotation colours are a written decision.

**If it is a mistake, what goes wrong.** A manager filters 'Completed' to count finished sales and includes cancellations; ten different desk states look identical.

**Question for you.** May the redesign split 'Completed' and 'Cancelled' into two filters and give each working status its own colour (no change to stored statuses)?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:561`; `lib/features/admin/admin_hotel_desk.dart:3827`; `lib/features/admin/quotation/admin_quotation_list.dart:203`
- Related: G05, G04, G05-P16
- Merged from: G05 `lib/features/admin/admin_hotel_desk.dart:561`; G05 `lib/features/admin/admin_hotel_desk.dart:3827`; G04 `lib/features/admin/quotation/admin_quotation_list.dart:203`

</details>

### BF-89. Quotation KPI cards count some quotations twice

**What the console does today.** 'Sent to customer' counts Sent plus Follow-up; 'Follow-up needed' counts Follow-up again; 'Confirmed' counts Confirmed, Partially Paid, Fully Paid and Paid Closed. Tapping a card filters by one status only (admin_quotation_list.dart:631). test/quotation_phase2_test.dart:479-480 records 'Sent 2 (sent+followUp)' as intended.

**Why it may be a mistake, or may be intended.** Intended and test-pinned; but the tap shows fewer rows than the card counts.

**If it is a mistake, what goes wrong.** Low: an agent taps 'Sent to customer: 5' and sees 3 rows.

**Question for you.** Keep the counts, and make the tap show the same rows the card counts?

- (a) Yes
- (b) Keep exactly as today

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/admin_quotation_list.dart:631`; `test/quotation_phase2_test.dart:479`
- Related: G04
- Merged from: G04 `lib/features/admin/quotation/admin_quotation_list.dart:631`

</details>

### BF-90. Group ticket status follows the seats left

**What the console does today.** On save, 0 seats forces 'soldOut'; seats above 0 turn a chosen 'soldOut' back into 'available'; only 'closed' stays manual (admin_group_tickets.dart:855).

**Why it may be a mistake, or may be intended.** A stated rule ('Seats gone › sold out automatically').

**If it is a mistake, what goes wrong.** Low: staff choose 'Sold out' with seats left and it changes back without a message.

**Question for you.** Keep the rule and explain it next to the status box?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_group_tickets.dart:855`
- Related: G13, G13-P33
- Merged from: G13 `lib/features/admin/admin_group_tickets.dart:855`

</details>

### BF-91. A campaign's life cycle: restore goes to draft, live edits cannot be republished

**What the console does today.** Restoring a campaign from the archive sets it to 'draft', not its old status (admin_marketing.dart:384). 'Publish' is offered only when the status is not 'published' (339).

**Why it may be a mistake, or may be intended.** Probably deliberate safety ('pause before change').

**If it is a mistake, what goes wrong.** Edits to a live campaign's draft cannot be pushed live without taking the campaign offline first.

**Question for you.** Should a live campaign get 'Publish changes' without pausing?

- (a) Yes
- (b) No: pause first, as today

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_marketing.dart:384`; `lib/features/admin/admin_marketing.dart:339`
- Related: G12, G12-P4
- Merged from: G12 `lib/features/admin/admin_marketing.dart:384`; G12 `lib/features/admin/admin_marketing.dart:339`

</details>

### BF-92. Supplier WhatsApp template states: switched off blocks sends, deleted falls back

**What the console does today.** A registered template that is switched off BLOCKS sends for its service and event; deleting it makes sends fall back to plain text (admin_wa_vendor_templates.dart:425), yet the delete confirmation advises 'Consider disabling it instead' (871-872). Both 'approved' and the older 'valid' count as approved (316). The pipelines dialog counts a template as live without checking Meta approval (vendor_pipeline_dialogs.dart:919). The ID check accepts 30 or more characters while the message says 34 (439).

**Why it may be a mistake, or may be intended.** The blocking rule is stated in the file header (11-13); the two spellings cover older records.

**If it is a mistake, what goes wrong.** An editor disables a template thinking messages will go as plain text, and supplier messages stop entirely.

**Question for you.** Keep 'switched off = no messages'?

- (a) Yes, and fix the delete advice and the two coverage counts to agree
- (b) No: switched off should fall back to plain text

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_wa_vendor_templates.dart:425`; `lib/features/admin/admin_wa_vendor_templates.dart:316`; `lib/features/admin/vendor_pipeline_dialogs.dart:919`; `lib/features/admin/admin_wa_vendor_templates.dart:439`
- Related: G07, G07-P55
- Merged from: G07 `lib/features/admin/admin_wa_vendor_templates.dart:425`; G07 `lib/features/admin/admin_wa_vendor_templates.dart:316`; G07 `lib/features/admin/vendor_pipeline_dialogs.dart:919`; G07 `lib/features/admin/admin_wa_vendor_templates.dart:439`

</details>

### BF-93. Service switches the console writes but does not read

**What the console does today.** The registry's per-service `enabled` and `name` are written in the vendor pipeline dialog and read by the server (functions/service-registry.js:80); no console screen reads them (vendor_pipeline_dialogs.dart:75), although the dialog says a disabled service is 'hidden from the desk filter' and the name is 'Shown to staff and vendors'. Saving stamps every service with the same 'updated' time, changed or not (1149).

**Why it may be a mistake, or may be intended.** Either the console was meant to honour them or the sentences are out of date.

**If it is a mistake, what goes wrong.** The owner switches a service off expecting the desk filter to hide it; it does not.

**Question for you.** Should the desk honour a disabled service and its display name?

- (a) Yes
- (b) No: correct the sentences

<details><summary>Technical</summary>

- Where: `lib/features/admin/vendor_pipeline_dialogs.dart:75`; `lib/features/admin/vendor_pipeline_dialogs.dart:1149`
- Related: G07, G07-P13, G07-P40, G07-P92
- Merged from: G07 `lib/features/admin/vendor_pipeline_dialogs.dart:75`; G07 `lib/features/admin/vendor_pipeline_dialogs.dart:1149`

</details>

### BF-94. Delivery health shows red for suppliers that are merely not set up

**What the console does today.** On the EMAIL log a row is failed whenever 'ok' is not exactly true (admin_logs.dart:208). A send-out with suppliers but no deliveries is drawn as failed even when every supplier is 'not configured' (admin_delivery.dart:367), in line with test/delivery_test.dart. '<n> suppliers checked' counts suppliers whose result is 'not configured' (344). The Email & AI health text calls every value other than 'smtp' 'the Google Gateway fallback' (admin_email_ai.dart:249).

**Why it may be a mistake, or may be intended.** Red may be the intended alarm for 'reached nobody'.

**If it is a mistake, what goes wrong.** Staff learn to ignore red; a real delivery failure is missed among 'not configured' rows.

**Question for you.** Should 'not set up' be shown separately from 'failed'?

- (a) Yes (amber, with 'set up' link)
- (b) No: red for anything that reached nobody

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_logs.dart:208`; `lib/features/admin/admin_delivery.dart:367`; `lib/features/admin/admin_delivery.dart:344`; `lib/features/admin/admin_email_ai.dart:249`; `test/delivery_test.dart:1`
- Related: G02, G14, G02-P36, G14-P32, G14-P35
- Merged from: G02 `lib/features/admin/admin_logs.dart:208`; G02 `lib/features/admin/admin_delivery.dart:367`; G02 `lib/features/admin/admin_delivery.dart:344`; G14 `lib/features/admin/admin_email_ai.dart:249`

</details>

## Everything else

### BF-95. Most PDF buttons do not ask 'Urdu or English?' first

**What the console does today.** The language question `showPrintLanguageDialog` (print_language.dart:44) has no caller anywhere in lib/. The file says every PDF action in the console asks Urdu/English first (3-7). The quotation builder instead has its own 'Document language' picker on the last step ('English' / 'Urdu — اردو', admin_quotation_builder.dart:2632) and stores the choice for other screens (819); this is pinned by test/quotation_console_phase1_test.dart:613. Ctrl+P prints from any step without passing that picker. The Procurement Desk's five PDF actions (staff guide, supplier guide, 'Export these N to PDF', internal costing sheet, 'Quotation PDF (customer price only)') build directly (admin_hotel_desk.dart:2267, 2438, 2554, 4972), as does the finance 'Download voucher PDF' (voucher_pdf_button.dart:38).

**Why it may be a mistake, or may be intended.** The builder's single picker may be an agreed simplification ('one language truth'), or the dialog was never wired. The gate is a hard constraint: the redesign must not change it without the owner.

**If it is a mistake, what goes wrong.** If the owner's order is 'every PDF asks first', most PDF buttons break it today, and a customer who reads Urdu receives English documents.

**Question for you.** Which PDFs must ask 'Urdu or English?' before they are made?

- (a) Only customer quotations, through the builder's 'Document language' picker (as today)
- (b) Every customer-facing PDF (quotation, desk quotation, voucher)
- (c) Every PDF in the console, as print_language.dart says

<details><summary>Technical</summary>

- Where: `lib/core/utils/export/print_language.dart:44`; `lib/features/admin/admin_hotel_desk.dart:2267`; `lib/features/admin/widgets/voucher_pdf_button.dart:38`; `lib/features/admin/quotation/admin_quotation_builder.dart:819`; `lib/core/utils/export/print_language.dart:3`; `test/quotation_console_phase1_test.dart:613`; `docs/admin-redesign/audit/FB-flow-procurement.md:366`
- Related: G04, G05, G03, G04-P55
- Merged from: G04 `lib/core/utils/export/print_language.dart:44`; G05 `lib/features/admin/admin_hotel_desk.dart:2267`; G04 `lib/features/admin/widgets/voucher_pdf_button.dart:38`; G03 `lib/features/admin/quotation/admin_quotation_builder.dart:819`

</details>

### BF-96. Reopening a quotation forgets that it was in Urdu

**What the console does today.** Reopening a saved quotation rebuilds it without a language (quotation_adapter.dart:1250), so 'Document language' comes back as English; the theme does come back (admin_quotation_builder.dart:438).

**Why it may be a mistake, or may be intended.** May be accepted ('this overrides it for this quotation only'). Nothing on screen says the choice is not kept.

**If it is a mistake, what goes wrong.** A quotation issued in Urdu is re-stored in English by the next 'Save PDF to Drive' unless the agent re-picks Urdu; the customer receives an English copy.

**Question for you.** Should a quotation remember its language when reopened?

- (a) Yes (needs the language stored with the quotation: backend decision)
- (b) No, but warn 'language reset to English' on reopen

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/quotation_adapter.dart:1250`
- Related: G03
- Merged from: G03 `lib/features/admin/quotation/quotation_adapter.dart:1250`

</details>

### BF-97. The Procurement Desk's customer quotation PDF is a different document from the Quotations module's

**What the console does today.** The desk's 'Quotation PDF (customer price only)' is built by quotation_pdf.dart:110 and downloaded as 'Quotation-{request number}' (admin_hotel_desk.dart:4972). It has no Premium/Simple choice and no language question.

**Why it may be a mistake, or may be intended.** PDF designs are a hard constraint; this is recorded so the difference is a decision, not a surprise.

**If it is a mistake, what goes wrong.** Customers receive quotations in two different designs depending on which screen the agent used.

**Question for you.** Keep the desk's quotation PDF as a separate design?

- (a) Yes, keep both designs as they are
- (b) No: discuss a later change (outside this redesign)

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:4972`; `lib/core/utils/export/quotation_pdf.dart:110`
- Related: G06
- Merged from: G06 `lib/features/admin/admin_hotel_desk.dart:4972`

</details>

### BF-98. 'Remarks' print on the Simple PDF but not on the Premium PDF

**What the console does today.** 'Remarks' is printed in the Simple theme's customer block (quotation_pdf_simple.dart:259) and not at all in the Premium theme, while the input boxes describe it as something 'the desk should remember'.

**Why it may be a mistake, or may be intended.** Either Premium drops a customer-facing field on purpose, or the field is an internal memo that the Simple design shows the customer. PDF designs are a hard constraint: only the on-screen label can change without the owner.

**If it is a mistake, what goes wrong.** An agent writes an internal note ('customer bargained hard, max 5% off') and it appears on the customer's Simple PDF.

**Question for you.** Is 'Remarks' meant for the customer or for the desk?

- (a) For the customer (label it 'Printed on the Simple PDF')
- (b) For the desk only (label it 'internal'; the Simple PDF design question goes to a later decision)

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/document/quotation_pdf_simple.dart:259`
- Related: G03
- Merged from: G03 `lib/features/admin/quotation/document/quotation_pdf_simple.dart:259`

</details>

### BF-99. A saved quotation with unsaved edits prints under its real number

**What the console does today.** Preview, print and download build the PDF from whatever is on screen, at any time (admin_quotation_builder.dart:902); Ctrl+P does the same from any step. Before the first save the PDF carries a sample banner, because a document with no number is a sample (document_models.dart:372; quotation_pdf_premium.dart:50). A saved quotation with unsaved edits prints with its real number and the unsaved prices, and the readiness checklist is not applied.

**Why it may be a mistake, or may be intended.** Quick drafts may be wanted. The voucher preview carries 'PREVIEW — NOT ISSUED'; an edited quotation carries nothing.

**If it is a mistake, what goes wrong.** An agent changes a price, prints, and hands the customer a numbered quotation whose price is not what is saved.

**Question for you.** When a saved quotation has unsaved changes, should printing be blocked until it is saved (or carry a 'NOT SAVED' mark)?

- (a) Block until saved
- (b) Allow, with a warning on screen (PDF design unchanged)
- (c) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/admin_quotation_builder.dart:902`; `lib/features/admin/quotation/document/document_models.dart:372`; `lib/features/admin/quotation/document/quotation_pdf_premium.dart:50`
- Related: G03
- Merged from: G03 `lib/features/admin/quotation/admin_quotation_builder.dart:902`

</details>

### BF-100. Quotation vouchers have a number but no PDF yet

**What the console does today.** The voucher's PDF buttons work only when the server returns a PDF link with the number; the native engine stores an empty link (functions/quotation-native.js:1440-1443; admin_quotation_bookings.dart:658). `AdminVoucher.issue` always throws and is not called (78); it is kept as a written statement of the price-free rule.

**Why it may be a mistake, or may be intended.** A server feature not built yet; the screen deliberately shows no dead PDF button.

**If it is a mistake, what goes wrong.** Staff issue a voucher and have no document to send the hotel.

**Question for you.** Is a printable quotation voucher needed before the redesign ships?

- (a) Yes (server work, separate approval)
- (b) No: later

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/admin_quotation_bookings.dart:658`; `lib/features/admin/quotation/admin_quotation_bookings.dart:78`
- Related: G04, G04-P31, G04-P37, G04-P38
- Merged from: G04 `lib/features/admin/quotation/admin_quotation_bookings.dart:658`; G04 `lib/features/admin/quotation/admin_quotation_bookings.dart:78`

</details>

### BF-101. WhatsApp links assume Pakistani numbers written with a leading 0

**What the console does today.** WhatsApp links strip non-digits and turn a leading 0 into 92; a number typed without the 0 (3001234567) is used as it is (quotation_pdf_actions.dart:66; admin_hotel_desk.dart:5055). The rule is pinned by test/quotation_pdf_actions_test.dart:77-93.

**Why it may be a mistake, or may be intended.** Shared rule, relied on in several places.

**If it is a mistake, what goes wrong.** A number saved as 3001234567, or a Saudi number written locally, opens a chat with the wrong person.

**Question for you.** Should a 10-digit number starting with 3 also get 92 in front?

- (a) Yes
- (b) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/quotation_pdf_actions.dart:66`; `lib/features/admin/admin_hotel_desk.dart:5055`; `test/quotation_pdf_actions_test.dart:77`
- Related: G04, G05, G06
- Merged from: G04 `lib/features/admin/quotation/quotation_pdf_actions.dart:66`; G05 `lib/features/admin/admin_hotel_desk.dart:5055`; G06 `lib/features/admin/admin_hotel_desk.dart:5055`

</details>

### BF-102. WhatsApp and email messages never include the price

**What the console does today.** The share message carries only the document number, the customer's name and the link (quotation_pdf_actions.dart:56).

**Why it may be a mistake, or may be intended.** The file header says it is deliberate: prices belong in the PDF; vouchers are price-free.

**If it is a mistake, what goes wrong.** Low: customers ask 'how much?' before opening the PDF.

**Question for you.** Keep messages price-free?

- (a) Yes
- (b) No: add the total to quotation messages only

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/quotation_pdf_actions.dart:56`
- Related: G04
- Merged from: G04 `lib/features/admin/quotation/quotation_pdf_actions.dart:56`

</details>

### BF-103. Rates cannot be edited in the console; sample rates appear if the live read is off

**What the console does today.** Rate masters are shown to the owner only and are read-only; rates are edited in the Google Sheets 'Admin workbook' (admin_quotation_masters.dart:40). If the server answers 'unsupported action', the rate lists fall back to built-in sample rows with rate 0, labelled as samples (quotation_adapter.dart:896).

**Why it may be a mistake, or may be intended.** Editing here would bypass the workbook's locks and audit log (file header).

**If it is a mistake, what goes wrong.** Low: staff look for a rate editor that is not there.

**Question for you.** Keep rate editing in the Google Sheets workbook?

- (a) Yes
- (b) No: plan a console editor later

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/admin_quotation_masters.dart:40`; `lib/features/admin/quotation/quotation_adapter.dart:896`
- Related: G04
- Merged from: G04 `lib/features/admin/quotation/admin_quotation_masters.dart:40`; G04 `lib/features/admin/quotation/quotation_adapter.dart:896`

</details>

### BF-104. A new row briefly shows today's date after saving

**What the console does today.** After a save the quotation list shows the row at once with today's date and the locally computed total, then replaces it when the reload arrives (admin_quotation_list.dart:239). The invoice detail shows 'Created' as today's date when the date is missing (admin_invoices.dart:606).

**Why it may be a mistake, or may be intended.** Display-only ('never optimistic money').

**If it is a mistake, what goes wrong.** Low: an old quotation briefly shows today's date; an invoice with no date looks as if it was made today.

**Question for you.** May the redesign show a blank date ('date not recorded') where it is missing?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/quotation/admin_quotation_list.dart:239`; `lib/features/admin/admin_invoices.dart:606`
- Related: G04, G11
- Merged from: G04 `lib/features/admin/quotation/admin_quotation_list.dart:239`; G11 `lib/features/admin/admin_invoices.dart:606`

</details>

### BF-105. Records with no department are treated as Umrah

**What the console does today.** A staff record, report entry or imported lead with an unknown or blank department is treated as 'Umrah Packages' (`Department.byId`, cms_models.dart:28). A CSV lead with an empty or misspelled Department ('Sales', 'visa') lands in the Umrah desk (admin_leads.dart:826).

**Why it may be a mistake, or may be intended.** Probably a historical default; may be relied on elsewhere.

**If it is a mistake, what goes wrong.** Imported leads go to the Umrah team by mistake and are not followed up by the right desk.

**Question for you.** Where should records with no department go?

- (a) Sales
- (b) Refuse in the import preview and ask
- (c) Umrah, as today

<details><summary>Technical</summary>

- Where: `lib/data/models/cms_models.dart:28`; `lib/features/admin/admin_leads.dart:826`
- Related: G01, G02, G12
- Merged from: G01 `lib/data/models/cms_models.dart:28`; G02 `lib/data/models/cms_models.dart:28`; G12 `lib/features/admin/admin_leads.dart:826`

</details>

### BF-106. Opening the console sends follow-up reminders

**What the console does today.** The first time the lead list loads in a session, up to 15 'Follow-up due' notifications are written and each lead is stamped followupNotified (admin_dashboard.dart:352; admin_providers.dart:918-955). The shell reads the whole lead list for every signed-in person to do this; people without crm.view or bookings.view get a permission error that is not shown.

**Why it may be a mistake, or may be intended.** It is the current reminder mechanism (one per lead per day).

**If it is a mistake, what goes wrong.** Reminders depend on someone opening the console that day; on a holiday nobody is reminded.

**Question for you.** Should follow-up reminders be sent by the server on a schedule instead?

- (a) Yes (server work, separate approval)
- (b) No: keep as is; the redesign keeps the behaviour

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_dashboard.dart:352`
- Related: G01
- Merged from: G01 `lib/features/admin/admin_dashboard.dart:352`; G01 `lib/features/admin/admin_dashboard.dart:352`

</details>

### BF-107. Every notification is written twice from the browser

**What the console does today.** Every in-app notification is also copied into the delivery queue for WhatsApp and push, with no transaction (notifications.dart:254).

**Why it may be a mistake, or may be intended.** Documented as the delivery design.

**If it is a mistake, what goes wrong.** If the second write fails the alert shows in the console but never reaches WhatsApp.

**Question for you.** Accept as is?

- (a) Yes
- (b) No: server work later

<details><summary>Technical</summary>

- Where: `lib/data/notifications.dart:254`
- Related: G01
- Merged from: G01 `lib/data/notifications.dart:254`

</details>

### BF-108. Shell behaviours that look odd but are intended

**What the console does today.** Leaving the console switches dark mode off for the website; the saved choice returns next time (admin_dashboard.dart:329). 'Forgot password?' always answers 'If an account exists for <email>, a reset link is on its way' (admin_screen.dart:258). The connection banner appears only after three failed checks two minutes apart (firestore_health.dart:62); the check writes to a place the rules always refuse, and a refusal counts as healthy (88).

**Why it may be a mistake, or may be intended.** All four are documented as deliberate.

**If it is a mistake, what goes wrong.** A tab can be unable to save for about four minutes before staff are told.

**Question for you.** Keep all four?

- (a) Yes
- (b) No: discuss the four-minute delay

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_dashboard.dart:329`; `lib/features/admin/admin_screen.dart:258`; `lib/features/admin/firestore_health.dart:62`; `lib/features/admin/firestore_health.dart:88`
- Related: G01, G02
- Merged from: G01 `lib/features/admin/admin_dashboard.dart:329`; G01 `lib/features/admin/admin_screen.dart:258`; G02 `lib/features/admin/firestore_health.dart:62`; G02 `lib/features/admin/firestore_health.dart:88`

</details>

### BF-109. 'My notifications' offers fewer choices than the owner's matrix, and misreports the owner's WhatsApp

**What the console does today.** Staff get two boxes per event, WhatsApp and Push; there is no Email box although the owner can switch Email on per event (admin_notify_matrix.dart:396); pinned by test/notify_events_test.dart:162-163. In-app can never be switched off, and staff can only switch channels off (245). Both dialogs leave out the company 'email enabled' switch when they judge what will be sent (68), although the server honours it. 'My notifications' takes the owner's WhatsApp status from a staff record that has no phone (328), so the owner is told they will receive no WhatsApp.

**Why it may be a mistake, or may be intended.** Two-channel staff choice and 'in-app is the record' are stated rules. The Email omission and the owner's status look like slips.

**If it is a mistake, what goes wrong.** The owner believes WhatsApp alerts are off for them; staff cannot stop email alerts the owner turned on.

**Question for you.** Should staff also be able to switch Email off for themselves?

- (a) Yes
- (b) No (as today)

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_notify_matrix.dart:396`; `lib/features/admin/admin_notify_matrix.dart:245`; `lib/features/admin/admin_notify_matrix.dart:68`; `lib/features/admin/admin_notify_matrix.dart:328`; `test/notify_events_test.dart:162`
- Related: G01, G07, G07-P83, G07-P86, G07-P95, G07-P96
- Merged from: G01 `lib/features/admin/admin_notify_matrix.dart:396`; G07 `lib/features/admin/admin_notify_matrix.dart:245`; G07 `lib/features/admin/admin_notify_matrix.dart:68`; G07 `lib/features/admin/admin_notify_matrix.dart:328`

</details>

### BF-110. 'Follow-ups due' means 'overdue or due within 24 hours'

**What the console does today.** The Dashboard tile and the Leads KPI 'Follow-ups due' count open leads whose follow-up is before now plus 24 hours (admin_dashboard_home.dart:117; admin_leads.dart:640); the table's 'due' pill marks overdue only (admin_leads.dart:74).

**Why it may be a mistake, or may be intended.** May be a deliberate look-ahead.

**If it is a mistake, what goes wrong.** The tile says 12, the list shows 5 marked due; staff think leads are missing.

**Question for you.** What should 'Follow-ups due' count?

- (a) Overdue only
- (b) Overdue and due today
- (c) Overdue and next 24 hours (as today), labelled so

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_dashboard_home.dart:117`; `lib/features/admin/admin_leads.dart:640`
- Related: G02, G12
- Merged from: G02 `lib/features/admin/admin_dashboard_home.dart:117`; G12 `lib/features/admin/admin_leads.dart:640`

</details>

### BF-111. Dashboard tiles whose words and counts differ

**What the console does today.** 'Won this month' uses the win date, or the creation date for older wins (admin_dashboard_home.dart:66). 'Payment pending' counts WON leads not yet paid, not quoted leads (74; cms_models.dart:1028). 'Need booking' counts requests at Rate selected and Awaiting customer (711). The 'Availability rate' tile shows the desk's response rate (755), the same label the desk uses (admin_hotel_desk.dart:2362).

**Why it may be a mistake, or may be intended.** Each is documented or matches the desk's own term.

**If it is a mistake, what goes wrong.** Low: a customer still deciding is counted as 'needs booking'.

**Question for you.** Keep these definitions and add a one-line explanation under each tile?

- (a) Yes
- (b) No: discuss

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_dashboard_home.dart:66`; `lib/features/admin/admin_dashboard_home.dart:74`; `lib/features/admin/admin_dashboard_home.dart:711`; `lib/features/admin/admin_dashboard_home.dart:755`
- Related: G02
- Merged from: G02 `lib/features/admin/admin_dashboard_home.dart:66`; G02 `lib/features/admin/admin_dashboard_home.dart:74`; G02 `lib/features/admin/admin_dashboard_home.dart:711`; G02 `lib/features/admin/admin_dashboard_home.dart:755`

</details>

### BF-112. CRM Insights counting rules

**What the console does today.** 'Actions today' counts only status, note, assign, update and follow-up actions (admin_crm_insights.dart:60). The staff table leaves out unassigned leads, which the Dashboard shows as '(unassigned)' (48). Tables rank by money won, then pipeline, then count (184), pinned by test/marketing_perf_test.dart; Dashboard panels rank by count. Conversion % = won / all leads, including still-open ones (marketing_perf.dart:62).

**Why it may be a mistake, or may be intended.** Each is likely intended.

**If it is a mistake, what goes wrong.** Two screens disagree about the same staff member; a new campaign looks worse than it is.

**Question for you.** Keep these rules, explained on screen?

- (a) Yes
- (b) No: discuss

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_crm_insights.dart:60`; `lib/features/admin/admin_crm_insights.dart:48`; `lib/features/admin/admin_crm_insights.dart:184`; `lib/features/admin/marketing_perf.dart:62`; `test/marketing_perf_test.dart:1`
- Related: G02, G12
- Merged from: G02 `lib/features/admin/admin_crm_insights.dart:60`; G02 `lib/features/admin/admin_crm_insights.dart:48`; G02 `lib/features/admin/admin_crm_insights.dart:184`; G12 `lib/features/admin/marketing_perf.dart:62`

</details>

### BF-113. Hajj bookings are called 'Umrah package' and miss the per-service reports

**What the console does today.** The booking spec maps 'hajj' to the Umrah spec (booking_spec.dart:578), so the costing panel, documents, calendar and reports print 'Umrah package' for a Hajj booking. Per-service reports are made for every service except 'hajj'; 'flight' and 'groupTicket' both produce a report titled 'Air ticket bookings' (booking_reports.dart:298-307).

**Why it may be a mistake, or may be intended.** Hajj and Umrah are different products for the agency.

**If it is a mistake, what goes wrong.** Hajj sales are invisible in per-service reporting and mislabelled on documents.

**Question for you.** Should Hajj have its own name and report?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/data/models/booking_spec.dart:578`; `lib/features/admin/booking_reports.dart:298-307`
- Related: G09
- Merged from: G09 `lib/data/models/booking_spec.dart:578`; G09 `lib/features/admin/booking_reports.dart:298-307`

</details>

### BF-114. Booking reports include or leave out the wrong rows

**What the console does today.** 'Flight departures' leaves out group tickets (booking_reports.dart:150-154). 'Profit by service' groups a multi-service booking under a combined label ('Hotel, Visa') (373-378). 'Ticketing time limits' and 'Free-cancellation deadlines' include expired ones although their blurbs say 'still ahead' (276-295). Bookings with no date appear only under 'Any time' (96-99) and the 'Undated' group sorts above every month (385, 550). A cost report asked for by someone without cost rights silently becomes another report (booking_reports_panel.dart:51-52, 65-67).

**Why it may be a mistake, or may be intended.** Some are deliberate (the swap protects cost data); most look like oversights.

**If it is a mistake, what goes wrong.** A group ticket departing today is missing from 'Flight departures'; an expired ticketing deadline is chased as if still open.

**Question for you.** May the redesign fix these report selections to match their descriptions (no change to money figures)?

- (a) Yes
- (b) No: change only the descriptions

<details><summary>Technical</summary>

- Where: `lib/features/admin/booking_reports.dart:150-154`; `lib/features/admin/booking_reports.dart:373-378`; `lib/features/admin/booking_reports.dart:276-295`; `lib/features/admin/booking_reports.dart:96-99`; `lib/features/admin/booking_reports.dart:385`; `lib/features/admin/booking_reports_panel.dart:51-52`
- Related: G09
- Merged from: G09 `lib/features/admin/booking_reports.dart:150-154`; G09 `lib/features/admin/booking_reports.dart:373-378`; G09 `lib/features/admin/booking_reports.dart:276-295`; G09 `lib/features/admin/booking_reports.dart:96-99`; G09 `lib/features/admin/booking_reports.dart:385`; G09 `lib/features/admin/booking_reports_panel.dart:51-52`

</details>

### BF-115. Times and days are counted in different time zones

**What the console does today.** A deadline's time is taken from the browser's clock and stored as UTC; the chosen 'Quoted in' country is a label only; a dismissed time picker gives 23:59 (booking_detail.dart:1127). The calendar shows local time next to a foreign label such as AST (booking_calendar_view.dart:257-272). 'Check-ins today' and 'Departing today' compare UTC days (admin_booking_crm.dart:195). Hotel check windows use 24-hour blocks (booking_reports.dart:163-167). 'Next 7 days' includes a booking that left yesterday (admin_booking_crm.dart:112).

**Why it may be a mistake, or may be intended.** Erring early is safe, and the overlap may be deliberate so a trip does not vanish at midnight.

**If it is a mistake, what goes wrong.** A deadline typed as 23:59 Makkah time alerts two hours early and is displayed with the wrong clock; a 02:00 departure shows under 'today' a day early.

**Question for you.** Should deadlines be stored in the time zone they were quoted in (Makkah, Pakistan, UTC)?

- (a) Yes (developer to design)
- (b) No: keep Pakistan time and say so on screen

<details><summary>Technical</summary>

- Where: `lib/features/admin/booking_detail.dart:1127`; `lib/features/admin/booking_calendar_view.dart:257-272`; `lib/features/admin/admin_booking_crm.dart:195`; `lib/features/admin/booking_reports.dart:163-167`; `lib/features/admin/admin_booking_crm.dart:112`
- Related: G08, G09, G08-P42, G09-P7
- Merged from: G08 `lib/features/admin/booking_detail.dart:1127`; G09 `lib/features/admin/booking_calendar_view.dart:257-272`; G08 `lib/features/admin/admin_booking_crm.dart:195`; G09 `lib/features/admin/booking_reports.dart:163-167`; G08 `lib/features/admin/admin_booking_crm.dart:112`

</details>

### BF-116. Small booking rules that would break if services could be removed

**What the console does today.** A new service's id is 'c' plus the count plus one (booking_detail.dart:473), safe only because services can never be removed. Every answer in a service's fields, including pre-set dropdown values, is copied onto the voucher (booking_detail.dart:1162; functions/booking-voucher.js:200), so the voucher prints Cabin and Meal plan even when nobody chose them. The 'View' tooltip tells everyone 'This list shows your department's bookings and any assigned to you', also admins who see all (booking_providers.dart:164).

**Why it may be a mistake, or may be intended.** Each is harmless today.

**If it is a mistake, what goes wrong.** If the redesign adds 'Remove service', ids collide with voucher keys; a default 'Economy' prints on a business-class voucher.

**Question for you.** May the redesign make service dropdowns start empty (staff must choose) so the voucher prints only what was chosen?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/booking_detail.dart:473`; `lib/features/admin/booking_detail.dart:1162`; `lib/features/admin/booking_providers.dart:164`
- Related: G08, G08-P20
- Merged from: G08 `lib/features/admin/booking_detail.dart:473`; G08 `lib/features/admin/booking_detail.dart:1162`; G08 `lib/features/admin/booking_providers.dart:164`

</details>

### BF-117. Booking documents are limited to 600 KB each

**What the console does today.** Uploads are capped at 600 KB because the file is stored inside the database (booking_documents.dart:33).

**Why it may be a mistake, or may be intended.** Infrastructure rule.

**If it is a mistake, what goes wrong.** Phone photos of passports are often larger; staff must shrink them first.

**Question for you.** Keep the 600 KB limit (and tell staff how to shrink a photo)?

- (a) Yes
- (b) No: larger files need a storage change (separate approval)

<details><summary>Technical</summary>

- Where: `lib/features/admin/booking_documents.dart:33`
- Related: G09
- Merged from: G09 `lib/features/admin/booking_documents.dart:33`

</details>

### BF-118. Lead department choices differ between screens

**What the console does today.** The lead detail 'Dept' list includes HR; New Lead and bulk assign exclude it (admin_leads.dart:1168, 902, 1694); a sheet's 'Default department' excludes HR and Super Admin (admin_sheets.dart:545). An overseer's New Lead defaults to 'sales'; a department user's to their own (admin_leads.dart:842). Imported rows without a source get 'excel-import' and never reach suppliers (822).

**Why it may be a mistake, or may be intended.** Leads are not routed to HR by intent; the detail list may have missed the exclusion.

**If it is a mistake, what goes wrong.** Low: a lead is moved to HR by mistake.

**Question for you.** Remove HR from the lead detail list too?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_leads.dart:1168`; `lib/features/admin/admin_sheets.dart:545`; `lib/features/admin/admin_leads.dart:842`; `lib/features/admin/admin_leads.dart:822`
- Related: G12, G14, G12-P2
- Merged from: G12 `lib/features/admin/admin_leads.dart:1168`; G14 `lib/features/admin/admin_sheets.dart:545`; G12 `lib/features/admin/admin_leads.dart:842`; G12 `lib/features/admin/admin_leads.dart:822`

</details>

### BF-119. Campaign supplier sheets: wrong tab fallback and a name that can differ from the page address

**What the console does today.** 'Create campaign sheet' names the sheet 'CAMPAIGN <slug>' and falls back to the 'Air Tickets' tab when the service has no tab (campaign_routing_panel.dart:78). For a new campaign the slug is taken as typed, while Save later lowercases it and replaces other characters with '-' (admin_marketing.dart:1150, 914).

**Why it may be a mistake, or may be intended.** Look like oversights.

**If it is a mistake, what goes wrong.** A hotel campaign gets an air-ticket sheet; the sheet's name does not match the campaign page.

**Question for you.** Should the console refuse to create a campaign sheet for a service with no tab, and use the cleaned address for its name?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/campaign_routing_panel.dart:78`; `lib/features/admin/admin_marketing.dart:1150`
- Related: G12
- Merged from: G12 `lib/features/admin/campaign_routing_panel.dart:78`; G12 `lib/features/admin/admin_marketing.dart:1150`

</details>

### BF-120. Campaign save checks only five fields with the server

**What the console does today.** After Save, the server read-back compares only bookingWindowText, countdownAtIso, bookingEndsAtIso, fareFrom and fareTo (admin_marketing.dart:1056).

**Why it may be a mistake, or may be intended.** Intentional scope after the 14 Aug incident.

**If it is a mistake, what goes wrong.** Low.

**Question for you.** Keep?

- (a) Yes
- (b) No: check every field

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_marketing.dart:1056`
- Related: G12
- Merged from: G12 `lib/features/admin/admin_marketing.dart:1056`

</details>

### BF-121. Group ticket import guesses the trip type

**What the console does today.** Import maps any unrecognised 'Trip type' (including blanks) to one-way, and a Return row without a 'Return date' gets only the outbound flight (admin_group_tickets.dart:422).

**Why it may be a mistake, or may be intended.** Lenient on purpose so imports do not fail.

**If it is a mistake, what goes wrong.** A typo turns a return group into one-way and the return seats are never sold.

**Question for you.** Should unclear rows be shown as errors in the import preview instead?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_group_tickets.dart:422`
- Related: G13
- Merged from: G13 `lib/features/admin/admin_group_tickets.dart:422`

</details>

### BF-122. Hotel directory: no 1-star, new hotels published at once, and the page may no longer read it

**What the console does today.** The hotel form offers 'Unrated', 2, 3, 4, 5 stars, defaults a new hotel to 4-star and Visible, and gives every hotel sort position 0 (admin_hotel_desk.dart:8056, 8001). The HOTELS tab edits the `hotels` collection described as 'the public hotel directory' (7866); the public site has moved to static HTML and was not checked.

**Why it may be a mistake, or may be intended.** A content decision; possibly a tab nobody's customers see.

**If it is a mistake, what goes wrong.** Staff maintain a hotel list nobody sees, or publish a half-filled hotel at once.

**Question for you.** Does the public website still show this hotel directory?

- (a) Yes: keep, start new hotels hidden
- (b) No: remove the tab (later)
- (c) Not sure: developer to check

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:8056`; `lib/features/admin/admin_hotel_desk.dart:7866`
- Related: G06
- Merged from: G06 `lib/features/admin/admin_hotel_desk.dart:8056`; G06 `lib/features/admin/admin_hotel_desk.dart:7866`

</details>

### BF-123. Prices, words and settings saved in the console never reach mavensflytravel.com

**What the console does today.** The live website, mavensflytravel.com, is 174 hand-written static pages in a separate repository with no build step (docs/enterprise-audit/BRIEF.md:21). Its prices and words are typed into its own files: the package prices in its scripts (mavensflyhtml assets/js/main.js:84, mf-booking.js:55-68), the booking discount and tax fixed at 0 (main.js:252), the visa fees in each visa page. It reads none of the 13 collections and 4 settings documents that Packages & Services, Group Tickets, Services & Rates, Visas and Website Content write, not live, not at a build and not by a button. Those edits reach only the old Flutter storefront, which still answers at mavensfly.web.app, mavensfly.firebaseapp.com and on the console's own address, and which reads them live (cms_providers.dart:22-24). The screens say the opposite: 'Everything here shows live on the public site' (admin_services_cms.dart:60-62), 'customers see changes instantly' (admin_visas.dart:43-44), 'Saved — live now.' (admin_content_cms.dart:174, 865, 1110), 'It disappears from the public website immediately.' (admin_content_cms.dart:359-361), 'The public page will show this package at PKR 0.' (admin_packages.dart:702). Settings are the same: currency rates feed '≈' prices in the old storefront's widgets (admin_settings.dart:93), 'Card payments' toggles 'Coming soon' at its checkout (225), and the Meta Pixel and GTM IDs are loaded only by the Flutter app (743; main.dart:84-90), which is now the staff console.

**Why it may be a mistake, or may be intended.** The public website moved to hand-written static HTML; these screens were built for the old storefront and were never connected to the new site. They may still be useful as an internal price list or for the old storefront, but nothing on screen says which website they feed, and every 'live' message points at the wrong one.

**If it is a mistake, what goes wrong.** A staff member lowers a price for a promotion, hides a sold-out group or removes a wrong FAQ, and believes customers now see it; they do not. The live site's booking form writes its own typed price into the customer's booking (mf-booking.js:87-89), so a booking can arrive in the console at a price the console no longer shows. You change a rate or a tracking ID believing customers see it; ad tracking counts staff instead of customers.

**Question for you.** Should prices and words changed in the console appear on mavensflytravel.com?

- (a) Yes, add a Publish step (server work, separate approval)
- (b) No, the static site stays hand-edited and the console's catalogue screens are labelled 'internal only'
- (c) Retire the catalogue screens

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_settings.dart:93`; `lib/features/admin/admin_settings.dart:225`; `lib/features/admin/admin_settings.dart:743`; `lib/features/admin/admin_content_cms.dart:792`; `lib/main.dart:84`; `lib/features/admin/admin_services_cms.dart:60`; `lib/features/admin/admin_visas.dart:43`; `lib/features/admin/admin_content_cms.dart:174`; `lib/features/admin/admin_content_cms.dart:359`; `lib/features/admin/admin_packages.dart:290`; `lib/features/admin/admin_packages.dart:702`; `lib/data/cms_providers.dart:22`; `docs/enterprise-audit/BRIEF.md:21`; `mavensflyhtml/assets/js/main.js:84`; `mavensflyhtml/assets/js/main.js:252`; `mavensflyhtml/assets/js/mf-booking.js:87`; `docs/admin-redesign/audit/FD-flow-catalogue-content.md:279`; `docs/admin-redesign/audit/FD-flow-catalogue-content.md:344`
- Related: G14, G13, G14-P17, FD F1
- Merged from: G14 `lib/features/admin/admin_settings.dart:93`; G14 `lib/features/admin/admin_settings.dart:225`; G14 `lib/features/admin/admin_settings.dart:743`; G13 `lib/features/admin/admin_content_cms.dart:792`

</details>

### BF-124. Two currency tables with different numbers

**What the console does today.** 'Currency Rates' in Settings writes settings/currency (for the storefront, admin_settings.dart:23); procurement uses settings/currencyRates, edited on the desk. fx.dart:41-51 documents that they must stay separate.

**Why it may be a mistake, or may be intended.** Documented as intended.

**If it is a mistake, what goes wrong.** The owner updates one table and expects quotes to change.

**Question for you.** Keep two tables, each labelled with what it is for?

- (a) Yes
- (b) No: merge (developer decision)

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_settings.dart:23`
- Related: G14
- Merged from: G14 `lib/features/admin/admin_settings.dart:23`

</details>

### BF-125. Push notifications are on by default though there is no app

**What the console does today.** Push notifications default to enabled (admin_settings.dart:427) although the mobile app is not live.

**Why it may be a mistake, or may be intended.** Harmless default.

**If it is a mistake, what goes wrong.** The switch suggests a working channel.

**Question for you.** Show push as 'not available yet' until the app is live?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_settings.dart:427`
- Related: G14
- Merged from: G14 `lib/features/admin/admin_settings.dart:427`

</details>

### BF-126. The AI model is a free text box

**What the console does today.** The AI model defaults to 'claude-sonnet-5' and any text is accepted (admin_email_ai.dart:43).

**Why it may be a mistake, or may be intended.** Model choice affects cost and the quality of reading supplier screenshots.

**If it is a mistake, what goes wrong.** A typo stops supplier quote reading.

**Question for you.** Offer a fixed list of allowed models?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_email_ai.dart:43`
- Related: G14
- Merged from: G14 `lib/features/admin/admin_email_ai.dart:43`

</details>

### BF-127. Google Sheets screen also syncs from the browser every 5 minutes

**What the console does today.** While the Google Sheets screen is open, the browser runs a quiet sync of every auto-sync sheet every 5 minutes, on top of the server's own 5-minute import; if the server call fails it falls back to an in-browser importer that writes leads directly (admin_sheets.dart:60; sheets_sync.dart:289).

**Why it may be a mistake, or may be intended.** Kept possibly as a safety net.

**If it is a mistake, what goes wrong.** Two importers can run at once; duplicate leads are possible if their checks differ.

**Question for you.** Keep the browser safety net?

- (a) Yes
- (b) No: server only

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_sheets.dart:60`
- Related: G14
- Merged from: G14 `lib/features/admin/admin_sheets.dart:60`

</details>

### BF-128. Central Leads and Booking Data: connecting a sheet switches the register back on; slow writes are reported as refused

**What the console does today.** After creating or connecting a Central Leads or Booking Data sheet, the server switches that register on (server/app.js:2316-2334; admin_hotel_desk.dart:1032). The test row waits six minutes, but the gateway stops waiting after 90 seconds and says 'Still running … It has NOT failed' (admin_api.dart:234, 108); the desk shows that under 'The Gateway refused it' and adds 'Nothing was written.' (978).

**Why it may be a mistake, or may be intended.** Server behaviour, out of scope to change; only the messages can change.

**If it is a mistake, what goes wrong.** A register staff paused starts writing again without warning; a slow write is reported as refused and staff press again.

**Question for you.** May the redesign say 'the register will be switched on' before connecting, and report a slow write as still running?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:1032`; `lib/features/admin/admin_hotel_desk.dart:978`; `server/app.js:2316`; `lib/data/admin_api.dart:234`
- Related: G05, G05-P24, G05-P57
- Merged from: G05 `lib/features/admin/admin_hotel_desk.dart:1032`; G05 `lib/features/admin/admin_hotel_desk.dart:978`

</details>

### BF-129. One-click 'Send to vendors now' skips the preview

**What the console does today.** The inline send icon appears only when the request shows 'NO VENDOR MATCHED' or is held for a reason other than 'pipeline off', and sends at once without the preview (admin_hotel_desk.dart:2586).

**Why it may be a mistake, or may be intended.** A deliberate shortcut to unblock a request.

**If it is a mistake, what goes wrong.** A double tap sends the request to suppliers twice.

**Question for you.** Should this icon ask 'Send to suppliers now?' first?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:2586`
- Related: G05
- Merged from: G05 `lib/features/admin/admin_hotel_desk.dart:2586`

</details>

### BF-130. A quote cannot be approved without a currency rate

**What the console does today.** Approval is refused with 'Cannot approve — <reason>' when the quote's currency has no conversion rate (admin_hotel_desk.dart:5124).

**Why it may be a mistake, or may be intended.** Intentional guard (a SAR quote was once approved as PKR).

**If it is a mistake, what goes wrong.** None if kept.

**Question for you.** Keep (it is also on the keep list)?

- (a) Yes

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:5124`
- Related: G05
- Merged from: G05 `lib/features/admin/admin_hotel_desk.dart:5124`

</details>

### BF-131. Customer PDF and WhatsApp are offered on rejected or unavailable quotes

**What the console does today.** The PDF and WhatsApp buttons appear on every quote priced above zero, whatever its state (undecided, rejected, revision requested, marked 'NOT available'); only Email is limited to approved quotes (admin_hotel_desk.dart:4959).

**Why it may be a mistake, or may be intended.** Quoting the customer before approving may be intended.

**If it is a mistake, what goes wrong.** An agent sends a customer a branded quotation at a rejected supplier's price, or for a hotel that has no rooms.

**Question for you.** Should customer PDF and WhatsApp be limited to approved (or at least not rejected) quotes?

- (a) Approved only
- (b) Hide on rejected and 'NOT available' only
- (c) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:4959`
- Related: G06
- Merged from: G06 `lib/features/admin/admin_hotel_desk.dart:4959`

</details>

### BF-132. A re-quote request is never confirmed as sent

**What the console does today.** A re-quote is written to `vendorMessages` with `sent: false` and delivered by a server function; the screen says '{vendor} will be messaged' (admin_hotel_desk.dart:4645).

**Why it may be a mistake, or may be intended.** By design (credentials live on the server).

**If it is a mistake, what goes wrong.** A supplier with no WhatsApp number shows 'Revision requested' for days; nobody knows the message never went.

**Question for you.** Should the quote show 'message sent / failed' once the server has tried?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:4645`
- Related: G06, G06-P23
- Merged from: G06 `lib/features/admin/admin_hotel_desk.dart:4645`

</details>

### BF-133. The supplier form says 'no service ticked = hears about every request'; the server sends such a supplier nothing

**What the console does today.** The vendor form tells staff that a vendor with no service ticked 'hears about every request' (admin_hotel_desk.dart:7357; vendor_urls.dart:92-93). The form saves an empty list, and the server gives an empty list no requests at all (functions/request-fanout.js:1054-1060; tool/rules/gateway.test.mjs:242). The console's own filter uses a third rule (vendor.dart:199-200). The old single 'service' field is saved as whichever chip was ticked first (6478).

**Why it may be a mistake, or may be intended.** The words and the server rule are opposites; one is wrong.

**If it is a mistake, what goes wrong.** Staff untick every service expecting a supplier to get everything; the supplier gets nothing and requests go unanswered.

**Question for you.** What should a supplier with no service ticked receive?

- (a) Nothing (as the server does today); fix the words
- (b) Every request (server change)

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:7357`; `lib/features/admin/admin_hotel_desk.dart:6478`; `functions/request-fanout.js:1054`; `tool/rules/gateway.test.mjs:242`
- Related: G06, G06-P79
- Merged from: G06 `lib/features/admin/admin_hotel_desk.dart:7357`; G06 `lib/features/admin/admin_hotel_desk.dart:6478`

</details>

### BF-134. Supplier priority: the console and the server sort in opposite directions

**What the console does today.** Vendor 'Priority' is saved as a whole number, blank as 0. The model and the form say 'Higher first. Blank = unranked' (admin_hotel_desk.dart:7405; vendor.dart:127-128); the server sorts lowest first and treats only a missing value as last (functions/request-fanout.js:1070-1071).

**Why it may be a mistake, or may be intended.** One of them is wrong.

**If it is a mistake, what goes wrong.** The supplier staff rank highest is asked last, and blank-priority suppliers are asked first.

**Question for you.** Should a higher priority number mean 'asked first'?

- (a) Yes (server change)
- (b) No: lower number first; fix the form's words

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:6486`; `functions/request-fanout.js:1070`
- Related: G06, G06-P80
- Merged from: G06 `lib/features/admin/admin_hotel_desk.dart:6486`

</details>

### BF-135. Stored codes and time limits that look arbitrary but are fixed

**What the console does today.** Quote review states are stored as 'approved', 'rejected', 'revision', 'pending' (quote_status.dart:19-28) and read by the server and the customer tracker (admin_hotel_desk.dart:5165). Gateway calls from the vendor form have fixed limits: 7 minutes for 'Sync tabs', 5 for the dry run, 45 seconds for 'Make private', 10 seconds for the sheet id (6743), pinned by tool/rules/migratetab.test.mjs:243-248.

**Why it may be a mistake, or may be intended.** Deliberate; listed so the redesign does not 'tidy' them.

**If it is a mistake, what goes wrong.** None if kept.

**Question for you.** Keep (also on the keep list)?

- (a) Yes

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:5165`; `lib/features/admin/admin_hotel_desk.dart:6743`; `tool/rules/migratetab.test.mjs:243`
- Related: G06
- Merged from: G06 `lib/features/admin/admin_hotel_desk.dart:5165`; G06 `lib/features/admin/admin_hotel_desk.dart:6743`

</details>

### BF-136. New request form accepts almost anything

**What the console does today.** A request can be raised when any one service field is filled; customer name, phone and email are optional (new_request_dialog.dart:129). Transport keeps its date only when 'Date(s)' is an ISO date (request_intake.dart:378). The success message promises an immediate send to suppliers whenever 'Lead destination' is 'Register + vendors' (new_request_dialog.dart:254), though the server decides from settings the form never reads.

**Why it may be a mistake, or may be intended.** A desk may record a price enquiry before it has the customer's details; 'Date(s)' may hold a range.

**If it is a mistake, what goes wrong.** A request with no way to contact the customer; a transport request with no date on the desk; staff told suppliers were contacted when they were not.

**Question for you.** Should a phone number (or email) be required on a desk request?

- (a) Yes
- (b) No (as today)

<details><summary>Technical</summary>

- Where: `lib/features/procurement/new_request_dialog.dart:129`; `lib/features/procurement/request_intake.dart:378`; `lib/features/procurement/new_request_dialog.dart:254`
- Related: G07, G07-P1, G07-P4, G07-P8, G07-P91
- Merged from: G07 `lib/features/procurement/new_request_dialog.dart:129`; G07 `lib/features/procurement/request_intake.dart:378`; G07 `lib/features/procurement/new_request_dialog.dart:254`

</details>

### BF-137. Request intake shapes the suppliers' sheets read

**What the console does today.** 'Lead destination' 'Register only' records the lead and contacts no supplier (`routing: {vendors: 'none'}`, new_request_dialog.dart:176). For non-hotel services `hotelName` holds the composed sub-type and `country` and `city` both hold the destination (184). The Leads & CRM copy is started without waiting and never undoes the request if it fails (224).

**Why it may be a mistake, or may be intended.** All deliberate and pinned (tool/rules/centrallead.test.mjs).

**If it is a mistake, what goes wrong.** None if kept; the failure of the CRM copy is not reported (see problems).

**Question for you.** Keep?

- (a) Yes

<details><summary>Technical</summary>

- Where: `lib/features/procurement/new_request_dialog.dart:176`; `lib/features/procurement/new_request_dialog.dart:184`; `lib/features/procurement/new_request_dialog.dart:224`; `tool/rules/centrallead.test.mjs:285`
- Related: G07
- Merged from: G07 `lib/features/procurement/new_request_dialog.dart:176`; G07 `lib/features/procurement/new_request_dialog.dart:184`; G07 `lib/features/procurement/new_request_dialog.dart:224`

</details>

### BF-138. Messaging setup safety rules

**What the console does today.** A WhatsApp template saved blank is stored as the default wording (admin_whatsapp_templates.dart:62). Saving Twilio credentials marks them configured but does not switch WhatsApp on (admin_twilio.dart:117). The CEO number is written only when filled in, together with a full credential save (120). A typed sender loses its spaces and gets 'whatsapp:' in front (71).

**Why it may be a mistake, or may be intended.** Each is a stated safety rule.

**If it is a mistake, what goes wrong.** To change only the CEO number the owner must re-enter the Twilio keys, so it gets changed in Settings instead (FC B7).

**Question for you.** Keep, but let the CEO number be changed without re-entering the keys?

- (a) Yes
- (b) Keep exactly as today

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_whatsapp_templates.dart:62`; `lib/features/admin/admin_twilio.dart:117`; `lib/features/admin/admin_twilio.dart:120`; `lib/features/admin/admin_twilio.dart:71`
- Related: G07, G07-P69, G07-P75
- Merged from: G07 `lib/features/admin/admin_whatsapp_templates.dart:62`; G07 `lib/features/admin/admin_twilio.dart:117`; G07 `lib/features/admin/admin_twilio.dart:120`; G07 `lib/features/admin/admin_twilio.dart:71`

</details>

### BF-139. Supplier reminder and pull timers accept odd values

**What the console does today.** Quiet hours are stored as value modulo 24, so 24 becomes 0 and 25 becomes 1; a blank box deletes that bound (vendor_pipeline_dialogs.dart:807). 'Remind after (hours)' saves an empty list when blank; the '24 and 72' default promised on screen is applied by the server (820). 'Pull frequency' accepts 2, 5, 15, 30 or 60 and defaults to 5, while the intro text says 'every 15 minutes' (331).

**Why it may be a mistake, or may be intended.** May be tolerance; the copy may be out of date.

**If it is a mistake, what goes wrong.** Quiet hours set to 24 silence nothing; staff believe quotes are read every 15 minutes when it is 5.

**Question for you.** May the redesign refuse out-of-range hours and correct the '15 minutes' text?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/vendor_pipeline_dialogs.dart:807`; `lib/features/admin/vendor_pipeline_dialogs.dart:820`; `lib/features/admin/vendor_pipeline_dialogs.dart:331`
- Related: G07
- Merged from: G07 `lib/features/admin/vendor_pipeline_dialogs.dart:807`; G07 `lib/features/admin/vendor_pipeline_dialogs.dart:820`; G07 `lib/features/admin/vendor_pipeline_dialogs.dart:331`

</details>

### BF-140. Testing a supplier template can send the wrong service's sample

**What the console does today.** The template page's Test always sends the 'Test as service' choice (admin_wa_vendor_templates.dart:95); the server takes it first (server/app.js:1738), although its comment says the template's own service wins. The pipelines dialog's Test sends no service, so an all-services template is tested as 'flight' (vendor_pipeline_dialogs.dart:1074).

**Why it may be a mistake, or may be intended.** The payload is pinned by tool/rules/wavariables.test.mjs:204-205.

**If it is a mistake, what goes wrong.** A Hotels template tested from the Hotels row delivers an air-ticket sample, and staff think the template is wrong.

**Question for you.** Which should win when testing: the template's own service or the picker?

- (a) The template's own service
- (b) The picker (as today)

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_wa_vendor_templates.dart:95`; `lib/features/admin/vendor_pipeline_dialogs.dart:1074`; `server/app.js:1738`; `tool/rules/wavariables.test.mjs:204`
- Related: G07, G07-P39
- Merged from: G07 `lib/features/admin/admin_wa_vendor_templates.dart:95`; G07 `lib/features/admin/vendor_pipeline_dialogs.dart:1074`

</details>

### BF-141. A settings save can report 'Nothing was saved' when it did save

**What the console does today.** The failure message is 'Nothing was saved: <error>' (vendor_pipeline_dialogs.dart:270), but the save writes the settings first and an activity log second (admin_providers.dart:1889-1899); a failure of the log write shows the same message.

**Why it may be a mistake, or may be intended.** The order may be deliberate.

**If it is a mistake, what goes wrong.** Staff re-enter settings that were saved.

**Question for you.** May the message say 'Saved, but the activity log could not be written' in that case?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/vendor_pipeline_dialogs.dart:270`
- Related: G07
- Merged from: G07 `lib/features/admin/vendor_pipeline_dialogs.dart:270`

</details>

### BF-142. Supplier counters drift

**What the console does today.** Each manual 'Sync this sheet now' adds the rows read to the supplier's quote count, though the same quotes are rewritten (admin_hotel_desk.dart:400, 5765). Saving the vendor form writes the quote and acceptance counts from the copy taken when the form opened (6497), undoing increases made meanwhile.

**Why it may be a mistake, or may be intended.** May be meant as 'rows processed'; the form already protects 'Active' from the same problem (6313-6329).

**If it is a mistake, what goes wrong.** A supplier's '% accepted' drops every time someone syncs; supplier rankings become meaningless.

**Question for you.** Should the counts be protected from re-syncs and form saves?

- (a) Yes
- (b) No

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:400`; `lib/features/admin/admin_hotel_desk.dart:5765`; `lib/features/admin/admin_hotel_desk.dart:6497`
- Related: G05, G06, G06-P4, G06-P46
- Merged from: G05 `lib/features/admin/admin_hotel_desk.dart:400`; G06 `lib/features/admin/admin_hotel_desk.dart:5765`; G06 `lib/features/admin/admin_hotel_desk.dart:6497`

</details>

### BF-143. Technical shortcuts with no business effect

**What the console does today.** The Procurement Desk's owner check reads once, so 'Settings' and 'Delete request' do not appear or disappear when the account's department changes until the page redraws (admin_hotel_desk.dart:2575). The settings hub passes a snapshot that is often empty to the vendor pipeline dialog, which reloads by itself (procurement_settings.dart:142).

**Why it may be a mistake, or may be intended.** Minor; the second is already handled.

**If it is a mistake, what goes wrong.** Low.

**Question for you.** May the redesign tidy these without asking again?

- (a) Yes

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_hotel_desk.dart:2575`; `lib/features/admin/procurement_settings.dart:142`
- Related: G05, G07
- Merged from: G05 `lib/features/admin/admin_hotel_desk.dart:2575`; G07 `lib/features/admin/procurement_settings.dart:142`

</details>

### BF-144. Negative balances are shown in brackets

**What the console does today.** Statements print negative balances in parentheses, e.g. '(12,000)' (finance_statement.dart:73); money elsewhere uses the same rule ('(Rs 45,000)', admin_ui.dart:994).

**Why it may be a mistake, or may be intended.** Accounting convention.

**If it is a mistake, what goes wrong.** Sales staff read '(12,000)' as money owed to the agency.

**Question for you.** Keep brackets on accounts screens, and add 'credit' / 'owed' words for sales staff?

- (a) Yes
- (b) Brackets only, as today

<details><summary>Technical</summary>

- Where: `lib/features/admin/finance_statement.dart:73`
- Related: G11
- Merged from: G11 `lib/features/admin/finance_statement.dart:73`

</details>

## Added later from the flow studies

These 16 questions come from flow studies that each followed one job end to end through the console and were each re-read against the code by a second reviewer: 6 from FD (website catalogue and content), 9 from FE (campaign pages) and 1 from FB (procurement). They are numbered after BF-144, in the order they were added, so that no earlier number moves; each names the section it belongs to and the study that raised it.

### BF-145. 'Office address' in Contact & Footer is saved but shown nowhere

_Section: Everything else. Raised by the flow study FD (website catalogue and content), 3 December._

**What the console does today.** Website Content › Contact & Footer has an 'Office address' box (admin_content_cms.dart:74), saved into the website settings. Nothing reads it. The old storefront's footer reads those settings for the other contact details (footer.dart:25-27) but prints the address written in the code, AppConstants.officeStreet and officeArea (footer.dart:205-206). On the live website, mavensflytravel.com, the address is typed into each page by hand (BF-123).

**Why it may be a mistake, or may be intended.** The box may be left over from a plan to make the footer editable, or the address in the code may be meant to win. Nothing on screen says the box does nothing.

**If it is a mistake, what goes wrong.** After an office move, staff correct the address here and believe the website shows the new one; customers keep going to the old address.

**Question for you.** Should "Office address" in Contact & Footer drive the footer, or be removed?

- (a) Drive the footer and every page that shows the address (the live website would have to read it: see BF-123)
- (b) Remove the box
- (c) Keep it, labelled 'not shown on the website'

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_content_cms.dart:74`; `lib/core/widgets/footer.dart:25`; `lib/core/widgets/footer.dart:205`; `docs/admin-redesign/audit/FD-flow-catalogue-content.md:293`; `docs/admin-redesign/audit/FD-flow-catalogue-content.md:329`
- Related: FD F2, BF-123
- Raised by: flow study FD `docs/admin-redesign/audit/FD-flow-catalogue-content.md:354`

</details>

### BF-146. A visa price of 'TBC' is saved as PKR 0, and '32000.50' as PKR 3,200,050

_Section: Money and numbering. Raised by the flow study FD (website catalogue and content), 3 December._

**What the console does today.** In the visa editor each price tier is typed as 'label | price'. Every character of the price that is not a digit is removed and the rest is read as a number, or 0 when nothing is left (admin_visas.dart:309-312). So '30 days | TBC' or '30 days | on request' saves a PKR 0 tier, and '32000.50' saves PKR 3,200,050; the dialog simply closes (320). A visa's 'from' price is its lowest tier (content_models.dart:105-107), and on the old storefront the lowest of those is the homepage visa 'from' price (marketplace_section.dart:228-236).

**Why it may be a mistake, or may be intended.** Some visa fees are not known until the embassy confirms them, so 'TBC' may be a real need; but the console has no way to say it and turns it into a price without a word.

**If it is a mistake, what goes wrong.** A visa shows PKR 0 to customers and the homepage says visas 'from PKR 0'; or a fee typed with paisa becomes a hundred times higher.

**Question for you.** Is a visa tier with no price ("TBC") allowed, and how should the website show it?

- (a) Allowed: the website shows 'Price on request' and the tier does not count towards the 'from' price
- (b) Not allowed: Save refuses a tier without a number and says why

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_visas.dart:309`; `lib/features/admin/admin_visas.dart:320`; `lib/data/content/content_models.dart:105`; `lib/features/home/marketplace_section.dart:228`; `docs/admin-redesign/audit/FD-flow-catalogue-content.md:289`
- Related: G13, G13-P24, G13-P27, FD F4
- Raised by: flow study FD `docs/admin-redesign/audit/FD-flow-catalogue-content.md:354`

</details>

### BF-147. One package or visa tier at PKR 0 makes the homepage say 'from PKR 0'

_Section: Money and numbering. Raised by the flow study FD (website catalogue and content), 3 December._

**What the console does today.** On the old storefront the homepage Umrah and Tours 'from' prices are the lowest price among visible packages (marketplace_section.dart:219-225; repositories.dart:51), and the visa 'from' price is the lowest tier of any visa, hidden ones included (marketplace_section.dart:228-236). One package saved through 'Save at PKR 0' (admin_packages.dart:698-708), one package imported with a 0 price, or one visa tier saved as 0 (BF-146) therefore sets the whole category's 'from' price to PKR 0. The guard's words speak only of the one package: 'The public page will show this package at PKR 0.' (The live website has its own typed prices and is not affected: BF-123.)

**Why it may be a mistake, or may be intended.** A 0 is often a placeholder ('price on request'), which a 'from' price should probably skip; or the owner may want a free item to show.

**If it is a mistake, what goes wrong.** The homepage tells every visitor that Umrah packages or visas start 'from PKR 0'.

**Question for you.** Should the homepage "from" price ignore packages and tiers at PKR 0?

- (a) Yes: skip zero prices, and the 'Save at PKR 0' message says so
- (b) No: keep it, but the 'Save at PKR 0' message warns that the homepage will say 'from PKR 0'

<details><summary>Technical</summary>

- Where: `lib/features/home/marketplace_section.dart:219`; `lib/features/home/marketplace_section.dart:228`; `lib/data/repositories.dart:51`; `lib/features/admin/admin_packages.dart:698`; `docs/admin-redesign/audit/FD-flow-catalogue-content.md:290`
- Related: G13, G13-P24, FD F5, KP-139
- Raised by: flow study FD `docs/admin-redesign/audit/FD-flow-catalogue-content.md:354`

</details>

### BF-148. 'Hide' leaves a visa's pages and a news post's page open, and renaming a post breaks its links

_Section: Statuses. Raised by the flow study FD (website catalogue and content), 3 December._

**What the console does today.** Switching a visa's 'Visible' off (admin_visas.dart:174-177) drops it from the old storefront's Visas list only (visa_assistance_screen.dart:22-23). Its country page and its apply page look it up by address with no visibility check, so both still open from a saved link or a search result (visa_country_screen.dart:23-25; visa_apply_screen.dart:221-223), and its tiers still count towards the homepage visa 'from' price (marketplace_section.dart:228-236). A hidden news post leaves the news list (news_screens.dart:23-24) but its page still opens by link (113-115). A post's address is its title's words plus six characters of its id (cms_models.dart:635-640), so after a title change a link already shared shows 'Post not found.' (news_screens.dart:116-120).

**Why it may be a mistake, or may be intended.** Keeping a page reachable may be deliberate (a customer with a link can still read it); but the console's words 'Hide from site' and 'Visible' promise more than that.

**If it is a mistake, what goes wrong.** A visa hidden because its price is wrong can still be applied for by link and still sets the homepage price; correcting a news headline breaks every link already sent on WhatsApp.

**Question for you.** Should "Hide" on a visa or news post also close its page, and should a renamed post keep its old address working?

- (a) Hide closes the page (and a hidden visa leaves the 'from' price); a renamed post keeps its old address working
- (b) Hide closes the page (and a hidden visa leaves the 'from' price); a renamed post may change its address, as today
- (c) Keep pages open, and label the switch 'Hide from lists only'; a renamed post keeps its old address working
- (d) Keep pages open, and label the switch 'Hide from lists only'; a renamed post may change its address, as today

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_visas.dart:174`; `lib/features/visas/visa_assistance_screen.dart:22`; `lib/features/visas/visa_country_screen.dart:23`; `lib/features/visas/visa_apply_screen.dart:221`; `lib/features/news/news_screens.dart:23`; `lib/features/news/news_screens.dart:113`; `lib/data/models/cms_models.dart:635`; `docs/admin-redesign/audit/FD-flow-catalogue-content.md:306`
- Related: G13, G13-P40, FD F13, FD F9
- Raised by: flow study FD `docs/admin-redesign/audit/FD-flow-catalogue-content.md:354`

</details>

### BF-149. The first real review or FAQ removes every sample at once

_Section: Everything else. Raised by the flow study FD (website catalogue and content), 3 December._

**What the console does today.** For reviews, FAQs, airlines and booking documents the old storefront shows its built-in samples while no visible item exists. One visible item replaces the whole built-in list, and hiding the last one brings every sample back (home_screen.dart:883-886; reviews_screen.dart:61-64; faq_screen.dart:20-28; home_sections.dart:812-815, 935-938; booking_screen.dart:321-326). Offers have no samples: with none visible the band is not shown (home_sections.dart:37-40). The console says only 'Nothing yet — the site shows its built-in content until you add items here.' (admin_content_cms.dart:301-302), and nothing shows which set the storefront is showing.

**Why it may be a mistake, or may be intended.** All-or-nothing keeps the pages full before real content exists; but nothing warns that the first real item empties the rest of the section.

**If it is a mistake, what goes wrong.** Staff add one real review and the homepage drops from a full set of sample reviews to one; or they hide every real FAQ and the samples, possibly out of date, come back unnoticed.

**Question for you.** Should the first real review or FAQ replace all the samples at once, or should the samples be switched off by hand?

- (a) Replace all at once (as today), and the console says which set the website is showing
- (b) The samples stay until someone switches them off by hand

<details><summary>Technical</summary>

- Where: `lib/features/home/home_screen.dart:883`; `lib/features/info/reviews_screen.dart:61`; `lib/features/info/faq_screen.dart:20`; `lib/features/home/home_sections.dart:812`; `lib/features/home/home_sections.dart:935`; `lib/features/booking/booking_screen.dart:321`; `lib/features/home/home_sections.dart:37`; `lib/features/admin/admin_content_cms.dart:301`; `docs/admin-redesign/audit/FD-flow-catalogue-content.md:307`
- Related: G13, G13-P45, FD F14, BF-74
- Raised by: flow study FD `docs/admin-redesign/audit/FD-flow-catalogue-content.md:354`

</details>

### BF-150. Group tickets and imported packages can be published at PKR 0, and prices below zero are accepted

_Section: Money and numbering. Raised by the flow study FD (website catalogue and content), 3 December._

**What the console does today.** The group-ticket editor has no 'Save with no price?' question: a blank or '0' 'Selling price *' saves PKR 0 under 'Group ticket saved.' (admin_group_tickets.dart:869, 886). The package import accepts '0' as a price (its check only asks for a number, import_preview.dart:33-36) and writes it with no question (admin_packages.dart:395-397). The package editor accepts a minus sign: '-5000' passes the 'not a number' check and skips the zero question (admin_packages.dart:690-698) and is saved as PKR -5,000 (717-719); the rate editor reads it the same way (admin_services_cms.dart:462). Only the package editor asks before saving at PKR 0 (KP-139).

**Why it may be a mistake, or may be intended.** A 0 fare may be used as 'ask us' while a group is still being priced; a price below zero has no business meaning the code shows.

**If it is a mistake, what goes wrong.** A group appears on the old storefront's Group Tickets page at PKR 0; an imported 0 sets the homepage 'from' price to PKR 0 (BF-147); a minus price reaches the storefront and Service Costing.

**Question for you.** May a group ticket or an imported package be published at PKR 0 (or below)?

- (a) PKR 0 only after the 'Save with no price?' question packages already ask; below zero refused
- (b) Never: Save and import refuse PKR 0 and below with a message
- (c) No change

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_group_tickets.dart:869`; `lib/features/admin/admin_group_tickets.dart:886`; `lib/core/utils/export/import_preview.dart:33`; `lib/features/admin/admin_packages.dart:395`; `lib/features/admin/admin_packages.dart:690`; `lib/features/admin/admin_packages.dart:717`; `lib/features/admin/admin_services_cms.dart:462`; `docs/admin-redesign/audit/FD-flow-catalogue-content.md:308`
- Related: G13, G13-P2, G13-P3, FD F15, FD F5, KP-139
- Raised by: flow study FD `docs/admin-redesign/audit/FD-flow-catalogue-content.md:354`

</details>

### BF-151. 'Save draft' puts most of a live campaign's changes on the page at once

_Section: Statuses. Raised by the flow study FE (campaign pages), 3 December._

**What the console does today.** On a campaign that is live, 'Save draft' writes the ten 'Page content' lines, the trust strip and the old FAQ box to the draft, which waits for Publish (admin_marketing.dart:983; Publish copies it to the live page, 402-407; the page reads the live copy, campaign_screen.dart:139-141). Everything else is on the live page the moment the server confirms: the 34 'Campaign content' fields (fares, booking window, hero headline, terms, FAQ, group tiers), the three switches, the form questions, the 'Page visible from / until' dates and the search settings (admin_marketing.dart:979-991; the page reads them directly, campaign_screen.dart:154-162). The message says 'Saved as draft — verified on the server. Publish from the card when ready' (admin_marketing.dart:1068-1069), and the code's own header promises 'edits land on draft; Publish is the single act that copies draft over published' (10-12). Publish is hidden on a live campaign (BF-91), so the draft lines can go live only through Pause then Publish.

**Why it may be a mistake, or may be intended.** Some fields may be meant to change at once (a typo in the terms), but today's split follows how the data happens to be stored, not a decision.

**If it is a mistake, what goes wrong.** A staff member tries a new fare in the editor and presses 'Save draft'; paid-ad visitors see the new fare at once, under a message that says it is a draft.

**Question for you.** Should every campaign field wait for Publish, or only some?

- (a) Every field waits for Publish, with a 'Publish changes' button on live campaigns (data-shape change: separate approval)
- (b) Only some wait (you name which); the editor marks the others 'goes live at Save'
- (c) No change, but the Save message says which fields are already live

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_marketing.dart:979`; `lib/features/admin/admin_marketing.dart:1068`; `lib/features/admin/admin_marketing.dart:10`; `lib/features/admin/admin_marketing.dart:402`; `lib/features/marketing/campaign_screen.dart:139`; `lib/features/marketing/campaign_screen.dart:154`; `docs/admin-redesign/audit/FE-flow-campaign-pages.md:417`
- Related: G12, G12-P4, FE-1, FE-13, BF-91
- Raised by: flow study FE `docs/admin-redesign/audit/FE-flow-campaign-pages.md:403`

</details>

### BF-152. 'Pause', 'Archive' and an unpublished draft can leave a campaign page open with its form

_Section: Statuses. Raised by the flow study FE (campaign pages), 3 December._

**What the console does today.** The public page draws the 'ended' screen only when the campaign is not live AND has no future 'Page visible from' AND no future 'Booking OPENS at' moment (campaign_screen.dart:501-505); the form shows whenever the page is drawn and 'Show the ticket requirement form' is on (751-753). So 'Pause (page shows "promotion ended")' (admin_marketing.dart:363-368) and 'Archive' do not take a page off while its booking-open moment is in the future; a never-published draft with such a moment shows its draft wording and form to anyone with the link (campaign_screen.dart:139-141); and a published campaign past its 'Page visible until' date stays up the same way, though the editor says 'After this the page shows the campaign-ended message.' (admin_marketing.dart:1140-1141). In the repository's database rules anyone may read a campaign by its address, whatever its status (firestore.rules:395). The card says 'PAUSED' or 'DRAFT' meanwhile, and the renderer's own comment says 'paused/archived/out-of-window pages never leak their content' (campaign_screen.dart:248-250).

**Why it may be a mistake, or may be intended.** The 'booking opens later' rule was added so a page waiting for its booking window never says 'ended' (campaign_screen.dart:492-500); it was not meant to overrule Pause or a draft.

**If it is a mistake, what goes wrong.** Staff pause a campaign because its fare is wrong; advert visitors keep seeing the wrong fare and sending enquiries. A half-written draft is public, with a working form.

**Question for you.** Should 'Pause' always take the page off, even when booking opens later? Should an unpublished draft ever be visible by link?

- (a) Pause, Archive and draft always hide the page (a published page waiting for its window still shows 'opens soon')
- (b) Pause and Archive always hide the page; a draft may be opened by link for review, marked 'DRAFT'
- (c) Keep today's rule, but the card says 'Still visible: booking opens <date>'

<details><summary>Technical</summary>

- Where: `lib/features/marketing/campaign_screen.dart:501`; `lib/features/marketing/campaign_screen.dart:751`; `lib/features/marketing/campaign_screen.dart:248`; `lib/features/admin/admin_marketing.dart:365`; `lib/features/admin/admin_marketing.dart:1140`; `firestore.rules:395`; `docs/admin-redesign/audit/FE-flow-campaign-pages.md:418`
- Related: G12, G12-P5, G12-P30, FE-2, BF-91
- Raised by: flow study FE `docs/admin-redesign/audit/FE-flow-campaign-pages.md:404`

</details>

### BF-153. Campaign leads and results are filed under the page headline, not the campaign

_Section: Everything else. Raised by the flow study FE (campaign pages), 3 December._

**What the console does today.** Both public campaign forms stamp the lead's campaign name with the page's hero headline ('Hero title', or 'Main heading' when that is empty) (campaign_screen.dart:373-385, 470). The internal name on the card is never on the lead. The lead also carries the campaign address (marketing_lead_form.dart:193; flight_inquiry_section.dart:687), but Leads & CRM builds its 'Campaign' filter from the names (admin_leads.dart:685-689) and matches them exactly (235-236), and CRM Insights groups by the same name (admin_crm_insights.dart:44; marketing_perf.dart:122-123).

**Why it may be a mistake, or may be intended.** The headline is what the visitor saw, so it may have been chosen on purpose; but it is not the campaign: it changes, and two campaigns can share it.

**If it is a mistake, what goes wrong.** Renaming a running campaign's headline splits its leads into two names in the filter and in CRM Insights; a duplicated campaign, or a new one left on the Saudi headline, merges two campaigns' leads into one; nobody can go from a card to its leads with certainty.

**Question for you.** What is a campaign's name in reports: the internal name, the page headline, or the address?

- (a) The internal name, with leads grouped by the address behind it
- (b) The page headline (as today)
- (c) The address (/promo/<address>)

<details><summary>Technical</summary>

- Where: `lib/features/marketing/campaign_screen.dart:373`; `lib/features/marketing/campaign_screen.dart:470`; `lib/features/marketing/marketing_lead_form.dart:193`; `lib/features/flights/flight_inquiry_section.dart:687`; `lib/features/admin/admin_leads.dart:685`; `lib/features/admin/admin_leads.dart:235`; `lib/features/admin/admin_crm_insights.dart:44`; `lib/features/admin/marketing_perf.dart:122`; `docs/admin-redesign/audit/FE-flow-campaign-pages.md:422`
- Related: G02, G02-P14, FE-6, FE-5, FE-11, BF-112
- Raised by: flow study FE `docs/admin-redesign/audit/FE-flow-campaign-pages.md:405`

</details>

### BF-154. Two 'leads' and two 'conversion' figures for the same campaign

_Section: Everything else. Raised by the flow study FE (campaign pages), 3 December._

**What the console does today.** The campaign card shows '· N leads · X% conv' (admin_marketing.dart:317-319): 'leads' is a counter the visitor's browser adds to after a submit (campaign_screen.dart:303-311), and '% conv' is leads divided by page views (marketing_page.dart:143). CRM Insights counts the CRM lead records, grouped by headline (BF-153), and its 'conversion' is won leads divided by all leads, open ones included (BF-112); it counts only the newest 250 (BF-79). No screen says which figure the business should use.

**Why it may be a mistake, or may be intended.** Both are useful, one measures the page and the other the sales desk, but they share the same words.

**If it is a mistake, what goes wrong.** A marketing person compares the card with CRM Insights, sees different numbers under the same words, and moves advert money on the wrong one.

**Question for you.** Which "leads" and which "conversion" should the business use for advert decisions; show both, labelled?

- (a) Show both, labelled: 'enquiries per page visit' (page) and 'enquiries that became sales' (CRM)
- (b) Use the CRM figures only; the card links to them
- (c) Use the page counters only

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_marketing.dart:317`; `lib/features/marketing/campaign_screen.dart:303`; `lib/data/models/marketing_page.dart:143`; `lib/features/admin/admin_crm_insights.dart:44`; `docs/admin-redesign/audit/FE-flow-campaign-pages.md:426`
- Related: G02, G12, G02-P23, G12-P31, FE-10, FE-2, BF-112, BF-79
- Raised by: flow study FE `docs/admin-redesign/audit/FE-flow-campaign-pages.md:406`

</details>

### BF-155. On air-ticket campaigns the question editor changes nothing on the page

_Section: Everything else. Raised by the flow study FE (campaign pages), 3 December._

**What the console does today.** 'Air ticket' has a built-in question list (campaign_form_spec.dart:669), so the campaign editor shows editable questions and, once they are changed, 'EDITED FOR THIS CAMPAIGN'. But the public page always mounts the fixed flight enquiry form for air-ticket campaigns and never reads the campaign's questions (campaign_screen.dart:411-414; the questions are read only on the other branch, 460). Air ticket is the default campaign type (marketing_page.dart:331) and the type of the live Saudi page (admin_marketing.dart:577).

**Why it may be a mistake, or may be intended.** The flight form may be fixed on purpose, because it feeds the ticketing desk's own fields; but the editor was never told.

**If it is a mistake, what goes wrong.** A staff member rewords or removes a question on the Saudi page, sees 'EDITED FOR THIS CAMPAIGN' and believes the page asks it; customers still see the old questions.

**Question for you.** Should air-ticket campaigns be able to change their form questions, or should the editor say the air-ticket form is fixed?

- (a) They can change them like other campaigns (the flight form would have to read them: separate approval)
- (b) The editor says the air-ticket form is fixed and does not offer to edit it

<details><summary>Technical</summary>

- Where: `lib/features/marketing/campaign_form_spec.dart:669`; `lib/features/marketing/campaign_screen.dart:411`; `lib/features/marketing/campaign_screen.dart:460`; `lib/data/models/marketing_page.dart:331`; `lib/features/admin/admin_marketing.dart:577`; `docs/admin-redesign/audit/FE-flow-campaign-pages.md:420`
- Related: G12, G12-P36, FE-4, FE-3
- Raised by: flow study FE `docs/admin-redesign/audit/FE-flow-campaign-pages.md:407`

</details>

### BF-156. With 'Notify the team' off and no supplier routing, nobody hears of a campaign lead

_Section: Everything else. Raised by the flow study FE (campaign pages), 3 December._

**What the console does today.** The routing panel's switch 'Notify the team when a lead arrives' says only 'A campaign nobody is watching is how a paid click goes unanswered until the next morning.' (campaign_routing_panel.dart:191-199). When it is off, the server raises no 'New lead — <campaign>' notice (request-fanout.js:1312). Staff then hear of the lead only through the general 'New <service> request' notice (2021-2042), which is raised only on the path where suppliers were contacted; with 'No vendor routing' the request returns before it (1786), so nobody is told. The lead still lands in Leads & CRM and in the Central Leads sheet.

**Why it may be a mistake, or may be intended.** 'Off' may be meant for campaigns whose leads are worked from the sheet; but the switch does not say that off can mean silence.

**If it is a mistake, what goes wrong.** A paid campaign's enquiries sit unseen until someone happens to open Leads & CRM.

**Question for you.** With 'Notify the team' off, should anyone be told of a campaign lead?

- (a) Yes: the campaign's department is always told; the switch only stops the named people's alerts (server change: separate approval)
- (b) No: off means nobody, and the switch says so

<details><summary>Technical</summary>

- Where: `lib/features/admin/campaign_routing_panel.dart:191`; `functions/request-fanout.js:1312`; `functions/request-fanout.js:1786`; `functions/request-fanout.js:2021`; `docs/admin-redesign/audit/FE-flow-campaign-pages.md:425`
- Related: FE-9, E9, FE-12
- Raised by: flow study FE `docs/admin-redesign/audit/FE-flow-campaign-pages.md:408`

</details>

### BF-157. A new campaign starts on the Saudi promo's headline, fares and group rewards

_Section: Everything else. Raised by the flow study FE (campaign pages), 3 December._

**What the console does today.** 'New campaign' fills the 'Page content' lines from the Saudi promo's seed (admin_marketing.dart:684-691) and the 'Campaign content' block from the Saudi campaign seed (695-700): hero title 'Saudi Airlines Promo 2026' (marketing_page.dart:935), fares '115,000' and '140,000' (945-946), and the group rewards '1 Umrah visa free' for 20 tickets and '2 Umrah visas free' for 30 (955-958). A hotel or Umrah campaign must find and clear each of these among about sixty fields.

**Why it may be a mistake, or may be intended.** Starting from a full example shows staff what each field does; but it is always the same campaign, whatever is being sold.

**If it is a mistake, what goes wrong.** A field left unchanged goes out on the new page with the Saudi wording, fare or free-visa promise; a missed hero title files the new campaign's leads under the Saudi campaign (BF-153).

**Question for you.** Should a new campaign start blank, or from a chosen template?

- (a) From a campaign the staff member chooses, or blank
- (b) Always blank
- (c) No change (always the Saudi example)

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_marketing.dart:684`; `lib/features/admin/admin_marketing.dart:695`; `lib/data/models/marketing_page.dart:935`; `lib/data/models/marketing_page.dart:945`; `lib/data/models/marketing_page.dart:955`; `docs/admin-redesign/audit/FE-flow-campaign-pages.md:421`
- Related: G12, G12-P1, FE-5, FE-6, BF-75
- Raised by: flow study FE `docs/admin-redesign/audit/FE-flow-campaign-pages.md:409`

</details>

### BF-158. A campaign enquiry held on the Procurement Desk notifies nobody

_Section: Everything else. Raised by the flow study FE (campaign pages), 3 December._

**What the console does today.** Before any supplier is chosen, the server holds a request on the Procurement Desk when the pipeline is switched off, the service is switched off, automatic sending is off ('awaiting manual send') or a question the service requires is empty (request-fanout.js:1622-1636). A held request is recorded as not done (1540-1543), and the campaign's 'New lead' notice is raised only for a done record (1515-1517). So nobody is told, even with 'Notify the team' on, until someone releases the request from the desk. The lead's department and owner are still set.

**Why it may be a mistake, or may be intended.** Holding protects suppliers from unfinished requests; it was probably not meant to silence the sales side as well.

**If it is a mistake, what goes wrong.** A customer from a paid advert waits while the request sits held; nobody in the campaign's team knows it exists.

**Question for you.** When a campaign enquiry is held on the Procurement Desk, should the campaign's people still be told at once?

- (a) Yes: tell them on arrival, whatever happens with suppliers (server change: separate approval)
- (b) No: they are told only when the desk releases it (as today)

<details><summary>Technical</summary>

- Where: `functions/request-fanout.js:1622`; `functions/request-fanout.js:1540`; `functions/request-fanout.js:1515`; `docs/admin-redesign/audit/FE-flow-campaign-pages.md:428`
- Related: FE-12, FE-9, E9
- Raised by: flow study FE `docs/admin-redesign/audit/FE-flow-campaign-pages.md:410`

</details>

### BF-159. 'Duplicate' drops the campaign's own questions, and can drop its routing without a word

_Section: Permissions and data loss. Raised by the flow study FE (campaign pages), 3 December._

**What the console does today.** 'Duplicate as a new campaign' copies the draft (or the live content), the campaign block and the routing, but builds the new page without the edited questions (admin_marketing.dart:515-537), so the copy asks the standard questions for its service. If reading the original's routing fails, the error is swallowed (506) and the copy is saved with unconfigured routing (513-514); the message 'Duplicated as <address> (draft) — edit and publish when ready.' (550-551) shows all the same.

**Why it may be a mistake, or may be intended.** Starting a copy from the standard questions may be meant as a clean start; losing the routing silently is not explained anywhere.

**If it is a mistake, what goes wrong.** A marketing person copies a campaign whose questions were tuned for an offer, publishes the copy and collects the wrong answers; or the copy has no routing and its enquiries go to no supplier.

**Question for you.** Should 'Duplicate' copy the original's own questions, or should every copy start from the standard questions?

- (a) Copy the original's questions, and refuse or warn when the routing cannot be read
- (b) Start from the standard questions, and the message says so

<details><summary>Technical</summary>

- Where: `lib/features/admin/admin_marketing.dart:506`; `lib/features/admin/admin_marketing.dart:513`; `lib/features/admin/admin_marketing.dart:515`; `lib/features/admin/admin_marketing.dart:550`; `docs/admin-redesign/audit/FE-flow-campaign-pages.md:430`
- Related: G12, G12-P18, FE-14, FE-6
- Raised by: flow study FE `docs/admin-redesign/audit/FE-flow-campaign-pages.md:411`

</details>

### BF-160. Enquiries and bookings from the forms on mavensflytravel.com never appear on the Procurement Desk

_Section: Everything else. Raised by the flow study FB (procurement), 3 December._

**What the console does today.** The live website, mavensflytravel.com, is a separate static site (BF-123). Its enquiry and trip-plan forms save to 'inquiries' (mavensflyhtml assets/js/mf-enquiry.js:76, mf-plan.js:102); the site also has code that would save a record there when a visitor taps a WhatsApp button (mf-attribution.js:156), but no page calls it and its package and visa booking forms save to 'bookings' (mf-booking.js:154, mf-visa.js:128); none of its forms writes a procurement request. The server sends both kinds to suppliers, as it does procurement requests (functions/request-fanout.js:82; server/triggers.js:274), and Leads & CRM lists both (admin_providers.dart:213-235), but the Procurement Desk lists only procurement requests (admin_hotel_desk.dart:62-67). So a lead from these forms reaches suppliers and Leads & CRM, but never the desk where quotes are compared, approved and sent to the customer. Requests from campaign pages do reach the desk: the campaign form saves a procurement request (marketing_lead_form.dart:134; campaign_submission.dart:58-60), and campaign pages open today on the console's own address and the old storefront addresses, not on mavensflytravel.com (BF-123; A05-91 in the public-site audit). Where suppliers' replies to a website lead end up was not followed.

**Why it may be a mistake, or may be intended.** Website leads may be meant to be worked from Leads & CRM, with suppliers contacted only for information; or the desk was built for the old storefront, whose forms write procurement requests (FB step 1b; hotel_request.dart:147, service_request.dart:116), and the new site's forms were never connected to it.

**If it is a mistake, what goes wrong.** A supplier may quote for a website customer, and because the lead is not on the desk, nobody there compares or approves that quote; the customer waits, or staff ask the same suppliers again by hand.

**Question for you.** Should enquiries and bookings from the forms on mavensflytravel.com appear on the Procurement Desk, like requests typed in the console?

- (a) Yes: they become desk requests (server change: separate approval)
- (b) No: they are worked from Leads & CRM only, and the server stops sending them to suppliers (server change: separate approval)
- (c) No change for now; the desk says plainly that requests from the website's forms are not listed there

<details><summary>Technical</summary>

- Where: `functions/request-fanout.js:82`; `server/triggers.js:274`; `lib/features/admin/admin_hotel_desk.dart:62`; `lib/features/admin/admin_providers.dart:213`; `lib/features/marketing/marketing_lead_form.dart:134`; `lib/features/marketing/campaign_submission.dart:58`; `mavensflyhtml/assets/js/mf-enquiry.js:76`; `mavensflyhtml/assets/js/mf-plan.js:102`; `mavensflyhtml/assets/js/mf-attribution.js:156`; `mavensflyhtml/assets/js/mf-booking.js:154`; `mavensflyhtml/assets/js/mf-visa.js:128`; `docs/admin-redesign/audit/FB-flow-procurement.md:42`
- Related: FB step 1b, BF-123, A05-91
- Raised by: flow study FB `docs/admin-redesign/audit/FB-flow-procurement.md:42`

</details>

