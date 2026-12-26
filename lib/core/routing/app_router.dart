import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../data/content/city_data.dart';
import '../theme/app_theme.dart';
import '../utils/app_messenger.dart';
import '../pwa/fresh_reload.dart';
import '../pixel/meta_pixel.dart';
import '../../features/marketing/campaign_screen.dart' deferred as campaign;
import '../../features/cities/city_landing_screen.dart';
import '../../features/about/about_screen.dart';
// Deferred: the admin portal (the largest subtree in the app, plus the
// PDF engines it drags in) downloads only when /admin is opened — the
// public storefront's first paint no longer pays for the back office.
import '../../features/admin/admin_screen.dart' deferred as admin;
import '../../features/booking/booking_screen.dart' deferred as booking;
import '../../features/contact/contact_screen.dart';
import '../../features/destinations/destination_screen.dart';
import '../../features/destinations/destinations_hub_screen.dart';
import '../../features/guides/guide_screen.dart';
import '../../features/guides/guides_hub_screen.dart';
import '../../features/hajj/hajj_packages_screen.dart' deferred as hajj;
import '../../features/home/home_screen.dart';
import '../../features/info/faq_screen.dart';
import '../../features/info/info_page_screen.dart';
import '../../features/info/not_found_screen.dart';
import '../../features/info/reviews_screen.dart';
import '../../features/news/news_screens.dart' deferred as news;
import '../../features/packages/package_detail_screen.dart' deferred as package_detail;
import '../../features/planner/trip_planner_screen.dart' deferred as planner;
import '../../features/services/category_screen.dart';
import '../../features/services/service_pages.dart' deferred as services;
import '../../features/tickets/group_tickets_screen.dart';
import '../../features/tours/tours_screen.dart';
import '../../features/account/account_screen.dart' deferred as account;
import '../../features/tracking/track_screen.dart';
import '../../features/travel_assistant/travel_assistant_screen.dart' deferred as assistant;
import '../../features/umrah/umrah_packages_screen.dart';
import '../../features/umrah/umrah_visa_screen.dart';
import '../../features/ramadan_offer/ramadan_offer_page.dart'
    deferred as ramadan_offer;
import '../../features/visas/visa_apply_screen.dart' deferred as visa_apply;
import '../../features/visas/visa_assistance_screen.dart';
import '../../features/visas/visa_country_screen.dart';
import '../widgets/app_shell.dart';
import 'broken_part.dart';

/// Fade-through + gentle rise between routes.
CustomTransitionPage<void> _page(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: AppMotion.slow,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved =
          CurvedAnimation(parent: animation, curve: AppMotion.easeOut);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.015),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Meta Pixel PageView per in-app navigation. The pixel's bootstrap
/// fires the first PageView itself; this covers every virtual route
/// change after it, which is how a single-page app reports pages. No-op
/// until an admin configures a pixel ID.
class _PixelPageViewObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) metaPixelTrack('PageView');
  }
}

final appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  observers: [_PixelPageViewObserver()],
  routes: [
    // Admin panel lives outside the storefront shell (own chrome, no nav).
    GoRoute(
        path: '/admin',
        pageBuilder: (_, state) => _page(
            state,
            DeferredRoute(
              // The console wears its OWN theme. Until now it
              // inherited the marketing site's — 57px buttons,
              // 62px fields, 24px card radius, all animation
              // compiled out by a landing-page decision — which
              // is most of what "the admin looks basic" meant.
              load: admin.loadLibrary,
              loaded: (_) => AdminErrorBoundary(
                child: Theme(
                  data: AppTheme.console,
                  child: admin.AdminScreen()),
              ),
              loading: const Scaffold(
                backgroundColor: AppColors.paper,
                body: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(
                          color: AppColors.gold500),
                      SizedBox(height: 16),
                      Text('Opening the MavensFly console…'),
                    ],
                  ),
                ),
              ),
              errorTitle: 'The console failed to load',
              outsideShell: true,
            ))),
    // Marketing campaign pages — deliberately OUTSIDE the shell: a paid
    // click gets a slim header and one job, not the whole site's nav.
    GoRoute(
      path: '/promo/:slug',
      pageBuilder: (_, state) => _page(
          state,
          DeferredRoute(
            load: campaign.loadLibrary,
            loaded: (_) => campaign.CampaignScreen(
              slug: state.pathParameters['slug'] ?? '',
              utm: {
                for (final e in state.uri.queryParameters.entries)
                  if (e.key.startsWith('utm_') ||
                      e.key == 'fbclid')
                    e.key: e.value,
              },
            ),
            // Outside the shell, so the bare _RouteLoading
            // (a SizedBox, no Scaffold) would float over
            // nothing — use the admin route's Scaffold
            // placeholder instead.
            loading: const Scaffold(
              backgroundColor: AppColors.paper,
              body: Center(
                child: CircularProgressIndicator(
                    color: AppColors.gold500),
              ),
            ),
            errorTitle: 'This offer failed to load',
            outsideShell: true,
          )),
    ),
    ShellRoute(
      builder: (context, state, child) => AppShell(child: child),
      routes: [
        GoRoute(
            path: '/',
            pageBuilder: (_, state) => _page(state, const HomeScreen())),

        // Packages & tours
        GoRoute(
            path: '/umrah-packages',
            pageBuilder: (_, state) =>
                _page(state, const UmrahPackagesScreen())),
        GoRoute(
            path: '/hajj-packages',
            pageBuilder: (_, state) => _page(
                state,
                DeferredRoute(
                  load: hajj.loadLibrary,
                  loaded: (_) => hajj.HajjPackagesScreen(),
                  loading: const _RouteLoading(),
                  errorTitle: 'This page failed to load',
                ))),
        GoRoute(
            path: '/umrah-visa-assistance',
            pageBuilder: (_, state) => _page(state, const UmrahVisaScreen())),
        GoRoute(
            path: '/tours',
            pageBuilder: (_, state) => _page(state, const ToursScreen())),
        GoRoute(
          path: '/package/:id',
          pageBuilder: (_, state) => _page(
            state,
            DeferredRoute(
              load: package_detail.loadLibrary,
              loaded: (_) => package_detail.PackageDetailScreen(
                packageId: state.pathParameters['id']!),
              loading: const _RouteLoading(),
              errorTitle: 'This page failed to load',
            ),
          ),
        ),
        GoRoute(
          path: '/plan',
          pageBuilder: (_, state) => _page(
              state,
              DeferredRoute(
                load: planner.loadLibrary,
                loaded: (_) => planner.TripPlannerScreen(),
                loading: const _RouteLoading(),
                errorTitle: 'This page failed to load',
              )),
        ),
        GoRoute(
          path: '/book/:id',
          pageBuilder: (_, state) => _page(
            state,
            DeferredRoute(
              load: booking.loadLibrary,
              loaded: (_) => booking.BookingScreen(
                packageId: state.pathParameters['id']!),
              loading: const _RouteLoading(),
              errorTitle: 'This page failed to load',
            ),
          ),
        ),

        // Destination guides (20+ pages)
        GoRoute(
            path: '/destinations',
            pageBuilder: (_, state) =>
                _page(state, const DestinationsHubScreen())),
        GoRoute(
          path: '/destinations/:slug',
          pageBuilder: (_, state) => _page(
            state,
            DestinationScreen(slug: state.pathParameters['slug']!),
          ),
        ),

        // Visa country pages (15+ pages)
        GoRoute(
            path: '/visas',
            pageBuilder: (_, state) =>
                _page(state, const VisaAssistanceScreen())),
        GoRoute(
          path: '/visas/:slug',
          pageBuilder: (_, state) => _page(
            state,
            VisaCountryScreen(slug: state.pathParameters['slug']!),
          ),
        ),
        GoRoute(
          path: '/apply-visa/:slug',
          pageBuilder: (_, state) => _page(
            state,
            DeferredRoute(
              load: visa_apply.loadLibrary,
              loaded: (_) => visa_apply.VisaApplyScreen(
                slug: state.pathParameters['slug']!),
              loading: const _RouteLoading(),
              errorTitle: 'This page failed to load',
            ),
          ),
        ),

        // Service verticals
        GoRoute(
            path: '/hotels',
            pageBuilder: (_, state) => _page(
                state,
                DeferredRoute(
                  load: services.loadLibrary,
                  loaded: (_) => services.HotelsScreen(),
                  loading: const _RouteLoading(),
                  errorTitle: 'This page failed to load',
                ))),
        GoRoute(
            path: '/flights',
            pageBuilder: (_, state) => _page(
                state,
                DeferredRoute(
                  load: services.loadLibrary,
                  loaded: (_) => services.FlightsScreen(),
                  loading: const _RouteLoading(),
                  errorTitle: 'This page failed to load',
                ))),
        GoRoute(
            path: '/saudi-airline-promo-2026',
            redirect: (_, state) {
              final q = state.uri.query;
              return '/promo/saudi-promo-tickets${q.isEmpty ? '' : '?$q'}';
            }),
        GoRoute(
            path: '/transport',
            pageBuilder: (_, state) => _page(
                state,
                DeferredRoute(
                  load: services.loadLibrary,
                  loaded: (_) => services.TransportScreen(),
                  loading: const _RouteLoading(),
                  errorTitle: 'This page failed to load',
                ))),
        GoRoute(
            path: '/group-tickets',
            pageBuilder: (_, state) =>
                _page(state, const GroupTicketsScreen())),

        // CMS-driven service directory + news
        GoRoute(
            path: '/services',
            pageBuilder: (_, state) =>
                _page(state, const ServiceCategoriesScreen())),
        GoRoute(
          path: '/services/:id',
          pageBuilder: (_, state) => _page(state,
              CategoryDetailScreen(categoryId: state.pathParameters['id']!)),
        ),
        GoRoute(
            path: '/news',
            pageBuilder: (_, state) => _page(
                state,
                DeferredRoute(
                  load: news.loadLibrary,
                  loaded: (_) => news.NewsListScreen(),
                  loading: const _RouteLoading(),
                  errorTitle: 'This page failed to load',
                ))),
        GoRoute(
          path: '/news/:id',
          pageBuilder: (_, state) => _page(
              state,
              DeferredRoute(
                load: news.loadLibrary,
                loaded: (_) => news.NewsDetailScreen(
                  postId: state.pathParameters['id']!),
                loading: const _RouteLoading(),
                errorTitle: 'This page failed to load',
              )),
        ),

        // Guide library (10+ pages)
        GoRoute(
            path: '/guides',
            pageBuilder: (_, state) => _page(state, const GuidesHubScreen())),
        GoRoute(
          path: '/guides/:slug',
          pageBuilder: (_, state) => _page(
            state,
            GuideScreen(slug: state.pathParameters['slug']!),
          ),
        ),

        // Company & support
        GoRoute(
            path: '/track',
            pageBuilder: (_, state) => _page(state, const TrackScreen())),
        // Deferred, for the same reason /admin is: firebase_auth is a
        // large dependency and this is the only screen outside the admin
        // console that touches it, so it was landing in the eager bundle
        // for every visitor who will never sign in.
        GoRoute(
            path: '/account',
            pageBuilder: (_, state) => _page(
                state,
                DeferredRoute(
                  load: account.loadLibrary,
                  loaded: (_) => account.AccountScreen(),
                  loading: const _RouteLoading(),
                  errorTitle: 'This page failed to load',
                ))),
        GoRoute(
            path: '/travel-assistant',
            pageBuilder: (_, state) => _page(
                state,
                DeferredRoute(
                  load: assistant.loadLibrary,
                  loaded: (_) => assistant.TravelAssistantScreen(),
                  loading: const _RouteLoading(),
                  errorTitle: 'This page failed to load',
                ))),
        GoRoute(
            path: '/about',
            pageBuilder: (_, state) => _page(state, const AboutScreen())),
        GoRoute(
            path: '/contact',
            pageBuilder: (_, state) => _page(state, const ContactScreen())),
        GoRoute(
            path: '/faqs',
            pageBuilder: (_, state) => _page(state, const FaqScreen())),
        GoRoute(
            path: '/reviews',
            pageBuilder: (_, state) => _page(state, const ReviewsScreen())),

        // Info / legal pages
        GoRoute(
          path: '/info/:slug',
          pageBuilder: (_, state) => _page(
            state,
            InfoPageScreen(slug: state.pathParameters['slug']!),
          ),
        ),

        // Old Zyro-site URLs — keep them alive for SEO and saved links.
        GoRoute(path: '/umrah', redirect: (_, _) => '/umrah-packages'),
        GoRoute(path: '/mavensfly', redirect: (_, _) => '/tours'),
        GoRoute(
            path: '/baku-tour-azerbaijan-travel',
            redirect: (_, _) => '/package/baku-tour'),
        GoRoute(
            path: '/4-countries-tour',
            redirect: (_, _) => '/package/4-countries-tour'),
        GoRoute(
            path: '/visa-assistancewith-mavensfly',
            redirect: (_, _) => '/visas'),
        GoRoute(path: '/about-mavensfly', redirect: (_, _) => '/about'),

        // ── Prerendered SEO landing pages ────────────────────────────
        // tool/seo/routes.mjs writes crawlable HTML for these 13 paths,
        // but the app had no route for any of them: a visitor arriving
        // from Google saw the prerendered page for a second, then
        // go_router replaced it with the raw text
        // "GoException: no routes for location: /travel-agency-in-lahore".
        // These are the highest-intent queries the site targets, so the
        // failure landed on exactly the traffic worth the most.
        //
        // Each now resolves to the product screen behind the landing
        // page. Purpose-built city screens are the eventual answer —
        // this makes them real destinations in the meantime.
        // Both families render CityLandingScreen with real per-city
        // content. They used to render the generic packages and services
        // screens, which meant two dozen URLs served identical bytes
        // under different titles — duplicate content that search engines
        // collapse and visitors bounce off, because a page reached by
        // searching "Umrah packages from Multan" never said Multan.
        for (final city in cities) ...[
          GoRoute(
              path: '/umrah-packages/${city.slug}',
              pageBuilder: (_, state) => _page(
                  state, CityLandingScreen(slug: city.slug))),
          GoRoute(
              path: '/travel-agency-in-${city.slug}',
              pageBuilder: (_, state) => _page(
                  state,
                  CityLandingScreen(
                      slug: city.slug,
                      variant: CityPageVariant.agency))),
        ],
        GoRoute(
            path: '/ramadan-umrah-packages-2027',
            pageBuilder: (_, state) =>
                _page(state, const UmrahPackagesScreen())),
        // Ramadan installment offer — same screen as the SEO manifest entry
        // in tool/seo/routes.mjs (prerendered /ramadan-offer). A fixed
        // product page, not a CMS campaign (/promo/:slug).
        GoRoute(
            path: '/ramadan-offer',
            name: 'ramadanOffer',
            pageBuilder: (_, state) => _page(
                state,
                DeferredRoute(
                  load: ramadan_offer.loadLibrary,
                  loaded: (_) => ramadan_offer.RamadanOfferPage(),
                  loading: const _RouteLoading(),
                  errorTitle: 'This page failed to load',
                ))),
        // Cost guide added to the SEO manifest (tool/seo/routes.mjs)
        // without a matching app route: prerendered pages linked to it,
        // go_router had no route for it, and the Docker link check
        // failed the deploy. Same product screen as the Ramadan landing
        // page above — the guide funnels to Umrah packages.
        GoRoute(
            path: '/umrah-cost-from-pakistan',
            pageBuilder: (_, state) =>
                _page(state, const UmrahPackagesScreen())),
        // Family page added to the SEO manifest (tool/seo/routes.mjs)
        // without a matching app route: the link check passed it only
        // because the city routes read as a wildcard in source, but
        // in-app no city matches 'family-umrah' and the page rendered
        // NotFoundScreen. Same product screen as the Ramadan landing
        // page above — the family page funnels to Umrah packages.
        GoRoute(
            path: '/umrah-packages/family-umrah',
            pageBuilder: (_, state) =>
                _page(state, const UmrahPackagesScreen())),
        // Same runtime gap as the family page above, for the other five
        // new Tier-1 duration pages: they exist in the SEO manifest and
        // pass the link check through the city wildcard, but no city
        // matches these slugs, so in-app they rendered NotFoundScreen.
        // All five resolve to the product screen behind them.
        GoRoute(
            path: '/umrah-packages/5-days-umrah',
            pageBuilder: (_, state) =>
                _page(state, const UmrahPackagesScreen())),
        GoRoute(
            path: '/umrah-packages/7-days-umrah',
            pageBuilder: (_, state) =>
                _page(state, const UmrahPackagesScreen())),
        GoRoute(
            path: '/umrah-packages/14-days-umrah',
            pageBuilder: (_, state) =>
                _page(state, const UmrahPackagesScreen())),
        GoRoute(
            path: '/umrah-packages/15-days-umrah',
            pageBuilder: (_, state) =>
                _page(state, const UmrahPackagesScreen())),
        GoRoute(
            path: '/umrah-packages/short-umrah-packages',
            pageBuilder: (_, state) =>
                _page(state, const UmrahPackagesScreen())),
        // 10-day and 21-day duration pages (Batch 3, 2026-11-09): the
        // 10-day page anchors the live Executive package (PKR 425,000);
        // the 21-day page has no fixed product and is an extended /
        // custom departure. Both resolve to the product screen, same as
        // the other duration pages above.
        GoRoute(
            path: '/umrah-packages/10-days-umrah',
            pageBuilder: (_, state) =>
                _page(state, const UmrahPackagesScreen())),
        GoRoute(
            path: '/umrah-packages/21-days-umrah',
            pageBuilder: (_, state) =>
                _page(state, const UmrahPackagesScreen())),
      ],
    ),
  ],
  // Branded 404 instead of go_router's raw exception text.
  errorBuilder: (context, state) => AppShell(
        location: state.uri.path,
        child: NotFoundScreen(location: state.uri.path),
      ),
);

