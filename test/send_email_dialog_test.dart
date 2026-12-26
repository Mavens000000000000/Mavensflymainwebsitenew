// The "Send by email" dialog of a document: its words, its checks, and
// what it hands to the server.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/features/admin/widgets/send_email_dialog.dart';

class _FakeApi implements DocumentEmailApi {
  _FakeApi({this.status = (company: true, gmail: true)});
  MailboxStatus? status;
  final sent = <DocumentEmailRequest>[];
  Completer<void>? gate;
  String? refuse;

  List<DocEmailRecord>? past = const [];
  int historyAsked = 0;

  @override
  Future<List<DocEmailRecord>?> history(
      DocEmailKind kind, String number) async {
    historyAsked++;
    return past;
  }

  @override
  Future<Set<String>?> sentNumbers(DocEmailKind kind) async => const {};

  @override
  Future<MailboxStatus?> mailboxes() async => status;

  @override
  Future<void> send(DocumentEmailRequest request) async {
    if (gate != null) await gate!.future;
    if (refuse != null) throw DocumentEmailFailure(refuse!);
    sent.add(request);
  }
}

final _pdf = Uint8List.fromList('%PDF-1.4 sample'.codeUnits);

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pump();
}

Future<void> _open(
  WidgetTester t,
  _FakeApi api, {
  double width = 1144,
  bool dark = false,
  String to = 'tariq@example.test',
  DocEmailKind kind = DocEmailKind.invoice,
  Future<Uint8List> Function()? buildPdf,
}) async {
  t.view.physicalSize = Size(width, 1600);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  if (dark) {
    setConsoleBrightness(true);
    addTearDown(() => setConsoleBrightness(false));
  }
  await t.pumpWidget(ProviderScope(
    overrides: [documentEmailApiProvider.overrideWithValue(api)],
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => showSendDocumentEmail(
                context,
                kind: kind,
                number: 'MF-INV-20261209-0001',
                to: to,
                customerName: 'Tariq Mahmood',
                amountText: 'PKR 185,000',
                dueText: 'PKR 85,000',
                buildPdf: buildPdf ?? () async => _pdf,
              ),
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

String _field(WidgetTester t, String key) =>
    t.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;

void main() {
  test('the words a send starts with', () {
    expect(defaultDocEmailSubject(DocEmailKind.invoice, 'MF-INV-1'),
        'Invoice MF-INV-1 from MavensFly Travel & Tours');
    expect(
        defaultDocEmailMessage(DocEmailKind.invoice,
            customerName: 'Tariq Mahmood',
            amountText: 'PKR 185,000',
            dueText: 'PKR 85,000'),
        'Dear Tariq Mahmood,\n\nPlease find your invoice attached.\n'
        'Invoice total: PKR 185,000.\nBalance due: PKR 85,000.\n\n'
        'If you have any question, reply to this email and our team will '
        'help you.');
    expect(defaultDocEmailMessage(DocEmailKind.receipt, amountText: 'PKR 1'),
        contains('Dear Customer,\n\nThank you for your payment. Your receipt '
            'is attached.\nAmount received: PKR 1.'));
    expect(
        defaultDocEmailMessage(DocEmailKind.agentStatement,
            periodText: '1 Dec 2026 to 9 Dec 2026'),
        contains('Period: 1 Dec 2026 to 9 Dec 2026.'));
    // A quotation says its Summary, a figure a line, in a paragraph of
    // its own. Word for word what functions/document-email.js writes.
    expect(
        defaultDocEmailMessage(DocEmailKind.quotation,
            customerName: 'Tariq Mahmood',
            amountText: 'Total amount: PKR 1,250,000\n'
                'Exchange rate: 1 SAR = PKR 76'),
        'Dear Tariq Mahmood,\n\nPlease find your quotation attached.\n\n'
        'Total amount: PKR 1,250,000\nExchange rate: 1 SAR = PKR 76\n\n'
        'If you have any question, reply to this email and our team will '
        'help you.');
    for (final k in DocEmailKind.values) {
      expect(defaultDocEmailMessage(k) + defaultDocEmailSubject(k, 'N'),
          isNot(contains('→')));
    }
  });

  test('a payment reminder is courteous and states the balance', () {
    expect(defaultDocEmailSubject(DocEmailKind.paymentReminder, 'MF-INV-1'),
        'Payment reminder MF-INV-1 from MavensFly Travel & Tours');
    // Word for word what functions/document-email.js writes.
    expect(
        defaultDocEmailMessage(DocEmailKind.paymentReminder,
            customerName: 'Tariq Mahmood',
            amountText: 'PKR 185,000',
            dueText: 'PKR 85,000'),
        'Dear Tariq Mahmood,\n\nThis is a friendly reminder that the '
        'attached invoice is awaiting payment.\n'
        'Invoice total: PKR 185,000.\nBalance due: PKR 85,000.\n\n'
        'If you have already paid, please disregard this reminder, with '
        'our thanks.\n\n'
        'If you have any question, reply to this email and our team will '
        'help you.');
  });

  testWidgets('the reminder dialog is titled, filled in, and sends as a '
      'payment reminder', (t) async {
    final api = _FakeApi();
    await _open(t, api, kind: DocEmailKind.paymentReminder);
    expect(find.text('Send payment reminder'), findsOneWidget);
    expect(find.text('Payment reminder · MF-INV-20261209-0001'),
        findsOneWidget);
    expect(_field(t, 'send-email-message'), contains('Balance due: PKR 85,000.'));
    expect(_field(t, 'send-email-message'),
        contains('If you have already paid, please disregard'));
    expect(find.text('REMINDERS SENT'), findsOneWidget);
    await t.tap(find.text('Send email'));
    await _settle(t);
    expect(api.sent.single.kind, DocEmailKind.paymentReminder);
    expect(api.sent.single.toJson()['kind'], 'paymentReminder');
    expect(
        find.text('Payment reminder MF-INV-20261209-0001 sent to '
            'tariq@example.test from Company mailbox'),
        findsOneWidget);
  });

  test('addresses', () {
    expect(isDocEmailAddress(' tariq@example.test '), isTrue);
    for (final bad in ['', 'tariq', 'tariq@', 'a@b', 'a b@example.test',
        'a@example.test,b@example.test', '<a@example.test>']) {
      expect(isDocEmailAddress(bad), isFalse, reason: bad);
    }
    expect(splitDocEmailCc(' a@example.test, b@example.test;c@example.test '),
        ['a@example.test', 'b@example.test', 'c@example.test']);
  });

  for (final dark in [false, true]) {
    for (final w in [390.0, 820.0, 1144.0]) {
      testWidgets(
          'the dialog at W ${w.toInt()}${dark ? ' at night' : ''}: filled '
          'in, nothing overflows', (t) async {
        await _open(t, _FakeApi(), width: w, dark: dark);
        expect(t.takeException(), isNull);
        expect(find.text('Send by email'), findsOneWidget);
        expect(find.text('Invoice · MF-INV-20261209-0001'), findsOneWidget);
        expect(_field(t, 'send-email-to'), 'tariq@example.test');
        expect(_field(t, 'send-email-subject'),
            'Invoice MF-INV-20261209-0001 from MavensFly Travel & Tours');
        expect(_field(t, 'send-email-message'),
            startsWith('Dear Tariq Mahmood,'));
        expect(find.text('Company mailbox'), findsOneWidget);
        expect(find.text('MavensFly Gmail'), findsOneWidget);
        expect(
            find.text('Attached: MF-INV-20261209-0001-Tariq-Mahmood.pdf'),
            findsOneWidget);
        expect(find.text('Send email'), findsOneWidget);
        expect(find.text('Go back'), findsOneWidget);
      });
    }
  }

  testWidgets('a send hands the server the address, the mailbox, the words '
      'and the PDF, then closes and says so', (t) async {
    final api = _FakeApi();
    await _open(t, api);
    await t.enterText(find.byKey(const ValueKey('send-email-cc')),
        'accounts@example.test, owner.copy@example.test');
    await t.tap(find.text('MavensFly Gmail'));
    await t.pump();
    await t.tap(find.text('Send email'));
    await _settle(t);
    expect(api.sent, hasLength(1));
    final r = api.sent.single;
    expect(r.kind, DocEmailKind.invoice);
    expect(r.number, 'MF-INV-20261209-0001');
    expect(r.to, 'tariq@example.test');
    expect(r.cc, ['accounts@example.test', 'owner.copy@example.test']);
    expect(r.mailbox, DocMailbox.gmail);
    expect(r.filename, 'MF-INV-20261209-0001-Tariq-Mahmood.pdf');
    expect(r.pdf, _pdf);
    final json = r.toJson();
    expect(json['kind'], 'invoice');
    expect(json['mailbox'], 'gmail');
    expect((json['attachment'] as Map)['base64'], isNotEmpty);
    expect(find.byType(SendDocumentEmailDialog), findsNothing);
    expect(
        find.text('Invoice MF-INV-20261209-0001 sent to tariq@example.test '
            'from MavensFly Gmail'),
        findsOneWidget);
  });

  testWidgets('nothing is sent with a broken address, too many copies, or '
      'an empty subject or message', (t) async {
    final api = _FakeApi();
    await _open(t, api, to: '');
    Future<void> press() async {
      await t.tap(find.text('Send email'));
      await _settle(t);
    }

    await press();
    expect(find.text('Write one valid email address in To.'), findsOneWidget);
    await t.enterText(
        find.byKey(const ValueKey('send-email-to')), 'tariq@example.test');
    await t.enterText(find.byKey(const ValueKey('send-email-cc')), 'nope');
    await press();
    expect(find.text('A copy (Cc) address is not valid.'), findsOneWidget);
    await t.enterText(
        find.byKey(const ValueKey('send-email-cc')),
        [for (var i = 0; i < 6; i++) 'c$i@example.test'].join(', '));
    await press();
    expect(find.text('No more than 5 copies (Cc).'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('send-email-cc')), '');
    await t.enterText(find.byKey(const ValueKey('send-email-subject')), ' ');
    await press();
    expect(find.text('Write a subject.'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('send-email-subject')), 'S');
    await t.enterText(find.byKey(const ValueKey('send-email-message')), '');
    await press();
    expect(find.text('Write a message.'), findsOneWidget);
    expect(api.sent, isEmpty);
    expect(find.byType(SendDocumentEmailDialog), findsOneWidget);
  });

  testWidgets('while it is sent the button reads Sending… and waits; a '
      'refusal stays in the dialog in plain words', (t) async {
    final api = _FakeApi()
      ..gate = Completer<void>()
      ..refuse = 'The mailbox refused the email. Nothing was sent.';
    await _open(t, api);
    await t.tap(find.text('Send email'));
    await t.pump();
    expect(find.text('Sending…'), findsOneWidget);
    final button = t.widget<FilledButton>(
        find.byKey(const ValueKey('send-email-submit')));
    expect(button.onPressed, isNull);
    api.gate!.complete();
    await _settle(t);
    expect(find.text('The mailbox refused the email. Nothing was sent.'),
        findsOneWidget);
    expect(find.text('Send email'), findsOneWidget);
    expect(find.byType(SendDocumentEmailDialog), findsOneWidget);
    expect(api.sent, isEmpty);
  });

  testWidgets('a mailbox that is not set up says so and cannot be chosen; '
      'the dialog starts on the one that can send', (t) async {
    final api = _FakeApi(status: (company: false, gmail: true));
    await _open(t, api);
    expect(find.text('Company mailbox · not set up'), findsOneWidget);
    final company = t.widget<ChoiceChip>(
        find.byKey(const ValueKey('send-email-mailbox-company')));
    expect(company.onSelected, isNull);
    final gmail = t.widget<ChoiceChip>(
        find.byKey(const ValueKey('send-email-mailbox-gmail')));
    expect(gmail.selected, isTrue);
    await t.tap(find.text('Send email'));
    await _settle(t);
    expect(api.sent.single.mailbox, DocMailbox.gmail);
  });

  test('a history line reads on the Pakistan clock', () {
    final r = DocEmailRecord.fromMap(const {
      'to': 'tariq@example.test',
      'cc': ['accounts@example.test'],
      'by': 'sales.invoicer@example.test',
      'byName': 'Sana Khalid',
      'mailbox': 'gmail',
      'at': '2026-12-09T09:05:00.000Z',
    });
    expect(
        r.line,
        '9 Dec 2026, 2:05 PM · Sana Khalid › tariq@example.test '
        '(Cc accounts@example.test) · MavensFly Gmail');
    // 20:30 UTC is already the next day in Lahore.
    expect(docEmailStamp(DateTime.utc(2026, 12, 9, 20, 30)),
        '10 Dec 2026, 1:30 AM');
    expect(
        DocEmailRecord.fromMap(const {'to': 'a@example.test', 'by': 'b@x.test'})
            .sender,
        'b@x.test');
  });

  testWidgets('a document never emailed says so and offers Send email',
      (t) async {
    await _open(t, _FakeApi());
    expect(find.text('EMAIL HISTORY'), findsOneWidget);
    expect(find.text('Not emailed yet.'), findsOneWidget);
    expect(find.text('Send email'), findsOneWidget);
    expect(find.byKey(const ValueKey('send-email-already')), findsNothing);
  });

  testWidgets('a document already sent to this address warns and offers '
      'Send again; another address is a plain send', (t) async {
    final api = _FakeApi()
      ..past = [
        DocEmailRecord(
            to: 'Tariq@Example.test',
            byName: 'Sana Khalid',
            at: DateTime.utc(2026, 12, 9, 9, 5)),
        DocEmailRecord(
            to: 'old@example.test',
            by: 'ops@example.test',
            mailbox: DocMailbox.gmail,
            at: DateTime.utc(2026, 12, 1, 4)),
      ];
    await _open(t, api);
    expect(
        find.text('9 Dec 2026, 2:05 PM · Sana Khalid › Tariq@Example.test · '
            'Company mailbox'),
        findsOneWidget);
    expect(
        find.text('1 Dec 2026, 9:00 AM · ops@example.test › old@example.test '
            '· MavensFly Gmail'),
        findsOneWidget);
    expect(
        find.text('Already sent to this address on 9 Dec 2026, 2:05 PM by '
            'Sana Khalid.'),
        findsOneWidget);
    expect(find.text('Send again'), findsOneWidget);
    expect(find.text('Send email'), findsNothing);
    await t.enterText(
        find.byKey(const ValueKey('send-email-to')), 'new@example.test');
    await t.pump();
    expect(find.byKey(const ValueKey('send-email-already')), findsNothing);
    expect(find.text('Send email'), findsOneWidget);
    // Sending again is allowed, and the history is asked afresh after.
    await t.enterText(
        find.byKey(const ValueKey('send-email-to')), 'tariq@example.test');
    await t.pump();
    final asked = api.historyAsked;
    await t.tap(find.text('Send again'));
    await _settle(t);
    expect(api.sent, hasLength(1));
    expect(find.byType(SendDocumentEmailDialog), findsNothing);
    await t.tap(find.text('open'));
    await _settle(t);
    expect(api.historyAsked, greaterThan(asked));
  });

  testWidgets('more than five sends show five and count the rest', (t) async {
    final api = _FakeApi()
      ..past = [
        for (var i = 0; i < 8; i++)
          DocEmailRecord(
              to: 'c$i@example.test',
              byName: 'Sana Khalid',
              at: DateTime.utc(2026, 12, 9 - i, 9)),
      ];
    await _open(t, api, width: 390);
    expect(t.takeException(), isNull);
    expect(find.textContaining('› c4@example.test'), findsOneWidget);
    expect(find.textContaining('› c5@example.test'), findsNothing);
    expect(find.text('and 3 earlier'), findsOneWidget);
  });

  testWidgets('when the history cannot be read the dialog still sends',
      (t) async {
    final api = _FakeApi()..past = null;
    await _open(t, api);
    expect(find.text('EMAIL HISTORY'), findsNothing);
    await t.tap(find.text('Send email'));
    await _settle(t);
    expect(api.sent, hasLength(1));
  });

  testWidgets('a PDF that cannot be prepared sends nothing', (t) async {
    final api = _FakeApi();
    await _open(t, api, buildPdf: () async => throw StateError('font'));
    await t.tap(find.text('Send email'));
    await _settle(t);
    expect(find.text('Could not prepare the PDF. Nothing was sent.'),
        findsOneWidget);
    expect(api.sent, isEmpty);
  });
}
