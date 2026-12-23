// Console polish audit, area 3 (22 Dec 2026): the Booking CRM, the
// travellers, visa tracking, the operations boards and the ticketing
// desk, each screen and each of its dialogs mounted on a laptop (1280)
// and on a phone (390, and 360 where a board or table is tight), with
// invented data and no database.
//
// Each mount proves three things: nothing overflows or throws at
// layout, every dialog has a visible Close, and the words that have to
// be read are on the screen. Each also leaves a picture under
// build/test-output/polish/area3/<screen>-<stage>-<width>.png, where
// <stage> is POLISH_STAGE (`before` for the audit's first run) or
// `after`.
// ignore_for_file: depend_on_referenced_packages
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/cms_providers.dart';
import 'package:mavensfly/data/content/content_models.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/group_tickets_providers.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/group_ticket.dart';
import 'package:mavensfly/data/models/pilgrims.dart';
import 'package:mavensfly/data/models/ticket_changes.dart';
import 'package:mavensfly/data/quotation_link.dart';
import 'package:mavensfly/data/traveller_lists.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/admin_booking_crm.dart';
import 'package:mavensfly/features/admin/admin_group_tickets.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/admin_visas.dart';
import 'package:mavensfly/features/admin/booking_calendar_view.dart';
import 'package:mavensfly/features/admin/booking_cost_providers.dart';
import 'package:mavensfly/features/admin/booking_departures.dart';
import 'package:mavensfly/features/admin/booking_detail.dart';
import 'package:mavensfly/features/admin/booking_documents.dart';
import 'package:mavensfly/features/admin/booking_documents_panel.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/booking_quick_add.dart';
import 'package:mavensfly/features/admin/booking_reports_panel.dart';
import 'package:mavensfly/features/admin/ops/hotel_checkins.dart';
import 'package:mavensfly/features/admin/ops/hotel_dialogs.dart';
import 'package:mavensfly/features/admin/ops/ops_sources.dart';
import 'package:mavensfly/features/admin/ops/ops_writer.dart';
import 'package:mavensfly/features/admin/ops/transport_dialogs.dart';
import 'package:mavensfly/features/admin/ops/transport_dispatch.dart';
import 'package:mavensfly/features/admin/pilgrims_panel.dart';
import 'package:mavensfly/features/admin/ticket_changes_panel.dart';
import 'package:mavensfly/features/admin/ticket_issue.dart';
import 'package:mavensfly/features/admin/traveller_lists.dart';
import 'package:mavensfly/features/admin/traveller_register.dart';
import 'package:mavensfly/features/admin/traveller_timeline.dart';
import 'package:mavensfly/features/admin/umrah_voucher_action.dart';
import 'package:mavensfly/features/admin/visa_travel_report.dart';
import 'package:mavensfly/features/admin/widgets/missing_travel_dates_alert.dart';
import 'package:mavensfly/features/admin/widgets/vendor_field.dart';

import 'support/console_look.dart';
import 'support/fake_ops_writer.dart';
import 'support/made_up_days.dart';
import 'support/ops_sample_days.dart';
import 'support/test_output.dart';

// ── Pictures ──────────────────────────────────────────────────────────

final _stage = Platform.environment['POLISH_STAGE'] ?? 'after';

Future<void> _loadFonts() async {
  Future<void> load(String family, String file) async {
    final loader = FontLoader(family)
      ..addFont(File('assets/google_fonts/$file')
          .readAsBytes()
          .then((b) => ByteData.view(b.buffer)));
    await loader.load();
  }

  await load('Inter', 'Inter-Regular.ttf');
  await load('Roboto', 'Inter-Regular.ttf');
  await load('Inter_w400', 'Inter-Regular.ttf');
  await load('Inter_w500', 'Inter-Medium.ttf');
  await load('Inter_w600', 'Inter-SemiBold.ttf');
  await load('Inter_w700', 'Inter-Bold.ttf');
  await loadMaterialIconsFont();
}

Future<void> _shot(WidgetTester t, String screen, double width) async {
  final boundary = t.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    testOutputFile('polish/area3/$screen-$_stage-${width.toInt()}.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

// ── Layout errors ─────────────────────────────────────────────────────

/// Every error Flutter reported since the last [_clean]: an overflow, a
/// box that was never laid out, an unbounded height. `takeException`
/// keeps only the last one; a screen can throw a dozen. The framework's
/// own handler still sees each one, so nothing is swallowed.
final _errors = <String>[];

/// What [_clean] found, one line per screen; the verdict comes at the
/// end of the test so the picture is taken either way.
final _found = <String>[];

/// Whether the debug-only ListTile ink report is set aside (see [_watch]).
var _ignoreInk = true;

String _describe(FlutterErrorDetails d) {
  final lines = d.toString().split('\n');
  final i = lines.indexWhere((l) => l.contains('relevant error-causing'));
  return [
    d.exceptionAsString().split('\n').first,
    if (i >= 0 && i + 2 < lines.length)
      '${lines[i + 1].trim()} ${lines[i + 2].trim()}',
  ].join(' at ');
}

void _watch() {
  _errors.clear();
  _found.clear();
  final before = FlutterError.onError;
  FlutterError.onError = (d) {
    // A debug-only report: a ListTile on a coloured panel. Area 6's
    // AdminPanel fix (admin_ui.dart) ends it; until the branches meet
    // it is set aside here by its own words, as
    // currency_rates_screen_test does. Anything else counts.
    final e = d.exception;
    if (_ignoreInk &&
        e is FlutterError &&
        e.message.startsWith(
            'ListTile background color or ink splashes may be invisible.')) {
      return;
    }
    _errors.add(_describe(d));
    before?.call(d);
  };
  addTearDown(() {
    FlutterError.onError = before;
    _ignoreInk = true;
    expect(_found, isEmpty, reason: _found.join('\n'));
  });
}

/// Records what the screen threw since the last call and clears it, so
/// the test goes on to the picture and the next dialog.
void _clean(WidgetTester t, String where) {
  if (_errors.isNotEmpty) {
    _found.add('$where: ${_errors.length} error(s), first: ${_errors.first}');
  }
  _errors.clear();
  t.takeException();
}

void _window(WidgetTester t, double width, [double height = 900]) {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pump(const Duration(milliseconds: 400));
}

/// True when any paragraph showing [f] was cut short (ended in dots).
bool _cut(Finder f) => f.evaluate().any((e) {
      final r = e.renderObject;
      return r is RenderParagraph && r.didExceedMaxLines;
    });

/// The one paragraph that begins with [words].
Finder _begins(String words) => find.textContaining(RegExp('^$words'));

/// True when a word of [f] is broken between its letters: "Dep / arts".
bool _broken(WidgetTester t, Finder f) {
  final p = t.renderObject<RenderParagraph>(f);
  return p.getMinIntrinsicWidth(double.infinity) > p.size.width + .5;
}

/// The values of a trip or a stay stand in one column. "Driver" and
/// "Check-in" began 54 px to the right of the others on a phone.
void _oneColumn(Finder dialog, String where) {
  final starts = {
    for (final e in find
        .descendant(of: dialog, matching: find.byType(SelectableText))
        .evaluate())
      (e.renderObject! as RenderBox).localToGlobal(Offset.zero).dx.round(),
  };
  expect(starts, hasLength(1), reason: '$where: values begin at $starts');
}

/// A dialog's way out: a Close icon or a Close/Cancel/Done button.
void _expectClose(String where) {
  final ways = find.byWidgetPredicate((w) =>
      (w is IconButton && w.tooltip == 'Close') ||
      (w is Text &&
          const {'Close', 'Cancel', 'Done', 'Go back'}
              .contains(w.data?.trim())));
  expect(ways, findsAtLeastNWidgets(1), reason: '$where has no Close');
}

Widget _app(Widget body, {List<dynamic> overrides = const []}) =>
    ProviderScope(
      retry: (_, _) => null,
      overrides: [...overrides],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(cc, AppTheme.console),
          builder: consoleLookBuilder,
          home: Scaffold(body: body),
        ),
      ),
    );

