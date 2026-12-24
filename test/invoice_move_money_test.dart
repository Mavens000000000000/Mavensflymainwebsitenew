// An invoice that goes to another account after money was received on it
// (audit 29, invoices-E1). The sale followed the invoice; the receipts, the
// papers and the balance did not: the first agent kept a credit for money he
// never sent, and the right one was asked for the whole amount again.
//
// The real AdminRepo and the real invoice form on the in-memory Firestore.
// Every write meets the part of firestore.rules that applies to it, written
// out again in [_rules]; the rules file itself runs on GitHub's emulator
// (tool/rules/rules.test.mjs). All amounts are worked out by hand.
//
//   Sample Agency One  has invoice …0007 of PKR 45,000 and pays 20,000 of it:
//   he owes 25,000. The invoice belongs to Sample Agency Two.
//
//   Move:  One owes 0,        Two owes 25,000,  the invoice is paid 20,000.
//   Leave: One owes -20,000,  Two owes 45,000,  the invoice is unpaid.
//
// ignore_for_file: depend_on_referenced_packages
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_allocation.dart';
import 'package:mavensfly/data/invoice_money_move.dart';
import 'package:mavensfly/data/invoice_payment.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/repositories.dart'
    show packagesProvider, paymentSettingsProvider;
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/finance_statement.dart'
    show statementInvoiceNo;
import 'package:mavensfly/features/admin/general_ledger.dart'
    show ledgerInvoiceOf;
import 'package:mavensfly/features/admin/invoice_money_question.dart';
import 'package:mavensfly/features/admin/receipt_edit_dialog.dart';
import 'package:mavensfly/features/admin/safeguards.dart' show applyApproved;
import 'package:mavensfly/features/admin/widgets/console_components.dart'
    show MoneyField;

import 'support/mem_firestore_costs.dart';
import 'support/test_output.dart';

// ── Who is signed in, and what the server answers ─────────────────────────

class _Auth extends FirebaseAuthPlatform {
  _Auth() : super();
  _User? _u;
  @override
  FirebaseAuthPlatform delegateFor({required FirebaseApp app}) => this;
  @override
  FirebaseAuthPlatform setInitialValues(
          {InternalUserDetails? currentUser, String? languageCode}) =>
      this;
  @override
  UserPlatform? get currentUser => _u ??= _User(this);
}

class _Mf extends MultiFactorPlatform {
  _Mf(super.auth);
}

class _User extends UserPlatform {
  _User(FirebaseAuthPlatform auth)
      : super(
            auth,
            _Mf(auth),
            InternalUserDetails(
                userInfo: InternalUserInfo(
                    uid: 'u-acc',
                    email: 'accounts-desk',
                    isAnonymous: false,
                    isEmailVerified: true),
                providerData: []));
  @override
  Future<String?> getIdToken(bool forceRefresh) async => 'tok';
}

/// What the console sent to the server, by path.
final sent = <(String, Map<String, dynamic>)>[];
List<Map<String, dynamic>> sentTo(String path) =>
    [for (final (p, b) in sent) if (p == path) b];

var approvalLimit = 1000000;

http.Client _api() => MockClient((r) async {
      final path = r.url.path.split('/admin/').last;
      if (r.body.isNotEmpty) {
        sent.add((path, json.decode(r.body) as Map<String, dynamic>));
      }
      Map<String, Object?> agent(Party p) => {
            'id': p.id,
            'name': p.name,
            'code': p.code,
            'phone': p.phone,
            'email': '',
          };
      final Object? out = switch (path) {
        'books' => {
            'closedThrough': store.docs['settings/books']?['closedThrough'],
            'approvalLimitPkr': approvalLimit,
          },
        'quotation-agents' => {
            'ok': true,
            'agents': [agent(one), agent(two), agent(three)],
          },
        'quick-customers' => {
            'ok': true,
            'agents': [agent(walkIn), agent(walkInTwo)],
          },
        'record-history' ||
        'party-accounts/sync' ||
        'posting/link-invoice' ||
        'posting/sync-invoice' ||
        'invoice-ledger' ||
        'approvals' =>
          {'ok': true},
        'approvals/applied' => {'payload': approved},
        _ => null,
      };
      return http.Response(json.encode(out ?? {'error': 'not in this test'}),
          out == null ? 404 : 200);
    });

Map<String, dynamic>? approved;

const _accounts = StaffMember(
  email: 'accounts-desk',
  name: 'Test Accountant',
  department: Department.accounts,
  enabled: true,
  permsConfigured: true,
  perms: {
    'invoices.view': true,
    'invoices.create': true,
    'invoices.edit': true,
    'accounts.view': true,
  },
);
const _sales = StaffMember(
  email: 'sales-desk',
  name: 'Test Salesperson',
  department: Department.sales,
  enabled: true,
  permsConfigured: true,
  perms: {'invoices.view': true, 'invoices.create': true, 'invoices.edit': true},
);

// ── The accounts ──────────────────────────────────────────────────────────

const one = Party(
    id: 'ag-one', name: 'Sample Agency One', type: 'agent', code: 'AG-0001',
    phone: '0300 0000001');
const two = Party(
    id: 'ag-two', name: 'Sample Agency Two', type: 'agent', code: 'AG-0002',
    phone: '0300 0000002');
const three = Party(
    id: 'ag-three', name: 'Sample Agency Three', type: 'agent', code: 'AG-0003',
    phone: '0300 0000003', accountId: 'ar_partners');
const walkIn = Party(
    id: 'cu-one', name: 'Test Traveller One', phone: '0301 0000001');
const walkInTwo = Party(
    id: 'cu-two', name: 'Test Traveller Two', phone: '0301 0000002');

/// The second bank of the business, beside the main one.
const _bankTwo = FinAccount(
    id: 'bank_two', name: 'Second Bank', type: AccountType.asset,
    group: 'Cash & Bank', isCash: true);

late MemStore store;
late AdminRepo repo;

final _raised = DateTime.utc(2026, 12, 21, 9);
final _paidOn = DateTime.utc(2026, 12, 21, 10);
const _no = 'MF-INV-20261221-0007';
const _rcp = 'MF-RCP-20261221-0007';

/// The part of firestore.rules these writes meet: `isAccounts`, `booksOpen`,
/// `invoiceDeptAgrees`, `fxAgrees` and who may approve or void. [accounts]
/// is false for a login of a selling desk, [approves] for one without the
/// approve right.
String? Function(String, Map<String, dynamic>?, Map<String, dynamic>?,
        Map<String, dynamic>? Function(String))
    _rules({bool accounts = true, bool approves = true}) =>
        (path, was, now, stored) {
          const no = 'permission-denied';
          if (path.startsWith('parties/')) return accounts ? null : no;
          if (path.startsWith('finAccounts/')) return accounts ? null : no;
          if (path.startsWith('invoices/')) return now == null ? no : null;
          if (!path.startsWith('finTxns/')) return null;
          if (!accounts || now == null) return no;
          final until = '${stored('settings/books')?['closedUntilIso'] ?? ''}';
          bool open(Map<String, dynamic> e) =>
              '${e['date'] ?? ''}'.compareTo(until) >= 0;
          if (!open(now) || (was != null && !open(was))) return no;
          final id = '${now['invoiceId'] ?? ''}';
          final inv = id.isEmpty ? null : stored('invoices/$id');
          if (inv != null && inv['dept'] != now['dept']) return no;
          final cur = now['currency'] ?? 'PKR';
          if (cur != 'PKR') {
            final fx = (now['amountFx'] as num) * (now['fxRate'] as num);
            if (((now['amountPkr'] as num) - fx).abs() > 1) return no;
          }
          if (approves) return null;
          if (was == null) return now['approved'] == false ? null : no;
          return was['approved'] == now['approved'] &&
                  was['voided'] == now['voided']
              ? null
              : no;
        };

// ── Reading the books back ────────────────────────────────────────────────

List<FinTxn> get txns => [
      for (final e in store.col('finTxns'))
        FinTxn.fromMap(e.key.split('/').last, e.value),
    ];
Map<String, dynamic> entry(String ref) => store
    .col('finTxns')
    .map((e) => e.value)
    .singleWhere((m) => m['refNo'] == ref);
InvoiceDoc doc(String id) => InvoiceDoc.fromMap(id, store.docs['invoices/$id']!);

/// What an account owes on its statement.
num owes(Party p) => partyBalance(p, txns);

/// All the money received into cash and banks. Whoever it belongs to, it is
/// the same money.
num get takenIn => txns
    .where((t) => t.voucher == VoucherType.receipt && isLiveTxn(t))
    .fold(0, (a, t) => a + t.amountPkr);

/// The whole database, to see that nothing at all was written.
String get everything => json.encode(store.docs);

/// The invoice, its entries and its papers say the same thing: they name one
/// account, stand under its sub-head, and add up to the invoice's Paid.
void agrees(String invoiceId, Party on) {
  final inv = doc(invoiceId);
  expect(inv.agentId.isEmpty || inv.agentId == on.id, isTrue);
  expect(inv.customerName, on.name);
  final mine = txns.where((t) => t.invoiceId == invoiceId && !t.voided);
  final head = subHeadIdOf(on);
  for (final t in mine) {
    if (t.partyId == null) continue; // an exchange difference has none
    expect(t.partyId, on.id, reason: t.refNo);
    expect(t.description, contains(on.name), reason: t.refNo);
    expect(
        t.voucher == VoucherType.receipt ? t.creditAccountId : t.debitAccountId,
        head,
        reason: t.refNo);
  }
  final received = mine.where((t) => t.voucher == VoucherType.receipt);
  final put = txns.where((t) => !t.voided).expand((t) => t.invoiceAllocations)
      .where((a) => a.invoiceNumber == inv.number);
  expect(
      inv.paidPkr,
      received.fold<num>(0, (a, t) => a + t.amountPkr) +
          put.fold<num>(0, (a, x) => a + x.amountPkr));
  for (final t in received) {
    if (t.refNo.endsWith('-ADV')) continue;
    final paper = doc(t.refNo);
    expect(paper.customerName, on.name, reason: t.refNo);
    expect(paper.agencyName, inv.agencyName, reason: t.refNo);
    expect(paper.agentId, on.isAgent ? on.id : '', reason: t.refNo);
    expect(paper.phone, on.phone, reason: t.refNo);
    expect(paper.relatedNumber, inv.number, reason: t.refNo);
    expect(statementInvoiceNo(t, {inv.number: inv}), inv.number);
  }
}

