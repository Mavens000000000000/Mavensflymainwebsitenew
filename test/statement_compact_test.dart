// Owner, 21 Dec: agent statement sent to a client was a mess —
// every traveller repeated with passport/gender/DOB/calculation,
// dozens of pages. Compact: one entry one block, each service one
// short clear line, names grouped, hotel check-in/out kept.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/statement_pdf.dart';
import 'package:mavensfly/data/models/finance_models.dart';

import 'support/test_output.dart';

String _invoice(int i) => [
      'Invoice MF-INV-2612${10 + i % 20}-${1000 + i} — Gill Travel',
      for (var s = 0; s < 10; s++)
        'Umrah Visa · Traveller: Muhammad Ahmad$s · Passport: AB${100000 + s} · '
            'Gender: Male · DOB: 01 Jan 1990 · Nationality: Pakistani · '
            'Calculation: SAR 470 per person × 3 persons = SAR 1,410 at 77 = PKR 108,570',
      'Hotel · Details: Badar Al Maasa, Makkah · Room type: Double sharing · '
          'Check-in: 24 Dec 2026 · Check-out: 28 Dec 2026 · Nights: 4 · '
          'Travellers: 4 persons · Calculation: PKR 2,500 per person × 4 persons × 4 nights = PKR 40,000',
      'Hotel · Details: Dar Al Eiman, Madinah · Room type: Triple sharing · '
          'Check-in: 28 Dec 2026 · Check-out: 31 Dec 2026 · Nights: 3 · '
          'Travellers: 4 persons',
      'Air ticket · Passenger: Muhammad Ahmad0 · Airline: Airblue (PA) · '
          'Route: Lahore → Jeddah · Departure date: 23 Dec 2026 · Flight number: PA470',
      'Transport · Vehicle type: GMC Yukon · Route: Jeddah Airport → Makkah Hotel · '
          'Travel date: 24 Dec 2026 · Travellers: 4 persons',
    ].join('\n');

void main() {
  test('compact lines group travellers, keep hotel dates, drop noise', () {
    final lines = compactStatementLines(_invoice(1));
    // Title + Visa + 2 Hotels + Ticket + Transport.
    expect(lines, hasLength(6));
    expect(lines[1], startsWith('Umrah Visa ×10 — Muhammad Ahmad0'));
    expect(lines[1], contains('Muhammad Ahmad9'));
    expect(lines[1], contains('SAR 470/person'));
    expect(lines[1], isNot(contains('Passport')));
    expect(lines[1], isNot(contains('Gender')));
    expect(lines[1], isNot(contains('DOB')));
    expect(lines[2], contains('Badar Al Maasa, Makkah'));
    expect(lines[2], contains('In: 24 Dec 2026'));
    expect(lines[2], contains('Out: 28 Dec 2026'));
    expect(lines[4], contains('Airblue (PA)'));
    expect(lines[4], contains('Lahore → Jeddah'));
    expect(lines[5], contains('GMC Yukon'));
    // ignore: avoid_print
    print(lines.join('\n'));
  });

  test('sample compact statement, 30 entries, page count', () async {
    var bal = 50000.0;
    final lines = <StatementLine>[];
    for (var i = 0; i < 30; i++) {
      bal += 656040;
      lines.add(StatementLine(
        date: DateTime(2026, 1, 1).add(Duration(days: i * 6)),
        voucherLabel: 'Invoice',
        ref: 'MF-INV-2612${10 + i % 20}-${1000 + i}',
        details: _invoice(i),
        debit: 656040,
        credit: 0,
        balance: bal,
      ));
      if (i % 3 == 2) {
        bal -= 500000;
        lines.add(StatementLine(
          date: DateTime(2026, 1, 3).add(Duration(days: i * 6)),
          voucherLabel: 'Receipt',
          ref: 'MF-RCP-${2000 + i}',
          details: 'Payment received — UBL Bank · Ref: FT26120$i',
          debit: 0,
          credit: 500000,
          balance: bal,
        ));
      }
    }
    final sw = Stopwatch()..start();
    final b = await buildPartyStatementPdfBytes(
      party: const Party(
          id: 'a1', name: 'Gill Travel', type: 'agent', phone: '0324 4619805'),
      from: DateTime(2026, 1, 1),
      to: DateTime(2026, 12, 20),
      scopeLabel: 'All services',
      opening: 50000,
      aging: const [656040, 0, 0, 0],
      lines: lines,
    );
    sw.stop();
    final dir = testOutputDir('statement-minimal-luxury-2026-12-21/samples');
    await File('${dir.path}/sample-agent-statement.pdf')
        .writeAsBytes(b);
    // ignore: avoid_print
    print('minimal luxury sample: ${lines.length} entries, ${sw.elapsedMilliseconds}ms, '
        '${b.length} bytes');
    expect(b.length, greaterThan(50000));
    expect(sw.elapsedMilliseconds, lessThan(25000));
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('narrative flows as complete sentences, Sample 4', () {
    final (title, body) = statementEntryNarrative(_invoice(1));
    expect(title, 'Complete Umrah package for ten travellers');
    expect(body, contains('Umrah visas were issued for ten travellers'));
    expect(body, contains('at SAR 470 per person'));
    expect(body, contains('stayed at Badar Al Maasa, Makkah'));
    expect(body, contains('checking in on 24 December 2026'));
    expect(body, contains('checking out on 28 December 2026'));
    expect(body, contains('Air tickets were issued for'));
    expect(body, contains('flight PA470 from Lahore to Jeddah'));
    expect(body, contains('transferred'));
    expect(body, isNot(contains('Passport')));
    expect(body, isNot(contains('·')));
    final (payTitle, payBody) = statementEntryNarrative(
      'Payment received — UBL Bank · Ref: FT261202',
      voucherLabel: 'Receipt',
      amount: -500000,
      partyName: 'Gill Travel',
    );
    expect(payTitle, 'Payment received');
    expect(payBody, contains('Rs 500,000 was received through UBL Bank'));
    expect(payBody, contains('reference FT261202'));
    // ignore: avoid_print
    print('$title\n$body\n$payBody');
  });
}
