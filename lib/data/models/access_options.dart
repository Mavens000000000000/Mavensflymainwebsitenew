/// Who may open what: the options of the CEO's Permissions module, and the
/// ONE question the console asks about them, [holds].
///
/// There is one list, on both sides. The server's half is
/// functions/access.js; tool/rules/accessparity.test.mjs holds the two
/// together, and both answer the same table of logins
/// (tool/rules/fixtures/access-holds.json). So what the CEO sees ticked,
/// what a person's menu shows and what the server serves are one answer.
///
/// The list has two layers:
///  - [AccessOption] is a right: what a screen, a button, a window or a
///    route asks for;
///  - [AccessSwitch] and [FineRight] are what the CEO presses: their words,
///    and which rights they give. They name rights, never keys.
///
/// Never ask a new option through `staffCan`: it says yes to the Admin
/// (Manager) for every key it does not know, so a new right would be open
/// on the day it is born.
library;

import 'cms_models.dart';
import 'permissions.dart';

/// On a record the module saved: what is not ticked is not given.
const kAccessMark = 'access.v2';

/// The desks that carry bookings out ('operations' is all of them).
const kOperationsDepartments = [
  'operations',
  'umrah',
  'visas',
  'hotels',
  'transport',
  'ticketing',
  'groupTickets',
  'tours',
];

/// Sales and the desks that sell: whoever sees invoices by default.
const kSellingDepartments = [
  'sales',
  'umrah',
  'visas',
  'hotels',
  'ticketing',
  'groupTickets',
  'tours',
];
const _everybody = ['*'];

/// Does the Admin (Manager) role carry an option by itself?
enum ManagerHas {
  always,

  /// Only a Manager who works in Accounts.
  inAccounts,

  /// Only by name.
  never,
}

/// One right. The first half of the fields is the server's, letter for
/// letter: see the top of this file before changing one.
class AccessOption {
  const AccessOption({
    required this.id,
    required this.department,
    required this.words,
    this.keys,
    this.sensitive = false,
    this.usual = const [],
    this.fallback = const [],
    this.fallbackIn = const [],
    this.isNew = false,
    this.desk = false,
    this.manager = ManagerHas.always,
    this.ceo = false,
    this.cost = '',
  });

  final String id;

  /// The heading it stands under.
  final String department;

  /// What the server says when it refuses.
  final String words;

  /// What a tick writes, where that is not simply the [id]: see [ticks].
  final List<String>? keys;

  /// What a tick writes on the staff record.
  List<String> get ticks => keys ?? [id];

  /// Money, costs, profit, or everybody's records.
  final bool sensitive;

  /// The departments that have it without a special tick; '*' is all.
  final List<String> usual;

  /// A record saved before the module: any of these old keys gives it...
  final List<String> fallback;

  /// ...and only in one of these departments. Empty: anywhere.
  final List<String> fallbackIn;

  /// Born with the module: given by name only, once the module has saved.
  final bool isNew;

  /// The Accounts desk has it without a tick.
  final bool desk;
  final ManagerHas manager;

  /// Of the CEO's own group: nobody opens it for himself through somebody
  /// else's password.
  final bool ceo;

  /// One of the five purchase cost switches: view, add, edit, approve or
  /// post; '' for every other option.
  final String cost;

  // ── New with the module ───────────────────────────────────────────

  static const agentStatements = AccessOption(
    id: 'statements.agent',
    department: 'accounts',
    words: 'Agent statements',
    usual: kSellingDepartments,
    fallback: ['invoices.view'],
    isNew: true,
    desk: true,
  );
  static const customerStatements = AccessOption(
    id: 'statements.customer',
    department: 'accounts',
    words: 'Customer statements',
    usual: kSellingDepartments,
    fallback: ['invoices.view'],
    isNew: true,
    desk: true,
  );
  static const vendorStatements = AccessOption(
    id: 'statements.vendor',
    department: 'accounts',
    words: 'Vendor statements',
    sensitive: true,
    isNew: true,
    desk: true,
    manager: ManagerHas.never,
    ceo: true,
  );
  static const everyAccount = AccessOption(
    id: 'statements.every',
    department: 'accounts',
    words: "Statements of every account, not only the person's own",
    sensitive: true,
    isNew: true,
    desk: true,
    ceo: true,
  );
  static const receivePayment = AccessOption(
    id: 'receipts.submit',
    department: 'accounts',
    words: 'Receive a payment (Accounts checks and posts it)',
    usual: kSellingDepartments,
    fallback: ['invoices.create', 'invoices.edit', 'accounts.post'],
    isNew: true,
    desk: true,
  );

