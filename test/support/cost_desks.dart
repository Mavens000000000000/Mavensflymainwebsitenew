/// Several desks side by side, each with its own console, its own rights
/// and its own (possibly lagging) list, over ONE in-memory Firestore
/// ([MemStore]) that refuses what firestore.rules refuses. The REAL costs
/// window, the REAL cost writer and the REAL Vouchers register run on every
/// desk; every test reads the rows back. Made-up names only.
///
///     setUpAll(() async => store = await installMemFirestore());
///     setUp(() => store.clear());
///     ...
///     final clerk = Desk('clerk', approves: false, voids: false);
///     final ceo = Desk('ceo', ceo: true);
///     houseRules();
///     await office(t, [clerk, ceo]);
///     await costsWindow(t, clerk, inv);
///     await press(t, clerk, 'cost-line-edit-0');
///     ...
///     expect(entries(), ['COST-1', 'COST-1-REV waits', 'COST-2 waits']);
///     expect(owed(), 240000);
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/cost_places.dart' show kWholeInvoiceNote;
import 'package:mavensfly/data/document_email.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/safeguards_api.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/admin_finance.dart'
    show VouchersScreen, showVoucherDetail;
import 'package:mavensfly/features/admin/admin_finance_saas.dart'
    show ServiceCostingScreen;
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_cost_providers.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/cost_entry_steps.dart';
import 'package:mavensfly/features/admin/invoice_costs_dialog.dart';
import 'package:mavensfly/features/admin/widgets/fx_convert.dart'
    show EntryDateButton;
import 'package:mavensfly/features/admin/widgets/search_picker.dart';

import 'mem_firestore_costs.dart';
export 'mem_firestore_costs.dart';

const vendorA = Party(
  id: 'VE-A',
  name: 'ZZ Test Desk',
  type: 'vendor',
  services: ['hotels', 'visas', 'transport', 'ticketing', 'umrah'],
);
const vendorB = Party(
  id: 'VE-B',
  name: 'ZZ Other Desk',
  type: 'vendor',
  services: ['hotels', 'visas', 'transport', 'ticketing', 'umrah'],
);

/// The one database of the office.
late MemStore store;

/// Who is writing to the database now; the rules read it.
late Desk acting;

/// One person at one console. A desk that neither approves nor voids is a
/// clerk; the CEO may do everything; a department head may void but not
/// approve, and edits entries. Every desk but the CEO is an accounts
/// member with a permission map of its own: without [invoicesView] the
/// rules refuse it the read of an invoice, as they do a map trimmed by
/// hand, while they judge its cost entries by that invoice all the same.
class Desk {
  Desk(
    this.name, {
    this.approves = true,
    this.voids = true,
    this.ceo = false,
    this.head = false,
    this.invoicesView = false,
  });
  final String name;
  final bool approves;
  final bool voids;
  final bool ceo;
  final bool head;
  final bool invoicesView;
  late final key = ValueKey('desk-$name');

  /// True while the list behind this desk's screens lags.
  bool behind = false;
  final screen = ValueNotifier<Widget>(const SizedBox());
  final _own = StreamController<void>.broadcast();

  String get email => '$name@example.test';

  StaffMember get me => ceo
      ? StaffMember(
          email: email,
          name: name,
          department: Department.superAdmin,
          enabled: true,
          perms: const {},
          permsConfigured: true,
        )
      : StaffMember(
          email: email,
          name: name,
          department: Department.accounts,
          role: head ? 'deptAdmin' : 'staff',
          enabled: true,
          perms: {
            'accounts.view': true,
            'accounts.post': true,
            'accounts.costing': true,
            if (invoicesView) 'invoices.view': true,
          },
          permsConfigured: true,
        );

  FinanceUser get perms => ceo || (approves && voids)
      ? FinanceUser(email: email, admin: true)
      : FinanceUser(
          email: email,
          perms: {
            'view': true,
            'post': true,
            'journal': true,
            'invoice': true,
            'edit': true,
            'costing': true,
            'export': true,
            if (approves) 'approve': true,
            if (voids) 'void': true,
          },
        );

