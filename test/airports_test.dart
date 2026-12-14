import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/airports.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';

void main() {
  test('a known code is printed with its city', () {
    expect(airportLabel('isb'), 'Islamabad (ISB)');
    expect(airportLabel(' BAH '), 'Bahrain (BAH)');
  });

  test('anything else is printed as typed', () {
    expect(airportLabel('XQZ'), 'XQZ');
    expect(airportLabel(''), '');
  });

  test('a bare sector in a saved line gets its cities, once', () {
    const old = 'Air ticket · Azam Ali · Fly Jinnah (9P) · ISB › BAH · PNR 4NEPE8';
    final named = withCityNames(old);
    expect(named, contains('Islamabad (ISB) › Bahrain (BAH)'));
    expect(withCityNames(named), named);
    expect(withCityNames('Jeddah Airport › Makkah hotel'),
        'Jeddah Airport › Makkah hotel');
    expect(withCityNames('12 Dec 2026 › 15 Dec 2026'), '12 Dec 2026 › 15 Dec 2026');
  });

  test('an old invoice line prints the cities in its rows', () {
    const item = InvoiceItem(
        title: 'Air ticket',
        unitPkr: 85500,
        details: [ItemDetail('Sector', 'ISB › BAH')]);
    expect(item.detailRows, ['Sector: Islamabad (ISB) › Bahrain (BAH)']);
  });

  test('the trial balance puts each sub-head under its parent with a total',
      () {
    FinAccount acc(String id, String name, {String parent = ''}) => FinAccount(
        id: id, name: name, type: AccountType.asset, parentId: parent);
    final ar = acc('ar', 'Accounts Receivable');
    final agents = acc('ar_agents', 'Receivable - Travel Agents', parent: 'ar');
    final cust = acc('ar_customers', 'Receivable - Customers', parent: 'ar');
    final cash = acc('cash', 'Cash');
    final lines = trialBySubHead([
      TrialRow(cash, 500, 0),
      TrialRow(agents, 1500000, 0),
      TrialRow(ar, 200, 0),
      TrialRow(cust, 0, 300),
    ], [ar, agents, cust, cash]);
    expect([for (final l in lines) l.label.trim()], [
      'Cash',
      'Accounts Receivable',
      'Receivable - Travel Agents',
      'Receivable - Customers',
      'Total Accounts Receivable',
    ]);
    expect(lines.last.total, isTrue);
    expect(lines.last.debit, 1500000 + 200 - 300);
    // The lines that are accounts still add up to the same totals.
    final accounts = lines.where((l) => !l.total);
    expect(accounts.fold<int>(0, (s, l) => s + l.debit), 1500700);
    expect(accounts.fold<int>(0, (s, l) => s + l.credit), 300);
  });

  test('sub-heads whose parent has no balance are still grouped', () {
    FinAccount acc(String id, String name, {String parent = ''}) => FinAccount(
        id: id, name: name, type: AccountType.asset, parentId: parent);
    final ar = acc('ar', 'Accounts Receivable');
    final agents = acc('ar_agents', 'Receivable - Travel Agents', parent: 'ar');
    final lines = trialBySubHead([TrialRow(agents, 900, 0)], [ar, agents]);
    expect([for (final l in lines) l.label.trim()],
        ['Receivable - Travel Agents', 'Total Accounts Receivable']);
  });
}