  /// Transport and Group Tickets cannot change a booking by default, so
  /// they do not import names either.
  static const importNames = AccessOption(
    id: 'posting.names',
    department: 'accounts',
    words: 'Import names (Posting Center)',
    usual: [
      'sales',
      'operations',
      'umrah',
      'visas',
      'hotels',
      'ticketing',
      'tours',
    ],
    fallback: ['bookings.update', 'accounts.post'],
    isNew: true,
    desk: true,
  );
  static const postSheets = AccessOption(
    id: 'posting.post',
    department: 'accounts',
    words: 'Post service sheets to accounts',
    sensitive: true,
    isNew: true,
    desk: true,
    ceo: true,
  );

  /// Accounts' alone (owner, 23 Dec 2026); the CEO may give it to one
  /// person. What an invoice still owes stands on its own row.
  static const invoiceTotals = AccessOption(
    id: 'invoices.totals',
    department: 'accounts',
    words: 'Totals of my invoices (Outstanding, Collected)',
    isNew: true,
    desk: true,
    manager: ManagerHas.never,
  );
  static const hotelCheckins = AccessOption(
    id: 'boards.hotels',
    department: 'operations',
    words: 'Hotel check-ins',
    usual: kOperationsDepartments,
    fallback: ['bookings.view'],
    fallbackIn: kOperationsDepartments,
    isNew: true,
  );
  static const transportDispatch = AccessOption(
    id: 'boards.transport',
    department: 'operations',
    words: 'Transport dispatch',
    usual: kOperationsDepartments,
    fallback: ['bookings.view'],
    fallbackIn: kOperationsDepartments,
    isNew: true,
  );
  static const visaTravel = AccessOption(
    id: 'visas.travel',
    department: 'operations',
    words: 'Visa Travel Tracking',
    usual: ['operations', 'visas', 'accounts'],
    fallback: ['bookings.view', 'bookings.update', 'accounts.post'],
    fallbackIn: ['visas', 'accounts'],
    isNew: true,
  );
  static const reports = AccessOption(
    id: 'reports.view',
    department: 'all',
    words: 'Reports',
    usual: _everybody,
    fallback: _everybody,
    isNew: true,
  );
  static const documents = AccessOption(
    id: 'documents.view',
    department: 'all',
    words: 'Documents',
    usual: _everybody,
    fallback: _everybody,
    isNew: true,
  );

  // ── The keys the server already asked for ─────────────────────────

