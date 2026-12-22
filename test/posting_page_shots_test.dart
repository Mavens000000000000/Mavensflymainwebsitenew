// Pictures of the Posting Center's page, in the console's own letters and
// with the menu and the top bar round it:
//   build/test-output/posting-page/<name>-<width>x<height>.png
//
// Every name, passport and account is made up.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/service_posting.dart';

import 'support/fake_import_server.dart';
import 'support/fake_posting_server.dart';
import 'support/posting_frame.dart';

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

Future<void> _press(PostingFrame p, List<String> keys) async {
  for (final k in keys) {
    k.startsWith('posting-row-') ? await p.tick(k) : await p.tap(k);
  }
}

void main() {
  setUp(() => debugDisableShadows = false);

  void shot(String name, Size size,
      {FakePostingServer Function() server = _server,
      bool desk = false,
      bool night = false,
      List<String> press = const []}) {
    final at = '$name-${size.width.toInt()}x${size.height.toInt()}';
    testWidgets(at, (t) async {
      final p = await PostingFrame.open(t,
          size: size, server: server(), desk: desk, night: night);
      await _press(p, press);
      debugPrint('$at: ${p.wholeRows} rows, post ${p.sees('posting-post')}, '
          'ticks ${p.sees('posting-picked')} ${t.takeException()}');
      await p.shot('posting-page/$at.png', ratio: size.width < 700 ? 2 : 1);
      debugDisableShadows = true;
    });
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
  // Two ticked, and one of them not in this view.
  for (final size in [_low, const Size(1280, 720), _phone]) {
    shot('ticks', size, server: size == _phone ? _server : _ceo, press: [
      'posting-row-5', 'posting-row-6', 'posting-view-unallocated',
    ]);
  }
}
