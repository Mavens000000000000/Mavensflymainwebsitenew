// "Costs and vendors": a refusal is seen without scrolling to it.
//
// The error text used to be the last line of the scrolling form. On a
// laptop of 650 px, and on every phone, the window did not move to it
// after a press on a tall form, so the clerk saw a press without an
// answer (release 23 review, minor 5: "The vendor of this cost is no
// longer in the list" at y 538 while the form was visible to y 530).
// The text now stands under the scrolling part, in front of the buttons.
//
// The REAL window is opened in a real dialog route over the in-memory
// database of support/mem_firestore_costs.dart, with the real fonts, at
// three screen sizes; the database refuses the post, and the refusal
// must stand on the screen, in reach, with the Post button beside it.
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/safeguards_api.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/cost_register.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/widgets/search_picker.dart';

import 'support/mem_firestore_costs.dart';
import 'support/test_output.dart';

const _vendor = Party(
  id: 'VE-A',
  name: 'ZZ Test Desk',
  type: 'vendor',
  services: ['hotels', 'visas', 'transport', 'ticketing', 'umrah'],
);
const _ceo = StaffMember(
  email: 'ceo@example.test',
  name: 'CEO',
  department: Department.superAdmin,
  enabled: true,
  perms: {},
  permsConfigured: true,
);

final _invoice = InvoiceDoc(
  id: 'id-1',
  number: 'MF-INV-261222-0001',
  customerName: 'Sample Agency',
  phone: '',
  dept: 'hotels',
  partyType: 'b2b',
  createdBy: 'staff@example.test',
  items: [
    hotelLine(
      hotel: 'ZZ Test Makkah Hotel',
      city: 'Makkah',
      checkIn: DateTime(2027, 1, 10),
      checkOut: DateTime(2027, 1, 20),
      rooms: 2,
      guests: 4,
      ratePerNightPkr: 20000,
    ),
    hotelLine(
      hotel: 'ZZ Test Madinah Hotel',
      city: 'Madinah',
      checkIn: DateTime(2027, 1, 20),
      checkOut: DateTime(2027, 1, 25),
      rooms: 2,
      guests: 4,
      ratePerNightPkr: 18000,
    ),
    visaLine(
      visaType: 'Umrah',
      country: 'Saudi Arabia',
      travellers: 4,
      feePkr: 85000,
    ),
  ],
);

/// The writer of a desk whose list is up to date (release 23: the writer
/// reads the ledger before it posts).
FirestoreInvoiceCostWriter _writer(MemStore store) =>
    FirestoreInvoiceCostWriter(
      FirebaseFirestore.instance,
      _ceo,
      ledger: () => _txns(store),
    );

List<FinTxn> _txns(MemStore store) => [
  for (final e in store.col('finTxns'))
    FinTxn.fromMap(e.key.split('/').last, e.value),
];

Stream<List<FinTxn>> _ledger(MemStore store) async* {
  yield _txns(store);
  await for (final _ in store.changes.stream) {
    yield _txns(store);
  }
}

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

/// The writer works over real futures, so the waiting is real too.
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _open(WidgetTester t, MemStore store, Size screen) async {
  t.view.physicalSize = screen;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
        finPermsProvider.overrideWith(
          (ref) => const FinanceUser(email: 'ceo@example.test', admin: true),
        ),
        finTxnsProvider.overrideWith((ref) => _ledger(store)),
        partiesProvider.overrideWith((ref) => Stream.value(const [_vendor])),
        invoiceCostWriterProvider.overrideWithValue(_writer(store)),
        costBooksProvider.overrideWithValue(() async => const Books()),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(
          body: Builder(
            builder: (c) => Center(
              child: TextButton(
                key: const ValueKey('open'),
                onPressed: () => showInvoiceCosts(c, _invoice),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.byKey(const ValueKey('open')));
  await _settle(t);
}

Future<void> _press(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f);
  await _settle(t);
}

/// Fills in a cost for the visa line: vendor and amount per traveller.
Future<void> _fillIn(WidgetTester t) async {
  await _press(t, find.byKey(const ValueKey('cost-line-2')));
  await _press(
    t,
    find.byWidgetPredicate(
      (w) => w is SearchPickerField && '${w.key}'.contains('cost-vendor'),
    ),
  );
  await t.tap(find.text(_vendor.name).last);
  await _settle(t);
  await t.enterText(find.byKey(const ValueKey('cost-amount')), '21000');
  await _settle(t);
}

/// Presses Post cost and answers the question, when one is asked.
Future<void> _post(WidgetTester t) async {
  await _press(t, find.byKey(const ValueKey('cost-post')));
  final windows = find.byType(AlertDialog);
  if (windows.evaluate().length >= 2) {
    await t.tap(
      find.descendant(of: windows.last, matching: find.byType(FilledButton)),
    );
    await _settle(t);
    await _settle(t);
  }
}

void main() {
  late MemStore store;
  setUpAll(() async {
    store = await installMemFirestore();
    await _loadFonts();
  });
  setUp(() => store.clear());

  for (final screen in const [
    Size(1366, 650),
    Size(390, 664),
    Size(360, 640),
  ]) {
    final w = '${screen.width.round()}x${screen.height.round()}';
    testWidgets('a refusal is on the screen, in reach, at $w', (t) async {
      // The database refuses the entry, as the rules do for a closed month.
      store.refuse = (path, was, now, stored) =>
          path.startsWith('finTxns/') ? 'permission-denied' : null;
      await _open(t, store, screen);
      await _fillIn(t);
      await _post(t);

      final error = find.byKey(const ValueKey('cost-error'));
      expect(error, findsOneWidget, reason: '$w: the refusal is not told');
      // Since the vendor-balance repair the window says that the ledger
      // refused, not that the connection failed.
      expect(t.widget<Text>(error).data, ledgerRefusedWords());
      final box = t.getRect(error);
      expect(
        box.bottom,
        lessThanOrEqualTo(screen.height),
        reason: '$w: the refusal stands below the screen (y ${box.bottom})',
      );
      expect(box.top, greaterThanOrEqualTo(0), reason: '$w: above the screen');
      expect(
        error.hitTestable(),
        findsOneWidget,
        reason: '$w: the refusal is covered or scrolled away',
      );
      // The form and its buttons are still there, in reach.
      final post = find.byKey(const ValueKey('cost-post'));
      expect(post.hitTestable(), findsOneWidget, reason: '$w: Post cost lost');
      expect(t.getRect(post).bottom, lessThanOrEqualTo(screen.height));
      expect(
        t
            .widget<TextField>(find.byKey(const ValueKey('cost-amount')))
            .controller!
            .text,
        '21000',
        reason: '$w: what was typed is gone',
      );
      expect(_txns(store), isEmpty, reason: '$w: something was posted');
      expect(t.takeException(), isNull, reason: '$w: a layout fault');
    });
  }

  testWidgets('without a refusal there is no error line, and the form still '
      'scrolls', (t) async {
    await _open(t, store, const Size(390, 664));
    await _fillIn(t);
    expect(find.byKey(const ValueKey('cost-error')), findsNothing);
    final scroll = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(SingleChildScrollView),
    );
    expect(scroll, findsOneWidget);
    await t.ensureVisible(find.byKey(const ValueKey('cost-post')));
    await t.pump();
    expect(t.takeException(), isNull);
  });
}
