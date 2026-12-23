// The owner, 19 Dec, on the Vouchers screen: "There is no option to edit
// it. There is no option to share this. There is no option to download
// this. There is no option to open, no option to view."
//
// These tests open the Voucher window from a row and a card, check every
// fact it shows, run Open, Download and Share through the iPhone hand-over
// seam, edit a pending voucher in place, correct a posted one, and check
// where entries other screens own are changed. Made-up agents, vendors,
// staff and amounts only.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/core/utils/export/file_ready_sheet.dart';
import 'package:mavensfly/core/utils/export/share_outcome.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/import_dedupe.dart' show autoVoucherDocId;
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/vendor_payment_dialog.dart';
import 'package:mavensfly/features/admin/voucher_window.dart';

final chart = [
  for (final e in kDefaultAccounts.entries)
    FinAccount.fromMap(e.key, e.value.toMap()),
];

const hijaz =
    Party(id: 'V1', name: 'Hijaz Test Hotels', type: 'vendor', code: 'VN-0101');
const zamzam = Party(
    id: 'AG1', name: 'Zamzam Test Travels', type: 'agent', code: 'AG-0201');
const bilal = Party(id: 'CU1', name: 'Bilal Test', type: 'customer');

const nida = StaffMember(
    email: 'nida.accounts@example.test',
    name: 'Nida Akram',
    department: Department.accounts);

/// Not approved yet, made by hand in the register.
final pending = FinTxn(
  id: 'p1',
  voucher: VoucherType.payment,
  date: DateTime(2026, 12, 18, 10),
  debitAccountId: 'ap_vendors',
  creditAccountId: 'bank',
  amountPkr: 25000,
  partyId: 'V1',
  dept: 'hotels',
  description: 'Hotel deposit · via Bank Transfer · Ref: TT-778',
  refNo: 'MF-VCH-261218-11111',
  createdBy: 'nida.accounts@example.test',
  createdAt: DateTime(2026, 12, 18, 10, 5),
  approved: false,
);

/// Posted, made by hand in the register.
final posted = FinTxn(
  id: 'r1',
  voucher: VoucherType.receipt,
  date: DateTime(2026, 12, 17, 11),
  debitAccountId: 'cash',
  creditAccountId: 'ar_agents',
  amountPkr: 64000,
  partyId: 'AG1',
  description: 'Advance for March group · via Cash',
  refNo: 'MF-VCH-261217-22222',
  createdBy: 'nida.accounts@example.test',
  attachmentName: 'receipt-scan.jpg',
);

/// Posted, in Saudi riyals, entered from an owner login.
final foreign = FinTxn(
  id: 'f1',
  voucher: VoucherType.bill,
  date: DateTime(2026, 12, 16, 9),
  debitAccountId: 'cos_hotels',
  creditAccountId: 'ap_vendors',
  amountPkr: 74500,
  partyId: 'V1',
  dept: 'hotels',
  description: 'Makkah hotel, 4 nights · Ref: HB-2231',
  refNo: 'MF-VCH-261216-33333',
  currency: 'SAR',
  fxRate: 74.5,
  amountFx: 1000,
  createdBy: kSuperAdminEmails.first,
);

final voided = FinTxn(
  id: 'x1',
  voucher: VoucherType.expense,
  date: DateTime(2026, 12, 15),
  debitAccountId: 'rent',
  creditAccountId: 'cash',
  amountPkr: 9000,
  description: 'Office rent, posted twice · via Cash',
  refNo: 'MF-VCH-261215-44444',
  voided: true,
);

/// A sale an invoice posted.
final sale = FinTxn(
  id: 's1',
  voucher: VoucherType.sale,
  date: DateTime(2026, 12, 10),
  debitAccountId: 'ar_agents',
  creditAccountId: 'sales_umrah',
  amountPkr: 180000,
  partyId: 'AG1',
  dept: 'umrah',
  invoiceId: 'inv1',
  description: 'AUTO · Umrah package, 4 pax',
  refNo: 'MF-INV-20261210-0001',
);

const invoice = InvoiceDoc(
  id: 'inv1',
  number: 'MF-INV-20261210-0001',
  customerName: 'Zamzam Test Travels',
  phone: '0300 0000000',
  dept: 'umrah',
  items: [],
);

