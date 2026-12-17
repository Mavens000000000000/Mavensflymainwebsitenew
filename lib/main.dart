import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'core/net/online_status.dart';
import 'features/admin/portal/launch_shortcut.dart';
import 'core/widgets/offline_bar.dart';
import 'core/constants/app_constants.dart';
import 'core/design/script_font.dart';
import 'core/pixel/meta_pixel.dart';
import 'core/debug_flags.dart';
import 'core/scroll/chained_scroll.dart';
import 'core/i18n/app_lang.dart';
import 'core/marketing/attribution.dart';
import 'core/marketing/referrer_stub.dart'
    if (dart.library.js_interop) 'core/marketing/referrer_web.dart';
import 'core/routing/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/app_messenger.dart';
import 'data/firebase/firebase_bootstrap.dart';

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  // Publish the semantics tree when asked.
  //
  // Flutter web paints to a canvas, so a widget is pixels and nothing
  // else until semantics are switched on — at which point the engine
  // mirrors every widget into real DOM nodes carrying their labels. A
  // screen reader turns this on by itself; the end-to-end run in
  // tool/demo needs it for the same reason, because there is otherwise
  // no handle on a text field to type into.
  //
  // Off unless the define is passed, so the shipped bundle is unchanged.
  if (const bool.fromEnvironment('FORCE_SEMANTICS')) {
    binding.ensureSemantics();
  }
  // Freeze ?layer=0 diagnostic switches before the router rewrites the URL.
  captureDebugFlags(Uri.base);
  // §17 — record which ad, post or link this visit arrived through,
  // BEFORE the router rewrites the URL and the utm parameters are gone.
  //
  // First touch, stored, stamped onto every lead by `submitInquiry`.
  // Until this, `Inquiry.source` was hard-coded to 'website' in every
  // form and the only code that ever read a UTM parameter concatenated
  // it into a WhatsApp message and discarded it — so "which ad produced
  // this booking" was answerable only by asking the customer.
  captureAttribution(Uri.base, referrer: documentReferrer());
  // Clean URLs on web (no /#/ prefix) — matters for SEO and shared links.
  usePathUrlStrategy();
  // Connects to Firebase when configured; sample-data mode otherwise.
  // HARD TIMEOUT: the Firebase JS SDK is vendored from our own origin
  // (./vendor/firebase/) — the plugin falls back to the gstatic.com CDN
  // only if the vendored load fails. On networks where that stalls, an
  // unbounded await kept the site on a blank white canvas forever.
  // Better to open in sample-data mode than to never open.
  try {
    // 4s, was 8s. This await blocks runApp: the vendored SDK download
    // itself now overlaps the engine/bundle download (the loader waits
    // for it in onEntrypointLoaded before main() runs), but this await
    // is still sequential in main() — in the CDN-fallback path it is
    // added on top of the JS and CanvasKit the browser has already
    // downloaded. On a weak mobile connection that turned an
    // already-slow first paint into a visitor staring at the splash
    // for another eight seconds, which is where they leave.
    //
    // The downside is bounded: the future is not cancelled by the timeout,
    // so Firebase keeps initializing in the background and flips
    // `initialized` a moment later. Riverpod providers are lazy and most
    // are created as their section scrolls into view, so the majority
    // still read live CMS data — only the very first sections of a slow
    // session fall back to the bundled samples, which is exactly what
    // they would have shown at 8s anyway.
    await FirebaseBootstrap.ensureInitialized()
        .timeout(const Duration(seconds: 4));
  } catch (e) {
    // Offline / blocked backend. This used to be a silent catch: the
    // storefront opened on sample data and nothing anywhere said so.
    // Now the failure is recorded in FirebaseBootstrap (banner +
    // MF-ALERT line there) and repeated here, so a boot that never
    // reached the backend is visible in the console even if the
    // bootstrap's own log line is missed. Booking/inquiry writes
    // already refuse to run offline (BackendOfflineException → WhatsApp
    // fallback), so no order can complete against sample data.
    debugPrint('MF-ALERT: boot Firebase await failed — live backend '
        'unavailable, see FirebaseBootstrap.backendFailed: $e');
  }
  // Meta Pixel, admin-configured (settings/marketing.metaPixelId) and
  // never hard-coded: no ID in the database means no Meta script on the
  // page. Fire-and-forget AFTER runApp is queued — ad attribution must
  // never delay first paint.
  if (FirebaseBootstrap.initialized) {
    FirebaseFirestore.instance.doc('settings/marketing').get().then((d) {
      final id = (d.data()?['metaPixelId'] as String?)?.trim() ?? '';
      if (id.isNotEmpty) metaPixelInit(id);
      final gtm = (d.data()?['gtmId'] as String?)?.trim() ?? '';
      if (gtm.isNotEmpty) gtmInit(gtm);
    }).catchError((_) {});
  }
  runApp(const ProviderScope(child: MavensFlyApp()));
}

class MavensFlyApp extends ConsumerStatefulWidget {
  const MavensFlyApp({super.key});

  @override
  ConsumerState<MavensFlyApp> createState() => _MavensFlyAppState();
}

class _MavensFlyAppState extends ConsumerState<MavensFlyApp> {
  @override
  void initState() {
    super.initState();
    watchOnlineStatus();
    captureLaunchShortcut();
    // M13: register the Arabic-script fallback face AFTER the first
    // frame. First paint must never wait on a 200 KB font most
    // visits never use (see ScriptFont). Registration alone does
    // not re-lay-out text already on screen, so one rebuild follows
    // a successful load — the same whole-tree rebuild a language
    // switch already performs.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (await ScriptFont.ensureLoaded() && mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
    return MaterialApp.router(
      scrollBehavior: const ChainedScrollBehavior(),
      title: AppConstants.companyName,
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: rootMessengerKey,
      theme: AppTheme.light,
      routerConfig: appRouter,
      builder: (context, child) =>
          OfflineBarHost(child: child ?? const SizedBox.shrink()),
      locale: Locale(lang.name),
      supportedLocales: const [
        Locale('en'), Locale('ur'), Locale('ar'), Locale('tr'),
        Locale('id'), Locale('ms'), Locale('bn'), Locale('fr'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}