/// A screen with one button that opens the dialog under test.
class _Opener extends ConsumerWidget {
  const _Opener(this.open);
  final Future<void> Function(BuildContext context, WidgetRef ref) open;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(staffSelfProvider);
    return Center(
      child: TextButton(
        onPressed: () => open(context, ref),
        child: const Text('open'),
      ),
    );
  }
}

Future<void> _openDialog(WidgetTester t) async {
  await _settle(t);
  await t.tap(find.text('open'));
  await _settle(t);
}

// ── Invented bookings ─────────────────────────────────────────────────

/// The clock the screens read: every booking below is dated from it.
final _now = runClock.toUtc();

const _sales = StaffMember(
  email: 'sales.desk@example.test',
  name: 'ZZ Sales Desk',
  department: Department.sales,
  perms: {'bookings.view': true, 'bookings.update': true},
  permsConfigured: true,
);

BookingComponent _flight(String id,
        {required DateTime at,
        String pnr = 'ZZPNR1',
        ComponentStatus status = ComponentStatus.confirmed,
        DateTime? limit,
        String tickets = ''}) =>
    BookingComponent(
      id: id,
      kind: 'flight',
      status: status,
      supplierName: 'ZZ Saudi Air',
      supplierRef: pnr,
      startAt: at,
      pax: 2,
      sellPkr: 185000,
      deadlines: [
        if (limit != null)
          BookingDeadline(kind: DeadlineKind.ticketing, at: limit),
      ],
      fields: {
        'airline': 'Saudia',
        'from': 'LHE',
        'to': 'JED',
        'flightNo': 'SV 123',
        if (tickets.isNotEmpty) 'ticketNumbers': tickets,
      },
    );

BookingComponent _hotel(String id,
        {required DateTime from,
        required DateTime to,
        String hotel = 'ZZ Dar Al Noor Hotel',
        String city = 'Makkah',
        ComponentStatus status = ComponentStatus.confirmed}) =>
    BookingComponent(
      id: id,
      kind: 'hotel',
      status: status,
      supplierName: hotel,
      supplierRef: status == ComponentStatus.confirmed ? 'ZZHCN-1001' : '',
      startAt: from,
      endAt: to,
      pax: 4,
      sellPkr: 240000,
      fields: {
        'hotelName': hotel,
        'city': city,
        'roomType': 'Quad',
        'rooms': 1,
        'adults': 4,
        'mealPlan': 'Breakfast',
      },
    );

BookingComponent _visa(String id,
        {ComponentStatus status = ComponentStatus.requested}) =>
    BookingComponent(
      id: id,
      kind: 'visa',
      status: status,
      supplierName: 'ZZ Visa Centre',
      pax: 2,
      sellPkr: 60000,
      fields: const {'visaType': 'Umrah', 'country': 'Saudi Arabia'},
    );

BookingComponent _transport(String id, {required DateTime at}) =>
    BookingComponent(
      id: id,
      kind: 'transport',
      status: ComponentStatus.confirmed,
      supplierName: 'ZZ Rayyan Transport',
      supplierRef: 'ZZT-5521',
      startAt: at,
      pax: 4,
      sellPkr: 35000,
      fields: const {
        'vehicle': 'GMC Yukon XL',
        'route': 'JED airport - Makkah hotel',
        'pax': '4',
        'pickupPoint': 'JED airport',
        'dropPoint': 'Makkah hotel',
      },
    );

const _pilgrims = [
  Pilgrim(
      name: 'ZZ Ahmed Test',
      passportNumber: 'ZZ0000001',
      passportExpiry: '2031-04-18',
      gender: 'Male',
      visa: PilgrimVisa.issued,
      ticket: PilgrimTicket.issued,
      room: 'Quad'),
  Pilgrim(
      name: 'ZZ Fatima Test',
      passportNumber: 'ZZ0000002',
      passportExpiry: '2030-01-02',
      gender: 'Female',
      visa: PilgrimVisa.applied),
  Pilgrim(name: 'ZZ Bilal Test', passportNumber: 'ZZ0000003'),
];

final _changes = [
  const TicketChange(
      id: 'r1',
      kind: TicketChangeKind.refund,
      passenger: 'ZZ Ahmed Test',
      farePkr: 185000,
      airlinePenaltyPkr: 25000,
      ourChargePkr: 5000),
  TicketChange(
      id: 'd1',
      kind: TicketChangeKind.dateChange,
      passenger: 'ZZ Fatima Test',
      farePkr: 12000,
      airlinePenaltyPkr: 15000,
      ourChargePkr: 3000,
      newDate: madeUpDate(24),
      settledAt: madeUpStamp(-2, 10),
      settledBy: 'sales.desk@example.test'),
];

ConfirmedBooking _bk(
  String number,
  String customer,
  List<BookingComponent> lines, {
  String invoice = '',
  BookingStage stage = BookingStage.confirmed,
  List<Pilgrim> pilgrims = const [],
  List<TicketChange> changes = const [],
  String notes = '',
  String assignedTo = '',
  String partyType = 'b2c',
}) =>
    ConfirmedBooking(
      number: number,
      customerName: customer,
      phone: '+92 300 0000000',
      email: 'customer@example.test',
      dept: 'sales',
      partyType: partyType,
      assignedTo: assignedTo,
      invoiceNumber: invoice,
      stage: stage,
      components: lines,
      pilgrims: pilgrims,
      ticketChanges: changes,
      notes: notes,
      createdBy: 'sales.desk@example.test',
      createdAt: _now.subtract(const Duration(days: 9)),
      confirmedAt: _now.subtract(const Duration(days: 8)),
      updatedAt: _now.subtract(const Duration(days: 1)),
    ).rollUp(now: _now);

