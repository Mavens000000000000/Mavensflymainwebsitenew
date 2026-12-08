/// Stored moments on the Procurement Desk, read on this computer's
/// clock.
///
/// The database keeps UTC text. A date picked without an hour on a
/// Lahore computer is stored as 19:00 UTC of the day before, so any
/// screen that prints the stored text, or cuts the day out of it, names
/// the wrong day. These tests pin the places that did.
///
/// Run with TZ=Asia/Karachi as well as plainly. On a machine whose
/// clock is UTC the old code passed most of these by accident; each
/// case that depends on the zone says what it expects under both.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/admin_hotel_desk.dart';
import 'package:mavensfly/features/admin/vendor_pipeline_dialogs.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';
import 'package:mavensfly/features/procurement/new_request_dialog.dart';

final _offset = DateTime(2026, 12, 10).timeZoneOffset;
final _lahore = _offset == const Duration(hours: 5);
final _utc = _offset == Duration.zero;

/// One instant reads differently on a Lahore computer and on a UTC
/// one, and both readings are right. Any other zone is not checked.
void expectOnThisClock(String actual,
    {required String lahore, required String utc}) {
  if (_lahore) {
    expect(actual, lahore, reason: 'on a Lahore computer');
  } else if (_utc) {
    expect(actual, utc, reason: 'on a UTC computer');
  } else {
    markTestSkipped('Only Asia/Karachi and UTC are checked; this '
        'computer is at $_offset.');
  }
}

Map<String, dynamic> _deskRequest(DateTime now, {String campaignId = ''}) =>
    deskRequestDocument(
      service: 'hotel',
      number: 'MF-REQ-20261210-0042',
      customerName: '  Ayesha Khan ',
      phone: ' 0300 1234567 ',
      email: ' Ayesha.Khan@Example.COM ',
      campaignId: campaignId,
      campaignName: campaignId.isEmpty ? '' : 'Winter Umrah',
      vendors: 'auto',
      destination: 'Makkah',
      serviceType: 'Ajyad',
      requirements: 'Area / Hotel name: Ajyad',
      details: const {
        'hotelName': 'Ajyad',
        'checkIn': '2026-12-24',
        'checkOut': '2026-12-28',
        'rooms': '2',
        'pax': '4',
      },
      source: 'desk',
      now: now,
    );

