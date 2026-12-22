// The prices in the posting window (owner, 22 December: "I chose SAR at the
// top, and every row still asks for rupees"): one currency and one rate of
// exchange at the top, every row typed in it with the rupees under it, and
// a hotel stay worked out with its own rooms, nights and guests. The server
// behind it works the same prices out by itself.
//
// Every guest, hotel, account and price is made up.
import 'dart:async';

import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/format.dart' show money2;
import 'package:mavensfly/data/hotel_pricing.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/widgets/posting_price_block.dart'
    show LastHotelBasis;

import 'support/fake_posting_server.dart';
import 'support/posting_desk.dart';

/// [n] stays of two rooms, four nights and four guests, with no price yet.
List<PostingRow> _stays(int n) => [
      for (var i = 1; i <= n; i++)
        hotelRow('$i', 'Traveller $i', agent: 'AG1'),
    ];

String _total(PostingDesk d) => d.say('post-total')!;

/// The five stays of the approved picture: one ready, one whose rooms
/// nobody wrote, one sold as a total in rupees, one with a price from the
/// day the riyal stood at 76, and one whose dates are the wrong way round.
List<PostingRow> _picture() => [
      hotelRow('2', 'Traveller One', agent: 'AG1'),
      hotelRow('3', 'Traveller Two', agent: 'AG1', checkIn: '2027-01-14',
          checkOut: '2027-01-20', rooms: 0, guests: 2),
      hotelRow('4', 'Traveller Three', agent: 'AG1', checkIn: '2027-01-14',
          checkOut: '2027-01-17', rooms: 1, guests: 2),
      hotelRow('5', 'Traveller Four', agent: 'AG1',
          price: sar(470, roe: '76')),
      hotelRow('6', 'Traveller Five', agent: 'AG1', checkIn: '2027-01-14',
          checkOut: '2027-01-10', rooms: 1, guests: 2,
          errors: const ['Check-out is before check-in.']),
    ];

extension on PostingDesk {
  /// What the clerk of that picture does with them.
  Future<void> fillPicture() async {
    await header(basis: 'Per room per night', rate: 470, cost: 400);
    await tap('post-apply-all');
    await tap('post-ask-priced-no');
    await tap('post-sum-basis-4');
    await press('Total for the stay');
    await tap('post-rate-switch-4');
    await text('post-rate-4', '50000');
    await text('post-cost-4', '');
    await tap('post-vendor-4');
    await press('No vendor yet');
  }
}

