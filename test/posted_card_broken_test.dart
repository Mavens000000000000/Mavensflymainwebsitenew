// The safety net and the windows of a posting (owner, 23 Dec: "I clicked it,
// and the screen went completely blank"). A card that cannot be drawn says so
// and closes, on a phone too, where nothing beside a window can be pressed;
// the window of a payment and that of a lead do the same. And the net does not
// swallow what is no fault: a refusal is still said in its own words. Made-up
// names only.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/routing/app_router.dart' show AdminErrorBoundary;
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/payment_rows.dart' show LedgerRow;
import 'package:mavensfly/features/admin/admin_finance_saas.dart'
    show PostingCenterScreen;
import 'package:mavensfly/features/admin/admin_leads.dart'
    show LeadDetailDialog;
import 'package:mavensfly/features/admin/payment_entry.dart'
    show showPaymentEntry;
import 'package:mavensfly/features/admin/posted_card.dart';

import 'support/accounts_desk.dart';

const laptop = Size(1366, 900);
const phone = Size(390, 844);

/// A payment whose record nobody can read.
class _Odd extends LedgerRow {
  _Odd(super.txns);
  @override
  bool get isShared => true;
  @override
  FinTxn get first => throw StateError('No such payment');
}

/// A lead whose record nobody can read.
class _OddLead extends Lead {
  const _OddLead()
    : super(
        id: 'l1',
        kind: LeadKind.inquiry,
        name: 'Bilal Aslam',
        phone: '0300 1112223',
        summary: '',
        dept: 'sales',
        status: LeadStatus.fresh,
      );
  @override
  Map<String, dynamic> get attribution => throw StateError('No such lead');
}

/// The words of a window that could not be drawn, whole on the screen, and
/// its Close, which leads back to the Posting Center. [cause] is the kind of
/// the fault: its text can hold a value of the record and is not shown.
Future<void> _saysSoAndCloses(WidgetTester t, String cause) async {
  // Reported too, once for each time it was built.
  expect(t.takeException(), isNotNull);
  expect(find.textContaining(cause), findsOneWidget);
  final close = key('broken-window-close');
  expect(close, findsOneWidget, reason: 'a way out');
  final at = t.getRect(close);
  final screen = Offset.zero & t.view.physicalSize;
  expect(
    screen.contains(at.topLeft) && screen.contains(at.bottomRight),
    isTrue,
    reason: 'Close stands at $at',
  );
  await t.tap(close);
  await settle(t);
  expect(find.byType(Dialog), findsNothing);
  expect(find.text('The console failed to render'), findsNothing);
  expect(key('posting-recent-entries'), findsOneWidget);
}

/// [body] on the Posting Center in a window of [size]. The console gives back
/// what it set for its net when it leaves the screen.
void _console(
  String what,
  Size size,
  Future<void> Function(WidgetTester t) body,
) => testWidgets(what, (t) async {
  await FakeServer().run(() async {
    await openDesk(
      t,
      // Behind the net, as the console shows it.
      const AdminErrorBoundary(child: Scaffold(body: PostingCenterScreen())),
      size: size,
    );
    await body(t);
    await t.pumpWidget(const SizedBox());
  });
});

void main() {
  setUpAll(installDesk);
  setUp(seedDesk);

  for (final (name, size) in [('laptop', laptop), ('phone', phone)]) {
    _console('a card that cannot be drawn says so and closes ($name)', size, (
      t,
    ) async {
      PostedPlace.of(t.element(find.byType(PostingCenterScreen))).show(
        // An entry without a line: no form writes one.
        const PostedEntry(
          kind: PostedKind.expense,
          number: 'MF-VCH-261224-000001',
          by: 'accounts@example.test',
        ),
      );
      await settle(t);
      await _saysSoAndCloses(t, 'No element');
      // The next posting has its card as ever.
      await postExpense(t);
      expect(key('posted-card'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    _console(
      'the window of a payment that cannot be drawn says so and closes '
      '($name)',
      size,
      (t) async {
        final page = t.element(find.byType(PostingCenterScreen));
        showPaymentEntry(page, page as WidgetRef, _Odd([deskRows().first]));
        await settle(t);
        await _saysSoAndCloses(t, 'Bad state');
      },
    );

    _console(
      'the window of a lead that cannot be drawn says so and closes '
      '($name)',
      size,
      (t) async {
        showDialog<void>(
          context: t.element(find.byType(PostingCenterScreen)),
          builder: (_) => const LeadDetailDialog(lead: _OddLead()),
        );
        await settle(t);
        await _saysSoAndCloses(t, 'Bad state');
      },
    );
  }

  _console('a refusal is still said in its own words, over the card', phone, (
    t,
  ) async {
    await postExpense(t);
    // Meanwhile the CEO closes the month.
    desk.docs['settings/books'] = {
      'closedUntilIso': DateTime.utc(2099).toIso8601String(),
    };
    await press(t, key('posted-view'));
    await press(t, key('voucher-detail-void'));
    expect(wordsIn(t, key('refusal')), contains('is closed'));
    expect(key('broken-window-close'), findsNothing);
    await t.tap(find.text('OK'));
    await settle(t);
    await t.tap(find.text('Close').last);
    await settle(t);
    expect(wordsIn(t, key('posted-card')), startsWith('Expense posted'));
    expect(t.takeException(), isNull);
  });
}
