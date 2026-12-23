// Pictures of the posting window, the pencil and the entry window with
// hotel stays priced in riyals, on a laptop and on two phones, with the
// console's own fonts and theme:
//   build/test-output/posting-prices/<name>-<width>.png
//
// Every guest, hotel, account and price is made up.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/service_posting.dart';

import 'support/fake_posting_server.dart';
import 'support/posting_desk.dart';
import 'support/test_output.dart';

const _laptop = Size(1280, 800);
const _phone = Size(390, 844), _smallPhone = Size(360, 780);

const _account = 'Test Tours One';

/// The five stays of the approved picture: one ready, one whose rooms
/// nobody wrote, one sold as a total in rupees, one with a price from the
/// day the riyal stood at 76, and one whose dates are the wrong way round.
List<PostingRow> _five() => [
      hotelRow('2', 'Traveller One', agent: 'AG1', agentName: _account),
      hotelRow('3', 'Traveller Two', agent: 'AG1', agentName: _account,
          hotel: 'Sample Plaza Madinah', checkIn: '2027-01-14',
          checkOut: '2027-01-20', rooms: 0, guests: 2),
      hotelRow('4', 'Traveller Three', agent: 'AG1', agentName: _account,
          hotel: 'Sample Plaza Madinah', checkIn: '2027-01-14',
          checkOut: '2027-01-17', rooms: 1, guests: 2),
      hotelRow('5', 'Traveller Four', agent: 'AG1', agentName: _account,
          price: sar(470, roe: '76')),
      hotelRow('6', 'Traveller Five', agent: 'AG1', agentName: _account, checkIn: '2027-01-14',
          checkOut: '2027-01-10', rooms: 1, guests: 2,
          errors: const ['Check-out is before check-in.']),
    ];

extension on PostingDesk {
  /// The header of the approved picture.
  Future<void> fill() =>
      header(basis: 'Per room per night', rate: 470, cost: 400);

