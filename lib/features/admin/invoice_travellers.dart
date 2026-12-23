/// The travellers of one invoice: chosen from the Traveller Register
/// once, kept for the whole invoice, and billed line by line. A new line
/// bills them all; a line can be narrowed to some of them or given
/// another traveller of its own. Every line links the register's own
/// record (`row:…` / `list:…`): nothing is copied or created per line.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/cms_models.dart';
import '../../data/traveller_lists.dart';
import 'traveller_register.dart';

/// One person chosen for an invoice, as the register gave them.
class InvoicePerson {
  InvoicePerson({
    required this.key,
    required this.name,
    this.passport = '',
    this.status = '',
    List<RegisterRecord> records = const [],
  }) : records = [...records];

  factory InvoicePerson.fromRegister(RegisterTraveller t) => InvoicePerson(
    key: t.key,
    name: t.name,
    passport: t.passportNumber,
    status: t.status,
    records: t.records,
  );

  final String key;
  final String name;
  final String passport;

  /// The state the register said when they were chosen.
  final String status;

  /// Their records; a person seeded from a saved line knows only the
  /// record that line used.
  final List<RegisterRecord> records;

  LineTraveller line({String ref = ''}) =>
      LineTraveller(key: key, ref: ref, name: name);
}

/// The record a line of [serviceKey] uses for [p]: their record for that
/// service, else a saved-list record, else the first record free to
/// bill ([usableRecords]: the server's own rule). Never a record another
/// invoice holds: '' when they have none, and the save then says why
/// ([unbillableWhy]) instead of linking someone else's record.
String pickRefFor(
  InvoicePerson p,
  String serviceKey, {
  String invoice = '',
  String booking = '',
}) => recordFor(p.records, serviceKey, invoice: invoice, booking: booking);

/// Why [p] cannot be billed on a line of [serviceKey]: who holds their
/// record, in words.
String unbillableWhy(
  InvoicePerson p,
  String serviceKey, {
  String invoice = '',
  String booking = '',
}) {
  if (p.records.isEmpty) {
    return '${p.name} is not in the Traveller Register yet. Take them off '
        'the line, or choose them again from the register.';
  }
  RegisterRecord? held;
  for (final r in p.records) {
    if (r.heldElsewhere(invoice: invoice, booking: booking)) {
      held = r;
      break;
    }
  }
  final where = held == null
      ? ''
      : held.invoice.isNotEmpty
          ? ' ${held.invoice}${held.party.isEmpty ? '' : ' for ${held.party}'}'
          : ' booking ${held.booking}';
  return '${p.name} has no record free to bill here: their record is on'
      '${where.isEmpty ? ' another invoice' : where}. Take them off the '
      'line, or cancel or reverse that first.';
}

/// The invoice's travellers, kept for as long as the editor is open.
/// Those chosen with "Choose travellers" are the invoice's own: a new
/// line bills them all. One added through a line's "Another
/// traveller…" (or a service form's) is for that line only and is not
/// put on any other line by itself.
class InvoiceTravellerSet {
  final _people = <String, InvoicePerson>{};

  /// Every record ref known, to the person it belongs to.
  final _byRef = <String, String>{};

  /// People added for one line only.
  final _lineOnly = <String>{};

  /// The register's first page as last seen in this editor: the picker
  /// shows it at once and asks the server for the live one behind it.
  RegisterPage? firstPage;

  List<InvoicePerson> get people => _people.values.toList();
  int get length => _people.length;
  bool get isEmpty => _people.isEmpty;
  Set<String> get keys => _people.keys.toSet();
  InvoicePerson? operator [](String key) => _people[key];

  /// The invoice's own travellers: everyone but those added for one line.
  Set<String> get defaultKeys => {
        for (final k in _people.keys)
          if (!_lineOnly.contains(k)) k,
      };

  /// Added for one line only.
  bool isLineOnly(String key) => _lineOnly.contains(key);

  /// The person a line traveller is: by key, else by the record.
  String keyOf(LineTraveller t) {
    if (t.key.isNotEmpty && _people.containsKey(t.key)) return t.key;
    return _byRef[t.ref] ?? t.who;
  }

