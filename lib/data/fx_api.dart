/// Currencies and the daily rate of exchange, as the API server holds
/// them (functions/fx.js). One list, one daily rate, for every screen.
library;

import '../core/utils/format.dart';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';

/// A rate of exchange as typed: its value, or why it is not one. Read
/// as the server reads it (functions/fx.js rateMicro): a comma only
/// groups thousands ("1,234.5"); "77,5" is refused, never read as 775;
/// so is "77 5" (review RV-INV-2): spaces are trimmed only at the ends;
/// at most six decimal places; above 0.
({double? value, String? error}) parseRateInput(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return (value: null, error: null);
  if (RegExp(r'\s').hasMatch(s)) {
    return (
      value: null,
      error: 'Write the rate without spaces, e.g. 77.5 (77 5 is not read as '
          'a rate).'
    );
  }
  if (s.contains(',')) {
    if (!RegExp(r'^\d{1,3}(,\d{3})+(\.\d+)?$').hasMatch(s)) {
      return (
        value: null,
        error: 'Write the rate with a full stop for the decimals, e.g. 77.5 '
            '(77,5 is not read as a rate).'
      );
    }
    s = s.replaceAll(',', '');
  }
  if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(s)) {
    return (value: null, error: 'Write the rate as a number, e.g. 77 or 77.5.');
  }
  if (RegExp(r'\.\d{7,}$').hasMatch(s)) {
    return (
      value: null,
      error: 'Write the rate with at most six decimal places, e.g. 75.123457.'
    );
  }
  if (s.split('.').first.length > 9) {
    return (value: null, error: 'That rate is too large.');
  }
  final v = double.tryParse(s) ?? 0;
  if (v <= 0) {
    return (value: null, error: 'The rate must be a number above 0, e.g. 77.5.');
  }
  return (value: v, error: null);
}

/// Rupees from a foreign amount at [rate] (PKR per 1 unit), held to
/// two places — the ledger figure. Null when either side is unusable.
num? fxToPkr(num? fx, num? rate) =>
    fx == null || rate == null || fx <= 0 || rate <= 0
        ? null
        : money2(fx * rate);

/// The foreign amount a rupee figure comes to at [rate]: PKR 250,000
/// at 77 is SAR 3,246.75. Rounded to the currency's [decimals], so
/// converting back lands within a rupee of the rupees typed.
num? fxFromPkr(num? pkr, num? rate, {int decimals = 2}) {
  if (pkr == null || rate == null || pkr <= 0 || rate <= 0) return null;
  final f = decimals <= 0 ? 1 : (decimals == 1 ? 10 : 100);
  return (pkr / rate * f).round() / f;
}

/// How a foreign amount is written into its box: no trailing zeros.
String fxAmountText(num v) =>
    v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(2);

/// A rate as people write it: 77, 77.5, 278.5 — never "77.0".
String fxRateText(num r) => r == r.roundToDouble() ? '${r.round()}' : '$r';

/// Whether a typed [rate] needs a reason on record. Only a rate that
/// truly differs from the daily one does: the daily rate itself, and
/// a rate typed when there is no daily rate to differ from, post
/// without one. While the daily rate is still loading (or failed to
/// load) the reason box must still be SHOWN — the server may yet
/// find a different daily rate — so that case answers true for
/// showing the field, and the server has the last word.
bool fxRateNeedsReason({
  required double? rate,
  required bool stampLoaded,
  required bool stampMissing,
  required double stampValue,
}) {
  if (rate == null || rate <= 0) return false;
  if (!stampLoaded) return true;
  if (stampMissing) return false;
  return rate != stampValue;
}

/// The Pakistan day of [at] (yyyy-mm-dd): the day the server stamps a
/// rate for and posts an entry on, wherever the browser is.
String pkDayOf(DateTime at) =>
    at.toUtc().add(const Duration(hours: 5)).toIso8601String().substring(0, 10);

class FxFailure implements Exception {
  const FxFailure(this.message,
      {this.missingRate = false, this.unanswered = false});
  final String message;
  final bool missingRate;

  /// The server was not reached, or did not answer: whether it did the
  /// work is unknown, so the same request may be sent again as it was.
  final bool unanswered;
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
      throw const FxFailure('Could not reach the server. Try again.',
          unanswered: true);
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
  ///
  /// [pressKey] names one press of the button. Sent again with the same
  /// key (the answer was lost on its way back and the button was pressed
  /// once more), the server answers with the first receipt and posts
  /// nothing twice.
  Future<Map<String, dynamic>> settle(String invoiceId,
          {required num receivedFx,
          required String method,
          String rate = '',
          String reason = '',
          String accountId = '',
          String date = '',
          String pressKey = ''}) =>
      _call('/admin/fx/settle', body: {
        if (accountId.isNotEmpty) 'accountId': accountId,
        if (date.isNotEmpty) 'date': date,
        if (pressKey.isNotEmpty) 'pressKey': pressKey,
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
