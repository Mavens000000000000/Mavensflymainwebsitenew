import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'core/constants/app_constants.dart';
import 'core/debug_flags.dart';
import 'core/i18n/app_lang.dart';
import 'core/routing/app_router.dart';
import 'core/theme/app_theme.dart';
import 'data/firebase/firebase_bootstrap.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Freeze ?layer=0 diagnostic switches before the router rewrites the URL.
  captureDebugFlags(Uri.base);
  // Clean URLs on web (no /#/ prefix) — matters for SEO and shared links.
  usePathUrlStrategy();
  // Connects to Firebase when configured; sample-data mode otherwise.
  // HARD TIMEOUT: the Firebase JS SDK is fetched from gstatic.com at
  // runtime — on networks where that stalls, an unbounded await kept
  // the site on a blank white canvas forever. Better to open in
  // sample-data mode than to never open.
  try {
    await FirebaseBootstrap.ensureInitialized()
        .timeout(const Duration(seconds: 8));
  } catch (_) {
    // Offline / blocked backend — storefront still works on samples.
  }
  runApp(const ProviderScope(child: MavensFlyApp()));
}

class MavensFlyApp extends ConsumerWidget {
  const MavensFlyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    return MaterialApp.router(
      title: AppConstants.companyName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: appRouter,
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
