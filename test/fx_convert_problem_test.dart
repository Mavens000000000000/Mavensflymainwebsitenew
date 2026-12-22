// The cost that "did not save the first time": a cost typed in SAR on a
// day with no ROE had no rupee amount, and the booking saved without it
// and without a word. The form is now told, and refuses to save.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/features/admin/widgets/fx_convert.dart';

class _NoRate extends FxApi {
  const _NoRate();
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      throw const FxFailure('no rate');
}

void main() {
  testWidgets('a foreign amount with no ROE is reported, then cleared',
      (t) async {
    final pkr = TextEditingController();
    final problems = <String>[];
    FxPrice? price;
    await t.pumpWidget(ProviderScope(
      overrides: [fxApiProvider.overrideWithValue(const _NoRate())],
      child: MaterialApp(
          home: Scaffold(
              body: FxConvert(
                  what: 'Purchase cost',
                  pkr: pkr,
                  onProblem: problems.add,
                  onChanged: (p) => price = p))),
    ));
    await t.tap(find.byType(DropdownButtonFormField<String>));
    await t.pumpAndSettle();
    await t.tap(find.text('SAR').last);
    await t.pumpAndSettle();
    await t.enterText(
        find.byKey(const ValueKey('fx-convert-Purchase cost-amount')), '700');
    await t.pump();
    // The defect: nothing in rupees, nothing to save.
    expect(pkr.text, isEmpty);
    expect(price, isNull);
    // The fix: the form is told why.
    expect(problems.last, contains('has no ROE'));

    await t.enterText(
        find.byKey(const ValueKey('fx-convert-Purchase cost-roe')), '77');
    await t.pump();
    expect(problems.last, isEmpty);
    expect(pkr.text.replaceAll(',', ''), '53900');
    expect(price, (currency: 'SAR', amount: '700', rate: '77'));
  });

  testWidgets('in a form that centres what is narrow, the boxes of a price '
      'start where the other boxes start', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [fxApiProvider.overrideWithValue(const _NoRate())],
      child: MaterialApp(
          home: Scaffold(
              body: Column(children: [
        const TextField(key: ValueKey('above')),
        FxConvert(
            what: 'Selling',
            pkr: TextEditingController(),
            kind: 'airTicket',
            rateB2b: false,
            onChanged: (_) {}),
      ]))),
    ));
    await t.pumpAndSettle();
    double left(Finder f) => t.getTopLeft(f).dx;
    final edge = left(find.byKey(const ValueKey('above')));
    expect(left(find.byKey(const ValueKey('price-from-rates-Selling'))), edge);
    expect(left(find.byKey(const ValueKey('price-basis-Selling'))), edge);
    expect(left(find.byType(FxConvert)), edge);
  });
}
