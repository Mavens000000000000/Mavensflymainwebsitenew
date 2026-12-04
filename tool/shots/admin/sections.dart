// The 37 console sections the camera photographs, in the live rail
// order a super admin sees, and how each state is forced.
//
// Order: `_sections` in lib/features/admin/admin_dashboard.dart, with
// Quotations inserted second (the `allSections` list in `_console`).
// `kAdminNavItems` is NOT the live order and is not used. At run time
// the camera reads `AdminSidebar.items` from the pumped console and
// fails the shot if this table disagrees (checkAgainstLiveRail), so a
// later batch that adds, removes, renames or reorders a section has to
// update this file in the same commit.
//
// What drives each state is offline-camera.md section 2 ("What drives
// loading/error"). Loading and error are forced with
// `overrideWithValue(AsyncValue.loading())` /
// `overrideWithValue(AsyncValue.error(...))`; value overrides carry no
// retry, and the frame also passes `ProviderScope(retry: (_, _) => null)`,
// because Riverpod 3.3.2 retries a failed stream and would otherwise
// photograph the skeleton instead of the error (offline-camera.md 4.2).
//
// Batch 0.1, plan section 5 step S2. tool/shots only.
import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:mavensfly/data/cms_providers.dart'
    show
        categoriesProvider,
        pricingSettingsProvider,
        rateOptionsProvider,
        reviewsProvider,
        servicesProvider,
        visaProductsProvider;
import 'package:mavensfly/data/finance_providers.dart'
    show
        bookingFilesProvider,
        docSettingsProvider,
        finAccountsProvider,
        finTxnsProvider,
        financeUsersProvider,
        kDefaultAccounts,
        serviceCostsProvider;
import 'package:mavensfly/data/group_tickets_providers.dart'
    show groupTicketsProvider;
import 'package:mavensfly/data/models/finance_models.dart' show FinAccount;
import 'package:mavensfly/data/notifications.dart'
    show notificationSettingsProvider, waTemplatesProvider;
import 'package:mavensfly/data/sheets/sheets_sync.dart'
    show sheetConnectionsProvider;
import 'package:mavensfly/features/admin/admin_hotel_desk.dart'
    show hotelRequestsProvider;
import 'package:mavensfly/features/admin/admin_logs.dart' show emailLogProvider;
import 'package:mavensfly/features/admin/admin_marketing.dart'
    show marketingPagesProvider;
import 'package:mavensfly/features/admin/admin_providers.dart'
    show
        adminPackagesProvider,
        invoicesProvider,
        leadsProvider,
        staffListProvider;
import 'package:mavensfly/features/admin/admin_wa_vendor_templates.dart'
    show vendorWaTemplatesProvider;
import 'package:mavensfly/features/admin/booking_providers.dart'
    show confirmedBookingsProvider;
import 'package:mavensfly/features/admin/widgets/admin_nav_config.dart'
    show AdminNavItem;

/// How a section is photographed.
enum ShotRoute {
  /// Inside the real shell (`AdminDashboard`), offline.
  a('A'),

  /// A composed frame of the real public widgets (Quotations only;
  /// offline-camera.md 3.8). Marked in the index.
  aComposed('A-composed'),

  /// Not drawable offline; photographed by the browser camera against
  /// the local emulators (tool/shots/admin_console_browser.mjs).
  c('C');

  const ShotRoute(this.label);

  /// As written in the manifest and the index.
  final String label;
}

/// The content states (GR:144, console-decisions.json D3-Q2).
enum ShotState {
  empty('empty', counted: true),
  loading('loading', counted: true),
  errorConnection('error-connection', counted: true),
  errorNoAccess('error-no-access'),
  populated('populated');

  const ShotState(this.slug, {this.counted = false});

  /// As written in file names (plan section 6.1).
  final String slug;

  /// One of the three states the 222 rule counts.
  final bool counted;

  static ShotState? bySlug(String s) {
    for (final v in values) {
      if (v.slug == s) return v;
    }
    return null;
  }
}

