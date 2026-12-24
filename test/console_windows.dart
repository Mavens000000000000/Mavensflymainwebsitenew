/// The console's windows on Gill Travel's books, for the tests of release
/// 24's screens: the real AdminRepo on the in-memory database, in the
/// console's own look (a window stands 10 px from the sides of a phone, as
/// it really does), with the console's real fonts. Not a test.
///
///     setUpAll(() async {
///       await installLedger();
///       await loadConsoleFonts();
///     });
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/core/utils/app_messenger.dart';
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/repositories.dart' show paymentSettingsProvider;
import 'package:mavensfly/data/safeguards_api.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/excess_allocation_dialog.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart' show DetailRow;

import 'support/console_look.dart';
import 'support/gill_ledger.dart';

/// The two sizes the owner's staff work at.
const phone = Size(390, 844);
const laptop = Size(1366, 900);

const ceo = StaffMember(
  email: 'ceo@example.test',
  name: 'CEO',
  department: Department.superAdmin,
  enabled: true,
);
const manager = StaffMember(
  email: 'accounts@example.test',
  name: 'Nida Akram',
  department: Department.accounts,
  role: 'deptAdmin',
  enabled: true,
);
const managerPerms = FinanceUser(
  email: 'accounts@example.test',
  admin: true,
  role: 'financeManager',
);

const _accounts = <Map<String, dynamic>>[
  {'id': 'cash', 'name': 'Cash in Hand', 'type': 'asset', 'isCash': true},
  {'id': 'bank', 'name': 'Bank Account', 'type': 'asset', 'isCash': true},
  {'id': 'ar', 'name': 'Accounts Receivable', 'type': 'asset'},
  {
    'id': 'ar_agents',
    'name': 'Receivable - Travel Agents',
    'type': 'asset',
    'parentId': 'ar',
  },
  {'id': 'taxes_payable', 'name': 'Taxes Payable', 'type': 'liability'},
  {'id': 'sales_umrah', 'name': 'Sales - Umrah', 'type': 'income'},
];

class _NoEmails implements DocumentEmailApi {
  @override
  Future<Set<String>?> sentNumbers(DocEmailKind kind) async => const {};
  @override
  Future<List<DocEmailRecord>?> history(DocEmailKind k, String n) async =>
      const [];
  @override
  Future<MailboxStatus?> mailboxes() async => (company: true, gmail: true);
  @override
  Future<void> send(DocumentEmailRequest request) async {}
}

/// [child] on the books, in the console's own look: its lists follow the
/// database, and what it writes goes through [writer], the real repository.
/// [recent] says which papers the screens hold, as the console holds the
/// newest only; without it they hold all.
///
/// [ledger] gives the entries in place of the database: a test that changes
/// them, and nothing else, sends them itself.
///
/// [lookInside] lays the console's look as the app does, inside the page only
/// (main.dart, admin_dashboard.dart): a window that is opened from outside it
/// shows, at night, the letters of the night on the paper of the day.
Widget consoleWindows(
  Widget child, {
  AdminRepo? writer,
  StaffMember me = manager,
  FinanceUser perms = managerPerms,
  List<Party>? parties,
  Books books = const Books(),
  bool Function(InvoiceDoc d)? recent,
  Stream<List<FinTxn>>? ledger,
  bool lookInside = false,
  List overrides = const [],
}) => ProviderScope(
  overrides: [
    staffSelfProvider.overrideWith((ref) => Stream.value(me)),
    finPermsProvider.overrideWithValue(perms),
    invoicesProvider.overrideWith(
      (ref) => store.live(
        () => [
          for (final e in store.col('invoices'))
            if (recent?.call(inv(e.key.split('/').last)) ?? true)
              inv(e.key.split('/').last),
        ],
      ),
    ),
    finTxnsProvider.overrideWith((ref) => ledger ?? store.live(txns)),
    finAccountsProvider.overrideWith(
      (ref) => Stream.value([
        for (final a in _accounts) FinAccount.fromMap(a['id'] as String, a),
      ]),
    ),
    partiesProvider.overrideWith(
      (ref) => parties != null
          ? Stream.value(parties)
          : store.live(
              () => [
                for (final e in store.col('parties'))
                  Party.fromMap(e.key.split('/').last, e.value),
              ],
            ),
    ),
    docSettingsProvider.overrideWith((ref) => Stream.value(null)),
    paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
    documentEmailApiProvider.overrideWithValue(_NoEmails()),
    docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
    booksFetchProvider.overrideWithValue(() async => books),
    adminRepoProvider.overrideWithValue(writer ?? repo),
    ...overrides,
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    scaffoldMessengerKey: rootMessengerKey,
    navigatorKey: rootNavigatorKey,
    theme: lookInside ? AppTheme.light : AppTheme.console,
    builder: lookInside ? null : consoleLookBuilder,
    home: lookInside
        ? Builder(
            builder: (context) =>
                consoleLookBuilder(context, Scaffold(body: child)),
          )
        : Scaffold(body: child),
  ),
);

