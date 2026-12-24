/// The transfers nobody entered a day for, and the window that fills in
/// what is missing on a transfer (owner, 23 Dec 2026).
///
/// A sold transfer without a day stood on no day of Transport dispatch:
/// nobody saw it, and its passengers wait at the airport. Now it stands in
/// a list of its own above the board, the sale made last first, with a
/// button that gives it its day.
///
/// The window writes nothing itself: it hands the service to the one way a
/// service of a booking is changed, the booking form's (BookingRepo.
/// updateComponent), which merges it with what others wrote meanwhile and
/// puts its line in the booking's history.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../data/firebase/firebase_bootstrap.dart';
import '../../../data/models/booking_crm.dart';
import '../admin_providers.dart';
import '../booking_repo.dart' show BookingRepo;
import '../widgets/admin_responsive.dart';
import '../widgets/admin_ui.dart';
import 'ops_press.dart';
import 'ops_sources.dart';
import 'ops_time.dart';
import 'ops_ui.dart';
import 'transport_card.dart';
import 'trip_logic.dart';

/// Saves one service of a booking as the booking form saves it.
typedef ServiceSaver = Future<void> Function(
    ConfirmedBooking booking, BookingComponent line);

/// The saver of this login. Tests put their own in its place.
final serviceSaverProvider = Provider<ServiceSaver>((ref) {
  final me = ref.watch(staffSelfProvider).value;
  return (booking, line) async {
    if (!FirebaseBootstrap.initialized || me == null) {
      throw StateError('The console is not connected.');
    }
    await BookingRepo(
            FirebaseFirestore.instance, me.email, me.department.id)
        .updateComponent(booking, line);
  };
});

// ── The list ──────────────────────────────────────────────────────────

/// How many transfers the list shows before `Show all`: the board under it
/// stays in sight.
const kUndatedShown = 3;

/// The transfers without a day, above the board.
class UndatedTransfers extends StatefulWidget {
  const UndatedTransfers({super.key, required this.trips, required this.env});

  /// `undatedTrips`, the sale made last first; never empty.
  final List<TripView> trips;
  final TripBoardEnv env;

  @override
  State<UndatedTransfers> createState() => _UndatedTransfersState();
}

class _UndatedTransfersState extends State<UndatedTransfers> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final trips = widget.trips;
    final shown = _all ? trips : trips.take(kUndatedShown).toList();
    final quiet = AppType.bodySmall(color: cc.textSecondary);
    return AdminPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.md, AppSpace.smd, AppSpace.md, AppSpace.sm2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  Icon(Icons.event_busy_outlined, size: 18, color: cc.warning),
                  const SizedBox(width: AppSpace.sm),
                  Flexible(
                    child: Text('Transfers without a day',
                        style: AppType.h3().copyWith(fontSize: 15)),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  OpsCountPill(trips.length),
                ]),
                const SizedBox(height: AppSpace.xs),
                Text(
                  trips.length == 1
                      ? 'It is sold, but nobody entered its day, so no day of '
                          'the board shows it.'
                      : 'They are sold, but nobody entered their day, so no '
                          'day of the board shows them.',
                  style: quiet,
                ),
              ],
            ),
          ),
          for (final t in shown) _UndatedRow(trip: t, env: widget.env),
          if (trips.length > kUndatedShown) ...[
            Container(height: 1, color: cc.line),
            TextButton(
              onPressed: () => setState(() => _all = !_all),
              child: Text(_all ? 'Show fewer' : 'Show all ${trips.length}'),
            ),
          ],
        ],
      ),
    );
  }
}

/// One transfer of the list: where it goes, with what, for whom, and the
/// button that gives it its day.
class _UndatedRow extends StatelessWidget {
  const _UndatedRow({required this.trip, required this.env});

  final TripView trip;
  final TripBoardEnv env;