/// One provider that drives a section's loading and error states.
class StateDriver {
  const StateDriver(this.name, this._loading, this._error);

  /// The provider's name, as recorded in the manifest's `overrides`.
  final String name;
  final Override Function() _loading;
  final Override Function(Object error) _error;

  Override loading() => _loading();
  Override error(Object error) => _error(error);
}

/// A driver for a `StreamProvider<T>`.
StateDriver streamDriver<T>(String name, StreamProvider<T> provider) =>
    StateDriver(
      name,
      () => provider.overrideWithValue(AsyncValue<T>.loading()),
      (e) =>
          provider.overrideWithValue(AsyncValue<T>.error(e, StackTrace.empty)),
    );

/// A driver for a `Provider<AsyncValue<T>>` (leadsProvider).
StateDriver asyncValueDriver<T>(
  String name,
  Provider<AsyncValue<T>> provider,
) => StateDriver(
  name,
  () => provider.overrideWithValue(AsyncValue<T>.loading()),
  (e) => provider.overrideWithValue(AsyncValue<T>.error(e, StackTrace.empty)),
);

/// Firestore's own `unavailable` failure: what a dropped connection
/// reports. Built without a Firebase app; its toString is
/// `[cloud_firestore/unavailable] <message>`, the exact words staff see.
/// (The message is Firestore's, typo included.)
FirebaseException connectionLost() => FirebaseException(
  plugin: 'cloud_firestore',
  code: 'unavailable',
  message:
      'The service is currently unavailable. This is a most '
      'likely a transient condition and may be corrected by retrying '
      'with a backoff.',
);

/// Firestore's `permission-denied` failure (the optional no-access state).
FirebaseException accessDenied() => FirebaseException(
  plugin: 'cloud_firestore',
  code: 'permission-denied',
  message: 'Missing or insufficient permissions.',
);

/// The app's own default chart of accounts, as the seed would write it
/// and the stream would read it back (finance_providers.dart
/// `kDefaultAccounts`, sorted as `finAccountsProvider` sorts).
///
/// Finance Dashboard's build schedules `seedDefaultAccounts` (an
/// ungated Firestore WRITE) whenever the account list is empty, so that
/// screen is never shown an empty list: its empty state is "fresh
/// books". Never override `finAccountsProvider` with an empty list.
List<FinAccount> defaultChartOfAccounts() {
  final out = [
    for (final e in kDefaultAccounts.entries)
      FinAccount.fromMap(e.key, e.value.toMap()),
  ];
  out.sort(
    (a, b) => a.type.index != b.type.index
        ? a.type.index.compareTo(b.type.index)
        : a.order.compareTo(b.order),
  );
  return out;
}

/// `finAccountsProvider` = the default chart (see above).
Override defaultAccountsOverride() => finAccountsProvider.overrideWithValue(
  AsyncValue.data(defaultChartOfAccounts()),
);

/// A picture of a Route A section that the debug renderer of
/// `flutter test` cannot draw, because the app's own layout assertion
/// stops the layout (found in the S5 populated run, 4 Dec 2026).
///
/// `flutter test` always runs with assertions on, so a layout that a
/// release build would lay out (badly) throws here, and nothing after it
/// is laid out: the picture comes out blank. The camera still takes the
/// shot; when the error whose summary contains [signature] is collected,
/// it writes no PNG and records the picture under `not_drawn_offline`
/// in the manifest, with [reason]. If the error stops happening (a later
/// batch fixes the layout), the picture is taken as usual and its notes
/// say the gap no longer reproduces. Only the browser camera (Route C, a
/// release build with assertions off) could draw it as staff see it;
/// that is not part of batch 0.1's seven Route C surfaces.
class OfflineGap {
  const OfflineGap({required this.signature, required this.reason});

  /// Text that the collected error's first line contains.
  final String signature;

  /// Why the picture is not drawn, for the manifest and the index.
  final String reason;
}

/// The ListTile assertion behind both gaps.
const _trailingTooWide = 'Trailing widget consumes the entire tile width';