/// Placeholder while a deferred route's code downloads.
///
/// Deliberately NOT a Scaffold: this renders inside the ShellRoute, which
/// already supplies the header, footer and background, so a second
/// Scaffold would stack its own surface on top of them. The height keeps
/// the header from collapsing onto the footer for the fraction of a
/// second the part file takes.
class _RouteLoading extends StatelessWidget {
  const _RouteLoading();

  @override
  Widget build(BuildContext context) => const SizedBox(
        height: 420,
        child: Center(
          child: CircularProgressIndicator(color: AppColors.gold500),
        ),
      );
}

/// Starts the fresh reload after a release; replaced in tests.
@visibleForTesting
Future<bool> Function(List<String> extraUrls, {bool force}) freshReloadHook =
    startFreshReload;

/// Downloads the newest release past the browser cache and reloads into
/// it; false when no reload will happen.
Future<bool> loadNewestVersion() => freshReloadHook(const [], force: true);

/// Whether the error screen may reload by itself; replaced in tests.
@visibleForTesting
bool Function() autoRetryHook = takeAutoRetry;

/// Loads one deferred library for a route, with a visible error and a
/// retry when the load fails.
///
/// Before this guard, every deferred route's FutureBuilder checked only
/// `connectionState == done`: a failed load fell through to the "done"
/// branch, touched a symbol of the unloaded library, and the page blanked
/// into Flutter's release-mode grey error placeholder with no message and
/// no retry — exactly what /admin did for signed-out visitors on
/// 18 Nov 2026 (the sign-in form never appeared). The guard turns any
/// load failure into a readable error plus a Try again button.
///
/// The retry re-calls [load] inside setState, which hands FutureBuilder a
/// new future — no navigation, no URL change, no history entry. It does
/// NOT catch a throw inside the loaded screen itself: if the screen's own
/// build throws (e.g. the admin auth provider), the grey placeholder can
/// still appear, and that throw is a separate fix once the console log
/// names it.
///
/// Since 8 Dec 2026 a part-file failure (after a release: an old
/// main.dart.js meeting new part files, or asking for one that is gone)
/// starts a fresh reload by itself, at most once per two minutes and never
/// offline, and Try again forces one; see core/pwa/fresh_reload_logic.dart.
class DeferredRoute extends StatefulWidget {
  const DeferredRoute({
    super.key,
    required this.load,
    required this.loaded,
    required this.loading,
    required this.errorTitle,
    this.outsideShell = false,
  });

