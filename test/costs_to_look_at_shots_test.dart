// The pictures of the vendor cost that names no service, on a laptop and on
// a phone, by day, by night and with large letters: the owner's invoice
// whose cost was changed in the Posting Center, the list of missing costs,
// a cost that is for the whole invoice, one that names a service the invoice
// does not have any more, an old one that says nothing, and two costs on one
// service.
//
// It is a test like the others: nothing runs over its edge, and the words
// are really on the screen. The pictures are kept only when a folder is
// named (test/support/shots.dart). Made-up names only.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_cost_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';

import 'support/console_look.dart';
import 'support/shots.dart';

const _ceo = StaffMember(
  email: 'ceo@example.test',
  name: 'CEO',
  department: Department.superAdmin,
  enabled: true,
  perms: {},
  permsConfigured: true,
);
const _visaVendor = Party(
  id: 'V1',
  name: 'Sample Visa Vendor',
  type: 'vendor',
  services: ['visas'],
);
const _hotelVendor = Party(
  id: 'V2',
  name: 'Sample Hotel Vendor',
  type: 'vendor',
  services: ['hotels'],
);
const _ticketVendor = Party(
  id: 'V3',
  name: 'Sample Ticket Vendor',
  type: 'vendor',
  services: ['ticketing'],
);

InvoiceDoc _invoice(
  String number,
  String customer,
  List<(String, num)> lines, {
  String dept = 'hotels',
}) => InvoiceDoc(
  id: number,
  number: number,
  customerName: customer,
  phone: '',
  dept: dept,
  partyType: 'b2b',
  createdAt: DateTime(2026, 12, 22, 11),
  items: [
    for (final (title, sale) in lines) InvoiceItem(title: title, unitPkr: sale),
  ],
);

const _visaNo = 'MF-INV-20261215-0007';
const _twoNo = 'MF-INV-20261216-0008';
const _pairNo = 'MF-INV-20261216-0009';
const _swapNo = 'MF-INV-20261216-0010';
const _moment = '2026-12-22T12:02:47.120Z';

/// The invoice of the owner: one visa, sold for 37,345.
final _visa = _invoice(_visaNo, 'Al Noor Travels', [
  ('Umrah Visa — Test Traveller One', 37345),
], dept: 'visas');

/// Three hotels nobody has entered a cost for.
final _hotels = [
  _invoice('MF-INV-20261216-0004', 'Sample Agency One', [
    ('Hotel · Sample Plaza Hotel, Madinah, Quad · 10 nights', 360000),
  ]),
  _invoice('MF-INV-20261216-0005', 'Sample Agency One', [
    ('Hotel · Sample Tower Hotel, Makkah, Triple · 5 nights', 180000),
  ]),
  _invoice('MF-INV-20261216-0006', 'Sample Agency Two', [
    ('Hotel · Sample Tower Hotel, Makkah, Quad · 2 nights', 45000),
  ]),
];

/// Two visas on one invoice.
final _two = _invoice(_twoNo, 'Al Noor Travels', [
  ('Umrah Visa — Test Traveller One', 37345),
  ('Umrah Visa — Test Traveller Two', 37345),
], dept: 'visas');

/// Two more, each with a cost that does not say for which it is.
final _pair = _invoice(_pairNo, 'Sample Agency Two', [
  ('Umrah Visa — Test Traveller Three', 37345),
  ('Umrah Visa — Test Traveller Four', 37345),
], dept: 'visas');
final _pairCosts = [
  _bill('$_pairNo-COST-1', 'Visa — Sample Visa Vendor', 36100),
  _bill('$_pairNo-COST-2', 'Visa — Sample Visa Vendor', 36200),
];

/// A ticket was taken off this one, and a hotel stands in its place.
final _swap = _invoice(_swapNo, 'Sample Agency Two', [
  ('Hotel · Sample Tower Hotel, Makkah, Triple · 5 nights', 180000),
]);
final _ticketCost = _bill(
  '$_swapNo-COST-1',
  'Air ticket — Sample Ticket Vendor — Line 1: Air ticket LHE to JED — Test '
      'Traveller One — PKR 185,000 per person × 1 person = PKR 185,000',
  185000,
  vendor: _ticketVendor,
  service: 'ticketing',
);

