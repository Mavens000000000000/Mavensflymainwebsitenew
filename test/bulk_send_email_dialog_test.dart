// Bulk "Send by email": each document to its own customer, nothing to
// a missing address or a cancelled document, and an honest result.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/features/admin/widgets/bulk_send_email_dialog.dart';

class _FakeApi implements DocumentEmailApi {
  final sent = <DocumentEmailRequest>[];
  Set<String> emailedInvoices = {};
  Set<String> refuse = {};
  MailboxStatus? status = (company: true, gmail: true);
  Completer<void>? gate;

  @override
  Future<Set<String>?> sentNumbers(DocEmailKind kind) async =>
      kind == DocEmailKind.invoice ? emailedInvoices : const {};

  @override
  Future<List<DocEmailRecord>?> history(DocEmailKind k, String n) async =>
      const [];

  @override
  Future<MailboxStatus?> mailboxes() async => status;

  @override
  Future<void> send(DocumentEmailRequest request) async {
    if (gate != null) await gate!.future;
    if (refuse.contains(request.number)) {
      throw const DocumentEmailFailure(
          'The mailbox refused the email. Nothing was sent.');
    }
    sent.add(request);
  }
}

final _pdf = Uint8List.fromList('%PDF-1.4 sample'.codeUnits);

BulkEmailItem _item(String n, String name, String to,
        {bool cancelled = false,
        DocEmailKind kind = DocEmailKind.invoice,
        Future<Uint8List> Function()? buildPdf}) =>
    BulkEmailItem(
      kind: kind,
      number: n,
      to: to,
      customerName: name,
      amountText: 'PKR 1,000',
      dueText: kind == DocEmailKind.invoice ? 'PKR 400' : '',
      cancelled: cancelled,
      buildPdf: buildPdf ?? () async => _pdf,
    );

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pump();
}

int? _result;

Future<void> _open(WidgetTester t, _FakeApi api, List<BulkEmailItem> items,
    {double width = 1144, bool dark = false}) async {
  t.view.physicalSize = Size(width, 1600);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  if (dark) {
    setConsoleBrightness(true);
    addTearDown(() => setConsoleBrightness(false));
  }
  _result = null;
  await t.pumpWidget(ProviderScope(
    overrides: [documentEmailApiProvider.overrideWithValue(api)],
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () async =>
                  _result = await showBulkSendEmail(context, items),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  ));
  await t.tap(find.text('open'));
  await _settle(t);
}

final _three = [
  _item('MF-INV-1', 'Tariq Mahmood', 'tariq@example.test'),
  _item('MF-INV-2', 'Bilal Hussain', ' bilal@example.test '),
  _item('MF-RCP-1', 'Hira Baig', 'hira@example.test',
      kind: DocEmailKind.receipt),
];

