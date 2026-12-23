// The journal on a phone (22 Dec): the entry window that the posted card and
// the Recent 10 row open was unusable at 360 and 390 px (the title wrapped
// letter by letter beside the tags, the Dr/Cr table overflowed and got no
// height), and the pinned bar's DEBITS / CREDITS figures read 'PKR 108…'
// beside the Post button. Real screens, the console's own fonts, made-up
// names only.
// ignore_for_file: depend_on_referenced_packages
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart'
    show showVoucherDetail;
import 'package:mavensfly/features/admin/admin_journal.dart';
import 'package:mavensfly/features/admin/admin_providers.dart'
    show
        AdminRepo,
        adminRepoProvider,
        finPermsProvider,
        invoicesProvider,
        staffSelfProvider;

import 'support/test_output.dart';

const _accounts = [
  FinAccount(id: 'bank_one', name: 'Sample Bank', type: AccountType.asset,
      group: 'Cash & Bank', isCash: true),
  FinAccount(id: kAgentsSubHeadId, name: 'Receivable - Travel Agents',
      type: AccountType.asset, group: 'Receivables'),
  FinAccount(id: 'clear_a', name: 'Journal Clearing',
      type: AccountType.equity, group: 'System'),
];
const _agent = Party(id: 'p1', name: 'Sample Agent', type: 'agent',
    code: 'AG-9001');
const _ceo = StaffMember(
    email: 'ceo@example.test',
    name: 'Sample CEO',
    department: Department.superAdmin);

class _Repo extends AdminRepo {
  _Repo() : super(null);
}

class _Fx extends FxApi {
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      FxStamp(currency: currency, missing: true, canOverride: true);
}

/// A journal of two lines, as the window writes it, under a number as long
/// as the console draws them.
final _journal = buildJournalTxns(
  lines: [
    (
      accountId: kAgentsSubHeadId,
      partyId: 'p1',
      debit: true,
      amount: 45000,
      showCurrency: 'PKR',
      showRate: 1,
    ),
    (
      accountId: 'bank_one',
      partyId: null,
      debit: false,
      amount: 45000,
      showCurrency: 'PKR',
      showRate: 1,
    ),
  ],
  clearingId: 'clear_a',
  date: DateTime(2026, 12, 22),
  narration: 'Sample adjustment',
  refNo: 'JV-261222-100000',
  approved: true,
  createdBy: 'ceo@example.test',
).indexed.map((e) => FinTxn.fromMap('JV-261222-100000-L${e.$1 + 1}',
    e.$2.toMap())).toList();

