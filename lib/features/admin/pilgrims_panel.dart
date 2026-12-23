/// The traveller list of a booking, for every service: a panel on the booking page, an
/// editor, and the rooming list and manifest exports.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/pilgrims.dart';
import 'admin_providers.dart';
import '../../data/models/booking_spec.dart';
import 'booking_repo.dart'
    show BookingSaveRefused, bookingTimelineEvent, rederiveBooking;
import '../../data/traveller_lists.dart'
    show ListedTraveller, travellerListApiProvider;
import 'traveller_lists.dart';
import 'traveller_register.dart';
import 'widgets/admin_ui.dart';

bool _sameList(List<Pilgrim> a, List<Pilgrim> b) => listEquals(
    [for (final p in a) p.toMap().toString()],
    [for (final p in b) p.toMap().toString()]);

/// What importing [travellers] into the FRESH booking writes: a refusal
/// in plain words, or the fields to merge onto the document.
({String? refusal, Map<String, dynamic> data, String onto, int added})
    planTravellerImport(ConfirmedBooking fresh, List<Pilgrim> travellers,
        {String componentId = '', DateTime? now}) {
  ({String? refusal, Map<String, dynamic> data, String onto, int added})
      refuse(String why) => (refusal: why, data: const {}, onto: '', added: 0);
  if (fresh.stage == BookingStage.cancelled) {
    return refuse('This booking was cancelled. Nothing was saved.');
  }
  final merged = mergePilgrims(fresh.pilgrims, travellers);
  final data = <String, dynamic>{
    'pilgrims': [for (final p in merged) p.toMap()],
    'updatedAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
  };
  var onto = 'the traveller list';
  if (componentId.isNotEmpty) {
    final at = fresh.components.where((c) => c.id == componentId);
    if (at.isEmpty || at.first.status == ComponentStatus.cancelled) {
      return refuse(
          'This service is no longer on the booking. Nothing was saved.');
    }
    onto = bookingSpecFor(at.first.kind).label;
    final next = fresh.copyWith(components: [
      for (final x in fresh.components)
        if (x.id != componentId)
          x
        else
          x.copyWith(fields: {
            ...x.fields,
            'travellers': mergeTravellerNames(x.fields['travellers'],
                [for (final t in travellers) t.name]),
          }),
    ]);
    data.addAll({...rederiveBooking(next, now: now).toMap(), ...data});
  }
  return (
    refusal: null,
    data: data,
    onto: onto,
    added: merged.length - fresh.pilgrims.length,
  );
}

abstract interface class PilgrimWriter {
  /// Replaces the list. [base] is the list the editor opened with; if
  /// the stored one is different now, nothing is written.
  Future<void> save(String bookingNumber,
      {required List<Pilgrim> base, required List<Pilgrim> next});

  /// Adds [travellers] to the FRESH traveller list and, when
  /// [componentId] is given, their names to that service. Returns how
  /// many were new to the booking.
  Future<int> importInto(String bookingNumber,
      {required List<Pilgrim> travellers,
      String componentId = '',
      String from = ''});
}

class FirestorePilgrimWriter implements PilgrimWriter {
  FirestorePilgrimWriter(this._db, this._me);
  final FirebaseFirestore _db;
  final String _me;

