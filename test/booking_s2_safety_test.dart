/// Console redesign batch S2 — booking safety repairs (PLAN §6.2, the S2
/// rows; PLAN-batch-S2-final).
///
/// Every dialog is opened through its test seam with the write handed in,
/// so nothing here touches a database. The sentences are written out in
/// full rather than imported from the shared helpers: the words are what
/// a member of staff reads, and these tests also compile against the code
/// before the repairs (the "fails without the repair" run).
///
///   * T1-T6   G08-P5, G08-P4: the service dialog writes inside itself,
///             and its three number boxes stop a misread (D3-Q6 yes).
///   * T7-T9   G08-P6, G08-P3: "Cancel this booking?" the same way.
///   * T10-T13 G08-P8: Add booking says when the lead or request already
///             has a booking, and saves nothing new.
///   * T14     G09-P1: a stored PDF opens in a new tab or downloads.
///   * T15     G09-P2: removing a cost line asks first.
library;

import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_costing.dart';
import 'package:mavensfly/features/admin/booking_detail.dart';
import 'package:mavensfly/features/admin/booking_documents.dart';
import 'package:mavensfly/features/admin/booking_documents_panel.dart';
import 'package:mavensfly/features/admin/booking_quick_add.dart';
import 'package:mavensfly/features/admin/booking_repo.dart';

const _permission =
    'Your account does not have permission for this action. Ask an admin '
    'to grant it under User Management.';

FirebaseException _denied() => FirebaseException(
    plugin: 'cloud_firestore',
    code: 'permission-denied',
    message: 'Missing or insufficient permissions.');

/// A write that records what it was given, and can refuse or hang.
class _Write<T> {
  final calls = <T>[];
  Object? error;
  Completer<void>? hold;

  Future<void> call(T value) async {
    calls.add(value);
    if (hold != null) await hold!.future;
    if (error != null) throw error!;
  }
}

class _Cancel {
  final value = _Write<(String, int, int)>();
  Future<void> call(
          {required String reason,
          required int penaltyPkr,
          required int refundDuePkr}) =>
      value((reason, penaltyPkr, refundDuePkr));
}

/// One button that runs [open] from a context under a Scaffold, so a
/// toast has somewhere to go.
Widget _host(Future<void> Function(BuildContext) open) => MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
              onPressed: () => open(context), child: const Text('open')),
        ),
      ),
    );