  static const serviceCatalogue = AccessOption(
    id: 'rates.view',
    department: 'sales',
    words: 'Service Catalogue',
    usual: [
      ...kSellingDepartments,
      'transport',
      'operations',
      'digitalMarketing',
      'accounts',
    ],
  );
  static const addRates = AccessOption(
    id: 'rates.add',
    department: 'sales',
    words: 'Add rates',
    usual: ['digitalMarketing'],
  );
  static const changeRates = AccessOption(
    id: 'rates.edit',
    department: 'sales',
    words: 'Change rates',
    usual: ['digitalMarketing'],
  );
  static const uploadRates = AccessOption(
    id: 'rates.upload',
    department: 'sales',
    words: 'Upload rate files and pictures',
    usual: ['digitalMarketing'],
  );
  static const submitRates = AccessOption(
    id: 'rates.submit',
    department: 'sales',
    words: 'Send rates for approval',
  );
  static const approveRates = AccessOption(
    id: 'rates.approve',
    department: 'sales',
    words: 'Approve rates',
  );
  static const publishRates = AccessOption(
    id: 'rates.publish',
    department: 'sales',
    words: 'Publish rates',
    usual: ['digitalMarketing'],
  );
  static const archiveRates = AccessOption(
    id: 'rates.archive',
    department: 'sales',
    words: 'Archive rates',
    usual: ['digitalMarketing'],
  );
  static const rateManagement = AccessOption(
    id: 'rates.manage',
    department: 'digitalMarketing',
    words: 'Service Rate Management',
    sensitive: true,
  );
  static const leads = AccessOption(
    id: 'crm.view',
    department: 'sales',
    words: 'Website Leads',
    usual: [...kSellingDepartments, 'transport', 'accounts'],
  );
  static const workLeads = AccessOption(
    id: 'crm.edit',
    department: 'sales',
    words: 'Take and work leads',
    usual: [...kSellingDepartments, 'transport'],
  );
  static const everyLead = AccessOption(
    id: 'leads.manage',
    department: 'sales',
    words: 'Every lead, whoever holds it',
    sensitive: true,
  );
  static const quotations = AccessOption(
    id: 'quotations.view',
    department: 'sales',
    words: 'Quotations',
    usual: [...kSellingDepartments, 'operations', 'accounts'],
  );
  static const makeQuotations = AccessOption(
    id: 'quotations.manage',
    department: 'sales',
    words: 'Make and send quotations',
    usual: kSellingDepartments,
  );
  static const bookings = AccessOption(
    id: 'bookings.view',
    department: 'operations',
    words: 'Booking CRM',
    usual: [...kSellingDepartments, 'transport', 'operations'],
  );
  static const changeBookings = AccessOption(
    id: 'bookings.update',
    department: 'operations',
    words: 'Make and change bookings',
    usual: [
      'sales',
      'operations',
      'umrah',
      'visas',
      'hotels',
      'ticketing',
      'tours',
    ],
  );
  static const addVendorName = AccessOption(
    id: 'bookings.vendor',
    department: 'operations',
    words: "Add a new vendor's name",
    keys: ['procurement.vendors'],
    usual: ['operations', 'hotels'],
  );
  static const issueVouchers = AccessOption(
    id: 'vouchers.issue',
    department: 'operations',
    words: 'Issue service vouchers',
  );
  static const invoices = AccessOption(
    id: 'invoices.view',
    department: 'sales',
    words: 'Invoices & Receipts',
    usual: [...kSellingDepartments, 'accounts'],
  );
  static const postInvoice = AccessOption(
    id: 'invoices.create',
    department: 'sales',
    words: 'Post an invoice',
    usual: [...kSellingDepartments, 'accounts'],
  );
  static const changeInvoices = AccessOption(
    id: 'invoices.edit',
    department: 'sales',
    words: 'Change invoices',
    usual: ['sales', 'accounts'],
  );
  static const sendInvoices = AccessOption(
    id: 'invoices.print',
    department: 'sales',
    words: 'Print and send invoices',
    usual: [...kSellingDepartments, 'accounts'],
  );
  static const syncSheets = AccessOption(
    id: 'sheets.sync',
    department: 'digitalMarketing',
    words: 'Sync Google Sheets',
  );
  static const connectSheets = AccessOption(
    id: 'sheets.manage',
    department: 'digitalMarketing',
    words: 'Connect Google Sheets',
  );
  static const users = AccessOption(
    id: 'users.view',
    department: 'admin',
    words: 'See the users',
    usual: ['hr'],
  );
  static const openLogins = AccessOption(
    id: 'users.create',
    department: 'admin',
    words: 'Open a login for a new user',
    usual: ['hr'],
  );
  static const setPasswords = AccessOption(
    id: 'users.resetPassword',
    department: 'admin',
    words: "Set a login's password",
    usual: ['hr'],
  );
  static const accountsDesk = AccessOption(
    id: 'accounts.desk',
    department: 'accounts',
    words: 'Accounts desk',
    sensitive: true,
    usual: ['accounts'],
    manager: ManagerHas.never,
    ceo: true,
  );
  static const financeLists = AccessOption(
    id: 'accounts.view',
    department: 'accounts',
    words: 'Read the finance lists',
    sensitive: true,
    usual: ['accounts'],
  );
  static const postEntries = AccessOption(
    id: 'accounts.post',
    department: 'accounts',
    words: 'Post vouchers and receipts',
    sensitive: true,
    usual: ['accounts'],
    ceo: true,
  );
  static const moneyReports = AccessOption(
    id: 'accounts.reports',
    department: 'accounts',
    words: 'Financial reports',
    sensitive: true,
    usual: ['accounts'],
    manager: ManagerHas.inAccounts,
  );
  static const allCosts = AccessOption(
    id: 'accounts.costing',
    department: 'accounts',
    words: 'Purchase costs, all of them',
    sensitive: true,
    usual: ['accounts'],
    manager: ManagerHas.inAccounts,
    ceo: true,
  );
  static const profit = AccessOption(
    id: 'accounts.profit',
    department: 'accounts',
    words: 'Profit',
    sensitive: true,
    manager: ManagerHas.never,
    ceo: true,
  );
  static const enterCosts = AccessOption(
    id: 'costs.add',
    department: 'accounts',
    words: 'Purchase costs: enter',
    keys: ['costAccess.add'],
    sensitive: true,
    usual: ['accounts'],
    manager: ManagerHas.never,
    ceo: true,
    cost: 'add',
  );
  static const seeCosts = AccessOption(
    id: 'costs.view',
    department: 'accounts',
    words: 'Purchase costs: see',
    keys: ['costAccess.view'],
    sensitive: true,
    usual: ['accounts'],
    manager: ManagerHas.never,
    ceo: true,
    cost: 'view',
  );
  static const changeCosts = AccessOption(
    id: 'costs.edit',
    department: 'accounts',
    words: 'Purchase costs: change',
    keys: ['costAccess.edit'],
    sensitive: true,
    usual: ['accounts'],
    manager: ManagerHas.never,
    ceo: true,
    cost: 'edit',
  );
  static const approveCosts = AccessOption(
    id: 'costs.approve',
    department: 'accounts',
    words: 'Purchase costs: approve',
    keys: ['costAccess.approve'],
    sensitive: true,
    usual: ['accounts'],
    manager: ManagerHas.never,
    ceo: true,
    cost: 'approve',
  );
  static const postCosts = AccessOption(
    id: 'costs.post',
    department: 'accounts',
    words: "Purchase costs: post to the vendor's account",
    keys: ['costAccess.post'],
    sensitive: true,
    usual: ['accounts'],
    manager: ManagerHas.never,
    ceo: true,
    cost: 'post',
  );

