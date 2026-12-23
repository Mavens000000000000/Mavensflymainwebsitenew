/// The inputs for one service's own fields — built once, used twice.
///
/// ── ONE BUILDER, TWO SCREENS ───────────────────────────────────────────
///
/// The quick "Add booking" form and the component editor ask for exactly
/// the same thing: whatever [BookingSpec.fields] says this service needs.
/// Two hand-written copies of that loop is the recurring defect in this
/// codebase wearing a form's clothes — the day somebody adds a field to
/// the hotel spec, one of the two screens would quietly not have it.
///
/// So the controllers, the widgets and the "what is still missing" answer
/// all live here, and both screens hold one of these.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/invoice_service_lines.dart' show roomsNeeded;
import '../../data/models/booking_spec.dart';
import 'traveller_register.dart';

/// Holds a text controller per field and the chosen value per dropdown.
///
/// Not a widget: the two screens lay their fields out differently (a
/// dialog column, a two-up grid) and only the INPUTS need to be shared.
class BookingFieldInputs {
  BookingFieldInputs(this.spec, {Map<String, dynamic> initial = const {}}) {
    _load(initial);
  }

  BookingSpec spec;
  final _text = <String, TextEditingController>{};
  final _choices = <String, String>{};

  /// Fills the inputs from a map, for "duplicate this record". Values
  /// the current spec does not have a field for are ignored — a hotel's
  /// meal plan means nothing on an air ticket.
  void load(Map<String, dynamic> initial) => _load(initial);

  void _load(Map<String, dynamic> initial) {
    for (final f in spec.fields) {
      final v = '${initial[f.key] ?? ''}';
      if (f.kind == BookingFieldKind.choice) {
        // Only a value the spec still offers. A choice removed from the
        // spec would otherwise sit in the dropdown as an option of one,
        // and Flutter asserts on a value that is not in its items.
        if (f.choices.contains(v)) _choices[f.key] = v;
      } else if (_text.containsKey(f.key)) {
        // Re-loading into inputs that already exist — "duplicate the
        // last record" — sets the text rather than leaking a second
        // controller for the same field.
        _text[f.key]!.text = v;
      } else {
        _text[f.key] = TextEditingController(text: v);
      }
    }
  }

  /// The service changed. Keeps whatever the two specs have in common —
  /// somebody who typed a supplier reference and then realised they
  /// picked "Hotel" instead of "Umrah package" should not lose it.
  void switchTo(BookingSpec next) {
    final carried = values();
    dispose();
    _text.clear();
    _choices.clear();
    spec = next;
    _load(carried);
  }

  Map<String, dynamic> values() => {
        for (final e in _text.entries)
          if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
        for (final e in _choices.entries)
          if (e.value.isNotEmpty) e.key: e.value,
      };