void main() {
  group('the request box prints a stored moment on this clock', () {
    test('a date picked without an hour is that day, and only the day',
        () {
      // What a form on THIS computer stores for "10 Dec": local
      // midnight, as UTC text. Whatever the zone, it must read 10 Dec.
      final stored = DateTime(2026, 12, 10).toUtc().toIso8601String();
      expect(submittedValueText(stored), '10 Dec 2026');
    });

    test('the text a Lahore computer stored for 10 Dec', () {
      // On a UTC computer the same instant is 19:00 on the 9th, and
      // that is the honest reading there.
      expectOnThisClock(submittedValueText('2026-12-09T19:00:00.000Z'),
          lahore: '10 Dec 2026', utc: '9 Dec 2026, 19:00');
      expectOnThisClock(submittedValueText('2026-12-23T19:00:00.000Z'),
          lahore: '24 Dec 2026', utc: '23 Dec 2026, 19:00');
    });

    test('a moment with an hour keeps its hour (Submitted, updated)', () {
      expectOnThisClock(submittedValueText('2026-12-09T20:14:00.000Z'),
          lahore: '10 Dec 2026, 01:14', utc: '9 Dec 2026, 20:14');
      expectOnThisClock(submittedValueText('2026-12-31T21:30:05.123Z'),
          lahore: '1 Jan 2027, 02:30', utc: '31 Dec 2026, 21:30');
    });

    test('a desk-made date carries no zone and already reads right', () {
      expect(submittedValueText('2026-12-24T00:00:00.000'), '24 Dec 2026');
      expect(submittedValueText('2026-12-24T14:30:00.000'),
          '24 Dec 2026, 14:30');
    });

    test('everything that is not a full moment prints as typed', () {
      for (final typed in const [
        'MF-REQ-20261210-0042',
        '+92 300 1234567',
        '03001234567',
        '2026-12-10',
        '2026-12-10 morning flight preferred',
        '2026-12-10T10:00 call the customer back',
        '2026-12-10Tuesday',
        // Dart does not refuse month 13 or hour 25, it rolls them
        // forward into a real but different date. These are not moments.
        '2026-13-45T25:61',
        '2026-02-30T00:00:00.000',
        '2026-12-10T25:00',
        '2026-12-10T10:61',
        '2026-12-10T10:00:75',
        '10 Dec 2026',
        'Ajyad',
        '4',
      ]) {
        expect(submittedValueText(typed), typed);
      }
      expect(submittedValueText(4), '4');
      expect(submittedValueText(true), 'true');
    });

    test('an attached file and a very long note are handled as before',
        () {
      expect(submittedValueText('data:image/png;base64,AAAA'),
          '(attached file)');
      final long = 'x' * 501;
      expect(submittedValueText(long), '${'x' * 500}…');
      expect(submittedValueText('x' * 500), 'x' * 500);
    });

    test('the box prints every value through that one function', () {
      final src =
          File('lib/features/admin/admin_hotel_desk.dart').readAsStringSync();
      expect(src, contains('SelectableText(submittedValueText(v)'));
    });
  });

  group('server stamps on the desk are read on this clock', () {
    test('the mailbox "verified" day', () {
      // A check made on 10 Dec at 01:00 in Lahore.
      expectOnThisClock(verifiedDayText('2026-12-09T20:00:00.000Z'),
          lahore: '10 Dec 2026', utc: '9 Dec 2026');
      // Nothing sent, or text that is not a stamp: cut as it always was.
      expect(verifiedDayText(null), '');
      expect(verifiedDayText(''), '');
      expect(verifiedDayText('unknown'), 'unknown');
    });

    test('the "updated" day of a notification pipeline', () {
      // A save on 10 Dec at 02:00 in Lahore.
      expectOnThisClock(pipelineUpdatedDay('2026-12-09T21:00:00.000Z'),
          lahore: '10 Dec 2026', utc: '9 Dec 2026');
      // Text that is not a stamp keeps its first ten characters, and a
      // short one no longer breaks the row.
      expect(pipelineUpdatedDay('not a stamp at all'), 'not a stam');
      expect(pipelineUpdatedDay('short'), 'short');
    });

    test('quiet hours and upload stamps go through momentOfRaw', () {
      // A release at 08:00 Lahore time is this text on the server.
      expectOnThisClock(momentOfRaw('2026-12-10T03:00:00.000Z'),
          lahore: '10 Dec, 08:00', utc: '10 Dec, 03:00');
      // A passport uploaded on 10 Dec at 01:14 in Lahore.
      expectOnThisClock(momentOfRaw('2026-12-09T20:14:31.000Z'),
          lahore: '10 Dec, 01:14', utc: '9 Dec, 20:14');
      // Both lines sit inside dialogs that read the live database, so
      // the wiring is pinned in the source rather than pumped.
      final src =
          File('lib/features/admin/admin_hotel_desk.dart').readAsStringSync();
      expect(src, contains("momentOfRaw(w['until'])"));
      expect(src, isNot(contains("until \${w['until']}")));
      expect(src, contains('momentOfRaw(uploadedAt)'));
      expect(src, isNot(contains('if (uploadedAt.isNotEmpty) uploadedAt,')));
      expect(src, contains("verifiedDayText(h['emailVerifiedAt'])"));
      final pipelines = File('lib/features/admin/vendor_pipeline_dialogs.dart')
          .readAsStringSync();
      expect(pipelines, contains('pipelineUpdatedDay('));
      expect(pipelines, isNot(contains('.substring(0, 10)}')));
    });
  });

  group('a desk-made request is stamped like every other request', () {
    // 10 Dec 2026 at 21:30 on this computer's clock.
    final now = DateTime(2026, 12, 10, 21, 30);

    test('created and timeline stamps are UTC text ending in Z', () {
      final doc = _deskRequest(now);
      final created = doc['createdAt'] as String;
      final at = ((doc['timeline'] as List).single as Map)['at'] as String;
      expect(created, endsWith('Z'));
      expect(created, now.toUtc().toIso8601String());
      expect(at, created);
      expect(DateTime.parse(created).isAtSameMomentAs(now), isTrue);
      // On a UTC computer the old text was the same moment by accident;
      // on a Lahore one it read five hours late everywhere else.
      expectOnThisClock(created,
          lahore: '2026-12-10T16:30:00.000Z',
          utc: '2026-12-10T21:30:00.000Z');
    });

    test('the queue orders it below a website request made later', () {
      // The desk orders by this text. A website request three hours
      // later is stored as UTC text and must sort after the desk one.
      final desk = _deskRequest(DateTime(2026, 12, 10, 10))['createdAt']
          as String;
      final website =
          DateTime(2026, 12, 10, 13).toUtc().toIso8601String();
      expect(website.compareTo(desk), greaterThan(0));
      // And above one made earlier the same morning.
      final earlier = DateTime(2026, 12, 10, 9).toUtc().toIso8601String();
      expect(earlier.compareTo(desk), lessThan(0));
    });

    test('nothing else that is stored has changed', () {
      final doc = _deskRequest(now);
      expect(doc.keys.toList(), [
        'service', 'number', 'requestRef', 'customerName', 'phone',
        'email', 'routing', 'country', 'city', 'hotelName', 'serviceType',
        'notes', 'checkIn', 'checkOut', 'rooms', 'adults', 'details',
        'source', 'status', 'timeline', 'createdAt',
      ]);
      expect(doc['service'], 'hotel');
      expect(doc['number'], 'MF-REQ-20261210-0042');
      expect(doc['requestRef'], 'MF-REQ-20261210-0042');
      expect(doc['customerName'], 'Ayesha Khan');
      expect(doc['phone'], '0300 1234567');
      expect(doc['email'], 'ayesha.khan@example.com');
      expect(doc['routing'], {'vendors': 'auto'});
      expect(doc['country'], 'Makkah');
      expect(doc['city'], 'Makkah');
      expect(doc['hotelName'], 'Ajyad');
      expect(doc['serviceType'], 'Ajyad');
      expect(doc['notes'], 'Area / Hotel name: Ajyad');
      // The picked days keep the shape they always had: this
      // computer's midnight, with no zone.
      expect(doc['checkIn'], '2026-12-24T00:00:00.000');
      expect(doc['checkOut'], '2026-12-28T00:00:00.000');
      expect(doc['rooms'], 2);
      expect(doc['adults'], 4);
      expect((doc['details'] as Map)['checkIn'], '2026-12-24');
      expect(doc['source'], 'desk');
      expect(doc['status'], 'NEW');
      expect(((doc['timeline'] as List).single as Map)['status'], 'NEW');
    });

    test('a campaign request carries the campaign, and only then', () {
      final doc = _deskRequest(now, campaignId: 'winter-umrah');
      expect(doc['campaignId'], 'winter-umrah');
      expect(doc['campaign'], 'Winter Umrah');
      expect(_deskRequest(now).containsKey('campaignId'), isFalse);
      expect(_deskRequest(now).containsKey('campaign'), isFalse);
    });

    test('the dialog saves the document this function builds', () {
      final src = File('lib/features/procurement/new_request_dialog.dart')
          .readAsStringSync();
      expect(
          src,
          contains(
              "collection('hotelRequests').add(deskRequestDocument("));
      // No stamp in the dialog is written from the local clock's text.
      expect(src, isNot(contains('now.toIso8601String()')));
    });
  });
}