/// One row of the table.
class ShotSection {
  const ShotSection({
    required this.nn,
    required this.label,
    required this.slug,
    required this.route,
    this.drivers = const [],
    this.flattens = false,
    this.builtInList = false,
    this.needsFinAccounts = false,
    this.noData = false,
    this.notes = '',
    this.offlineGaps = const {},
  });

  /// Position in the live rail for a super admin, from 1.
  final int nn;

  /// The exact rail label.
  final String label;

  /// File-name slug (plan section 6.1).
  final String slug;
  final ShotRoute route;

  /// Providers whose loading/error override produces this section's
  /// loading/error state. Empty for Quotations (its adapter drives it)
  /// and for the static screens.
  final List<StateDriver> drivers;

  /// Reads `.value ?? const []` (or a settings map's `.value`), so its
  /// loading and error pictures look exactly like empty. The pictures
  /// show that; it is evidence for the redesign, not a camera fault.
  final bool flattens;

  /// Visas: offline it shows the app's built-in country list, not an
  /// empty list (cms_providers.dart `visaProductsProvider`).
  final bool builtInList;

  /// Finance Dashboard: `finAccountsProvider` is overridden with the
  /// default chart in every state (see [defaultChartOfAccounts]).
  final bool needsFinAccounts;

  /// No provider feeds the first screen (static tiles): every state
  /// looks the same.
  final bool noData;
  final String notes;

  /// Pictures the offline camera cannot draw, keyed `<width>:<state>`
  /// (for example `390:populated`); see [OfflineGap].
  final Map<String, OfflineGap> offlineGaps;

  /// The gap for one width and state, if any.
  OfflineGap? offlineGapFor(int width, ShotState state) =>
      offlineGaps['$width:${state.slug}'];

  /// `01-dashboard`.
  String get id => '${nn.toString().padLeft(2, '0')}-$slug';

  /// The manifest's `notes` for this section.
  List<String> get noteTags => [
    if (route == ShotRoute.aComposed) 'composed',
    if (flattens) 'flattens',
    if (builtInList) 'built-in list',
    if (needsFinAccounts) 'default chart of accounts',
    if (noData) 'no data on first screen',
  ];
}

final _leads = asyncValueDriver('leadsProvider', leadsProvider);
final _finTxns = streamDriver('finTxnsProvider', finTxnsProvider);
final _finAccounts = streamDriver('finAccountsProvider', finAccountsProvider);
final _notifySettings = streamDriver(
  'notificationSettingsProvider',
  notificationSettingsProvider,
);

