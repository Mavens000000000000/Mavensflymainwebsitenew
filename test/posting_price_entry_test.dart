// The price of a hotel stay in the pencil and in the entry's own window
// (owner, 22 December: "the nights are not worked out"): the dates are
// picked, the nights are counted, and rooms, guests and nights make the sum
// that stands under the price. What is saved is that sum, with how it was
// typed. The server behind it works the same prices out by itself.
//
// Every guest, hotel, account and price is made up.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/hotel_pricing.dart';
import 'package:mavensfly/data/service_posting.dart';

import 'support/fake_posting_server.dart';
import 'support/posting_desk.dart';

const _sum470 =
    'SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77 = PKR 289,520';

PostingRow _stay(String id, {HotelPrice? price, num sale = 0, int rooms = 2,
        int guests = 4, PostingFx? pricedAt}) =>
    hotelRow(id, 'Traveller $id', agent: 'AG1', price: price, sale: sale,
        rooms: rooms, guests: guests, pricedAt: pricedAt);

/// A posted stay: sold at SAR 470 and bought at SAR 400 a night.
PostingRow _posted(String id, {HotelPrice? price, HotelPrice? cost}) =>
    hotelRow(id, 'Traveller $id', agent: 'AG1', city: 'Makkah',
        price: price ?? sar(470),
        vendor: 'V1', costPrice: cost ?? sar(400), invoice: 'MF-INV-1');

extension on PostingDesk {
  /// Picks the [day] of the month that is open for the date [k].
  Future<void> pick(String k, int day) async {
    await tap(k);
    await press('$day');
    await press('OK');
  }

  /// The date in the box [k].
  String shown(String k) => t
      .widget<Text>(find.descendant(
          of: find.descendant(of: key(k), matching: find.byType(FittedBox)),
          matching: find.byType(Text)))
      .data!;

  Future<void> edit(String id) async {
    await tap('posting-view-all');
    await tap('posting-view-$id');
    await tap('posting-entry-edit');
  }

  String get refused => say('posting-edit-errors') ?? '';
}

