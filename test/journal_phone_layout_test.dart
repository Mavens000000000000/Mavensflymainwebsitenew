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

void main() {
  for (final size in const [Size(360, 800), Size(390, 844)]) {
    testWidgets(
        'the entry window at ${size.width.round()} px: no overflow, the '
        'title in words, both legs and the doors on screen', (t) async {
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
      expect(find.byKey(const ValueKey('voucher-detail-dialog')),
          findsOneWidget);
      expect(find.text('Journal · JV-261222-100000'), findsOneWidget);
      expect(find.text('THE ENTRY — DEBIT / CREDIT'), findsOneWidget);
      expect(find.text('Dr'), findsOneWidget);
      expect(find.text('Cr'), findsOneWidget);
      expect(find.text('Debit PKR 45,000'), findsOneWidget);
      expect(find.text('Credit PKR 45,000'), findsOneWidget);
      expect(find.text('ALL LEGS OF THIS VOUCHER'), findsOneWidget);
      expect(find.text('Edit entry'), findsOneWidget);
      expect(find.text('Void entry'), findsOneWidget);
      expect(t.takeException(), isNull, reason: 'no overflow at this width');
      _insideScreen(t, size);
      // The title keeps its words: a column 40 px wide used to wrap it
      // letter by letter.
      final title = t.renderObject<RenderParagraph>(
          find.text('Journal · JV-261222-100000'));
      expect(title.size.width, greaterThan(150));
      // The doors still work here: Edit entry refuses in words.
      await t.tap(find.text('Edit entry'));
      await _settle(t);
      expect(find.byKey(const ValueKey('voucher-edit-refused')),
          findsOneWidget);
      expect(find.textContaining('This voucher has 2 lines'), findsOneWidget);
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
