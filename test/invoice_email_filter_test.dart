// The Email filter of the invoice list: "Never emailed" is what the
// team has to chase; a cancelled document is never in it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';
import 'package:mavensfly/features/admin/widgets/bulk_send_email_dialog.dart';

class _FakeApi implements DocumentEmailApi {
  _FakeApi(this.sent);
  final Map<DocEmailKind, Set<String>>? sent;

  @override
  Future<Set<String>?> sentNumbers(DocEmailKind kind) async =>
      sent == null ? null : (sent![kind] ?? const {});

  @override
  Future<List<DocEmailRecord>?> history(DocEmailKind k, String n) async =>
      const [];

  @override
  Future<MailboxStatus?> mailboxes() async => (company: true, gmail: true);

  @override
  Future<void> send(DocumentEmailRequest request) async {}
}

const _me = StaffMember(
  email: 'sales.invoicer@example.test',
  name: 'Sana Khalid',
  department: Department.sales,
  enabled: true,
  perms: {'invoices.view': true, 'invoices.create': true},
  permsConfigured: true,
);

InvoiceDoc _doc(String id, String number, String name,
        {String kind = 'invoice', String status = 'unpaid'}) =>
    InvoiceDoc(
      id: id,
      number: number,
      kind: kind,
      customerName: name,
      phone: '+92 300 0000000',
      dept: 'sales',
      status: status,
      items: const [InvoiceItem(title: 'Hotel', unitPkr: 1000)],
      createdAt: DateTime.utc(2026, 12, 8),
    );

final _docs = [
  _doc('a', 'MF-INV-20261209-0001', 'Tariq Mahmood'),
  _doc('b', 'MF-INV-20261209-0002', 'Bilal Hussain'),
  _doc('c', 'MF-INV-20261209-0003', 'Faisal Javed', status: 'cancelled'),
  _doc('d', 'MF-RCP-20261209-0001', 'Hira Baig',
      kind: 'receipt', status: 'paid'),
  // Same number as an emailed invoice, but a receipt: its own history.
  _doc('e', 'MF-INV-20261209-0001', 'Omar Sheikh',
      kind: 'receipt', status: 'paid'),
];

Future<void> _pump(WidgetTester t, _FakeApi api) async {
  t.view.physicalSize = const Size(1920, 1200);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_me)),
      invoicesProvider.overrideWith((ref) => Stream.value(_docs)),
      documentEmailApiProvider.overrideWithValue(api),
    ],
    child: MaterialApp(
      // Desktop tap targets, as on the office computers: the row's
      // action slot is sized for them.
      theme: consoleTheme(cc, AppTheme.console)
          .copyWith(materialTapTargetSize: MaterialTapTargetSize.shrinkWrap),
      home: const Scaffold(body: AdminInvoicesSection()),
    ),
  ));
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> _choose(WidgetTester t, String label,
    {String filter = 'invoice-email-filter'}) async {
  await t.tap(find.byKey(ValueKey(filter)));
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.tap(find.text(label).last);
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
}

void _shows(List<String> names) {
  for (final n in [
    'Tariq Mahmood', 'Bilal Hussain', 'Faisal Javed', 'Hira Baig',
    'Omar Sheikh' //
  ]) {
    expect(find.text(n), names.contains(n) ? findsWidgets : findsNothing,
        reason: n);
  }
}

