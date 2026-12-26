// Visa Travel Tracking filters (owner, 26 Dec): date ranges, vendor
// filter, earliest departure on top, Posting Date first column.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/visa_travel_report.dart';

Map<String, dynamic> _row(String id, String name, String dep, String ret,
        String vendor, String postedAt) =>
    {
      'id': id, 'posted': true, 'ref': 'POST-$id', 'invoice': 'INV-$id',
      'postedAt': postedAt, 'postedBy': 'Asif',
      'agentId': 'a1', 'agentName': 'Al Noor Travels',
      'vendorId': 'v-$vendor', 'vendorName': vendor,
      'name': name, 'passportNumber': 'ZZ000000$id', 'visaType': 'Umrah',
      'departure': dep, 'return': ret, 'plannedDays': 15,
      'remainingDays': 40, 'remaining': '40 Days Remaining',
      'status': 'upcoming', 'statusLabel': 'Upcoming', 'history': const [],
    };

class _FakeApi implements VisaTravelApi {
  @override
  Future<VisaTravelReport> report() async => VisaTravelReport(
        rows: [
          // Deliberately out of sequence, as the server used to send.
          VisaTraveller.fromMap(_row('3', 'Later Traveller', '2027-02-10',
              '2027-02-25', 'Vendor Sample Two', '2026-12-20T05:00:00.000Z')),
          VisaTraveller.fromMap(_row('1', 'Earliest Traveller', '2027-01-05',
              '2027-01-20', 'Vendor Sample One', '2026-12-18T05:00:00.000Z')),
          VisaTraveller.fromMap(_row('2', 'Middle Traveller', '2027-01-20',
              '2027-02-04', 'Vendor Sample One', '2026-12-19T05:00:00.000Z')),
          VisaTraveller.fromMap(_row('4', 'Undated Traveller', '', '',
              'Vendor Sample Two', '2026-12-21T05:00:00.000Z')),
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
  Future<VisaTraveller> confirmReturned(String id, String actual) =>
      throw UnimplementedError();
  @override
  Future<VisaTraveller> undoReturned(String id, String reason) =>
      throw UnimplementedError();
}

void main() {
  test('sequence: earliest departure top, undated last', () {
    final rows = [
      VisaTraveller.fromMap(_row('3', 'C', '2027-02-10', '2027-02-25',
          'V2', '2026-12-20T05:00:00.000Z')),
      VisaTraveller.fromMap(_row('1', 'A', '2027-01-05', '2027-01-20',
          'V1', '2026-12-18T05:00:00.000Z')),
      VisaTraveller.fromMap(
          _row('4', 'D', '', '', 'V2', '2026-12-21T05:00:00.000Z')),
    ]..sort(travelRowOrder);
    expect(rows.map((r) => r.name).toList(), ['A', 'C', 'D']);
    expect(rows.first.vendorName, 'V1');
  });

  testWidgets('vendor filter, date chips, posting date first, screenshot',
      (t) async {
    t.view.physicalSize = const Size(1900, 1050);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(ProviderScope(
      overrides: [visaTravelApiProvider.overrideWithValue(_FakeApi())],
      child: MaterialApp(
        theme: AppTheme.console,
        home: Scaffold(
            body: RepaintBoundary(
                key: key, child: const VisaTravelReportScreen())),
      ),
    ));
    await t.pumpAndSettle();
    // Date range filters are on the screen.
    expect(find.text('Departure dates'), findsOneWidget);
    expect(find.text('Return dates'), findsOneWidget);
    expect(find.text('Posting dates'), findsOneWidget);
    // Posting Date is the first date column, before Departure.
    final postingX = t.getTopLeft(find.text('POSTING DATE')).dx;
    final departureX = t.getTopLeft(find.text('DEPARTURE')).dx;
    expect(postingX, lessThan(departureX));
    // Sequence on screen: earliest departure above later, undated last.
    double y(String n) => t.getTopLeft(find.text(n)).dy;
    expect(y('Earliest Traveller'), lessThan(y('Middle Traveller')));
    expect(y('Middle Traveller'), lessThan(y('Later Traveller')));
    expect(y('Later Traveller'), lessThan(y('Undated Traveller')));
    expect(find.text('Vendor Sample One'), findsWidgets);
    // The vendor is just "Vendor" everywhere (owner, 26 Dec): the
    // filter and the column header carry no longer name.
    expect(find.text('Vendor: All'), findsOneWidget);
    expect(find.text('VENDOR'), findsOneWidget);
    expect(find.textContaining('Shirka'), findsNothing);

    await t.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = Directory('build/shots')..createSync(recursive: true);
      File('${dir.path}/visa-tracking-filters.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });

    // Vendor filter: only that vendor's travellers remain.
    await t.tap(find.text('Vendor: All').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Vendor: Vendor Sample One').last);
    await t.pumpAndSettle();
    expect(find.text('Earliest Traveller'), findsOneWidget);
    expect(find.text('Middle Traveller'), findsOneWidget);
    expect(find.text('Later Traveller'), findsNothing);
    expect(find.text('Undated Traveller'), findsNothing);
    expect(cc.ink500, isNotNull);

    // The row popup calls it Vendor too.
    await t.tap(find.text('Earliest Traveller'));
    await t.pumpAndSettle();
    expect(find.text('Vendor'), findsOneWidget);
    expect(find.textContaining('Shirka'), findsNothing);
    await t.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = Directory('build/shots')..createSync(recursive: true);
      File('${dir.path}/visa-vendor-popup.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  });
}
