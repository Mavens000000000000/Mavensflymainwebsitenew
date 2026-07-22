import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'firebase/firebase_bootstrap.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Live ticketing engine — settings + connectors.
///
/// Everything is admin-controlled from Settings → Live Ticketing
/// (settings/ticketing): partner toggles, affiliate/referral IDs and the
/// Travelpayouts credentials that switch the Wego-network LIVE price
/// feed on. No code changes needed when the owner's accounts arrive.
/// ─────────────────────────────────────────────────────────────────────────

class TicketingSettings {
  const TicketingSettings({
    this.wegoEnabled = true,
    this.sastaticketEnabled = true,
    this.metaEnabled = true,
    this.wegoRef = '',
    this.sastaticketRef = '',
    this.bookingAff = '',
    this.agodaCid = '',
    this.tpToken = '',
    this.tpMarker = '',
  });

  /// Partner deep-link connectors on/off.
  final bool wegoEnabled;
  final bool sastaticketEnabled;

  /// The extra metasearch rail (Google Flights, Skyscanner, Kayak…).
  final bool metaEnabled;

  /// Affiliate / referral IDs appended to partner links once the
  /// owner's partner accounts are approved.
  final String wegoRef;
  final String sastaticketRef;

  /// Hotel-partner affiliate IDs (Booking.com aid / Agoda cid).
  final String bookingAff;
  final String agodaCid;

  /// Travelpayouts (Wego/Aviasales network) data-API credentials —
  /// setting the token turns on LIVE fares inside the search panel.
  final String tpToken;
  final String tpMarker;

  factory TicketingSettings.fromMap(Map<String, dynamic>? m) =>
      TicketingSettings(
        wegoEnabled: m?['wegoEnabled'] as bool? ?? true,
        sastaticketEnabled: m?['sastaticketEnabled'] as bool? ?? true,
        metaEnabled: m?['metaEnabled'] as bool? ?? true,
        wegoRef: (m?['wegoRef'] as String? ?? '').trim(),
        sastaticketRef: (m?['sastaticketRef'] as String? ?? '').trim(),
        bookingAff: (m?['bookingAff'] as String? ?? '').trim(),
        agodaCid: (m?['agodaCid'] as String? ?? '').trim(),
        tpToken: (m?['tpToken'] as String? ?? '').trim(),
        tpMarker: (m?['tpMarker'] as String? ?? '').trim(),
      );
}

final ticketingSettingsRawProvider =
    StreamProvider<Map<String, dynamic>?>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(null);
  return FirebaseFirestore.instance
      .doc('settings/ticketing')
      .snapshots()
      .map((d) => d.data());
});

final ticketingSettingsProvider = Provider<TicketingSettings>((ref) =>
    TicketingSettings.fromMap(
        ref.watch(ticketingSettingsRawProvider).value));

/// One live fare returned by a price API connector.
class LiveFare {
  const LiveFare({
    required this.airline,
    required this.flightNumber,
    required this.pricePkr,
    required this.departAt,
    required this.bookUrl,
    this.transfers = 0,
  });

  final String airline;
  final String flightNumber;
  final int pricePkr;
  final String departAt; // ISO timestamp from the API
  final String bookUrl;
  final int transfers;
}

/// Travelpayouts `prices_for_dates` connector (the Wego/Aviasales
/// affiliate network's data API). Returns [] quietly on any failure —
/// deep-link connectors always remain as the fallback, so the search
/// never breaks when the API is slow, blocked or not yet configured.
Future<List<LiveFare>> fetchLiveFares({
  required String origin,
  required String destination,
  required String departDate, // yyyy-MM-dd
  String? returnDate,
  required TicketingSettings settings,
}) async {
  if (settings.tpToken.isEmpty) return const [];
  try {
    final params = {
      'origin': origin,
      'destination': destination,
      'departure_at': departDate,
      'return_at': ?returnDate,
      'currency': 'pkr',
      'sorting': 'price',
      'limit': '5',
      'one_way': returnDate == null ? 'true' : 'false',
      'token': settings.tpToken,
    };
    // In the browser the API must be reached same-origin: nginx on
    // mavensflytravel.com proxies /api/tp/ → api.travelpayouts.com
    // (the API sends no CORS headers, so a direct call is blocked).
    // Native apps call the API host directly — no CORS there.
    final uri = kIsWeb
        ? Uri.parse(
                '${Uri.base.origin}/api/tp/aviasales/v3/prices_for_dates')
            .replace(queryParameters: params)
        : Uri.https(
            'api.travelpayouts.com',
            '/aviasales/v3/prices_for_dates',
            params,
          );
    final res =
        await http.get(uri).timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) return const [];
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final data = body['data'] as List? ?? const [];
    return [
      for (final f in data)
        if (f is Map)
          LiveFare(
            airline: '${f['airline'] ?? ''}',
            flightNumber: '${f['flight_number'] ?? ''}',
            pricePkr: (f['price'] as num?)?.toInt() ?? 0,
            departAt: '${f['departure_at'] ?? ''}',
            transfers: (f['transfers'] as num?)?.toInt() ?? 0,
            bookUrl: 'https://www.aviasales.com${f['link'] ?? ''}'
                '${settings.tpMarker.isEmpty ? '' : '&marker=${settings.tpMarker}'}',
          ),
    ].where((f) => f.pricePkr > 0).toList(growable: false);
  } catch (_) {
    return const [];
  }
}
