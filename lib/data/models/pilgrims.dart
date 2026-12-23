/// The pilgrims (travellers) of a booking, one row each: passport, visa,
/// ticket and room, so a group can be checked before it travels.
///
/// Stored as the booking's own top-level `pilgrims` list. Never part of
/// `ConfirmedBooking.toMap`: only the pilgrim writer sets it, so saving
/// a booking that was opened earlier cannot write an old list back.
library;

enum PilgrimVisa {
  notApplied('notApplied', 'Not applied'),
  docsReceived('docsReceived', 'Docs received'),
  applied('applied', 'Applied'),
  issued('issued', 'Issued'),
  rejected('rejected', 'Rejected');

  const PilgrimVisa(this.id, this.label);
  final String id;
  final String label;

  static PilgrimVisa byId(Object? id) =>
      values.firstWhere((v) => v.id == id, orElse: () => notApplied);
}

enum PilgrimTicket {
  notIssued('notIssued', 'Not issued'),
  issued('issued', 'Issued');

  const PilgrimTicket(this.id, this.label);
  final String id;
  final String label;

  static PilgrimTicket byId(Object? id) =>
      values.firstWhere((v) => v.id == id, orElse: () => notIssued);
}

const kPilgrimGenders = ['Male', 'Female'];
const kPilgrimAgeGroups = ['Adult', 'Child', 'Infant'];
const kPilgrimBeds = ['Yes', 'No'];

String _oneOf(Object? v, List<String> allowed) =>
    allowed.contains('$v') ? '$v' : '';

class Pilgrim {
  const Pilgrim({
    required this.name,
    this.passportNumber = '',
    this.passportExpiry = '',
    this.visa = PilgrimVisa.notApplied,
    this.ticket = PilgrimTicket.notIssued,
    this.room = '',
    this.gender = '',
    this.ageGroup = '',
    this.bed = '',
    this.ref = '',
    this.key = '',
  });

  factory Pilgrim.fromMap(Map<String, dynamic> m) => Pilgrim(
        name: '${m['name'] ?? ''}'.trim(),
        passportNumber: '${m['passportNumber'] ?? ''}'.trim(),
        passportExpiry: '${m['passportExpiry'] ?? ''}'.trim(),
        visa: PilgrimVisa.byId(m['visa']),
        ticket: PilgrimTicket.byId(m['ticket']),
        room: '${m['room'] ?? ''}'.trim(),
        gender: _oneOf(m['gender'], kPilgrimGenders),
        ageGroup: _oneOf(m['ageGroup'], kPilgrimAgeGroups),
        bed: _oneOf(m['bed'], kPilgrimBeds),
        ref: '${m['ref'] ?? ''}'.trim(),
        key: '${m['key'] ?? ''}'.trim(),
      );

  final String name;
  final String passportNumber;

  /// `yyyy-MM-dd`, or empty when not typed yet.
  final String passportExpiry;
  final PilgrimVisa visa;
  final PilgrimTicket ticket;

  /// The room this pilgrim shares, as the desk names it ("1", "A").
  final String room;

  /// `Male` / `Female`, `Adult` / `Child` / `Infant`, and whether a
  /// bed is taken (`Yes` / `No`). Empty when not said.
  final String gender;
  final String ageGroup;
  final String bed;

  /// The Traveller Register record this pilgrim came from (`list:…` or
  /// `row:…`), and the register's key for the person (`P:<passport>`,
  /// `L:…`, `R:…`). Empty for a name typed on the booking. An invoice
  /// raised for the booking links the same record; nothing is copied.
  final String ref;
  final String key;

  /// This pilgrim, now known as the register's [ref] and [key].
  Pilgrim withRecord({required String ref, String key = ''}) => Pilgrim(
        name: name,
        passportNumber: passportNumber,
        passportExpiry: passportExpiry,
        visa: visa,
        ticket: ticket,
        room: room,
        gender: gender,
        ageGroup: ageGroup,
        bed: bed,
        ref: ref,
        key: key,
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        if (passportNumber.isNotEmpty) 'passportNumber': passportNumber,
        if (passportExpiry.isNotEmpty) 'passportExpiry': passportExpiry,
        'visa': visa.id,
        'ticket': ticket.id,
        if (room.isNotEmpty) 'room': room,
        if (gender.isNotEmpty) 'gender': gender,
        if (ageGroup.isNotEmpty) 'ageGroup': ageGroup,
        if (bed.isNotEmpty) 'bed': bed,
        if (ref.isNotEmpty) 'ref': ref,
        if (key.isNotEmpty) 'key': key,
      };

  DateTime? get expiryDate => parsePilgrimDate(passportExpiry);
}

/// Reads the stored list. Anything that is not a list of maps with a
/// name is dropped rather than thrown on: this runs inside the shared
/// booking stream.
List<Pilgrim> pilgrimsFromRaw(Object? raw) => [
      if (raw is List)
        for (final m in raw)
          if (m is Map && '${m['name'] ?? ''}'.trim().isNotEmpty)
            Pilgrim.fromMap(Map<String, dynamic>.from(m)),
    ];

/// A strict `yyyy-MM-dd` calendar date, or null.
DateTime? parsePilgrimDate(String raw) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(raw.trim());
  if (m == null) return null;
  final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
  final date = DateTime.utc(y, mo, d);
  return date.year == y && date.month == mo && date.day == d ? date : null;
}