  /// The deferred library's load function, e.g. `admin.loadLibrary`.
  /// Called once on first build and again on every retry.
  final Future<void> Function() load;

  /// The screen to show once the library has loaded.
  final WidgetBuilder loaded;

  /// What to show while the library is still downloading. The two routes
  /// outside the shell pass a Scaffold placeholder; the rest pass the
  /// bare [_RouteLoading].
  final Widget loading;

  /// Heading for the error screen, e.g. 'The console failed to load'.
  final String errorTitle;

  /// True for the two routes outside the storefront shell (/admin and
  /// /promo/:slug): the error screen needs its own Scaffold there,
  /// because there is no shell behind it.
  final bool outsideShell;

  @override
  State<DeferredRoute> createState() => _DeferredRouteState();
}

class _DeferredRouteState extends State<DeferredRoute> {
  late Future<void> _load;

  /// The load error this state has already acted on, so a rebuild does
  /// not start a second fresh reload for the same failure.
  Object? _handled;

  /// True while a fresh reload is being prepared: the page is about to
  /// reload, so the loading screen stays up instead of the error.
  bool _reloading = false;

  @override
  void initState() {
    super.initState();
    // This build repairs a stale cache itself; the page's own "Reload"
    // bar is only for builds from before 8 Dec 2026.
    markFreshReloadGuard();
    _load = widget.load();
  }

