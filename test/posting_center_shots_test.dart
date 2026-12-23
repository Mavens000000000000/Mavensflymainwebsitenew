// Pictures of the Posting Center's windows after Release 4, on a laptop
// and on two phones, with the console's own fonts and theme:
//   build/test-output/posting-center/<name>-<width>.png
//
// Every name, passport and account is made up.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/visa_travel_report.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart';

import 'support/fake_posting_server.dart';
import 'support/test_output.dart';

const _d = '2027-01-10', _r = '2027-01-25';
const _laptop = Size(1280, 860);
const _phone = Size(390, 844), _smallPhone = Size(360, 740);

class _Shots {
  _Shots(this.t, this.size, this.server);
  final WidgetTester t;
  final Size size;
  final FakePostingServer server;

  Finder key(String k) => find.byKey(ValueKey(k));

  /// In the window on top: the list behind may have a box of that name.
  Future<void> tap(String k) async {
    // On a phone it may stand behind "More", or in a folded notice.
    for (final door in ['posting-more', 'posting-sync-alert']) {
      if (key(k).evaluate().isEmpty && key(door).evaluate().isNotEmpty) {
        await t.ensureVisible(key(door).last);
        await t.pumpAndSettle();
        await t.tap(key(door).last);
        await t.pumpAndSettle();
      }
    }
    await t.ensureVisible(key(k).last);
    await t.pumpAndSettle();
    await t.tap(key(k).last);
    await t.pumpAndSettle();
  }

  /// A row of a list: near its corner, because on a phone it can be
  /// taller than the window it is in.
  Future<void> row(String k) async {
    for (var i = 0; i < 8 && key(k).evaluate().isEmpty; i++) {
      await t.drag(find.byType(Scrollable).first, const Offset(0, -500));
      await t.pumpAndSettle();
    }
    await t.ensureVisible(key(k).first);
    await t.pumpAndSettle();
    await t.tapAt(t.getTopLeft(key(k).first) + const Offset(24, 24));
    await t.pumpAndSettle();
  }

  Future<void> text(String k, String v) async {
    await t.ensureVisible(key(k));
    await t.enterText(key(k), v);
    await t.pumpAndSettle();
  }

  Future<void> account(String name) async {
    await tap('posting-entry-agent');
    await t.tap(find.text(name).last);
    await t.pumpAndSettle();
  }

  /// [day] of this month, or its last day when it is shorter.
  Future<void> pick(String k, int day) async {
    final now = DateTime.now();
    final last = DateUtils.getDaysInMonth(now.year, now.month);
    await tap(k);
    await t.tap(find.text('${day > last ? last : day}').last);
    await t.pump();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
  }

  /// How many lines [text] takes in the window on top.
  int lines(String text) => t
      .renderObject<RenderParagraph>(find.descendant(
          of: find.byType(AlertDialog).last, matching: find.text(text)).first)
      .getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: text.length))
      .map((b) => b.top.round())
      .toSet()
      .length;

  Future<void> shot(String name) async {
    // The typing cursor would blink in and out of the picture.
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    // What does not fit on a phone yet is reported while it is laid out.
    while (t.takeException() != null) {}
    final boundary = t
        .renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      testOutputFile('posting-center/$name-${size.width.toInt()}.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }
}

/// Draws the pictures of [draw] at every width.
void _each(String what, List<PostingRow> Function() rows,
    Future<void> Function(_Shots s) draw,
    {void Function(FakePostingServer)? before, Widget? screen}) {
  for (final size in const [_laptop, _phone, _smallPhone]) {
    testWidgets('$what, ${size.width.toInt()} wide', (t) async {
      await t.runAsync(loadConsoleFonts);
      t.view.physicalSize = size * 2;
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      final server = FakePostingServer({for (final r in rows()) r.id: r});
      before?.call(server);
      // A line that runs over on the phone is part C's; the picture is
      // still wanted.
      final keep = FlutterError.onError;
      FlutterError.onError = (e) {
        if (!'${e.exception}'.contains('overflowed')) keep?.call(e);
      };
      addTearDown(() => FlutterError.onError = keep);
      // Real shadows, not the solid frames tests draw in their place.
      debugDisableShadows = false;
      await t.pumpWidget(ProviderScope(
        overrides: [
          servicePostingApiProvider.overrideWithValue(server),
          visaTravelApiProvider.overrideWithValue(server),
          fxCurrenciesProvider.overrideWith((_) async => const <FxCurrency>[]),
        ],
        child: RepaintBoundary(
          key: const ValueKey('shot'),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: consoleTheme(ConsolePalette.light, AppTheme.console),
            home: Scaffold(
                body: SafeArea(child: screen ?? const ServicePostingScreen())),
          ),
        ),
      ));
      await t.pumpAndSettle();
      try {
        await draw(_Shots(t, size, server));
      } finally {
        FlutterError.onError = keep;
        debugDisableShadows = true;
      }
    });
  }
}

