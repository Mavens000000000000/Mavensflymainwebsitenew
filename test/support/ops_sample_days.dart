// The sample transport and hotel days and the sample staff the board
// tests share (design 6.3). Everything is invented: names, numbers and
// phones (phones are zeros, as tool/shots/portal_shot_test.dart does).
//
// Booking numbers have the real format MF-BKG-YYMMDD-NNNNNd with the
// widest digits, never the pictures' MF-BKG-SAMPLE-014, and lead
// passengers and hotels include long names, so "nothing is cut" tests
// measure real widths.
//
// The owner login's address is taken from kSuperAdminEmails at run time
// and is never written here or printed.
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/ops/ops_model.dart';
import 'package:mavensfly/features/admin/ops/ops_time.dart';

// ── Staff ───────────────────────────────────────────────────────────────

const _canEdit = {'bookings.view': true, 'bookings.update': true};
const _viewOnly = {'bookings.view': true};

/// Sales, `bookings.view` + `bookings.update`.
const opsEditor = StaffMember(
  email: 'ops.editor@example.test',
  name: 'Sana Khalid',
  department: Department.sales,
  perms: _canEdit,
  permsConfigured: true,
);

/// Sales, `bookings.view` only.
const opsViewer = StaffMember(
  email: 'ops.viewer@example.test',
  name: 'Omar Farooq',
  department: Department.sales,
  perms: _viewOnly,
  permsConfigured: true,
);

/// An owner login: the Super Admin department and the first owner
/// address (never printed).
final opsOwner = StaffMember(
  email: kSuperAdminEmails.first,
  name: 'Super Admin',
  department: Department.superAdmin,
);

/// A record that says "Super Admin" with an address that is not an
/// owner's: sees everything, but is no owner (C7).
const superDeptNotOwner = StaffMember(
  email: 'super.dept@example.test',
  name: 'Ali Raza',
  department: Department.superAdmin,
);

/// A System Admin: sees everything, no Manage drivers.
const opsSystemAdmin = StaffMember(
  email: 'system.admin@example.test',
  name: 'Hassan Javed',
  department: Department.sales,
  role: 'systemAdmin',
);

/// Accounts with `bookings.view`: sees everything, view only.
const opsAccounts = StaffMember(
  email: 'accounts.desk@example.test',
  name: 'Nida Akram',
  department: Department.accounts,
  perms: _viewOnly,
  permsConfigured: true,
);

/// The Transport desk with its department defaults: `bookings.view`
/// only, so view only (R7).
const transportDesk = StaffMember(
  email: 'transport.desk@example.test',
  name: 'Waqas Ahmed',
  department: Department.transport,
);

/// The Hotels desk, `bookings.view` + `bookings.update`.
const hotelsDesk = StaffMember(
  email: 'hotels.desk@example.test',
  name: 'Mariam Iqbal',
  department: Department.hotels,
  perms: _canEdit,
  permsConfigured: true,
);

/// Every sample login.
List<StaffMember> sampleStaff() => [
      opsEditor,
      opsViewer,
      opsOwner,
      superDeptNotOwner,
      opsSystemAdmin,
      opsAccounts,
      transportDesk,
      hotelsDesk,
    ];

// ── Builders ────────────────────────────────────────────────────────────

const _sana = ('sana.khalid@example.test', 'Sana Khalid');
const _omar = ('omar.farooq@example.test', 'Omar Farooq');

String _iso(DateTime t) => t.toUtc().toIso8601String();

Map<String, dynamic> _entry(String action, String from, String to,
        DateTime at,
        {(String, String) who = _sana,
        Map<String, String> extra = const {}}) =>
    {
      'action': action,
      'from': from,
      'to': to,
      'at': _iso(at),
      'by': who.$1,
      'byName': who.$2,
      ...extra,
    };

/// `ops.<cid>` of one line: [history] last entry stamps it.
Map<String, dynamic> _ops(String day, List<Map<String, dynamic>> history,
    {String status = '',
    String reason = '',
    Map<String, dynamic> more = const {},
    List<Map<String, dynamic>> notes = const []}) {
  final last = history.isEmpty ? null : history.last;
  return {
    if (status.isNotEmpty) 'status': status,
    'day': day,
    if (last != null) ...{
      'statusAt': last['at'],
      'statusBy': last['by'],
      'statusByName': last['byName'],
    },
    if (reason.isNotEmpty) 'reason': reason,
    ...more,
    'history': history,
    if (notes.isNotEmpty) 'notes': notes,
  };
}

/// A transport line saved with clock text, as the editor writes it since
/// 8 Dec 2026, typed on a Lahore desk.
BookingComponent _trip(
  String id, {
  required String day,
  String time = '',
  String drop = '',
  ComponentStatus status = ComponentStatus.confirmed,
  String from = '',
  String to = '',
  String route = '',
  String vehicle = 'GMC Yukon XL',
  String pax = '4',
  String driverName = '',
  String driverPhone = '',
  String airport = '',
  String terminal = '',
  String flightNo = '',
  String flightTime = '',
}) {
  final d = OpsDay.tryParse(day)!;
  return BookingComponent(
    id: id,
    kind: 'transport',
    status: status,
    supplierName: 'Al Rayyan Transport',
    supplierRef: 'ART-5521',
    startAt: time.isEmpty ? d.startUtc(5) : instantAt(d, time, OpsZone.pk),
    fields: {
      'vehicle': vehicle,
      'route': route.isEmpty ? '$from - $to' : route,
      'pax': pax,
      if (from.isNotEmpty) 'pickupPoint': from,
      if (to.isNotEmpty) 'dropPoint': to,
      if (driverPhone.isNotEmpty) 'driverContact': driverPhone,
      if (driverName.isNotEmpty) 'driverName': driverName,
      if (airport.isNotEmpty) 'airport': airport,
      if (terminal.isNotEmpty) 'terminal': terminal,
      if (flightNo.isNotEmpty) 'flightNo': flightNo,
      if (flightTime.isNotEmpty) 'flightTime': flightTime,
      'serviceDate': day,
      if (time.isNotEmpty) 'pickupTime': time,
      if (drop.isNotEmpty) 'dropoffTime': drop,
    },
  );
}

