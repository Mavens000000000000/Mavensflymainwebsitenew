// What the price of a hotel stay comes to in the Posting Center: every way
// to charge, in riyals and in rupees, in the one order of rounding of the
// contract of 22 December, and the sentence that goes on the invoice line
// and on the vendor bill, read back by the costing windows.
//
// Every name and figure is made up.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/format.dart';
import 'package:mavensfly/data/hotel_pricing.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart' show ItemDetail;
import 'package:mavensfly/data/models/finance_models.dart';

import 'support/fake_posting_server.dart' show workOut;

const _stay = HotelStay(
    checkIn: '2027-01-10', checkOut: '2027-01-14', rooms: 2, persons: 4);

HotelSum? _sar(HotelRateMode by, num rate,
        {num? roe = 77, HotelStay stay = _stay}) =>
    hotelSum(by, rate, currency: 'SAR', roe: roe, stay: stay);

/// The price of one unit in rupees, the stay in riyals and in rupees,
/// counted in whole paisa: [cents] of the rate, [micro] of the rate of
/// exchange. No fraction is rounded on the way.
(num, num, num) _exactly(int cents, int micro, int qty) {
  const million = 1000000;
  final unit = (cents * micro * 2 + million) ~/ (2 * million);
  return (unit / 100, cents * qty / 100, unit * qty / 100);
}

