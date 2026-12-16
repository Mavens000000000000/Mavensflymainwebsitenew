/// Currencies and the daily rate of exchange, as the API server holds
/// them (functions/fx.js). One list, one daily rate, for every screen.
library;

import '../core/utils/format.dart';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';

class FxFailure implements Exception {
  const FxFailure(this.message, {this.missingRate = false});
  final String message;
  final bool missingRate;
  @override
  String toString() => message;
}

class FxCurrency {
  const FxCurrency(this.code, this.name, this.symbol, this.decimals,
      {this.active = true, this.reporting = true});
  factory FxCurrency.fromMap(Map<String, dynamic> m) => FxCurrency(
      '${m['code'] ?? ''}', '${m['name'] ?? ''}', '${m['symbol'] ?? ''}',
      (m['decimals'] as num?)?.toInt() ?? 0,
      active: m['active'] != false, reporting: m['reporting'] != false);
  final String code;
  final String name;
  final String symbol;
  final int decimals;
  final bool active;
  final bool reporting;
}

/// One saved daily rate, or one rate in force.
class FxRate {
  const FxRate(this.m);
  final Map<String, dynamic> m;
  String _s(String k) => '${m[k] ?? ''}';
  String get currency => _s('currency');
  String get from => _s('from');
  String get to => _s('to');
  String get rate => _s('rate');
  String get date => _s('date');
  String get source => _s('source');
  String get remarks => _s('remarks');
  String get status => _s('status');
  String get createdBy => _s('createdByName');
  String get createdAt => _s('createdAt');
  String get updatedBy => _s('updatedByName');
  String get updatedAt => _s('updatedAt');
  List<Map<String, dynamic>> get history => [
        for (final h in (m['history'] as List? ?? const []))
          Map<String, dynamic>.from(h as Map)
      ];
}

/// The rate a transaction is stamped with.
class FxStamp {
  const FxStamp({
    this.currency = 'PKR',
    this.rate = '1',
    this.source = 'base',
    this.rateDate = '',
    this.missing = false,
    this.message = '',
    this.canManage = false,
    this.canOverride = false,
  });
  final String currency;
  final String rate;

  /// base, daily, standing or override.
  final String source;
  final String rateDate;
  final bool missing;
  final String message;
  final bool canManage;
  final bool canOverride;
  double get value => double.tryParse(rate) ?? 0;
}

class FxOverview {
  const FxOverview({
    this.date = '',
    this.currencies = const [],
    this.current = const [],
    this.missing = const [],
    this.rates = const [],
    this.overrides = const [],
    this.canManage = false,
  });
  final String date;
  final List<FxCurrency> currencies;
  final List<FxRate> current;
  final List<String> missing;
  final List<FxRate> rates;
  final List<Map<String, dynamic>> overrides;
  final bool canManage;
}

class FxApi {
  const FxApi();

  Future<Map<String, dynamic>> _call(String path,
      {Map<String, String>? query, Object? body}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const FxFailure('Sign in again.');
    final token = await user.getIdToken() ?? '';
    final uri = Uri.parse('$kApiBase$path').replace(queryParameters: query);
    http.Response r;
    try {
      r = await (body == null
              ? http.get(uri, headers: {'Authorization': 'Bearer $token'})
              : http.post(uri,
                  headers: {
                    'Content-Type': 'application/json',
                    'Authorization': 'Bearer $token',
                  },
                  body: json.encode(body)))
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      throw const FxFailure('Could not reach the server. Try again.');
    }
    var map = const <String, dynamic>{};
    try {
      map = Map<String, dynamic>.from(json.decode(r.body) as Map);
    } catch (_) {}
    if (r.statusCode == 200 && map['ok'] == true) return map;
    final said = '${map['error'] ?? ''}';
    throw FxFailure(
        said.isNotEmpty
            ? said
            : r.statusCode == 401
                ? 'Sign in again.'
                : 'That did not work. Try again.',
        missingRate: map['missingRate'] == true);
  }

  static List<Map<String, dynamic>> _l(Object? v) => [
        for (final x in (v as List? ?? const []))
          Map<String, dynamic>.from(x as Map)
      ];