FinTxn _bill(
  String ref,
  String says,
  num pkr, {
  Party vendor = _visaVendor,
  String service = 'visas',
  num sar = 0,
  String at = '2026-12-22T09:00:00.000Z',
  bool voided = false,
}) {
  final number = ref.split('-COST-').first;
  return FinTxn.fromMap(ref, {
    'voucher': 'bill',
    'date': at,
    'debitAccountId': 'cos_$service',
    'creditAccountId': 'ap',
    'amountPkr': pkr,
    'partyId': vendor.id,
    'dept': service,
    'invoiceId': number,
    'refNo': ref,
    'description': 'Cost of invoice $number — $says',
    'currency': sar > 0 ? 'SAR' : 'PKR',
    'fxRate': sar > 0 ? 77 : 1,
    'amountFx': sar,
    'createdAt': at,
    'approved': true,
    'voided': voided,
    if (voided) 'voidedAt': _moment,
  });
}

FinTxn _sale(InvoiceDoc d) => FinTxn(
  id: 'sale_${d.number}',
  voucher: VoucherType.sale,
  date: DateTime(2026, 12, 22),
  debitAccountId: kAccountsReceivableId,
  creditAccountId: 'sales_${d.dept}',
  amountPkr: d.revenuePkr,
  refNo: d.number,
  approved: true,
);

/// The two bills of the owner's visa, as the server wrote them.
final _changed = [
  _bill(
    '$_visaNo-COST-1',
    'Line 1: Umrah Visa — Test Traveller One — Sample Visa Vendor — '
        'SAR 1 per person × 1 person = SAR 1 at 77 = PKR 77',
    77,
    sar: 1,
    voided: true,
  ),
  _bill(
    '$_visaNo-COST-Emxy0njle3',
    'Umrah Visa — Test Traveller One — Sample Visa Vendor — '
        'PKR 36100 per person × 1 person = PKR 36100',
    36100,
    at: _moment,
  ),
];

/// A cost of the two visas that no word ties to one of them.
final _wholeCost = _bill(
  '$_twoNo-COST-1',
  'Visa — Sample Visa Vendor — For the whole invoice',
  36100,
);