/// A hotel line picked as dates on a Lahore desk.
BookingComponent _stay(
  String id, {
  required String checkIn,
  String checkOut = '',
  ComponentStatus status = ComponentStatus.confirmed,
  required String hotel,
  required String city,
  String room = 'Double',
  int rooms = 1,
  String meal = 'Breakfast',
  String ref = '',
  int adults = 2,
  int children = 0,
}) {
  final inDay = OpsDay.tryParse(checkIn)!;
  final outDay = OpsDay.tryParse(checkOut);
  return BookingComponent(
    id: id,
    kind: 'hotel',
    status: status,
    supplierName: hotel,
    supplierRef: ref,
    startAt: inDay.startUtc(5),
    endAt: outDay?.startUtc(5),
    fields: {
      'hotelName': hotel,
      'city': city,
      'roomType': room,
      'rooms': rooms,
      'adults': adults,
      if (children > 0) 'children': children,
      'mealPlan': meal,
    },
  );
}

ConfirmedBooking _booking(
  String number, {
  required String customer,
  required List<BookingComponent> lines,
  String dept = 'sales',
  String assignedTo = '',
  BookingStage stage = BookingStage.confirmed,
  Map<String, dynamic> ops = const {},
  DateTime? updatedAt,
}) =>
    ConfirmedBooking(
      number: number,
      stage: stage,
      customerName: customer,
      phone: '+92 300 0000000',
      dept: dept,
      assignedTo: assignedTo,
      components: lines,
      ops: ops,
      createdBy: _omar.$1,
      createdAt: DateTime.utc(2026, 12, 6, 11, 5),
      updatedAt: updatedAt ?? DateTime.utc(2026, 12, 7, 9),
    ).rollUp(now: DateTime.utc(2026, 12, 7, 9));

// ── Transport ───────────────────────────────────────────────────────────

/// 14:20 Saudi time, 16:20 Lahore, on Tuesday 8 December 2026.
final kTransportNow = DateTime.utc(2026, 12, 8, 11, 20);

/// The saved drivers: Naveed and Usman active, Imran inactive.
const sampleSavedDrivers = [
  SavedDriver(
      id: 'd_m3x8k2',
      name: 'Naveed Akhtar',
      phone: '+92 312 0000000',
      vehicle: 'Toyota HiAce'),
  SavedDriver(
      id: 'd_m3x8q9',
      name: 'Imran Yousaf',
      phone: '+92 301 0000000',
      vehicle: 'Hyundai Staria',
      active: false),
  SavedDriver(
      id: 'd_m3x8r4',
      name: 'Usman Tariq',
      phone: '+92 333 0000000',
      vehicle: 'Kia Carnival'),
];

const _naveed = ('Naveed Akhtar', '+92 312 0000000');
const _imran = ('Imran Yousaf', '+92 301 0000000');
const _fahad = ('Fahad Iqbal', '+92 345 0000000');
const _usman = ('Usman Tariq', '+92 333 0000000');
const _asif = ('Asif Javed', '+92 321 0000000');

/// The urgent Requested trip of the picture (16:00, Jeddah Airport ›
/// Makkah · Al Safa Heights, Tariq Mahmood, 6 passengers).
const kUrgentTrip = 'MF-BKG-261201-123450#c1';

/// The On the way trip carrying the note `Flight delayed`.
const kNotedTrip = 'MF-BKG-261205-123454#c1';

/// The trip cancelled from the board, still undoable.
const kBoardCancelledTrip = 'MF-BKG-261211-123460#c1';

