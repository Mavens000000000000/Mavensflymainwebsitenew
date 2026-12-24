// Release 3's one write, against the real cloud_firestore API on the
// in-memory Firestore (test/support/mem_firestore.dart): every planned line
// re-read and held against its planned state, the receipt document and the
// invoice's Paid in the same transaction (L-1), the D6 and closed-month
// backstops, the D8 correction, and one activity document. The last group
// runs the audit's LINK-04 sequence through the real AdminRepo: void the
// receipt -P40000, record Rs 40,000 again (-P40000-2 by Release 2's rule
// R11), save the invoice again and see no advance appear. Made-up books:
// Sample Agency, Test Traveller One.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart'
    show accountDisplayBalance;
import 'package:mavensfly/data/ledger_entry.dart';
import 'package:mavensfly/data/ledger_entry_writer.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

import 'support/mem_firestore.dart';
import 'support/signed_in.dart';

late MemStore store;
const me = 'accounts@example.test';
const kJv = 'JV-261215-000001';
const kInv = 'MF-INV-261201-0002';
const kRcp = 'MF-RCP-261201-0002-P40000';

FirestoreLedgerEntryWriter get writer => FirestoreLedgerEntryWriter(
  FirebaseFirestore.instance,
  byEmail: me,
  dept: 'accounts',
);

FinTxn row(
  String id,
  VoucherType voucher,
  String refNo, {
  String dr = 'rent',
  String cr = 'jclear',
  num amountPkr = 50000,
  String? party,
  String? invoiceId,
  bool voided = false,
  bool approved = true,
  DateTime? date,
  List<({String invoiceNumber, num amountPkr})> allocations = const [],
}) => FinTxn(
  id: id,
  voucher: voucher,
  date: date ?? DateTime.utc(2026, 12, 15, 5),
  createdAt: DateTime.utc(2026, 12, 15, 5),
  debitAccountId: dr,
  creditAccountId: cr,
  amountPkr: amountPkr,
  refNo: refNo,
  partyId: party,
  invoiceId: invoiceId,
  voided: voided,
  approved: approved,
  invoiceAllocations: allocations,
  createdBy: me,
);

/// Puts [t] in the store as its document, with [extra] fields toMap never
/// writes (the void fields, a mark).
void put(FinTxn t, [Map<String, dynamic> extra = const {}]) {
  store.docs['finTxns/${t.id}'] = {...t.toMap(), ...extra};
}

FinTxn at(String id) => FinTxn.fromMap(id, store.docs['finTxns/$id']!);

/// The line as a window planned it, before [override] changed the store.
FinTxn planned(String id, Map<String, dynamic> override) =>
    FinTxn.fromMap(id, {...store.docs['finTxns/$id']!, ...override});

Map<String, dynamic> raw(String path) => store.docs[path]!;

List<Map<String, dynamic>> activities() => [
  for (final e in store.col('activity')) e.value,
];

List<FinTxn> txns() => [
  for (final e in store.col('finTxns'))
    FinTxn.fromMap(e.key.split('/').last, e.value),
];

List<InvoiceDoc> docs() => [
  for (final e in store.col('invoices'))
    InvoiceDoc.fromMap(e.key.split('/').last, e.value),
];

InvoiceDoc invoice(
  String number, {
  String id = 'inv-2',
  String status = 'partial',
  num paidPkr = 40000,
  num totalPkr = 100000,
  String kind = 'invoice',
  String? relatedNumber,
}) => InvoiceDoc(
  id: id,
  number: number,
  kind: kind,
  status: status,
  paidPkr: paidPkr,
  relatedNumber: relatedNumber,
  customerName: 'Test Traveller One',
  phone: '',
  dept: 'umrah',
  items: [InvoiceItem(title: 'Umrah package', unitPkr: totalPkr)],
);

void putInvoice(InvoiceDoc d) => store.docs['invoices/${d.id}'] = d.toMap();

List<FinTxn> jv({bool approved = true}) => [
  row('a', VoucherType.journal, kJv, approved: approved),
  row(
    'b',
    VoucherType.journal,
    kJv,
    dr: 'jclear',
    cr: 'bank',
    approved: approved,
  ),
];

EntryGo plan(EntryPlan p) {
  expect(p, isA<EntryGo>(), reason: p is EntryRefused ? p.message : '$p');
  return p as EntryGo;
}

Matcher refusal(String words) =>
    throwsA(isA<StateError>().having((e) => e.message, 'message', words));