void windowSize(WidgetTester t, Size size) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

/// Night mode for one test.
void night(bool on) {
  consoleBrightness.value = on;
  addTearDown(() => consoleBrightness.value = false);
}

/// The database says no, as Firestore says it.
Never denied(String path) => throw FirebaseException(
  plugin: 'cloud_firestore',
  code: 'permission-denied',
  message: 'Missing or insufficient permissions.',
);

/// The connection is gone, as Firestore says it.
Never offline(String path) => throw FirebaseException(
  plugin: 'cloud_firestore',
  code: 'unavailable',
  message: 'The service is currently unavailable.',
);

/// Lets the database and the screens answer each other.
Future<void> settle(WidgetTester t, [int turns = 14]) async {
  for (var i = 0; i < turns; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await t.pump(const Duration(milliseconds: 60));
  }
}

Future<void> press(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f);
  await settle(t);
}

Finder key(String k) => find.byKey(ValueKey(k));

/// Every word on the screen, or in [of], in order.
String wordsOf(WidgetTester t, [Finder? of]) => [
  for (final e
      in (of == null
              ? find.byType(Text)
              : find.descendant(of: of, matching: find.byType(Text)))
          .evaluate())
    (e.widget as Text).data ?? (e.widget as Text).textSpan?.toPlainText() ?? '',
].join(' | ');

/// What the window on top says beside [label] in its list of facts, or '' when
/// it has no such row.
String saidOf(WidgetTester t, String label) => [
  for (final r in t.widgetList<DetailRow>(
    find.descendant(
      of: find.byType(AlertDialog).last,
      matching: find.byWidgetPredicate(
        (w) => w is DetailRow && w.label == label,
      ),
    ),
  ))
    r.value,
].join(' | ');

/// The bar at the bottom of the page, or '(no bar)'.
String bar(WidgetTester t) => find.byType(SnackBar).evaluate().isEmpty
    ? '(no bar)'
    : wordsOf(t, find.byType(SnackBar).last);

/// The card that stands after a posting, word for word, or '(no card)'.
String posted(WidgetTester t) => key('posted-card').evaluate().isEmpty
    ? '(no card)'
    : wordsOf(t, key('posted-card'));

/// The second invoice of Gill Travel: Rs 300,000, unpaid.
Future<String> secondInvoice({
  String number = 'MF-INV-261220-0002',
  num unitPkr = 300000,
}) async => (await repo.saveInvoice(
  InvoiceDoc(
    number: number,
    partyType: 'b2b',
    agentId: 'AG1',
    customerName: 'Gill Travel',
    agencyName: 'Gill Travel',
    phone: '0300-7777777',
    dept: 'umrah',
    items: [InvoiceItem(title: 'Umrah package x 2', unitPkr: unitPkr)],
    paymentMethod: 'Bank Transfer',
    createdAt: DateTime.utc(2026, 12, 20, 5),
  ),
)).id;

const noorTours = Party(
  id: 'AG2',
  name: 'Noor Tours',
  type: 'agent',
  code: 'AG-0002',
  phone: '0300-8888888',
);
