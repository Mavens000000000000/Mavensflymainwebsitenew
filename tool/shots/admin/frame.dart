// What the camera pumps: the console as production wraps it, and the
// composed Quotations frame.
//
// ── The production root (offline-camera.md 3.1) ─────────────────────
//
// lib/main.dart builds `MaterialApp.router(theme: AppTheme.light,
// scaffoldMessengerKey: rootMessengerKey, locale, supportedLocales,
// GlobalMaterial/Widgets/Cupertino delegates)`, and the /admin route
// (lib/core/routing/app_router.dart) puts the console under
// `Theme(data: AppTheme.console, child: AdminScreen())`. The camera
// copies that, with one difference that matters: it pumps
// `AdminDashboard`, NEVER `AdminScreen`. AdminScreen's connecting step
// runs `FirebaseBootstrap.retryUntilUp()`, which would initialise
// Firebase with the LIVE project's options. AdminDashboard is what
// AdminScreen shows once someone is signed in; it applies its own
// `Theme(consoleTheme(cc, ...))`, which at the light brightness returns
// `AppTheme.console` unchanged.
//
// GR section 4.6's frame (`AppTheme.light` alone) photographs a console
// no staff member sees (57px buttons, 62px fields): not used.
//
// ── The composed Quotations frame (offline-camera.md 3.8) ───────────
//
// Inside the shell, Quotations always gets the live adapter. For its
// empty, loading and populated states the camera builds the shell's
// chrome from the same public widgets (`AdminSidebar`, `AdminTopBar`,
// `FirestoreHealthBanner`, `Divider`) around
// `AdminQuotationModule(viewer:, adapter: ShotQuotationAdapter)`, under
// the same `ValueListenableBuilder` and `Theme(consoleTheme(...))`
// wrapper as `_AdminDashboardState.build`. It duplicates about 40 lines
// of the dashboard's private `_console`, so its pictures are marked
// "A-composed" in the manifest and the index, and the camera also takes
// a composed error picture (in build/, never committed) whose chrome can
// be compared with the in-shell error picture.
//
// Keep this file on public APIs only: `flutter analyze` compiles it, so
// a batch that changes these constructors must update it in the same
// commit.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:mavensfly/core/design/console_palette.dart'
    show
        cc,
        consoleBrightness,
        consoleTheme,
        loadConsoleBrightness,
        setConsoleBrightness;
import 'package:mavensfly/core/theme/app_theme.dart' show AppTheme;
import 'package:mavensfly/core/utils/app_messenger.dart' show rootMessengerKey;
import 'package:mavensfly/data/models/cms_models.dart' show StaffMember;
import 'package:mavensfly/features/admin/admin_dashboard.dart'
    show AdminDashboard;
import 'package:mavensfly/features/admin/admin_providers.dart'
    show staffSelfProvider;
import 'package:mavensfly/features/admin/firestore_health.dart'
    show FirestoreHealthBanner;
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart'
    show QuotationAdapter;
import 'package:mavensfly/features/admin/widgets/admin_nav_config.dart'
    show AdminNavItem;
import 'package:mavensfly/features/admin/widgets/admin_quotation_button.dart'
    show AdminQuotationModule;
import 'package:mavensfly/features/admin/widgets/admin_sidebar.dart'
    show AdminSidebar;
import 'package:mavensfly/features/admin/widgets/admin_topbar.dart'
    show AdminTopBar;

import 'demo_staff.dart';

/// The locales production lists (lib/main.dart).
const _supportedLocales = [
  Locale('en'),
  Locale('ur'),
  Locale('ar'),
  Locale('tr'),
  Locale('id'),
  Locale('ms'),
  Locale('bn'),
  Locale('fr'),
];