  Stream<List<FinTxn>> ledger() async* {
    yield txns();
    await for (final _ in _merged()) {
      if (!behind) yield txns();
    }
  }

  Stream<void> _merged() {
    late StreamController<void> c;
    final subs = <StreamSubscription<void>>[];
    c = StreamController<void>(
      onListen: () {
        subs.add(store.changes.stream.listen((_) => c.add(null)));
        subs.add(_own.stream.listen((_) => c.add(null)));
      },
      onCancel: () {
        for (final s in subs) {
          s.cancel();
        }
      },
    );
    return c.stream;
  }

  /// The list of this desk is up to date again.
  void catchUp() {
    behind = false;
    _own.add(null);
  }
}

List<FinTxn> txns() => [
  for (final e in store.col('finTxns'))
    FinTxn.fromMap(e.key.split('/').last, e.value),
]..sort((a, b) => b.date.compareTo(a.date));

/// What the books say the vendor is owed: approved entries, none voided.
num owed([String party = 'VE-A']) => txns()
    .where((x) => isLiveTxn(x) && x.partyId == party)
    .fold<num>(
      0,
      (s, x) =>
          s +
          (isPayableControl(x.creditAccountId) ? x.amountPkr : 0) -
          (isPayableControl(x.debitAccountId) ? x.amountPkr : 0),
    );

/// `COST-1 waits`, `COST-1-REV`, `COST-2 void`: every entry and its state.
List<String> entries() => [
  for (final x in txns())
    '${x.refNo.substring(x.refNo.indexOf('COST'))}'
        '${x.voided
            ? ' void'
            : x.approved
            ? ''
            : ' waits'}',
]..sort();

/// The notes written to the activity log, oldest first.
List<String> notes() => [
  for (final e in store.col('activity')) '${e.value['summary']}',
];

/// firestore.rules, match /finTxns/{id}, in Dart: a closed month takes no
/// new, changed or voided entry; an entry's department agrees with its
/// invoice's; only an approver changes `approved`, only a voider `voided`.
/// And match /invoices/{id}: read only with invoices.view (the CEO always).
void houseRules() {
  store.refuseRead = (path) =>
      path.startsWith('invoices/') && !acting.ceo && !acting.invoicesView
      ? 'permission-denied'
      : null;
  store.refuse = (path, was, now, stored) {
    if (!path.startsWith('finTxns/')) return null;
    final books = stored('settings/books');
    bool booksOpen(Map<String, dynamic> d) =>
        books == null ||
        d['date'] is! String ||
        (d['date'] as String).compareTo('${books['closedUntilIso'] ?? ''}') >=
            0;
    bool deptAgrees(Map<String, dynamic> d) {
      final id = d['invoiceId'];
      if (id == null || id == '') return true;
      final inv = stored('invoices/$id');
      return inv == null || inv['dept'] == d['dept'];
    }

    final who = acting;
    if (now == null) return who.ceo ? null : 'permission-denied';
    if (was == null) {
      return booksOpen(now) &&
              deptAgrees(now) &&
              (who.approves || (now['approved'] ?? true) == false)
          ? null
          : 'permission-denied';
    }
    return booksOpen(was) &&
            booksOpen(now) &&
            deptAgrees(now) &&
            (who.approves ||
                ((now['approved'] ?? false) == (was['approved'] ?? false) &&
                    (who.voids ||
                        (now['voided'] ?? false) == (was['voided'] ?? false))))
        ? null
        : 'permission-denied';
  };
}

/// Accounts closed November on 1 December.
void closeNovember() => store.docs['settings/books'] = {
  'closedThrough': '2026-11',
  'closedUntilIso': '2026-11-30T19:00:00.000Z',
};

/// Gives the entry [ref] (`COST-1-REV`) of [inv] the day [day].
void datedOn(InvoiceDoc inv, String ref, DateTime day) {
  final path = 'finTxns/${inv.number}-$ref';
  store.docs[path] = {...store.docs[path]!, 'date': day.toIso8601String()};
}

/// The entries as they lay in the database before 22 Dec 2026: a correction
/// said nothing of the bill whose place it took.
void fromBefore() {
  for (final e in store.col('finTxns')) {
    store.docs[e.key] = {...e.value}..remove('replacesRef');
  }
  store.changes.add(null);
}