  /// A part file failed to load. After a release that is nearly always
  /// a stale cached build (8 Dec 2026): the browser ran an old
  /// main.dart.js against new part files ("... not loaded"), or asked for
  /// a part the new release no longer has (a 404). Fetch the newest files
  /// and reload once, without the person having to know about
  /// Ctrl+Shift+R. The page script reloads only when main.dart.js could be
  /// downloaded (or after 30 s while it is still arriving on a very slow
  /// link), so offline nothing reloads; at most once per two minutes, so
  /// nothing loops. Any other failure, or a reload that cannot start,
  /// keeps the readable error and its Try again button.
  Future<void> _onError(Object error) async {
    if (identical(_handled, error)) return;
    _handled = error;
    if (!isDeferredLoadError(error)) {
      if (mounted) setState(() {});
      return;
    }
    setState(() => _reloading = true);
    final started = await freshReloadHook(partUrlsIn(error));
    if (!started && mounted) {
      setState(() => _reloading = false);
      _armAuto(error);
    }
  }

  Timer? _auto;

  /// A release still being installed serves old and new files together
  /// for a few minutes. Try again by itself after 20 s, a few times.
  void _armAuto(Object error) {
    if (_auto != null || !autoRetryHook()) return;
    setState(() {});
    _auto = Timer(const Duration(seconds: 20), () {
      _auto = null;
      if (mounted) _retry(error);
    });
  }

