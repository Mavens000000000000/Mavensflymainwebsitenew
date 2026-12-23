// Pictures of the Posting Center's page, in the console's own letters and
// with the menu and the top bar round it:
//   build/test-output/posting-page/<name>-<width>x<height>.png
//
// Every name, passport and account is made up.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/service_posting.dart';

import 'support/fake_import_server.dart';
import 'support/fake_posting_server.dart';
import 'support/made_up_sign_in.dart';
import 'support/posting_frame.dart';
import 'support/vendor_master.dart';

const _low = Size(1366, 650), _phone = Size(390, 664);

FakePostingServer _server() {
  final s = FakePostingServer({for (final r in ordinaryDay()) r.id: r})
    ..batches = const [
      PostingBatch('visas.xlsx', 'Test Visa Desk', '2026-12-20T08:00:00Z',
          12, 12, 0, 0),
    ];
  ordinaryChecks(s);
  return s;
}

FakePostingServer _ceo() => _server()..canDelete = true..canFullImport = true;

/// Presses [keys] one after the other. One that is not on the screen may
/// stand behind "More", the ticks of a phone, or in a folded notice.
Future<void> _press(PostingFrame p, List<String> keys) async {
  for (final k in keys) {
    for (final door in [
      if (k.startsWith('posting-view-')) 'posting-more-views',
      'posting-more', 'posting-bar-more', 'posting-sync-alert',
      'posting-missing-dates-alert',
    ]) {
      if (!p.has(k) && p.has(door)) await p.tap(door);
    }
    k.startsWith('posting-row-') ? await p.tick(k) : await p.tap(k);
  }
}

/// With `--dart-define=EVERY=true`: every state on every screen staff have.
const _every = bool.fromEnvironment('EVERY');

