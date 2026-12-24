// Owner, 25 Dec 2026: a cancelled duplicate booking could not be
// deleted even by the CEO — the dialog only offered Keep them /
// Cancel the protected ones. The CEO now gets Delete for good: the
// booking is purged everywhere, invoice, ledger, vendor bills and
// posting rows with it, after a second confirmation that says
// exactly what goes. Nobody else sees the button.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_booking_crm.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';

import 'support/console_look.dart';
import 'support/test_output.dart';

final _booking = ConfirmedBooking(
  number: 'MF-BKG-261225-0001',
  customerName: 'Duplicate Guest',
  createdAt: DateTime.utc(2026, 12, 20),
  travelStartAt: DateTime.utc(2027, 1, 14),
  assignedTo: 'areeba@example.test',
  invoiceNumber: 'MF-INV-261225-0001',
  stage: BookingStage.cancelled,
  cancellation: BookingCancellation(at: DateTime.utc(2026, 12, 24)),
  components: [
    BookingComponent(
        id: 'a', kind: 'visa', fields: const {'title': 'Umrah Visa'}),
  ],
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

  Future<void> pump(
    WidgetTester tester, {
    required StaffMember me,
    required List<bool> forceCalls,
    GlobalKey? shotKey,
  }) async {
    tester.view.physicalSize = const Size(1500, 950);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          confirmedBookingsProvider
              .overrideWith((ref) => Stream.value([_booking])),
          myBookingsProvider.overrideWithValue([_booking]),
          invoicesProvider.overrideWith((ref) => Stream.value(const [])),
          staffListProvider.overrideWith((ref) => Stream.value(const [])),
          staffSelfProvider.overrideWith((ref) => Stream.value(me)),
          bookingDeleterProvider.overrideWithValue(
            (numbers, {dryRun = false, force = false}) async {
              if (force) forceCalls.add(true);
              if (dryRun) {
                return (
                  deleted: <String>[],
                  refused: [
                    'MF-BKG-261225-0001: Invoice MF-INV-261225-0001 '
                        'still stands. Cancel the booking instead: '
                        'its history stays.',
                  ],
                  purged: <Map<String, dynamic>>[],
                );
              }
              return (
                deleted: numbers,
                refused: <String>[],
                purged: [
                  {'number': numbers.first, 'ledgerEntries': 7},
                ],
              );
            },
          ),
        ],
        child: RepaintBoundary(
          key: shotKey,
          child: MaterialApp(
            theme: consoleTheme(cc, AppTheme.console),
            builder: consoleLookBuilder,
            home: const Scaffold(body: AdminBookingCrmSection()),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> shot(WidgetTester tester, GlobalKey key, String name) async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1.4);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      testOutputFile(name).writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  testWidgets('CEO deletes a cancelled duplicate for good, '
      'invoice and all, after the second confirmation', (tester) async {
    final forceCalls = <bool>[];
    final key = GlobalKey();
    await pump(
      tester,
      me: const StaffMember(
        email: 'ceo@example.test',
        name: 'CEO',
        department: Department.superAdmin,
      ),
      forceCalls: forceCalls,
      shotKey: key,
    );

    await tester.tap(
        find.byKey(const ValueKey('booking-delete-MF-BKG-261225-0001')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // The protected dialog now offers the CEO Delete for good, and
    // no longer offers to cancel a booking already cancelled.
    expect(find.byKey(const ValueKey('booking-delete-for-good')),
        findsOneWidget);
    expect(find.text('Cancel the protected ones'), findsNothing);
    await shot(tester, key, 'ceo-delete/01-protected-dialog.png');

    await tester.tap(find.byKey(const ValueKey('booking-delete-for-good')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // The second confirmation says exactly what goes.
    expect(find.textContaining('removes the duplicate everywhere'),
        findsOneWidget);
    expect(find.textContaining('MF-INV-261225-0001'), findsWidgets);
    expect(find.textContaining('vendor cost bills'), findsOneWidget);
    expect(find.textContaining('Posting Center rows'), findsOneWidget);
    expect(find.textContaining('audit entry stays'), findsOneWidget);
    expect(forceCalls, isEmpty);
    await shot(tester, key, 'ceo-delete/02-delete-for-good.png');

    await tester
        .tap(find.byKey(const ValueKey('booking-delete-for-good-confirm')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(forceCalls, [true]);
    expect(find.textContaining('deleted for good'), findsOneWidget);
  });

  testWidgets('Admin (Manager) does not get Delete for good',
      (tester) async {
    final forceCalls = <bool>[];
    await pump(
      tester,
      me: const StaffMember(
        email: 'manager@example.test',
        name: 'Manager',
        department: Department.accounts,
        role: 'systemAdmin',
      ),
      forceCalls: forceCalls,
    );

    await tester.tap(
        find.byKey(const ValueKey('booking-delete-MF-BKG-261225-0001')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byKey(const ValueKey('booking-delete-for-good')),
        findsNothing);
    expect(find.text('Keep them'), findsOneWidget);
    expect(forceCalls, isEmpty);
  });
}