  @override
  void dispose() {
    _auto?.cancel();
    super.dispose();
  }

  /// Try again: for a deferred-load failure, fetch the newest files past
  /// the browser cache and reload the page (forced, so it also runs inside
  /// the two-minute limit). Otherwise, or when no reload can be started,
  /// ask for the library again as before.
  Future<void> _retry(Object error) async {
    _auto?.cancel();
    _auto = null;
    if (isDeferredLoadError(error)) {
      setState(() => _reloading = true);
      final started = await freshReloadHook(partUrlsIn(error), force: true);
      if (started || !mounted) return;
    }
    // _handled keeps the old error: FutureBuilder shows it again while the
    // new load runs, and it must not start a second automatic reload. A new
    // failure is a new error object and is handled on its own.
    setState(() {
      _reloading = false;
      _load = widget.load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _load,
      builder: (context, snap) {
        if (snap.hasError) {
          final failure = snap.error!;
          if (!identical(_handled, failure)) {
            // Decide after this frame (it may start a page reload); until
            // then a part-file failure shows the loading screen, so the
            // error does not flash before the reload.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _onError(failure);
            });
            if (isDeferredLoadError(failure)) return widget.loading;
          }
          if (_reloading) return widget.loading;
          final error = _DeferredLoadError(
            title: widget.errorTitle,
            error: failure,
            auto: _auto != null,
            onRetry: () => _retry(failure),
          );
          if (widget.outsideShell) {
            return Scaffold(
              backgroundColor: AppColors.paper,
              body: Center(child: error),
            );
          }
          return SizedBox(
            height: 420,
            child: Center(child: error),
          );
        }
        if (snap.connectionState != ConnectionState.done) {
          return widget.loading;
        }
        return widget.loaded(context);
      },
    );
  }
}

