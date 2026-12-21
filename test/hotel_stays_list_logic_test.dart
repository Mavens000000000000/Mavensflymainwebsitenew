// The List and the Calendar of Hotel check-ins, without a widget (D17):
// which stays each group holds and in which order, the filters and the
// search, the numbers on the chips, the days of the Calendar, and which
// bookings the List has to read.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/features/admin/ops/ops_model.dart';
import 'package:mavensfly/features/admin/ops/ops_sources.dart'
    show kOpsRangeLookbackDays, rangeKey;
import 'package:mavensfly/features/admin/ops/ops_time.dart';
import 'package:mavensfly/features/admin/ops/stay_list_logic.dart';
import 'package:mavensfly/features/admin/ops/stay_logic.dart';

import 'support/ops_sample_days.dart';

/// Sunday 10 January 2027.
const _today = OpsDay(2027, 1, 10);

var _n = 0;

ConfirmedBooking _b(
  String guest,
  String checkIn,
  String checkOut, {
  String hotel = 'Sample Towers',
  String supplier = '',
  String customer = 'Sample Agency',
  bool agent = true,
  String ref = 'HCN-1',
  ComponentStatus status = ComponentStatus.confirmed,
  BookingStage stage = BookingStage.confirmed,
  Map<String, dynamic> kept = const {},
  String marked = '',
  String leftOn = '',
}) =>
    invoiceBooking(
      'MF-BKG-270101-1000${(10 + _n++)}',
      checkIn: checkIn,
      checkOut: checkOut,
      names: guest,
      hotel: hotel,
      supplier: supplier,
      customer: customer,
      agent: agent,
      ref: ref,
      status: status,
      stage: stage,
      kept: kept,
      ops: marked.isEmpty
          ? null
          : {
              'status': marked,
              'day': checkIn,
              if (leftOn.isNotEmpty) 'leftOn': leftOn,
              'statusAt': '2027-01-10T08:00:00.000Z',
            },
    );

/// One stay of every kind around the day.
List<StayView> _stays() {
  _n = 0;
  return allStays([
    _b('Asma', '2027-01-10', '2027-01-15'), // arrives today
    _b('Bilal', '2027-01-10', '2027-01-12', ref: ''), // … no HCN yet
    _b('Celia', '2027-01-10', '2027-01-13', marked: 'checkedIn'),
    _b('Dawud', '2027-01-10', '2027-01-14', marked: 'noShow'),
    _b('Emaan', '2027-01-10', '2027-01-14', status: ComponentStatus.cancelled),
    _b('Fahad', '2027-01-06', '2027-01-10', marked: 'checkedIn'), // leaves
    _b('Ghazal', '2027-01-05', '2027-01-10', marked: 'checkedOut'),
    _b('Hamza', '2027-01-07', '2027-01-18', marked: 'checkedIn'),
    _b('Imran', '2027-01-11', '2027-01-20'), // tomorrow
    _b('Jamila', '2027-01-30', '2027-02-03'), // across the month end
    _b('Kamran', '2027-02-01', '2027-02-04'),
    _b('Laiba', '2027-01-20', '2027-01-25', status: ComponentStatus.declined),
    _b('Moiz', '2026-12-26', '2026-12-31', marked: 'checkedOut'),
    _b('Nadia', '2026-12-10', '2026-12-26', marked: 'checkedOut'),
    _b('Osman', '2026-12-10', '2026-12-25', marked: 'checkedOut'),
    _b('Parveen', '2026-12-20', '2027-01-08',
        marked: 'leftEarly', leftOn: '2026-12-24'),
    _b('Qasim', '2026-12-26', '2027-01-09',
        marked: 'leftEarly', leftOn: '2027-01-02'),
    _b('Rida', '2026-12-10', '2026-12-20', status: ComponentStatus.cancelled),
    _b('Saad', '2027-01-08', '2027-01-12'), // nobody marked him
  ]);
}

List<String> _names(List<StayView> stays) => [for (final s in stays) s.guest];

List<String> _list(StayQuery q, {List<StayView>? stays}) =>
    _names(staysFor(stays ?? _stays(), q, _today));

StayQuery _q(StayListView view) => StayQuery(view: view);

