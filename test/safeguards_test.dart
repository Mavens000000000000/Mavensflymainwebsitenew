import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/quotation_agents.dart';
import 'package:mavensfly/data/safeguards_api.dart';
import 'package:mavensfly/features/admin/safeguards.dart';

InvoiceDoc _inv({int unit = 300000, int discount = 0, String name = 'Ahmed'}) =>
    InvoiceDoc(
        id: 'i1',
        number: 'MF-INV-1',
        customerName: name,
        phone: '0300',
        dept: 'umrah',
        discountPkr: discount,
        items: [InvoiceItem(title: 'Umrah', unitPkr: unit)]);

Future<void> _open(WidgetTester t, Future<void> Function(BuildContext) open) async {
  t.view.physicalSize = const Size(1400, 1200);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
      home: Scaffold(
          body: Builder(
              builder: (c) => TextButton(
                  onPressed: () => open(c), child: const Text('go'))))));
  await t.tap(find.text('go'));
  await t.pumpAndSettle();
}

void main() {
  test('a closed month is closed for every date in or before it', () {
    const b = Books(closedThrough: '2026-11');
    expect(b.isClosed(DateTime.utc(2026, 11, 30, 18)), isTrue);
    expect(b.isClosed(DateTime.utc(2026, 10, 1)), isTrue);
    // 1 December in Pakistan is 19:00 UTC on 30 November.
    expect(b.isClosed(DateTime.utc(2026, 11, 30, 19)), isFalse);
    expect(b.isClosed(DateTime.utc(2026, 12, 5)), isFalse);
    expect(const Books().isClosed(DateTime.utc(2020)), isFalse);
    expect(monthName('2026-11'), 'November 2026');
  });

  test('only a change over the limit waits, and never an approver\'s', () {
    const b = Books(approvalLimitPkr: 1000000);
    expect(b.needsApproval(1000000), isFalse);
    expect(b.needsApproval(1000001), isTrue);
    expect(b.needsApproval(-1500000), isTrue);
    expect(const Books(canApprove: true).needsApproval(9000000), isFalse);
  });

  test('the history says what changed, old and new, and nothing else', () {
    final c = invoiceChanges(_inv(), _inv(unit: 280000, discount: 5000));
    expect([for (final x in c) x.field], ['Total', 'Discount', 'Lines']);
    expect(c.first.from, 'Rs 300,000');
    expect(c.first.to, 'Rs 275,000');
    expect(invoiceChanges(_inv(), _inv()), isEmpty);
  });

  test('WhatsApp numbers and links', () {
    expect(whatsappNumber('0300-1234567'), '923001234567');
    expect(whatsappNumber('+92 300 1234567'), '923001234567');
    // Typed without its 0 (audit 29, SALES-E11).
    expect(whatsappNumber('300 1234567'), '923001234567');
    expect(whatsappNumber('0092 300 1234567'), '923001234567');
    expect(whatsappNumber('12'), '');
    expect(whatsappLink('0300-1234567', 'Hi & bye'),
        'https://wa.me/923001234567?text=Hi%20%26%20bye');
  });

  test('the reminder names each invoice and the total', () {
    final m = reminderMessage({
      'name': 'Al Noor Travels',
      'duePkr': 500000,
      'invoices': [
        {'number': 'MF-INV-D1', 'duePkr': 200000, 'days': 40},
        {'number': 'MF-INV-D2', 'duePkr': 300000, 'days': 12},
      ],
    });
    expect(m, contains('Al Noor Travels'));
    expect(m, contains('MF-INV-D1'));
    expect(m, contains('(40 days)'));
    expect(m, contains('invoices are'));
    expect(m, contains('Total due'));
  });

  test('an account and an agent carry the sales agent who deals with them',
      () {
    const p = Party(id: 'a', name: 'Al Noor', type: 'agent', salesAgent: 's@x');
    expect(p.toMap()['salesAgent'], 's@x');
    expect(Party.fromMap('a', p.toMap()).salesAgent, 's@x');
    expect(const Party(id: 'b', name: 'B', type: 'agent').toMap()
        .containsKey('salesAgent'), isFalse);
    expect(QuotationAgent.fromMap({'id': 'a', 'name': 'A', 'salesAgent': 's@x'})
        .salesAgent, 's@x');
  });

  testWidgets('the overdue list shows each party with a reminder button',
      (t) async {
    await _open(
        t,
        (c) => showOverdue(c,
            load: () async => {
                  'days': 7,
                  'invoices': 1,
                  'totalPkr': 200000,
                  'parties': [
                    {
                      'name': 'Al Noor Travels',
                      'agent': true,
                      'phone': '0300-1112223',
                      'duePkr': 200000,
                      'oldestDays': 40,
                      'invoices': [
                        {
                          'number': 'MF-INV-D1',
                          'date': '2026-11-05',
                          'duePkr': 200000,
                          'totalPkr': 300000,
                          'days': 40
                        },
                      ],
                    },
                  ],
                }));
    expect(find.textContaining('1 invoices unpaid for 7 days or more'),
        findsOneWidget);
    expect(find.textContaining('Agent: Al Noor Travels'), findsOneWidget);
    expect(find.textContaining('MF-INV-D1'), findsOneWidget);
    expect(find.byKey(const ValueKey('overdue-remind-Al Noor Travels')),
        findsOneWidget);
  });

  testWidgets('the history lists who, what, old and new', (t) async {
    await _open(
        t,
        (c) => showRecordHistory(c,
            recordId: 'i1',
            number: 'MF-INV-1',
            load: (_) async => [
                  {
                    'at': '2026-12-15T06:00:00Z',
                    'byName': 'Sana',
                    'action': 'edited',
                    'note': '',
                    'changes': [
                      {'field': 'Total', 'from': 'Rs 300,000', 'to': 'Rs 280,000'},
                    ],
                  },
                ]));
    expect(find.text('History of MF-INV-1'), findsOneWidget);
    expect(find.textContaining('Sana · edited'), findsOneWidget);
    expect(find.text('Total: Rs 300,000  ›  Rs 280,000'), findsOneWidget);
  });

  testWidgets('a record with no history says since when it is kept',
      (t) async {
    await _open(
        t,
        (c) => showRecordHistory(c,
            recordId: 'x', number: 'MF-INV-2', load: (_) async => []));
    expect(find.byKey(const ValueKey('history-empty')), findsOneWidget);
  });

  group('the automatic copies in the month-end window', () {
    const shared = 'The folder “MavensFLY backups (private)” in Google Drive '
        'is shared with other people. Stop sharing it.';
    Map<String, dynamic> copies(String driveError) => {
          'configured': true,
          'files': [
            {'name': 'x', 'at': '2026-12-20T21:20:00.000Z', 'bytes': 2048}
          ],
          'drive': {
            'connected': true,
            'folder': 'MavensFLY backups (private)',
            'at': '2026-12-21T21:20:00.000Z',
            'records': 5,
            'bytes': 2048,
            'error': driveError,
          },
        };
    Text line(WidgetTester t, String key) =>
        t.widget<Text>(find.byKey(ValueKey(key)));

    testWidgets('a place without a good copy is red, the other is not',
        (t) async {
      await _open(
          t,
          (c) => showBooks(c,
              load: () async => const Books(isCeo: true),
              loadBackups: () async => copies(shared)));
      expect(line(t, 'books-backup').data, endsWith(shared));
      expect(line(t, 'books-backup').style?.color, cc.error);
      expect(line(t, 'books-backup-1').data,
          startsWith('Every night a full copy is kept on the server'));
      expect(line(t, 'books-backup-1').style?.color, isNot(cc.error));
    });

    testWidgets('after a press that failed the window shows how it stands now',
        (t) async {
      var asked = 0;
      await _open(
          t,
          (c) => showBooks(c,
              load: () async => const Books(isCeo: true),
              loadBackups: () async => copies(asked++ == 0 ? '' : shared),
              backUp: () async => throw const SafeguardRefused(
                  'The copy is on the server, but not in Google Drive.', 503)));
      expect(line(t, 'books-backup').data, contains('Last copy: '));
      await t.ensureVisible(find.byKey(const ValueKey('books-backup-run')));
      await t.tap(find.byKey(const ValueKey('books-backup-run')));
      await t.pumpAndSettle();
      expect(find.text('The copy is on the server, but not in Google Drive.'),
          findsOneWidget);
      expect(find.text('Backup made.'), findsNothing);
      expect(line(t, 'books-backup').data, endsWith(shared));
      expect(line(t, 'books-backup').style?.color, cc.error);
      expect(asked, 2);
    });

    testWidgets('nobody but the CEO is shown them, and nobody else asks',
        (t) async {
      await _open(
          t,
          (c) => showBooks(c,
              load: () async => const Books(isAccounts: true),
              loadBackups: () async => throw StateError('asked')));
      expect(find.text('Automatic daily backup'), findsNothing);
      expect(find.byKey(const ValueKey('books-closed')), findsOneWidget);
    });
  });

  // Release 23 review, minor 6: the question before a month is closed
  // was held by no test.
  group('closing a month', () {
    final now = DateTime.now();
    final month = monthName(monthKey(DateTime(now.year, now.month, 0)));

    testWidgets('asks first, in plain words, and Cancel closes nothing',
        (t) async {
      var loaded = 0;
      await _open(
          t,
          (c) => showBooks(c, load: () async {
                loaded++;
                return const Books(isAccounts: true);
              }));
      expect(find.byKey(const ValueKey('books-close')), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('books-close')));
      await t.pumpAndSettle();
      expect(find.text('Close $month?'), findsOneWidget);
      expect(
          find.text('No voucher dated in it or before can be added, changed '
              'or voided afterwards. Only the CEO can open it again, with a '
              'reason.'),
          findsOneWidget);
      // The question's own button, over the window's.
      expect(
          find.descendant(
              of: find.byType(AlertDialog).last,
              matching: find.widgetWithText(FilledButton, 'Close $month')),
          findsOneWidget);
      await t.tap(find.widgetWithText(TextButton, 'Cancel'));
      await t.pumpAndSettle();
      expect(find.text('Close $month?'), findsNothing);
      expect(find.text('$month is closed.'), findsNothing);
      expect(find.text('Books and safeguards'), findsOneWidget);
      expect(loaded, 1, reason: 'nothing was done, so nothing was reloaded');
    });
  });
}
