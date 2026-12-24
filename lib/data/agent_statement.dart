/// An agent's or customer's statement for a selling desk, served by the
/// API (`functions/agent-statement.js`): invoices, receipts, refunds
/// and the balance. No cost, vendor or profit is in it.
library;

import 'server_status.dart';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';
import 'payment_rows.dart' show PaymentTag;

class StatementAccount {
  const StatementAccount(
      {required this.id,
      required this.name,
      required this.type,
      this.phone = '',
      this.email = '',
      this.address = '',
      this.subHead = ''});

  factory StatementAccount.fromMap(Map<String, dynamic> m) => StatementAccount(
      id: '${m['id'] ?? ''}',
      name: '${m['name'] ?? ''}',
      type: '${m['type'] ?? 'customer'}',
      phone: '${m['phone'] ?? ''}',
      email: '${m['email'] ?? ''}',
      address: '${m['address'] ?? ''}',
      subHead: '${m['subHead'] ?? ''}');

  /// The Chart of Accounts sub-head the account is filed under.
  final String subHead;
  final String id;
  final String name;
  final String type;
  final String phone;
  final String email;
  final String address;

  String get label =>
      '$name · ${type == 'agent' ? 'Travel agent' : 'Customer'}';
}

class AgentStatementLine {
  const AgentStatementLine(
      {required this.date,
      required this.type,
      required this.ref,
      this.service = '',
      this.services = const [],
      this.details = const [],
      this.parts = const [],
      this.partOf = 0,
      required this.debit,
      required this.credit,
      required this.balance});

  /// A server from before 23 Dec 2026 sends no parts, and a line for each
  /// invoice of a payment: those lines are shown as they come.
  factory AgentStatementLine.fromMap(Map<String, dynamic> m) =>
      AgentStatementLine(
          date: '${m['date'] ?? ''}',
          type: '${m['type'] ?? ''}',
          ref: '${m['ref'] ?? ''}',
          service: '${m['service'] ?? ''}',
          services: [
            for (final v in (m['services'] as List? ?? const [])) '$v',
          ],
          details: [
            for (final d in (m['details'] as List? ?? const [])) '$d',
          ],
          parts: [
            for (final p in (m['parts'] as List? ?? const []))
              if (p is Map)
                (
                  number: '${p['invoice'] ?? ''}',
                  amountPkr: (p['amount'] as num?) ?? 0,
                ),
          ],
          partOf: (m['partOf'] as num?) ?? 0,
          debit: (m['debit'] as num?) ?? 0,
          credit: (m['credit'] as num?) ?? 0,
          balance: (m['balance'] as num?) ?? 0);

  /// `yyyy-MM-dd`.
  final String date;

  /// Invoice, Receipt, Refund or Adjustment.
  final String type;
  final String ref;

  /// The department the entry was posted under, or empty.
  final String service;

  /// The services of a payment that was for more than one of them; [service]
  /// is then ''.
  final List<String> services;

  /// What the entry is for: each service with its traveller, passport,
  /// sector and dates; a receipt's invoice and method.
  final List<String> details;

  /// Money received: the invoices it went on and how much each took, '' for
  /// what stays on the account. One payment is one line, however many invoices
  /// it was shared over.
  final List<PaymentTag> parts;

  /// The whole payment, where the statement of one service has only the part
  /// of it that is of that service; 0 when the line is all of it.
  final num partOf;

  /// [details] without what [parts] and [partOf] say.
  List<String> get otherDetails => parts.isEmpty
      ? details
      : [
          for (final d in details)
            if (!_saidByParts.hasMatch(d)) d,
        ];
  static final _saidByParts = RegExp(
      r'^(?:One payment for |Against invoice |On account(?::|$)|'
      r'Part of a payment of )');
  final num debit;
  final num credit;
  final num balance;
}

class AgentStatement {
  const AgentStatement(
      {required this.account,
      required this.opening,
      required this.invoiced,
      required this.received,
      required this.balance,
      required this.lines,
      required this.aging,
      this.services = const []});

  factory AgentStatement.fromMap(Map<String, dynamic> m) => AgentStatement(
        account: StatementAccount.fromMap(
            Map<String, dynamic>.from(m['account'] as Map? ?? const {})),
        opening: (m['opening'] as num?) ?? 0,
        invoiced: (m['invoiced'] as num?) ?? 0,
        received: (m['received'] as num?) ?? 0,
        balance: (m['balance'] as num?) ?? 0,
        lines: [
          for (final l in (m['lines'] as List? ?? const []))
            if (l is Map)
              AgentStatementLine.fromMap(Map<String, dynamic>.from(l)),
        ],
        aging: [
          for (final a in (m['aging'] as List? ?? const [0, 0, 0, 0]))
            (a as num),
        ],
        services: [
          for (final v in (m['services'] as List? ?? const [])) '$v',
        ],
      );

  final StatementAccount account;
  final num opening;
  final num invoiced;
  final num received;

  /// What the account owes; negative when we owe them.
  final num balance;
  final List<AgentStatementLine> lines;

  /// Outstanding by age: 0–30, 31–60, 61–90, over 90 days.
  final List<num> aging;

  /// The services this account has entries under.
  final List<String> services;
}

class AgentStatementFailure implements Exception {
  const AgentStatementFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class AgentStatementApi {
  Future<List<StatementAccount>> accounts();
  Future<AgentStatement> statement(String partyId,
      {String from = '', String to = '', String service = ''});
}

class HttpAgentStatementApi implements AgentStatementApi {
  const HttpAgentStatementApi();

  Future<Map<String, dynamic>> _get(String path,
      [Map<String, String>? query]) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const AgentStatementFailure('Sign in again.');
    final token = await user.getIdToken() ?? '';
    http.Response r;
    try {
      r = await http
          .get(Uri.parse('$kApiBase$path').replace(queryParameters: query),
              headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(minutes: 5)); // a long statement gets time
    } catch (_) {
      noteServerUnreachable();
      throw const AgentStatementFailure(
          'Could not reach the server. Check your connection and try '
          'again.');
    }
    Map<String, dynamic> map = const {};
    try {
      final decoded = json.decode(r.body);
      if (decoded is Map) map = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    if (r.statusCode == 200 && map['ok'] == true) return map;
    noteGatewayStatus(r.statusCode);
    throw AgentStatementFailure(switch (r.statusCode) {
      401 => 'Sign in again.',
      403 => 'Your account cannot open statements. Ask the CEO office '
          'for the permission to view invoices.',
      404 => 'This account is not available to you. You can open the '
          'accounts your department has invoiced.',
      _ => 'That did not work. Try again.',
    });
  }

  @override
  Future<List<StatementAccount>> accounts() async {
    final m = await _get('/admin/statement-accounts');
    return [
      for (final a in (m['accounts'] as List? ?? const []))
        if (a is Map) StatementAccount.fromMap(Map<String, dynamic>.from(a)),
    ];
  }

  @override
  Future<AgentStatement> statement(String partyId,
      {String from = '', String to = '', String service = ''}) async {
    final m = await _get('/admin/agent-statement', {
      'party': partyId,
      if (from.isNotEmpty) 'from': from,
      if (to.isNotEmpty) 'to': to,
      if (service.isNotEmpty) 'service': service,
    });
    return AgentStatement.fromMap(m);
  }
}

final agentStatementApiProvider =
    Provider<AgentStatementApi>((ref) => const HttpAgentStatementApi());
