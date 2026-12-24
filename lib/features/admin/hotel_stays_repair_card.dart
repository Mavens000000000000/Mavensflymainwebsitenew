/// Settings, the owner's login only (the same test as the CEO door and the
/// Board, [isOwnerLogin]; the server accepts the same addresses): invoices
/// saved before Hotel check-ins and Transport dispatch followed them may
/// have hotel stays and transfers the boards do not show, or show with old
/// dates. This lists what would change, and puts it right only when asked,
/// fifty invoices at a time (functions/stay-repair.js). Only bookings are
/// ever written.
library;

import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/api_base.dart';
import 'admin_providers.dart';
import 'booking_line_changes.dart' show stayDayWords;
import 'ops/ops_sources.dart' show isOwnerLogin;
import 'widgets/admin_ui.dart';

/// One stay or transfer of a list, and what happens to it; a sale that is
/// left alone has only [what]: why. A transfer has its way in [hotel] and
/// its day in [checkIn].
class StayRepairRow {
  const StayRepairRow({
    this.invoice = '',
    this.booking = '',
    this.name = '',
    this.hotel = '',
    this.checkIn = '',
    this.checkOut = '',
    this.what = '',
  });

  final String invoice, booking, name, hotel, checkIn, checkOut, what;

  factory StayRepairRow.fromMap(Map<dynamic, dynamic> m) {
    String text(String key) => '${m[key] ?? ''}'.trim();
    return StayRepairRow(
      invoice: text('invoice'),
      booking: text('booking'),
      name: text('name'),
      hotel: text('hotel'),
      checkIn: text('checkIn'),
      checkOut: text('checkOut'),
      what: text(m.containsKey('why') ? 'why' : 'what'),
    );
  }

  /// `MF-INV-… · Adeel Sample · Sample Towers  ›  10 Jan 2027 to 15 Jan
  /// 2027 (new on the board)`.
  String get words {
    final who = [invoice, name, hotel].where((p) => p.isNotEmpty).join(' · ');
    if (checkIn.isEmpty) return '$who  ›  $what';
    final until = checkOut.isEmpty ? '' : ' to ${stayDayWords(checkOut)}';
    return '$who  ›  ${stayDayWords(checkIn)}$until ($what)';
  }
}

/// A list of the plan: how many there are, and the first of them.
typedef StayRepairList = ({int count, List<StayRepairRow> rows});

/// What a check found.
class StayRepairPlan {
  const StayRepairPlan({
    required this.show,
    required this.cancel,
    required this.flag,
    required this.left,
    required this.bookings,
    required this.unmarked,
    required this.invoicesRead,
    required this.bookingsRead,
    required this.todo,
  });

  final StayRepairList show, cancel, flag, left;

  /// Bookings to put right, and stays Hotel check-ins will ask a mark for.
  final int bookings, unmarked;
  final int invoicesRead, bookingsRead;

  /// The invoices to put right, the latest check-ins first.
  final List<String> todo;

  factory StayRepairPlan.fromMap(Map<String, dynamic> m) {
    int number(Object? v) => v is num ? v.toInt() : 0;
    StayRepairList list(String key) {
      final raw = m[key];
      if (raw is! Map) return (count: 0, rows: const []);
      return (
        count: number(raw['count']),
        rows: [
          for (final r in (raw['rows'] is List ? raw['rows'] as List : const []))
            if (r is Map) StayRepairRow.fromMap(r),
        ],
      );
    }

    final read = m['read'];
    return StayRepairPlan(
      show: list('show'),
      cancel: list('cancel'),
      flag: list('flag'),
      left: list('left'),
      bookings: number(m['bookings']),
      unmarked: number(m['unmarked']),
      invoicesRead: read is Map ? number(read['invoices']) : 0,
      bookingsRead: read is Map ? number(read['bookings']) : 0,
      todo: [
        for (final n in (m['todo'] is List ? m['todo'] as List : const []))
          '$n',
      ],
    );
  }
}

/// What one group of invoices came to.
typedef StayRepairDone = ({int changed, int failed, bool stopped});

/// The two calls: the check, and one group put right.
typedef StayRepairApi = ({
  Future<StayRepairPlan> Function() check,
  Future<StayRepairDone> Function(List<String> numbers) apply,
});

/// The server's answer was not a plain yes: [status] 403 is a login the
/// server does not take as the owner's.
class StayRepairRefused implements Exception {
  const StayRepairRefused(this.status);
  final int status;
  @override
  String toString() => 'StayRepairRefused($status)';
}