/// The twelve trips of the approved picture (proto.md 2.15), on Tuesday
/// 8 December 2026 whatever [now] is (it only names the clock the tests
/// run at), with the
/// same steps and Saudi clocks: Requested 16:00 (urgent) and 20:25;
/// Driver assigned 16:05 and 18:30; On the way 14:50 and 15:15; Picked up
/// 09:30 with drop-off 14:30; Dropped 10:30; Completed 02:40 and 06:30;
/// Cancelled 12:30 and No-show 10:15, each with a reason. Drivers sit on
/// five lanes. At [kTransportNow] the figures read 12, 2, 3, 2.
///
/// The bookings are Sales ones, or Umrah ones assigned to [opsEditor],
/// so the editor sees all twelve and a scoped viewer fewer.
///
/// [extras] adds the trips the other tests need, kept out of the picture
/// counts: see [sampleTransportExtras].
List<ConfirmedBooking> sampleTransportDay(DateTime now, {bool extras = false}) {
  const day = '2026-12-08';
  final editor = opsEditor.email;
  final cancelAt = DateTime.utc(2026, 12, 8, 7, 40, 12, 500);
  final picture = [
    _booking('MF-BKG-261201-123450', customer: 'Tariq Mahmood', lines: [
      _trip('c1',
          day: day,
          time: '16:00',
          drop: '17:30',
          from: 'Jeddah Airport',
          to: 'Makkah · Al Safa Heights',
          route: 'JED Airport - Makkah',
          pax: '6',
          airport: 'JED',
          terminal: '1',
          flightNo: 'SV 9739',
          flightTime: '15:30'),
    ]),
    _booking('MF-BKG-261202-123451',
        customer: 'Muhammad Abdullah Khan',
        dept: 'umrah',
        assignedTo: editor,
        lines: [
          _trip('c1',
              day: day,
              time: '20:25',
              status: ComponentStatus.requested,
              from: 'Makkah · Hilton Suites',
              to: 'Jeddah Airport',
              vehicle: 'Hyundai H1',
              airport: 'JED',
              flightNo: 'SV 3311',
              flightTime: '23:55'),
        ]),
    _booking('MF-BKG-261203-123452',
        customer: 'Saima Riaz',
        lines: [
          _trip('c1',
              day: day,
              time: '16:05',
              from: 'Makkah · Swissotel Al Maqam',
              to: 'Madinah · Pullman Zamzam',
              vehicle: 'Toyota HiAce',
              pax: '9',
              driverName: _naveed.$1,
              driverPhone: _naveed.$2),
        ],
        ops: {
          'c1': _ops(day, [
            _entry('assignDriver', 'requested', 'driverAssigned',
                DateTime.utc(2026, 12, 7, 15, 15, 40, 10), extra: {
              'driverName': _naveed.$1,
              'driverContact': _naveed.$2,
              'driverVehicle': 'Toyota HiAce',
              'prevDriverName': '',
              'prevDriverContact': '',
            }),
          ]),
        }),
    _booking('MF-BKG-261204-123453',
        customer: 'Kashif Mehmood',
        dept: 'umrah',
        assignedTo: editor,
        lines: [
          _trip('c1',
              day: day,
              time: '18:30',
              from: 'Madinah · Dar Al Taqwa',
              to: 'Madinah Airport',
              vehicle: 'Kia Carnival',
              pax: '3',
              airport: 'MED',
              flightNo: 'PK 744',
              flightTime: '21:10',
              driverName: _usman.$1,
              driverPhone: _usman.$2),
        ]),
    _booking('MF-BKG-261205-123454',
        customer: 'Ayesha Siddiqui',
        lines: [
          _trip('c1',
              day: day,
              time: '14:50',
              from: 'Makkah · Rawdat Al Khair',
              to: 'Jeddah Airport',
              vehicle: 'Toyota HiAce',
              pax: '5',
              airport: 'JED',
              terminal: 'North',
              flightNo: 'SV 3102',
              flightTime: '18:05',
              driverName: _asif.$1,
              driverPhone: _asif.$2),
        ],
        ops: {
          'c1': _ops(day, status: 'onTheWay', [
            _entry('assignDriver', 'requested', 'driverAssigned',
                DateTime.utc(2026, 12, 7, 15, 15, 40, 10), extra: {
              'driverName': _asif.$1,
              'driverContact': _asif.$2,
              'driverVehicle': 'Toyota HiAce',
              'prevDriverName': '',
              'prevDriverContact': '',
            }),
            _entry('advance', 'driverAssigned', 'onTheWay',
                DateTime.utc(2026, 12, 8, 11, 15, 2, 120)),
          ], notes: [
            {
              'at': _iso(DateTime.utc(2026, 12, 8, 10, 50, 11)),
              'by': _sana.$1,
              'byName': _sana.$2,
              'headline': 'Flight delayed',
              'text': 'Now arrives 15:35, was 14:05. Pick-up moved from '
                  '14:35 to 16:05.',
            },
          ]),
        }),
    _booking('MF-BKG-261206-123455',
        customer: 'Hamza Ali',
        dept: 'umrah',
        assignedTo: editor,
        lines: [
          _trip('c1',
              day: day,
              time: '15:15',
              from: 'Jeddah · Hilton Corniche',
              to: 'Makkah · Le Meridien Towers',
              pax: '6',
              driverName: _fahad.$1,
              driverPhone: _fahad.$2),
        ],
        ops: {
          'c1': _ops(day, status: 'onTheWay', [
            _entry('advance', 'driverAssigned', 'onTheWay',
                DateTime.utc(2026, 12, 8, 11, 0), who: _omar),
          ]),
        }),
    _booking('MF-BKG-261207-123456',
        customer: 'Rizwan Akhtar',
        lines: [
          _trip('c1',
              day: day,
              time: '09:30',
              drop: '14:30',
              from: 'Makkah · Anjum Hotel',
              to: 'Madinah · The Oberoi',
              pax: '6',
              driverName: _fahad.$1,
              driverPhone: _fahad.$2),
        ],
        ops: {
          'c1': _ops(day, status: 'pickedUp', [
            _entry('advance', 'driverAssigned', 'onTheWay',
                DateTime.utc(2026, 12, 8, 6, 15)),
            _entry('advance', 'onTheWay', 'pickedUp',
                DateTime.utc(2026, 12, 8, 6, 35)),
          ]),
        }),
    _booking('MF-BKG-261208-123457',
        customer: 'Nasreen Akhtar',
        lines: [
          _trip('c1',
              day: day,
              time: '10:30',
              drop: '12:00',
              from: 'Jeddah Airport',
              to: 'Makkah · Hilton Suites',
              vehicle: 'Toyota HiAce',
              airport: 'JED',
              terminal: '1',
              flightNo: 'SV 3105',
              flightTime: '09:45',
              driverName: _naveed.$1,
              driverPhone: _naveed.$2),
        ],
        ops: {
          'c1': _ops(day, status: 'dropped', [
            _entry('advance', 'pickedUp', 'dropped',
                DateTime.utc(2026, 12, 8, 9, 5)),
          ]),
        }),
    _booking('MF-BKG-261209-123458',
        customer: 'Zubair Hassan',
        dept: 'umrah',
        assignedTo: editor,
        lines: [
          _trip('c1',
              day: day,
              time: '02:40',
              from: 'Madinah · Pullman Zamzam',
              to: 'Madinah Airport',
              vehicle: 'Hyundai Staria',
              pax: '2',
              airport: 'MED',
              flightNo: 'SV 1561',
              flightTime: '05:30',
              driverName: _imran.$1,
              driverPhone: _imran.$2),
        ],
        ops: {
          'c1': _ops(day, status: 'completed', [
            _entry('advance', 'dropped', 'completed',
                DateTime.utc(2026, 12, 8, 4, 30), who: _omar),
          ]),
        }),
    _booking('MF-BKG-261210-123459',
        customer: 'Farhan Saeed',
        lines: [
          _trip('c1',
              day: day,
              time: '06:30',
              from: 'Makkah · Al Safa Heights',
              to: 'Jeddah Airport',
              vehicle: 'Toyota HiAce',
              driverName: _naveed.$1,
              driverPhone: _naveed.$2),
        ],
        ops: {
          'c1': _ops(day, status: 'completed', [
            _entry('advance', 'dropped', 'completed',
                DateTime.utc(2026, 12, 8, 7, 20)),
          ]),
        }),
    _booking('MF-BKG-261211-123460',
        customer: 'Sadia Noor',
        updatedAt: cancelAt,
        lines: [
          _trip('c1',
              day: day,
              time: '12:30',
              status: ComponentStatus.cancelled,
              from: 'Makkah · Elaf Kinda',
              to: 'Taif · Awaliv Hotel'),
        ],
        ops: {
          'c1': _ops(day, reason: 'Customer moved the trip to 10 Dec.', [
            _entry('cancel', 'requested', 'cancelled', cancelAt, extra: {
              'reason': 'Customer moved the trip to 10 Dec.',
              'prevLineStatus': 'confirmed',
            }),
          ]),
        }),
    _booking('MF-BKG-261212-123461',
        customer: 'Khalid Mehmood',
        dept: 'umrah',
        assignedTo: editor,
        lines: [
          _trip('c1',
              day: day,
              time: '10:15',
              from: 'Jeddah · Movenpick',
              to: 'Makkah · Hyatt Regency',
              vehicle: 'Kia Carnival',
              driverName: _usman.$1,
              driverPhone: _usman.$2),
        ],
        ops: {
          'c1': _ops(day,
              status: 'noShow',
              reason: 'Passengers did not come to the meeting point. The '
                  'driver waited 60 minutes.',
              [
                _entry('advance', 'driverAssigned', 'onTheWay',
                    DateTime.utc(2026, 12, 8, 7)),
                _entry('noShow', 'onTheWay', 'noShow',
                    DateTime.utc(2026, 12, 8, 8, 20), extra: {
                  'reason': 'Passengers did not come to the meeting point. '
                      'The driver waited 60 minutes.',
                }),
              ]),
        }),
  ];
  return [...picture, if (extras) ...sampleTransportExtras(now)];
}

