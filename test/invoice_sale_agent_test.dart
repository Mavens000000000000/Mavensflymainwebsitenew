// The invoice editor's Sale agent box (owner, 19 Dec 2026).
//
// "While creating an invoice from an Accounts and Finance user, why is
// it connected with sales performance? ... In every entry where we add
// an entry for selling services there should be a button for the sale
// agent."
//
// What these pin:
//  - an Accounts login sees only the sale agents and "No sale agent
//    (office sale)" in the box, starts on nobody, and Save is refused
//    until it answers;
//  - what is saved: saleAgent, createdBy (the sale agent when one is
//    chosen, otherwise the login) and enteredBy (the login), and an
//    edit keeps the server's postedBy, postingRef and confirmedBy;
//  - a sale agent is locked to themselves, even for a booking or a
//    travel agent that belongs to a colleague;
//  - a booking's or lead's sale agent is offered only when that person
//    is a sale agent;
//  - an older invoice keeps its credit: its maker if a sale agent now,
//    otherwise nobody until somebody chooses;
//  - the CEO's link editor in Agents is "Sale agent" and lists the sale
//    agents only.
//
// Every person here is made up.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/repositories.dart' show paymentSettingsProvider;
import 'package:mavensfly/data/safeguards_api.dart' show Books;
import 'package:mavensfly/data/sale_agent.dart';
import 'package:mavensfly/features/admin/admin_finance.dart'
    show showPartyDialog;
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';

StaffMember _s(String e, String n, Department d,
        {Map<String, bool> perms = const {}, bool enabled = true}) =>
    StaffMember(
        email: e,
        name: n,
        department: d,
        enabled: enabled,
        perms: perms,
        permsConfigured: true);

const _sell = {'invoices.view': true, 'invoices.create': true};
final _sana = _s('sana.sales@example.test', 'Sana Khalid', Department.sales,
    perms: _sell);
final _omar = _s('omar.tickets@example.test', 'Omar Farooq',
    Department.ticketing, perms: _sell);
final _nida = _s('nida.accounts@example.test', 'Nida Akram',
    Department.accounts,
    perms: {..._sell, 'invoices.edit': true, 'accounts.view': true});
final _hina = _s('hina.hr@example.test', 'Hina Malik', Department.hr);
final _ops = _s('ops.desk@example.test', 'Usman Ops', Department.operations);
final _gone = _s('gone.sales@example.test', 'Ali Left', Department.sales,
    enabled: false);
final _ceo = _s('ceo.office@example.test', 'Chief Executive',
    Department.superAdmin);
final _staff = [_sana, _omar, _nida, _hina, _ops, _gone, _ceo];

