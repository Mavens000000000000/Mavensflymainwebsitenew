/// Ticket refunds, reissues and date changes on a booking: the panel on
/// the booking page and the form that records one.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/booking_spec.dart';
import '../../data/models/ticket_changes.dart';
import '../../data/document_vault.dart' show DocLink;
import 'documents/document_widgets.dart' show DocumentsIconButton;
import 'admin_providers.dart';
import 'booking_repo.dart' show BookingSaveRefused, bookingTimelineEvent;
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

/// What a change says in one line, for the panel and the history.
String ticketChangeMoneyLine(TicketChange c) => c.isRefund
    ? 'Return to customer ${moneyPkr(c.customerPkr)} · airline refunds us '
        '${moneyPkr(c.airlinePkr)}'
    : 'Collect from customer ${moneyPkr(c.customerPkr)} · we pay the airline '
        '${moneyPkr(c.airlinePkr)}';

/// The stored list after [change], or a refusal in plain words.
({String? refusal, List<TicketChange> next}) applyTicketChange(
    List<TicketChange> stored,
    {TicketChange? add, String settleId = '', String removeId = '',
    String by = '', String at = ''}) {
  ({String? refusal, List<TicketChange> next}) refuse(String why) =>
      (refusal: why, next: stored);
  if (add != null) {
    final problem = ticketChangeProblem(add);
    if (problem != null) return refuse(problem);
    return (refusal: null, next: [...stored, add]);
  }
  final id = settleId.isNotEmpty ? settleId : removeId;
  final at0 = stored.where((c) => c.id == id);
  if (at0.isEmpty) {
    return refuse('This entry is no longer on the booking. Nothing was '
        'saved.');
  }
  if (at0.first.isSettled) {
    return refuse(settleId.isNotEmpty
        ? 'This entry is already marked done. Nothing was saved.'
        : 'This entry is marked done and stays on the record. Nothing was '
            'removed.');
  }
  return (
    refusal: null,
    next: [
      for (final c in stored)
        if (c.id != id)
          c
        else if (settleId.isNotEmpty)
          c.settled(at, by),
    ],
  );
}

abstract interface class TicketChangeWriter {
  Future<void> add(String bookingNumber, TicketChange change);
  Future<void> settle(String bookingNumber, TicketChange change);
  Future<void> remove(String bookingNumber, TicketChange change);
}

class FirestoreTicketChangeWriter implements TicketChangeWriter {
  FirestoreTicketChangeWriter(this._db, this._me);
  final FirebaseFirestore _db;
  final String _me;

  Future<void> _write(String number, String what, String detail,
      ({String? refusal, List<TicketChange> next}) Function(
              List<TicketChange> stored, String now)
          change) async {
    final ref = _db.collection('confirmedBookings').doc(number);
    final refusal = await _db.runTransaction<String?>((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) {
        return 'Booking $number no longer exists. Nothing was saved.';
      }
      final now = DateTime.now().toUtc().toIso8601String();
      final r = change(ticketChangesFromRaw(snap.data()!['ticketChanges']), now);
      if (r.refusal != null) return r.refusal;
      tx.update(ref, {
        'ticketChanges': [for (final c in r.next) c.toMap()],
        'updatedAt': now,
      });
      tx.set(ref.collection('timeline').doc(),
          bookingTimelineEvent(what, _me, detail: detail));
      return null;
    });
    if (refusal != null) throw BookingSaveRefused(refusal);
  }

  @override
  Future<void> add(String bookingNumber, TicketChange c) => _write(
      bookingNumber,
      'Ticket ${c.kind.label.toLowerCase()} recorded',
      '${c.passenger} · ${ticketChangeMoneyLine(c)}',
      (stored, now) => applyTicketChange(stored,
          add: TicketChange.fromMap({...c.toMap(), 'by': _me, 'at': now})));

  @override
  Future<void> settle(String bookingNumber, TicketChange c) => _write(
      bookingNumber,
      c.isRefund ? 'Ticket refund paid to customer' : 'Ticket change collected',
      '${c.passenger} · ${moneyPkr(c.customerPkr)}',
      (stored, now) =>
          applyTicketChange(stored, settleId: c.id, by: _me, at: now));

  @override
  Future<void> remove(String bookingNumber, TicketChange c) => _write(
      bookingNumber,
      'Ticket ${c.kind.label.toLowerCase()} entry removed',
      c.passenger,
      (stored, now) => applyTicketChange(stored, removeId: c.id));
}