/// The repository of a desk: its notes to the activity log carry the
/// desk's own name, so a test can read them back ([notes]).
class _Repo extends AdminRepo {
  _Repo(Desk d) : super(d.me);
}

class _Fx extends FxApi {
  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async =>
      FxStamp(currency: currency, missing: true, canOverride: true);
}

Widget _console(
  Desk d, {
  required List<InvoiceDoc> invoices,
  required List<Party> vendors,
  required Books books,
}) => SizedBox(
  key: d.key,
  width: 1440,
  height: 1900,
  child: MediaQuery(
    data: const MediaQueryData(size: Size(1440, 1900)),
    child: ProviderScope(
      overrides: [
        adminRepoProvider.overrideWithValue(_Repo(d)),
        staffSelfProvider.overrideWith((ref) => Stream.value(d.me)),
        finPermsProvider.overrideWith((ref) => d.perms),
        finAccountsProvider.overrideWith(
          (ref) => Stream.value(const [
            FinAccount(
              id: kAccountsPayableId,
              name: 'Payable - Vendors',
              type: AccountType.liability,
            ),
          ]),
        ),
        finTxnsProvider.overrideWith((ref) => d.ledger()),
        partiesProvider.overrideWith((ref) => Stream.value(vendors)),
        invoicesProvider.overrideWith((ref) => Stream.value(invoices)),
        confirmedBookingsProvider.overrideWith(
          (ref) => Stream.value(const <ConfirmedBooking>[]),
        ),
        bookingCostsProvider.overrideWith(
          (ref) async => const <String, BookingCosts>{},
        ),
        postingSummaryProvider.overrideWith(
          (ref) async => const PostingSummary(
            all: PostingCount(),
            services: {},
            labels: {},
          ),
        ),
        docEmailHistoryProvider.overrideWith((ref, arg) async => const []),
        fxApiProvider.overrideWithValue(_Fx()),
        fxCurrenciesProvider.overrideWith((ref) async => const <FxCurrency>[]),
        costBooksProvider.overrideWithValue(() async => books),
      ],
      child: MaterialApp(
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: d.screen,
            builder: (_, w, _) => w,
          ),
        ),
      ),
    ),
  ),
);

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 12)),
    );
    await t.pump(const Duration(milliseconds: 300));
  }
}

/// The desks of the office, side by side. The lists show [invoices], the
/// vendors of the house are [vendors], and [books] is what the server says of
/// closed months ([closeNovember] closes one in the ledger itself).
Future<void> office(
  WidgetTester t,
  List<Desk> desks, {
  List<InvoiceDoc> invoices = const [],
  List<Party> vendors = const [vendorA, vendorB],
  Books books = const Books(),
}) async {
  t.view.physicalSize = Size(1440.0 * desks.length, 1900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  acting = desks.first;
  await t.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        key: UniqueKey(),
        children: [
          for (final d in desks)
            _console(d, invoices: invoices, vendors: vendors, books: books),
        ],
      ),
    ),
  );
  await settle(t);
}

Finder on(Desk d, Finder f) =>
    find.descendant(of: find.byKey(d.key), matching: f);
Finder byKey(Desk d, String key) => on(d, find.byKey(ValueKey(key)));
bool has(Desk d, String key) => byKey(d, key).evaluate().isNotEmpty;

var _shown = 0;

/// Costs and vendors of [inv] on the desk of [d].
Future<void> costsWindow(WidgetTester t, Desk d, InvoiceDoc inv) async {
  d.screen.value = InvoiceCostsDialog(key: ValueKey(++_shown), invoice: inv);
  await settle(t);
}

/// Enter all costs of [inv] on the desk of [d].
Future<void> allCosts(WidgetTester t, Desk d, InvoiceDoc inv) async {
  d.screen.value = CostEntrySteps(key: ValueKey(++_shown), invoice: inv);
  await settle(t);
}

/// Service Costing on the desk of [d]: the list of missing costs.
Future<void> missingCosts(WidgetTester t, Desk d) async {
  d.screen.value = ServiceCostingScreen(key: ValueKey(++_shown));
  await settle(t);
}

