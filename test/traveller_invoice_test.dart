// Billing a booking's travellers by name on its invoice.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/pilgrims.dart';
import 'package:mavensfly/data/repositories.dart' show paymentSettingsProvider;
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_repo.dart';
import 'package:mavensfly/features/admin/pilgrims_panel.dart';
import 'package:mavensfly/features/admin/traveller_invoice.dart';

const _ali = Pilgrim(name: 'Ali Raza', passportNumber: 'AB1234567');
const _sara = Pilgrim(name: 'Sara Raza', passportNumber: 'CD7654321');
const _omar = Pilgrim(name: 'Omar Raza');

final _booking = ConfirmedBooking(
  number: 'MF-BKG-1',
  customerName: 'Al Noor Travels',
  phone: '+92 300 0000000',
  dept: 'sales',
  invoiceNumber: 'MF-INV-7',
  travelStartAt: DateTime.utc(2027, 1, 10),
  components: const [
    BookingComponent(
        id: 'c1',
        kind: 'flight',
        fields: {'travellers': 'Ali Raza\nSara Raza'}),
    BookingComponent(id: 'c2', kind: 'hotel'),
    BookingComponent(
        id: 'c3',
        kind: 'visa',
        status: ComponentStatus.cancelled,
        fields: {'travellers': 'Ali Raza'}),
  ],
  pilgrims: const [_ali, _sara, _omar],
);

final _bare = ConfirmedBooking(
    number: 'MF-BKG-2', customerName: 'Nobody', invoiceNumber: 'MF-INV-7');

const _invoice = InvoiceDoc(
  id: 'inv7',
  number: 'MF-INV-7',
  customerName: 'Al Noor Travels',
  phone: '+92 300 0000000',
  dept: 'sales',
  items: [
    InvoiceItem(title: 'Hotel, 3 nights', unitPkr: 165000),
    InvoiceItem(
        title: 'Air ticket · Ali Raza · Passport AB1234567', unitPkr: 185000),
  ],
);

const _sales = StaffMember(
  email: 'sales.invoicer@example.test',
  name: 'Sana Khalid',
  department: Department.sales,
  enabled: true,
  perms: {'invoices.view': true, 'invoices.create': true, 'invoices.edit': true},
  permsConfigured: true,
);

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pump();
}

Future<void> _pump(WidgetTester t, Widget child,
    {double width = 1144, bool dark = false}) async {
  t.view.physicalSize = Size(width, 1400);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  if (dark) {
    setConsoleBrightness(true);
    addTearDown(() => setConsoleBrightness(false));
  }
  await t.pumpWidget(ProviderScope(
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(body: child),
    ),
  ));
  await _settle(t);
}

