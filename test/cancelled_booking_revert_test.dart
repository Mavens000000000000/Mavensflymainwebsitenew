// Owner, 25 Dec 2026: a booking cancelled by mistake could not be
// brought back — no revert anywhere. The CEO and the Accounts
// Manager now get "Revert cancellation" on a cancelled booking: the
// stage it stood at when cancelled returns, the live cancellation
// clears so the refund chase stops, the record stays in history,
// and no money moves. English wording throughout.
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
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/booking_detail.dart';
import 'package:mavensfly/features/admin/booking_repo.dart';

import 'support/console_look.dart';
import 'support/test_output.dart';

ConfirmedBooking _cancelled({
  String stageBeforeCancel = 'processing',
  DateTime? refundPaidAt,
}) =>
    ConfirmedBooking(
      number: 'MF-BKG-261225-0001',
      customerName: 'Revert Guest',
      invoiceNumber: 'MF-INV-261225-0001',
      stage: BookingStage.cancelled,
      createdAt: DateTime.utc(2026, 12, 20),
      cancellation: BookingCancellation(
        at: DateTime.utc(2026, 12, 24, 10),
        by: 'areeba@example.test',
        reason: 'Cancelled by mistake',
        penaltyPkr: 5000,
        refundDuePkr: 25000,
        refundPaidAt: refundPaidAt,
        stageBeforeCancel: stageBeforeCancel,
      ),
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

  group('the pure change', () {
    test('cancel remembers the stage it stood at', () {
      final live = _cancelled().copyWith(
        stage: BookingStage.ready,
        cancellation: const BookingCancellation(),
      );
      final next = withCancellation(
        live,
        BookingCancellation(
          at: DateTime.utc(2026, 12, 25),
          by: 'areeba@example.test',
          reason: 'Customer asked',
        ),
      );
      expect(next, isA<FreshNext>());
      final b = (next as FreshNext).next;
      expect(b.stage, BookingStage.cancelled);
      expect(b.cancellation.stageBeforeCancel, 'ready');
    });

    test('revert restores that stage and clears the chase', () {
      final next = withRevertCancellation(_cancelled(), allowed: true);
      expect(next, isA<FreshNext>());
      final b = (next as FreshNext).next;
      expect(b.stage, BookingStage.processing);
      expect(b.cancellation.isCancelled, isFalse);
      expect(b.cancellation.refundOutstanding, isFalse);
      expect(b.stage.alertsLive, isTrue);
    });

    test('an older cancellation returns to Confirmed', () {
      final next = withRevertCancellation(
          _cancelled(stageBeforeCancel: ''), allowed: true);
      expect((next as FreshNext).next.stage, BookingStage.confirmed);
    });

    test('no longer cancelled refuses, and so does anybody else', () {
      final live = _cancelled().copyWith(stage: BookingStage.confirmed);
      final refused = withRevertCancellation(live, allowed: true);
      expect(refused, isA<FreshRefused>());
      expect((refused as FreshRefused).message,
          contains('no longer cancelled'));
      final denied = withRevertCancellation(_cancelled(), allowed: false);
      expect(denied, isA<FreshRefused>());
      expect((denied as FreshRefused).message,
          contains('Only the CEO or the Accounts Manager'));
    });

    test('the cleared cancellation writes explicit nulls', () {
      // The save merges: a key left out would leave the old
      // cancellation standing on the live booking.
      final map = const BookingCancellation().toMap();
      expect(map.containsKey('at'), isTrue);
      expect(map['at'], isNull);
      expect(map.containsKey('refundPaidAt'), isTrue);
      expect(map['refundPaidAt'], isNull);
      final back = BookingCancellation.fromMap(map);
      expect(back.isCancelled, isFalse);
      expect(back.refundOutstanding, isFalse);
    });
  });

  group('who may revert', () {
    bool may(StaffMember me, [FinanceUser? finance]) =>
        canEditStatementEntries(
          isCeo: me.department == Department.superAdmin,
          worksAccounts: me.worksAccounts,
          staffRole: me.role,
          finance: finance ??
              const FinanceUser(email: '', enabled: false),
        );

    StaffMember staff(Department dept, String role) => StaffMember(
        email: 'x@example.test', name: 'X', department: dept, role: role);

    test('the CEO and the Accounts Manager, nobody else', () {
      expect(may(staff(Department.superAdmin, 'staff')), isTrue);
      expect(may(staff(Department.accounts, 'deptAdmin')), isTrue);
      expect(may(staff(Department.accounts, 'systemAdmin')), isTrue);
      expect(
          may(staff(Department.accounts, 'staff'),
              const FinanceUser(
                  email: 'x@example.test', role: 'financeManager')),
          isTrue);
      expect(
          may(staff(Department.accounts, 'staff'),
              const FinanceUser(
                  email: 'x@example.test', role: 'accountsAdmin')),
          isTrue);
      expect(may(staff(Department.accounts, 'staff')), isFalse);
      expect(
          may(staff(Department.accounts, 'staff'),
              const FinanceUser(
                  email: 'x@example.test', role: 'accountant')),
          isFalse);
      expect(may(staff(Department.sales, 'deptAdmin')), isFalse);
      expect(may(staff(Department.hotels, 'systemAdmin')), isFalse);
    });
  });

  testWidgets('the dialog: English, warnings, reason required',
      (tester) async {
    tester.view.physicalSize = const Size(1100, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    String? reason;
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
                  reason = await showRevertCancellationDialog(
                    context,
                    _cancelled(refundPaidAt: DateTime.utc(2026, 12, 24, 12)),
                    invoiceCancelled: true,
                  );
                },
                child: const Text('Open booking'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open booking'));
    await tester.pumpAndSettle();

    expect(find.text('Revert this cancellation?'), findsOneWidget);
    expect(find.textContaining('Cancelled by areeba@example.test'),
        findsOneWidget);
    expect(find.textContaining('returns to Processing'), findsOneWidget);
    expect(find.textContaining('already paid back'), findsWidgets);
    expect(
        find.textContaining(
            'Invoice MF-INV-261225-0001 is cancelled in accounts'),
        findsOneWidget);
    expect(find.text('Keep it cancelled'), findsOneWidget);

    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = testOutputFile('revert-cancellation.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes!.buffer.asUint8List());
    });

    // No reason, no revert.
    await tester.tap(find.byKey(const ValueKey('revert-confirm')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Say why this cancellation is being reverted'),
        findsOneWidget);
    expect(reason, isNull);

    await tester.enterText(
        find.byKey(const ValueKey('revert-reason')), 'Wrong booking');
    await tester.tap(find.byKey(const ValueKey('revert-confirm')));
    await tester.pumpAndSettle();
    expect(reason, 'Wrong booking');
  });
}
