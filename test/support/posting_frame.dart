// The Posting Center as staff open it: the side menu and the top bar take
// their room (248 px and 57 px, as in the console), and Accounts has it
// behind the tab "Sheet import" of the Posting Center, a desk as a page of
// its own. Every name, passport and account is made up.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart'
    show myBookingsProvider;
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/traveller_lists.dart'
    show PickedTravellerFile, travellerFilePickerProvider;
import 'package:mavensfly/features/admin/widgets/profit_gate.dart';

import 'fake_posting_server.dart';
import 'posting_desk.dart';
import 'test_output.dart';

/// An ordinary day at the visa desk: visas that wait for an account, for a
/// rate or for their travel dates, posted ones without dates (the red
/// notice), rows that came back and one nobody can match (the amber one).
List<PostingRow> ordinaryDay({int more = 6}) => [
      visaRow('2', 'Test Traveller One', dates: ('2027-01-10', '2027-01-25')),
      visaRow('3', 'Test Traveller Two'),
      visaRow('4', 'Test Traveller Three'),
      visaRow('5', 'Test Traveller Four', back: true),
      visaRow('6', 'Test Traveller Five', invoice: '', agent: 'AG2'),
      visaRow('7', 'Muhammad Abdullah Test Traveller Six', invoice: '',
          sale: 0),
      for (var i = 0; i < more; i++)
        visaRow('${8 + i}', 'Test Traveller ${_words[i % _words.length]}',
            invoice: '', dates: ('2027-01-10', '2027-01-25')),
    ];
const _words = ['Seven', 'Eight', 'Nine', 'Ten', 'Eleven', 'Twelve'];

/// What the manual check finds on such a day.
void ordinaryChecks(FakePostingServer s) => s.manual['visa'] = const [
      StuckRow(id: '2', name: 'Test Traveller One', passport: 'ZZ0000002',
          agentName: 'Test Agent One', amountPkr: 45000, invoice: 'MF-INV-1',
          paidPkr: 0, reason: 'Two lines may be this traveller\'s.'),
      StuckRow(id: '3', name: 'Test Traveller Two', passport: 'ZZ0000003',
          agentName: 'Test Agent One', amountPkr: 45000, invoice: 'MF-INV-1',
          paidPkr: 0, needsAccounts: true, reason: 'The vendor bill is paid.'),
    ];

class PostingFrame extends Desk {
  PostingFrame._(super.t, super.size, this.server);
  final FakePostingServer server;

