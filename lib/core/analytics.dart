import 'package:firebase_analytics/firebase_analytics.dart';

import '../data/firebase/firebase_bootstrap.dart';
import 'pixel/meta_pixel.dart';

/// Thin, crash-proof wrapper over Firebase Analytics (Google Analytics 4).
///
/// No-ops when Firebase isn't initialized (e.g. the app running on built-in
/// sample data) and swallows any error, so instrumenting a UI action can never
/// take the storefront down. Event names follow GA4 conventions where one
/// exists (`generate_lead`); the rest are custom conversion events you can mark
/// as "key events" in GA4 → Admin → Events.
abstract final class Analytics {
  static void _log(String name, [Map<String, Object>? params]) {
    if (!FirebaseBootstrap.initialized) return;
    try {
      FirebaseAnalytics.instance.logEvent(name: name, parameters: params);
    } catch (_) {
      // Analytics must never throw into the UI.
    }
  }

  /// A visitor tapped a WhatsApp CTA. [source] = where it was tapped
  /// (e.g. 'package', 'footer', 'contact').
  ///
  /// Mirrored to the Meta Pixel as the standard `Contact` event when a
  /// pixel is configured — the conversions Meta ads optimise toward.
  static void whatsappClick([String? source]) {
    _log('whatsapp_click', {'source': ?source});
    metaPixelTrack('Contact', {'content_name': ?source});
  }

  /// A visitor tapped a call button.
  static void phoneCall() {
    _log('phone_call');
    metaPixelTrack('Contact', {'content_name': 'phone'});
  }

  /// A visitor submitted an inquiry/lead form. [form] = which form.
  /// Mirrored as Meta's standard `Lead` event.
  static void inquirySubmit([String? form]) {
    _log('generate_lead', {'form': ?form});
    metaPixelTrack('Lead', {'content_name': ?form});
  }

  /// A visitor completed a booking submission. [package] = booked package id.
  static void bookingSubmit([String? package]) =>
      _log('booking_submit', {'package': ?package});

  /// A visitor added a package to the comparison shortlist. Worth its own
  /// event: which packages get compared against each other says more
  /// about the catalogue than which get viewed.
  static void shortlistAdd(String package) =>
      _log('shortlist_add', {'package': package});

  /// A visitor opened the side-by-side comparison.
  static void shortlistCompare() => _log('shortlist_compare');

  /// A visitor sent an estimator result to the desk. The departure city
  /// is the useful dimension here: it says which routes people are
  /// actually pricing, which is not the same as which pages they read.
  static void estimatorSend(String city) =>
      _log('estimator_send', {'city': city});
}