final ticketChangeWriterProvider = Provider<TicketChangeWriter>((ref) =>
    FirestoreTicketChangeWriter(FirebaseFirestore.instance,
        ref.watch(staffSelfProvider).value?.email ?? ''));

/// An air ticket or a group ticket, cancelled or not: a cancelled one is
/// the one whose refund has to be written down.
bool _isTicket(BookingComponent c) =>
    c.kind == 'flight' || c.kind == 'groupTicket';

/// True when the booking can have tickets to change.
bool bookingHasTickets(ConfirmedBooking b) =>
    b.ticketChanges.isNotEmpty ||
    b.components.any((c) =>
        _isTicket(c) ||
        (const {'umrah', 'hajj', 'tour'}.contains(c.kind) &&
            c.status != ComponentStatus.cancelled));

class TicketChangesPanel extends ConsumerWidget {
  const TicketChangesPanel(
      {super.key, required this.booking, required this.canManage});

  final ConfirmedBooking booking;
  final bool canManage;

  Future<void> _run(BuildContext context, Future<void> Function() op,
      String done) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await op();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } on BookingSaveRefused catch (e) {
      messenger.showSnackBar(
          SnackBar(backgroundColor: cc.error, content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(SnackBar(
          backgroundColor: cc.error,
          content: const Text(
              'Nothing was saved. Check your connection and try again.')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = booking.ticketChanges;
    final t = TicketChangeTotals(list);
    final writer = ref.read(ticketChangeWriterProvider);
    return AdminPanel(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('TICKET REFUNDS AND CHANGES (${list.length})',
                    style: AppType.eyebrow(color: cc.textTertiary)),
                if (canManage)
                  TextButton.icon(
                    key: const ValueKey('ticket-change-add'),
                    icon: const Icon(Icons.add, size: 15),
                    label: const Text('Record refund, reissue or date change'),
                    onPressed: () => showDialog<void>(
                      context: context,
                      barrierDismissible: false,
                      builder: (_) => TicketChangeEditor(booking: booking),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            if (list.isEmpty)
              Text(
                  'Nothing recorded. When a ticket is refunded, reissued or '
                  'its date changes, record the airline penalty and our '
                  'charge here.',
                  style: AppType.bodySmall(color: cc.textSecondary))
            else ...[
              Wrap(spacing: AppSpace.md, runSpacing: 2, children: [
                Text('Refunds to pay ${moneyPkr(t.refundsToPayPkr)}',
                    key: const ValueKey('ticket-change-to-pay'),
                    style: AppType.bodySmall(
                        color: t.refundsToPayPkr > 0
                            ? cc.warning
                            : cc.textSecondary)),
                Text('To collect ${moneyPkr(t.toCollectPkr)}',
                    key: const ValueKey('ticket-change-to-collect'),
                    style: AppType.bodySmall(
                        color: t.toCollectPkr > 0
                            ? cc.warning
                            : cc.textSecondary)),
                Text('Airline penalties ${moneyPkr(t.airlinePenaltiesPkr)}',
                    style: AppType.bodySmall(color: cc.textSecondary)),
                Text('Our charges ${moneyPkr(t.ourChargesPkr)}',
                    style: AppType.bodySmall(color: cc.textSecondary)),
              ]),
              const SizedBox(height: AppSpace.sm),
              for (final c in list) _row(context, writer, c),
              Text(
                  'A record for the desk. Accounts still issues the credit '
                  'note or receipt; nothing here changes the invoice.',
                  style: AppType.bodySmall(color: cc.textTertiary)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, TicketChangeWriter writer, TicketChange c) {
    final doneWord = c.isRefund ? 'Refund paid' : 'Collected';
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('${c.kind.label} · ${c.passenger}',
                style: AppType.bodySmall(color: cc.textPrimary)
                    .copyWith(fontWeight: FontWeight.w600)),
            c.isSettled
                ? StatusChip.confirmed(doneWord)
                : StatusChip.followUp(
                    c.isRefund ? 'Refund to pay' : 'To collect'),
            // The airline's refund or reissue advice, the customer's
            // request, the proof the refund was paid.
            DocumentsIconButton(
                link: DocLink(c.isRefund ? 'refund' : 'adjustment',
                    '${booking.number}-${c.id}',
                    '${booking.number} · ${c.kind.label} · ${c.passenger}'),
                category: 'ticket',
                title: 'Files · ${c.kind.label} · ${c.passenger}',
                bookingId: booking.number,
                partyName: booking.customerName),
          ],
        ),
        Text(
            [
              c.isRefund
                  ? 'Ticket amount ${moneyPkr(c.farePkr)}'
                  : 'Fare difference ${moneyPkr(c.farePkr)}',
              'airline penalty ${moneyPkr(c.airlinePenaltyPkr)}',
              'our charge ${moneyPkr(c.ourChargePkr)}',
              if (c.newDate.isNotEmpty) 'new travel date ${c.newDate}',
            ].join(' · '),
            style: AppType.bodySmall(color: cc.textSecondary)),
        Text(ticketChangeMoneyLine(c),
            style: AppType.bodySmall(color: cc.textPrimary)),
        if (c.note.isNotEmpty)
          Text(c.note, style: AppType.bodySmall(color: cc.textSecondary)),
        if (canManage && !c.isSettled)
          Wrap(spacing: AppSpace.sm, children: [
            TextButton(
              key: ValueKey('ticket-change-settle-${c.id}'),
              onPressed: () => _run(context,
                  () => writer.settle(booking.number, c), '$doneWord, saved'),
              child: Text(c.isRefund
                  ? 'Mark refund paid to customer'
                  : 'Mark collected from customer'),
            ),
            TextButton(
              key: ValueKey('ticket-change-remove-${c.id}'),
              onPressed: () => _run(context,
                  () => writer.remove(booking.number, c), 'Entry removed'),
              child: const Text('Remove entry'),
            ),
          ]),
      ]),
    );
  }
}

class TicketChangeEditor extends ConsumerStatefulWidget {
  const TicketChangeEditor({super.key, required this.booking});
  final ConfirmedBooking booking;

  @override
  ConsumerState<TicketChangeEditor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<TicketChangeEditor> {
  late final _flights = [
    for (final c in widget.booking.components)
      if (_isTicket(c)) c,
  ];
  late String _componentId = (_flights
              .where((c) => c.status != ComponentStatus.cancelled)
              .firstOrNull ??
          _flights.firstOrNull)
      ?.id ??
      '';
  var _kind = TicketChangeKind.refund;
  final _passenger = TextEditingController();
  final _fare = TextEditingController();
  final _penalty = TextEditingController();
  final _charge = TextEditingController();
  final _newDate = TextEditingController();
  final _note = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_passenger, _fare, _penalty, _charge, _newDate, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  num _n(TextEditingController c) =>
      parseAmount(c.text) ?? 0;

  TicketChange get _value => TicketChange(
        id: DateTime.now().microsecondsSinceEpoch.toRadixString(36),
        kind: _kind,
        componentId: _componentId,
        passenger: _passenger.text.trim(),
        farePkr: _n(_fare),
        airlinePenaltyPkr: _n(_penalty),
        ourChargePkr: _n(_charge),
        newDate: _kind == TicketChangeKind.refund ? '' : _newDate.text.trim(),
        note: _note.text.trim(),
      );

  Future<void> _save() async {
    final c = _value;
    final problem = ticketChangeProblem(c);
    if (problem != null) return setState(() => _error = problem);
    setState(() {
      _saving = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(ticketChangeWriterProvider).add(widget.booking.number, c);
      messenger.showSnackBar(SnackBar(
          content: Text('${c.kind.label} recorded. '
              '${ticketChangeMoneyLine(c)}')));
      navigator.pop();
    } on BookingSaveRefused catch (e) {
      if (mounted) setState(() => (_saving = false, _error = e.message));
    } catch (_) {
      if (mounted) {
        setState(() => (
              _saving = false,
              _error = 'Nothing was saved. Check your connection and try again.'
            ));
      }
    }
  }

  Widget _money(TextEditingController c, String label, Key key) => SizedBox(
        width: 210,
        child: TextField(
          key: key,
          controller: c,
          enabled: !_saving,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]'))],
          decoration: InputDecoration(labelText: label, isDense: true),
          onChanged: (_) => setState(() {}),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final refund = _kind == TicketChangeKind.refund;
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Ticket refund, reissue or date change',
              style: AppType.h2Page()),
          const SizedBox(height: AppSpace.xs),
          Text('${widget.booking.number} · ${widget.booking.customerName}',
              style: AppType.bodySmall(color: cc.textSecondary)),
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 560),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
                SizedBox(
                  width: 210,
                  child: DropdownButtonFormField<TicketChangeKind>(
                    key: const ValueKey('ticket-change-kind'),
                    initialValue: _kind,
                    isDense: true,
                    decoration: const InputDecoration(
                        labelText: 'What happened', isDense: true),
                    items: [
                      for (final k in TicketChangeKind.values)
                        DropdownMenuItem(value: k, child: Text(k.label)),
                    ],
                    onChanged: _saving
                        ? null
                        : (k) => setState(() => _kind = k ?? _kind),
                  ),
                ),
                if (_flights.length > 1)
                  SizedBox(
                    width: 300,
                    child: DropdownButtonFormField<String>(
                      key: const ValueKey('ticket-change-ticket'),
                      initialValue: _componentId,
                      isDense: true,
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Which air ticket', isDense: true),
                      items: [
                        for (final f in _flights)
                          DropdownMenuItem(
                              value: f.id,
                              child: Text(
                                  [
                                    if (f.kind != 'flight')
                                      bookingSpecFor(f.kind).label,
                                    f.fields['airline'],
                                    if (f.supplierRef.isNotEmpty)
                                      'PNR ${f.supplierRef}',
                                    '${f.fields['from'] ?? ''}–${f.fields['to'] ?? ''}',
                                    if (f.status == ComponentStatus.cancelled)
                                      'cancelled',
                                  ].where((s) => '${s ?? ''}'.isNotEmpty).join(' · '),
                                  overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: _saving
                          ? null
                          : (v) => setState(() => _componentId = v ?? ''),
                    ),
                  ),
                SizedBox(
                  width: 430,
                  child: TextField(
                    key: const ValueKey('ticket-change-passenger'),
                    controller: _passenger,
                    enabled: !_saving,
                    decoration: const InputDecoration(
                        labelText: 'Passenger name or ticket number *',
                        isDense: true),
                  ),
                ),
                _money(
                    _fare,
                    refund
                        ? 'Ticket amount airline refunds (PKR) *'
                        : 'Fare difference (PKR)',
                    const ValueKey('ticket-change-fare')),
                _money(_penalty, 'Airline penalty (PKR)',
                    const ValueKey('ticket-change-penalty')),
                _money(_charge, 'Our charge (PKR)',
                    const ValueKey('ticket-change-charge')),
                if (!refund)
                  SizedBox(
                    width: 210,
                    child: TextField(
                      key: const ValueKey('ticket-change-new-date'),
                      controller: _newDate,
                      enabled: !_saving,
                      decoration: const InputDecoration(
                          labelText: 'New travel date',
                          hintText: '2027-01-15',
                          isDense: true),
                    ),
                  ),
                SizedBox(
                  width: 430,
                  child: TextField(
                    key: const ValueKey('ticket-change-note'),
                    controller: _note,
                    enabled: !_saving,
                    decoration:
                        const InputDecoration(labelText: 'Note', isDense: true),
                  ),
                ),
              ]),
              const SizedBox(height: AppSpace.md),
              Text(ticketChangeMoneyLine(_value),
                  key: const ValueKey('ticket-change-result'),
                  style: AppType.bodySmall(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w600)),
              if (!refund)
                Text(
                    'The dates on the air ticket itself are not changed '
                    'here. Open the service and correct them.',
                    style: AppType.bodySmall(color: cc.textSecondary)),
              if (_error != null) ...[
                const SizedBox(height: AppSpace.sm),
                Text(_error!,
                    key: const ValueKey('ticket-change-error'),
                    style: AppType.bodySmall(color: cc.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Go back'),
        ),
        FilledButton(
          key: const ValueKey('ticket-change-save'),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }
}
