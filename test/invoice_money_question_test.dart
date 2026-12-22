// The question about the money received on an invoice that goes to another
// account (release 23 review, minor 3): on a phone with larger text the two
// answers, their explanations and "Back to the invoice" were a fixed block,
// and the question with its receipts got what was left, which could be
// nothing; with a long agency name Back could not be reached. Now the
// question, the receipts, both answers and Back are one scroll view, so
// everything can be reached at 360 x 640 with text 1.3 and long names.
//
// Also (minor 6): the explanation under each answer is its own, not the
// other's. Made-up agencies, in the console's own look and type.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/invoice_money_move.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/invoice_money_question.dart';

import 'support/console_look.dart';
import 'support/test_output.dart';

const _shortFrom = 'ZZ Al Noor Travels';
const _shortTo = 'ZZ Gill Travels';
const _longFrom =
    'ZZ Noor-ul-Haramain International Travels and Tours (Private) Limited';
const _longTo =
    'ZZ Karwan-e-Madinah Aviation, Hajj and Umrah Services Company, Sialkot';

Future<void> _loadFonts() async {
  Future<void> load(String family, String file) async {
    final loader = FontLoader(family)
      ..addFont(
        File(
          'assets/google_fonts/$file',
        ).readAsBytes().then((b) => ByteData.view(b.buffer)),
      );
    await loader.load();
  }

  await load('Inter', 'Inter-Regular.ttf');
  await load('Roboto', 'Inter-Regular.ttf');
  await load('Inter_w400', 'Inter-Regular.ttf');
  await load('Inter_w500', 'Inter-Medium.ttf');
  await load('Inter_w600', 'Inter-SemiBold.ttf');
  await load('Inter_w700', 'Inter-Bold.ttf');
  await loadMaterialIconsFont();
}

InvoiceDoc _doc(String from) => InvoiceDoc(
  id: 'i1',
  number: 'MF-INV-20261222-000123',
  customerName: from,
  phone: '+92 300 0000000',
  dept: 'umrah',
  agentId: 'a',
  partyType: 'b2b',
  paidPkr: 370368,
  items: const [InvoiceItem(title: 'Umrah package', unitPkr: 9876543)],
);

InvoiceMoney _money(String from, String to, int receipts) => InvoiceMoney(
  before: _doc(from),
  from: Party(id: 'a', name: from, type: 'agent'),
  to: Party(id: 'b', name: to, type: 'agent'),
  receipts: [
    for (var i = 0; i < receipts; i++)
      InvoiceReceived(
        entryId: 'e$i',
        number: 'MF-RCP-20261222-000123-P${123456 * (i + 1)}',
        amountPkr: 123456,
        date: DateTime(2026, 12, 22),
        method: 'Bank Transfer',
      ),
  ],
);

