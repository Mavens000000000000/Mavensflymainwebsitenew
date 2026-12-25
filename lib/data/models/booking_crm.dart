/// Confirmed bookings — the operational record, after the sale.
///
/// ── WHAT THIS IS NOT ───────────────────────────────────────────────────
///
/// Three things in this codebase already use the word "booking", and
/// conflating any two of them breaks something live:
///
///   `bookings`        a PUBLIC INTAKE FORM — a package enquiry or visa
///                     application. It is a lead. `BookingStatus.confirmed`
///                     is written nowhere. It is also a fan-out source, so
///                     anything written into it WhatsApps the vendor panel.
///   `hotelRequests`   the ASK. Its `status: CONFIRMED` plus an
///                     `issuedDocument` is what "confirmed" means today.
///   `bookingFiles`    accounts-only file costing, with its own ledger
///                     import and its own dedupe.
///
/// This is a fourth thing and it lives in its own collection,
/// `confirmedBookings`, keyed by its own number. See
/// docs/specs/booking-crm.md for why each of those was rejected.
///
/// ── TWO STATUS LEVELS, BECAUSE ONE IS ALWAYS A LIE ─────────────────────
///
/// A booking is CONFIRMED — the customer has committed, the money is due
/// — while three of its five components are still on request with
/// suppliers. Every serious travel back-office separates the two, and
/// the alternative is inventing words like "partially confirmed".
///
///   [BookingStage]     the commercial state of the deal (the header)
///   [ComponentStatus]  the fulfilment state with one supplier
///
/// Payment state and cancellation are SEPARATE AXES, not values in
/// either enum. Payment is derived from the ledger and never stored
/// here; cancellation is an object, because a booking marked "cancelled"
/// with no refund tracking is how money is lost quietly.
///
/// ── NOTHING DERIVED IS STORED ──────────────────────────────────────────
///
/// No totals, no balances, no "days remaining", no urgency, no
/// completion percentage. They go stale silently and there is no error
/// to catch it. Facts are stored — deadlines as instants, ledger rows
/// elsewhere — and everything else is a function.
///
/// The one concession is [travelStartAt] / [nextDeadlineAt], rolled up
/// from the components. They are a cache: recomputed from the
/// components by [rollUp] on every write, never typed by a human, never
/// authoritative. They were written so the dashboard could range-query
/// them; the dashboard filters its loaded window in Dart instead (see
/// the note beside the fields), and the Sheets mirror reads them.
library;

import '../../core/utils/format.dart';
import 'pilgrims.dart';
import 'ticket_changes.dart';
import 'booking_spec.dart';
import 'finance_models.dart';

/// The commercial state of the deal. One header value.
///
/// Each stage answers three questions or it does not exist: who owns it,
/// what is the deadline, and what single action moves it forward. That
/// test deleted several states the brief listed which turned out to be
/// COMPONENT states — "documents pending" and "vendor confirmation
/// pending" are facts about a supplier line, and they are derived from
/// the components rather than stored here.
enum BookingStage {
  /// Confirmed by the customer, work starts. The entry state: a booking
  /// only exists once someone has committed.
  confirmed('confirmed', 'Confirmed', 0),

  /// Being worked: tickets to issue, vouchers to get, visas to file.
  processing('processing', 'Processing', 1),

  /// Every blocking task is done. This is the state the whole module
  /// exists to make reachable and visible.
  ready('ready', 'Ready for travel', 2),

  /// Between departure and return. Earns its place because it changes
  /// behaviour: stop chasing payment, start watching for disruption,
  /// and silence every pre-departure alert.
  travelling('travelling', 'Travelling', 3),

  /// Returned. Close-out work only.
  travelled('travelled', 'Travel completed', 4),

  /// Everything delivered and settled. Silences the alert engine.
  completed('completed', 'Completed', 5),

  /// Deliberately parked, with a reason. Suppresses alerts.
  onHold('onHold', 'On hold', -1),

  /// Terminal. See [BookingCancellation] — the status alone is not
  /// enough, because a cancellation without refund tracking is a loss
  /// nobody notices.
  cancelled('cancelled', 'Cancelled', -2);

  const BookingStage(this.id, this.label, this.step);
  final String id;
  final String label;

  /// Forward progress. Negative means off the main line.
  final int step;

  static BookingStage byId(String? id) => BookingStage.values
      .firstWhere((s) => s.id == id, orElse: () => BookingStage.confirmed);

  /// Off the main line: no alerts, no chasing, no dashboard tiles.
  bool get isDormant =>
      this == BookingStage.cancelled ||
      this == BookingStage.completed ||
      this == BookingStage.onHold;

  /// Whether a deadline on this booking should still be able to shout.
  /// A cancelled booking that keeps raising alerts is the most
  /// corrosive kind of noise: it teaches the desk the whole feed is
  /// stale.
  bool get alertsLive => !isDormant;

  /// Whether this booking may produce a customer-facing voucher.
  ///
  /// Following the way mature systems treat status — as a capability,
  /// not a label. The component must ALSO be confirmed with its
  /// supplier; this is only the header's half of the answer.
  bool get canVoucher =>
      step >= BookingStage.confirmed.step && this != BookingStage.cancelled;
}

/// The fulfilment state of ONE component with ONE supplier.
enum ComponentStatus {
  /// Written down, nothing asked of anyone yet.
  draft('draft', 'Draft'),

  /// Asked of the supplier, no answer yet.
  requested('requested', 'On request'),

  /// The supplier has confirmed AND given a reference. Both halves are
  /// required — see [BookingComponent.isConfirmed].
  confirmed('confirmed', 'Confirmed'),

  /// The supplier said no.
  declined('declined', 'Declined'),

  /// Held in a queue, not confirmed, not refused.
  waitlisted('waitlisted', 'Waitlisted'),

  /// Withdrawn by us.
  cancelled('cancelled', 'Cancelled');

  const ComponentStatus(this.id, this.label);
  final String id;
  final String label;

  static ComponentStatus byId(String? id) => ComponentStatus.values
      .firstWhere((s) => s.id == id, orElse: () => ComponentStatus.draft);

  bool get isOpen =>
      this == ComponentStatus.draft ||
      this == ComponentStatus.requested ||
      this == ComponentStatus.waitlisted;
}

