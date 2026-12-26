// The Summary of a quotation in the console (owner, 23 December 2026): the
// editor on a laptop, a tablet and a phone, the card of the list and the
// words of the e-mail. Every figure stands once, in a bar of its own, white
// and bold, all of one size; and it stands where it is seen without
// scrolling. The record of a quotation: test/quotation_detail_test.dart.
// Made-up people and hotels only.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_builder.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_list.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/quotation/quotation_draft_store.dart';

import 'support/console_look.dart';
import 'support/quotation_cases.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/summary_bars.dart';

const _rep = StaffMember(
  email: 'sana@example.test',
  name: 'Sana Khalid',
  department: Department.superAdmin,
);

const _hotels = 2, _price = 6, _review = 7;

Widget _app(Widget home, {double text = 1, List overrides = const []}) =>
    ProviderScope(
      overrides: [...overrides],
      child: MaterialApp(
        theme: AppTheme.console,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(text)),
          child: consoleLookBuilder(context, child),
        ),
        home: home,
      ),
    );

void _window(WidgetTester t, Size size, {bool night = false}) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  if (night) {
    consoleBrightness.value = true;
    addTearDown(() => consoleBrightness.value = false);
  }
}

Future<void> _editor(
  WidgetTester t,
  QuotationDraft draft,
  Size size, {
  int step = _hotels,
  bool night = false,
  double text = 1,
}) async {
  _window(t, size, night: night);
  await t.pumpWidget(
    _app(
      AdminQuotationBuilder(
        viewer: _rep,
        header: draft.header,
        type: draft.type,
        adapter: const UnconnectedQuotationAdapter(),
        initialDraft: draft,
        initialStep: step,
        loadAgents: () async => const [],
        dailyRate: (c) async =>
            FxStamp(currency: c, missing: true, message: 'none'),
      ),
      text: text,
    ),
  );
  await t.pumpAndSettle();
}

/// The e-mail server, which sends nothing.
class _Mail implements DocumentEmailApi {
  @override
  Future<List<DocEmailRecord>?> history(DocEmailKind k, String n) async =>
      const [];
  @override
  Future<Set<String>?> sentNumbers(DocEmailKind k) async => const {};
  @override
  Future<MailboxStatus?> mailboxes() async => (company: true, gmail: true);
  @override
  Future<void> send(DocumentEmailRequest request) async {}
}