/// The trips the other tests need (6.3), on top of the picture:
/// - `MF-BKG-261213-123462#c1` no time set (`Time not set`);
/// - `MF-BKG-261214-123463#c1` a Lahore pick-up at 19:00 PKT (17:00 Saudi);
/// - `MF-BKG-261215-123464#c1` a booking on hold;
/// - `MF-BKG-261216-123465#c1` a declined line;
/// - `MF-BKG-261217-123466` a Transport-department booking with two
///   trips: `c1` a driver phone and no name (C9), `c2` a name a booking
///   edit removed (S10, `Driver name removed by a booking edit`);
/// - `MF-BKG-261218-123467#c1` a 00:30 PKT pick-up of 9 Dec with no
///   driver: on Today's board (22:30 Saudi) and urgent from 20:30 Saudi
///   (C10);
/// - `MF-BKG-261219-123468#c1` a 00:20 Saudi pick-up of 9 Dec with no
///   driver: on Tomorrow's board, urgent at 22:30 Saudi, so Today shows
///   the after-midnight notice (3.3.2);
/// - `MF-BKG-261220-123469#c1` a No-show marked on 7 Dec before the trip
///   was moved to 8 Dec (C14: ignored, `Rescheduled since marked …`);
/// - `MF-BKG-261221-123470#c1` Picked up with the drop-off text
///   `9 Dec, 02:15`, the longest drop-off chip;
/// - `MF-BKG-261222-123471#c1` Requested at 13:15: `Pick-up was 1 h 05
///   min ago` at 14:20.
List<ConfirmedBooking> sampleTransportExtras(DateTime now) {
  const day = '2026-12-08';
  final editor = opsEditor.email;
  return [
    _booking('MF-BKG-261213-123462', customer: 'Noor Fatima', lines: [
      _trip('c1',
          day: day,
          status: ComponentStatus.requested,
          from: 'Makkah · Elaf Kinda',
          to: 'Jeddah Airport'),
    ]),
    _booking('MF-BKG-261214-123463', customer: 'Bilal Ahmed', lines: [
      _trip('c1',
          day: day,
          time: '19:00',
          from: 'DHA Phase 5, Lahore',
          to: 'Allama Iqbal International Airport',
          vehicle: 'Toyota Corolla',
          pax: '2',
          airport: 'LHE',
          flightNo: 'PK 759',
          flightTime: '21:30',
          driverName: 'Shahid Mehmood',
          driverPhone: '+92 300 0000001'),
    ]),
    _booking('MF-BKG-261215-123464',
        customer: 'Asma Javed',
        dept: 'umrah',
        assignedTo: editor,
        stage: BookingStage.onHold,
        lines: [
          _trip('c1',
              day: day,
              time: '17:45',
              from: 'Makkah · Hyatt Regency',
              to: 'Madinah · Dar Al Taqwa',
              driverName: 'Tahir Abbas',
              driverPhone: '+92 300 0000003'),
        ]),
    _booking('MF-BKG-261216-123465', customer: 'Usman Ghani', lines: [
      _trip('c1',
          day: day,
          time: '13:30',
          status: ComponentStatus.declined,
          from: 'Jeddah Airport',
          to: 'Makkah · Swissotel Al Maqam',
          airport: 'JED',
          flightNo: 'SV 3121'),
    ]),
    _booking('MF-BKG-261217-123466',
        customer: 'Shabnam Qureshi',
        dept: 'transport',
        lines: [
          _trip('c1',
              day: day,
              time: '17:10',
              from: 'Makkah · Swissotel Al Maqam',
              to: 'Jeddah Airport',
              driverPhone: '+92 300 0000000'),
          _trip('c2',
              day: day,
              time: '19:40',
              from: 'Jeddah Airport',
              to: 'Makkah · Address Jabal Omar',
              driverPhone: '+92 300 0000002'),
        ],
        ops: {
          'c2': _ops(day, [
            _entry('assignDriver', 'requested', 'driverAssigned',
                DateTime.utc(2026, 12, 7, 12), extra: {
              'driverName': 'Kamran Ali',
              'driverContact': '+92 300 0000002',
              'prevDriverName': '',
              'prevDriverContact': '',
            }),
          ]),
        }),
    _booking('MF-BKG-261218-123467', customer: 'Ahmed Raza', lines: [
      _trip('c1',
          day: '2026-12-09',
          time: '00:30',
          from: 'Gulberg III, Lahore',
          to: 'Allama Iqbal International Airport',
          airport: 'LHE',
          flightNo: 'PK 741',
          flightTime: '03:30'),
    ]),
    _booking('MF-BKG-261219-123468', customer: 'Fatima Zahra', lines: [
      _trip('c1',
          day: '2026-12-09',
          time: '00:20',
          from: 'Jeddah Airport',
          to: 'Makkah · Al Marwa Rayhaan',
          airport: 'JED',
          flightNo: 'SV 3110',
          flightTime: '23:50'),
    ]),
    _booking('MF-BKG-261220-123469',
        customer: 'Iqbal Hussain',
        dept: 'umrah',
        assignedTo: editor,
        lines: [
          _trip('c1',
              day: day,
              time: '21:00',
              from: 'Makkah · Hilton Suites',
              to: 'Jeddah Airport',
              driverName: _usman.$1,
              driverPhone: _usman.$2),
        ],
        ops: {
          'c1': _ops('2026-12-07', status: 'noShow', reason: 'Nobody came.', [
            _entry('noShow', 'driverAssigned', 'noShow',
                DateTime.utc(2026, 12, 7, 19), extra: {'reason': 'Nobody came.'}),
          ]),
        }),
    _booking('MF-BKG-261221-123470',
        customer: 'Muhammad Abdullah Khan',
        lines: [
          _trip('c1',
              day: day,
              time: '23:10',
              drop: '2026-12-09 02:15',
              from: 'Makkah',
              to: 'Madinah',
              driverName: _fahad.$1,
              driverPhone: _fahad.$2),
        ],
        ops: {
          'c1': _ops(day, status: 'pickedUp', [
            _entry('advance', 'onTheWay', 'pickedUp',
                DateTime.utc(2026, 12, 8, 10)),
          ]),
        }),
    _booking('MF-BKG-261222-123471', customer: 'Sultan Mahmood', lines: [
      _trip('c1',
          day: day,
          time: '13:15',
          from: 'Makkah · Anjum Hotel',
          to: 'Jeddah Airport'),
    ]),
  ];
}

