// Who is a sale agent, whom a selling entry starts on, whom an old
// invoice counts for, and who may open Sales performance
// (lib/data/sale_agent.dart; the owner's request of 19 Dec 2026).
// Every person here is made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/sale_agent.dart';
import 'package:mavensfly/features/admin/admin_providers.dart'
    show kSuperAdminEmails;

StaffMember _s(String e, String n, Department d,
        {bool enabled = true, String role = 'staff',
        Map<String, bool> perms = const {}}) =>
    StaffMember(
        email: e,
        name: n,
        department: d,
        enabled: enabled,
        role: role,
        perms: perms,
        permsConfigured: perms.isNotEmpty);

final sana = _s('sana.sales@example.test', 'Sana Khalid', Department.sales);
final bilal = _s('bilal.sales@example.test', 'Bilal Raza', Department.sales);
final salesHead = _s('head.sales@example.test', 'Ayesha Head', Department.sales,
    role: 'deptAdmin');
final umrahHead = _s('head.umrah@example.test', 'Umar Head', Department.umrah,
    role: 'deptAdmin');
final usman = _s('usman.umrah@example.test', 'Usman Umrah', Department.umrah);
final nida = _s('nida.accounts@example.test', 'Nida Akram', Department.accounts,
    perms: const {'accounts.reports': true, 'invoices.create': true});
final omar = _s('omar.ops@example.test', 'Omar Ops', Department.operations);
final maha =
    _s('maha.web@example.test', 'Maha Web', Department.digitalMarketing);
final hina = _s('hina.hr@example.test', 'Hina HR', Department.hr);
final ceo = _s('chief.office@example.test', 'CEO', Department.superAdmin);
final admin = _s('admin.manager@example.test', 'Admin Manager',
    Department.operations,
    role: 'systemAdmin');
final adminInSales = _s('admin.sales@example.test', 'Admin In Sales',
    Department.sales,
    role: 'systemAdmin');
final exSales = _s('ex.sales@example.test', 'Former Seller', Department.sales,
    enabled: false);

final everyone = [
  sana, bilal, salesHead, umrahHead, usman, nida, omar, maha, hina, ceo,
  admin, adminInSales, exSales,
];
final people = staffByEmailOf(everyone);

InvoiceDoc _inv(String n, String by,
        {String? saleAgent, String agentId = '', num unit = 45000}) =>
    InvoiceDoc(
        id: n,
        number: n,
        customerName: 'Customer $n',
        phone: '',
        dept: 'visas',
        partyType: agentId.isEmpty ? 'b2c' : 'b2b',
        agentId: agentId,
        items: [InvoiceItem(title: 'Visa', unitPkr: unit)],
        createdBy: by,
        saleAgent: saleAgent,
        createdAt: DateTime.utc(2026, 12, 16, 9));