void main() {
  group('the top of the window', () {
    testWidgets('opens in rupees and for a total, and says so', (t) async {
      final d = await PostingDesk.open(t, _stays(2));
      await d.post();
      expect(d.label('post-rate-all'), 'Rate per row (PKR)');
      expect(d.label('post-cost-all'), 'Cost per row (PKR)');
      expect(d.say('post-apply-words'), 'This rate is copied into every row '
          'below. Write the figure for one row, not the whole bill.');
      expect(d.has('post-rate-roe'), isFalse, reason: 'rupees have no ROE');
      expect(d.label('post-rate-1'), 'Rate (PKR)');
      expect(d.has('post-rate-switch-1'), isFalse,
          reason: 'nothing to switch to while the top is in rupees');
      expect(d.say('post-currency'), 'PKR');
    });

    testWidgets('names the amount after how it is charged, and says what one '
        'is in rupees; the cost is charged as the rate until somebody says '
        'otherwise', (t) async {
      final d = await PostingDesk.open(t, _stays(1));
      await d.post();
      await d.choose('post-rate-currency', 'SAR');
      await d.choose('post-cost-currency', 'SAR');
      expect(d.box('post-rate-roe'), '77', reason: "today's Daily ROE");
      expect(d.say('post-rate-roe-note'),
          "1 SAR = PKR 77 (today's Daily ROE).");
      await d.text('post-rate-all', '470');
      for (final (basis, unit) in [
        ('Per room per night', 'per room per night'),
        ('Per person per night', 'per person per night'),
        ('Per person for the stay', 'per person for the stay'),
        ('Total for the stay', 'per row'),
      ]) {
        await d.choose('post-rate-basis', basis);
        expect(d.label('post-rate-all'), 'Rate $unit (SAR)');
        expect(d.label('post-cost-all'), 'Cost $unit (SAR)');
        expect(d.say('post-rate-unit'), '= PKR 36,190 $unit');
      }
      await d.choose('post-cost-basis', 'Per person for the stay');
      await d.choose('post-rate-basis', 'Per room per night');
      expect(d.label('post-cost-all'), 'Cost per person for the stay (SAR)');
      expect(d.say('post-apply-words'), 'This rate is copied into every row '
          "below and worked out with each row's rooms, nights and guests.");
    });

    // As on the invoice form (screens 1 of the review of 22 December): by
    // hand SAR 400 x 2 rooms x 4 nights = SAR 3,200, at 77 = PKR 246,400.
    testWidgets('keeps a cost that was typed as it was typed when the way '
        'the rate is charged is chosen after it', (t) async {
      final d = await PostingDesk.open(t, _stays(1));
      await d.post();
      await d.choose('post-rate-basis', 'Per room per night');
      await d.header(cost: 400);
      expect(d.label('post-cost-all'), 'Cost per room per night (SAR)');
      await d.choose('post-rate-basis', 'Per person per night');
      expect(d.label('post-rate-all'), 'Rate per person per night (PKR)');
      expect(d.label('post-cost-all'), 'Cost per room per night (SAR)');
      await d.header(rate: 150);
      await d.tap('post-apply-all');
      final sent = await d.confirm();
      expect(sent.costs, {'1': (vendorId: 'V1', costPkr: 246400)});
      // SAR 150 x 4 persons x 4 nights = SAR 2,400, at 77.
      expect(sent.rates, {'1': 184800});
    });

    // The full stop of "Rs." was read as the decimal point, and Rs 0.45 was
    // charged (posting-E5 of the audit of 22 December).
    for (final (pasted, box, figure) in [
      ('Rs. 45,000', '45,000', 45000),
      ('Rs.45,000/-', '45,000', 45000),
      ('PKR 45,000', '45,000', 45000),
      ('45,000.50 rupees.', '45,000.50', 45000.5),
    ]) {
      testWidgets('takes "$pasted" as it is pasted from a message', (t) async {
        final d = await PostingDesk.open(t, _stays(2));
        await d.post();
        await d.text('post-rate-all', pasted);
        await d.text('post-cost-all', pasted);
        expect((d.box('post-rate-all'), d.box('post-cost-all')), (box, box));
        await d.text('post-cost-all', '');
        await d.tap('post-apply-all');
        await d.text('post-rate-2', pasted);
        expect(d.box('post-rate-2'), box);
        expect((await d.confirm()).rates, {'1': figure, '2': figure});
      });
    }

    testWidgets('remembers on this computer how a price was charged last',
        (t) async {
      final d = await PostingDesk.open(t, _stays(1));
      expect(LastHotelBasis.read(), HotelRateMode.total);
      await d.post();
      await d.choose('post-rate-basis', 'Per person per night');
      await d.press('Cancel');
      await d.tap('posting-post');
      expect(d.label('post-rate-all'), 'Rate per person per night (PKR)');
      expect(d.label('post-cost-all'), 'Cost per person per night (PKR)');
    });

    testWidgets('has no way to charge for a visa: its rate is for the row, '
        'and the SAR price goes with the rupees', (t) async {
      final d = await PostingDesk.open(t, [
        for (final i in [1, 2]) visaRow('$i', 'Test Traveller $i',
            back: true, sale: 0),
      ], visas: true);
      await d.tap('posting-view-unallocated');
      await d.post();
      await d.tap('post-agent-false');
      await d.press('Test Agent One');
      expect(d.has('post-rate-basis'), isFalse);
      await d.header(rate: 470, cost: 400);
      expect(d.label('post-rate-all'), 'Rate per row (SAR)');
      expect(d.say('post-rate-unit'), '= PKR 36,190 per row');
      await d.tap('post-apply-all');
      expect(d.label('post-rate-1'), 'Rate (SAR)');
      expect(d.say('post-rate-pkr-1'), '= PKR 36,190');
      expect(d.has('post-sum-1'), isFalse, reason: 'a visa has no nights');
      expect(d.say('post-total-small'), 'SAR 940');
      final sent = await d.confirm();
      expect(sent.rates, {'1': 36190, '2': 36190});
      expect(sent.rateFx['1'], (currency: 'SAR', amount: '470', rate: '77'));
      expect(sent.costs['2'], (vendorId: 'V1', costPkr: 30800));
      expect(sent.costFx['2'], (currency: 'SAR', amount: '400', rate: '77'));
      expect(sent.workings.rates, isEmpty,
          reason: 'only a stay is priced by night, room or guest');
      expect(d.server.rows['1']!.invoice, isNotEmpty);
    });
  });

  group('a row opens', () {
    testWidgets('with the price it has, and never as riyals when it is in '
        'rupees', (t) async {
      final d = await PostingDesk.open(t, [
        // Priced in riyals when they stood at 76, as a whole amount.
        hotelRow('1', 'Traveller One', agent: 'AG1', sale: 285760,
            pricedAt: (currency: 'SAR', amount: '3760', rate: '76')),
        hotelRow('2', 'Traveller Two', agent: 'AG1', sale: 45000),
        // By the pencil or the CEO's sheet, with its sum.
        hotelRow('3', 'Traveller Three', agent: 'AG1', price: sar(470,
            by: HotelRateMode.perPerson)),
        hotelRow('4', 'Traveller Four', agent: 'AG1'),
      ]);
      await d.post();
      await d.choose('post-rate-currency', 'SAR');

      expect((d.label('post-rate-1'), d.box('post-rate-1')),
          ('Rate (SAR)', '3,760'));
      expect(d.say('post-rate-pkr-1'), '= PKR 285,760');
      expect(d.say('post-rate-at-1'), 'at 76 (stored)');
      expect(d.say('post-sum-1'), 'Total for the stay: SAR 3,760 at 76 = '
          'PKR 285,760 (4 nights × 2 rooms, 4 persons)');

      expect((d.label('post-rate-2'), d.box('post-rate-2')),
          ('Rate (PKR)', '45,000'));
      expect(d.has('post-rate-pkr-2'), isFalse);

      expect((d.label('post-rate-3'), d.box('post-rate-3')),
          ('Rate (SAR)', '470'));
      expect(d.has('post-rate-at-3'), isFalse, reason: 'the same ROE');
      expect(d.say('post-sum-3'), 'SAR 470 per person × 4 persons × 4 nights '
          '= SAR 7,520 at 77 = PKR 579,040 (2 rooms)');

      expect((d.label('post-rate-4'), d.box('post-rate-4')),
          ('Rate (SAR)', ''));
      expect(_total(d), 'PKR 909,800');
      expect(d.say('post-currency-small'), '1 row in PKR · 1 row at 76');

      // As it was saved it is posted, and nobody is asked about the 76.
      expect(d.has('post-why-rate'), isFalse);
      await d.tap('post-rate-use-1');
      expect(d.say('post-rate-pkr-1'), '= PKR 289,520');
      expect(d.has('post-rate-at-1'), isFalse);
      expect(_total(d), 'PKR 913,560');
    });

    testWidgets('also with a price that waits for its rooms, and with a cost '
        'whose vendor nobody named', (t) async {
      // As the CEO's sheet leaves them.
      final d = await PostingDesk.open(t, [
        hotelRow('1', 'Traveller One', agent: 'AG1', price: sar(470),
            rooms: 0),
        hotelRow('2', 'Traveller Two', agent: 'AG1', price: sar(470),
            costPrice: sar(400)),
      ]);
      await d.post();
      expect((d.box('post-rate-1'), d.has('post-sum-1')), ('470', false));
      expect(d.say('post-why-1'), 'Rooms not stated — needed to price per '
          'room per night (use the pencil) · ');
      expect(d.box('post-cost-2'), '400');
      expect(d.say('post-cost-sum-2'), startsWith('Cost: SAR 400 × 2 rooms '));
      expect(d.say('post-why-2'), 'Vendor missing');
      expect((_total(d), d.say('post-held')), ('PKR 0', '2'));
      await d.tap('post-vendor-2');
      await d.press('Test Vendor One');
      await d.tap('post-correct-1');
      await d.text('posting-edit-rooms', '3');
      await d.tap('posting-edit-save');
      expect(d.say('post-sum-1'), 'SAR 470 × 3 rooms × 4 nights = SAR 5,640 '
          'at 77 = PKR 434,280');
      final sent = await d.confirm();
      expect(sent.rates, {'1': 434280, '2': 289520});
      expect(sent.costs, {'1': (vendorId: '', costPkr: 0),
          '2': (vendorId: 'V1', costPkr: 246400)});
    });

    testWidgets('in riyals when that is the one currency they are priced in',
        (t) async {
      final d = await PostingDesk.open(t, [
        hotelRow('1', 'Traveller One', agent: 'AG1', price: sar(470)),
        hotelRow('2', 'Traveller Two', agent: 'AG1'),
      ]);
      await d.post();
      expect(d.label('post-rate-all'), 'Rate per row (SAR)');
      expect(d.label('post-rate-2'), 'Rate (SAR)');
    });

    testWidgets('and is posted as it was saved, to the paisa, when nobody '
        'touches it', (t) async {
      final d = await PostingDesk.open(t, [
        // Rupees some paisa beside their riyals, from before the sums.
        hotelRow('1', 'Traveller One', agent: 'AG1', sale: 289519.6,
            pricedAt: (currency: 'SAR', amount: '3760', rate: '77')),
        hotelRow('2', 'Traveller Two', agent: 'AG1', sale: 45000,
            vendor: 'V1', cost: 30000),
        hotelRow('3', 'Traveller Three', agent: 'AG1',
            price: sar(470, roe: '76'), vendor: 'V2',
            costPrice: sar(400, roe: '75')),
      ]);
      await d.post();
      final sent = await d.confirm();
      expect(sent.rates, {'1': 289519.6, '2': 45000, '3': 285760});
      expect(sent.rateFx['1'], (currency: 'SAR', amount: '3760', rate: '77'));
      expect(sent.workings.rates.keys, ['2', '3'],
          reason: 'a sum that is not its own rupees is not sent');
      expect(sent.costs, {'1': (vendorId: '', costPkr: 0),
          '2': (vendorId: 'V1', costPkr: 30000),
          '3': (vendorId: 'V2', costPkr: 240000)});
      expect(sent.workings.roeReasons, isEmpty,
          reason: 'a stored price is never asked about');
      expect(d.server.rows.values.every((r) => r.posted), isTrue);
      expect(d.server.rows['1']!.salePkr, 289519.6);
    });

    testWidgets('and costs nothing once its vendor and its cost are taken '
        'off, whatever was saved with it', (t) async {
      final d = await PostingDesk.open(t, [
        hotelRow('1', 'Traveller One', agent: 'AG1', price: sar(470),
            vendor: 'V1', costPrice: sar(400)),
        hotelRow('2', 'Traveller Two', agent: 'AG1', price: sar(470)),
      ]);
      await d.post();
      await d.tap('post-vendor-1');
      await d.press('No vendor yet');
      await d.text('post-cost-1', '');
      final sent = await d.confirm();
      expect(sent.costs, {'1': (vendorId: '', costPkr: 0),
          '2': (vendorId: '', costPkr: 0)},
          reason: 'of a row that is not named the server keeps its own');
      expect(sent.costFx, isEmpty);
      expect(sent.workings.costs, isEmpty);
      final row = d.server.rows['1']!;
      expect((row.posted, row.salePkr), (true, 289520));
      expect((row.costVendorId, row.costPkr, row.costFx), ('', 0, null));
    });
  });

  // Money 6 of the review of 22 December: a row that is not named among the
  // costs keeps the cost the server holds, so what is posted is what the
  // window shows only when every row with cost boxes is named.
  group('no vendor yet', () {
    testWidgets('is said of every row that has none, so a cost the window '
        'does not show is not billed', (t) async {
      final d = await PostingDesk.open(t, [
        hotelRow('1', 'Traveller One', agent: 'AG1', price: sar(470)),
        hotelRow('2', 'Traveller Two', agent: 'AG1', price: sar(470)),
        hotelRow('3', 'Traveller Three', agent: 'AG1', price: sar(470),
            vendor: 'V2', costPrice: sar(400)),
      ]);
      await d.post();
      // A colleague saves a vendor and a cost on the first one meanwhile.
      d.server.rows['1'] = hotelRow('1', 'Traveller One', agent: 'AG1',
          price: sar(470), vendor: 'V1', costPrice: sar(400));
      expect(d.say('post-vendor-cost'), 'PKR 246,400');
      final sent = await d.confirm();
      expect(sent.costs, {
        '1': (vendorId: '', costPkr: 0),
        '2': (vendorId: '', costPkr: 0),
        '3': (vendorId: 'V2', costPkr: 246400),
      });
      final row = d.server.rows['1']!;
      expect((row.posted, row.costVendorId, row.costPkr), (true, '', 0));
    });
  });

  group('a stay', () {
    for (final (basis, rate, words, pkr, fx) in [
      ('Per room per night', 470,
          'SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77 = PKR 289,520',
          289520, '3760'),
      ('Per person per night', 470,
          'SAR 470 per person × 4 persons × 4 nights = SAR 7,520 at 77 = '
              'PKR 579,040 (2 rooms)', 579040, '7520'),
      ('Per person for the stay', 470.55,
          'SAR 470.55 per person for the stay × 4 persons = SAR 1,882.20 at '
              '77 = PKR 144,929.40 (2 rooms, 4 nights)', 144929.4, '1882.20'),
      ('Total for the stay', 3760,
          'Total for the stay: SAR 3,760 at 77 = PKR 289,520 '
              '(4 nights × 2 rooms, 4 persons)', 289520, '3760'),
    ]) {
      testWidgets('charged $basis has its sum under it, and the same figure '
          'is posted', (t) async {
        final d = await PostingDesk.open(t, _stays(2));
        await d.post();
        await d.header(basis: basis, rate: rate, cost: rate);
        await d.tap('post-apply-all');
        expect(d.say('post-sum-1'), words);
        expect(d.say('post-cost-sum-2'), 'Cost: $words');
        final sent = await d.confirm();
        expect(sent.rates, {'1': pkr, '2': pkr});
        expect(sent.rateFx['1'], (currency: 'SAR', amount: fx, rate: '77'));
        expect(sent.workings.rates['2'].toString(),
            endsWith(' SAR $rate at 77'));
        expect(sent.costs['1'], (vendorId: 'V1', costPkr: pkr));
        final row = d.server.rows['1']!;
        expect((row.salePkr, row.pricing!.words, row.costPkr),
            (pkr, words, pkr), reason: 'what the server made of it itself');
      });
    }

    testWidgets('stays in riyals while its price is corrected', (t) async {
      final d = await PostingDesk.open(t, _stays(2));
      await d.post();
      await d.header(basis: 'Per room per night', rate: 470);
      await d.tap('post-apply-all');
      await d.text('post-rate-2', '475.50');
      expect(d.label('post-rate-2'), 'Rate (SAR)');
      expect(d.say('post-rate-pkr-2'), '= PKR 36,613.50');
      expect(d.say('post-sum-2'), 'SAR 475.50 × 2 rooms × 4 nights = '
          'SAR 3,804 at 77 = PKR 292,908');
      expect(_total(d), 'PKR 582,428');
      expect(d.say('post-total-small'), 'SAR 7,564');
      // The rate of exchange at the top moves it, the amount at the top
      // does not.
      await d.text('post-rate-all', '999');
      await d.text('post-rate-roe', '77.5');
      expect(d.say('post-rate-pkr-2'), '= PKR 36,851.25');
      expect(d.box('post-rate-2'), '475.50');
    });

    testWidgets('typed before anybody said how it is charged is worked out '
        'again by one press, and never by itself', (t) async {
      final d = await PostingDesk.open(t, [
        ..._stays(3),
        // Saved as a total, and corrected here.
        hotelRow('4', 'Traveller 4', agent: 'AG1', sale: 289520,
            pricedAt: (currency: 'SAR', amount: '3760', rate: '77')),
      ]);
      await d.post();
      expect(d.label('post-rate-1'), 'Rate (SAR)');
      await d.text('post-rate-1', '470');
      await d.text('post-rate-4', '3800');
      // A total on purpose.
      await d.text('post-rate-3', '9000');
      await d.tap('post-sum-basis-3');
      await d.press('Per person for the stay');
      await d.text('post-rate-3', '900');
      expect(d.say('post-sum-1'), startsWith('Total for the stay: SAR 470 '));
      await d.top();
      await d.choose('post-rate-basis', 'Per room per night');
      expect(d.say('post-sum-1'), startsWith('Total for the stay: SAR 470 '),
          reason: 'no figure is multiplied by itself');
      expect(d.say('post-behind'),
          '1 row typed by hand is still charged as before · ');
      expect(find.text('Charge it per room per night too'), findsOneWidget);
      await d.tap('post-follow');
      expect(d.has('post-behind'), isFalse);
      expect(d.say('post-sum-1'), 'SAR 470 × 2 rooms × 4 nights = SAR 3,760 '
          'at 77 = PKR 289,520');
      await d.see('post-sum-3');
      expect(d.say('post-sum-3'), contains('per person for the stay'));
      await d.see('post-sum-4');
      expect(d.say('post-sum-4'), startsWith('Total for the stay: SAR 3,800 '));
      // An empty box goes by the top.
      await d.text('post-rate-2', '480');
      expect(d.say('post-sum-2'), startsWith('SAR 480 × 2 rooms × 4 nights '));
      await d.top();
      await d.choose('post-rate-basis', 'Total for the stay');
      expect(d.say('post-behind'),
          '2 rows typed by hand are still charged as before · ');
      expect(find.text('Charge them as a total for the stay too'),
          findsOneWidget);
    });

    testWidgets('that lacks its rooms, guests or dates is held back with the '
        'reason, and the others are posted', (t) async {
      final d = await PostingDesk.open(t, [
        ..._stays(1),
        hotelRow('2', 'Traveller 2', agent: 'AG1', rooms: 0),
        hotelRow('3', 'Traveller 3', agent: 'AG1', checkOut: ''),
        hotelRow('4', 'Traveller 4', agent: 'AG1', checkOut: '2027-01-10'),
        hotelRow('5', 'Traveller 5', agent: 'AG1', guests: 0),
      ], before: (s) => s.canImport = false);
      await d.post();
      await d.header(basis: 'Per room per night', rate: 470);
      await d.tap('post-apply-all');
      await d.see('post-why-2');
      expect(d.say('post-why-2'), startsWith(
          'Rooms not stated — needed to price per room per night'));
      expect(find.text('rooms not stated'), findsOneWidget);
      expect(d.has('post-correct-2'), isFalse,
          reason: 'this login has no pencil');
      await d.see('post-why-3');
      expect(d.say('post-why-3'),
          startsWith('Dates missing — needed to price per night'));
      await d.see('post-why-4');
      expect(d.say('post-why-4'),
          startsWith('Same-day stay: 0 nights — price it as a total'));
      expect((d.say('post-ready'), d.say('post-held')), ('2', '3'));
      await d.see('post-rate-5');
      expect(d.has('post-why-5'), isFalse,
          reason: 'a price per room does not wait for the guests');
      final sent = await d.confirm();
      expect(sent.ids, ['1', '5']);
      expect(d.server.rows['2']!.posted, isFalse);
    });

    testWidgets('per person waits for its guests', (t) async {
      final d = await PostingDesk.open(t,
          [hotelRow('1', 'Traveller 1', agent: 'AG1', guests: 0, rooms: 0)]);
      await d.post();
      await d.header(basis: 'Per person for the stay', rate: 470);
      await d.tap('post-apply-all');
      expect(d.say('post-why-1'),
          startsWith('Guests not stated — needed to price per person'));
      await d.choose('post-rate-basis', 'Total for the stay');
      await d.tap('post-apply-all');
      expect(d.has('post-why-1'), isFalse, reason: 'a total waits for nothing');
      expect(d.say('post-sum-1'),
          'Total for the stay: SAR 470 at 77 = PKR 36,190 (4 nights)');
    });

    testWidgets('is priced as a total by one press: the box is emptied and '
        'waits for the figure', (t) async {
      final d = await PostingDesk.open(t,
          [..._stays(1), hotelRow('2', 'Traveller 2', agent: 'AG1', rooms: 0)]);
      await d.post();
      await d.header(basis: 'Per room per night', rate: 470, cost: 400);
      await d.tap('post-apply-all');
      await d.tap('post-as-total-2');
      expect(d.box('post-rate-2'), '',
          reason: 'a nightly rate is never taken as the price of the stay');
      expect(d.box('post-cost-2'), '');
      expect(d.field('post-rate-2').focusNode!.hasFocus, isTrue);
      expect(d.say('post-rate-way-2'), 'Total for the stay');
      expect(d.say('post-why-2'), 'Rate required · Cost missing');
      await d.text('post-rate-2', '2800');
      await d.text('post-cost-2', '2400');
      expect(d.say('post-sum-2'), 'Total for the stay: SAR 2,800 at 77 = '
          'PKR 215,600 (4 nights, 4 persons)');
      final sent = await d.confirm();
      expect(sent.rates, {'1': 289520, '2': 215600});
      expect(sent.workings.rates['2'].toString(), 'total SAR 2800 at 77');
      expect(d.server.rows['2']!.costPkr, 184800);
    });

    testWidgets('can be charged another way than the others, from its sum',
        (t) async {
      final d = await PostingDesk.open(t, _stays(2));
      await d.post();
      await d.header(basis: 'Per room per night', rate: 470);
      await d.tap('post-apply-all');
      await d.tap('post-sum-basis-2');
      await d.press('Per person for the stay');
      expect(d.box('post-rate-2'), '');
      await d.text('post-rate-2', '900');
      expect(d.say('post-sum-2'), contains('per person for the stay'));
      expect(d.say('post-sum-1'), contains('2 rooms × 4 nights'));
      expect(_total(d), 'PKR 566,720');
    });

    testWidgets('has what is missing filled in with the pencil, from inside '
        'the window: the price typed here stays', (t) async {
      final d = await PostingDesk.open(t,
          [hotelRow('1', 'Traveller 1', agent: 'AG1', rooms: 0)]);
      await d.post();
      await d.header(basis: 'Per room per night', rate: 470);
      await d.tap('post-apply-all');
      expect(d.say('post-why-1'), 'Rooms not stated — needed to price per '
          'room per night (use the pencil) · ');
      await d.tap('post-correct-1');
      await d.text('posting-edit-rooms', '3');
      await d.tap('posting-edit-save');
      expect(d.has('post-why-1'), isFalse);
      expect(d.say('post-sum-1'), 'SAR 470 × 3 rooms × 4 nights = '
          'SAR 5,640 at 77 = PKR 434,280');
      expect((await d.confirm()).rates, {'1': 434280});
    });
  });

  group('one row in rupees', () {
    testWidgets('is a switch beside its rate, and another beside its cost',
        (t) async {
      final d = await PostingDesk.open(t, _stays(2));
      await d.post();
      await d.header(basis: 'Per room per night', rate: 470, cost: 400);
      await d.tap('post-apply-all');
      await d.tap('post-rate-switch-1');
      expect((d.label('post-rate-1'), d.box('post-rate-1')),
          ('Rate (PKR)', '36,190'), reason: 'the same money');
      expect(d.label('post-cost-1'), 'Cost (SAR)');
      expect(d.say('post-sum-1'),
          'PKR 36,190 × 2 rooms × 4 nights = PKR 289,520');
      expect(d.say('post-currency-small'), '1 row in PKR');
      expect(d.say('post-total-small'), 'SAR 3,760 + PKR 289,520');
      expect(d.say('post-vendor-cost-small'), 'SAR 6,400');
      // Back: the very price that stood there.
      await d.tap('post-rate-switch-1');
      expect((d.label('post-rate-1'), d.box('post-rate-1')),
          ('Rate (SAR)', '470'));
      await d.tap('post-rate-switch-1');
      await d.text('post-rate-1', '30000');
      await d.tap('post-rate-switch-1');
      expect(d.box('post-rate-1'), '', reason: 'PKR 30,000 is no figure in '
          'riyals to the paisa: it is typed anew');
      expect(d.field('post-rate-1').focusNode!.hasFocus, isTrue);
      await d.tap('post-rate-switch-1');
      await d.text('post-rate-1', '30000');
      final sent = await d.confirm();
      expect(sent.rates, {'1': 240000, '2': 289520});
      expect(sent.rateFx.keys, ['2']);
      expect(sent.workings.rates['1'].toString(), 'perRoomNight PKR 30000');
    });

    testWidgets('of a visa sends its rupees, and no riyals behind them',
        (t) async {
      final d = await PostingDesk.open(t, [
        for (final i in [1, 2]) visaRow('$i', 'Test Traveller $i',
            back: true, sale: 0),
      ], visas: true);
      await d.tap('posting-view-unallocated');
      await d.post();
      await d.tap('post-agent-false');
      await d.press('Test Agent One');
      await d.header(rate: 470);
      await d.tap('post-apply-all');
      await d.tap('post-rate-switch-1');
      await d.text('post-rate-1', '30000');
      expect(d.say('post-total'), 'PKR 66,190', reason: '30,000 + 470 × 77');
      final sent = await d.confirm();
      expect(sent.rates, {'1': 30000, '2': 36190});
      expect(sent.rateFx.keys, ['2']);
    });

    testWidgets('keeps the currency and the rate it was typed in when the top '
        'is changed', (t) async {
      final d = await PostingDesk.open(t, _stays(2),
          before: (s) => s.roe = {'SAR': '77', 'USD': '278.5'});
      await d.post();
      await d.header(basis: 'Per room per night', rate: 470);
      await d.text('post-rate-1', '470');
      await d.choose('post-rate-currency', 'USD');
      expect((d.label('post-rate-1'), d.box('post-rate-1')),
          ('Rate (SAR)', '470'));
      expect(d.say('post-rate-pkr-1'), '= PKR 36,190');
      expect(d.label('post-rate-2'), 'Rate (USD)',
          reason: 'an empty row goes by the top');
      expect(d.box('post-rate-roe'), '278.5');
      expect(d.box('post-rate-all'), '', reason: 'SAR 470 is no figure in '
          'dollars to the paisa');
      await d.choose('post-rate-currency', 'SAR');
      expect(d.box('post-rate-all'), '470', reason: 'back as it stood');
    });
  });

  group('Apply to all rows', () {
    testWidgets('says what it replaced, and Undo takes it back in one step',
        (t) async {
      final d = await PostingDesk.open(t, _stays(5));
      await d.post();
      await d.choose('post-rate-currency', 'SAR');
      await d.text('post-rate-2', '450');
      await d.text('post-rate-3', '460');
      await d.top();
      await d.text('post-rate-all', '470');
      await d.tap('post-apply-all');
      expect(d.say('post-applied'),
          'Replaced the rate in 5 rows (2 were typed by hand) · ');
      expect(d.box('post-rate-2'), '470');
      await d.tap('post-undo');
      expect(d.has('post-undo'), isFalse);
      expect((d.box('post-rate-1'), d.box('post-rate-2')), ('', '450'));
      await d.see('post-rate-3');
      expect(d.box('post-rate-3'), '460');

      // A row changed since then is not taken back with the others.
      await d.top();
      await d.header(cost: 400);
      await d.tap('post-apply-all');
      expect(d.say('post-applied'), 'Replaced the rate, cost and vendor in '
          '5 rows (2 were typed by hand) · ');
      await d.text('post-rate-1', '480');
      await d.top();
      await d.tap('post-undo');
      expect(d.box('post-rate-1'), '480');
      expect(d.box('post-rate-2'), '450');
      expect(d.say('post-applied'),
          'Taken back. 1 row changed since then stays as it is.');
    });

    testWidgets('says that it has to be pressed again when the top is '
        'changed after it', (t) async {
      final d = await PostingDesk.open(t, _stays(2));
      await d.post();
      await d.header(rate: 470);
      await d.tap('post-apply-all');
      expect(d.say('post-sum-1'), startsWith('Total for the stay: SAR 470 '));
      expect(d.has('post-apply-again'), isFalse);
      // It was a price for one night after all.
      await d.choose('post-rate-basis', 'Per room per night');
      expect(d.say('post-sum-1'), startsWith('Total for the stay: SAR 470 '),
          reason: 'no amount moves by itself');
      expect(d.say('post-apply-again'), 'You changed the boxes above after '
          'that. Press Apply to all rows to use them.');
      await d.tap('post-apply-all');
      expect(d.has('post-apply-again'), isFalse);
      expect(d.say('post-sum-1'), 'SAR 470 × 2 rooms × 4 nights = SAR 3,760 '
          'at 77 = PKR 289,520');
      // The rate of exchange needs no pressing: the rows go by it.
      await d.text('post-rate-roe', '77.5');
      expect(d.has('post-apply-again'), isFalse);
      expect(d.say('post-rate-pkr-1'), '= PKR 36,425');
    });

    testWidgets('asks before it replaces a price that has its sum already',
        (t) async {
      final d = await PostingDesk.open(t, [
        hotelRow('1', 'Traveller 1', agent: 'AG1', price: sar(500)),
        hotelRow('2', 'Traveller 2', agent: 'AG1',
            costPrice: sar(410), vendor: 'V2'),
        ..._stays(4).sublist(2),
      ]);
      await d.post();
      await d.header(basis: 'Per room per night', rate: 470, cost: 400);
      await d.tap('post-apply-all');
      expect(find.text("2 rows carry prices from the CEO's sheet or the "
          'pencil. Replace them too?'), findsOneWidget);
      // Closed without an answer: nothing is replaced.
      await t.tapAt(const Offset(4, 4));
      await t.pumpAndSettle();
      expect(d.box('post-rate-3'), '');
      await d.tap('post-apply-all');
      await d.press('Keep theirs');
      expect(d.say('post-applied'), 'Replaced the rate, cost and vendor in '
          '4 rows; 2 saved prices were kept · ');
      expect((d.box('post-rate-1'), d.box('post-cost-1')), ('500', '400'));
      expect((d.box('post-rate-2'), d.box('post-cost-2')), ('470', '410'));
      final sent = await d.confirm();
      expect(sent.costs['2']!.vendorId, 'V2',
          reason: 'a cost that stays, stays with who is paid it');
      expect(sent.costs['1']!.vendorId, 'V1');
    });

    testWidgets('replaces them when that is the answer', (t) async {
      final d = await PostingDesk.open(t,
          [hotelRow('1', 'Traveller One', agent: 'AG1', price: sar(500))]);
      await d.post();
      await d.header(basis: 'Per room per night', rate: 470);
      await d.tap('post-apply-all');
      expect(find.text("Traveller One carries a price from the CEO's sheet or "
          'the pencil. Replace it too?'), findsOneWidget);
      await d.press('Replace it');
      expect(d.box('post-rate-1'), '470');
      // Now it is a price typed here, and nobody is asked again.
      await d.text('post-rate-all', '480');
      await d.tap('post-apply-all');
      expect(d.box('post-rate-1'), '480');
    });

    for (final size in const [Size(1280, 1000), Size(390, 844)]) {
      final phone = size.width < 700;
      testWidgets(phone ? 'is not pressed by the Next key of a phone'
          : 'is pressed by Enter on a laptop', (t) async {
        final d = await PostingDesk.open(t, _stays(1), size: size);
        await d.post();
        await d.choose('post-rate-currency', 'SAR');
        await d.text('post-rate-all', '470');
        await t.testTextInput.receiveAction(
            phone ? TextInputAction.next : TextInputAction.done);
        await t.pumpAndSettle();
        expect(d.has('post-applied'), !phone);
        expect(d.has('post-rate-all'), isTrue, reason: 'nothing folds away');
        await d.see('post-rate-1');
        expect(d.box('post-rate-1'), phone ? '' : '470');
      });
    }

    testWidgets('has nothing to do while nothing is typed', (t) async {
      final d = await PostingDesk.open(t,
          [hotelRow('1', 'Traveller One', agent: 'AG1', sale: 45000)]);
      await d.post();
      await d.tap('post-apply-all');
      expect(d.box('post-rate-1'), '45,000');
      expect(d.say('post-applied'),
          'Type a rate or a cost at the top, or choose a vendor, first.');
    });

    testWidgets('is remembered when it was forgotten', (t) async {
      final d = await PostingDesk.open(t, _stays(1));
      await d.post();
      await d.text('post-rate-all', '45000');
      await d.tap('post-confirm');
      expect(d.server.posts, isEmpty);
      await d.top();
      expect(d.say('post-apply-words'), 'The rate above is in no row yet. '
          'Press Apply to all rows to copy it into them.');
    });
  });

  // Screens 6 of the review of 22 December: 52,000 typed for all, Apply not
  // pressed, and three visas went out at the 45,000 of the sheet.
  group('a box for every row that was filled in and not applied', () {
    List<PostingRow> visas() => [
          for (final i in [1, 2, 3])
            visaRow('$i', 'Test Traveller $i', back: true),
        ];
    Future<PostingDesk> open(WidgetTester t, List<PostingRow> rows,
        {bool visas = true}) async {
      final d = await PostingDesk.open(t, rows, visas: visas);
      if (visas) await d.tap('posting-view-unallocated');
      await d.post();
      if (visas) {
        await d.tap('post-agent-false');
        await d.press('Test Agent Two');
      }
      return d;
    }

    testWidgets('stops the posting with a sentence; applied, its rate is the '
        'one that is posted', (t) async {
      final d = await open(t, visas());
      await d.text('post-rate-all', '52000');
      expect(d.has('post-not-applied'), isFalse, reason: 'he is still typing');
      await d.tap('post-confirm');
      expect(d.server.posts, isEmpty);
      expect(d.say('post-not-applied'), 'The rate (PKR 52,000) at the top is '
          'not on the rows yet. Press Apply to all rows, or clear it.');
      await d.tap('post-apply-all');
      expect(d.has('post-not-applied'), isFalse);
      expect((await d.confirm()).rates, {'1': 52000, '2': 52000, '3': 52000});
    });

    testWidgets('cleared, the rows post at their own', (t) async {
      final d = await open(t, visas());
      await d.text('post-rate-all', '52000');
      await d.tap('post-confirm');
      await d.text('post-rate-all', '');
      expect(d.has('post-not-applied'), isFalse);
      expect((await d.confirm()).rates, {'1': 45000, '2': 45000, '3': 45000});
    });

    testWidgets('is a cost or a vendor too, and the vendor can be taken off '
        'again', (t) async {
      final d = await open(t, visas());
      await d.tap('post-vendor-all');
      await d.press('Test Vendor One');
      await d.tap('post-confirm');
      expect(d.say('post-not-applied'), 'The vendor (Test Vendor One) at the '
          'top is not on the rows yet. Press Apply to all rows, or clear it.');
      await d.text('post-cost-all', '30000');
      expect(d.say('post-not-applied'), 'The cost (PKR 30,000) and vendor '
          '(Test Vendor One) at the top are not on the rows yet. Press Apply '
          'to all rows, or clear them.');
      expect(d.server.posts, isEmpty);
      await d.text('post-cost-all', '');
      await d.tap('post-vendor-all');
      await d.press('No vendor for all');
      expect(d.has('post-not-applied'), isFalse);
      expect((await d.confirm()).costs.values.toSet(),
          {(vendorId: '', costPkr: 0)});
    });

    testWidgets('is not one that every row has, nor one that was applied and '
        'then corrected on a row; changed after that, it is', (t) async {
      final d = await open(t, _stays(2), visas: false);
      await d.header(basis: 'Per room per night', rate: 470);
      await d.text('post-rate-1', '470');
      await d.text('post-rate-2', '470');
      await d.tap('post-confirm');
      expect(d.server.posts, hasLength(1), reason: 'typed row by row');

      final again = await open(t, _stays(2), visas: false);
      await again.header(basis: 'Per room per night', rate: 470);
      await again.tap('post-apply-all');
      await again.text('post-rate-2', '480');
      await again.top();
      await again.choose('post-rate-basis', 'Per person per night');
      await again.tap('post-confirm');
      expect(again.server.posts, isEmpty);
      expect(again.say('post-not-applied'), startsWith('The rate (SAR 470) '));
      await again.choose('post-rate-basis', 'Per room per night');
      // SAR 470 and 480 x 2 rooms x 4 nights, at 77.
      expect((await again.confirm()).rates, {'1': 289520, '2': 295680});
    });
  });

  group('77, the rate of exchange itself,', () {
    testWidgets('does not become the price of every row without a yes',
        (t) async {
      final d = await PostingDesk.open(t, _stays(3));
      await d.post();
      await d.header(rate: 77);
      await d.tap('post-apply-all');
      expect(find.text('You typed 77, which is the rate of exchange, as the '
          'price of every row. Is SAR 77 really the price of one row?'),
          findsOneWidget);
      await d.press('No, go back');
      for (final id in ['1', '2', '3']) {
        await d.see('post-rate-$id');
        expect(d.box('post-rate-$id'), '');
      }
      await d.top();
      await d.tap('post-apply-all');
      await d.press('Yes, use 77');
      expect(d.box('post-rate-1'), '77');
      expect((await d.confirm()).rates, {'1': 5929, '2': 5929, '3': 5929},
          reason: 'said once, it is not asked again');
    });

    testWidgets('is asked about in rupees too, and as a cost', (t) async {
      final d = await PostingDesk.open(t, _stays(1));
      await d.post();
      await d.text('post-rate-all', '77');
      await d.tap('post-apply-all');
      expect(find.textContaining('Is PKR 77 really the price of one row?'),
          findsOneWidget);
      await d.press('No, go back');
      await d.choose('post-rate-basis', 'Per room per night');
      await d.text('post-rate-all', '36000');
      await d.text('post-cost-all', '77');
      await d.tap('post-apply-all');
      expect(find.text('You typed 77, which is the rate of exchange, as the '
          'cost of every row. Is PKR 77 really the cost per room per night?'),
          findsOneWidget);
    });

    testWidgets('is asked about once more before it is posted: the rows of '
        'the owner\'s picture were stored at 77', (t) async {
      final d = await PostingDesk.open(t, [
        for (var i = 1; i <= 5; i++)
          hotelRow('$i', 'Traveller $i', agent: 'AG1', sale: 77),
      ]);
      await d.post();
      await d.tap('post-confirm');
      expect(find.text('77, which is the rate of exchange, stands as the '
          'price of 5 rows. Is PKR 77 really the price of one row?'),
          findsOneWidget);
      await d.press('No, go back');
      expect(d.server.posts, isEmpty);
      await d.tap('post-confirm');
      await d.press('Yes, use 77');
      expect(d.server.posts.single.rates.values, everyElement(77),
          reason: 'a question, never a block');
    });
  });

  group('a changed rate of exchange', () {
    testWidgets('waits for its reason, asked once for the rate and the cost',
        (t) async {
      final d = await PostingDesk.open(t, _stays(2));
      await d.post();
      await d.header(basis: 'Per room per night', rate: 470, cost: 400);
      await d.text('post-rate-roe', '78');
      expect(d.say('post-rate-roe-note'),
          "1 SAR = PKR 78 (today's Daily ROE is 77).");
      await d.text('post-cost-roe', '78');
      await d.tap('post-apply-all');
      const why = "Say why the rate was changed: SAR 78, today's Daily ROE "
          'is 77.';
      expect(d.say('post-why-1'), why);
      expect(d.say('post-why-rate'), why, reason: 'beside the Post button');
      expect(d.say('post-ready'), '0');
      await d.tap('post-confirm');
      expect(d.server.posts, isEmpty);
      await d.text('post-reason-SAR|78', 'ab');
      expect(d.say('post-ready'), '0', reason: 'three letters at least');
      await d.text('post-reason-SAR|78', 'Agreed with the agent');
      expect(d.has('post-why-rate'), isFalse);
      final sent = await d.confirm();
      expect(sent.workings.roeReasons, {'SAR|78': 'Agreed with the agent'});
      expect(sent.rates, {'1': 293280, '2': 293280});
      expect(d.server.rows['1']!.posted, isTrue);
      expect(d.server.rows['1']!.pricing!.roeReason, 'Agreed with the agent');
    });

    testWidgets('holds back the rows that have it, and the others are posted',
        (t) async {
      final d = await PostingDesk.open(t, _stays(2));
      await d.post();
      await d.header(basis: 'Per room per night', rate: 470);
      await d.text('post-rate-roe', '78');
      await d.tap('post-apply-all');
      await d.tap('post-rate-switch-1');
      expect(d.box('post-rate-1'), '36,660');
      expect((d.say('post-ready'), d.say('post-held')), ('1', '1'));
      final sent = await d.confirm();
      expect(sent.ids, ['1']);
      expect(d.server.rows['2']!.posted, isFalse);
    });

    testWidgets('is taken as it is on a day without any rate', (t) async {
      final d = await PostingDesk.open(t, _stays(1),
          before: (s) => s.roe = {});
      await d.post();
      await d.choose('post-rate-currency', 'SAR');
      expect(d.say('post-rate-roe-note'),
          'There is no SAR rate for today in Daily ROE. Type the ROE.');
      await d.text('post-rate-1', '470');
      expect(d.say('post-why-1'), 'ROE of SAR missing');
      await d.text('post-rate-roe', '77,5');
      expect(d.say('post-rate-roe-note'), 'Write the rate with a full stop '
          'for the decimals, e.g. 77.5 (77,5 is not read as a rate).');
      expect(d.say('post-why-1'), 'ROE of SAR missing');
      await d.text('post-rate-roe', '77.5');
      expect(d.has('post-reason-SAR|77.5'), isFalse);
      final sent = await d.confirm();
      expect(sent.rates, {'1': 36425});
      expect(sent.workings.roeReasons, isEmpty);
    });

    testWidgets('may say why when the rate of the day could not be read, and '
        'is not held back for it', (t) async {
      final d = await PostingDesk.open(t, _stays(1), fx: FakeFxApi()
        ..down = true, before: (s) => s.roe = {});
      await d.post();
      await d.choose('post-rate-currency', 'SAR');
      expect(d.say('post-rate-roe-note'),
          "Today's Daily ROE could not be read. Type the ROE.");
      await d.text('post-rate-roe', '78');
      await d.text('post-rate-1', '470');
      expect(d.has('post-reason-SAR|78'), isTrue);
      expect(d.say('post-ready'), '1');
      await d.text('post-reason-SAR|78', 'Agreed with the agent');
      expect((await d.confirm()).workings.roeReasons,
          {'SAR|78': 'Agreed with the agent'});
    });

    testWidgets('typed while the rate of the day is on its way is not typed '
        'over', (t) async {
      final slow = FakeFxApi();
      final d = await PostingDesk.open(t, _stays(1), fx: slow);
      slow.hold = Completer();
      await d.tap('posting-tick-all');
      await d.tap('posting-post');
      await d.choose('post-rate-currency', 'SAR');
      expect(d.say('post-rate-roe-note'), "Getting today's rate…");
      await d.text('post-rate-roe', '76');
      slow.hold!.complete();
      await t.pumpAndSettle();
      expect(d.box('post-rate-roe'), '76');
      expect(d.say('post-rate-roe-note'),
          "1 SAR = PKR 76 (today's Daily ROE is 77).");
    });
  });

  group('the figures at the bottom', () {
    testWidgets('are those of the rows that are posted: rupees, and what of '
        'it is in riyals', (t) async {
      final d = await PostingDesk.open(t, _picture());
      await d.post();
      await d.fillPicture();
      expect((d.say('post-ready'), d.say('post-held')), ('3', '2'));
      expect(d.say('post-currency'), 'SAR · ROE 77');
      expect(d.say('post-currency-small'), '1 row in PKR · 1 row at 76');
      expect(_total(d), 'PKR 625,280');
      expect(d.say('post-total-small'), 'SAR 7,520 + PKR 50,000');
      expect(d.say('post-vendor-cost'), 'PKR 492,800');
      expect(d.say('post-vendor-cost-small'), 'SAR 6,400');
      final sent = await d.confirm();
      expect(sent.rates, {'2': 289520, '4': 50000, '5': 285760});
      expect({for (final e in sent.costs.entries) e.key: e.value.vendorId},
          {'2': 'V1', '5': 'V1', '4': ''});
      expect(money2(sent.rates.values.reduce((a, b) => a + b)), 625280);
      expect(money2([for (final c in sent.costs.values) c.costPkr]
          .reduce((a, b) => a + b)), 492800);
      expect(d.server.posts, hasLength(1));
      expect(find.textContaining('3 to Test Agent One on MF-INV-7'),
          findsOneWidget);
    });

    testWidgets('say no riyals while everything is in rupees', (t) async {
      final d = await PostingDesk.open(t,
          [hotelRow('1', 'Traveller One', agent: 'AG1', sale: 45000)]);
      await d.post();
      expect(_total(d), 'PKR 45,000');
      for (final k in ['post-total', 'post-vendor-cost', 'post-currency']) {
        expect(d.has('$k-small'), isFalse);
      }
    });
  });

  for (final size in const [Size(390, 844), Size(360, 780)]) {
    group('on a phone of ${size.width.toInt()}', () {
      testWidgets('the boxes stand one to a line, and are one line once they '
          'were applied', (t) async {
        final d = await PostingDesk.open(t, _stays(3), size: size);
        await d.post();
        await d.header(basis: 'Per room per night', rate: 470, cost: 400);
        await d.top();
        final boxes = [
          'post-agent-false', 'post-rate-currency', 'post-rate-all',
          'post-rate-roe', 'post-rate-basis', 'post-vendor-all',
          'post-cost-currency', 'post-cost-all', 'post-cost-roe',
          'post-cost-basis', //
        ];
        final where = [for (final k in boxes) t.getRect(d.key(k).last)];
        for (final (i, at) in where.indexed) {
          expect((at.left, at.right), (where.first.left, where.first.right),
              reason: '${boxes[i]} is as wide as the others');
          expect(at.height, greaterThanOrEqualTo(44), reason: boxes[i]);
          if (i > 0) expect(at.top, greaterThan(where[i - 1].bottom));
        }
        expect(d.label('post-rate-all'), 'Rate per room per night (SAR)');

        await d.tap('post-apply-all');
        for (final k in boxes) {
          expect(d.has(k), isFalse, reason: '$k is folded away');
        }
        expect(find.text('SAR 470 per room per night · ROE 77 · cost SAR 400'),
            findsOneWidget);
        expect(d.say('post-applied'),
            'Replaced the rate, cost and vendor in 3 rows');
        expect(t.getRect(d.key('post-fold')).top, greaterThan(0),
            reason: 'in sight, without scrolling back');
        expect(t.getRect(d.key('post-rate-1')).bottom, lessThan(size.height));

        // Taken back, and applied once more: the boxes are there again with
        // what was typed in them.
        await d.tap('post-undo');
        expect((d.box('post-rate-all'), d.box('post-rate-roe'),
            d.box('post-cost-all')), ('470', '77', '400'));
        await d.see('post-rate-1');
        expect(d.box('post-rate-1'), '');
        await d.top();
        await d.tap('post-apply-all');
        await d.tap('post-fold');
        expect(d.box('post-rate-all'), '470');
        await d.see('post-rate-1');
        expect(d.box('post-rate-1'), '470');
      });

      testWidgets('rate and cost stand beside each other, and everything that '
          'is pressed is big enough', (t) async {
        final d = await PostingDesk.open(t, _picture(), size: size);
        await d.post();
        await d.fillPicture();
        void big(String k) {
          final at = t.getSize(d.key(k).last);
          expect(at.height, greaterThanOrEqualTo(44), reason: k);
          expect(at.width, greaterThanOrEqualTo(44), reason: k);
        }

        for (final id in ['2', '3', '4', '5']) {
          await d.see('post-rate-$id');
          final rate = t.getRect(d.key('post-rate-$id')),
              cost = t.getRect(d.key('post-cost-$id'));
          expect(rate.top, cost.top);
          expect(rate.width, closeTo(cost.width, 0.5));
          expect(cost.right, lessThanOrEqualTo(size.width));
          for (final k in ['post-rate-$id', 'post-cost-$id',
              'post-rate-switch-$id', 'post-vendor-$id']) {
            big(k);
          }
        }
        await d.see('post-as-total-3');
        big('post-as-total-3');
        big('post-correct-3');
        await d.see('post-rate-use-5');
        big('post-rate-use-5');
        big('post-sum-basis-5');
        await d.top();
        big('post-undo');
        big('post-fold');
        big('post-confirm');
      });

      testWidgets('the Post button stays over the keyboard, with the box that '
          'is typed in', (t) async {
        final d = await PostingDesk.open(t, _stays(4), size: size);
        await d.post();
        await d.header(basis: 'Per room per night', rate: 470);
        await d.tap('post-apply-all');
        await d.see('post-rate-3');
        t.view.viewInsets = const FakeViewPadding(bottom: 320);
        addTearDown(t.view.resetViewInsets);
        await t.tap(d.key('post-rate-3'));
        await t.pumpAndSettle();
        final edge = size.height - 320;
        final post = t.getRect(d.key('post-confirm'));
        expect(post.bottom, lessThanOrEqualTo(edge));
        expect(post.height, greaterThanOrEqualTo(44));
        final box = t.getRect(d.key('post-rate-3'));
        expect(box.top, greaterThanOrEqualTo(0));
        expect(box.bottom, lessThanOrEqualTo(post.top),
            reason: 'one sees what one types');
        expect(t.takeException(), isNull);
      });

      testWidgets('millions of rupees fit', (t) async {
        final d = await PostingDesk.open(t, [
          hotelRow('1', 'Traveller with a very long name of five words',
              agent: 'AG1', hotel: 'Sample Tower Makkah with a long name',
              rooms: 24, guests: 96, checkOut: '2027-02-14'),
        ], size: size);
        await d.post();
        await d.header(basis: 'Per room per night', rate: 12999.75,
            cost: 11999.75);
        await d.tap('post-apply-all');
        expect(d.say('post-rate-pkr-1'), '= PKR 1,000,980.75');
        expect(d.say('post-sum-1'), 'SAR 12,999.75 × 24 rooms × 35 nights = '
            'SAR 10,919,790 at 77 = PKR 840,823,830');
        expect(_total(d), 'PKR 840,823,830');
        await d.see('post-currency');
        expect(d.say('post-currency-small-1'), 'SAR 10,919,790');
        expect(t.takeException(), isNull);
        for (final k in ['post-rate-pkr-1', 'post-sum-1', 'post-total']) {
          await d.see(k);
          final at = t.getRect(d.key(k));
          expect(at.left, greaterThanOrEqualTo(0), reason: k);
          expect(at.right, lessThanOrEqualTo(size.width), reason: k);
        }
      });
    });
  }

  testWidgets('a server that does not know the new prices yet posts the same '
      'amounts', (t) async {
    final d = await PostingDesk.open(t, [
      ..._stays(2),
      hotelRow('3', 'Traveller 3', agent: 'AG1', sale: 285760,
          pricedAt: (currency: 'SAR', amount: '3760', rate: '76')),
    ], before: (s) => s.old = true);
    await d.post();
    await d.header(basis: 'Per room per night', rate: 470, cost: 400);
    await d.tap('post-apply-all');
    await d.text('post-rate-2', '480');
    expect(_total(d), 'PKR 874,720');
    final sent = await d.confirm();
    expect(sent.rates, {'1': 289520, '2': 295680, '3': 289520});
    expect(sent.costs['1'], (vendorId: 'V1', costPkr: 246400));
    expect([for (final r in d.server.rows.values) r.salePkr],
        [289520, 295680, 289520]);
    expect(d.server.rows['2']!.pricedAt,
        (currency: 'SAR', amount: '3840', rate: '77'));
    expect(d.server.rows['2']!.pricing, isNull);
  });
}