  // ── The console's own: no route of the server asks for these ──────

  static const crmInsights = AccessOption(
    id: 'crm.insights',
    department: 'sales',
    words: 'CRM Insights',
    usual: ['sales'],
  );
  static const createLeads = AccessOption(
    id: 'crm.create',
    department: 'sales',
    words: 'Write a new lead',
    usual: kSellingDepartments,
  );
  static const exportLeads = AccessOption(
    id: 'crm.export',
    department: 'sales',
    words: 'Take leads out',
    usual: ['sales'],
  );
  static const importLeads = AccessOption(
    id: 'crm.import',
    department: 'sales',
    words: 'Bring leads in',
  );
  static const cancelBookings = AccessOption(
    id: 'bookings.cancel',
    department: 'operations',
    words: 'Cancel bookings',
    usual: [
      'sales',
      'operations',
      'umrah',
      'visas',
      'hotels',
      'ticketing',
      'tours',
    ],
  );
  static const groupTickets = AccessOption(
    id: 'groupTickets.view',
    department: 'sales',
    words: 'Group Tickets',
    usual: [
      'sales',
      'operations',
      'ticketing',
      'groupTickets',
      'digitalMarketing',
    ],
  );
  static const changeSeats = AccessOption(
    id: 'groupTickets.edit',
    department: 'digitalMarketing',
    words: 'Add and change group seats',
    keys: ['groupTickets.edit', 'groupTickets.create'],
    usual: ['ticketing', 'groupTickets', 'digitalMarketing'],
  );
  static const deleteSeats = AccessOption(
    id: 'groupTickets.delete',
    department: 'operations',
    words: 'Delete group seats',
    usual: ['groupTickets'],
  );
  static const exportSeats = AccessOption(
    id: 'groupTickets.export',
    department: 'operations',
    words: 'Take group seats out',
    usual: ['ticketing', 'groupTickets'],
  );
  static const googleSheets = AccessOption(
    id: 'sheets.view',
    department: 'digitalMarketing',
    words: 'Google Sheets',
  );

