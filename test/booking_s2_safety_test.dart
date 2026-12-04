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
library;

import 'dart:async';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/booking_detail.dart';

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
}
