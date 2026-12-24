// Owner, 25 Dec 2026: duplicate auto-detect — a manual entry that
// looks like one already in the system stops at Save with a red
// English warning, recheck or post anyway with a reason. Exact
// duplicates (hotel confirmation, ticket reference) cannot post.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/duplicate_guard.dart';

import 'support/console_look.dart';
import 'support/test_output.dart';

ConfirmedBooking _booking({
  String number = 'MF-BKG-1',
  String customer = 'Test Guest',
  BookingStage stage = BookingStage.confirmed,
  String kind = 'hotel',
  String ref = 'HTL-123',
  num sell = 50000,
  DateTime? start,
}) =>
    ConfirmedBooking(
      number: number,
      customerName: customer,
      stage: stage,
      createdBy: 'areeba@example.test',
      createdAt: DateTime.utc(2026, 12, 25),
      components: [
        BookingComponent(
          id: 'c1',
          kind: kind,
          supplierRef: ref,
          sellPkr: sell,
          startAt: start ?? DateTime.utc(2027, 1, 14),
        ),
      ],
    );

List<DuplicateHit> _check(List<ConfirmedBooking> existing,
        {String ref = '',
        String customer = 'Test Guest',
        num sell = 50000,
        DateTime? start}) =>
    bookingDuplicates(
      customerName: customer,
      phone: '',
      agentId: '',
      kind: 'hotel',
      supplierRef: ref,
      startAt: start ?? DateTime.utc(2027, 1, 14),
      sellPkr: sell,
      fields: const {},
      existing: existing,
    );

Future<void> _fonts() async {
  Future<void> load(String family, String file) async {
    final l = FontLoader(family)
      ..addFont(File('assets/google_fonts/$file')
          .readAsBytes()
          .then((b) => ByteData.view(b.buffer)));
    await l.load();
  }

  await load('Inter', 'Inter-Regular.ttf');
  await load('Roboto', 'Inter-Regular.ttf');
  await load('Inter_w400', 'Inter-Regular.ttf');
  await load('Inter_w500', 'Inter-Medium.ttf');
  await load('Inter_w600', 'Inter-SemiBold.ttf');
  await load('Inter_w700', 'Inter-Bold.ttf');
  await loadMaterialIconsFont();
}

void main() {
  setUpAll(_fonts);

  group('booking duplicates', () {
    test('same hotel confirmation is exact', () {
      final hits = _check([_booking()], ref: 'htl 123');
      expect(hits, hasLength(1));
      expect(hits.single.exact, isTrue);
      expect(hits.single.headline, contains('already on a booking'));
    });

    test('same customer, service, date and amount is possible', () {
      final hits = _check([_booking()]);
      expect(hits.single.exact, isFalse);
    });

    test('cancelled old entry never warns', () {
      expect(_check([_booking(stage: BookingStage.cancelled)]), isEmpty);
    });

    test('genuine repeat on another date passes', () {
      expect(_check([_booking()], start: DateTime.utc(2027, 2, 1)),
          isEmpty);
    });

    test('different amount passes', () {
      expect(_check([_booking()], sell: 60000), isEmpty);
    });
  });

  group('invoice and payment duplicates', () {
    InvoiceDoc doc(String number,
            {String kind = 'invoice',
            String related = '',
            DateTime? at}) =>
        InvoiceDoc(
          number: number,
          kind: kind,
          customerName: 'Test Guest',
          phone: '',
          dept: 'hotels',
          items: const [InvoiceItem(title: 'Hotel', unitPkr: 50000)],
          relatedNumber: related.isEmpty ? null : related,
          createdAt: at ?? DateTime.utc(2026, 12, 25),
          paidAt: at ?? DateTime.utc(2026, 12, 25),
        );

    test('same party, service and amount today warns', () {
      final hits = invoiceDuplicates(
          draft: doc('MF-INV-2'), existing: [doc('MF-INV-1')]);
      expect(hits.single.exact, isFalse);
    });

    test('same payment today warns', () {
      final hits = paymentDuplicates(
        invoice: doc('MF-INV-1'),
        amountPkr: 50000,
        paidAt: DateTime.utc(2026, 12, 25),
        existing: [doc('MF-RCP-1', kind: 'receipt', related: 'MF-INV-1')],
      );
      expect(hits, hasLength(1));
    });
  });

  testWidgets('red English warning, post anyway needs a reason',
      (tester) async {
    tester.view.physicalSize = const Size(1100, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    DuplicateDecision? decision;
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      builder: consoleLookBuilder,
      home: Scaffold(
        body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () async {
                  decision = await showDuplicateWarning(
                      context, _check([_booking()]),
                      canOpenExisting: true);
                },
                child: const Text('Save booking'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Save booking'));
    await tester.pumpAndSettle();
    expect(find.text('Possible duplicate'), findsOneWidget);
    expect(find.textContaining('Please recheck'), findsOneWidget);
    expect(find.text('Post anyway'), findsOneWidget);
    expect(find.text('Open existing'), findsOneWidget);

    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = testOutputFile('duplicate-warning.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes!.buffer.asUint8List());
    });

    // No reason, no post.
    await tester.tap(find.byKey(const ValueKey('duplicate-post-anyway')));
    await tester.pumpAndSettle();
    expect(find.text('Write why this is not a duplicate.'), findsOneWidget);
    await tester.enterText(
        find.byKey(const ValueKey('duplicate-reason')), 'Second room');
    await tester.tap(find.byKey(const ValueKey('duplicate-post-anyway')));
    await tester.pumpAndSettle();
    expect(decision?.choice, DuplicateChoice.postAnyway);
    expect(decision?.reason, 'Second room');
  });

  testWidgets('exact duplicate has no post anyway', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      builder: consoleLookBuilder,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => showDuplicateWarning(
                  context, _check([_booking()], ref: 'HTL-123'),
                  canOpenExisting: true),
              child: const Text('Save booking'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Save booking'));
    await tester.pumpAndSettle();
    expect(find.text('Duplicate entry — cannot save'), findsOneWidget);
    expect(find.text('Post anyway'), findsNothing);
  });
}
