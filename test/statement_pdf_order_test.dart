// Release 3 (P12): the statement paper's running balances follow the display
// order of the entries — the date, then the moment of posting, a sale before
// its receipt, then the id; a waiting or voided entry moves nothing — and the
// balances are read back from the rendered PDF with pdftotext (skipped where
// it is not installed), not taken from the fixture's arithmetic.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/finance_providers.dart'
    show isLiveTxn, kAccountsReceivableId, partySignedAmount;
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/features/admin/ledger_entry_actions.dart'
    show entryDisplayOrder;

const _agent = Party(
  id: 'a1',
  name: 'Sample Agency',
  type: 'agent',
  code: 'AG-0001',
);

FinTxn _t(
  String id,
  VoucherType v,
  num pkr, {
  DateTime? created,
  bool approved = true,
  bool voided = false,
}) => FinTxn(
  id: id,
  voucher: v,
  date: DateTime(2026, 12, 20),
  debitAccountId: v == VoucherType.sale ? kAccountsReceivableId : 'bank_ubl',
  creditAccountId: v == VoucherType.sale
      ? 'sales_visas'
      : kAccountsReceivableId,
  amountPkr: pkr,
  partyId: 'a1',
  refNo: 'REF-$id',
  description: 'Entry $id',
  createdAt: created,
  approved: approved,
  voided: voided,
);

/// The words of the paper, or null where pdftotext is missing.
String? _paper(List<int> bytes) {
  final f = File(
    '${Directory.systemTemp.path}/mf-statement-order-'
    '${DateTime.now().microsecondsSinceEpoch}.pdf',
  )..writeAsBytesSync(bytes);
  try {
    final r = Process.runSync('pdftotext', ['-raw', f.path, '-']);
    return r.exitCode == 0
        ? '${r.stdout}'.replaceAll(RegExp(r'\s+'), ' ')
        : null;
  } catch (_) {
    return null;
  } finally {
    f.deleteSync();
  }
}

void main() {
  test('the running balances on the paper follow the display order of the '
      'entries of one day', () async {
    final second = DateTime(2026, 12, 20, 10, 0, 5);
    // Listed out of order on purpose: a receipt first, a waiting one, the
    // sale of the same second, a voided sale, an earlier sale, another
    // receipt of that second, and one with no posting moment at all.
    final ledger = [
      _t('r2', VoucherType.receipt, 30000, created: second),
      _t(
        'w1',
        VoucherType.receipt,
        20000,
        created: DateTime(2026, 12, 20, 9),
        approved: false,
      ),
      _t('s1', VoucherType.sale, 50000, created: second),
      _t(
        'v1',
        VoucherType.sale,
        9000,
        created: DateTime(2026, 12, 20, 8),
        voided: true,
      ),
      _t('p0', VoucherType.sale, 7000, created: DateTime(2026, 12, 20, 9, 59)),
      _t('r3', VoucherType.receipt, 3000, created: second),
      _t('n9', VoucherType.sale, 1000),
    ];
    final ordered = entryDisplayOrder(ledger.where(isLiveTxn));
    expect(ordered.map((t) => t.id), ['p0', 's1', 'r2', 'r3', 'n9']);
    num balance = 0;
    final lines = [
      for (final t in ordered)
        StatementLine(
          date: t.date,
          voucherLabel: t.voucher.label,
          ref: t.refNo,
          details: t.description,
          debit: partySignedAmount(_agent, t) > 0 ? t.amountPkr : 0,
          credit: partySignedAmount(_agent, t) < 0 ? t.amountPkr : 0,
          balance: balance += partySignedAmount(_agent, t),
        ),
    ];
    final pdf = await buildPartyStatementPdfBytes(
      party: _agent,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
      scopeLabel: 'All services',
      opening: 0,
      aging: const [0, 0, 0, 0],
      lines: lines,
    );
    final text = _paper(pdf);
    if (text == null) return markTestSkipped('pdftotext is not installed');
    // The paper's "Balance" label is letter-spaced, so pdftotext reads it
    // as "B a l a n c e"; the figure stands right after it.
    final printed = [
      for (final m in RegExp(
        r'B\s?a\s?l\s?a\s?n\s?c\s?e Rs ([0-9,]+|\([0-9,]+\))',
      ).allMatches(text))
        m.group(1)!,
    ];
    // By hand: 7,000 › 57,000 › 27,000 › 24,000 › 25,000. The waiting and
    // the voided entries never appear.
    expect(
      printed,
      containsAllInOrder(['7,000', '57,000', '27,000', '24,000', '25,000']),
    );
    expect(text, isNot(contains('REF-w1')));
    expect(text, isNot(contains('REF-v1')));
    expect(text, contains('REF-p0'));
    expect(
      text.indexOf('REF-s1'),
      lessThan(text.indexOf('REF-r2')),
      reason: 'the sale of the second before its receipt',
    );
    expect(text.indexOf('REF-r2'), lessThan(text.indexOf('REF-r3')));
    expect(
      text.indexOf('REF-r3'),
      lessThan(text.indexOf('REF-n9')),
      reason: 'no posting moment: last',
    );
  });
}