/// How urgent a deadline is — a FUNCTION of the clock, never a field.
///
/// The volume budget is part of the definition, not an aspiration.
/// Somewhere between 80% and 99% of clinical monitor alarms are false
/// or insignificant, and the documented result is desensitisation and
/// missed real alarms. A CRM that notifies on everything arrives in the
/// same place.
enum AlertTier {
  /// Irreversible loss within about a day. Notifies the named owner.
  /// Budget: fewer than five a day across the whole agency. If it
  /// exceeds that, the tier definition is wrong.
  critical('critical', 'Urgent'),

  /// Loss within a week. The morning digest, and nothing else.
  high('high', 'Attention'),

  /// A dashboard tile. No notification, ever.
  watch('watch', 'Watch'),

  /// Nothing to say.
  none('none', '');

  const AlertTier(this.id, this.label);
  final String id;
  final String label;
}

/// What kind of cliff a deadline is, which decides how early it shouts.
enum DeadlineKind {
  /// The airline cancels the segments. The most valuable deadline in
  /// the system, because it destroys a confirmed sale silently.
  ticketing('ticketing', 'Ticketing time limit'),

  /// The last moment a ticket issued in error can be voided free. In a
  /// BSP market this is the SAME DAY it was issued.
  voidWindow('voidWindow', 'Void window'),

  /// After this the supplier charges. The only deadline that SAVES
  /// money rather than protecting revenue.
  freeCancel('freeCancel', 'Free cancellation ends'),

  /// Money owed to the supplier before they will hold the room.
  supplierPrepay('supplierPrepay', 'Supplier prepayment due'),

  /// File the application by this date or the visa will not be back in
  /// time for the flight.
  visaSubmit('visaSubmit', 'Visa submission due'),

  /// An issued visa is void if the traveller has not entered by this
  /// date. Umrah visas auto-cancel thirty days after issuance.
  visaEnter('visaEnter', 'Visa entry deadline'),

  /// Departure, check-in, the service actually happening.
  serviceStart('serviceStart', 'Service starts'),

  /// A balance the customer owes.
  payment('payment', 'Payment due'),

  /// Anything a spec defines that has no dedicated kind yet.
  other('other', 'Deadline');

  const DeadlineKind(this.id, this.label);
  final String id;
  final String label;

  static DeadlineKind byId(String? id) => DeadlineKind.values
      .firstWhere((d) => d.id == id, orElse: () => DeadlineKind.other);

  /// Hours before the instant at which this becomes CRITICAL.
  ///
  /// A ticketing limit and a free-cancellation deadline are cliffs — an
  /// hour late is a total loss — so they shout a full day out. A
  /// departure is known about for weeks and does not need to.
  int get criticalHours => switch (this) {
        DeadlineKind.ticketing => 24,
        DeadlineKind.voidWindow => 6,
        DeadlineKind.freeCancel => 24,
        DeadlineKind.visaEnter => 72,
        DeadlineKind.supplierPrepay => 24,
        DeadlineKind.visaSubmit => 24,
        DeadlineKind.serviceStart => 48,
        DeadlineKind.payment => 24,
        DeadlineKind.other => 24,
      };
}

/// A deadline, as an instant plus the clock it was quoted in.
///
/// The timezone is load-bearing and is the reason this is a type rather
/// than a `DateTime`. A hotel's free-cancellation deadline is in the
/// destination's clock — Makkah is UTC+3 and the desk is in Lahore at
/// UTC+5, so "cancel by 23:59" is two hours earlier than it reads. An
/// airline ticketing limit expires at the responsible office's local
/// midnight when no time is given.
///
/// [at] is always UTC. [tzLabel] is what to SHOW beside it, so the desk
/// can see that 23:59 Makkah is 01:59 tomorrow for them.
class BookingDeadline {
  const BookingDeadline({
    required this.kind,
    required this.at,
    this.tzLabel = 'PKT',
    this.note = '',
    this.quoted = false,
  });

  /// The clock face of [day] read in [tzLabel], kept as the real moment:
  /// 23:59 in Saudi Arabia is 01:59 the next day in Lahore.
  factory BookingDeadline.quotedAt(DateTime day,
          {required DeadlineKind kind, required String tzLabel}) =>
      BookingDeadline(
        kind: kind,
        at: DateTime.utc(day.year, day.month, day.day, day.hour, day.minute)
            .subtract(Duration(hours: _clocks[tzLabel] ?? 5)),
        tzLabel: tzLabel,
        quoted: true,
      );

  /// Hours ahead of world time, for the clocks the desk can pick.
  static const _clocks = {'PKT': 5, 'KSA': 3, 'UTC': 0};

  final DeadlineKind kind;
  final DateTime at;
  final String tzLabel;
  final String note;

  /// [at] was worked out on the clock [tzLabel] names. A deadline kept
  /// before this mark holds the desk's own hour whatever clock it names,
  /// and goes on showing what it always showed.
  final bool quoted;

  /// The day and hour to show beside [tzLabel].
  DateTime get shown {
    if (!quoted) return at.toLocal();
    final t = at.toUtc().add(Duration(hours: _clocks[tzLabel] ?? 5));
    return DateTime(t.year, t.month, t.day, t.hour, t.minute);
  }

  Map<String, dynamic> toMap() => {
        'kind': kind.id,
        'at': at.toUtc().toIso8601String(),
        'tzLabel': tzLabel,
        if (note.isNotEmpty) 'note': note,
        if (quoted) 'quoted': true,
      };

  static BookingDeadline? fromMap(Map<dynamic, dynamic> m) {
    final at = DateTime.tryParse('${m['at'] ?? ''}');
    if (at == null) return null;
    return BookingDeadline(
      kind: DeadlineKind.byId(m['kind'] as String?),
      at: at.toUtc(),
      tzLabel: (m['tzLabel'] as String? ?? 'PKT').trim(),
      note: m['note'] as String? ?? '',
      quoted: m['quoted'] == true,
    );
  }

  /// How urgent this is right now. Never stored.
  AlertTier tierAt(DateTime now) {
    final left = at.difference(now.toUtc());
    if (left.isNegative) return AlertTier.critical;
    if (left.inHours <= kind.criticalHours) return AlertTier.critical;
    if (left.inDays <= 7) return AlertTier.high;
    return AlertTier.watch;
  }

  bool isPast(DateTime now) => at.isBefore(now.toUtc());
}

/// One thing bought from one supplier.
///
/// The common fields are what every cross-cutting query reads — the
/// dashboard, the alert engine, the reports, the sheet mirror. Nothing
/// outside the detail view may reach into [fields], because that is
/// what lets a new service ship without touching any of them.
class BookingComponent {
  const BookingComponent({
    required this.id,
    required this.kind,
    this.status = ComponentStatus.draft,
    this.supplierId = '',
    this.supplierName = '',
    this.supplierRef = '',
    this.startAt,
    this.endAt,
    this.tzLabel = 'PKT',
    this.pax = 0,
    this.costPkr = 0,
    this.sellPkr = 0,
    this.deadlines = const [],
    this.fields = const {},
    this.confirmedAt,
  });