  /// Every option, once.
  static const values = <AccessOption>[
    agentStatements,
    customerStatements,
    vendorStatements,
    everyAccount,
    receivePayment,
    importNames,
    postSheets,
    invoiceTotals,
    hotelCheckins,
    transportDispatch,
    visaTravel,
    reports,
    documents,
    serviceCatalogue,
    addRates,
    changeRates,
    uploadRates,
    submitRates,
    approveRates,
    publishRates,
    archiveRates,
    rateManagement,
    leads,
    workLeads,
    everyLead,
    quotations,
    makeQuotations,
    bookings,
    changeBookings,
    addVendorName,
    issueVouchers,
    invoices,
    postInvoice,
    changeInvoices,
    sendInvoices,
    syncSheets,
    connectSheets,
    users,
    openLogins,
    setPasswords,
    accountsDesk,
    financeLists,
    postEntries,
    moneyReports,
    allCosts,
    profit,
    enterCosts,
    seeCosts,
    changeCosts,
    approveCosts,
    postCosts,
    crmInsights,
    createLeads,
    exportLeads,
    importLeads,
    cancelBookings,
    groupTickets,
    changeSeats,
    deleteSeats,
    exportSeats,
    googleSheets,
  ];

  /// The option in a sentence: its words up to the explanation, in quotes.
  String get quoted =>
      '"${words.split(RegExp(r' \(|, (?:not|all) |: ')).first}"';

  @override
  String toString() => id;
}

/// What a person reads when an option is missing, in the server's words.
String refusalOf(Iterable<AccessOption> options) =>
    'Your login does not have ${options.map((o) => o.quoted).join(' or ')}. '
    'The CEO can give it in User Management.';

/// Has the module saved this record?
bool isMarked(StaffMember? me) => me?.perms[kAccessMark] == true;

/// The CEO, as the console knows him: a listed owner login.
bool isCeo(StaffMember? me) => me?.department == Department.superAdmin;

/// Every department this login works in, by id, the main one first. A
/// further one is `dept.<id>` on a record the module saved. Accounts comes
/// in through the Accounts desk and never through `dept.accounts`; a
/// department the console does not know is nobody's.
List<String> departmentsOf(StaffMember? me) {
  if (me == null) return const [];
  return [
    if (me.departmentId.isNotEmpty) me.departmentId,
    if (isMarked(me))
      for (final d in Department.values)
        if (d != Department.superAdmin &&
            d != Department.accounts &&
            d.id != me.departmentId &&
            me.perms['dept.${d.id}'] == true)
          d.id,
    if (me.perms['accounts.desk'] == true && me.departmentId != 'accounts')
      'accounts',
  ];
}

bool worksIn(StaffMember? me, String department) =>
    departmentsOf(me).contains(department);

bool worksInAny(StaffMember? me, List<String> departments) =>
    departmentsOf(me).any(departments.contains);

/// The one question: does this login have [option]?
///
/// Not loaded or switched off: no. The CEO: yes. Ticked by name: yes. The
/// Accounts desk has its own options without a tick. A record the module
/// saved gives nothing else; one saved before it is read as it was: a new
/// option reads the old key it grew out of, the Admin (Manager) role
/// carries what it carried, an empty list means the usual of the
/// department. Its twin is `holds` in functions/access.js.
bool holds(StaffMember? me, AccessOption option) {
  if (me == null || !me.enabled) return false;
  if (isCeo(me)) return true;
  if (option.cost.isNotEmpty) return canCost(me, option.cost);
  final accounts = me.worksAccounts;
  if (option.id == 'accounts.desk') return accounts;
  if (option.ticks.any((k) => me.perms[k] == true)) return true;
  if (option.desk && accounts) return true;
  if (option.isNew && (isMarked(me) || me.perms[option.id] == false)) {
    return false;
  }
  if (me.role == StaffRole.systemAdmin.id) {
    return option.manager == ManagerHas.always ||
        (option.manager == ManagerHas.inAccounts && accounts);
  }
  if (me.perms.isEmpty) {
    return option.usual.contains('*') || option.usual.contains(me.departmentId);
  }
  if (option.fallbackIn.isNotEmpty && !worksInAny(me, option.fallbackIn)) {
    return false;
  }
  return option.fallback.contains('*') ||
      option.fallback.any((k) => me.perms[k] == true);
}

/// What the login [other] opens of the CEO's own group that [me] does not:
/// the names, each once. Asked before one sets a password for the other, so
/// a suspended login counts as open. The Accounts desk stands for all it
/// carries, and whoever has the five cost switches has the costs.
List<String> opensBeyond(StaffMember? me, StaffMember other) {
  final o = switchedOn(other);
  if (o.worksAccounts && !isCeo(me) && !(me?.worksAccounts ?? false)) {
    return [AccessOption.accountsDesk.quoted];
  }
  final costs = AccessOption.values
      .where((x) => x.cost.isNotEmpty)
      .every((x) => holds(me, x));
  return {
    for (final x in AccessOption.values)
      if (x.ceo &&
          holds(o, x) &&
          !holds(me, x) &&
          !(costs && x == AccessOption.allCosts))
        x.quoted,
  }.toList();
}

/// The same record as a login that is not suspended.
StaffMember switchedOn(StaffMember m) => m.enabled
    ? m
    : StaffMember.fromMap(m.email, {...m.toMap(), 'enabled': true});

// ─────────────────────── what the CEO presses ───────────────────────────

/// One switch on a person's page: its words, its icon (the name of a
/// Material icon) and the rights it gives. The first right is the one that
/// says "given".
enum AccessSwitch {
  catalogue(
    'Service Catalogue',
    'Published rates, brochures',
    'storefront_outlined',
    [AccessOption.serviceCatalogue],
  ),
  leads(
    'Website Leads',
    'Take enquiries and work them',
    'people_alt_outlined',
    [AccessOption.leads],
  ),
  quotes('Quotations', 'Make, price and send them', 'request_quote_outlined', [
    AccessOption.quotations,
  ]),
  insights('CRM Insights', 'Where enquiries come from', 'insights_outlined', [
    AccessOption.crmInsights,
  ]),
  bookings(
    'Booking CRM',
    'Bookings and their travellers',
    'event_available_outlined',
    [AccessOption.bookings],
  ),
  invoices(
    'Invoices & Receipts',
    'Own invoices: change, print, send',
    'receipt_long_outlined',
    [AccessOption.invoices],
  ),
  tickets(
    'Group Tickets',
    'The group seats we sell',
    'airplane_ticket_outlined',
    [AccessOption.groupTickets],
  ),
  reports('Reports', 'Reports over own work', 'assessment_outlined', [
    AccessOption.reports,
  ]),
  documents('Documents', 'Files in the company Drive', 'folder_copy_outlined', [
    AccessOption.documents,
  ]),
  everylead('Every lead', 'Leads of all colleagues', 'groups_outlined', [
    AccessOption.everyLead,
  ], opens: 'sees the leads of every colleague'),
  sheets(
    'Google Sheets',
    'The lead sheets: see and sync',
    'table_chart_outlined',
    [AccessOption.googleSheets],
  ),
  visa(
    'Visa Travel Tracking',
    'Who travels, who is back',
    'flight_takeoff_outlined',
    [AccessOption.visaTravel],
  ),
  hotel('Hotel check-ins', 'Who arrives at which hotel', 'bed_outlined', [
    AccessOption.hotelCheckins,
  ]),
  transport(
    'Transport dispatch',
    'The transfers of the day',
    'directions_bus_outlined',
    [AccessOption.transportDispatch],
  ),

