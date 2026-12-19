// Owner, 19 Dec night: New Customer Receipt, Gill Travel, PKR
// 250,000, SAR at rate 77 — Save refused with "Say why the rate was
// changed." and nowhere on the form to say it. The daily rate had
// not loaded, so the reason box (shown only once a daily rate was
// known AND differed) never appeared, while save still sent the
// typed rate to the server as an override with an empty reason.
//
// And: PKR likhein aur rate likhein to Riyal automatic aa jaye —
// conversion now runs both ways, and a rate change recalculates
// the side not typed last.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';

/// The daily rate never arrives (the screenshot): rate() fails, so
/// the form holds no stamp at all.
class _NoDailyRate extends FxApi {
  final applied = <({String rate, String reason})>[];

  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      throw const FxFailure('Could not reach the server. Try again.');

  @override
  Future<FxStamp> apply(String currency,
      {String date = '',
      String rate = '',
      String reason = '',
      String document = ''}) async {
    applied.add((rate: rate, reason: reason));
    return FxStamp(currency: currency, rate: rate, source: 'override');
  }
}

void main() {
  group('two-way conversion', () {
    test('PKR + rate fills the Riyal automatic', () {
      expect(fxFromPkr(250000, 77), 3246.75);
      expect(fxAmountText(fxFromPkr(250000, 77)!), '3246.75');
    });
    test('Riyal + rate fills the rupees, ledger exact', () {
      expect(fxToPkr(3246.76, 77), 250000.52);
      expect(fxToPkr(3246.75, 77), 249999.75);
      // Back and forth lands within a rupee of what was typed.
      expect((fxToPkr(fxFromPkr(250000, 77), 77)! - 250000).abs(),
          lessThan(1));
    });
    test('unusable sides convert to nothing, never zero', () {
      expect(fxFromPkr(250000, 0), isNull);
      expect(fxFromPkr(null, 77), isNull);
      expect(fxToPkr(0, 77), isNull);
    });
  });

  group('when a reason is owed', () {
    test('the daily rate itself needs none', () {
      expect(
          fxRateNeedsReason(
              rate: 77, stampLoaded: true, stampMissing: false, stampValue: 77),
          isFalse);
    });
    test('no daily rate: the typed rate is not a change', () {
      expect(
          fxRateNeedsReason(
              rate: 77, stampLoaded: true, stampMissing: true, stampValue: 0),
          isFalse);
    });
    test('a different rate from the daily one does', () {
      expect(
          fxRateNeedsReason(
              rate: 77, stampLoaded: true, stampMissing: false, stampValue: 75),
          isTrue);
    });
    test('while the daily rate has not loaded the box still shows', () {
      expect(
          fxRateNeedsReason(
              rate: 77,
              stampLoaded: false,
              stampMissing: false,
              stampValue: 0),
          isTrue);
    });
  });

  testWidgets(
      'screenshot case: PKR 250,000 + rate 77 fills SAR automatic, '
      'reason box is on screen, save passes validation', (t) async {
    t.view.physicalSize = const Size(1400, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final fx = _NoDailyRate();
    await t.pumpWidget(ProviderScope(
      overrides: [
        fxApiProvider.overrideWithValue(fx),
        finAccountsProvider
            .overrideWith((ref) => Stream.value(const <FinAccount>[])),
        partiesProvider.overrideWith((ref) => Stream.value(const [
              Party(id: 'g1', name: 'Gill Travel', type: 'customer'),
            ])),
      ],
      child: RepaintBoundary(
          key: const ValueKey('shot'),
          child: MaterialApp(
              home: Scaffold(
              body: Builder(
                  builder: (c) => TextButton(
                      onPressed: () =>
                          showVoucherDialog(c, VoucherType.receipt),
                      child: const Text('open')))))),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();

    // Customer first, as in the screenshot.
    final customer = find.widgetWithText(TextField, 'Customer *');
    await t.tap(customer);
    await t.pumpAndSettle();
    await t.enterText(customer, 'Gill');
    await t.pumpAndSettle();
    await t.tap(find.text('Gill Travel'));
    await t.pumpAndSettle();

    // PKR typed first, then the currency and the rate: the Riyal
    // amount must come automatic.
    await t.enterText(
        find.byKey(const ValueKey('voucher-amount-pkr')), '250000');
    await t.pumpAndSettle();
    await t.tap(find.text('PKR — Pakistani Rupee'));
    await t.pumpAndSettle();
    await t.tap(find.text('SAR — Saudi Riyal').last);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('voucher-fx-rate')), '77');
    await t.pumpAndSettle();

    final sar = t.widget<TextField>(
        find.byKey(const ValueKey('voucher-fx-amount')));
    expect(sar.controller!.text, '3246.75',
        reason: 'PKR 250,000 at 77 is SAR 3,246.75, filled automatic');
    // The trap is gone: the reason box is on screen to type in.
    expect(find.byKey(const ValueKey('voucher-fx-reason')), findsOneWidget);

    // Rate change recalculates the side not typed last (the Riyal).
    await t.enterText(find.byKey(const ValueKey('voucher-fx-rate')), '80');
    await t.pumpAndSettle();
    expect(sar.controller!.text, '3125');
    await t.enterText(find.byKey(const ValueKey('voucher-fx-rate')), '77');
    await t.pumpAndSettle();
    expect(sar.controller!.text, '3246.75');

    // The other way: Riyal typed fills the rupees.
    await t.enterText(
        find.byKey(const ValueKey('voucher-fx-amount')), '3246.76');
    await t.pumpAndSettle();
    final pkr = t.widget<TextField>(
        find.byKey(const ValueKey('voucher-amount-pkr')));
    expect(pkr.controller!.text, '250000.52');

    // Sample screenshot: PKR typed, rate typed, Riyal automatic,
    // reason box on screen.
    final boundary = t.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('shot')));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = Directory('../vendor-cost-fix-2026-12-19')
        ..createSync(recursive: true);
      File('${dir.path}/receipt-fx-conversion-after.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });

    // Back to the screenshot figures and save: no bare refusal —
    // the entry passes validation to the read-back confirm.
    await t.enterText(
        find.byKey(const ValueKey('voucher-amount-pkr')), '250000');
    await t.pumpAndSettle();
    await t.tap(find.textContaining(RegExp('Save entry|Save invoice')));
    await t.pumpAndSettle();
    expect(find.text('Say why the rate was changed.'), findsNothing);
    expect(find.text('Post voucher'), findsOneWidget,
        reason: 'the entry passes to the read-back');
    expect(fx.applied.single.rate, '77');
  });
}
