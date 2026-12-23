// Release 3, "one entry means all its lines": the pure rule file
// lib/data/ledger_entry.dart and the writer's door
// lib/data/ledger_entry_writer.dart.
//
// This file was started with the names (builder N, 23 Dec): it pins the new
// FinTxn fields (P2), the shape of the shared fixture
// tool/rules/ledgerentry.fixtures.json (P17), L-1's paidAfterVoid on every
// fixture case (P8), the correction references and rows (P9), the balance of
// an entry (C-3), the direct invoice read with a fake reader (P3, OVERLAP C1
// variants) and every sentence of EntryWords (P14: no arrow glyph, amounts
// as "Rs 150,000"). The Data builder adds the grouping cases of the fixture
// (ledgerEntryOf), the claims (entryInvoiceOf), planVoid, planApprove,
// planUnvoid, editRouteOf and buildCorrection here, with the regression
// sequences of DESIGN-R3 "Tests".
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_payment.dart'
    show invoiceNumberFromReceipt;
import 'package:mavensfly/data/ledger_entry.dart';
import 'package:mavensfly/data/ledger_entry_writer.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';

FinTxn txn({
  String id = 't',
  VoucherType voucher = VoucherType.journal,
  String refNo = 'JV-261215-000001',
  String dr = 'rent',
  String cr = 'jclear',
  num amountPkr = 50000,
  bool voided = false,
  String voidReason = '',
  bool approved = true,
  String currency = 'PKR',
  double fxRate = 1,
  num amountFx = 0,
}) => FinTxn(
  id: id,
  voucher: voucher,
  date: DateTime(2026, 12, 15),
  createdAt: DateTime(2026, 12, 15, 10),
  debitAccountId: dr,
  creditAccountId: cr,
  amountPkr: amountPkr,
  refNo: refNo,
  voided: voided,
  voidReason: voidReason,
  approved: approved,
  currency: currency,
  fxRate: fxRate,
  amountFx: amountFx,
);

InvoiceDoc inv(
  String number, {
  String id = 'inv-1',
  String status = 'unpaid',
  String kind = 'invoice',
  String? relatedNumber,
}) => InvoiceDoc(
  id: id,
  number: number,
  kind: kind,
  status: status,
  relatedNumber: relatedNumber,
  customerName: 'Test Traveller One',
  phone: '',
  dept: 'umrah',
  items: const [],
);

/// A reader over a fixed set of documents; [fail] makes every read throw.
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

Map<String, dynamic> _fixture() =>
    jsonDecode(File('tool/rules/ledgerentry.fixtures.json').readAsStringSync())
        as Map<String, dynamic>;