/// The error content for a failed deferred load: an icon, a heading, the
/// load error itself (so the next report names the cause), and a Try
/// again button. Content only — [DeferredRoute] wraps it in a Scaffold
/// outside the shell and in a 420-high box inside it (the same height as
/// [_RouteLoading], so the shell header never collapses onto the footer).
class _DeferredLoadError extends StatelessWidget {
  const _DeferredLoadError({
    required this.title,
    required this.error,
    required this.onRetry,
    this.auto = false,
  });

  final String title;
  final Object error;

  /// True while the page is about to try again by itself.
  final bool auto;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined,
                size: 38, color: AppColors.gold600),
            const SizedBox(height: 16),
            Text(title, style: AppType.h3()),
            const SizedBox(height: 8),
            if (auto) ...[
              Text(
                  'A new version may still be installing. This page '
                  'tries again by itself in a few seconds.',
                  key: const ValueKey('deferred-auto-retry'),
                  textAlign: TextAlign.center,
                  style: AppType.body()),
              const SizedBox(height: 8),
            ],
            Text('$error',
                textAlign: TextAlign.center,
                style: AppType.bodySmall(color: AppColors.textSecondary)),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 17),
              label: const Text('Try again'),
            ),
          ],
        ),
      );
}

/// Catches build/layout/paint errors in the loaded admin screen and shows
/// them instead of Flutter's release-mode grey placeholder.
///
/// A window, a page over the console or one part of a screen that cannot be
/// built says so in its own place ([BrokenPart]) and the console behind it
/// stands; this page is for a fault that leaves no screen to stand on. What
/// a window cannot lay out or paint leaves a hole in that window only, and
/// the log has the fault.
///
/// The load-failure guard in [DeferredRoute] catches loadLibrary() failures
/// only. If the loaded screen's own build throws — as /admin did on
/// 18 Nov 2026 (load completed, sign-in form never appeared, plain grey
/// box) — the FutureBuilder completes successfully and the grey
/// placeholder appears with no message. This boundary makes that throw
/// visible: the kind of the fault plus the places in the code (which name
/// the throwing widget — the exception message alone usually does not), and
/// a Try again button that re-attempts the child's build. Not the message
/// itself: it can hold a value out of the record.
///
/// Scoped to the /admin route only: the boundary is mounted inside the
/// route's `loaded:` builder, so it exists only while the console is on
/// screen, and it never touches the storefront. `ErrorWidget.builder` is
/// set for as long, and given back on dispose.
///
/// Mechanics: [FlutterError.onError] fires synchronously during the failed
/// build, so the state change is deferred to a post-frame callback —
/// calling setState directly inside the handler would throw
/// "setState() called during build". The previous handler is saved,
/// forwarded to (so console reporting is preserved), and restored on
/// dispose. Retry clears the error and rebuilds the child; the child's
/// build is genuinely re-attempted on a parent rebuild, so a transient
/// throw can recover and a deterministic one is caught again.
class AdminErrorBoundary extends StatefulWidget {
  const AdminErrorBoundary({super.key, required this.child});

