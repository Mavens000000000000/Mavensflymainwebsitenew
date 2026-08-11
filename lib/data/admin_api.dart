/// The staff-only bridge to the backend API's admin routes.
///
/// The browser never holds the sheet token or the Gateway URL: the
/// signed-in admin's Firebase ID token rides in the Authorization
/// header, the server verifies it against the staff list, and the
/// server performs the Gateway call with its own credentials. See
/// server/app.js (/admin/gateway) for the whitelist.
library;

import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';

/// Calls one whitelisted Gateway action through the API. Throws with a
/// readable message on any failure — callers surface it in a snackbar.
Future<Map<String, dynamic>> adminGateway(Map<String, dynamic> body) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) {
    throw Exception('Sign in as staff first.');
  }
  final idToken = await user.getIdToken();
  final r = await http
      .post(
        Uri.parse('$kApiBase/admin/gateway'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $idToken',
        },
        body: json.encode(body),
      )
      .timeout(const Duration(seconds: 45));
  dynamic decoded;
  try {
    decoded = json.decode(r.body);
  } catch (_) {
    throw Exception('API answered ${r.statusCode} with no JSON.');
  }
  if (r.statusCode != 200 || decoded is! Map || decoded['ok'] != true) {
    final why = decoded is Map ? decoded['error'] : null;
    throw Exception(why?.toString() ?? 'API error ${r.statusCode}');
  }
  return Map<String, dynamic>.from(decoded);
}

/// Service key → the tab name on the vendor sheet, matching
/// functions/sheet-model.js. (ASCII on purpose — these are lookup keys
/// for the API, not rendered copy.)
const Map<String, String> kServiceTabNames = {
  'hotel': 'Hotels',
  'flight': 'Air Tickets',
  'transport': 'Transport',
  'umrah': 'Umrah',
  'hajj': 'Hajj',
  'visa': 'Visas',
  'tour': 'Tours',
  'groupTicket': 'Group Tickets',
};
