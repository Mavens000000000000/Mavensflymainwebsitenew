import 'dart:convert';
import 'dart:typed_data';

/// Ramadan Umrah Installment Offer — package model, installment math and
/// enrolment-form validation.
///
/// Terms are the owner's, 2026-11-18: 40% advance, the remaining 60% in
/// 6 equal monthly installments; first full Ashra (first 10 days) of
/// Ramadan included; 21-day package.
///
/// The three packages below are TEST packages the owner asked for while
/// the real packages are being prepared (PKR 550,000 each, hotel tier
/// labels only — no hotel names, no dates, no invented claims). They are
/// replaced in ONE place (this file) plus the matching `routes.mjs`
/// manifest entry when the real packages arrive. Do NOT present them as
/// real packages anywhere else.
class RamadanOfferPackage {
  const RamadanOfferPackage({
    required this.id,
    required this.tierName,
    required this.hotelLabel,
    required this.pricePkr,
  });

  /// Stable id, also the value sent to the Apps Script endpoint.
  final String id;

  /// e.g. '3-Star'.
  final String tierName;

  /// Tier label shown on the card — hotel class, NOT a named hotel.
  /// e.g. '3-Star hotels in Makkah & Madinah'.
  final String hotelLabel;

  /// Full package price in PKR (per person).
  final int pricePkr;

  /// 40% advance, integer PKR. Exact for the test packages
  /// (550,000 × 40 / 100 = 220,000).
  int get advancePkr => pricePkr * 40 ~/ 100;

  /// The 60% balance, integer PKR.
  int get balancePkr => pricePkr - advancePkr;

  /// The first five monthly installments. If the balance does not split
  /// evenly, the sixth (final) installment carries the remainder — the
  /// visitor is never over- or under-charged a rupee.
  int get monthlyPkr => balancePkr ~/ 6;

  /// The sixth (final) monthly installment.
  int get lastMonthlyPkr => balancePkr - monthlyPkr * 5;

  /// True when the balance splits into six identical installments.
  bool get hasEvenMonthly => balancePkr % 6 == 0;

  /// The six installment amounts, in order (five equal + final).
  List<int> get installments =>
      List<int>.generate(6, (i) => i < 5 ? monthlyPkr : lastMonthlyPkr);
}

/// TEST packages — see the class doc. Owner replaces these with the real
/// packages before launch.
const List<RamadanOfferPackage> kRamadanOfferPackages = [
  RamadanOfferPackage(
    id: 'ramadan-3-star',
    tierName: '3-Star',
    hotelLabel: '3-Star hotels in Makkah & Madinah',
    pricePkr: 550000,
  ),
  RamadanOfferPackage(
    id: 'ramadan-4-star',
    tierName: '4-Star',
    hotelLabel: '4-Star hotels in Makkah & Madinah',
    pricePkr: 550000,
  ),
  RamadanOfferPackage(
    id: 'ramadan-5-star',
    tierName: '5-Star',
    hotelLabel: '5-Star hotels in Makkah & Madinah',
    pricePkr: 550000,
  ),
];

/// One file the visitor uploads (payment receipt, CNIC, or passport).
/// Serialised to the shape the Apps Script endpoint expects:
/// `{data: base64, mime, name}`.
class RamadanUploadFile {
  const RamadanUploadFile({
    required this.name,
    required this.mime,
    required this.bytes,
  });

  final String name;
  final String mime;
  final Uint8List bytes;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'data': base64Encode(bytes),
    'mime': mime,
    'name': name,
  };
}

/// Strips spaces and dashes from a phone number the visitor typed.
String cleanPhoneInput(String value) =>
    value.replaceAll(RegExp(r'[\s\-()]'), '');

/// Normalises a Pakistani mobile to the `03XXXXXXXXX` form the sheet
/// stores. Accepts `03XXXXXXXXX`, `+92 3XXXXXXXXX` and `923XXXXXXXXX`.
/// Returns the cleaned input unchanged when it does not match either
/// form (validation then rejects it with a helpful message).
String normalizePakistaniMobile(String value) {
  final cleaned = cleanPhoneInput(value);
  if (RegExp(r'^03\d{9}$').hasMatch(cleaned)) return cleaned;
  if (RegExp(r'^\+?92(3\d{9})$').hasMatch(cleaned)) {
    return '0${RegExp(r'^\+?92(3\d{9})$').firstMatch(cleaned)!.group(1)}';
  }
  return cleaned;
}

/// Validates a Pakistani mobile number. Returns null when valid, else a
/// message that names the field, shows the correct format, and says how
/// to fix it.
String? validatePakistaniMobile(String? value) {
  if (value == null || value.trim().isEmpty) {
    return 'Mobile number is required — enter your 11-digit mobile number.';
  }
  final cleaned = cleanPhoneInput(value);
  if (!RegExp(r'^(03\d{9}|\+?923\d{9})$').hasMatch(cleaned)) {
    return 'Mobile number is not a valid Pakistani number — enter 11 '
        'digits starting with 03, e.g. 0321 1234567.';
  }
  return null;
}

/// Validates an email address. Returns null when valid, else a message
/// that names the field, shows the correct format, and says how to fix
/// it.
String? validateEmail(String? value) {
  if (value == null || value.trim().isEmpty) {
    return 'Email is required — enter an email address we can reply to.';
  }
  final email = value.trim();
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
    return 'Email does not look right — enter an address like '
        'name@example.com.';
  }
  return null;
}

/// Validates a required text field. Returns null when valid.
String? validateRequired(String? value, String fieldLabel) {
  if (value == null || value.trim().isEmpty) {
    return '$fieldLabel is required — please fill it in to continue.';
  }
  return null;
}