Future<void> _list(WidgetTester t, QuotationDraft? saved, Size size) async {
  _window(t, size);
  await t.pumpWidget(
    _app(
      Scaffold(
        body: AdminQuotationList(
          viewer: _rep,
          draftStore: QuotationDraftStore(),
          adapter: OneQuotation(
            saved,
            rows: [
              QuotationRow(
                number: caseNumber,
                date: DateTime(2026, 12, 20),
                customer: 'Imaginary Family',
                type: QuotationType.umrahFullPackage,
                clientType: QuotationClientType.b2c,
                totalPax: 5,
                netTotalPkr: 1250000,
                status: QuotationStatus.sent,
                preparedBy: 'Sana Khalid',
              ),
            ],
          ),
        ),
      ),
      overrides: [documentEmailApiProvider.overrideWithValue(_Mail())],
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  setUpAll(loadConsoleFonts);

  group('the editor', () {
    for (final (what, size) in const [
      ('a laptop', Size(1366, 900)),
      ('a short laptop', Size(1366, 650)),
      ('a tablet', Size(820, 1180)),
      ('a phone', Size(390, 844)),
    ]) {
      for (final (name, step) in const [
        ('Hotels', _hotels),
        ('Price summary', _price),
        ('Review & save', _review),
      ]) {
        testWidgets('$what, $name: four bars, in sight, each figure once', (
          t,
        ) async {
          await _editor(t, quotationOf(agreedCase), size, step: step);
          expectBars(t, barsOf(agreedCase), rate: '1 SAR = PKR 76');
          // The total stood here up to three times, in three sizes, and
          // the riyals beside it in small print.
          expect(find.textContaining('1,250,000'), findsOneWidget);
          // The riyals stand once in the bars. On Price summary the box
          // where the total is typed in rupees (owner, 25 Dec) names
          // them once more, in the line under it that says what typing
          // there does: once in the bars, once in that line, nowhere
          // else.
          expect(
            find.textContaining('16,447'),
            name == 'Price summary' ? findsNWidgets(2) : findsOneWidget,
          );
          if (name == 'Price summary') {
            expect(find.textContaining('NET SAR 16,447'), findsOneWidget);
          }
          expect(find.textContaining('NET (SAR)'), findsNothing);
        });
      }
    }

    testWidgets('a phone at night: white on the lighter blue of the logo', (
      t,
    ) async {
      await _editor(
        t,
        quotationOf(agreedCase),
        const Size(390, 844),
        step: _price,
        night: true,
      );
      expectBars(t, barsOf(agreedCase), rate: '1 SAR = PKR 76');
    });

    testWidgets('large letters on a small phone: the last step starts with '
        'the total, and a tap opens the rest', (t) async {
      await _editor(
        t,
        quotationOf(agreedCase),
        const Size(360, 640),
        step: _review,
        text: 1.3,
      );
      expectBars(t, const [('Total amount', 'PKR 1,250,000')], only: true);
      final foot = t.getRect(find.byKey(const ValueKey('summary-total')));
      final head = t.getRect(find.text('Step 8 of 8').first);
      expect(
        foot.top - head.bottom,
        greaterThan(180),
        reason: 'the step keeps its room above the bars',
      );
      await t.tap(find.text('PKR 1,250,000'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(
        find.byKey(const ValueKey('summary-perPersonSar')),
        findsOneWidget,
      );
    });

    testWidgets('beside the step on a laptop the whole panel is in sight, '
        'to its last line', (t) async {
      await _editor(
        t,
        quotationOf(agreedCase),
        const Size(1366, 900),
        step: _price,
      );
      final last = t.getRect(find.textContaining('Rates + ROE freeze on save'));
      final button = t.getRect(find.text('Continue'));
      expect(last.bottom, lessThan(button.top));
      expect(find.text('Recent quotations'), findsOneWidget);
    });

    testWidgets('what is typed moves every figure at once', (t) async {
      await _editor(
        t,
        quotationOf(agreedCase),
        const Size(1366, 900),
        step: _price,
      );
      await t.enterText(find.byKey(const ValueKey('quotation-roe-0')), '80');
      await t.pumpAndSettle();
      expectBars(t, const [
        ('Total amount', 'PKR 1,250,000'),
        ('Total per person (5 travellers)', 'PKR 250,000'),
        ('Total in SAR', 'SAR 15,625'),
        ('Per person in SAR', 'SAR 3,125'),
      ], rate: '1 SAR = PKR 80');
    });

    // On a phone "SAR" stood alone on the second line of its bar.
    for (final (what, size) in const [
      ('a laptop', Size(1366, 900)),
      ('a phone', Size(390, 844)),
    ]) {
      testWidgets('$what, rooms of three sizes: the price per person says '
          'that it is an average, "in SAR" in one piece', (t) async {
        const rooms =
            'Rooms of three sizes on the same nights: the price per person is '
            'an average';
        await _editor(t, quotationOf(rooms), size);
        expectBars(t, barsOf(rooms), rate: '1 SAR = PKR 76');
        expect(find.textContaining('Average per person'), findsNWidgets(2));
        expect(
          t.widget<Text>(said('Average per person in SAR')).data,
          endsWith('in\u00a0SAR'),
        );
      });
    }

    testWidgets(
      'a small phone keeps room for the form: one bar, a tap opens the '
      'rest and closes them again',
      (t) async {
        await _editor(t, quotationOf(agreedCase), const Size(360, 640));
        expectBars(t, const [('Total amount', 'PKR 1,250,000')], only: true);
        await t.tap(find.text('PKR 1,250,000'));
        await t.pumpAndSettle();
        expectBars(t, barsOf(agreedCase), rate: '1 SAR = PKR 76');
        await t.tap(find.text('PKR 1,250,000'));
        await t.pumpAndSettle();
        expectBars(t, const [('Total amount', 'PKR 1,250,000')], only: true);
      },
    );

    // The step with the rate and the discount had 190 of 640 pixels left to
    // it, and with large letters only its heading was in sight.
    for (final (what, size, text, step) in const [
      ('a small phone', Size(360, 640), 1.0, _price),
      ('large letters', Size(360, 780), 1.3, _review),
    ]) {
      testWidgets('$what: the last two steps keep room for the form too', (
        t,
      ) async {
        await _editor(t, quotationOf(agreedCase), size, step: step, text: text);
        expectBars(t, const [('Total amount', 'PKR 1,250,000')], only: true);
        final foot = t.getRect(find.byKey(const ValueKey('summary-total')));
        final head = t.getRect(find.text('Step ${step + 1} of 8').first);
        expect(foot.top - head.bottom, greaterThan(280));
      });
    }

    testWidgets('an iPhone with the bars of its browser, 390 by 660: the four '
        'figures stand in sight at the price', (t) async {
      await _editor(
        t,
        quotationOf(agreedCase),
        const Size(390, 660),
        step: _price,
      );
      expectBars(t, barsOf(agreedCase), rate: '1 SAR = PKR 76');
    });

    testWidgets('a laptop with the bars of its browser, 1366 by 600: the rate '
        'under the figures stands whole', (t) async {
      await _editor(
        t,
        quotationOf(agreedCase),
        const Size(1366, 600),
        step: _price,
      );
      expectBars(t, barsOf(agreedCase), rate: '1 SAR = PKR 76');
      final rate = find.textContaining('1 SAR = PKR 76');
      final seen = t.getRect(
        find
            .ancestor(of: rate, matching: find.byType(SingleChildScrollView))
            .first,
      );
      expect(t.getRect(rate).bottom, lessThanOrEqualTo(seen.bottom));
      expect(find.text('Recent quotations'), findsOneWidget);
    });

    testWidgets('while the keyboard is open only the total stays', (t) async {
      await _editor(
        t,
        quotationOf(agreedCase),
        const Size(390, 844),
        step: _price,
      );
      t.view.viewInsets = const FakeViewPadding(bottom: 320);
      await t.pumpAndSettle();
      expectBars(t, const [('Total amount', 'PKR 1,250,000')], only: true);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      expectBars(t, barsOf(agreedCase), rate: '1 SAR = PKR 76');
    });

    testWidgets('priced by age: no price per person, and it says why', (
      t,
    ) async {
      const age =
          'Priced by age: adults, children and an infant pay '
          'different visas, so no one price per person';
      await _editor(t, quotationOf(age), const Size(1366, 900));
      expectBars(t, barsOf(age), rate: '1 SAR = PKR 76', only: true);
      expect(
        find.text('Priced by age: no single price per person.'),
        findsOneWidget,
      );
    });

    testWidgets('a family that pays one price: four bars, and nothing says '
        'there is no price per person', (t) async {
      await _editor(t, quotationOf(familyCase), const Size(1366, 900));
      expectBars(t, barsOf(familyCase), rate: '1 SAR = PKR 76');
      expect(find.textContaining('Priced by age'), findsNothing);
    });

    testWidgets('rupees only: two bars, the riyals only in words', (t) async {
      const air = 'Air tickets priced in rupees only: no riyals, no rate';
      await _editor(t, quotationOf(air), const Size(1366, 900));
      expectBars(t, barsOf(air), only: true);
      expect(
        find.text('Priced in rupees only: SAR 7,763 at 1 SAR = PKR 76.'),
        findsOneWidget,
      );
    });

    testWidgets('nothing priced yet: the total is nought and the rate stands', (
      t,
    ) async {
      const nothing = 'Nothing priced yet';
      await _editor(t, quotationOf(nothing), const Size(390, 844));
      expectBars(t, barsOf(nothing), only: true);
      expect(find.textContaining('NaN'), findsNothing);
      expect(find.textContaining('Infinity'), findsNothing);
    });

    testWidgets('crores: no figure is cut or shrunk below the others', (
      t,
    ) async {
      const group = 'A group of forty-five, in crores';
      for (final size in const [Size(1366, 900), Size(390, 844)]) {
        await _editor(t, quotationOf(group), size);
        expectBars(t, barsOf(group), rate: '1 SAR = PKR 77');
        await t.pumpWidget(const SizedBox());
      }
    });
  });

  group('the card of the list', () {
    testWidgets('says the four figures of the saved quotation', (t) async {
      await _list(t, quotationOf(agreedCase), const Size(1900, 1100));
      await t.tap(find.text(caseNumber));
      await t.pumpAndSettle();
      expect(find.text('Open / Edit'), findsWidgets);
      expectBars(t, barsOf(agreedCase), rate: '1 SAR = PKR 76');
    });

    testWidgets('an old record without its lines keeps its total', (t) async {
      await _list(t, null, const Size(1900, 1100));
      await t.tap(find.text(caseNumber));
      await t.pumpAndSettle();
      expectBars(t, const [('Total amount', 'PKR 1,250,000')], only: true);
    });
  });

  group('the words of the e-mail', () {
    testWidgets('are the same figures, a line each', (t) async {
      await _list(t, quotationOf(agreedCase), const Size(1900, 1100));
      await t.tap(
        find.byKey(const ValueKey('quotation-row-email-$caseNumber')),
      );
      await t.pumpAndSettle();
      final message = t
          .widget<TextField>(find.byKey(const ValueKey('send-email-message')))
          .controller!
          .text;
      expect(
        message,
        'Dear Imaginary Family,\n\n'
        'Please find your quotation attached.\n\n'
        'Total amount: PKR 1,250,000\n'
        'Total per person (5 travellers): PKR 250,000\n'
        'Total in SAR: SAR 16,447\n'
        'Per person in SAR: SAR 3,289\n'
        'Exchange rate: 1 SAR = PKR 76\n\n'
        'If you have any question, reply to this email and our team will '
        'help you.',
      );
    });

    test('any other document keeps its own words', () {
      expect(
        defaultDocEmailMessage(
          DocEmailKind.agentStatement,
          amountText: 'PKR 1,000',
        ),
        contains('\nAmount: PKR 1,000.\n'),
      );
    });
  });
}