  /// Nothing but its finer rights; it opens the catalogue with them.
  rates(
    'Rates in the catalogue',
    'Adds, changes and publishes them',
    'sell_outlined',
    [AccessOption.serviceCatalogue],
  ),
  seats(
    'Group ticket seats',
    'Adds and changes them',
    'airplane_ticket_outlined',
    [AccessOption.changeSeats, AccessOption.groupTickets],
  ),
  master(
    'Service Rate Management',
    'What vendors charge us',
    'price_change_outlined',
    [AccessOption.rateManagement],
    opens: 'sees what vendors charge us',
  ),
  invoice('Post an invoice', 'On the account at once', 'post_add_outlined', [
    AccessOption.postInvoice,
    AccessOption.invoices,
  ]),
  pay(
    'Receive a payment',
    'Accounts checks and posts it',
    'price_check_outlined',
    [AccessOption.receivePayment, AccessOption.invoices],
  ),
  names('Import names', 'Names only, nothing posted', 'group_add_outlined', [
    AccessOption.importNames,
  ]),
  agents('Agent statements', 'Own accounts only', 'handshake_outlined', [
    AccessOption.agentStatements,
  ]),
  customers(
    'Customer statements',
    'Own accounts only',
    'contact_page_outlined',
    [AccessOption.customerStatements],
  ),
  vendors('Vendor statements', 'What we owe vendors', 'request_page_outlined', [
    AccessOption.vendorStatements,
  ], opens: 'sees what we owe vendors'),
  every(
    'Statements of every account',
    'Not only the own accounts',
    'library_books_outlined',
    [AccessOption.everyAccount],
    opens: 'opens the statement of every agent and customer',
  ),
  post(
    'Post service sheets to accounts',
    'Writes into the books',
    'point_of_sale_outlined',
    [AccessOption.postSheets],
    opens: 'writes sales and costs into the books',
  ),