/// The console's root, as production builds it, around [console]
/// (default: the real `AdminDashboard`).
///
/// Every frame gets `retry: (_, _) => null`: Riverpod 3.3.2 retries a
/// failing provider with backoff, which shows the skeleton for about 38
/// seconds of fake time before the error. The staff identity is always
/// the demo super admin, as a value (a stream would put the "Checking
/// your access…" spinner in the first frame).
///
/// [key] must differ between two pumps in one test, so that the second
/// pump builds a fresh ProviderScope instead of re-using the first.
Widget productionRoot({
  required Key key,
  List<Override> overrides = const [],
  StaffMember staff = kDemoStaff,
  Widget? console,
}) {
  return ProviderScope(
    key: key,
    retry: (_, _) => null,
    overrides: [
      staffSelfProvider.overrideWithValue(AsyncValue.data(staff)),
      ...overrides,
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      scaffoldMessengerKey: rootMessengerKey,
      locale: const Locale('en'),
      supportedLocales: _supportedLocales,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Theme(
        data: AppTheme.console,
        child: console ?? const AdminDashboard(),
      ),
    ),
  );
}

/// The shell's chrome around the real Quotations module, with the
/// camera's adapter. See the file header.
class ComposedQuotationsFrame extends StatefulWidget {
  const ComposedQuotationsFrame({
    super.key,
    required this.items,
    required this.me,
    required this.adapter,
  });

  /// The live rail, read from a pumped `AdminDashboard` in the same
  /// test (never typed in here).
  final List<AdminNavItem> items;
  final StaffMember me;
  final QuotationAdapter adapter;

  /// The rail label this frame shows as selected.
  static const label = 'Quotations';

  @override
  State<ComposedQuotationsFrame> createState() =>
      _ComposedQuotationsFrameState();
}

class _ComposedQuotationsFrameState extends State<ComposedQuotationsFrame> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    // As AdminDashboard.initState: on the test VM the stored preference
    // reads as unset, so this resets to light; dark is switched on
    // afterwards through the top bar, exactly as in the shell.
    loadConsoleBrightness();
  }

  @override
  void dispose() {
    // As AdminDashboard.dispose: brightness is global.
    consoleBrightness.value = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: consoleBrightness,
      builder: (context, _, _) => Theme(
        data: consoleTheme(cc, Theme.of(context)),
        child: _console(context),
      ),
    );
  }

  Widget _console(BuildContext context) {
    final items = widget.items;
    final index = items.indexWhere(
      (i) => i.label == ComposedQuotationsFrame.label,
    );
    final selected = index < 0 ? 0 : index;
    final wide = MediaQuery.sizeOf(context).width >= 980;

    AdminSidebar sideNav({required bool drawer}) => AdminSidebar(
      items: items,
      selected: selected,
      // The camera never navigates inside this frame.
      onSelect: (_) {
        if (drawer) Navigator.of(context).maybePop();
      },
      collapsed: false,
      onToggleCollapse: () {},
      isDrawer: drawer,
      me: widget.me,
    );

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: cc.paper,
      drawer: wide ? null : Drawer(width: 264, child: sideNav(drawer: true)),
      body: Row(
        children: [
          if (wide) sideNav(drawer: false),
          Expanded(
            child: Column(
              children: [
                const FirestoreHealthBanner(),
                AdminTopBar(
                  title: ComposedQuotationsFrame.label,
                  group: index < 0 ? '' : items[index].group,
                  me: widget.me,
                  showMenuButton: !wide,
                  onMenuPressed: () => _scaffoldKey.currentState?.openDrawer(),
                  // The shell has Back enabled after one navigation
                  // (Dashboard -> Quotations); Forward is empty.
                  onBack: () {},
                  onForward: null,
                  onGroup: () {},
                  dueCount: 0,
                  onOpenNotifications: () {},
                  isDark: cc.dark,
                  onToggleBrightness: () => setConsoleBrightness(!cc.dark),
                  onViewWebsite: () {},
                  onSignOut: () {},
                ),
                const Divider(height: 1),
                Expanded(
                  child: AdminQuotationModule(
                    viewer: widget.me,
                    adapter: widget.adapter,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