final stayRepairApiProvider = Provider<StayRepairApi>((ref) {
  Future<Map<String, dynamic>> post(Map<String, dynamic> body) async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken() ?? '';
    final r = await http
        .post(Uri.parse('$kApiBase/admin/records/hotel-stays'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: json.encode(body))
        .timeout(const Duration(minutes: 3));
    final m = json.decode(r.body);
    if (r.statusCode != 200 || m is! Map || m['ok'] != true) {
      throw StayRepairRefused(r.statusCode);
    }
    return Map<String, dynamic>.from(m);
  }

  return (
    check: () async => StayRepairPlan.fromMap(await post(const {})),
    apply: (numbers) async {
      final m = await post({'apply': true, 'numbers': numbers});
      return (
        changed: (m['changed'] as num?)?.toInt() ?? 0,
        failed: m['failed'] is List ? (m['failed'] as List).length : 0,
        stopped: m['stopped'] == true,
      );
    },
  );
});

/// The most invoices the server takes at once.
const _group = 50;

class HotelStaysRepairCard extends ConsumerStatefulWidget {
  const HotelStaysRepairCard({super.key});

  @override
  ConsumerState<HotelStaysRepairCard> createState() => _RepairCardState();
}

class _RepairCardState extends ConsumerState<HotelStaysRepairCard> {
  StayRepairPlan? _plan;
  bool _busy = false;

  /// Invoices done so far while a repair runs, else null.
  int? _done;
  String? _said, _warning, _error;

  /// The server takes the owner's addresses only; a Super Admin record
  /// with another address is refused there, and told so here, not sent
  /// to check its connection.
  static bool _notOwner(Object e) => e is StayRepairRefused && e.status == 403;