  /// Adds [people]; answers those that joined the invoice's own
  /// travellers now (new, or until now on one line only). [lineOnly]:
  /// for one line, not the whole invoice. A person known so far only by
  /// a saved line's record is now known in full.
  List<InvoicePerson> add(Iterable<InvoicePerson> people,
      {bool lineOnly = false}) {
    final added = <InvoicePerson>[];
    for (final p in people) {
      for (final r in p.records) {
        final was = _byRef[r.ref];
        if (was != null && was != p.key && was == r.ref) {
          // Seeded from an old line by its record alone.
          _people.remove(was);
          _lineOnly.remove(was);
        }
        _byRef[r.ref] = p.key;
      }
      if (_people.containsKey(p.key)) {
        // Chosen already: what the register says now is kept.
        final had = _people[p.key]!;
        _people[p.key] = InvoicePerson(
          key: p.key,
          name: p.name.isNotEmpty ? p.name : had.name,
          passport: p.passport.isNotEmpty ? p.passport : had.passport,
          status: p.status.isNotEmpty ? p.status : had.status,
          records: [
            ...p.records,
            for (final r in had.records)
              if (!p.records.any((x) => x.ref == r.ref)) r,
          ],
        );
        if (!lineOnly && _lineOnly.remove(p.key)) added.add(_people[p.key]!);
        if (lineOnly) added.add(_people[p.key]!);
        continue;
      }
      _people[p.key] = p;
      if (lineOnly) _lineOnly.add(p.key);
      added.add(p);
    }
    return added;
  }

  /// The people of saved lines, so a reopened invoice starts with them.
  void seed(Iterable<InvoiceItem> items) {
    for (final i in items) {
      for (final t in i.allTravellers) {
        final k = t.who;
        if (k.isEmpty) continue;
        if (t.ref.isNotEmpty) _byRef.putIfAbsent(t.ref, () => k);
        final had = _people[k];
        final rec = RegisterRecord(ref: t.ref);
        if (had == null) {
          _people[k] = InvoicePerson(
            key: k,
            name: t.name.isNotEmpty ? t.name : _nameOf(i, t),
            records: [if (t.ref.isNotEmpty) rec],
          );
        } else if (t.ref.isNotEmpty &&
            !had.records.any((r) => r.ref == t.ref)) {
          had.records.add(rec);
        }
      }
    }
  }

  static String _nameOf(InvoiceItem i, LineTraveller t) {
    for (final d in i.details) {
      if (d.label == 'Traveller' || d.label == 'Passenger') return d.value;
    }
    return t.key.startsWith('P:') ? 'Passport ${t.key.substring(2)}' : t.who;
  }

  /// A new line's travellers: the invoice's own (not those added for
  /// one line). The records are picked when the invoice is saved, by
  /// each line's service.
  List<LineTraveller> defaultTravellers() => [
    for (final p in _people.values)
      if (!_lineOnly.contains(p.key)) p.line(),
  ];

  /// [line] with a record on every traveller: those it had are kept (the
  /// line's own link stays as it was), the rest picked for [serviceKey].
  List<LineTraveller> resolve(
    List<LineTraveller> line,
    String serviceKey, {
    String invoice = '',
    String booking = '',
  }) {
    final out = <LineTraveller>[];
    final seen = <String>{};
    for (final t in line) {
      final k = keyOf(t);
      if (!seen.add(k)) continue;
      if (t.ref.isNotEmpty) {
        out.add(t);
        continue;
      }
      final p = _people[k];
      if (p == null) continue;
      final ref = pickRefFor(p, serviceKey, invoice: invoice, booking: booking);
      out.add(LineTraveller(key: p.key, ref: ref, name: p.name));
    }
    return out;
  }

  /// The register changed (a traveller typed, a list imported): the
  /// first page shown at once is dropped.
  void forget() => firstPage = null;
}

/// After [added] joined the invoice's own travellers: every line in
/// [follow] (the lines that bill the whole invoice: Add line, the empty
/// first line, lines put back to "All") bills them too. A line fixed to
/// some people, a saved line and a line made for one traveller are not
/// in [follow] and are left as they are.
void spreadTravellers<K>(
  InvoiceTravellerSet set,
  Map<K, List<LineTraveller>> lines,
  Iterable<K> follow,
  List<InvoicePerson> added,
) {
  if (added.isEmpty) return;
  for (final c in follow) {
    final had = lines[c] ?? const <LineTraveller>[];
    final keys = {for (final t in had) set.keyOf(t)};
    lines[c] = [
      ...had,
      for (final p in added)
        if (!keys.contains(p.key) && !set.isLineOnly(p.key)) p.line(),
    ];
  }
}

