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
import 'booking_line_changes.dart';
import 'booking_line_merge.dart';
import 'ops/ops_model.dart';
import 'ops/ops_time.dart';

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
///
/// [componentIds] names the services it is about and [changes] what
/// changed on them (booking_line_changes.dart): a stay's window finds its
/// own history by them. Both are left out when there is nothing to name.
Map<String, dynamic> bookingTimelineEvent(String what, String by,
        {String detail = '',
        List<String> componentIds = const [],
        List<Map<String, String>> changes = const []}) =>
    {
      'what': what,
      'detail': detail,
      'by': by,
      'at': DateTime.now().toUtc().toIso8601String(),
      if (componentIds.isNotEmpty) 'componentIds': componentIds,
      if (changes.isNotEmpty) 'changes': changes,
    };

/// The name every write in this file used before [bookingTimelineEvent]
/// was public; kept so nothing else changes.
Map<String, dynamic> _event(String what, String by, {String detail = ''}) =>
    bookingTimelineEvent(what, by, detail: detail);

/// A save refused in plain words; nothing was written. toString() is the
/// message, so the editor shows `Not saved — nothing was written.`
/// followed by the message, and not `Bad state: …`.
class BookingSaveRefused implements Exception {
  const BookingSaveRefused(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Everything derived, re-derived: the task due dates from their rules
/// and the cached travel and deadline dates from the components.
///
/// The one derivation every write of a whole booking goes through:
/// [BookingRepo.save], the service editor's transactional save and the
/// boards' line presses, so the three can never drift apart.
ConfirmedBooking rederiveBooking(ConfirmedBooking b, {DateTime? now}) {
  final at = (now ?? DateTime.now()).toUtc();
  return b
      .copyWith(
        tasks: recomputeDueDates(b.tasks, b.components,
            createdAt: b.createdAt ?? at),
      )
      .rollUp(now: at);
}

/// What a change made to the FRESH booking inside [BookingRepo.saveFresh]
/// decided: the booking to write, or a refusal in plain words.
sealed class FreshChange {}

final class FreshNext extends FreshChange {
  FreshNext(this.next);
  final ConfirmedBooking next;
}

final class FreshRefused extends FreshChange {
  FreshRefused(this.message);
  final String message;
}

/// Cancels [fresh], unless somebody already did: a second cancel used to
/// overwrite the first one's reason, penalty and refund.
FreshChange withCancellation(ConfirmedBooking fresh, BookingCancellation c) {
  if (fresh.stage == BookingStage.cancelled) {
    final at = fresh.cancellation.at;
    final on = at == null
        ? ''
        : ' on ${shortDate(OpsDay.ofInstant(at, OpsZone.pk.offsetHours), weekday: false)}';
    // Who, as the boards name people: the part of the address before
    // `@`, never the whole address.
    return FreshRefused('This booking was already cancelled by '
        '${shortName('', fresh.cancellation.by)}$on. Nothing was saved.');
  }
  return FreshNext(fresh.copyWith(
    stage: BookingStage.cancelled,
    // The stage it stood at, remembered on the cancellation itself
    // so a revert restores exactly that stage (owner, 25 Dec 2026).
    cancellation: BookingCancellation(
      at: c.at,
      by: c.by,
      reason: c.reason,
      penaltyPkr: c.penaltyPkr,
      refundDuePkr: c.refundDuePkr,
      refundPaidAt: c.refundPaidAt,
      stageBeforeCancel: fresh.stage.id,
    ),
  ));
}

/// Reverts the cancellation of [fresh] (owner, 25 Dec 2026: a booking
/// cancelled by mistake must be undoable — by the CEO and the Accounts
/// Manager alone, which is what [allowed] carries).
///
/// Booking cancel never moved money — invoice, receipts, ledger,
/// vendor bills and Posting Center rows were left exactly as they
/// were — so reverting moves none either and no balance changes. The
/// booking returns to the stage it stood at when cancelled
/// ([BookingCancellation.stageBeforeCancel]; Confirmed for a
/// cancellation recorded before that was stored), the live
/// cancellation object clears so the refund chase and the dormant
/// alerts stop, and the record itself is kept by the caller in the
/// timeline ("Cancellation reverted", quoting the original reason,
/// penalty and refund). The write itself goes through the server
/// (`/admin/bookings/revert-cancellation`), which re-checks who is
/// asking and applies this same change to the fresh document; this
/// pure form is what the dialog previews and the tests assert.
FreshChange withRevertCancellation(ConfirmedBooking fresh,
    {required bool allowed}) {
  if (!allowed) {
    return FreshRefused('Only the CEO or the Accounts Manager can '
        'revert a cancellation. Nothing was saved.');
  }
  if (fresh.stage != BookingStage.cancelled) {
    return FreshRefused(
        'This booking is no longer cancelled. Nothing was saved.');
  }
  final before = BookingStage.byId(fresh.cancellation.stageBeforeCancel);
  return FreshNext(fresh.copyWith(
    stage: before == BookingStage.cancelled
        ? BookingStage.confirmed
        : before,
    cancellation: const BookingCancellation(),
  ));
}

/// Ticks, blocks, waives or reopens the task [code] of [fresh], as
/// [BookingRepo.setTask] always has.
FreshChange withTaskState(
  ConfirmedBooking fresh,
  String code,
  TaskState state, {
  required String by,
  required DateTime now,
  String waivedReason = '',
}) {
  if (!fresh.tasks.any((t) => t.code == code)) {
    return FreshRefused(
        'This task is no longer on the booking. Nothing was saved.');
  }
  return FreshNext(fresh.copyWith(tasks: [
    for (final t in fresh.tasks)
      if (t.code != code)
        t
      else
        t.copyWith(
          state: state,
          doneAt: state == TaskState.done ? now : null,
          doneBy: state == TaskState.done ? by : '',
          // A waiver without a reason is a tick pretending to be a
          // decision, and the difference is what a dispute turns on.
          waivedReason: state == TaskState.waived ? waivedReason : '',
        ),
  ]));
}

/// Moves [fresh] to [stage], unless it was cancelled meanwhile: a stale
/// status menu would otherwise un-cancel it.
FreshChange withStage(ConfirmedBooking fresh, BookingStage stage) {
  if (fresh.stage == BookingStage.cancelled &&
      stage != BookingStage.cancelled) {
    return FreshRefused(
        'This booking was cancelled meanwhile. Nothing was saved.');
  }
  return FreshNext(fresh.copyWith(stage: stage));
}

/// Marks the refund of [fresh] paid, unless nothing is owed any more.
FreshChange withRefundPaid(ConfirmedBooking fresh, DateTime now) {
  if (!fresh.cancellation.refundOutstanding) {
    return FreshRefused(
        'The refund is already marked paid. Nothing was saved.');
  }
  return FreshNext(fresh.copyWith(
      cancellation: fresh.cancellation.copyWith(refundPaidAt: now)));
}

/// After a transaction: the value, a plain-word refusal, or the body's
/// own error with its own stack.
T _settle<T>(TxOutcome o, T Function() value) => switch (o) {
      TxWritten() => value(),
      TxRefused(:final message) => throw BookingSaveRefused(message),
      TxFailed(:final error, :final stack) =>
        Error.throwWithStackTrace(error, stack),
    };

class BookingRepo {
  BookingRepo(this._db, this._me, [this._dept = '']);
  final FirebaseFirestore _db;

  /// The operator's department, for the questions a department login
  /// may ask.
  final String _dept;

  /// The signed-in operator's email — every write is attributed.
  final String _me;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('confirmedBookings');

  /// Has this lead already been converted?
  ///
  /// A `get` on an equality query, not a scan: the second press of a
  /// button that took three seconds the first time is how duplicates
  /// are made, and the operator will press it.
  Future<ConfirmedBooking?> bookingForLead(String leadId) =>
      _existing('leadId', leadId);

  /// Has this REQUEST already been converted? Same reasoning.
  Future<ConfirmedBooking?> bookingForRequest(String requestRef) =>
      _existing('requestRef', requestRef);

  /// The booking already made from [value], among the ones this login
  /// may read. A department login cannot ask across departments (the
  /// server refuses), so it asks within its own department and its own
  /// work.
  Future<ConfirmedBooking?> _existing(String field, String value) async {
    if (value.isEmpty) return null;
    final base = _col.where(field, isEqualTo: value);
    final tries = [
      base,
      if (_dept.isNotEmpty) base.where('dept', isEqualTo: _dept),
      base.where('assignedTo', isEqualTo: _me),
      base.where('createdBy', isEqualTo: _me),
    ];
    for (final q in tries) {
      try {
        final found = await q.limit(1).get();
        if (found.docs.isNotEmpty) {
          return ConfirmedBooking.fromMap(
              found.docs.first.id, found.docs.first.data());
        }
        // The unrestricted question was answered: nothing exists.
        if (identical(q, base)) return null;
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied') rethrow;
      }
    }
    return null;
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
    final next = rederiveBooking(b);
    final ref = _col.doc(next.number);
    final batch = _db.batch()
      ..set(ref, next.toMap(), SetOptions(merge: true))
      ..set(ref.collection('timeline').doc(),
          _event(what, _me, detail: detail));
    await batch.commit();
    return next;
  }

  /// Reads the FRESH booking, applies [change] to it and writes it as
  /// [save] does, in one transaction (design 3.9.5, C12).
  ///
  /// The writers below used to save the booking as it was when their
  /// dialog or menu opened, so a driver assigned, a trip cancelled or an
  /// undo made meanwhile was reverted. [change] is pure and never throws;
  /// a [FreshRefused] is raised as [BookingSaveRefused] after the
  /// transaction, and nothing is written.
  Future<ConfirmedBooking> saveFresh(
      String number, FreshChange Function(ConfirmedBooking fresh) change,
      {required String what, String detail = ''}) async {
    final ref = _col.doc(number);
    ConfirmedBooking? result;
    final outcome = await _db.runTransaction<TxOutcome>((tx) async {
      try {
        final snap = await tx.get(ref);
        if (!snap.exists) {
          return TxRefused('Booking $number no longer exists. Nothing was saved.');
        }
        final fresh = ConfirmedBooking.fromMap(snap.id, snap.data()!);
        switch (change(fresh)) {
          case FreshRefused(:final message):
            return TxRefused(message);
          case FreshNext(:final next):
            final written = rederiveBooking(next);
            tx.set(ref, written.toMap(), SetOptions(merge: true));
            tx.set(ref.collection('timeline').doc(),
                bookingTimelineEvent(what, _me, detail: detail));
            result = written;
            return const TxWritten();
        }
      } catch (e, st) {
        return TxFailed(e, st);
      }
    });
    return _settle(outcome, () => result!);
  }

  /// Moves the booking's commercial stage.
  Future<void> setStage(ConfirmedBooking b, BookingStage stage,
      {String why = ''}) async {
    if (stage == b.stage) return;
    await saveFresh(b.number, (fresh) => withStage(fresh, stage),
        what: 'Status › ${stage.label}', detail: why);
  }

  /// The refund went back. Clears the chase — banner, refunds-owed
  /// list, report and the sheet's "Refund Paid" — and nothing else: the
  /// money itself is posted against the invoice, not here.
  Future<void> markRefundPaid(ConfirmedBooking b) async {
    if (!b.cancellation.refundOutstanding) return;
    final now = DateTime.now().toUtc();
    await saveFresh(b.number, (fresh) => withRefundPaid(fresh, now),
        what: 'Refund paid',
        detail: 'PKR ${b.cancellation.refundDuePkr} returned to the customer');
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
    num penaltyPkr = 0,
    num refundDuePkr = 0,
  }) async {
    final cancellation = BookingCancellation(
      at: DateTime.now().toUtc(),
      by: _me,
      reason: reason,
      penaltyPkr: penaltyPkr,
      refundDuePkr: refundDuePkr,
    );
    await saveFresh(
      b.number,
      (fresh) => withCancellation(fresh, cancellation),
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
    final title = b.tasks
        .where((t) => t.code == code)
        .map((t) => t.title)
        .join();
    await saveFresh(
      b.number,
      (fresh) => withTaskState(fresh, code, state,
          by: _me, now: now, waivedReason: waivedReason),
      what: '${state.label}: $title',
      detail: waivedReason,
    );
  }

  /// Adds a component and the work it implies.
  ///
  /// In a transaction on the FRESH booking, with the next free line id:
  /// two people adding a service at once used to compute the same id,
  /// and the later save dropped the other line.
  Future<ConfirmedBooking> addComponent(
      ConfirmedBooking b, BookingComponent c) async {
    final ref = _col.doc(b.number);
    ConfirmedBooking? result;
    final outcome = await _db.runTransaction<TxOutcome>((tx) async {
      try {
        final snap = await tx.get(ref);
        if (!snap.exists) {
          return TxRefused(
              'Booking ${b.number} no longer exists. Nothing was saved.');
        }
        final fresh = ConfirmedBooking.fromMap(snap.id, snap.data()!);
        final now = DateTime.now().toUtc();
        final id = nextComponentId(fresh.components);
        final line =
            c.id == id ? c : BookingComponent.fromMap({...c.toMap(), 'id': id});
        final next = rederiveBooking(fresh.copyWith(
          components: [...fresh.components, line],
          tasks: [
            ...fresh.tasks,
            ...tasksForComponent(line, createdAt: now, owner: fresh.assignedTo),
          ],
        ));
        tx.set(ref, next.toMap(), SetOptions(merge: true));
        tx.set(
            ref.collection('timeline').doc(),
            bookingTimelineEvent('Added ${bookingSpecFor(line.kind).label}', _me,
                detail: line.supplierName, componentIds: [line.id]));
        result = next;
        return const TxWritten();
      } catch (e, st) {
        return TxFailed(e, st);
      }
    });
    return _settle(outcome, () => result!);
  }

  /// Replaces one component, merged three ways with the line as it is in
  /// the database now (design 3.8, L3): the editor's changes win, and
  /// everything it did not touch keeps what others wrote meanwhile.
  Future<ConfirmedBooking> updateComponent(
      ConfirmedBooking b, BookingComponent c) async {
    // The line as the editor opened it.
    final base = b.components.where((x) => x.id == c.id).firstOrNull;
    final ref = _col.doc(b.number);
    ConfirmedBooking? result;
    final outcome = await _db.runTransaction<TxOutcome>((tx) async {
      try {
        final snap = await tx.get(ref);
        if (!snap.exists) {
          return TxRefused(
              'Booking ${b.number} no longer exists. Nothing was saved.');
        }
        final fresh = ConfirmedBooking.fromMap(snap.id, snap.data()!);
        final theirs = fresh.components.where((x) => x.id == c.id).firstOrNull;
        final merge = (base == null || theirs == null)
            ? null
            : mergeLine(
                base: base.toMap(),
                mine: c.toMap(),
                theirs: theirs.toMap(),
                cancelledBy: _boardCancelStamp(fresh, c.id),
              );
        // data C8: the line was cancelled while the editor was open.
        if (merge?.refusal case final String why) return TxRefused(why);
        final line = merge == null ? c : BookingComponent.fromMap(merge.merged);
        final next = rederiveBooking(fresh.copyWith(components: [
          for (final x in fresh.components) if (x.id == line.id) line else x,
          if (theirs == null) line,
        ]));
        tx.set(ref, next.toMap(), SetOptions(merge: true));
        tx.set(
            ref.collection('timeline').doc(),
            bookingTimelineEvent('Updated ${bookingSpecFor(c.kind).label}', _me,
                detail: [
                  c.supplierRef,
                  if (merge != null && merge.conflicts.isNotEmpty)
                    'kept your change to: ${merge.conflicts.join(', ')}',
                ].where((s) => s.isNotEmpty).join(' · '),
                componentIds: [line.id],
                changes: line.kind == 'hotel'
                    ? lineChanges(theirs, line)
                    : const []));
        result = next;
        return const TxWritten();
      } catch (e, st) {
        return TxFailed(e, st);
      }
    });
    return _settle(outcome, () => result!);
  }
}

/// `Sana K. · 14:12` when the board's latest change to line [cid] was its
/// Cancel, else ''. The refusal of a stale editor save names who
/// cancelled only when it really was the board.
String _boardCancelStamp(ConfirmedBooking fresh, String cid) {
  final last = LineOps.of(fresh, cid).lastChange;
  final at = last?.at;
  if (last == null || at == null || last.action != 'cancel') return '';
  return '${shortName(last.byName, last.by)} · '
      '${stampWhen(at, DateTime.now().toUtc(), OpsZone.pk)}';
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
