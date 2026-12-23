// The words that go out with a statement (22 Dec). A vendor's closing balance
// is money WE owe HIM, yet his WhatsApp message and his e-mail said "Balance
// due", what a customer who owes us reads. The real buttons of the real
// screen: the message as WhatsApp gets it, and the words the e-mail starts
// with. Made-up names only.
//
// The two platform packages below come with firebase_core and firebase_auth;
// they are used only to be signed out, so that the message is handed to
// WhatsApp and nothing is asked of a server.
// ignore_for_file: depend_on_referenced_packages
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/finance_models.dart';

import 'support/statement_bench.dart';

class _SignedOut extends FirebaseAuthPlatform {
  _SignedOut() : super();
  @override
  FirebaseAuthPlatform delegateFor({required FirebaseApp app}) => this;
  @override
  FirebaseAuthPlatform setInitialValues(
          {InternalUserDetails? currentUser, String? languageCode}) =>
      this;
  @override
  UserPlatform? get currentUser => null;
}

const _agency = Party(
    id: 'a1',
    name: 'Sample Agency',
    type: 'agent',
    phone: '0300 0000001',
    email: 'agency@example.test');

/// Presses "Send on WhatsApp" and returns the message WhatsApp opens with.
Future<String> _whatsapp(WidgetTester t) async {
  final opened = <String>[];
  t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'), (call) async {
    opened.add('${(call.arguments as Map)['url']}');
    return true;
  });
  await t.tap(find.byKey(const ValueKey('statement-whatsapp')));
  for (var i = 0; i < 400 && opened.isEmpty; i++) {
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)));
    await t.pump(const Duration(milliseconds: 20));
  }
  await t.pumpAndSettle();
  return Uri.parse(opened.single).queryParameters['text']!;
}

/// Presses "Send by email" and returns the message the box starts with.
Future<String> _email(WidgetTester t) async {
  await t.tap(find.byKey(const ValueKey('statement-send-email')));
  await t.pumpAndSettle();
  return t
      .widget<TextField>(find.byKey(const ValueKey('send-email-message')))
      .controller!
      .text;
}

void main() {
  setUpAll(() async {
    await loadPaper();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    FirebaseAuthPlatform.instance = _SignedOut();
  });
  setUp(standInForTheBrowser);
  tearDown(giveTheBrowserBack);

  final day = DateTime.now().subtract(const Duration(days: 3));

  testWidgets('a vendor we owe reads that the balance is payable to him',
      (t) async {
    await pumpStatement(t, zzDesk, [zzBill('B1', day, 36190)]);
    expect(footer(t, 'CLOSING'), 'Rs 36,190');
    final sent = await _whatsapp(t);
    expect(sent, startsWith('Assalam o Alaikum ZZ Test Desk,\n'));
    expect(sent, contains(' is attached. Balance payable to you: PKR 36,190.'));
    expect(sent, isNot(contains('due')));
  });

  // The e-mail can only say "Balance due", so for a vendor it leaves the
  // figure to the statement it carries.
  testWidgets('his e-mail does not call it a balance due', (t) async {
    await pumpStatement(t, zzDesk, [zzBill('B1', day, 36190)]);
    final mail = await _email(t);
    expect(mail, startsWith('Dear ZZ Test Desk,\n'));
    expect(mail, contains('Period: '));
    expect(mail, isNot(contains('Balance')));
  });

  testWidgets('a vendor paid ahead of his bill reads of no balance',
      (t) async {
    await pumpStatement(t, zzDesk, [zzPay('P1', day, 5000)]);
    expect(await _whatsapp(t), isNot(contains('Balance')));
    expect(await _email(t), isNot(contains('Balance')));
  });

  testWidgets('an agent who owes us still reads "Balance due"', (t) async {
    await pumpStatement(t, _agency, [
      FinTxn(
          id: 's1',
          voucher: VoucherType.sale,
          date: day,
          debitAccountId: kAccountsReceivableId,
          creditAccountId: salesAccountFor('hotels'),
          amountPkr: 36190,
          partyId: _agency.id,
          dept: 'hotels',
          refNo: 'S1',
          description: 'Rooms S1'),
    ]);
    expect(await _whatsapp(t), contains(' Balance due: PKR 36,190.'));
    expect(await _email(t), contains('\nBalance due: PKR 36,190.\n'));
  });

  // An advance on the account: nothing is due, and he reads that it is his.
  testWidgets('an agent who paid ahead reads that it is in his favour',
      (t) async {
    await pumpStatement(t, _agency, [
      FinTxn(
          id: 'r1',
          voucher: VoucherType.receipt,
          date: day,
          debitAccountId: kBankId,
          creditAccountId: kAccountsReceivableId,
          amountPkr: 80000,
          partyId: _agency.id,
          refNo: 'MF-CRV-261222-101500',
          onAccount: true,
          description: 'Payment on account'),
    ]);
    expect(footer(t, 'CLOSING'), 'Rs (80,000)');
    final sent = await _whatsapp(t);
    expect(sent, contains(' is attached. Balance in your favour: PKR 80,000.'));
    expect(sent, isNot(contains('due')));
    expect(await _email(t), isNot(contains('Balance')));
  });
}
