// Money applied with Excess Amount, against the real AdminRepo on an
// in-memory Firestore (test/support/mem_firestore.dart).
//
// The first test is the audit's exact sequence (LINK-01, 21 December
// 2026): a Rs 300,000 invoice, Rs 100,000 received on it, Rs 150,000
// received on account and applied with Excess Amount, then the invoice
// saved again to correct a phone number. Until this release the save
// read the Rs 150,000 as an advance and put it into the bank a second
// time: Rs 400,000 in the bank for Rs 250,000 received, and a statement
// that said the agency owed the agent Rs 100,000.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_allocation.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/safeguards_api.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_notes.dart' show noteAccounts;
import 'package:mavensfly/features/admin/safeguards.dart' show applyApproved;

import 'support/mem_firestore.dart';
import 'support/signed_in.dart';

late MemStore store;

const _me = StaffMember(
    email: 'accounts@example.test',
    name: 'Accounts',
    department: Department.accounts);
final repo = AdminRepo(_me);

const gill = Party(
    id: 'AG1',
    name: 'Gill Travel',
    type: 'agent',
    code: 'AG-0001',
    phone: '0300-7777777');

const _chart = <Map<String, dynamic>>[
  {'id': 'cash', 'name': 'Cash in Hand', 'type': 'asset', 'isCash': true},
  {'id': 'bank', 'name': 'Bank Account', 'type': 'asset', 'isCash': true},
  {'id': 'ar', 'name': 'Accounts Receivable', 'type': 'asset'},
  {'id': 'ar_agents', 'name': 'Receivable - Travel Agents', 'type': 'asset', 'parentId': 'ar'},
  {'id': 'taxes_payable', 'name': 'Taxes Payable', 'type': 'liability'},
  {'id': 'sales_umrah', 'name': 'Sales - Umrah', 'type': 'income'},
];

const kInv = 'MF-INV-261219-0001';
const kAdv = '$kInv-ADV';
const kOnAccount = 'MF-VCH-261220-000077';

List<FinAccount> _accounts() => [
      for (final a in _chart) FinAccount.fromMap(a['id'] as String, a),
    ];

List<FinTxn> txns() => [
      for (final e in store.col('finTxns'))
        FinTxn.fromMap(e.key.split('/').last, e.value),
    ];

/// The live vouchers carrying [ref].
List<FinTxn> live(String ref) => [
      for (final t in txns())
        if (t.refNo == ref && !t.voided) t,
    ];

InvoiceDoc inv(String id) => InvoiceDoc.fromMap(
    id, Map<String, dynamic>.from(store.docs['invoices/$id']!));

num bank() => accountDisplayBalance(
    _accounts().firstWhere((a) => a.id == 'bank'), txns());

num statement() => partyBalance(gill, txns());

({num debit, num credit}) trial() {
  final rows = trialBalance(_accounts(), txns());
  return (
    debit: rows.fold<num>(0, (s, r) => s + r.debit),
    credit: rows.fold<num>(0, (s, r) => s + r.credit),
  );
}

void seed() {
  store.clear();
  for (final a in _chart) {
    store.docs['finAccounts/${a['id']}'] = {
      ...a,
      'group': '',
      'openingPkr': 0,
      'order': 1,
      'enabled': true,
    };
  }
  store.docs['parties/AG1'] = {...gill.toMap()};
}

/// Rs 150,000 received on Gill's account, for no invoice in particular:
/// a Receipt voucher, as Vouchers › Receipt writes it.
FinTxn onAccount({num amountPkr = 150000}) => FinTxn(
      voucher: VoucherType.receipt,
      date: DateTime(2026, 12, 20),
      debitAccountId: 'bank',
      creditAccountId: 'ar_agents',
      amountPkr: amountPkr,
      partyId: 'AG1',
      description: 'Gill Travel deposit · via Bank Transfer · Ref: MZN-77',
      refNo: kOnAccount,
      createdBy: 'accounts@example.test',
    );

FinTxn txn(String id) => txns().firstWhere((t) => t.id == id);

/// Steps 1 to 4 of the audit's sequence. The invoice's id.
Future<String> stepsOneToFour() async {
  seed();
  // 1. Accounts raises a B2B invoice for Gill Travel: Rs 300,000.
  final saved = await repo.saveInvoice(InvoiceDoc(
    number: kInv,
    partyType: 'b2b',
    agentId: 'AG1',
    customerName: 'Gill Travel',
    agencyName: 'Gill Travel',
    phone: '0300-7777777',
    dept: 'umrah',
    items: const [InvoiceItem(title: 'Umrah package x 2', unitPkr: 300000)],
    paymentMethod: 'Bank Transfer',
    createdAt: DateTime.utc(2026, 12, 19, 5),
  ));
  // 2. Receive payment on the invoice: Rs 100,000 by bank.
  await repo.recordInvoicePayment(inv(saved.id),
      amountPkr: 100000,
      method: 'Bank Transfer',
      paidAt: DateTime(2026, 12, 19),
      reference: 'HBL-1');
  // 3. Rs 150,000 on account.
  store.docs['finTxns/onacc1'] = onAccount().toMap();
  // 4. Excess Amount: the Rs 150,000 is applied to the invoice.
  await repo.allocateExcessAmount(
      txn: txn('onacc1'), invoice: inv(saved.id), amountPkr: 150000);
  return saved.id;
}