  Future<void> shot(String name) async {
    // The typing cursor would blink in and out of the picture.
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull, reason: '$name at ${size.width}');
    final boundary =
        t.renderObject<RenderRepaintBoundary>(key('shot'));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      testOutputFile('posting-prices/$name-${size.width.toInt()}.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }
}

void _each(String what, List<PostingRow> Function() rows,
    Future<void> Function(PostingDesk s) draw) {
  for (final size in const [_laptop, _phone, _smallPhone]) {
    testWidgets('$what, ${size.width.toInt()} wide', (t) async {
      // Real shadows, not the solid frames tests draw in their place.
      debugDisableShadows = false;
      try {
        await draw(await PostingDesk.open(t, rows(),
            size: size,
            pixels: 2,
            profit: true,
            before: (s) => s.agents = const [
                  PostingAgent('AG1', _account, code: 'AG-0007'),
                  PostingAgent('AG2', 'Test Tours Two', code: 'AG-0012'),
                ]));
      } finally {
        debugDisableShadows = true;
      }
    });
  }
}

void main() {
  _each('the posting window with five hotel stays in riyals', _five,
      (s) async {
    await s.post();
    await s.shot('01-opened');
    await s.fill();
    await s.top();
    await s.shot('02-header-filled');
    // Two rates typed by hand before: Apply says so.
    await s.text('post-rate-2', '450');
    await s.text('post-rate-3', '460');
    await s.tap('post-apply-all');
    await s.shot('03-question-saved-price');
    await s.tap('post-ask-priced-no');
    // Traveller Three was sold as a total, in rupees, and has no vendor yet.
    await s.tap('post-sum-basis-4');
    await s.press('Total for the stay');
    await s.tap('post-rate-switch-4');
    await s.text('post-rate-4', '50000');
    await s.text('post-cost-4', '');
    await s.tap('post-vendor-4');
    await s.press('No vendor yet');
    await s.top();
    await s.shot('04-applied');
    await s.t.drag(s.key('post-page'), Offset(0, s.phone ? -560 : -330));
    await s.t.pumpAndSettle();
    await s.shot('05-applied-the-rows');
    await s.t.drag(s.key('post-page'), Offset(0, s.phone ? -620 : -900));
    await s.t.pumpAndSettle();
    await s.shot('06-applied-more-rows');
    if (s.phone) {
      await s.t.drag(s.key('post-page'), const Offset(0, -3000));
      await s.t.pumpAndSettle();
      await s.shot('07-applied-the-end');
    }
    expect(s.say('post-total'), 'PKR 625,280');
    expect(s.say('post-ready'), '3');
    expect(s.say('post-held'), '2');
  });

  _each('77 typed as the price', () => _five().sublist(0, 3), (s) async {
    await s.post();
    await s.choose('post-rate-currency', 'SAR');
    await s.choose('post-rate-basis', 'Per room per night');
    await s.text('post-rate-all', '77');
    await s.tap('post-apply-all');
    await s.shot('08-question-77');
  });

  _each('a changed rate of exchange', () => _five().sublist(0, 3), (s) async {
    await s.post();
    await s.fill();
    await s.text('post-rate-roe', '78');
    await s.tap('post-apply-all');
    await s.top();
    await s.shot('09-why-this-rate');
    await s.text('post-reason-SAR|78', 'Agreed with the agent');
    await s.top();
    await s.shot('10-why-this-rate-said');
  });

  _each('how it is charged, chosen last', () => [
        hotelRow('2', 'Traveller One', agent: 'AG1', agentName: _account),
        hotelRow('4', 'Traveller Three', agent: 'AG1', agentName: _account,
            hotel: 'Sample Plaza Madinah', checkIn: '2027-01-14',
            checkOut: '2027-01-17', rooms: 1, guests: 2),
      ], (s) async {
    await s.post();
    await s.choose('post-rate-currency', 'SAR');
    await s.text('post-rate-2', '470');
    await s.text('post-rate-4', '520');
    await s.top();
    await s.choose('post-rate-basis', 'Per room per night');
    await s.see('post-behind');
    await s.shot('19-chosen-last');
    await s.tap('post-follow');
    await s.shot('20-chosen-last-pressed');
  });

  _each('the pencil on a hotel stay', () => [
        hotelRow('2', 'Traveller One', agent: 'AG1', agentName: _account, price: sar(470)),
        hotelRow('3', 'Traveller Two', agent: 'AG1', agentName: _account, rooms: 0, guests: 2,
            checkIn: '2027-01-14', checkOut: '2027-01-20'),
        hotelRow('4', 'Traveller Three', agent: 'AG1', agentName: _account, sale: 289520),
      ], (s) async {
    await s.tap('posting-edit-2');
    await s.shot('11-pencil');
    await s.text('posting-edit-rooms', '3');
    await s.shot('12-pencil-rooms-corrected');
    await s.press('Cancel');
    await s.tap('posting-edit-3');
    await s.choose('posting-edit-price-basis', 'Per room per night');
    await s.choose('posting-edit-price-currency', 'SAR');
    await s.text('posting-edit-salePkr', '470');
    await s.tap('posting-edit-save');
    await s.shot('13-pencil-rooms-not-stated');
    await s.press('Cancel');
    await s.tap('posting-edit-4');
    await s.shot('14-pencil-total');
  });

  _each('the window of a hotel stay', () => [
        hotelRow('2', 'Traveller One', agent: 'AG1', agentName: _account, city: 'Makkah',
            price: sar(470), costPrice: sar(400), vendor: 'V1',
            invoice: 'MF-INV-20261222-0003'),
        hotelRow('3', 'Traveller Two', agent: 'AG1', agentName: _account, city: 'Makkah',
            price: sar(470)),
      ], (s) async {
    await s.tap('posting-view-all');
    await s.tap('posting-view-2');
    await s.shot('15-view');
    await s.tap('posting-entry-edit');
    await s.shot('16-edit-posted');
    await s.t.ensureVisible(s.key('posting-entry-reason'));
    await s.t.pumpAndSettle();
    await s.shot('17-edit-posted-cost');
    await s.press('Close');
    await s.tap('posting-view-3');
    await s.tap('posting-entry-edit');
    await s.text('posting-entry-price-roe', '78');
    await s.tap('posting-entry-save');
    await s.shot('18-edit-why-this-rate');
  });
}