  final String id;

  /// The service this component is. `other` is the escape hatch that
  /// lets ziyarat, a Nusuk permit or a SIM card be recorded on day one
  /// with no new code — and graduate to its own spec when it earns one.
  final String kind;

  final ComponentStatus status;

  /// The `vendors` document id, when the supplier is one of ours.
  ///
  /// READ BY NOTHING today: the component editor
  /// captures the supplier by NAME, because a leg is often bought from
  /// somebody who is not in the vendor list at all. The id is here so a
  /// future pick-from-vendors control has somewhere to put its answer
  /// without a migration.
  final String supplierId;

  /// What to call the supplier on screen and on a voucher. This is the
  /// one the operator types and the one everything reads.
  final String supplierName;

  /// The supplier's own reference — PNR, hotel confirmation number,
  /// visa file number. Confirmation without one is not confirmation.
  final String supplierRef;

  /// Departure, check-in, submission — whatever "this starts" means for
  /// this kind. UTC.
  final DateTime? startAt;
  final DateTime? endAt;

  /// The clock [startAt] and [endAt] were quoted in, for display.
  final String tzLabel;

  final int pax;

  /// How many people the service is for: [pax], else everybody who is
  /// counted by age. A hotel stay is counted by age, and has no [pax].
  int get headCount => pax > 0
      ? pax
      : [
          for (final k in const ['adults', 'children', 'infants'])
            int.tryParse('${fields[k] ?? ''}'.trim()) ?? 0,
        ].fold(0, (sum, n) => sum + n);

  /// What we pay the supplier and what the customer pays, in rupees.
  ///
  /// Recorded for margin visibility ONLY. Nothing here posts to the
  /// ledger — the booking's money panel is a projection of the linked
  /// invoice, and a second posting path is how revenue gets doubled.
  final num costPkr;
  final num sellPkr;

  final List<BookingDeadline> deadlines;

  /// Service-specific values, typed on the way in by [BookingSpec].
  final Map<String, dynamic> fields;

  final DateTime? confirmedAt;

  /// Confirmed means the supplier said yes AND gave a reference.
  ///
  /// Both halves. A component marked confirmed with no reference is the
  /// shape of a booking that turns out not to exist at the airport, and
  /// the voucher route already refuses to print one for exactly this
  /// reason.
  bool get isConfirmed =>
      status == ComponentStatus.confirmed && supplierRef.trim().isNotEmpty;

  /// Claims to be confirmed but cannot prove it.
  bool get confirmationUnproven =>
      status == ComponentStatus.confirmed && supplierRef.trim().isEmpty;

  num get marginPkr => sellPkr - costPkr;

  /// The soonest deadline still ahead, or the most overdue one.
  BookingDeadline? nextDeadline(DateTime now) {
    if (deadlines.isEmpty) return null;
    final sorted = [...deadlines]..sort((a, b) => a.at.compareTo(b.at));
    return sorted.firstWhere((d) => !d.isPast(now),
        orElse: () => sorted.first);
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'kind': kind,
        'status': status.id,
        'supplierId': supplierId,
        'supplierName': supplierName,
        'supplierRef': supplierRef,
        if (startAt != null) 'startAt': startAt!.toUtc().toIso8601String(),
        if (endAt != null) 'endAt': endAt!.toUtc().toIso8601String(),
        'tzLabel': tzLabel,
        'pax': pax,
        'sellPkr': money2(sellPkr),
        'deadlines': [for (final d in deadlines) d.toMap()],
        // What a line cost, in any currency, is never written here.
        'fields': {
          for (final e in fields.entries)
            if (!const {'costCurrency', 'costFx', 'costRate'}.contains(e.key))
              e.key: e.value,
        },
        if (confirmedAt != null)
          'confirmedAt': confirmedAt!.toUtc().toIso8601String(),
      };

  factory BookingComponent.fromMap(Map<dynamic, dynamic> m) =>
      BookingComponent(
        id: '${m['id'] ?? ''}',
        kind: '${m['kind'] ?? 'other'}',
        status: ComponentStatus.byId(m['status'] as String?),
        supplierId: m['supplierId'] as String? ?? '',
        supplierName: m['supplierName'] as String? ?? '',
        supplierRef: m['supplierRef'] as String? ?? '',
        startAt: DateTime.tryParse('${m['startAt'] ?? ''}')?.toUtc(),
        endAt: DateTime.tryParse('${m['endAt'] ?? ''}')?.toUtc(),
        tzLabel: m['tzLabel'] as String? ?? 'PKT',
        pax: (m['pax'] as num?)?.toInt() ?? 0,
        costPkr: (m['costPkr'] as num?) ?? 0,
        sellPkr: (m['sellPkr'] as num?) ?? 0,
        deadlines: [
          for (final d in (m['deadlines'] as List? ?? const []))
            if (d is Map) ?BookingDeadline.fromMap(d),
        ],
        fields: Map<String, dynamic>.from(m['fields'] as Map? ?? const {}),
        confirmedAt: DateTime.tryParse('${m['confirmedAt'] ?? ''}')?.toUtc(),
      );

  BookingComponent copyWith({
    ComponentStatus? status,
    String? supplierId,
    String? supplierName,
    String? supplierRef,
    DateTime? startAt,
    DateTime? endAt,
    String? tzLabel,
    int? pax,
    num? costPkr,
    num? sellPkr,
    List<BookingDeadline>? deadlines,
    Map<String, dynamic>? fields,
    DateTime? confirmedAt,
  }) =>
      BookingComponent(
        id: id,
        kind: kind,
        status: status ?? this.status,
        supplierId: supplierId ?? this.supplierId,
        supplierName: supplierName ?? this.supplierName,
        supplierRef: supplierRef ?? this.supplierRef,
        startAt: startAt ?? this.startAt,
        endAt: endAt ?? this.endAt,
        tzLabel: tzLabel ?? this.tzLabel,
        pax: pax ?? this.pax,
        costPkr: costPkr ?? this.costPkr,
        sellPkr: sellPkr ?? this.sellPkr,
        deadlines: deadlines ?? this.deadlines,
        fields: fields ?? this.fields,
        confirmedAt: confirmedAt ?? this.confirmedAt,
      );
}