// ── Hotel ───────────────────────────────────────────────────────────────

/// 14:10 Lahore time on Tuesday 8 December 2026.
final kHotelNow = DateTime.utc(2026, 12, 8, 9, 10);

/// The stay the board cancelled, still undoable.
const kBoardCancelledStay = 'MF-BKG-261217-123497#c1';

/// The sample hotel day at [kHotelNow] (6.3), on Tuesday 8 December
/// 2026 whatever [now] is:
/// - one stay not marked from Mon 7 Dec (`Not marked: was due yesterday`);
/// - eight arrivals today: six still to arrive (one with no confirmation
///   number, one Draft, one Waitlisted) and two already checked in, by
///   Sana K. and by Omar F.;
/// - stays in house, one of them leaving today and on a Hotels-department
///   booking; one checked in that was due to leave yesterday;
/// - departures today: one checked out, one never checked in (no button
///   on Departures, S13);
/// - a no-show (checked in yesterday's list) and a cancelled stay.
List<ConfirmedBooking> sampleHotelDay(DateTime now) {
  final editor = opsEditor.email;
  Map<String, dynamic> checkedIn(String day, DateTime at,
          {(String, String) who = _sana, String from = 'confirmed'}) =>
      _ops(day, status: 'checkedIn', more: {'checkedInAt': _iso(at)}, [
        _entry('checkIn', from, 'checkedIn', at, who: who),
      ]);
  final cancelAt = DateTime.utc(2026, 12, 8, 6, 30);
  return [
    _booking('MF-BKG-261130-123480', customer: 'Imtiaz Rana', lines: [
      _stay('c1',
          checkIn: '2026-12-07',
          checkOut: '2026-12-12',
          hotel: 'Dar Al Noor',
          city: 'Makkah',
          room: 'Triple',
          ref: 'DAN-000002',
          adults: 3),
    ]),
    _booking('MF-BKG-261201-123481', customer: 'Hira Baig', lines: [
      _stay('c1',
          checkIn: '2026-12-08',
          checkOut: '2026-12-13',
          status: ComponentStatus.requested,
          hotel: 'Elaf Ajyad',
          city: 'Makkah',
          meal: 'Room only'),
    ]),
    _booking('MF-BKG-261202-123482',
        customer: 'Tariq Mahmood',
        dept: 'umrah',
        assignedTo: editor,
        lines: [
          _stay('c1',
              checkIn: '2026-12-08',
              checkOut: '2026-12-15',
              hotel: 'Swissotel Al Maqam Makkah',
              city: 'Makkah',
              room: 'Quadruple',
              ref: 'SWS-104233',
              adults: 4),
        ]),
    _booking('MF-BKG-261203-123483', customer: 'Aslam Pervez', lines: [
      _stay('c1',
          checkIn: '2026-12-08',
          checkOut: '2026-12-11',
          status: ComponentStatus.requested,
          hotel: 'Anjum Hotel',
          city: 'Makkah',
          room: 'Triple',
          rooms: 2,
          meal: 'Half board',
          ref: 'ANJ-88213',
          adults: 5,
          children: 1),
    ]),
    _booking('MF-BKG-261204-123484', customer: 'Rabia Anwar', lines: [
      _stay('c1',
          checkIn: '2026-12-08',
          checkOut: '2026-12-10',
          hotel: 'Pullman Zamzam Madinah',
          city: 'Madinah',
          ref: 'PZM-55102'),
    ]),
    _booking('MF-BKG-261205-123485',
        customer: 'Adeel Shah',
        dept: 'umrah',
        assignedTo: editor,
        lines: [
          _stay('c1',
              checkIn: '2026-12-08',
              checkOut: '2026-12-12',
              status: ComponentStatus.draft,
              hotel: 'Dar Al Taqwa',
              city: 'Madinah',
              ref: 'DAR-77001'),
        ]),
    _booking('MF-BKG-261206-123486', customer: 'Nadia Hussain', lines: [
      _stay('c1',
          checkIn: '2026-12-08',
          checkOut: '2026-12-14',
          status: ComponentStatus.waitlisted,
          hotel: 'Hyatt Regency Makkah',
          city: 'Makkah',
          ref: 'HYT-31003'),
    ]),
    _booking('MF-BKG-261207-123487',
        customer: 'Bilal Qureshi',
        lines: [
          _stay('c1',
              checkIn: '2026-12-08',
              checkOut: '2026-12-11',
              hotel: 'Movenpick Hajar Tower',
              city: 'Makkah',
              ref: 'MOV-22019'),
        ],
        ops: {'c1': checkedIn('2026-12-08', DateTime.utc(2026, 12, 8, 8, 40))}),
    _booking('MF-BKG-261208-123488',
        customer: 'Farah Naz',
        dept: 'umrah',
        assignedTo: editor,
        lines: [
          _stay('c1',
              checkIn: '2026-12-08',
              checkOut: '2026-12-12',
              hotel: 'Le Meridien Towers',
              city: 'Makkah',
              ref: 'LMT-40021'),
        ],
        ops: {
          'c1': checkedIn('2026-12-08', DateTime.utc(2026, 12, 8, 7, 5),
              who: _omar),
        }),
    _booking('MF-BKG-261209-123489',
        customer: 'Kamran Shah',
        lines: [
          _stay('c1',
              checkIn: '2026-12-05',
              checkOut: '2026-12-10',
              hotel: 'Al Marwa Rayhaan',
              city: 'Makkah',
              ref: 'AMR-10044'),
        ],
        ops: {'c1': checkedIn('2026-12-05', DateTime.utc(2026, 12, 5, 10))}),
    _booking('MF-BKG-261210-123490',
        customer: 'Uzma Khan',
        dept: 'umrah',
        assignedTo: editor,
        lines: [
          _stay('c1',
              checkIn: '2026-12-06',
              checkOut: '2026-12-09',
              hotel: 'Pullman Zamzam Madinah',
              city: 'Madinah',
              ref: 'PZM-55133'),
        ],
        ops: {'c1': checkedIn('2026-12-06', DateTime.utc(2026, 12, 6, 11))}),
    _booking('MF-BKG-261211-123491',
        customer: 'Rehana Begum',
        dept: 'hotels',
        lines: [
          _stay('c1',
              checkIn: '2026-12-04',
              checkOut: '2026-12-08',
              hotel: 'Elaf Kinda',
              city: 'Makkah',
              ref: 'ELK-90012'),
        ],
        ops: {'c1': checkedIn('2026-12-04', DateTime.utc(2026, 12, 4, 9))}),
    _booking('MF-BKG-261212-123492',
        customer: 'Javed Iqbal',
        lines: [
          _stay('c1',
              checkIn: '2026-12-03',
              checkOut: '2026-12-08',
              hotel: 'Anjum Hotel',
              city: 'Makkah',
              ref: 'ANJ-88190'),
        ],
        ops: {
          'c1': _ops('2026-12-03', status: 'checkedOut', more: {
            'checkedInAt': _iso(DateTime.utc(2026, 12, 3, 9)),
            'checkedOutAt': _iso(DateTime.utc(2026, 12, 8, 6)),
          }, [
            _entry('checkIn', 'confirmed', 'checkedIn',
                DateTime.utc(2026, 12, 3, 9)),
            _entry('checkOut', 'checkedIn', 'checkedOut',
                DateTime.utc(2026, 12, 8, 6)),
          ]),
        }),
    _booking('MF-BKG-261213-123493',
        customer: 'Zubair Ahmed',
        dept: 'umrah',
        assignedTo: editor,
        lines: [
          _stay('c1',
              checkIn: '2026-12-03',
              checkOut: '2026-12-07',
              hotel: 'Hilton Suites Makkah',
              city: 'Makkah',
              ref: 'HSM-61007'),
        ],
        ops: {'c1': checkedIn('2026-12-03', DateTime.utc(2026, 12, 3, 12))}),
    _booking('MF-BKG-261214-123494', customer: 'Shazia Parveen', lines: [
      _stay('c1',
          checkIn: '2026-12-06',
          checkOut: '2026-12-08',
          hotel: 'Dar Al Iman InterContinental',
          city: 'Madinah',
          ref: 'DAI-30501'),
    ]),
    _booking('MF-BKG-261215-123495',
        customer: 'Tahir Abbas',
        lines: [
          _stay('c1',
              checkIn: '2026-12-07',
              checkOut: '2026-12-10',
              hotel: 'Elaf Ajyad',
              city: 'Makkah',
              ref: 'ELA-71230'),
        ],
        ops: {
          'c1': _ops('2026-12-07', status: 'noShow', reason: 'Guest did not arrive.', [
            _entry('noShow', 'confirmed', 'noShow', DateTime.utc(2026, 12, 7, 18),
                extra: {'reason': 'Guest did not arrive.'}),
          ]),
        }),
    _booking('MF-BKG-261217-123497',
        customer: 'Sana Ullah',
        updatedAt: cancelAt,
        lines: [
          _stay('c1',
              checkIn: '2026-12-08',
              checkOut: '2026-12-09',
              status: ComponentStatus.cancelled,
              hotel: 'Anjum Hotel',
              city: 'Makkah',
              ref: 'ANJ-88250'),
        ],
        ops: {
          'c1': _ops('2026-12-08', reason: 'Customer changed hotel.', [
            _entry('cancel', 'confirmed', 'cancelled', cancelAt, extra: {
              'reason': 'Customer changed hotel.',
              'prevLineStatus': 'confirmed',
            }),
          ]),
        }),
  ];
}

