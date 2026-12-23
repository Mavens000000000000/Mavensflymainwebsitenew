// Made-up register travellers and a register that answers like the
// server (search, filters, pages) and counts how often it is asked.
import 'package:mavensfly/data/traveller_lists.dart';

const kAli = RegisterTraveller(
  key: 'P:AB1000001',
  name: 'Ali Raza',
  passportNumber: 'AB1000001',
  account: 'Al Noor Travels',
  accountType: 'agent',
  services: ['Visa'],
  status: 'Unposted',
  records: [
    RegisterRecord(
        ref: 'row:r1',
        source: 'sheet',
        service: 'Visa',
        serviceKey: 'visa',
        importRef: 'B20261210101500AB12',
        file: 'visa-december.xlsx',
        account: 'Al Noor Travels',
        accountType: 'agent',
        agentCode: 'AG-0001',
        state: 'Unposted',
        salePkr: 45000),
    RegisterRecord(
        ref: 'list:l1',
        source: 'list',
        listAccountId: 'AG1',
        file: 'Al Noor list.xlsx',
        account: 'Al Noor Travels',
        accountType: 'agent',
        agentCode: 'AG-0001',
        state: 'Unposted'),
  ],
);

const kSara = RegisterTraveller(
  key: 'P:AB1000002',
  name: 'Sara Raza',
  passportNumber: 'AB1000002',
  account: 'Al Noor Travels',
  accountType: 'agent',
  services: ['Visa'],
  status: 'Unposted',
  records: [
    RegisterRecord(
        ref: 'row:r2',
        source: 'sheet',
        service: 'Visa',
        serviceKey: 'visa',
        importRef: 'B20261210101500AB12',
        file: 'visa-december.xlsx',
        account: 'Al Noor Travels',
        accountType: 'agent',
        agentCode: 'AG-0001',
        state: 'Unposted',
        salePkr: 45000),
  ],
);

/// On another invoice for a visa (Allocated, not posted yet).
const kBilal = RegisterTraveller(
  key: 'P:AB1000004',
  name: 'Bilal Khan',
  passportNumber: 'AB1000004',
  account: 'Karwan Travels',
  accountType: 'agent',
  services: ['Visa'],
  invoices: ['MF-INV-20261210-0009'],
  status: 'Allocated to Invoice',
  warning: 'On MF-INV-20261210-0009 for Karwan Travels (Visa)',
  records: [
    RegisterRecord(
        ref: 'row:r4',
        source: 'sheet',
        service: 'Visa',
        serviceKey: 'visa',
        importRef: 'B20261208093000CD34',
        file: 'karwan-visas.xlsx',
        account: 'Karwan Travels',
        accountType: 'agent',
        agentCode: 'AG-0007',
        state: 'Allocated to Invoice',
        invoice: 'MF-INV-20261210-0009',
        partyName: 'Karwan Travels',
        partyType: 'agent',
        at: '2026-12-10T07:15:00Z'),
  ],
);

/// Posted to an agent by Posting Center.
const kHina = RegisterTraveller(
  key: 'P:AB1000005',
  name: 'Hina Akhtar',
  passportNumber: 'AB1000005',
  account: 'Al Noor Travels',
  accountType: 'agent',
  services: ['Visa'],
  invoices: ['MF-INV-20261212-0004'],
  status: 'Posted to Agent',
  warning: 'On MF-INV-20261212-0004 for Al Noor Travels (Visa)',
  records: [
    RegisterRecord(
        ref: 'row:r5',
        source: 'sheet',
        service: 'Visa',
        serviceKey: 'visa',
        importRef: 'B20261211110000EF56',
        file: 'visa-december.xlsx',
        account: 'Al Noor Travels',
        accountType: 'agent',
        agentCode: 'AG-0001',
        state: 'Posted to Agent',
        invoice: 'MF-INV-20261212-0004',
        partyName: 'Al Noor Travels',
        partyType: 'agent',
        postedAt: '2026-12-12T06:40:00Z',
        postingRef: 'MF-PST-20261212-0001',
        at: '2026-12-12T06:40:00Z'),
  ],
);

/// No passport: a saved-list entry only.
const kOmar = RegisterTraveller(
  key: 'L:l9',
  name: 'Omar Farooq',
  account: 'Cash sale',
  status: 'Unposted',
  records: [
    RegisterRecord(
        ref: 'list:l9',
        source: 'list',
        account: 'Cash sale',
        listAccountId: 'cash',
        state: 'Unposted'),
  ],
);

/// A register that searches and pages like the server, and counts.
class FakeRegister {
  FakeRegister(this.all, {this.pageSize = 100});
  final List<RegisterTraveller> all;
  final int pageSize;
  final queries = <RegisterQuery>[];

  int get loads => queries.length;

  Future<RegisterPage> call(RegisterQuery q) async {
    queries.add(q);
    final hit = searchRegister(all, q);
    var from = 0;
    if (q.after.isNotEmpty) {
      from = hit.indexWhere((t) => t.key == q.after) + 1;
    }
    final page = hit.skip(from).take(pageSize).toList();
    final more = from + page.length < hit.length;
    return RegisterPage(
        travellers: page,
        total: hit.length,
        next: more && page.isNotEmpty ? page.last.key : '');
  }
}
