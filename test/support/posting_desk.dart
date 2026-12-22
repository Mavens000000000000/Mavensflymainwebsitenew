// The Posting Center on a test screen, with a fake server and a fake Daily
// ROE behind it, driven by the keys of its boxes.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/traveller_lists.dart'
    show PickedTravellerFile, travellerFilePickerProvider;
import 'package:mavensfly/features/admin/widgets/posting_price_block.dart';
import 'package:mavensfly/features/admin/widgets/profit_gate.dart';

import 'fake_posting_server.dart';
import 'test_output.dart';

/// What somebody types for a stay: SAR 470 per room per night at 77.
HotelPrice sar(num rate,
        {String roe = '77',
        HotelRateMode by = HotelRateMode.perRoomNight,
        String because = ''}) =>
    HotelPrice(
        basis: by, rate: '$rate', currency: 'SAR', roe: roe, roeReason: because);
HotelPrice pkr(num rate, {HotelRateMode by = HotelRateMode.total}) =>
    HotelPrice(basis: by, rate: '$rate');

/// The Posting Center on a test screen, driven by the keys of its boxes,
/// whatever server stands behind it.
class Desk {
  Desk(this.t, this.size);
  final WidgetTester t;
  final Size size;

  bool get phone => size.width < 700;

  Finder key(String k) => find.byKey(ValueKey(k));
  bool has(String k) => key(k).evaluate().isNotEmpty;

  /// Brings the box to the screen; one far down a list is not built yet.
  Future<void> see(String k) async {
    if (!has(k) && has('post-page')) {
      final page = find.descendant(
          of: key('post-page'), matching: find.byType(Scrollable));
      for (final step in [240.0, -240.0]) {
        for (var i = 0; i < 60 && !has(k); i++) {
          await t.drag(page.first, Offset(0, -step));
          await t.pump();
        }
      }
    }
    await t.ensureVisible(key(k).last);
    await t.pumpAndSettle();
  }

  Future<void> tap(String k) async {
    await see(k);
    await t.tap(key(k).last);
    await t.pumpAndSettle();
  }

  Future<void> text(String k, String v) async {
    await see(k);
    await t.enterText(key(k).last, v);
    await t.pumpAndSettle();
  }

  Future<void> choose(String k, String value) async {
    await tap(k);
    await t.tap(find.text(value).last);
    await t.pumpAndSettle();
  }

  Future<void> press(String words) async {
    await t.tap(find.text(words).last);
    await t.pumpAndSettle();
  }

  /// What the box [k] holds, and its name.
  TextField field(String k) => t.widget<TextField>(key(k).last);
  String box(String k) => field(k).controller!.text;
  String label(String k) => field(k).decoration!.labelText!;

  /// What stands at [k]; null when nothing does.
  String? say(String k) => has(k) ? t.widget<Text>(key(k).last).data : null;

  Future<void> top() async {
    await t.drag(key('post-page'), const Offset(0, 9000));
    await t.pumpAndSettle();
  }

  /// The posting window, with every row ticked.
  Future<void> post() async {
    await tap('posting-tick-all');
    await tap('posting-post');
  }

  /// The boxes at the top of it: SAR [rate] and, with its vendor, SAR
  /// [cost].
  Future<void> header({num? rate, num? cost, String? basis}) async {
    if (basis != null) await choose('post-rate-basis', basis);
    if (rate != null) {
      await choose('post-rate-currency', 'SAR');
      await text('post-rate-all', '$rate');
    }
    if (cost != null) {
      await tap('post-vendor-all');
      await press('Test Vendor One');
      await choose('post-cost-currency', 'SAR');
      await text('post-cost-all', '$cost');
    }
  }
}

/// With the fake server and the fake Daily ROE behind it.
class PostingDesk extends Desk {
  PostingDesk._(super.t, super.size, this.server, this.fx);
  final FakePostingServer server;
  final FakeFxApi fx;

  /// Opens the Posting Center on the list of the hotel stays, or of the
  /// visas.
  static Future<PostingDesk> open(WidgetTester t, List<PostingRow> rows,
      {Size size = const Size(1280, 1000),
      double pixels = 1,
      bool visas = false,
      bool profit = false,
      FakeFxApi? fx,
      Future<PickedTravellerFile?> Function()? file,
      void Function(FakePostingServer server)? before}) async {
    await t.runAsync(loadConsoleFonts);
    t.view.physicalSize = size * pixels;
    t.view.devicePixelRatio = pixels;
    addTearDown(t.view.reset);
    LastHotelBasis.forget();
    final server = FakePostingServer({for (final r in rows) r.id: r});
    before?.call(server);
    final rates = fx ?? FakeFxApi(server.roe);
    await t.pumpWidget(ProviderScope(
      overrides: [
        servicePostingApiProvider.overrideWithValue(server),
        visaTravelApiProvider.overrideWithValue(server),
        fxApiProvider.overrideWithValue(rates),
        fxCurrenciesProvider.overrideWith((_) async => const <FxCurrency>[]),
        profitVisibleProvider.overrideWithValue(profit),
        if (file != null) travellerFilePickerProvider.overrideWithValue(file),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: const Scaffold(body: SafeArea(child: ServicePostingScreen())),
        ),
      ),
    ));
    await t.pumpAndSettle();
    final desk = PostingDesk._(t, size, server, rates);
    if (!visas) await desk.tap('posting-service-hotel');
    return desk;
  }

  /// Presses Post and hands back what was sent.
  Future<
      ({
        List<String> ids,
        PostingWorkings workings,
        Map<String, num> rates,
        Map<String, ({String vendorId, num costPkr})> costs,
        Map<String, PostingFx> rateFx,
        Map<String, PostingFx> costFx,
      })> confirm() async {
    await tap('post-confirm');
    return server.posts.last;
  }
}