void main() {
  testWidgets('Never emailed lists what was not sent, without cancelled '
      'documents; Emailed lists the rest', (t) async {
    await _pump(
        t,
        _FakeApi({
          DocEmailKind.invoice: {'MF-INV-20261209-0001'},
        }));
    expect(t.takeException(), isNull);
    expect(find.byType(FilterDropdown<String>), findsNWidgets(4));
    // One row per invoice: a receipt is inside its invoice.
    _shows(['Tariq Mahmood', 'Bilal Hussain', 'Faisal Javed']);
    await _choose(t, 'Email: Never emailed');
    _shows(['Bilal Hussain']);
    await _choose(t, 'Email: Emailed');
    _shows(['Tariq Mahmood']);
    await _choose(t, 'Email: Any');
    _shows(['Tariq Mahmood', 'Bilal Hussain', 'Faisal Javed']);
    // The receipts on their own, with their own email history.
    await _choose(t, 'Type: Receipts', filter: 'invoice-type-filter');
    _shows(['Hira Baig', 'Omar Sheikh']);
    await _choose(t, 'Email: Never emailed');
    _shows(['Hira Baig', 'Omar Sheikh']);
    expect(find.byKey(const ValueKey('invoice-email-filter-unknown')),
        findsNothing);
  });

  testWidgets('ticked rows offer Send by email, and it opens the bulk '
      'dialog with those documents', (t) async {
    await _pump(t, _FakeApi(const {}));
    expect(find.text('Send by email'), findsNothing);
    final boxes = find.byType(Checkbox);
    // Header box + one per invoice.
    expect(boxes, findsNWidgets(3 + 1));
    await t.tap(boxes.at(1));
    await t.tap(boxes.at(2));
    await t.pump();
    expect(find.text('2 selected'), findsOneWidget);
    expect(find.text('Send reminder'), findsOneWidget);
    await t.tap(find.text('Send by email'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(BulkSendEmailDialog), findsOneWidget);
    // The sample documents carry no email address: all left out.
    expect(find.text('LEFT OUT (2)'), findsOneWidget);
    expect(find.text('Nothing to send.'), findsOneWidget);
  });

  testWidgets('when the history cannot be read the list says so and hides '
      'nothing', (t) async {
    await _pump(t, _FakeApi(null));
    await _choose(t, 'Email: Never emailed');
    expect(
        find.text('Could not read the email history. Showing every '
            'document.'),
        findsOneWidget);
    _shows(['Tariq Mahmood', 'Bilal Hussain', 'Faisal Javed']);
  });

  testWidgets('an invoice row counts its receipts, shows them in the quick '
      'view and offers Edit', (t) async {
    await _pump(t, _FakeApi(const {}));
    expect(
        find.descendant(
            of: find.byKey(
                const ValueKey('invoice-receipts-MF-INV-20261209-0001')),
            matching: find.textContaining(
                RegExp('2 receipts', caseSensitive: false))),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(
                const ValueKey('invoice-receipts-MF-INV-20261209-0002')),
            matching:
                find.textContaining(RegExp('no receipt', caseSensitive: false))),
        findsOneWidget);
    expect(find.byKey(const ValueKey('invoice-edit-MF-INV-20261209-0001')),
        findsOneWidget);
    await t.tap(find.text('Tariq Mahmood').first);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('2 receipts'), findsWidgets);
    expect(
        find.byKey(
            const ValueKey('invoice-peek-receipt-MF-RCP-20261209-0001')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('invoice-peek-edit')), findsOneWidget);
  });

  testWidgets('Edit, Delete and Open all fit inside the row', (t) async {
    await _pump(t, _FakeApi(const {}));
    final table = t.getRect(find.byType(AppTable<InvoiceDoc>));
    final edit = t.getRect(
        find.byKey(const ValueKey('invoice-edit-MF-INV-20261209-0001')));
    final open = t.getRect(find.byTooltip('Open').first);
    expect(open.right, lessThanOrEqualTo(table.right));
    expect(edit.right, lessThanOrEqualTo(open.left + 0.5));
    // The three icons keep their full size (none squeezed or pushed
    // out of the slot) and sit side by side.
    expect(edit.width, greaterThanOrEqualTo(28));
    expect(open.width, greaterThanOrEqualTo(24));
    final slot = t.getRect(find
        .ancestor(of: find.byTooltip('Open').first, matching: find.byType(SizedBox))
        .first);
    expect(edit.left, greaterThanOrEqualTo(slot.left - 0.5));
    expect(t.takeException(), isNull);
  });
}