void main() {
  group('FinTxn carries the void fields read-only (P2)', () {
    test('a map with them reads them', () {
      final t = FinTxn.fromMap('x', {
        'voucher': 'journal',
        'date': '2026-12-15T05:00:00Z',
        'debitAccountId': 'sales',
        'creditAccountId': 'taxes_payable',
        'amountPkr': 5000,
        'voided': true,
        'voidReason': 'tax on MF-INV-261210-0006 reduced to zero',
        'voidedBy': 'accounts',
        'voidedAt': '2026-12-16T08:30:00Z',
        'paidLoweredPkr': 40000,
      });
      expect(t.voidReason, 'tax on MF-INV-261210-0006 reduced to zero');
      expect(t.voidedBy, 'accounts');
      expect(t.voidedAt?.toUtc(), DateTime.utc(2026, 12, 16, 8, 30));
      expect(t.paidLoweredPkr, 40000);
      expect(takenOff(t), isTrue);
    });
    test('a map without them reads empty, null and no mark', () {
      final t = FinTxn.fromMap('y', {
        'voucher': 'receipt',
        'date': '2026-12-15T05:00:00Z',
        'debitAccountId': 'bank',
        'creditAccountId': 'ar',
        'amountPkr': 40000,
        'voided': true,
      });
      expect(t.voidReason, '');
      expect(t.voidedBy, '');
      expect(t.voidedAt, isNull);
      expect(t.paidLoweredPkr, isNull, reason: 'no mark: voided before R3');
      expect(takenOff(t), isFalse, reason: 'a person voided it');
    });
    test('toMap never carries them, so no existing write changes shape', () {
      final m = FinTxn(
        voucher: VoucherType.receipt,
        date: DateTime(2026, 12, 15),
        debitAccountId: 'bank',
        creditAccountId: 'ar',
        amountPkr: 40000,
        voided: true,
        voidReason: 'Corrected by X-C1',
        voidedBy: 'accounts',
        voidedAt: DateTime(2026, 12, 16),
        paidLoweredPkr: 40000,
      ).toMap();
      expect(m.containsKey('voidReason'), isFalse);
      expect(m.containsKey('voidedBy'), isFalse);
      expect(m.containsKey('voidedAt'), isFalse);
      expect(m.containsKey('paidLoweredPkr'), isFalse);
      expect(m['voided'], isTrue);
    });
  });

  group('the shared fixture (tool/rules/ledgerentry.fixtures.json, P17)', () {
    final shared = _fixture();
    final entries = (shared['entries'] as List).cast<Map<String, dynamic>>();
    test('has the shape both languages read', () {
      expect(shared['about'], isA<String>());
      expect(entries, hasLength(greaterThanOrEqualTo(10)));
      final kinds = EntryKind.values.map((k) => k.name).toSet();
      for (final c in entries) {
        final rows = (c['rows'] as List).cast<Map<String, dynamic>>();
        final ids = rows.map((r) => r['id'] as String).toList();
        expect(
          ids.toSet(),
          hasLength(ids.length),
          reason: '${c['name']}: row ids repeat',
        );
        final e = c['expect'] as Map<String, dynamic>;
        final lines = (e['lines'] as List).cast<String>();
        expect(
          ids,
          containsAll(lines),
          reason: '${c['name']}: a line is no row',
        );
        expect(
          lines,
          contains(c['pressed']),
          reason: '${c['name']}: the pressed row is always in its entry',
        );
        expect(kinds, contains(e['kind']), reason: '${c['name']}: kind');
        expect(e['sharedNumber'], isA<bool>());
        expect(
          lines,
          containsAll((e['takenOff'] as List).cast<String>()),
          reason: '${c['name']}: taken-off lines are lines of the entry',
        );
        expect(e.containsKey('claim'), isTrue, reason: '${c['name']}: claim');
        final claim = e['claim'];
        if (claim != null) {
          expect((claim as Map)['number'], isA<String>());
          expect(claim['invoiceId'], isA<String>());
        }
        for (final d in (c['docs'] as List? ?? const []).cast<Map>()) {
          expect(d['id'], isA<String>(), reason: '${c['name']}: doc id');
          InvoiceDoc.fromMap(d['id'] as String, d.cast<String, dynamic>());
        }
      }
    });
    test('every row is a FinTxn, and the taken-off lines are exactly the '
        'void rows with a reason', () {
      for (final c in entries) {
        final rows = [
          for (final r in (c['rows'] as List).cast<Map<String, dynamic>>())
            FinTxn.fromMap(r['id'] as String, r),
        ];
        final lines = ((c['expect'] as Map)['lines'] as List).cast<String>();
        final taken = [
          for (final t in rows)
            if (lines.contains(t.id) && takenOff(t)) t.id,
        ];
        expect(
          taken,
          ((c['expect'] as Map)['takenOff'] as List).cast<String>(),
          reason: c['name'] as String,
        );
      }
    });
    test('ledgerEntryOf finds the expected entry on every case (P1): kind, '
        'the lines in order, the shared number and the claim', () {
      expect(entries, hasLength(greaterThanOrEqualTo(20)));
      for (final c in entries) {
        final rows = [
          for (final r in (c['rows'] as List).cast<Map<String, dynamic>>())
            FinTxn.fromMap(r['id'] as String, r),
        ];
        final docs = [
          for (final d in (c['docs'] as List? ?? const []).cast<Map>())
            InvoiceDoc.fromMap(d['id'] as String, d.cast<String, dynamic>()),
        ];
        final pressed = rows.firstWhere((t) => t.id == c['pressed']);
        final want = c['expect'] as Map<String, dynamic>;
        final e = ledgerEntryOf(pressed, rows, docs);
        expect(e.kind.name, want['kind'], reason: '${c['name']}: kind');
        expect(
          e.lines.map((t) => t.id).toList(),
          (want['lines'] as List).cast<String>(),
          reason: '${c['name']}: lines, in order',
        );
        expect(e.pressed.id, pressed.id, reason: c['name'] as String);
        expect(
          e.sharedNumber,
          want['sharedNumber'],
          reason: '${c['name']}: sharedNumber',
        );
        expect(
          e.takenOffLines.map((t) => t.id).toList(),
          (want['takenOff'] as List).cast<String>(),
          reason: '${c['name']}: taken off',
        );
        final claim = want['claim'] as Map?;
        if (claim == null) {
          expect(e.invoiceClaim, isNull, reason: '${c['name']}: no claim');
          expect(e.invoiceResolved, isTrue, reason: c['name'] as String);
        } else {
          expect(e.invoiceClaim, isNotNull, reason: '${c['name']}: a claim');
          expect(
            (e.invoiceClaim!.invoiceId, e.invoiceClaim!.number),
            (claim['invoiceId'], claim['number']),
            reason: '${c['name']}: the claim',
          );
          // Found in the given documents, or not resolved: never "no
          // invoice" from a list that may not hold it (G3).
          final inDocs = docs.any(
            (d) =>
                d.id == e.invoiceClaim!.invoiceId ||
                (d.kind != 'receipt' && d.number == e.invoiceClaim!.number),
          );
          expect(
            e.invoiceResolved,
            inDocs,
            reason: '${c['name']}: resolved only from the documents given',
          );
          expect(e.invoice != null, inDocs, reason: c['name'] as String);
        }
      }
    });
    test('paidAfterVoid follows L-1 on every case (P8)', () {
      final cases = (shared['paidAfterVoid'] as List)
          .cast<Map<String, dynamic>>();
      expect(cases, hasLength(greaterThanOrEqualTo(6)));
      for (final c in cases) {
        final got = paidAfterVoid(
          paidPkr: c['paidPkr'] as num,
          amountPkr: c['amountPkr'] as num,
          booksAfterPkr: c['booksAfterPkr'] as num,
        );
        final e = c['expect'] as Map<String, dynamic>;
        expect(
          (paidPkr: got.paidPkr, loweredPkr: got.loweredPkr),
          (paidPkr: e['paidPkr'] as num, loweredPkr: e['loweredPkr'] as num),
          reason: c['name'] as String,
        );
      }
    });
  });

  group('ledgerEntryOf beyond the fixture (R-1)', () {
    FinTxn row(
      String id,
      VoucherType voucher,
      String refNo, {
      String dr = 'rent',
      String cr = 'jclear',
      String? party,
      String? invoiceId,
      String payGroup = '',
      DateTime? createdAt,
      num amountPkr = 1000,
      bool voided = false,
      String voidReason = '',
      String description = '',
      String offInvoice = '',
    }) => FinTxn(
      id: id,
      voucher: voucher,
      date: DateTime.utc(2026, 12, 15, 5),
      createdAt: createdAt ?? DateTime.utc(2026, 12, 15, 5),
      debitAccountId: dr,
      creditAccountId: cr,
      amountPkr: amountPkr,
      refNo: refNo,
      partyId: party,
      invoiceId: invoiceId,
      payGroup: payGroup,
      voided: voided,
      voidReason: voidReason,
      description: description,
      offInvoice: offInvoice,
    );

    test('a pressed line without a party (the bank side of a JV) finds the '
        'whole entry, and the entry is the same from every line', () {
      final a = row('a', VoucherType.journal, 'JV-1', party: 'agent-1');
      final b = row('b', VoucherType.journal, 'JV-1', dr: 'jclear', cr: 'bank');
      final c = row('c', VoucherType.journal, 'JV-1', dr: 'jclear', cr: 'cash');
      for (final pressed in [a, b, c]) {
        final e = ledgerEntryOf(pressed, [c, b, a], const []);
        expect(e.kind, EntryKind.journalVoucher, reason: pressed.id);
        expect(e.lines.map((t) => t.id), ['a', 'b', 'c'], reason: pressed.id);
        expect(e.pressed.id, pressed.id);
        expect(e.ref, 'JV-1');
      }
    });
    test('journal rows of one number more than ten minutes apart are two '
        'entries; nine minutes apart they are one', () {
      final t0 = DateTime.utc(2026, 8, 15, 4);
      final a = row('a', VoucherType.journal, 'JV-260815-1234', createdAt: t0);
      final b = row(
        'b',
        VoucherType.journal,
        'JV-260815-1234',
        dr: 'jclear',
        cr: 'cash',
        createdAt: t0.add(const Duration(minutes: 9)),
      );
      // The window is around the PRESSED row: 20 minutes after the first
      // row, this one is 11 minutes from the second too.
      final far = row(
        'far',
        VoucherType.journal,
        'JV-260815-1234',
        dr: 'jclear',
        cr: 'bank',
        createdAt: t0.add(const Duration(minutes: 20)),
      );
      final e = ledgerEntryOf(a, [a, b, far], const []);
      expect(e.lines.map((t) => t.id), ['a', 'b']);
      final alone = ledgerEntryOf(far, [a, b, far], const []);
      expect(alone.kind, EntryKind.single);
      expect(alone.lines.map((t) => t.id), ['far']);
      expect(alone.sharedNumber, isFalse,
          reason: 'the window kept them apart; nothing is shared');
    });
    test('a row without createdAt is grouped by the number alone', () {
      final a = row('a', VoucherType.journal, 'JV-2');
      final old = FinTxn(
        id: 'old',
        voucher: VoucherType.journal,
        date: DateTime.utc(2026, 12, 15, 5),
        debitAccountId: 'jclear',
        creditAccountId: 'bank',
        amountPkr: 1000,
        refNo: 'JV-2',
      );
      expect(old.createdAt, isNull);
      expect(ledgerEntryOf(a, [a, old], const []).lines.map((t) => t.id), [
        'a',
        'old',
      ]);
    });
    test('a -TAX, FXD- or -FX journal row is never grouped as a journal', () {
      final tax1 = row('t1', VoucherType.journal, 'MF-INV-1-TAX', party: 'c');
      final tax2 = row('t2', VoucherType.journal, 'MF-INV-1-TAX', party: 'c');
      // Two tax rows and no sale: the pressed one alone, the number shared.
      final e = ledgerEntryOf(tax1, [tax1, tax2], const []);
      expect(e.lines.map((t) => t.id), ['t1']);
      expect(e.sharedNumber, isTrue);
      final fxd = row('f', VoucherType.journal, 'FXD-MF-RCP-1-P5', party: 'c');
      final other = row('g', VoucherType.journal, 'FXD-MF-RCP-1-P5', party: 'c');
      final f = ledgerEntryOf(fxd, [fxd, other], const []);
      expect(f.kind, EntryKind.single);
      expect(f.lines.map((t) => t.id), ['f']);
    });
    test('a payment group of one share is still a vendor payment', () {
      final share = row(
        's',
        VoucherType.payment,
        'MF-VPV-1-1',
        dr: 'ap',
        cr: 'bank',
        payGroup: 'MF-VPV-1',
      );
      final e = ledgerEntryOf(share, [share], const []);
      expect(e.kind, EntryKind.vendorPayment);
      expect(e.ref, 'MF-VPV-1');
      expect(e.invoiceClaim, isNull);
    });
    test('a receipt with its exchange line, pressed on the receipt', () {
      final rcp = row(
        'r',
        VoucherType.receipt,
        'MF-RCP-261218-1002-F1',
        dr: 'bank',
        cr: 'ar',
        invoiceId: 'inv-1002',
        description: 'AUTO · Riyal receipt',
      );
      final fxd = row(
        'f',
        VoucherType.journal,
        'FXD-MF-RCP-261218-1002-F1',
        dr: 'bank',
        cr: 'fx_gain',
        invoiceId: 'inv-1002',
      );
      final stranger = row(
        'x',
        VoucherType.journal,
        'FXD-MF-RCP-261218-1002-F1',
        dr: 'bank',
        cr: 'fx_gain',
        invoiceId: 'inv-other',
      );
      final e = ledgerEntryOf(rcp, [stranger, fxd, rcp], const []);
      expect(e.kind, EntryKind.receiptWithExchange);
      expect(e.lines.map((t) => t.id), ['r', 'f']);
      expect(e.ref, 'MF-RCP-261218-1002-F1');
      expect(e.invoiceClaim?.number, 'MF-INV-261218-1002');
      expect(e.invoiceResolved, isFalse, reason: 'no documents given');
    });
    test('a combined receipt found by the description mark when its '
        'documents are not loaded, and the claim is the pressed share\'s',
        () {
      FinTxn share(String id, String inv, String invoiceId) => row(
        id,
        VoucherType.receipt,
        'MF-RCP-$inv-P1000',
        dr: 'bank',
        cr: 'ar',
        party: 'agent-1',
        invoiceId: invoiceId,
        description:
            'AUTO · Payment on MF-INV-$inv · Receipt MF-CRV-261222-000001',
      );
      final s1 = share('s1', '261222-0003', 'inv-3');
      final s2 = share('s2', '261222-0004', 'inv-4');
      final s3 = share('s3', '261222-0005', 'inv-5');
      final loner = row(
        'l',
        VoucherType.receipt,
        'MF-RCP-261222-0009-P1000',
        dr: 'bank',
        cr: 'ar',
        party: 'agent-1',
        invoiceId: 'inv-9',
        description: 'AUTO · Payment on MF-INV-261222-0009',
      );
      final e = ledgerEntryOf(s3, [loner, s1, s2, s3], const []);
      expect(e.kind, EntryKind.combinedReceipt);
      expect(e.ref, 'MF-CRV-261222-000001');
      expect(e.lines.map((t) => t.id), ['s1', 's2', 's3']);
      expect(e.invoiceClaim?.invoiceId, 'inv-5');
      expect(e.receiptLines, hasLength(3));
    });
    test('the invoice is found in the loaded documents by id, else by '
        'number; two under one number are doubled; none is unresolved', () {
      final sale = row(
        's',
        VoucherType.sale,
        'MF-INV-261202-0001',
        dr: 'ar',
        cr: 'sales',
        party: 'c1',
      );
      final byNumber = ledgerEntryOf(sale, [sale], [
        inv('MF-INV-261202-0001', id: 'inv-1'),
      ]);
      expect(byNumber.invoice?.id, 'inv-1');
      expect(byNumber.invoiceResolved, isTrue);
      final doubled = ledgerEntryOf(sale, [sale], [
        inv('MF-INV-261202-0001', id: 'inv-1a'),
        inv('MF-INV-261202-0001', id: 'inv-1b'),
      ]);
      expect(doubled.invoice, isNull);
      expect(doubled.invoiceDoubled, isTrue);
      expect(doubled.invoiceResolved, isTrue);
      final withId = row(
        's',
        VoucherType.sale,
        'MF-INV-261202-0001',
        dr: 'ar',
        cr: 'sales',
        party: 'c1',
        invoiceId: 'inv-1b',
      );
      final byId = ledgerEntryOf(withId, [withId], [
        inv('MF-INV-261202-0001', id: 'inv-1a'),
        inv('MF-INV-261202-0001', id: 'inv-1b'),
      ]);
      expect(byId.invoice?.id, 'inv-1b', reason: 'the id decides');
      final unresolved = ledgerEntryOf(withId, [withId], [
        inv('MF-INV-261202-0001', id: 'inv-1a'),
      ]);
      expect(unresolved.invoiceResolved, isFalse,
          reason: 'another document with the number is not this invoice');
      expect(unresolved.claimsUnreadInvoice, isTrue);
      final none = ledgerEntryOf(sale, [sale], const []);
      expect(none.invoiceResolved, isFalse);
      expect(none.claimsUnreadInvoice, isTrue);
    });
  });

  group('entryInvoiceOf (R-2, P3)', () {
    FinTxn line(
      VoucherType voucher,
      String refNo, {
      String? invoiceId,
      String offInvoice = '',
      String description = '',
    }) => FinTxn(
      id: 'x',
      voucher: voucher,
      date: DateTime(2026, 12, 15),
      debitAccountId: 'bank',
      creditAccountId: 'ar',
      amountPkr: 1000,
      refNo: refNo,
      invoiceId: invoiceId,
      offInvoice: offInvoice,
      description: description,
    );
    test('by invoiceId first, with the number the rows name', () {
      final c = entryInvoiceOf([
        line(VoucherType.sale, 'MF-INV-261202-0001', invoiceId: 'inv-1'),
        line(VoucherType.journal, 'MF-INV-261202-0001-TAX', invoiceId: 'inv-1'),
      ]);
      expect(c?.basis, ClaimBasis.invoiceId);
      expect((c?.invoiceId, c?.number), ('inv-1', 'MF-INV-261202-0001'));
      expect(c?.receiptNumber, '');
    });
    test('by the base number: -TAX, -ADV, -REFUND and -COST- stripped', () {
      for (final (ref, voucher) in [
        ('MF-INV-261202-0001-TAX', VoucherType.journal),
        ('MF-INV-261202-0001-ADV', VoucherType.receipt),
        ('MF-INV-261202-0001-REFUND', VoucherType.payment),
        ('MF-INV-261202-0001-COST-2', VoucherType.bill),
        ('MF-INV-261202-0001-COST-2-REV', VoucherType.journal),
        ('MF-INV-B2B-261202-0001', VoucherType.sale),
      ]) {
        final c = entryInvoiceOf([line(voucher, ref)]);
        expect(c?.basis, ClaimBasis.baseNumber, reason: ref);
        expect(c?.number, entryBaseRef(ref), reason: ref);
        expect(c?.invoiceId, '', reason: ref);
      }
      expect(entryInvoiceOf([line(VoucherType.receipt, 'MF-INV-1-ADV')])
          ?.receiptNumber, '', reason: 'an advance has no receipt document');
    });
    test("a receipt's document names the invoice in relatedNumber", () {
      const receipt = 'MF-RCP-261201-0002-P40000';
      final c = entryInvoiceOf(
        [line(VoucherType.receipt, receipt)],
        receiptDoc: inv(
          receipt,
          id: receipt,
          kind: 'receipt',
          relatedNumber: 'MF-INV-261201-0009',
        ),
      );
      expect(c?.basis, ClaimBasis.receiptDocument);
      expect(c?.number, 'MF-INV-261201-0009');
      expect(c?.receiptNumber, receipt);
    });
    test('the RCP to INV guess, widened to the -F<n> settle numbers', () {
      for (final (receipt, invoice) in [
        ('MF-RCP-261201-0002-P40000', 'MF-INV-261201-0002'),
        ('MF-RCP-261201-0002-P40000-2', 'MF-INV-261201-0002'),
        ('MF-RCP-261201-0002-P40000.5-13', 'MF-INV-261201-0002'),
        ('MF-RCP-261218-1002-F1', 'MF-INV-261218-1002'),
        ('MF-RCP-261218-1002-F12', 'MF-INV-261218-1002'),
        ('MF-RCP-261218-1002', 'MF-INV-261218-1002'),
        ('MF-RCP-B2B-261219-0001-P5-2', 'MF-INV-B2B-261219-0001'),
      ]) {
        expect(invoiceNumberFromReceipt(receipt), invoice, reason: receipt);
        final c = entryInvoiceOf([line(VoucherType.receipt, receipt)]);
        expect(c?.basis, ClaimBasis.receiptNumberGuess, reason: receipt);
        expect(c?.number, invoice, reason: receipt);
        expect(c?.receiptNumber, receipt, reason: receipt);
      }
    });
    test('a hand receipt that mentions an invoice claims nothing; a '
        'journal, a payment group and a statement exchange line too', () {
      expect(
        entryInvoiceOf([
          line(
            VoucherType.receipt,
            'MF-VCH-261220-000077',
            description: 'Deposit for MF-INV-261219-0001',
          ),
        ]),
        isNull,
      );
      expect(entryInvoiceOf([line(VoucherType.journal, 'JV-261215-000001')]),
          isNull);
      expect(
        entryInvoiceOf([line(VoucherType.payment, 'MF-VPV-261220-000005-1')]),
        isNull,
      );
      expect(
        entryInvoiceOf([
          line(VoucherType.journal, 'FXD-Sample-Agency-2026-11-2026-12'),
        ]),
        isNull,
      );
    });
    test('money on account (offInvoice) claims nothing, whatever its number',
        () {
      expect(
        entryInvoiceOf([
          line(
            VoucherType.receipt,
            'MF-RCP-261210-0005-ACC',
            offInvoice: 'MF-INV-261210-0005',
          ),
        ]),
        isNull,
      );
    });
    test('the number shapes', () {
      expect(looksLikeInvoiceNumber('MF-INV-261202-0001'), isTrue);
      expect(looksLikeInvoiceNumber('MF-INV-B2B-261219-0001'), isTrue);
      expect(looksLikeInvoiceNumber('MF-VCH-261220-000077'), isFalse);
      expect(looksLikeInvoiceNumber('MF-CRV-261222-000001'), isFalse);
      expect(looksLikeInvoiceNumber('JV-261215-000001'), isFalse);
      expect(looksLikeReceiptNumber('MF-RCP-261201-0002-P40000'), isTrue);
      expect(looksLikeReceiptNumber('MF-VCH-261220-000077'), isFalse);
    });
  });

  group('paidAfterVoid (L-1)', () {
    test('the normal case is Paid minus the receipt', () {
      expect(
        paidAfterVoid(paidPkr: 100000, amountPkr: 40000, booksAfterPkr: 60000),
        (paidPkr: 60000, loweredPkr: 40000),
      );
    });
    test('Paid never goes below zero or above what it was', () {
      final r = paidAfterVoid(
        paidPkr: 30000,
        amountPkr: 40000,
        booksAfterPkr: 0,
      );
      expect(r, (paidPkr: 0, loweredPkr: 30000));
      final s = paidAfterVoid(
        paidPkr: 30000,
        amountPkr: 40000,
        booksAfterPkr: 90000,
      );
      expect(s, (paidPkr: 30000, loweredPkr: 0));
    });
  });

  group('corrections (P9)', () {
    test('correctionRef gives -C1, then -C2 on correcting the copy', () {
      expect(
        correctionRef('MF-VCH-261220-000077', const []),
        'MF-VCH-261220-000077-C1',
      );
      expect(
        correctionRef('MF-VCH-261220-000077-C1', const [
          'MF-VCH-261220-000077',
          'MF-VCH-261220-000077-C1',
        ]),
        'MF-VCH-261220-000077-C2',
      );
      expect(
        correctionRef('MF-VCH-261220-000077', const [
          'MF-VCH-261220-000077-C3',
          'MF-VCH-261220-000078-C9',
        ]),
        'MF-VCH-261220-000077-C4',
        reason: 'one more than the highest used on this base only',
      );
      expect(correctionRef('', const []), startsWith('MF-VCH-'));
    });
    test('correctionDocId, correctionOf and correctedBy', () {
      expect(correctionDocId('abc'), 'corr_abc');
      expect(
        correctionOf(txn(refNo: 'MF-VCH-261220-000077-C1')),
        'MF-VCH-261220-000077',
      );
      expect(
        correctionOf(txn(refNo: 'MF-VCH-261220-000077-C2')),
        'MF-VCH-261220-000077-C1',
      );
      expect(correctionOf(txn(refNo: 'MF-VCH-261220-000077')), isNull);
      expect(
        correctedBy(
          txn(voided: true, voidReason: 'Corrected by MF-VCH-261220-000077-C1'),
        ),
        'MF-VCH-261220-000077-C1',
      );
      expect(
        correctedBy(txn(voided: true, voidReason: 'tax reduced to zero')),
        isNull,
      );
      expect(EntryWords.correctedByReason('X-C1'), 'Corrected by X-C1');
    });
    test('the amount decides between details and a correction (G6)', () {
      final rupees = txn(amountPkr: 6000.5);
      expect(amountChanged(rupees, 6000.5), isFalse);
      expect(amountChanged(rupees, 6000.50), isFalse);
      expect(amountChanged(rupees, 6001), isTrue);
      expect(entrySaveOf(rupees, 6000.5), EntrySave.details);
      expect(entrySaveOf(rupees, 7000), EntrySave.correct);
      final riyals = txn(
        amountPkr: 7315,
        currency: 'SAR',
        fxRate: 77,
        amountFx: 95,
      );
      expect(amountChanged(riyals, 95), isFalse, reason: 'typed in SAR');
      expect(amountChanged(riyals, 100), isTrue);
    });
    test('entryBaseRef strips the invoice-line suffixes (R-2)', () {
      expect(entryBaseRef('MF-INV-261202-0001-TAX'), 'MF-INV-261202-0001');
      expect(entryBaseRef('MF-INV-261202-0001-ADV'), 'MF-INV-261202-0001');
      expect(entryBaseRef('MF-INV-261202-0001-REFUND'), 'MF-INV-261202-0001');
      expect(entryBaseRef('MF-INV-261202-0001-COST-2'), 'MF-INV-261202-0001');
      expect(
        entryBaseRef('MF-INV-261202-0001-COST-2-REV'),
        'MF-INV-261202-0001',
      );
      expect(entryBaseRef('MF-VCH-261220-000077'), 'MF-VCH-261220-000077');
    });
  });

  group('entryBalance (C-3)', () {
    LedgerEntry jv(List<FinTxn> lines) => LedgerEntry(
      kind: EntryKind.journalVoucher,
      ref: 'JV-261215-000001',
      pressed: lines.first,
      lines: lines,
    );
    final a = txn(id: 'a', dr: 'rent', cr: 'jclear');
    final b = txn(id: 'b', dr: 'jclear', cr: 'bank');
    test('a 2-line journal balances', () {
      final r = entryBalance(jv([a, b]));
      expect(r.balances, isTrue);
      expect((r.debit, r.credit), (50000, 50000));
    });
    test('1 of 2 lines voided by a person is out of balance, in words', () {
      final r = entryBalance(
        jv([a, txn(id: 'b', dr: 'jclear', cr: 'bank', voided: true)]),
      );
      expect(r.balances, isFalse);
      expect(r.why, 'Out of balance: 1 of 2 lines is void');
    });
    test('a wholly voided journal is void as a whole, not out of balance', () {
      final r = entryBalance(
        jv([
          txn(id: 'a', voided: true),
          txn(id: 'b', dr: 'jclear', cr: 'bank', voided: true),
        ]),
      );
      expect(r.balances, isTrue);
    });
    test('a sale whose tax the system took off balances', () {
      final sale = txn(
        id: 's',
        voucher: VoucherType.sale,
        refNo: 'MF-INV-261210-0006',
        dr: 'ar',
        cr: 'sales',
        amountPkr: 60000,
      );
      final tax = txn(
        id: 'tax',
        refNo: 'MF-INV-261210-0006-TAX',
        dr: 'sales',
        cr: 'taxes_payable',
        amountPkr: 3000,
        voided: true,
        voidReason: 'tax on MF-INV-261210-0006 reduced to zero',
      );
      final e = LedgerEntry(
        kind: EntryKind.saleWithTax,
        ref: 'MF-INV-261210-0006',
        pressed: sale,
        lines: [sale, tax],
      );
      expect(entryBalance(e).balances, isTrue);
      expect(e.takenOffLines.map((t) => t.id), ['tax']);
      expect(e.personVoided, isEmpty);
      expect(e.halfVoided, isFalse);
      expect(entryAmountPkr(e), 60000);
    });
    test('the entry amount of a journal is its debit total', () {
      expect(entryAmountPkr(jv([a, b])), 50000);
    });
  });

  group('withInvoice (C-2 step 2)', () {
    test('marks the claim resolved and sees a cancelled invoice', () {
      final e = LedgerEntry(
        kind: EntryKind.single,
        ref: 'MF-INV-261202-0001',
        pressed: txn(voucher: VoucherType.sale, refNo: 'MF-INV-261202-0001'),
        lines: [txn(voucher: VoucherType.sale, refNo: 'MF-INV-261202-0001')],
        invoiceClaim: const InvoiceClaim(
          basis: ClaimBasis.baseNumber,
          number: 'MF-INV-261202-0001',
        ),
        invoiceResolved: false,
      );
      expect(e.claimsUnreadInvoice, isTrue);
      final read = withInvoice(
        e,
        inv('MF-INV-261202-0001', status: 'cancelled'),
      );
      expect(read.invoiceResolved, isTrue);
      expect(read.cancelledInvoice, isTrue);
      expect(read.claimsUnreadInvoice, isFalse);
      final gone = withInvoice(e, null);
      expect(gone.invoiceResolved, isTrue);
      expect(gone.invoice, isNull);
    });
  });

  group('resolveEntryInvoice with a fake reader (P3, OVERLAP C1)', () {
    const number = 'MF-INV-261201-0002';
    test('by id first', () async {
      final reader = _FakeReader([inv(number, id: 'inv-2')]);
      final r = await resolveEntryInvoice(
        const InvoiceClaim(
          basis: ClaimBasis.invoiceId,
          invoiceId: 'inv-2',
          number: number,
        ),
        reader,
      );
      expect(r.found, isTrue);
      expect(r.invoice?.id, 'inv-2');
      expect(reader.reads, ['id:inv-2']);
    });
    test('by number when there is no id, one document', () async {
      final reader = _FakeReader([inv(number, id: 'inv-2')]);
      final r = await resolveEntryInvoice(
        const InvoiceClaim(basis: ClaimBasis.baseNumber, number: number),
        reader,
      );
      expect(r.invoice?.id, 'inv-2');
      expect(r.doubled, isFalse);
    });
    test('two documents under one number: doubled, no guess', () async {
      final reader = _FakeReader([
        inv(number, id: 'inv-2a'),
        inv(number, id: 'inv-2b'),
      ]);
      final r = await resolveEntryInvoice(
        const InvoiceClaim(basis: ClaimBasis.baseNumber, number: number),
        reader,
      );
      expect(r.found, isFalse);
      expect(r.doubled, isTrue);
    });
    test("a receipt's document names the invoice in relatedNumber", () async {
      const receipt = 'MF-RCP-261201-0002-P40000';
      final reader = _FakeReader([
        inv(receipt, id: receipt, kind: 'receipt', relatedNumber: number),
        inv(number, id: 'inv-2'),
      ]);
      final r = await resolveEntryInvoice(
        const InvoiceClaim(
          basis: ClaimBasis.receiptDocument,
          number: '',
          receiptNumber: receipt,
        ),
        reader,
      );
      expect(r.invoice?.id, 'inv-2');
      expect(r.receiptDoc?.number, receipt);
    });
    test('a deleted invoice is no invoice', () async {
      final reader = _FakeReader(const []);
      final r = await resolveEntryInvoice(
        const InvoiceClaim(
          basis: ClaimBasis.invoiceId,
          invoiceId: 'gone',
          number: number,
        ),
        reader,
      );
      expect(r.found, isFalse);
      expect(r.failed, isFalse);
      expect(r.doubled, isFalse);
    });
    test('a failed read is failed, never a guess', () async {
      final reader = _FakeReader([inv(number, id: 'inv-2')], fail: true);
      final r = await resolveEntryInvoice(
        const InvoiceClaim(basis: ClaimBasis.baseNumber, number: number),
        reader,
      );
      expect(r.failed, isTrue);
      expect(r.found, isFalse);
    });
  });

  group('EntryWords (P14)', () {
    const ref = 'JV-261215-000001';
    const invoice = 'MF-INV-261201-0002';
    final rendered = <String>[
      EntryWords.voidTitle(ref),
      EntryWords.voidOneLine(150000),
      EntryWords.line('Dr', 'Office Rent', 150000, party: 'Sample Agency'),
      EntryWords.voidWhole(2, [EntryWords.line('Dr', 'Rent', 150000)]),
      EntryWords.voidRemaining(1, 3, ref, const ['• Cr Bank Rs 150,000']),
      EntryWords.voidAllButton(10),
      EntryWords.voidRemainingButton(1),
      EntryWords.voidRemainingButton(2),
      EntryWords.reconciledVoid(ref),
      EntryWords.waitingVoid(ref),
      EntryWords.receiptVoid(
        invoice: invoice,
        paidPkr: 150000,
        newPaidPkr: 110000,
        balancePkr: 40000,
      ),
      EntryWords.receiptVoidPaidStays(invoice, 150000),
      EntryWords.withExchangeLine('FXD-MF-RCP-261218-1002-F1'),
      EntryWords.receiptVoided('MF-RCP-261201-0002-P40000', invoice, 150000),
      EntryWords.combinedTitle('MF-CRV-261222-000001'),
      EntryWords.shareLine(invoice, 150000, 100000),
      EntryWords.combinedVoid(3, [
        EntryWords.shareLine(invoice, 150000, 100000),
      ]),
      EntryWords.shareVoidedBefore('MF-RCP-261222-0003-P50000', invoice),
      EntryWords.combinedTooMany('MF-CRV-261222-000001', 30, const [
        'MF-INV-1',
      ]),
      EntryWords.cannotVoidHereTitle('$invoice-ADV'),
      EntryWords.advanceRefused(invoice),
      EntryWords.advanceAppliedExtra(invoice),
      EntryWords.permissionRefused(invoice),
      EntryWords.twoInvoices(invoice, ref),
      EntryWords.twoInvoicesEdit(invoice),
      EntryWords.invoiceUnreadable(invoice),
      EntryWords.sharedNumber,
      EntryWords.tooManyLines(30),
      EntryWords.closedMonthTitle('November 2026'),
      EntryWords.closedMonth(
        'November 2026',
        ref,
        EntryWords.verb(EntryAction.voidEntry),
      ),
      EntryWords.newDateClosed('November 2026'),
      EntryWords.disagreesWithRate(
        ref: ref,
        currency: 'SAR',
        amountFx: 1000,
        fxRate: 75,
        impliedPkr: 75000,
        amountPkr: 150000,
      ),
      EntryWords.changedWhileOpen(ref),
      EntryWords.paidFloor(
        ref: ref,
        invoice: invoice,
        appliedPkr: 150000,
        afterPkr: 100000,
      ),
      EntryWords.denied,
      EntryWords.approveTitle(ref),
      EntryWords.approveAllButton(2),
      EntryWords.approveOneLine('Journal', 150000),
      EntryWords.approveWhole(2, EntryKind.journalVoucher, 150000),
      EntryWords.approveHalfVoided(1, 2, ref),
      EntryWords.unvoidTitle(ref),
      EntryWords.unvoidAllButton(2),
      EntryWords.unvoidOneLine(150000),
      EntryWords.unvoidWhole(2),
      EntryWords.unvoidReceiptPaid(invoice, 110000, 150000),
      EntryWords.unvoidPaidNotLowered(invoice, 150000),
      EntryWords.unvoidBeforeTracking(invoice),
      EntryWords.unvoidWouldPassTotal(
        invoice: invoice,
        paidPkr: 150000,
        totalPkr: 150000,
        ref: ref,
        wouldBePkr: 190000,
      ),
      EntryWords.hiddenCancelled('sale', invoice),
      EntryWords.hiddenReplacedBill('Posted entry edited: rate'),
      EntryWords.hiddenCorrected('$ref-C1'),
      EntryWords.hiddenAutomatic('tax on $invoice reduced to zero'),
      EntryWords.editTitle(ref),
      EntryWords.wholeVoucherBox(ref, 2, EntryKind.journalVoucher),
      EntryWords.wholeVoucherBox(
        'MF-VPV-261220-000005',
        3,
        EntryKind.vendorPayment,
      ),
      EntryWords.narrationSaved(ref),
      EntryWords.costPointer('$invoice-COST-1', invoice),
      EntryWords.linesUnread(ref),
      EntryWords.editIntro(ref, '$ref-C1'),
      EntryWords.amountLabel('SAR'),
      EntryWords.rateKept('SAR', 77, 95, 7315),
      EntryWords.reconciledCorrect(ref),
      EntryWords.saved(ref),
      EntryWords.corrected(ref, '$ref-C1'),
      EntryWords.alreadyCorrected(ref, '$ref-C1'),
      EntryWords.correctionNarration(ref, 'Hotel deposit'),
      EntryWords.outOfBalanceVoid(1, 2),
      EntryWords.outOfBalanceVoid(2, 3),
      EntryWords.outOfBalance(150000, 100000),
      EntryWords.voidedBy('accounts', DateTime(2026, 12, 16)),
      EntryWords.reason('tax reduced to zero'),
      EntryWords.voidReceiptHeading,
      EntryWords.voidReceiptNote,
      EntryWords.activityVoided(ref, 2, 150000),
      EntryWords.activityUnvoided(ref, 2),
      EntryWords.activityApproved(ref, 1),
      EntryWords.activityEdited(ref, 'date and narration'),
      EntryWords.activityCorrected(ref, '$ref-C1', 150000, 100000),
      EntryWords.fromStatementOf('Sample Agency'),
      EntryWords.fromGeneralLedger,
    ];
    test('every sentence renders, with no arrow glyph and no empty slot', () {
      for (final s in rendered) {
        expect(s, isNotEmpty);
        expect(s.contains('\u2192'), isFalse, reason: s);
        expect(s.contains('null'), isFalse, reason: s);
      }
    });
    test('amounts read "Rs 150,000"', () {
      final withMoney = rendered.where((s) => s.contains('150000'));
      expect(withMoney, isEmpty, reason: 'an amount without separators');
      expect(
        rendered.where((s) => s.contains('Rs 150,000')).length,
        greaterThan(15),
      );
      expect(EntryWords.rs(6000.5), 'Rs 6,000.50');
    });
    test('the sentences the lead fixed on 23 Dec', () {
      expect(
        EntryWords.tooManyLines(30),
        'This entry has 30 lines; up to $kEntryVoidMaxLines can be voided '
        'at once today. Ask the CEO.',
      );
      expect(
        EntryWords.unvoidBeforeTracking(invoice),
        'Paid on $invoice was not changed: this receipt was voided before '
        "the books tracked it. Check the invoice's Paid by hand.",
      );
      expect(
        EntryWords.permissionRefused(invoice),
        contains('Accounts Manager'),
      );
      expect(
        EntryWords.closedMonth('November 2026', ref, 'voided'),
        'November 2026 is closed, so $ref cannot be voided. Ask the CEO to '
        'reopen the month. Nothing was changed.',
      );
      expect(EntryWords.voidAllButton(10), 'Void all 10 lines');
      expect(EntryWords.voidRemainingButton(1), 'Void the remaining 1 line');
      expect(
        EntryWords.outOfBalanceVoid(1, 2),
        'Out of balance: 1 of 2 lines is void',
      );
      expect(EntryWords.verb(EntryAction.unvoidEntry), 'un-voided');
      expect(EntryWords.verb(EntryAction.correct), 'changed');
    });
    test('the size guard is a named constant the words use', () {
      expect(kEntryVoidMaxLines, greaterThanOrEqualTo(2));
      expect(kJournalEntryWindow, const Duration(minutes: 10));
      expect(kCombinedReceiptMark, '· Receipt MF-CRV-');
      expect(addressLocalPart('accounts@example.test'), 'accounts');
      expect(addressLocalPart('accounts'), 'accounts');
    });
  });
}