/// The Vouchers register on the desk of [d].
Future<void> register(WidgetTester t, Desk d) async {
  d.screen.value = VouchersScreen(key: ValueKey(++_shown));
  await settle(t);
}

/// The window of one entry on the desk of [d].
Future<void> entry(WidgetTester t, Desk d, String ref) async {
  final txn = txns().firstWhere((x) => x.refNo == ref);
  d.screen.value = Builder(
    key: ValueKey(++_shown),
    builder: (context) => TextButton(
      onPressed: () => showVoucherDetail(context, txn),
      child: const Text('open the entry'),
    ),
  );
  await settle(t);
  await t.tap(on(d, find.text('open the entry')));
  await settle(t);
}

Future<void> press(WidgetTester t, Desk d, String key) async {
  acting = d;
  final f = byKey(d, key);
  await t.ensureVisible(f);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f);
  await settle(t);
}

/// The question on top of the screen of [d], or null. The costs window is
/// a box of its own and is not a question.
Finder? _question(Desk d) {
  final window = on(
    d,
    find.descendant(
      of: find.byType(InvoiceCostsDialog),
      matching: find.byType(AlertDialog),
    ),
  ).evaluate().toSet();
  final boxes = [
    for (final e in on(d, find.byType(AlertDialog)).evaluate())
      if (!window.contains(e)) e,
  ];
  return boxes.isEmpty ? null : find.byElementPredicate((e) => e == boxes.last);
}

/// The words of the question on the screen of [d]; '' when there is none.
String question(WidgetTester t, Desk d) {
  final box = _question(d);
  if (box == null) return '';
  return [
    for (final w in t.widgetList<Text>(
      find.descendant(of: box, matching: find.byType(Text)),
    ))
      w.data ?? '',
  ].join(' / ');
}

/// Answers the question on the screen of [d] with [yes]; gives its words.
Future<String> answer(WidgetTester t, Desk d, String yes) async {
  acting = d;
  final words = question(t, d);
  final box = _question(d);
  expect(box, isNotNull, reason: 'no question to answer "$yes"');
  final button = find.descendant(of: box!, matching: find.text(yes));
  expect(button, findsWidgets, reason: 'no "$yes" to press on $words');
  await t.tap(button.last);
  await settle(t);
  return words;
}

/// Answers with whichever button is the filled one; gives the words. ''
/// when nothing was asked (the screen refused before asking).
Future<String> yes(WidgetTester t, Desk d) async {
  acting = d;
  final words = question(t, d);
  final box = _question(d);
  if (box == null) return '';
  final button = find.descendant(
    of: box,
    matching: find.byWidgetPredicate((w) => w is FilledButton),
  );
  await t.tap(button.last);
  await settle(t);
  return words;
}

/// What the desk is told at the foot of the screen.
String told(WidgetTester t, Desk d) => [
  for (final w in t.widgetList<Text>(
    find.descendant(
      of: on(d, find.byType(SnackBar)),
      matching: find.byType(Text),
    ),
  ))
    w.data ?? '',
].join(' / ');

/// The red line of the costs window on the desk of [d].
String error(WidgetTester t, Desk d) {
  final f = byKey(d, 'cost-error');
  return f.evaluate().isEmpty ? '' : t.widget<Text>(f).data ?? '';
}

Future<void> pickVendor(WidgetTester t, Desk d, {String? name}) async {
  await t.tap(
    on(
      d,
      find.byWidgetPredicate(
        (w) => w is SearchPickerField && '${w.key}'.contains('cost-vendor'),
      ),
    ),
  );
  await settle(t);
  await t.tap(on(d, find.text(name ?? vendorA.name)).last);
  await settle(t);
}

Future<void> type(WidgetTester t, Desk d, String key, String text) async {
  await t.enterText(byKey(d, key), text);
  await settle(t);
}

