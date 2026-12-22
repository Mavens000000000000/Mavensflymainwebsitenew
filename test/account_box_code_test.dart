// The closed box of an account chooser names the account by its code too
// ("AG-0002 · Name"). Two accounts of one name look the same without it,
// and what is posted goes to one of them. A sale to a customer goes to
// the account with his telephone or his name, which is not always the one
// in the box: then a person is asked. Every name, code and number here is
// made up.
//
// The two platform packages below come with firebase_core and
// firebase_auth; they are used only to sign a made-up member in, so that
// the invoice editor asks the (made-up) server for its accounts.
// ignore_for_file: depend_on_referenced_packages
import 'dart:convert';

import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/agent_statement.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/invoice_allocation.dart' show partyOfSale;
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/rate_table.dart';
import 'package:mavensfly/data/rate_table_repo.dart';
import 'package:mavensfly/data/repositories.dart'
    show packagesProvider, paymentSettingsProvider;
import 'package:mavensfly/data/service_entry_types.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/traveller_lists.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/agent_statement.dart';
import 'package:mavensfly/features/admin/cost_entry_steps.dart';
import 'package:mavensfly/features/admin/finance_notes.dart';
import 'package:mavensfly/features/admin/finance_statement.dart';
import 'package:mavensfly/features/admin/general_ledger.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/posting_dialog.dart';
import 'package:mavensfly/features/admin/service_entry_dialog.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';
import 'package:mavensfly/features/admin/traveller_lists.dart';
import 'package:mavensfly/features/admin/traveller_register.dart';

// ── Two accounts of every name ─────────────────────────────────────────
const _agent = 'Test Twin Travels';
const _person = 'Test Twin Person';
const _hotel = 'Test Twin Hotels';
const _long = 'Test Company With A Long Name Lahore';
const _parties = <Party>[
  Party(id: 'A1', name: _agent, type: 'agent', code: 'AG-0001', phone: '0300 1110001'),
  Party(id: 'A2', name: _agent, type: 'agent', code: 'AG-0002', phone: '0300 1110002'),
  Party(id: 'C1', name: _person, type: 'customer', code: 'CU-0001', phone: '0300 1110003'),
  Party(id: 'C2', name: _person, type: 'customer', code: 'CU-0002', phone: '0300 1110004'),
  // Longer codes that begin alike, the longest first.
  Party(id: 'C9', name: 'Test Person Nine', type: 'customer', code: 'CU-10000'),
  Party(id: 'C8', name: 'Test Person Eight', type: 'customer', code: 'CU-1000'),
  Party(id: 'A7', name: _long, type: 'agent', code: 'AG-0007'),
  Party(id: 'V1', name: _hotel, type: 'vendor', code: 'VN-0001', phone: '0300 1110005'),
  Party(id: 'V2', name: _hotel, type: 'vendor', code: 'VN-0002', phone: '0300 1110006'),
];

List<PostingAgent> _of(String type) => [
      for (final p in _parties)
        if (p.type == type) PostingAgent(p.id, p.name, code: p.code),
    ];

PostingRow _row(String id,
        {String account = '', String name = '', bool posted = false}) =>
    PostingRow.fromJson({
      'id': id,
      'line': 1,
      'fields': {
        'name': 'Test Traveller $id',
        'passportNumber': 'ZZ100000$id',
        'salePkr': 45000,
      },
      'agentId': account,
      'agentName': name,
      'status': {
        'import': 'Imported',
        'allocation': account.isEmpty ? 'Not Allocated' : 'Allocated',
        'posting':
            posted ? 'Posted to Agent Account' : 'Not Posted to Agent Account',
        if (posted) 'payment': 'Payment Pending',
      },
      if (posted)
        'posting': {
          'ref': 'MF-PST-1',
          'invoice': 'MF-INV-1',
          'by': 'Test Accounts',
          'at': '2026-12-21T09:00:00Z',
        },
    });

PostingBoard _board(List<PostingRow> rows) => PostingBoard(
      service: 'hotel',
      fields: const [
        PostingField('name', 'Passenger name', 'text', true),
        PostingField('passportNumber', 'Passport number', 'passport', true),
        PostingField('salePkr', 'Sale amount (PKR)', 'money', false),
      ],
      template: const [],
      rows: rows,
      agents: _of('agent'),
      customers: _of('customer'),
      vendors: _of('vendor'),
      batches: const [],
      services: const ['hotel'],
      canImport: true,
      canPost: true,
    );

