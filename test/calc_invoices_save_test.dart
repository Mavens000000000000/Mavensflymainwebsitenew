// The invoice a SAR editor session saves and prints, read back from the
// document Save hands to the database (nothing is written; made-up
// customers). Found by the second review of the 19 Dec calculation
// fixes: RV-INV-1 and RV-INV-4.
//
// The two platform packages below come with firebase_core and
// firebase_auth; they are used only to sign a made-up member in, so
// that Save gets as far as the document it would write.
// ignore_for_file: depend_on_referenced_packages
import 'dart:io';

import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mavensfly/data/sale_agent.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/export/invoice_pdf.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/repositories.dart'
    show packagesProvider, paymentSettingsProvider;
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart'
    show MoneyField;

// A signed-in made-up member, so the month-end check and the invoice
// number reach the (made-up) server below.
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
                    email: 'accounts.desk@example.test',
                    isAnonymous: false,
                    isEmailVerified: true),
                providerData: []));
  @override
  Future<String?> getIdToken(bool forceRefresh) async => 'tok';
}

http.Client _api() => MockClient((r) async {
      if (r.url.path.endsWith('/admin/books')) {
        return http.Response('{}', 200);
      }
      if (r.url.path.endsWith('/admin/next-invoice-number')) {
        return http.Response('{"number":"MF-INV-20261219-0042"}', 200);
      }
      return http.Response('{"error":"not in this test"}', 404);
    });

/// The rate server: the Daily ROE is [shown] when the editor asks, and
/// [stamped] when Save fixes it (the accounts manager may change it in
/// between). A typed rate is stamped as typed.
class _Fx extends FxApi {
  _Fx({this.shown = '77', String? stamped}) : stamped = stamped ?? shown;
  final String shown;
  final String stamped;

  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      currency == 'PKR'
          ? const FxStamp()
          : FxStamp(
              currency: currency,
              rate: shown,
              source: 'daily',
              canOverride: true);

  @override
  Future<FxStamp> apply(String currency,
      {String date = '',
      String rate = '',
      String reason = '',
      String document = ''}) async {
    if (rate.isNotEmpty && rate != stamped && reason.trim().length < 3) {
      throw const FxFailure('Say why the rate was changed.');
    }
    return FxStamp(
        currency: currency,
        rate: rate.isEmpty ? stamped : rate,
        source: rate.isEmpty ? 'daily' : 'override',
        canOverride: true);
  }
}

