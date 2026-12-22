/// The days an invoice is for, read off what was entered on it
/// (owner, 22 Dec): a small tag beside every invoice in Invoices &
/// Receipts — and on the invoice when it opens, and in Costs and
/// vendors — so costing can be added knowing how many days the visa
/// or the tour was for.
///
/// Nothing is invented. The stay comes from the dates entered
/// (hotel check-in/out, flight departure/return, travel dates) or
/// the nights entered on a package/hotel line; the visa days come
/// from the duration entered on the visa line. An invoice that
/// carries none of those gets no tag at all.
library;

import 'models/cms_models.dart';

class InvoiceDaysTag {
  const InvoiceDaysTag(this.label, this.detail, this.days);
  final String label;
  final String detail;
  final int days;
}

const _months = {
  'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
  'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
};

DateTime? _date(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;
  final iso = DateTime.tryParse(s);
  if (iso != null) return DateTime.utc(iso.year, iso.month, iso.day);
  // 5 Jan 2027 / 5 January 2027, the shape serviceDate writes.
  final m = RegExp(r'^(\d{1,2})\s+([A-Za-z]{3,9})\.?\s+(\d{4})$')
      .firstMatch(s);
  if (m != null) {
    final month = _months[m.group(2)!.toLowerCase().substring(0, 3)];
    if (month != null) {
      return DateTime.utc(int.parse(m.group(3)!), month,
          int.parse(m.group(1)!));
    }
  }
  // 05/01/2027 as the desk writes it: day first.
  final d = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$').firstMatch(s);
  if (d != null) {
    final day = int.parse(d.group(1)!), month = int.parse(d.group(2)!);
    if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
      return DateTime.utc(int.parse(d.group(3)!), month, day);
    }
  }
  return null;
}

String _fmt(DateTime d) {
  const names = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${d.day} ${names[d.month - 1]} ${d.year}';
}

/// Days in a duration as entered: "30 days", "28d", "15-day",
/// "2 weeks". A month is not turned into days — its length was
/// never stated.
int? _durationDays(String raw) {
  final s = raw.toLowerCase();
  final weeks = RegExp(r'(\d{1,3})\s*(?:weeks?|wks?)\b').firstMatch(s);
  if (weeks != null) return int.parse(weeks.group(1)!) * 7;
  final days = RegExp(r'(\d{1,3})\s*(?:days?|d)\b').firstMatch(s);
  if (days != null) return int.parse(days.group(1)!);
  return null;
}

bool _isVisa(InvoiceItem i) =>
    i.heading.toLowerCase().contains('visa') ||
    i.details.any((d) => d.label == 'Visa type');

bool _isHotel(InvoiceItem i) => i.heading.toLowerCase().contains('hotel');

bool _isPackage(InvoiceItem i) =>
    i.heading.toLowerCase().contains('package') ||
    i.details.any((d) => d.label == 'Package');

int _nightsOf(InvoiceItem i) {
  for (final d in i.details) {
    if (d.label == 'Nights') {
      final n = int.tryParse(d.value.trim());
      if (n != null && n > 0) return n;
    }
  }
  final m = RegExp(r'(\d{1,3})\s*nights?\b')
      .firstMatch(i.title.toLowerCase());
  return m == null ? 0 : int.parse(m.group(1)!);
}

/// Every day-tag [doc] has earned from its own entered data: the
/// stay first, then the visa when its days differ from the stay.
/// Empty for a receipt, and empty when nothing on the invoice says
/// how many days it was for.
List<InvoiceDaysTag> invoiceDaysTags(InvoiceDoc doc) {
  if (doc.kind == 'receipt') return const [];

  // ── The stay, from the dates entered ──────────────────────────
  final dates = <DateTime>[];
  const dateLabels = {
    'Check-in', 'Check-out', 'Departure', 'Return',
    'Travel date', 'Return date', 'Service date',
  };
  for (final item in doc.items) {
    for (final d in item.details) {
      if (!dateLabels.contains(d.label)) continue;
      final parsed = _date(d.value);
      if (parsed != null) dates.add(parsed);
    }
  }
  // The Umrah travel details kept on the invoice itself.
  for (final kind in ['hotels', 'flights', 'transport']) {
    for (final row in (doc.travel[kind] as List? ?? const [])) {
      if (row is! Map) continue;
      for (final key in ['checkIn', 'checkOut', 'departOn', 'returnOn']) {
        final parsed = _date('${row[key] ?? ''}');
        if (parsed != null) dates.add(parsed);
      }
    }
  }

  int? stayDays;
  String stayDetail = '';
  if (dates.length >= 2) {
    dates.sort();
    final span = dates.last.difference(dates.first).inDays + 1;
    if (span > 1 && span <= 366) {
      stayDays = span;
      stayDetail = 'Stay ${_fmt(dates.first)} to ${_fmt(dates.last)} '
          '— $span days, from the dates entered on this invoice.';
    }
  }
  if (stayDays == null) {
    // No usable date span: the nights entered. A package states
    // the whole stay; hotel lines are its stops, so theirs add up
    // (the same hotel twice is one stay entered twice, counted
    // once). Days are nights + 1, the tour's own counting.
    var nights = 0;
    for (final item in doc.items) {
      if (_isPackage(item)) {
        nights = nights > _nightsOf(item) ? nights : _nightsOf(item);
      }
    }
    if (nights == 0) {
      final seen = <String>{};
      for (final item in doc.items) {
        if (!_isHotel(item)) continue;
        final key = item.title.split(' · ').take(2).join(' · ');
        if (seen.add(key)) nights += _nightsOf(item);
      }
    }
    if (nights > 0 && nights <= 365) {
      stayDays = nights + 1;
      stayDetail = '$nights night${nights == 1 ? '' : 's'} entered '
          'on this invoice — a ${nights + 1}-day stay.';
    }
  }

  // ── The visa, from the duration entered ───────────────────────
  final visaDays = <int>{};
  for (final item in doc.items) {
    if (!_isVisa(item)) continue;
    int? days;
    for (final d in item.details) {
      if (d.label == 'Duration') days = _durationDays(d.value);
    }
    days ??= _durationDays(item.title);
    if (days != null && days > 0 && days <= 366) visaDays.add(days);
  }

  final tags = <InvoiceDaysTag>[];
  if (stayDays != null) {
    tags.add(InvoiceDaysTag('$stayDays-day stay', stayDetail, stayDays));
  }
  for (final days in visaDays.toList()..sort()) {
    if (days == stayDays) continue;
    tags.add(InvoiceDaysTag('$days-day visa',
        'Visa duration entered on this invoice: $days days.', days));
  }
  // One figure said once: a stay that is exactly the visa's length
  // is just "15 days", with both facts in its detail.
  if (tags.length == 1 && stayDays != null && visaDays.contains(stayDays)) {
    return [
      InvoiceDaysTag('$stayDays days',
          '$stayDetail Visa duration entered: $stayDays days.', stayDays),
    ];
  }
  return tags;
}
