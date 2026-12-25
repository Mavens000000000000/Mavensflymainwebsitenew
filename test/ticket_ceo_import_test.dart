// CEO ticket import (owner, 25 Dec): cost imported, selling pending,
// margin added at posting makes the selling amount; a refund row
// carries refund from airline and refund to customer apart.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/posting_dialog.dart';

import 'support/console_look.dart';
import 'support/shots.dart';

PostingRow _row(String id, Map<String, dynamic> fields) => PostingRow(
      id: id,
      line: 1,
      fields: fields,
      errors: const [],
      state: 'imported',
      agentId: 'AG1',
      agentName: 'ZZ Agent',
      importedAt: '',
      source: 'tickets.xlsx',
      postingRef: '',
      invoice: '',
      postedBy: '',
      postedAt: '',
      paidPkr: 0,
      importStatus: 'Imported',
      allocation: 'Allocated',
      posting: 'Unposted',
      payment: '',
      block: '',
      costPkr: (fields['costPkr'] as num?) ?? 0,
      costVendorId: 'VN1',
      costVendor: 'ZZ Airline Desk',
    );

void main() {
  setUpAll(loadConsoleFonts);
  tearDownAll(deleteOwnShots);

  testShots('CEO margin makes selling; refund amounts stand apart',
      (t) async {
    final issued = _row('r1', {
      'name': 'ZZ Test Pax',
      'ticketNumber': '1570000000001',
      'sector': 'LHE-JED',
      'status': 'issued',
      'farePkr': 90000,
      'taxesPkr': 30000,
      'costPkr': 120000,
      'salePkr': 0,
    });
    final refund = _row('r2', {
      'name': 'ZZ Test Pax',
      'ticketNumber': '1570000000001',
      'sector': 'LHE-JED',
      'status': 'refund',
      'costPkr': 120000,
      'salePkr': 123000,
      'airlineRefundPkr': 110000,
      'refundToCustomerPkr': 100000,
    });
    final rows = [issued, refund];
    final board = PostingBoard(
      service: 'ticket',
      fields: const [
        PostingField('name', 'Passenger name', 'text', true),
        PostingField('ticketNumber', 'Ticket number', 'text', false),
        PostingField('sector', 'Sectors', 'text', false),
      ],
      template: const [
        ['Status'],
        ['Issued'],
      ],
      rows: rows,
      agents: const [PostingAgent('AG1', 'ZZ Agent', code: 'AG-0001')],
      customers: const [PostingAgent('CU1', 'ZZ Customer', code: 'CU-0001')],
      vendors: const [PostingAgent('VN1', 'ZZ Airline Desk', code: 'VN-0001')],
      batches: const [],
      services: const ['ticket'],
      canImport: true,
      canPost: true,
      ceoAmounts: true,
    );
    await pumpForShots(
      t,
      ProviderScope(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          builder: consoleLookBuilder,
          home: Scaffold(
            body: Builder(
              builder: (c) => Center(
                child: TextButton(
                  key: const ValueKey('open'),
                  onPressed: () => showDialog<Object?>(
                    context: c,
                    barrierDismissible: false,
                    builder: (_) => PostToAccountDialog(
                        board: board, rows: rows, showProfit: true),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
      const Size(1366, 768),
    );
    await t.tap(find.byKey(const ValueKey('open')));
    await t.pumpAndSettle();
    expect(find.textContaining('Selling pending'), findsOneWidget);
    expect(find.textContaining('Refund from airline'), findsWidgets);
    // Margin 3,000 on cost 120,000 makes selling 123,000.
    await t.enterText(find.byKey(const ValueKey('post-margin-r1')), '3000');
    await t.pumpAndSettle();
    final rate = t.widget<TextField>(
        find.byKey(const ValueKey('post-rate-r1')));
    expect(rate.controller!.text, '123000');
    await shoot(t, '01-ceo-ticket-posting');
  });
}
