// The vendor costs typed with the services of an invoice, through the REAL
// invoice form: the line breaks between the costs of two visas alike, and the
// invoice is saved again. Every visa has one bill then, not two. Nothing is
// written; made-up names only.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/invoice_costs.dart' show CorrectedCost;
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/repositories.dart'
    show packagesProvider, paymentSettingsProvider;
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart'
    show InvoiceCostWriter, invoiceCostWriterProvider;
import 'package:mavensfly/features/admin/widgets/vendor_field.dart';

import 'support/signed_in.dart';

const _n = 'MF-INV-20261224-0042';

/// What is posted lies here, and the form reads it back.
class _Ledger implements InvoiceCostWriter {
  final entries = <FinTxn>[];
  final _changes = StreamController<void>.broadcast();

  /// The entry (from 1) at which the line breaks; with [written] it went in
  /// all the same, and only the answer is lost.
  int breaksAt = 0;
  bool written = false;

  Stream<List<FinTxn>> watch() async* {
    yield [...entries];
    await for (final _ in _changes.stream) {
      yield [...entries];
    }
  }

  @override
  Future<void> post(FinTxn txn, {required String logAs}) async {
    final breaks = --breaksAt == 0;
    if (!breaks || written) {
      entries.addAll([if (txn is CorrectedCost) txn.reversal, txn]);
      _changes.add(null);
    }
    if (breaks) throw StateError('The line is down.');
  }
}

class _Repo implements AdminRepo {
  @override
  Future<InvoiceSaveResult> saveInvoice(
    InvoiceDoc doc, {
    String? existingId,
    num? paidWhenOpened,
    InvoiceDoc? opened,
  }) async => const InvoiceSaveResult(id: 'inv-new', ledgerPosted: true);

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> _tap(WidgetTester t, String key) async {
  final f = find.byKey(ValueKey(key));
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> _type(WidgetTester t, String key, String text) async {
  final f = find.byKey(ValueKey(key));
  await t.ensureVisible(f);
  await t.enterText(f, text);
  await t.pumpAndSettle();
}

/// Adds one Umrah visa for one person that costs SAR 470 at 77.
Future<void> _addVisa(WidgetTester t) async {
  await _tap(t, 'invoice-add-visa');
  await _type(t, 'svc-visaType', 'Umrah Visa');
  await _type(t, 'svc-duration', '15 Days');
  await _type(t, 'svc-travellers', '1');
  await _type(t, 'vendor-field', 'ZZ Test Desk');
  await _type(t, 'svc-pCost', '470');
  await _type(t, 'svc-pRate', '77');
  await _type(t, 'svc-pMargin', '1540');
  await _tap(t, 'svc-pricing-apply');
  await _tap(t, 'svc-add');
}

/// Presses Save and answers the question.
Future<void> _save(WidgetTester t) async {
  Future<void> wait() async {
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.pumpAndSettle();
  }

  await _tap(t, 'invoice-save');
  await wait();
  final sure = find.descendant(
    of: find.byType(AlertDialog),
    matching: find.widgetWithText(FilledButton, 'Save invoice'),
  );
  expect(sure, findsWidgets, reason: 'the form refused the save');
  await t.tap(sure.last);
  await wait();
}

void main() {
  setUpAll(installSignedIn);

  for (final written in [false, true]) {
    testWidgets('the line breaks at the cost of the second of two visas alike, '
        '${written ? 'after' : 'before'} it was written: saved again, each has '
        'one bill', (t) async {
      await FakeServer(const {
        '/admin/next-invoice-number': {'number': _n},
      }).run(() async {
        t.view.physicalSize = const Size(1280, 3200);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final ledger = _Ledger()
          ..breaksAt = 2
          ..written = written;
        final container = ProviderContainer(
          overrides: [
            staffSelfProvider.overrideWith(
              (ref) => Stream.value(
                const StaffMember(
                  email: 'accounts@example.test',
                  name: 'Sample Accountant',
                  department: Department.superAdmin,
                  enabled: true,
                  perms: {},
                  permsConfigured: true,
                ),
              ),
            ),
            finPermsProvider.overrideWith(
              (ref) => const FinanceUser(
                email: 'accounts@example.test',
                admin: true,
              ),
            ),
            finTxnsProvider.overrideWith((ref) => ledger.watch()),
            invoiceCostWriterProvider.overrideWithValue(ledger),
            partiesProvider.overrideWith(
              (ref) => Stream.value(const <Party>[]),
            ),
            docSettingsProvider.overrideWith((ref) => Stream.value(null)),
            paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
            packagesProvider.overrideWith((ref) => Stream.value(const [])),
            vendorCanAddProvider.overrideWith((ref) async => true),
            vendorNamesProvider.overrideWith(
              (ref) async => const <VendorName>[
                (
                  id: 'VE-A',
                  name: 'ZZ Test Desk',
                  code: 'VN-8',
                  city: '',
                  services: ['visas'],
                ),
              ],
            ),
            adminRepoProvider.overrideWithValue(_Repo()),
          ],
        );
        addTearDown(container.dispose);
        container.listen(staffSelfProvider, (_, _) {});
        container.listen(packagesProvider, (_, _) {});
        container.listen(finTxnsProvider, (_, _) {});
        // The booking the invoice was made for hears of it when it is saved;
        // it does not on the line that is down.
        var told = 0;
        await t.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: consoleTheme(cc, AppTheme.console),
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showInvoiceEditor(
                      context,
                      container,
                      onSaved: (_) async {
                        if (++told == 1) throw StateError('The line is down.');
                        return null;
                      },
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('open'));
        await t.pumpAndSettle();
        await t.enterText(
          find.widgetWithText(TextField, 'Customer name *'),
          'Bilal Ahmed',
        );
        await _addVisa(t);
        await _addVisa(t);

        await _save(t);
        expect(ledger.entries, hasLength(written ? 2 : 1));
        expect(told, 1);
        expect(
          find.byKey(const ValueKey('invoice-save')),
          findsOneWidget,
          reason: 'the form stays open',
        );

        await _save(t);
        expect(told, 2);
        expect(find.byKey(const ValueKey('invoice-save')), findsNothing);
        expect(
          [for (final e in ledger.entries) e.refNo],
          ['$_n-COST-1', '$_n-COST-2'],
        );
        expect(ledger.entries[0].description, contains(' — Line 1: Visa'));
        expect(ledger.entries[1].description, contains(' — Line 2: Visa'));
        expect([for (final e in ledger.entries) e.amountPkr], [36190, 36190]);
      });
    });
  }
}