/// Whether [key] is on a line of [serviceKey] already. [lines] are the
/// invoice's lines: their travellers and their service.
bool travellerOnLines(
  InvoiceTravellerSet set,
  Iterable<(List<LineTraveller>, String)> lines,
  String key,
  String serviceKey,
) => lines.any(
  (l) => l.$2 == serviceKey && l.$1.any((t) => set.keyOf(t) == key),
);

/// The register opened for the invoice; the people ticked join [set]
/// ([lineOnly]: for one line). The page last seen paints at once and
/// the live one is asked for behind it, so a hold made a moment ago by
/// another desk shows. [mayAllowTwice]: Accounts, who may let one
/// person stand on two invoices for one service (owner decision D1).
/// Answers the people newly chosen (empty when none, null when closed).
Future<List<InvoicePerson>?> chooseInvoiceTravellers(
  BuildContext context,
  InvoiceTravellerSet set, {
  String serviceKey = '',
  String invoice = '',
  String booking = '',
  String account = '',
  String pickFor = 'this invoice',
  bool lineOnly = false,
  bool mayAllowTwice = false,
}) async {
  final loader =
      ProviderScope.containerOf(context).read(travellerRegisterLoaderProvider);
  final picked = await showTravellerPicker(
    context,
    pickFor: pickFor,
    serviceKey: serviceKey,
    invoice: invoice,
    booking: booking,
    account: account,
    already: lineOnly ? const {} : set.defaultKeys,
    load: loader,
    initialPage: set.firstPage,
    onFirstPage: (p) => set.firstPage = p,
    onRegisterChanged: set.forget,
    mayAllowTwice: mayAllowTwice,
  );
  if (picked == null) return null;
  return set.add([
    for (final t in picked) InvoicePerson.fromRegister(t),
  ], lineOnly: lineOnly);
}

/// A saved-list traveller just imported for the invoice, as a person:
/// their record is the list entry itself.
InvoicePerson personFromList(ListedTraveller t) {
  final pp = t.passportNumber.trim().toUpperCase().replaceAll(
    RegExp('[^A-Z0-9]'),
    '',
  );
  return InvoicePerson(
    key: pp.isNotEmpty ? 'P:$pp' : 'L:${t.id}',
    name: t.name,
    passport: pp,
    records: [
      if (t.id.isNotEmpty)
        RegisterRecord(ref: 'list:${t.id}', source: 'list', state: 'Unposted'),
    ],
  );
}

/// "Add manually": one traveller typed, saved once in the register
/// (never only on a line), found there by the entry the import made and
/// added to [set]. Null when cancelled; throws [TravellerListFailure]
/// when the saved traveller cannot be found in the register.
Future<List<InvoicePerson>?> typeInvoiceTraveller(
  BuildContext context,
  InvoiceTravellerSet set, {
  String account = '',
}) async {
  final container = ProviderScope.containerOf(context);
  final typed = await typeNewTraveller(
    context,
    container.read(travellerListApiProvider),
    account: account,
  );
  if (typed == null) return null;
  set.forget();
  final pp = typed.passport;
  final page = await container.read(travellerRegisterLoaderProvider)(
    RegisterQuery(q: pp.isNotEmpty ? pp : typed.name, pick: true),
  );
  final rows = page.searched
      ? page.travellers
      : searchRegister(
          page.travellers,
          RegisterQuery(q: pp.isNotEmpty ? pp : typed.name),
        );
  final hit = typedTravellerIn(
    rows,
    name: typed.name,
    passport: pp,
    accountId: typed.accountId,
  );
  if (hit == null) {
    throw TravellerListFailure(
      '${typed.name} was saved, but could not be found in the register '
      'just now. Choose them with Choose travellers.',
    );
  }
  return set.add([InvoicePerson.fromRegister(hit)]);
}

/// The names an invoice keeps, once each: on the first line that bills
/// each traveller, so a reopened invoice and the agent's statement can
/// say who is on every line without the same name stored on every line
/// (one large group on a hundred lines would not fit in one invoice).
List<InvoiceItem> namesOncePerInvoice(List<InvoiceItem> items) {
  final named = <String>{};
  return [
    for (final i in items)
      i.travellers.isEmpty
          ? i
          : InvoiceItem(
              title: i.title,
              qty: i.qty,
              unitPkr: i.unitPkr,
              unitFx: i.unitFx,
              details: i.details,
              rowId: i.rowId,
              travellers: [
                for (final t in i.travellers)
                  named.add(t.who)
                      ? t
                      : LineTraveller(key: t.key, ref: t.ref),
              ],
            ),
  ];
}