/// The 37 sections, in live rail order (plan section 6.1 for the slugs).
final List<ShotSection> kShotSections = [
  ShotSection(
    nn: 1,
    label: 'Dashboard',
    slug: 'dashboard',
    route: ShotRoute.a,
    drivers: [_leads],
    notes: 'The greeting changes with the hour of the run.',
  ),
  const ShotSection(
    nn: 2,
    label: 'Quotations',
    slug: 'quotations',
    route: ShotRoute.aComposed,
    notes:
        'In the shell it always has the live adapter, so offline it '
        'shows only its error state: error-connection is taken in the '
        'shell (route A); empty, loading and populated in the composed '
        'frame with ShotQuotationAdapter.',
  ),
  ShotSection(
    nn: 3,
    label: 'Leads & CRM',
    slug: 'leads-and-crm',
    route: ShotRoute.a,
    drivers: [_leads],
  ),
  ShotSection(
    nn: 4,
    label: 'CRM Insights',
    slug: 'crm-insights',
    route: ShotRoute.a,
    drivers: [_leads],
  ),
  ShotSection(
    nn: 5,
    label: 'Booking CRM',
    slug: 'booking-crm',
    route: ShotRoute.a,
    drivers: [
      streamDriver('confirmedBookingsProvider', confirmedBookingsProvider),
    ],
  ),
  ShotSection(
    nn: 6,
    label: 'Marketing Pages',
    slug: 'marketing-pages',
    route: ShotRoute.a,
    drivers: [streamDriver('marketingPagesProvider', marketingPagesProvider)],
    notes: 'The routing panel is never opened (Route C).',
  ),
  ShotSection(
    nn: 7,
    label: 'Google Sheets',
    slug: 'google-sheets',
    route: ShotRoute.a,
    drivers: [
      streamDriver('sheetConnectionsProvider', sheetConnectionsProvider),
    ],
    notes:
        'initState starts a 5-minute auto-sync timer; the camera '
        'never pumps that far, and dispose cancels it.',
  ),
  ShotSection(
    nn: 8,
    label: 'Invoices & Receipts',
    slug: 'invoices-and-receipts',
    route: ShotRoute.a,
    drivers: [streamDriver('invoicesProvider', invoicesProvider)],
  ),
  ShotSection(
    nn: 9,
    label: 'Packages & Services',
    slug: 'packages-and-services',
    route: ShotRoute.a,
    drivers: [streamDriver('adminPackagesProvider', adminPackagesProvider)],
    offlineGaps: {
      '390:populated': OfflineGap(
        signature: _trailingTooWide,
        reason:
            'At 390 every package tile has a trailing row (price and five '
            'icon buttons for a super admin) wider than the tile, so '
            "ListTile's layout assertion stops the layout and the debug "
            'picture is blank. App defect (admin_packages.dart _tile); a '
            'release build lays it out without the assertion. Needs the '
            'browser camera (Route C) to be drawn as staff see it.',
      ),
    },
  ),
  ShotSection(
    nn: 10,
    label: 'Group Tickets',
    slug: 'group-tickets',
    route: ShotRoute.a,
    drivers: [streamDriver('groupTicketsProvider', groupTicketsProvider)],
  ),
  ShotSection(
    nn: 11,
    label: 'Services & Rates',
    slug: 'services-and-rates',
    route: ShotRoute.a,
    flattens: true,
    drivers: [
      streamDriver('categoriesProvider', categoriesProvider),
      streamDriver('servicesProvider', servicesProvider),
      streamDriver('rateOptionsProvider', rateOptionsProvider),
    ],
    offlineGaps: {
      '390:populated': OfflineGap(
        signature: _trailingTooWide,
        reason:
            'At 390 the item tiles have a trailing row of icon buttons '
            "wider than the tile, so ListTile's layout assertion stops the "
            'layout and the camera cannot draw the screen. App defect '
            '(admin_services_cms.dart, the item ListTile); a release build '
            'lays it out without the assertion. Needs the browser camera '
            '(Route C) to be drawn as staff see it.',
      ),
    },
  ),
  ShotSection(
    nn: 12,
    label: 'Visas',
    slug: 'visas',
    route: ShotRoute.a,
    builtInList: true,
    drivers: [streamDriver('visaProductsProvider', visaProductsProvider)],
    notes: 'Empty and populated both show the built-in country list.',
  ),
  ShotSection(
    nn: 13,
    label: 'Procurement Desk',
    slug: 'procurement-desk',
    route: ShotRoute.a,
    drivers: [streamDriver('hotelRequestsProvider', hotelRequestsProvider)],
    notes: 'Sub-dialogs (send, approve, vendor sheet) are Route C.',
  ),
  ShotSection(
    nn: 14,
    label: 'Finance Dashboard',
    slug: 'finance-dashboard',
    route: ShotRoute.a,
    needsFinAccounts: true,
    drivers: [_finTxns],
  ),
  ShotSection(
    nn: 15,
    label: 'Chart of Accounts',
    slug: 'chart-of-accounts',
    route: ShotRoute.a,
    drivers: [_finTxns],
  ),
  ShotSection(
    nn: 16,
    label: 'Journal Entry',
    slug: 'journal-entry',
    route: ShotRoute.a,
    flattens: true,
    drivers: [_finAccounts],
  ),
  ShotSection(
    nn: 17,
    label: 'Bank Reconciliation',
    slug: 'bank-reconciliation',
    route: ShotRoute.a,
    flattens: true,
    drivers: [_finTxns, _finAccounts],
  ),
  ShotSection(
    nn: 18,
    label: 'Customers',
    slug: 'customers',
    route: ShotRoute.a,
    drivers: [_finTxns],
  ),
  ShotSection(
    nn: 19,
    label: 'Vendors',
    slug: 'vendors',
    route: ShotRoute.a,
    drivers: [_finTxns],
  ),
  ShotSection(
    nn: 20,
    label: 'Statements',
    slug: 'statements',
    route: ShotRoute.a,
    drivers: [_finTxns],
  ),
  const ShotSection(
    nn: 21,
    label: 'Posting Center',
    slug: 'posting-center',
    route: ShotRoute.a,
    noData: true,
  ),
  ShotSection(
    nn: 22,
    label: 'Vouchers',
    slug: 'vouchers',
    route: ShotRoute.a,
    drivers: [_finTxns],
  ),
  ShotSection(
    nn: 23,
    label: 'Bank & Cash',
    slug: 'bank-and-cash',
    route: ShotRoute.a,
    drivers: [_finTxns],
  ),
  ShotSection(
    nn: 24,
    label: 'File Costing',
    slug: 'file-costing',
    route: ShotRoute.a,
    flattens: true,
    drivers: [streamDriver('bookingFilesProvider', bookingFilesProvider)],
  ),
  ShotSection(
    nn: 25,
    label: 'Service Costing',
    slug: 'service-costing',
    route: ShotRoute.a,
    flattens: true,
    drivers: [streamDriver('serviceCostsProvider', serviceCostsProvider)],
  ),
  const ShotSection(
    nn: 26,
    label: 'Reports & Statements',
    slug: 'reports-and-statements',
    route: ShotRoute.a,
    noData: true,
  ),
  ShotSection(
    nn: 27,
    label: 'Tax & Charges',
    slug: 'tax-and-charges',
    route: ShotRoute.a,
    flattens: true,
    drivers: [streamDriver('pricingSettingsProvider', pricingSettingsProvider)],
  ),
  ShotSection(
    nn: 28,
    label: 'Document Branding',
    slug: 'document-branding',
    route: ShotRoute.a,
    flattens: true,
    drivers: [streamDriver('docSettingsProvider', docSettingsProvider)],
  ),
  ShotSection(
    nn: 29,
    label: 'Finance Users',
    slug: 'finance-users',
    route: ShotRoute.a,
    flattens: true,
    drivers: [streamDriver('financeUsersProvider', financeUsersProvider)],
  ),
  ShotSection(
    nn: 30,
    label: 'Website Content',
    slug: 'website-content',
    route: ShotRoute.a,
    drivers: [streamDriver('reviewsProvider', reviewsProvider)],
    notes: 'First tab: Reviews.',
  ),
  ShotSection(
    nn: 31,
    label: 'User Management',
    slug: 'user-management',
    route: ShotRoute.a,
    drivers: [streamDriver('staffListProvider', staffListProvider)],
  ),
  ShotSection(
    nn: 32,
    label: 'WhatsApp Templates',
    slug: 'whatsapp-templates',
    route: ShotRoute.a,
    drivers: [streamDriver('waTemplatesProvider', waTemplatesProvider)],
    notes:
        'Loading is a bare spinner; an error falls through to the '
        'default templates.',
  ),
  ShotSection(
    nn: 33,
    label: 'Vendor WA Templates',
    slug: 'vendor-wa-templates',
    route: ShotRoute.a,
    drivers: [
      streamDriver('vendorWaTemplatesProvider', vendorWaTemplatesProvider),
    ],
  ),
  ShotSection(
    nn: 34,
    label: 'Twilio / WhatsApp Setup',
    slug: 'twilio-whatsapp-setup',
    route: ShotRoute.a,
    flattens: true,
    drivers: [_notifySettings],
  ),
  ShotSection(
    nn: 35,
    label: 'Email & AI Setup',
    slug: 'email-and-ai-setup',
    route: ShotRoute.a,
    flattens: true,
    drivers: [_notifySettings],
    notes:
        'initState GETs /healthz from the API base; under flutter test '
        'the binding\'s mock HttpClient answers 400 and nothing leaves '
        'the machine, so the health card shows a failed check.',
  ),
  ShotSection(
    nn: 36,
    label: 'System Logs',
    slug: 'system-logs',
    route: ShotRoute.a,
    drivers: [streamDriver('emailLogProvider', emailLogProvider)],
    notes: 'First tab: EMAIL.',
  ),
  const ShotSection(
    nn: 37,
    label: 'Settings',
    slug: 'settings',
    route: ShotRoute.c,
    notes:
        'Throws offline in every state (_MarketingTrackingCard calls '
        'FirebaseFirestore.instance in initState): Route C only. The '
        'offline camera never opens it.',
  ),
];

