import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/pilgrims.dart';
import 'package:mavensfly/data/models/rate_table.dart';
import 'package:mavensfly/data/rate_table_repo.dart';
import 'package:mavensfly/data/repositories.dart' show paymentSettingsProvider;
import 'package:mavensfly/data/service_entry_types.dart';
import 'package:mavensfly/data/traveller_lists.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/pilgrims_panel.dart';
import 'package:mavensfly/features/admin/service_entry_dialog.dart';
import 'package:mavensfly/features/admin/traveller_register.dart';

import '../../test/traveller_register_fixtures.dart';

/// Pictures of the Traveller Register on invoices for the owner (made-up
/// travellers and agents). Run:
///   `OUT=dir flutter test --no-pub tool/shots/traveller_shot_test.dart`
final _out = Platform.environment['OUT'] ?? 'build/shots';

Future<void> _fonts() async {
  const weights = {
    'Regular': 400,
    'Medium': 500,
    'SemiBold': 600,
    'Bold': 700,
    'ExtraBold': 800,
  };
  for (final e in weights.entries) {
    final file = File('assets/google_fonts/Inter-${e.key}.ttf');
    final bytes = file.readAsBytesSync();
    for (final name in ['Inter_${e.value}', 'Inter', if (e.value == 400) 'Roboto']) {
      final l = FontLoader(name)..addFont(Future.value(ByteData.view(bytes.buffer)));
      await l.load();
    }
  }
  final icons = File(
      '/root/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  final l = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.view(icons.readAsBytesSync().buffer)));
  await l.load();
}

const _visaDesk = StaffMember(
  email: 'visa.desk@example.test',
  name: 'Usman Tariq',
  department: Department.visas,
  enabled: true,
  perms: {'invoices.view': true, 'invoices.create': true, 'invoices.edit': true},
  permsConfigured: true,
);

/// Freed again: the invoice was cancelled.
const _zainab = RegisterTraveller(
  key: 'P:AB1000006',
  name: 'Zainab Iqbal',
  passportNumber: 'AB1000006',
  account: 'Karwan Travels',
  accountType: 'agent',
  services: ['Visa'],
  status: 'Cancelled or Reversed',
  records: [
    RegisterRecord(
        ref: 'row:r6',
        source: 'sheet',
        service: 'Visa',
        serviceKey: 'visa',
        account: 'Karwan Travels',
        accountType: 'agent',
        agentCode: 'AG-0007',
        state: 'Cancelled or Reversed',
        invoice: 'MF-INV-20261211-0002',
        reason: 'Invoice cancelled',
        at: '2026-12-13T09:05:00Z'),
  ],
);

/// Posted to a walk-in (B2C) customer.
const _usman = RegisterTraveller(
  key: 'P:AB1000007',
  name: 'Usman Ghani',
  passportNumber: 'AB1000007',
  account: 'Usman Ghani',
  accountType: 'customer',
  services: ['Visa'],
  status: 'Posted to B2C Customer',
  records: [
    RegisterRecord(
        ref: 'list:l7',
        source: 'list',
        service: 'Visa',
        serviceKey: 'visa',
        account: 'Usman Ghani',
        accountType: 'customer',
        state: 'Posted to B2C Customer',
        invoice: 'MF-INV-20261214-0011',
        partyName: 'Usman Ghani',
        partyType: 'customer',
        postedAt: '2026-12-14T10:20:00Z',
        // Posted from the editor: quoted by its invoice number, which the
        // server sends; only a Posting Center posting has an MF-PST ref.
        at: '2026-12-14T10:20:00Z'),
  ],
);

final _register = FakeRegister([kAli, kSara, kBilal, kHina, _zainab, _usman, kOmar]);
final _frame = GlobalKey();

Future<ProviderContainer> _app(WidgetTester t, Size size,
    Future<void> Function(BuildContext, ProviderContainer) home) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
  final container = ProviderContainer(overrides: [
    staffSelfProvider.overrideWith((ref) => Stream.value(_visaDesk)),
    partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
    docSettingsProvider.overrideWith((ref) => Stream.value(null)),
    paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
    travellerRegisterLoaderProvider.overrideWithValue(_register.call),
    invoicesProvider.overrideWith((ref) => Stream.value(const <InvoiceDoc>[])),
    rateTableProvider.overrideWith((ref) => Stream.value(RateTable.empty)),
    entryTypeBookProvider
        .overrideWith((ref) => Stream.value(const EntryTypeBook())),
  ]);
  addTearDown(container.dispose);
  container.listen(staffSelfProvider, (_, _) {});
  await t.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: RepaintBoundary(
      key: _frame,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(cc, AppTheme.console),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => home(context, container),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  ));
  await GoogleFonts.pendingFonts();
  await t.pump();
  await t.tap(find.text('open'));
  await _settle(t);
  return container;
}

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pump();
}

