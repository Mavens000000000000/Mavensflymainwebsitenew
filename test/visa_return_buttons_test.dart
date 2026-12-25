// Quick return buttons in the Travel Status column (owner, 26 Dec):
// "Returned on date" confirms the entered return date; "Change date"
// picks the actual date. Existing row dialog flow stays.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/visa_travel_report.dart';

import 'support/test_output.dart';

Map<String, dynamic> _row(String id, String name, String dep, String ret,
        String status, String label) =>
    {
      'id': id, 'posted': true, 'ref': 'POST-$id', 'invoice': 'INV-$id',
      'postedAt': '2026-12-01T05:00:00.000Z', 'postedBy': 'Asif',
      'agentId': 'a1', 'agentName': 'Al Noor Travels',
      'vendorId': 'v1', 'vendorName': 'Shirka Sample One',
      'name': name, 'passportNumber': 'ZZ000000$id', 'visaType': 'Umrah',
      'departure': dep, 'return': ret, 'plannedDays': 15,
      'remainingDays': -2, 'remaining': '2 Days Overdue',
      'status': status, 'statusLabel': label, 'history': const [],
    };

class _FakeApi implements VisaTravelApi {
  final confirmed = <String>[];
  @override
  Future<VisaTravelReport> report() async => VisaTravelReport(
        rows: [
          VisaTraveller.fromMap(_row('1', 'Overdue Traveller', '2026-12-05',
              '2026-12-24', 'overdue', 'Return Overdue')),
          VisaTraveller.fromMap(_row('2', 'Future Return Traveller',
              '2026-12-20', '2027-01-10', 'travelling', 'Travel Started')),
          VisaTraveller.fromMap(_row('3', 'Already Returned', '2026-11-20',
              '2026-12-05', 'returned', 'Returned')),
          VisaTraveller.fromMap(_row('4', 'Not Departed Yet', '2027-01-05',
              '2027-01-20', 'upcoming', 'Upcoming')),
        ],
        today: '2026-12-26',
        generatedAt: '2026-12-26T05:00:00.000Z',
        canEdit: true,
        canSeePosting: false,
      );
  @override
  Future<VisaTraveller> setDates(String id,
          {required String departure, required String returnDate}) =>
      throw UnimplementedError();
  @override
  Future<VisaTraveller> confirmReturned(String id, String actual) async {
    confirmed.add('$id:$actual');
    return VisaTraveller.fromMap(_row(id, 'Overdue Traveller', '2026-12-05',
        '2026-12-24', 'returned', 'Returned')
      ..['returnedActual'] = actual);
  }

  @override
  Future<VisaTraveller> undoReturned(String id, String reason) =>
      throw UnimplementedError();
}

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
  testWidgets('two quick buttons, entered date confirms, screenshot',
      (t) async {
    t.view.physicalSize = const Size(2100, 1050);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = _FakeApi();
    final key = GlobalKey();
    await t.pumpWidget(ProviderScope(
      overrides: [visaTravelApiProvider.overrideWithValue(api)],
      child: MaterialApp(
        theme: AppTheme.console,
        home: Scaffold(
            body: RepaintBoundary(
                key: key, child: const VisaTravelReportScreen())),
      ),
    ));
    await t.pumpAndSettle();

    // Overdue + future-return rows get both buttons; returned and
    // not-yet-departed rows get none.
    expect(find.text('Returned on date'), findsNWidgets(2));
    expect(find.text('Change date'), findsNWidgets(2));
    // Future entered return date cannot be confirmed as returned yet.
    final futureBtn = t.widget<OutlinedButton>(find.descendant(
        of: find.byKey(const ValueKey('travel-returned-on-date-2')),
        matching: find.byType(OutlinedButton)));
    expect(futureBtn.onPressed, isNull);

    await t.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = Directory('build/shots')..createSync(recursive: true);
      File('${dir.path}/visa-return-buttons.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });

    // "Returned on date" -> one confirm -> entered date sent, row flips.
    await t.tap(find.byKey(const ValueKey('travel-returned-on-date-1')));
    await t.pumpAndSettle();
    expect(find.text('Confirm passenger returned?'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('travel-quick-confirm')));
    await t.pumpAndSettle();
    expect(api.confirmed, ['1:2026-12-24']);
    expect(find.text('Returned on date'), findsOneWidget);

    // "Change date" opens the date picker for the actual return date.
    await t.tap(find.byKey(const ValueKey('travel-return-change-date-2')));
    await t.pumpAndSettle();
    expect(find.textContaining('actually returned'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(api.confirmed, ['1:2026-12-24']);
  });
}
