# Status flags.
F = []
def add(**k): F.append(dict(sec='status', **k))

add(title="Saving someone else's quotation moves it into the saver's name and back to 'Draft'",
 src=[42, 74, 76], xwhere=["functions/quotation-native.js:322"],
 today="The builder's save never sends a status, so every save carries the default 'Draft' (quotation_adapter.dart:199), and 'prepared by' is always the person pressing Save (admin_quotation_builder.dart:606-620). The server takes these values first (functions/quotation-native.js:322-323). The list shows staff only rows whose 'prepared by' is their name (admin_quotation_list.dart:176, 245-246). 'Open quotation' from the bookings tab also hands the builder the viewer's name as preparer (admin_quotation_bookings.dart:262).",
 why="'The last person to save owns it' may be intended, and if every save is a new quotation ({BF:resave}) it does less harm. It looks wrong if saves are meant to update the original.",
 risk="A manager corrects an agent's Confirmed quotation: it now shows 'Draft', moves to the manager's name, and disappears from the agent's own list.",
 question="When someone corrects another agent's quotation, whose name and which status should it keep?",
 opts=["Keep the original agent and the current status", "Move to whoever saved it, keep the status", "As today (saver's name, Draft)"])

add(title="A quotation's status can be set to anything, and 'Paid Closed' creates no booking",
 src=[49, 56], xwhere=["lib/features/admin/quotation/admin_quotation_models.dart:72"],
 today="The status dropdown offers all nine statuses and sends whichever is chosen; the screen enforces no order (Draft straight to 'Paid Closed', 'Cancelled' back to 'Confirmed', 'Expired' by hand) (admin_quotation_builder.dart:2821). The server creates a booking for 'Confirmed', 'Partially Paid' and 'Fully Paid' (functions/quotation-native.js:486). 'Paid Closed' (admin_quotation_models.dart:72) is not in that list, so it creates no booking, while the console calls all four the 'confirmed family' (80) and the note says only 'A confirmed status creates the booking'.",
 why="Free movement may be intended, or the order may be checked on the server. The server is documented as copying the live sheet exactly. The status words are sent to the server and must not change.",
 risk="An agent moves a quotation straight to 'Paid Closed'; no booking number is created and no voucher can be issued; or a cancelled quotation is moved back to 'Confirmed' and a second booking appears.",
 question="Should 'Paid Closed' create a booking like the other confirmed statuses, and should the console stop backwards moves (for example Cancelled to Confirmed)?",
 opts=["Yes to both (server change for the first)", "Only stop backwards moves (screen only)", "Only explain on screen which statuses create a booking", "No change"])

add(title="A procurement request's status can jump anywhere, and 'Set final rate' reopens a confirmed request",
 src=[79, 108, 78],
 today="'Move to:' offers Under review, Rate selected, Awaiting customer, Payment pending, Confirmed, Completed and Cancelled at all times; only Cancelled asks first (admin_hotel_desk.dart:4155). 'Rate selected' can be set without a rate, 'Confirmed' or 'Completed' without payment, and 'Completed' can go back to 'Under review'. Three delivery statuses are kept for the system (4148-4154). 'Set final rate' always moves the request to 'Rate selected' and overwrites the selling price, whatever the current status and with no permission check on screen (4087).",
 why="Freedom for the desk may be intended (a re-price). It means the customer's tracker can show a state the request has not reached.",
 risk="A customer whose booking is Confirmed sees their tracker go back to 'Rate selected' after a re-price; a request marked Completed without payment drops out of every 'needs attention' list.",
 question="Should the desk be allowed to move a request backwards, or to Confirmed without payment?",
 opts=["Yes, as today", "Allowed, but ask first and say what the customer will see", "No: only forward, in order"])