void main() {
  group('nights', () {
    int nights(String from, String to) =>
        HotelStay(checkIn: from, checkOut: to).nights;
    test('are the days from check-in to check-out', () {
      expect(nights('2027-01-10', '2027-01-14'), 4);
      expect(nights('2027-01-31', '2027-02-01'), 1);
      expect(nights('2026-12-30', '2027-01-02'), 3);
      expect(nights('2028-02-28', '2028-03-01'), 2, reason: 'a leap year');
    });
    test('are 0 on one day, the wrong way round, and while a date is '
        'missing', () {
      expect(nights('2027-01-10', '2027-01-10'), 0);
      expect(nights('2027-01-14', '2027-01-10'), 0);
      expect(nights('2027-01-10', ''), 0);
      expect(nights('', ''), 0);
      expect(nights('10/01/2027', '2027-01-14'), 0);
      expect(const HotelStay(checkIn: '2027-01-14', checkOut: '2027-01-10')
          .backwards, isTrue);
      expect(const HotelStay(checkIn: '2027-01-10', checkOut: '2027-01-10')
          .sameDay, isTrue);
    });
    test('and the counts are read as a row keeps them, or as they are typed',
        () {
      for (final (rooms, guests) in [(2, 4), ('2', '4'), (' 2 ', '4.0')]) {
        final s = HotelStay.of({'checkIn': '2027-01-10',
            'checkOut': '2027-01-14', 'rooms': rooms, 'guests': guests});
        expect((s.rooms, s.persons, s.nights), (2, 4, 4));
      }
      final none = HotelStay.of({'rooms': null, 'guests': '2 adults'});
      expect((none.rooms, none.persons), (0, 0));
    });
  });

  group('the sum', () {
    test('of each way to charge, in riyals: the sentences of the contract',
        () {
      for (final (by, rate, pkr, fx, words) in [
        (HotelRateMode.perRoomNight, 470, 289520, 3760,
            'SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77 = PKR 289,520'),
        (HotelRateMode.perPerson, 470, 579040, 7520,
            'SAR 470 per person × 4 persons × 4 nights = SAR 7,520 at 77 = '
                'PKR 579,040 (2 rooms)'),
        (HotelRateMode.perPersonStay, 470, 144760, 1880,
            'SAR 470 per person for the stay × 4 persons = SAR 1,880 at 77 = '
                'PKR 144,760 (2 rooms, 4 nights)'),
        (HotelRateMode.total, 3760, 289520, 3760,
            'Total for the stay: SAR 3,760 at 77 = PKR 289,520 '
                '(4 nights × 2 rooms, 4 persons)'),
      ]) {
        final s = _sar(by, rate)!;
        expect((s.amountPkr, s.amountFx, s.words), (pkr, fx, words));
      }
    });
    test('in rupees has no rate of exchange in it', () {
      final s = hotelSum(HotelRateMode.perRoomNight, 36190, stay: _stay)!;
      expect(s.words, 'PKR 36,190 × 2 rooms × 4 nights = PKR 289,520');
      expect((s.amountPkr, s.unitPkr, s.foreign), (289520, 36190, false));
    });
    test('rounds the price of one unit first, then takes it so many times',
        () {
      final s = _sar(HotelRateMode.perRoomNight, 470.55, roe: 77.355)!;
      expect((s.unitPkr, s.amountPkr, s.amountFx),
          (36399.4, 291195.2, 3764.4));
      expect(s.words, 'SAR 470.55 × 2 rooms × 4 nights = SAR 3,764.40 at '
          '77.355 = PKR 291,195.20');
      // 45 persons for 14 nights: the paisa of one unit are worth rupees by
      // now. Riyals times the rate would be another figure.
      const big = HotelStay(checkIn: '2027-01-01', checkOut: '2027-01-15',
          rooms: 12, persons: 45);
      final many = _sar(HotelRateMode.perPerson, 33.33, roe: 77.355,
          stay: big)!;
      expect((many.unitPkr, many.amountPkr), (2578.24, 1624291.2));
      expect((many.amountPkr - many.amountFx * 77.355).abs(),
          greaterThan(1));
    });
    test('says 77.50 inside the sentence, as the bills do', () {
      expect(_sar(HotelRateMode.total, 100, roe: 77.5)!.words,
          'Total for the stay: SAR 100 at 77.50 = PKR 7,750 '
          '(4 nights × 2 rooms, 4 persons)');
    });
    test('without the rupees stands behind them in the View window', () {
      expect(_sar(HotelRateMode.perRoomNight, 470)!.wordsInCurrency,
          'SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77');
    });
    test('kept at the rupees it was saved with says those', () {
      final s = _sar(HotelRateMode.total, 3760)!.at(289519.5);
      expect(s.amountPkr, 289519.5);
      expect(s.words, contains('PKR 289,519.50'));
    });
    test('waits while the rate or its rate of exchange is missing', () {
      expect(_sar(HotelRateMode.total, 0), isNull);
      expect(_sar(HotelRateMode.total, 470, roe: null), isNull);
      expect(_sar(HotelRateMode.total, 470, roe: 0), isNull);
    });
    test('is what the contract works out, 4,000 times, and what comes out in '
        'whole paisa', () {
      final dice = Random(20261222);
      const million = 1000000;
      var tied = 0;
      for (var i = 0; i < 4000; i++) {
        final by = HotelRateMode.values[dice.nextInt(4)];
        final riyals = dice.nextBool();
        final cents = 1 + dice.nextInt(500000);
        final micro =
            riyals ? 60 * million + dice.nextInt(30000) * 1000 : million;
        final nights = 1 + dice.nextInt(20);
        final fields = {
          'checkIn': '2027-01-01',
          'checkOut': '2027-01-${'${nights + 1}'.padLeft(2, '0')}',
          'rooms': 1 + dice.nextInt(12),
          'guests': 1 + dice.nextInt(48),
        };
        final price = HotelPrice(basis: by, rate: '${cents / 100}',
            currency: riyals ? 'SAR' : 'PKR',
            roe: riyals ? '${micro / million}' : '');
        final stay = HotelStay.of(fields);
        final ours = hotelSum(by, cents / 100, currency: price.currency,
            roe: riyals ? micro / million : null, stay: stay)!;
        final now = (ours.unitPkr, ours.amountFx, ours.amountPkr);
        final paper = workOut(price, fields);
        expect(now, (paper.unitPkr, paper.amountFx, paper.amountPkr),
            reason: '$price for $fields');
        // Exactly half a paisa is up or down by how a computer keeps the
        // figure; console and server go the same way.
        if (cents * micro % million == million ~/ 2) {
          tied++;
          continue;
        }
        expect(now, _exactly(cents, micro, hotelUnits(by, stay)),
            reason: '$price for $fields');
      }
      expect(tied, lessThan(100));
    });
  });

  test('what is missing is said in the words the server holds a row back with',
      () {
    List<String> of(HotelRateMode by, HotelStay s) => hotelPriceHolds(by, s);
    const none = HotelStay();
    expect(of(HotelRateMode.perRoomNight, none), [
      'Rooms not stated — needed to price per room per night',
      'Dates missing — needed to price per night',
    ]);
    expect(of(HotelRateMode.perPerson, none), [
      'Guests not stated — needed to price per person',
      'Dates missing — needed to price per night',
    ]);
    expect(of(HotelRateMode.perPersonStay, none),
        ['Guests not stated — needed to price per person']);
    expect(of(HotelRateMode.total, none), isEmpty);
    const dayUse = HotelStay(checkIn: '2027-01-10', checkOut: '2027-01-10',
        rooms: 2, persons: 4);
    expect(of(HotelRateMode.perRoomNight, dayUse),
        ['Same-day stay: 0 nights — price it as a total']);
    expect(of(HotelRateMode.perPersonStay, dayUse), isEmpty);
    for (final by in HotelRateMode.values) {
      expect(of(by, _stay), isEmpty);
      expect(hotelUnits(by, _stay), greaterThan(0));
    }
    expect(hotelUnits(HotelRateMode.perRoomNight, dayUse), 0);
  });

  test('the sentence is read back from the vendor bill and worked again on '
      'the invoice line', () {
    for (final (by, rate) in [
      (HotelRateMode.perRoomNight, 400),
      (HotelRateMode.perPerson, 120),
      (HotelRateMode.perPersonStay, 900),
      (HotelRateMode.total, 3200),
    ]) {
      final s = _sar(by, rate)!;
      expect(s.words, isNot(contains(' — ')),
          reason: 'the readers split a bill on that');
      final bill = FinTxn(
        voucher: VoucherType.bill,
        date: DateTime.utc(2027, 1, 10),
        debitAccountId: 'cos_hotels',
        creditAccountId: 'ap',
        amountPkr: s.amountPkr,
        description: 'Cost of invoice MF-INV-1 — Line 1: Sample Tower Makkah '
            '— Test Vendor One — ${s.words}',
        refNo: 'MF-INV-1-COST-1',
      );
      expect(costWorkingWords(bill), s.words);
      expect(hotelEntryOf(bill),
          by == HotelRateMode.total ? isNull : (mode: by, rate: rate));
      // The line of the invoice: its price is the rate in rupees.
      final again = factsAtPrice([
        const ItemDetail('Nights', '4'),
        const ItemDetail('Rooms', '2'),
        const ItemDetail('Guests', '4'),
        ItemDetail('Rate basis', by.label),
        ItemDetail('Calculation', s.words),
      ], s.unitPkr, 'PKR');
      expect(
          again.singleWhere((d) => d.label == 'Calculation').value,
          contains('${by == HotelRateMode.total ? ': ' : '= '}'
              '${moneyPkr(s.amountPkr)}'),
          reason: '${by.name}: never the total taken as the rate');
    }
  });

  group('the price a row carries', () {
    const wire = {
      'basis': 'perRoomNight', 'rate': 470, 'currency': 'SAR', 'roe': 77,
      'roeSource': 'typed', 'roeDate': '2026-12-22',
      'roeReason': 'Agreed with the agent', 'rooms': 2, 'nights': 4,
      'persons': 4, 'qty': 8, 'unitPkr': 36190, 'amountFx': 3760,
      'amountPkr': 289520, 'words': 'SAR 470 × 2 rooms…',
    };
    test('is read as the server sends it', () {
      final p = HotelPricing.fromJson(wire)!;
      expect(p.typed.toJson(), {
        'basis': 'perRoomNight', 'rate': '470', 'currency': 'SAR',
        'roe': '77', 'roeReason': 'Agreed with the agent',
      });
      expect((p.roeSource, p.roeDate), ('typed', '2026-12-22'));
      expect(HotelPricing.fromJson({...wire, 'currency': 'PKR', 'rate': 50000.5,
          'roe': 1, 'basis': 'total'})!.typed.toJson(),
          {'basis': 'total', 'rate': '50000.5', 'currency': 'PKR', 'roe': '',
            'roeReason': 'Agreed with the agent'});
    });
    test('is none from an older server, and for a way to charge nobody '
        'here knows', () {
      expect(HotelPricing.fromJson(null), isNull);
      expect(HotelPricing.fromJson('x'), isNull);
      expect(HotelPricing.fromJson({...wire, 'basis': 'perBed'}), isNull);
      expect(HotelPricing.fromJson({...wire, 'rate': 0}), isNull);
    });
    test('is the same price however it is written', () {
      const a = HotelPrice(basis: HotelRateMode.total, rate: '3760',
          currency: 'SAR', roe: '77');
      expect(a.same(const HotelPrice(basis: HotelRateMode.total,
          rate: '3,760.00', currency: 'SAR', roe: '77.0',
          roeReason: 'x')), isTrue);
      expect(a.same(const HotelPrice(basis: HotelRateMode.total,
          rate: '3760', currency: 'SAR', roe: '78')), isFalse);
      expect(a.same(const HotelPrice(basis: HotelRateMode.perPerson,
          rate: '3760', currency: 'SAR', roe: '77')), isFalse);
      expect(a.same(const HotelPrice(basis: HotelRateMode.total,
          rate: '3760')), isFalse);
      expect(a.same(null), isFalse);
      expect(const HotelPrice(basis: HotelRateMode.total, rate: '5').same(
          const HotelPrice(basis: HotelRateMode.total, rate: '5', roe: '1')),
          isTrue, reason: 'rupees have no rate of exchange');
    });
  });
}