class _Repo implements AdminRepo {
  final saved = <InvoiceDoc>[];
  @override
  Future<InvoiceSaveResult> saveInvoice(InvoiceDoc doc,
      {String? existingId}) async {
    saved.add(doc);
    return InvoiceSaveResult(id: existingId ?? 'inv-new', ledgerPosted: true);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const _accounts = StaffMember(
  email: 'accounts.desk@example.test',
  name: 'Nida Akram',
  department: Department.accounts,
  enabled: true,
  perms: {
    'invoices.view': true,
    'invoices.create': true,
    'invoices.edit': true,
    'accounts.view': true,
    'accounts.profit': true,
  },
  costAccess: {'add': true},
  permsConfigured: true,
);

Future<_Repo> _open(WidgetTester t, _Fx fx) async {
  final repo = _Repo();
  t.view.physicalSize = const Size(1280, 3200);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  final container = ProviderContainer(overrides: [
    staffSelfProvider.overrideWith((ref) => Stream.value(_accounts)),
    partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
    docSettingsProvider.overrideWith((ref) => Stream.value(null)),
    paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
    packagesProvider.overrideWith((ref) => Stream.value(const [])),
    fxApiProvider.overrideWithValue(fx),
    adminRepoProvider.overrideWithValue(repo),
  ]);
  addTearDown(container.dispose);
  container.listen(staffSelfProvider, (_, _) {});
  container.listen(packagesProvider, (_, _) {});
  await t.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showInvoiceEditor(context, container),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await t.pump();
  await t.tap(find.text('open'));
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pumpAndSettle();
  await t.enterText(
      find.widgetWithText(TextField, 'Customer name *'), 'Bilal Ahmed');
  await t.ensureVisible(find.byKey(const ValueKey('invoice-currency')));
  await t.tap(find.byKey(const ValueKey('invoice-currency')));
  await t.pumpAndSettle();
  await t.tap(find.text('SAR').last);
  await t.pumpAndSettle();
  return repo;
}

Future<void> _tapKey(WidgetTester t, String key) async {
  final f = find.byKey(ValueKey(key));
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> _type(WidgetTester t, String key, String v) async {
  final f = find.byKey(ValueKey(key));
  await t.ensureVisible(f);
  await t.enterText(f, v);
  await t.pumpAndSettle();
}

Future<void> _day(WidgetTester t, String key, String day) async {
  await _tapKey(t, key);
  await t.tap(find.text(day).last);
  await t.pumpAndSettle();
  await t.tap(find.text('OK'));
  await t.pumpAndSettle();
}

/// A hotel for 3 nights, priced by the cost calculator from a rupee
/// cost of PKR 38,750 a night, at the invoice's rate.
Future<void> _hotelFromRupees(WidgetTester t) async {
  await _tapKey(t, 'invoice-add-hotel');
  await _type(t, 'svc-hotel', 'Swissotel Al Maqam');
  await _type(t, 'svc-city', 'Makkah');
  await _day(t, 'svc-checkIn', '20');
  await _day(t, 'svc-checkOut', '23');
  await _tapKey(t, 'svc-pCurrency');
  await t.tap(find.text('PKR').last);
  await t.pumpAndSettle();
  await _type(t, 'svc-pCost', '38750');
  await _tapKey(t, 'svc-pricing-apply');
  await _tapKey(t, 'svc-add');
}

List<String> _prices(WidgetTester t) => [
      for (final e in find.widgetWithText(MoneyField, 'Price SAR').evaluate())
        (e.widget as MoneyField).controller?.text ?? ''
    ];

/// Invoices now name the sale agent (owner, 19 Dec): a login that may
/// choose must answer before Save. These tests are about money, so they
/// answer "No sale agent (office sale)" when nothing is chosen yet.
Future<void> _officeSaleIfAsked(WidgetTester t) async {
  final box = find.byKey(const ValueKey('invoice-sale-agent'));
  if (box.evaluate().isEmpty) return;
  final field = find.descendant(
      of: box, matching: find.byType(DropdownButtonFormField<String>));
  if (field.evaluate().isEmpty) return;
  if (t.state<FormFieldState<String>>(field).value != null) return;
  await t.ensureVisible(box);
  await t.tap(box, warnIfMissed: false);
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  await t.tap(find.text(kOfficeSaleLabel).last);
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}


/// Presses Save and answers the confirmation.
Future<void> _save(WidgetTester t) async {
  await _officeSaleIfAsked(t);
  await _tapKey(t, 'invoice-save');
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
  await t.pumpAndSettle();
  final confirm = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(FilledButton, 'Save invoice'));
  expect(confirm, findsWidgets, reason: 'the editor refused the save');
  await t.tap(confirm.last);
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
  await t.pumpAndSettle();
}

String _calc(InvoiceItem i) =>
    i.details.firstWhere((d) => d.label == 'Calculation').value;

/// The words of a PDF, or null where pdftotext is not installed.
String? _words(List<int> bytes) {
  final f = File('${Directory.systemTemp.path}/calc_inv_save_${bytes.length}.pdf')
    ..writeAsBytesSync(bytes);
  try {
    final r = Process.runSync('pdftotext', ['-layout', f.path, '-']);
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
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    FirebaseAuthPlatform.instance = _Auth();
  });

  Future<void> run(WidgetTester t, Future<void> Function() body) =>
      http.runWithClient(body, _api);

  group('a hotel priced from rupees prints the sum of its price in force '
      '(RV-INV-1)', () {
    testWidgets('a rate typed after the hotel is added', (t) => run(t, () async {
          final repo = await _open(t, _Fx());
          await _hotelFromRupees(t);
          expect(_prices(t), ['503.25'], reason: 'PKR 38,750 at 77');
          await _type(t, 'invoice-fx-rate', '80');
          await _type(t, 'invoice-fx-reason', 'Agreed with the agent');
          expect(_prices(t), ['484.38'], reason: 'PKR 38,750 at 80');
          await _save(t);
          final line = repo.saved.single.items.single;
          expect(line.qty, 3);
          expect(line.unitFx, 484.38);
          expect(_calc(line), 'SAR 484.38 × 1 room × 3 nights = SAR 1,453.14',
              reason: 'the sum of the price printed beside it');
          final words = _words(await t.runAsync(() => buildInvoicePdfBytes(
                  repo.saved.single,
                  docSettings: const {})) ??
              const []);
          if (words == null) return;
          expect(words, contains('SAR 484.38 × 1 room × 3 nights = SAR 1,453.14'));
          expect(words, isNot(contains('503.25')));
        }));

    testWidgets('the Daily ROE stamped on Save is not the one shown',
        (t) => run(t, () async {
              final repo = await _open(t, _Fx(shown: '77', stamped: '80'));
              await _hotelFromRupees(t);
              expect(_prices(t), ['503.25']);
              await _save(t);
              final saved = repo.saved.single;
              expect(saved.fxRate, '80');
              final line = saved.items.single;
              expect(line.unitFx, 484.38);
              expect(_calc(line),
                  'SAR 484.38 × 1 room × 3 nights = SAR 1,453.14');
            }));
  });

  group('a SAR invoice with a line at SAR 0 prints in SAR (RV-INV-4)', () {
    testWidgets('a complimentary line does not turn the PDF into rupees',
        (t) => run(t, () async {
              final repo = await _open(t, _Fx());
              await t.tap(find.text('Add line'));
              await t.pumpAndSettle();
              Future<void> line(int i, String title, String price,
                  {String? qty}) async {
                await t.enterText(
                    find.widgetWithText(TextField, 'Item ${i + 1} description'),
                    title);
                if (qty != null) {
                  await t.enterText(
                      find.widgetWithText(TextField, 'Qty').at(i), qty);
                }
                await t.enterText(
                    find.descendant(
                        of: find.widgetWithText(MoneyField, 'Price SAR').at(i),
                        matching: find.byType(TextField)),
                    price);
                await t.pumpAndSettle();
              }

              await line(0, 'Umrah visa', '450', qty: '2');
              await line(1, 'Ziyarat (complimentary)', '0');
              await _save(t);
              final doc = repo.saved.single;
              final words = _words(await t.runAsync(() =>
                      buildInvoicePdfBytes(doc, docSettings: const {})) ??
                  const []);
              if (words == null) return;
              expect(words, contains('Price (SAR)'));
              expect(words, contains('Total SAR 900'));
              expect(words, contains('Total in PKR PKR 69,300'));
              expect(words, isNot(contains('Price (PKR)')));
            }));
  });
}
