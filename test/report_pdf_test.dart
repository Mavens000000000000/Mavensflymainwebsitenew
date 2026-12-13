import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/report_pdf.dart';
import 'package:mavensfly/features/admin/widgets/search_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a grouped statement with totals renders as a PDF', () async {
    final rows = <ReportPdfRow>[];
    for (final g in ['ASSET', 'LIABILITY', 'INCOME', 'EXPENSE']) {
      rows.add(ReportPdfRow([g], ReportRowKind.group));
      for (var i = 0; i < 18; i++) {
        rows.add(ReportPdfRow(
            ['Account $g $i', 'code_$i', i.isEven ? '185,000' : '', i.isEven ? '' : '92,500']));
      }
      rows.add(ReportPdfRow(
          ['Total $g', '', '1,665,000', '832,500'], ReportRowKind.total));
    }
    final bytes = await buildReportPdfBytes(
        title: 'Trial Balance',
        subtitle: 'As at 13 Dec 2026',
        facts: const [('Accounts with a balance', '72'), ('Currency', 'PKR')],
        summary: const [
          ('Total debits', 'PKR 6,660,000'),
          ('Total credits', 'PKR 6,660,000'),
          ('Difference', 'Nil. Balanced'),
        ],
        headers: const ['Account', 'Code', 'Debit', 'Credit'],
        rows: rows,
        note: 'The books balance.',
        printedBy: 'Nida Akram',
        docSettings: const {});
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    await File('/tmp/report-tb.pdf').writeAsBytes(bytes);
  });

  test('plain rows: TOTAL is a total row; an empty statement still prints',
      () async {
    final rows = reportRowsOf([
      ['Rent', '45,000'],
      ['TOTAL', '45,000'],
    ]);
    expect(rows.last.kind, ReportRowKind.total);
    expect(rows.first.kind, ReportRowKind.normal);
    final bytes = await buildReportPdfBytes(
        title: 'Cash Book',
        headers: const ['Item', 'Amount'],
        rows: const [],
        docSettings: const {});
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  testWidgets('a party picker: type a name or phone, Enter chooses', (t) async {
    final picked = <String>[];
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SizedBox(
                width: 320,
                child: SearchPickerField(
                    label: 'Vendor',
                    value: '',
                    noneLabel: 'No vendor yet',
                    options: const [
                      PickOption('v1', 'Saudia', subtitle: '0300 1112223'),
                      PickOption('v2', 'Yukon Transport',
                          subtitle: '0321 5556667'),
                    ],
                    onChanged: picked.add)))));
    await t.tap(find.byType(SearchPickerField));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('picker-option-')), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('picker-search')), '5556');
    await t.pump();
    expect(find.text('Saudia'), findsNothing);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(picked, ['v2']);
    await t.tap(find.byType(SearchPickerField));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('picker-search')), 'zzz');
    await t.pump();
    expect(find.byKey(const ValueKey('picker-none')), findsOneWidget);
  });
}