void main() {
  group('the pencil', () {
    testWidgets('picks the dates, counts the nights and works the price out '
        'with them', (t) async {
      final d = await PostingDesk.open(t, [_stay('1', price: sar(470))]);
      await d.tap('posting-edit-1');
      expect(d.shown('posting-edit-checkIn'), '10 Jan 2027');
      expect(d.say('posting-edit-nights'), 'Nights: 4');
      expect(d.label('posting-edit-salePkr'), 'Rate per room per night (SAR)');
      expect(d.box('posting-edit-salePkr'), '470');
      expect(d.say('posting-edit-price-unit'),
          '= PKR 36,190 per room per night');
      expect(d.say('post-sum-posting-edit-price'), _sum470);
      expect(d.has('posting-edit-price-keep'), isFalse);

      // Before the check-in there is no day to press.
      await d.pick('posting-edit-checkOut', 8);
      expect(d.shown('posting-edit-checkOut'), '14 Jan 2027');
      await d.pick('posting-edit-checkOut', 12);
      expect(d.say('posting-edit-nights'), 'Nights: 2');
      expect(d.say('post-sum-posting-edit-price'), 'SAR 470 × 2 rooms × '
          '2 nights = SAR 1,880 at 77 = PKR 144,760');
      expect(find.text('Worked out for the changed stay. It was PKR 289,520.'),
          findsOneWidget);
      await d.tap('posting-edit-save');
      final sent = d.server.corrections.single;
      expect(sent.fields, {'checkOut': '2027-01-12', 'salePkr': '144760'});
      expect('${sent.pricing!.price}', 'perRoomNight SAR 470 at 77');
      expect(sent.pricedAt!.fx, (currency: 'SAR', amount: '1880', rate: '77'));
      expect(d.server.rows['1']!.salePkr, 144760);
      expect(d.has('posting-edit-save'), isFalse);
    });

    testWidgets('asks for the check-out again when the check-in moves past it',
        (t) async {
      final d = await PostingDesk.open(t, [_stay('1', price: sar(470))]);
      await d.tap('posting-edit-1');
      await d.pick('posting-edit-checkIn', 14);
      expect(d.say('posting-edit-nights'), 'Nights: 0 (same-day stay)');
      expect(d.say('posting-edit-price-holds'),
          'Same-day stay: 0 nights — price it as a total');
      await d.pick('posting-edit-checkIn', 15);
      expect(d.shown('posting-edit-checkOut'), 'Not set');
      expect(d.say('posting-edit-nights'),
          'Nights: counted once both dates are in');
      expect(d.has('post-sum-posting-edit-price'), isFalse);
      await d.tap('posting-edit-save');
      expect(d.refused, 'Dates missing — needed to price per night. Fill it '
          'in, or choose Total for the stay. Nothing was saved.');
      expect(d.server.corrections, isEmpty);
      await d.pick('posting-edit-checkOut', 18);
      expect(d.say('posting-edit-nights'), 'Nights: 3');
      await d.tap('posting-edit-save');
      expect(d.server.rows['1']!.salePkr, 217140);
    });

    testWidgets('shows a date from a sheet that is no date as it stands, to '
        'be replaced', (t) async {
      final d = await PostingDesk.open(t, [
        hotelRow('1', 'Traveller 1', checkIn: 'soon', checkOut: ''),
      ]);
      await d.tap('posting-edit-1');
      expect(d.shown('posting-edit-checkIn'), 'soon');
      expect(find.text('Check-out (fill in later)'), findsOneWidget);
      await t.tap(find.descendant(
          of: d.key('posting-edit-checkIn'),
          matching: find.byIcon(Icons.close)));
      await t.pumpAndSettle();
      expect(d.shown('posting-edit-checkIn'), 'Not set');
      await d.tap('posting-edit-save');
      expect(d.server.corrections.single.fields, {'checkIn': ''});
    });

    testWidgets('a changed count changes the sum, or the amount is kept as '
        'it was agreed', (t) async {
      final d = await PostingDesk.open(t, [_stay('1', price: sar(470))]);
      await d.tap('posting-edit-1');
      await d.text('posting-edit-rooms', '3');
      expect(d.say('post-sum-posting-edit-price'), 'SAR 470 × 3 rooms × '
          '4 nights = SAR 5,640 at 77 = PKR 434,280');
      await d.tap('posting-edit-price-keep');
      expect(find.text('Stays PKR 289,520, as it was saved.'), findsOneWidget);
      expect(d.has('post-sum-posting-edit-price'), isFalse,
          reason: 'three rooms do not make that amount');
      await d.tap('posting-edit-save');
      final sent = d.server.corrections.single;
      expect(sent.fields, {'rooms': '3'});
      expect((sent.pricing, sent.pricedAt), (null, null));
      final row = d.server.rows['1']!;
      expect((row.salePkr, row.pricing), (289520, null));
    });

    testWidgets('sends no price that nobody touched', (t) async {
      final d = await PostingDesk.open(t, [
        _stay('1', price: sar(470, roe: '76', because: 'Agreed')),
        // From before the sums: its rupees are some paisa beside its riyals.
        _stay('2', sale: 289519.6,
            pricedAt: (currency: 'SAR', amount: '3760', rate: '77')),
      ]);
      for (final id in ['1', '2']) {
        await d.tap('posting-edit-$id');
        await d.text('posting-edit-note', 'Late arrival');
        // Typed again as it was, it is no change either.
        await d.text('posting-edit-salePkr', id == '1' ? '470.00' : '3760');
        await d.tap('posting-edit-save');
      }
      for (final sent in d.server.corrections) {
        expect(sent.fields, {'note': 'Late arrival'});
        expect((sent.pricing, sent.pricedAt), (null, null));
      }
      expect(d.server.rows['1']!.salePkr, 285760);
      expect(d.server.rows['2']!.salePkr, 289519.6);
    });

    testWidgets('names a plain amount after the whole stay', (t) async {
      final d = await PostingDesk.open(t, [_stay('1', sale: 289520)]);
      await d.tap('posting-edit-1');
      expect(d.label('posting-edit-salePkr'),
          'Sale amount for the whole stay (PKR)');
      expect(d.say('post-sum-posting-edit-price'),
          'Total for the stay: PKR 289,520 (4 nights × 2 rooms, 4 persons)');
      // More rooms leave a total alone.
      await d.text('posting-edit-rooms', '3');
      expect(d.has('posting-edit-price-keep'), isFalse);
      await d.text('posting-edit-salePkr', '300000');
      await d.tap('posting-edit-save');
      final sent = d.server.corrections.single;
      expect(sent.fields, {'rooms': '3', 'salePkr': '300000'});
      expect('${sent.pricing!.price}', 'total PKR 300000');
      expect(sent.pricedAt, (fx: null));
    });

    testWidgets('never takes the price of the stay for a nightly rate',
        (t) async {
      final d = await PostingDesk.open(t, [_stay('1', sale: 289520)]);
      await d.tap('posting-edit-1');
      await d.choose('posting-edit-price-basis', 'Per room per night');
      expect(d.box('posting-edit-salePkr'), '');
      await d.tap('posting-edit-save');
      expect(d.refused, 'Rate is empty. Type it in PKR, or go back to PKR, '
          'Total for the stay. Nothing was saved.');
      // Another currency in which the amount is no whole figure either.
      await d.choose('posting-edit-price-basis', 'Total for the stay');
      expect(d.box('posting-edit-salePkr'), '289,520');
      await d.choose('posting-edit-price-currency', 'USD');
      expect(d.box('posting-edit-salePkr'), '');
      await d.text('posting-edit-salePkr', '1040');
      await d.tap('posting-edit-save');
      expect(d.refused, 'Rate is typed in USD but has no ROE. There is no USD '
          'rate for today in Daily ROE. Type the ROE. Nothing was saved.');
      expect(d.server.corrections, isEmpty);
      await d.choose('posting-edit-price-currency', 'PKR');
      expect(d.box('posting-edit-salePkr'), '289,520', reason: 'as it stood');
    });

    testWidgets('does not save a price whose rooms nobody stated', (t) async {
      final d = await PostingDesk.open(t, [_stay('1', rooms: 0)]);
      await d.tap('posting-edit-1');
      expect(d.box('posting-edit-rooms'), '', reason: 'not known is no 0');
      await d.choose('posting-edit-price-basis', 'Per room per night');
      await d.choose('posting-edit-price-currency', 'SAR');
      await d.text('posting-edit-salePkr', '470');
      expect(d.say('posting-edit-price-holds'),
          'Rooms not stated — needed to price per room per night');
      await d.tap('posting-edit-save');
      expect(d.refused, 'Rooms not stated — needed to price per room per '
          'night. Fill it in, or choose Total for the stay. Nothing was '
          'saved.');
      await d.text('posting-edit-rooms', '2');
      await d.tap('posting-edit-save');
      expect(d.server.rows['1']!.pricing!.words, _sum470);
    });

    testWidgets('gives a price that waited for the rooms its amount',
        (t) async {
      // The CEO's sheet said SAR 470 a night, and no rooms.
      final d = await PostingDesk.open(t,
          [_stay('1', price: sar(470), rooms: 0)]);
      expect(d.server.rows['1']!.salePkr, 0);
      await d.tap('posting-edit-1');
      expect(d.box('posting-edit-salePkr'), '470');
      expect(d.say('posting-edit-price-holds'),
          'Rooms not stated — needed to price per room per night');
      await d.text('posting-edit-rooms', '2');
      expect(d.say('post-sum-posting-edit-price'), _sum470);
      expect(find.textContaining('It was PKR'), findsNothing);
      expect(d.has('posting-edit-price-keep'), isFalse);
      await d.tap('posting-edit-save');
      final sent = d.server.corrections.single;
      expect(sent.fields, {'rooms': '2', 'salePkr': '289520'});
      expect('${sent.pricing!.price}', 'perRoomNight SAR 470 at 77');
      expect(d.server.rows['1']!.salePkr, 289520);
    });

    testWidgets('takes a price off when its box is emptied', (t) async {
      final d = await PostingDesk.open(t, [_stay('1', price: sar(470))]);
      await d.tap('posting-edit-1');
      await d.text('posting-edit-salePkr', '');
      await d.tap('posting-edit-save');
      final sent = d.server.corrections.single;
      expect(sent.fields, {'salePkr': ''});
      expect(sent.pricing, (price: null));
      final row = d.server.rows['1']!;
      expect((row.salePkr, row.pricing, row.pricedAt), (0, null, null));
    });

    testWidgets('asks why the rate of exchange was changed, and never for the '
        'one a price was saved at', (t) async {
      final d = await PostingDesk.open(t, [
        _stay('1', price: sar(470, roe: '76', because: 'Agreed earlier')),
      ]);
      await d.tap('posting-edit-1');
      await d.text('posting-edit-salePkr', '480');
      expect(d.has('posting-edit-price-why'), isFalse,
          reason: 'saved at 76, it stays at 76');
      await d.text('posting-edit-price-roe', '78');
      expect(d.has('posting-edit-price-why'), isTrue);
      await d.text('posting-edit-price-why', '');
      await d.tap('posting-edit-save');
      expect(d.refused, "Say why the rate was changed: SAR 78, today's Daily "
          'ROE is 77. Nothing was saved.');
      expect(d.server.corrections, isEmpty);
      await d.text('posting-edit-price-why', 'Agreed with the agent');
      await d.tap('posting-edit-save');
      final sent = d.server.corrections.single;
      expect('${sent.pricing!.price}',
          'perRoomNight SAR 480 at 78 because "Agreed with the agent"');
      expect(sent.roeReason, 'Agreed with the agent');
      expect(d.server.rows['1']!.salePkr, 299520);
    });

    testWidgets('opens the reason box when it is the server that asks',
        (t) async {
      final d = await PostingDesk.open(t, [_stay('1')],
          fx: FakeFxApi()..down = true);
      await d.tap('posting-edit-1');
      await d.choose('posting-edit-price-currency', 'SAR');
      expect(d.say('posting-edit-price-roe-note'),
          "Today's Daily ROE could not be read. Type the ROE.");
      await d.text('posting-edit-price-roe', '78');
      await d.text('posting-edit-salePkr', '3760');
      await d.tap('posting-edit-save');
      expect(d.refused, 'Say why the rate was changed.');
      expect(d.server.rows['1']!.salePkr, 0);
      await d.text('posting-edit-price-why', 'Agreed with the agent');
      await d.tap('posting-edit-save');
      expect(d.server.rows['1']!.salePkr, 293280);
    });

    testWidgets('gives a server that does not know the new prices the rupees '
        'and the riyals', (t) async {
      final d = await PostingDesk.open(t, [_stay('1')],
          before: (s) => s.old = true);
      await d.tap('posting-edit-1');
      await d.choose('posting-edit-price-basis', 'Per room per night');
      await d.choose('posting-edit-price-currency', 'SAR');
      await d.text('posting-edit-salePkr', '470');
      await d.tap('posting-edit-save');
      final row = d.server.rows['1']!;
      expect((row.salePkr, row.pricedAt, row.pricing), (289520,
          (currency: 'SAR', amount: '3760', rate: '77'), null));
      // Opened again it is the total it was kept as, and never 3,760 a
      // night.
      await d.tap('posting-edit-1');
      expect(d.label('posting-edit-salePkr'),
          'Sale amount for the whole stay (SAR)');
      expect(d.box('posting-edit-salePkr'), '3,760');
    });
  });

  group("the entry's window", () {
    testWidgets('shows the nights and the sums', (t) async {
      final d = await PostingDesk.open(t, [
        _posted('1'),
        _stay('2', price: sar(470, roe: '76', because: 'Agreed earlier')),
        _stay('3', sale: 45000),
        // The CEO's sheet names a cost, and a vendor nobody knows.
        hotelRow('4', 'Traveller 4', agent: 'AG1', costPrice: sar(400)),
        // And two prices of a stay whose rooms it does not say.
        hotelRow('5', 'Traveller 5', agent: 'AG1', rooms: 0, vendor: 'V1',
            price: sar(470), costPrice: sar(400)),
      ]);
      await d.tap('posting-view-all');
      await d.tap('posting-view-1');
      Finder beside(String label, String value) => find.descendant(
          of: find
              .ancestor(of: find.text(label), matching: find.byType(Row))
              .first,
          matching: find.text(value));
      expect(beside('Nights', '4'), findsOneWidget);
      expect(beside('Selling rate',
          'PKR 289,520 · SAR 470 × 2 rooms × 4 nights = SAR 3,760 at 77'),
          findsOneWidget);
      expect(beside('Vendor cost', 'Test Vendor One · PKR 246,400 · SAR 400 × '
          '2 rooms × 4 nights = SAR 3,200 at 77'), findsOneWidget);
      expect(find.text('Priced at'), findsNothing,
          reason: 'the sum says it already');
      await d.press('Close');
      await d.tap('posting-view-2');
      expect(beside('Why ROE 76', 'Agreed earlier'), findsOneWidget);
      await d.press('Close');
      await d.tap('posting-view-3');
      expect(beside('Selling rate', 'PKR 45,000'), findsOneWidget);
      expect(find.text('Vendor cost'), findsNothing);
      await d.press('Close');
      await d.tap('posting-view-4');
      expect(beside('Vendor cost', 'Vendor missing · PKR 246,400 · SAR 400 × '
          '2 rooms × 4 nights = SAR 3,200 at 77'), findsOneWidget);
      await d.press('Close');
      await d.tap('posting-view-5');
      expect(beside('Selling rate', 'SAR 470 per room per night at 77'),
          findsOneWidget, reason: 'no sum yet, and no "0 rooms = PKR 0"');
      expect(beside('Vendor cost',
          'Test Vendor One · SAR 400 per room per night at 77'),
          findsOneWidget);
    });

    testWidgets('works the price out, and posts at that figure', (t) async {
      final d = await PostingDesk.open(t, [_stay('1')]);
      await d.edit('1');
      expect(d.label('posting-entry-salePkr'),
          'Sale amount for the whole stay (PKR)');
      await d.choose('posting-entry-price-basis', 'Per person per night');
      await d.choose('posting-entry-price-currency', 'SAR');
      await d.text('posting-entry-salePkr', '470');
      expect(d.say('post-sum-posting-entry-price'), 'SAR 470 per person × '
          '4 persons × 4 nights = SAR 7,520 at 77 = PKR 579,040 (2 rooms)');
      await d.tap('posting-entry-save');
      final sent = d.server.corrections.single;
      expect(sent.fields, {'salePkr': '579040'});
      expect('${sent.pricing!.price}', 'perPerson SAR 470 at 77');
      final row = d.server.rows['1']!;
      expect((row.salePkr, row.posted), (579040, true));
      expect(row.pricedAt, (currency: 'SAR', amount: '7520', rate: '77'));
      expect(find.textContaining('PKR 579,040'), findsWidgets,
          reason: 'the message says the same figure');
    });

    testWidgets('does not call an entry posted that was deleted meanwhile',
        (t) async {
      final d = await PostingDesk.open(
          t, [_stay('1', price: sar(470)), _stay('2')]);
      await d.edit('1');
      d.server.rows.remove('1');
      await d.tap('posting-entry-save');
      expect(d.say('posting-entry-error'),
          'Not posted: it is no longer in the Posting Center.');
      // The list is read again when the window is closed.
      await d.press('Close');
      expect(d.has('posting-view-1'), isFalse);
      expect(d.has('posting-view-2'), isTrue);
    });

    testWidgets('a posted stay with another size takes its sale and its cost '
        'with it', (t) async {
      final d = await PostingDesk.open(t, [_posted('1')]);
      await d.edit('1');
      expect(d.say('post-sum-posting-entry-paid'), 'SAR 400 × 2 rooms × '
          '4 nights = SAR 3,200 at 77 = PKR 246,400');
      await d.pick('posting-entry-checkOut', 13);
      expect(d.say('posting-entry-nights'), 'Nights: 3');
      expect(d.say('post-sum-posting-entry-price'), 'SAR 470 × 2 rooms × '
          '3 nights = SAR 2,820 at 77 = PKR 217,140');
      expect(d.say('post-sum-posting-entry-paid'), 'SAR 400 × 2 rooms × '
          '3 nights = SAR 2,400 at 77 = PKR 184,800');
      await d.tap('posting-entry-save');
      final sent = d.server.corrections.single;
      expect(sent.fields, {'checkOut': '2027-01-13', 'salePkr': '217140'});
      expect('${sent.pricing!.price}', 'perRoomNight SAR 470 at 77');
      expect(sent.cost, (vendorId: 'V1', costPkr: 184800));
      expect('${sent.costPrice}', 'perRoomNight SAR 400 at 77');
      final row = d.server.rows['1']!;
      expect((row.salePkr, row.costPkr), (217140, 184800));
      expect(row.costFx, (currency: 'SAR', amount: '2400', rate: '77'));
    });

    testWidgets('and one whose cost was agreed keeps it', (t) async {
      final d = await PostingDesk.open(t, [_posted('1')]);
      await d.edit('1');
      await d.text('posting-entry-rooms', '3');
      await d.tap('posting-entry-paid-keep');
      await d.tap('posting-entry-save');
      final sent = d.server.corrections.single;
      expect(sent.fields, {'rooms': '3', 'salePkr': '434280'});
      expect((sent.cost, sent.costPrice), (null, null),
          reason: 'the vendor bill is not raised again');
      expect(d.server.rows['1']!.costPkr, 246400);
    });

    testWidgets('another vendor is paid the same sum', (t) async {
      final d = await PostingDesk.open(t, [_posted('1')]);
      await d.edit('1');
      await d.tap('posting-entry-vendor');
      await d.press('Test Vendor Two');
      await d.tap('posting-entry-save');
      final sent = d.server.corrections.single;
      expect(sent.fields, isEmpty);
      expect(sent.pricing, isNull);
      expect(sent.cost, (vendorId: 'V2', costPkr: 246400));
      expect('${sent.costPrice}', 'perRoomNight SAR 400 at 77');
      expect(d.server.rows['1']!.costPricing!.words, 'SAR 400 × 2 rooms × '
          '4 nights = SAR 3,200 at 77 = PKR 246,400');
    });

    testWidgets('a cost in rupees for the whole stay instead of the riyals',
        (t) async {
      final d = await PostingDesk.open(t, [_posted('1')]);
      await d.edit('1');
      await d.choose('posting-entry-paid-basis', 'Total for the stay');
      await d.choose('posting-entry-paid-currency', 'PKR');
      expect(d.label('posting-entry-cost'),
          'Vendor cost for the whole stay (PKR)');
      await d.text('posting-entry-cost', '240,000');
      await d.tap('posting-entry-save');
      final sent = d.server.corrections.single;
      expect(sent.cost, (vendorId: 'V1', costPkr: 240000));
      expect('${sent.costPrice}', 'total PKR 240000');
      final row = d.server.rows['1']!;
      expect((row.costPkr, row.costFx, row.salePkr), (240000, null, 289520));
    });

    testWidgets('a changed rate of exchange says why, for the sale and for '
        'the cost', (t) async {
      final d = await PostingDesk.open(t, [_posted('1')]);
      await d.edit('1');
      await d.text('posting-entry-price-roe', '78');
      await d.text('posting-entry-paid-roe', '76.5');
      await d.text('posting-entry-price-why', 'Agreed with the agent');
      await d.tap('posting-entry-save');
      expect(d.say('posting-entry-error'), "Say why the rate was changed: SAR "
          "76.5, today's Daily ROE is 77. Nothing was saved.");
      expect(d.server.corrections, isEmpty);
      await d.text('posting-entry-paid-why', 'Agreed with the vendor');
      await d.tap('posting-entry-save');
      final sent = d.server.corrections.single;
      expect(sent.pricing!.price!.roeReason, 'Agreed with the agent');
      expect(sent.costPrice!.roeReason, 'Agreed with the vendor');
      final row = d.server.rows['1']!;
      expect((row.salePkr, row.costPkr), (293280, 244800));
    });

    testWidgets('gives a server that does not know the new prices the same '
        'amounts', (t) async {
      final d = await PostingDesk.open(t, [
        hotelRow('1', 'Traveller 1', agent: 'AG1', sale: 289520,
            vendor: 'V1', cost: 246400, invoice: 'MF-INV-1',
            pricedAt: (currency: 'SAR', amount: '3760', rate: '77'),
            costFx: (currency: 'SAR', amount: '3200', rate: '77')),
      ], before: (s) => s.old = true);
      await d.edit('1');
      expect(d.label('posting-entry-salePkr'),
          'Sale amount for the whole stay (SAR)');
      await d.choose('posting-entry-price-basis', 'Per room per night');
      await d.text('posting-entry-salePkr', '480');
      await d.choose('posting-entry-paid-basis', 'Per room per night');
      await d.text('posting-entry-cost', '410');
      await d.tap('posting-entry-save');
      final row = d.server.rows['1']!;
      expect((row.salePkr, row.costPkr), (295680, 252560));
      expect(row.costFx, (currency: 'SAR', amount: '3280', rate: '77'));
    });
  });

  testWidgets('the posting window, the pencil and the entry\'s window work one '
      'price out alike, to the word', (t) async {
    final d = await PostingDesk.open(t, [_stay('1')]);
    for (final (basis, words) in [
      ('Per room per night', _sum470),
      ('Per person per night', 'SAR 470 per person × 4 persons × 4 nights = '
          'SAR 7,520 at 77 = PKR 579,040 (2 rooms)'),
      ('Per person for the stay', 'SAR 470 per person for the stay × '
          '4 persons = SAR 1,880 at 77 = PKR 144,760 (2 rooms, 4 nights)'),
      ('Total for the stay', 'Total for the stay: SAR 470 at 77 = PKR 36,190 '
          '(4 nights × 2 rooms, 4 persons)'),
    ]) {
      await d.post();
      await d.header(basis: basis, rate: 470);
      await d.tap('post-apply-all');
      expect(d.say('post-sum-1'), words);
      // A rate was typed: it asks before that is lost.
      await d.press('Cancel');
      await d.tap('post-leave-yes');
      await d.tap('posting-tick-all');
      for (final (open, id) in [
        ('posting-edit-1', 'posting-edit'),
        ('posting-view-1', 'posting-entry'),
      ]) {
        await d.tap(open);
        if (id == 'posting-entry') await d.tap('posting-entry-edit');
        if (basis != 'Total for the stay') {
          await d.choose('$id-price-basis', basis);
        }
        await d.choose('$id-price-currency', 'SAR');
        await d.text('$id-salePkr', '470');
        expect(d.say('post-sum-$id-price'), words, reason: '$basis in $id');
        await d.press(id == 'posting-entry' ? 'Close' : 'Cancel');
      }
    }
  });

  for (final size in const [Size(390, 844), Size(360, 780)]) {
    testWidgets('on a phone of ${size.width.toInt()} every box is whole, and '
        'the buttons take two lines', (t) async {
      final d = await PostingDesk.open(t,
          [_posted('1'), _stay('2', price: sar(470))], size: size);
      void whole(List<String> boxes) {
        for (final k in boxes) {
          final at = t.getRect(d.key(k).last);
          expect(at.left, greaterThanOrEqualTo(12), reason: k);
          expect(at.right, lessThanOrEqualTo(size.width - 12), reason: k);
          expect(at.height, greaterThanOrEqualTo(44), reason: k);
        }
      }

      double top(String k) => t.getRect(d.key(k)).top;
      await d.tap('posting-edit-2');
      whole(['posting-edit-checkIn', 'posting-edit-checkOut',
          'posting-edit-rooms', 'posting-edit-guests',
          'posting-edit-price-basis', 'posting-edit-price-currency',
          'posting-edit-price-roe', 'posting-edit-salePkr',
          'posting-edit-save']);
      expect(top('posting-edit-checkIn'), top('posting-edit-checkOut'));
      expect(top('posting-edit-rooms'), top('posting-edit-guests'));
      expect(t.getRect(d.key('post-sum-posting-edit-price')).right,
          lessThanOrEqualTo(size.width - 12));
      await d.press('Cancel');

      await d.edit('1');
      whole(['posting-entry-price-basis', 'posting-entry-price-roe',
          'posting-entry-salePkr', 'posting-entry-paid-basis',
          'posting-entry-paid-roe', 'posting-entry-cost',
          'posting-entry-save', 'posting-entry-back']);
      expect(top('posting-entry-save'), greaterThan(top('posting-entry-back')));
      await d.press('Close');
      await d.edit('2');
      expect(top('posting-entry-save-only'), top('posting-entry-back'));
      expect(t.getRect(find.text('Close').last).center.dy,
          t.getRect(find.text('Save only')).center.dy);
      expect(t.getSize(d.key('posting-entry-save')).width,
          greaterThan(size.width - 100));
      expect(t.takeException(), isNull);
    });
  }

  group('another service', () {
    PostingRow visa(String id, {PostingFx? at, num sale = 45000,
            bool back = true}) =>
        visaRow(id, 'Test Traveller $id', back: back, sale: sale,
            pricedAt: at);

    testWidgets('says why its rate of exchange was changed as well',
        (t) async {
      final d = await PostingDesk.open(t, [visa('1')], visas: true);
      await d.tap('posting-view-all');
      await d.tap('posting-view-1');
      await d.tap('posting-entry-edit');
      final box = find.descendant(
          of: d.key('posting-entry-fx'), matching: find.byType(TextField));
      await d.see('posting-entry-fx');
      await t.tap(find.descendant(
          of: d.key('posting-entry-fx'),
          matching: find.byType(DropdownButtonFormField<String>)));
      await t.pumpAndSettle();
      await d.press('SAR');
      await t.enterText(box.first, '600');
      await t.enterText(box.last, '78');
      await t.pumpAndSettle();
      expect(d.has('posting-entry-why'), isTrue);
      await d.tap('posting-entry-save');
      expect(d.say('posting-entry-error'), "Say why the rate was changed: SAR "
          "78, today's Daily ROE is 77. Nothing was saved.");
      expect(d.server.corrections, isEmpty);
      await d.text('posting-entry-why', 'Agreed with the agent');
      await d.tap('posting-entry-save');
      final sent = d.server.corrections.single;
      expect(sent.pricedAt!.fx, (currency: 'SAR', amount: '600', rate: '78'));
      expect(sent.roeReason, 'Agreed with the agent');
      expect(sent.pricing, isNull, reason: 'a visa has no way to charge');
      expect(d.server.rows['1']!.salePkr, 46800);
    });

    testWidgets('is never asked about the rate it was saved at', (t) async {
      final d = await PostingDesk.open(t, [
        visa('1', sale: 45600,
            at: (currency: 'SAR', amount: '600', rate: '76')),
      ], visas: true);
      await d.tap('posting-view-all');
      await d.tap('posting-view-1');
      await d.tap('posting-entry-edit');
      expect(d.has('posting-entry-why'), isFalse);
      await d.text('posting-entry-visaType', 'Umrah Plus');
      await d.tap('posting-entry-save');
      expect(d.server.corrections.single.fields, {'visaType': 'Umrah Plus'});
      expect(d.server.corrections.single.pricedAt, isNull);
    });
  });
}