const _invoice = InvoiceDoc(
    id: 'inv1',
    number: 'MF-INV-1',
    customerName: _person,
    phone: '0300 1110003',
    dept: 'hotels',
    items: [InvoiceItem(title: 'Hotel, 3 nights', unitPkr: 90000)]);

// ── Made-up servers ────────────────────────────────────────────────────
class _Posting implements ServicePostingApi {
  _Posting(this.rows);
  final List<PostingRow> rows;
  @override
  Future<PostingBoard> board(String service) async => _board(rows);
  @override
  Future<PostingSummary> summary() async => const PostingSummary(
      all: PostingCount(total: 1, unposted: 1),
      services: {},
      labels: {'hotel': 'Hotel'});
  @override
  Future<({List<StuckRow> stuck, List<StuckRow> manual})> stuckRows(
          String service) async =>
      (stuck: const <StuckRow>[], manual: const <StuckRow>[]);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Statements implements AgentStatementApi {
  final asked = <String>[];
  @override
  Future<List<StatementAccount>> accounts() async => [
        for (final p in _parties)
          if (p.type != 'vendor')
            StatementAccount.fromMap({
              'id': p.id,
              'name': p.name,
              'type': p.type,
              'code': p.code,
              'phone': p.phone,
            }),
      ];
  @override
  Future<AgentStatement> statement(String partyId,
      {String from = '', String to = '', String service = ''}) async {
    asked.add(partyId);
    return AgentStatement(
        account: (await accounts()).firstWhere((a) => a.id == partyId),
        opening: 0,
        invoiced: 0,
        received: 0,
        balance: 0,
        aging: const [0, 0, 0, 0],
        services: const [],
        lines: const []);
  }
}

class _Lists implements TravellerListApi {
  final asked = <String>[];
  @override
  Future<List<TravellerAccount>> accounts() async => [
        TravellerAccount.fromMap(
            const {'id': 'cash', 'name': 'Cash sale', 'type': 'cash'}),
        for (final p in _parties)
          if (p.type != 'vendor')
            TravellerAccount.fromMap(
                {'id': p.id, 'name': p.name, 'type': p.type, 'code': p.code}),
      ];
  @override
  Future<List<ListedTraveller>> travellers(String accountId) async {
    asked.add(accountId);
    return const [];
  }

