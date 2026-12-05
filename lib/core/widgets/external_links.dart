import 'package:url_launcher/url_launcher.dart';

import '../analytics.dart';
import '../constants/app_constants.dart';
import '../utils/app_messenger.dart';
import '../../data/lead_capture.dart';

/// Opens WhatsApp chat with the company, optionally pre-filled.
///
/// [source] labels where the CTA was tapped, for GA4 conversion
/// attribution. [service] names what the visitor is asking about, and is
/// what routes the request to the right vendors and the right desk — pass
/// it wherever the context is known ('umrah', 'visa', 'hotel', 'flight',
/// 'tour', 'hajj', 'transport', 'groupTicket').
///
/// ── WHY THIS ALSO RECORDS A LEAD ───────────────────────────────────────
///
/// Twenty-odd places on this site "submit" by opening WhatsApp with a
/// pre-filled brief and writing nothing down: package pages, city pages,
/// the shortlist, the Umrah estimator, Hajj, visa country pages, flight
/// search, the travel assistant. If the visitor's WhatsApp does not open,
/// or they close the tab before sending, or they simply change their
/// mind at the compose screen, the enquiry never existed. Nobody can
/// follow it up, no vendor hears about it, and it appears in no report.
///
/// The intent was clearly visible from the customer's side, which is
/// exactly what a lead is. So one is filed, and the fan-out in
/// functions/request-fanout.js takes it from there.
///
/// ── ORDER MATTERS ──────────────────────────────────────────────────────
///
/// `launchUrl` FIRST, recording after, and never awaited before the
/// launch. Browsers only permit a popup or an app hand-off while the
/// user-gesture task is still on the stack; awaiting a Firestore write
/// first pushes the launch into a later microtask and Chrome and Safari
/// block it. That would trade a missing record for a broken button, which
/// is a far worse bargain.
Future<void> openWhatsApp({
  String? message,
  String? source,
  String? service,
  String? customerPhone,
}) {
  Analytics.whatsappClick(source);
  final url = message == null
      ? AppConstants.whatsappUrl
      : AppConstants.whatsappUrlWithMessage(message);
  final launch =
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  // Best effort, deliberately not awaited and deliberately incapable of
  // throwing into the caller — a backend that is down must never stop
  // someone reaching the business on WhatsApp.
  LeadCapture.record(
    service: service,
    source: source,
    message: message,
    customerPhone: customerPhone,
  );
  return launch;
}

/// Opens [url] in a new tab / external app and reports whether the
/// browser accepted it. Used to return void, discarding the launch
/// result — a blocked popup read as a dead button (NEW-13, the same
/// silence H-7 fixed for stored-PDF actions). Callers that can show
/// feedback should use [openExternalWithFeedback].
Future<bool> openExternal(String url) async {
  try {
    return await launchUrl(Uri.parse(url),
        mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

/// [openExternal] plus a visible message when the browser refuses —
/// the H-7 pattern (`quotation_pdf_actions.dart`), shared so every
/// tap target says so instead of silently doing nothing. The launch
/// still happens immediately inside the tap gesture; only its own
/// result is awaited.
Future<void> openExternalWithFeedback(String url,
    {String? failureMessage}) async {
  final opened = await openExternal(url);
  if (!opened) {
    showRootSnack(
      failureMessage ??
          'Could not open the link — your browser may have blocked '
              'the new tab. Allow popups for this site and try again.',
      error: true,
    );
  }
}

/// Rings the office line (same number as WhatsApp).
Future<void> openPhone({String? source, String? service}) {
  Analytics.phoneCall();
  // A call is an enquiry too, and the desk has nothing to work from
  // afterwards unless someone happened to answer. Same reasoning as
  // above; same best-effort treatment.
  LeadCapture.record(
    service: service,
    source: source ?? 'phone-call',
    message: 'Called the office line',
    channel: 'phone',
  );
  return launchUrl(
      Uri.parse('tel:+${AppConstants.runtimeWhatsappNumber}'));
}