/// About how many bytes [items] take in the invoice as stored. One
/// invoice holds at most 1 MiB (Firestore's limit for one document).
int invoiceLinesBytes(List<InvoiceItem> items) =>
    utf8.encode(jsonEncode([for (final i in items) i.toMap()])).length;

/// The most the lines of one invoice may take, leaving room for the rest
/// of the invoice.
const kInvoiceLinesMaxBytes = 900 * 1000;

/// The person a line typed before lines carried travellers names: by
/// passport in its words or its facts, else by the name it gives when
/// only one of [people] has that name and neither has a passport.
InvoicePerson? personNamedBy(
  String title,
  List<ItemDetail> details,
  Iterable<InvoicePerson> people,
) {
  final words = title.toLowerCase();
  final facts = {
    for (final d in details) d.label.toLowerCase(): d.value.trim().toLowerCase(),
  };
  final parts = [for (final x in words.split(' · ')) x.trim()];
  for (final p in people) {
    final pp = p.passport.toLowerCase();
    if (pp.isEmpty) continue;
    if (words.contains('passport $pp') || facts['passport'] == pp) return p;
  }
  final hasPassport = words.contains('passport ') || facts['passport'] != null;
  if (hasPassport) return null;
  final byName = [
    for (final p in people)
      if (p.passport.isEmpty &&
          (parts.contains(p.name.toLowerCase()) ||
              facts['traveller'] == p.name.toLowerCase()))
        p,
  ];
  return byName.length == 1 ? byName.single : null;
}

/// What a line's traveller button says.
String lineTravellersLabel(InvoiceTravellerSet set, List<LineTraveller> line) {
  final keys = {for (final t in line) set.keyOf(t)};
  if (keys.isEmpty) return 'No traveller';
  String nameOf(String k) {
    final p = set[k];
    if (p != null) return p.name;
    for (final t in line) {
      if (set.keyOf(t) == k) return t.name.isNotEmpty ? t.name : t.who;
    }
    return k;
  }

  final all = set.defaultKeys;
  if (all.length > 1 && keys.containsAll(all)) {
    final extra = [
      for (final k in keys)
        if (!all.contains(k)) nameOf(k),
    ];
    if (extra.isEmpty) return 'All ${all.length} travellers';
    return 'All ${all.length} travellers + '
        '${extra.length <= 2 ? extra.join(', ') : '${extra.length} more'}';
  }
  final unique = <String>[];
  for (final k in keys) {
    final n = nameOf(k);
    if (!unique.contains(n)) unique.add(n);
  }
  if (unique.length <= 2) return unique.join(', ');
  return '${unique.length} of ${set.length} travellers';
}

/// Under a line: who it bills. Opens a list of the invoice's travellers
/// to tick or untick one, keep only one ("Only"), put everyone back, or
/// add another traveller for this line only.
class LineTravellersChip extends StatelessWidget {
  const LineTravellersChip({
    super.key,
    required this.set,
    required this.value,
    required this.onChanged,
    required this.another,
  });

  final InvoiceTravellerSet set;
  final List<LineTraveller> value;
  final ValueChanged<List<LineTraveller>> onChanged;

  /// Opens the register for one more traveller, for this line only;
  /// answers who was added.
  final Future<List<InvoicePerson>?> Function() another;