/// Why and when a booking was cancelled, and what is owed back.
///
/// A separate object rather than a status value, because "cancelled"
/// on its own loses money quietly: nobody can see which cancellations
/// still owe the customer a refund.
class BookingCancellation {
  const BookingCancellation({
    this.at,
    this.by = '',
    this.reason = '',
    this.penaltyPkr = 0,
    this.refundDuePkr = 0,
    this.refundPaidAt,
    this.stageBeforeCancel = '',
  });

  final DateTime? at;
  final String by;
  final String reason;

  /// What the suppliers charged us for cancelling.
  final num penaltyPkr;

  /// What the customer is owed. Zero is a real answer; the field being
  /// absent is not.
  final num refundDuePkr;
  /// When the refund was handed back. Written by the booking detail's
  /// "Mark refund paid" — the only thing that clears [refundOutstanding].
  /// It had no writer at all for a while, so every cancelled booking
  /// with a refund due was chased for ever, on the banner, in the
  /// refunds-owed list, in the report and on the sheet's "Refund Paid"
  /// column, and staff learned the list was stale.
  final DateTime? refundPaidAt;

  /// The stage the booking stood at when it was cancelled, so a
  /// revert (owner, 25 Dec 2026: a cancellation made by mistake must
  /// be undoable by the CEO and the Accounts Manager) restores that
  /// exact stage. '' on a cancellation recorded before this field
  /// existed — a revert of one of those returns to Confirmed, the
  /// entry state, and the stage picker can move it on.
  final String stageBeforeCancel;

  BookingCancellation copyWith({DateTime? refundPaidAt}) =>
      BookingCancellation(
        at: at,
        by: by,
        reason: reason,
        penaltyPkr: penaltyPkr,
        refundDuePkr: refundDuePkr,
        refundPaidAt: refundPaidAt ?? this.refundPaidAt,
        stageBeforeCancel: stageBeforeCancel,
      );

  bool get isCancelled => at != null;

  /// Money owed and not yet returned. The reason this object exists.
  bool get refundOutstanding =>
      isCancelled && refundDuePkr > 0 && refundPaidAt == null;

  // Every key written, nulls included: the save merges, so a key
  // left out would leave the old value standing — after a revert
  // cleared this object, a merge that omitted `at` would keep the
  // cancellation (and its refund chase) alive on a live booking.
  Map<String, dynamic> toMap() => {
        'at': at?.toUtc().toIso8601String(),
        'by': by,
        'reason': reason,
        'penaltyPkr': money2(penaltyPkr),
        'refundDuePkr': money2(refundDuePkr),
        'refundPaidAt': refundPaidAt?.toUtc().toIso8601String(),
        'stageBeforeCancel': stageBeforeCancel,
      };

  factory BookingCancellation.fromMap(Map<dynamic, dynamic> m) =>
      BookingCancellation(
        at: DateTime.tryParse('${m['at'] ?? ''}')?.toUtc(),
        by: m['by'] as String? ?? '',
        reason: m['reason'] as String? ?? '',
        penaltyPkr: (m['penaltyPkr'] as num?) ?? 0,
        refundDuePkr: (m['refundDuePkr'] as num?) ?? 0,
        refundPaidAt:
            DateTime.tryParse('${m['refundPaidAt'] ?? ''}')?.toUtc(),
        stageBeforeCancel: m['stageBeforeCancel'] as String? ?? '',
      );
}

/// What a task is waiting on, and whether that counts against you.
///
/// "Not required" is THREE different things, and conflating them
/// destroys the only completeness signal the system has. Ticking a box
/// to mean "not applicable" loses the difference between "we did this"
/// and "we decided not to" — exactly the distinction needed in a
/// customer dispute or a regulator's complaint.
enum TaskState {
  /// Applicable, not done, nothing stopping it.
  pending('pending', 'Pending'),

  /// Applicable, cannot proceed yet — the embassy is closed, the
  /// customer has not sent their passport. Counts toward completion and
  /// keeps alerting, because it is still owed.
  blocked('blocked', 'Blocked'),

  /// Done.
  done('done', 'Completed'),

  /// Applicable, consciously skipped, WITH a reason and a name. Does
  /// not count toward completion and does not alert.
  waived('waived', 'Not required');

  const TaskState(this.id, this.label);
  final String id;
  final String label;

  static TaskState byId(String? id) => TaskState.values
      .firstWhere((s) => s.id == id, orElse: () => TaskState.pending);
}

/// One item of operational work on a booking.
///
/// Instantiated from a component's template (see [BookingSpec]), so the
/// checklist maintains itself: adding a hotel adds "get the confirmation
/// number", "record the free-cancel deadline", "issue the voucher".
///
/// [dueAt] is MATERIALISED from a rule, not typed. When a group's flight
/// moves three days, thirty derived due dates move with it — which only
/// works if the anchor is remembered, which is why [anchor] and
/// [offsetHours] are stored alongside the answer.
class BookingTask {
  const BookingTask({
    required this.code,
    required this.title,
    this.componentId = '',
    this.state = TaskState.pending,
    this.owner = '',
    this.blocking = false,
    this.anchor = '',
    this.offsetHours = 0,
    this.dueAt,
    this.dueOverridden = false,
    this.doneAt,
    this.doneBy = '',
    this.waivedReason = '',
  });

  final String code;
  final String title;

  /// Which component this belongs to. Empty means the booking itself
  /// (contract signed, invoice issued, final documents sent).
  final String componentId;

  final TaskState state;

  /// One person, always. An unassigned task is the single commonest
  /// reason a thing is missed, so the conversion defaults this to the
  /// booking's owner rather than leaving it blank.
  final String owner;

  /// Whether travel readiness waits on this. Readiness is
  /// blocking-task-based and never a percentage: a booking at 92% with
  /// an unissued ticket is not 92% fine.
  final bool blocking;

  /// What [dueAt] was computed from — `serviceStart`, `ticketing`,
  /// `bookingCreated`… Kept so the date can be recomputed when the
  /// anchor moves.
  final String anchor;
  final int offsetHours;

  final DateTime? dueAt;

  /// True when a human typed the date instead of the rule producing it.
  /// Shown as such, and never silently recomputed away — but no editor
  /// types a due date yet, so today it is only ever false. Kept because
  /// recomputeDueDates already honours it; the control is the missing
  /// half.
  final bool dueOverridden;

  final DateTime? doneAt;
  final String doneBy;
  final String waivedReason;

  bool get isOpen => state == TaskState.pending || state == TaskState.blocked;