/// The overrides that put [section] into [state] (staff identity not
/// included; frame.dart adds it). Populated uses the SAMPLE world from
/// fixtures.dart, passed in as [populated], for every section.
List<Override> stateOverrides(
  ShotSection section,
  ShotState state, {
  List<Override> populated = const [],
}) {
  switch (state) {
    case ShotState.empty:
      return [if (section.needsFinAccounts) defaultAccountsOverride()];
    case ShotState.loading:
      return [
        for (final d in section.drivers) d.loading(),
        if (section.needsFinAccounts) defaultAccountsOverride(),
      ];
    case ShotState.errorConnection:
      return [
        for (final d in section.drivers) d.error(connectionLost()),
        if (section.needsFinAccounts) defaultAccountsOverride(),
      ];
    case ShotState.errorNoAccess:
      return [
        for (final d in section.drivers) d.error(accessDenied()),
        if (section.needsFinAccounts) defaultAccountsOverride(),
      ];
    case ShotState.populated:
      // The SAMPLE world already carries the default chart of accounts.
      return populated;
  }
}

/// The same overrides, by name, for the manifest's `overrides` column.
List<String> stateOverrideNames(
  ShotSection section,
  ShotState state, {
  List<String> populated = const [],
}) {
  const fin = 'finAccountsProvider=data(kDefaultAccounts)';
  return switch (state) {
    ShotState.empty => [if (section.needsFinAccounts) fin],
    ShotState.loading => [
      for (final d in section.drivers) '${d.name}=loading',
      if (section.needsFinAccounts) fin,
    ],
    ShotState.errorConnection => [
      for (final d in section.drivers)
        '${d.name}=error(cloud_firestore/unavailable)',
      if (section.needsFinAccounts) fin,
    ],
    ShotState.errorNoAccess => [
      for (final d in section.drivers)
        '${d.name}=error(cloud_firestore/permission-denied)',
      if (section.needsFinAccounts) fin,
    ],
    ShotState.populated => populated,
  };
}

/// Fails loudly when the live rail and [kShotSections] disagree.
///
/// Returns null when they match, or a description of every difference.
String? checkAgainstLiveRail(List<AdminNavItem> live) {
  final want = [for (final s in kShotSections) s.label];
  final got = [for (final i in live) i.label];
  if (want.length == got.length) {
    var same = true;
    for (var i = 0; i < want.length; i++) {
      if (want[i] != got[i]) {
        same = false;
        break;
      }
    }
    if (same) return null;
  }
  final diffs = <String>[
    'tool/shots/admin/sections.dart has ${want.length} sections; the live '
        'rail (AdminSidebar.items) has ${got.length}.',
  ];
  final n = want.length > got.length ? want.length : got.length;
  for (var i = 0; i < n; i++) {
    final w = i < want.length ? want[i] : '(none)';
    final g = i < got.length ? got[i] : '(none)';
    if (w != g) diffs.add('  #${i + 1}: table "$w", live "$g"');
  }
  diffs.add(
    'Fix the table (and the slugs in plan section 6.1) before '
    'taking pictures.',
  );
  return diffs.join('\n');
}

/// The section with rail number [nn].
ShotSection sectionByNumber(int nn) =>
    kShotSections.firstWhere((s) => s.nn == nn);