class _Repo extends AdminRepo {
  _Repo() : super(null);
  final saved = <(String, String?, Map<String, dynamic>)>[];
  @override
  Future<void> saveDoc(String collection, String? id, Map<String, dynamic> data,
      {String? logAs}) async {
    saved.add((collection, id, data));
  }

  @override
  Future<void> logChange(
      {required String action,
      required String summary,
      String requestRef = '',
      String field = '',
      Object? from,
      Object? to}) async {}
}

class _Writer implements VoucherEditWriter {
  final updates =
      <({String id, Map<String, Object?> changes, String log, bool pending})>[];
  final corrections = <({
    String id,
    String copyId,
    Map<String, Object?> copy,
    String log
  })>[];
  final attachments = <String>[];

  @override
  Future<void> update(FinTxn txn, Map<String, Object?> changes,
      {required String logAs, required bool mustBePending}) async {
    updates.add(
        (id: txn.id, changes: changes, log: logAs, pending: mustBePending));
  }

  @override
  Future<void> saveAttachment(String voucherId, String data, String name) async {
    attachments.add('$voucherId|$name');
  }

  @override
  Future<void> correct(FinTxn original,
      {required String copyId,
      required Map<String, Object?> copy,
      required String logAs}) async {
    corrections
        .add((id: original.id, copyId: copyId, copy: copy, log: logAs));
  }
}

class _Voider implements VoucherVoidWriter {
  final voided = <String>[];
  @override
  Future<void> voidTogether(List<FinTxn> vouchers,
      {required String logAs}) async {
    voided.addAll([for (final v in vouchers) v.id]);
  }
}

class _Phone extends FileHandOver {
  final shares = <String>[];
  @override
  bool get needsFreshTap => true;
  @override
  bool get isHomeScreenApp => false;
  @override
  Future<ShareOutcome> share(
      Uint8List bytes, String name, String mime, String? text) async {
    shares.add('$name|$mime|${text ?? ''}');
    return ShareOutcome.shared;
  }

  @override
  Future<bool> open(Uint8List bytes, String name, String mime) async => true;
  @override
  void save(Uint8List bytes, String name, String mime) {}
}

const _all = FinanceUser(email: 'nida.accounts@example.test', admin: true);

late _Repo _repo;
late _Writer _writer;
late _Voider _voider;

Future<void> _pump(WidgetTester t,
    {Size size = const Size(1400, 1100),
    FinanceUser perms = _all,
    List<FinTxn>? txns}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(nida)),
      staffListProvider.overrideWith((ref) => Stream.value(const [nida])),
      finPermsProvider.overrideWithValue(perms),
      finAccountsProvider.overrideWith((ref) => Stream.value(chart)),
      finTxnsProvider.overrideWith((ref) =>
          Stream.value(txns ?? [pending, posted, foreign, voided, sale])),
      partiesProvider
          .overrideWith((ref) => Stream.value(const [hijaz, zamzam, bilal])),
      invoicesProvider.overrideWith((ref) => Stream.value(const [invoice])),
      fxCurrenciesProvider.overrideWith((ref) async => const <FxCurrency>[]),
      adminRepoProvider.overrideWithValue(_repo),
      voucherEditWriterProvider.overrideWithValue(_writer),
      voucherVoidWriterProvider.overrideWithValue(_voider),
    ],
    child: MaterialApp(
      navigatorKey: rootNavigatorKey,
      scaffoldMessengerKey: rootMessengerKey,
      theme: consoleTheme(cc, AppTheme.console),
      home: const Scaffold(body: VouchersScreen()),
    ),
  ));
  await t.pumpAndSettle();
}

Finder _inWindow(Finder f) =>
    find.descendant(of: find.byKey(const ValueKey('voucher-window')), matching: f);

String _field(WidgetTester t, Finder f) =>
    t.widget<TextField>(f).controller!.text;

Future<void> _open(WidgetTester t, FinTxn txn) async {
  await t.tap(find.byKey(ValueKey('voucher-view-${txn.id}')));
  await t.pumpAndSettle();
  expect(find.byKey(const ValueKey('voucher-window')), findsOneWidget);
}

