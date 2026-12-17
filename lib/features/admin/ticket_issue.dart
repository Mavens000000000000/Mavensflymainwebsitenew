/// Air tickets on the Departures view: the time limit, the free-void
/// window, and marking a ticket issued.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/pilgrims.dart' show parsePilgrimDate;
import 'admin_providers.dart';
import 'booking_repo.dart';
import 'widgets/admin_ui.dart';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// An instant on the Pakistan clock: `12 Dec 2026, 23:59 PKT`.
String pakistanClock(DateTime at) {
  final t = at.toUtc().add(const Duration(hours: 5));
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.day} ${_months[t.month - 1]} ${t.year}, '
      '${two(t.hour)}:${two(t.minute)} PKT';
}

/// `in 5 hours`, `in 2 days`, `passed 3 hours ago`.
String timeLeft(DateTime at, DateTime now) {
  final d = at.difference(now);
  final m = d.inMinutes.abs();
  final size = m < 60
      ? '$m minute${m == 1 ? '' : 's'}'
      : m < 48 * 60
          ? '${m ~/ 60} hour${m ~/ 60 == 1 ? '' : 's'}'
          : '${m ~/ (24 * 60)} days';
  return d.isNegative ? 'passed $size ago' : 'in $size';
}

bool flightTicketed(BookingComponent c) =>
    c.isConfirmed && '${c.fields['ticketNumbers'] ?? ''}'.trim().isNotEmpty;

/// One air ticket line, as the ticketing desk needs to see it.
class TicketLine {
  TicketLine(this.component, DateTime now)
      : ticketed = flightTicketed(component),
        limit = (component.deadlines
                .where((d) => d.kind == DeadlineKind.ticketing)
                .toList()
              ..sort((a, b) => a.at.compareTo(b.at)))
            .firstOrNull,
        _now = now.toUtc();

  final BookingComponent component;
  final bool ticketed;

  /// The airline's ticketing time limit, when one was recorded.
  final BookingDeadline? limit;
  final DateTime _now;

  /// Until when an issued ticket can be voided free: the recorded void
  /// window, else the end of the Pakistan day it was issued on.
  late final DateTime? voidUntil = () {
    if (!ticketed) return null;
    final typed = component.deadlines
        .where((d) => d.kind == DeadlineKind.voidWindow)
        .firstOrNull;
    if (typed != null) return typed.at;
    final day = parsePilgrimDate('${component.fields['issuedAt'] ?? ''}');
    return day?.add(const Duration(hours: 18, minutes: 59));
  }();

  bool get voidOpen => voidUntil != null && voidUntil!.isAfter(_now);

  /// Unissued with the limit passed or inside a day.
  bool get urgent =>
      !ticketed && limit != null && limit!.tierAt(_now) == AlertTier.critical;

  String get title => [
        'Air ticket',
        '${component.fields['airline'] ?? ''}'.trim(),
        [component.fields['from'], component.fields['to']]
            .where((s) => '${s ?? ''}'.trim().isNotEmpty)
            .join('–'),
        if (component.supplierRef.trim().isNotEmpty)
          'PNR ${component.supplierRef.trim()}',
      ].where((s) => s.isNotEmpty).join(' · ');

  String get status {
    if (ticketed) {
      return voidOpen
          ? 'Issued · free void until ${pakistanClock(voidUntil!)} '
              '(${timeLeft(voidUntil!, _now)})'
          : 'Issued';
    }
    if (limit == null) return 'Not issued · no time limit recorded';
    return 'Not issued · time limit ${pakistanClock(limit!.at)} '
        '(${timeLeft(limit!.at, _now)})';
  }

  Color get colour => ticketed
      ? (voidOpen ? cc.textSecondary : cc.success)
      : urgent
          ? cc.error
          : cc.warning;
}