Future<void> _openWith(
    WidgetTester t, Future<void> Function(BuildContext) open) async {
  t.view.physicalSize = const Size(1280, 1000);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(_host(open));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

Finder _box(String label) => find.widgetWithText(TextField, label);

const _air = BookingComponent(
  id: 'c1',
  kind: 'flight',
  status: ComponentStatus.requested,
  pax: 1,
  costPkr: 12000,
  sellPkr: 30000,
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  // ── T1-T6 · the service dialog (G08-S18) ─────────────────────────────
  group('the service dialog', () {
    Future<_Write<BookingComponent>> openEditor(WidgetTester t,
        {BookingComponent? existing, bool showCosts = true}) async {
      final w = _Write<BookingComponent>();
      await _openWith(
          t,
          (c) => showComponentEditorForTest(c,
              existing: existing, showCosts: showCosts, write: w.call));
      return w;
    }

    testWidgets('T1 "45,000" stops the save; "45000" saves after the '
        'write lands, with a toast', (t) async {
      final w = await openEditor(t);
      w.hold = Completer<void>();
      await t.enterText(_box('Selling (PKR)'), '45,000');
      await t.pump();
      await t.tap(find.text('Save'));
      await t.pump();
      expect(w.calls, isEmpty, reason: 'nothing may be written');
      expect(find.text('Add a service'), findsOneWidget);
      expect(
          find.textContaining(
              'This box would save Rs 0 for "45,000". Type it as 45000.'),
          findsOneWidget,
          reason: 'the stop sentence, once');
      expect(find.text('Not saved: check the numbers marked above.'),
          findsOneWidget);

      await t.enterText(_box('Selling (PKR)'), '45000');
      await t.pump();
      expect(find.textContaining('selling Rs 45,000'), findsOneWidget);
      // Every box agrees again: the dialog's red line goes with it.
      expect(find.text('Not saved: check the numbers marked above.'),
          findsNothing);
      await t.tap(find.text('Save'));
      await t.pump();
      expect(w.calls.single.sellPkr, 45000);
      // Still open while the write runs: it closes when the write lands.
      expect(find.text('Add a service'), findsOneWidget);
      expect(find.text('Saving…'), findsOneWidget);
      w.hold!.complete();
      await t.pumpAndSettle();
      expect(find.text('Add a service'), findsNothing);
      expect(find.text('Air ticket added.'), findsOneWidget);
    });

    testWidgets('T1b two taps before a redraw give one write', (t) async {
      final w = await openEditor(t);
      w.hold = Completer<void>();
      await t.tap(find.text('Save'));
      await t.tap(find.text('Save'), warnIfMissed: false);
      await t.pump();
      expect(w.calls.length, 1);
      w.hold!.complete();
      await t.pumpAndSettle();
    });

    testWidgets('T2 a refused write keeps the dialog and every entry',
        (t) async {
      final w = await openEditor(t, existing: _air);
      w.error = _denied();
      await t.enterText(_box('Supplier'), 'Saudia desk');
      await t.enterText(_box('Selling (PKR)'), '45000');
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(w.calls.length, 1);
      expect(find.text('Edit air ticket'), findsOneWidget);
      expect(find.text('Saudia desk'), findsOneWidget);
      expect(find.text('45000'), findsOneWidget);
      expect(
          find.text('Not saved. $_permission Your entries are still here.'),
          findsOneWidget);
      expect(find.text('Save'), findsOneWidget, reason: 'Save is back');
    });

    testWidgets('T3 no answer: cannot be closed while waiting, then '
        '"Not confirmed yet" and the buttons come back', (t) async {
      final w = await openEditor(t, existing: _air);
      w.hold = Completer<void>();
      await t.tap(find.text('Save'));
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pump();
      await t.tapAt(const Offset(4, 4));
      await t.pump();
      expect(find.text('Edit air ticket'), findsOneWidget,
          reason: 'Esc and a click outside wait for the write');
      await t.pump(const Duration(seconds: 21));
      expect(
          find.textContaining('Not confirmed yet. No answer from the '
              'database after 20 seconds.'),
          findsOneWidget);
      expect(find.textContaining('Check the booking before saving again.'),
          findsOneWidget);
      expect(find.text('Close'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
    });

    testWidgets('T4 a hidden cost is carried through untouched (KP-047)',
        (t) async {
      final w = await openEditor(t, existing: _air, showCosts: false);
      expect(find.text('Cost (PKR)'), findsNothing);
      await t.enterText(_box('Selling (PKR)'), '50000');
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(w.calls.single.costPkr, 12000);
      expect(w.calls.single.sellPkr, 50000);
    });

    testWidgets('T5 "2 adults" stops; blank Travellers saves 0 as today',
        (t) async {
      final w = await openEditor(t, existing: _air);
      await t.enterText(_box('Travellers'), '2 adults');
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(w.calls, isEmpty);
      expect(
          find.textContaining('This box would save 0 for "2 adults". Type '
              'figures only, for example 2.'),
          findsOneWidget);
      await t.enterText(_box('Travellers'), '');
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(w.calls.single.pax, 0);
    });

    testWidgets('T6 whatever agrees is saved exactly as today', (t) async {
      for (final typed in ['85000', ' 85000 ', '+500', '00500', '-500', '0',
        '']) {
        final w = await openEditor(t, existing: _air);
        await t.enterText(_box('Selling (PKR)'), typed);
        await t.tap(find.text('Save'));
        await t.pumpAndSettle();
        expect(w.calls.single.sellPkr, int.tryParse(typed.trim()) ?? 0,
            reason: typed);
      }
    });
  });

  // ── T7-T9 · "Cancel this booking?" (G08-S17) ─────────────────────────
  group('the cancel dialog', () {
    Future<_Cancel> openCancel(WidgetTester t) async {
      final w = _Cancel();
      await _openWith(t, (c) => showCancelBookingForTest(c, write: w.call));
      return w;
    }

    testWidgets('T7 refund "25,000" stops; "25000" cancels after the write '
        'lands, with the refund in the toast', (t) async {
      final w = await openCancel(t);
      w.value.hold = Completer<void>();
      await t.enterText(_box('Reason'), 'Customer changed dates');
      await t.enterText(_box('Refund owed to the customer (PKR)'), '25,000');
      await t.pump();
      await t.tap(find.text('Cancel booking'));
      await t.pump();
      expect(w.value.calls, isEmpty);
      expect(find.text('Cancel this booking?'), findsOneWidget);
      expect(
          find.textContaining(
              'This box would save Rs 0 for "25,000". Type it as 25000.'),
          findsOneWidget,
          reason: 'the stop sentence, once');
      expect(find.text('Not saved: check the numbers marked above.'),
          findsOneWidget);

      await t.enterText(_box('Refund owed to the customer (PKR)'), '25000');
      await t.pump();
      // Every box agrees again: the dialog's red line goes with it.
      expect(find.text('Not saved: check the numbers marked above.'),
          findsNothing);
      await t.tap(find.text('Cancel booking'));
      await t.pump();
      expect(w.value.calls.single, ('Customer changed dates', 0, 25000));
      expect(find.text('Cancelling…'), findsOneWidget);
      expect(find.text('Cancel this booking?'), findsOneWidget);
      w.value.hold!.complete();
      await t.pumpAndSettle();
      expect(find.text('Cancel this booking?'), findsNothing);
      expect(find.text('Booking cancelled. Refund owed: Rs 25,000.'),
          findsOneWidget);
    });

    testWidgets('T7b two taps give one cancellation; Esc waits', (t) async {
      final w = await openCancel(t);
      w.value.hold = Completer<void>();
      await t.tap(find.text('Cancel booking'));
      await t.tap(find.text('Cancel booking'), warnIfMissed: false);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pump();
      expect(w.value.calls.length, 1);
      expect(find.text('Cancel this booking?'), findsOneWidget);
      w.value.hold!.complete();
      await t.pumpAndSettle();
      expect(find.text('Booking cancelled. No refund owed.'), findsOneWidget);
    });

    testWidgets('T8 a refusal keeps the dialog and what was typed',
        (t) async {
      final w = await openCancel(t);
      w.value.error = _denied();
      await t.enterText(_box('Reason'), 'Visa refused');
      await t.enterText(_box('Supplier penalty (PKR)'), '5000');
      await t.enterText(_box('Refund owed to the customer (PKR)'), '20000');
      await t.tap(find.text('Cancel booking'));
      await t.pumpAndSettle();
      expect(find.text('Cancel this booking?'), findsOneWidget);
      expect(find.text('Visa refused'), findsOneWidget);
      expect(find.text('5000'), findsOneWidget);
      expect(find.text('20000'), findsOneWidget);
      expect(
          find.text('Not saved. $_permission Your entries are still here.'),
          findsOneWidget);
    });

    testWidgets('T8b no answer: "Keep it" becomes "Close", and the words '
        'say the cancellation may still go through', (t) async {
      final w = await openCancel(t);
      w.value.hold = Completer<void>();
      await t.tap(find.text('Cancel booking'));
      await t.pump(const Duration(seconds: 21));
      expect(find.text('Keep it'), findsNothing);
      expect(find.text('Close'), findsOneWidget);
      expect(
          find.textContaining('The cancellation may still go through when '
              'the connection returns. Check the booking before cancelling '
              'again.'),
          findsOneWidget);
    });

    testWidgets('T9 a blank refund is saved as 0, and the line says so',
        (t) async {
      final w = await openCancel(t);
      await t.enterText(_box('Refund owed to the customer (PKR)'), '');
      await t.pump();
      expect(find.text('Will be saved as Rs 0: no refund owed'),
          findsOneWidget);
      await t.tap(find.text('Cancel booking'));
      await t.pumpAndSettle();
      expect(w.value.calls.single, ('', 0, 0));
    });
  });

  // ── T10-T13 · Add booking (G08-S20) ──────────────────────────────────
  group('Add booking', () {
    const me = StaffMember(
      email: 'sales@mavensflytravel.com',
      name: 'Sales desk',
      department: Department.sales,
    );
    const older = ConfirmedBooking(
      number: 'MF-BKG-20261201-0007',
      customerName: 'Sana Ahmed',
      leadId: 'L1',
    );

    ConfirmedBooking? opened;
    var returned = false;

    Future<_FakeRepo> openAdd(WidgetTester t,
        {required bool already, BookingPrefill? prefill}) async {
      final repo = _FakeRepo(already ? older : null);
      debugQuickAddRepo = (_) => repo;
      addTearDown(() => debugQuickAddRepo = null);
      opened = null;
      returned = false;
      // The narrow layout: on a wide window the sitting list is a
      // ListView inside the dialog, and once it has a row a debug build
      // asserts on intrinsic sizes (pre-existing, recorded; release builds
      // skip the assertion). The Cancel/Done label shows whether anything
      // was added to the sitting.
      t.view.physicalSize = const Size(900, 1000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [staffSelfProvider.overrideWith((ref) => Stream.value(me))],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(builder: (context, ref, _) {
              ref.watch(staffSelfProvider);
              return TextButton(
                onPressed: () async {
                  opened = await showNewBooking(context, ref,
                      prefill: prefill ??
                          const BookingPrefill(
                              customerName: 'Sana Ahmed',
                              kind: 'transport',
                              leadId: 'L1',
                              sellPkr: 45000));
                  returned = true;
                },
                child: const Text('open'),
              );
            }),
          ),
        ),
      ));
      await t.pumpAndSettle();
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      // The transport's two required answers; the rest is prefilled.
      await t.enterText(find.widgetWithText(TextField, 'Vehicle *'), 'GMC');
      await t.enterText(
          find.widgetWithText(TextField, 'Route *'), 'Jeddah to Makkah');
      await t.pump();
      return repo;
    }

    const notice = 'This lead already has booking\nMF-BKG-20261201-0007.\n'
        'Nothing new was saved.';

    testWidgets('T10 Save & New from a lead that already has a booking',
        (t) async {
      final repo = await openAdd(t, already: true);
      await t.tap(find.text('Save & New'));
      await t.pumpAndSettle();
      expect(repo.created.length, 1);
      expect(find.text(notice), findsOneWidget);
      expect(find.textContaining(' saved '), findsNothing);
      expect(find.text('Cancel'), findsOneWidget,
          reason: 'nothing was added to the sitting (it would read Done)');
      expect(find.text('Sana Ahmed'), findsOneWidget,
          reason: 'the form is kept');
      expect(find.textContaining('Cost'), findsNothing);
      expect(find.textContaining('Margin'), findsNothing);
      expect(find.textContaining('Profit'), findsNothing);
    });

    testWidgets('T10b Save & Duplicate: the notice, and every Save button '
        'works again', (t) async {
      await openAdd(t, already: true);
      await t.tap(find.text('Save & Duplicate'));
      await t.pumpAndSettle();
      expect(find.text(notice), findsOneWidget);
      for (final label in ['Save & Duplicate', 'Save & New']) {
        final b = t.widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, label));
        expect(b.onPressed, isNotNull, reason: label);
      }
      expect(find.text('Save & Open'), findsOneWidget);
    });

    testWidgets('T11 Save & Open stays open; "Open booking" returns the '
        'booking that exists', (t) async {
      await openAdd(t, already: true);
      await t.tap(find.text('Save & Open'));
      await t.pumpAndSettle();
      expect(find.text('Add booking'), findsOneWidget);
      expect(returned, isFalse);
      expect(find.text(notice), findsOneWidget);
      await t.ensureVisible(find.text('Open booking'));
      await t.pumpAndSettle();
      await t.tap(find.text('Open booking'));
      await t.pumpAndSettle();
      expect(returned, isTrue);
      expect(opened?.number, 'MF-BKG-20261201-0007');
    });

    testWidgets('T12 from a request: "This request already has booking"',
        (t) async {
      await openAdd(t,
          already: true,
          prefill: const BookingPrefill(
              customerName: 'Sana Ahmed',
              kind: 'transport',
              requestRef: 'MF-REQ-20261201-0003',
              sellPkr: 45000));
      await t.tap(find.text('Save & New'));
      await t.pumpAndSettle();
      expect(
          find.text('This request already has booking\n'
              'MF-BKG-20261201-0007.\nNothing new was saved.'),
          findsOneWidget);
    });

    testWidgets('T13 a new booking still says "<number> saved HH:MM" and is '
        'listed (KP-048)', (t) async {
      final repo = await openAdd(t, already: false);
      await t.tap(find.text('Save & New'));
      await t.pumpAndSettle();
      expect(repo.created.length, 1);
      expect(find.textContaining('${repo.created.single.number} saved '),
          findsOneWidget);
      expect(find.text('Done'), findsOneWidget,
          reason: 'added to the sitting');
      expect(find.textContaining('already has booking'), findsNothing);
    });

    testWidgets('T13b two taps before a redraw save one booking', (t) async {
      final repo = await openAdd(t, already: false);
      // Both presses land before any redraw: the button's own handler is
      // called twice in a row, as two fast taps would (a tester tap
      // would miss the second time, once the first has disabled it).
      final press = t
          .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Save & New'))
          .onPressed!;
      press();
      press();
      await t.pumpAndSettle();
      expect(repo.created.length, 1);
    });
  });

  // ── T14 · the document viewer (G09-S5) ───────────────────────────────
  group('the document viewer', () {
    const doc = BookingDocument(
        id: 'd1',
        slot: 'confirmation',
        label: 'Supplier confirmation',
        fileName: 'Saudia / PNR: 6X2.pdf',
        mime: 'application/pdf');
    final pdf = Uint8List.fromList([37, 80, 68, 70, 45, 49]);

    Future<(List<(Uint8List, String)>, List<(Uint8List, String)>)> view(
        WidgetTester t, String data) async {
      final opened = <(Uint8List, String)>[];
      final saved = <(Uint8List, String)>[];
      await _openWith(
          t,
          (c) => showBookingDocumentData(c, doc, data,
              open: (b, n) async => opened.add((b, n)),
              download: (b, n) async => saved.add((b, n))));
      return (opened, saved);
    }

    testWidgets('T14 a PDF opens in a new tab or downloads, from the bytes '
        'already fetched, under a safe file name', (t) async {
      final (opened, saved) =
          await view(t, 'data:application/pdf;base64,${base64Encode(pdf)}');
      expect(find.text('Open in new tab'), findsOneWidget);
      expect(find.text('Download'), findsOneWidget);
      await t.tap(find.text('Open in new tab'));
      await t.pump();
      await t.tap(find.text('Download'));
      await t.pump();
      expect(opened.length, 1);
      expect(saved.length, 1);
      expect(opened.single.$1, pdf);
      expect(saved.single.$1, pdf);
      expect(opened.single.$2, 'Saudia-PNR-6X2.pdf');
      expect(saved.single.$2, 'Saudia-PNR-6X2.pdf');
    });

    testWidgets('T14b a file that cannot be read says so', (t) async {
      final (opened, _) = await view(t, 'data:application/pdf;base64,@@@');
      await t.tap(find.text('Open in new tab'));
      await t.pump();
      expect(opened, isEmpty);
      expect(find.text('This file could not be read.'), findsOneWidget);
    });

    testWidgets('T14c a missing file offers nothing to open', (t) async {
      await view(t, '');
      expect(find.text('This file could not be found in storage.'),
          findsOneWidget);
      expect(find.text('Open in new tab'), findsNothing);
      expect(find.text('Download'), findsNothing);
      expect(find.text('Close'), findsOneWidget);
    });
  });

  // ── T15 · removing a cost line (G09-S11) ─────────────────────────────
  group('the costing panel', () {
    const booking = ConfirmedBooking(
      number: 'MF-BKG-20261201-0009',
      otherCosts: [
        CostLine(description: 'Courier', vendor: 'TCS', amountPkr: 1500),
        CostLine(description: 'Bank charge', vendor: '', amountPkr: 300),
      ],
    );

    Future<List<ConfirmedBooking>> openPanel(WidgetTester t) async {
      final writes = <ConfirmedBooking>[];
      debugCostingSave = (next) async => writes.add(next);
      addTearDown(() => debugCostingSave = null);
      t.view.physicalSize = const Size(1280, 1000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: BookingCostingPanel(booking: booking, canManage: true),
            ),
          ),
        ),
      ));
      await t.pumpAndSettle();
      return writes;
    }

    testWidgets('T15 the X asks first, naming the line and its amount',
        (t) async {
      final writes = await openPanel(t);
      await t.tap(find.byTooltip('Remove this cost').first);
      await t.pumpAndSettle();
      expect(writes, isEmpty, reason: 'nothing before the answer');
      expect(find.text('Remove the cost "Courier"?'), findsOneWidget);
      expect(find.textContaining('Courier · TCS, PKR 1500'), findsOneWidget);
      await t.tap(find.text('Keep cost'));
      await t.pumpAndSettle();
      expect(writes, isEmpty);

      await t.tap(find.byTooltip('Remove this cost').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Remove cost'));
      await t.pumpAndSettle();
      expect(writes.single.otherCosts.map((l) => l.description).toList(),
          ['Bank charge']);
      // Said once the write lands (plan R7).
      expect(find.text('Cost removed.'), findsOneWidget);
    });

    testWidgets('T15b Enter on the question keeps the line', (t) async {
      final writes = await openPanel(t);
      await t.tap(find.byTooltip('Remove this cost').first);
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(find.text('Remove the cost "Courier"?'), findsNothing);
      expect(writes, isEmpty);
    });
  });
}

class _FakeRepo implements BookingRepo {
  _FakeRepo(this.existing);

  /// The booking that already exists for the lead or request, or null.
  final ConfirmedBooking? existing;
  final created = <ConfirmedBooking>[];

  @override
  Future<BookingSaveResult> create(ConfirmedBooking draft) async {
    created.add(draft);
    final e = existing;
    return e == null
        ? BookingSaveResult(draft)
        : BookingSaveResult(e, alreadyExisted: true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}