  /// The labels of the required fields still empty. Empty list = ready.
  List<String> missing() {
    final v = values();
    return [
      for (final f in spec.fields)
        if (f.required && '${v[f.key] ?? ''}'.trim().isEmpty) f.label,
    ];
  }

  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
  }

  /// One input per field, in spec order. [onChanged] is the caller's
  /// `setState` — a dropdown cannot repaint itself.
  List<Widget> widgets(VoidCallback onChanged, {bool dense = true}) => [
        for (final f in spec.fields) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.xxs),
            child: field(f, onChanged, dense: dense),
          ),
          if (f.key == 'rooms') ..._roomsHelper(onChanged),
          if (f.key == 'travellers')
            RegisterNamesButton(
                names: _text[f.key]!,
                pickFor: spec.label,
                onPicked: (picked) {
                  _fillFrom(picked.first);
                  onChanged();
                }),
        ],
      ];

  /// Under a hotel's Rooms box: how many rooms the adults, children
  /// and infants need in the room type typed (owner, 22 Dec: a group
  /// of 60 in quads needs 15). A suggestion with one button; it never
  /// writes the box by itself, and says nothing once Rooms is enough.
  List<Widget> _roomsHelper(VoidCallback onChanged) {
    int n(String k) => int.tryParse(_text[k]?.text.trim() ?? '') ?? 0;
    final persons = n('adults') + n('children') + n('infants');
    final type = (_text['roomType']?.text.trim() ?? '')
        .replaceAll(RegExp(r'\s+rooms?$', caseSensitive: false), '');
    final needed = roomsNeeded(persons, type);
    final rooms = _text['rooms'];
    if (needed == null || rooms == null || n('rooms') >= needed) {
      return const [];
    }
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.xs),
        child: Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
                '$persons guest${persons == 1 ? '' : 's'} in '
                '${needed == 1 ? 'a $type room' : '$type rooms'} '
                '${persons == 1 ? 'needs' : 'need'} $needed '
                'room${needed == 1 ? '' : 's'}',
                key: const ValueKey('booking-rooms-needed'),
                style: AppType.bodySmall(color: cc.textSecondary)),
            OutlinedButton(
              key: const ValueKey('booking-rooms-use'),
              onPressed: () {
                rooms.text = '$needed';
                onChanged();
              },
              child: Text('Use $needed'),
            ),
          ],
        ),
      ),
    ];
  }

  /// A file about one passport (a visa) takes the picked traveller's
  /// passport details where nothing has been typed yet.
  void _fillFrom(dynamic t) {
    void put(String key, String v) {
      final c = _text[key];
      if (c != null && c.text.trim().isEmpty && v.isNotEmpty) c.text = v;
    }

    put('passportNumber', '${t.passportNumber}');
    put('passportExpiry', '${t.passportExpiry}');
    put('nationality', '${t.nationality}');
  }

  Widget field(BookingField f, VoidCallback onChanged,
      {bool dense = true}) {
    final label = f.required ? '${f.label} *' : f.label;
    if (f.kind == BookingFieldKind.choice) {
      return DropdownButtonFormField<String>(
        initialValue: _choices[f.key],
        // A long choice ("Business / Premium economy") overflowed the
        // 360px Add booking popup by a pixel; expanded, it ellipsises.
        isExpanded: true,
        decoration: InputDecoration(
            labelText: label,
            helperText: f.hint.isEmpty ? null : f.hint,
            helperMaxLines: 3,
            isDense: dense),
        items: [
          for (final c in f.choices)
            DropdownMenuItem(value: c, child: Text(c)),
        ],
        onChanged: (v) {
          _choices[f.key] = v ?? '';
          onChanged();
        },
      );
    }
    return TextField(
      controller: _text[f.key],
      // The rooms helper reads the counts and the room type as they
      // are typed, so those boxes repaint the form.
      onChanged: f.kind == BookingFieldKind.integer || f.key == 'roomType'
          ? (_) => onChanged()
          : null,
      maxLines: f.kind == BookingFieldKind.longText ? 3 : 1,
      keyboardType: f.kind == BookingFieldKind.integer
          ? TextInputType.number
          : f.kind == BookingFieldKind.phone
              ? TextInputType.phone
              : TextInputType.text,
      // A count is digits only: "2+1" typed into Adults was saved as
      // text and the voucher could only leave the figure off.
      inputFormatters: f.kind == BookingFieldKind.integer
          ? [FilteringTextInputFormatter.digitsOnly]
          : null,
      decoration: InputDecoration(
        labelText: label,
        helperText: f.hint.isEmpty ? null : f.hint,
        helperMaxLines: 3,
        isDense: dense,
      ),
    );
  }
}

/// How many nights [start] to [end] is, or null when either is missing.
///
/// Derived, never typed. A hotel booking carrying a nights figure that
/// disagrees with its own dates is a booking somebody will argue about
/// at a front desk in Makkah, and the dates are the half the hotel can
/// see.
int? nightsBetween(DateTime? start, DateTime? end) {
  if (start == null || end == null) return null;
  final a = DateTime(start.toLocal().year, start.toLocal().month,
      start.toLocal().day);
  final b = DateTime(end.toLocal().year, end.toLocal().month,
      end.toLocal().day);
  final n = b.difference(a).inDays;
  return n < 0 ? null : n;
}

// ── THE CLOCK THE DESK PICKED, KEPT AS TEXT ───────────────────────────
//
// A service's start and end are stored as instants. The voucher is drawn
// on the server, which cannot know what zone the desk was in, so it
// reads an instant back as a Pakistan clock. From a desk in Lahore that
// is the hour that was picked. From a phone on Saudi time a 14:30
// pick-up printed as 16:30, and a date picked with no time printed an
// hour nobody chose.
//
// So for the services whose voucher prints an hour off these two rows,
// the date and the hour are ALSO saved the way they read on the form,
// as plain text, under the keys the voucher already prefers to the
// instant (functions/booking-voucher.js, DATE_MAP and TIME_MAP). Text
// has no zone to convert.

typedef _ClockKeys = ({
  String date,
  String time,
  String? endDate,
  String endTime,
});