  /// Counts toward the completion figure. A waived task does not — it
  /// leaves the denominator, it does not join the numerator.
  bool get counts => state != TaskState.waived;

  bool isOverdue(DateTime now) =>
      isOpen && dueAt != null && dueAt!.isBefore(now.toUtc());

  Map<String, dynamic> toMap() => {
        'code': code,
        'title': title,
        'componentId': componentId,
        'state': state.id,
        'owner': owner,
        'blocking': blocking,
        'anchor': anchor,
        'offsetHours': offsetHours,
        if (dueAt != null) 'dueAt': dueAt!.toUtc().toIso8601String(),
        'dueOverridden': dueOverridden,
        if (doneAt != null) 'doneAt': doneAt!.toUtc().toIso8601String(),
        'doneBy': doneBy,
        'waivedReason': waivedReason,
      };

  factory BookingTask.fromMap(Map<dynamic, dynamic> m) => BookingTask(
        code: '${m['code'] ?? ''}',
        title: '${m['title'] ?? ''}',
        componentId: m['componentId'] as String? ?? '',
        state: TaskState.byId(m['state'] as String?),
        owner: m['owner'] as String? ?? '',
        blocking: m['blocking'] == true,
        anchor: m['anchor'] as String? ?? '',
        offsetHours: (m['offsetHours'] as num?)?.toInt() ?? 0,
        dueAt: DateTime.tryParse('${m['dueAt'] ?? ''}')?.toUtc(),
        dueOverridden: m['dueOverridden'] == true,
        doneAt: DateTime.tryParse('${m['doneAt'] ?? ''}')?.toUtc(),
        doneBy: m['doneBy'] as String? ?? '',
        waivedReason: m['waivedReason'] as String? ?? '',
      );

  BookingTask copyWith({
    TaskState? state,
    String? owner,
    DateTime? dueAt,
    bool? dueOverridden,
    DateTime? doneAt,
    String? doneBy,
    String? waivedReason,
  }) =>
      BookingTask(
        code: code,
        title: title,
        componentId: componentId,
        state: state ?? this.state,
        owner: owner ?? this.owner,
        blocking: blocking,
        anchor: anchor,
        offsetHours: offsetHours,
        dueAt: dueAt ?? this.dueAt,
        dueOverridden: dueOverridden ?? this.dueOverridden,
        doneAt: doneAt ?? this.doneAt,
        doneBy: doneBy ?? this.doneBy,
        waivedReason: waivedReason ?? this.waivedReason,
      );
}

/// A confirmed booking: `confirmedBookings/{number}`.
///
/// The document id IS the number, so a retry updates rather than
/// duplicating — the rule `invoices/{RCP-number}` already follows.
class ConfirmedBooking {
  const ConfirmedBooking({
    required this.number,
    this.stage = BookingStage.confirmed,
    this.customerName = '',
    this.phone = '',
    this.email = '',
    this.dept = '',
    this.assignedTo = '',
    this.priority = 'normal',
    this.requestRef = '',
    this.quotationNumber = '',
    this.invoiceNumber = '',
    this.partyType = 'b2c',
    this.agentId = '',
    this.leadId = '',
    this.leadCollection = '',
    this.groupId = '',
    this.components = const [],
    this.otherCosts = const [],
    this.tasks = const [],
    this.cancellation = const BookingCancellation(),
    this.notes = '',
    this.createdBy = '',
    this.createdAt,
    this.confirmedAt,
    this.updatedAt,
    this.travelStartAt,
    this.travelEndAt,
    this.nextDeadlineAt,
    this.vouchers = const {},
    this.ops = const {},
    this.invoiceStays = const {},
    this.docPasses = const {},
    this.statusPasses = const {},
    this.umrahVoucher = const {},
    this.pilgrims = const [],
    this.ticketChanges = const [],
  });

  /// `MF-BKG-YYMMDD-NNNN`. Its own prefix namespace, deliberately:
  /// the invoice delete and cancel sweeps run a PREFIX RANGE query over
  /// the ledger, so a booking reference that shares a prefix with an
  /// invoice number would be swept away by the other document's cancel.
  final String number;

  final BookingStage stage;

  final String customerName;
  final String phone;
  final String email;

  /// The department that owns the work. Scoping is applied in Dart, as
  /// the leads screen does, because composite indexes are deployed by
  /// hand in this project and a missing one throws for every
  /// department user at once.
  final String dept;

  final String assignedTo;

  /// low | normal | high. Set by a human; urgency is derived separately
  /// and this does not override it.
  final String priority;

  // ── Links out. This module owns none of these records. ─────────────
  final String requestRef;
  final String quotationNumber;

  /// The invoice this booking's money lives on. The financial panel is
  /// a projection of it — nothing here posts to the ledger, because two
  /// references for one sale do not collide, they double the revenue.
  final String invoiceNumber;

  /// b2b when the booking is a travel agent's; [agentId] is then the
  /// agent's account, and [customerName] the agent's name.
  final String partyType;
  final String agentId;
  bool get isB2b => partyType == 'b2b';

  final String leadId;
  final String leadCollection;

  /// A group departure this booking belongs to.
  ///
  /// RECORDED AND READ BY NOTHING YET. It is written when a booking is
  /// created from a group and survives every edit, so the data is there
  /// the day group handling ships — but no deadline cascades to it, no
  /// screen filters on it, and nothing here should be read as promising
  /// that it does. An earlier version of this comment claimed group
  /// deadlines flowed down to member bookings — a description of an
  /// intention rather than of the code, and the fourth of its kind
  /// found on this branch.
  final String groupId;

  final List<BookingComponent> components;

  /// Costs that belong to the booking rather than to one service leg —
  /// a courier, a bank charge, a correction to what a supplier finally
  /// invoiced.
  ///
  /// [CostLine] is the finance module's own shape, reused rather than
  /// copied: file costing already means `{description, vendor, amount}`
  /// by that name, and a second three-field cost record would be two
  /// vocabularies for one idea.
  ///
  /// Written ONLY behind `accounts.costing`, read by the costing panel
  /// and the profit reports. Nothing here posts — the invoice posts.
  final List<CostLine> otherCosts;

  final List<BookingTask> tasks;
  final BookingCancellation cancellation;
  final String notes;

  final String createdBy;
  final DateTime? createdAt;
  final DateTime? confirmedAt;
  final DateTime? updatedAt;

