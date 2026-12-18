// A price charged by age: adults, children and infants each at their
// own rate, the total worked out and handed back to be kept.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/widgets/fx_convert.dart';

void main() {
  testWidgets('adults, children and infants are priced separately',
      (t) async {
    t.view.physicalSize = const Size(1400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final pkr = TextEditingController();
    var basis = <String, String>{};
    await t.pumpWidget(ProviderScope(
      child: MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
                  child: FxConvert(
                      what: 'Selling price',
                      kind: 'visa',
                      pkr: pkr,
                      counts: const {'adults': 2, 'children': 1, 'infants': 1},
                      onBasis: (b) => basis = b,
                      onChanged: (_) {})))),
    ));
    await t.tap(find.byKey(const ValueKey('price-basis-Selling price')));
    await t.pumpAndSettle();
    await t.tap(find.text('Per adult / child / infant').last);
    await t.pumpAndSettle();
    // The counts come from the form.
    expect(
        t
            .widget<TextField>(
                find.byKey(const ValueKey('price-qty-Selling price-adults')))
            .controller!
            .text,
        '2');
    Future<void> rate(String k, String v) async {
      await t.enterText(
          find.byKey(ValueKey('price-rate-Selling price-$k')), v);
      await t.pump();
    }

    await rate('adults', '50000');
    // A child is counted but not yet priced: nothing is worked out.
    expect(pkr.text, isEmpty);
    await rate('children', '30000');
    await rate('infants', '5000');
    expect(pkr.text.replaceAll(',', ''), '135000');
    expect(basis['basis'], 'paxType');
    expect(basis['rateInfant'], '5000');
    expect(basis['qty'], '4');
    expect(basis['calc'],
        '2 adults × 50000 + 1 child × 30000 + 1 infant × 5000 = PKR 135000');
  });
}