void main() {
  const held = StuckRow(id: '1', name: 'Test Traveller One',
      passport: 'ZZ0000001', agentName: 'Test Agent One', amountPkr: 45000,
      invoice: 'MF-INV-20261220-0004', paidPkr: 0, needsAccounts: true,
      reason: 'Taken off the invoice. Vendor bill MF-INV-20261220-0004-COST-1 '
          'is paid (MF-PV-20261221-0001, PKR 30,000) and is dated in November '
          '2026, which is closed.');
  const stuck = StuckRow(id: '3', name: 'Test Traveller Three',
      passport: 'ZZ0000003', agentName: 'Test Agent One', amountPkr: 38000,
      invoice: 'MF-INV-20261220-0004', paidPkr: 20000,
      bill: 'MF-INV-20261220-0004-COST-3', billPkr: 25000,
      vendorName: 'Test Vendor Two', reason: 'Taken off the invoice');
  const check = StuckRow(id: '2', name: 'Test Traveller Two',
      passport: 'ZZ0000002', agentName: 'Test Agent Two', amountPkr: 45000,
      invoice: 'MF-INV-20261220-0007', paidPkr: 0,
      invoiceStatus: 'unpaid', reasonCode: 'no-line-match',
      bill: 'MF-INV-20261220-0007-COST-2', billPkr: 30000,
      vendorName: 'Test Vendor One',
      openLines: [
        (line: 1, title: 'Umrah visa for Mr Two', amountPkr: 52000,
            single: true, named: false),
        (line: 2, title: 'Umrah visas, second group', amountPkr: 135000,
            single: false, named: false),
      ],
      reason: 'Posted to Test Agent Two on invoice MF-INV-20261220-0007, but '
          "no line on that invoice carries this traveller's name or passport "
          '— the line may be grouped or renamed.');

  const sameName = 'Same name as Test Traveller Six on invoice '
      'MF-INV-20261221-0011 (Test Agent One), but there is no passport to '
      'compare and this row has no agent. Post it only if it is a different '
      'person. If it is the same person, set it aside: MF-INV-20261221-0011 '
      'already bills them.';
  const flagged = StuckRow(id: '6', name: 'Test Traveller Six', passport: '',
      agentName: '', amountPkr: 45000, invoice: 'MF-INV-20261221-0011',
      paidPkr: 0, invoiceStatus: 'unpaid', reasonCode: 'same-name',
      notPosted: true, reason: sameName);

  _each('the notices and the Review window', () => [
        visaRow('1', 'Test Traveller One', dates: (_d, _r)),
        visaRow('2', 'Test Traveller Two'),
        visaRow('3', 'Test Traveller Three', dates: (_d, _r)),
        visaRow('4', 'Test Traveller Four', back: true, dates: (_d, _r)),
        visaRow('5', 'Test Traveller Five', back: true, putBack: true,
            dates: (_d, _r)),
        visaRow('6', 'Test Traveller Six', back: true, linkCheck: sameName),
      ], (s) async {
    await s.shot('01-notices');
    await s.tap('posting-sync-alert-check');
    await s.shot('02-review-needs-accounts');
    await s.t.scrollUntilVisible(s.key('manual-row-6'), 120,
        scrollable: find.descendant(of: s.key('manual-check-list'),
            matching: find.byType(Scrollable)).first);
    await s.t.ensureVisible(s.key('manual-row-6'));
    await s.shot('34-review-check-manually');
    await s.t.drag(s.key('manual-check-list'), const Offset(0, 2000));
    await s.t.pumpAndSettle();
    await s.tap('manual-unpost-2');
    await s.shot('26-review-not-on-the-invoice');
    await s.t.tap(find.text('Cancel'));
    await s.t.pumpAndSettle();
    await s.tap('manual-line-of-2');
    await s.shot('28-review-which-line-is-his');
    await s.tap('manual-line-his-1');
    await s.shot('27-review-after-an-answer');
  }, before: (s) {
    s.stuck['visa'] = [stuck];
    s.manual['visa'] = [held, check, flagged];
  });

  _each('an entry to check in the Unposted list, and the Post window', () => [
        visaRow('1', 'Test Traveller One', back: true, cost: 30000,
            costFx: (currency: 'SAR', amount: '400', rate: '75')),
        visaRow('6', 'Test Traveller Six', back: true, linkCheck: sameName),
        visaRow('7', 'Test Traveller Seven', back: true, sale: 0),
      ], (s) async {
    await s.tap('posting-view-unallocated');
    await s.t.ensureVisible(s.key('posting-row-7'));
    await s.t.pumpAndSettle();
    if (s.size.width < 700) {
      // The list goes on to the right: its badge is there.
      await s.t.ensureVisible(find.byWidgetPredicate(
          (w) => w is StatusChip && w.text == 'Check manually').first);
      await s.t.pumpAndSettle();
    }
    await s.shot('35-unposted-check-manually');
    await s.tap('posting-view-6');
    await s.shot('36-entry-check-manually');
    await s.t.tap(find.text('Close').last);
    await s.t.pumpAndSettle();
    await s.tap('posting-tick-all');
    await s.tap('posting-post');
    await s.shot('37-post-window');
  });

  _each('the Post window for visas with dates of their own', () => [
        visaRow('1', 'Test Traveller One', back: true, dates: (_d, _r)),
        visaRow('2', 'Test Traveller Two', back: true,
            dates: ('2027-02-03', '2027-02-17')),
        visaRow('3', 'Test Traveller Three', back: true),
      ], (s) async {
    await s.tap('posting-view-unallocated');
    await s.tap('posting-tick-all');
    await s.tap('posting-post');
    await s.t.ensureVisible(s.key('post-travel-dates'));
    await s.t.pumpAndSettle();
    await s.shot('38-post-window-own-dates');
    await s.pick('travel-departure', 26);
    await s.pick('travel-return', 31);
    await s.t.ensureVisible(s.key('post-travel-dates'));
    await s.t.pumpAndSettle();
    await s.shot('39-post-window-dates-filled');
  });

  _each('the full-screen list of travellers', () => [
        for (var i = 1; i <= 14; i++)
          visaRow('$i', 'Test Traveller $i', back: true, dates: (_d, _r)),
      ], (s) async {
    await s.tap('posting-view-more');
    await s.shot('29-full-screen-list');
    for (final i in [1, 2, 3]) {
      await s.t.tap(find.text('Test Traveller $i').last);
      await s.t.pumpAndSettle();
    }
    await s.shot('30-full-screen-list-ticked');
    // The account shows its own travellers only: the three that are
    // given to it.
    Future<void> show(String account) async {
      await s.tap('posting-full-agent');
      await s.t.tap(find.text(account).last);
      await s.t.pumpAndSettle();
    }

    await show('Test Agent Two');
    await s.tap('posting-full-allocate');
    await s.shot('33-full-screen-list-one-account');
    await show('All accounts — show everyone');
    await s.text('posting-full-search', 'Traveller 1');
    await s.shot('31-full-screen-list-searched');
    await s.tap('posting-full-close');
    await s.t.ensureVisible(s.key('posting-search'));
    await s.t.pumpAndSettle();
    await s.shot('32-back-on-the-screen');
  });

  _each('the window of a posted entry', () => [
        visaRow('1', 'Test Traveller One',
            invoice: 'MF-INV-20261220-0004', dates: (_d, _r), cost: 30000,
            costFx: (currency: 'SAR', amount: '400', rate: '75')),
      ], (s) async {
    await s.tap('posting-view-posted');
    await s.tap('posting-view-1');
    await s.shot('03-posted-view');
    // Read in one piece on a phone too.
    for (final v in ['ZZ0000001', _d, _r, 'PKR 45,000']) {
      expect(s.lines(v), 1, reason: v);
    }
    await s.tap('posting-entry-edit');
    await s.shot('04-posted-edit');
    await s.t.ensureVisible(s.key('posting-entry-reason'));
    await s.t.pumpAndSettle();
    await s.shot('40-posted-edit-cost-in-riyals');
    s.server.refuseEdit = 'Vendor bill MF-INV-20261220-0004-COST-1 is paid '
        '(MF-PV-20261221-0001, PKR 30,000), so its cost cannot be changed '
        'here. Nothing was saved. To save your other changes, leave the '
        'vendor and the cost as they are.';
    await s.text('posting-entry-cost', '32000');
    await s.tap('posting-entry-save');
    // As it is left: the form still stands at the cost box.
    await s.shot('05-posted-edit-refused');
  });

  _each('the window of a posted visa on a desk', () => [
        visaRow('1', 'Test Traveller One', invoice: 'MF-INV-20261220-0004'),
      ], (s) async {
    await s.tap('posting-view-posted');
    await s.tap('posting-view-1');
    await s.tap('posting-entry-edit');
    await s.pick('travel-departure', 26);
    await s.shot('06-desk-dates-only');
    expect(s.lines('TRAVELLING DATES'), 1);
  }, before: (s) => s.canPost = false);

  _each('the popup of visas without travel dates', () => [
        // Four of one agent on an invoice, one on another; two of the next.
        for (var i = 1; i <= 7; i++)
          visaRow('$i', 'Test Traveller $i',
              agent: i > 5 ? 'AG2' : 'AG1',
              invoice: 'MF-INV-20261220-000${i <= 4 ? 1 : i <= 5 ? 2 : 3}',
              dates: i == 3 ? (_d, '') : ('', '')),
      ], (s) async {
    if (find.text('See Posted').evaluate().isEmpty) {
      await s.tap('posting-missing-dates-alert');
    }
    await s.t.tap(find.text('See Posted'));
    await s.t.pumpAndSettle();
    await s.shot('07-missing-dates');
    await s.row('missing-dates-agent-AG1');
    await s.shot('22-missing-dates-invoices');
    await s.row('missing-dates-invoice-MF-INV-20261220-0001');
    await s.shot('23-missing-dates-travellers');
    await s.row('missing-dates-row-1');
    await s.tap('posting-entry-edit');
    await s.pick('travel-departure', 26);
    await s.pick('travel-return', 31);
    await s.tap('posting-entry-save');
    await s.shot('08-missing-dates-after-a-save');
    s.server.refuseDates['4'] = 'This visa is not posted any more.';
    await s.pick('travel-departure', 26);
    await s.pick('travel-return', 31);
    await s.tap('missing-dates-apply-all');
    await s.shot('24-missing-dates-one-refused');
    s.server.refuseDates.clear();
    await s.tap('missing-dates-apply-all');
    await s.shot('25-missing-dates-applied-to-all');
  });

  _each('the popup of rows back to Unposted', () => [
        for (var i = 1; i <= 3; i++)
          visaRow('$i', 'Test Traveller $i',
              back: true,
              dates: (_d, _r),
              cost: i == 1 ? 30000 : 0,
              pricedAt: i == 1
                  ? (currency: 'SAR', amount: '600', rate: '75')
                  : null,
              description: i == 1 ? 'Group of twelve, December' : ''),
      ], (s) async {
    await s.tap('posting-sync-alert-view');
    await s.shot('09-returned-rows');
    await s.row('returned-row-1');
    await s.tap('posting-entry-edit');
    await s.account('Test Agent Two');
    await s.shot('10-unposted-edit-save-and-post');
    await s.t.ensureVisible(s.key('posting-entry-description'));
    await s.t.pumpAndSettle();
    await s.shot('21-unposted-edit-price-and-description');
    s.server.blockPost = 'Validation required';
    await s.tap('posting-entry-save');
    await s.shot('11-saved-but-not-posted');
    s.server.blockPost = null;
    await s.tap('posting-entry-save');
    await s.shot('12-returned-rows-after-a-post');
  });

  _each('an entry that is not posted, on a login that may not post', () => [
        visaRow('1', 'Test Traveller One', back: true, dates: (_d, _r)),
      ], (s) async {
    await s.tap('posting-view-unallocated');
    await s.tap('posting-view-1');
    await s.tap('posting-entry-edit');
    await s.account('Test Agent Two');
    await s.shot('13-import-only-edit');
    await s.tap('posting-entry-save');
    await s.shot('14-import-only-saved');
    await s.tap('posting-view-all');
    await s.tap('posting-edit-1');
    await s.shot('15-pencil');
  }, before: (s) => s.canPost = false);

  _each('an entry that was set aside', () => [
        visaRow('1', 'Test Traveller One',
            back: true, aside: true, dates: (_d, _r)),
      ], (s) async {
    await s.tap('posting-view-failed');
    await s.tap('posting-view-1');
    await s.shot('19-set-aside');
    await s.tap('posting-entry-edit');
    await s.account('Test Agent Two');
    await s.shot('20-set-aside-edit');
  });

  _each('a text that is not a date', () => [
        visaRow('1', 'Test Traveller One', sheet: ('30/02/2027', _r)),
      ], (s) async {
    await s.tap('posting-view-posted');
    await s.tap('posting-view-1');
    await s.tap('posting-entry-edit');
    await s.shot('16-not-a-date');
  });

  _each('the red banner of travel tracking', () => const [], (s) async {
    await s.shot('41-tracking-missing-dates');
  }, screen: const VisaTravelReportScreen(),
      before: (s) => s.trackUndated = true);

  _each('travel tracking for Accounts', () => const [], (s) async {
    await s.row('travel-row-r1');
    await s.shot('17-tracking-accounts');
    await s.tap('travel-edit');
    await s.shot('18-tracking-accounts-dates');
  }, screen: const VisaTravelReportScreen());
}
