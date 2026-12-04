// Batch S2 pictures, bookings: F1-F8 (G08-S18 service dialog, G08-S17
// "Cancel this booking?", G08-S20 Add booking, G09-S5 document viewer,
// G09-S11 removing a cost line). The shared part is s2_common.dart.
//
// Why the before set of THIS file comes from 0c489da and not 5b02e42:
// the base has no way to open these dialogs offline. The booking page
// builds `FirebaseFirestore.instance` while it draws (booking_detail.dart
// :82 at 5b02e42), the service and cancel dialogs are private to it, Add
// booking and the costing panel write through a repository built on the
// live database, and the document viewer first downloads the file. Commit
// 0c489da adds four test entry points (the same dialogs with the write
// handed in) and changes nothing staff see; this file uses them, so it
// compiles against 0c489da and the batch head only. The enquiry frames
// (s2_enquiry_frames_test.dart) need no entry point and their before set
// is 5b02e42 itself.
//
// Every frame is drawn over the real Booking CRM section with SAMPLE
// bookings (the full booking page cannot be drawn offline).
// The four test entry points of 0c489da are @visibleForTesting; this
// harness is a test that lives outside test/ (as the S1 harness does).
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/finance_models.dart' show CostLine;
import 'package:mavensfly/features/admin/admin_booking_crm.dart'
    show AdminBookingCrmSection;
import 'package:mavensfly/features/admin/booking_costing.dart';
import 'package:mavensfly/features/admin/booking_detail.dart';
import 'package:mavensfly/features/admin/booking_documents.dart';
import 'package:mavensfly/features/admin/booking_documents_panel.dart';
import 'package:mavensfly/features/admin/booking_quick_add.dart';
import 'package:mavensfly/features/admin/booking_repo.dart';

import '../admin/fixtures.dart' as fixtures;
import 's2_common.dart';

// ── SAMPLE data ───────────────────────────────────────────────────────

const _air = BookingComponent(
  id: 'c1',
  kind: 'flight',
  status: ComponentStatus.requested,
  supplierName: 'SAMPLE Airline desk',
  pax: 1,
  costPkr: 12000,
  sellPkr: 30000,
);

const _older = ConfirmedBooking(
  number: 'MF-BKG-991231-0001',
  customerName: 'SAMPLE Customer 01',
  leadId: 'sample-lead-01',
);

const _costed = ConfirmedBooking(
  number: 'MF-BKG-991231-0009',
  customerName: 'SAMPLE Customer 09',
  otherCosts: [
    CostLine(description: 'Courier', vendor: 'SAMPLE Courier', amountPkr: 1500),
    CostLine(description: 'Bank charge', vendor: '', amountPkr: 300),
  ],
);

const _pdf = BookingDocument(
  id: 'sample-doc-1',
  slot: 'confirmation',
  label: 'Supplier confirmation',
  fileName: 'SAMPLE supplier confirmation.pdf',
  mime: 'application/pdf',
);

/// Add booking's repository: `create` answers "already existed" with the
/// lead's older booking, as booking_repo.dart does for a lead that has one.
class _ExistingBookingRepo implements BookingRepo {
  _ExistingBookingRepo(this.run);
  final S2Run run;