Future<void> _windowAction(WidgetTester t, String id) async {
  final f = find.byKey(ValueKey('voucher-window-$id'));
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  late Future<Uint8List> Function(VoucherFacts) builder;
  final built = <VoucherFacts>[];

  setUp(() {
    _repo = _Repo();
    _writer = _Writer();
    _voider = _Voider();
    built.clear();
    builder = voucherPdfBuilder;
    voucherPdfBuilder = (f) async {
      built.add(f);
      return Uint8List.fromList(List.filled(2048, 7));
    };
  });
  tearDown(() {
    voucherPdfBuilder = builder;
    fileHandOver = const FileHandOver();
  });

  group('View', () {
    testWidgets('a tap on the row opens the window with every fact',
        (t) async {
      await _pump(t);
      expect(find.byKey(const ValueKey('voucher-window')), findsNothing);
      await t.tap(find.byKey(const ValueKey('voucher-row-f1')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('voucher-window')), findsOneWidget);
      for (final fact in [
        'MF-VCH-261216-33333',
        'Vendor Bill',
        'Posted',
        '16 Dec 2026',
        'Hijaz Test Hotels · VN-0101',
        'Payable - Vendors',
        'Cost of Sales — Hotels',
        'Rs 74,500',
        'SAR 1,000',
        '1 SAR = PKR 74.5',
        'Hotel',
        'Makkah hotel, 4 nights · Ref: HB-2231',
      ]) {
        expect(_inWindow(find.text(fact)), findsWidgets, reason: fact);
      }
      // An owner login is never printed: the window says CEO office.
      expect(_inWindow(find.text('CEO office')), findsOneWidget);
      expect(find.textContaining(kSuperAdminEmails.first), findsNothing);
    });

    testWidgets('the View button opens the window; it names the invoice, '
        'who entered it and the attachment', (t) async {
      await _pump(t);
      await _open(t, sale);
      expect(_inWindow(find.text('MF-INV-20261210-0001')), findsWidgets);
      expect(_inWindow(find.text('Invoice')), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('voucher-window-close')));
      await t.pumpAndSettle();
      await _open(t, posted);
      expect(_inWindow(find.text('Nida Akram')), findsOneWidget);
      expect(_inWindow(find.text('Receivable - Travel Agents')), findsWidgets);
      expect(_inWindow(find.text('Zamzam Test Travels · AG-0201')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('voucher-window-attachment')),
          findsOneWidget);
      expect(_inWindow(find.text('receipt-scan.jpg')), findsOneWidget);
      // The pending one says so.
      await t.tap(find.byKey(const ValueKey('voucher-window-close')));
      await t.pumpAndSettle();
      await _open(t, pending);
      expect(_inWindow(find.text('Pending approval')), findsWidgets);
    });

    testWidgets('a phone: the card opens the window over the whole screen',
        (t) async {
      await _pump(t, size: const Size(390, 844));
      await t.tap(find.descendant(
          of: find.byKey(const ValueKey('voucher-card-r1')),
          matching: find.textContaining('Advance for March group')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('voucher-window')), findsOneWidget);
      final window = t.getRect(find.descendant(
          of: find.byKey(const ValueKey('voucher-window')),
          matching: find.byType(SafeArea)));
      expect(window.width, 390);
      expect(window.height, 844);
      // The card's three buttons are large enough for a thumb.
      await t.tap(find.byKey(const ValueKey('voucher-window-close')));
      await t.pumpAndSettle();
      for (final k in ['voucher-view-r1', 'voucher-share-r1', 'voucher-more-r1']) {
        expect(t.getSize(find.byKey(ValueKey(k))).height,
            greaterThanOrEqualTo(40),
            reason: k);
      }
    });
  });

  group('Open, Download, Share', () {
    testWidgets('call the PDF helpers, through the ready sheet on a phone',
        (t) async {
      final phone = _Phone();
      fileHandOver = phone;
      await _pump(t);
      await _open(t, posted);
      await _windowAction(t, 'share');
      expect(phone.shares, [
        'MF-VCH-261217-22222.pdf|application/pdf|Voucher MF-VCH-261217-22222 '
            '· Customer Receipt · Zamzam Test Travels · Rs 64,000'
      ]);
      expect(built.single.partyName, 'Zamzam Test Travels');
      expect(built.single.details.last, startsWith('Entered by Nida Akram'));
      await _windowAction(t, 'download');
      expect(find.byKey(const ValueKey('file-ready-sheet')), findsOneWidget);
      expect(find.text('MF-VCH-261217-22222.pdf'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('file-ready-close')));
      await t.pumpAndSettle();
      await _windowAction(t, 'open');
      expect(find.byKey(const ValueKey('file-ready-sheet')), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('file-ready-close')));
      await t.pumpAndSettle();
      expect(built, hasLength(3));
    });

    testWidgets('the PDF never prints an owner address', (t) async {
      fileHandOver = _Phone();
      await _pump(t);
      await _open(t, foreign);
      await _windowAction(t, 'download');
      expect(built.single.details.join('\n'), contains('Entered by CEO office'));
      expect(built.single.details.join('\n'),
          isNot(contains(kSuperAdminEmails.first)));
      await t.tap(find.byKey(const ValueKey('file-ready-close')));
      await t.pumpAndSettle();
    });

    testWidgets('the More menu carries them too', (t) async {
      final phone = _Phone();
      fileHandOver = phone;
      await _pump(t);
      await t.tap(find.byKey(const ValueKey('voucher-more-r1')));
      await t.pumpAndSettle();
      for (final a in [
        'open', 'download', 'share', 'edit', 'attachment', 'files', 'void', //
      ]) {
        expect(find.byKey(ValueKey('voucher-menu-$a')), findsOneWidget,
            reason: a);
      }
      // Posted already: nothing to approve.
      expect(find.byKey(const ValueKey('voucher-menu-approve')), findsNothing);
      await t.tap(find.byKey(const ValueKey('voucher-menu-share')));
      await t.pumpAndSettle();
      expect(phone.shares, hasLength(1));
    });

    testWidgets('are hidden without the export right; View stays',
        (t) async {
      const clerk = FinanceUser(
          email: 'clerk@example.test', perms: {'view': true, 'post': true});
      await _pump(t, perms: clerk);
      await t.tap(find.byKey(const ValueKey('voucher-more-r1')));
      await t.pumpAndSettle();
      for (final a in ['open', 'download', 'share', 'approve', 'void']) {
        expect(find.byKey(ValueKey('voucher-menu-$a')), findsNothing,
            reason: a);
      }
      expect(find.byKey(const ValueKey('voucher-menu-edit')), findsOneWidget);
      await t.tapAt(const Offset(5, 5));
      await t.pumpAndSettle();
      await _open(t, pending);
      for (final a in ['open', 'download', 'share', 'approve', 'void']) {
        expect(find.byKey(ValueKey('voucher-window-$a')), findsNothing,
            reason: a);
      }
      expect(find.byKey(const ValueKey('voucher-window-edit')), findsOneWidget);
      // A phone card: no Share either.
      await t.tap(find.byKey(const ValueKey('voucher-window-close')));
      await t.pumpAndSettle();
      await _pump(t, perms: clerk, size: const Size(390, 844));
      expect(find.byKey(const ValueKey('voucher-view-r1')), findsOneWidget);
      expect(find.byKey(const ValueKey('voucher-share-r1')), findsNothing);
    });
  });

  group('Edit', () {
    testWidgets('a pending hand voucher is changed in place: same id and '
        'number, still pending', (t) async {
      await _pump(t);
      await _open(t, pending);
      await _windowAction(t, 'edit');
      expect(find.text('Edit Vendor Payment'), findsOneWidget);
      final amount = find.widgetWithText(TextField, 'Amount (PKR) *');
      expect(_field(t, amount), '25000');
      expect(
          _field(t, find.widgetWithText(TextField, 'Description / narration')),
          'Hotel deposit');
      expect(_field(t, find.byKey(const ValueKey('voucher-reference'))),
          'TT-778');
      expect(find.text('Hijaz Test Hotels'), findsWidgets);
      await t.enterText(amount, '27500');
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('voucher-save')));
      await t.pumpAndSettle();
      expect(find.text('Save changes to MF-VCH-261218-11111?'), findsOneWidget);
      await t.tap(find.text('Save changes').last);
      await t.pumpAndSettle();
      final u = _writer.updates.single;
      expect(u.id, 'p1');
      expect(u.pending, isTrue);
      expect(u.changes['amountPkr'], 27500);
      // Nothing else moved: the same number, the same accounts (still
      // filed under the vendor sub-head), the same party, still pending.
      expect(u.changes.keys.toSet(), {'amountPkr', 'editedBy', 'editedAt'});
      expect(u.log,
          'Voucher MF-VCH-261218-11111 edited: amount Rs 25,000 › Rs 27,500');
      expect(_writer.corrections, isEmpty);
      expect(find.text('Edit Vendor Payment'), findsNothing);
    });

    testWidgets('nothing changed: nothing is saved', (t) async {
      await _pump(t);
      await _open(t, pending);
      await _windowAction(t, 'edit');
      await t.tap(find.byKey(const ValueKey('voucher-save')));
      await t.pumpAndSettle();
      expect(find.text('Nothing was changed.'), findsOneWidget);
      expect(_writer.updates, isEmpty);
    });

    testWidgets('a posted voucher: its narration is corrected in place',
        (t) async {
      await _pump(t);
      await _open(t, posted);
      await _windowAction(t, 'edit');
      expect(find.byKey(const ValueKey('voucher-edit-posted-rule')),
          findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('voucher-edit-narration')),
          'Advance for the March group · via Cash');
      await t.tap(find.byKey(const ValueKey('voucher-edit-save')));
      await t.pumpAndSettle();
      final u = _writer.updates.single;
      expect(u.id, 'r1');
      expect(u.pending, isFalse);
      expect(u.changes['description'], 'Advance for the March group · via Cash');
      expect(u.changes.keys.toSet(), {'description', 'editedBy', 'editedAt'});
      expect(u.log, startsWith('Voucher MF-VCH-261217-22222 edited: narration'));
    });

    testWidgets('a posted voucher: its amount is corrected only by voiding '
        'it and posting a linked copy', (t) async {
      await _pump(t);
      await _open(t, posted);
      await _windowAction(t, 'edit');
      await t.tap(find.byKey(const ValueKey('voucher-edit-correct')));
      await t.pumpAndSettle();
      expect(find.text('Correct Customer Receipt'), findsOneWidget);
      final amount = find.widgetWithText(TextField, 'Amount (PKR) *');
      expect(_field(t, amount), '64000');
      await t.enterText(amount, '60000');
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('voucher-save')));
      await t.pumpAndSettle();
      expect(find.text('Post the corrected copy?'), findsOneWidget);
      await t.tap(find.text('Post corrected copy').last);
      await t.pumpAndSettle();
      // Nothing changed in place.
      expect(_writer.updates, isEmpty);
      final c = _writer.corrections.single;
      expect(c.id, 'r1');
      final ref = c.copy['refNo']! as String;
      expect(ref, startsWith('MF-VCH-'));
      expect(ref, isNot('MF-VCH-261217-22222'));
      expect(c.copy['corrects'], 'MF-VCH-261217-22222');
      expect(c.copy['amountPkr'], 60000);
      expect(c.copy['partyId'], 'AG1');
      // Filed where the original was: the agents' sub-head.
      expect(c.copy['creditAccountId'], 'ar_agents');
      expect(c.copy['debitAccountId'], 'cash');
      expect(c.copyId, autoVoucherDocId(ref, VoucherType.receipt));
      expect(c.log, contains('voided and corrected by $ref'));
    });

    testWidgets('a correction that changes nothing is refused', (t) async {
      await _pump(t);
      await _open(t, posted);
      await _windowAction(t, 'edit');
      await t.tap(find.byKey(const ValueKey('voucher-edit-correct')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('voucher-save')));
      await t.pumpAndSettle();
      expect(find.textContaining('Nothing was changed.'), findsOneWidget);
      expect(_writer.corrections, isEmpty);
      expect(_writer.updates, isEmpty);
    });

    testWidgets('without the right to void, amounts cannot be corrected',
        (t) async {
      await _pump(t,
          perms: const FinanceUser(
              email: 'clerk@example.test',
              perms: {'view': true, 'post': true}));
      await _open(t, posted);
      await _windowAction(t, 'edit');
      expect(find.byKey(const ValueKey('voucher-edit-correct')), findsNothing);
      expect(find.textContaining('needs the rights to void'), findsOneWidget);
    });

    testWidgets('an entry an invoice posted says where it is changed',
        (t) async {
      await _pump(t);
      await _open(t, sale);
      await _windowAction(t, 'edit');
      expect(find.byKey(const ValueKey('voucher-elsewhere')), findsOneWidget);
      final words = t
          .widget<Text>(find.byKey(const ValueKey('voucher-elsewhere-words')))
          .data!;
      expect(words, contains('invoice MF-INV-20261210-0001'));
      expect(words, contains('Invoices & Receipts'));
      expect(find.text('Open invoice MF-INV-20261210-0001'), findsOneWidget);
      expect(_writer.updates, isEmpty);
    });

    testWidgets('a void voucher has no Edit', (t) async {
      await _pump(t);
      await _open(t, voided);
      expect(_inWindow(find.text('Void')), findsWidgets);
      for (final a in ['edit', 'approve', 'void']) {
        expect(find.byKey(ValueKey('voucher-window-$a')), findsNothing,
            reason: a);
      }
      // It still downloads.
      expect(find.byKey(const ValueKey('voucher-window-download')),
          findsOneWidget);
      await t.tap(find.byKey(const ValueKey('voucher-window-close')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('voucher-more-x1')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('voucher-menu-edit')), findsNothing);
    });
  });

  group('where each entry is changed', () {
    FinTxn t0(String ref,
            {VoucherType v = VoucherType.journal,
            String description = '',
            String invoiceId = '',
            String payGroup = '',
            String dr = 'cash',
            String cr = 'rent',
            String service = ''}) =>
        FinTxn(
            voucher: v,
            date: DateTime(2026, 12, 1),
            debitAccountId: dr,
            creditAccountId: cr,
            amountPkr: 1000,
            refNo: ref,
            description: description,
            invoiceId: invoiceId.isEmpty ? null : invoiceId,
            payGroup: payGroup,
            service: service);

    test('the register keeps its own hand vouchers', () {
      final p = voucherPlaceOf(pending);
      expect(p.here, isTrue);
      expect(voucherPlaceOf(posted).here, isTrue);
    });

    test('every entry another screen owns refuses with its place', () {
      final cases = <FinTxn, (VoucherHome, String)>{
        sale: (VoucherHome.invoice, 'Invoices & Receipts'),
        t0('MF-INV-20261210-0001-TAX',
                description: 'AUTO · Tax on MF-INV-20261210-0001',
                invoiceId: 'inv1'):
            (VoucherHome.invoice, 'invoice MF-INV-20261210-0001'),
        t0('MF-INV-20261210-0001-ADV',
                v: VoucherType.receipt,
                description: 'AUTO · Advance',
                invoiceId: 'inv1'):
            (VoucherHome.invoice, 'invoice MF-INV-20261210-0001'),
        t0('MF-RCP-20261210-0001-P50000',
                v: VoucherType.receipt,
                description: 'AUTO · Payment MF-INV-20261210-0001',
                invoiceId: 'inv1'):
            (VoucherHome.invoiceReceipt, 'invoice window'),
        t0('MF-INV-20261210-0001-COST-2', v: VoucherType.bill):
            (VoucherHome.invoiceCost, 'Costs and vendors'),
        t0('FXD-PV-31-1', dr: kFxLossId, cr: 'ap', payGroup: 'PV-31'):
            (VoucherHome.exchange, 'vendor payment PV-31'),
        t0('FXD-AG1-261201', dr: kFxLossId, cr: 'ar'):
            (VoucherHome.exchange, 'Statements'),
        t0('FXD-MF-RCP-20261210-0001-F1',
                dr: kFxLossId, cr: 'cash', invoiceId: 'inv1'):
            (VoucherHome.exchange, 'receipt of invoice MF-INV-20261210-0001'),
        t0('MF-RCP-20261210-0001-F2',
                v: VoucherType.receipt,
                description: 'Payment MF-INV-20261210-0001 — SAR received',
                invoiceId: 'inv1'):
            (VoucherHome.invoiceReceipt, 'invoice MF-INV-20261210-0001'),
        t0('PV-31', v: VoucherType.payment, payGroup: 'PV-31'):
            (VoucherHome.vendorPayment, 'Pay a vendor'),
        t0('CN-0007', description: 'AUTO · Credit note CN-0007 — Zamzam'):
            (VoucherHome.note, 'Credit note'),
        t0('DN-0003', description: 'Debit note DN-0003 — Hijaz'):
            (VoucherHome.note, 'Debit note'),
        t0('MF-INV-20261210-0001-REFUND',
                v: VoucherType.payment,
                description: 'AUTO · Refund — cancelled',
                invoiceId: 'inv1'):
            (VoucherHome.refund, 'cancelled'),
        t0('JV-261201-1', description: 'Year-end (compound JV-261201-1)'):
            (VoucherHome.compoundJournal, 'Journal Entry'),
        t0('MF-SE-261201-101010', service: 'visa'):
            (VoucherHome.postingEntry, 'Posting Center'),
        t0('MF-VCH-BK-ABC123', v: VoucherType.sale):
            (VoucherHome.bookingImport, 'File Costing'),
        t0('MF-REQ-261201-1', v: VoucherType.bill, description: 'AUTO · Hotel'):
            (VoucherHome.automatic, 'automatically'),
        t0('OLD-17'): (VoucherHome.unknown, 'not made in the Voucher Register'),
      };
      cases.forEach((txn, want) {
        final p = voucherPlaceOf(txn);
        expect(p.home, want.$1, reason: txn.refNo);
        expect(p.here, isFalse, reason: txn.refNo);
        expect(p.words, contains(want.$2), reason: txn.refNo);
      });
    });
  });

  group('Approve and Void keep their confirmations and gates', () {
    testWidgets('Approve reads back first, then approves', (t) async {
      await _pump(t);
      await _open(t, pending);
      await _windowAction(t, 'approve');
      expect(find.text('Approve voucher MF-VCH-261218-11111?'), findsOneWidget);
      expect(_repo.saved, isEmpty);
      await t.tap(find.text('Approve').last);
      await t.pumpAndSettle();
      expect(_repo.saved.single.$2, 'p1');
      expect(_repo.saved.single.$3, {'approved': true});
    });

    testWidgets('Approve needs the approve right', (t) async {
      await _pump(t,
          perms: const FinanceUser(
              email: 'clerk@example.test',
              perms: {'view': true, 'post': true, 'export': true}));
      await _open(t, pending);
      expect(find.byKey(const ValueKey('voucher-window-approve')), findsNothing);
    });

    testWidgets('Void asks first, then voids (kept for audit)', (t) async {
      await _pump(t);
      await _open(t, posted);
      await _windowAction(t, 'void');
      expect(find.byKey(const ValueKey('void-voucher-message')), findsOneWidget);
      expect(_repo.saved, isEmpty);
      await t.tap(find.byKey(const ValueKey('void-voucher-confirm')));
      await t.pumpAndSettle();
      expect(_repo.saved.single.$2, 'r1');
      expect(_repo.saved.single.$3, {'voided': true});
    });

    testWidgets('Void needs the void right', (t) async {
      await _pump(t,
          perms: const FinanceUser(
              email: 'clerk@example.test',
              perms: {'view': true, 'post': true, 'approve': true}));
      await _open(t, posted);
      expect(find.byKey(const ValueKey('voucher-window-void')), findsNothing);
    });
  });

  group('no overflow', () {
    for (final w in [360.0, 390.0, 800.0, 1100.0, 1400.0]) {
      testWidgets('register and window at $w px', (t) async {
        final long = FinTxn(
          id: 'l1',
          voucher: VoucherType.journal,
          date: DateTime(2026, 12, 14),
          debitAccountId: 'ar_agents',
          creditAccountId: 'bank',
          amountPkr: 12345678,
          partyId: 'AG1',
          description: 'A very long narration that goes on and on about the '
              'group, the hotel, the flights and the visas of the season',
          refNo: 'MF-VCH-261214-55555',
          approved: false,
        );
        await _pump(t,
            size: Size(w, 900),
            txns: [long, foreign, pending, posted, voided, sale]);
        expect(t.takeException(), isNull);
        for (final v in [long, foreign]) {
          await _open(t, v);
          expect(t.takeException(), isNull);
          await t.tap(find.byKey(const ValueKey('voucher-window-close')));
          await t.pumpAndSettle();
        }
        await t.tap(find.byKey(const ValueKey('voucher-more-l1')));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        // The menu closes on a tap outside it.
        await t.tapAt(const Offset(2, 2));
        await t.pumpAndSettle();
        // Both editors: a posted voucher's and a pending one's.
        for (final v in [foreign, long]) {
          await _open(t, v);
          await _windowAction(t, 'edit');
          expect(t.takeException(), isNull);
          await t.tap(find.text('Cancel').last);
          await t.pumpAndSettle();
          await t.tap(find.byKey(const ValueKey('voucher-window-close')));
          await t.pumpAndSettle();
        }
      });
    }
  });
}