/// Opens "Add cost" on [key], chooses the vendor and types [amount]; a
/// hotel line is entered as the total of the stay.
Future<void> fill(
  WidgetTester t,
  Desk d,
  String key,
  String amount, {
  String? name,
}) async {
  await press(t, d, key);
  await pickVendor(t, d, name: name);
  if (on(d, find.text('Total')).evaluate().isNotEmpty) {
    await t.tap(on(d, find.text('Total')));
    await settle(t);
  }
  await type(t, d, 'cost-amount', amount);
}

/// Edit on the desk of [d]: the cost under [key] becomes [amount].
Future<String> correct(
  WidgetTester t,
  Desk d,
  String key,
  String amount, {
  DateTime? on,
}) async {
  await press(t, d, key);
  if (on != null) {
    // A corrected cost keeps its day unless another is picked.
    t.widget<EntryDateButton>(byKey(d, 'cost-date')).onPicked(on);
  }
  await type(t, d, 'cost-amount', amount);
  await press(t, d, 'cost-post');
  return yes(t, d);
}

/// Remove on the desk of [d] under [key]; gives the words of the question.
Future<String> remove(WidgetTester t, Desk d, String key) async {
  await press(t, d, key);
  return yes(t, d);
}

/// An invoice, saved as the invoice form saves it.
InvoiceDoc invoice(String n, List<InvoiceItem> items, {String dept = 'visas'}) {
  final inv = InvoiceDoc(
    id: 'id-$n',
    number: 'MF-INV-261222-$n',
    customerName: 'Sample Agency',
    phone: '',
    dept: dept,
    partyType: 'b2b',
    createdBy: 'staff@example.test',
    items: items,
  );
  store.docs['invoices/id-$n'] = inv.toMap();
  return inv;
}

InvoiceItem visa(String who) =>
    InvoiceItem(title: 'Umrah visa · $who', qty: 1, unitPkr: 300000);

InvoiceItem hotel(String city) => hotelLine(
  hotel: 'ZZ Test $city Hotel',
  city: city,
  checkIn: DateTime(2027, 1, 10),
  checkOut: DateTime(2027, 1, 20),
  rooms: 2,
  guests: 4,
  ratePerNightPkr: 20000,
);

var _minute = 0;

/// A cost as an entry window has written it, put in the database directly:
/// `<invoice>-COST-<n>`, of [service] on line [line], or on no line (null),
/// which the window says in the bill.
FinTxn put(
  InvoiceDoc inv,
  String n,
  num amount, {
  int? line = 0,
  String service = 'visas',
  bool approved = true,
  bool voided = false,
  DateTime? at,
  String by = 'clerk@example.test',
  String party = 'VE-A',
  String? dept,
}) {
  final bill = buildCostBill(
    invoice: inv,
    n: 1,
    vendorId: party,
    vendorName: party == 'VE-A' ? vendorA.name : vendorB.name,
    service: service,
    amountPkr: amount,
    by: by,
    approved: approved,
    now: at ?? DateTime(2026, 12, 20, 9, ++_minute),
    note: line == null
        ? '$kWholeInvoiceNote — Extra beds'
        : costLineTag(line, inv.items[line].title),
  );
  final ref = '${inv.number}-COST-$n';
  store.docs['finTxns/$ref'] = {
    ...bill.toMap(),
    'refNo': ref,
    'voided': voided,
    'dept': dept ?? inv.dept,
  };
  return FinTxn.fromMap(ref, store.docs['finTxns/$ref']!);
}

/// The ledger as the screens of [d] have it.
List<FinTxn> knownTo(WidgetTester t, Desk d) => ProviderScope.containerOf(
  t.element(on(d, find.byType(Scaffold)).first),
).read(finTxnsProvider).value!;

/// The writer of the desk of [d], as its screens have it.
InvoiceCostWriter writerOf(WidgetTester t, Desk d) {
  acting = d;
  return ProviderScope.containerOf(
    t.element(on(d, find.byType(Scaffold)).first),
  ).read(invoiceCostWriterProvider);
}

/// A writer with an up-to-date list, for [d].
FirestoreInvoiceCostWriter freshWriter(Desk d) {
  acting = d;
  return FirestoreInvoiceCostWriter(
    FirebaseFirestore.instance,
    d.me,
    ledger: txns,
  );
}