void main() {
  group('what can be billed', () {
    test('each live service with names, then the whole traveller list', () {
      final s = billSources(_booking);
      expect(s.map((x) => '${x.componentId}/${x.label}/${x.travellers.length}'),
          ['c1/Air ticket/2', '/Travel/3']);
      // The passport comes from the booking's traveller list.
      expect(s.first.travellers.first.passportNumber, 'AB1234567');
      expect(billSources(_bare),
          isEmpty);
    });

    test('one line per traveller; no price means not typed yet', () {
      final lines =
          travellerInvoiceLines('Air ticket', const [_ali, _omar], unitPkr: 185000);
      expect(lines.map((l) => '${l.title} = ${l.qty} x ${l.unitPkr}'), [
        'Air ticket · Ali Raza · Passport AB1234567 = 1 x 185000',
        'Air ticket · Omar Raza = 1 x 185000',
      ]);
      expect(travellerInvoiceLines('Hotel', const [_ali]).single.unitPkr, 0);
    });

    test('a traveller already billed for that service is recognised', () {
      expect(travellerOnInvoice(_invoice, 'Air ticket', _ali), isTrue);
      // Billed for the ticket is not billed for the hotel.
      expect(travellerOnInvoice(_invoice, 'Hotel', _ali), isFalse);
      expect(travellerOnInvoice(_invoice, 'Air ticket', _sara), isFalse);
      // "Ali Raza" is not "Ali Raza Khan".
      expect(
          travellerOnInvoice(
              _invoice, 'Air ticket', const Pilgrim(name: 'Ali Raza Khan')),
          isFalse);
      expect(
          travellerOnInvoice(_invoice, 'Air ticket', const Pilgrim(name: 'Ali')),
          isFalse);
      expect(travellerOnInvoice(null, 'Air ticket', _ali), isFalse);
    });

    test('P5 inverted: a line billed from the booking links the record '
        'the traveller came from', () {
      final lines = travellerInvoiceLines('Visa', [
        for (var i = 0; i < 150; i++)
          Pilgrim(
              name: 'Pilgrim $i',
              passportNumber: 'ZX${100000 + i}',
              ref: 'list:l$i',
              key: 'P:ZX${100000 + i}'),
      ]);
      expect(lines, hasLength(150));
      expect(lines.every((l) => l.rowId.startsWith('list:')), isTrue);
      final m = lines.first.toMap();
      expect(m['rowId'], 'list:l0');
      expect(m['travellers'], [
        {'key': 'P:ZX100000', 'ref': 'list:l0', 'name': 'Pilgrim 0'}
      ]);
      // A name typed on the booking has no record: the line is as before.
      final typed = travellerInvoiceLines('Visa', const [_omar]).single;
      expect(typed.rowId, isEmpty);
      expect(typed.travellers, isEmpty);
      expect(typed.toMap().containsKey('travellers'), isFalse);
    });

    test('P6 inverted: another person of the same name is not billed', () {
      const inv = InvoiceDoc(
          number: 'MF-INV-7',
          customerName: 'Al Noor Travels',
          phone: '',
          dept: 'sales',
          items: [
            InvoiceItem(
                title: 'Visa · Ali Raza · Passport AB1111111', unitPkr: 1)
          ]);
      const otherAli = Pilgrim(name: 'Ali Raza', passportNumber: 'ZZ9999999');
      expect(travellerOnInvoice(inv, 'Visa', otherAli), isFalse);
      expect(
          travellerOnInvoice(
              inv, 'Visa', const Pilgrim(name: 'Ali Raza', passportNumber: 'AB1111111')),
          isTrue);
      // A line linked to a record answers by the record.
      const linked = InvoiceDoc(
          number: 'MF-INV-8',
          customerName: 'Al Noor Travels',
          phone: '',
          dept: 'sales',
          items: [
            InvoiceItem(
                title: 'Visa · Ali Raza · Passport AB1111111',
                unitPkr: 1,
                travellers: [
                  LineTraveller(key: 'P:AB1111111', ref: 'list:a1'),
                ]),
          ]);
      expect(
          travellerOnInvoice(linked, 'Visa',
              const Pilgrim(name: 'Ali Raza', ref: 'list:a1')),
          isTrue);
      expect(
          travellerOnInvoice(linked, 'Visa',
              const Pilgrim(name: 'Ali Raza', ref: 'list:a2', key: 'L:a2')),
          isFalse);
      // The same person for another service is not billed.
      expect(
          travellerOnInvoice(linked, 'Hotel',
              const Pilgrim(name: 'Ali Raza', ref: 'list:a1')),
          isFalse);
    });

    test('P7 inverted: two people of one name on a service are both offered; '
        'one from the register is preferred to one typed', () {
      final b = ConfirmedBooking(
          number: 'MF-BKG-2',
          customerName: 'X',
          components: const [
            BookingComponent(
                id: 'c1', kind: 'flight', fields: {'travellers': 'Ali Raza'})
          ],
          pilgrims: const [
            Pilgrim(name: 'Ali Raza', passportNumber: 'AB1111111'),
            Pilgrim(name: 'Ali Raza', passportNumber: 'ZZ9999999'),
          ]);
      final s = billSources(b);
      expect([for (final p in s.first.travellers) p.passportNumber],
          ['AB1111111', 'ZZ9999999']);
      final linked = ConfirmedBooking(
          number: 'MF-BKG-3',
          customerName: 'X',
          components: const [
            BookingComponent(
                id: 'c1', kind: 'flight', fields: {'travellers': 'Ali Raza'})
          ],
          pilgrims: const [
            Pilgrim(name: 'Ali Raza'),
            Pilgrim(name: 'Ali Raza', passportNumber: 'AB1', ref: 'list:a1'),
          ]);
      expect([for (final p in billSources(linked).first.travellers) p.ref],
          ['list:a1']);
    });

    test('the invoice a booking is billed on', () {
      expect(liveInvoiceOf(_booking, const [_invoice])?.number, 'MF-INV-7');
      expect(liveInvoiceOf(_booking, const []), isNull);
      expect(liveInvoiceOf(_booking.copyWith(invoiceNumber: ''), const [_invoice]),
          isNull);
      const cancelled = InvoiceDoc(
          number: 'MF-INV-7',
          customerName: 'x',
          phone: '',
          dept: 'sales',
          items: [],
          status: 'cancelled');
      expect(liveInvoiceOf(_booking, const [cancelled]), isNull);
    });

    test('who is stopped, and why, in plain words', () {
      String? block(ConfirmedBooking b, List<InvoiceDoc> inv,
              {bool create = true, bool edit = true}) =>
          billTravellersBlock(b, inv, canCreate: create, canEdit: edit);
      expect(block(_booking, const [_invoice]), isNull);
      expect(block(_booking, const [_invoice], edit: false),
          contains('cannot change invoice MF-INV-7'));
      // No invoice yet: raising one is what is needed.
      final none = _booking.copyWith(invoiceNumber: '');
      expect(block(none, const [], edit: false), isNull);
      expect(block(none, const [], create: false),
          contains('cannot raise invoices'));
      expect(block(_booking, const []), contains('older than the invoices loaded'));
      expect(block(_booking.copyWith(stage: BookingStage.cancelled), const [_invoice]),
          contains('was cancelled'));
      expect(
          block(_bare, const [_invoice]),
          contains('no traveller names yet'));
    });

    test('linking the saved invoice to the fresh booking', () {
      final none = _booking.copyWith(invoiceNumber: '');
      expect((withInvoiceLinked(none, 'MF-INV-9') as FreshNext).next.invoiceNumber,
          'MF-INV-9');
      // Already this invoice: nothing changes.
      expect(
          (withInvoiceLinked(_booking, 'MF-INV-7') as FreshNext).next.invoiceNumber,
          'MF-INV-7');
      // Replacing a cancelled invoice.
      expect(
          (withInvoiceLinked(_booking, 'MF-INV-9', replacing: 'MF-INV-7')
                  as FreshNext)
              .next
              .invoiceNumber,
          'MF-INV-9');
      // Somebody linked another invoice meanwhile: never overwritten.
      expect(
          (withInvoiceLinked(_booking, 'MF-INV-9') as FreshRefused).message,
          'Invoice MF-INV-9 is saved, but this booking was linked to invoice '
          'MF-INV-7 meanwhile. Tell Accounts: one of the two must be '
          'cancelled.');
    });
  });

  for (final dark in [false, true]) {
    for (final w in [390.0, 820.0, 1280.0]) {
      testWidgets(
          'choosing who to bill at W ${w.toInt()}${dark ? ' at night' : ''}',
          (t) async {
        BillPick? picked;
        await _pump(
            t,
            Builder(
                builder: (c) => TextButton(
                    onPressed: () async => picked = await showDialog<BillPick>(
                        context: c,
                        builder: (_) => BillTravellersDialog(
                            booking: _booking, invoice: _invoice)),
                    child: const Text('go'))),
            width: w,
            dark: dark);
        await t.tap(find.text('go'));
        await _settle(t);
        expect(t.takeException(), isNull);
        expect(find.textContaining('added to invoice MF-INV-7'), findsOneWidget);
        // Ali is already billed for the air ticket, so he starts unticked.
        expect(
            find.text('Passport AB1234567 · already on invoice MF-INV-7 for '
                'Air ticket'),
            findsOneWidget);
        expect(find.text('1 line. You type each price on the invoice.'),
            findsOneWidget);
        await t.enterText(find.byKey(const ValueKey('bill-price')), '185,000');
        await _settle(t);
        expect(find.text('1 line of PKR 185,000 = PKR 185,000 added to the '
            'invoice.'), findsOneWidget);
        await t.tap(find.byKey(const ValueKey('bill-continue')));
        await _settle(t);
        expect(picked!.source.componentId, 'c1');
        expect(picked!.lines.map((l) => '${l.title}=${l.unitPkr}'),
            ['Air ticket · Sara Raza · Passport CD7654321=185000']);
      });
    }
  }

  testWidgets('no invoice yet: every name ticked; nobody ticked cannot go on',
      (t) async {
    await _pump(t, BillTravellersDialog(booking: _booking, invoice: null));
    expect(find.textContaining('This booking has no invoice yet'), findsOneWidget);
    expect(find.text('2 lines. You type each price on the invoice.'),
        findsOneWidget);
    expect(find.text('Open new invoice'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('bill-tick-Ali Raza')));
    await t.tap(find.byKey(const ValueKey('bill-tick-Sara Raza')));
    await _settle(t);
    expect(find.text('Tick at least one traveller.'), findsOneWidget);
    expect(
        t.widget<FilledButton>(find.byKey(const ValueKey('bill-continue'))).onPressed,
        isNull);
  });

  testWidgets('the Travellers panel shows Add to invoice only when allowed',
      (t) async {
    var pressed = 0;
    await _pump(
        t,
        SingleChildScrollView(
            child: PilgrimsPanel(
                booking: _booking, canManage: true, onBill: () => pressed++)));
    await t.tap(find.byKey(const ValueKey('pilgrims-bill')));
    expect(pressed, 1);
    await _pump(t,
        SingleChildScrollView(child: PilgrimsPanel(booking: _booking, canManage: true)));
    expect(find.byKey(const ValueKey('pilgrims-bill')), findsNothing);
  });

  testWidgets('two travellers of one name can each be ticked', (t) async {
    final b = ConfirmedBooking(
        number: 'MF-BKG-2',
        customerName: 'X',
        components: const [
          BookingComponent(
              id: 'c1', kind: 'flight', fields: {'travellers': 'Ali Raza'})
        ],
        pilgrims: const [
          Pilgrim(name: 'Ali Raza', passportNumber: 'AB1111111', ref: 'list:a1'),
          Pilgrim(name: 'Ali Raza', passportNumber: 'ZZ9999999', ref: 'list:a2'),
        ]);
    BillPick? picked;
    await _pump(
        t,
        Builder(
            builder: (c) => TextButton(
                onPressed: () async => picked = await showDialog<BillPick>(
                    context: c,
                    builder: (_) =>
                        BillTravellersDialog(booking: b, invoice: null)),
                child: const Text('go'))));
    await t.tap(find.text('go'));
    await _settle(t);
    expect(t.takeException(), isNull);
    expect(find.text('2 lines. You type each price on the invoice.'),
        findsOneWidget);
    await t.tap(find.byKey(const ValueKey('bill-tick-Ali Raza-ZZ9999999')));
    await _settle(t);
    await t.tap(find.byKey(const ValueKey('bill-continue')));
    await _settle(t);
    expect([for (final l in picked!.lines) l.rowId], ['list:a1']);
    expect(picked!.lines.single.title,
        'Air ticket · Ali Raza · Passport AB1111111');
  });

  testWidgets('the invoice opens with its own lines kept and the traveller '
      'lines added; a line without a price cannot be saved', (t) async {
    t.view.physicalSize = const Size(1280, 2600);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    final container = ProviderContainer(overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_sales)),
      partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
      docSettingsProvider.overrideWith((ref) => Stream.value(null)),
      paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
    ]);
    addTearDown(container.dispose);
    container.listen(staffSelfProvider, (_, _) {});
    final saved = <InvoiceDoc>[];
    await t.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: consoleTheme(cc, AppTheme.console),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showInvoiceEditor(context, container,
                  existing: _invoice,
                  appendItems: travellerInvoiceLines('Air ticket', const [_sara]),
                  onSaved: (d) async => saved.add(d)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await t.pump();
    await t.tap(find.text('open'));
    await _settle(t);
    expect(find.text('Hotel, 3 nights'), findsOneWidget);
    expect(find.text('Air ticket · Ali Raza · Passport AB1234567'), findsOneWidget);
    expect(find.text('Air ticket · Sara Raza · Passport CD7654321'), findsOneWidget);
    await t.tap(find.text('Save invoice'));
    await _settle(t);
    expect(
        find.textContaining('Line 3 ("Air ticket · Sara Raza · Passport '
            'CD7654321") needs a price'),
        findsOneWidget);
    expect(saved, isEmpty);
  });

  testWidgets('an appended line keeps its facts and the record it bills',
      (t) async {
    t.view.physicalSize = const Size(1280, 2600);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    final container = ProviderContainer(overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_sales)),
      partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
      docSettingsProvider.overrideWith((ref) => Stream.value(null)),
      paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
    ]);
    addTearDown(container.dispose);
    container.listen(staffSelfProvider, (_, _) {});
    const linkedSara = Pilgrim(
        name: 'Sara Raza',
        passportNumber: 'CD7654321',
        ref: 'list:t2',
        key: 'P:CD7654321');
    await t.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: consoleTheme(cc, AppTheme.console),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showInvoiceEditor(context, container,
                  existing: _invoice,
                  appendItems: travellerInvoiceLines('Air ticket', const [linkedSara],
                      unitPkr: 185000)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await t.pump();
    await t.tap(find.text('open'));
    await _settle(t);
    // The appended line bills Sara by her record: her chip shows her name.
    expect(find.text('Air ticket · Sara Raza · Passport CD7654321'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('invoice-traveller-P:CD7654321')),
        findsOneWidget);
    // Line 3 (the appended one) bills her; the invoice's own lines bill
    // nobody, as saved.
    String chip(int i) => t
        .widgetList<Text>(find.descendant(
            of: find.byKey(ValueKey('line-travellers-$i')),
            matching: find.byType(Text)))
        .first
        .data!;
    expect(chip(2), 'Sara Raza');
    expect(chip(0), 'No traveller');
    expect(chip(1), 'No traveller');
  });
}
