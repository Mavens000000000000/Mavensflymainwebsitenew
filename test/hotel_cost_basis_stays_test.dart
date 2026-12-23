// Adding a hotel on the invoice form: the vendor's cost stays in the way it
// was typed in (screens 1 of the review of 22 December, a blocker). The two
// rows of buttons look alike, and the cost followed the sale until another
// cost button was pressed: a cost typed per room per night became one per
// person per night when the selling basis was chosen after it, and the
// vendor was owed PKR 21,714,000 in place of 5,428,500.
//
// The stay: 15 rooms, 60 adults, 10 to 20 January 2027. By hand:
//   SAR 470 x 15 rooms x 10 nights = SAR 70,500; at 77 = PKR 5,428,500.
//
// Every hotel, vendor and price is made up.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/format.dart' show parseAmount;
import 'package:mavensfly/data/invoice_costs.dart' show ServiceCostLink;
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/traveller_lists.dart' show ListedTraveller;
import 'package:mavensfly/features/admin/invoice_service_form.dart';
import 'package:mavensfly/features/admin/widgets/vendor_field.dart';

const _laptop = Size(1280, 720), _phone = Size(390, 844);

typedef _Added = ({
  List<InvoiceItem> lines,
  ServiceCostLink? cost,
  List<ListedTraveller> travellers
});

/// The form, driven by its keys.
class _Form {
  _Form(this.t);
  final WidgetTester t;
  _Added? added;

  Finder key(String k) => find.byKey(ValueKey(k));

