// "Costs and vendors": a refusal is seen without scrolling to it, and the
// form stays on the screen beside it.
//
// The error text used to be the last line of the scrolling form. On a
// laptop of 650 px, and on every phone, the window did not move to it
// after a press on a tall form, so the clerk saw a press without an
// answer (release 23 review, minor 5: "The vendor of this cost is no
// longer in the list" at y 538 while the form was visible to y 530).
// The text now stands under the scrolling part, in front of the buttons.
//
// Standing there with all the room it asked for, the long refusal of the
// ledger's rules (about 215 characters) at text size 1.3 on a phone took
// the whole height: the form shrank to 0 px, the column overflowed under
// the buttons, and the refusal could not be touched (release 23 final
// verification, the one major). The error now has a bounded share of the
// height and scrolls inside it when its words do not fit.
//
// The REAL window is opened in a real dialog route over the in-memory
// database of support/mem_firestore_costs.dart, with the real fonts, at
// three screen sizes and two text sizes; the database refuses the post,
// and the refusal must stand on the screen, in reach and readable in
// full, with the form, what was typed and the Post button beside it.
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart';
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

/// The window at its tallest: a long customer name under the title, and a
/// hotel line of a 16-day stay whose cost is entered per person per night,
/// with the hotel's own fields in the form. Made-up names.
final _tall = InvoiceDoc(
  id: 'id-2',
  number: 'MF-INV-261222-0002',
  customerName: 'ZZ Test Long Name Travels and Tours Company (Pvt) Ltd',
  phone: '',
  dept: 'hotels',
  partyType: 'b2b',
  createdBy: 'staff@example.test',
  items: [
    hotelLine(
      hotel: 'ZZ Test Grand Haram View Hotel and Residences',
      city: 'Makkah',
      checkIn: DateTime(2027, 1, 10),
      checkOut: DateTime(2027, 1, 26),
      rooms: 2,
      guests: 4,
      ratePerNightPkr: 20000,
    ),
    hotelLine(
      hotel: 'ZZ Test Madinah Hotel',
      city: 'Madinah',
      checkIn: DateTime(2027, 1, 26),
      checkOut: DateTime(2027, 1, 31),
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

/// Opens the costs window of [invoice] on a screen of [screen] at text
/// size [text].
Future<void> _open(
  WidgetTester t,
  MemStore store,
  Size screen, {
  double text = 1.0,
  InvoiceDoc? invoice,
}) async {
  t.view.physicalSize = screen;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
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
                onPressed: () => showInvoiceCosts(c, invoice ?? _invoice),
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

Future<void> _pickVendor(WidgetTester t) async {
  await _press(
    t,
    find.byWidgetPredicate(
      (w) => w is SearchPickerField && '${w.key}'.contains('cost-vendor'),
    ),
  );
  await t.tap(find.text(_vendor.name).last);
  await _settle(t);
}

Future<void> _type(WidgetTester t, String amount) async {
  final box = find.byKey(const ValueKey('cost-amount'));
  await t.ensureVisible(box);
  await t.pump(const Duration(milliseconds: 300));
  await t.enterText(box, amount);
  await _settle(t);
}

/// Fills in a cost for the visa line: vendor and amount per traveller.
Future<void> _fillIn(WidgetTester t) async {
  await _press(t, find.byKey(const ValueKey('cost-line-2')));
  await _pickVendor(t);
  await _type(t, '21000');
}

/// A cost on the first HOTEL line, per person per night: hotel mode adds
/// its own fields, so the form is as tall as it gets.
Future<void> _fillHotel(WidgetTester t) async {
  await _press(t, find.byKey(const ValueKey('cost-line-0')));
  await _pickVendor(t);
  await _type(t, '15000');
}

/// A cost of 240,000 on the first line of [_tall], posted and approved
/// before the window opens.
Future<void> _posted(WidgetTester t, MemStore store) => t.runAsync(
  () => _writer(store).post(
    buildCostBill(
      invoice: _tall,
      n: 1,
      vendorId: _vendor.id,
      vendorName: _vendor.name,
      service: 'hotels',
      amountPkr: 240000,
      by: _ceo.email,
      approved: true,
      now: DateTime(2026, 12, 20, 9),
      note: costLineTag(0, _tall.items[0].title),
    ),
    logAs: 'Cost MF-INV-261222-0002-COST-1',
  ),
);

/// Presses Post cost / Save change and answers the question, when one is
/// asked.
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

/// The scrolling part of the form: the one around the amount box.
Finder _formScroll() => find
    .ancestor(
      of: find.byKey(const ValueKey('cost-amount')),
      matching: find.byType(SingleChildScrollView),
    )
    .first;

/// The refusal's own box, inside which its words scroll when they do not
/// fit.
Finder _errorBox(Finder error) => find
    .ancestor(of: error, matching: find.byType(SingleChildScrollView))
    .first;

/// True when a finger on the refusal's box lands on the refusal itself.
bool _touches(WidgetTester t, Finder error) {
  final target = t.renderObject(error);
  final at = t.getRect(_errorBox(error)).center;
  return t.hitTestOnBinding(at).path.any((e) => e.target == target);
}

/// The refusal [words] stand on the screen under the form, in reach, and
/// every word can be read (the box scrolls when they do not fit); the form
/// is still there with [typed] in it, and so is the [button].
Future<void> _refusalSeen(
  WidgetTester t,
  String w,
  Size screen, {
  required String words,
  required String typed,
  required String button,
}) async {
  final error = find.byKey(const ValueKey('cost-error'));
  expect(error, findsOneWidget, reason: '$w: the refusal is not told');
  expect(t.widget<Text>(error).data, words);
  final box = t.getRect(_errorBox(error));
  expect(
    box.bottom,
    lessThanOrEqualTo(screen.height),
    reason: '$w: the refusal stands below the screen (y ${box.bottom})',
  );
  expect(box.top, greaterThanOrEqualTo(0), reason: '$w: above the screen');
  expect(box.height, greaterThan(0), reason: '$w: the refusal has no room');
  expect(
    _touches(t, error),
    isTrue,
    reason: '$w: the refusal is covered or scrolled away',
  );
  // Every word: the first line stands at the top of the box, no line is
  // cut, and the last comes into the box when it is scrolled to its end.
  expect(t.getRect(error).top, moreOrLessEquals(box.top, epsilon: 0.5));
  expect(t.renderObject<RenderParagraph>(error).didExceedMaxLines, isFalse);
  final scroll = t.state<ScrollableState>(
    find.descendant(of: _errorBox(error), matching: find.byType(Scrollable)),
  );
  scroll.position.jumpTo(scroll.position.maxScrollExtent);
  await t.pump();
  expect(
    t.getRect(error).bottom,
    lessThanOrEqualTo(box.bottom + 0.5),
    reason: '$w: the end of the refusal cannot be reached',
  );
  // The form and its button are still there, in reach, with what was
  // typed.
  expect(
    t.getSize(_formScroll()).height,
    greaterThan(0),
    reason: '$w: the form was pushed off the screen',
  );
  final post = find.byKey(const ValueKey('cost-post'));
  expect(post.hitTestable(), findsOneWidget, reason: '$w: $button lost');
  expect(t.getRect(post).bottom, lessThanOrEqualTo(screen.height));
  expect(
    t.widget<Text>(find.descendant(of: post, matching: find.byType(Text))).data,
    button,
  );
  expect(
    t
        .widget<TextField>(find.byKey(const ValueKey('cost-amount')))
        .controller!
        .text,
    typed,
    reason: '$w: what was typed is gone',
  );
}

void main() {
  late MemStore store;
  setUpAll(() async {
    store = await installMemFirestore();
    await _loadFonts();
  });
  setUp(() => store.clear());

  /// The database refuses the entry, as the rules do for a closed month.
  void refused() =>
      store.refuse = (path, was, now, stored) =>
          path.startsWith('finTxns/') ? 'permission-denied' : null;

  String label(Size screen, double text) =>
      '${screen.width.round()}x${screen.height.round()} x$text';

  for (final text in const [1.0, 1.3]) {
    for (final screen in const [
      Size(1366, 650),
      Size(390, 664),
      Size(360, 640),
    ]) {
      final w = label(screen, text);
      testWidgets('a refusal is on the screen, in reach, at $w', (t) async {
        refused();
        await _open(t, store, screen, text: text);
        await _fillIn(t);
        await _post(t);
        // Since the vendor-balance repair the window says that the ledger
        // refused, not that the connection failed; for a new cost, with the
        // reasons a new cost can have.
        await _refusalSeen(
          t,
          w,
          screen,
          words: ledgerRefusedWords(correction: false),
          typed: '21000',
          button: 'Post cost',
        );
        expect(_txns(store), isEmpty, reason: '$w: something was posted');
        expect(t.takeException(), isNull, reason: '$w: a layout fault');
      });
    }

    // The tallest form on a phone: the long refusal shares the screen with
    // it instead of taking it.
    for (final screen in const [Size(390, 664), Size(360, 640)]) {
      final w = label(screen, text);
      testWidgets('a new hotel cost refused at $w: the refusal and the form '
          'share the screen', (t) async {
        refused();
        await _open(t, store, screen, text: text, invoice: _tall);
        await _fillHotel(t);
        await _post(t);
        await _refusalSeen(
          t,
          w,
          screen,
          words: ledgerRefusedWords(correction: false),
          typed: '15000',
          button: 'Post cost',
        );
        expect(_txns(store), isEmpty, reason: '$w: something was posted');
        expect(t.takeException(), isNull, reason: '$w: a layout fault');
      });

      testWidgets('a correction refused at $w: the refusal and the form '
          'share the screen, the cost stands as it was', (t) async {
        await _posted(t, store);
        await _open(t, store, screen, text: text, invoice: _tall);
        await _press(t, find.byKey(const ValueKey('cost-line-edit-0')));
        await _type(t, '260000');
        refused();
        await _post(t);
        await _refusalSeen(
          t,
          w,
          screen,
          words: ledgerRefusedWords(),
          typed: '260000',
          button: 'Save change',
        );
        // Nothing was changed: the one bill stands, no reversal.
        final after = _txns(store);
        expect(after.length, 1, reason: '$w: ${after.map((x) => x.refNo)}');
        expect(after.single.amountPkr, 240000);
        expect(after.single.voided, isFalse);
        expect(t.takeException(), isNull, reason: '$w: a layout fault');
      });
    }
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