  /// The loaded screen (including its Theme wrapper).
  final Widget child;

  @override
  State<AdminErrorBoundary> createState() => _AdminErrorBoundaryState();
}

class _AdminErrorBoundaryState extends State<AdminErrorBoundary> {
  FlutterErrorDetails? _error;
  late final void Function(FlutterErrorDetails)? _previous;
  late final ErrorWidgetBuilder _sheet;

  @override
  void initState() {
    super.initState();
    _sheet = ErrorWidget.builder;
    ErrorWidget.builder = BrokenPart.new;
    _previous = FlutterError.onError;
    FlutterError.onError = (details) {
      // Keep the default reporting chain intact.
      _previous?.call(details);
      // Already showing an error: do not schedule another rebuild.
      if (_error != null || !mounted) return;
      // Only a fault in building, laying out or painting the console's own
      // screen takes its place. A press, a picture or a service that fails
      // is reported above and leaves the console standing.
      if (details.silent ||
          !const {'widgets library', 'rendering library'}
              .contains(details.library)) {
        return;
      }
      if (!_breaksOwnScreen(details)) return;
      // The handler runs inside the failed build; defer the rebuild
      // until the frame is done.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !BrokenPart.shown(details)) {
          setState(() => _error = details);
        }
      });
    };
  }

  /// Whether what failed stands in the console's own screen. A window, a
  /// menu or a page over it is drawn beside it, not in it: a drawing that
  /// fails there took the whole console away until 24 Dec 2026, with the work
  /// typed on the page behind.
  bool _breaksOwnScreen(FlutterErrorDetails details) {
    final screen = context.findRenderObject();
    final named = details.informationCollector?.call() ?? const [];
    for (final node in named) {
      final failed = node.value;
      if (screen == null || failed is! RenderObject) continue;
      RenderObject? at = failed;
      while (at != null && !identical(at, screen)) {
        at = at.parent;
      }
      return at != null;
    }
    // A fault in building names no place; [BrokenPart] knows where it was.
    return true;
  }

  @override
  void dispose() {
    FlutterError.onError = _previous;
    ErrorWidget.builder = _sheet;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (error == null) return ConsoleScreen(child: widget.child);
    final places = BrokenPart.placesOf(error.stack);
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline,
                    size: 40, color: AppColors.gold600),
                const SizedBox(height: 12),
                // The page is light in the night look too: its words say
                // their colour, or they stand white on white.
                Text('The console failed to render',
                    style: AppType.h3(color: AppColors.textPrimary)),
                const SizedBox(height: 8),
                SelectableText(BrokenPart.kindOf(error.exception),
                    textAlign: TextAlign.center,
                    style: AppType.bodySmall(
                        color: AppColors.textSecondary)),
                if (places.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 200,
                    child: SingleChildScrollView(
                      child: SelectableText(places,
                          style: const TextStyle(
                              fontSize: 11,
                              fontFamily: 'monospace',
                              color: AppColors.textSecondary)),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => setState(() => _error = null),
                  icon: const Icon(Icons.refresh, size: 17),
                  label: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