  static Future<_Form> open(WidgetTester t, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final f = _Form(t);
    await t.pumpWidget(ProviderScope(
      overrides: [
        vendorNamesProvider.overrideWith((ref) async => const <VendorName>[
              (
                id: 'VE-ZZ',
                name: 'Test Vendor One',
                code: 'VN-9',
                city: 'Makkah',
                services: ['hotels', 'hotel']
              ),
            ]),
        vendorCanAddProvider.overrideWith((ref) async => true),
      ],
      child: MaterialApp(
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => FilledButton(
              onPressed: () async => f.added =
                  await showInvoiceServiceFormWithCost(
                      ctx, InvoiceService.hotel,
                      costing: true, vendorLink: true),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await f.type('svc-hotel', 'Sample Tower Makkah');
    await f.type('svc-rooms', '15');
    await f.type('svc-guests', '60');
    await f.day('svc-checkIn', 10);
    await f.day('svc-checkOut', 20);
    await f.type('vendor-field', 'Test Vendor One');
    return f;
  }

  Future<void> type(String k, String v) async {
    final inside = find.descendant(of: key(k), matching: find.byType(TextField));
    final box = inside.evaluate().isEmpty ? key(k) : inside;
    await t.ensureVisible(box.first);
    await t.enterText(box.first, v);
    await t.pumpAndSettle();
  }

  Future<void> day(String k, int d) async {
    await t.ensureVisible(key(k));
    await t.tap(key(k));
    await t.pumpAndSettle();
    final now = DateTime.now();
    for (var i = 0; i < (2027 - now.year) * 12 + (1 - now.month); i++) {
      await t.tap(find.byTooltip('Next month'));
      await t.pumpAndSettle();
    }
    await t.tap(find.descendant(
        of: find.byType(DatePickerDialog), matching: find.text('$d')));
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
  }

  Future<void> _basis(String k, String word) async {
    final b = find.descendant(of: key(k), matching: find.text(word));
    await t.ensureVisible(b);
    await t.tap(b);
    await t.pumpAndSettle();
  }

  Future<void> costPer(String word) => _basis('svc-hotel-cost-mode', word);
  Future<void> sellPer(String word) => _basis('svc-hotel-mode', word);

  Future<void> cost() async {
    await type('svc-pCost', '470');
    await type('svc-pRate', '77');
  }

  bool costIs(String unit) =>
      find.textContaining('Actual cost per $unit').evaluate().isNotEmpty;

  /// Presses Add to invoice: the line and the bill of the vendor.
  Future<_Added> add() async {
    await type('svc-rate', '12000');
    await t.tap(key('svc-add'));
    await t.pumpAndSettle();
    return added!;
  }
}

void _expectBill(_Added a) {
  final cost = a.cost!;
  expect((cost.currency, cost.fxAmount, cost.fxRate, cost.amountPkr),
      ('SAR', 70500, 77, 5428500));
  expect(cost.working,
      'SAR 470 × 15 rooms × 10 nights = SAR 70,500 at 77 = PKR 5,428,500');
  // The sale is in the way that was chosen for it: 12,000 x 60 x 10.
  expect(a.lines.single.totalPkr, 7200000);
}

void main() {
  for (final size in [_laptop, _phone]) {
    final on = 'on ${size == _phone ? 'a phone' : 'a laptop'}';

    testWidgets('$on: a cost that was typed stays as it was typed when the '
        'selling basis is chosen after it', (t) async {
      final f = await _Form.open(t, size);
      expect(f.costIs('room per night'), isTrue);
      await f.cost();
      await f.sellPer('Per person / night');
      expect(f.costIs('room per night'), isTrue);
      _expectBill(await f.add());
      expect(t.takeException(), isNull);
    });

    testWidgets('$on: a press on the button that is chosen already is a '
        'choice', (t) async {
      final f = await _Form.open(t, size);
      await f.costPer('Per room / night');
      await f.sellPer('Per person / night');
      expect(f.costIs('room per night'), isTrue);
      await f.cost();
      _expectBill(await f.add());
    });
  }

  testWidgets('an empty cost box follows the sale, also one that was emptied '
      'again; other charges and the margin hold it too', (t) async {
    final f = await _Form.open(t, _laptop);
    await f.sellPer('Per person / night');
    expect(f.costIs('person per night'), isTrue);
    await f.type('svc-pCost', '470');
    await f.sellPer('Per room / night');
    expect(f.costIs('person per night'), isTrue);
    await f.type('svc-pCost', '');
    expect(f.costIs('room per night'), isTrue);
    await f.type('svc-pMargin', '3000');
    await f.sellPer('Total');
    expect(f.costIs('room per night'), isTrue);
    // His own press is for whatever is typed.
    await f.costPer('Total');
    expect(f.costIs('stay (total)'), isTrue);
  });

  // "x 600 persons per night" for 60 persons and 10 nights was a false figure
  // to the eye (screens 17 of the same review).
  testWidgets('the sum under the boxes names what it multiplies by',
      (t) async {
    final f = await _Form.open(t, _laptop);
    String sum() =>
        t.widget<Text>(f.key('svc-pricing-result')).data!.split('Selling ').last;
    await f.cost();
    // SAR 470 at 77 = PKR 36,190; x 15 x 10 = 5,428,500.
    expect(sum(), 'PKR 36,190 per room per night × 15 rooms × 10 nights = '
        'PKR 5,428,500');
    await f.costPer('Per person / night');
    expect(sum(), 'PKR 36,190 per person per night × 60 persons × 10 nights = '
        'PKR 21,714,000');
    await f.costPer('Per person / stay');
    expect(sum(), 'PKR 36,190 per person for the stay × 60 persons = '
        'PKR 2,171,400');
    await f.costPer('Total');
    expect(sum(), 'PKR 36,190 per stay (total)');
    // One of a kind is one.
    await f.type('svc-rooms', '1');
    await f.costPer('Per room / night');
    expect(sum(), 'PKR 36,190 per room per night × 1 room × 10 nights = '
        'PKR 361,900');
  });

  // The deliberate fault "factor upside down" passed every test there was
  // (screens 18 c): they all sold in the way they bought.
  testWidgets('"Use as hotel rate" turns the price into the way it is sold',
      (t) async {
    final f = await _Form.open(t, _laptop);
    String rate() => t
        .widget<TextField>(find.descendant(
            of: f.key('svc-rate'),
            matching: find.byType(TextField),
            matchRoot: true))
        .controller!
        .text;
    await f.sellPer('Per person / night');
    await f.costPer('Per room / night');
    await f.cost();
    await t.ensureVisible(f.key('svc-pricing-apply'));
    await t.tap(f.key('svc-pricing-apply'));
    await t.pumpAndSettle();
    // 36,190 a room and night x 150 = 5,428,500 for the stay, shared over
    // 60 persons x 10 nights = 9,047.50.
    expect(parseAmount(rate()), 9047.5);

    // And the other way round: 1,000 a person and night is 600,000 for the
    // stay, over 15 rooms x 10 nights = 4,000.
    await f.sellPer('Per room / night');
    await f.costPer('Per person / night');
    await f.type('svc-pRate', '1');
    await f.type('svc-pCost', '1000');
    await t.ensureVisible(f.key('svc-pricing-apply'));
    await t.tap(f.key('svc-pricing-apply'));
    await t.pumpAndSettle();
    expect(parseAmount(rate()), 4000);
  });

  testWidgets('a rate with four decimals: the working on the bill multiplies '
      'out', (t) async {
    final f = await _Form.open(t, _laptop);
    await f.type('svc-pCost', '50.25');
    await f.type('svc-pRate', '76.3549');
    expect((await f.add()).cost!.working,
        'SAR 50.25 × 15 rooms × 10 nights = SAR 7,537.50 at 76.3549 = PKR 575,525.06');
  });

  testWidgets('each row of buttons says whose price it is', (t) async {
    final f = await _Form.open(t, _laptop);
    expect(find.text('The vendor charges'), findsOneWidget);
    expect(find.text('We sell'), findsOneWidget);
    double top(Finder x) => t.getTopLeft(x).dy;
    expect(top(find.text('The vendor charges')),
        lessThan(top(f.key('svc-hotel-cost-mode'))));
    expect(top(find.text('We sell')), lessThan(top(f.key('svc-hotel-mode'))));
    expect(top(find.text('We sell')),
        greaterThan(top(f.key('svc-pricing-result'))));
  });
}