void main() {
  group('the nine groups', () {
    test('their names, and it opens on Upcoming check-ins', () {
      expect([for (final v in StayListView.values) v.label], [
        'All',
        'Upcoming check-ins',
        'Today\'s check-ins',
        'Currently checked in',
        'Upcoming check-outs',
        'Today\'s check-outs',
        'Completed stays',
        'Cancelled or no-show',
        'Does not match its invoice',
      ]);
      expect(const StayQuery().view, StayListView.upcomingIn);
    });

    test('All: every stay, by check-in', () {
      final all = _list(_q(StayListView.all));
      expect(all, hasLength(19));
      expect(all.take(3), ['Nadia', 'Osman', 'Rida']);
      expect(all.last, 'Kamran');
    });

    test('Upcoming check-ins: after today, not marked, not closed', () {
      expect(_list(const StayQuery()), ['Imran', 'Jamila', 'Kamran']);
    });

    test('Today\'s check-ins, in house and today\'s check-outs are exactly '
        'what the band counts', () {
      for (final (stays, day) in [
        (_stays(), _today),
        (allStays(sampleHotelDay(kHotelNow)), const OpsDay(2026, 12, 8)),
        (const <StayView>[], _today),
      ]) {
        final figures = stayFigures(stays, day: day, todayPk: day);
        int count(StayListView v) => staysFor(stays, _q(v), day).length;
        expect('${count(StayListView.todayIn)}', figures[0].value);
        expect('${count(StayListView.inHouse)}', figures[1].value);
        expect('${count(StayListView.todayOut)}', figures[2].value);
      }
      expect(_list(_q(StayListView.todayIn)),
          ['Bilal', 'Asma', 'Celia', 'Dawud']);
      expect(_list(_q(StayListView.todayOut)), ['Fahad', 'Ghazal']);
    });

    test('Currently checked in: who leaves first comes first', () {
      expect(_list(_q(StayListView.inHouse)), ['Fahad', 'Celia', 'Hamza']);
    });

    test('Upcoming check-outs: after today, reserved, confirmed or in house',
        () {
      expect(_list(_q(StayListView.upcomingOut)), [
        'Bilal', 'Saad', // 12 Jan, by name
        'Celia', 'Asma', 'Hamza', 'Imran', 'Jamila', 'Kamran',
      ]);
    });

    test('Completed: checked out or left early, 15 days back, newest first',
        () {
      // Nadia left on 26 Dec, 15 days ago; Osman on 25 Dec, Parveen on
      // 24 Dec although her booking ran until 8 Jan.
      expect(_list(_q(StayListView.completed)),
          ['Ghazal', 'Qasim', 'Moiz', 'Nadia']);
    });

    test('Cancelled or no-show: 15 days back and everything later', () {
      expect(_list(_q(StayListView.closed)), ['Laiba', 'Dawud', 'Emaan']);
    });

    test('chosen dates open the two closed groups further back', () {
      const dates = (from: OpsDay(2026, 12, 1), to: OpsDay(2026, 12, 31));
      expect(
          _list(const StayQuery(view: StayListView.completed, checkIn: dates)),
          ['Qasim', 'Moiz', 'Nadia', 'Osman', 'Parveen']);
      expect(_list(const StayQuery(view: StayListView.closed, checkIn: dates)),
          ['Rida']);
    });

    test('Does not match its invoice: only what is flagged', () {
      _n = 0;
      final stays = allStays([
        _b('Asma', '2027-01-20', '2027-01-25', kept: {'gone': 'removed'}),
        _b('Bilal', '2027-01-08', '2027-01-12', marked: 'checkedIn', kept: {
          'says': {'checkOut': '2027-01-14'},
        }),
        _b('Celia', '2027-01-20', '2027-01-25'),
        _b('Dawud', '2027-01-20', '2027-01-25',
            status: ComponentStatus.cancelled, kept: {'gone': 'removed'}),
        // Over for more than 15 days: nobody can put it right any more.
        _b('Emaan', '2026-12-20', '2026-12-25',
            marked: 'checkedOut', kept: {'gone': 'removed'}),
      ]);
      expect(_list(_q(StayListView.mismatch), stays: stays),
          ['Bilal', 'Asma']);
      expect(mismatchCount(stays, _today), 2);
      expect(mismatchCount(_stays(), _today), 0);
    });
  });

  group('the numbers on the chips', () {
    test('each is the length of its list, with and without filters', () {
      final stays = _stays();
      for (final q in [
        const StayQuery(),
        const StayQuery(search: 'sample towers'),
        const StayQuery(
            checkIn: (from: OpsDay(2027, 1, 10), to: OpsDay(2027, 1, 10))),
      ]) {
        final counts = stayViewCounts(stays, q, _today);
        expect(counts.keys, StayListView.values);
        for (final v in StayListView.values) {
          expect(counts[v], staysFor(stays, q.copyWith(view: v), _today).length,
              reason: v.label);
        }
      }
    });
  });

  group('filters', () {
    List<StayView> mixed() {
      _n = 0;
      return allStays([
        _b('Asma', '2027-01-20', '2027-01-25',
            hotel: 'Sample Towers', supplier: 'Sample Supplier'),
        _b('Bilal', '2027-01-21', '2027-01-26',
            hotel: 'sample towers',
            supplier: 'Second Supplier',
            customer: 'Second Agency'),
        _b('Celia', '2027-01-30', '2027-02-02',
            hotel: 'Sample Garden',
            customer: 'Celia',
            agent: false,
            stage: BookingStage.onHold),
        _b('Dawud', '2027-02-03', '2027-02-08',
            hotel: 'Sample Garden',
            supplier: 'Sample Supplier',
            customer: 'Omar Sample',
            agent: false),
      ]);
    }

    List<String> by(StayQuery q) => _list(q, stays: mixed());

    test('hotel, whatever the case', () {
      expect(by(const StayQuery(hotel: 'Sample Towers')), ['Asma', 'Bilal']);
      expect(by(const StayQuery(hotel: 'Sample Garden')), ['Celia', 'Dawud']);
    });
    test('vendor', () {
      expect(by(const StayQuery(vendor: 'Sample Supplier')), ['Asma', 'Dawud']);
    });
    test('agent and customer are told apart', () {
      expect(by(const StayQuery(agent: 'Second Agency')), ['Bilal']);
      expect(by(const StayQuery(customer: 'Omar Sample')), ['Dawud']);
      expect(by(const StayQuery(agent: 'Omar Sample')), isEmpty);
      expect(by(const StayQuery(customer: 'Sample Agency')), isEmpty);
    });
    test('booking status', () {
      expect(by(const StayQuery(stage: BookingStage.onHold)), ['Celia']);
    });
    test('check-in and check-out dates, both ends included, across a month '
        'end', () {
      const span = (from: OpsDay(2027, 1, 30), to: OpsDay(2027, 2, 3));
      expect(by(const StayQuery(checkIn: span)), ['Celia', 'Dawud']);
      expect(
          by(const StayQuery(
              checkOut: (from: OpsDay(2027, 1, 26), to: OpsDay(2027, 2, 2)))),
          ['Bilal', 'Celia']);
      expect(
          by(const StayQuery(
              checkIn: span,
              checkOut: (from: OpsDay(2027, 2, 2), to: OpsDay(2027, 2, 2)))),
          ['Celia']);
    });
    test('a stay without a check-out is in no check-out range', () {
      final stays = allStays([_b('Asma', '2027-01-20', '')]);
      expect(
          staysFor(
              stays,
              const StayQuery(
                  checkOut: (from: OpsDay(2027, 1, 1), to: OpsDay(2027, 3, 1))),
              _today),
          isEmpty);
      expect(staysFor(stays, const StayQuery(), _today), hasLength(1));
    });
    test('several at once', () {
      expect(
          by(const StayQuery(
              hotel: 'Sample Garden', vendor: 'Sample Supplier')),
          ['Dawud']);
    });

    test('what counts as a filter, and clearing it', () {
      expect(const StayQuery().hasFilters, isFalse);
      expect(const StayQuery().narrowed, isFalse);
      expect(const StayQuery(search: ' x ').hasFilters, isFalse);
      expect(const StayQuery(search: ' x ').narrowed, isTrue);
      expect(const StayQuery(search: '  ').narrowed, isFalse);
      for (final q in const [
        StayQuery(hotel: 'a'),
        StayQuery(vendor: 'a'),
        StayQuery(agent: 'a'),
        StayQuery(customer: 'a'),
        StayQuery(stage: BookingStage.confirmed),
        StayQuery(checkIn: (from: _today, to: _today)),
        StayQuery(checkOut: (from: _today, to: _today)),
      ]) {
        expect(q.hasFilters, isTrue);
        final clear = q
            .copyWith(view: StayListView.inHouse, search: 'x')
            .cleared;
        expect(clear, const StayQuery(view: StayListView.inHouse));
      }
    });

    test('a chosen value can be taken back', () {
      final q = const StayQuery(stage: BookingStage.onHold)
          .copyWith(checkIn: () => (from: _today, to: _today));
      expect(q.copyWith(stage: () => null, checkIn: () => null),
          const StayQuery());
    });
  });

  group('search', () {
    List<String> find(String words) {
      _n = 0;
      final stays = allStays([
        _b('Adeel Sample\nSana Sample', '2027-01-20', '2027-01-25',
            ref: 'HCN-7781'),
        _b('Bilal Khan', '2027-01-21', '2027-01-26',
            hotel: 'Sample Garden', customer: 'Second Agency', ref: 'QQ-9'),
      ]);
      return _list(StayQuery(search: words), stays: stays);
    }

    test('guest, agent, hotel, booking, invoice and confirmation number, '
        'whatever the case', () {
      expect(find(''), ['Adeel Sample', 'Bilal Khan']);
      for (final (words, who) in [
        ('adeel', 'Adeel Sample'),
        ('SANA SAMPLE', 'Adeel Sample'), // the second guest too
        ('second agency', 'Bilal Khan'),
        ('garden', 'Bilal Khan'),
        ('MF-BKG-270101-100010', 'Adeel Sample'),
        ('mf-inv-270101-100011', 'Bilal Khan'),
        ('hcn-7781', 'Adeel Sample'),
        ('  bilal   garden ', 'Bilal Khan'), // words in any place
      ]) {
        expect(find(words), [who], reason: words);
      }
      expect(find('nobody'), isEmpty);
      expect(find('bilal towers'), isEmpty);
    });
  });

  group('what the filters offer', () {
    test('each name once, in order, and only names that are there', () {
      _n = 0;
      final o = stayFilterOptions(allStays([
        _b('Asma', '2027-01-20', '2027-01-25', hotel: 'Sample Towers'),
        _b('Bilal', '2027-01-20', '2027-01-25', hotel: 'SAMPLE TOWERS'),
        _b('Celia', '2027-01-20', '2027-01-25',
            hotel: 'garden inn', supplier: 'Sample Supplier'),
        _b('Dawud', '2027-01-20', '2027-01-25',
            hotel: 'Elite', customer: 'Omar Sample', agent: false),
      ]));
      expect(o.hotels, ['Elite', 'garden inn', 'Sample Towers']);
      expect(o.vendors, ['Sample Supplier']);
      expect(o.agents, ['Sample Agency']);
      expect(o.customers, ['Omar Sample']);
      final none = stayFilterOptions(const []);
      expect([none.hotels, none.vendors, none.agents, none.customers],
          everyElement(isEmpty));
    });
  });

  group('the Calendar', () {
    test('each day counts what the band counts for it', () {
      final stays = _stays();
      const from = OpsDay(2026, 12, 28), to = OpsDay(2027, 2, 7);
      final counts = stayDayCounts(stays, from, to);
      for (var d = from; d <= to; d = d.addDays(1)) {
        final f = stayFigures(stays, day: d, todayPk: _today);
        final c = counts[d];
        expect('${c?.arriving ?? 0}', f[0].value, reason: d.iso);
        expect('${c?.leaving ?? 0}', f[2].value, reason: d.iso);
        if (c != null) expect(c.arriving + c.leaving, greaterThan(0));
      }
      expect(counts[_today], (arriving: 4, leaving: 2));
      expect(counts[const OpsDay(2027, 1, 28)], isNull);
    });
    test('nothing outside the days asked for', () {
      final counts = stayDayCounts(_stays(), _today, _today);
      expect(counts.keys, [_today]);
    });
  });

  group('which bookings the List reads', () {
    final board = rangeKey(_today, _today);

    test('the same 15 days as the board', () {
      expect(kStayRecentDays, kOpsRangeLookbackDays);
    });

    test('no dates, or dates from yesterday on: the board\'s own listener',
        () {
      expect(listRangeKey(const StayQuery(), _today), board);
      expect(
          listRangeKey(
              StayQuery(
                  checkIn: (from: _today.addDays(-1), to: _today.addDays(40))),
              _today),
          board);
      expect(
          listRangeKey(
              const StayQuery(
                  view: StayListView.completed, hotel: 'x', search: 'y'),
              _today),
          board);
    });

    test('older dates: their own range, 15 days before to 60 days after', () {
      expect(
          listRangeKey(
              const StayQuery(
                  checkIn: (from: OpsDay(2026, 11, 1), to: OpsDay(2026, 11, 30))),
              _today),
          '2026-10-17|2027-01-29');
      // Both dates chosen: from the earlier first day to the later last.
      expect(
          listRangeKey(
              const StayQuery(
                checkIn: (from: OpsDay(2026, 11, 1), to: OpsDay(2026, 11, 2)),
                checkOut: (from: OpsDay(2026, 11, 5), to: OpsDay(2026, 12, 2)),
              ),
              _today),
          '2026-10-17|2027-01-31');
      expect(
          listRangeKey(
              StayQuery(checkOut: (from: _today.addDays(-2), to: _today)),
              _today),
          '2026-12-24|2027-03-11');
    });
  });
}