add(title="Booking stages never move except to 'Cancelled', and every new booking starts as 'Confirmed'",
 src=[160, 165],
 today="`BookingRepo.setStage` is the only way to move a booking between Confirmed, Processing, Ready for travel, Travelling, Travel completed, Completed and On hold, and nothing calls it (booking_repo.dart:142). Every booking is created with stage Confirmed, service 'On request', the creator as assignee and confirmed time = now (booking_quick_add.dart:641).",
 why="It reads as unfinished. But the booking alerts (functions/booking-alerts.js) and the sheet mirror key on stage, so adding a stage control changes what alerts fire. 'Confirmed by the customer, not yet by the supplier' is the stated meaning of a new booking.",
 risk="Every booking stays 'Confirmed' through travel and after the customer returns; nothing can be marked 'Travelling' or 'Completed', so lists never shrink.",
 question="Should staff be able to move a booking through its stages?",
 opts=["Yes (and alerts will follow the stage)", "Only 'Completed' by hand", "No: keep stages as they are"])

add(title="A cancelled booking stays fully editable",
 src=[178], xwhere=["functions/booking-voucher.js:167"],
 today="After cancellation, 'Add service', service edits, task ticks and 'Raise invoice' are all still offered, because the only check is bookings.update (booking_detail.dart:354). Only the voucher is refused, by the server (functions/booking-voucher.js:167).",
 why="A refund or penalty may still need recording, so it may be deliberate. Nothing on screen says the booking is closed apart from the CANCELLED pill.",
 risk="Staff add a service or raise an invoice on a cancelled booking by mistake and the customer is billed.",
 question="Should a cancelled booking become read-only apart from 'Mark refund paid'?",
 opts=["Yes", "Read-only except refunds, notes and documents", "No change"])

add(title="A lead is marked 'Won' only when the booking is saved with 'Save & Open'",
 src=[179, 252, 164], xrel=["G08-P8", "G08-P60"],
 today="'Convert to booking' marks the lead Won only after Add booking returns a booking, which happens only on 'Save & Open' (admin_leads.dart:1651, 1656). 'Save & New' or 'Save & Duplicate' followed by 'Done' creates the booking and leaves the lead open. The Won write is a second step; if it fails, the booking exists while the lead stays open. When a booking already exists for the same lead or request reference, `create()` returns it flagged `alreadyExisted` (booking_repo.dart:87) and the form ignores the flag, so later saves in a 'Save & New' sitting opened from a lead write nothing.",
 why="The rule 'a lead converts once, and becomes Won through its own method' is sound; two of the three exits skip it.",
 risk="Converted leads stay open and keep appearing in follow-ups; conversion figures understate sales.",
 question="Should every save from 'Convert to booking' mark the lead Won?",
 opts=["Yes", "No change"])

add(title="A cancelled booking still gets a numbered voucher stamped CANCELLED",
 src=[75],
 today="The voucher form says 'Vouchers are price-free with an APPROVED stamp' (admin_quotation_bookings.dart:617). The server stamps the voucher CANCELLED when the booking is cancelled, and refuses a booking that is neither confirmed nor cancelled (functions/quotation-native.js:1396-1404).",
 why="Written as a rule ('a cancelled booking prints a CANCELLED voucher'); the sentence on screen is then not always true.",
 risk="Small: staff are surprised by a CANCELLED voucher, or send one to a hotel by mistake.",
 question="Keep cancelled vouchers (and change the sentence on screen)?",
 opts=["Yes", "No: refuse vouchers for cancelled bookings (server change)"])

add(title="Status filters and colours group things differently from what the words say",
 src=[90, 95, 72],
 today="On the Procurement Desk the 'Completed' filter includes cancelled requests; 'Approved' covers Rate selected up to Confirmed; 'Open' stops before Quotations received (admin_hotel_desk.dart:561). The desk's status pills are red for Cancelled, green for Completed and Confirmed, and the same gold for the ten other statuses (3827). In the quotation list, Partially Paid shares a colour with Sent, and Cancelled is a quieter grey than Expired's red (admin_quotation_list.dart:203; decision written at 191-202).",
 why="'Completed' may mean 'done' to the desk; the quotation colours are a written decision.",
 risk="A manager filters 'Completed' to count finished sales and includes cancellations; ten different desk states look identical.",
 question="May the redesign split 'Completed' and 'Cancelled' into two filters and give each working status its own colour (no change to stored statuses)?",
 opts=["Yes", "No"])

