/// The console's side of the lead desk: five routes of the server, one answer
/// each, in plain words when it says no. The server decides; nothing here
/// changes a lead by itself.
library;

import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';
import 'firebase/firebase_bootstrap.dart';
import 'lead_desk_models.dart';
import 'lead_ownership.dart' show LeadOwnershipFailure;
import 'lead_rules.dart';
import 'server_status.dart';

/// So many leads go in one request; the console sends the next when the
/// answer is there.
const kGiveAtOnce = 50;

abstract class LeadDeskApi {
  Future<LeadDesk> desk();

  /// At most [kGiveAtOnce] leads. [share]: dealt out over several people.
  Future<GiveResult> give(
    List<LeadGift> leads, {
    String why = '',
    bool share = false,
  });

  /// A colleague goes away, or is back ([until] null).
  Future<void> away(String email, {DateTime? from, DateTime? until});

  /// Saves the sentences; [seen] is `LeadRules.updatedAt` of the screen.
  Future<LeadRules> saveRules(Map<String, Object?> doc, {required String seen});

  Future<LeadFigures> figures({
    required DateTime from,
    required DateTime to,
    String by = 'to', // to | service | source | campaign
  });
}

class HttpLeadDeskApi implements LeadDeskApi {
  const HttpLeadDeskApi();

  Future<Map<String, dynamic>> _ask(
    String path, {
    Map<String, String>? query,
    Map<String, Object?>? body,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const LeadOwnershipFailure('Sign in again.');
    final token = await user.getIdToken() ?? '';
    final uri = Uri.parse(
      '$kApiBase/admin/leads/desk$path',
    ).replace(queryParameters: query);
    final headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
    http.Response r;
    try {
      r =
          await (body == null
                  ? http.get(uri, headers: headers)
                  : http.post(uri, headers: headers, body: json.encode(body)))
              .timeout(const Duration(seconds: 60));
    } catch (_) {
      noteServerUnreachable();
      throw const LeadOwnershipFailure(
        'Could not reach the server. Check your connection and try again.',
      );
    }
    Map<String, dynamic> map = const {};
    try {
      final decoded = json.decode(r.body);
      if (decoded is Map) map = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    if (r.statusCode == 200 && map['ok'] == true) return map;
    final said = '${map['error'] ?? ''}';
    noteGatewayStatus(r.statusCode);
    throw LeadOwnershipFailure(switch (r.statusCode) {
      401 => 'Sign in again.',
      404 => 'This needs the latest server. Ask for the API to be deployed.',
      400 || 403 || 409 when said.isNotEmpty => said,
      _ => 'That did not work. Try again.',
    });
  }

  @override
  Future<LeadDesk> desk() async => LeadDesk(await _ask(''));

  @override
  Future<GiveResult> give(
    List<LeadGift> leads, {
    String why = '',
    bool share = false,
  }) async => GiveResult.fromMap(
    await _ask(
      '/give',
      body: {
        'leads': [
          for (final l in leads)
            {
              'collection': l.collection,
              'id': l.id,
              'seen': l.seen,
              'to': l.to,
            },
        ],
        'why': why,
        'share': share,
      },
    ),
  );

  @override
  Future<void> away(String email, {DateTime? from, DateTime? until}) => _ask(
    '/away',
    body: {
      'email': email,
      if (until == null) 'back': true,
      'from': ?from?.toUtc().toIso8601String(),
      'until': ?until?.toUtc().toIso8601String(),
    },
  );

  @override
  Future<LeadRules> saveRules(
    Map<String, Object?> doc, {
    required String seen,
  }) async {
    final m = await _ask('/rules', body: {'seen': seen, 'doc': doc});
    return LeadRules.fromMap(Map<String, dynamic>.from(m['rules'] as Map));
  }

  @override
  Future<LeadFigures> figures({
    required DateTime from,
    required DateTime to,
    String by = 'to',
  }) async => LeadFigures(
    await _ask(
      '/figures',
      query: {
        'from': from.toUtc().toIso8601String(),
        'to': to.toUtc().toIso8601String(),
        'by': by,
      },
    ),
  );
}

final leadDeskApiProvider = Provider<LeadDeskApi>(
  (ref) => const HttpLeadDeskApi(),
);

/// The board. Loaded when a page shows it, again every two minutes while the
/// page is in front, and by `ref.invalidate(leadDeskProvider)` after an action
/// of one's own (the old figures stay until the new ones are there).
final leadDeskProvider = StreamProvider.autoDispose<LeadDesk>((ref) async* {
  final api = ref.watch(leadDeskApiProvider);
  yield await api.desk();
  await for (final _ in Stream<void>.periodic(const Duration(minutes: 2))) {
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) continue;
    try {
      yield await api.desk();
    } on LeadOwnershipFailure {
      // The last figures stay; the next round asks again.
    }
  }
});

/// settings/leadAssign, heard live: every staff login may read it. Missing is
/// everything off.
final leadRulesProvider = StreamProvider<LeadRules>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const LeadRules());
  return FirebaseFirestore.instance
      .doc('settings/leadAssign')
      .snapshots()
      .map((s) => LeadRules.fromMap(s.data()));
});