/// The same invoice as the editor would send it, with one field changed.
InvoiceDoc edited(InvoiceDoc d, Map<String, dynamic> change) =>
    InvoiceDoc.fromMap(d.id, {...d.toMap(), ...change});

/// A refusal in words containing [text].
Matcher refusal(String text) => throwsA(
    isA<StateError>().having((e) => e.message, 'message', contains(text)));

/// Saves the invoice again as it stands, with [change].
Future<InvoiceSaveResult> resave(String id,
        [Map<String, dynamic> change = const {'phone': '0300-7777778'}]) =>
    repo.saveInvoice(edited(inv(id), change), existingId: id);

Map<String, dynamic> voucher(String id) => store.docs['finTxns/$id']!;

/// A voucher put straight into the ledger, as an earlier version of the
/// console left it.
void put(String id, FinTxn t) => store.docs['finTxns/$id'] = t.toMap();

FinTxn _advance(num amountPkr) => FinTxn(
      voucher: VoucherType.receipt,
      date: DateTime.utc(2026, 12, 19, 5),
      debitAccountId: 'bank',
      creditAccountId: 'ar',
      amountPkr: amountPkr,
      partyId: 'AG1',
      refNo: kAdv,
      description: 'AUTO · Advance on $kInv — Gill Travel',
    );

/// What a credit note posted from the note dialog looks like.
FinTxn _creditNote(
        {List<({String invoiceNumber, num amountPkr})> applied = const []}) =>
    FinTxn(
      voucher: VoucherType.journal,
      date: DateTime(2026, 12, 20),
      debitAccountId: 'sales_umrah',
      creditAccountId: 'ar',
      amountPkr: 20000,
      partyId: 'AG1',
      refNo: 'MF-CN-261220-101530',
      description: 'AUTO · Credit note MF-CN-261220-101530 — Gill Travel: '
          'discount',
      invoiceAllocations: applied,
    );