Future<void> _loadFonts() async {
  Future<void> load(String family, String file) async {
    final loader = FontLoader(family)
      ..addFont(File('assets/google_fonts/$file')
          .readAsBytes()
          .then((b) => ByteData.view(b.buffer)));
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

Widget _app(Widget child) => ProviderScope(
      overrides: [
        adminRepoProvider.overrideWithValue(_Repo()),
        finPermsProvider.overrideWithValue(
            const FinanceUser(email: 'ceo@example.test', admin: true)),
        staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
        finAccountsProvider.overrideWith((ref) => Stream.value(_accounts)),
        partiesProvider.overrideWith((ref) => Stream.value(const [_agent])),
        invoicesProvider.overrideWith((ref) => Stream.value(const [])),
        finTxnsProvider.overrideWith((ref) => Stream.value(_journal)),
        docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
        fxApiProvider.overrideWithValue(_Fx()),
        fxCurrenciesProvider.overrideWith((ref) async => const <FxCurrency>[]),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(body: child),
      ),
    );

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

Future<void> _phone(WidgetTester t, Size size) async {
  await t.runAsync(_loadFonts);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

/// A phone never has to scroll sideways: every widget on screen ends
/// inside the window's width.
void _insideScreen(WidgetTester t, Size size) {
  for (final box in t.renderObjectList<RenderBox>(find.byType(Text))) {
    if (!box.hasSize) continue;
    final right = box.localToGlobal(Offset(box.size.width, 0)).dx;
    expect(right, lessThanOrEqualTo(size.width + 0.5),
        reason: 'a text reaches past the right edge of the screen');
  }
}

/// Opens the entry window of the journal in a window of [size].
Future<void> _openEntry(WidgetTester t, Size size) async {
  await _phone(t, size);
  await t.pumpWidget(_app(Builder(
    builder: (context) => TextButton(
      onPressed: () => showVoucherDetail(context, _journal.first),
      child: const Text('open'),
    ),
  )));
  await _settle(t);
  await t.tap(find.text('open'));
  await _settle(t);
  expect(find.byKey(const ValueKey('voucher-detail-dialog')), findsOneWidget);
}

/// On how many lines the words of [text] are drawn.
int _linesOf(WidgetTester t, Finder text) {
  final p = t.renderObject<RenderParagraph>(text);
  return {
    for (final box in p.getBoxesForSelection(TextSelection(
        baseOffset: 0, extentOffset: p.text.toPlainText().length)))
      box.top.round(),
  }.length;
}

/// An account's name in the Dr / Cr table (the legs under it name the
/// accounts again, inside longer lines).
Finder _account(String name) => find.byWidgetPredicate(
    (w) => w is Text && w.data == name && w.style?.fontSize == 14);

void main() {
  for (final size in const [Size(360, 800), Size(390, 844)]) {
    testWidgets(
        'the entry window at ${size.width.round()} px: no overflow, the '
        'title in words, both legs and the doors on screen', (t) async {
      await _openEntry(t, size);
      // The title is two texts on a phone: what the entry is, and its
      // number on a line of its own under it.
      final number = find.byKey(const ValueKey('voucher-detail-ref'));
      expect(t.widget<Text>(number).data, 'JV-261222-100000');
      final kind = find.descendant(
          of: find.ancestor(of: number, matching: find.byType(Column)).first,
          matching: find.text('Journal'));
      expect(kind, findsOneWidget);
      expect(t.getTopLeft(number).dy,
          greaterThanOrEqualTo(t.getBottomLeft(kind).dy));
      expect(find.text('THE ENTRY — DEBIT / CREDIT'), findsOneWidget);
      expect(find.text('Dr'), findsOneWidget);
      expect(find.text('Cr'), findsOneWidget);
      expect(find.text('Debit PKR 45,000'), findsOneWidget);
      expect(find.text('Credit PKR 45,000'), findsOneWidget);
      expect(find.text('ALL LINES OF THIS ENTRY'), findsOneWidget);
      expect(find.text('Edit entry'), findsOneWidget);
      expect(find.text('Void entry'), findsOneWidget);
      expect(t.takeException(), isNull, reason: 'no overflow at this width');
      _insideScreen(t, size);
      // The title keeps its words: a column 40 px wide used to wrap it
      // letter by letter. Each of its two texts has room and stands on
      // one line, and the tag and the status are under them, not beside.
      for (final text in [kind, number]) {
        expect(t.renderObject<RenderParagraph>(text).constraints.maxWidth,
            greaterThan(150));
        expect(_linesOf(t, text), 1,
            reason: 'the title of the window is broken over lines');
      }
      expect(t.getTopLeft(find.text('POSTED')).dy,
          greaterThanOrEqualTo(t.getBottomLeft(number).dy));
      // The doors still work here: Edit entry opens the narration of this
      // line under the "Edit the whole voucher" box (Release 3).
      await t.tap(find.text('Edit entry'));
      await _settle(t);
      expect(find.byKey(const ValueKey('voucher-edit-whole')), findsOneWidget);
      expect(find.textContaining('is one entry of 2 lines'), findsOneWidget);
      expect(find.byKey(const ValueKey('voucher-edit-amount')), findsNothing);
      expect(t.takeException(), isNull);
      _insideScreen(t, size);
    });
  }

  // Half a tablet's screen, or a laptop's console zoomed for reading: from
  // 480 px up the two 130 px money columns came back and left the account
  // 18 to 90 px, letter by letter again. The table keeps one amount under
  // each account until both columns and the names have room.
  for (final width in const [480.0, 500.0, 547.0, 559.0]) {
    testWidgets(
        'the entry window at ${width.round()} px: the accounts are read '
        'whole, one amount under each', (t) async {
      final size = Size(width, 900);
      await _openEntry(t, size);
      expect(find.text('Debit PKR 45,000'), findsOneWidget);
      expect(find.text('Credit PKR 45,000'), findsOneWidget);
      expect(find.text('DEBIT (PKR)'), findsNothing);
      for (final name in ['Receivable - Travel Agents', 'Journal Clearing']) {
        expect(_linesOf(t, _account(name).first), 1,
            reason: '"$name" is broken over lines');
      }
      expect(find.byKey(const ValueKey('voucher-detail-ref')), findsOneWidget);
      expect(t.takeException(), isNull);
      _insideScreen(t, size);
    });
  }

  // The laptop's window, as it was: the title in one text with the tag, the
  // status and the cross beside its first line, and the two money columns.
  for (final width in const [600.0, 1280.0]) {
    testWidgets(
        'the entry window at ${width.round()} px: the title in one text, the '
        'tags at its top, debit and credit in their own columns', (t) async {
      final size = Size(width, 900);
      await _openEntry(t, size);
      final title = find.text('Journal · JV-261222-100000');
      expect(title, findsOneWidget);
      expect(find.byKey(const ValueKey('voucher-detail-ref')), findsNothing);
      expect(find.text('DEBIT (PKR)'), findsOneWidget);
      expect(find.text('CREDIT (PKR)'), findsOneWidget);
      // One figure and one dash on each line, and both totals.
      expect(find.text('45,000'), findsNWidgets(4));
      expect(find.text('—'), findsNWidgets(2));
      for (final name in ['Receivable - Travel Agents', 'Journal Clearing']) {
        expect(_linesOf(t, _account(name).first), lessThanOrEqualTo(2),
            reason: '"$name" is broken letter by letter');
      }
      // The status and the cross stand with the first line of the title,
      // not half way down a long one.
      final top = t.getTopLeft(title).dy;
      expect(t.getTopLeft(find.text('POSTED')).dy - top, lessThan(12));
      expect(t.getTopLeft(find.byTooltip('Close')).dy - top, lessThan(12));
      expect(t.takeException(), isNull);
      _insideScreen(t, size);
    });
  }

  testWidgets(
      'the pinned bar at 360 px: DEBITS and CREDITS are read in full beside '
      'nothing, the chip and Post journal under them', (t) async {
    await _phone(t, const Size(360, 800));
    await t.pumpWidget(_app(const JournalEntryScreen()));
    await _settle(t);
    Future<void> line(int i, String name, String amount) async {
      final field = find.byKey(ValueKey('journal-account-field-$i'));
      await t.ensureVisible(field);
      await _settle(t);
      await t.enterText(field, name);
      await _settle(t);
      await t.tap(find.text(name).last);
      await _settle(t);
      final box = find.descendant(
          of: find.byKey(ValueKey('journal-amount-$i')),
          matching: find.byType(EditableText),
          matchRoot: true);
      await t.ensureVisible(box);
      await t.enterText(box, amount);
      await _settle(t);
    }

    await line(0, 'Sample Agent', '108570');
    await line(1, 'Sample Bank', '108570');
    expect(find.text('BALANCED'), findsOneWidget);
    expect(find.text('Post journal'), findsOneWidget);
    expect(find.text('DEBITS'), findsOneWidget);
    expect(find.text('CREDITS'), findsOneWidget);
    // Every figure of the bar is whole: none was cut to 'PKR 108…'.
    final figures = t.renderObjectList<RenderParagraph>(
        find.text('PKR 108,570'));
    expect(figures, isNotEmpty);
    for (final p in figures) {
      expect(p.didExceedMaxLines, isFalse,
          reason: 'the figure the operator confirms is cut short');
    }
    expect(t.takeException(), isNull);
    _insideScreen(t, const Size(360, 800));
  });
}