// ── Stays an invoice put on the board (D17) ─────────────────────────────

/// 14:10 in Lahore on Sunday 10 January 2027.
final kInvoiceNow = DateTime.utc(2027, 1, 10, 9, 10);

String _lahoreMidnight(String day) =>
    OpsDay.tryParse(day)!.startUtc(5).toIso8601String();

/// A booking made from an invoice, as the server stores it
/// (functions/invoice-stays.js): one hotel service, still a draft because
/// nobody was asked yet, and beside it what the invoice said last.
///
/// [kept] is what else the server keeps beside the stay: `says`, `gone`,
/// `by`, `kept`, `twin`. The invoice's number is the booking's own, with
/// MF-INV for MF-BKG.
ConfirmedBooking invoiceBooking(
  String number, {
  String customer = 'Sample Agency',
  bool agent = true,
  String phone = '+92 300 0000000',
  String email = 'desk.sample@example.test',
  String id = 'inv1',
  required String checkIn,
  String checkOut = '',
  String hotel = 'Sample Towers',
  String city = 'Makkah',
  String country = '',
  String names = 'Adeel Sample\nSana Sample',
  String roomType = 'Quad',
  String rooms = '2',
  String adults = '4',
  String children = '1',
  String infants = '0',
  String meal = 'Breakfast',
  String ref = 'HCN-7781',
  String supplier = '',
  int pax = 0,
  String notes = '',
  ComponentStatus status = ComponentStatus.draft,
  BookingStage stage = BookingStage.confirmed,
  Map<String, dynamic> fields = const {},
  Map<String, dynamic> kept = const {},
  Map<String, dynamic>? ops,
}) {
  final invoice = number.replaceFirst('MF-BKG', 'MF-INV');
  final party = {
    'customerName': customer,
    'partyType': agent ? 'b2b' : 'b2c',
    'agentId': agent ? 'agent-sample' : '',
    'phone': phone,
    'email': email,
  };
  return ConfirmedBooking.fromMap(number, {
    ...party,
    'number': number,
    'stage': stage.id,
    'dept': 'sales',
    'assignedTo': opsEditor.email,
    'createdBy': opsEditor.email,
    'createdAt': '2026-12-22T06:00:00.000Z',
    'updatedAt': '2026-12-22T06:00:00.000Z',
    'confirmedAt': '2026-12-22T06:00:00.000Z',
    'fromInvoice': true,
    'invoiceNumber': invoice,
    'notes': notes.isEmpty ? 'Created from invoice $invoice.' : notes,
    'travelStartAt': _lahoreMidnight(checkIn),
    'travelEndAt': _lahoreMidnight(checkOut.isEmpty ? checkIn : checkOut),
    'components': [
      {
        'id': id,
        'kind': 'hotel',
        'status': status.id,
        'supplierId': '',
        'supplierName': supplier,
        'supplierRef': ref,
        'tzLabel': 'PKT',
        'pax': pax,
        'sellPkr': 300000,
        'deadlines': const <Object>[],
        'startAt': _lahoreMidnight(checkIn),
        if (checkOut.isNotEmpty) 'endAt': _lahoreMidnight(checkOut),
        'fields': {
          'title': 'Hotel · $hotel, $city · $roomType',
          'hotelName': hotel,
          'city': city,
          if (country.isNotEmpty) 'country': country,
          'roomType': roomType,
          'rooms': rooms,
          'adults': adults,
          'children': children,
          'infants': infants,
          'mealPlan': meal,
          'travellers': names,
          ...fields,
        },
      },
    ],
    'invoiceStays': {
      'header': party,
      id: {
        'invoice': invoice,
        'doc': 'doc-$invoice',
        'from': 'line',
        'at': 0,
        'sell': 300000,
        'seen': {'hotelName': hotel, 'checkIn': checkIn, 'checkOut': checkOut},
        ...kept,
      },
    },
    'ops': ?(ops == null ? null : {id: ops}),
  });
}