/// A reader over a list, counting its reads (P3: one or two per press on an
/// old entry, none on a loaded one).
class _FakeReader implements EntryInvoiceReader {
  _FakeReader(this.docs, {this.fail = false});

  final List<InvoiceDoc> docs;
  final bool fail;
  final reads = <String>[];

  @override
  Future<InvoiceDoc?> byId(String id) async {
    reads.add('id:$id');
    if (fail) throw StateError('unavailable');
    return docs.where((d) => d.id == id).firstOrNull;
  }

  @override
  Future<List<InvoiceDoc>> byNumber(String number) async {
    reads.add('number:$number');
    if (fail) throw StateError('unavailable');
    return docs.where((d) => d.number == number).take(2).toList();
  }
}

void main() {
  setUpAll(() async {
    store = await installMemFirestore();
    await installSignedIn();
  });
  setUp(() => store.clear());

  group('setVoided: a journal (R-7)', () {
    test('every line in one transaction, who and when on each, one activity '
        'line', () async {
      for (final t in jv()) {
        put(t);
      }
      final p = plan(planVoid(ledgerEntryOf(at('b'), txns(), const [])));
      await writer.setVoided(p.lines, voided: true, logAs: p.activity);
      for (final id in ['a', 'b']) {
        expect(at(id).voided, isTrue, reason: id);
        expect(at(id).voidedBy, me, reason: id);
        expect(at(id).voidedAt, isNotNull, reason: id);
        expect(at(id).voidReason, '', reason: 'a person voided it');
      }
      final log = activities();
      expect(log, hasLength(1));
      expect(log.single['summary'], 'Voucher $kJv voided (2 lines, Rs 50,000)');
      expect(log.single['byEmail'], me);
      expect(store.writes, hasLength(3), reason: 'two lines and the log');
    });
    test('a line that changed while the window was open refuses the whole '
        'write, in words', () async {
      for (final t in jv()) {
        put(t);
      }
      final p = plan(planVoid(ledgerEntryOf(at('a'), txns(), const [])));
      // Somebody else approved it away / changed its amount meanwhile.
      raw('finTxns/b')['amountPkr'] = 45000;
      await expectLater(
        writer.setVoided(p.lines, voided: true, logAs: p.activity),
        refusal(EntryWords.changedWhileOpen(kJv)),
      );
      expect(at('a').voided, isFalse);
      expect(store.writes, isEmpty);
      expect(activities(), isEmpty);
      // Voided by another desk meanwhile: the same.
      raw('finTxns/b')['amountPkr'] = 50000;
      raw('finTxns/b')['voided'] = true;
      await expectLater(
        writer.setVoided(p.lines, voided: true, logAs: p.activity),
        refusal(EntryWords.changedWhileOpen(kJv)),
      );
      expect(at('a').voided, isFalse);
    });
    test('the closed month is refused inside the transaction too (a stale '
        'screen)', () async {
      for (final t in jv()) {
        put(t);
      }
      store.docs['settings/books'] = {
        'closedUntilIso': '2026-12-31T19:00:00.000Z',
      };
      final p = plan(planVoid(ledgerEntryOf(at('a'), txns(), const [])));
      await expectLater(
        writer.setVoided(p.lines, voided: true, logAs: p.activity),
        refusal(EntryWords.closedMonth('December 2026', kJv, 'voided')),
      );
      expect(at('a').voided, isFalse);
      expect(store.writes, isEmpty);
    });
    test('D6 inside the transaction: an invoice that counts the money again '
        'meanwhile refuses with Release 2\'s words', () async {
      final a = row('a', VoucherType.journal, kJv);
      final b = row(
        'b',
        VoucherType.journal,
        kJv,
        dr: 'jclear',
        cr: 'ar_agents',
        party: 'AG9',
        allocations: const [(invoiceNumber: kInv, amountPkr: 50000)],
      );
      put(a);
      put(b);
      final cancelled = invoice(kInv, status: 'cancelled');
      putInvoice(cancelled);
      final p = plan(
        planVoid(
          ledgerEntryOf(at('a'), txns(), const []),
          invoices: [cancelled],
        ),
      );
      // Un-cancelled before the write lands.
      raw('invoices/inv-2')['status'] = 'partial';
      await expectLater(
        writer.setVoided(p.lines, voided: true, logAs: p.activity),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('cannot be voided yet'),
              contains('applied to invoice $kInv'),
            ),
          ),
        ),
      );
      expect(at('a').voided, isFalse);
      expect(at('b').voided, isFalse);
    });
    test('decision 2 inside the transaction (money review M4): a receipt '
        'whose money was applied to an invoice that stands cancelled with a '
        'live refund is not voided, in the refund\'s words; nothing is '
        'written', () async {
      final onAccount = row(
        'oa',
        VoucherType.receipt,
        'MF-RCP-261220-0007',
        dr: 'bank',
        cr: 'ar_agents',
        amountPkr: 20000,
        party: 'AG9',
        allocations: const [(invoiceNumber: kInv, amountPkr: 11000.5)],
      );
      put(onAccount, {'offInvoice': 'MF-INV-261220-0007'});
      putInvoice(invoice(kInv, paidPkr: 11000.5, status: 'cancelled'));
      put(
        row(
          'ref',
          VoucherType.payment,
          '$kInv-REFUND',
          dr: 'ar_agents',
          cr: 'bank',
          amountPkr: 11000.5,
          party: 'AG9',
          invoiceId: 'inv-2',
          date: DateTime.utc(2026, 12, 16),
        ),
        {'description': 'AUTO · Refund — $kInv'},
      );
      // A screen whose ledger never saw the refund plans the void.
      final p = plan(
        planVoid(
          ledgerEntryOf(at('oa'), [at('oa')], docs()),
          invoices: docs(),
          all: [at('oa')],
        ),
      );
      await expectLater(
        writer.setVoided(
          p.lines,
          voided: true,
          receipts: p.receipts,
          logAs: p.activity,
        ),
        refusal(
          'Not voided: $kInv was cancelled and this Rs 11,000.50 was paid '
          'back on 16 Dec 2026 (entry $kInv-REFUND). Money that was paid '
          'back stays in the books.',
        ),
      );
      expect(at('oa').voided, isFalse);
      expect(activities(), isEmpty);
      // The refund voided meanwhile: the void goes through.
      raw('finTxns/ref')['voided'] = true;
      await writer.setVoided(
        p.lines,
        voided: true,
        receipts: p.receipts,
        logAs: p.activity,
      );
      expect(at('oa').voided, isTrue);
    });
    test(
      'approve: every pending line; one approved meanwhile refuses',
      () async {
        for (final t in jv(approved: false)) {
          put(t);
        }
        final p = plan(planApprove(ledgerEntryOf(at('a'), txns(), const [])));
        await writer.approve(p.lines, logAs: p.activity);
        expect(at('a').approved, isTrue);
        expect(at('b').approved, isTrue);
        expect(
          activities().single['summary'],
          'Voucher $kJv approved (2 lines)',
        );
        store.clear();
        for (final t in jv(approved: false)) {
          put(t);
        }
        final again = plan(
          planApprove(ledgerEntryOf(at('a'), txns(), const [])),
        );
        raw('finTxns/b')['approved'] = true;
        await expectLater(
          writer.approve(again.lines, logAs: again.activity),
          refusal(EntryWords.changedWhileOpen(kJv)),
        );
        expect(at('a').approved, isFalse);
      },
    );
  });

  group('setVoided: a receipt on an invoice (L-1, LINK-04)', () {
    FinTxn receipt({bool voided = false}) => row(
      'r',
      VoucherType.receipt,
      kRcp,
      dr: 'bank',
      cr: 'ar',
      amountPkr: 40000,
      party: 'c1',
      invoiceId: 'inv-2',
      voided: voided,
    );
    void seedReceipt({num paid = 40000, String status = 'partial'}) {
      put(receipt());
      putInvoice(invoice(kInv, paidPkr: paid, status: status));
      putInvoice(
        invoice(
          kRcp,
          id: kRcp,
          kind: 'receipt',
          status: 'paid',
          relatedNumber: kInv,
          paidPkr: 40000,
          totalPkr: 40000,
        ),
      );
    }

    test('the line, its document and the invoice\'s Paid in one write, the '
        'mark on the line', () async {
      seedReceipt();
      final e = ledgerEntryOf(at('r'), txns(), docs());
      expect(e.receiptDoc?.number, kRcp);
      final p = plan(planVoid(e, all: txns()));
      await writer.setVoided(
        p.lines,
        voided: true,
        receipts: p.receipts,
        logAs: p.activity,
      );
      expect(at('r').voided, isTrue);
      expect(at('r').paidLoweredPkr, 40000);
      expect(raw('invoices/$kRcp')['status'], 'cancelled');
      expect(raw('invoices/inv-2')['paidPkr'], 0);
      expect(raw('invoices/inv-2')['status'], 'unpaid');
      expect(activities(), hasLength(1));
      expect(
        store.writes,
        hasLength(4),
        reason: 'line, document, invoice, log',
      );
    });
    test('Paid moved while the window was open: nothing is written', () async {
      seedReceipt();
      final p = plan(
        planVoid(ledgerEntryOf(at('r'), txns(), docs()), all: txns()),
      );
      raw('invoices/inv-2')['paidPkr'] = 60000;
      await expectLater(
        writer.setVoided(
          p.lines,
          voided: true,
          receipts: p.receipts,
          logAs: p.activity,
        ),
        refusal(EntryWords.changedWhileOpen(kInv)),
      );
      expect(at('r').voided, isFalse);
      expect(raw('invoices/$kRcp')['status'], 'paid');
      expect(store.writes, isEmpty);
    });
    test('the receipt document voided by somebody else meanwhile: nothing is '
        'written', () async {
      seedReceipt();
      final p = plan(
        planVoid(ledgerEntryOf(at('r'), txns(), docs()), all: txns()),
      );
      raw('invoices/$kRcp')['status'] = 'cancelled';
      await expectLater(
        writer.setVoided(
          p.lines,
          voided: true,
          receipts: p.receipts,
          logAs: p.activity,
        ),
        refusal(EntryWords.changedWhileOpen(kRcp)),
      );
      expect(at('r').voided, isFalse);
      expect(raw('invoices/inv-2')['paidPkr'], 40000);
    });
    test('un-void: the line back without who, when or the mark, the document '
        'paid again, Paid raised by the mark', () async {
      put(receipt(voided: true), {
        'voidedBy': me,
        'voidedAt': '2026-12-16T08:00:00.000Z',
        'paidLoweredPkr': 40000,
      });
      putInvoice(invoice(kInv, paidPkr: 0, status: 'unpaid'));
      putInvoice(
        invoice(
          kRcp,
          id: kRcp,
          kind: 'receipt',
          status: 'cancelled',
          relatedNumber: kInv,
          paidPkr: 40000,
          totalPkr: 40000,
        ),
      );
      final p = plan(
        planUnvoid(ledgerEntryOf(at('r'), txns(), docs()), all: txns()),
      );
      await writer.setVoided(
        p.lines,
        voided: false,
        receipts: p.receipts,
        logAs: p.activity,
      );
      final t = at('r');
      expect(t.voided, isFalse);
      expect(t.voidedBy, '');
      expect(t.voidedAt, isNull);
      expect(t.paidLoweredPkr, isNull, reason: 'the mark is removed');
      expect(raw('invoices/$kRcp')['status'], 'paid');
      expect(raw('invoices/inv-2')['paidPkr'], 40000);
      expect(raw('invoices/inv-2')['status'], 'partial');
      expect(
        activities().single['summary'],
        'Voucher $kRcp un-voided (1 line)',
      );
    });
    // Before Release 3 a void wrote only {'voided': true} on the line: every
    // receipt voided then has a document that still says 'paid' and an
    // invoice whose Paid nobody lowered (M1 of the money review). Un-void
    // brings the line back, leaves Paid alone and says so (decision 7.3);
    // the document, already 'paid', is not written.
    test('un-void of a receipt voided before Release 3 (document still '
        'paid, Paid untouched): the line comes back, Paid is left alone, '
        'the document is not written', () async {
      put(receipt(voided: true));
      putInvoice(invoice(kInv, paidPkr: 40000, status: 'partial'));
      putInvoice(
        invoice(
          kRcp,
          id: kRcp,
          kind: 'receipt',
          status: 'paid',
          relatedNumber: kInv,
          paidPkr: 40000,
          totalPkr: 40000,
        ),
      );
      final p = plan(
        planUnvoid(ledgerEntryOf(at('r'), txns(), docs()), all: txns()),
      );
      expect(p.message, contains('voided before the books tracked it'));
      await writer.setVoided(
        p.lines,
        voided: false,
        receipts: p.receipts,
        logAs: p.activity,
      );
      expect(at('r').voided, isFalse);
      expect(at('r').paidLoweredPkr, isNull);
      expect(raw('invoices/inv-2')['paidPkr'], 40000, reason: 'left alone');
      expect(raw('invoices/inv-2')['status'], 'partial');
      expect(raw('invoices/$kRcp')['status'], 'paid');
      expect(
        store.writes,
        hasLength(2),
        reason: 'line and log: no document write, no invoice write',
      );
    });
    test('un-void of a receipt voided before Release 3 whose Paid staff '
        'typed down by hand: the line comes back, Paid stays where they '
        'put it', () async {
      put(receipt(voided: true));
      putInvoice(invoice(kInv, paidPkr: 0, status: 'unpaid'));
      putInvoice(
        invoice(
          kRcp,
          id: kRcp,
          kind: 'receipt',
          status: 'paid',
          relatedNumber: kInv,
          paidPkr: 40000,
          totalPkr: 40000,
        ),
      );
      final p = plan(
        planUnvoid(ledgerEntryOf(at('r'), txns(), docs()), all: txns()),
      );
      expect(p.message, contains('voided before the books tracked it'));
      await writer.setVoided(
        p.lines,
        voided: false,
        receipts: p.receipts,
        logAs: p.activity,
      );
      expect(at('r').voided, isFalse);
      expect(raw('invoices/inv-2')['paidPkr'], 0, reason: 'left alone');
      expect(raw('invoices/$kRcp')['status'], 'paid');
      expect(store.writes, hasLength(2), reason: 'line and log only');
    });
    // The document a Release 3 void cancelled comes back to 'paid' on
    // un-void (the case above this group's first un-void test covers); a
    // void still refuses a document somebody else voided meanwhile.
  });

  group('setDetails and correct (R-6, D8, C4)', () {
    final old = row(
      'x',
      VoucherType.bill,
      'MF-VCH-261210-000031',
      dr: 'cos_hotels',
      cr: 'ap',
      amountPkr: 7315,
      party: 'v1',
      allocations: const [(invoiceNumber: 'MF-INV-X', amountPkr: 150000)],
    );

    test('a narration and date change is written in place; a void line or a '
        'closed new date refuses', () async {
      put(old);
      await writer.setDetails(
        line: at('x'),
        date: DateTime.utc(2026, 12, 11, 5),
        description: 'Hotel deposit, corrected narration',
        logAs: EntryWords.activityEdited(
          'MF-VCH-261210-000031',
          'date and narration',
        ),
      );
      expect(at('x').description, 'Hotel deposit, corrected narration');
      expect(at('x').date.toUtc(), DateTime.utc(2026, 12, 11, 5));
      expect(at('x').amountPkr, 7315, reason: 'no money moved');
      expect(
        activities().single['summary'],
        contains('edited: date and narration'),
      );
      raw('finTxns/x')['voided'] = true;
      await expectLater(
        writer.setDetails(
          line: planned('x', {'voided': false}),
          description: 'n',
          logAs: 'l',
        ),
        refusal(EntryWords.changedWhileOpen('MF-VCH-261210-000031')),
      );
      raw('finTxns/x')['voided'] = false;
      store.docs['settings/books'] = {
        'closedUntilIso': '2026-11-30T19:00:00.000Z',
      };
      await expectLater(
        writer.setDetails(
          line: at('x'),
          date: DateTime.utc(2026, 11, 20),
          description: 'n',
          logAs: 'l',
        ),
        refusal(EntryWords.newDateClosed('November 2026')),
      );
    });
    test('correct: the old line voided with the reason and its allocations '
        'moved, the copy created with the paper, one log line; a retry posts '
        'nothing again', () async {
      put(old);
      store.docs['finTxns/x/blob/main'] = {
        'data': 'data:…',
        'name': 'deposit.pdf',
      };
      putInvoice(invoice('MF-INV-X', id: 'ix', status: 'cancelled'));
      const newRef = 'MF-VCH-261210-000031-C1';
      final copy = buildCorrection(
        raw('finTxns/x'),
        oldId: 'x',
        newRef: newRef,
        date: DateTime.utc(2026, 12, 10, 5),
        narration: 'Hotel deposit',
        amountPkr: 8000,
        approved: true,
        by: me,
      );
      final logAs = EntryWords.activityCorrected(
        'MF-VCH-261210-000031',
        newRef,
        7315,
        8000,
      );
      await writer.correct(
        old: at('x'),
        newRef: newRef,
        copy: copy,
        logAs: logAs,
      );
      final was = at('x');
      expect(was.voided, isTrue);
      expect(was.voidReason, 'Corrected by $newRef');
      expect(was.voidedBy, me);
      expect(was.invoiceAllocations, isEmpty, reason: 'C4: moved to the copy');
      final made = at('corr_x');
      expect(made.refNo, newRef);
      expect(made.amountPkr, 8000);
      expect(made.voided, isFalse);
      expect(made.invoiceAllocations.single.invoiceNumber, 'MF-INV-X');
      expect(raw('finTxns/corr_x/blob/main')['name'], 'deposit.pdf');
      expect(activities().single['summary'], logAs);
      // The retry: the copy exists, nothing is posted twice.
      await expectLater(
        writer.correct(old: old, newRef: newRef, copy: copy, logAs: logAs),
        refusal(EntryWords.alreadyCorrected('MF-VCH-261210-000031', newRef)),
      );
      expect(
        store.col('finTxns').where((e) => e.key.startsWith('finTxns/corr_')),
        hasLength(1),
      );
    });
    test('correct carries an inline attachment to the copy\'s blob when the '
        'old line has no blob of its own', () async {
      put(old);
      final copy = buildCorrection(
        raw('finTxns/x'),
        oldId: 'x',
        newRef: 'R-C1',
        date: DateTime.utc(2026, 12, 10, 5),
        narration: 'n',
        amountPkr: 8000,
        approved: true,
        by: me,
      );
      await writer.correct(
        old: at('x'),
        newRef: 'R-C1',
        copy: copy,
        blob: {'data': 'data:inline', 'name': 'old.pdf'},
        logAs: 'l',
      );
      expect(raw('finTxns/corr_x/blob/main')['data'], 'data:inline');
    });
    test('correct refuses when the old line changed, when its money is '
        'applied to a live invoice, or in a closed month', () async {
      put(old);
      putInvoice(invoice('MF-INV-X', id: 'ix', status: 'partial'));
      final copy = buildCorrection(
        raw('finTxns/x'),
        oldId: 'x',
        newRef: 'R-C1',
        date: DateTime.utc(2026, 12, 10, 5),
        narration: 'n',
        amountPkr: 8000,
        approved: true,
        by: me,
      );
      await expectLater(
        writer.correct(old: at('x'), newRef: 'R-C1', copy: copy, logAs: 'l'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('The amount cannot change yet'),
          ),
        ),
      );
      expect(at('x').voided, isFalse);
      expect(store.docs.containsKey('finTxns/corr_x'), isFalse);
      raw('invoices/ix')['status'] = 'cancelled';
      raw('finTxns/x')['amountPkr'] = 7000;
      await expectLater(
        writer.correct(
          old: planned('x', {'amountPkr': 7315}),
          newRef: 'R-C1',
          copy: copy,
          logAs: 'l',
        ),
        refusal(EntryWords.changedWhileOpen('MF-VCH-261210-000031')),
      );
      raw('finTxns/x')['amountPkr'] = 7315;
      store.docs['settings/books'] = {
        'closedUntilIso': '2026-12-31T19:00:00.000Z',
      };
      await expectLater(
        writer.correct(old: at('x'), newRef: 'R-C1', copy: copy, logAs: 'l'),
        refusal(
          EntryWords.closedMonth(
            'December 2026',
            'MF-VCH-261210-000031',
            'changed',
          ),
        ),
      );
    });
  });

  group(
    'resolveEntryDocs: the direct reads outside the loaded window (P3, G3)',
    () {
      InvoiceDoc rcpDoc(String number, String related, num pkr) => invoice(
        number,
        id: number,
        kind: 'receipt',
        relatedNumber: related,
        status: 'paid',
        paidPkr: pkr,
        totalPkr: pkr,
      );
      final r = row(
        'r',
        VoucherType.receipt,
        kRcp,
        dr: 'bank',
        cr: 'ar',
        party: 'c1',
        amountPkr: 40000,
      );

      test('an old receipt: its invoice by number, its document by id; a '
          'loaded entry reads nothing', () async {
        final old = ledgerEntryOf(r, [r], const []);
        expect(old.invoiceResolved, isFalse);
        final reader = _FakeReader([invoice(kInv), rcpDoc(kRcp, kInv, 40000)]);
        final got = await resolveEntryDocs(old, reader);
        expect(got.failed, isFalse);
        expect(got.entry.invoiceResolved, isTrue);
        expect(got.entry.invoice?.number, kInv);
        expect(got.entry.receiptDoc?.id, kRcp);
        expect(reader.reads, ['number:$kInv', 'id:$kRcp']);

        final loaded = ledgerEntryOf(
          r,
          [r],
          [invoice(kInv), rcpDoc(kRcp, kInv, 40000)],
        );
        final quiet = _FakeReader(const []);
        final same = await resolveEntryDocs(loaded, quiet);
        expect(quiet.reads, isEmpty);
        expect(same.entry.invoice?.number, kInv);
        expect(same.entry.receiptDoc?.id, kRcp);
      });

      test(
        'a read that fails decides nothing: failed, the entry as it was',
        () async {
          final old = ledgerEntryOf(r, [r], const []);
          final got = await resolveEntryDocs(
            old,
            _FakeReader(const [], fail: true),
          );
          expect(got.failed, isTrue);
          expect(got.entry.invoiceResolved, isFalse);
          expect(got.shares, isEmpty);
        },
      );

      test(
        'a combined receipt: every other share\'s document and invoice',
        () async {
          const mark = '${kCombinedReceiptMark}261201-0001';
          FinTxn share(String id, String rcp, num pkr) => FinTxn(
            id: id,
            voucher: VoucherType.receipt,
            date: DateTime.utc(2026, 12, 1, 5),
            createdAt: DateTime.utc(2026, 12, 1, 5),
            debitAccountId: 'bank',
            creditAccountId: 'ar',
            amountPkr: pkr,
            refNo: rcp,
            partyId: 'c1',
            description: 'Three invoices paid together $mark',
            createdBy: me,
          );
          const rcp3 = 'MF-RCP-261201-0003-P30000';
          const rcp4 = 'MF-RCP-261201-0004-P20000';
          const inv3 = 'MF-INV-261201-0003';
          const inv4 = 'MF-INV-261201-0004';
          final rows = [
            share('s1', kRcp, 40000),
            share('s2', rcp3, 30000),
            share('s3', rcp4, 20000),
          ];
          final e = ledgerEntryOf(rows[0], rows, [
            invoice(kInv),
            rcpDoc(kRcp, kInv, 40000),
          ]);
          expect(e.kind, EntryKind.combinedReceipt);
          expect(e.lines.map((t) => t.id), ['s1', 's2', 's3']);
          final reader = _FakeReader([
            invoice(kInv),
            rcpDoc(kRcp, kInv, 40000),
            invoice(
              inv3,
              id: 'inv-3',
              paidPkr: 30000,
              totalPkr: 30000,
              status: 'paid',
            ),
            rcpDoc(rcp3, inv3, 30000),
            invoice(inv4, id: 'inv-4', paidPkr: 20000, totalPkr: 80000),
            rcpDoc(rcp4, inv4, 20000),
          ]);
          final got = await resolveEntryDocs(e, reader);
          expect(got.failed, isFalse);
          expect(got.shares.keys.toSet(), {'s2', 's3'});
          expect(got.shares['s2']!.invoice?.number, inv3);
          expect(got.shares['s2']!.receiptDoc?.id, rcp3);
          expect(got.shares['s3']!.invoice?.id, 'inv-4');
          expect(got.shares['s3']!.receiptDoc?.id, rcp4);
          expect(got.shares.values.any((s) => s.doubled), isFalse);
          expect(
            reader.reads.where((x) => x.startsWith('id:')).length,
            2,
            reason: 'one document read per other share',
          );
        },
      );
    },
  );

  group('the audit\'s LINK-04 sequence through the real repository', () {
    const chart = <Map<String, dynamic>>[
      {'id': 'cash', 'name': 'Cash in Hand', 'type': 'asset', 'isCash': true},
      {'id': 'bank', 'name': 'Bank Account', 'type': 'asset', 'isCash': true},
      {'id': 'ar', 'name': 'Accounts Receivable', 'type': 'asset'},
      {
        'id': 'ar_agents',
        'name': 'Receivable - Travel Agents',
        'type': 'asset',
        'parentId': 'ar',
      },
      {'id': 'taxes_payable', 'name': 'Taxes Payable', 'type': 'liability'},
      {'id': 'sales_umrah', 'name': 'Sales - Umrah', 'type': 'income'},
    ];
    const agency = Party(
      id: 'AG9',
      name: 'Sample Agency',
      type: 'agent',
      code: 'AG-0009',
      phone: '0300-0000000',
    );
    const member = StaffMember(
      email: me,
      name: 'Accounts',
      department: Department.accounts,
    );
    final repo = AdminRepo(member);
    num bank() =>
        accountDisplayBalance(FinAccount.fromMap('bank', chart[1]), txns());
    InvoiceDoc inv(String id) => InvoiceDoc.fromMap(id, raw('invoices/$id'));

    void seed() {
      store.clear();
      for (final a in chart) {
        store.docs['finAccounts/${a['id']}'] = {
          ...a,
          'group': '',
          'openingPkr': 0,
          'order': 1,
          'enabled': true,
        };
      }
      store.docs['parties/AG9'] = {...agency.toMap()};
    }

    test('void -P40000: line void, document cancelled, Paid 0, mark 40,000; '
        'Rs 40,000 recorded again takes -P40000-2 and Paid 40,000, bank '
        '40,000; a re-save posts no advance', () async {
      seed();
      final saved = await repo.saveInvoice(
        InvoiceDoc(
          number: kInv,
          partyType: 'b2b',
          agentId: 'AG9',
          customerName: 'Sample Agency',
          agencyName: 'Sample Agency',
          phone: '0300-0000000',
          dept: 'umrah',
          items: const [InvoiceItem(title: 'Umrah package', unitPkr: 100000)],
          paymentMethod: 'Bank Transfer',
          createdAt: DateTime.utc(2026, 12, 1, 5),
        ),
      );
      final id = saved.id;
      await repo.recordInvoicePayment(
        inv(id),
        amountPkr: 40000,
        method: 'Cheque',
        paidAt: DateTime(2026, 12, 1),
        reference: 'CHQ-1',
      );
      final receipt = txns().singleWhere(
        (t) => t.voucher == VoucherType.receipt && t.refNo == kRcp,
      );
      expect(inv(id).paidPkr, 40000);
      expect(raw('invoices/$kRcp')['kind'], 'receipt');
      expect(bank(), 40000);

      // The void, as the Register will do it: the entry, the plan, the write.
      final e = ledgerEntryOf(receipt, txns(), docs());
      expect(e.kind, EntryKind.single);
      expect(e.invoice?.id, id);
      expect(e.receiptDoc?.number, kRcp);
      final p = plan(planVoid(e, all: txns()));
      expect(p.receipts.single.paidAfter, 0);
      expect(
        p.message,
        contains(
          '$kInv goes back from Rs 40,000 to Rs 0 paid, with Rs 100,000 to pay',
        ),
      );
      await writer.setVoided(
        p.lines,
        voided: true,
        receipts: p.receipts,
        logAs: p.activity,
      );
      final voided = at(receipt.id);
      expect(voided.voided, isTrue);
      expect(voided.paidLoweredPkr, 40000);
      expect(raw('invoices/$kRcp')['status'], 'cancelled');
      expect(inv(id).paidPkr, 0);
      expect(inv(id).status, 'unpaid');
      expect(bank(), 0, reason: 'live receipts in the ledger: none');

      // The replacement payment: a number never used again (R11).
      await repo.recordInvoicePayment(
        inv(id),
        amountPkr: 40000,
        method: 'Cheque',
        paidAt: DateTime(2026, 12, 2),
        reference: 'CHQ-2',
      );
      final again = txns()
          .where((t) => t.voucher == VoucherType.receipt && !t.voided)
          .toList();
      expect(again.map((t) => t.refNo), ['$kRcp-2']);
      expect(inv(id).paidPkr, 40000);
      expect(inv(id).status, 'partial');
      expect(bank(), 40000);

      // Saving the invoice again posts no advance for the Rs 40,000.
      await repo.saveInvoice(
        InvoiceDoc.fromMap(id, {
          ...raw('invoices/$id'),
          'notes': 'phone checked',
        }),
        existingId: id,
      );
      expect(txns().where((t) => t.refNo == '$kInv-ADV' && !t.voided), isEmpty);
      expect(bank(), 40000);
      expect(inv(id).paidPkr, 40000);

      // Un-void of the first receipt: Paid would be 80,000 of 100,000, allowed.
      final back = plan(
        planUnvoid(ledgerEntryOf(at(receipt.id), txns(), docs()), all: txns()),
      );
      expect(back.receipts.single.paidAfter, 80000);
      await writer.setVoided(
        back.lines,
        voided: false,
        receipts: back.receipts,
        logAs: back.activity,
      );
      expect(inv(id).paidPkr, 80000);
      expect(at(receipt.id).paidLoweredPkr, isNull);
      expect(raw('invoices/$kRcp')['status'], 'paid');
      expect(bank(), 80000);
    });
  });
}