  @override
  Future<({int added, int skipped})> importRows(String accountId,
      {required String source, required List<TravellerDraft> rows}) async {
    asked.add('$accountId ${rows.single.name}');
    return (added: 1, skipped: 0);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Repo implements AdminRepo {
  final saved = <InvoiceDoc>[];
  @override
  Future<InvoiceSaveResult> saveInvoice(InvoiceDoc doc,
      {String? existingId}) async {
    saved.add(doc);
    return const InvoiceSaveResult(id: 'inv-new', ledgerPosted: true);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Bills implements InvoiceCostWriter {
  final posted = <FinTxn>[];
  @override
  Future<void> post(FinTxn txn, {required String logAs}) async =>
      posted.add(txn);
}

class _Rates extends FxApi {
  @override
  Future<FxStamp> rate(String c, {String date = ''}) async => const FxStamp();
}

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
                    uid: 'u1',
                    email: 'desk@example.test',
                    isAnonymous: false,
                    isEmailVerified: true),
                providerData: []));
  @override
  Future<String?> getIdToken(bool forceRefresh) async => 'tok';
}

/// What the real server answers: the agents with their codes, the saved
/// customers without, and no phone for the vendors of the Posting Center.
http.Client Function() _serverOf(List<Party> parties) =>
    () => MockClient((r) async {
          List<Map<String, String>> of(String type,
                  {bool code = true, bool phone = true}) =>
              [
                for (final p in parties)
                  if (p.type == type && p.enabled)
                    {
                      'id': p.id,
                      'name': p.name,
                      if (code) 'code': p.code,
                      if (phone) 'phone': p.phone,
                    },
              ];
          final answer = switch (r.url.path.split('/').last) {
            'quotation-agents' => {'agents': of('agent')},
            'quick-customers' => {'agents': of('customer', code: false)},
            'next-invoice-number' => const {'number': 'MF-INV-20261222-0042'},
            'books' => const <String, Object>{},
            'rows' => {
                'fields': const [
                  {'key': 'name', 'label': 'Passenger name', 'type': 'text'},
                ],
                'agents': of('agent'),
                'customers': of('customer'),
                'vendors': of('vendor', phone: false),
                'canPost': true,
              },
            _ => null,
          };
          return answer == null
              ? http.Response('{}', 404)
              : http.Response(json.encode({'ok': true, ...answer}), 200);
        });

final _server = _serverOf(_parties);

// ── Opening a screen and choosing on it ────────────────────────────────
final _posting =
    _Posting([_row('1', account: 'A1', name: _agent, posted: true)]);
final _statements = _Statements();
final _lists = _Lists();
final _repo = _Repo();
final _bills = _Bills();

Future<ProviderContainer> _open(WidgetTester t,
    Widget Function(BuildContext context, ProviderContainer c) child,
    {Size size = const Size(1440, 1200),
    Stream<List<Party>>? parties}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final c = ProviderContainer(overrides: [
    finPermsProvider.overrideWithValue(
        const FinanceUser(email: 'desk@example.test', admin: true)),
    staffSelfProvider.overrideWith((ref) => Stream.value(const StaffMember(
        email: 'desk@example.test',
        name: 'Test Owner',
        department: Department.superAdmin))),
    partiesProvider.overrideWith((ref) => parties ?? Stream.value(_parties)),
    finAccountsProvider
        .overrideWith((ref) => Stream.value(const <FinAccount>[])),
    finTxnsProvider.overrideWith((ref) => Stream.value(const <FinTxn>[])),
    invoicesProvider.overrideWith((ref) => Stream.value(const [_invoice])),
    entryTypeBookProvider
        .overrideWith((ref) => Stream.value(const EntryTypeBook())),
    rateTableProvider.overrideWith((ref) => Stream.value(RateTable.empty)),
    fxCurrenciesProvider.overrideWith((ref) async => const <FxCurrency>[]),
    fxApiProvider.overrideWithValue(_Rates()),
    docSettingsProvider.overrideWith((ref) => Stream.value(null)),
    paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
    packagesProvider.overrideWith((ref) => Stream.value(const [])),
    servicePostingApiProvider.overrideWithValue(_posting),
    agentStatementApiProvider.overrideWithValue(_statements),
    travellerListApiProvider.overrideWithValue(_lists),
    adminRepoProvider.overrideWithValue(_repo),
    invoiceCostWriterProvider.overrideWithValue(_bills),
  ]);
  addTearDown(c.dispose);
  c.listen(staffSelfProvider, (_, _) {});
  await t.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: consoleTheme(ConsolePalette.light, AppTheme.console),
          home: Scaffold(body: Builder(builder: (b) => child(b, c))))));
  await t.pumpAndSettle();
  return c;
}

/// A button that opens a window the way the screens do.
Widget _button(VoidCallback open) =>
    TextButton(onPressed: open, child: const Text('open'));

Finder _key(String k) => find.byKey(ValueKey(k));

/// The one box whose key begins with [k]: some carry the chosen id.
Finder _keyed(String k) => find.byWidgetPredicate((w) =>
    w.key is ValueKey<String> &&
    (w.key! as ValueKey<String>).value.startsWith(k));

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> _choose(WidgetTester t, Finder box, String id) async {
  await _tap(t, box);
  await _tap(t, _key('picker-option-$id'));
}

