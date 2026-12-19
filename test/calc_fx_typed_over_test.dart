// Rupees typed over a SAR cost (calculation audit, costing stream,
// COST-08): the SAR figure, its ROE and its working are cleared, the
// form is told, and the cost is the rupees as typed. A form that does
// not ask to be told keeps today's behaviour. Made-up amounts.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/features/admin/widgets/fx_convert.dart';

class _Rate77 extends FxApi {
  const _Rate77();
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      FxStamp(currency: currency, rate: '77', source: 'daily');
}

Future<void> _pump(WidgetTester t, TextEditingController pkr,
    {VoidCallback? onTypedOver,
    required ValueChanged<FxPrice?> onChanged,
    ValueChanged<Map<String, String>>? onBasis}) async {
  t.view.physicalSize = const Size(1400, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [fxApiProvider.overrideWithValue(const _Rate77())],
    child: MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: Column(children: [
      FxConvert(
          what: 'Cost',
          kind: 'hotel',
          pkr: pkr,
          onTypedOver: onTypedOver,
          onBasis: onBasis,
          onChanged: onChanged),
      TextField(key: const ValueKey('rupees'), controller: pkr),
    ])))),
  ));
  await t.tap(find.byKey(const ValueKey('fx-convert-Cost-0')));
  await t.pumpAndSettle();
  await t.tap(find.text('SAR').last);
  await t.pumpAndSettle();
  await t.enterText(find.byKey(const ValueKey('fx-convert-Cost-amount')), '1000');
  await t.pumpAndSettle();
  expect(pkr.text, '77,000');
}

void main() {
  testWidgets('the SAR figure is cleared and the form told', (t) async {
    final pkr = TextEditingController();
    FxPrice? price;
    var told = 0;
    var basis = <String, String>{'basis': 'x'};
    await _pump(t, pkr,
        onTypedOver: () => told++,
        onBasis: (b) => basis = b,
        onChanged: (p) => price = p);
    expect(price, (currency: 'SAR', amount: '1000', rate: '77'));
    await t.enterText(find.byKey(const ValueKey('rupees')), '70,000');
    await t.pumpAndSettle();
    expect(told, 1);
    expect(basis, isEmpty);
    expect(pkr.text, '70,000');
    // Back to rupees: no SAR amount or ROE box, and it says why.
    expect(find.byKey(const ValueKey('fx-convert-Cost-amount')), findsNothing);
    expect(find.byKey(const ValueKey('fx-convert-Cost-roe')), findsNothing);
    expect(
        (t.widget(find.byKey(const ValueKey('fx-convert-Cost-typed-over')))
                as Text)
            .data,
        contains('SAR 1000 at ROE 77 is not kept'));
  });

  testWidgets('rupees that still agree are not a type-over', (t) async {
    final pkr = TextEditingController();
    var told = 0;
    await _pump(t, pkr, onTypedOver: () => told++, onChanged: (_) {});
    await t.enterText(find.byKey(const ValueKey('rupees')), '77000');
    await t.pumpAndSettle();
    expect(told, 0);
    expect(find.byKey(const ValueKey('fx-convert-Cost-amount')), findsOneWidget);
  });

  testWidgets('a form that does not ask keeps today\'s behaviour', (t) async {
    final pkr = TextEditingController();
    await _pump(t, pkr, onChanged: (_) {});
    await t.enterText(find.byKey(const ValueKey('rupees')), '70,000');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('fx-convert-Cost-amount')), findsOneWidget);
  });
}
