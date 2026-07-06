import 'package:url_launcher/url_launcher.dart';

import '../constants/app_constants.dart';

/// Opens WhatsApp chat with the company, optionally pre-filled.
Future<void> openWhatsApp({String? message}) {
  final url = message == null
      ? AppConstants.whatsappUrl
      : AppConstants.whatsappUrlWithMessage(message);
  return launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
}

Future<void> openExternal(String url) =>
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

/// Rings the office line (same number as WhatsApp).
Future<void> openPhone() =>
    launchUrl(Uri.parse('tel:+${AppConstants.whatsappNumber}'));