  /// [desk]: a service desk, which has the page without the tabs.
  static Future<PostingFrame> open(WidgetTester t,
      {Size size = const Size(1366, 650),
      required FakePostingServer server,
      bool desk = false,
      bool night = false,
      bool profit = false,
      double pixels = 1,
      List<InvoiceDoc> invoices = const [],
      Future<PickedTravellerFile?> Function()? file}) async {
    await t.runAsync(loadConsoleFonts);
    t.view.physicalSize = size * pixels;
    t.view.devicePixelRatio = pixels;
    addTearDown(t.view.reset);
    consoleBrightness.value = night;
    addTearDown(() => consoleBrightness.value = false);
    const login = 'test-accounts';
    await t.pumpWidget(ProviderScope(
      overrides: [
        servicePostingApiProvider.overrideWithValue(server),
        visaTravelApiProvider.overrideWithValue(server),
        fxApiProvider.overrideWithValue(FakeFxApi(server.roe)),
        fxCurrenciesProvider.overrideWith((_) async => const <FxCurrency>[]),
        profitVisibleProvider.overrideWithValue(profit),
        if (file != null) travellerFilePickerProvider.overrideWithValue(file),
        staffSelfProvider.overrideWith((_) => Stream.value(const StaffMember(
            email: login,
            name: 'Test Accounts',
            department: Department.accounts))),
        finPermsProvider.overrideWithValue(const FinanceUser(
            email: login,
            role: 'accountant',
            perms: {'view': true, 'post': true, 'parties': true})),
        finTxnsProvider.overrideWith((_) => Stream.value(const <FinTxn>[])),
        partiesProvider.overrideWith((_) => Stream.value(const <Party>[])),
        invoicesProvider.overrideWith((_) => Stream.value(invoices)),
        finAccountsProvider
            .overrideWith((_) => Stream.value(const <FinAccount>[])),
        myBookingsProvider.overrideWithValue(const []),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(
              night ? ConsolePalette.night : ConsolePalette.light,
              AppTheme.console),
          home: Scaffold(
            body: Row(children: [
              if (size.width >= 1100)
                Container(
                    width: 248,
                    color: night ? null : Colors.white,
                    alignment: Alignment.topLeft,
                    padding: const EdgeInsets.all(16),
                    child: const Text('(menu)')),
              Expanded(
                child: Column(children: [
                  Container(
                      height: 56,
                      color: night ? null : Colors.white,
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: const Text('(top bar) Posting Center')),
                  const Divider(height: 1),
                  Expanded(
                      child: desk
                          ? const ServicePostingScreen()
                          : const PostingCenterScreen()),
                ]),
              ),
            ]),
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();
    final frame = PostingFrame._(t, size, server);
    if (!desk) await frame.tap('posting-tab-bulk');
    return frame;
  }

  /// Presses the row [k] at its left end, where its tick is: on a phone
  /// the middle of a row lies off the screen.
  Future<void> tick(String k) async {
    await t.tapAt(t.getRect(key(k)).centerLeft + const Offset(26, 0));
    await t.pumpAndSettle();
  }

  /// How many rows of the list a clerk sees whole.
  int get wholeRows {
    if (find.byType(ListView).evaluate().isEmpty) return 0;
    final list = t.getRect(find.byType(ListView).last);
    final bar = t.getRect(key('posting-bar'));
    final sees = Rect.fromLTRB(0, 57, size.width, bar.top).intersect(list);
    return find
        .byWidgetPredicate((w) =>
            w.key is ValueKey<String> &&
            (w.key as ValueKey<String>).value.startsWith('posting-row-'))
        .evaluate()
        .where((e) {
      final b = e.renderObject! as RenderBox;
      final at = b.localToGlobal(Offset.zero) & b.size;
      return at.top >= sees.top - 0.5 && at.bottom <= sees.bottom + 0.5;
    }).length;
  }

  /// What can be pressed and is smaller than a finger, 44 px each way,
  /// with its size. What a button is made of counts with it, and the tick
  /// of a row with the row: a press anywhere on it ticks.
  List<String> get small {
    bool pressed(Widget w) => switch (w) {
          final ButtonStyleButton b => b.onPressed != null,
          final IconButton b => b.onPressed != null,
          final RawChip b => b.onSelected != null || b.onPressed != null,
          final Checkbox b => b.onChanged != null,
          final InkWell b => b.onTap != null,
          _ => false,
        };
    bool within(Element e) {
      var is_ = false;
      e.visitAncestorElements((a) {
        is_ = pressed(a.widget) &&
            (a.widget is! InkWell ||
                e.widget is InkWell ||
                e.widget is Checkbox);
        return !is_;
      });
      return is_;
    }

    String named(Element e) {
      final out = <String>['${e.widget.key ?? ''}'];
      void read(Element x) {
        if (x.widget case final Text w) out.add(w.data ?? '');
        x.visitChildren(read);
      }

      read(e);
      return out.where((s) => s.isNotEmpty).take(2).join(' ');
    }

    return [
      for (final e in find.byWidgetPredicate(pressed).evaluate())
        if (!within(e))
          if (e.renderObject case final RenderBox b
              when b.size.shortestSide < 43.9)
            '${named(e)} ${b.size.width.round()}x${b.size.height.round()}',
    ];
  }

  /// Every text inside [k].
  List<String> words(String k) => [
        for (final w in t.widgetList<Text>(
            find.descendant(of: key(k).last, matching: find.byType(Text))))
          w.data ?? '',
      ];

  /// [k] stands whole on the screen and can be pressed.
  bool sees(String k) {
    if (!has(k)) return false;
    final r = t.getRect(key(k).last);
    return r.left >= 0 &&
        r.right <= size.width &&
        r.top >= 57 &&
        r.bottom <= size.height &&
        key(k).last.hitTestable().evaluate().isNotEmpty;
  }

  /// The screen as a picture, under build/test-output/[path].
  Future<void> shot(String path, {double ratio = 1}) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pump(const Duration(milliseconds: 400));
    final boundary = t.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('shot')));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: ratio);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      testOutputFile(path).writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }
}