DateTime _d(int days, [int hour = 5]) =>
    DateTime.utc(_now.year, _now.month, _now.day + days, hour);

/// The full Umrah group: every kind of line, travellers, a ticket
/// limit within the day, a refund waiting, a long note.
final _umrah = _bk(
  'MF-BKG-261213-123001',
  'ZZ Noor Travels',
  [
    _flight('c1',
        at: _d(12, 20),
        limit: _now.add(const Duration(hours: 20)),
        pnr: 'ZZPNR1'),
    _hotel('c2', from: _d(13), to: _d(18)),
    _hotel('c3',
        from: _d(18),
        to: _d(22),
        hotel: 'ZZ Madinah Oberoi',
        city: 'Madinah',
        status: ComponentStatus.requested),
    _visa('c4', status: ComponentStatus.confirmed),
    _transport('c5', at: _d(13, 1)),
  ],
  invoice: 'MF-INV-261214-0007',
  pilgrims: _pilgrims,
  changes: _changes,
  partyType: 'b2b',
  assignedTo: 'sales.desk@example.test',
  notes: 'Group leader wants the two Makkah rooms on the same floor; '
      'the second Madinah night is still to be confirmed by the hotel, '
      'and the airline has asked for the names in passport order.',
);

final _bookings = <ConfirmedBooking>[
  _umrah,
  _bk('MF-BKG-261215-123002', 'ZZ Ahmed Test',
      [
        _flight('c1',
            at: _d(3, 9),
            limit: _now.subtract(const Duration(hours: 13)),
            pnr: 'ZZPNR2'),
      ],
      invoice: 'MF-INV-261215-0008'),
  _bk('MF-BKG-261216-123003', 'ZZ Sara Test',
      [_visa('c1'), _hotel('c2', from: _d(20), to: _d(24))]),
  _bk(
      'MF-BKG-261217-123004',
      'ZZ Khan Family Trip',
      [
        _flight('c1', at: _d(30, 6), tickets: '065-0000000001'),
        _hotel('c2', from: _d(30), to: _d(35), city: 'Jeddah'),
      ],
      stage: BookingStage.confirmed),
  _bk('MF-BKG-261218-123005', 'ZZ Omar Test', [
    _transport('c1', at: _d(0, 9)),
  ]),
  _bk('MF-BKG-261210-123006', 'ZZ Hina Test',
      [_flight('c1', at: _d(-20, 6), tickets: '065-0000000002')],
      stage: BookingStage.completed, invoice: 'MF-INV-261210-0003'),
];

List<dynamic> _crmOverrides({StaffMember me = _sales}) => [
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
      staffListProvider.overrideWith((ref) => Stream.value([me, _sales])),
      confirmedBookingsProvider
          .overrideWith((ref) => Stream.value(_bookings)),
      invoicesProvider.overrideWith((ref) => Stream.value(<InvoiceDoc>[])),
      finTxnsProvider.overrideWith((ref) => Stream.value(<FinTxn>[])),
      partiesProvider.overrideWith((ref) => Stream.value(<Party>[])),
      docSettingsProvider.overrideWith((ref) => Stream.value(null)),
      costLinesWaitingProvider.overrideWith((ref) async => 0),
      bookingCostsProvider.overrideWith((ref) async => const {}),
      bookingProvider.overrideWith((ref, number) => Stream.value(
          _bookings.where((b) => b.number == number).firstOrNull)),
      bookingDocumentsProvider
          .overrideWith((ref, number) => Stream.value(_documents)),
      pilgrimWriterProvider.overrideWithValue(_PilgrimWriter()),
      ticketChangeWriterProvider.overrideWithValue(_ChangeWriter()),
      ticketIssuerProvider.overrideWithValue(_Issuer()),
      umrahVoucherSaverProvider.overrideWithValue((n, v) async {}),
      travellerListApiProvider.overrideWithValue(_TravellerApi()),
      travellerRegisterLoaderProvider
          .overrideWithValue(() async => _register),
      travellerFilePickerProvider.overrideWithValue(() async => null),
    ];

final _documents = [
  BookingDocument(
      id: 'd1',
      slot: 'passport',
      label: 'Passport copy',
      fileName: 'ZZ-ahmed-passport.pdf',
      mime: 'application/pdf',
      sizeBytes: 482000,
      uploadedBy: 'sales.desk@example.test',
      uploadedAt: _now.subtract(const Duration(days: 2))),
  BookingDocument(
      id: 'd2',
      slot: 'visa',
      label: 'Visa',
      fileName: 'ZZ-group-visa.pdf',
      mime: 'application/pdf',
      sizeBytes: 1200000,
      componentId: 'c4',
      uploadedBy: 'sales.desk@example.test',
      uploadedAt: _now.subtract(const Duration(days: 1))),
];

// ── Fakes ─────────────────────────────────────────────────────────────

class _PilgrimWriter implements PilgrimWriter {
  @override
  Future<void> save(String bookingNumber,
      {required List<Pilgrim> base, required List<Pilgrim> next}) async {}

  @override
  Future<int> importInto(String bookingNumber,
          {required List<Pilgrim> travellers,
          String componentId = '',
          String from = ''}) async =>
      travellers.length;
}

class _ChangeWriter implements TicketChangeWriter {
  @override
  Future<void> add(String n, TicketChange c) async {}
  @override
  Future<void> settle(String n, TicketChange c) async {}
  @override
  Future<void> remove(String n, TicketChange c) async {}
}

class _Issuer implements TicketIssuer {
  @override
  Future<void> issue(String bookingNumber, String componentId,
      {required String pnr, required String ticketNumbers}) async {}
}

const _cash = TravellerAccount(id: 'cash', name: 'Walk-in', type: 'cash');
const _agent =
    TravellerAccount(id: 'AG1', name: 'ZZ Noor Travels', type: 'agent');

const _listed = [
  ListedTraveller(
      id: 't1',
      name: 'ZZ Ahmed Test',
      passportNumber: 'ZZ0000001',
      passportExpiry: '2031-04-18',
      nationality: 'Pakistani',
      gender: 'Male',
      dateOfBirth: '1984-03-09',
      posted: [
        TravellerPosting(
            booking: 'MF-BKG-261213-123001',
            componentId: 'c1',
            service: 'Air ticket',
            invoice: 'MF-INV-261214-0007'),
      ]),
  ListedTraveller(
      id: 't2',
      name: 'ZZ Fatima Test',
      passportNumber: 'ZZ0000002',
      gender: 'Female'),
  ListedTraveller(id: 't3', name: 'ZZ Bilal Test'),
];

class _TravellerApi implements TravellerListApi {
  @override
  Future<List<TravellerAccount>> accounts() async => const [_cash, _agent];