  /// Nothing but its finer rights: the five cost switches, which have their
  /// own route to the server.
  costs(
    'Purchase costs',
    'What vendors charge us',
    'price_change_outlined',
    [],
    opens: 'sees what vendors charge us',
  ),
  mreports('Money reports', 'Who sold how much', 'analytics_outlined', [
    AccessOption.moneyReports,
  ], opens: 'sees who sold how much'),
  profit('Profit', 'What we earn', 'trending_up', [
    AccessOption.profit,
  ], opens: 'sees what we earn'),
  desk('The Accounts desk', 'Opens all of this', 'account_balance_outlined', [
    AccessOption.accountsDesk,
    AccessOption.financeLists,
    AccessOption.postEntries,
    AccessOption.leads,
  ], opens: 'opens the whole ledger, bank and vouchers'),

  /// Stands on the finance record beside the staff record, not on it.
  approving(
    'Approve and void entries',
    'Says yes to an entry, or strikes it out',
    'approval_outlined',
    [],
    opens: 'approves entries and strikes them out',
  );

  const AccessSwitch(
    this.label,
    this.line,
    this.icon,
    this.gives, {
    this.opens = '',
  });

  final String label;
  final String line;
  final String icon;
  final List<AccessOption> gives;

  /// For what opens money: "Sana [opens]."; '' for everything else.
  final String opens;

  bool get money => opens.isNotEmpty;