  Future<FxOverview> overview() async {
    final m = await _call('/admin/fx/overview');
    return FxOverview(
      date: '${m['date'] ?? ''}',
      currencies: [for (final c in _l(m['currencies'])) FxCurrency.fromMap(c)],
      current: [for (final r in _l(m['current'])) FxRate(r)],
      missing: [for (final x in (m['missing'] as List? ?? const [])) '$x'],
      rates: [for (final r in _l(m['rates'])) FxRate(r)],
      overrides: _l(m['overrides']),
      canManage: (m['can'] as Map?)?['manage'] == true,
    );
  }

  /// The rate a transaction in [currency] on [date] (yyyy-mm-dd, today
  /// when empty) would use. Never throws for a missing rate.
  Future<FxStamp> rate(String currency, {String date = ''}) async {
    if (currency == 'PKR') return const FxStamp();
    final m = await _call('/admin/fx/rate', query: {
      'currency': currency,
      if (date.isNotEmpty) 'date': date,
    });
    final can = (m['can'] as Map?) ?? const {};
    return FxStamp(
      currency: currency,
      rate: '${m['fxRate'] ?? ''}',
      source: '${m['rateSource'] ?? ''}',
      rateDate: '${m['rateDate'] ?? ''}',
      missing: m['missing'] == true,
      message: '${m['error'] ?? ''}',
      canManage: can['manage'] == true,
      canOverride: can['override'] == true,
    );
  }

  /// Stamps a document: the daily rate, or [rate] typed over it with
  /// its [reason] (refused for a login that may not override).
  Future<FxStamp> apply(String currency,
      {String date = '',
      String rate = '',
      String reason = '',
      String document = ''}) async {
    if (currency == 'PKR') return const FxStamp();
    final m = await _call('/admin/fx/apply', body: {
      'currency': currency,
      if (date.isNotEmpty) 'date': date,
      if (rate.isNotEmpty) 'rate': rate,
      if (reason.isNotEmpty) 'reason': reason,
      'document': document,
    });
    return FxStamp(
        currency: currency,
        rate: '${m['fxRate'] ?? ''}',
        source: '${m['rateSource'] ?? ''}',
        rateDate: '${m['rateDate'] ?? ''}');
  }

  /// A payment received in a foreign invoice's own currency. The
  /// server clears the receivable at the invoice's rate and posts the
  /// exchange gain or loss against today's.
  Future<Map<String, dynamic>> settle(String invoiceId,
          {required num receivedFx,
          required String method,
          String rate = '',
          String reason = '',
          String accountId = '',
          String date = ''}) =>
      _call('/admin/fx/settle', body: {
        if (accountId.isNotEmpty) 'accountId': accountId,
        if (date.isNotEmpty) 'date': date,
        'invoiceId': invoiceId,
        'receivedFx': money2(receivedFx),
        'method': method,
        if (rate.isNotEmpty) 'rate': rate,
        if (reason.isNotEmpty) 'reason': reason,
      });

  /// Everything recorded in a foreign currency between two days.
  Future<Map<String, dynamic>> report({String from = '', String to = ''}) =>
      _call('/admin/fx/report', query: {
        if (from.isNotEmpty) 'from': from,
        if (to.isNotEmpty) 'to': to,
      });

  Future<void> saveRate(
          {required String date,
          required String from,
          required String to,
          required String rate,
          String remarks = '',
          bool withdraw = false}) =>
      _call('/admin/fx/rates', body: {
        'date': date,
        'from': from,
        'to': to,
        'rate': rate,
        'remarks': remarks,
        if (withdraw) 'withdraw': true,
      });

  Future<void> saveCurrency(FxCurrency c) =>
      _call('/admin/fx/currencies', body: {
        'code': c.code,
        'name': c.name,
        'symbol': c.symbol,
        'decimals': c.decimals,
        'active': c.active,
        'reporting': c.reporting,
      });
}

final fxApiProvider = Provider<FxApi>((_) => const FxApi());

/// The currencies switched on, for every currency picker.
final fxCurrenciesProvider = FutureProvider<List<FxCurrency>>((ref) async {
  try {
    return [
      for (final c in (await ref.read(fxApiProvider).overview()).currencies)
        if (c.active) c
    ];
  } catch (_) {
    return const [
      FxCurrency('PKR', 'Pakistani Rupee', 'Rs', 0),
      FxCurrency('SAR', 'Saudi Riyal', 'SAR', 2),
      FxCurrency('USD', 'US Dollar', r'$', 2),
    ];
  }
});
