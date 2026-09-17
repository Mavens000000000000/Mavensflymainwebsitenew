/// Writing confirmed bookings.
///
/// ── FIVE WAYS TO DUPLICATE SOMETHING, ALL AVOIDED HERE ─────────────────
///
/// The architecture audit found five distinct ways a booking module can
/// create a record that already exists. Every one of them is a comment
/// on the method that would have done it:
///
///   1. a second SALE VOUCHER for the same money — this file posts
///      nothing to the ledger at all;
///   2. a second PARTY (customer) — nothing here calls `partyIdFor`;
///   3. a second FAN-OUT, WhatsApping the vendor panel about a booking
///      that is already done — `confirmedBookings` is deliberately not
///      one of the fan-out's SOURCES;
///   4. a second CENTRAL-REGISTER ROW — the booking carries the lead's
///      existing request reference rather than minting a new one;
///   5. a second CRM LEAD — conversion UPDATES the lead it came from.
library;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../data/doc_numbers.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/booking_spec.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/hotel_procurement.dart';

/// What happened, so the caller can say something true.
class BookingSaveResult {
  const BookingSaveResult(this.booking, {this.alreadyExisted = false});
  final ConfirmedBooking booking;

  /// The lead had already been converted. The existing booking is
  /// returned rather than a second one being made.
  final bool alreadyExisted;
}

/// One entry in a booking's own history.
///
/// Written by the same methods that change the booking, in the same
/// batch, so a change that landed always has a line explaining it and a
/// line never describes a change that did not.
Map<String, dynamic> _event(String what, String by, {String detail = ''}) => {
      'what': what,
      'detail': detail,
      'by': by,
      'at': DateTime.now().toUtc().toIso8601String(),
    };

class BookingRepo {
  BookingRepo(this._db, this._me);
  final FirebaseFirestore _db;

  /// The signed-in operator's email — every write is attributed.
  final String _me;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('confirmedBookings');

  /// Has this lead already been converted?
  ///
  /// A `get` on an equality query, not a scan: the second press of a
  /// button that took three seconds the first time is how duplicates
  /// are made, and the operator will press it.
  Future<ConfirmedBooking?> bookingForLead(String leadId) async {
    if (leadId.isEmpty) return null;
    final q = await _col.where('leadId', isEqualTo: leadId).limit(1).get();
    if (q.docs.isEmpty) return null;
    return ConfirmedBooking.fromMap(q.docs.first.id, q.docs.first.data());
  }

  /// Has this REQUEST already been converted? Same reasoning.
  Future<ConfirmedBooking?> bookingForRequest(String requestRef) async {
    if (requestRef.isEmpty) return null;
    final q =
        await _col.where('requestRef', isEqualTo: requestRef).limit(1).get();
    if (q.docs.isEmpty) return null;
    return ConfirmedBooking.fromMap(q.docs.first.id, q.docs.first.data());
  }

  /// Creates a booking and its opening checklist.
  ///
  /// The document id IS the number, so a retry of a request that already
  /// landed updates the same document instead of minting a second — the
  /// rule `invoices/{RCP-number}` already follows.
  Future<BookingSaveResult> create(ConfirmedBooking draft) async {
    final existingByLead = await bookingForLead(draft.leadId);
    if (existingByLead != null) {
      return BookingSaveResult(existingByLead, alreadyExisted: true);
    }
    final existingByReq = await bookingForRequest(draft.requestRef);
    if (existingByReq != null) {
      return BookingSaveResult(existingByReq, alreadyExisted: true);
    }
    final now = DateTime.now().toUtc();
    // The checklist comes from the components' own templates, so a
    // booking is never created with an empty task list that somebody
    // has to remember to fill in.
    final tasks = <BookingTask>[
      for (final c in draft.components)
        ...tasksForComponent(c, createdAt: now, owner: draft.assignedTo),
      ...draft.tasks,
    ];
    final booking = draft
        .copyWith(tasks: tasks, confirmedAt: draft.confirmedAt ?? now)
        .rollUp(now: now);
    final ref = _col.doc(booking.number);
    final batch = _db.batch()
      ..set(ref, {...booking.toMap(), 'createdBy': _me},
          SetOptions(merge: true))
      ..set(ref.collection('timeline').doc(),
          _event('Booking created', _me,
              detail: '${booking.components.length} service(s)'));
    await batch.commit();
    return BookingSaveResult(booking);
  }

