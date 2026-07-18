import 'package:url_launcher/url_launcher.dart';

import '../analytics.dart';
import '../constants/app_constants.dart';

/// Opens WhatsApp chat with the company, optionally pre-filled.
/// [source] labels where the CTA was tapped, for GA4 conversion attribution.
Future<void> openWhatsApp({String? message, String? source}) {
  Analytics.whatsappClick(source);
  final url = message == null
      ? AppConstants.whatsappUrl
      : AppConstants.whatsappUrlWithMessage(message);
  return launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
}

Future<void> openExternal(String url) =>
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

/// Rings the office line (same number as WhatsApp).
Future<void> openPhone() {
  Analytics.phoneCall();
  return launchUrl(Uri.parse('tel:+${AppConstants.whatsappNumber}'));
}