  @override
  Widget build(BuildContext context) {
    final t = trip;
    final phone = env.layout.phone;
    final muted =
        AppType.bodySmall(color: cc.textTertiary).copyWith(fontSize: 12.5);
    final amber = AppType.bodySmall(color: cc.warning)
        .copyWith(fontSize: 13, fontWeight: FontWeight.w600);
    final way = t.noWay ? tripMissingText(TripFact.route) : tripRouteLine(t);
    final who = [
      if (t.partyLine.isNotEmpty) t.partyLine else tripLead(t),
      if (t.names.isNotEmpty && t.partyLine.isNotEmpty) tripLead(t),
    ].join(' · ');
    final facts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(way,
            style: AppType.bodySmall(
                    color: t.noWay ? cc.warning : cc.textPrimary)
                .copyWith(fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(
          [
            t.vehicle.isEmpty ? tripMissingText(TripFact.vehicle) : t.vehicle,
            if (tripPassengerWords(t).isNotEmpty) tripPassengerWords(t),
            who,
          ].join(' · '),
          style: AppType.bodySmall(color: cc.textSecondary)
              .copyWith(fontSize: 13),
        ),
        const SizedBox(height: 2),
        Text(
            [
              t.booking.number,
              if (t.invoice.isNotEmpty) t.invoice,
            ].join(' · '),
            style: muted),
        if (t.mismatch.isNotEmpty) ...[
          const SizedBox(height: AppSpace.xs),
          TripMismatchFlag(t),
        ],
      ],
    );
    final press = env.canEdit
        ? OutlinedButton.icon(
            icon: const Icon(Icons.edit_calendar_outlined, size: 17),
            label: const Text('Enter the day'),
            onPressed: () => showTripFactsDialog(context, t),
          )
        : null;
    final missing = Text(tripMissingText(TripFact.day), style: amber);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(height: 1, color: cc.line),
        InkWell(
          key: ValueKey('undated-${t.key}'),
          onTap: () => env.onOpen(t),
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.md, vertical: AppSpace.sm2),
            child: phone
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      facts,
                      const SizedBox(height: AppSpace.sm),
                      Wrap(
                        spacing: AppSpace.smd,
                        runSpacing: AppSpace.sm,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          missing,
                          if (press != null) SizedBox(height: 44, child: press),
                        ],
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: facts),
                      const SizedBox(width: AppSpace.md),
                      missing,
                      if (press != null) ...[
                        const SizedBox(width: AppSpace.md),
                        press,
                      ],
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

// ── The other days ────────────────────────────────────────────────────

/// The nearest days that have transfers still to happen, each a press
/// away: the board opens on today, and an empty today says nothing about
/// tomorrow.
class NextTransferDays extends StatelessWidget {
  const NextTransferDays({
    super.key,
    required this.days,
    required this.layout,
    required this.onDay,
  });

  /// `tripDays` without the chosen day; never empty.
  final List<({OpsDay day, int trips})> days;
  final OpsLayout layout;
  final void Function(OpsDay day) onDay;

  @override
  Widget build(BuildContext context) {
    final shown = days.take(layout.phone ? 3 : 6).toList();
    final later = days.length - shown.length;
    final quiet = AppType.bodySmall(color: cc.textSecondary);
    return Wrap(
      spacing: AppSpace.sm,
      runSpacing: AppSpace.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Next days with transfers', style: quiet),
        for (final d in shown)
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: Size(0, layout.phone ? 44 : 36),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            onPressed: () => onDay(d.day),
            child: Text('${shortDate(d.day)} · ${d.trips}',
                semanticsLabel: '${shortDate(d.day)}, '
                    '${d.trips == 1 ? '1 transfer' : '${d.trips} transfers'}'),
          ),
        if (later > 0)
          Text(later == 1 ? 'and 1 later day' : 'and $later later days',
              style: quiet),
      ],
    );
  }
}

// ── The window ────────────────────────────────────────────────────────

/// Opens the window that fills in what is missing on [trip].
Future<void> showTripFactsDialog(BuildContext context, TripView trip) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => TripFactsDialog(trip: trip),
    );

/// One box for each fact the transfer has not: the day, the pick-up time,
/// the route, the vehicle, how many travel. What is known already is
/// changed on the booking, not here.
class TripFactsDialog extends ConsumerStatefulWidget {
  const TripFactsDialog({super.key, required this.trip});

  final TripView trip;

  @override
  ConsumerState<TripFactsDialog> createState() => _TripFactsDialogState();
}

class _TripFactsDialogState extends ConsumerState<TripFactsDialog> {
  final _route = TextEditingController();
  final _vehicle = TextEditingController();
  final _people = TextEditingController();
  OpsDay? _day;
  String _clock = '';
  bool _saving = false;
  String? _error;

  Set<TripFact> get _missing => widget.trip.missing;