  /// The name in the keys of the widgets: `access-opt-<id>`.
  String get id => this == approving ? 'void' : name;
}

/// A finer right inside a screen: "Inside these screens".
enum FineRight {
  workLeads('leads.work', AccessSwitch.leads, 'Take a lead and work it', [
    AccessOption.workLeads,
    AccessOption.createLeads,
  ]),
  exportLeads(
    'leads.export',
    AccessSwitch.leads,
    'Take leads out to Excel or PDF',
    [AccessOption.exportLeads],
  ),
  importLeads('leads.import', AccessSwitch.leads, 'Bring leads in from Excel', [
    AccessOption.importLeads,
  ]),
  makeQuotes('quotes.make', AccessSwitch.quotes, 'Make, price and send', [
    AccessOption.makeQuotations,
  ]),
  changeBookings(
    'bookings.change',
    AccessSwitch.bookings,
    'Make and change a booking',
    [AccessOption.changeBookings],
  ),
  cancelBookings('bookings.cancel', AccessSwitch.bookings, 'Cancel a booking', [
    AccessOption.cancelBookings,
  ]),
  addVendorName(
    'bookings.vendor',
    AccessSwitch.bookings,
    'Add a new vendor\u2019s name',
    [AccessOption.addVendorName],
  ),
  issueVoucher(
    'bookings.voucher',
    AccessSwitch.bookings,
    'Issue a service voucher',
    [AccessOption.issueVouchers],
  ),
  changeInvoices(
    'invoices.change',
    AccessSwitch.invoices,
    'Change an invoice',
    [AccessOption.changeInvoices],
  ),
  sendInvoices(
    'invoices.send',
    AccessSwitch.invoices,
    'Print, e-mail, WhatsApp',
    [AccessOption.sendInvoices],
  ),
  totals(
    'invoices.totals',
    AccessSwitch.invoices,
    'Totals: outstanding, collected',
    [AccessOption.invoiceTotals],
  ),
  changeSeats('tickets.change', AccessSwitch.tickets, 'Add and change seats', [
    AccessOption.changeSeats,
  ]),
  deleteSeats('tickets.delete', AccessSwitch.tickets, 'Delete seats', [
    AccessOption.deleteSeats,
  ]),
  exportSeats(
    'tickets.export',
    AccessSwitch.tickets,
    'Take seats out to Excel',
    [AccessOption.exportSeats],
  ),
  addRate('rates.add', AccessSwitch.rates, 'Add a rate', [
    AccessOption.addRates,
  ]),
  changeRate('rates.edit', AccessSwitch.rates, 'Change a rate', [
    AccessOption.changeRates,
  ]),
  uploadRate('rates.upload', AccessSwitch.rates, 'Upload files and pictures', [
    AccessOption.uploadRates,
  ]),
  publishRate('rates.publish', AccessSwitch.rates, 'Publish a rate', [
    AccessOption.publishRates,
  ]),
  archiveRate('rates.archive', AccessSwitch.rates, 'Archive a rate', [
    AccessOption.archiveRates,
  ]),
  submitRate('rates.submit', AccessSwitch.rates, 'Send a rate for approval', [
    AccessOption.submitRates,
  ]),
  approveRate('rates.approve', AccessSwitch.rates, 'Approve a rate', [
    AccessOption.approveRates,
  ]),
  syncSheets('sheets.sync', AccessSwitch.sheets, 'Run a sync', [
    AccessOption.syncSheets,
  ]),
  connectSheet('sheets.connect', AccessSwitch.sheets, 'Connect a sheet', [
    AccessOption.connectSheets,
  ]),
  seeCosts('costs.see', AccessSwitch.costs, 'See the costs', [
    AccessOption.seeCosts,
  ]),
  enterCosts('costs.enter', AccessSwitch.costs, 'Enter a cost', [
    AccessOption.enterCosts,
  ]),
  changeCosts('costs.change', AccessSwitch.costs, 'Change or remove a cost', [
    AccessOption.changeCosts,
  ]),
  approveCosts('costs.approve', AccessSwitch.costs, 'Approve a cost', [
    AccessOption.approveCosts,
  ]),
  postCosts('costs.post', AccessSwitch.costs, 'Post a cost to the vendor', [
    AccessOption.postCosts,
  ]);

  const FineRight(this.id, this.of, this.label, this.gives);

  /// The name in the keys of the widgets: `access-fine-<id>`.
  final String id;

  /// The switch it stands under.
  final AccessSwitch of;
  final String label;
  final List<AccessOption> gives;

  /// Works for whoever has the Accounts desk only.
  bool get needsDesk => this == approveCosts || this == postCosts;
}
