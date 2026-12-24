/// What the server keeps beside a service that stands on an invoice
/// (functions/invoice-stays.js): the hotel stays in `invoiceStays`, the
/// transfers in `invoiceTransfers`. Hotel check-ins and Transport dispatch
/// say in the same words how a service and its invoice disagree.
///
/// Pure, and read only: the console never writes either map.
library;

import 'package:flutter/foundation.dart' show immutable;

import '../../../data/models/booking_crm.dart';
import '../booking_line_changes.dart';

/// The link of one service to its invoice.
@immutable
class InvoiceLink {
  const InvoiceLink({
    this.invoice = '',
    this.doc = '',
    this.gone = '',
    this.by = '',
    this.kept = '',
    this.twin = '',
    this.says = const {},
  });

  /// The invoice's number, and its document.
  final String invoice, doc;

  /// Why the invoice no longer has this service: `removed`, `cancelled`,
  /// `deleted` or `moved`; '' while it has it.
  final String gone;

  /// `sync` when the server cancelled the service itself.
  final String by;

  /// `desk` or `bill`: why the server left the service standing.
  final String kept;

  /// The service this one is a second record of.
  final String twin;

  /// What the invoice says and the booking does not, by the field names
  /// of booking_line_changes.dart.
  final Map<String, String> says;

  /// The link of the hotel stay [lineId].
  static InvoiceLink? of(ConfirmedBooking b, String lineId) =>
      _read(b.invoiceStays[lineId]);

  /// The link of the transfer [lineId].
  static InvoiceLink? ofTrip(ConfirmedBooking b, String lineId) =>
      _read(b.invoiceTransfers[lineId]);

  /// Never throws: anything that is not the server's map is nothing.
  static InvoiceLink? _read(Object? m) {
    if (m is! Map) return null;
    String text(String key) =>
        switch (m[key]) { final String s => s.trim(), _ => '' };
    final says = m['says'];
    return InvoiceLink(
      invoice: text('invoice'),
      doc: text('doc'),
      gone: text('gone'),
      by: text('by'),
      kept: text('kept'),
      twin: text('twin'),
      says: {
        if (says is Map)
          for (final e in says.entries) '${e.key}': '${e.value ?? ''}'.trim(),
      },
    );
  }

  /// `Taken off invoice MF-INV-…`: which way the service left its invoice.
  String get goneWords => switch (gone) {
        'cancelled' => 'Invoice $invoice was cancelled',
        'deleted' => 'Invoice $invoice was deleted',
        'moved' => 'This sale is on another booking',
        _ => 'Taken off invoice $invoice',
      };

  /// How [line], a service that stands, and its invoice disagree, in the
  /// order of [facts]; '' when they agree.
  String mismatchOf(BookingComponent line, ServiceFacts facts) {
    if (gone.isNotEmpty) return goneWords;
    final said = <String>[];
    for (final MapEntry(key: field, value: word) in facts.words.entries) {
      final value = says[field] ?? '';
      if (value.isEmpty || _agrees(line, facts, field, value)) continue;
      final names =
          field == 'travellers' ? guestNamesIn(value) : const <String>[];
      said.add('${word.toLowerCase()} '
          '${names.length > 2 ? '${names.first} +${names.length - 1} more' : stayFactValue(field, value)}');
    }
    return said.isEmpty ? '' : 'Invoice $invoice now says: ${said.join(' · ')}';
  }

  /// Whether [line] already says what the invoice says about [field].
  static bool _agrees(
      BookingComponent line, ServiceFacts facts, String field, String said) {
    if (field == 'travellers') {
      String names(Object? v) => guestNamesIn(v).join('\n').toLowerCase();
      return names(line.fields[field]) == names(said);
    }
    return sameStayFact(field, facts.read(line, field).toLowerCase(),
        said.toLowerCase());
  }

  /// Why the server left a [noun] (`stay`, `transfer`) standing although
  /// the invoice no longer has it, or null.
  String? keptWords(String noun) => switch (kept) {
        'desk' => 'Staff made this $noun or have worked on it, so it was not '
            'changed by itself. Cancel or correct it on the booking.',
        'bill' => 'A supplier\'s bill for this $noun still stands, so it was '
            'not cancelled by itself. Cancel it on the booking when the '
            'supplier has agreed.',
        _ => null,
      };

  /// Why nobody cancelled the [noun] and it is cancelled all the same; null
  /// when it was not the server.
  String? selfCancelWords(String noun) => by != 'sync'
      ? null
      : twin.isNotEmpty
          ? 'Cancelled by itself, because it was a second record of the '
              'same $noun.'
          : gone == 'moved'
              ? 'Cancelled by itself, because this sale is now on another '
                  'booking. Work on that booking.'
              : 'Cancelled by itself, because the invoice no longer has this '
                  '$noun. If the invoice gets it back, the $noun comes back '
                  'too.';

  /// The reason beside `Cancelled` when the server did it, else ''.
  String selfCancelReason(String noun) => by != 'sync'
      ? ''
      : twin.isNotEmpty
          ? 'A second record of the same $noun'
          : goneWords;
}