  @override
  Future<List<ListedTraveller>> travellers(String accountId) async =>
      accountId == 'AG1' ? _listed : const [];

  @override
  Future<({int added, int skipped})> importRows(String accountId,
          {required String source, required List<TravellerDraft> rows}) async =>
      (added: rows.length, skipped: 0);

  @override
  Future<String> post(List<String> ids,
          {required String booking,
          String componentId = '',
          String service = ''}) async =>
      'MF-INV-261222-0001';

  @override
  Future<int> postUse(List<ListedTraveller> travellers,
          {String invoice = '',
          String booking = '',
          String service = '',
          String accountName = '',
          String accountType = ''}) async =>
      travellers.length;

  @override
  Future<({int removed, int kept})> remove(List<String> ids) async =>
      (removed: ids.length, kept: 0);
}

const _register = [
  RegisterTraveller(
      key: 'ZZ0000001',
      name: 'ZZ Ahmed Test',
      passportNumber: 'ZZ0000001',
      passportExpiry: '2031-04-18',
      dateOfBirth: '1984-03-09',
      nationality: 'Pakistani',
      gender: 'Male',
      account: 'ZZ Noor Travels',
      accountType: 'agent',
      services: ['Umrah visa', 'Air ticket'],
      invoices: ['MF-INV-261214-0007'],
      bookings: ['MF-BKG-261213-123001'],
      status: 'Invoiced'),
  RegisterTraveller(
      key: 'ZZ0000002',
      name: 'ZZ Fatima Test',
      passportNumber: 'ZZ0000002',
      gender: 'Female',
      account: 'ZZ Noor Travels',
      accountType: 'agent',
      services: ['Umrah visa'],
      status: 'Saved'),
  RegisterTraveller(
      key: 'ZZ0000003',
      name: 'ZZ Bilal Test',
      passportNumber: 'ZZ0000003',
      account: 'Walk-in',
      accountType: 'cash'),
];

Map<String, dynamic> _visaRow(String id, String name, String status,
        String label,
        {int? remaining,
        String remainingText = '',
        bool posted = true,
        String? departure,
        String? ret}) =>
    {
      'id': id,
      'posted': posted,
      'ref': 'MF-PST-$id',
      'invoice': 'MF-INV-$id',
      'postedAt': madeUpStamp(-21),
      'postedBy': 'ZZ Accounts',
      'agentId': 'AG1',
      'agentName': 'ZZ Noor Travels',
      'name': name,
      'passportNumber': 'ZZ000000$id',
      'visaType': 'Umrah',
      'departure': departure ?? madeUpDate(-12),
      'return': ret ?? madeUpDate(8),
      'plannedDays': 20,
      'remainingDays': remaining,
      'remaining': remainingText,
      'status': status,
      'statusLabel': label,
      'history': const [],
    };

class _VisaTravelApi implements VisaTravelApi {
  @override
  Future<VisaTravelReport> report() async => VisaTravelReport(
        rows: [
          VisaTraveller.fromMap(_visaRow('1', 'ZZ Ahmed Test', 'travelling',
              'Travel Started',
              remaining: 10, remainingText: '10 Days Remaining')),
          VisaTraveller.fromMap(_visaRow('2', 'ZZ Fatima Test', 'overdue',
              'Return Overdue',
              remaining: -3, remainingText: '3 Days Overdue')),
          VisaTraveller.fromMap(_visaRow(
              '3', 'ZZ Bilal Test', 'none', 'No Travel Dates',
              departure: '', ret: '')),
          VisaTraveller.fromMap(_visaRow(
              '4', 'ZZ Omar Test', 'reversed', 'Posting Reversed',
              posted: false)),
        ],
        today: madeUpDate(0),
        generatedAt: madeUpStamp(0),
        canEdit: true,
        canSeePosting: true,
      );

  @override
  Future<VisaTraveller> setDates(String id,
          {required String departure,
          required String returnDate,
          TravelSeen? seen,
          String reason = ''}) async =>
      VisaTraveller.fromMap(_visaRow(id, 'x', 'upcoming', 'Upcoming'));

  @override
  Future<DatesFilled> fillDates(List<String> ids,
          {required String departure, required String returnDate}) async =>
      (saved: const <VisaTraveller>[], kept: const <VisaTraveller>[],
        failed: const <({String id, String name, String reason})>[]);

  @override
  Future<VisaTraveller> confirmReturned(String id, String actual) async =>
      VisaTraveller.fromMap(_visaRow(id, 'x', 'returned', 'Returned'));

  @override
  Future<VisaTraveller> undoReturned(String id, String reason) async =>
      VisaTraveller.fromMap(_visaRow(id, 'x', 'overdue', 'Return Overdue'));
}

const _visas = [
  VisaCountry(
      slug: 'saudi-umrah',
      country: 'Saudi Arabia',
      visaType: 'Umrah visa',
      processingTime: '3 to 5 working days',
      stayLength: '90 days',
      requirements: ['Passport valid six months', 'Photograph', 'Form'],
      overview: 'For pilgrims travelling for Umrah.',
      popular: true,
      tiers: []),
  VisaCountry(
      slug: 'uae-tourist',
      country: 'United Arab Emirates',
      visaType: 'Tourist visa, 30 days',
      processingTime: '2 to 4 working days',
      stayLength: '30 days',
      requirements: ['Passport copy', 'Photograph'],
      overview: 'Single entry for tourism.',
      enabled: false),
];

final _groupTickets = [
  GroupTicket(
      id: 'g1',
      tripType: TripType.returnTrip,
      airline: 'Saudia',
      cabinClass: 'Economy',
      baggage: '2 x 23 kg',
      seatsTotal: 40,
      seatsAvailable: 12,
      costPrice: 150000,
      sellingPrice: 172000,
      status: 'filling',
      notes: 'Group fare, names by 28 Dec.',
      segments: [
        FlightSegment(
            airline: 'Saudia',
            flightNo: 'SV 723',
            fromCity: 'Lahore',
            toCity: 'Jeddah',
            departDate: madeUpDate(14),
            departTime: '20:30',
            arriveTime: '23:55'),
        FlightSegment(
            airline: 'Saudia',
            flightNo: 'SV 722',
            fromCity: 'Madinah',
            toCity: 'Lahore',
            departDate: madeUpDate(28),
            departTime: '02:10',
            arriveTime: '09:40'),
      ],
      createdAt: _now),
  GroupTicket(
      id: 'g2',
      tripType: TripType.oneWay,
      airline: 'PIA',
      seatsTotal: 20,
      seatsAvailable: 0,
      costPrice: 90000,
      sellingPrice: 98000,
      status: 'soldOut',
      segments: [
        FlightSegment(
            airline: 'PIA',
            flightNo: 'PK 759',
            fromCity: 'Islamabad',
            toCity: 'Jeddah',
            departDate: madeUpDate(42),
            departTime: '09:00',
            arriveTime: '12:30'),
      ],
      createdAt: _now),
];