  @override
  Future<void> save(String bookingNumber,
      {required List<Pilgrim> base, required List<Pilgrim> next}) async {
    final ref = _db.collection('confirmedBookings').doc(bookingNumber);
    final refusal = await _db.runTransaction<String?>((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) {
        return 'Booking $bookingNumber no longer exists. Nothing was saved.';
      }
      final stored = pilgrimsFromRaw(snap.data()!['pilgrims']);
      if (!_sameList(stored, base)) {
        return 'Someone else changed the traveller list while it was open. '
            'Nothing was saved. Close it and open it again.';
      }
      tx.update(ref, {
        'pilgrims': [for (final p in next) p.toMap()],
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      });
      tx.set(
          ref.collection('timeline').doc(),
          bookingTimelineEvent('Traveller list updated', _me,
              detail: '${next.length} on the list'));
      return null;
    });
    if (refusal != null) throw BookingSaveRefused(refusal);
  }

  @override
  Future<int> importInto(String bookingNumber,
      {required List<Pilgrim> travellers,
      String componentId = '',
      String from = ''}) async {
    final ref = _db.collection('confirmedBookings').doc(bookingNumber);
    var added = 0;
    final refusal = await _db.runTransaction<String?>((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) {
        return 'Booking $bookingNumber no longer exists. Nothing was saved.';
      }
      final plan = planTravellerImport(
          ConfirmedBooking.fromMap(snap.id, snap.data()!), travellers,
          componentId: componentId);
      if (plan.refusal != null) return plan.refusal;
      added = plan.added;
      final onto = plan.onto;
      tx.set(ref, plan.data, SetOptions(merge: true));
      tx.set(
          ref.collection('timeline').doc(),
          bookingTimelineEvent('Travellers imported from a list', _me,
              detail: '${travellers.length} onto $onto'
                  '${from.isEmpty ? '' : ', from $from'}'));
      return null;
    });
    if (refusal != null) throw BookingSaveRefused(refusal);
    return added;
  }
}

final pilgrimWriterProvider = Provider<PilgrimWriter>((ref) =>
    FirestorePilgrimWriter(FirebaseFirestore.instance,
        ref.watch(staffSelfProvider).value?.email ?? ''));

class PilgrimsPanel extends ConsumerWidget {
  const PilgrimsPanel(
      {super.key,
      required this.booking,
      required this.canManage,
      this.now,
      this.onBill});

  final ConfirmedBooking booking;
  final bool canManage;
  final DateTime? now;

  /// Opens "Add travellers to the invoice". Null hides the button.
  final VoidCallback? onBill;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = booking.pilgrims;
    final today = now ?? DateTime.now();
    final travel = booking.travelStartAt;
    final s = PilgrimSummary(list, travelStart: travel, today: today);
    Widget count(String label, int done, {bool bad = false}) => Text(
        '$label $done of ${s.total}',
        style: AppType.bodySmall(
            color: bad ? cc.warning : cc.success));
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
                Text('TRAVELLERS (${s.total})',
                    style: AppType.eyebrow(color: cc.textTertiary)),
                if (list.isNotEmpty) ...[
                  TextButton.icon(
                    key: const ValueKey('pilgrims-rooming'),
                    icon: const Icon(Icons.bed_outlined, size: 15),
                    label: const Text('Rooming list'),
                    onPressed: () => exportSheet(
                        'rooming-list-${booking.number}.xlsx',
                        kRoomingListHeaders,
                        roomingListRows(list),
                        title: 'Rooming list · ${booking.number} · '
                            '${booking.customerName}'),
                  ),
                  TextButton.icon(
                    key: const ValueKey('pilgrims-manifest'),
                    icon: const Icon(Icons.list_alt_outlined, size: 15),
                    label: const Text('Manifest'),
                    onPressed: () => exportSheet(
                        'manifest-${booking.number}.xlsx',
                        kManifestHeaders,
                        manifestRows(list),
                        title: 'Group manifest · ${booking.number} · '
                            '${booking.customerName}'),
                  ),
                ],
                if (canManage)
                  TextButton.icon(
                    key: const ValueKey('pilgrims-import'),
                    icon: const Icon(Icons.group_add_outlined, size: 15),
                    label: const Text('Import from traveller list'),
                    onPressed: () =>
                        importFromTravellerList(context, ref, booking),
                  ),
                if (onBill != null)
                  TextButton.icon(
                    key: const ValueKey('pilgrims-bill'),
                    icon: const Icon(Icons.receipt_long_outlined, size: 15),
                    label: const Text('Add to invoice'),
                    onPressed: onBill,
                  ),
                if (canManage)
                  TextButton.icon(
                    key: const ValueKey('pilgrims-edit'),
                    icon: const Icon(Icons.edit_outlined, size: 15),
                    label: Text(list.isEmpty ? 'Add travellers' : 'Edit list'),
                    onPressed: () => showDialog<void>(
                      context: context,
                      barrierDismissible: false,
                      builder: (_) => PilgrimsEditor(booking: booking),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            if (list.isEmpty)
              Text(
                  'No travellers listed yet. List each traveller once, with '
                  'passport, visa, ticket and room, to check the group '
                  'before it travels.',
                  style: AppType.bodySmall(color: cc.textSecondary))
            else ...[
              Wrap(spacing: AppSpace.md, runSpacing: 2, children: [
                count('Visas issued', s.visasIssued,
                    bad: s.visasIssued < s.total),
                if (s.visasRejected > 0)
                  Text(
                      '${s.visasRejected} visa${s.visasRejected == 1 ? '' : 's'} rejected',
                      key: const ValueKey('pilgrims-visa-rejected'),
                      style: AppType.bodySmall(color: cc.error)),
                count('Tickets issued', s.ticketsIssued,
                    bad: s.ticketsIssued < s.total),
                if (s.noPassport > 0)
                  Text('${s.noPassport} without a passport number',
                      style: AppType.bodySmall(color: cc.warning)),
                if (s.noRoom > 0)
                  Text('${s.noRoom} without a room',
                      style: AppType.bodySmall(color: cc.warning)),
              ]),
              const SizedBox(height: AppSpace.sm),
              for (var i = 0; i < list.length; i++)
                _row(i, list[i], travel, today),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(int i, Pilgrim p, DateTime? travel, DateTime today) {
    final warn = passportWarning(p, travelStart: travel, today: today);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${i + 1}. ${p.name}',
            style: AppType.bodySmall(color: cc.textPrimary)
                .copyWith(fontWeight: FontWeight.w600)),
        Text(
            [
              p.passportNumber.isEmpty
                  ? 'No passport number'
                  : 'Passport ${p.passportNumber}'
                      '${p.passportExpiry.isEmpty ? '' : ', expires ${p.passportExpiry}'}',
              'Visa: ${p.visa.label}',
              'Ticket: ${p.ticket.label}',
              p.room.isEmpty ? 'No room' : 'Room ${p.room}',
            ].join(' · '),
            style: AppType.bodySmall(color: cc.textSecondary)),
        if (warn != null)
          Text(warn, style: AppType.bodySmall(color: cc.error)),
      ]),
    );
  }
}

