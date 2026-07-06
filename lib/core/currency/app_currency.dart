import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/firebase/firebase_bootstrap.dart';

/// Display currencies. PKR is the business/base currency; everything else
/// is an indicative conversion using admin-set rates (settings/currency).
enum AppCurrency {
  pkr('PKR', 'PKR'),
  usd('USD', r'$'),
  sar('SAR', 'SAR'),
  gbp('GBP', '£'),
  aed('AED', 'AED');

  const AppCurrency(this.code, this.symbol);
  final String code;
  final String symbol;
}

/// Fallback rates (PKR per 1 unit) until the admin sets real ones.
const _defaultRates = <String, double>{
  'usd': 280.0,
  'sar': 74.5,
  'gbp': 356.0,
  'aed': 76.3,
};

class CurrencyNotifier extends Notifier<AppCurrency> {
  @override
  AppCurrency build() => AppCurrency.pkr;

  void set(AppCurrency currency) => state = currency;
}

final currencyProvider =
    NotifierProvider<CurrencyNotifier, AppCurrency>(CurrencyNotifier.new);

/// Admin-editable conversion rates, merged over defaults.
final currencyRatesProvider = StreamProvider<Map<String, double>>((ref) {
  if (!FirebaseBootstrap.initialized) {
    return Stream.value(_defaultRates);
  }
  return FirebaseFirestore.instance
      .doc('settings/currency')
      .snapshots()
      .map((doc) {
    final data = doc.data() ?? const {};
    return {
      for (final e in _defaultRates.entries)
        e.key: (data[e.key] as num?)?.toDouble() ?? e.value,
    };
  });
});

double convertFromPkr(
    int amountPkr, AppCurrency currency, Map<String, double> rates) {
  if (currency == AppCurrency.pkr) return amountPkr.toDouble();
  final rate = rates[currency.name] ?? _defaultRates[currency.name] ?? 1;
  return amountPkr / rate;
}