const _clockKeys = <String, _ClockKeys>{
  // A transfer's voucher has one date row, so a drop-off on another day
  // carries its day inside the drop-off text.
  'transport': (
    date: 'serviceDate',
    time: 'pickupTime',
    endDate: null,
    endTime: 'dropoffTime',
  ),
  'groupTicket': (
    date: 'departDate',
    time: 'departTime',
    endDate: 'returnDepartDate',
    endTime: 'returnDepartTime',
  ),
};

String _two(int n) => n.toString().padLeft(2, '0');
String _day(DateTime l) =>
    '${l.year.toString().padLeft(4, '0')}-${_two(l.month)}-${_two(l.day)}';
String _clock(DateTime l) => '${_two(l.hour)}:${_two(l.minute)}';

/// Midnight is what both pickers hand back when only a date was chosen
/// (the time step dismissed), so it stands for "no hour", the same way
/// the voucher reads it.
bool _hasClock(DateTime l) => l.hour != 0 || l.minute != 0;

/// The date and hour the form shows for [start] and [end], as the text
/// the voucher prints. Empty for a service that keeps no such text (a
/// hotel's dates are days, and its voucher never prints an hour).
///
/// An hour is only written when one was picked. A cleared date writes
/// nothing, so [withPickedClock] leaves no stale hour behind.
Map<String, String> pickedClockFields(
    String kind, DateTime? start, DateTime? end) {
  final k = _clockKeys[kind];
  if (k == null) return const {};
  final s = start?.toLocal();
  final e = end?.toLocal();
  final endDate = k.endDate;
  return {
    if (s != null) k.date: _day(s),
    if (s != null && _hasClock(s)) k.time: _clock(s),
    if (e != null && endDate != null) endDate: _day(e),
    if (e != null && _hasClock(e))
      k.endTime: endDate != null || s == null || _day(s) == _day(e)
          ? _clock(e)
          // "02:15" alone would read as the same night.
          : '${_day(e)} ${_clock(e)}',
  };
}

/// [fields] with the picked clock of [start] and [end] written in, and
/// whatever clock text was there before taken out first. Any other
/// service's fields come back untouched.
Map<String, dynamic> withPickedClock(String kind,
    Map<String, dynamic> fields, DateTime? start, DateTime? end) {
  final k = _clockKeys[kind];
  if (k == null) return fields;
  final mine = {k.date, k.time, k.endDate, k.endTime};
  return {
    for (final e in fields.entries)
      if (!mine.contains(e.key)) e.key: e.value,
    ...pickedClockFields(kind, start, end),
  };
}

/// The start and end to SHOW for a stored service.
///
/// Where the picked clock was kept as text, that text read on this
/// device's clock: a pick-up saved as 14:30 from Jeddah shows 14:30 in
/// Lahore too, which is what the voucher prints, not 16:30. Everything
/// else (another service, or one saved before the text was kept) shows
/// its stored instants as before.
({DateTime? start, DateTime? end}) pickedClockShown(String kind,
    Map<String, dynamic> fields, DateTime? startAt, DateTime? endAt) {
  final stored = (start: startAt, end: endAt);
  final k = _clockKeys[kind];
  if (k == null || startAt == null) return stored;
  final d = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$')
      .firstMatch('${fields[k.date] ?? ''}'.trim());
  if (d == null) return stored;
  final t = RegExp(r'^(\d{2}):(\d{2})$')
      .firstMatch('${fields[k.time] ?? ''}'.trim());
  final shown = DateTime(
    int.parse(d[1]!),
    int.parse(d[2]!),
    int.parse(d[3]!),
    t == null ? 0 : int.parse(t[1]!),
    t == null ? 0 : int.parse(t[2]!),
  );
  // How far this device's clock sits from the desk that saved the
  // service: nothing in the same zone, two hours between Jeddah and
  // Lahore. The end is moved by the same amount, so it reads as it was
  // picked too.
  final shift = shown.difference(startAt);
  // The text and the instant are one moment read on two clocks, so they
  // are never more than a day apart. If they are, something else wrote
  // one of them: believe the instant.
  if (shift == Duration.zero || shift.abs() > const Duration(hours: 26)) {
    return stored;
  }
  return (start: shown.toUtc(), end: endAt?.add(shift));
}

/// The clock text among [fields], and nothing else.
Map<String, dynamic> _clockText(String kind, Map<String, dynamic> fields) {
  final k = _clockKeys[kind];
  if (k == null) return const {};
  final mine = {k.date, k.time, k.endDate, k.endTime};
  return {
    for (final e in fields.entries)
      if (mine.contains(e.key)) e.key: e.value,
  };
}