  /// When this entry was made — the date the desk reads on the board
  /// (owner, 24 Dec 2026: "Booking CRM mein add ki hui entries ki
  /// entry date show nahi ho rahi").
  ///
  /// `createdAt` is stamped by every creation path. An older entry
  /// that somehow carries no `createdAt` falls back to `confirmedAt`
  /// — for a booking made from an invoice that IS the invoice's own
  /// creation moment — never to `updatedAt`, which moves on every
  /// edit and would call an old entry new. Neither stored, no date:
  /// nothing is invented.
  DateTime? get entryAt => createdAt ?? confirmedAt;

  // ── Rolled up from the components. A CACHE, never authoritative. ───
  //
  // `rollUp()` recomputes all three from the components on every write;
  // nothing else may set them, and nobody types them.
  //
  // They were written to be range-queried by the dashboard, and the
  // dashboard does not range-query them: it filters the loaded window
  // in Dart, because composite indexes are deployed by hand here and a
  // missing one throws for every department user at once. `travelStart`
  // and `travelEnd` earn their keep anyway — the Sheets mirror reads
  // both. `nextDeadlineAt` is READ BY NOTHING, and is kept because the
  // day a range query is safe to add, the field is already correct on
  // every document rather than needing a backfill.
  final DateTime? travelStartAt;
  final DateTime? travelEndAt;
  final DateTime? nextDeadlineAt;

  /// Vouchers issued for this booking, keyed by component id.
  ///
  /// SERVER-OWNED and deliberately read-only here: it is read by
  /// [fromMap] and never written by [toMap]. `save()` merges, so a field
  /// the client does not write cannot be erased by the client — and the
  /// number and access key on a document a customer already holds must
  /// survive every edit anybody makes to the booking afterwards. A
  /// voucher whose link 404s because somebody corrected a room type is
  /// the failure this asymmetry exists to prevent.
  final Map<String, dynamic> vouchers;

  /// Board state for each line, keyed by component id: what the
  /// Transport dispatch and Hotel check-ins boards record
  /// (`ops.<componentId>`).
  ///
  /// Written ONLY by the boards, with field-path updates inside a
  /// transaction (features/admin/ops/ops_writer.dart). It is read by
  /// [fromMap] and carried by [copyWith], and it is NEVER written by
  /// [toMap]: `save()` merges, so a key the client does not write cannot
  /// be erased or reverted by any console save — this build's, an older
  /// build's, or a service editor opened an hour ago.
  final Map<String, dynamic> ops;

  /// What each hotel stay of an invoice looked like when the server last
  /// put it on this booking, keyed by component id (`header` holds the
  /// party's details). Like [vouchers]: read here, written only by the
  /// server (functions/invoice-stays.js), and NEVER by [toMap].
  final Map<String, dynamic> invoiceStays;

  /// Required documents the CEO or Admin Manager passed without a
  /// file (`<componentId>|<slot>` -> who, when, why). Like [ops]: read
  /// here, written only by the server.
  final Map<String, dynamic> docPasses;

  /// Service statuses the CEO or Admin Manager passed, by component
  /// id: {by, byName, at, reason}. Written only by the server.
  final Map<String, dynamic> statusPasses;

  bool statusPassed(String componentId) => statusPasses[componentId] is Map;

  /// "Passed by Ali" for a passed service, '' otherwise.
  String statusPassLabel(String componentId) {
    final p = statusPasses[componentId];
    if (p is! Map) return '';
    final why = '${p['reason'] ?? ''}'.trim();
    return 'Passed by ${p['byName'] ?? p['by'] ?? ''}'
        '${why.isEmpty ? '' : ': $why'}';
  }

  /// What the desk typed for the Umrah voucher (Saudi company, HCN
  /// number, branch, group, remarks). Like [ops]: read here, written
  /// only by its own dialog, never by [toMap].
  final Map<String, String> umrahVoucher;

  /// The pilgrim list (`pilgrims.dart`). Read here, never written by
  /// [toMap]: only the pilgrim writer sets it.
  final List<Pilgrim> pilgrims;

  /// Ticket refunds, reissues and date changes (`ticket_changes.dart`).
  /// Read here, never written by [toMap]: only its own writer sets it.
  final List<TicketChange> ticketChanges;

  /// The voucher issued for one component, if there is one.
  ({String number, String issuedAt})? voucherFor(String componentId) {
    final v = vouchers[componentId];
    if (v is! Map) return null;
    final number = '${v['number'] ?? ''}'.trim();
    if (number.isEmpty) return null;
    return (number: number, issuedAt: '${v['issuedAt'] ?? ''}');
  }

  // ── Derived. Nothing below is stored. ──────────────────────────────

  /// What the live services sell for; a cancelled one is not billed.
  num get sellPkr => components.fold<num>(
      0, (a, c) => a + (c.status == ComponentStatus.cancelled ? 0 : c.sellPkr));
  /// Everything this booking cost us: what each leg cost, plus the
  /// costs that belong to no leg.
  num get costPkr =>
      components.fold<num>(0, (a, c) => a + c.costPkr) +
      otherCosts.fold(0, (a, c) => a + c.amountPkr);
  num get marginPkr => sellPkr - costPkr;

  /// Components still owed by a supplier.
  List<BookingComponent> get unconfirmed =>
      [
        for (final c in components)
          if (stage.alertsLive && c.status.isOpen && !statusPassed(c.id)) c,
      ];

  /// Components claiming to be confirmed with nothing to prove it.
  List<BookingComponent> get unprovenConfirmations =>
      [
        for (final c in components)
          if (c.confirmationUnproven && !statusPassed(c.id)) c,
      ];

  /// Whether this work is still asked for: never of a cancelled service,
  /// never on a booking that is cancelled, completed or on hold.
  bool stillAsked(BookingTask t) => stage.alertsLive && !_ofCancelled(t);

  bool _ofCancelled(BookingTask t) => components.any((c) =>
      c.id == t.componentId && c.status == ComponentStatus.cancelled);

  List<BookingTask> get openTasks =>
      [for (final t in tasks) if (t.isOpen && stillAsked(t)) t];

  List<BookingTask> overdueTasks(DateTime now) =>
      [for (final t in tasks) if (t.isOverdue(now) && stillAsked(t)) t];

  /// Blocking work still outstanding. This — not a percentage — is what
  /// "ready for travel" means.
  List<BookingTask> get blockers =>
      [for (final t in tasks) if (t.blocking && t.isOpen && stillAsked(t)) t];

  /// Nothing blocking left and every service confirmed. On hold, nothing
  /// is asked of the desk, but the open work still says "not ready"; a
  /// cancelled booking never is.
  bool get isTravelReady =>
      stage != BookingStage.cancelled &&
      !tasks.any((t) => t.blocking && t.isOpen && !_ofCancelled(t)) &&
      !components.any((c) => c.status.isOpen && !statusPassed(c.id));

