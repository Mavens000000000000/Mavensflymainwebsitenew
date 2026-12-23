// Invoice lines that carry their travellers (C1), the register's records
// and words (C2), and what the console sends and frees (C7).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/traveller_lists.dart';
import 'package:mavensfly/features/admin/invoice_travellers.dart';

void main() {
  group('a line and its travellers (C1)', () {
    test('an old line with one rowId reads it as its traveller and is '
        'written back with the same record', () {
      final old = {
        'title': 'Visa · Ali Raza · Passport AB1000001',
        'qty': 1,
        'unitPkr': 45000,
        'rowId': 'row:r1',
      };
      final i = InvoiceItem.fromMap(old);
      expect(i.rowId, 'row:r1');
      expect(i.travellers.single.ref, 'row:r1');
      expect(i.travellers.single.key, '');
      expect(i.travellerRefs, ['row:r1']);
      final again = InvoiceItem.fromMap(i.toMap());
      expect(again.toMap()['rowId'], 'row:r1');
      expect(again.travellerRefs, ['row:r1']);
      expect(again.toMap(), i.toMap());
    });

    test('a line made in code with only a rowId is written as before', () {
      const i = InvoiceItem(title: 'Visa', unitPkr: 100, rowId: 'list:l1');
      expect(i.toMap().containsKey('travellers'), isFalse);
      expect(i.toMap()['rowId'], 'list:l1');
      expect(i.travellerRefs, ['list:l1']);
    });

    test('two travellers round-trip; no rowId is written for them', () {
      const i = InvoiceItem(title: 'Hotel · Swissotel', qty: 2, unitPkr: 900, travellers: [
        LineTraveller(key: 'P:AB1000001', ref: 'row:r1', name: 'Ali Raza'),
        LineTraveller(key: 'P:AB1000002', ref: 'list:l2', name: 'Sara Raza'),
      ]);
      final m = i.toMap();
      expect(m.containsKey('rowId'), isFalse);
      expect(m['travellers'], [
        {'key': 'P:AB1000001', 'ref': 'row:r1', 'name': 'Ali Raza'},
        {'key': 'P:AB1000002', 'ref': 'list:l2', 'name': 'Sara Raza'},
      ]);
      final back = InvoiceItem.fromMap(m);
      expect([for (final t in back.travellers) '${t.key}|${t.ref}|${t.name}'],
          ['P:AB1000001|row:r1|Ali Raza', 'P:AB1000002|list:l2|Sara Raza']);
      expect(back.rowId, '');
    });

    test('one traveller still writes rowId for the readers that know only '
        'rowId', () {
      const i = InvoiceItem(title: 'Visa', unitPkr: 1, travellers: [
        LineTraveller(key: 'P:AB1000001', ref: 'row:r1'),
      ]);
      expect(i.toMap()['rowId'], 'row:r1');
      expect((i.toMap()['travellers'] as List).single,
          {'key': 'P:AB1000001', 'ref': 'row:r1'});
    });
  });

  group('the register line (C2)', () {
    test('an older server\'s line (no records) still reads', () {
      final t = RegisterTraveller.fromMap({
        'key': 'P:AB1000004',
        'name': 'Bilal Posted',
        'passportNumber': 'AB1000004',
        'status': 'Posted',
        'invoices': ['MF-INV-9'],
      });
      expect(t.status, 'Posted');
      expect(t.records, isEmpty);
      expect(t.heldElsewhere(), isNull);
      expect(t.warningFor(), '');
      // Never the register key: no invoice can link it.
      expect(t.toListed().id, '');
    });

    test('the id handed back is a record (row:/list:), never the key', () {
      final t = RegisterTraveller.fromMap({
        'key': 'P:AB7000001',
        'name': 'Asad Both',
        'status': 'Unposted',
        'records': [
          {'ref': 'row:abc', 'source': 'sheet', 'serviceKey': 'visa'},
          {'ref': 'list:def', 'source': 'list'},
        ],
      });
      expect(t.toListed().id, 'row:abc');
      expect(t.toListed().id, isNot(startsWith('P:')));
    });

    test('held for the same service: blocked, named; another service: '
        'a warning only (D1)', () {
      final t = RegisterTraveller.fromMap({
        'key': 'P:AB1000004',
        'name': 'Bilal Khan',
        'status': 'Allocated to Invoice',
        'records': [
          {
            'ref': 'row:r4',
            'serviceKey': 'visa',
            'service': 'Visa',
            'state': 'Allocated to Invoice',
            'invoice': 'MF-INV-20261210-0009',
            'partyName': 'Karwan Travels',
          },
        ],
      });
      expect(t.blockedFor('visa')?.invoice, 'MF-INV-20261210-0009');
      // C-R1: a sheet row holds one invoice whatever the service, as the
      // server decides: with no other record, another service is refused
      // too, never left to a save that would be refused.
      expect(t.blockedFor('hotel')?.ref, 'row:r4');
      expect(t.blockFor('hotel')!.sameService, isFalse);
      // With a saved-list entry free, another service is allowed (D1).
      final withList = RegisterTraveller.fromMap({
        'key': 'P:AB1000004',
        'name': 'Bilal Khan',
        'records': [
          {
            'ref': 'row:r4',
            'serviceKey': 'visa',
            'state': 'Allocated to Invoice',
            'invoice': 'MF-INV-20261210-0009',
          },
          {'ref': 'list:l4', 'source': 'list', 'state': 'Unposted'},
        ],
      });
      expect(withList.blockedFor('hotel'), isNull);
      expect(withList.blockFor('visa')!.canAllow, isTrue);
      expect(t.blockFor('visa')!.canAllow, isFalse);
      expect(t.warningFor(),
          'Already on MF-INV-20261210-0009 for Karwan Travels '
          '(Allocated to Invoice)');
      // The invoice that holds them is not "another".
      expect(t.blockedFor('visa', invoice: 'MF-INV-20261210-0009'), isNull);
      expect(t.warningFor(invoice: 'MF-INV-20261210-0009'), '');
    });

    test('the seven words, and the services as keys', () {
      expect(kTravellerStates, [
        'Imported',
        'Unposted',
        'Selected in Draft',
        'Allocated to Invoice',
        'Posted to Agent',
        'Posted to B2C Customer',
        'Cancelled or Reversed',
      ]);
      expect(serviceKeyOf('visas'), 'visa');
      expect(serviceKeyOf('Umrah visa 18 days'), 'visa');
      expect(serviceKeyOf('Air ticket'), 'ticket');
      expect(serviceKeyOf('Umrah package'), 'umrah');
      expect(serviceKeyOf('Hotel'), 'hotel');
      expect(serviceKeyOf('Umrah & Hajj'), 'umrah');
      expect(serviceKeyOf('Service charges'), 'other');
    });

    test('the query sent: search, filters, page and pick mode', () {
      const q = RegisterQuery(
          q: ' AB1000002 ', status: 'Unposted', service: 'visa', after: 'x|y', pick: true);
      expect(q.params, {
        'q': 'AB1000002',
        'status': 'Unposted',
        'service': 'visa',
        'limit': '100',
        'after': 'x|y',
        'pick': '1',
      });
      expect(const RegisterQuery(pick: true).isFirst, isTrue);
    });

    test('an older server sends everything: the search is done here', () {
      final page = RegisterPage.fromMap({
        'ok': true,
        'travellers': [
          {'key': 'P:A1', 'name': 'Ali Raza', 'passportNumber': 'A1'},
          {'key': 'P:B2', 'name': 'Sara Raza', 'passportNumber': 'B2'},
        ],
      });
      expect(page.searched, isFalse);
      expect(searchRegister(page.travellers, const RegisterQuery(q: 'b2'))
          .single
          .name, 'Sara Raza');
      expect(RegisterPage.fromMap({'ok': true, 'total': 0}).searched, isTrue);
    });
  });

  group('what the console sends and frees (C7)', () {
    test('two lines on one record send the summed total, not the last '
        'line\'s (D1 inverted)', () {
      final items = [
        const InvoiceItem(title: 'Visa · Umrah', unitPkr: 45000, rowId: 'row:r1'),
        const InvoiceItem(title: 'Visa · Umrah · express fee', unitPkr: 5000, rowId: 'row:r1'),
      ];
      final lines = linkLinesOf(items, serviceKey: 'visa');
      expect(lines, [(ref: 'row:r1', serviceKey: 'visa', amountPkr: 50000)]);
      final body = linkInvoiceBody(
          number: 'MF-INV-1', lines: lines, partyType: 'b2b');
      expect(body['ids'], ['row:r1']);
      expect(body['amounts'], {'row:r1': 50000});
      expect(body['lines'], [
        {'ref': 'row:r1', 'serviceKey': 'visa', 'amountPkr': 50000},
      ]);
    });

    test('a line billing several travellers is shared equally; services '
        'stay apart', () {
      final items = [
        const InvoiceItem(title: 'Visa · Umrah', qty: 2, unitPkr: 45000, travellers: [
          LineTraveller(key: 'P:A', ref: 'row:a'),
          LineTraveller(key: 'P:B', ref: 'list:b'),
        ]),
        const InvoiceItem(title: 'Hotel · Makkah', unitPkr: 30000, travellers: [
          LineTraveller(key: 'P:B', ref: 'list:b'),
        ]),
      ];
      final lines = linkLinesOf(items, serviceKey: 'visa');
      expect(lines, [
        (ref: 'row:a', serviceKey: 'visa', amountPkr: 45000),
        (ref: 'list:b', serviceKey: 'visa', amountPkr: 45000),
        (ref: 'list:b', serviceKey: 'hotel', amountPkr: 30000),
      ]);
      final body = linkInvoiceBody(
          number: 'MF-INV-1', lines: lines, partyType: 'b2c', booking: 'MF-BKG-3');
      expect(body['amounts'], {'row:a': 45000, 'list:b': 75000});
      expect(body['booking'], 'MF-BKG-3');
      expect(body.containsKey('allowReason'), isFalse);
    });

    test('120 lines for one traveller link one record once, with the sum',
        () {
      final set = InvoiceTravellerSet()
        ..add([
          InvoicePerson(key: 'P:AB1000001', name: 'Ali Raza', records: const [
            RegisterRecord(ref: 'row:r1', serviceKey: 'visa', state: 'Unposted'),
          ]),
        ]);
      final items = [
        for (var n = 0; n < 120; n++)
          InvoiceItem(
              title: 'Service $n',
              unitPkr: 1000,
              travellers: set.resolve(set.defaultTravellers(), 'visa')),
      ];
      expect({for (final i in items) ...i.travellerRefs}, {'row:r1'});
      final lines = linkLinesOf(items, serviceKey: 'visa');
      expect(lines, [(ref: 'row:r1', serviceKey: 'visa', amountPkr: 120000)]);
    });

    test('cancel and delete free the travellers once each; a failure '
        'never undoes them', () async {
      final calls = <String>[];
      Future<int> fake({required String number, String reason = ''}) async {
        calls.add('$number|$reason');
        return 2;
      }

      await afterInvoiceGone('MF-INV-1', reason: 'Invoice cancelled', release: fake);
      expect(calls, ['MF-INV-1|Invoice cancelled']);
      await afterInvoiceGone('', reason: 'x', release: fake);
      expect(calls.length, 1);
      await afterInvoiceGone('MF-INV-2',
          reason: 'Invoice deleted',
          release: ({required String number, String reason = ''}) =>
              Future<int>.error(const PostingFailure('Reverse it in Posting Center')));
      expect(calls.length, 1);
    });

    test('the cancel and the delete each call the release once, after the '
        'commit', () {
      final src = File('lib/features/admin/admin_providers.dart')
          .readAsStringSync();
      String body(String head) {
        final at = src.indexOf(head);
        expect(at, greaterThan(0), reason: head);
        return src.substring(at, src.indexOf('\n  }\n', at));
      }

      for (final (fn, reason) in [
        ('Future<int> deleteInvoiceDoc(InvoiceDoc doc)', 'Invoice deleted'),
        ('Future<void> _cancelInvoiceDoc(InvoiceDoc doc,', 'Invoice cancelled'),
      ]) {
        final b = body(fn);
        expect('afterInvoiceGone('.allMatches(b).length, 1, reason: fn);
        expect(b.indexOf('afterInvoiceGone('),
            greaterThan(b.indexOf('await batch.commit();')),
            reason: fn);
        expect(b, contains("reason: '$reason'"));
      }
    });
  });

  group('review fixes, console side', () {
    test('C-R1: a line never falls back to a record another invoice holds',
        () {
      final bilal = InvoicePerson(key: 'P:AB1000004', name: 'Bilal Khan',
          records: const [
            RegisterRecord(
                ref: 'row:r4',
                source: 'sheet',
                serviceKey: 'visa',
                state: 'Allocated to Invoice',
                invoice: 'MF-INV-20261210-0009',
                partyName: 'Karwan Travels'),
          ]);
      expect(pickRefFor(bilal, 'ticket', invoice: 'MF-INV-2'), '');
      expect(
          unbillableWhy(bilal, 'ticket', invoice: 'MF-INV-2'),
          'Bilal Khan has no record free to bill here: their record is on '
          'MF-INV-20261210-0009 for Karwan Travels. Take them off the line, '
          'or cancel or reverse that first.');
      // On the invoice that holds it, the record is theirs to bill.
      expect(pickRefFor(bilal, 'visa', invoice: 'MF-INV-20261210-0009'),
          'row:r4');
      // A saved-list entry held for a visa is free for a hotel.
      final withList = InvoicePerson(key: 'P:AB1000004', name: 'Bilal Khan',
          records: [
            ...bilal.records,
            const RegisterRecord(
                ref: 'list:l4',
                source: 'list',
                serviceKey: 'visa',
                state: 'Allocated to Invoice',
                invoice: 'MF-INV-20261210-0010'),
          ]);
      expect(pickRefFor(withList, 'hotel', invoice: 'MF-INV-2'), 'list:l4');
      expect(pickRefFor(withList, 'visa', invoice: 'MF-INV-2'), '');
    });

    test('R6: a 409 Accounts may lift, and one no reason can lift', () {
      PostingFailure f(List<Map<String, dynamic>> taken) =>
          PostingFailure('x', status: 409, taken: taken);
      // Another record of the person, for the same service.
      expect(
          f([
            {'id': 'row:a', 'invoice': 'MF-INV-1', 'samePerson': true},
          ]).allowable,
          isTrue);
      // A saved-list entry another invoice holds for the same service.
      expect(
          f([
            {'id': 'list:a', 'invoice': 'MF-INV-1', 'samePerson': false},
          ]).allowable,
          isTrue);
      // A sheet row on another invoice: one row is never on two.
      expect(
          f([
            {'id': 'row:a', 'invoice': 'MF-INV-1', 'samePerson': false},
          ]).allowable,
          isFalse);
      // A record gone, or a 400.
      expect(
          f([
            {'id': 'list:a', 'invoice': '', 'reason': 'no longer exists'},
          ]).allowable,
          isFalse);
      expect(const PostingFailure('x', status: 400).allowable, isFalse);
    });

    test('R1 (D4): an invoice posted from Posting Center is refused by '
        'Cancel and Delete, which send staff to its reversal', () {
      expect(postingCenterRefOf({'postingRef': 'MF-PST-20261219-0001'}),
          'MF-PST-20261219-0001');
      expect(postingCenterRefOf({'number': 'MF-INV-1'}), '');
      expect(postingCenterRefOf(null), '');
      expect(
          const PostedFromPostingCenter(
                  'MF-INV-20261219-0001', 'MF-PST-20261219-0001')
              .message,
          'MF-INV-20261219-0001 was posted from Posting Center '
          '(MF-PST-20261219-0001). Reverse it there (Posting Center › '
          'Reverse posting): its sale is voided and its travellers are '
          'freed. Nothing was changed here.');
      // Both writers refuse before anything is touched, and so does the
      // Cancel button before it asks anything.
      final repo =
          File('lib/features/admin/admin_providers.dart').readAsStringSync();
      for (final head in [
        'Future<int> deleteInvoiceDoc(InvoiceDoc doc) async {',
        'Future<void> _cancelInvoiceDoc(InvoiceDoc doc,',
      ]) {
        final at = repo.indexOf(head);
        expect(at, greaterThan(0), reason: head);
        final body = repo.substring(at, repo.indexOf('\n  }\n', at));
        expect(body.indexOf('await _refusePostingCenter(doc);'),
            lessThan(body.indexOf('_db')), reason: head);
      }
      final ui =
          File('lib/features/admin/admin_invoices.dart').readAsStringSync();
      final cancel = ui.indexOf("label: Text('Cancel invoice',");
      expect(ui.indexOf('refusedForPostingCenter(context, repo, doc)', cancel),
          lessThan(ui.indexOf("title: 'Cancel \${doc.number}?'", cancel)));
      expect('refusedForPostingCenter('.allMatches(ui).length, 4,
          reason: 'the helper, Cancel, and the two Deletes');
    });

    test('C-E6: a typed traveller is found by the entry the import made, '
        'never a namesake under another account', () {
      const cash = RegisterTraveller(key: 'L:l9', name: 'Omar Farooq',
          records: [
            RegisterRecord(
                ref: 'list:l9', source: 'list', listAccountId: 'cash'),
          ]);
      const alNoor = RegisterTraveller(key: 'L:n1', name: 'Omar  farooq',
          records: [
            RegisterRecord(
                ref: 'list:n1', source: 'list', listAccountId: 'AG1'),
          ]);
      expect(
          typedTravellerIn([cash, alNoor],
                  name: 'Omar Farooq', accountId: 'AG1')
              ?.key,
          'L:n1');
      expect(
          typedTravellerIn([cash], name: 'Omar Farooq', accountId: 'AG1'),
          isNull);
      const pp = RegisterTraveller(key: 'P:AB1234567', name: 'Omar Farooq');
      expect(
          typedTravellerIn([cash, pp],
                  name: 'Omar Farooq', passport: 'ab 123 4567',
                  accountId: 'AG1')
              ?.key,
          'P:AB1234567');
    });

    test('C-E3: an old line names its traveller by passport, else by the '
        'one name', () {
      final ali = InvoicePerson(
          key: 'P:AB1000001', name: 'Ali Raza', passport: 'AB1000001');
      final omar = InvoicePerson(key: 'L:l9', name: 'Omar Farooq');
      expect(
          personNamedBy('Visa · Ali Raza · Passport AB1000001', const [],
                  [ali, omar])
              ?.key,
          'P:AB1000001');
      expect(
          personNamedBy('Umrah visa', const [ItemDetail('Passport', 'AB1000001')],
                  [ali, omar])
              ?.key,
          'P:AB1000001');
      expect(personNamedBy('Visa · Omar Farooq', const [], [ali, omar])?.key,
          'L:l9');
      expect(personNamedBy('Ziyarat tour', const [], [ali, omar]), isNull);
      // A line with someone else's passport is not theirs.
      expect(
          personNamedBy('Visa · Omar Farooq · Passport ZZ1', const [],
              [ali, omar]),
          isNull);
    });
  });
}