void main() {
  group('who is a sale agent', () {
    test('every selling desk, and no other department', () {
      const selling = {
        Department.sales,
        Department.umrah,
        Department.visas,
        Department.hotels,
        Department.ticketing,
        Department.groupTickets,
        Department.transport,
        Department.tours,
      };
      for (final d in Department.values) {
        expect(isSaleAgent(_s('p.${d.id}@example.test', 'P', d)),
            selling.contains(d),
            reason: d.id);
      }
      expect(kSaleAgentDepartmentIds, {for (final d in selling) d.id});
    });

    test('disabled staff, nobody and the owner logins are not', () {
      expect(isSaleAgent(exSales), isFalse);
      expect(isSaleAgent(null), isFalse);
      expect(isSaleAgent(_s('', 'Nameless', Department.sales)), isFalse);
      // The owner logins are read from source and never printed.
      expect(kSuperAdminEmails, isNotEmpty);
      for (final o in kSuperAdminEmails) {
        expect(isSaleAgent(_s(o, 'Owner', Department.sales)), isFalse,
            reason: 'an owner login');
        expect(isSaleAgent(_s(' ${o.toUpperCase()} ', 'Owner',
                Department.sales)),
            isFalse,
            reason: 'an owner login written differently');
      }
    });

    test('the role does not matter; a department head sells', () {
      expect(isSaleAgent(salesHead), isTrue);
      expect(isSaleAgent(umrahHead), isTrue);
      expect(isSaleAgent(adminInSales), isTrue);
      expect(isSaleAgent(admin), isFalse);
    });

    test('a missing or unknown stored department is not a selling desk',
        () {
      expect(isSaleAgentDepartmentId('sales'), isTrue);
      expect(isSaleAgentDepartmentId('groupTickets'), isTrue);
      for (final id in [null, '', 'Sales', 'marketing', 'super', 'accounts']) {
        expect(isSaleAgentDepartmentId(id), isFalse, reason: '$id');
      }
    });

    // Review R1 / ATTR-5: StaffMember.fromMap reads a missing or unknown
    // department as Umrah; the sale agent test must not, as on the server.
    test('a staff record stored with no department, or an unknown one, is '
        'not a sale agent anywhere in the console', () {
      final noDept = StaffMember.fromMap('nodept@example.test',
          {'name': 'No Department', 'enabled': true});
      final wrongCase = StaffMember.fromMap('caps@example.test',
          {'name': 'Caps Sales', 'enabled': true, 'department': 'Sales'});
      final stored = StaffMember.fromMap('vera.visas@example.test',
          {'name': 'Vera Visa', 'enabled': true, 'department': 'visas'});
      // The department still reads as before (Umrah) for everything else.
      expect(noDept.department, Department.umrah);
      expect(noDept.departmentId, '');
      expect(wrongCase.departmentId, 'Sales');
      expect(stored.departmentId, 'visas');
      expect(sana.departmentId, 'sales', reason: 'built in code');
      for (final m in [noDept, wrongCase]) {
        expect(isSaleAgent(m), isFalse, reason: m.email);
        expect(canSeeOwnSalesPerformance(m), isFalse, reason: m.email);
        expect(mayChooseSaleAgent(m), isTrue, reason: m.email);
      }
      expect(isSaleAgent(stored), isTrue);
      // Never listed in a Sale agent box.
      expect(saleAgentsOf([noDept, wrongCase, stored]).map((m) => m.email),
          ['vera.visas@example.test']);
      // An older invoice such a person raised is not theirs.
      final map = staffByEmailOf([noDept, wrongCase, stored]);
      final old = InvoiceDoc.fromMap('i', {
        'number': 'MF-INV-OLD',
        'kind': 'invoice',
        'createdBy': 'nodept@example.test',
        'items': const [],
      });
      expect(effectiveSaleAgent(old, map), '');
      // A record built in code with no stored id reads its department.
      expect(
          defaultSaleAgent(nida, 'nodept@example.test', map), isNull,
          reason: 'a link to such a person is not offered');
    });

    test('the head of Sales is told apart by the stored department', () {
      final headNoDept = StaffMember.fromMap('h@example.test',
          {'name': 'H', 'enabled': true, 'role': 'deptAdmin'});
      expect(isSalesHead(salesHead), isTrue);
      expect(isSalesHead(headNoDept), isFalse);
      expect(canSeeTeamSalesPerformance(headNoDept), isFalse);
      expect(isSalesHead(umrahHead), isFalse);
    });

    test('the list: sale agents only, once each, by name', () {
      final list = saleAgentsOf([...everyone, sana]);
      expect([for (final s in list) s.name], [
        'Admin In Sales',
        'Ayesha Head',
        'Bilal Raza',
        'Sana Khalid',
        'Umar Head',
        'Usman Umrah',
      ]);
      expect(saleAgentsOf(const []), isEmpty);
    });

    test('staff by address: trimmed and lower case keys', () {
      final m = staffByEmailOf(
          [_s(' Sana.Sales@Example.test ', 'Sana', Department.sales)]);
      expect(m.keys, ['sana.sales@example.test']);
      expect(saleAgentKey('  A@B.Test '), 'a@b.test');
      expect(saleAgentKey(null), '');
    });
  });

  group('who may choose, and what an entry starts on', () {
    test('a sale agent is locked; everyone else may choose', () {
      for (final m in [ceo, admin, adminInSales, nida, omar, maha, hina]) {
        expect(mayChooseSaleAgent(m), isTrue, reason: m.name);
      }
      for (final m in [sana, bilal, salesHead, umrahHead, usman]) {
        expect(mayChooseSaleAgent(m), isFalse, reason: m.name);
      }
      expect(mayChooseSaleAgent(null), isFalse);
      expect(
          mayChooseSaleAgent(_s('off@example.test', 'Off', Department.accounts,
              enabled: false)),
          isFalse);
    });

    test('a sale agent starts on themselves, even for a colleague\'s agent',
        () {
      expect(defaultSaleAgent(sana, bilal.email, people), sana.email);
      expect(defaultSaleAgent(sana, '', people), sana.email);
      expect(defaultSaleAgent(usman, null, people), usman.email);
      expect(defaultSaleAgent(salesHead, sana.email, people), salesHead.email);
      expect(
          defaultSaleAgent(
              _s('Mixed.Case@Example.test', 'Mixed', Department.tours),
              null,
              people),
          'mixed.case@example.test');
    });

    test('Accounts, the CEO, an admin or a desk start on the linked agent',
        () {
      for (final m in [nida, ceo, admin, adminInSales, omar, hina]) {
        expect(defaultSaleAgent(m, sana.email, people), sana.email,
            reason: m.name);
        expect(defaultSaleAgent(m, ' Sana.Sales@Example.TEST ', people),
            sana.email,
            reason: '${m.name}: the link is read in lower case');
      }
    });

    test('with no usable link nothing is chosen (never the login itself)',
        () {
      for (final m in [nida, ceo, admin, omar, hina]) {
        expect(defaultSaleAgent(m, null, people), isNull, reason: m.name);
        expect(defaultSaleAgent(m, '', people), isNull, reason: m.name);
        // Linked to someone who does not sell, who left, or is unknown.
        expect(defaultSaleAgent(m, nida.email, people), isNull,
            reason: m.name);
        expect(defaultSaleAgent(m, exSales.email, people), isNull,
            reason: m.name);
        expect(defaultSaleAgent(m, 'gone@example.test', people), isNull,
            reason: m.name);
      }
      expect(defaultSaleAgent(null, sana.email, people), isNull);
      expect(
          defaultSaleAgent(
              _s('off@example.test', 'Off', Department.sales, enabled: false),
              null,
              people),
          isNull);
    });

    test('a staff map with other keys is still searched by address', () {
      final odd = {'x': sana};
      expect(defaultSaleAgent(nida, sana.email, odd), sana.email);
    });
  });

  group('whom an invoice counts for', () {
    test('a stored sale agent wins, the office sale included', () {
      expect(effectiveSaleAgent(_inv('A', nida.email, saleAgent: sana.email),
              people),
          sana.email);
      final office = _inv('B', sana.email, saleAgent: '');
      expect(effectiveSaleAgent(office, people), '');
      expect(isOfficeSale(office), isTrue);
      expect(isOfficeSale(_inv('C', sana.email)), isFalse);
      expect(
          effectiveSaleAgent(
              _inv('D', nida.email, saleAgent: ' Sana.Sales@Example.test'),
              people),
          sana.email);
    });

    test('old invoice: a maker who is a sale agent now keeps the credit', () {
      expect(effectiveSaleAgent(_inv('A', sana.email), people), sana.email);
      expect(effectiveSaleAgent(_inv('B', 'Sana.Sales@Example.test'), people),
          sana.email);
      expect(effectiveSaleAgent(_inv('C', usman.email), people), usman.email);
    });

    test('old invoice: anyone else is not set', () {
      for (final by in [
        nida.email,
        omar.email,
        hina.email,
        ceo.email,
        admin.email,
        exSales.email,
        'gone@example.test',
        '',
      ]) {
        expect(effectiveSaleAgent(_inv('X', by), people), '', reason: by);
      }
      for (final o in kSuperAdminEmails) {
        expect(effectiveSaleAgent(_inv('Y', o), people), '',
            reason: 'an owner login');
      }
    });

    test('the probe: Nida 90,000 falls under not set, Sana 45,000 is hers',
        () {
      final invoices = [
        _inv('MF-INV-A', nida.email), // typed by Accounts
        _inv('MF-INV-B', nida.email, agentId: 'AG1'), // posted by Accounts
        _inv('MF-INV-C', sana.email), // typed by Sana
      ];
      final by = <String, num>{};
      for (final i in invoices) {
        final k = effectiveSaleAgent(i, people);
        by[k] = (by[k] ?? 0) + i.revenuePkr;
      }
      expect(by, {'': 90000, sana.email: 45000});
      expect(kSaleAgentNotSetLabel, 'Sale agent not set');
      expect(kOfficeSaleLabel, 'No sale agent (office sale)');
    });

    test('the old rule on any record', () {
      expect(resolveSaleAgent(null, sana.email, people), sana.email);
      expect(resolveSaleAgent(null, nida.email, people), '');
      expect(resolveSaleAgent('', sana.email, people), '');
      expect(resolveSaleAgent(bilal.email, sana.email, people), bilal.email);
      expect(resolveSaleAgent(null, null, people), '');
    });
  });

  group('who sees Sales performance', () {
    test('the team view: CEO office, system admin, Sales head', () {
      for (final m in [ceo, admin, adminInSales, salesHead]) {
        expect(canSeeTeamSalesPerformance(m), isTrue, reason: m.name);
      }
      // An owner login as the console builds it (no staff record).
      for (final o in kSuperAdminEmails) {
        expect(
            canSeeTeamSalesPerformance(
                StaffMember(email: o, name: 'Owner', department: Department.superAdmin)),
            isTrue,
            reason: 'an owner login');
      }
      for (final m in [nida, sana, bilal, umrahHead, usman, omar, hina, maha]) {
        expect(canSeeTeamSalesPerformance(m), isFalse, reason: m.name);
      }
      expect(canSeeTeamSalesPerformance(null), isFalse);
      expect(
          canSeeTeamSalesPerformance(_s('off@example.test', 'Off',
              Department.superAdmin,
              enabled: false)),
          isFalse);
    });

    test('my own view: every sale agent, nobody else', () {
      for (final m in [sana, bilal, salesHead, umrahHead, usman, adminInSales]) {
        expect(canSeeOwnSalesPerformance(m), isTrue, reason: m.name);
      }
      for (final m in [nida, ceo, admin, omar, hina, maha, exSales]) {
        expect(canSeeOwnSalesPerformance(m), isFalse, reason: m.name);
      }
      expect(canSeeOwnSalesPerformance(null), isFalse);
    });
  });

  group('the stored fields', () {
    test('an invoice without the key has no sale agent; null or a number '
        'reads the same', () {
      Map<String, dynamic> base() => {
            'number': 'MF-INV-1',
            'customerName': 'C',
            'phone': '',
            'dept': 'visas',
            'items': [
              {'title': 'Visa', 'qty': 1, 'unitPkr': 1}
            ],
            'createdBy': 'sana.sales@example.test',
          };
      expect(InvoiceDoc.fromMap('i', base()).saleAgent, isNull);
      expect(InvoiceDoc.fromMap('i', {...base(), 'saleAgent': null}).saleAgent,
          isNull);
      expect(InvoiceDoc.fromMap('i', {...base(), 'saleAgent': 7}).saleAgent,
          isNull);
      expect(InvoiceDoc.fromMap('i', {...base(), 'saleAgent': ''}).saleAgent,
          '');
      expect(
          InvoiceDoc.fromMap('i', {...base(), 'enteredBy': 3}).enteredBy, '');
    });
  });
}