class _Row {
  _Row(Pilgrim p)
      : name = TextEditingController(text: p.name),
        passport = TextEditingController(text: p.passportNumber),
        expiry = TextEditingController(text: p.passportExpiry),
        room = TextEditingController(text: p.room),
        visa = p.visa,
        ticket = p.ticket,
        gender = p.gender,
        ageGroup = p.ageGroup,
        bed = p.bed;
  final TextEditingController name, passport, expiry, room;
  PilgrimVisa visa;
  PilgrimTicket ticket;
  String gender, ageGroup, bed;

  bool get blank =>
      name.text.trim().isEmpty &&
      passport.text.trim().isEmpty &&
      expiry.text.trim().isEmpty &&
      room.text.trim().isEmpty;

  Pilgrim get value => Pilgrim(
        name: name.text.trim(),
        passportNumber: passport.text.trim().toUpperCase(),
        passportExpiry: expiry.text.trim(),
        visa: visa,
        ticket: ticket,
        room: room.text.trim(),
        gender: gender,
        ageGroup: ageGroup,
        bed: bed,
      );

  void dispose() {
    name.dispose();
    passport.dispose();
    expiry.dispose();
    room.dispose();
  }
}

class PilgrimsEditor extends ConsumerStatefulWidget {
  const PilgrimsEditor({super.key, required this.booking});
  final ConfirmedBooking booking;

  @override
  ConsumerState<PilgrimsEditor> createState() => _PilgrimsEditorState();
}

class _PilgrimsEditorState extends ConsumerState<PilgrimsEditor> {
  late final List<_Row> _rows = [
    for (final p in widget.booking.pilgrims) _Row(p),
  ];
  bool _saving = false;
  String? _error;

  /// Travellers chosen from the register for this booking: on save
  /// they post to the account, so the register says Posted.
  final _picked = <ListedTraveller>[];