add(title="Quotation KPI cards count some quotations twice",
 src=[59], xwhere=["test/quotation_phase2_test.dart:479"],
 today="'Sent to customer' counts Sent plus Follow-up; 'Follow-up needed' counts Follow-up again; 'Confirmed' counts Confirmed, Partially Paid, Fully Paid and Paid Closed. Tapping a card filters by one status only (admin_quotation_list.dart:631). test/quotation_phase2_test.dart:479-480 records 'Sent 2 (sent+followUp)' as intended.",
 why="Intended and test-pinned; but the tap shows fewer rows than the card counts.",
 risk="Low: an agent taps 'Sent to customer: 5' and sees 3 rows.",
 question="Keep the counts, and make the tap show the same rows the card counts?",
 opts=["Yes", "Keep exactly as today"])

add(title="Group ticket status follows the seats left",
 src=[260],
 today="On save, 0 seats forces 'soldOut'; seats above 0 turn a chosen 'soldOut' back into 'available'; only 'closed' stays manual (admin_group_tickets.dart:855).",
 why="A stated rule ('Seats gone › sold out automatically').",
 risk="Low: staff choose 'Sold out' with seats left and it changes back without a message.",
 question="Keep the rule and explain it next to the status box?",
 opts=["Yes", "No"])

add(title="A campaign's life cycle: restore goes to draft, live edits cannot be republished",
 src=[243, 244],
 today="Restoring a campaign from the archive sets it to 'draft', not its old status (admin_marketing.dart:384). 'Publish' is offered only when the status is not 'published' (339).",
 why="Probably deliberate safety ('pause before change').",
 risk="Edits to a live campaign's draft cannot be pushed live without taking the campaign offline first.",
 question="Should a live campaign get 'Publish changes' without pausing?",
 opts=["Yes", "No: pause first, as today"])

add(title="Supplier WhatsApp template states: switched off blocks sends, deleted falls back",
 src=[144, 145, 135, 143],
 today="A registered template that is switched off BLOCKS sends for its service and event; deleting it makes sends fall back to plain text (admin_wa_vendor_templates.dart:425), yet the delete confirmation advises 'Consider disabling it instead' (871-872). Both 'approved' and the older 'valid' count as approved (316). The pipelines dialog counts a template as live without checking Meta approval (vendor_pipeline_dialogs.dart:919). The ID check accepts 30 or more characters while the message says 34 (439).",
 why="The blocking rule is stated in the file header (11-13); the two spellings cover older records.",
 risk="An editor disables a template thinking messages will go as plain text, and supplier messages stop entirely.",
 question="Keep 'switched off = no messages'?",
 opts=["Yes, and fix the delete advice and the two coverage counts to agree", "No: switched off should fall back to plain text"])

add(title="Service switches the console writes but does not read",
 src=[156, 134],
 today="The registry's per-service `enabled` and `name` are written in the vendor pipeline dialog and read by the server (functions/service-registry.js:80); no console screen reads them (vendor_pipeline_dialogs.dart:75), although the dialog says a disabled service is 'hidden from the desk filter' and the name is 'Shown to staff and vendors'. Saving stamps every service with the same 'updated' time, changed or not (1149).",
 why="Either the console was meant to honour them or the sentences are out of date.",
 risk="The owner switches a service off expecting the desk filter to hide it; it does not.",
 question="Should the desk honour a disabled service and its display name?",
 opts=["Yes", "No: correct the sentences"])

add(title="Delivery health shows red for suppliers that are merely not set up",
 src=[33, 34, 40, 278], xwhere=["test/delivery_test.dart:1"],
 today="On the EMAIL log a row is failed whenever 'ok' is not exactly true (admin_logs.dart:208). A send-out with suppliers but no deliveries is drawn as failed even when every supplier is 'not configured' (admin_delivery.dart:367), in line with test/delivery_test.dart. '<n> suppliers checked' counts suppliers whose result is 'not configured' (344). The Email & AI health text calls every value other than 'smtp' 'the Google Gateway fallback' (admin_email_ai.dart:249).",
 why="Red may be the intended alarm for 'reached nobody'.",
 risk="Staff learn to ignore red; a real delivery failure is missed among 'not configured' rows.",
 question="Should 'not set up' be shown separately from 'failed'?",
 opts=["Yes (amber, with 'set up' link)", "No: red for anything that reached nobody"])
