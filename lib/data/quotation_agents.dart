/// The travel agents a quotation can be made out to, served by the API:
/// the accounts themselves are closed to the selling desks.
library;

import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';

class QuotationAgent {
  const QuotationAgent({
    required this.name,
    this.phone = '',
    this.email = '',
    this.id = '',
    this.code = '',
    this.company = '',
    this.city = '',
    this.salesAgent = '',
    this.balancePkr,
    this.invoices = 0,
    this.lastInvoice = '',
  });

  factory QuotationAgent.fromMap(Map<String, dynamic> m) => QuotationAgent(
      name: '${m['name'] ?? ''}',
      phone: '${m['phone'] ?? ''}',
      email: '${m['email'] ?? ''}',
      id: '${m['id'] ?? ''}',
      code: '${m['code'] ?? ''}',
      company: '${m['company'] ?? ''}',
      city: '${m['city'] ?? ''}',
      salesAgent: '${m['salesAgent'] ?? ''}',
      balancePkr: (m['balancePkr'] as num?)?.toInt(),
      invoices: (m['invoices'] as num?)?.toInt() ?? 0,
      lastInvoice: '${m['lastInvoice'] ?? ''}');

  final String name;
  final String phone;
  final String email;

  /// The agent's account in the ledger.
  final String id;
  final String code;
  final String company;
  final String city;

  /// The salesperson (staff email) the CEO linked to this account.
  final String salesAgent;

  /// What the agent owes, or null when this login may not open the
  /// agent's statement.
  final int? balancePkr;
  final int invoices;
  final String lastInvoice;

  /// Code, company and city, whichever are known and say something
  /// the name does not.
  String get identity => [
        if (code.isNotEmpty) code,
        if (company.isNotEmpty && company.toLowerCase() != name.toLowerCase())
          company,
        if (city.isNotEmpty) city,
      ].join(', ');

  /// The balance and the invoicing history in a line, '' when this
  /// login is not shown them.
  String get history {
    final b = balancePkr;
    if (b == null) return '';
    String n(int v) => v.toString().replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
    return [
      b > 0
          ? 'Owes PKR ${n(b)}'
          : b < 0
              ? 'In credit PKR ${n(-b)}'
              : 'Nothing outstanding',
      invoices == 0
          ? 'no invoices yet'
          : '$invoices invoice${invoices == 1 ? '' : 's'}, last $lastInvoice',
    ].join(', ');
  }
}

/// The agents whose name, code, company or phone contains [typed], best
/// match first. Nothing for an empty box, and nothing once the name is
/// exactly one agent's.
List<QuotationAgent> matchingAgents(List<QuotationAgent> agents, String typed,
    {int max = 6}) {
  final q = typed.trim().toLowerCase();
  if (q.isEmpty) return const [];
  final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
  final hits = [
    for (final a in agents)
      if (a.name.toLowerCase().contains(q) ||
          a.code.toLowerCase().contains(q) ||
          a.company.toLowerCase().contains(q) ||
          (digits.length >= 3 &&
              a.phone.replaceAll(RegExp(r'[^0-9]'), '').contains(digits)))
        a,
  ];
  if (hits.length == 1 && hits.single.name.toLowerCase() == q) return const [];
  hits.sort((a, b) {
    final as = a.name.toLowerCase().startsWith(q) ? 0 : 1;
    final bs = b.name.toLowerCase().startsWith(q) ? 0 : 1;
    return as != bs ? as - bs : a.name.compareTo(b.name);
  });
  return hits.take(max).toList();
}

/// Every agent account. Throws when the server cannot be asked.
Future<List<QuotationAgent>> fetchQuotationAgents(
    {String path = 'quotation-agents'}) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw StateError('not signed in');
  final r = await http.get(Uri.parse('$kApiBase/admin/$path'),
      headers: {
        'Authorization': 'Bearer ${await user.getIdToken() ?? ''}'
      }).timeout(const Duration(seconds: 30));
  final m = json.decode(r.body);
  if (r.statusCode != 200 || m is! Map || m['ok'] != true) {
    throw StateError('agents ${r.statusCode}');
  }
  return [
    for (final a in (m['agents'] as List? ?? const []))
      if (a is Map) QuotationAgent.fromMap(Map<String, dynamic>.from(a)),
  ];
}

/// Opens a travel agent account from a quotation or invoice. Returns
/// the account (the existing one when the name or phone is already
/// held). Throws [StateError] with the reason in plain words.
Future<QuotationAgent> createQuotationAgent(
    {required String name,
    String phone = '',
    String email = '',
    String city = '',
    String company = '',
    String cnic = '',
    String path = 'quotation-agents'}) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw StateError('You are signed out.');
  http.Response r;
  try {
    r = await http
        .post(Uri.parse('$kApiBase/admin/$path'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${await user.getIdToken() ?? ''}'
            },
            body: json.encode({
              'name': name,
              'phone': phone,
              'email': email,
              'city': city,
              'company': company,
              'cnic': cnic
            }))
        .timeout(const Duration(seconds: 20));
  } catch (_) {
    throw StateError('The server could not be reached. Try again.');
  }
  Object? m;
  try {
    m = json.decode(r.body);
  } catch (_) {}
  if (r.statusCode != 200 || m is! Map || m['agent'] is! Map) {
    throw StateError(m is Map && m['error'] != null
        ? '${m['error']}'
        : 'The account could not be opened (${r.statusCode}).');
  }
  return QuotationAgent.fromMap(Map<String, dynamic>.from(m['agent'] as Map));
}

/// Every customer account, for the desk that is selling.
Future<List<QuotationAgent>> fetchQuickCustomers() =>
    fetchQuotationAgents(path: 'quick-customers');

/// Opens a customer account from a quotation or invoice.
Future<QuotationAgent> createQuickCustomer(
        {required String name,
        String phone = '',
        String email = '',
        String city = '',
        String company = ''}) =>
    createQuotationAgent(
        name: name,
        phone: phone,
        email: email,
        city: city,
        cnic: company,
        path: 'quick-customers');