void main() {
  setUpAll(() async {
    store = await installMemFirestore();
    await installSignedIn();
  });
  setUp(() => store.clear());

  group('Saving an invoice with money applied (R1)', () {
    test('the audit\'s sequence: the bank stays at Rs 250,000', () async {
      final id = await stepsOneToFour();
      expect(bank(), 250000, reason: 'before the save');

      Future<void> saveAndCheck(String phone) async {
        // 5. Accounts saves the invoice again: the phone is corrected.
        final r = await repo.saveInvoice(edited(inv(id), {'phone': phone}),
            existingId: id);
        expect(bank(), 250000,
            reason: 'Rs 250,000 was received: the money applied with Excess '
                'Amount is not an advance');
        expect(live(kAdv), isEmpty);
        expect(statement(), 50000);
        expect(inv(id).paidPkr, 250000);
        expect(inv(id).balancePkr, 50000);
        expect(inv(id).status, 'partial');
        expect(inv(id).phone, phone);
        expect(excessTotalPkr(gill, txns()), 0);
        expect(trial(), (debit: 450000, credit: 450000));
        expect(r.ledgerPosted, isTrue);
        expect(r.reason, isEmpty);
      }

      await saveAndCheck('0300-7777778');
      // And once more: nothing moves on any later save either.
      await saveAndCheck('0300-7777779');
    });

    test('an allocation counts until it is taken off, even on a voucher that '
        'was voided since (audit run C5)', () async {
      final id = await stepsOneToFour();
      // Voided before this release refused it: written straight in.
      voucher('onacc1')['voided'] = true;
      final r = await resave(id);
      expect(live(kAdv), isEmpty,
          reason: 'the bounced Rs 150,000 is not an advance');
      expect(bank(), 100000);
      expect(inv(id).paidPkr, 250000, reason: 'until somebody takes it off');
      expect(r.reason, isEmpty);
    });

    test('a real advance beside applied money is posted, once', () async {
      final id = await stepsOneToFour();
      // Paid typed up from 250,000 to 280,000 in the editor.
      await repo.saveInvoice(edited(inv(id), {'paidPkr': 280000}),
          existingId: id, paidWhenOpened: 250000);
      expect(live(kAdv).single.amountPkr, 30000);
      expect(bank(), 280000);
      await resave(id);
      expect(live(kAdv).single.amountPkr, 30000);
      expect(bank(), 280000);
    });

    test('the vouchers cannot be read: the save stands, the advance is not '
        'touched, and the operator is told', () async {
      final id = await stepsOneToFour();
      store.readFails = (p) => p == 'parties';
      final r = await resave(id);
      expect(r.ledgerPosted, isTrue);
      expect(
          r.reason,
          'The money applied to $kInv with Excess Amount could not be read, '
          'so its advance entry was not posted or changed. Save it again in '
          'a minute.');
      expect(txns().where((t) => t.refNo == kAdv), isEmpty);
      expect(bank(), 250000);
      // A minute later the same save goes through.
      store.readFails = null;
      expect((await resave(id)).reason, isEmpty);
      expect(bank(), 250000);
    });

    test('a customer invoice without an account: the money is found on the '
        'account with its phone and on the one with its name', () async {
      seed();
      store.docs['parties/C1'] =
          const Party(name: 'Bilal Ahmed', phone: '0321-5555555').toMap();
      store.docs['parties/C2'] = const Party(name: 'Sana Tariq').toMap();
      final saved = await repo.saveInvoice(InvoiceDoc(
        number: 'MF-INV-261219-0002',
        customerName: 'Sana Tariq',
        phone: '0321 555 5555', // C1's: the sale is posted to C1
        dept: 'umrah',
        items: const [InvoiceItem(title: 'Umrah visa', unitPkr: 90000)],
        createdAt: DateTime.utc(2026, 12, 19, 5),
      ));
      // The Excess Amount window goes by name: the money is C2's.
      final parties = [
        for (final e in store.col('parties'))
          Party.fromMap(e.key.split('/').last, e.value),
      ];
      expect(partyForInvoice(inv(saved.id), parties)?.id, 'C2');
      expect(live('MF-INV-261219-0002').single.partyId, 'C1');
      put('onacc2', FinTxn.fromMap('', {...onAccount().toMap(), 'partyId': 'C2', 'amountPkr': 40000}));
      await repo.allocateExcessAmount(
          txn: txn('onacc2'), invoice: inv(saved.id), amountPkr: 40000);
      await resave(saved.id);
      expect(live('MF-INV-261219-0002-ADV'), isEmpty);
      expect(bank(), 40000);
      expect(inv(saved.id).paidPkr, 40000);
    });

    test('six accounts with one name: the money is found on the sixth',
        () async {
      seed();
      for (var i = 1; i <= 6; i++) {
        store.docs['parties/N$i'] = Party(
                name: 'Muhammad Ali', phone: '0300-111110$i')
            .toMap();
      }
      final saved = await repo.saveInvoice(InvoiceDoc(
        number: 'MF-INV-261219-0003',
        customerName: 'Muhammad Ali',
        phone: '',
        dept: 'umrah',
        items: const [InvoiceItem(title: 'Umrah visa', unitPkr: 90000)],
        createdAt: DateTime.utc(2026, 12, 19, 5),
      ));
      put('onacc6', FinTxn.fromMap('', {...onAccount().toMap(), 'partyId': 'N6', 'amountPkr': 40000}));
      await repo.allocateExcessAmount(
          txn: txn('onacc6'), invoice: inv(saved.id), amountPkr: 40000);
      await resave(saved.id);
      expect(live('MF-INV-261219-0003-ADV'), isEmpty);
      expect(bank(), 40000);
    });

    test('the invoice moved to another account: its applied money is still '
        'not an advance, on this save and on later ones', () async {
      final id = await stepsOneToFour();
      store.docs['parties/AG2'] =
          const Party(name: 'Al Noor Travels', type: 'agent').toMap();
      // The console has the ledger loaded, as it has on any screen of
      // Accounts.
      final open = AdminRepo(_me, loadedLedger: txns);
      final moved = {
        'agentId': 'AG2',
        'customerName': 'Al Noor Travels',
        'agencyName': 'Al Noor Travels',
        'phone': '0301-2222222',
      };
      await open.saveInvoice(edited(inv(id), moved), existingId: id);
      expect(live(kInv).single.partyId, 'AG2');
      expect(live(kAdv), isEmpty);
      await open.saveInvoice(edited(inv(id), {'notes': 'x'}), existingId: id);
      expect(live(kAdv), isEmpty);
      expect(bank(), 250000);
      // Without a loaded ledger the first save still finds it: by the
      // account the invoice had before.
      final other = await stepsOneToFour();
      store.docs['parties/AG2'] =
          const Party(name: 'Al Noor Travels', type: 'agent').toMap();
      await repo.saveInvoice(edited(inv(other), moved), existingId: other);
      expect(live(kAdv), isEmpty);
    });
  });

  group('An invoice already hit before this release (R2)', () {
    test('its advance entry is left as it is, and the save says so', () async {
      final id = await stepsOneToFour();
      put('adv', _advance(150000)); // what the old save posted
      expect(bank(), 400000);
      final server = FakeServer();
      final r = await server.run(() => resave(id));
      expect(live(kAdv).single.amountPkr, 150000);
      expect(voucher('adv')['voided'], isFalse);
      expect(bank(), 400000, reason: 'the owner decides, not a save');
      expect(r.ledgerPosted, isTrue);
      expect(
          r.reason,
          'Its advance entry $kAdv (Rs 150,000) was left as it is: it may '
          'count money applied with Excess Amount (Rs 150,000) a second '
          'time. Do not void it; report $kInv to the CEO, who decides the '
          'correction.');
      expect(inv(id).phone, '0300-7777778', reason: 'the save itself stands');
      expect(store.docs['invoices/$id']!['ledgerPending'], isTrue);
      expect(store.docs['invoices/$id']!['ledgerError'], r.reason);
      // Where the CEO looks: the activity log and the invoice's History.
      expect([
        for (final a in store.col('activity')) a.value['summary'],
      ], contains('Advance $kAdv left at Rs 150,000: money applied with '
          'Excess Amount (Rs 150,000)'));
      await pumpEventQueue();
      final note = server.history.firstWhere((h) => h['action'] == 'advance kept');
      expect(note['recordId'], id);
      expect(note['note'], r.reason);
    });

    test('the tax-split migration lists it with the same words', () {
      const e = AdvanceNotChanged('Its advance entry was left as it is.');
      expect('$e', 'Its advance entry was left as it is.');
    });

    test('correcting one that also holds a real advance: take off, save, '
        'apply again', () async {
      seed();
      // Rs 30,000 taken when it was raised, Rs 150,000 applied since, and
      // the old save's Rs 180,000 advance that counts the 150,000 twice.
      final saved = await repo.saveInvoice(InvoiceDoc(
        number: kInv,
        partyType: 'b2b',
        agentId: 'AG1',
        customerName: 'Gill Travel',
        phone: '0300-7777777',
        dept: 'umrah',
        items: const [InvoiceItem(title: 'Umrah package x 2', unitPkr: 300000)],
        paidPkr: 30000,
        status: 'partial',
        paymentMethod: 'Bank Transfer',
        createdAt: DateTime.utc(2026, 12, 19, 5),
      ));
      final id = saved.id;
      store.docs['finTxns/onacc1'] = onAccount().toMap();
      await repo.allocateExcessAmount(
          txn: txn('onacc1'), invoice: inv(id), amountPkr: 150000);
      final adv = live(kAdv).single.id;
      voucher(adv)['amountPkr'] = 180000;
      expect(inv(id).paidPkr, 180000);
      expect(bank(), 330000);

      await resave(id);
      expect(live(kAdv).single.amountPkr, 180000, reason: 'kept (R2)');

      await repo.takeOffExcessAllocation(
          txn: txn('onacc1'), invoice: inv(id));
      expect(inv(id).paidPkr, 30000);
      final r = await resave(id);
      expect(r.reason, isEmpty);
      expect(live(kAdv).single.amountPkr, 30000,
          reason: 'lowered to the real advance, not voided');
      expect(live(kAdv).single.id, adv);
      expect(bank(), 180000);

      await repo.allocateExcessAmount(
          txn: txn('onacc1'), invoice: inv(id), amountPkr: 150000);
      expect((await resave(id)).reason, isEmpty);
      expect(live(kAdv).single.amountPkr, 30000);
      expect(bank(), 180000);
      expect(statement(), inv(id).balancePkr);
      expect(statement(), 120000);
    });
  });

  group('Paid on an invoice (R3, R3b)', () {
    test('a copy from before the money was applied is refused, and nothing '
        'is written', () async {
      final id = await stepsOneToFour();
      final stale = edited(inv(id), {'paidPkr': 100000, 'phone': '1'});
      final before = Map.of(store.docs);
      await expectLater(
          repo.saveInvoice(stale, existingId: id),
          refusal('Paid cannot be less than Rs 150,000: that money was '
              'applied to this invoice with Excess Amount ($kOnAccount).'));
      await expectLater(
          repo.saveInvoice(stale, existingId: id, paidWhenOpened: 100000),
          refusal('Paid on $kInv changed while this invoice was open '
              '(Rs 100,000 when it was opened, Rs 250,000 now)'));
      expect(store.docs, before);
      expect(inv(id).paidPkr, 250000);
      expect(live(kAdv), isEmpty);
    });

    test('Paid may be lowered to the applied money, and no further', () async {
      final id = await stepsOneToFour();
      await expectLater(resave(id, {'paidPkr': 149999}),
          refusal('Paid cannot be less than Rs 150,000'));
      await resave(id, {'paidPkr': 150000});
      expect(inv(id).paidPkr, 150000);
    });

    test('a login that cannot read the ledger saves as before', () async {
      final id = await stepsOneToFour();
      store.readFails = (p) => p == 'finTxns';
      await resave(id, {'paidPkr': 100000});
      expect(inv(id).paidPkr, 100000);
    });

    test('an editor open across a Take off cannot save its old Paid', () async {
      final id = await stepsOneToFour();
      final copy = edited(inv(id), {'phone': '0300-7777778'});
      expect(copy.paidPkr, 250000);
      await repo.takeOffExcessAllocation(
          txn: txn('onacc1'), invoice: inv(id));
      expect(inv(id).paidPkr, 100000);
      await expectLater(
          repo.saveInvoice(copy, existingId: id, paidWhenOpened: 250000),
          refusal('Paid on $kInv changed while this invoice was open '
              '(Rs 250,000 when it was opened, Rs 100,000 now), for example '
              'by Excess Amount, Take off or a payment. Nothing was saved. '
              'Close the invoice and open it again.'));
      expect(txns().where((t) => t.refNo == kAdv), isEmpty);
      expect(bank(), 250000);
      expect(inv(id).paidPkr, 100000);
      expect(inv(id).phone, '0300-7777777');
      // Opened again, the same change saves.
      await repo.saveInvoice(edited(inv(id), {'phone': '0300-7777778'}),
          existingId: id, paidWhenOpened: 100000);
      expect(inv(id).phone, '0300-7777778');
      expect(bank(), 250000);
    });

    testWidgets('an approved discount asked for before a Take off is refused '
        'the same way', (t) async {
      late WidgetRef ref;
      await t.pumpWidget(ProviderScope(
        overrides: [adminRepoProvider.overrideWithValue(repo)],
        child: Consumer(builder: (context, r, _) {
          ref = r;
          return const SizedBox();
        }),
      ));
      await t.runAsync(() async {
        final id = await stepsOneToFour();
        final asked = edited(inv(id), {'discountPkr': 10000});
        await repo.takeOffExcessAllocation(
            txn: txn('onacc1'), invoice: inv(id));
        final payload = {
          'docId': id,
          'existingId': id,
          'doc': asked.toMap(),
          'paidWhenOpened': 250000,
        };
        await expectLater(
            FakeServer({
              '/admin/approvals/applied': {'payload': payload},
            }).run(() => applyApproved(
                ref, {'id': 'ap1', 'type': 'discount', 'payload': payload})),
            refusal('Paid on $kInv changed while this invoice was open'));
        expect(inv(id).paidPkr, 100000);
        expect(inv(id).discountPkr, 0);
        expect(bank(), 250000);
        // An approval asked for before this release names no Paid, and is
        // applied as it always was.
        final old = {...payload}..remove('paidWhenOpened');
        await FakeServer({
          '/admin/approvals/applied': {'payload': old},
        }).run(() => applyApproved(
            ref, {'id': 'ap2', 'type': 'discount', 'payload': old}));
        expect(inv(id).discountPkr, 10000);
      });
    });
  });

  group('A voucher with money applied (R4, D6)', () {
    test('cannot be voided, and its amount cannot change; its date and '
        'narration can', () async {
      await stepsOneToFour();
      await expectLater(
          repo.saveDoc('finTxns', 'onacc1', {'voided': true}),
          refusal('$kOnAccount cannot be voided yet: Rs 150,000 of it is '
              'applied to invoice $kInv with Excess Amount. Take it off that '
              'invoice first, then void it. Otherwise the invoice would keep '
              'showing money that was never received.'));
      expect(voucher('onacc1')['voided'], isFalse);
      final day = DateTime(2026, 12, 21).toIso8601String();
      await expectLater(
          repo.saveDoc('finTxns', 'onacc1',
              {'amountPkr': 140000, 'description': 'x', 'date': day}),
          refusal('The amount cannot change yet: Rs 150,000 of $kOnAccount '
              'is applied to invoice $kInv with Excess Amount.'));
      expect(voucher('onacc1')['amountPkr'], 150000);
      expect(voucher('onacc1')['description'], isNot('x'));
      await repo.saveDoc('finTxns', 'onacc1',
          {'amountPkr': 150000, 'description': 'x', 'date': day});
      expect(voucher('onacc1')['description'], 'x');
      expect(voucher('onacc1')['date'], day);
      // Reconciling, approving and restoring are not this check's business.
      await repo.saveDoc('finTxns', 'onacc1', {'reconciled': true});
      await repo.saveDoc('finTxns', 'onacc1', {'voided': false});
      expect(voucher('onacc1')['reconciled'], isTrue);
    });

    test('the invoices could not be checked: refused, without claiming what '
        'was not read', () async {
      await stepsOneToFour();
      store.readFails = (p) => p == 'invoices';
      await expectLater(
          repo.saveDoc('finTxns', 'onacc1', {'voided': true}),
          refusal('Not changed: $kOnAccount carries money applied with '
              'Excess Amount, and the invoices it names could not be checked '
              'just now. Try again in a minute.'));
      store.readFails = (p) => p == 'finTxns/onacc1';
      await expectLater(
          repo.saveDoc('finTxns', 'onacc1', {'voided': true}),
          refusal('Not changed: this entry could not be read just now'));
      expect(voucher('onacc1')['voided'], isFalse);
    });

    test('the invoices it names are read from the database, whatever a '
        'screen has loaded', () async {
      final id = await stepsOneToFour();
      final lines = [
        txn('onacc1'),
        FinTxn.fromMap('b', {
          ...onAccount().toMap(),
          'invoiceAllocations': [
            {'invoiceNumber': kInv, 'amountPkr': 1},
            {'invoiceNumber': 'MF-INV-261219-0009', 'amountPkr': 1},
          ],
        }),
      ];
      expect([for (final d in (await repo.invoicesNamedBy(lines))!) d.id], [id]);
      store.readFails = (p) => p == 'invoices';
      expect(await repo.invoicesNamedBy(lines), isNull);
      // A line without allocations asks for nothing.
      expect(await repo.invoicesNamedBy([onAccount()]), isEmpty);
    });

    test('an allocation to a cancelled or a deleted invoice does not lock it',
        () async {
      final id = await stepsOneToFour();
      store.docs['invoices/$id']!['status'] = 'cancelled';
      await repo.saveDoc('finTxns', 'onacc1', {'voided': true});
      expect(voucher('onacc1')['voided'], isTrue);
      voucher('onacc1')['voided'] = false;
      store.docs.remove('invoices/$id');
      await repo.saveDoc('finTxns', 'onacc1', {'voided': true});
      expect(voucher('onacc1')['voided'], isTrue);
    });

    test('an ordinary voucher is voided as before, with one read more',
        () async {
      seed();
      put('onacc1', onAccount());
      store.readFails = (p) => p == 'invoices';
      await repo.saveDoc('finTxns', 'onacc1', {'voided': true});
      expect(voucher('onacc1')['voided'], isTrue);
      // A whole voucher (the booking import) is not an edit of this kind.
      store.readFails = (p) => p.startsWith('finTxns');
      await repo.saveDoc('finTxns', 'import1', onAccount().toMap());
      expect(voucher('import1')['amountPkr'], 150000);
    });

    test('money of a voucher voided meanwhile cannot be applied', () async {
      final id = await stepsOneToFour();
      await repo.takeOffExcessAllocation(
          txn: txn('onacc1'), invoice: inv(id));
      final shown = txn('onacc1');
      await repo.saveDoc('finTxns', 'onacc1', {'voided': true});
      await expectLater(
          repo.allocateExcessAmount(
              txn: shown, invoice: inv(id), amountPkr: 150000),
          refusal('Not applied: $kOnAccount was voided.'));
      expect(inv(id).paidPkr, 100000);
    });
  });

  group('Take off (R5)', () {
    test('a bounced cheque, done right: taken off, then voided', () async {
      final id = await stepsOneToFour();
      final server = FakeServer();
      await server.run(() => repo.takeOffExcessAllocation(
          txn: txn('onacc1'),
          invoice: inv(id),
          books: const Books(closedThrough: '2026-11')));
      expect(inv(id).paidPkr, 100000);
      expect(inv(id).status, 'partial');
      expect(voucher('onacc1')['invoiceAllocations'], isEmpty);
      expect(excessTotalPkr(gill, txns()), 150000);
      expect(bank(), 250000, reason: 'nothing is posted');
      expect(statement(), 50000);
      expect(trial(), (debit: 450000, credit: 450000));
      await pumpEventQueue();
      expect(server.history.single, {
        'recordId': id,
        'number': kInv,
        'kind': 'invoice',
        'action': 'taken off',
        'note': 'Rs 150,000 from $kOnAccount taken off (Excess Amount)',
        'changes': [
          {'field': 'Paid', 'from': 'Rs 250,000', 'to': 'Rs 100,000'},
        ],
      });
      // A save of a fresh copy posts nothing.
      await resave(id);
      expect(txns().where((t) => t.refNo == kAdv), isEmpty);
      expect(bank(), 250000);
      // The voucher is an ordinary one again.
      await repo.saveDoc('finTxns', 'onacc1', {'voided': true});
      expect(statement(), 200000);
      expect(inv(id).balancePkr, 200000);
      expect(bank(), 100000);
    });

    test('takes the whole of one voucher off one invoice, and nothing else',
        () async {
      final id = await stepsOneToFour();
      // The same voucher applied twice to this invoice and once to another.
      voucher('onacc1')['invoiceAllocations'] = [
        {'invoiceNumber': kInv, 'amountPkr': 100000},
        {'invoiceNumber': 'MF-INV-261219-0009', 'amountPkr': 20000},
        {'invoiceNumber': kInv, 'amountPkr': 30000},
      ];
      store.docs['invoices/$id']!['paidPkr'] = 230000;
      await repo.takeOffExcessAllocation(
          txn: txn('onacc1'), invoice: inv(id));
      expect(inv(id).paidPkr, 100000);
      expect(voucher('onacc1')['invoiceAllocations'], [
        {'invoiceNumber': 'MF-INV-261219-0009', 'amountPkr': 20000},
      ]);
      expect(excessTotalPkr(gill, txns()), 130000);
      await expectLater(
          repo.takeOffExcessAllocation(txn: txn('onacc1'), invoice: inv(id)),
          refusal('Nothing from $kOnAccount is applied to $kInv any more.'));
      expect(inv(id).paidPkr, 100000);
    });

    test('Paid typed below the applied money earlier: the money still comes '
        'off, and Paid is what stays applied', () async {
      final id = await stepsOneToFour();
      put('cn', _creditNote(applied: [(invoiceNumber: kInv, amountPkr: 20000)]));
      store.docs['invoices/$id']!['paidPkr'] = 50000;
      await repo.takeOffExcessAllocation(
          txn: txn('onacc1'), invoice: inv(id));
      expect(inv(id).paidPkr, 20000);
      expect(inv(id).status, 'partial');
      expect(voucher('cn')['invoiceAllocations'], hasLength(1));
      // What stays could not be read: nothing is changed.
      store.readFails = (p) => p == 'parties';
      await expectLater(
          repo.takeOffExcessAllocation(txn: txn('cn'), invoice: inv(id)),
          refusal('Not taken off: the money applied to $kInv with Excess '
              'Amount could not be read just now. Try again in a minute.'));
      expect(inv(id).paidPkr, 20000);
    });

    test('works on a voucher voided before this release', () async {
      final id = await stepsOneToFour();
      voucher('onacc1')['voided'] = true;
      await repo.takeOffExcessAllocation(
          txn: txn('onacc1'), invoice: inv(id));
      expect(inv(id).paidPkr, 100000);
      expect(statement(), inv(id).balancePkr,
          reason: 'the invoice shows what is owed again');
    });

    test('the only money received comes off: the invoice is unpaid', () async {
      final id = await stepsOneToFour();
      store.docs['invoices/$id']!['paidPkr'] = 150000;
      await repo.takeOffExcessAllocation(
          txn: txn('onacc1'), invoice: inv(id));
      expect(inv(id).paidPkr, 0);
      expect(inv(id).status, 'unpaid');
    });

    test('refused on a cancelled invoice and in a closed month', () async {
      final id = await stepsOneToFour();
      final before = Map.of(store.docs);
      final server = FakeServer();
      await server.run(() => expectLater(
          repo.takeOffExcessAllocation(
              txn: txn('onacc1'),
              invoice: inv(id),
              books: const Books(closedThrough: '2026-12')),
          refusal('$kOnAccount is dated 20 Dec 2026 and December 2026 is '
              'closed, so its money cannot be taken off. Ask the CEO to '
              'reopen December.')));
      expect(server.sent, isEmpty, reason: 'the repository asks no server');
      expect(store.docs, before);
      store.docs['invoices/$id']!['status'] = 'cancelled';
      await expectLater(
          repo.takeOffExcessAllocation(txn: txn('onacc1'), invoice: inv(id)),
          refusal('$kInv is cancelled and its money was refunded when it was '
              'cancelled, so nothing can be taken off it.'));
      expect(inv(id).paidPkr, 250000);
    });

    test('pressed twice at once, the money comes off once', () async {
      final id = await stepsOneToFour();
      final shown = inv(id);
      final results = await Future.wait([
        for (var i = 0; i < 2; i++)
          repo
              .takeOffExcessAllocation(txn: txn('onacc1'), invoice: shown)
              .then((_) => 'done', onError: (Object e) => '$e'),
      ]);
      expect(results.where((r) => r == 'done'), hasLength(1));
      expect(results.last, contains('is applied to $kInv any more'));
      expect(inv(id).paidPkr, 100000);
    });
  });

  group('The number of an applied note typed again (R6)', () {
    Future<void> note({num amount = 20000, bool credit = true, String party = 'AG1',
        String reason = 'discount'}) {
      final a = noteAccounts(credit: credit, vendor: false, dept: 'umrah');
      return repo.autoPost(
          voucher: VoucherType.journal,
          refNo: 'MF-CN-261220-101530',
          amountPkr: amount,
          debitAccountId: a.debit,
          creditAccountId: a.credit,
          description: '${credit ? 'Credit' : 'Debit'} note '
              'MF-CN-261220-101530 — Gill Travel: $reason',
          partyId: party,
          date: DateTime(2026, 12, 20));
    }

    setUp(() {
      seed();
      put('cn', _creditNote(applied: [(invoiceNumber: kInv, amountPkr: 20000)]));
    });

    const says = 'MF-CN-261220-101530 is applied to invoice $kInv with '
        'Excess Amount, so its amount, account and party cannot change. Give '
        'this note a new number, or take MF-CN-261220-101530 off that '
        'invoice first.';

    test('another amount or another party is refused', () async {
      final before = Map.of(voucher('cn'));
      await expectLater(note(amount: 12000), refusal(says));
      await expectLater(note(party: 'AG2'), refusal(says));
      expect(voucher('cn'), before);
    });

    test('a debit note under it is refused: the same amount and party, but '
        'the accounts swapped', () async {
      await expectLater(note(credit: false), refusal(says));
      expect(voucher('cn')['debitAccountId'], 'sales_umrah');
      expect(voucher('cn')['creditAccountId'], 'ar');
    });

    test('its narration may still be put right, and a note not applied is '
        'replaced as before', () async {
      await note(reason: 'late flight');
      expect(voucher('cn')['description'], contains('late flight'));
      put('cn', _creditNote());
      await note(amount: 12000);
      expect(voucher('cn')['amountPkr'], 12000);
    });
  });

  group('Deleting an invoice (R7)', () {
    test('refused while money is applied; allowed after Take off', () async {
      final id = await stepsOneToFour();
      await expectLater(
          repo.deleteInvoiceDoc(inv(id)),
          refusal('$kInv cannot be deleted yet: Rs 150,000 from $kOnAccount '
              'is applied to it with Excess Amount. Take it off first (Excess '
              'Amount › Take off), then delete.'));
      expect(store.docs, contains('invoices/$id'));
      expect(live(kInv), hasLength(1));
      store.readFails = (p) => p == 'parties';
      await expectLater(
          repo.deleteInvoiceDoc(inv(id)),
          refusal('Not deleted: the money applied with Excess Amount could '
              'not be checked. Try again.'));
      store.readFails = null;
      await repo.takeOffExcessAllocation(
          txn: txn('onacc1'), invoice: inv(id));
      await repo.deleteInvoiceDoc(inv(id));
      expect(store.docs, isNot(contains('invoices/$id')));
    });

    test('a receipt document is not checked, nor a cancelled invoice: its '
        'money was refunded and cannot be taken off', () async {
      final id = await stepsOneToFour();
      final receipt = store
          .col('invoices')
          .firstWhere((e) => e.value['kind'] == 'receipt')
          .key
          .split('/')
          .last;
      store.readFails = (p) => p == 'parties';
      await repo.deleteInvoiceDoc(inv(receipt));
      expect(store.docs, isNot(contains('invoices/$receipt')));
      store.docs['invoices/$id']!['status'] = 'cancelled';
      await repo.deleteInvoiceDoc(inv(id));
      expect(store.docs, isNot(contains('invoices/$id')));
    });
  });

  group('What the History says (R8)', () {
    test('a receipt is allocated, a credit note is credited', () async {
      final id = await stepsOneToFour();
      put('cn', _creditNote());
      put('onacc2', FinTxn.fromMap('', {...onAccount(amountPkr: 10000).toMap(), 'refNo': 'MF-VCH-261220-000078'}));
      final server = FakeServer();
      await server.run(() async {
        await repo.allocateExcessAmount(
            txn: txn('cn'), invoice: inv(id), amountPkr: 20000);
        await repo.allocateExcessAmount(
            txn: txn('onacc2'), invoice: inv(id), amountPkr: 10000);
      });
      await pumpEventQueue();
      expect([
        for (final h in server.history) (h['action'], h['note']),
      ], [
        (
          'credited',
          'Rs 20,000 credited from Credit note MF-CN-261220-101530 '
              '(Excess Amount)'
        ),
        (
          'payment',
          'Rs 10,000 allocated from excess payment MF-VCH-261220-000078'
        ),
      ]);
      expect(inv(id).paidPkr, 280000);
    });
  });
}
