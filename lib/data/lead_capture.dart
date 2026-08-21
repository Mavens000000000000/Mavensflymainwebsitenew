/// Records the enquiries that used to leave no trace.
///
/// Roughly twenty CTAs on this site "submit" by opening WhatsApp with a
/// pre-filled brief and writing nothing down — package pages, city pages,
/// the shortlist, the Umrah estimator, Hajj, visa country pages, flight
/// search, the travel assistant, the phone button. If WhatsApp fails to
/// open, or the visitor closes the tab, or they hesitate at the compose
/// screen, the enquiry never happened as far as the business is
/// concerned: nobody follows it up, no vendor hears about it, and it
/// appears in no report. The intent was plainly there — that is a lead.
///
/// Every record written here lands in `inquiries`, which is the same
/// collection the real forms use, so it flows through the existing CRM
/// pipeline and through the vendor fan-out
/// (functions/request-fanout.js) without any special case.
///
/// ── THE RULES THIS FILE OBEYS ──────────────────────────────────────────
///
/// 1. It can never throw at the caller. A backend outage must not stop
///    someone reaching the business on WhatsApp.
/// 2. It is never awaited before the launch — see the note in
///    external_links.dart on why awaiting first gets the popup blocked.
/// 3. It never blocks, and it never shows the visitor anything. This is
///    bookkeeping; the visitor already got what they came for.
/// 4. It marks what it writes, so nobody mistakes an intent-to-chat for a
///    completed conversation.
library;

import 'dart:async' show unawaited;

import 'package:cloud_firestore/cloud_firestore.dart';

import 'firebase/firebase_bootstrap.dart';
import 'models/cms_models.dart';

abstract final class LeadCapture {
  /// Same message + service inside this window is treated as one lead.
  ///
  /// Double-tapping a CTA, or bouncing back and tapping it again, is one
  /// person asking once. Suppliers get a WhatsApp per request, so a
  /// duplicate here is a duplicate message to a vendor.
  static const _dedupeWindow = Duration(minutes: 10);

  static final Map<String, DateTime> _recent = {};

  /// Files a best-effort lead. Fire and forget.
  static void record({
    String? service,
    String? source,
    String? message,
    String? customerPhone,
    String channel = 'whatsapp',
  }) {
    // Nothing to work with, nothing filed.
    //
    // The bare "WhatsApp Us" button in the header and the floating bubble
    // carry no pre-filled brief and no service — the visitor has not said
    // what they want yet. A row with no name, no number and no question
    // is not a lead: it is a click, the desk cannot act on it, and a CRM
    // full of them buries the enquiries that ARE actionable. Analytics
    // already counts those clicks, which is the right place for them.
    //
    // Everything with a pre-filled brief — which is every service CTA on
    // the site — passes this and is worth someone's time.
    final hasSubstance =
        (message != null && message.trim().length > 12) ||
            (service != null && service.trim().isNotEmpty);
    if (!hasSubstance) return;

    // The synchronous part is kept tiny and the async part detached, so
    // the caller returns to the browser immediately.
    final key = '${service ?? ''}|${source ?? ''}|${message ?? ''}';
    final now = DateTime.now();
    final last = _recent[key];
    if (last != null && now.difference(last) < _dedupeWindow) return;
    _recent[key] = now;
    // Keep the map from growing across a long session.
    if (_recent.length > 40) {
      _recent.removeWhere((_, t) => now.difference(t) > _dedupeWindow);
    }

    unawaited(_write(
      service: service,
      source: source,
      message: message,
      customerPhone: customerPhone,
      channel: channel,
      at: now,
    ));
  }

  static Future<void> _write({
    required String? service,
    required String? source,
    required String? message,
    required String? customerPhone,
    required String channel,
    required DateTime at,
  }) async {
    if (!FirebaseBootstrap.initialized) return;
    try {
      await FirebaseFirestore.instance.collection('inquiries').add({
        'name': '',
        'phone': customerPhone ?? '',
        'email': '',
        'city': '',
        'service': service ?? 'general',
        // Routed from the service the visitor was asking about, instead
        // of no key at all — which the CRM read as `umrah`, so every
        // WhatsApp and phone intent in the business, whatever it was
        // about, landed in one delivery team's queue.
        'dept': (departmentForService(service) ?? kUnroutedDepartment).id,
        'source': source ?? channel,
        'campaign': '',
        // The brief the visitor was about to send. It is the whole
        // content of the enquiry — destination, dates, party size — so it
        // is kept verbatim rather than summarised.
        'message': message ?? '',
        'handled': false,
        // Marks this as an INTENT, not a received conversation. The desk
        // must be able to tell "they opened WhatsApp" from "they wrote to
        // us", or every one of these looks like an unanswered customer.
        'channel': channel,
        'intentOnly': true,
        'createdAt': at.toUtc().toIso8601String(),
      });
    } catch (_) {
      // Deliberately silent. There is no user-facing failure here — the
      // visitor has already been handed to WhatsApp — and a SnackBar
      // about a database would be noise about something they did not ask
      // for. Failures show up as a gap in Admin → Leads, which is the
      // same place the owner would look anyway.
    }
  }
}