  /// Completion over the tasks that still count: waived ones leave the
  /// denominator rather than joining the numerator.
  double get completion {
    final counted = [for (final t in tasks) if (t.counts) t];
    if (counted.isEmpty) return 1;
    final done = counted.where((t) => t.state == TaskState.done).length;
    return done / counted.length;
  }

  /// Every deadline across every component, plus the task due dates,
  /// as one list — what the alert engine and the calendar both read.
  List<BookingDeadline> allDeadlines() => [
        if (stage.alertsLive)
          for (final c in components)
            if (c.status != ComponentStatus.cancelled) ...c.deadlines,
      ];

  /// The loudest thing this booking is currently saying.
  ///
  /// Dormant bookings say nothing at all: a cancelled booking that keeps
  /// raising alerts teaches the desk that the whole feed is stale, which
  /// is the most corrosive kind of noise there is.
  AlertTier tierAt(DateTime now) {
    if (!stage.alertsLive) return AlertTier.none;
    var worst = AlertTier.none;
    void raise(AlertTier t) {
      if (t.index < worst.index) worst = t;
    }

    for (final d in allDeadlines()) {
      raise(d.tierAt(now));
    }
    if (overdueTasks(now).isNotEmpty) raise(AlertTier.critical);
    // Departing within two days with blocking work open is critical
    // whatever the individual deadlines say — this is the case the
    // whole module exists to catch.
    final start = travelStartAt;
    if (start != null && blockers.isNotEmpty) {
      final left = start.difference(now.toUtc());
      if (!left.isNegative && left.inHours <= 48) raise(AlertTier.critical);
    }
    return worst;
  }

  /// Whole calendar days from [now] to departure, on THIS computer's
  /// calendar: 0 is today, 1 tomorrow, negative already gone.
  ///
  /// Local days, not UTC days. A departure picked as 10 Dec with no
  /// hour is stored as Lahore's midnight, which is 19:00 on 9 Dec in
  /// UTC; counted in UTC days it stood under "Departing today" on the
  /// 9th and read "gone" on the 10th, and so did every night flight
  /// before 05:00. The two days are compared as dates built with
  /// DateTime.utc from the local fields, so a clock change can never
  /// make one of them 23 hours long.
  int? daysToTravel(DateTime now) {
    final s = travelStartAt?.toLocal();
    if (s == null) return null;
    final n = now.toLocal();
    return DateTime.utc(s.year, s.month, s.day)
        .difference(DateTime.utc(n.year, n.month, n.day))
        .inDays;
  }

  Map<String, dynamic> toMap() => {
        'number': number,
        'stage': stage.id,
        'customerName': customerName,
        'phone': phone,
        'email': email,
        'dept': dept,
        'assignedTo': assignedTo,
        'priority': priority,
        'requestRef': requestRef,
        'quotationNumber': quotationNumber,
        'invoiceNumber': invoiceNumber,
        'partyType': partyType,
        'agentId': agentId,
        'leadId': leadId,
        'leadCollection': leadCollection,
        'groupId': groupId,
        'components': [for (final c in components) c.toMap()],
        'tasks': [for (final t in tasks) t.toMap()],
        'cancellation': cancellation.toMap(),
        'notes': notes,
        'createdBy': createdBy,
        'createdAt': (createdAt ?? DateTime.now()).toUtc().toIso8601String(),
        if (confirmedAt != null)
          'confirmedAt': confirmedAt!.toUtc().toIso8601String(),
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
        // Written empty too: the save merges, and a date left out would
        // leave the old one standing.
        'travelStartAt': travelStartAt?.toUtc().toIso8601String(),
        'travelEndAt': travelEndAt?.toUtc().toIso8601String(),
        'nextDeadlineAt': nextDeadlineAt?.toUtc().toIso8601String(),
      };

  factory ConfirmedBooking.fromMap(String id, Map<String, dynamic> m) =>
      ConfirmedBooking(
        number: m['number'] as String? ?? id,
        stage: BookingStage.byId(m['stage'] as String?),
        customerName: m['customerName'] as String? ?? '',
        phone: m['phone'] as String? ?? '',
        email: m['email'] as String? ?? '',
        dept: m['dept'] as String? ?? '',
        assignedTo: m['assignedTo'] as String? ?? '',
        priority: m['priority'] as String? ?? 'normal',
        requestRef: m['requestRef'] as String? ?? '',
        quotationNumber: m['quotationNumber'] as String? ?? '',
        invoiceNumber: m['invoiceNumber'] as String? ?? '',
        partyType: m['partyType'] as String? ?? 'b2c',
        agentId: m['agentId'] as String? ?? '',
        leadId: m['leadId'] as String? ?? '',
        leadCollection: m['leadCollection'] as String? ?? '',
        groupId: m['groupId'] as String? ?? '',
        components: [
          for (final c in (m['components'] as List? ?? const []))
            if (c is Map) BookingComponent.fromMap(c),
        ],
        otherCosts: [
          for (final c in (m['otherCosts'] as List? ?? const []))
            if (c is Map) CostLine.fromMap(Map<String, dynamic>.from(c)),
        ],
        tasks: [
          for (final t in (m['tasks'] as List? ?? const []))
            if (t is Map) BookingTask.fromMap(t),
        ],
        cancellation: BookingCancellation.fromMap(
            (m['cancellation'] as Map? ?? const {})),
        notes: m['notes'] as String? ?? '',
        createdBy: m['createdBy'] as String? ?? '',
        createdAt: DateTime.tryParse('${m['createdAt'] ?? ''}')?.toUtc(),
        confirmedAt: DateTime.tryParse('${m['confirmedAt'] ?? ''}')?.toUtc(),
        updatedAt: DateTime.tryParse('${m['updatedAt'] ?? ''}')?.toUtc(),
        travelStartAt:
            DateTime.tryParse('${m['travelStartAt'] ?? ''}')?.toUtc(),
        travelEndAt: DateTime.tryParse('${m['travelEndAt'] ?? ''}')?.toUtc(),
        nextDeadlineAt:
            DateTime.tryParse('${m['nextDeadlineAt'] ?? ''}')?.toUtc(),
        vouchers: Map<String, dynamic>.from(
            m['vouchers'] as Map? ?? const {}),
        // A type test, never a cast: `ops` is client-writable and
        // unvalidated, and one document holding a non-map there would
        // throw inside the shared booking stream and empty the CRM, the
        // dashboard and the sidebar for every user.
        docPasses: m['docPasses'] is Map
            ? Map<String, dynamic>.from(m['docPasses'] as Map)
            : const {},
        statusPasses: m['statusPasses'] is Map
            ? Map<String, dynamic>.from(m['statusPasses'] as Map)
            : const {},
        ops: m['ops'] is Map
            ? Map<String, dynamic>.from(m['ops'] as Map)
            : const {},
        invoiceStays: m['invoiceStays'] is Map
            ? Map<String, dynamic>.from(m['invoiceStays'] as Map)
            : const {},
        umrahVoucher: m['umrahVoucher'] is Map
            ? {
                for (final e in (m['umrahVoucher'] as Map).entries)
                  '${e.key}': '${e.value ?? ''}',
              }
            : const {},
        pilgrims: pilgrimsFromRaw(m['pilgrims']),
        ticketChanges: ticketChangesFromRaw(m['ticketChanges']),
      );

