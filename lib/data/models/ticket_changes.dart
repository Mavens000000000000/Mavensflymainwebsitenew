/// Ticket refunds, reissues and date changes recorded on a booking.
///
/// Stored as the booking's own top-level `ticketChanges` list. Never
/// part of `ConfirmedBooking.toMap`: only the ticket-change writer sets
/// it. A record of what was agreed; nothing here posts to the ledger.
library;

enum TicketChangeKind {
  refund('refund', 'Refund'),
  reissue('reissue', 'Reissue'),
  dateChange('dateChange', 'Date change');

  const TicketChangeKind(this.id, this.label);
  final String id;
  final String label;

  static TicketChangeKind byId(Object? id) =>
      values.firstWhere((k) => k.id == id, orElse: () => refund);
}

class TicketChange {
  const TicketChange({
    required this.id,
    required this.kind,
    this.componentId = '',
    this.passenger = '',
    this.farePkr = 0,
    this.airlinePenaltyPkr = 0,
    this.ourChargePkr = 0,
    this.newDate = '',
    this.note = '',
    this.by = '',
    this.at = '',
    this.settledAt = '',
    this.settledBy = '',
  });

  factory TicketChange.fromMap(Map<String, dynamic> m) => TicketChange(
        id: '${m['id'] ?? ''}',
        kind: TicketChangeKind.byId(m['kind']),
        componentId: '${m['componentId'] ?? ''}',
        passenger: '${m['passenger'] ?? ''}',
        farePkr: (m['farePkr'] as num?)?.toInt() ?? 0,
        airlinePenaltyPkr: (m['airlinePenaltyPkr'] as num?)?.toInt() ?? 0,
        ourChargePkr: (m['ourChargePkr'] as num?)?.toInt() ?? 0,
        newDate: '${m['newDate'] ?? ''}',
        note: '${m['note'] ?? ''}',
        by: '${m['by'] ?? ''}',
        at: '${m['at'] ?? ''}',
        settledAt: '${m['settledAt'] ?? ''}',
        settledBy: '${m['settledBy'] ?? ''}',
      );

  final String id;
  final TicketChangeKind kind;

  /// The air ticket line it belongs to, when the booking has one.
  final String componentId;

  /// Who or which ticket: a name, a ticket number, or both.
  final String passenger;

  /// A refund: the ticket amount the airline refunds, before its
  /// penalty. A reissue or date change: the fare difference.
  final int farePkr;
  final int airlinePenaltyPkr;
  final int ourChargePkr;

  /// The new travel date of a reissue or date change, `yyyy-MM-dd`.
  final String newDate;
  final String note;
  final String by;
  final String at;

  /// When the customer was paid back (refund) or paid us (the others).
  final String settledAt;
  final String settledBy;

  bool get isRefund => kind == TicketChangeKind.refund;
  bool get isSettled => settledAt.isNotEmpty;

  /// A refund: what goes back to the customer. Otherwise what the
  /// customer pays.
  int get customerPkr => isRefund
      ? farePkr - airlinePenaltyPkr - ourChargePkr
      : farePkr + airlinePenaltyPkr + ourChargePkr;

  /// A refund: what the airline returns to us. Otherwise what we pay it.
  int get airlinePkr =>
      isRefund ? farePkr - airlinePenaltyPkr : farePkr + airlinePenaltyPkr;

  TicketChange settled(String at, String by) => TicketChange.fromMap(
      {...toMap(), 'settledAt': at, 'settledBy': by});

  Map<String, dynamic> toMap() => {
        'id': id,
        'kind': kind.id,
        if (componentId.isNotEmpty) 'componentId': componentId,
        'passenger': passenger,
        'farePkr': farePkr,
        'airlinePenaltyPkr': airlinePenaltyPkr,
        'ourChargePkr': ourChargePkr,
        if (newDate.isNotEmpty) 'newDate': newDate,
        if (note.isNotEmpty) 'note': note,
        'by': by,
        'at': at,
        if (settledAt.isNotEmpty) 'settledAt': settledAt,
        if (settledBy.isNotEmpty) 'settledBy': settledBy,
      };
}

/// Reads the stored list; anything that is not a map with an id is
/// dropped, never thrown on (this runs inside the shared booking stream).
List<TicketChange> ticketChangesFromRaw(Object? raw) => [
      if (raw is List)
        for (final m in raw)
          if (m is Map && '${m['id'] ?? ''}'.isNotEmpty)
            TicketChange.fromMap(Map<String, dynamic>.from(m)),
    ];

/// Why a change cannot be saved, or null.
String? ticketChangeProblem(TicketChange c) {
  if (c.passenger.trim().isEmpty) {
    return 'Write the passenger name or the ticket number.';
  }
  if (c.farePkr < 0 || c.airlinePenaltyPkr < 0 || c.ourChargePkr < 0) {
    return 'Amounts cannot be less than zero.';
  }
  if (c.isRefund && c.farePkr == 0) {
    return 'Write the ticket amount the airline refunds.';
  }
  if (c.isRefund && c.customerPkr < 0) {
    return 'The airline penalty and our charge are more than the ticket '
        'amount. Check the amounts.';
  }
  if (c.newDate.isNotEmpty &&
      !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(c.newDate)) {
    return 'Write the new travel date as year-month-day, for example '
        '2027-01-15.';
  }
  return null;
}

/// The totals a booking shows: money still to move, and what we earned.
class TicketChangeTotals {
  TicketChangeTotals(List<TicketChange> list)
      : refundsToPayPkr = list
            .where((c) => c.isRefund && !c.isSettled)
            .fold(0, (s, c) => s + c.customerPkr),
        toCollectPkr = list
            .where((c) => !c.isRefund && !c.isSettled)
            .fold(0, (s, c) => s + c.customerPkr),
        ourChargesPkr = list.fold(0, (s, c) => s + c.ourChargePkr),
        airlinePenaltiesPkr =
            list.fold(0, (s, c) => s + c.airlinePenaltyPkr);

  final int refundsToPayPkr;
  final int toCollectPkr;
  final int ourChargesPkr;
  final int airlinePenaltiesPkr;
}