Future<void> _editor(WidgetTester t, {Size size = const Size(1440, 1100)}) =>
    _app(
        t,
        size,
        (c, container) => showInvoiceEditor(c, container,
            partyType: 'b2b',
            prefillDept: 'visas',
            prefillName: 'Al Noor Travels',
            prefillAgency: 'Al Noor Travels'));

Future<void> _shoot(WidgetTester t, String name) async {
  await t.pump(const Duration(milliseconds: 600));
  final b = _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await b.toImage(pixelRatio: 1.25);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory(_out).createSync(recursive: true);
    File('$_out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> _tapKey(WidgetTester t, String key) async {
  final f = find.byKey(ValueKey(key));
  await t.ensureVisible(f.first);
  await t.tap(f.first);
  await _settle(t);
}

Future<void> _search(WidgetTester t, String q) async {
  await t.enterText(find.byKey(const ValueKey('register-search')), q);
  await t.pump(const Duration(milliseconds: 350));
  await _settle(t);
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await _fonts();
  });

  testWidgets('1 the picker: search by passport, status beside each',
      (t) async {
    await _editor(t);
    await _tapKey(t, 'invoice-choose-travellers');
    await _search(t, 'AB10000');
    await t.tap(find.byKey(const ValueKey('register-row-P:AB1000001')));
    await t.tap(find.byKey(const ValueKey('register-row-P:AB1000002')));
    await t.pump();
    // The list scrolled to its end, so the last traveller is whole.
    final list = find.descendant(
        of: find.byKey(const ValueKey('traveller-register')),
        matching: find.byType(Scrollable)).last;
    await t.drag(list, const Offset(0, -600));
    await _settle(t);
    await _shoot(t, 'trav-after-1-pick-once');
  });

  testWidgets('2 lines reuse the travellers chosen once', (t) async {
    await _editor(t, size: const Size(1440, 1500));
    await _tapKey(t, 'invoice-choose-travellers');
    await t.tap(find.byKey(const ValueKey('register-row-P:AB1000001')));
    await t.tap(find.byKey(const ValueKey('register-row-P:AB1000002')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('register-use')));
    await _settle(t);
    // The console's own step: one priced line each, the sheet's amount
    // offered (Rs 45,000), asked once.
    await t.tap(find.byKey(const ValueKey('traveller-line-add')));
    await _settle(t);
    // Two more lines by hand: Add line asks for nobody.
    for (final (what, price) in [
      ('Ziyarat tour, Makkah and Madinah', '12000'),
      ('Airport transfer, Jeddah to Makkah', '9000'),
    ]) {
      await t.ensureVisible(find.text('Add line'));
      await t.tap(find.text('Add line'));
      await _settle(t);
      final boxes = find.byWidgetPredicate((w) =>
          w is TextField &&
          RegExp(r'^Item \d+ description$')
              .hasMatch(w.decoration?.labelText ?? ''));
      await t.enterText(boxes.last, what);
      final prices = find.byWidgetPredicate(
          (w) => w is TextField && (w.decoration?.hintText ?? '') == 'e.g. 250,000');
      await t.enterText(prices.last, price);
      await _settle(t);
    }
    await t.ensureVisible(find.byKey(const ValueKey('line-travellers-0')));
    await t.drag(find.byType(Scrollable).last, const Offset(0, 300));
    await _settle(t);
    await _shoot(t, 'trav-after-2-lines-reuse');
  });

  testWidgets('3 a traveller on another invoice: named, cannot be ticked',
      (t) async {
    await _editor(t);
    await _tapKey(t, 'invoice-choose-travellers');
    await _search(t, 'Karwan');
    await t.tap(find.byKey(const ValueKey('register-row-P:AB1000004')));
    await t.pump();
    await _shoot(t, 'trav-after-3-held-warning');
  });

  testWidgets('4 the register: posted to the agent, with date and reference',
      (t) async {
    await _app(
        t,
        const Size(1440, 900),
        (c, _) => showDialog<void>(
            context: c, builder: (_) => const TravellerRegisterDialog()));
    await _shoot(t, 'trav-after-4-register-posted');
  });

  testWidgets('5 the picker on a phone (390 x 844)', (t) async {
    await _editor(t, size: const Size(390, 844));
    await _tapKey(t, 'invoice-choose-travellers');
    await _search(t, 'Karwan');
    await _shoot(t, 'trav-after-5-picker-phone');
  });

  testWidgets('6 a line narrowed with "Only", and one traveller for one line',
      (t) async {
    await _editor(t, size: const Size(1440, 1300));
    await _tapKey(t, 'invoice-choose-travellers');
    await t.tap(find.byKey(const ValueKey('register-row-P:AB1000001')));
    await t.tap(find.byKey(const ValueKey('register-row-P:AB1000002')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('register-use')));
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('traveller-line-add')));
    await _settle(t);
    for (final (what, price) in [
      ('Ziyarat tour, Makkah and Madinah', '12000'),
      ('Hotel · Makkah · 4 nights', '60000'),
    ]) {
      await t.ensureVisible(find.text('Add line'));
      await t.tap(find.text('Add line'));
      await _settle(t);
      final boxes = find.byWidgetPredicate((w) =>
          w is TextField &&
          RegExp(r'^Item \d+ description$')
              .hasMatch(w.decoration?.labelText ?? ''));
      await t.enterText(boxes.last, what);
      final prices = find.byWidgetPredicate(
          (w) => w is TextField && (w.decoration?.hintText ?? '') == 'e.g. 250,000');
      await t.enterText(prices.last, price);
      await _settle(t);
    }
    // The hotel line: Omar for that line only.
    await t.ensureVisible(find.byKey(const ValueKey('line-travellers-3')));
    await t.tap(find.byKey(const ValueKey('line-travellers-3')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('line-traveller-another')).last);
    await _settle(t);
    await _search(t, 'Omar');
    await t.tap(find.byKey(const ValueKey('register-row-L:l9')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('register-use')));
    await _settle(t);
    await t.ensureVisible(find.byKey(const ValueKey('line-travellers-0')));
    await t.drag(find.byType(Scrollable).last, const Offset(0, 300));
    await _settle(t);
    await _shoot(t, 'trav-after-6a-one-line-only');
    // The Ziyarat line opened to show "Only" beside each name.
    await t.ensureVisible(find.byKey(const ValueKey('line-travellers-2')));
    await t.tap(find.byKey(const ValueKey('line-travellers-2')));
    await t.pumpAndSettle();
    await _shoot(t, 'trav-after-6b-only-button');
  });

  testWidgets('7 Booking CRM: the traveller list picks from the one register',
      (t) async {
    final b = ConfirmedBooking(
        number: 'MF-BKG-261219-104500',
        customerName: 'Al Noor Travels',
        components: const [BookingComponent(id: 'c1', kind: 'umrah')],
        pilgrims: const [Pilgrim(name: 'Sara Raza', passportNumber: 'AB1000002')]);
    await _app(
        t,
        const Size(1440, 1000),
        (c, _) => showDialog<void>(
            context: c, builder: (_) => PilgrimsEditor(booking: b)));
    await _tapKey(t, 'pilgrims-from-register');
    await _search(t, 'AB10000');
    await t.tap(find.byKey(const ValueKey('register-row-P:AB1000001')));
    await t.pump();
    await _shoot(t, 'trav-after-7a-booking-picker');
    await t.tap(find.byKey(const ValueKey('register-use')));
    await _settle(t);
    await _shoot(t, 'trav-after-7b-booking-list');
  });

  testWidgets('8 Posting Center > Add entry: the passenger from the register',
      (t) async {
    await _app(
        t,
        const Size(1440, 1300),
        (c, _) => showDialog<void>(
            context: c,
            builder: (_) =>
                const ServiceEntryDialog(initialService: 'tour', airports: [])));
    await _tapKey(t, 'entry-pick-traveller');
    await _search(t, 'Ali');
    await t.tap(find.byKey(const ValueKey('register-row-P:AB1000001')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('register-use')));
    await _settle(t);
    await t.enterText(find.byKey(const ValueKey('entry-destination')), 'Baku');
    await t.enterText(find.byKey(const ValueKey('entry-amount')), '100000');
    await _settle(t);
    await _shoot(t, 'trav-after-8-entry-passenger');
  });
}