/// Money that stayed with [on]: its entry and its paper name no invoice, and
/// Excess Amount offers it for the account's other invoices.
void onAccount(String ref, Party on, num amountPkr) {
  final t = txns.singleWhere((t) => t.refNo == ref);
  expect(t.partyId, on.id);
  expect(t.amountPkr, amountPkr);
  expect(t.invoiceId ?? '', '');
  expect(t.offInvoice, _no);
  expect(t.description, contains('Payment on account — ${on.name}'));
  expect(ledgerInvoiceOf(t), isNull);
  final inv = InvoiceDoc.fromMap('inv1', store.docs['invoices/inv1']!);
  expect(statementInvoiceNo(t, {_no: inv}), '');
  expect(excessSources(on, txns).map((s) => s.txn.refNo), contains(ref));
  final paper = store.docs['invoices/$ref'];
  if (paper == null) return; // an advance never had one
  final p = InvoiceDoc.fromMap(ref, paper);
  expect(p.relatedNumber, isNull);
  expect(invoiceNumberOfReceipt(p), '');
  expect(p.totalPkr, amountPkr);
  expect(p.paidPkr, amountPkr);
  expect(p.customerName, on.name);
  expect(p.items.single.title, startsWith('Payment on account'));
}

// ── Doing what a clerk does ───────────────────────────────────────────────

InvoiceDoc invoice(
        {String id = 'inv1',
        String number = _no,
        Party on = one,
        num price = 45000,
        num paid = 0,
        String dept = 'visas',
        DateTime? at}) =>
    InvoiceDoc(
      id: id,
      number: number,
      partyType: on.isAgent ? 'b2b' : 'b2c',
      agentId: on.isAgent ? on.id : '',
      customerName: on.name,
      agencyName: on.isAgent ? on.name : '',
      phone: on.phone,
      dept: dept,
      items: [InvoiceItem(title: 'Umrah visa · Test Traveller One', unitPkr: price)],
      paidPkr: paid,
      status: paid <= 0 ? 'unpaid' : paid < price ? 'partial' : 'paid',
      paymentMethod: paid > 0 ? 'Cash' : null,
      createdBy: 'accounts-desk',
      createdAt: at ?? _raised,
    );

/// The same invoice on another account, as the form hands it over.
InvoiceDoc onAnother(InvoiceDoc d, Party on, {num? paid, num? price}) =>
    InvoiceDoc.fromMap(d.id, {
      ...d.toMap(),
      'partyType': on.isAgent ? 'b2b' : 'b2c',
      'agentId': on.isAgent ? on.id : '',
      'customerName': on.name,
      'agencyName': on.isAgent ? on.name : '',
      'phone': on.phone,
      'paidPkr': ?paid,
      if (price != null)
        'items': [InvoiceItem(title: 'Umrah visa', unitPkr: price).toMap()],
    });

Future<InvoiceDoc> raise(InvoiceDoc d) async {
  // Under a chosen id, so the tests can name it. The save writes over an
  // invoice that is there: one saved under an id that is gone was deleted
  // in the meantime, and is refused.
  store.docs['invoices/${d.id}'] = d.toMap();
  final r = await repo.saveInvoice(d, existingId: d.id);
  expect(r.ledgerPosted, isTrue, reason: r.reason);
  await settle();
  return doc(d.id);
}

Future<InvoiceDoc> receive(String invoiceId, num amountPkr,
    {String method = 'Bank Transfer', String reference = 'TT-1'}) async {
  final receipt = await repo.recordInvoicePayment(doc(invoiceId),
      amountPkr: amountPkr,
      method: method,
      paidAt: _paidOn,
      reference: reference,
      accountId: method == 'Cash' ? null : 'bank_two');
  await settle();
  return receipt;
}

/// Everything that was started and not waited for is done, and the entries
/// stand under their sub-heads as the server files them after each post.
Future<void> settle() async {
  await pumpEventQueue(times: 60);
  for (final e in store.col('finTxns')) {
    final p = store.docs['parties/${e.value['partyId']}'];
    if (p == null) continue;
    final head = subHeadIdOf(Party.fromMap('x', p));
    for (final side in ['debitAccountId', 'creditAccountId']) {
      if (e.value[side] == kAccountsReceivableId) e.value[side] = head;
    }
  }
}

/// Saves [d] for its new account with [answer], through the question.
Future<InvoiceMoney> answer(InvoiceDoc d, InvoiceMoneyAnswer how,
    {InvoiceDoc? opened}) async {
  final money = (await repo.moneyOnMovedInvoice(opened ?? doc(d.id), d))!;
  final saved = await repo.saveInvoiceWithMoney(money.invoiceAfter(d, how),
      money: money, answer: how);
  expect(saved.ledgerPosted, isTrue, reason: saved.reason);
  await settle();
  return money;
}

const move = InvoiceMoneyAnswer.move;
const leave = InvoiceMoneyAnswer.leave;

/// The words an action is refused with.
Future<String> refusal(Future<Object?> Function() act) async {
  try {
    await act();
  } on StateError catch (e) {
    return e.message;
  }
  fail('It was not refused.');
}

