// "Priced in SAR / USD" on a booking service (calculation audit,
// costing stream): switching the currency after a rate × quantity total
// keeps the rupees in step (COST-06), and a rate picked from Service
// Rates charges children and infants their own rates (COST-07).
// Made-up rates and amounts.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/service_rates.dart';
import 'package:mavensfly/features/admin/widgets/fx_convert.dart';

class _Rate77 extends FxApi {
  const _Rate77();
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      FxStamp(currency: currency, rate: '77', source: 'daily');
}

/// One visa rate, in PKR, with its own child and infant prices.
class _Rates implements ServiceRatesApi {
  @override
  Future<RateSheet> sheet(String kind) async => RateSheet.fromMap({
        'rows': [
          if (kind == 'visa')
            {
              'id': 'v1',
              'name': 'Umrah visa (test)',
              'currency': 'PKR',
              'basis': 'Per Person',
              'b2cAdult': 50000,
              'b2cChild': 35000,
              'b2cInfant': 10000,
              'b2bAdult': 48000,
              'standing': 'Current',
            },
        ],
      });
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  testWidgets('COST-06: a rate x quantity total switched to SAR fills the '
      'SAR amount and the rupees at the Daily ROE', (t) async {
    t.view.physicalSize = const Size(1400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final pkr = TextEditingController();
    final problems = <String>[];
    FxPrice? price;
    await t.pumpWidget(ProviderScope(
      overrides: [fxApiProvider.overrideWithValue(const _Rate77())],
      child: MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
                  child: FxConvert(
                      what: 'Cost',
                      kind: 'hotel',
                      pkr: pkr,
                      onProblem: problems.add,
                      onChanged: (p) => price = p)))),
    ));
    await t.tap(find.byKey(const ValueKey('price-basis-Cost')));
    await t.pumpAndSettle();
    await t.tap(find.text('Per room per night').last);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('price-rate-Cost')), '150');
    await t.enterText(find.byKey(const ValueKey('price-qty-Cost-rooms')), '3');
    await t.enterText(find.byKey(const ValueKey('price-qty-Cost-nights')), '4');
    await t.pumpAndSettle();
    expect(pkr.text, '1,800');
    await t.tap(find.byKey(const ValueKey('fx-convert-Cost-0')));
    await t.pumpAndSettle();
    await t.tap(find.text('SAR').last);
    await t.pumpAndSettle();
    // SAR 150 x 3 rooms x 4 nights = SAR 1,800 at 77 = PKR 138,600.
    expect(
        t
            .widget<TextField>(
                find.byKey(const ValueKey('fx-convert-Cost-amount')))
            .controller!
            .text,
        '1800');
    expect(pkr.text, '138,600');
    expect(price, (currency: 'SAR', amount: '1800', rate: '77'));
    expect(problems.last, isEmpty);
  });

  testWidgets('COST-07: a Service Rates pick prices children and infants at '
      'their own rates', (t) async {
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final pkr = TextEditingController();
    var basis = <String, String>{};
    await t.pumpWidget(ProviderScope(
      overrides: [
        fxApiProvider.overrideWithValue(const _Rate77()),
        serviceRatesProvider.overrideWithValue(_Rates()),
      ],
      child: MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
                  child: FxConvert(
                      what: 'Selling price',
                      kind: 'visa',
                      rateB2b: false,
                      pkr: pkr,
                      counts: const {
                        'adults': 2,
                        'children': 1,
                        'infants': 1,
                        'persons': 4,
                      },
                      onBasis: (b) => basis = b,
                      onChanged: (_) {})))),
    ));
    await t.tap(find.byKey(const ValueKey('price-from-rates-Selling price')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('rate-pick-v1')));
    await t.pumpAndSettle();
    // 2 x 50,000 + 1 x 35,000 + 1 x 10,000, not 4 x 50,000.
    expect(pkr.text, '145,000');
    expect(basis['basis'], 'paxType');
    expect(basis['calc'],
        '2 adults × 50000 + 1 child × 35000 + 1 infant × 10000 = PKR 145000');
  });

  testWidgets('COST-07: travellers not counted by age keep the per-person '
      'rate', (t) async {
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final pkr = TextEditingController();
    await t.pumpWidget(ProviderScope(
      overrides: [
        fxApiProvider.overrideWithValue(const _Rate77()),
        serviceRatesProvider.overrideWithValue(_Rates()),
      ],
      child: MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
                  child: FxConvert(
                      what: 'Selling price',
                      kind: 'visa',
                      rateB2b: false,
                      pkr: pkr,
                      counts: const {'persons': 3},
                      onChanged: (_) {})))),
    ));
    await t.tap(find.byKey(const ValueKey('price-from-rates-Selling price')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('rate-pick-v1')));
    await t.pumpAndSettle();
    expect(pkr.text, '150,000');
  });
}