  @override
  void dispose() {
    _route.dispose();
    _vehicle.dispose();
    _people.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    final today = saudiToday(ref.read(opsClockProvider)());
    DateTime local(OpsDay d) => DateTime(d.year, d.month, d.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: local(_day ?? today),
      currentDate: local(today),
      firstDate: local(today.addDays(-60)),
      lastDate: local(today.addDays(730)),
      helpText: 'The day of the pick-up',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _day = OpsDay(picked.year, picked.month, picked.day);
      _error = null;
    });
  }

  Future<void> _pickTime() async {
    final now = _clock.split(':').map(int.tryParse).toList();
    final picked = await showTimePicker(
      context: context,
      initialTime: now.length == 2
          ? TimeOfDay(hour: now.first ?? 12, minute: now.last ?? 0)
          : const TimeOfDay(hour: 12, minute: 0),
      helpText: 'The pick-up time, on the clock of the place',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    String two(int n) => n.toString().padLeft(2, '0');
    setState(() {
      _clock = '${two(picked.hour)}:${two(picked.minute)}';
      _error = null;
    });
  }

  Future<void> _save() async {
    final t = widget.trip;
    final typed = _people.text.trim();
    final people = int.tryParse(typed);
    if (typed.isNotEmpty && (people == null || people < 1 || people > 999)) {
      setState(() => _error = 'Write the passengers as a number.');
      return;
    }
    final day = _day ?? t.day;
    if (_clock.isNotEmpty && day == null) {
      setState(() => _error = 'Choose the day first.');
      return;
    }
    if (_day == null &&
        _clock.isEmpty &&
        typed.isEmpty &&
        _route.text.trim().isEmpty &&
        _vehicle.text.trim().isEmpty) {
      setState(() => _error = _missing.contains(TripFact.day)
          ? 'Choose the day first.'
          : 'Nothing is filled in yet.');
      return;
    }
    setState(() => _saving = true);
    final save = ref.read(serviceSaverProvider);
    final line = filledIn(t,
        day: _day,
        clock: _clock,
        route: _route.text,
        vehicle: _vehicle.text,
        passengers: people);
    final ok = await runBoardPress(context, () => save(t.booking, line),
        success: _day == null
            ? 'Saved'
            : 'Saved. The transfer is on ${shortDate(_day!)}.');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  /// A box that opens a picker: the label, and what was chosen.
  Widget _choice(String label, String value, IconData icon,
      Future<void> Function() onTap) {
    final empty = value.isEmpty;
    return InkWell(
      onTap: _saving ? null : onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InputDecorator(
        isEmpty: false,
        decoration: InputDecoration(
          labelText: label,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          suffixIcon: Icon(icon),
        ),
        child: Text(empty ? 'Not entered' : value,
            style: AppType.body(color: empty ? cc.warning : cc.textPrimary)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.trip;
    final quiet = AppType.bodySmall(color: cc.textSecondary);
    final known = [
      if (!t.noWay) tripRouteLine(t),
      if (t.vehicle.isNotEmpty) t.vehicle,
      if (tripPassengerWords(t).isNotEmpty) tripPassengerWords(t),
      if (t.day != null) shortDate(t.day!),
      if (t.clock != null) t.clock!,
    ].join(' · ');
    const gap = SizedBox(height: AppSpace.smd);
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Fill in the transfer'),
          if (known.isNotEmpty) ...[
            const SizedBox(height: AppSpace.xs),
            Text(known,
                style: quiet.copyWith(
                    color: cc.textPrimary, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 2),
          Text(
              [
                t.partyLine.isEmpty ? tripLead(t) : t.partyLine,
                t.booking.number,
              ].join(context.isNarrow ? '\n' : ' · '),
              style: quiet),
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 460),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (t.words.isNotEmpty) ...[
                Text('On the invoice: ${t.words}', style: quiet),
                const SizedBox(height: AppSpace.md),
              ],
              if (_missing.contains(TripFact.day)) ...[
                _choice(
                    'Day of the pick-up',
                    _day == null ? '' : longDate(_day!),
                    Icons.calendar_today_outlined,
                    _pickDay),
                gap,
              ],
              if (_missing.contains(TripFact.time)) ...[
                _choice('Pick-up time', _clock, Icons.schedule, _pickTime),
                gap,
              ],
              if (_missing.contains(TripFact.route)) ...[
                TextField(
                  controller: _route,
                  enabled: !_saving,
                  decoration: const InputDecoration(
                      labelText: 'Route',
                      hintText: 'Jeddah Airport › Makkah hotel'),
                ),
                gap,
              ],
              if (_missing.contains(TripFact.vehicle)) ...[
                TextField(
                  controller: _vehicle,
                  enabled: !_saving,
                  decoration: const InputDecoration(
                      labelText: 'Vehicle', hintText: 'HiAce'),
                ),
                gap,
              ],
              if (_missing.contains(TripFact.passengers))
                TextField(
                  controller: _people,
                  enabled: !_saving,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Passengers'),
                ),
              if (_error != null) ...[
                const SizedBox(height: AppSpace.sm),
                Text(_error!, style: AppType.bodySmall(color: cc.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Go back'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }
}