/// Board marks of a stay the desk checked in at [at], for [day].
Map<String, dynamic> checkedInOps(String day, DateTime at) => _ops(
        day, status: 'checkedIn', more: {'checkedInAt': _iso(at)}, [
      _entry('checkIn', 'reserved', 'checkedIn', at),
    ]);

/// Board marks of a stay in step [status], for [day], made at [at].
Map<String, dynamic> stayOps(String status, String day, DateTime at,
        {String reason = '', Map<String, dynamic> more = const {}}) =>
    _ops(day, status: status, reason: reason, more: more, [
      _entry(
          switch (status) {
            'checkedIn' => 'checkIn',
            'checkedOut' => 'checkOut',
            _ => status,
          },
          status == 'checkedOut' || status == 'leftEarly'
              ? 'checkedIn'
              : 'reserved',
          status,
          at,
          extra: {if (reason.isNotEmpty) 'reason': reason}),
    ]);

/// Sunday 10 January 2027 with stays from invoices and one the desk made
/// itself: one or more of every group of the List, an agent's and a
/// customer's, long names, and every way a stay and its invoice can
/// disagree.
List<ConfirmedBooking> sampleInvoiceDay() => [
      invoiceBooking('MF-BKG-270102-100011',
          checkIn: '2027-01-10', checkOut: '2027-01-15'),
      invoiceBooking('MF-BKG-270103-100022',
          customer: 'Bilal Sample',
          agent: false,
          names: 'Bilal Sample',
          checkIn: '2027-01-10',
          checkOut: '2027-01-13',
          hotel: 'Sample Garden',
          city: 'Madinah',
          roomType: 'Double',
          rooms: '1',
          adults: '2',
          children: '0',
          ref: ''),
      invoiceBooking('MF-BKG-270104-100033',
          customer: 'Second Sample Travel and Tours International (Private) '
              'Limited',
          names: 'Muhammad Abdullah Khan Sample\nZainab Fatima Sample\n'
              'Hamza Sample\nAyesha Sample\nIbrahim Sample',
          checkIn: '2027-01-10',
          checkOut: '2027-01-18',
          hotel: 'Sample Clock Tower Residences and Conference Centre',
          roomType: 'Quadruple',
          rooms: '2',
          adults: '3',
          children: '2',
          ref: 'HCN-90210',
          kept: {
            'says': {'checkOut': '2027-01-20', 'rooms': '3'},
          },
          ops: checkedInOps('2027-01-10', DateTime.utc(2027, 1, 10, 8, 40))),
      invoiceBooking('MF-BKG-270104-100044',
          names: 'Hina Sample\nOmar Sample',
          checkIn: '2027-01-06',
          checkOut: '2027-01-12',
          hotel: 'Sample Garden',
          city: 'Madinah',
          ref: 'HCN-4410',
          kept: {'gone': 'removed', 'kept': 'desk'},
          ops: checkedInOps('2027-01-06', DateTime.utc(2027, 1, 6, 11))),
      invoiceBooking('MF-BKG-270104-100055',
          customer: 'Kamran Sample',
          agent: false,
          names: 'Kamran Sample\nLaiba Sample',
          checkIn: '2027-01-05',
          checkOut: '2027-01-10',
          ref: 'HCN-5511',
          ops: checkedInOps('2027-01-05', DateTime.utc(2027, 1, 5, 12))),
      invoiceBooking('MF-BKG-270104-100066',
          names: 'Nadia Sample',
          checkIn: '2027-01-04',
          checkOut: '2027-01-09',
          roomType: 'Triple',
          rooms: '1',
          adults: '3',
          children: '0',
          ref: 'HCN-6612',
          ops: stayOps('checkedOut', '2027-01-04',
              DateTime.utc(2027, 1, 9, 7), more: {
            'checkedInAt': '2027-01-04T10:00:00.000Z',
            'checkedOutAt': '2027-01-09T07:00:00.000Z',
          })),
      invoiceBooking('MF-BKG-270105-100077',
          customer: 'Omar Sample',
          agent: false,
          names: 'Rida Sample\nSaad Sample\nTahir Sample',
          checkIn: '2027-01-14',
          checkOut: '2027-01-19',
          ref: 'HCN-7713'),
      invoiceBooking('MF-BKG-270105-100088',
          names: 'Usman Sample',
          checkIn: '2027-01-20',
          checkOut: '2027-01-27',
          status: ComponentStatus.confirmed,
          supplier: 'Sample Supplier',
          ref: 'HCN-8814',
          kept: {'gone': 'cancelled', 'kept': 'bill'}),
      invoiceBooking('MF-BKG-270106-100099',
          customer: 'Third Sample Agency',
          names: 'Waqas Sample\nYasmin Sample',
          checkIn: '2027-01-28',
          checkOut: '2027-02-02',
          hotel: 'Sample Garden',
          city: 'Madinah',
          supplier: 'Sample Supplier',
          ref: 'HCN-9915'),
      invoiceBooking('MF-BKG-270106-100110',
          names: 'Zubair Sample',
          checkIn: '2027-01-12',
          checkOut: '2027-01-16',
          status: ComponentStatus.cancelled,
          ref: 'HCN-1110',
          kept: {'gone': 'removed', 'by': 'sync', 'prev': 'draft'}),
      invoiceBooking('MF-BKG-270106-100121',
          customer: 'Asma Sample',
          agent: false,
          names: 'Asma Sample',
          checkIn: '2027-01-15',
          checkOut: '2027-01-20',
          status: ComponentStatus.cancelled,
          ref: 'HCN-1221',
          kept: {'gone': 'moved', 'by': 'sync', 'prev': 'draft'}),
      invoiceBooking('MF-BKG-270106-100132',
          names: 'Danish Sample',
          checkIn: '2027-01-07',
          checkOut: '2027-01-09',
          ref: 'HCN-1332',
          ops: stayOps('noShow', '2027-01-07', DateTime.utc(2027, 1, 7, 18),
              reason: 'Guest did not arrive.')),
      _booking('MF-BKG-270107-100143',
          customer: 'Fahad Sample',
          dept: 'hotels',
          lines: [
            _stay('c1',
                checkIn: '2027-01-16',
                checkOut: '2027-01-18',
                hotel: 'Sample Towers',
                city: 'Makkah',
                ref: 'HCN-1443'),
          ]),
    ];