  /// Saves an edited booking, re-deriving everything derived.
  ///
  /// Due dates are recomputed here because they are RULES: when a
  /// flight moves three days, thirty derived deadlines move with it, and
  /// a task list still pointing at last week is a schedule the desk
  /// works to and misses.
  Future<ConfirmedBooking> save(ConfirmedBooking b,
      {String what = 'Booking updated', String detail = ''}) async {
    final next = b
        .copyWith(
          tasks: recomputeDueDates(b.tasks, b.components,
              createdAt: b.createdAt ?? DateTime.now().toUtc()),
        )
        .rollUp();
    final ref = _col.doc(next.number);
    final batch = _db.batch()
      ..set(ref, next.toMap(), SetOptions(merge: true))
      ..set(ref.collection('timeline').doc(),
          _event(what, _me, detail: detail));
    await batch.commit();
    return next;
  }

  /// Moves the booking's commercial stage.
  Future<void> setStage(ConfirmedBooking b, BookingStage stage,
      {String why = ''}) async {
    if (stage == b.stage) return;
    await save(b.copyWith(stage: stage),
        what: 'Status › ${stage.label}', detail: why);
  }

  /// The refund went back. Clears the chase — banner, refunds-owed
  /// list, report and the sheet's "Refund Paid" — and nothing else: the
  /// money itself is posted against the invoice, not here.
  Future<void> markRefundPaid(ConfirmedBooking b) async {
    if (!b.cancellation.refundOutstanding) return;
    await save(
      b.copyWith(
          cancellation: b.cancellation
              .copyWith(refundPaidAt: DateTime.now().toUtc())),
      what: 'Refund paid',
      detail: 'PKR ${b.cancellation.refundDuePkr} returned to the customer',
    );
  }

  /// Cancels, with the refund position recorded.
  ///
  /// A booking marked cancelled and nothing else is how money is lost
  /// quietly — nobody can see which cancellations still owe the customer
  /// something. The refund figure is recorded here and CHASED by the
  /// dashboard; it is not posted, because a refund voucher belongs to
  /// the invoice and posting a second one would double the reversal.
  Future<void> cancel(
    ConfirmedBooking b, {
    required String reason,
    int penaltyPkr = 0,
    int refundDuePkr = 0,
  }) async {
    await save(
      b.copyWith(
        stage: BookingStage.cancelled,
        cancellation: BookingCancellation(
          at: DateTime.now().toUtc(),
          by: _me,
          reason: reason,
          penaltyPkr: penaltyPkr,
          refundDuePkr: refundDuePkr,
        ),
      ),
      what: 'Cancelled',
      detail: [
        reason,
        if (penaltyPkr > 0) 'penalty PKR $penaltyPkr',
        if (refundDuePkr > 0) 'refund due PKR $refundDuePkr',
      ].join(' · '),
    );
  }

  /// Ticks, blocks, waives or reopens one task.
  Future<void> setTask(ConfirmedBooking b, String code, TaskState state,
      {String waivedReason = ''}) async {
    final now = DateTime.now().toUtc();
    final next = [
      for (final t in b.tasks)
        if (t.code != code)
          t
        else
          t.copyWith(
            state: state,
            doneAt: state == TaskState.done ? now : null,
            doneBy: state == TaskState.done ? _me : '',
            // A waiver without a reason is a tick pretending to be a
            // decision, and the difference is what a dispute turns on.
            waivedReason: state == TaskState.waived ? waivedReason : '',
          ),
    ];
    final title = b.tasks
        .where((t) => t.code == code)
        .map((t) => t.title)
        .join();
    await save(b.copyWith(tasks: next),
        what: '${state.label}: $title', detail: waivedReason);
  }

  /// Adds a component and the work it implies.
  Future<ConfirmedBooking> addComponent(
      ConfirmedBooking b, BookingComponent c) async {
    final now = DateTime.now().toUtc();
    return save(
      b.copyWith(
        components: [...b.components, c],
        tasks: [
          ...b.tasks,
          ...tasksForComponent(c, createdAt: now, owner: b.assignedTo),
        ],
      ),
      what: 'Added ${bookingSpecFor(c.kind).label}',
      detail: c.supplierName,
    );
  }

