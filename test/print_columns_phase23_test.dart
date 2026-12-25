// Print columns Phase 2/3 + full filtered export (owner, 26 Dec):
// every report print/Excel asks which columns show (Select all =
// everything), and Booking CRM export/print carries the WHOLE
// filtered set — all pages, beyond the loaded window — never only
// the rows on screen.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/core/utils/export/ledger_pdf.dart';
import 'package:mavensfly/core/utils/export/print_columns.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';

class _Booking {
  const _Booking(this.id, this.customer, this.hotel, this.agent);
  final String id, customer, hotel, agent;
}

List<AppColumn<_Booking>> _cols() => [
      AppColumn(id: 'no', label: 'Booking', text: (r) => r.id),
      AppColumn(id: 'customer', label: 'Customer', text: (r) => r.customer),
      AppColumn(id: 'hotel', label: 'Hotel', text: (r) => r.hotel),
      AppColumn(id: 'agent', label: 'Agent', text: (r) => r.agent),
      AppColumn(
          id: 'note',
          label: 'Internal note',
          text: (r) => 'note-${r.id}',
          hiddenByDefault: true),
    ];

void main() {
  setUp(() {
    resetTableMemory();
    resetPrintColumnMemory();
  });

  test('export rows are the full filtered set, not the page', () {
    // 123 hotel bookings, page size 50: the file gets all 123.
    final all = [
      for (var i = 1; i <= 123; i++)
        _Booking('BK-$i', 'Guest $i', 'Sample Hotel', 'Sample Agent'),
    ];
    final filtered = appTableFilter(all, _cols(), 'hotel');
    expect(filtered.length, 123);
    final csv = appTableCsvRows(_cols(), filtered);
    expect(csv.length, 123);
    expect(csv.last.first, 'BK-123');
  });

  testWidgets('Print opens the column chooser over the table',
      (t) async {
    t.view.physicalSize = const Size(1400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    var loaded = 0;
    final page = [
      for (var i = 1; i <= 50; i++)
        _Booking('BK-$i', 'Guest $i', 'Sample Hotel', 'Sample Agent'),
    ];
    await t.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        navigatorKey: rootNavigatorKey,
        theme: AppTheme.console,
        home: Scaffold(
          body: AppTable<_Booking>(
            rows: page,
            columns: _cols(),
            rowId: (r) => r.id,
            stateKey: 'booking-crm-sample',
            pageSize: 50,
            exportName: 'mavensfly-bookings',
            exportTitle: 'Booking CRM — Hotels',
            exportAllRows: () async {
              loaded++;
              return [
                for (var i = 1; i <= 123; i++)
                  _Booking(
                      'BK-$i', 'Guest $i', 'Sample Hotel', 'Sample Agent'),
              ];
            },
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('Print'), findsOneWidget);
    expect(find.text('Export'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('app-table-print')));
    await t.pumpAndSettle();
    // The loader ran: export read beyond the 50 on screen.
    expect(loaded, 1);
    expect(find.byKey(const ValueKey('print-columns-dialog')),
        findsOneWidget);
    expect(find.text('Select all'), findsOneWidget);
    // Every column is offered, including the screen-hidden note.
    expect(find.text('Internal note'), findsOneWidget);
    expect(find.text('Agent'), findsWidgets);
    await t.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = Directory('build/shots')..createSync(recursive: true);
      File('${dir.path}/05-booking-crm-print-columns.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
    // Cancel prints nothing and closes cleanly.
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('print-columns-dialog')), findsNothing);
  });

  test('statement PDF builds with hidden parts', () async {
    final party = Party(
        id: 'p1', name: 'Sample Agent', type: 'agent', code: 'AGT-1');
    final lines = [
      StatementLine(
        date: DateTime(2026, 12, 20),
        voucherLabel: 'Invoice',
        ref: 'INV-1',
        details: 'Hotel booking for Sample Guest',
        debit: 100000,
        credit: 0,
        balance: 100000,
      ),
    ];
    final full = await buildPartyStatementPdfBytes(
      party: party,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 26),
      scopeLabel: 'All departments',
      opening: 0,
      lines: lines,
      aging: const [100000, 0, 0, 0],
      docSettings: const {},
    );
    final hidden = await buildPartyStatementPdfBytes(
      party: party,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 26),
      scopeLabel: 'All departments',
      opening: 0,
      lines: lines,
      aging: const [100000, 0, 0, 0],
      hiddenColumns: const {'details', 'balance', 'summary'},
      docSettings: const {},
    );
    expect(full.length, greaterThan(1000));
    expect(hidden.length, greaterThan(1000));
    expect(hidden.length, lessThan(full.length));
  });

  test('ledger PDF builds with hidden columns', () async {
    final lines = [
      LedgerPdfLine(
        date: DateTime(2026, 12, 20),
        type: 'Vendor bill',
        ref: 'BILL-1',
        account: 'Cost of Sales — Hotels',
        party: 'Sample Vendor',
        description: 'Hotel cost',
        debit: 50000,
        credit: 0,
        balance: 50000,
        status: 'Posted',
      ),
    ];
    final full = await buildLedgerPdfBytes(
      accountName: 'Cost of Sales — Hotels',
      opening: 0,
      totalDebit: 50000,
      totalCredit: 0,
      closing: 50000,
      lines: lines,
      docSettings: const {},
    );
    final hidden = await buildLedgerPdfBytes(
      accountName: 'Cost of Sales — Hotels',
      opening: 0,
      totalDebit: 50000,
      totalCredit: 0,
      closing: 50000,
      lines: lines,
      hiddenColumns: const {'party-description', 'status', 'credit'},
      docSettings: const {},
    );
    expect(full.length, greaterThan(1000));
    expect(hidden.length, greaterThan(1000));
  });
}