void main() {
  setUpAll(signInMadeUp);
  setUp(() => debugDisableShadows = false);

  void shot(String name, Size size,
      {FakePostingServer Function() server = _server,
      bool desk = false,
      bool night = false,
      List<String> press = const [],
      Future<void> Function(PostingFrame p)? then}) {
    final at = '$name-${size.width.toInt()}x${size.height.toInt()}';
    testWidgets(at, (t) => withVendorMaster(const {
          'V1': ['visas'],
          'V2': ['hotels'],
        }, () async {
      final p = await PostingFrame.open(t,
          size: size, server: server(), desk: desk, night: night,
          file: () async => (
                name: 'stays-jan.csv',
                bytes: Uint8List.fromList(
                    utf8.encode('Guest name,Hotel\nTest Guest One,x\n')),
              ));
      await _press(p, press);
      await then?.call(p);
      debugPrint('$at: ${p.wholeRows} rows, post ${p.sees('posting-post')}, '
          'ticks ${p.sees('posting-picked')} ${t.takeException()}');
      await p.shot('posting-page/$at.png', ratio: size.width < 700 ? 2 : 1);
      debugDisableShadows = true;
    }));
  }

  // An ordinary day, on every screen staff have.
  for (final size in const [
    _low, Size(1280, 720), Size(1920, 969), _phone, Size(360, 740),
  ]) {
    shot('day', size);
  }
  const notices = ['posting-missing-dates-alert', 'posting-sync-alert'];
  for (final size in [_low, _phone]) {
    shot('notices', size, press: notices);
    shot('more', size, press: ['posting-more']);
    shot('ceo', size, server: _ceo, press: ['posting-more']);
    shot('night', size, night: true, press: ['posting-row-6']);
    shot('desk', size,
        desk: true,
        server: () => _server()..canPost = false);
    shot('empty', size, server: () => FakePostingServer({}));
    shot('error', size,
        server: () => FakePostingServer({})..failBoard = 'No connection.');
  }
  shot('bar', _phone, press: ['posting-row-6', 'posting-bar-more']);
  // Whose bill a posted visa is: the visa vendors, the others one press on.
  for (final size in const [_low, _phone]) {
    for (final night in const [false, true]) {
      shot('vendors${night ? '-night' : ''}', size,
          night: night,
          server: () => FakePostingServer({
                '2': visaRow('2', 'Test Traveller One',
                    cost: 30000, dates: ('2027-01-10', '2027-01-25')),
              }),
          press: const [
            'posting-view-posted', 'posting-view-2', 'posting-entry-edit',
            'posting-entry-vendor',
          ]);
    }
  }
  shot('views', _low, press: ['posting-more-views']);
  // The hotel list as its server sends it, and what is posted.
  for (final size in const [_low, Size(1280, 720), Size(1920, 969), _phone]) {
    shot('hotel', size,
        server: FakeImportServer.new, press: ['posting-service-hotel']);
    shot('posted', size, press: ['posting-view-posted']);
  }
  shot('steps', const Size(1280, 960));
  // A stay whose rooms the sheet has only words for: in the list, in its
  // window, and the box that asks for the number.
  FakePostingServer rooms() => FakePostingServer({
        for (var i = 1; i < 6; i++)
          '$i': hotelRow('$i', 'Test Guest $i', agent: 'AG1', sale: 90000,
              city: 'Makkah', rooms: i == 1 ? 0 : 2,
              unreadRooms: i == 1 ? '2 rooms' : ''),
      });
  for (final size in const [_low, Size(360, 740)]) {
    const hotel = 'posting-service-hotel';
    shot('unread', size, server: rooms, press: [hotel]);
    shot('unread-view', size, server: rooms, press: [hotel, 'posting-view-1']);
    shot('unread-pencil', size,
        server: rooms, press: [hotel, 'posting-edit-1']);
  }
  if (_every) {
    FakePostingServer viewer() => _server()
      ..canPost = false
      ..canImport = false
      ..canSetDates = false;
    FakePostingServer twin() => _server()
      ..twin = (
        words: 'This is the same booking as row 4 of visa-dec.xlsx (Test '
            'Traveller Three, ZZ0000004, Umrah), posted on MF-INV-1. Nothing '
            'was saved.',
        ids: ['4'],
      );
    FakePostingServer aside() => FakePostingServer({
          '5': visaRow('5', 'Test Traveller Four', back: true, aside: true),
          '6': visaRow('6', 'Test Traveller Five', invoice: '',
              errors: ['Passport number is missing.']),
        });
    FakeImportServer asks() =>
        FakeImportServer(answer: likeCheckAnswer(of: 9));
    const hotel = 'posting-service-hotel';
    for (final size in const [
      _low, Size(1280, 720), Size(1920, 969), _phone, Size(360, 740),
    ]) {
      void every(String name, List<String> press,
              {FakePostingServer Function() server = _server,
              bool desk = false,
              bool night = false,
              Future<void> Function(PostingFrame p)? then}) =>
          shot('every/$name', size,
              press: press, server: server, desk: desk, night: night,
              then: then);

      every('01-day', const []);
      every('02-notices',
          const ['posting-missing-dates-alert', 'posting-sync-alert']);
      every('03-ceo', const ['posting-row-5'], server: _ceo);
      every('04-desk', const [], desk: true,
          server: () => _server()..canPost = false);
      every('05-viewer', const ['posting-sync-alert'], desk: true,
          server: viewer);
      every('06-night', const ['posting-row-6'], night: true);
      every('07-empty', const [], server: () => FakePostingServer({}));
      every('08-error', const [],
          server: () => FakePostingServer({})..failBoard = 'No connection.');
      every('09-posted', const ['posting-view-posted']);
      every('10-failed', const ['posting-view-failed'], server: aside);
      every('11-aside', const ['posting-view-aside'], server: aside);
      every('12-ticks', const [
        'posting-row-5', 'posting-row-6', 'posting-view-unallocated',
      ]);
      every('13-full-screen', const ['posting-view-more']);
      every('14-view', const ['posting-view-5']);
      every('15-view-failed', const ['posting-view-failed', 'posting-view-6'],
          server: aside);
      every('16-edit', const ['posting-view-5', 'posting-entry-edit']);
      every('17-edit-posted', const [
        'posting-view-posted', 'posting-view-2', 'posting-entry-edit',
      ]);
      every('18-pencil', const ['posting-edit-5']);
      every('19-pencil-twin', const ['posting-edit-5'], server: twin,
          then: (p) async {
        await p.text('posting-edit-visaType', 'Tourist');
        await p.tap('posting-edit-save');
      });
      every('20-reverse', const ['posting-view-posted', 'posting-reverse-2']);
      every('21-set-aside', const ['posting-delete-5']);
      every('22-delete', const ['posting-delete-5'], server: _ceo);
      every('23-history', const ['posting-history-open']);
      every('24-manual-check', const ['posting-sync-alert-check']);
      every('25-came-back', const ['posting-sync-alert-view']);
      every('26-missing-dates', const ['posting-missing-dates-open']);
      every('27-hotel', const [hotel], server: FakeImportServer.new);
      every('28-check-asks', const [hotel, 'posting-import'], server: asks);
      every('29-check-answered',
          const [hotel, 'posting-import', 'posting-like-fill-all'],
          server: asks);
      every('30-not-filled', const [
        hotel, 'posting-import', 'posting-like-fill-all',
        'posting-preview-import',
      ], server: () => asks()
        ..gone = {3: 'It was posted meanwhile (MF-INV-20261222-0009).'});
      every('31-refused', const [hotel, 'posting-import'],
          server: () => FakeImportServer()
            ..refuse = 'The sheet has no column for Guest name.');
      every('32-unread', const [hotel, 'posting-edit-1'], server: rooms);
      every('33-post-window', const ['posting-row-6', 'posting-post']);
    }
  }
  // Two ticked, and one of them not in this view.
  for (final size in [_low, const Size(1280, 720), _phone]) {
    shot('ticks', size, server: size == _phone ? _server : _ceo, press: [
      'posting-row-5', 'posting-row-6', 'posting-view-unallocated',
    ]);
  }
}