  @override
  Widget build(BuildContext context) {
    final label = lineTravellersLabel(set, value);
    final on = {for (final t in value) set.keyOf(t)};
    return PopupMenuButton<String>(
      tooltip: 'Who this line bills',
      onSelected: (v) async {
        if (v == '*all') {
          onChanged([
            ...set.defaultTravellers(),
            for (final t in value)
              if (set.isLineOnly(set.keyOf(t))) t,
          ]);
        } else if (v == '*another') {
          final got = await another();
          if (got == null || got.isEmpty) return;
          onChanged([
            ...value,
            for (final p in got)
              if (!on.contains(p.key)) p.line(),
          ]);
        } else if (v.startsWith('*only:')) {
          final k = v.substring(6);
          final had = [
            for (final t in value)
              if (set.keyOf(t) == k) t,
          ];
          final p = set[k];
          onChanged(had.isNotEmpty ? [had.first] : [if (p != null) p.line()]);
        } else if (on.contains(v)) {
          onChanged([
            for (final t in value)
              if (set.keyOf(t) != v) t,
          ]);
        } else {
          final p = set[v];
          if (p != null) onChanged([...value, p.line()]);
        }
      },
      itemBuilder: (menu) => [
        for (final p in set.people)
          // Ticks or unticks the person; "Only" narrows the line to them
          // in one tap.
          PopupMenuItem<String>(
            key: ValueKey('line-traveller-${p.key}'),
            value: p.key,
            child: Row(
              children: [
                Icon(
                  on.contains(p.key)
                      ? Icons.check_box_outlined
                      : Icons.check_box_outline_blank,
                  size: 18,
                  color: on.contains(p.key) ? cc.info : cc.textTertiary,
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(
                    p.passport.isEmpty ? p.name : '${p.name} · ${p.passport}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (set.length > 1)
                  TextButton(
                    key: ValueKey('line-traveller-only-${p.key}'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () =>
                        Navigator.of(menu).pop('*only:${p.key}'),
                    child: const Text('Only'),
                  ),
              ],
            ),
          ),
        if (set.defaultKeys.length > 1)
          PopupMenuItem<String>(
            key: const ValueKey('line-travellers-all'),
            value: '*all',
            child: Text('All ${set.defaultKeys.length} travellers'),
          ),
        const PopupMenuDivider(),
        const PopupMenuItem<String>(
          key: ValueKey('line-traveller-another'),
          value: '*another',
          child: Text('Another traveller…'),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.people_alt_outlined,
              size: 14,
              color: value.isEmpty ? cc.textTertiary : cc.info,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySmall(
                  color: value.isEmpty ? cc.textTertiary : cc.info,
                ).copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            Icon(
              Icons.arrow_drop_down,
              size: 16,
              color: value.isEmpty ? cc.textTertiary : cc.info,
            ),
          ],
        ),
      ),
    );
  }
}

/// Under the TRAVELLERS heading: who is chosen for this invoice, and who
/// was added for one line only.
class InvoiceTravellersSummary extends StatelessWidget {
  const InvoiceTravellersSummary({super.key, required this.set});
  final InvoiceTravellerSet set;

  @override
  Widget build(BuildContext context) => set.isEmpty
      ? Text(
          'Choose the travellers once: every line bills them, and a line '
          'can be changed to some of them or another traveller.',
          style: AppType.bodySmall(color: cc.textSecondary),
        )
      : Wrap(
          spacing: AppSpace.xs,
          runSpacing: AppSpace.xs,
          children: [
            for (final p in set.people)
              Chip(
                key: ValueKey('invoice-traveller-${p.key}'),
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.person_outline, size: 14),
                label: Text(
                  '${p.passport.isEmpty ? p.name : '${p.name} · ${p.passport}'}'
                  '${set.isLineOnly(p.key) ? ' (one line)' : ''}',
                  style: AppType.bodySmall(
                    color: set.isLineOnly(p.key)
                        ? cc.textSecondary
                        : cc.textPrimary,
                  ),
                ),
              ),
          ],
        );
}

/// Accounts asked whether to let a traveller stand on a second invoice
/// for the same service (owner decision D1). [said] is the server's own
/// words: who holds them, where and for whom. Answers the reason (at
/// least 4 letters), kept on the link; null when not allowed.
Future<String?> askAllowTwice(BuildContext context, String said) {
  final reason = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setD) {
        final ok = reason.text.trim().length >= 4;
        return AlertDialog(
          key: const ValueKey('allow-twice'),
          title: const Text('Allow on a second invoice?'),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(said, style: AppType.body(color: cc.textPrimary)),
                const SizedBox(height: AppSpace.sm),
                Text(
                  'As Accounts you may allow it. Write why: the reason is '
                  'kept on the traveller\'s link to this invoice.',
                  style: AppType.bodySmall(color: cc.textSecondary),
                ),
                const SizedBox(height: AppSpace.sm),
                TextField(
                  key: const ValueKey('allow-twice-reason'),
                  controller: reason,
                  autofocus: true,
                  maxLength: 300,
                  onChanged: (_) => setD(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Reason',
                    hintText: 'Second Umrah visa, agent confirmed',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Not now'),
            ),
            FilledButton(
              key: const ValueKey('allow-twice-save'),
              onPressed: ok ? () => Navigator.pop(d, reason.text.trim()) : null,
              child: const Text('Allow and save'),
            ),
          ],
        );
      },
    ),
  );
}