/// What is written in the closed box, its label left out.
List<String> _said(WidgetTester t, Finder box) => [
      for (final x in t.widgetList<Text>(
          find.descendant(of: box, matching: find.byType(Text))))
        x.data ?? x.textSpan!.toPlainText(),
    ];

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    FirebaseAuthPlatform.instance = _Auth();
  });
  setUp(() {
    _statements.asked.clear();
    _lists.asked.clear();
    _repo.saved.clear();
    _bills.posted.clear();
  });

  group('the box says which of two accounts of one name was chosen', () {
    testWidgets('the posting window: agent, vendor for all, vendor of a row',
        (t) async {
      PostingRequest? sent;
      final rows = [_row('1')];
      await _open(
          t,
          (b, _) => _button(() async => sent = await showDialog(
              context: b,
              builder: (_) =>
                  PostToAccountDialog(board: _board(rows), rows: rows))));
      await _tap(t, find.text('open'));
      final agent = _key('post-agent-false');
      await _choose(t, agent, 'A2');
      expect(_said(t, agent), contains('AG-0002 · $_agent'));
      final all = _key('post-vendor-all');
      await _choose(t, all, 'V2');
      expect(_said(t, all), contains('VN-0002 · $_hotel'));
      final one = _key('post-vendor-1');
      await _choose(t, one, 'V1');
      expect(_said(t, one), contains('VN-0001 · $_hotel'));
      await t.enterText(_key('post-cost-1'), '30000');
      await _tap(t, _key('post-confirm'));
      expect(sent!.agentId, 'A2');
      expect(sent!.costs['1']!.vendorId, 'V1');
    });

    testWidgets('the posting window: customer', (t) async {
      final rows = [_row('1')];
      await _open(
          t, (_, _) => PostToAccountDialog(board: _board(rows), rows: rows));
      await _tap(t, find.text('B2C · Cash sale / customer'));
      final box = _key('post-agent-true');
      await _choose(t, box, 'C2');
      expect(_said(t, box), contains('CU-0002 · $_person'));
    });

    testWidgets('the posting window finds a customer by his telephone',
        (t) async {
      late PostingBoard board;
      final rows = [_row('1')];
      await http.runWithClient(
          () async => board = await const HttpServicePostingApi().board('hotel'),
          _server);
      await _open(t, (_, _) => PostToAccountDialog(board: board, rows: rows));
      await _tap(t, find.text('B2C · Cash sale / customer'));
      final box = _key('post-agent-true');
      await _tap(t, box);
      final search = _key('picker-search');
      expect(t.widget<TextField>(search).decoration!.hintText,
          'Type a name, code or phone');
      await t.enterText(search, '0300 1110004');
      await t.pumpAndSettle();
      // Not found, he was opened a second time.
      expect(_key('picker-option-__add__'), findsNothing);
      await _tap(t, _key('picker-option-C2'));
      expect(_said(t, box), contains('CU-0002 · $_person'));
      // The vendors come without one, and none is asked for.
      await _tap(t, _key('post-vendor-all'));
      expect(t.widget<TextField>(search).decoration!.hintText,
          'Type a name or code');
    });

    testWidgets('the posting window opens on the customer its entries are '
        'allocated to', (t) async {
      final rows = [_row('1', account: 'C2', name: _person)];
      await _open(
          t, (_, _) => PostToAccountDialog(board: _board(rows), rows: rows));
      expect(find.text('Post to customer account'), findsOneWidget);
      expect(_said(t, _key('post-agent-true')),
          contains('CU-0002 · $_person'));
    });

    testWidgets('the entry card: account and vendor', (t) async {
      await _open(t, (_, _) => const ServicePostingScreen());
      await _tap(t, _key('posting-view-posted').first);
      await _tap(t, _key('posting-view-1'));
      await _tap(t, _key('posting-entry-edit'));
      final account = _key('posting-entry-agent');
      expect(_said(t, account), contains('AG-0001 · $_agent'));
      await _choose(t, account, 'C2');
      expect(_said(t, account), contains('CU-0002 · $_person'));
      await _choose(t, account, 'A2');
      expect(_said(t, account), contains('AG-0002 · $_agent'));
      final vendor = _key('posting-entry-vendor');
      await _choose(t, vendor, 'V2');
      expect(_said(t, vendor), contains('VN-0002 · $_hotel'));
    });

    testWidgets('the service entry; sale and cost go to the accounts chosen',
        (t) async {
      await _open(
          t,
          (b, _) => _button(() => showDialog<void>(
              context: b,
              builder: (_) => const ServiceEntryDialog(
                  initialService: 'umrah', airports: []))),
          size: const Size(1440, 2400));
      await _tap(t, find.text('open'));
      await _choose(t, _keyed('entry-customer-'), 'A2');
      expect(_said(t, _keyed('entry-customer-')),
          contains('AG-0002 · $_agent'));
      await _choose(t, _keyed('entry-vendor-'), 'V2');
      expect(_said(t, _keyed('entry-vendor-')), contains('VN-0002 · $_hotel'));
      for (final (k, v) in const [
        ('entry-name', 'Test Traveller One'),
        ('entry-package', 'Test package'),
        ('entry-amount', '45000'),
        ('entry-cost', '30000'),
      ]) {
        await t.enterText(_key(k), v);
      }
      await t.pumpAndSettle();
      await _tap(t, _key('entry-save'));
      final sale = _repo.saved.single;
      expect((sale.partyType, sale.customerName), ('b2b', _agent));
      expect((sale.agentId, sale.phone), ('A2', '0300 1110002'));
      final bill = _bills.posted.single;
      expect((bill.partyId, bill.amountPkr), ('V2', 30000));
    });

    testWidgets('an invoice: the agent it posts to', (t) async {
      await http.runWithClient(() async {
        await _open(t, (b, c) => _button(() => showInvoiceEditor(b, c)),
            size: const Size(1280, 2400));
        await _tap(t, find.text('open'));
        await _tap(t, find.text('B2B — Travel agent'));
        final box = _key('invoice-agent-search');
        await _choose(t, box, 'A2');
        expect(_said(t, box), contains('AG-0002 · $_agent'));
      }, _server);
    });

    testWidgets('an invoice: the saved customer, until the name is changed',
        (t) async {
      await http.runWithClient(() async {
        await _open(t, (b, c) => _button(() => showInvoiceEditor(b, c)),
            size: const Size(1280, 2400));
        await _tap(t, find.text('open'));
        final box = _key('invoice-customer-search');
        await _tap(t, box);
        // The server sends their telephones and no codes.
        expect(
            t.widget<TextField>(_key('picker-search')).decoration!.hintText,
            'Type a name or phone');
        await t.enterText(_key('picker-search'), '1110004');
        await t.pumpAndSettle();
        await _tap(t, _key('picker-option-C2'));
        expect(_said(t, box), contains(_person));
        final name = find.widgetWithText(TextField, 'Customer name *');
        expect(t.widget<TextField>(name).controller!.text, _person);
        // Another person typed over it: the box says so.
        await t.enterText(name, 'Test Person Seven');
        await t.pumpAndSettle();
        expect(_said(t, box), contains('Choose a saved customer'));
      }, _server);
    });

    testWidgets('a credit note', (t) async {
      await _open(t, (_, _) => const NoteDialog(credit: true));
      final box = _key('note-party');
      await _choose(t, box, 'A2');
      expect(_said(t, box), contains('AG-0002 · $_agent'));
    });

    testWidgets('an agent statement', (t) async {
      await _open(t, (_, _) => const AgentStatementView());
      final box = _key('statement-account');
      await _tap(t, box);
      expect(_said(t, _key('picker-option-A2')),
          containsAllInOrder([_agent, 'TRAVEL AGENT']));
      await _tap(t, _key('picker-option-A2'));
      expect(_said(t, box), contains('AG-0002 · $_agent'));
      expect(_statements.asked.last, 'A2');
    });

    testWidgets('a statement of Finance', (t) async {
      await _open(t, (_, _) => const StatementBody());
      final box = _key('statement-party');
      await _choose(t, box, 'C2');
      expect(_said(t, box), contains('CU-0002 · $_person'));
      await _tap(t, find.text('Vendors'));
      await _choose(t, box, 'V2');
      expect(_said(t, box), contains('VN-0002 · $_hotel'));
    });

    testWidgets('the general ledger', (t) async {
      await _open(t, (_, _) => const GeneralLedgerScreen());
      final box = _key('gl-party');
      await _tap(t, box);
      // Short words: on a phone the name needs the room.
      for (final (id, kind) in const [
        ('A1', 'AGENT'),
        ('C1', 'CUSTOMER'),
        ('V1', 'VENDOR'),
      ]) {
        expect(_said(t, _key('picker-option-$id')).last, kind);
      }
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      await _choose(t, box, 'V2');
      expect(_said(t, box), contains('VN-0002 · $_hotel'));
    });

    testWidgets('the traveller lists', (t) async {
      await _open(t, (_, _) => const TravellerListDialog(canManage: true));
      final box = _key('traveller-account');
      await _tap(t, box);
      expect(_said(t, _key('picker-option-A2')),
          containsAllInOrder([_agent, 'TRAVEL AGENT']));
      await _tap(t, _key('picker-option-A2'));
      expect(_said(t, box), contains('AG-0002 · $_agent'));
      expect(_lists.asked, ['A2']);
    });

    testWidgets('a new traveller of the register', (t) async {
      await _open(t, (b, _) => _button(() => typeNewTraveller(b, _lists)));
      await _tap(t, find.text('open'));
      final box = _key('new-traveller-account');
      await _choose(t, box, 'A2');
      expect(_said(t, box), contains('AG-0002 · $_agent'));
      await t.enterText(_key('new-traveller-name'), 'Test Person Nine');
      await _tap(t, _key('new-traveller-save'));
      expect(_lists.asked, ['A2 Test Person Nine']);
    });

    testWidgets('a cost of an invoice', (t) async {
      await _open(t, (_, _) => const InvoiceCostsDialog(invoice: _invoice));
      await _tap(t, _key('cost-line-0'));
      await _choose(t, _keyed('cost-vendor-'), 'V2');
      expect(_said(t, _keyed('cost-vendor-')), contains('VN-0002 · $_hotel'));
    });

    testWidgets('a receipt: the code stands under the name', (t) async {
      await _open(
          t, (b, _) => _button(() => showVoucherDialog(b, VoucherType.receipt)));
      await _tap(t, find.text('open'));
      expect(find.text('CU-0002'), findsNothing);
      await _choose(t, _key('voucher-party-browse'), 'C2');
      expect(find.widgetWithText(TextField, _person), findsOneWidget);
      expect(find.text('CU-0002'), findsOneWidget);
    });
  });

  group('a sale that goes to another account than the box names:', () {
    const twins = [
      Party(id: 'C1', name: _person, type: 'customer', code: 'CU-0001'),
      Party(id: 'C2', name: _person, type: 'customer', code: 'CU-0002'),
    ];
    final question = _key('sale-account');
    String asked(WidgetTester t) => question.evaluate().isEmpty
        ? ''
        : t.widget<Text>(_key('sale-account-why')).data!;

    /// The service entry with a sale of 45,000 to [id]; or to a new
    /// customer called [name].
    Future<void> entry(WidgetTester t, List<Party> parties,
        {String id = '', String name = ''}) async {
      await _open(
          t,
          (b, _) => _button(() => showDialog<void>(
              context: b,
              builder: (_) => const ServiceEntryDialog(
                  initialService: 'umrah', airports: []))),
          size: const Size(1440, 2400),
          parties: Stream.value(parties));
      await _tap(t, find.text('open'));
      if (id.isNotEmpty) {
        await _choose(t, _keyed('entry-customer-'), id);
      } else {
        await _tap(t, _keyed('entry-customer-'));
        await _tap(t, _key('picker-option-__add__'));
        await t.enterText(_key('entry-ask'), name);
        await _tap(t, _key('entry-ask-ok'));
      }
      for (final (k, v) in const [
        ('entry-name', 'Test Traveller One'),
        ('entry-package', 'Test package'),
        ('entry-amount', '45000'),
      ]) {
        await t.enterText(_key(k), v);
      }
      await t.pumpAndSettle();
      await _tap(t, _key('entry-save'));
    }

    for (final (what, parties, id, said) in const [
      (
        'another customer has his name',
        twins,
        'C2',
        'You chose CU-0002 · $_person. The sale will be posted to CU-0001 · '
            '$_person, because it has the same name.'
      ),
      (
        'a disabled customer has his name',
        [
          Party(id: 'C1', name: _person, type: 'customer', code: 'CU-0001', enabled: false),
          Party(id: 'C2', name: _person, type: 'customer', code: 'CU-0002'),
        ],
        'C2',
        'You chose CU-0002 · $_person. The sale will be posted to CU-0001 · '
            '$_person (disabled), because it has the same name.'
      ),
      (
        'an agent has his telephone',
        [
          Party(id: 'A1', name: _agent, type: 'agent', code: 'AG-0001', phone: '0300 1110001'),
          Party(id: 'C9', name: _person, type: 'customer', code: 'CU-0009', phone: '+92 300 1110001'),
        ],
        'C9',
        'You chose CU-0009 · $_person. The sale will be posted to AG-0001 · '
            '$_agent, because it has the same phone number.'
      ),
    ]) {
      testWidgets('the service entry asks when $what', (t) async {
        await entry(t, parties, id: id);
        expect(asked(t), startsWith(said));
        // Enter is the safe answer, and nothing typed is lost.
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        expect(question, findsNothing);
        expect(_repo.saved, isEmpty);
        expect(t.widget<TextField>(_key('entry-amount')).controller!.text,
            '45,000');
        // It may go there: whoever saves has read it.
        await _tap(t, _key('entry-save'));
        await _tap(t, _key('sale-account-save'));
        final sale = _repo.saved.single;
        expect((sale.partyType, sale.customerName, sale.agentId),
            ('b2c', _person, ''));
        expect(_key('entry-save'), findsNothing);
      });
    }

    testWidgets('the service entry does not ask when the sale goes to the '
        'account in the box', (t) async {
      for (final (parties, id, agentId) in const [
        // Each has a telephone of his own.
        (_parties, 'C2', ''),
        (twins, 'C1', ''),
        // An agent stands on the invoice by his account, whoever else has
        // his name or his telephone.
        (_parties, 'A2', 'A2'),
        ([
          Party(id: 'C1', name: _person, type: 'customer', code: 'CU-0001', phone: '0300 1110001'),
          Party(id: 'V1', name: _hotel, type: 'vendor', code: 'VN-0001', phone: '0300 1110001'),
          Party(id: 'Z1', name: _agent, type: 'agent', code: 'AG-0001', phone: '0300 1110001'),
        ], 'Z1', 'Z1'),
      ]) {
        _repo.saved.clear();
        await entry(t, parties, id: id);
        expect(asked(t), '', reason: id);
        expect(_repo.saved.single.agentId, agentId, reason: id);
      }
    });

    testWidgets('a new customer with the name of an account there is',
        (t) async {
      await entry(t, _parties, name: _hotel);
      expect(asked(t),
          startsWith('The sale will be posted to VN-0001 · $_hotel (a vendor).'));
      expect(find.text('This name has an account already'), findsOneWidget);
      await _tap(t, _key('sale-account-back'));
      expect(_repo.saved, isEmpty);
      // A name nobody has opens an account, without a word.
      await _tap(t, _keyed('entry-customer-'));
      await t.enterText(_key('picker-search'), 'xyzzy');
      await t.pumpAndSettle();
      await _tap(t, _key('picker-option-__add__'));
      await t.enterText(_key('entry-ask'), 'Test Person Eleven');
      await _tap(t, _key('entry-ask-ok'));
      await _tap(t, _key('entry-save'));
      expect(asked(t), '');
      expect(_repo.saved.single.customerName, 'Test Person Eleven');
    });

    /// The invoice editor with one line, to the saved customer C2.
    Future<void> invoice(WidgetTester t, {Stream<List<Party>>? all}) async {
      await _open(t, (b, c) => _button(() => showInvoiceEditor(b, c)),
          size: const Size(1280, 3200), parties: all ?? Stream.value(twins));
      await _tap(t, find.text('open'));
      await _choose(t, _key('invoice-customer-search'), 'C2');
      await _tap(t, _key('invoice-add-visa'));
      for (final (k, v) in const [
        ('svc-visaType', 'Umrah Visa'),
        ('svc-duration', '15 Days'),
        ('svc-travellers', '1'),
        ('svc-fee', '45000'),
      ]) {
        if (_key(k).evaluate().isEmpty) continue;
        await t.ensureVisible(_key(k));
        await t.enterText(_key(k), v);
      }
      await t.pumpAndSettle();
      await _tap(t, _key('svc-add'));
      expect(_key('svc-add'), findsNothing);
    }

    Future<void> save(WidgetTester t) async {
      await t.ensureVisible(_key('invoice-save'));
      await t.tap(_key('invoice-save'));
      // The accounts, and the number of the invoice.
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      await t.pumpAndSettle();
    }

    /// What the editor asks before every save.
    final sure = find.text('Save this invoice?');

    for (final (who, all) in [
      ('a login that sees all accounts', null),
      // The sales desks may not read them: their own list has him too.
      (
        'a login that sees only the saved customers',
        () => Stream<List<Party>>.error(StateError('permission-denied'))
      ),
    ]) {
      testWidgets('an invoice to a saved customer asks, for $who', (t) async {
        await http.runWithClient(() async {
          await invoice(t, all: all?.call());
          await save(t);
          final chosen = all == null ? 'CU-0002 · $_person' : _person;
          final goes = all == null ? 'CU-0001 · $_person' : _person;
          expect(asked(t),
              startsWith('You chose $chosen. The sale will be posted to $goes, '
                  'because it has the same name.'));
          await _tap(t, _key('sale-account-back'));
          expect(sure, findsNothing);
          expect(_repo.saved, isEmpty);
          // The editor is not stuck.
          await save(t);
          await _tap(t, _key('sale-account-save'));
          expect(sure, findsOneWidget);
          await _tap(
              t, find.widgetWithText(FilledButton, 'Save invoice').last);
          for (var i = 0; i < 12; i++) {
            await t.pump(const Duration(milliseconds: 100));
          }
          await t.pumpAndSettle();
          expect(_repo.saved.single.customerName, _person);
        }, _serverOf(twins));
      });
    }

    testWidgets('an invoice does not ask when his telephone is his own, or '
        'another name was typed', (t) async {
      await http.runWithClient(() async {
        await invoice(t, all: Stream.value(_parties));
        await save(t);
        expect(asked(t), '');
        expect(sure, findsOneWidget);
        await _tap(t, find.text('Cancel').last);
        await t.enterText(find.widgetWithText(TextField, 'Customer name *'),
            'Test Person Seven');
        await t.pumpAndSettle();
        await save(t);
        expect(asked(t), '');
        expect(sure, findsOneWidget);
      }, _server);
    });

    test('the account is looked for as the save does it', () {
      const parties = [
        Party(id: 'b', name: _person, type: 'customer', phone: '0300 1110003'),
        Party(id: 'a', name: 'TEST  twin person', type: 'vendor', enabled: false),
        Party(id: 'd', name: _agent, type: 'agent', phone: '0300 1110001'),
        Party(id: 'c', name: _hotel, type: 'vendor', phone: '+92 300 1110001'),
      ];
      String at(String name, [String phone = '']) =>
          partyOfSale(parties, name: name, phone: phone)?.id ?? '-';
      // The telephone before the name; of several the first by its id.
      expect(at(_person, '03001110001'), 'c');
      expect(at(_person, '0300 1110003'), 'b');
      expect(at(_person), 'a');
      expect(at(_person, '0300 9990009'), 'a');
      expect(at('Test Person Eleven', '0300 9990009'), '-');
      expect(at(''), '-');
    });
  });

  testWidgets('a code finds its own account first, however it is written',
      (t) async {
    await _open(t, (_, _) => const NoteDialog(credit: true));
    final box = _key('note-party');
    for (final (typed, id, code) in const [
      ('CU-0002', 'C2', 'CU-0002'),
      ('cu0002', 'C2', 'CU-0002'),
      ('CU 0002', 'C2', 'CU-0002'),
      ('AG–0002', 'A2', 'AG-0002'),
      ('VN-۰۰۰۲', 'V2', 'VN-0002'),
      ('CU-٠٠٠١', 'C1', 'CU-0001'),
      // A longer code begins with this one.
      ('CU-1000', 'C8', 'CU-1000'),
      ('1000', 'C8', 'CU-1000'),
      // A telephone, as people write it and as a chat hands it on.
      ('+92 300 1110004', 'C2', 'CU-0002'),
      ('\u206692-300-1110006\u2069', 'V2', 'VN-0002'),
      ('03001110002', 'A2', 'AG-0002'),
    ]) {
      await _tap(t, box);
      await t.enterText(_key('picker-search'), typed);
      await t.pumpAndSettle();
      expect(_key('picker-option-$id'), findsOneWidget, reason: typed);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(_said(t, box).any((x) => x.startsWith('$code · ')), isTrue,
          reason: '"$typed" and Enter gave ${_said(t, box)}');
    }
  });

  testWidgets('on a 360 px phone the box keeps its height and the name can '
      'be read', (t) async {
    await _open(t, (_, _) => const NoteDialog(credit: true),
        size: const Size(360, 780));
    final box = _key('note-party');
    final empty = t.getSize(box).height;
    await _choose(t, box, 'A7');
    final said = find.descendant(
        of: box, matching: find.text('AG-0007 · $_long'));
    expect(said, findsOneWidget);
    final text = t.renderObject<RenderParagraph>(
        find.descendant(of: said, matching: find.byType(RichText)));
    expect(text.didExceedMaxLines, isFalse);
    expect(t.getSize(box).height, empty);
  });

  testWidgets('the steps of costing name the vendor by its code',
      (t) async {
    await _open(t, (_, _) => const CostEntrySteps(invoice: _invoice));
    final box = _keyed('steps-vendor-').first;
    await _choose(t, box, 'V2');
    expect(_said(t, _keyed('steps-vendor-').first),
        contains('VN-0002 · $_hotel'));
  });
}