/// What is wrong with a passport for this trip, or null.
///
/// Saudi Arabia asks for six months of validity from the day of travel.
/// Without a travel date the check is against [today].
String? passportWarning(Pilgrim p, {DateTime? travelStart, required DateTime today}) {
  final expiry = p.expiryDate;
  if (expiry == null) return null;
  final from = travelStart ?? today;
  final day = DateTime.utc(from.year, from.month, from.day);
  if (expiry.isBefore(day)) {
    return travelStart == null
        ? 'Passport has expired'
        : 'Passport expires before travel';
  }
  final sixMonths = DateTime.utc(day.year, day.month + 6, day.day);
  if (expiry.isBefore(sixMonths)) {
    return travelStart == null
        ? 'Passport expires within 6 months'
        : 'Passport expires within 6 months of travel';
  }
  return null;
}

/// The counts the panel and the departures view show.
class PilgrimSummary {
  PilgrimSummary(List<Pilgrim> list, {DateTime? travelStart, required DateTime today})
      : total = list.length,
        visasIssued = list.where((p) => p.visa == PilgrimVisa.issued).length,
        visasRejected =
            list.where((p) => p.visa == PilgrimVisa.rejected).length,
        ticketsIssued =
            list.where((p) => p.ticket == PilgrimTicket.issued).length,
        noPassport = list.where((p) => p.passportNumber.isEmpty).length,
        passportProblems = list
            .where((p) =>
                passportWarning(p, travelStart: travelStart, today: today) !=
                null)
            .length,
        noRoom = list.where((p) => p.room.isEmpty).length;

  final num total;
  final int visasIssued;
  final int visasRejected;
  final int ticketsIssued;
  final int noPassport;
  final int passportProblems;
  final int noRoom;

  bool get ready =>
      total > 0 &&
      visasIssued == total &&
      ticketsIssued == total &&
      noPassport == 0 &&
      passportProblems == 0;
}

/// Rooming list rows: Room, Guests, Name, Passport number. Pilgrims
/// sharing a room are together; those without a room come last.
List<List<String>> roomingListRows(List<Pilgrim> list) {
  final rooms = <String, List<Pilgrim>>{};
  for (final p in list) {
    rooms.putIfAbsent(p.room, () => []).add(p);
  }
  final keys = rooms.keys.toList()
    ..sort((a, b) {
      if (a.isEmpty != b.isEmpty) return a.isEmpty ? 1 : -1;
      final na = int.tryParse(a), nb = int.tryParse(b);
      if (na != null && nb != null) return na.compareTo(nb);
      return a.toLowerCase().compareTo(b.toLowerCase());
    });
  return [
    for (final k in keys)
      for (final p in rooms[k]!)
        [
          k.isEmpty ? 'Not assigned' : k,
          '${rooms[k]!.length}',
          p.name,
          p.passportNumber,
        ],
  ];
}

/// Manifest rows: No., Name, Passport number, Passport expiry, Visa,
/// Ticket, Room.
List<List<String>> manifestRows(List<Pilgrim> list) => [
      for (var i = 0; i < list.length; i++)
        [
          '${i + 1}',
          list[i].name,
          list[i].passportNumber,
          list[i].passportExpiry,
          list[i].visa.label,
          list[i].ticket.label,
          list[i].room,
        ],
    ];

const kRoomingListHeaders = ['Room', 'Guests in room', 'Name', 'Passport number'];
const kManifestHeaders = [
  'No.', 'Name', 'Passport number', 'Passport expiry', 'Visa', 'Ticket', 'Room', //
];

/// Names typed on the package lines ("one per line"), for starting the
/// list without typing them twice.
List<String> namesFromTravellersText(Iterable<Object?> texts) {
  final seen = <String>{};
  return [
    for (final t in texts)
      for (final line in '${t ?? ''}'.split('\n'))
        if (line.trim().isNotEmpty && seen.add(line.trim().toLowerCase()))
          line.trim(),
  ];
}

/// Where [n] already is on [list]: the same register record, else the
/// same passport number, else (only when neither of the two has a record
/// or a passport) the same name. -1 when nowhere. Two people of one name
/// are never taken for one person when either has a passport or record.
int samePilgrimAt(List<Pilgrim> list, Pilgrim n) {
  String pp(String x) => x.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
  String nm(String x) => x.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  if (n.ref.isNotEmpty) {
    final at = list.indexWhere((p) => p.ref == n.ref);
    if (at >= 0) return at;
  }
  final passport = pp(n.passportNumber);
  if (passport.isNotEmpty) {
    return list.indexWhere((p) => pp(p.passportNumber) == passport);
  }
  if (n.ref.isNotEmpty) return -1;
  return list.indexWhere((p) =>
      p.ref.isEmpty &&
      pp(p.passportNumber).isEmpty &&
      nm(p.name) == nm(n.name));
}

/// [stored] plus those of [incoming] not already on it ([samePilgrimAt]).
/// What was typed on the booking stays as it was; one stored without a
/// register record takes the record of the same person coming in.
List<Pilgrim> mergePilgrims(List<Pilgrim> stored, List<Pilgrim> incoming) {
  final out = [...stored];
  for (final n in incoming) {
    if (n.name.isEmpty) continue;
    final at = samePilgrimAt(out, n);
    if (at < 0) {
      out.add(n);
    } else if (out[at].ref.isEmpty && n.ref.isNotEmpty) {
      out[at] = out[at].withRecord(ref: n.ref, key: n.key);
    }
  }
  return out;
}

/// A service's "one name per line" text with [names] added once each.
String mergeTravellerNames(Object? existing, Iterable<String> names) =>
    namesFromTravellersText([existing, ...names]).join('\n');