/// Saves into a list instead of the database.
class _Repo extends AdminRepo {
  _Repo() : super(null);
  final saved = <InvoiceDoc>[];
  @override
  Future<InvoiceSaveResult> saveInvoice(InvoiceDoc doc,
      {String? existingId}) async {
    saved.add(doc);
    return InvoiceSaveResult(id: existingId ?? 'new-id', ledgerPosted: true);
  }
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

/// Opens the editor as [me]; what Save stores lands in the returned
/// repo.
Future<_Repo> _open(WidgetTester t, StaffMember me,
    {InvoiceDoc? existing, String? prefillSaleAgent}) async {
  t.view.physicalSize = const Size(1280, 2600);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  final repo = _Repo();
  final container = ProviderContainer(overrides: [
    staffSelfProvider.overrideWith((ref) => Stream.value(me)),
    staffListProvider.overrideWith((ref) => Stream.value(_staff)),
    partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
    docSettingsProvider.overrideWith((ref) => Stream.value(null)),
    paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
    adminRepoProvider.overrideWithValue(repo),
    // No month closed, no approval limit reached.
    invoiceBooksProvider.overrideWithValue(() async => const Books()),
  ]);
  addTearDown(container.dispose);
  container.listen(staffSelfProvider, (_, _) {});
  container.listen(staffListProvider, (_, _) {});
  await t.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showInvoiceEditor(context, container,
                existing: existing,
                prefillName: existing == null ? 'Bilal Ahmed' : null,
                prefillDept: existing == null ? 'hotels' : null,
                prefillItems: existing == null
                    ? const [InvoiceItem(title: 'Hotel, 3 nights', unitPkr: 90000)]
                    : null,
                prefillSaleAgent: prefillSaleAgent),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await t.pump();
  await t.tap(find.text('open'));
  await _settle(t);
  return repo;
}

final _box = find.byKey(const ValueKey('invoice-sale-agent'));

DropdownButtonFormField<String> _field(WidgetTester t) =>
    t.widget<DropdownButtonFormField<String>>(find.descendant(
        of: _box, matching: find.byType(DropdownButtonFormField<String>)));

/// What the box holds now: null when nobody is chosen.
String? _value(WidgetTester t) => t
    .state<FormFieldState<String>>(find.descendant(
        of: _box, matching: find.byType(DropdownButtonFormField<String>)))
    .value;

Future<void> _choose(WidgetTester t, String label) async {
  await t.ensureVisible(_box);
  await t.tap(_box, warnIfMissed: false);
  await _settle(t);
  await t.tap(find.text(label).last);
  await _settle(t);
}

Future<void> _save(WidgetTester t) async {
  await t.tap(find.byKey(const ValueKey('invoice-save')));
  await _settle(t);
  // The read-back before anything posts.
  if (find.text('Save this invoice?').evaluate().isNotEmpty) {
    await t.tap(find.text('Save invoice').last);
    await _settle(t);
  }
}

InvoiceDoc _old(String by,
        {String? saleAgent,
        String postedBy = '',
        String confirmedBy = '',
        String enteredBy = ''}) =>
    InvoiceDoc(
      id: 'old-1',
      number: 'MF-INV-20261201-0007',
      customerName: 'Rafiq Travels',
      phone: '',
      dept: 'hotels',
      items: const [InvoiceItem(title: 'Hotel, 2 nights', unitPkr: 60000)],
      createdBy: by,
      createdAt: DateTime.now(),
      saleAgent: saleAgent,
      enteredBy: enteredBy,
      postedBy: postedBy,
      postingRef: postedBy.isEmpty ? '' : 'PST-0042',
      confirmedBy: confirmedBy,
    );

void main() {
  group('an Accounts login making an invoice', () {
    testWidgets('sees the sale agents only, and nobody is chosen',
        (t) async {
      await _open(t, _nida);
      expect(find.text('Sale agent *'), findsOneWidget);
      expect(find.text('Dealt by (sales agent)'), findsNothing);
      expect(_value(t), isNull);
      expect(find.text('Choose the sale agent'), findsOneWidget);
      await t.ensureVisible(_box);
      await t.tap(_box, warnIfMissed: false);
      await _settle(t);
      // The menu: the office's own sale and the two sale agents, by name.
      expect(find.text(kOfficeSaleLabel), findsWidgets);
      expect(find.text('Sana Khalid'), findsWidgets);
      expect(find.text('Omar Farooq'), findsWidgets);
      // Never Accounts, HR, Operations, the CEO or a disabled login.
      for (final p in [_nida, _hina, _ops, _gone, _ceo]) {
        expect(find.text(p.name), findsNothing, reason: p.name);
      }
      expect(t.takeException(), isNull);
    });

    testWidgets('Save is refused until a sale agent is chosen', (t) async {
      final repo = await _open(t, _nida);
      await _save(t);
      expect(find.textContaining('Choose the sale agent: the invoice counts'),
          findsOneWidget);
      expect(find.text('Choose the sale agent, or "$kOfficeSaleLabel".'),
          findsOneWidget);
      expect(repo.saved, isEmpty);
      expect(find.text('Save this invoice?'), findsNothing);
    });

    testWidgets('a chosen sale agent is credited; Accounts is who typed it',
        (t) async {
      final repo = await _open(t, _nida);
      await _choose(t, 'Sana Khalid');
      expect(_value(t), 'sana.sales@example.test');
      await _save(t);
      final d = repo.saved.single;
      expect(d.saleAgent, 'sana.sales@example.test');
      expect(d.createdBy, 'sana.sales@example.test');
      expect(d.enteredBy, 'nida.accounts@example.test');
      expect(d.toMap()['saleAgent'], 'sana.sales@example.test');
      expect(effectiveSaleAgent(d, staffByEmailOf(_staff)),
          'sana.sales@example.test');
    });

    testWidgets('the office sale counts for nobody, and stays filed under '
        'the login', (t) async {
      final repo = await _open(t, _nida);
      await _choose(t, kOfficeSaleLabel);
      await _save(t);
      final d = repo.saved.single;
      expect(d.saleAgent, '');
      expect(d.toMap().containsKey('saleAgent'), isTrue);
      expect(isOfficeSale(d), isTrue);
      expect(d.createdBy, 'nida.accounts@example.test');
      expect(d.enteredBy, 'nida.accounts@example.test');
      expect(effectiveSaleAgent(d, staffByEmailOf(_staff)), '');
    });

    testWidgets('a booking\'s sale agent is offered; a login that is not a '
        'sale agent is not', (t) async {
      await _open(t, _nida, prefillSaleAgent: 'Omar.Tickets@example.test');
      expect(_value(t), 'omar.tickets@example.test');
    });

    testWidgets('a lead held by Accounts offers nobody', (t) async {
      await _open(t, _nida, prefillSaleAgent: _hina.email);
      expect(_value(t), isNull);
    });

    testWidgets('a booking saved as the office sale opens on it', (t) async {
      await _open(t, _nida, prefillSaleAgent: '');
      expect(_value(t), '');
    });
  });

  group('a sale agent making an invoice', () {
    testWidgets('is locked to themselves and credited', (t) async {
      final repo = await _open(t, _sana);
      expect(find.text('Sale agent'), findsOneWidget);
      expect(_value(t), 'sana.sales@example.test');
      expect(_field(t).onChanged, isNull);
      expect(find.text('Your own sale: it counts in your Sales performance.'),
          findsOneWidget);
      await _save(t);
      final d = repo.saved.single;
      expect(d.saleAgent, 'sana.sales@example.test');
      expect(d.createdBy, 'sana.sales@example.test');
      expect(d.enteredBy, 'sana.sales@example.test');
    });

    testWidgets('a booking of a colleague\'s still credits the maker',
        (t) async {
      await _open(t, _sana, prefillSaleAgent: _omar.email);
      expect(_value(t), 'sana.sales@example.test');
    });
  });

  // Review ATTR-4: a login that reads only its own department and its
  // own invoices (Operations, HR...) files an invoice under a sale agent
  // of another desk: createdBy becomes that sale agent, so it leaves the
  // login's list. The box says so before Save; the list also asks for
  // the invoices the login entered (answered once the rules publish).
  group('a login that reads only its own department', () {
    const note = 'leaves your own invoice list';
    testWidgets('Operations naming a sale agent for a Hotels invoice is told '
        'it leaves their list', (t) async {
      final repo = await _open(t, _ops);
      expect(find.textContaining(note), findsNothing);
      await _choose(t, 'Sana Khalid');
      expect(find.textContaining(note), findsOneWidget);
      await _save(t);
      final d = repo.saved.single;
      expect(d.createdBy, 'sana.sales@example.test');
      expect(d.enteredBy, 'ops.desk@example.test');
    });

    testWidgets('the office sale stays filed under them: no note', (t) async {
      await _open(t, _ops);
      await _choose(t, kOfficeSaleLabel);
      expect(find.textContaining(note), findsNothing);
    });

    testWidgets('Accounts reads every invoice: no note', (t) async {
      await _open(t, _nida);
      await _choose(t, 'Sana Khalid');
      expect(find.textContaining(note), findsNothing);
    });

    test('the invoice list also asks for the invoices the login entered', () {
      final src =
          File('lib/features/admin/admin_providers.dart').readAsStringSync();
      expect(src.contains(".where('enteredBy', isEqualTo: scope.email)"),
          isTrue);
    });
  });

  group('an older invoice (no saleAgent key)', () {
    testWidgets('made by a sale agent opens on them; Save writes the key '
        'and keeps what the server wrote', (t) async {
      final repo = await _open(t, _nida,
          existing: _old(_sana.email,
              postedBy: _nida.email, confirmedBy: _omar.email));
      expect(_value(t), 'sana.sales@example.test');
      await _save(t);
      final d = repo.saved.single;
      expect(d.saleAgent, 'sana.sales@example.test');
      expect(d.createdBy, 'sana.sales@example.test');
      // An edit does not make Accounts the one who typed it: the older
      // invoice keeps the person it was filed under.
      expect(d.enteredBy, 'sana.sales@example.test');
      expect(d.postedBy, 'nida.accounts@example.test');
      expect(d.postingRef, 'PST-0042');
      expect(d.confirmedBy, 'omar.tickets@example.test');
      final m = d.toMap();
      expect(m['postedBy'], 'nida.accounts@example.test');
      expect(m['confirmedBy'], 'omar.tickets@example.test');
    });

    testWidgets('made by Accounts is "not set" until somebody chooses',
        (t) async {
      final repo = await _open(t, _ceo, existing: _old(_nida.email));
      expect(_value(t), isNull);
      await _save(t);
      expect(repo.saved, isEmpty);
      expect(find.textContaining('Choose the sale agent'), findsWidgets);
      // The CEO sets it: the invoice moves to the sale agent.
      await _choose(t, 'Omar Farooq');
      await _save(t);
      final d = repo.saved.single;
      expect(d.saleAgent, 'omar.tickets@example.test');
      expect(d.createdBy, 'omar.tickets@example.test');
      // Accounts typed it: the posting queue still says so.
      expect(d.enteredBy, 'nida.accounts@example.test');
    });

    testWidgets('edited by a sale agent stays as it was: nothing is credited '
        'and the key is not written', (t) async {
      final repo = await _open(t, _sana, existing: _old(_nida.email));
      expect(_value(t), isNull);
      expect(find.text(kSaleAgentNotSetLabel), findsOneWidget);
      await _save(t);
      final d = repo.saved.single;
      expect(d.saleAgent, isNull);
      expect(d.toMap().containsKey('saleAgent'), isFalse);
      expect(d.createdBy, 'nida.accounts@example.test');
    });

    testWidgets('a stored sale agent who has left is shown as such and kept',
        (t) async {
      final repo = await _open(t, _nida,
          existing: _old(_gone.email, saleAgent: _gone.email));
      expect(_value(t), 'gone.sales@example.test');
      expect(find.text('Ali Left (not a sale agent now)'), findsOneWidget);
      await _save(t);
      expect(repo.saved.single.saleAgent, 'gone.sales@example.test');
    });
  });

  for (final (who, shown) in [(_nida, false), (_sana, false), (_ceo, true)]) {
    testWidgets('the Invoices toolbar: Sales performance '
        '${shown ? 'is' : 'is not'} there for ${who.name}', (t) async {
      t.view.physicalSize = const Size(1600, 1400);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      final old = FlutterError.onError;
      // Only the toolbar matters here; a wide list may not fit.
      FlutterError.onError = (d) {
        if (!d.toString().contains('overflowed')) old?.call(d);
      };
      addTearDown(() => FlutterError.onError = old);
      await t.pumpWidget(ProviderScope(
        overrides: [
          staffSelfProvider.overrideWith((ref) => Stream.value(who)),
          staffListProvider.overrideWith((ref) => Stream.value(_staff)),
          invoicesProvider
              .overrideWith((ref) => Stream.value(const <InvoiceDoc>[])),
          partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
          finTxnsProvider.overrideWith((ref) => Stream.value(const <FinTxn>[])),
        ],
        child: MaterialApp(
          theme: consoleTheme(cc, AppTheme.console),
          home: const Scaffold(body: AdminInvoicesSection()),
        ),
      ));
      await _settle(t);
      expect(find.byKey(const ValueKey('invoices-sales-performance')),
          shown ? findsOneWidget : findsNothing);
      expect(find.byKey(const ValueKey('invoices-agent-statements')),
          findsOneWidget);
    });
  }

  test('the Invoices toolbar opens the team view only for the CEO, '
      'a system admin and the head of Sales', () {
    // The gate itself; the button reads it.
    expect(canSeeTeamSalesPerformance(_ceo), isTrue);
    expect(canSeeTeamSalesPerformance(_nida), isFalse);
    expect(canSeeTeamSalesPerformance(_sana), isFalse);
    expect(
        canSeeTeamSalesPerformance(StaffMember(
            email: 'head.sales@example.test',
            name: 'Head',
            department: Department.sales,
            role: 'deptAdmin')),
        isTrue);
  });

  group('the CEO\'s link editor in Agents', () {
    final box = find.byWidgetPredicate((w) =>
        w is DropdownButtonFormField<String> &&
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('party-sales-agent-'));

    Future<void> openLink(WidgetTester t, StaffMember me, Party? party) async {
      t.view.physicalSize = const Size(1280, 1600);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [
          staffSelfProvider.overrideWith((ref) => Stream.value(me)),
          staffListProvider.overrideWith((ref) => Stream.value(_staff)),
          finAccountsProvider
              .overrideWith((ref) => Stream.value(const <FinAccount>[])),
        ],
        child: MaterialApp(
          theme: consoleTheme(cc, AppTheme.console),
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () =>
                    showPartyDialog(context, ref, party, forceType: 'agent'),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await _settle(t);
      await t.tap(find.text('open'));
      await _settle(t);
    }

    testWidgets('is labelled "Sale agent" and lists the sale agents only',
        (t) async {
      await openLink(t, _ceo, null);
      expect(find.text('Sale agent'), findsOneWidget);
      expect(find.text('Dealt by (sales agent)'), findsNothing);
      final f = t.widget<DropdownButtonFormField<String>>(box);
      expect(f.initialValue, '');
      expect(f.onChanged, isNotNull);
      await t.ensureVisible(box);
      await t.tap(box, warnIfMissed: false);
      await _settle(t);
      expect(find.text('Sana Khalid'), findsWidgets);
      expect(find.text('Omar Farooq'), findsWidgets);
      for (final p in [_nida, _hina, _ops, _gone, _ceo]) {
        expect(find.text(p.name), findsNothing, reason: p.name);
      }
      expect(t.takeException(), isNull);
    });

    testWidgets('an older link to Accounts is shown as such and kept',
        (t) async {
      await openLink(
          t,
          _ceo,
          const Party(
              id: 'a1',
              name: 'Hira Tours',
              type: 'agent',
              salesAgent: 'Nida.Accounts@example.test'));
      expect(t.widget<DropdownButtonFormField<String>>(box).initialValue,
          'nida.accounts@example.test');
      expect(find.text('Nida Akram (not a sale agent)'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('only the CEO links a sale agent', (t) async {
      await openLink(t, _nida, null);
      expect(t.widget<DropdownButtonFormField<String>>(box).onChanged, isNull);
      expect(find.text('Only the CEO links a sale agent.'), findsOneWidget);
    });
  });
}