void main() {
  for (final dark in [false, true]) {
    for (final w in [390.0, 820.0, 1144.0]) {
      testWidgets(
          'the dialog at W ${w.toInt()}${dark ? ' at night' : ''}: lists '
          'what will be sent and what is left out, nothing overflows',
          (t) async {
        await _open(
            t,
            _FakeApi()..emailedInvoices = {'MF-INV-2'},
            [
              ..._three,
              _item('MF-INV-3', 'Zainab Qureshi', ''),
              _item('MF-INV-4', 'Faisal Javed', 'faisal@example.test',
                  cancelled: true),
            ],
            width: w,
            dark: dark);
        expect(t.takeException(), isNull);
        expect(find.text('WILL BE SENT (2)'), findsOneWidget);
        expect(find.text('MF-INV-1 · Tariq Mahmood'), findsOneWidget);
        expect(find.text('tariq@example.test'), findsOneWidget);
        expect(find.text('MF-RCP-1 · Hira Baig'), findsOneWidget);
        expect(find.text('Leave out 1 already emailed'), findsOneWidget);
        expect(find.text('MF-INV-2 · Bilal Hussain'), findsNothing);
        expect(find.text('LEFT OUT (2)'), findsOneWidget);
        expect(find.text('No email address'), findsOneWidget);
        expect(find.text('Cancelled'), findsOneWidget);
        expect(find.text('Send 2 emails'), findsOneWidget);
      });
    }
  }

  testWidgets('one press sends each document to its own customer with its '
      'own words, from the chosen mailbox, and reports the count', (t) async {
    final api = _FakeApi();
    await _open(t, api, _three);
    await t.tap(find.text('MavensFly Gmail'));
    await t.pump();
    await t.tap(find.text('Send 3 emails'));
    await _settle(t);
    expect(api.sent.map((r) => '${r.number}>${r.to}'), [
      'MF-INV-1>tariq@example.test',
      'MF-INV-2>bilal@example.test',
      'MF-RCP-1>hira@example.test',
    ]);
    expect(api.sent.every((r) => r.mailbox == DocMailbox.gmail), isTrue);
    expect(api.sent[0].kind, DocEmailKind.invoice);
    expect(api.sent[0].subject,
        'Invoice MF-INV-1 from MavensFly Travel & Tours');
    expect(api.sent[0].message, contains('Dear Tariq Mahmood,'));
    expect(api.sent[0].message, contains('Balance due: PKR 400.'));
    expect(api.sent[1].message, contains('Dear Bilal Hussain,'));
    expect(api.sent[2].kind, DocEmailKind.receipt);
    expect(api.sent[2].message, contains('Amount received: PKR 1,000.'));
    expect(api.sent[2].filename, 'MF-RCP-1-Hira-Baig.pdf');
    expect(find.text('3 emails sent from MavensFly Gmail.'), findsOneWidget);
    await t.tap(find.text('Close'));
    await _settle(t);
    expect(_result, 3);
  });

  testWidgets('an already emailed document is left out unless the box is '
      'unticked', (t) async {
    final api = _FakeApi()..emailedInvoices = {'MF-INV-2'};
    await _open(t, api, _three);
    expect(find.text('Send 2 emails'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('bulk-email-skip-emailed')));
    await t.pump();
    expect(find.text('WILL BE SENT (3)'), findsOneWidget);
    await t.tap(find.text('Send 3 emails'));
    await _settle(t);
    expect(api.sent, hasLength(3));
  });

  testWidgets('a refusal or a PDF that cannot be prepared does not stop '
      'the rest, and is named in the result', (t) async {
    final api = _FakeApi()..refuse = {'MF-INV-2'};
    await _open(t, api, [
      _item('MF-INV-1', 'Tariq Mahmood', 'tariq@example.test',
          buildPdf: () async => throw StateError('font')),
      _three[1],
      _three[2],
    ]);
    await t.tap(find.text('Send 3 emails'));
    await _settle(t);
    expect(api.sent.map((r) => r.number), ['MF-RCP-1']);
    expect(find.text('1 sent, 2 not sent.'), findsOneWidget);
    expect(find.text('NOT SENT'), findsOneWidget);
    expect(find.text('Could not prepare the PDF.'), findsOneWidget);
    expect(find.text('The mailbox refused the email. Nothing was sent.'),
        findsOneWidget);
    await t.tap(find.text('Close'));
    await _settle(t);
    expect(_result, 1);
  });

  testWidgets('while sending the button counts and waits, and Go back is '
      'off', (t) async {
    final api = _FakeApi()..gate = Completer<void>();
    await _open(t, api, _three);
    await t.tap(find.text('Send 3 emails'));
    await t.pump();
    expect(find.text('Sending 1 of 3…'), findsOneWidget);
    expect(
        t
            .widget<FilledButton>(
                find.byKey(const ValueKey('bulk-email-submit')))
            .onPressed,
        isNull);
    expect(
        t.widget<TextButton>(find.widgetWithText(TextButton, 'Go back'))
            .onPressed,
        isNull);
    api.gate!.complete();
    await _settle(t);
    expect(find.text('3 emails sent from Company mailbox.'), findsOneWidget);
  });

  testWidgets('one press sends at most 25 and says how many are left',
      (t) async {
    final api = _FakeApi();
    await _open(t, api, [
      for (var i = 0; i < 30; i++)
        _item('MF-INV-$i', 'Customer $i', 'c$i@example.test'),
    ]);
    expect(find.text('WILL BE SENT (25)'), findsOneWidget);
    expect(
        find.text('5 more are left for the next press: one press sends at '
            'most 25.'),
        findsOneWidget);
    await t.tap(find.text('Send 25 emails'));
    await _settle(t);
    expect(api.sent, hasLength(25));
  });

  testWidgets('bulk reminders: only invoices with a balance are reminded, '
      'each with its own balance', (t) async {
    final api = _FakeApi();
    BulkEmailItem rem(String n, String name, String due, {String? why}) =>
        BulkEmailItem(
          kind: DocEmailKind.paymentReminder,
          number: n,
          to: '${name.toLowerCase()}@example.test',
          customerName: name,
          amountText: 'PKR 9,000',
          dueText: due,
          blockedReason: why,
          buildPdf: () async => _pdf,
        );
    _result = null;
    t.view.physicalSize = const Size(1144, 1600);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [documentEmailApiProvider.overrideWithValue(api)],
      child: MaterialApp(
        theme: consoleTheme(cc, AppTheme.console),
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showBulkSendEmail(
                  context,
                  title: 'Send payment reminders',
                  [
                    rem('MF-INV-1', 'Tariq', 'PKR 4,000'),
                    rem('MF-INV-2', 'Bilal', 'PKR 9,000'),
                    rem('MF-INV-3', 'Hira', 'PKR 0', why: 'Nothing due'),
                  ]),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await _settle(t);
    expect(find.text('Send payment reminders'), findsOneWidget);
    expect(find.text('LEFT OUT (1)'), findsOneWidget);
    expect(find.text('Nothing due'), findsOneWidget);
    await t.tap(find.text('Send 2 emails'));
    await _settle(t);
    expect(api.sent.map((r) => r.kind).toSet(),
        {DocEmailKind.paymentReminder});
    expect(api.sent[0].subject,
        'Payment reminder MF-INV-1 from MavensFly Travel & Tours');
    expect(api.sent[0].message, contains('Dear Tariq,'));
    expect(api.sent[0].message, contains('Balance due: PKR 4,000.'));
    expect(api.sent[1].message, contains('Balance due: PKR 9,000.'));
    expect(api.sent.any((r) => r.number == 'MF-INV-3'), isFalse);
  });

  testWidgets('nothing sendable: the button is off and nothing is sent',
      (t) async {
    final api = _FakeApi();
    await _open(t, api, [_item('MF-INV-3', 'Zainab Qureshi', 'nope')]);
    expect(find.text('Nothing to send.'), findsOneWidget);
    expect(
        t
            .widget<FilledButton>(
                find.byKey(const ValueKey('bulk-email-submit')))
            .onPressed,
        isNull);
    await t.tap(find.text('Go back'));
    await _settle(t);
    expect(_result, 0);
    expect(api.sent, isEmpty);
  });

  testWidgets('a mailbox that is not set up cannot be used', (t) async {
    final api = _FakeApi()..status = (company: false, gmail: false);
    await _open(t, api, _three);
    expect(find.text('Company mailbox · not set up'), findsOneWidget);
    expect(
        t
            .widget<FilledButton>(
                find.byKey(const ValueKey('bulk-email-submit')))
            .onPressed,
        isNull);
  });
}