Future<TravellerTimeline> _timeline(String key) async => (
      name: 'ZZ Ahmed Test',
      passportNumber: 'ZZ0000001',
      now: [
        (
          at: madeUpDate(-2),
          kind: 'visa',
          title: 'Visa issued',
          detail: 'Umrah, 20 days planned'
        ),
        (at: '', kind: 'travel', title: 'Travel starts 3 Jan', detail: ''),
      ],
      events: [
        (
          at: madeUpStamp(-8, 8),
          kind: 'import',
          title: 'Imported from the agent sheet',
          detail: 'visas-dec.xlsx, line 4'
        ),
        (
          at: madeUpStamp(-8, 11),
          kind: 'invoice',
          title: 'Invoiced to ZZ Noor Travels',
          detail: 'MF-INV-261214-0007 · Rs 45,000'
        ),
        (
          at: madeUpStamp(-4, 9),
          kind: 'payment',
          title: 'Paid in part',
          detail: 'Rs 30,000 received, Rs 15,000 open'
        ),
      ],
    );

// ── Tests ─────────────────────────────────────────────────────────────

void main() {
  setUpAll(() async {
    // A Firebase app that answers nothing: the screens build their
    // repositories from `FirebaseFirestore.instance`, and every stream
    // they read is overridden below.
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    // The detail's HISTORY panel listens to Firestore directly (no
    // provider to override): answer the query with an event channel
    // that never speaks, so the panel shows "Loading…" and nothing
    // throws.
    const codec = StandardMessageCodec();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMessageHandler(
        'dev.flutter.pigeon.cloud_firestore_platform_interface.'
        'FirebaseFirestoreHostApi.querySnapshot',
        (message) async =>
            codec.encodeMessage(<Object?>['polish/area3/query']));
    messenger.setMockStreamHandler(
        const EventChannel(
            'plugins.flutter.io/firebase_firestore/query/polish/area3/query'),
        MockStreamHandler.inline(onListen: (_, _) {}));
    await _loadFonts();
  });

  tearDownAll(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMessageHandler(
        'dev.flutter.pigeon.cloud_firestore_platform_interface.'
        'FirebaseFirestoreHostApi.querySnapshot',
        null);
    messenger.setMockStreamHandler(
        const EventChannel(
            'plugins.flutter.io/firebase_firestore/query/polish/area3/query'),
        null);
  });

  group('Booking CRM', () {
    for (final w in [1280.0, 390.0, 360.0]) {
      testWidgets('W $w: the list, needs attention and all bookings',
          (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        await t.pumpWidget(_app(const AdminBookingCrmSection(),
            overrides: _crmOverrides()));
        await _settle(t);
        await _shot(t, 'booking-crm', w);
        _clean(t, 'booking-crm attention $w');
        expect(find.textContaining('ZZ Noor Travels'), findsWidgets);
        // What needs doing: one thing is read in full, and of a list
        // that ends in dots the ticket limit is what is read first. It
        // is the one that loses the seats.
        final one = find.text('Ticketing time limit PASSED');
        expect(one, findsOneWidget);
        expect(_cut(one), isFalse, reason: 'needs doing cut at $w');
        expect(_begins('Ticketing time limit due · '), findsOneWidget,
            reason: 'the ticket limit is not read first at $w');
        // The hover carries the whole list only where there is a list:
        // the group with several problems has one, the single PASSED
        // limit does not.
        expect(
            find.byWidgetPredicate((x) =>
                x is Tooltip && (x.message ?? '').contains(' · ')),
            findsWidgets);
        expect(
            find.byWidgetPredicate((x) =>
                x is Tooltip && x.message == 'Ticketing time limit PASSED'),
            findsNothing);
        expect(_cut(find.text('CONFIRMED')), isFalse,
            reason: 'status pill cut at $w');
        if (w == 1280) {
          expect(_cut(find.text('Actions')), isFalse,
              reason: 'Actions header cut');
        }
        // Every number on the screen is whole, in both lenses: Inter's
        // digits differ in width, so one number fitting proves nothing.
        void numbersWhole(String lens) {
          var seen = 0;
          for (final b in _bookings) {
            final f = find.text(b.number);
            if (f.evaluate().isEmpty) continue;
            seen++;
            expect(_cut(f), isFalse, reason: '${b.number} cut ($lens, $w)');
          }
          expect(seen, greaterThan(0), reason: 'no numbers on $lens');
        }

        numbersWhole('attention');
        final all = find.textContaining('All bookings', findRichText: true);
        if (all.evaluate().isNotEmpty) {
          await t.ensureVisible(all.first);
          await t.tap(all.first);
          await _settle(t);
          await _shot(t, 'booking-crm-all', w);
          _clean(t, 'booking-crm all $w');
          numbersWhole('all bookings');
        }
      });
    }

    for (final w in [1280.0, 390.0, 360.0]) {
      testWidgets('W $w: the booking detail dialog', (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        await t.pumpWidget(_app(
            _Opener((c, ref) => showBookingDetail(c, _umrah.number)),
            overrides: _crmOverrides()));
        await _openDialog(t);
        await _shot(t, 'booking-detail', w);
        _clean(t, 'booking-detail $w');
        expect(find.textContaining('ZZ Noor Travels'), findsWidgets);
        _expectClose('booking-detail $w');
        expect(find.byTooltip('Edit this service'), findsWidgets);
        final name = find.text('Air ticket');
        expect(name, findsWidgets);
        expect(t.getSize(name.first).width, greaterThan(50),
            reason: 'service name squeezed at $w');
        // The tile is the door to the service editor; the flight has a
        // ticketing limit, so the editor shows a deadline row.
        final tile =
            find.ancestor(of: name.first, matching: find.byType(ListTile));
        t.widget<ListTile>(tile.first).onTap!();
        await _settle(t);
        await _shot(t, 'booking-service-editor', w);
        _clean(t, 'booking-service-editor $w');
        _expectClose('booking-service-editor $w');
        expect(find.byTooltip('Pick a date'), findsWidgets);
        expect(find.byTooltip('Remove deadline'), findsWidgets);
      });

      testWidgets('W $w: the booking detail for the owner, no invoice yet',
          (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        // The normal state of a new booking, read by the login that
        // also sees costing: the MONEY sentence and the DOCUMENTS
        // header have to share a 290 px dialog with their buttons.
        final b = _bookings[2];
        expect(b.invoiceNumber, isEmpty);
        await t.pumpWidget(_app(
            _Opener((c, ref) => showBookingDetail(c, b.number)),
            overrides: _crmOverrides(me: opsOwner)));
        await _openDialog(t);
        await _shot(t, 'booking-detail-owner', w);
        _clean(t, 'booking-detail-owner $w');
        _expectClose('booking-detail-owner $w');
        final sentence = find.textContaining('No invoice raised yet');
        expect(sentence, findsOneWidget);
        expect(t.getSize(sentence).width, greaterThan(150),
            reason: 'the MONEY sentence is squeezed at $w');
        expect(find.text('Raise customer invoice'), findsOneWidget);
        expect(find.text('DOCUMENTS'), findsOneWidget);
        expect(find.textContaining(RegExp(r'^Pass all \d+$')), findsOneWidget,
            reason: 'the DOCUMENTS header keeps its Pass all');
      });
    }

    for (final w in [1280.0, 390.0, 360.0]) {
      testWidgets('W $w: the quick-add form', (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        await t.pumpWidget(_app(
            _Opener((c, ref) => showNewBooking(c, ref,
                prefill: const BookingPrefill(customerName: 'ZZ Ahmed Test'))),
            overrides: _crmOverrides()));
        await _openDialog(t);
        await _shot(t, 'booking-quick-add', w);
        _clean(t, 'booking-quick-add $w');
        _expectClose('booking-quick-add $w');
        expect(find.byTooltip('Close'), findsOneWidget);
        expect(_cut(find.text('B2C · Customer')), isFalse,
            reason: 'segment label cut at $w');
      });
    }

    // On a phone the boxes read "Dep/arts" and "Retu/rns" and no date at
    // all, and the desk could not see what it was about to save.
    for (final w in [360.0, 390.0, 430.0, 440.0, 700.0, 1280.0]) {
      testWidgets('W $w: the two dates picked in Add booking are read whole',
          (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        await t.pumpWidget(_app(
            _Opener((c, ref) => showNewBooking(c, ref,
                prefill: const BookingPrefill(customerName: 'ZZ Ahmed Test'))),
            overrides: _crmOverrides()));
        await _openDialog(t);
        final window = t.getRect(find
            .descendant(
                of: find.byType(AlertDialog), matching: find.byType(Material))
            .first);
        if (w < 600) {
          // The window stands where the console puts it.
          expect(window.left, 10);
          expect(window.right, w - 10);
        }
        for (var i = 0; i < 2; i++) {
          final pick = find.byTooltip('Pick date').at(i);
          await t.ensureVisible(pick);
          await _settle(t);
          await t.tap(pick);
          await _settle(t);
          for (final step in ['the day', 'the hour']) {
            expect(find.text('OK'), findsOneWidget, reason: '$step at $w');
            await t.tap(find.text('OK'));
            await _settle(t);
          }
        }
        final dates = find.textContaining(
            RegExp(r'^\d\d/\d\d/\d{4} \d\d:\d\d$'));
        expect(dates, findsNWidgets(2));
        for (var i = 0; i < 2; i++) {
          final date = t.getRect(dates.at(i));
          expect(date.height, lessThan(24), reason: 'one line, date $i at $w');
          expect(date.right,
              lessThan(t.getRect(find.byTooltip('Clear date').at(i)).left),
              reason: 'date $i under its buttons at $w');
          expect(t.getRect(find.byTooltip('Pick date').at(i)).right,
              lessThan(window.right - 24),
              reason: 'the calendar of date $i is out of the form at $w');
        }
        if (w < 600) {
          // "Sup…" was all a phone showed of the supplier.
          expect(t.getSize(find.byType(VendorField)).width, greaterThan(240),
              reason: 'the supplier box at $w');
        }
        for (final label in [
          'Departs', 'Returns', 'B2C · Customer', 'B2B · Travel agent', //
        ]) {
          expect(_broken(t, find.text(label)), isFalse,
              reason: 'a word of "$label" is broken at $w');
        }
        await _shot(t, 'booking-quick-add-dates', w);
        _clean(t, 'booking-quick-add-dates $w');
      });
    }

    for (final w in [1280.0, 390.0]) {

      testWidgets('W $w: the calendar', (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        await t.pumpWidget(_app(
            BookingCalendar(bookings: _bookings, onAddBooking: () {}),
            overrides: _crmOverrides()));
        await _settle(t);
        await _shot(t, 'booking-calendar', w);
        _clean(t, 'booking-calendar $w');
      });

      testWidgets('W $w: departures', (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        await t.pumpWidget(_app(
            _Opener((c, ref) => showBookingDepartures(c)),
            overrides: _crmOverrides()));
        await _openDialog(t);
        await _shot(t, 'booking-departures', w);
        _clean(t, 'booking-departures $w');
        _expectClose('booking-departures $w');
      });

      testWidgets('W $w: the reports dialog', (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        await t.pumpWidget(_app(_Opener((c, ref) => showBookingReports(c)),
            overrides: _crmOverrides()));
        await _openDialog(t);
        await _shot(t, 'booking-reports', w);
        _clean(t, 'booking-reports $w');
        _expectClose('booking-reports $w');
      });

      testWidgets('W $w: the documents panel', (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        await t.pumpWidget(_app(
            SingleChildScrollView(
                child: BookingDocumentsPanel(booking: _umrah, canManage: true)),
            overrides: _crmOverrides()));
        await _settle(t);
        await _shot(t, 'booking-documents', w);
        _clean(t, 'booking-documents $w');
        expect(find.textContaining('Passport'), findsWidgets);
      });

      testWidgets('W $w: the missing travel dates banner', (t) async {
        _watch();
        _window(t, w, 400);
        await t.pumpWidget(_app(Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            MissingTravelDatesBanner(
                count: 45,
                message: '45 posted visas have no travelling dates yet. '
                    'Add the departure and return so the tracker can '
                    'count the days.',
                actionLabel: 'Open the report',
                onAction: () {}),
            const SizedBox(height: 12),
            const Row(children: [
              MissingTravelDatesBadge(),
              SizedBox(width: 8),
              MissingTravelDatesBadge(incomplete: true),
            ]),
          ]),
        )));
        await _settle(t);
        await _shot(t, 'missing-dates-banner', w);
        _clean(t, 'missing-dates-banner $w');
        // The sentence beside the button was one syllable to a line.
        expect(
            t.getSize(find.textContaining('45 posted visas have')).width,
            greaterThan(180),
            reason: 'the sentence is squeezed at $w');
      });
    }
  });

  // The owner's order for the Posting Center: the same alert as one slim
  // row. Its button drops under the words only on a phone.
  testWidgets('the slim travel dates banner is one row from 480 px up',
      (t) async {
    _watch();
    for (final w in [320.0, 360.0, 480.0, 560.0, 600.0, 700.0, 1280.0]) {
      _window(t, w, 400);
      await t.pumpWidget(_app(Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          MissingTravelDatesBanner(
              count: 45,
              message: 'posted visas have NO TRAVEL DATES — click a traveller '
                  'and add the dates in Edit.',
              actionLabel: 'See Posted',
              compact: true,
              onAction: () {}),
        ]),
      )));
      await _settle(t);
      final words = t.getRect(find.textContaining('NO TRAVEL DATES'));
      final button = t.getRect(find.text('See Posted'));
      if (w < 400) {
        expect(button.top, greaterThan(words.bottom), reason: 'at $w');
      } else {
        expect(button.left, greaterThan(words.right), reason: 'at $w');
      }
      expect(words.width, greaterThan(170), reason: 'at $w');
      _clean(t, 'slim banner $w');
    }
  });

  group('Travellers', () {
    for (final w in [1280.0, 390.0]) {
      testWidgets('W $w: the Traveller Register', (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        await t.pumpWidget(_app(
            _Opener((c, ref) => showTravellerRegister(c, canManage: true)),
            overrides: _crmOverrides()));
        await _openDialog(t);
        await _shot(t, 'traveller-register', w);
        _clean(t, 'traveller-register $w');
        expect(find.textContaining('ZZ Ahmed Test'), findsWidgets);
        _expectClose('traveller-register $w');
        final where = find.textContaining('Male · ZZ Noor Travels');
        expect(where, findsOneWidget);
        expect(_cut(where), isFalse, reason: 'register line cut at $w');
      });

      testWidgets('W $w: the traveller lists', (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        await t.pumpWidget(_app(
            _Opener((c, ref) => showTravellerLists(c, canManage: true)),
            overrides: _crmOverrides()));
        await _openDialog(t);
        final agent = find.textContaining('ZZ Noor Travels');
        if (agent.evaluate().isNotEmpty) {
          await t.tap(agent.first);
          await _settle(t);
        }
        await _shot(t, 'traveller-lists', w);
        _clean(t, 'traveller-lists $w');
        _expectClose('traveller-lists $w');
      });

      testWidgets('W $w: the pilgrims panel and its editor', (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        await t.pumpWidget(_app(
            SingleChildScrollView(
                child: PilgrimsPanel(
                    booking: _umrah, canManage: true, now: _now, onBill: () {})),
            overrides: _crmOverrides()));
        await _settle(t);
        await _shot(t, 'pilgrims-panel', w);
        _clean(t, 'pilgrims-panel $w');
        expect(find.textContaining('ZZ Ahmed Test'), findsWidgets);
        final edit = find.byKey(const ValueKey('pilgrims-edit'));
        if (edit.evaluate().isNotEmpty) {
          await t.ensureVisible(edit);
          await t.tap(edit);
          await _settle(t);
          await _shot(t, 'pilgrims-editor', w);
          _clean(t, 'pilgrims-editor $w');
          _expectClose('pilgrims-editor $w');
        }
      });

      testWidgets('W $w: a traveller timeline', (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        await t.pumpWidget(_app(
            _Opener((c, ref) => showTravellerTimeline(c,
                travellerKey: 'ZZ0000001',
                name: 'ZZ Ahmed Test',
                load: _timeline)),
            overrides: _crmOverrides()));
        await _openDialog(t);
        await _shot(t, 'traveller-timeline', w);
        _clean(t, 'traveller-timeline $w');
        expect(find.textContaining('Invoiced to ZZ Noor Travels'),
            findsWidgets);
        _expectClose('traveller-timeline $w');
      });
    }
  });

  group('Visas', () {
    for (final w in [1280.0, 390.0]) {
      testWidgets('W $w: visa tracking and the visa editor', (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        await t.pumpWidget(_app(const AdminVisasScreen(), overrides: [
          ..._crmOverrides(me: opsOwner),
          visaProductsProvider.overrideWith((ref) => Stream.value(_visas)),
        ]));
        await _settle(t);
        await _shot(t, 'visa-tracking', w);
        _clean(t, 'visa-tracking $w');
        expect(find.textContaining('Saudi Arabia'), findsWidgets);
        // The row's three buttons had left a long country name no room on
        // a phone ("Unit…").
        expect(_cut(find.text('United Arab Emirates')), isFalse,
            reason: 'country cut at $w');
        expect(
            t
                .renderObject<RenderBox>(find
                    .ancestor(
                        of: find.text('United Arab Emirates'),
                        matching: find.byType(Wrap))
                    .first)
                .constraints
                .maxWidth,
            greaterThan(150),
            reason: 'the country has no room at $w');
        final add = find.text('New Visa');
        if (add.evaluate().isNotEmpty) {
          await t.ensureVisible(add.first);
          // The editor's switch rows sit on their own Material: with
          // the ink report counted, none may come from them.
          _errors.clear();
          _ignoreInk = false;
          await t.tap(add.first);
          await _settle(t);
          expect(_errors.where((e) => e.contains('SwitchListTile')), isEmpty,
              reason: 'the visa editor swallows its switches\' ink');
          _ignoreInk = true;
          _errors.removeWhere((e) => e.startsWith('ListTile background'));
          await _shot(t, 'visa-editor', w);
          _clean(t, 'visa-editor $w');
          _expectClose('visa-editor $w');
        }
      });

      testWidgets('W $w: visa travel tracking and a traveller', (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        await t.pumpWidget(_app(const VisaTravelReportScreen(), overrides: [
          ..._crmOverrides(me: opsOwner),
          visaTravelApiProvider.overrideWithValue(_VisaTravelApi()),
        ]));
        await _settle(t);
        await _shot(t, 'visa-travel-tracking', w);
        _clean(t, 'visa-travel-tracking $w');
        expect(find.textContaining('ZZ '), findsWidgets);
        expect(_cut(find.text('Visa Travel & Return Tracking')), isFalse,
            reason: 'title cut at $w');
        expect(_cut(find.text('Returning within 7 days')), isFalse,
            reason: 'card label cut at $w');
        final sentence = find.textContaining('NO TRAVEL DATES').first;
        expect(sentence, findsOneWidget);
        expect(t.getSize(sentence).width, greaterThan(180),
            reason: 'the alert sentence is squeezed at $w');
        final row = find.byKey(const ValueKey('travel-row-2'));
        if (row.evaluate().isNotEmpty) {
          // The rows are built as the list scrolls; on a phone a tap
          // at the row's centre can land below the viewport. The row's
          // own tap handler is what a finger reaches.
          t.widget<InkWell>(row).onTap!();
          await _settle(t);
          expect(find.byType(AlertDialog), findsOneWidget);
          await _shot(t, 'visa-travel-traveller', w);
          _clean(t, 'visa-travel-traveller $w');
          _expectClose('visa-travel-traveller $w');
        }
      });
    }
  });

  group('Operations', () {
    List<dynamic> ops(FakeOpsWriter fake, DateTime clock, StaffMember me) => [
          staffSelfProvider.overrideWith((ref) => Stream.value(me)),
          staffListProvider.overrideWith((ref) => Stream.value(sampleStaff())),
          confirmedBookingsProvider.overrideWith((ref) => fake.bookings),
          opsRangeBookingsProvider.overrideWith(
              (ref, key) => fake.bookings.map((l) => OpsRangeResult(l))),
          transportDriversProvider.overrideWith((ref) => fake.savedDrivers),
          opsClockProvider.overrideWithValue(() => clock),
          opsWriterProvider.overrideWithValue(fake),
        ];

    for (final w in [1280.0, 390.0, 360.0]) {
      testWidgets('W $w: transport dispatch, a trip and the drivers',
          (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        final fake =
            FakeOpsWriter(sampleTransportDay(kTransportNow), clock: () => kTransportNow);
        fake.drivers = [...sampleSavedDrivers];
        await t.pumpWidget(_app(const TransportDispatchSection(),
            overrides: ops(fake, kTransportNow, opsOwner)));
        await _settle(t);
        await _shot(t, 'transport-dispatch', w);
        _clean(t, 'transport-dispatch $w');
        final card = find.byKey(const ValueKey('card-$kUrgentTrip'));
        if (card.evaluate().isNotEmpty) {
          final number = find.descendant(
              of: card, matching: find.text(kUrgentTrip.split('#').first));
          await t.ensureVisible(number);
          await t.tap(number);
          await _settle(t);
          expect(find.byType(TripDialog), findsOneWidget);
          await _shot(t, 'transport-trip', w);
          _clean(t, 'transport-trip $w');
          _oneColumn(find.byType(TripDialog), 'transport-trip $w');
          _expectClose('transport-trip $w');
          await t.tap(find.descendant(
              of: find.byType(TripDialog),
              matching: find.byWidgetPredicate((x) =>
                  (x is IconButton && x.tooltip == 'Close') ||
                  (x is Text && x.data == 'Close'))).first);
          await _settle(t);
        }
        if (w == 390) {
          await t.tap(find.text('Calendar'));
          await _settle(t);
          final lane = find.byKey(const ValueKey('timeline-lane-No driver'));
          await t.ensureVisible(lane);
          await t.tap(lane);
          await _settle(t);
          expect(find.text('No driver · 3 trips'), findsOneWidget);
          await _shot(t, 'transport-lane-sheet', w);
          _clean(t, 'transport-lane-sheet $w');
          expect(find.byTooltip('Close'), findsOneWidget,
              reason: 'the lane sheet has no Close');
          await t.tap(find.byTooltip('Close'));
          await _settle(t);
          expect(find.text('No driver · 3 trips'), findsNothing);
          await t.tap(find.text('Board'));
          await _settle(t);
        }
        if (w == 1280 || w == 390) {
          final manage = find.text('Manage drivers');
          if (manage.evaluate().isNotEmpty) {
            await t.ensureVisible(manage.first);
            await t.tap(manage.first);
            await _settle(t);
            await _shot(t, 'transport-drivers', w);
            _clean(t, 'transport-drivers $w');
            _expectClose('transport-drivers $w');
          }
        }
      });

      testWidgets('W $w: hotel check-ins and a stay', (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        final fake =
            FakeOpsWriter(sampleHotelDay(kHotelNow), clock: () => kHotelNow);
        await t.pumpWidget(_app(const HotelCheckinsSection(),
            overrides: ops(fake, kHotelNow, hotelsDesk)));
        await _settle(t);
        await _shot(t, 'hotel-checkins', w);
        _clean(t, 'hotel-checkins $w');
        const key = 'MF-BKG-261201-123481#c1';
        final row = find.byKey(const ValueKey(key));
        if (row.evaluate().isNotEmpty) {
          final guest = find.descendant(
              of: row,
              matching: find.byWidgetPredicate((x) =>
                  x is Text &&
                  x.style?.fontWeight == FontWeight.w600 &&
                  (x.data ?? '').isNotEmpty));
          await t.ensureVisible(guest.first);
          await t.tap(guest.first);
          await _settle(t);
          expect(find.byType(StayDialog), findsOneWidget);
          await _shot(t, 'hotel-stay', w);
          _clean(t, 'hotel-stay $w');
          _oneColumn(find.byType(StayDialog), 'hotel-stay $w');
          _expectClose('hotel-stay $w');
        }
      });
    }
  });

  group('Ticketing', () {
    for (final w in [1280.0, 390.0, 360.0]) {
      testWidgets('W $w: group tickets and the editor', (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        await t.pumpWidget(_app(const AdminGroupTicketsSection(), overrides: [
          ..._crmOverrides(me: opsOwner),
          groupTicketsProvider.overrideWith((ref) => Stream.value(_groupTickets)),
        ]));
        await _settle(t);
        await _shot(t, 'group-tickets', w);
        _clean(t, 'group-tickets $w');
        expect(find.textContaining('Lahore'), findsWidgets);
        final add = find.text('New Group Ticket');
        if (add.evaluate().isNotEmpty) {
          await t.ensureVisible(add.first);
          await t.tap(add.first);
          await _settle(t);
          await _shot(t, 'group-ticket-editor', w);
          _clean(t, 'group-ticket-editor $w');
          _expectClose('group-ticket-editor $w');
        }
      });
    }

    for (final w in [1280.0, 390.0]) {
      testWidgets('W $w: mark issued', (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        await t.pumpWidget(_app(
            _Opener((c, ref) => showDialog<void>(
                context: c,
                builder: (_) => TicketIssueDialog(
                    booking: _umrah, component: _umrah.components.first))),
            overrides: _crmOverrides()));
        await _openDialog(t);
        await _shot(t, 'ticket-issue', w);
        _clean(t, 'ticket-issue $w');
        _expectClose('ticket-issue $w');
      });

      testWidgets('W $w: ticket changes and the editor', (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        await t.pumpWidget(_app(
            SingleChildScrollView(
                child: TicketChangesPanel(booking: _umrah, canManage: true)),
            overrides: _crmOverrides()));
        await _settle(t);
        await _shot(t, 'ticket-changes', w);
        _clean(t, 'ticket-changes $w');
        expect(find.textContaining('ZZ Ahmed Test'), findsWidgets);
        final add = find.textContaining('Record');
        if (add.evaluate().isNotEmpty) {
          await t.ensureVisible(add.first);
          await t.tap(add.first);
          await _settle(t);
          await _shot(t, 'ticket-change-editor', w);
          _clean(t, 'ticket-change-editor $w');
          _expectClose('ticket-change-editor $w');
        }
      });

      testWidgets('W $w: the Umrah voucher', (t) async {
        _watch();
        _window(t, w, w > 600 ? 900 : 1400);
        await t.pumpWidget(_app(
            _Opener((c, ref) => showUmrahVoucher(c, _umrah, canSave: true)),
            overrides: _crmOverrides()));
        await _openDialog(t);
        await _shot(t, 'umrah-voucher', w);
        _clean(t, 'umrah-voucher $w');
        _expectClose('umrah-voucher $w');
      });
    }
  });
}