/// The console with [home] in it, as [size] shows it.
Future<void> _console(
  WidgetTester t,
  Widget home,
  Size size, {
  required List<InvoiceDoc> invoices,
  required List<FinTxn> txns,
  bool night = false,
  double letters = 1,
}) async {
  consoleBrightness.value = night;
  addTearDown(() => consoleBrightness.value = false);
  await pumpForShots(
    t,
    ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
        finPermsProvider.overrideWith(
          (ref) => const FinanceUser(email: 'ceo@example.test', admin: true),
        ),
        invoicesProvider.overrideWith((ref) => Stream.value(invoices)),
        finTxnsProvider.overrideWith(
          (ref) => Stream.value([for (final d in invoices) _sale(d), ...txns]),
        ),
        partiesProvider.overrideWith(
          (ref) =>
              Stream.value(const [_visaVendor, _hotelVendor, _ticketVendor]),
        ),
        confirmedBookingsProvider.overrideWith(
          (ref) => Stream.value(const <ConfirmedBooking>[]),
        ),
        bookingCostsProvider.overrideWith(
          (ref) async => const <String, BookingCosts>{},
        ),
        postingSummaryProvider.overrideWith(
          (ref) async => const PostingSummary(
            all: PostingCount(noCost: 71),
            services: {'visa': PostingCount(noCost: 71)},
            labels: {'visa': 'Visa'},
          ),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(cc, AppTheme.console),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(letters)),
          child: consoleLookBuilder(context, child),
        ),
        home: Scaffold(backgroundColor: cc.paper, body: home),
      ),
    ),
    size,
  );
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _press(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  setUpAll(loadConsoleFonts);
  tearDownAll(deleteOwnShots);

  /// Every way a screen is looked at: its name, size, night, letters.
  const ways = [
    ('laptop', Size(1366, 900), false, 1.0),
    ('tablet', Size(600, 1000), false, 1.0),
    ('phone', Size(390, 844), false, 1.0),
    ('phone-big', Size(430, 932), false, 1.0),
    ('laptop-night', Size(1366, 900), true, 1.0),
    ('phone-night', Size(390, 844), true, 1.0),
    ('phone-large', Size(390, 844), false, 1.3),
  ];

  for (final (way, size, night, letters) in ways) {
    testShots('$way: the visa whose cost was changed in the Posting Center', (
      t,
    ) async {
      await _console(
        t,
        InvoiceCostsDialog(invoice: _visa),
        size,
        invoices: [_visa],
        txns: _changed,
        night: night,
        letters: letters,
      );
      expect(find.text('1 of 1'), findsOneWidget);
      expect(find.text('Add cost'), findsNothing);
      await shoot(t, 'owner-window-$way');
    });

    testShots('$way: the list of missing costs', (t) async {
      await _console(
        t,
        const ServiceCostingScreen(),
        size,
        invoices: [..._hotels, _visa],
        txns: _changed,
        night: night,
        letters: letters,
      );
      expect(find.text('Missing costs (3)'), findsOneWidget);
      expect(_key('uncosted-$_visaNo'), findsNothing);
      await shoot(t, 'missing-list-$way');
    });

    testShots('$way: a cost of the whole invoice in the window, and its two '
        'questions', (t) async {
      await _console(
        t,
        InvoiceCostsDialog(invoice: _two),
        size,
        invoices: [_two],
        txns: [_wholeCost],
        night: night,
        letters: letters,
      );
      expect(_key('cost-whole-$_twoNo-COST-1'), findsOneWidget);
      await shoot(t, 'whole-window-$way');
      await _press(t, _key('cost-say-which-$_twoNo-COST-1'));
      expect(_key('cost-which-service'), findsOneWidget);
      await shoot(t, 'whole-which-$way');
      await _press(t, find.text('Cancel').last);
      await _press(t, _key('cost-line-0'));
      expect(_key('cost-is-it-this'), findsOneWidget);
      await shoot(t, 'whole-add-cost-$way');
    });

    testShots('$way: the costs to look at', (t) async {
      final twice = [
        ..._changed,
        _bill(
          '$_visaNo-COST-2',
          'Line 1: Umrah '
              'Visa — Test Traveller One — Sample Visa Vendor — PKR 36100 per '
              'person × 1 person = PKR 36100',
          36100,
        ),
      ];
      await _console(
        t,
        const ServiceCostingScreen(),
        size,
        invoices: [_visa, _two, _pair, _swap],
        txns: [...twice, _wholeCost, ..._pairCosts, _ticketCost],
        night: night,
        letters: letters,
      );
      // The cards below the edge are drawn when the list comes to them.
      Future<void> scrollTo(String key) => t.scrollUntilVisible(
        _key(key),
        200,
        scrollable: find
            .descendant(
              of: _key('costing-missing-list'),
              matching: find.byType(Scrollable),
            )
            .first,
      );

      // One cost for two visas, and a hotel beside the cost of a ticket.
      expect(find.text('Missing costs (2)'), findsOneWidget);
      await shoot(t, 'missing-with-a-cost-$way');
      await scrollTo('uncosted-whole-$_swapNo-COST-1');
      expect(
        find.textContaining('which is not on this invoice now.'),
        findsOneWidget,
      );
      await scrollTo('uncosted-whole-$_twoNo-COST-1');
      expect(find.textContaining('for the whole invoice'), findsWidgets);
      await scrollTo('costs-to-check-$_visaNo');
      // The first card stands at the top now; back by the height of the
      // heading over it.
      await t.drag(
        _key('costing-missing-list'),
        Offset(0, t.getSize(_key('costs-to-check')).height),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('2 costs stand on one'), findsOneWidget);
      expect(find.text('No cost of their own:'), findsOneWidget);
      await shoot(t, 'to-look-at-$way');
      await _press(t, _key('costs-open-$_visaNo'));
      expect(_key('cost-line-twice-0-visas'), findsOneWidget);
      await shoot(t, 'twice-window-$way');
    });

    testShots('$way: an old cost that says nothing, on the only service', (
      t,
    ) async {
      await _console(
        t,
        InvoiceCostsDialog(invoice: _visa),
        size,
        invoices: [_visa],
        txns: [_bill('$_visaNo-COST-1', 'Visa — Sample Visa Vendor', 36100)],
        night: night,
        letters: letters,
      );
      expect(find.text('1 of 1'), findsOneWidget);
      expect(_key('cost-line-unsaid-0'), findsOneWidget);
      await shoot(t, 'old-window-$way');
    });
  }
}
