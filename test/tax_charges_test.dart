// Tax & Charges (audit 29, accounts-E15): a charge whose first save
// failed was added a second time by the next press, and a charge typed
// before the saved ones had arrived wrote over all of them.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/cms_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_finance_saas.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

import 'support/mem_firestore_costs.dart';

const _ceo = StaffMember(
  email: 'zz-ceo',
  name: 'ZZ CEO',
  department: Department.superAdmin,
);

class _Repo extends AdminRepo {
  _Repo() : super(_ceo, canApprovePostings: true);

  bool down = false;
  final sent = <Map<String, dynamic>>[];

  @override
  Future<void> saveSettings(String doc, Map<String, dynamic> data) async {
    sent.add(data);
    // As on a real line: the window says "Saving…" before the answer.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (down) throw Exception('no connection');
  }
}

void main() {
  setUpAll(installMemFirestore);

  Future<_Repo> open(WidgetTester t, Map<String, dynamic>? saved) async {
    t.view.physicalSize = const Size(1366, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final repo = _Repo();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
          pricingSettingsProvider.overrideWith(
            (ref) => saved == null ? const Stream.empty() : Stream.value(saved),
          ),
          adminRepoProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: const Scaffold(body: TaxChargesScreen()),
        ),
      ),
    );
    await t.pumpAndSettle();
    return repo;
  }

  testWidgets('no charge is added before the saved ones are there', (t) async {
    await open(t, null);
    expect(find.text('Loading the saved charges…'), findsOneWidget);
    await t.tap(find.text('Add charge'), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('a charge whose first save failed is added once', (t) async {
    final repo = await open(t, {
      'taxPct': 0,
      'discountPct': 0,
      'charges': [
        {'name': 'Service Fee', 'pct': 2},
      ],
    });
    await t.tap(find.text('Add charge'));
    await t.pumpAndSettle();
    final window = find.byType(AlertDialog);
    final boxes = find.descendant(of: window, matching: find.byType(TextField));
    await t.enterText(boxes.at(0), 'Bank Charges');
    await t.enterText(boxes.at(1), '1');
    // The window gives its boxes up while it still fades out, and a debug
    // build complains when the cursor is in one of them.
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pump();
    final save = find.descendant(of: window, matching: find.text('Save'));
    repo.down = true;
    await t.tap(save);
    await t.pumpAndSettle();
    // The failed save is said in its own box on top of the window, with
    // one OK button; the window and what was typed wait behind it.
    final refusal = find.byKey(const ValueKey('refusal'));
    expect(refusal, findsOneWidget, reason: 'the failed save is said');
    await t.tap(find.descendant(of: refusal, matching: find.text('OK')));
    await t.pumpAndSettle();
    expect(refusal, findsNothing);
    expect(window, findsOneWidget, reason: 'what was typed is still there');
    expect(find.text('Bank Charges'), findsOneWidget);
    repo.down = false;
    await t.tap(save);
    await t.pumpAndSettle();
    expect(window, findsNothing);
    expect(t.takeException(), isNull);
    expect(
      [for (final c in repo.sent.last['charges'] as List) (c as Map)['name']],
      ['Service Fee', 'Bank Charges'],
    );
  });
}
