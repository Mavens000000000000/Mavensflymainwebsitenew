/// The Booking CRM after it moved onto the shared table.
///
/// ── THE RISK THIS MIGRATION CARRIED ────────────────────────────────────
///
/// The old list had its own `_matches`, which walked every component of
/// every booking for a PNR, a hotel confirmation number, a visa number,
/// a supplier name — whatever the customer reads down the phone. The
/// shared table searches column text. Swapping one for the other would
/// have quietly dropped all of that, and nobody would have found out
/// until a desk could not look up a booking by its PNR with the
/// customer on the line.
///
/// So the haystack rides along as a hidden, searchable column, and
/// these tests are the reason to believe it.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_booking_crm.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';

final _now = DateTime.utc(2026, 8, 23, 9);

ConfirmedBooking _booking({
  String number = 'MF-BKG-260823-0001',
  String customer = 'Ayesha Khan',
  String phone = '+923001234567',
  List<BookingComponent> components = const [],
  DateTime? travelStart,
  String assignedTo = '',
}) =>
    ConfirmedBooking(
      number: number,
      customerName: customer,
      phone: phone,
      components: components,
      travelStartAt: travelStart,
      assignedTo: assignedTo,
    );

BookingComponent _flight({
  String supplierRef = '',
  String supplierName = '',
  Map<String, dynamic> fields = const {},
}) =>
    BookingComponent(
      id: 'c1',
      kind: 'flight',
      supplierRef: supplierRef,
      supplierName: supplierName,
      fields: fields,
    );

List<ConfirmedBooking> _search(List<ConfirmedBooking> rows, String q) =>
    appTableFilter(rows, bookingCrmColumns(_now, const <InvoiceDoc>[]), q);

void main() {
  group('the deep search survived the move to the shared table', () {
    final withPnr = _booking(
      number: 'MF-BKG-260823-0001',
      customer: 'Ayesha Khan',
      components: [_flight(supplierRef: 'XK7QP2', supplierName: 'Serene')],
    );
    final other = _booking(
      number: 'MF-BKG-260823-0002',
      customer: 'Bilal Ahmed',
      components: [_flight(supplierRef: 'ZZ11ZZ')],
    );
    final rows = [withPnr, other];

    test('a PNR still finds its booking', () {
      // The one the desk types with the customer on the phone.
      expect(_search(rows, 'XK7QP2').single.number, withPnr.number);
    });

    test('and it is case-insensitive, because nobody types a PNR in caps',
        () {
      expect(_search(rows, 'xk7qp2').single.number, withPnr.number);
    });

    test('a supplier name finds it too', () {
      expect(_search(rows, 'serene').single.number, withPnr.number);
    });

    test('a service field value finds it — the visa number, the hotel '
        'confirmation, whatever the spec called it', () {
      final hotel = _booking(
        number: 'MF-BKG-260823-0003',
        customer: 'Cehan Malik',
        components: [
          _flight(fields: const {'confirmationNo': 'SW-88213'}),
        ],
      );
      expect(_search([...rows, hotel], 'sw-88213').single.number,
          hotel.number);
    });

    test('the booking number and the customer still work', () {
      expect(_search(rows, 'ayesha').single.number, withPnr.number);
      expect(_search(rows, '0002').single.number, other.number);
    });
  });

  group('the search index is an index, not a column', () {
    test('it is hidden by default, so it never renders as a column', () {
      final deep = bookingCrmColumns(_now, const [])
          .firstWhere((c) => c.id == '_deep');
      expect(deep.hiddenByDefault, isTrue);
    });

    test('and therefore never reaches an export', () {
      // Export takes the VISIBLE columns. A cell holding every PNR and
      // supplier reference concatenated is not something to hand
      // somebody in a spreadsheet.
      final cols = bookingCrmColumns(_now, const []);
      final visible = [for (final c in cols) if (!c.hiddenByDefault) c];
      expect([for (final c in visible) c.id], isNot(contains('_deep')));

      final csv = appTableCsvRows(visible, [
        _booking(components: [_flight(supplierRef: 'XK7QP2')]),
      ]);
      expect(csv.single.join(' '), isNot(contains('XK7QP2')));
    });
  });

  group('columns that would sort wrongly as text do not', () {
    test('"days to travel" sorts by the number, and no-date sorts last',
        () {
      // 9 before 45 before 120; as text it would be 120, 45, 9. And a
      // booking with no travel date is not imminent, so it goes last
      // rather than first.
      final soon = _booking(
          number: 'soon', travelStart: _now.add(const Duration(days: 9)));
      final later = _booking(
          number: 'later', travelStart: _now.add(const Duration(days: 45)));
      final latest = _booking(
          number: 'latest', travelStart: _now.add(const Duration(days: 120)));
      final undated = _booking(number: 'undated');

      final col = bookingCrmColumns(_now, const [])
          .firstWhere((c) => c.id == 'days');
      final sorted =
          appTableSort([undated, latest, soon, later], col, true);
      expect([for (final b in sorted) b.number],
          ['soon', 'later', 'latest', 'undated']);
    });

    test('every numeric column declares a sortKey', () {
      // A numeric column sorted by its rendered text is the defect
      // this catches generically, rather than one column at a time.
      for (final c in bookingCrmColumns(_now, const [])) {
        if (!c.numeric) continue;
        expect(c.sortKey, isNotNull,
            reason: '${c.id} is numeric and would sort as text');
      }
    });
  });

  group('what the operator sees without opening anything', () {
    test('a clean booking reports no problems', () {
      expect(bookingProblems(_booking(), _now), isEmpty);
    });

    test('an unconfirmed supplier is named in words, not a colour', () {
      final b = _booking(components: [_flight()]);
      final problems = bookingProblems(b, _now);
      // Whatever the exact wording, it must not be silent — a row that
      // is merely red makes the operator open it to find out why.
      expect(problems.join(' '), contains('awaiting supplier'));
    });

    test('a ticket limit is said before everything else', () {
      // The list is cut at the end where its cell is too small, and the
      // limit stood last: the one thing that loses the seats.
      final b = _booking(components: [
        _flight(),
        BookingComponent(
          id: 'c2',
          kind: 'flight',
          status: ComponentStatus.confirmed,
          deadlines: [
            BookingDeadline(
                kind: DeadlineKind.ticketing,
                at: _now.add(const Duration(hours: 20))),
          ],
        ),
      ]);
      expect(bookingProblems(b, _now), [
        'Ticketing time limit due',
        '1 awaiting supplier confirmation',
        'confirmed with no reference',
      ]);
    });
  });

  test('the columns are stable and unique — visibility is remembered by '
      'id', () {
    final ids = [for (final c in bookingCrmColumns(_now, const [])) c.id];
    expect(ids.toSet().length, ids.length, reason: 'duplicate column id');
    for (final id in ids) {
      expect(id, isNotEmpty);
    }
  });
}