  Future<void> _check() async {
    setState(() {
      _busy = true;
      _said = _warning = _error = null;
    });
    try {
      final plan = await ref.read(stayRepairApiProvider).check();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _plan = plan;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _notOwner(e)
            ? 'Only the owner\'s login can run this check.'
            : 'Could not read the bookings. Check your connection and try '
                'again.';
      });
    }
  }

  /// Every invoice of [plan], group by group. It was asked for, so it goes
  /// on when Settings is left meanwhile; a second Check shows what is left.
  Future<void> _apply(StayRepairPlan plan) async {
    final todo = plan.todo;
    final api = ref.read(stayRepairApiProvider);
    setState(() {
      _busy = true;
      _done = 0;
      _said = _warning = _error = null;
    });
    var changed = 0, failed = 0, stopped = false, broke = false;
    var refused = false;
    try {
      for (var i = 0; i < todo.length && !stopped; i += _group) {
        final end = i + _group < todo.length ? i + _group : todo.length;
        final r = await api.apply(todo.sublist(i, end));
        changed += r.changed;
        failed += r.failed;
        stopped = r.stopped;
        if (mounted && !stopped) setState(() => _done = end);
      }
    } catch (e) {
      broke = true;
      refused = _notOwner(e);
    }
    if (!mounted) return;
    final put = '$changed booking${changed == 1 ? '' : 's'} put right.';
    setState(() {
      _busy = false;
      _done = null;
      // What was listed is no longer what is left.
      _plan = null;
      if (stopped) {
        _warning = '$put The database\'s allowance for today is used up, so '
            'the rest was not tried. Press Check again tomorrow.';
      } else if (refused) {
        if (changed > 0) _said = put;
        _error = 'Only the owner\'s login can put bookings right.';
      } else if (broke || failed > 0) {
        if (changed > 0) _said = put;
        _error = 'Some bookings may not have been written. Press Check again '
            'to see what is left.';
      } else {
        _said = put;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(staffSelfProvider).value;
    if (!isOwnerLogin(me)) return const SizedBox.shrink();
    final plan = _plan;
    final n = plan?.bookings ?? 0;
    final done = _done;
    final strong =
        AppType.bodySmall().copyWith(fontWeight: FontWeight.w600);
    // A stay or a transfer: a booking calls both a service.
    String services(int k, String one, String many) =>
        k == 1 ? '1 service $one' : '$k services $many';
    return AdminPanel(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Older bookings for Hotel check-ins and Transport dispatch',
              style: AppType.h3().copyWith(fontSize: 18)),
          const SizedBox(height: AppSpace.sm),
          Text(
              'Invoices saved before this update may have hotel stays and '
              'transfers that the two boards do not show, or show with old '
              'dates. Check lists them; nothing is written until you ask. '
              'Only bookings are written. Invoices, payments, the ledger and '
              'the desk\'s marks on the boards are never touched. August test '
              'numbers (MF-BKG-2608…) and anything marked TEST are left '
              'alone.',
              style: AppType.bodySmall(color: cc.textSecondary)),
          const SizedBox(height: AppSpace.md),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('hotel-stays-check'),
                style: _tall,
                icon: const Icon(Icons.search, size: 18),
                label: Text(_busy && done == null ? 'Working…' : 'Check'),
                onPressed: _busy ? null : _check,
              ),
              if (plan != null && plan.todo.isNotEmpty)
                FilledButton.icon(
                  key: const ValueKey('hotel-stays-apply'),
                  style: _tall,
                  icon: const Icon(Icons.done_all, size: 18),
                  label: Text(done != null
                      ? 'Done $done of ${plan.todo.length}…'
                      : 'Put $n booking${n == 1 ? '' : 's'} right'),
                  onPressed: _busy ? null : () => _apply(plan),
                ),
            ],
          ),
          for (final (key, words, color) in [
            ('said', _said, cc.success),
            ('warning', _warning, cc.warning),
            ('error', _error, cc.error),
          ])
            if (words != null) ...[
              const SizedBox(height: AppSpace.sm),
              Text(words,
                  key: ValueKey('hotel-stays-$key'),
                  style: AppType.bodySmall(color: color)
                      .copyWith(fontWeight: FontWeight.w600)),
            ],
          if (plan != null) ...[
            if (plan.todo.isEmpty) ...[
              const SizedBox(height: AppSpace.sm),
              Text('Every hotel stay and transfer on an invoice is on its '
                  'board.',
                  key: const ValueKey('hotel-stays-none'),
                  style: strong.copyWith(color: cc.success)),
            ],
            const SizedBox(height: AppSpace.sm),
            Text(
                'This read ${plan.invoicesRead} '
                'invoice${plan.invoicesRead == 1 ? '' : 's'} and '
                '${plan.bookingsRead} '
                'booking${plan.bookingsRead == 1 ? '' : 's'}.'
                '${plan.unmarked == 0 ? '' : ' ${plan.unmarked == 1 ? '1 hotel stay' : '${plan.unmarked} hotel stays'} '
                    'began in the last 15 days. Hotel check-ins will ask for '
                    '${plan.unmarked == 1 ? 'its' : 'their'} mark, because '
                    'nobody could mark ${plan.unmarked == 1 ? 'it' : 'them'} '
                    'before.'}',
                style: AppType.bodySmall(color: cc.textSecondary)),
            for (final (list, words, color) in [
              (
                plan.show,
                services(plan.show.count, 'will appear or get what is missing',
                    'will appear or get what is missing'),
                cc.textPrimary
              ),
              (
                plan.cancel,
                services(
                    plan.cancel.count,
                    'will be cancelled, because its invoice no longer has it',
                    'will be cancelled, because their invoice no longer has '
                        'them'),
                cc.textPrimary
              ),
              (
                plan.flag,
                services(
                    plan.flag.count,
                    'will only be flagged, because somebody has worked on it',
                    'will only be flagged, because somebody has worked on '
                        'them'),
                cc.textPrimary
              ),
              (plan.left, '${plan.left.count} left alone', cc.textSecondary),
            ])
              if (list.count > 0) ...[
                const SizedBox(height: AppSpace.md),
                Text(words, style: strong.copyWith(color: color)),
                _rows(list),
              ],
          ],
        ],
      ),
    );
  }

  static const _tall = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(0, 44)));

  /// The rows scroll in their own box, as the department records do; how
  /// many more there are stands under them, always in sight.
  Widget _rows(StayRepairList list) {
    Widget row(String words, Color color) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(words, style: AppType.bodySmall(color: color)),
        );
    return Container(
      margin: const EdgeInsets.only(top: AppSpace.sm),
      padding: const EdgeInsets.symmetric(vertical: 4),
      constraints: const BoxConstraints(maxHeight: 260),
      decoration: BoxDecoration(
        border: Border.all(color: cc.line),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                for (final r in list.rows) row(r.words, cc.textPrimary),
              ],
            ),
          ),
          if (list.count > list.rows.length) ...[
            Divider(height: 1, thickness: 1, color: cc.line),
            row('and ${list.count - list.rows.length} more', cc.textSecondary),
          ],
        ],
      ),
    );
  }
}