  /// Replaces one component in place.
  Future<ConfirmedBooking> updateComponent(
      ConfirmedBooking b, BookingComponent c) async {
    return save(
      b.copyWith(components: [
        for (final x in b.components) if (x.id == c.id) c else x,
      ]),
      what: 'Updated ${bookingSpecFor(c.kind).label}',
      detail: c.supplierRef,
    );
  }
}

/// Builds a booking draft from a CRM lead.
///
/// Pure, so the mapping is testable without Firebase — and the mapping
/// is where a conversion silently loses the customer's phone number or
/// their request reference.
///
/// Everything it can carry over, it carries: the brief's rule is that
/// the operator only fills in what is genuinely new.
ConfirmedBooking bookingFromLead(
  Lead lead, {
  required String serviceKind,
  String number = '',
  String assignedTo = '',
  DateTime? now,
}) {
  final at = (now ?? DateTime.now()).toUtc();
  final component = BookingComponent(
    id: 'c1',
    kind: serviceKind,
    pax: 0,
    // The lead's own estimate of what this is worth. Zero when nobody
    // has said — never a guess, because a fabricated sell price becomes
    // a margin figure the owner makes decisions on.
    sellPkr: lead.valuePkr,
  );
  return ConfirmedBooking(
    number: number.isEmpty ? newBookingNumber(on: at) : number,
    customerName: lead.name,
    phone: lead.phone,
    email: lead.email,
    dept: lead.dept,
    assignedTo: assignedTo.isEmpty ? lead.assignedTo : assignedTo,
    // The lead's EXISTING reference. Minting a new one here would put a
    // second row in the Central Leads register for one customer.
    requestRef: lead.requestRef,
    leadId: lead.id,
    leadCollection: lead.collection,
    components: [component],
    notes: lead.summary,
    confirmedAt: at,
    createdAt: at,
  );
}

/// Builds a booking draft from a procurement request.
///
/// The richer path: a request that reached a vendor already carries the
/// dates, the pax counts and the supplier, and re-typing them is how a
/// booking ends up disagreeing with the request it came from.
ConfirmedBooking bookingFromRequest(
  HotelRequest r, {
  String number = '',
  String assignedTo = '',
  DateTime? now,
}) {
  final at = (now ?? DateTime.now()).toUtc();
  final kind = kBookingSpecs.containsKey(r.service) ? r.service : 'other';
  final deadlines = <BookingDeadline>[
    if (r.hasCheckIn)
      BookingDeadline(
        kind: DeadlineKind.serviceStart,
        at: r.checkIn.toUtc(),
      ),
  ];
  return ConfirmedBooking(
    number: number.isEmpty ? newBookingNumber(on: at) : number,
    customerName: r.customerName,
    phone: r.phone,
    email: r.email,
    // HotelRequest carries no department of its own — the desk derives
    // it from the service, through the SHARED matcher rather than a
    // fourth private table.
    dept: (departmentForService(r.service) ?? kUnroutedDepartment).id,
    assignedTo: assignedTo,
    requestRef: r.number,
    components: [
      BookingComponent(
        id: 'c1',
        kind: kind,
        // A request that was quoted and won is confirmed with US, not
        // yet with the supplier — that is the whole point of the two
        // status levels. It starts as requested and becomes confirmed
        // when a reference arrives.
        status: ComponentStatus.requested,
        startAt: r.hasCheckIn ? r.checkIn.toUtc() : null,
        endAt: r.hasCheckOut ? r.checkOut.toUtc() : null,
        pax: r.hasPax ? r.adults + r.children : 0,
        // Deliberately NOT prefilled. `sellingPkr` is written onto the
        // request document by the desk but is not on the model, and
        // inventing a figure here would become a margin the owner makes
        // decisions on. The operator types what was actually sold.
        sellPkr: 0,
        deadlines: deadlines,
        fields: {
          if (r.city.isNotEmpty) 'city': r.city,
          if (r.hotelName.isNotEmpty) 'hotelName': r.hotelName,
          if (r.hasRooms) 'rooms': r.rooms,
          if (r.adults > 0) 'adults': r.adults,
          if (r.children > 0) 'children': r.children,
        },
      ),
    ],
    notes: r.notes,
    confirmedAt: at,
    createdAt: at,
  );
}