/// Marks the air ticket [componentId] of [fresh] issued: confirmed with
/// its PNR and ticket numbers, ticketed today, the "Ticket issued" task
/// done and the time limit, now met, taken off so it stops alerting.
FreshChange withTicketIssued(
  ConfirmedBooking fresh,
  String componentId, {
  required String pnr,
  required String ticketNumbers,
  required String by,
  required DateTime now,
}) {
  if (fresh.stage == BookingStage.cancelled) {
    return FreshRefused('This booking was cancelled. Nothing was saved.');
  }
  final at = fresh.components.where((c) => c.id == componentId);
  if (at.isEmpty ||
      at.first.kind != 'flight' ||
      at.first.status == ComponentStatus.cancelled) {
    return FreshRefused(
        'This air ticket is no longer on the booking. Nothing was saved.');
  }
  if (flightTicketed(at.first)) {
    return FreshRefused(
        'This ticket is already marked issued. Nothing was saved.');
  }
  if (pnr.trim().isEmpty || ticketNumbers.trim().isEmpty) {
    return FreshRefused('Write the PNR and the ticket number first.');
  }
  final pk = now.toUtc().add(const Duration(hours: 5));
  String two(int n) => n.toString().padLeft(2, '0');
  return FreshNext(fresh.copyWith(
    components: [
      for (final c in fresh.components)
        if (c.id != componentId)
          c
        else
          c.copyWith(
            status: ComponentStatus.confirmed,
            supplierRef: pnr.trim(),
            confirmedAt: c.confirmedAt ?? now.toUtc(),
            deadlines: [
              for (final d in c.deadlines)
                if (d.kind != DeadlineKind.ticketing) d,
            ],
            fields: {
              ...c.fields,
              'ticketNumbers': ticketNumbers.trim(),
              'issuedAt': '${pk.year}-${two(pk.month)}-${two(pk.day)}',
            },
          ),
    ],
    tasks: [
      for (final t in fresh.tasks)
        if (t.code == '$componentId:issue' && t.state != TaskState.done)
          t.copyWith(state: TaskState.done, doneAt: now.toUtc(), doneBy: by)
        else
          t,
    ],
  ));
}

abstract interface class TicketIssuer {
  Future<void> issue(String bookingNumber, String componentId,
      {required String pnr, required String ticketNumbers});
}

class FirestoreTicketIssuer implements TicketIssuer {
  FirestoreTicketIssuer(this._db, this._me);
  final FirebaseFirestore _db;
  final String _me;

  @override
  Future<void> issue(String bookingNumber, String componentId,
          {required String pnr, required String ticketNumbers}) =>
      BookingRepo(_db, _me).saveFresh(
          bookingNumber,
          (fresh) => withTicketIssued(fresh, componentId,
              pnr: pnr,
              ticketNumbers: ticketNumbers,
              by: _me,
              now: DateTime.now()),
          what: 'Ticket issued',
          detail: 'PNR ${pnr.trim()} · ${ticketNumbers.trim()}');
}

final ticketIssuerProvider = Provider<TicketIssuer>((ref) =>
    FirestoreTicketIssuer(FirebaseFirestore.instance,
        ref.watch(staffSelfProvider).value?.email ?? ''));

/// Asks for the PNR and ticket number, then marks the ticket issued.
class TicketIssueDialog extends ConsumerStatefulWidget {
  const TicketIssueDialog(
      {super.key, required this.booking, required this.component});
  final ConfirmedBooking booking;
  final BookingComponent component;

  @override
  ConsumerState<TicketIssueDialog> createState() => _IssueState();
}

class _IssueState extends ConsumerState<TicketIssueDialog> {
  late final _pnr = TextEditingController(text: widget.component.supplierRef);
  late final _tickets = TextEditingController(
      text: '${widget.component.fields['ticketNumbers'] ?? ''}');
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _pnr.dispose();
    _tickets.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_pnr.text.trim().isEmpty || _tickets.text.trim().isEmpty) {
      return setState(
          () => _error = 'Write the PNR and the ticket number first.');
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(ticketIssuerProvider).issue(
          widget.booking.number, widget.component.id,
          pnr: _pnr.text, ticketNumbers: _tickets.text);
      messenger.showSnackBar(const SnackBar(
          content: Text('Ticket marked issued. It can be voided free until '
              '23:59 PKT today.')));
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

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Mark ticket issued', style: AppType.h2Page()),
            const SizedBox(height: AppSpace.xs),
            Text(
                '${widget.booking.number} · ${widget.booking.customerName} · '
                '${TicketLine(widget.component, DateTime.now()).title}',
                style: AppType.bodySmall(color: cc.textSecondary)),
          ],
        ),
        content: SingleChildScrollView(child: SizedBox(
          width: dialogWidth(context, 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const ValueKey('ticket-issue-pnr'),
                controller: _pnr,
                enabled: !_saving,
                decoration: const InputDecoration(
                    labelText: 'PNR / airline locator *', isDense: true),
              ),
              const SizedBox(height: AppSpace.sm),
              TextField(
                key: const ValueKey('ticket-issue-numbers'),
                controller: _tickets,
                enabled: !_saving,
                maxLines: 3,
                minLines: 1,
                decoration: const InputDecoration(
                    labelText: 'Ticket number(s) *',
                    hintText: 'One per passenger',
                    isDense: true),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpace.sm),
                Text(_error!,
                    key: const ValueKey('ticket-issue-error'),
                    style: AppType.bodySmall(color: cc.error)),
              ],
            ],
          ),
        )),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Go back'),
          ),
          FilledButton(
            key: const ValueKey('ticket-issue-save'),
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Mark issued'),
          ),
        ],
      );
}