  @override
  Future<BookingSaveResult> create(ConfirmedBooking draft) async {
    run.writes.add('create(${draft.customerName}) -> alreadyExisted '
        '${_older.number}');
    return const BookingSaveResult(_older, alreadyExisted: true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

List<Override> _world(S2Run run) => fixtures.samplePopulatedOverrides();

Widget _crm(S2Run run) => const AdminBookingCrmSection();

String _component(BookingComponent c) =>
    'write(${c.kind}: pax ${c.pax}, costPkr ${c.costPkr}, '
    'sellPkr ${c.sellPkr}, supplier "${c.supplierName}")';

Future<void> Function(BookingComponent) _serviceWrite(
  S2Run run, {
  bool refuse = false,
}) => (c) async {
  run.writes.add('${_component(c)}${refuse ? ' -> refused' : ''}');
  if (refuse) throw deniedForShots();
};

CancelBookingWrite _cancelWrite(S2Run run, {bool refuse = false}) =>
    ({required reason, required penaltyPkr, required refundDuePkr}) async {
      run.writes.add('cancel(reason "$reason", penaltyPkr $penaltyPkr, '
          'refundDuePkr $refundDuePkr)${refuse ? ' -> refused' : ''}');
      if (refuse) throw deniedForShots();
    };

/// Opens [open] from inside the console body, guarded, and records an
/// error nothing on the screen caught.
Future<void> _open(
  WidgetTester t,
  S2Run run,
  Future<void> Function(BuildContext) open,
) async {
  run.guarded(() {
    open(run.host).catchError((Object e) {
      run.uncaught.add(e.toString().split('\n').first);
    });
  });
  await steps(t);
}

Finder get _dialog => find.byType(Dialog);

List<String> _dialogState(String title) => [
  find.text(title).evaluate().isEmpty
      ? 'dialog "$title" closed'
      : 'dialog "$title" open',
];

// ── Frames ────────────────────────────────────────────────────────────

final _frames = <S2Frame>[
  S2Frame(
    'F1-service--selling-with-comma-save',
    'G08-S18',
    'Edit air ticket (SAMPLE), Selling typed "45,000", Save pressed',
    section: 'Booking CRM',
    overrides: _world,
    body: _crm,
    flow: (t, run) async {
      await _open(t, run, (c) => showComponentEditorForTest(c,
          existing: _air, showCosts: true, write: _serviceWrite(run)));
      final notes = reached(find.text('Edit air ticket'),
          'the service dialog', <String>[]);
      if (notes.isNotEmpty) return notes;
      await typeIn(t, 'Selling (PKR)', '45,000');
      await tapIn(t, run, find.descendant(
          of: _dialog, matching: find.text('Save')));
      return [...notes, ..._dialogState('Edit air ticket')];
    },
  ),
  S2Frame(
    'F2-service--typed-not-saved',
    'G08-S18',
    'Edit air ticket (SAMPLE), Travellers "2" and Selling "45000" typed, '
        'not saved',
    section: 'Booking CRM',
    overrides: _world,
    body: _crm,
    flow: (t, run) async {
      await _open(t, run, (c) => showComponentEditorForTest(c,
          existing: _air, showCosts: true, write: _serviceWrite(run)));
      final notes = reached(find.text('Edit air ticket'),
          'the service dialog', <String>[]);
      if (notes.isNotEmpty) return notes;
      await typeIn(t, 'Travellers', '2');
      await typeIn(t, 'Selling (PKR)', '45000');
      return notes;
    },
  ),
  S2Frame(
    'F3-service--save-refused',
    'G08-S18',
    'Edit air ticket (SAMPLE), Supplier and Selling "45000" typed, Save '
        'pressed, the database refuses (permission-denied)',
    section: 'Booking CRM',
    overrides: _world,
    body: _crm,
    flow: (t, run) async {
      await _open(t, run, (c) => showComponentEditorForTest(c,
          existing: _air,
          showCosts: true,
          write: _serviceWrite(run, refuse: true)));
      final notes = reached(find.text('Edit air ticket'),
          'the service dialog', <String>[]);
      if (notes.isNotEmpty) return notes;
      await typeIn(t, 'Supplier', 'SAMPLE Saudia desk');
      await typeIn(t, 'Selling (PKR)', '45000');
      await tapIn(t, run, find.descendant(
          of: _dialog, matching: find.text('Save')));
      return [...notes, ..._dialogState('Edit air ticket')];
    },
  ),
  S2Frame(
    'F3b-service--save-unanswered',
    'G08-S18',
    'Edit air ticket (SAMPLE), Selling "45000" typed, Save pressed, the '
        'database never answers; 21 seconds pass',
    section: 'Booking CRM',
    overrides: _world,
    body: _crm,
    flow: (t, run) async {
      await _open(t, run, (c) => showComponentEditorForTest(c,
          existing: _air,
          showCosts: true,
          write: (x) {
            run.writes.add('${_component(x)} -> no answer');
            return Completer<void>().future;
          }));
      final notes = reached(find.text('Edit air ticket'),
          'the service dialog', <String>[]);
      if (notes.isNotEmpty) return notes;
      await typeIn(t, 'Selling (PKR)', '45000');
      await tapIn(t, run, find.descendant(
          of: _dialog, matching: find.text('Save')));
      await t.pump(const Duration(seconds: 21));
      await steps(t);
      return [...notes, ..._dialogState('Edit air ticket')];
    },
  ),
  S2Frame(
    'F4-cancel--refund-with-comma',
    'G08-S17',
    '"Cancel this booking?", a reason and Refund "25,000" typed, Cancel '
        'booking pressed',
    section: 'Booking CRM',
    overrides: _world,
    body: _crm,
    flow: (t, run) async {
      await _open(t, run,
          (c) => showCancelBookingForTest(c, write: _cancelWrite(run)));
      final notes = reached(find.text('Cancel this booking?'),
          'the cancel dialog', <String>[]);
      if (notes.isNotEmpty) return notes;
      await typeIn(t, 'Reason', 'SAMPLE: customer changed dates');
      await typeIn(t, 'Refund owed to the customer (PKR)', '25,000');
      await tapIn(t, run, find.text('Cancel booking'));
      return [...notes, ..._dialogState('Cancel this booking?')];
    },
  ),
  S2Frame(
    'F4b-cancel--typed-not-saved',
    'G08-S17',
    '"Cancel this booking?", a reason and Refund "20000" typed, nothing '
        'pressed (the penalty left at 0)',
    section: 'Booking CRM',
    overrides: _world,
    body: _crm,
    flow: (t, run) async {
      await _open(t, run,
          (c) => showCancelBookingForTest(c, write: _cancelWrite(run)));
      final notes = reached(find.text('Cancel this booking?'),
          'the cancel dialog', <String>[]);
      if (notes.isNotEmpty) return notes;
      await typeIn(t, 'Reason', 'SAMPLE: customer changed dates');
      await typeIn(t, 'Refund owed to the customer (PKR)', '20000');
      return notes;
    },
  ),
  S2Frame(
    'F5-cancel--refused',
    'G08-S17',
    '"Cancel this booking?", reason, penalty 5000 and refund 20000 typed, '
        'Cancel booking pressed, the database refuses (permission-denied)',
    section: 'Booking CRM',
    overrides: _world,
    body: _crm,
    flow: (t, run) async {
      await _open(t, run, (c) => showCancelBookingForTest(c,
          write: _cancelWrite(run, refuse: true)));
      final notes = reached(find.text('Cancel this booking?'),
          'the cancel dialog', <String>[]);
      if (notes.isNotEmpty) return notes;
      await typeIn(t, 'Reason', 'SAMPLE: visa refused');
      await typeIn(t, 'Supplier penalty (PKR)', '5000');
      await typeIn(t, 'Refund owed to the customer (PKR)', '20000');
      await tapIn(t, run, find.text('Cancel booking'));
      return [...notes, ..._dialogState('Cancel this booking?')];
    },
  ),
  S2Frame(
    'F6-add-booking--lead-already-booked',
    'G08-S20',
    'Add booking from SAMPLE lead 01, which already has booking '
        'MF-BKG-991231-0001; Vehicle and Route typed, Save & New pressed',
    section: 'Booking CRM',
    overrides: _world,
    body: (run) => Consumer(builder: (context, ref, _) {
      run.ref = ref;
      return const AdminBookingCrmSection();
    }),
    flow: (t, run) async {
      debugQuickAddRepo = (_) => _ExistingBookingRepo(run);
      addTearDown(() => debugQuickAddRepo = null);
      await _open(t, run, (c) async {
        await showNewBooking(c, run.ref!,
            prefill: const BookingPrefill(
              customerName: 'SAMPLE Customer 01',
              phone: fixtures.kSamplePhone,
              // A lead carries its department; without one, the demo
              // super admin's own ("super") is not in the dropdown and a
              // debug build asserts (pre-existing, recorded).
              dept: 'transport',
              kind: 'transport',
              leadId: 'sample-lead-01',
              sellPkr: 45000,
            ));
      });
      final notes = reached(
          find.descendant(of: _dialog, matching: find.text('Add booking')),
          'the Add booking dialog', <String>[]);
      if (notes.isNotEmpty) return [...notes, 'uncaught: ${run.uncaught}'];
      await typeIn(t, 'Vehicle *', 'SAMPLE GMC');
      await typeIn(t, 'Route *', 'Jeddah to Makkah');
      await tapIn(t, run, find.text('Save & New'));
      // What the form says now sits at the end of its scrolling part:
      // brought into view as a person would scroll to it.
      final said = find.textContaining(RegExp(r'already has booking| saved '));
      try {
        if (said.evaluate().isNotEmpty) {
          await t.ensureVisible(said.first);
          await steps(t);
        }
        return [
          ...notes,
          for (final e in said.evaluate())
            'says: ${(e.widget is Text ? (e.widget as Text).data : null) ?? e.widget.runtimeType}',
        ];
      } catch (e) {
        // The dialog's layout failed (see the row's errors): the finder
        // cannot walk it. The picture shows what is drawn.
        return [
          ...notes,
          'could not read the dialog after Save & New: '
              '${e.toString().split('\n').first}',
        ];
      }
    },
  ),
  S2Frame(
    'F7-document-viewer--pdf',
    'G09-S5',
    'A stored PDF (SAMPLE supplier confirmation) opened in the viewer',
    section: 'Booking CRM',
    overrides: _world,
    body: _crm,
    flow: (t, run) async {
      final bytes = Uint8List.fromList(utf8.encode('%PDF-1.4 SAMPLE'));
      await _open(t, run, (c) => showBookingDocumentData(c, _pdf,
          'data:application/pdf;base64,${base64Encode(bytes)}',
          open: (b, n) async => run.writes.add('open($n)'),
          download: (b, n) async => run.writes.add('download($n)')));
      return reached(find.text('SAMPLE supplier confirmation.pdf'),
          'the viewer', <String>[]);
    },
  ),
  S2Frame(
    'F8-cost-line--remove',
    'G09-S11',
    'The costing panel of SAMPLE booking 0009 (Courier PKR 1500, Bank '
        'charge PKR 300); the X on "Courier" pressed',
    section: 'Booking CRM',
    overrides: _world,
    body: (run) {
      final booking = ValueNotifier<ConfirmedBooking>(_costed);
      // As the booking page: the panel redraws from the stored booking
      // (here, from what the fake write stored).
      debugCostingSave = (next) async {
        run.writes.add('save(otherCosts: '
            '${next.otherCosts.map((l) => l.description).join(', ')})');
        booking.value = next;
      };
      return ValueListenableBuilder<ConfirmedBooking>(
        valueListenable: booking,
        builder: (context, b, _) => SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: BookingCostingPanel(booking: b, canManage: true),
        ),
      );
    },
    flow: (t, run) async {
      addTearDown(() => debugCostingSave = null);
      final x = find.byTooltip('Remove this cost');
      final notes = reached(x, 'the X on a cost line', <String>[]);
      if (notes.isNotEmpty) return notes;
      await tapIn(t, run, x.first);
      return [
        ...notes,
        find
                .descendant(
                  of: find.byType(BookingCostingPanel),
                  matching: find.textContaining('Courier'),
                )
                .evaluate()
                .isEmpty
            ? 'the line "Courier" is gone from the panel'
            : 'the line "Courier" is still listed',
      ];
    },
  ),
];

void main() => runS2Frames('booking', _frames);