/// What is stored on a service without a box on the service form: the
/// words of the invoice line it came from, its travellers. Saving the
/// form keeps them. The clock text, the counts behind a price and its
/// currency are not among them: the form writes those itself, and one
/// it leaves out was cleared there.
Map<String, dynamic> fieldsWithoutBox(
    String kind, Map<String, dynamic> stored) {
  final own = {
    for (final f in bookingSpecFor(kind).fields) f.key,
    ..._clockText(kind, stored).keys,
    'sellCurrency', 'sellFx', 'sellRate', //
    'costCurrency', 'costFx', 'costRate',
  };
  return {
    for (final e in stored.entries)
      if (!own.contains(e.key) &&
          !e.key.startsWith('sellBasis_') &&
          !e.key.startsWith('costBasis_'))
        e.key: e.value,
  };
}

/// What the service editor stores for its two date rows when it saves.
///
/// [stored] is the service as it was read (null for a new one),
/// [opened] what the two rows opened on ([pickedClockShown] of it),
/// [start] and [end] what they show now, and [typed] the fields the
/// desk filled in.
///
/// Dates left exactly as they opened keep everything already stored:
/// both instants, and the clock text if there was any. So a transfer
/// saved in Jeddah and corrected in Lahore (a driver's number, say)
/// does not move by the two hours between the desks. And one saved
/// before the text was kept is not handed text read off this device's
/// clock: opened on Saudi time, a 14:30 Lahore pick-up reads 12:30, and
/// writing that down would turn a right voucher wrong with no date
/// changed. It goes on printing the hour it printed yesterday.
///
/// Once either date is changed, both are stored as this desk sees them,
/// instants and text alike.
({DateTime? startAt, DateTime? endAt, Map<String, dynamic> fields})
    serviceDatesToStore({
  required String kind,
  required Map<String, dynamic> typed,
  required ({DateTime? start, DateTime? end}) opened,
  required DateTime? start,
  required DateTime? end,
  ({DateTime? startAt, DateTime? endAt, Map<String, dynamic> fields})?
      stored,
}) {
  bool same(DateTime? a, DateTime? b) =>
      a == null || b == null ? a == b : a.isAtSameMomentAs(b);
  final untouched =
      stored != null && same(start, opened.start) && same(end, opened.end);
  if (!untouched) {
    return (
      startAt: start,
      endAt: end,
      fields: withPickedClock(kind, typed, start, end),
    );
  }
  return (
    startAt: stored.startAt,
    endAt: stored.endAt,
    // The stored text, letter for letter. [typed] is rebuilt from the
    // spec's inputs on every save and never carries it.
    fields: {
      ...withPickedClock(kind, typed, null, null),
      ..._clockText(kind, stored.fields),
    },
  );
}

/// A one-line date/time control, shared by both forms.
class BookingDateField extends StatelessWidget {
  const BookingDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onSet,
    this.withTime = true,
  });

  final String label;
  final DateTime? value;
  final void Function(DateTime?) onSet;

  /// A visa submission is a day; a departure is a moment. Asking for
  /// 00:00 on something that has a real clock time is how a ticketing
  /// deadline ends up half a day out.
  final bool withTime;

  @override
  Widget build(BuildContext context) {
    final l = value?.toLocal();
    final shown = l == null
        ? 'Not set'
        : '${l.day.toString().padLeft(2, '0')}/'
            '${l.month.toString().padLeft(2, '0')}/${l.year}'
            '${withTime ? ' ${l.hour.toString().padLeft(2, '0')}:'
                '${l.minute.toString().padLeft(2, '0')}' : ''}';
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(label,
          style: AppType.bodySmall(color: cc.textTertiary)
              .copyWith(fontSize: 12)),
      subtitle: Text(shown,
          style: AppType.body().copyWith(
              fontSize: 13,
              fontFeatures: const [FontFeature.tabularFigures()])),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (value != null)
          IconButton(
              tooltip: 'Clear date',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close, size: 15),
              onPressed: () => onSet(null)),
        IconButton(
          tooltip: 'Pick date',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.calendar_today_outlined, size: 15),
          onPressed: () => _pick(context),
        ),
      ]),
    );
  }

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 730)),
      initialDate: value?.toLocal() ?? now,
    );
    if (d == null || !context.mounted) return;
    if (!withTime) {
      onSet(DateTime(d.year, d.month, d.day).toUtc());
      return;
    }
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(value?.toLocal() ?? now),
    );
    if (!context.mounted) return;
    onSet(DateTime(d.year, d.month, d.day, t?.hour ?? 0, t?.minute ?? 0)
        .toUtc());
  }
}