  List<Pilgrim> get _packagePeople => pilgrimsFromTravellersText([
        for (final c in widget.booking.components) c.fields['travellers'],
      ]);

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  /// Those picked who are on [list], each once: by the passport, or by
  /// the name where one of the two has no passport.
  List<ListedTraveller> _stillListed(List<Pilgrim> list) {
    String key(String v) => v.trim().toLowerCase();
    final told = <String>{};
    return [
      for (final t in _picked)
        if (list.any((p) =>
                p.passportNumber.isEmpty || t.passportNumber.trim().isEmpty
                    ? key(p.name) == key(t.name)
                    : key(p.passportNumber) == key(t.passportNumber)) &&
            told.add(t.id))
          t,
    ];
  }

  Future<void> _save() async {
    final rows = [
      for (final r in _rows)
        if (!r.blank) r,
    ];
    String? error;
    final seen = <String>{};
    for (var i = 0; i < rows.length && error == null; i++) {
      final p = rows[i].value;
      final n = i + 1;
      if (p.name.isEmpty) {
        error = 'Row $n needs a name.';
      } else if (p.passportExpiry.isNotEmpty && p.expiryDate == null) {
        error = 'Row $n: write the passport expiry as year-month-day, '
            'for example 2031-04-18.';
      } else if (p.passportNumber.isNotEmpty &&
          !seen.add(p.passportNumber)) {
        error = 'Row $n: passport ${p.passportNumber} is on the list twice.';
      }
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(pilgrimWriterProvider).save(widget.booking.number,
          base: widget.booking.pilgrims,
          next: [for (final r in rows) r.value]);
      // Register travellers used here post to the account: status
      // and link only, no money, never twice for one booking. Who was
      // taken off the list again is not used by it.
      final used = _stillListed([for (final r in rows) r.value]);
      if (used.isNotEmpty) {
        try {
          await ref.read(travellerListApiProvider).postUse(used,
              booking: widget.booking.number,
              invoice: widget.booking.invoiceNumber,
              service: 'Traveller list',
              accountName: widget.booking.customerName);
          _picked.clear();
        } catch (e) {
          messenger.showSnackBar(SnackBar(
              backgroundColor: cc.error,
              content: Text('Traveller list saved, but the travellers '
                  'did not post to the account: $e')));
        }
      }
      messenger.showSnackBar(SnackBar(
          content: Text('Traveller list saved, ${rows.length} on the list')));
      navigator.pop();
    } on BookingSaveRefused catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Nothing was saved. Check your connection and try again.';
      });
    }
  }

  Widget _field(TextEditingController c, String label, Key key,
          {String? hint, double width = 150}) =>
      SizedBox(
        width: width,
        child: TextField(
          key: key,
          controller: c,
          enabled: !_saving,
          decoration:
              InputDecoration(labelText: label, hintText: hint, isDense: true),
        ),
      );

  Widget _choice<T>(Key key, String label, T value, List<T> items,
          String Function(T) text, ValueChanged<T> onChanged) =>
      SizedBox(
        width: 150,
        child: DropdownButtonFormField<T>(
          key: key,
          initialValue: value,
          isDense: true,
          isExpanded: true,
          decoration: InputDecoration(labelText: label, isDense: true),
          items: [
            for (final i in items)
              DropdownMenuItem(
                  value: i,
                  child: Text(text(i), overflow: TextOverflow.ellipsis)),
          ],
          onChanged: _saving ? null : (v) => setState(() => onChanged(v as T)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final named = _rows.isEmpty ? _packagePeople : const <Pilgrim>[];
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Traveller list', style: AppType.h2Page()),
          const SizedBox(height: AppSpace.xs),
          Text('${widget.booking.number} · ${widget.booking.customerName}',
              style: AppType.bodySmall(color: cc.textSecondary)),
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 760),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        'Names as printed in the passport. Type passport '
                        'numbers yourself; nothing is read from a scan.',
                        style: AppType.bodySmall(color: cc.textSecondary)),
                    const SizedBox(height: AppSpace.sm),
                    OutlinedButton.icon(
                      key: const ValueKey('pilgrims-from-register'),
                      icon: const Icon(Icons.how_to_reg_outlined, size: 16),
                      label: const Text('Pick from Traveller Register'),
                      onPressed: () async {
                        final picked = await showTravellerRegister(context,
                            pickFor: 'this booking');
                        if (picked == null || !mounted) return;
                        _picked.addAll(picked);
                        setState(() {
                          for (final t in picked) {
                            final p = t.toPilgrim();
                            if (!_rows.any((r) => samePilgrim(r.value, p))) {
                              _rows.add(_Row(p));
                            }
                          }
                        });
                      },
                    ),
                    if (named.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.sm),
                      OutlinedButton.icon(
                        key: const ValueKey('pilgrims-copy-names'),
                        icon: const Icon(Icons.playlist_add, size: 16),
                        label: Text('Start with the ${named.length} '
                            'name${named.length == 1 ? '' : 's'} on the package'),
                        onPressed: () => setState(
                            () => _rows.addAll([for (final p in named) _Row(p)])),
                      ),
                    ],
                    for (var i = 0; i < _rows.length; i++) ...[
                      const SizedBox(height: AppSpace.md),
                      Row(children: [
                        Text('TRAVELLER ${i + 1}',
                            style: AppType.eyebrow(color: cc.textTertiary)),
                        const Spacer(),
                        IconButton(
                          key: ValueKey('pilgrim-remove-$i'),
                          tooltip: 'Remove from the list',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: _saving
                              ? null
                              : () => setState(() => _rows.removeAt(i).dispose()),
                        ),
                      ]),
                      Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
                        _field(_rows[i].name, 'Name *', ValueKey('pilgrim-name-$i'),
                            width: 230),
                        _field(_rows[i].passport, 'Passport number',
                            ValueKey('pilgrim-passport-$i')),
                        _field(_rows[i].expiry, 'Passport expiry',
                            ValueKey('pilgrim-expiry-$i'),
                            hint: '2031-04-18'),
                        _choice<PilgrimVisa>(
                            ValueKey('pilgrim-visa-$i'),
                            'Visa',
                            _rows[i].visa,
                            PilgrimVisa.values,
                            (v) => v.label,
                            (v) => _rows[i].visa = v),
                        _choice<PilgrimTicket>(
                            ValueKey('pilgrim-ticket-$i'),
                            'Ticket',
                            _rows[i].ticket,
                            PilgrimTicket.values,
                            (v) => v.label,
                            (v) => _rows[i].ticket = v),
                        _field(_rows[i].room, 'Room', ValueKey('pilgrim-room-$i'),
                            hint: '1', width: 90),
                        _choice<String>(
                            ValueKey('pilgrim-gender-$i'),
                            'Gender',
                            _rows[i].gender,
                            const ['', ...kPilgrimGenders],
                            (v) => v.isEmpty ? 'Not said' : v,
                            (v) => _rows[i].gender = v),
                        _choice<String>(
                            ValueKey('pilgrim-age-$i'),
                            'Adult or child',
                            _rows[i].ageGroup,
                            const ['', ...kPilgrimAgeGroups],
                            (v) => v.isEmpty ? 'Not said' : v,
                            (v) => _rows[i].ageGroup = v),
                        _choice<String>(
                            ValueKey('pilgrim-bed-$i'),
                            'Bed',
                            _rows[i].bed,
                            const ['', ...kPilgrimBeds],
                            (v) => v.isEmpty ? 'Not said' : v,
                            (v) => _rows[i].bed = v),
                      ]),
                    ],
                    const SizedBox(height: AppSpace.md),
                    OutlinedButton.icon(
                      key: const ValueKey('pilgrims-add'),
                      icon: const Icon(Icons.person_add_alt, size: 16),
                      label: const Text('Add a traveller'),
                      onPressed: _saving
                          ? null
                          : () => setState(
                              () => _rows.add(_Row(const Pilgrim(name: '')))),
                    ),
                  ],
                ),
              ),
            ),
            // Under the list, not in it: with thirty travellers the
            // reason stood below the last one, out of sight.
            if (_error != null) ...[
              const SizedBox(height: AppSpace.sm),
              Text(_error!,
                  key: const ValueKey('pilgrims-error'),
                  style: AppType.bodySmall(color: cc.error)
                      .copyWith(fontWeight: FontWeight.w700)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Go back'),
        ),
        FilledButton(
          key: const ValueKey('pilgrims-save'),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save list'),
        ),
      ],
    );
  }
}

/// Kept for tests that compare two stored lists.
bool samePilgrimLists(List<Pilgrim> a, List<Pilgrim> b) => _sameList(a, b);
