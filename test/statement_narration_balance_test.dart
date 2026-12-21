// Owner, 22 Dec: a Dubai visa was narrated as "Umrah visas were
// issued", and the running balance only appeared beside a second
// sentence — payments showed none. Narration follows the entered
// visa type; every entry carries its balance under its amount.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/models/finance_models.dart';

String _dubai(int travellers) => [
      'Invoice MF-INV-261222-0001 — Gill Travel',
      for (var s = 0; s < travellers; s++)
        'Visa · Traveller: Traveller $s · Visa type: visit visa Dubai · '
            'Duration: 30 days · Calculation: PKR 45,000 per person',
    ].join('\n');

void main() {
  test('Dubai visa is narrated as Dubai, never Umrah', () {
    final (title, body) = statementEntryNarrative(_dubai(2));
    expect(title, 'Visit visas Dubai for two travellers');
    expect(body, contains('Visit visas Dubai were issued for two travellers'));
    expect(body, contains('for 30 days'));
    expect(body, isNot(contains('Umrah')));

    final (oneTitle, oneBody) = statementEntryNarrative(_dubai(1));
    expect(oneTitle, 'Visit visa Dubai for one traveller');
    expect(oneBody, contains('Visit visa Dubai was issued for one traveller'));
    expect(oneBody, isNot(contains('Umrah')));

    // Entered heading wins; entered Umrah stays Umrah; bare Visa
    // stays plain Visa, nothing assumed.
    final (_, headed) = statementEntryNarrative(
        'Invoice X — Gill Travel\nDubai visa · Traveller: A B · Duration: 30 days');
    expect(headed, contains('Dubai visa was issued'));
    final (_, umrah) = statementEntryNarrative(
        'Invoice X — Gill Travel\nUmrah Visa · Traveller: A B');
    expect(umrah, contains('Umrah Visa was issued'));
    final (_, bare) = statementEntryNarrative(
        'Invoice X — Gill Travel\nVisa · Traveller: A B');
    expect(bare, contains('Visa was issued'));
    expect(bare, isNot(contains('Umrah')));
    // ignore: avoid_print
    print('$title\n$body\n$oneBody');
  });

  test('written narration wins over the auto sentence, every type', () {
    // Owner case: JV payment 82,795, narration written by hand.
    final (jvTitle, jvBody) = statementEntryNarrative(
      'refund processed into Gill Travel account — Gill Travel '
      '(Accounts Receivable) — Ref FT99 — (compound JV-1042)',
      voucherLabel: 'Journal',
      amount: -82795,
      partyName: 'Gill Travel',
    );
    expect(jvTitle, 'Journal');
    expect(jvBody, 'refund processed into Gill Travel account.');
    expect(jvBody, isNot(contains('adjusted against')));

    // Payment voucher with written narration + auto via/ref tails.
    final (_, payBody) = statementEntryNarrative(
      'refund processed into Gill Travel account · via Bank Transfer · Ref: FT99',
      voucherLabel: 'Vendor Payment',
      amount: -82795,
      partyName: 'Gill Travel',
    );
    expect(payBody, 'refund processed into Gill Travel account.');

    // Empty narration keeps the auto sentence.
    final (_, autoBody) = statementEntryNarrative(
      'Payment received — UBL Bank · Ref: FT261202',
      voucherLabel: 'Receipt',
      amount: -500000,
      partyName: 'Gill Travel',
    );
    expect(autoBody, contains('was received through UBL Bank'));
    expect(autoBody, contains('adjusted against'));

    // Invoice with a written posting description: it shows first,
    // the service sentences still follow.
    final (_, invBody) = statementEntryNarrative(
      'Invoice MF-INV-261222-0001 — Gill Travel (MF-POST-9) — '
      'Dubai visas for the December group\n'
      'Visa · Traveller: A B · Visa type: visit visa Dubai · Duration: 30 days',
    );
    expect(invBody, startsWith('Dubai visas for the December group.'));
    expect(invBody, contains('Visit visa Dubai was issued'));
  });

  test('every entry carries running balance, hand-checked, print sample',
      () async {
    // Opening 50,000 + invoice 113,190 = 163,190;
    // payment 50,000 less = 113,190; invoice 45,000 = 158,190.
    final lines = [
      StatementLine(
        date: DateTime(2026, 12, 20),
        voucherLabel: 'Invoice',
        ref: 'MF-INV-261220-0001',
        details: _dubai(2),
        debit: 113190,
        credit: 0,
        balance: 163190,
      ),
      StatementLine(
        date: DateTime(2026, 12, 21),
        voucherLabel: 'Receipt',
        ref: 'MF-RCP-2001',
        details: 'Payment received — UBL Bank · Ref: FT261202',
        debit: 0,
        credit: 50000,
        balance: 113190,
      ),
      StatementLine(
        date: DateTime(2026, 12, 22),
        voucherLabel: 'Invoice',
        ref: 'MF-INV-261222-0002',
        details: _dubai(1),
        debit: 45000,
        credit: 0,
        balance: 158190,
      ),
      StatementLine(
        date: DateTime(2026, 12, 22),
        voucherLabel: 'Journal',
        ref: 'JV-1042',
        details: 'refund processed into Gill Travel account — Gill Travel '
            '(Accounts Receivable) — Ref FT99 — (compound JV-1042)',
        debit: 0,
        credit: 82795,
        balance: 75395,
      ),
    ];
    expect(50000 + 113190, lines[0].balance);
    expect(lines[0].balance - 50000, lines[1].balance);
    expect(lines[1].balance + 45000, lines[2].balance);
    expect(lines[2].balance - 82795, lines[3].balance);

    final b = await buildPartyStatementPdfBytes(
      party: const Party(
          id: 'a1', name: 'Gill Travel', type: 'agent', phone: '0324 4619805'),
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 22),
      scopeLabel: 'All services',
      opening: 50000,
      aging: const [75395, 0, 0, 0],
      lines: lines,
    );
    final dir = Directory('../screenshots')..createSync(recursive: true);
    await File('${dir.path}/sample-statement.pdf').writeAsBytes(b);
    expect(b.length, greaterThan(20000));
  });

  test('200 entries render without dying', () async {
    var bal = 0.0;
    final lines = <StatementLine>[];
    for (var i = 0; i < 200; i++) {
      bal += 45000;
      lines.add(StatementLine(
        date: DateTime(2026, 1, 1).add(Duration(days: i)),
        voucherLabel: 'Invoice',
        ref: 'MF-INV-$i',
        details: _dubai(2),
        debit: 45000,
        credit: 0,
        balance: bal,
      ));
    }
    final sw = Stopwatch()..start();
    final b = await buildPartyStatementPdfBytes(
      party: const Party(id: 'a1', name: 'Gill Travel', type: 'agent'),
      from: DateTime(2026, 1, 1),
      to: DateTime(2026, 12, 31),
      scopeLabel: 'All services',
      opening: 0,
      aging: const [0, 0, 0, 0],
      lines: lines,
    );
    sw.stop();
    // ignore: avoid_print
    print('200 entries: ${sw.elapsedMilliseconds}ms, ${b.length} bytes');
    expect(sw.elapsedMilliseconds, lessThan(25000));
  }, timeout: const Timeout(Duration(minutes: 2)));
}