  /// Recomputes the three cached roll-ups from the components.
  ///
  /// THE ONLY thing that may set them. Call it on every write; a
  /// booking whose cached dates disagree with its components is a
  /// booking the dashboard has stopped seeing correctly, and there is no
  /// error to catch that.
  ConfirmedBooking rollUp({DateTime? now}) {
    final at = (now ?? DateTime.now()).toUtc();
    DateTime? min(Iterable<DateTime?> xs) {
      DateTime? best;
      for (final x in xs) {
        if (x == null) continue;
        if (best == null || x.isBefore(best)) best = x;
      }
      return best;
    }

    DateTime? max(Iterable<DateTime?> xs) {
      DateTime? best;
      for (final x in xs) {
        if (x == null) continue;
        if (best == null || x.isAfter(best)) best = x;
      }
      return best;
    }

    // A cancelled component's dates are not this booking's travel.
    final live = [
      for (final c in components)
        if (c.status != ComponentStatus.cancelled) c,
    ];
    // …and neither is a visa application. Its start is the day the file
    // went in, weeks before anybody flies; counted as travel it makes
    // "Departing today" fire on the day a visa is merely submitted.
    final travel = [
      for (final c in live)
        if (bookingSpecFor(c.kind).travelDefining) c,
    ];
    // A booking whose travel was cancelled, not removed, keeps the dates
    // it had (D17): the server's rollUpDates writes no date then, and
    // Hotel check-ins finds a cancelled stay through its booking's
    // `travelEndAt`, so a save from here (a note, a task) must not take
    // it off the board. Live travel decides the dates; none live and
    // none cancelled: no dates, as before.
    final cancelledTravel = travel.isEmpty &&
        components.any((c) =>
            c.status == ComponentStatus.cancelled &&
            bookingSpecFor(c.kind).travelDefining);
    return copyWith(
      travelStartAt: cancelledTravel
          ? travelStartAt
          : min(travel.map((c) => c.startAt)),
      travelEndAt: cancelledTravel
          ? travelEndAt
          : max(travel.map((c) => c.endAt ?? c.startAt)),
      // A PAST deadline is spent — the ticketing limit that expired
      // cannot be met, and the tier already reports the loss. An
      // overdue TASK can still be done today, so it stays in the
      // roll-up and the dashboard's range query still finds it. The
      // asymmetry is the difference between a cliff and a to-do.
      nextDeadlineAt: min([
        for (final c in live)
          for (final d in c.deadlines)
            if (!d.isPast(at)) d.at,
        for (final t in tasks)
          if (t.isOpen) t.dueAt,
      ]),
      clearDates: true,
    );
  }

  ConfirmedBooking copyWith({
    BookingStage? stage,
    String? customerName,
    String? phone,
    String? email,
    String? dept,
    String? assignedTo,
    String? priority,
    String? requestRef,
    String? quotationNumber,
    String? invoiceNumber,
    String? leadId,
    String? leadCollection,
    String? groupId,
    List<BookingComponent>? components,
    List<CostLine>? otherCosts,
    List<BookingTask>? tasks,
    BookingCancellation? cancellation,
    String? notes,
    DateTime? confirmedAt,
    DateTime? travelStartAt,
    DateTime? travelEndAt,
    DateTime? nextDeadlineAt,
    /// `copyWith` cannot otherwise set a nullable field back to null,
    /// and `rollUp` must be able to: a booking whose last dated
    /// component was removed has no travel date, and leaving the old
    /// one behind would keep it on the departures board for ever.
    bool clearDates = false,
  }) =>
      ConfirmedBooking(
        number: number,
        stage: stage ?? this.stage,
        customerName: customerName ?? this.customerName,
        phone: phone ?? this.phone,
        email: email ?? this.email,
        dept: dept ?? this.dept,
        assignedTo: assignedTo ?? this.assignedTo,
        priority: priority ?? this.priority,
        requestRef: requestRef ?? this.requestRef,
        quotationNumber: quotationNumber ?? this.quotationNumber,
        invoiceNumber: invoiceNumber ?? this.invoiceNumber,
        // The agent or customer the booking is for travels with every
        // copy: left out, each save turned an agent's booking into a
        // direct customer's and cut it from the agent's account.
        partyType: partyType,
        agentId: agentId,
        leadId: leadId ?? this.leadId,
        leadCollection: leadCollection ?? this.leadCollection,
        groupId: groupId ?? this.groupId,
        components: components ?? this.components,
        otherCosts: otherCosts ?? this.otherCosts,
        tasks: tasks ?? this.tasks,
        cancellation: cancellation ?? this.cancellation,
        notes: notes ?? this.notes,
        createdBy: createdBy,
        createdAt: createdAt,
        confirmedAt: confirmedAt ?? this.confirmedAt,
        updatedAt: updatedAt,
        travelStartAt:
            clearDates ? travelStartAt : (travelStartAt ?? this.travelStartAt),
        travelEndAt:
            clearDates ? travelEndAt : (travelEndAt ?? this.travelEndAt),
        nextDeadlineAt: clearDates
            ? nextDeadlineAt
            : (nextDeadlineAt ?? this.nextDeadlineAt),
        // Carried, never taken as an argument: nothing in the console
        // may set it.
        vouchers: vouchers,
        // Carried the same way: only the boards write it, by field path.
        ops: ops,
        // And only the server writes this one.
        invoiceStays: invoiceStays,
        docPasses: docPasses,
        statusPasses: statusPasses,
        umrahVoucher: umrahVoucher,
        pilgrims: pilgrims,
        ticketChanges: ticketChanges,
      );
}