void run(String name, Future<void> Function() body) =>
    test(name, () => http.runWithClient(body, _api));

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    store = await installMemFirestore();
    FirebaseAuthPlatform.instance = _Auth();
    Future<void> font(String family, String file) => (FontLoader(family)
          ..addFont(File('assets/google_fonts/$file')
              .readAsBytes()
              .then((b) => ByteData.view(b.buffer))))
        .load();
    await font('Inter', 'Inter-Regular.ttf');
    await font('Roboto', 'Inter-Regular.ttf');
    await font('Inter_w400', 'Inter-Regular.ttf');
    await font('Inter_w500', 'Inter-Medium.ttf');
    await font('Inter_w600', 'Inter-SemiBold.ttf');
    await font('Inter_w700', 'Inter-Bold.ttf');
    await loadMaterialIconsFont();
  });
  setUp(() {
    store.clear();
    store.refuse = _rules();
    // Errors inside a transaction lose their words, as on the live console.
    store.asOnTheWeb = true;
    sent.clear();
    approvalLimit = 1000000;
    approved = null;
    repo = AdminRepo(_accounts);
    for (final p in [one, two, three, walkIn, walkInTwo]) {
      store.docs['parties/${p.id}'] = p.toMap();
    }
    store.docs['finAccounts/bank_two'] = _bankTwo.toMap();
  });

  group('A payment', () {
    run('moves with the invoice', () async {
      final inv = await raise(invoice());
      await receive('inv1', 20000);
      expect((owes(one), owes(two)), (25000, 0));
      final asked = await answer(onAnother(doc('inv1'), two), move);
      expect(asked.title, 'Rs 20,000 is already received');
      expect(asked.lead,
          '$_no goes from Sample Agency One to Sample Agency Two.');
      expect(asked.moveLabel, 'Move Rs 20,000 to Sample Agency Two');
      expect(asked.leaveLabel, 'Leave it with Sample Agency One');
      expect((owes(one), owes(two)), (0, 25000));
      expect(takenIn, 20000);
      final after = doc('inv1');
      expect((after.paidPkr, after.balancePkr, after.status),
          (20000, 25000, 'partial'));
      agrees('inv1', two);
      // Only the name was replaced in its words, and the bank it came into,
      // its day and its number stand.
      final e = entry('$_rcp-P20000');
      expect(e['description'],
          'AUTO · Payment $_no — Sample Agency Two via Bank Transfer · Ref: TT-1');
      expect(e['debitAccountId'], 'bank_two');
      expect(e['date'], _paidOn.toIso8601String());
      expect(doc('$_rcp-P20000').notes, 'Ref: TT-1');
      expect(inv.createdAt, after.createdAt);
    });

    run('stays with the first account as money on account', () async {
      await raise(invoice());
      await receive('inv1', 20000);
      await answer(onAnother(doc('inv1'), two), leave);
      expect((owes(one), owes(two)), (-20000, 45000));
      expect(takenIn, 20000);
      final after = doc('inv1');
      expect((after.paidPkr, after.balancePkr, after.status),
          (0, 45000, 'unpaid'));
      expect((after.paidAt, after.paymentMethod), (null, null));
      agrees('inv1', two);
      onAccount('$_rcp-P20000', one, 20000);
      expect(excessTotalPkr(one, txns), 20000);
      // The statement of One does not say where the invoice went.
      expect(entry('$_rcp-P20000')['description'],
          'AUTO · Payment on account — Sample Agency One via Bank Transfer '
          '· Ref: TT-1 · was on $_no');
    });

    run('in full moves with the paper that carries the invoice', () async {
      await raise(invoice());
      await repo.markInvoicePaid(doc('inv1'), 'Cash');
      await settle();
      expect((owes(one), doc('inv1').status), (0, 'paid'));
      await answer(onAnother(doc('inv1'), two), move);
      expect((owes(one), owes(two)), (0, 0));
      expect(doc('inv1').status, 'paid');
      expect(doc(_rcp).items.single.title, 'Umrah visa · Test Traveller One');
      agrees('inv1', two);
    });

    run('in full stays: the paper is one payment on account', () async {
      await raise(invoice());
      await repo.markInvoicePaid(doc('inv1'), 'Cash');
      await settle();
      await answer(onAnother(doc('inv1'), two), leave);
      expect((owes(one), owes(two)), (-45000, 45000));
      expect(doc('inv1').status, 'unpaid');
      onAccount(_rcp, one, 45000);
      // What Two gives when the invoice is handed over is new money.
      await repo.saveInvoice(onAnother(doc('inv1'), two, paid: 5000),
          existingId: 'inv1');
      await settle();
      expect((owes(one), owes(two), takenIn), (-45000, 40000, 50000));
      agrees('inv1', two);
    });

    run('goes back with the invoice, and everything is as it was', () async {
      await raise(invoice());
      await receive('inv1', 20000);
      await answer(onAnother(doc('inv1'), two), move);
      await answer(onAnother(doc('inv1'), one), move);
      expect((owes(one), owes(two), takenIn), (25000, 0, 20000));
      agrees('inv1', one);
    });

    run('is asked about again at the next move, and at no other save',
        () async {
      await raise(invoice());
      await receive('inv1', 20000);
      await answer(onAnother(doc('inv1'), two), move);
      expect(await repo.moneyOnMovedInvoice(doc('inv1'), doc('inv1')), isNull);
      final before = everything;
      final again = await repo.saveInvoice(doc('inv1'), existingId: 'inv1');
      await settle();
      expect(again.ledgerPosted, isTrue);
      expect(json.decode(everything)['invoices/inv1'],
          json.decode(before)['invoices/inv1']);
      expect((owes(one), owes(two), takenIn), (0, 25000, 20000));
    });

    run('that waits for approval keeps waiting, on its new account', () async {
      repo = AdminRepo(_accounts, canApprovePostings: false);
      store.refuse = _rules(approves: false);
      await raise(invoice());
      await receive('inv1', 20000);
      for (final e in store.col('finTxns')) {
        if (e.value['voucher'] == 'sale') e.value['approved'] = true;
      }
      expect(entry('$_rcp-P20000')['approved'], false);
      expect(owes(one), 45000, reason: 'it counts once it is approved');
      final asked = await answer(onAnother(doc('inv1'), two), move);
      expect(asked.receipts.single.waiting, isTrue);
      expect(entry('$_rcp-P20000')['approved'], false);
      expect((owes(one), owes(two)), (0, 45000));
      entry('$_rcp-P20000')['approved'] = true;
      expect((owes(one), owes(two)), (0, 25000));
      agrees('inv1', two);
    });

    run('that was voided stays where it is and never comes back', () async {
      await raise(invoice());
      await receive('inv1', 20000);
      await receive('inv1', 5000, method: 'Cash');
      entry('$_rcp-P20000')['voided'] = true; // voided by hand in Vouchers
      expect((owes(one), doc('inv1').paidPkr, takenIn), (40000, 25000, 5000));
      final asked = await answer(onAnother(doc('inv1'), two), move);
      expect(asked.receivedPkr, 5000);
      expect(asked.notes.single, startsWith('Rs 20,000 of a voided receipt'));
      expect((owes(one), owes(two), takenIn), (0, 40000, 5000));
      expect(doc('inv1').paidPkr, 5000);
      expect(entry('$_rcp-P20000')['partyId'], 'ag-one');
      agrees('inv1', two);
    });
  });

  group('A payment over several invoices', () {
    Future<void> pay() async {
      await raise(invoice());
      await raise(invoice(
          id: 'inv2', number: 'MF-INV-20261221-0008', price: 15000));
      await repo.recordCombinedPayment([
        (invoice: doc('inv1'), amountPkr: 30000),
        (invoice: doc('inv2'), amountPkr: 10000),
      ], group: 'MF-CRV-20261221-0001', method: 'Bank Transfer', paidAt: _paidOn,
          reference: 'TT-9', accountId: 'bank_two', payerName: 'Test Payer One');
      await settle();
    }

    run('moves this invoice\'s share, the other stays', () async {
      await pay();
      expect(owes(one), 20000); // 45,000 + 15,000 - 40,000
      final other = {
        for (final k in ['invoices/inv2', 'invoices/MF-RCP-20261221-0008-P10000'])
          k: json.encode(store.docs[k]),
      };
      final asked = await answer(onAnother(doc('inv1'), two), move);
      expect(asked.moveWords(doc('inv1')),
          'The invoice was on the wrong account. The receipt goes with it, and '
          'Sample Agency Two owes Rs 15,000 on it. Of MF-CRV-20261221-0001 '
          'only its own share goes: the other invoices of that payment stay '
          'with Sample Agency One.');
      expect((owes(one), owes(two), takenIn), (5000, 15000, 40000));
      other.forEach((k, v) => expect(json.encode(store.docs[k]), v));
      agrees('inv1', two);
      agrees('inv2', one);
      // Both shares still carry the number of the one payment.
      expect(doc('$_rcp-P30000').receiptGroup, 'MF-CRV-20261221-0001');
      expect(entry('$_rcp-P30000')['description'],
          'AUTO · Payment $_no — Sample Agency Two via Bank Transfer '
          '· Receipt MF-CRV-20261221-0001 · Ref: TT-9 · Paid by Test Payer One');
    });

    run('leaves this invoice\'s share on account', () async {
      await pay();
      await answer(onAnother(doc('inv1'), two), leave);
      expect((owes(one), owes(two), takenIn), (-25000, 45000, 40000));
      onAccount('$_rcp-P30000', one, 30000);
      agrees('inv2', one);
    });
  });

  group('An advance taken with the invoice', () {
    run('moves, and is not posted a second time', () async {
      await raise(invoice(paid: 10000));
      await receive('inv1', 20000);
      expect(owes(one), 15000);
      final asked = await answer(onAnother(doc('inv1'), two), move);
      expect(asked.receipts.map((r) => (r.amountPkr, r.advance)),
          [(10000, true), (20000, false)]);
      expect((owes(one), owes(two), takenIn), (0, 15000, 30000));
      agrees('inv1', two);
      await repo.saveInvoice(doc('inv1'), existingId: 'inv1');
      await settle();
      expect((owes(one), owes(two), takenIn), (0, 15000, 30000));
    });

    run('stays under a number of its own; the next one stands beside it',
        () async {
      await raise(invoice(paid: 10000));
      await answer(onAnother(doc('inv1'), two), leave);
      expect((owes(one), owes(two), takenIn), (-10000, 45000, 10000));
      onAccount('$_rcp-ACC', one, 10000);
      // Two gives 5,000 when the invoice is handed over.
      final d = doc('inv1');
      await repo.saveInvoice(
          onAnother(d, two, paid: 5000), existingId: 'inv1');
      await settle();
      expect((owes(one), owes(two), takenIn), (-10000, 40000, 15000));
      onAccount('$_rcp-ACC', one, 10000);
      agrees('inv1', two);
      // And that one is left behind too, when the invoice moves on.
      await answer(onAnother(doc('inv1'), three), leave);
      expect((owes(one), owes(two), owes(three)), (-10000, -5000, 45000));
      onAccount('$_rcp-ACC-2', two, 5000);
      expect(takenIn, 15000);
    });
  });

  group('A payment in riyals', () {
    run('on a rupee invoice keeps its amount and its own rate', () async {
      await raise(invoice());
      // SAR 200 at 75.5 = 15,100.
      await repo.recordInvoicePayment(doc('inv1'),
          amountPkr: 15100, method: 'Cash', paidAt: _paidOn,
          currency: 'SAR', fxRate: 75.5, amountFx: 200);
      await settle();
      await answer(onAnother(doc('inv1'), two), move);
      expect((owes(one), owes(two), takenIn), (0, 29900, 15100));
      final e = entry('$_rcp-P15100');
      expect((e['currency'], e['amountFx'], e['fxRate']), ('SAR', 200, 75.5));
      expect(e['description'], contains('Sample Agency Two via Cash · SAR 200 at 75.5'));
      agrees('inv1', two);
      await answer(onAnother(doc('inv1'), three), leave);
      expect((owes(two), owes(three), takenIn), (-15100, 45000, 15100));
      onAccount('$_rcp-P15100', two, 15100);
      expect(doc('$_rcp-P15100').items.single.title,
          'Payment on account: SAR 200 at 75.5');
    });

    // What functions/fx-ledger.js writes for an invoice in riyals: SAR 1,000
    // at 75, SAR 400 received at 75.5 and cleared at 75.
    void riyalInvoice({required bool difference}) {
      final inv = InvoiceDoc.fromMap('inv1', {
        ...invoice(price: 75000, paid: 30000).toMap(),
        'currency': 'SAR', 'fxRate': '75', 'totalFx': 1000,
        'rateSource': 'daily',
      });
      store.docs['invoices/inv1'] = inv.toMap();
      final at = {
        'date': _paidOn.toIso8601String(), 'dept': 'visas',
        'invoiceId': 'inv1', 'voided': false, 'approved': true,
      };
      store.docs['finTxns/sale_inv1'] = {
        ...at, 'voucher': 'sale', 'refNo': _no, 'partyId': one.id,
        'amountPkr': 75000, 'debitAccountId': 'ar_agents',
        'creditAccountId': 'sales_visas', 'currency': 'SAR', 'amountFx': 1000,
        'fxRate': 75, 'description': 'Invoice $_no — Sample Agency One',
      };
      store.docs['finTxns/rcp_inv1_1'] = {
        ...at, 'voucher': 'receipt', 'refNo': '$_rcp-F1', 'partyId': one.id,
        'amountPkr': 30000, 'debitAccountId': 'cash',
        'creditAccountId': 'ar_agents', 'currency': 'SAR', 'amountFx': 400,
        'fxRate': 75, 'description': 'Payment $_no — Sample Agency One via '
            'Cash: SAR 400 received at 75.5, cleared at the invoice rate 75',
      };
      if (difference) {
        store.docs['finTxns/fxd_inv1_1'] = {
          ...at, 'voucher': 'journal', 'refNo': 'FXD-$_rcp-F1',
          'partyId': null, 'amountPkr': 200, 'debitAccountId': 'cash',
          'creditAccountId': 'fx_gain', 'description': 'Exchange gain on $_no',
        };
      }
      store.docs['invoices/$_rcp-F1'] = InvoiceDoc(
        number: '$_rcp-F1', kind: 'receipt', partyType: 'b2b',
        agentId: one.id, customerName: one.name, agencyName: one.name,
        phone: one.phone, dept: 'visas',
        items: const [InvoiceItem(
            title: 'Payment against $_no: SAR 400, cleared at the invoice '
                'rate of 1 SAR = PKR 75', unitPkr: 30000)],
        paidPkr: 30000, status: 'paid', paidAt: _paidOn,
        paymentMethod: 'Cash', relatedNumber: _no,
        currency: 'SAR', fxRate: '75', totalFx: 400, rateSource: 'invoice',
      ).toMap();
    }

    run('on a riyal invoice moves; its exchange difference is nobody\'s',
        () async {
      riyalInvoice(difference: true);
      expect(owes(one), 45000);
      final asked = await answer(onAnother(doc('inv1'), two), move);
      expect((owes(one), owes(two)), (0, 45000));
      agrees('inv1', two);
      expect(entry('FXD-$_rcp-F1')['partyId'], isNull);
      expect(entry('FXD-$_rcp-F1')['amountPkr'], 200);
      expect(entry('$_rcp-F1')['description'],
          'Payment $_no — Sample Agency Two via Cash: SAR 400 received at '
          '75.5, cleared at the invoice rate 75');
      // The server posts the sale of a riyal invoice; it was asked to.
      expect(sentTo('invoice-ledger'), [{'id': 'inv1'}]);
      // It cannot stay behind: a difference was booked against this invoice.
      expect(asked.cannotLeave, contains('$_rcp-F1 was cleared at the rate'));
    });

    run('with an exchange difference is not left behind', () async {
      riyalInvoice(difference: true);
      final d = onAnother(doc('inv1'), two);
      final money = (await repo.moneyOnMovedInvoice(doc('inv1'), d))!;
      final before = everything;
      final why = await refusal(() => repo.saveInvoiceWithMoney(
          money.invoiceAfter(d, leave), money: money, answer: leave));
      expect(why, contains('exchange difference'));
      expect(everything, before);
    });

    run('at the invoice\'s own rate may stay behind', () async {
      riyalInvoice(difference: false);
      await answer(onAnother(doc('inv1'), two), leave);
      expect((owes(one), owes(two)), (-30000, 75000));
      onAccount('$_rcp-F1', one, 30000);
    });
  });

  group('Money put on the invoice with Excess Amount', () {
    // A voucher of 50,000 on One: 15,000 of it on this invoice, 10,000 on
    // another one of 15,000.
    Future<void> put() async {
      await raise(invoice());
      await raise(invoice(
          id: 'inv2', number: 'MF-INV-20261221-0008', price: 15000));
      store.docs['finTxns/crv'] = FinTxn(
        voucher: VoucherType.receipt, date: _paidOn, debitAccountId: 'bank_two',
        creditAccountId: 'ar_agents', amountPkr: 50000, partyId: one.id,
        refNo: 'BR-50', description: 'Received from Sample Agency One',
      ).toMap();
      for (final (id, amount) in [('inv1', 15000), ('inv2', 10000)]) {
        await repo.allocateExcessAmount(
            txn: txns.singleWhere((t) => t.id == 'crv'),
            invoice: doc(id),
            amountPkr: amount);
      }
      await settle();
    }

    run('cannot go with it: one voucher, two accounts', () async {
      await put();
      final d = onAnother(doc('inv1'), two);
      final money = (await repo.moneyOnMovedInvoice(doc('inv1'), d))!;
      expect((money.mayMove, money.totalPkr), (false, 15000));
      final before = everything;
      expect(
          await refusal(() =>
              repo.saveInvoiceWithMoney(d, money: money, answer: move)),
          'Rs 15,000 was put on this invoice with Excess Amount from BR-50. '
          'One voucher cannot stand on two accounts: this part comes off the '
          'invoice and stays with Sample Agency One. Nothing was saved.');
      expect(everything, before);
      // Left, the share is free again on One's account; the other
      // invoice keeps its own.
      await answer(d, leave);
      expect((owes(one), owes(two), takenIn), (-35000, 45000, 50000));
      expect(excessTotalPkr(one, txns), 40000);
      expect(doc('inv1').status, 'unpaid');
      expect(doc('inv2').paidPkr, 10000);
      agrees('inv1', two);
      agrees('inv2', one);
    });

    run('comes off when the receipts of the invoice move', () async {
      await put();
      await receive('inv1', 20000);
      expect(doc('inv1').paidPkr, 35000);
      await answer(onAnother(doc('inv1'), two), move);
      expect((owes(one), owes(two), takenIn), (-35000, 25000, 70000));
      expect(doc('inv1').paidPkr, 20000);
      expect(excessTotalPkr(one, txns), 40000);
      agrees('inv1', two);
    });
  });

  group('A customer', () {
    run('invoice goes to another customer', () async {
      await raise(invoice(on: walkIn));
      await receive('inv1', 20000);
      await answer(onAnother(doc('inv1'), walkInTwo), move);
      expect((owes(walkIn), owes(walkInTwo)), (0, 25000));
      agrees('inv1', walkInTwo);
    });

    run('invoice goes to an agent, under the agents\' sub-head', () async {
      await raise(invoice(on: walkIn));
      await receive('inv1', 20000);
      expect(entry('$_rcp-P20000')['creditAccountId'], 'ar_customers');
      await answer(onAnother(doc('inv1'), two), move);
      expect((owes(walkIn), owes(two)), (0, 25000));
      expect(entry('$_rcp-P20000')['creditAccountId'], 'ar_agents');
      agrees('inv1', two);
      // To an account with a sub-head of its own, and back to a customer.
      await answer(onAnother(doc('inv1'), three), move);
      expect(entry('$_rcp-P20000')['creditAccountId'], 'ar_partners');
      await answer(onAnother(doc('inv1'), walkIn), move);
      expect((owes(three), owes(walkIn)), (0, 25000));
      agrees('inv1', walkIn);
    });

    run('whose name is spelled right stays on the same account', () async {
      await raise(invoice(on: walkIn));
      await receive('inv1', 20000);
      final d = InvoiceDoc.fromMap('inv1',
          {...doc('inv1').toMap(), 'customerName': 'Test Traveler One'});
      expect(await repo.moneyOnMovedInvoice(doc('inv1'), d), isNull);
      await repo.saveInvoice(d, existingId: 'inv1');
      await settle();
      expect(owes(walkIn), 25000);
    });

    run('nobody saved yet gets the account in the same commit', () async {
      await raise(invoice(on: walkIn));
      await receive('inv1', 20000);
      const fresh = Party(name: 'Test Traveller Nine', phone: '0301 0000009');
      final d = onAnother(doc('inv1'), fresh);
      final money = (await repo.moneyOnMovedInvoice(doc('inv1'), d))!;
      expect(money.to.id, '');
      final accounts = store.col('parties').length;
      // The commit fails: no account is opened either.
      store.refuse = (path, was, now, stored) =>
          path.startsWith('invoices/$_rcp') ? 'unavailable' : null;
      await expectLater(
          repo.saveInvoiceWithMoney(d, money: money, answer: move),
          throwsA(isA<FirebaseException>()));
      expect(store.col('parties').length, accounts);
      store.refuse = _rules();
      await answer(d, move);
      expect(store.col('parties').length, accounts + 1);
      final made = store.col('parties').last;
      final nine = Party.fromMap(made.key.split('/').last, made.value);
      expect((nine.name, owes(walkIn), owes(nine)),
          ('Test Traveller Nine', 0, 25000));
      agrees('inv1', nine);
    });
  });

  group('Nothing is written', () {
    run('when the month is closed', () async {
      await raise(invoice(at: DateTime.utc(2026, 11, 21, 9)));
      await receive('inv1', 20000);
      final d = onAnother(doc('inv1'), two);
      final money = (await repo.moneyOnMovedInvoice(doc('inv1'), d))!;
      store.docs['settings/books'] = {
        'closedThrough': '2026-11',
        'closedUntilIso': '2026-11-30T19:00:00.000Z',
      };
      final before = everything;
      const words = 'November 2026 is closed, so $_no and the Rs 20,000 '
          'received on it cannot go to another account. Nothing was saved. '
          'Ask the CEO to reopen the month.';
      expect(await refusal(() => repo.moneyOnMovedInvoice(doc('inv1'), d)), words);
      // Closed while the question was open: refused in the same words.
      expect(
          await refusal(() => repo.saveInvoiceWithMoney(
              money.invoiceAfter(d, move), money: money, answer: move)),
          words);
      expect(everything, before);
    });

    run('when only the payment is in the closed month', () async {
      await raise(invoice());
      await repo.recordInvoicePayment(doc('inv1'), amountPkr: 20000,
          method: 'Cash', paidAt: DateTime.utc(2026, 11, 20));
      await settle();
      store.docs['settings/books'] = {
        'closedThrough': '2026-11',
        'closedUntilIso': '2026-11-30T19:00:00.000Z',
      };
      final before = everything;
      expect(
          await refusal(() => repo.moneyOnMovedInvoice(
              doc('inv1'), onAnother(doc('inv1'), two))),
          startsWith('November 2026 is closed'));
      expect(everything, before);
    });

    run('when one write of the commit fails', () async {
      await raise(invoice(paid: 10000));
      await receive('inv1', 20000);
      final d = onAnother(doc('inv1'), two);
      final money = (await repo.moneyOnMovedInvoice(doc('inv1'), d))!;
      final before = everything;
      for (final how in InvoiceMoneyAnswer.values) {
        for (final last in ['invoices/$_rcp-P30000', 'activity/']) {
          store.refuse = (path, was, now, stored) =>
              path.startsWith(last) ? 'unavailable' : null;
          await expectLater(
              repo.saveInvoiceWithMoney(money.invoiceAfter(d, how),
                  money: money, answer: how),
              throwsA(isA<FirebaseException>()));
          expect(everything, before, reason: '$how, $last');
        }
      }
      // Pressing Save again does it, once.
      store.refuse = _rules();
      await answer(d, move);
      expect((owes(one), owes(two), takenIn), (0, 15000, 30000));
    });

    run('when the ledger refuses this login, and it says so', () async {
      await raise(invoice());
      await receive('inv1', 20000);
      final d = onAnother(doc('inv1'), two);
      final money = (await repo.moneyOnMovedInvoice(doc('inv1'), d))!;
      store.refuse = _rules(accounts: false);
      final before = everything;
      expect(
          await refusal(() => repo.saveInvoiceWithMoney(d, money: money, answer: move)),
          'The ledger did not accept this change for your login. Nothing was '
          'saved. Ask the Accounts manager to change the account of $_no.');
      expect(everything, before);
    });

    run('by a save that cannot ask', () async {
      await raise(invoice());
      await receive('inv1', 20000);
      final before = everything;
      expect(
          await refusal(() => repo.saveInvoice(
              onAnother(doc('inv1'), two), existingId: 'inv1')),
          'Rs 20,000 received on $_no stands on the account of Sample Agency '
          'One, and the invoice goes to Sample Agency Two. Nothing was saved. '
          'Open the invoice and save it there: you are asked whether the money '
          'goes with it.');
      expect(everything, before);
    });

    run('when the desk changed too, except by the rules', () async {
      // Agent and category in one save: the rules compare each entry with
      // the invoice as it stood, so the entries follow in the second step.
      await raise(invoice());
      await receive('inv1', 20000);
      final d = InvoiceDoc.fromMap('inv1',
          {...onAnother(doc('inv1'), two).toMap(), 'dept': 'hotels'});
      await answer(d, move);
      expect((owes(one), owes(two)), (0, 25000));
      expect(entry(_no)['dept'], 'hotels');
      expect(entry(_no)['creditAccountId'], 'sales_hotels');
    });
  });

  group('Two people at once', () {
    run('give the same answer: the money is counted once', () async {
      await raise(invoice(paid: 10000));
      await receive('inv1', 20000);
      final d = onAnother(doc('inv1'), two);
      final opened = doc('inv1');
      final mine = (await repo.moneyOnMovedInvoice(opened, d))!;
      final hers = (await repo.moneyOnMovedInvoice(opened, d))!;
      late String after;
      store.meanwhile = () async {
        await repo.saveInvoiceWithMoney(d, money: hers, answer: move);
        await settle();
        after = everything;
      };
      expect(await refusal(() => repo.saveInvoiceWithMoney(d, money: mine, answer: move)),
          '$_no is on Sample Agency Two now: it was changed after you opened '
          'it. Nothing was saved. Close this window and open the invoice '
          'again.');
      expect(everything, after);
      expect((owes(one), owes(two), takenIn), (0, 15000, 30000));
    });

    run('one moves it, the other receives money on it', () async {
      await raise(invoice());
      await receive('inv1', 20000);
      final d = onAnother(doc('inv1'), two);
      final opened = doc('inv1');
      final money = (await repo.moneyOnMovedInvoice(opened, d))!;
      store.meanwhile = () async => receive('inv1', 5000);
      expect(await refusal(() => repo.saveInvoiceWithMoney(d, money: money, answer: move)),
          'Paid on $_no changed after you opened it (Rs 20,000 then, '
          'Rs 25,000 now). Nothing was saved. Close this window and open '
          'the invoice again.');
      expect((owes(one), owes(two), takenIn), (20000, 0, 25000));
      agrees('inv1', one);
      // The editor that is still open says the same at the next press.
      expect(await refusal(() => repo.moneyOnMovedInvoice(opened, d)),
          startsWith('Paid on $_no changed'));
    });

    run('one voids the receipt while the other answers', () async {
      await raise(invoice());
      await receive('inv1', 20000);
      final d = onAnother(doc('inv1'), two);
      final money = (await repo.moneyOnMovedInvoice(doc('inv1'), d))!;
      store.meanwhile = () async => store.docs.update(
          store.col('finTxns').firstWhere((e) => e.value['refNo'] == '$_rcp-P20000').key,
          (e) => {...e, 'voided': true});
      expect(await refusal(() => repo.saveInvoiceWithMoney(d, money: money, answer: move)),
          startsWith('The money received on $_no changed while you were'));
      expect(doc('inv1').customerName, one.name);
    });

    run('an old copy of the form does not take the money in again', () async {
      await raise(invoice());
      await receive('inv1', 20000);
      final old = doc('inv1'); // open since before the change
      await answer(onAnother(old, two), leave);
      final before = everything;
      expect(await refusal(() => repo.saveInvoice(old, existingId: 'inv1')),
          allOf(contains('would be counted twice'), contains('Excess Amount')));
      expect(everything, before);
      expect((owes(one), owes(two), takenIn), (-20000, 45000, 20000));
    });

    run('an old payment window does not pay the first account', () async {
      await raise(invoice());
      await raise(invoice(
          id: 'inv2', number: 'MF-INV-20261221-0008', price: 15000));
      final old = doc('inv1');
      await repo.saveInvoice(onAnother(old, two), existingId: 'inv1');
      await settle();
      final before = everything;
      const words = '$_no is on Sample Agency Two now: it was changed after '
          'this window was opened. Nothing was posted. Close this window, '
          'open the invoice again and record the payment once more.';
      expect(await refusal(() => repo.recordInvoicePayment(old,
          amountPkr: 20000, method: 'Cash', paidAt: _paidOn)), words);
      expect(await refusal(() => repo.markInvoicePaid(old, 'Cash')), words);
      // Over several invoices: not even the first share is posted.
      expect(await refusal(() => repo.recordCombinedPayment([
        (invoice: doc('inv2'), amountPkr: 10000),
        (invoice: old, amountPkr: 20000),
      ], group: 'MF-CRV-20261221-0002', method: 'Cash', paidAt: _paidOn)), words);
      expect(everything, before);
    });
  });

  group('After money was left behind', () {
    Future<void> left() async {
      await raise(invoice());
      await receive('inv1', 20000);
      await answer(onAnother(doc('inv1'), two), leave);
    }

    run('the next payment gets a number of its own', () async {
      await left();
      final keep = json.encode([
        entry('$_rcp-P20000'), store.docs['invoices/$_rcp-P20000'],
      ]);
      final r = await receive('inv1', 20000, reference: 'TT-2');
      expect(r.number, '$_rcp-P20000-2');
      expect(json.encode([
        entry('$_rcp-P20000'), store.docs['invoices/$_rcp-P20000'],
      ]), keep);
      expect((owes(one), owes(two), takenIn), (-20000, 25000, 40000));
      agrees('inv1', two);
      expect(invoiceNumberOfReceipt(doc(r.number)), _no);
      expect(ledgerInvoiceOf(txns.singleWhere((t) => t.refNo == r.number)), _no);
      // Taking the first receipt away takes only its own entry.
      store.refuse = null;
      await repo.deleteInvoiceDoc(doc('$_rcp-P20000'));
      expect((owes(one), owes(two), takenIn), (0, 25000, 20000));
    });

    run('and so does the one that settles it', () async {
      await raise(invoice());
      await repo.markInvoicePaid(doc('inv1'), 'Cash');
      await settle();
      await answer(onAnother(doc('inv1'), two), leave);
      final r = await repo.markInvoicePaid(doc('inv1'), 'Cash');
      await settle();
      expect(r.number, '$_rcp-P45000');
      expect((owes(one), owes(two), takenIn), (-45000, 0, 90000));
      onAccount(_rcp, one, 45000);
    });

    run('cancelling the invoice leaves it alone', () async {
      await left();
      await repo.cancelInvoiceDoc(doc('inv1'));
      await settle();
      expect((owes(one), owes(two), takenIn), (-20000, 0, 20000));
      onAccount('$_rcp-P20000', one, 20000);
    });

    run('it pays another invoice of its account', () async {
      await left();
      await raise(invoice(
          id: 'inv2', number: 'MF-INV-20261221-0008', price: 15000));
      await repo.allocateExcessAmount(
          txn: excessSources(one, txns).single.txn,
          invoice: doc('inv2'),
          amountPkr: 15000);
      expect(doc('inv2').status, 'paid');
      expect((owes(one), excessTotalPkr(one, txns)), (-5000, 5000));
      agrees('inv2', one);
    });

    run('its receipt is corrected without touching an invoice', () async {
      await left();
      final before = json.encode(store.docs['invoices/inv1']);
      Future<void> correct(num amount) => repo.editReceipt(
          doc('$_rcp-P20000'), amountPkr: amount, method: 'Bank Transfer',
          paidAt: _paidOn, reference: 'TT-1B');
      await correct(18000);
      await settle();
      expect((owes(one), owes(two), takenIn), (-18000, 45000, 18000));
      onAccount('$_rcp-P20000', one, 18000);
      expect(json.encode(store.docs['invoices/inv1']), before);
      await raise(invoice(
          id: 'inv2', number: 'MF-INV-20261221-0008', price: 15000));
      await repo.allocateExcessAmount(
          txn: excessSources(one, txns).single.txn,
          invoice: doc('inv2'),
          amountPkr: 15000);
      expect(await refusal(() => correct(10000)),
          contains('Rs 15,000 of $_rcp-P20000 is applied to invoice '
              'MF-INV-20261221-0008 with Excess Amount'));
    });
  });

  group('The record', () {
    run('says who moved what, from whom and to whom', () async {
      await raise(invoice(paid: 10000));
      await receive('inv1', 20000);
      sent.clear();
      await answer(onAnother(doc('inv1'), two), move);
      const words = 'Rs 30,000 received on $_no moved with it from Sample '
          'Agency One to Sample Agency Two ($_no-ADV, $_rcp-P30000).';
      final line = store.col('activity').map((e) => e.value)
          .singleWhere((a) => a['summary'] == words);
      expect((line['byEmail'], line['dept'], line['field']),
          ('accounts-desk', 'accounts', 'account'));
      expect((line['previousValue'], line['newValue']), (one.name, two.name));
      expect(DateTime.parse('${line['at']}'), isNotNull);
      // On the invoice's own history and on the receipt's.
      final said = [
        for (final h in sentTo('record-history'))
          if (h['note'] == words) (h['number'], h['kind'], h['action']),
      ];
      expect(said, [
        (_no, 'invoice', 'money moved'),
        ('$_rcp-P30000', 'receipt', 'money moved'),
      ]);
      expect(sentTo('record-history')
          .firstWhere((h) => h['kind'] == 'receipt')['changes'], [
        {'field': 'Account', 'from': one.name, 'to': two.name},
      ]);
    });

    run('says what was left on account', () async {
      await raise(invoice());
      await receive('inv1', 20000);
      await answer(onAnother(doc('inv1'), two), leave);
      const words = 'Rs 20,000 received on $_no stays with Sample Agency One '
          'as money on account ($_rcp-P20000).';
      expect(store.col('activity').map((e) => e.value['summary']),
          contains(words));
      expect([
        for (final h in sentTo('record-history'))
          if (h['note'] == words) h['action'],
      ], ['money left on account', 'money left on account']);
    });
  });

  group('A login that cannot write the ledger', () {
    setUp(() => repo = AdminRepo(_sales));

    Future<void> given({num paid = 20000, bool pending = false}) async {
      repo = AdminRepo(_accounts);
      await raise(invoice(paid: pending ? 0 : paid));
      if (pending) {
        store.docs['invoices/inv1']!.addAll({
          'paidPkr': paid, 'status': 'partial', 'ledgerPending': true,
        });
      }
      repo = AdminRepo(_sales);
      store.refuse = _rules(accounts: false);
    }

    run('is told before anything is saved', () async {
      await given();
      final before = everything;
      const words = 'Rs 20,000 is already received on $_no and stands on the '
          'account of Sample Agency One. Your login cannot move money in the '
          'ledger, so nothing was saved. Ask Accounts to change the account: '
          'they are asked whether the money goes with it.';
      final d = onAnother(doc('inv1'), two);
      expect(await refusal(() => repo.moneyOnMovedInvoice(doc('inv1'), d)), words);
      expect(await refusal(() => repo.saveInvoice(d, existingId: 'inv1')), words);
      expect(everything, before);
    });

    run('still changes an invoice without money', () async {
      await given(paid: 0);
      expect(await repo.moneyOnMovedInvoice(
          doc('inv1'), onAnother(doc('inv1'), two)), isNull);
    });

    run('still changes one whose advance waits for Accounts', () async {
      await given(paid: 10000, pending: true);
      expect(await repo.moneyOnMovedInvoice(
          doc('inv1'), onAnother(doc('inv1'), two)), isNull);
    });

    run('still corrects the spelling and the phone of a customer', () async {
      repo = AdminRepo(_accounts);
      await raise(invoice(on: walkIn, paid: 20000));
      repo = AdminRepo(_sales);
      final inv = doc('inv1');
      for (final change in [
        {'customerName': 'Test Traveler One'},
        {'phone': '0301 9999999'},
      ]) {
        expect(await repo.moneyOnMovedInvoice(inv,
            InvoiceDoc.fromMap('inv1', {...inv.toMap(), ...change})), isNull);
      }
      expect(await refusal(() => repo.moneyOnMovedInvoice(
          inv, onAnother(inv, walkInTwo))), contains('Ask Accounts'));
    });
  });

  test('the sale never leaves without the money', () => http.runWithClient(
      () async {
        // The accounts say another account for the same words: the customer's
        // phone went to a new account in the meantime.
        await raise(invoice(on: walkIn));
        await receive('inv1', 20000);
        store.docs['parties/cu-one']!['phoneKey'] = '3010000099';
        store.docs['parties/cu-two']!['phoneKey'] = '3010000001';
        final saved = await repo.saveInvoice(doc('inv1'), existingId: 'inv1');
        await settle();
        expect(saved.ledgerPosted, isFalse);
        expect(saved.reason, contains('Rs 20,000 received on $_no stands on '
            'the account it was on'));
        expect(owes(walkIn), 25000);
        // The next save asks.
        expect(doc('inv1').ledgerPending, isTrue);
        expect(moneyMayStay(doc('inv1'), doc('inv1')), isTrue);
        final money = await repo.moneyOnMovedInvoice(doc('inv1'), doc('inv1'));
        expect((money?.from.id, money?.to.id), ('cu-one', 'cu-two'));
      }, _api));

  group('The words of an entry', () {
    String renamed(String words, {String old = 'Sample Agency One', bool whole = false}) =>
        withAccountName(words, invoiceNumber: _no, oldName: old,
            newName: 'Sample Agency Two', whole: whole);
    test('only the name is replaced', () {
      expect(
          renamed('AUTO · Payment $_no — Sample Agency One via Cash · Ref: '
              'PS-20261221-0004 for Sample Agency One'),
          'AUTO · Payment $_no — Sample Agency Two via Cash · Ref: '
          'PS-20261221-0004 for Sample Agency One');
      // Written under an earlier name of the invoice.
      expect(renamed('AUTO · Payment $_no — Sample Agncy One via Cash'),
          'AUTO · Payment $_no — Sample Agency Two via Cash');
      expect(renamed('AUTO · Advance on $_no — Sample Agncy One', whole: true),
          'AUTO · Advance on $_no — Sample Agency Two');
      // Words somebody typed over are left alone.
      expect(renamed('Cheque 77 of the agency'), 'Cheque 77 of the agency');
      expect(renamed('AUTO · Payment $_no — cheque 77'),
          'AUTO · Payment $_no — cheque 77');
    });
    test('money on account is free for Excess Amount, whatever its number',
        () {
      // Older invoices are numbered without MF-, and so are their receipts.
      num free(String offInvoice) => excessTotalPkr(one, [
            FinTxn(
                voucher: VoucherType.receipt, date: _paidOn,
                debitAccountId: 'cash', creditAccountId: 'ar_agents',
                amountPkr: 5000, partyId: one.id,
                refNo: 'RCP-20260401-0003-P5000', offInvoice: offInvoice),
          ]);
      expect(free('INV-20260401-0003'), 5000);
      expect(free(''), 0, reason: 'it is on its invoice');
    });
    test('a receipt number leads back to its invoice', () {
      expect(invoiceNumberFromReceipt('$_rcp-P20000'), _no);
      expect(invoiceNumberFromReceipt('$_rcp-P20000.5-2'), _no);
      expect(invoiceNumberFromReceipt(_rcp), _no);
      expect(onAccountNumber(_no, const {}), '$_rcp-ACC');
      expect(onAccountNumber(_no, const {'$_rcp-ACC', '$_rcp-ACC-2'}),
          '$_rcp-ACC-3');
    });
  });

  // ── The form ─────────────────────────────────────────────────────────────

  Future<void> pumps(WidgetTester t) async {
    for (var i = 0; i < 20; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)));
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.pumpAndSettle();
  }

  /// A page with one button that opens the window under test.
  Future<void> page(WidgetTester t,
      Future<void> Function(BuildContext, WidgetRef) open,
      {Size size = const Size(1280, 2600), StaffMember me = _accounts}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    final container = ProviderContainer(overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(me)),
      docSettingsProvider.overrideWith((ref) => Stream.value(null)),
      paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
      packagesProvider.overrideWith((ref) => Stream.value(const [])),
      adminRepoProvider.overrideWithValue(repo),
    ]);
    addTearDown(container.dispose);
    container.listen(staffSelfProvider, (_, _) {});
    await t.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => TextButton(
                onPressed: () => open(context, ref),
                child: const Text('open')),
          ),
        ),
      ),
    ));
    await t.pump();
    await t.tap(find.text('open'));
    await pumps(t);
  }

  /// The invoice form, open on the stored invoice.
  Future<void> form(WidgetTester t,
          {Size size = const Size(1280, 2600), StaffMember me = _accounts}) =>
      page(
          t,
          (c, ref) => showInvoiceEditor(c, ProviderScope.containerOf(c),
              existing: doc('inv1'), partyType: doc('inv1').partyType),
          size: size,
          me: me);

  Future<void> tap(WidgetTester t, String key) async {
    final f = find.byKey(ValueKey(key));
    await t.ensureVisible(f);
    await t.tap(f);
    await pumps(t);
  }

  Future<void> chooseTwo(WidgetTester t) async {
    await tap(t, 'invoice-agent-search');
    await tap(t, 'picker-option-ag-two');
  }

  final question = find.byType(InvoiceMoneyQuestion);
  Finder said(String words) => find.textContaining(words, findRichText: true);
  Future<void> confirm(WidgetTester t) async {
    await t.tap(find
        .descendant(
            of: find.byType(AlertDialog),
            matching: find.widgetWithText(FilledButton, 'Save invoice'))
        .last);
    await pumps(t);
  }

  void widgets(String name, Future<void> Function(WidgetTester) body) =>
      testWidgets(name, (t) => http.runWithClient(() => body(t), _api));

  Future<void> paid(WidgetTester t, {Party on = one}) => t.runAsync(() async {
        await raise(invoice(on: on));
        await receive('inv1', 20000);
      });

  group('The invoice form', () {
    widgets('asks with the amount and both names, and moves the money',
        (t) async {
      await paid(t);
      await form(t);
      await chooseTwo(t);
      final before = everything;
      await tap(t, 'invoice-save');
      expect(question, findsOneWidget);
      expect(everything, before, reason: 'asked before anything is written');
      expect(find.text('Rs 20,000 is already received'), findsOneWidget);
      expect(said('goes from Sample Agency One to Sample Agency Two'),
          findsOneWidget);
      expect(find.text('Now on the account of Sample Agency One'),
          findsOneWidget);
      expect(find.text('$_rcp-P20000'), findsOneWidget);
      expect(find.text('21 Dec 2026 · Bank Transfer'), findsOneWidget);
      expect(said('Sample Agency Two owes Rs 25,000 on it'), findsOneWidget);
      expect(said('Sample Agency Two owes Rs 45,000 on the invoice'),
          findsOneWidget);
      await tap(t, 'invoice-money-move');
      expect(said('Rs 20,000 received on it goes to Sample Agency Two.'),
          findsOneWidget);
      await confirm(t);
      expect(find.byKey(const ValueKey('invoice-save')), findsNothing);
      expect(said('Rs 20,000 received on $_no moved with it'), findsOneWidget);
      await t.runAsync(settle);
      expect((owes(one), owes(two), takenIn), (0, 25000, 20000));
      agrees('inv1', two);
    });

    widgets('leaves it with the first account', (t) async {
      await paid(t);
      await form(t);
      await chooseTwo(t);
      await tap(t, 'invoice-save');
      await tap(t, 'invoice-money-leave');
      // The last look shows the invoice as it will be: nothing paid on it.
      expect(said('total PKR 45,000 will be saved'), findsOneWidget);
      expect(said('Rs 20,000 received on it stays with Sample Agency One'),
          findsOneWidget);
      await confirm(t);
      await t.runAsync(settle);
      expect((owes(one), owes(two), takenIn), (-20000, 45000, 20000));
      expect(doc('inv1').status, 'unpaid');
      onAccount('$_rcp-P20000', one, 20000);
    });

    widgets('goes back with everything typed, and asks again', (t) async {
      await paid(t);
      await form(t);
      await chooseTwo(t);
      final before = everything;
      for (final back in ['button', 'escape', 'last question']) {
        await tap(t, 'invoice-save');
        expect(question, findsOneWidget, reason: back);
        if (back == 'button') await tap(t, 'invoice-money-back');
        if (back == 'escape') {
          await t.sendKeyEvent(LogicalKeyboardKey.escape);
          await pumps(t);
        }
        if (back == 'last question') {
          await tap(t, 'invoice-money-move');
          await t.tap(find.text('Cancel').last);
          await pumps(t);
        }
        expect(question, findsNothing);
        expect(find.text('Sample Agency Two'), findsWidgets);
        expect(everything, before, reason: back);
      }
      // Two quick presses on Save are one question.
      final save = find.byKey(const ValueKey('invoice-save'));
      await t.tap(save);
      await t.tap(save, warnIfMissed: false);
      await pumps(t);
      expect(question, findsOneWidget);
    });

    widgets('moves a customer\'s money to another customer', (t) async {
      await paid(t, on: walkIn);
      await form(t);
      await tap(t, 'invoice-customer-search');
      await tap(t, 'picker-option-cu-two');
      await tap(t, 'invoice-save');
      expect(said('goes from Test Traveller One to Test Traveller Two'),
          findsOneWidget);
      await tap(t, 'invoice-money-move');
      await confirm(t);
      await t.runAsync(settle);
      expect((owes(walkIn), owes(walkInTwo)), (0, 25000));
      agrees('inv1', walkInTwo);
    });

    widgets('refuses a closed month in words, inside the form', (t) async {
      await paid(t);
      store.docs['settings/books'] = {
        'closedThrough': '2026-12',
        'closedUntilIso': '2026-12-31T19:00:00.000Z',
      };
      await form(t);
      await chooseTwo(t);
      final before = everything;
      await tap(t, 'invoice-save');
      expect(question, findsNothing);
      expect(said('December 2026 is closed, so $_no and the Rs 20,000'),
          findsOneWidget);
      expect(find.byKey(const ValueKey('invoice-save')), findsOneWidget);
      expect(everything, before);
    });

    widgets('tells a salesperson that Accounts has to do it', (t) async {
      await paid(t);
      repo = AdminRepo(_sales);
      await form(t, me: _sales);
      await chooseTwo(t);
      final before = everything;
      await tap(t, 'invoice-save');
      expect(question, findsNothing);
      expect(said('Ask Accounts to change the account'), findsOneWidget);
      expect(everything, before);
    });

    widgets('says it in the form when somebody else was faster', (t) async {
      await paid(t);
      await form(t);
      await chooseTwo(t);
      await tap(t, 'invoice-save');
      await t.runAsync(() => answer(onAnother(doc('inv1'), three), move));
      final before = everything;
      await tap(t, 'invoice-money-move');
      await confirm(t);
      expect(said('$_no is on Sample Agency Three now'), findsWidgets);
      expect(find.byKey(const ValueKey('invoice-save')), findsOneWidget);
      expect(everything, before);
      expect((owes(one), owes(two), owes(three)), (0, 0, 25000));
    });

    widgets('gives the imported travellers back when nothing was saved',
        (t) async {
      // The Posting Center row of the line is taken for the new agent before
      // the invoice is written.
      await t.runAsync(() async {
        await raise(InvoiceDoc.fromMap('inv1', {
          ...invoice().toMap(),
          'items': [
            const InvoiceItem(
                    title: 'Umrah visa · Test Traveller One',
                    unitPkr: 45000,
                    rowId: 'row-1')
                .toMap(),
          ],
        }));
        await receive('inv1', 20000);
      });
      await form(t);
      await chooseTwo(t);
      await tap(t, 'invoice-save');
      await tap(t, 'invoice-money-move');
      final before = everything;
      sent.clear();
      store.refuse = (path, was, now, stored) =>
          path.startsWith('finTxns/') ? 'unavailable' : null;
      await confirm(t);
      expect(said('it is not known whether the invoice was saved'),
          findsOneWidget);
      expect(everything, before);
      List<String> taken() => [
            for (final b in sentTo('posting/link-invoice'))
              '${b['ids']} ${b['agentId']} ${b['agentName']} ${b['amounts']}',
          ];
      expect(taken(), [
        '[row-1] ag-two Sample Agency Two {row-1: 45000}',
        '[row-1] ag-one Sample Agency One {row-1: 45000}',
      ]);
      // Pressed again when the line is back, it is saved, once.
      store.refuse = _rules();
      sent.clear();
      await tap(t, 'invoice-save');
      await tap(t, 'invoice-money-move');
      await confirm(t);
      await t.runAsync(settle);
      expect(taken(), ['[row-1] ag-two Sample Agency Two {row-1: 45000}']);
      expect((owes(one), owes(two), takenIn), (0, 25000, 20000));
      agrees('inv1', two);
    });

    widgets('asks nothing when nothing was received', (t) async {
      await t.runAsync(() => raise(invoice()));
      await form(t);
      await chooseTwo(t);
      await tap(t, 'invoice-save');
      expect(question, findsNothing);
      await confirm(t);
      await t.runAsync(settle);
      expect((owes(one), owes(two)), (0, 45000));
    });

    widgets('keeps the answer while a discount waits for approval', (t) async {
      approvalLimit = 1000;
      await t.runAsync(() async {
        final d = InvoiceDoc.fromMap(
            'inv1', {...invoice().toMap(), 'discountPkr': 5000});
        await raise(d);
        await receive('inv1', 20000);
      });
      expect(owes(one), 20000); // 45,000 - 5,000 - 20,000
      await form(t);
      await chooseTwo(t);
      final before = everything;
      await tap(t, 'invoice-save');
      await tap(t, 'invoice-money-move');
      expect(everything, before, reason: 'nothing before it is approved');
      final asked = sentTo('approvals').single;
      final payload = asked['payload'] as Map<String, dynamic>;
      expect((payload['moneyAnswer'], payload['moneyPkr'], payload['moneyFrom']),
          ('move', 20000, 'ag-one'));

      // Approved later, and applied by the one who asked.
      approved = payload;
      Object? failed;
      Future<void> apply() => page(t, (c, ref) async {
            try {
              await applyApproved(ref, {
                'id': 'ap1', 'type': 'discount', 'number': _no,
                'status': 'approved', 'mine': true,
                'payload': payload,
              });
            } catch (e) {
              failed = e;
            }
          });
      await apply();
      expect(failed, isNull);
      await t.runAsync(settle);
      expect((owes(one), owes(two), takenIn), (0, 20000, 20000));
      agrees('inv1', two);

      // Applied again: the invoice is on Sample Agency Two now, not on the
      // account the copy was opened with, and the money is no longer what
      // was answered about. Refused, the approval kept, nothing written.
      final after = everything;
      sent.clear();
      await apply();
      expect(
          '$failed',
          contains('$_no is on Sample Agency Two now: it was changed after '
              'you opened it. Nothing was saved.'));
      expect(sentTo('approvals/applied'), isEmpty, reason: 'not used up');
      expect(everything, after);
    });

    // The form hands over the invoice as it was opened, with every save and
    // inside every approval it asks for, so that an older copy cannot put a
    // price or an account back (money review 15, and the approval half of
    // 6). The reviewers' probes U4, T3a and T3b, through the real form.
    widgets('U4: the editor opened before another desk corrected the price '
        'is refused and puts nothing back', (t) async {
      await t.runAsync(() => raise(invoice(price: 300000)));
      await form(t);
      // Desk 2 corrects the price to Rs 350,000 while this editor is open.
      await t.runAsync(() async {
        await repo.saveInvoice(onAnother(doc('inv1'), one, price: 350000),
            existingId: 'inv1', paidWhenOpened: 0, opened: doc('inv1'));
        await settle();
      });
      expect(doc('inv1').totalPkr, 350000);
      final invoiceBefore = json.encode(store.docs['invoices/inv1']);
      final entriesBefore = txns.length;
      await tap(t, 'invoice-save');
      await confirm(t);
      expect(
          said('The price of $_no changed after you opened it (Rs 300,000 '
              'then, Rs 350,000 now). Nothing was saved. Close this window '
              'and open the invoice again.'),
          findsOneWidget);
      expect(json.encode(store.docs['invoices/inv1']), invoiceBefore);
      expect(txns.length, entriesBefore);
      expect(doc('inv1').totalPkr, 350000);
    });

    widgets('T3: the approval carries the copy as opened and the part '
        'applied with Excess Amount', (t) async {
      approvalLimit = 10000;
      await t.runAsync(() async {
        await raise(invoice(price: 300000));
        await receive('inv1', 30000);
        store.docs['finTxns/crv'] = FinTxn(
          voucher: VoucherType.receipt, date: _paidOn,
          debitAccountId: 'bank_two', creditAccountId: 'ar_agents',
          amountPkr: 50000, partyId: one.id, refNo: 'BR-50',
          description: 'Received from Sample Agency One',
        ).toMap();
        await repo.allocateExcessAmount(
            txn: txns.singleWhere((t) => t.id == 'crv'),
            invoice: doc('inv1'),
            amountPkr: 50000);
        await settle();
        // A discount over the limit, as the form finds it when it opens.
        store.docs['invoices/inv1'] = {
          ...store.docs['invoices/inv1']!,
          'discountPkr': 20000,
        };
      });
      expect(doc('inv1').paidPkr, 80000);
      final opened = doc('inv1');
      await form(t);
      await chooseTwo(t);
      await tap(t, 'invoice-save');
      expect(question, findsOneWidget);
      await tap(t, 'invoice-money-move');
      final queued = sentTo('approvals');
      expect(queued, hasLength(1));
      final payload = queued.single['payload'] as Map<String, dynamic>;
      expect(payload['moneyAnswer'], 'move');
      expect(payload['moneyPkr'], 80000);
      expect(payload['moneyFrom'], one.id);
      expect(payload['moneyAppliedPkr'], 50000);
      expect(payload['paidWhenOpened'], 80000);
      expect(payload['opened'], isA<Map>());
      expect(
          InvoiceDoc.fromMap(
                  'inv1', Map<String, dynamic>.from(payload['opened'] as Map))
              .toMap(),
          opened.toMap());
      // Nothing was saved: the invoice stays on Sample Agency One.
      expect(doc('inv1').agentId, one.id);
      expect(doc('inv1').discountPkr, 20000);
    });

    // T3a and T3b: a discount over the limit is asked for in the form; before
    // it is approved and applied, the invoice goes to another account (T3a)
    // or its price is corrected (T3b) at another desk. Apply is refused and
    // puts neither the account nor the price back; the approval is kept.
    for (final (what, meanwhile, refused)
        in <(String, Future<void> Function(), List<String>)>[
      (
        'T3a: the unpaid invoice goes to another account',
        () => repo.saveInvoice(onAnother(doc('inv1'), two),
            existingId: 'inv1', paidWhenOpened: 0, opened: doc('inv1')),
        ['$_no is on Sample Agency Two now', 'Nothing was saved'],
      ),
      (
        'T3b: the price is corrected to Rs 350,000',
        () => repo.saveInvoice(onAnother(doc('inv1'), one, price: 350000),
            existingId: 'inv1', paidWhenOpened: 0, opened: doc('inv1')),
        [
          'The price of $_no changed after you opened it (Rs 300,000 then, '
              'Rs 350,000 now)',
          'Nothing was saved',
        ],
      ),
    ]) {
      widgets('$what while the discount asked for in the form waits for '
          'approval: Apply is refused and puts nothing back', (t) async {
        approvalLimit = 10000;
        await t.runAsync(() => raise(invoice(price: 300000)));
        await form(t);
        final field = find.descendant(
            of: find.byWidgetPredicate(
                (w) => w is MoneyField && w.label == 'Discount PKR'),
            matching: find.byType(TextField));
        await t.ensureVisible(field);
        await t.enterText(field, '20000');
        await pumps(t);
        await tap(t, 'invoice-save');
        expect(question, findsNothing);
        final payload =
            sentTo('approvals').single['payload'] as Map<String, dynamic>;
        expect((payload['doc'] as Map)['discountPkr'], 20000);
        expect(payload['paidWhenOpened'], 0);
        expect(payload['opened'], isA<Map>());
        expect(doc('inv1').discountPkr, 0, reason: 'nothing before approval');
        // Meanwhile, at another desk.
        await t.runAsync(() async {
          await meanwhile();
          await settle();
        });
        final before = everything;
        Object? failed;
        await page(t, (c, ref) async {
          try {
            await applyApproved(ref, {
              'id': 'ap1', 'type': 'discount', 'number': _no,
              'status': 'approved', 'mine': true,
              'payload': payload,
            });
          } catch (e) {
            failed = e;
          }
        });
        expect(failed, isA<StateError>(), reason: 'the discount was applied');
        for (final words in refused) {
          expect((failed as StateError).message, contains(words));
        }
        expect(everything, before, reason: 'nothing was written');
        expect(doc('inv1').discountPkr, 0);
        expect(sentTo('approvals/applied'), isEmpty,
            reason: 'the approval is kept');
      });
    }
  });

  group('The question fits', () {
    for (final (name, size) in [
      ('a phone', const Size(390, 664)),
      ('a laptop', const Size(1366, 650)),
    ]) {
      for (final mode in ['light', 'dark']) {
        widgets('$name, $mode: nothing cut, both answers in sight', (t) async {
          late InvoiceMoney money;
          await t.runAsync(() async {
            await raise(invoice(paid: 10000));
            await receive('inv1', 20000);
            await receive('inv1', 5000.5, method: 'Cash');
            money = (await repo.moneyOnMovedInvoice(
                doc('inv1'), onAnother(doc('inv1'), two)))!;
          });
          t.view.physicalSize = size;
          t.view.devicePixelRatio = 1.0;
          addTearDown(t.view.reset);
          consoleBrightness.value = mode == 'dark';
          addTearDown(() => consoleBrightness.value = false);
          await t.pumpWidget(MaterialApp(
            theme: consoleTheme(
                mode == 'dark' ? ConsolePalette.night : ConsolePalette.light,
                AppTheme.console),
            home: Scaffold(
                body: Center(
                    child: InvoiceMoneyQuestion(
                        money: money, doc: onAnother(doc('inv1'), two)))),
          ));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          final screen = Offset.zero & size;
          for (final key in [
            'invoice-money-move', 'invoice-money-leave', 'invoice-money-back',
          ]) {
            final r = t.getRect(find.byKey(ValueKey(key)));
            expect(screen.contains(r.topLeft) && screen.contains(r.bottomRight),
                isTrue, reason: '$key $r');
            expect(r.height, greaterThanOrEqualTo(36));
          }
          expect(find.text('PKR 5,000.50'), findsOneWidget);
          expect(t.getSize(find.byType(ConstrainedBox).first).width,
              lessThanOrEqualTo(size.width));
        });
      }
    }
  });

  widgets('The list counts money on account once, on a row of its own',
      (t) async {
    await t.runAsync(() async {
      await raise(invoice());
      await receive('inv1', 20000);
      await answer(onAnother(doc('inv1'), two), leave);
      // Two pays 5,000 when the invoice is handed over.
      await repo.saveInvoice(onAnother(doc('inv1'), two, paid: 5000),
          existingId: 'inv1');
      await settle();
    });
    t.view.physicalSize = const Size(1920, 1200);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(_accounts)),
        invoicesProvider.overrideWith((ref) => Stream.value([
              for (final e in store.col('invoices'))
                InvoiceDoc.fromMap(e.key.split('/').last, e.value),
            ])),
        finTxnsProvider.overrideWith((ref) => Stream.value(txns)),
        partiesProvider.overrideWith((ref) => Stream.value([one, two])),
      ],
      child: MaterialApp(
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: const Scaffold(body: AdminInvoicesSection()),
      ),
    ));
    await pumps(t);
    Finder tile(String label, String value) => find.descendant(
        of: find.ancestor(of: find.text(label), matching: find.byType(Column))
            .first,
        matching: find.text(value));
    expect(tile('COLLECTED', 'PKR 25,000'), findsOneWidget);
    expect(tile('OUTSTANDING', 'PKR 40,000'), findsOneWidget);
    expect(find.text('$_rcp-P20000'), findsOneWidget);
    expect(find.text('Sample Agency One'), findsWidgets);
    expect((owes(one), owes(two), takenIn), (-20000, 40000, 25000));
  });

  widgets('The receipt of money on account says so when it is corrected',
      (t) async {
    await t.runAsync(() async {
      await raise(invoice());
      await receive('inv1', 20000);
      await answer(onAnother(doc('inv1'), two), leave);
    });
    await page(t, (c, ref) => showReceiptEditor(c, ref, doc('$_rcp-P20000')));
    expect(find.text('Money on account of Sample Agency One, on no invoice.'),
        findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('receipt-edit-amount')), '60000');
    await tap(t, 'receipt-edit-save');
    await t.runAsync(settle);
    expect((owes(one), owes(two), takenIn), (-60000, 45000, 60000));
    onAccount('$_rcp-P20000', one, 60000);
  });
}