Future<void> _open(
  WidgetTester t,
  Size screen,
  double text,
  InvoiceMoney money,
  InvoiceDoc doc,
) async {
  t.view.physicalSize = screen;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: consoleTheme(ConsolePalette.light, AppTheme.console),
      builder: consoleLookBuilder,
      home: Scaffold(
        body: Builder(
          builder: (c) => Center(
            child: TextButton(
              key: const ValueKey('open'),
              onPressed: () => askInvoiceMoney(c, money, doc),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.byKey(const ValueKey('open')));
  await t.pumpAndSettle();
}

Finder get _question => find.byType(InvoiceMoneyQuestion);
Finder get _scroll => find.descendant(
  of: _question,
  matching: find.byType(SingleChildScrollView),
);
Finder _key(String k) => find.byKey(ValueKey(k));

void main() {
  setUpAll(_loadFonts);

  for (final (screen, text, long, receipts) in [
    (const Size(390, 664), 1.3, false, 1),
    (const Size(390, 664), 1.3, true, 3),
    (const Size(360, 640), 1.3, false, 1),
    (const Size(360, 640), 1.3, true, 3),
    (const Size(390, 664), 1.0, true, 1),
  ]) {
    testWidgets(
      'at ${screen.width.round()}x${screen.height.round()}, text $text, '
      '${long ? 'long' : 'normal'} names, $receipts receipt(s): the '
      'question, the receipts, both answers and Back are one scroll view '
      'and all in reach',
      (t) async {
        final from = long ? _longFrom : _shortFrom;
        final to = long ? _longTo : _shortTo;
        final money = _money(from, to, receipts);
        final doc = _doc(from);
        await _open(t, screen, text, money, doc);
        expect(t.takeException(), isNull, reason: 'a layout fault at opening');
        expect(_scroll, findsOneWidget);
        // One scroll view holds all of it.
        for (final f in [
          find.text(money.lead),
          find.text(money.heading),
          _key('invoice-money-move'),
          _key('invoice-money-leave'),
          _key('invoice-money-back'),
        ]) {
          expect(find.descendant(of: _scroll, matching: f), findsOneWidget);
        }
        // The question is what shows first.
        expect(
          find.text(money.lead).hitTestable(),
          findsOneWidget,
          reason: 'the question is not in sight when the window opens',
        );
        // Every answer, and the way back, can be reached and pressed.
        for (final k in [
          'invoice-money-move',
          'invoice-money-leave',
          'invoice-money-back',
        ]) {
          await t.ensureVisible(_key(k));
          await t.pumpAndSettle();
          expect(
            _key(k).hitTestable(),
            findsOneWidget,
            reason: '$k cannot be pressed',
          );
          final box = t.getRect(_key(k));
          expect(box.top, greaterThanOrEqualTo(0), reason: '$k is above');
          expect(
            box.bottom,
            lessThanOrEqualTo(screen.height),
            reason: '$k is below the screen',
          );
        }
        expect(t.takeException(), isNull);
        final viewport = t.getSize(_scroll).height;
        final state = t.state<ScrollableState>(
          find.descendant(of: _scroll, matching: find.byType(Scrollable)),
        );
        // ignore: avoid_print
        print(
          'money question ${screen.width.round()}x${screen.height.round()} '
          'x$text ${long ? 'long' : 'normal'} $receipts: scroll view '
          '${viewport.round()} px of '
          '${(viewport + state.position.maxScrollExtent).round()}; '
          'Back at y ${t.getRect(_key('invoice-money-back')).top.round()}',
        );
        // Back goes back without an answer.
        await t.tap(_key('invoice-money-back'));
        await t.pumpAndSettle();
        expect(_question, findsNothing);
      },
    );
  }

  testWidgets('each answer carries its own explanation, not the other\'s', (
    t,
  ) async {
    final money = _money(_shortFrom, _shortTo, 1);
    final doc = _doc(_shortFrom);
    await _open(t, const Size(1366, 650), 1.0, money, doc);
    final move = t.getRect(_key('invoice-money-move'));
    final leave = t.getRect(_key('invoice-money-leave'));
    final moveWords = t.getRect(find.text(money.moveWords(doc)));
    final leaveWords = t.getRect(find.text(money.leaveWords(doc)));
    // Under "Move": the receipt goes with the invoice.
    expect(money.moveWords(doc), contains('goes with it'));
    expect(money.moveWords(doc), contains('$_shortTo owes'));
    expect(moveWords.top, greaterThanOrEqualTo(move.bottom));
    expect(moveWords.bottom, lessThanOrEqualTo(leave.top));
    // Under "Leave": the money stays as money on account.
    expect(
      money.leaveWords(doc),
      startsWith('It is the money of $_shortFrom and stays there'),
    );
    expect(leaveWords.top, greaterThanOrEqualTo(leave.bottom));
    // The button labels name the same sides.
    expect(
      find.descendant(
        of: _key('invoice-money-leave'),
        matching: find.text('Leave it with $_shortFrom'),
      ),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });
}
