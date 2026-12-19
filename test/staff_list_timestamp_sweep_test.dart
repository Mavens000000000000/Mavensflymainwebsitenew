/// Same-pattern sweep (second batch) for the staff-list Timestamp crash
/// (web admin, User Management, 2026-11-16).
///
/// The first fix replaced `DateTime.tryParse(x as String? …)` with a
/// local `_dt` helper in `cms_models.dart` + `booking.dart`. The same
/// trap survived in six more model files — 18 hits — and any list
/// mapping those docs through `fromMap` could crash the same way: a
/// Firestore Timestamp (written by the staff app's
/// `FieldValue.serverTimestamp()` or the web console) thrown at a
/// `String?` cast gives `type 'Timestamp' is not a subtype of type
/// 'String?'` and kills the whole list.
///
/// This file covers the sweep: `hotel_procurement.dart` (9),
/// `finance_models.dart` (3), `sheet_connection.dart` (2),
/// `vendor.dart` (2), `group_ticket.dart` (1), `inquiry.dart` (1).
///
/// One deliberate difference: `vendor.dart` already had its own
/// `_dateFrom` helper (Timestamp via `toDate()`, String, DateTime,
/// null — written for `lastGatewayAttemptAt`), so the two swept
/// fields there use `_dateFrom`, not a second `_dt`. It does not
/// accept millis ints — no writer writes millis for these fields —
/// so the vendor tests below do not assert a millis case.
///
/// Fail-before (by construction): on the pre-fix files, the Timestamp
/// cases below throw the exact device error. The String / null cases
/// already passed and must keep passing.
///
/// Pure model tests — no Firebase app, no pump. `Timestamp` is a pure
/// value class; `Timestamp.fromDate` needs no initialisation.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/models/group_ticket.dart';
import 'package:mavensfly/data/models/hotel_procurement.dart';
import 'package:mavensfly/data/models/inquiry.dart';
import 'package:mavensfly/data/models/sheet_connection.dart';
import 'package:mavensfly/data/models/vendor.dart';

Timestamp _ts(int year, int month, int day,
        [int hour = 0, int minute = 0]) =>
    Timestamp.fromDate(DateTime.utc(year, month, day, hour, minute));

void main() {
  group('StatusEvent.fromMap at (hotel_procurement)', () {
    test('Timestamp at parses — the crash shape', () {
      final e = StatusEvent.fromMap({
        'status': 'new',
        'at': _ts(2026, 11, 10, 5, 30),
        'note': '',
      });
      expect(e.at.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
    });

    test('ISO-string at still parses (existing behaviour)', () {
      final e = StatusEvent.fromMap({
        'status': 'new',
        'at': '2026-11-10T05:30:00.000Z',
        'note': '',
      });
      expect(e.at.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
    });

    test('missing / null / garbage at falls back to DateTime(2000)', () {
      expect(
        StatusEvent.fromMap({'status': 'new', 'note': ''}).at,
        DateTime(2000),
      );
      expect(
        StatusEvent.fromMap({'status': 'new', 'at': null, 'note': ''}).at,
        DateTime(2000),
      );
      expect(
        StatusEvent.fromMap(
          {'status': 'new', 'at': 'not-a-date', 'note': ''},
        ).at,
        DateTime(2000),
      );
    });
  });

  group('HotelRequest.fromMap checkIn / checkOut / createdAt', () {
    Map<String, dynamic> req({
      required dynamic checkIn,
      required dynamic checkOut,
      dynamic createdAt,
    }) =>
        {
          'number': 'MF-REQ-TEST-0001',
          'customerName': 'Test Customer',
          'phone': '03001234567',
          'city': 'Test City',
          'checkIn': checkIn,
          'checkOut': checkOut,
          'createdAt': createdAt,
        };

    test('Timestamp checkIn / checkOut / createdAt parse', () {
      final r = HotelRequest.fromMap(
        'req-1',
        req(
          checkIn: _ts(2026, 12, 1),
          checkOut: _ts(2026, 12, 5),
          createdAt: _ts(2026, 11, 10, 5, 30),
        ),
      );
      expect(r.hasCheckIn, isTrue);
      expect(r.hasCheckOut, isTrue);
      expect(r.checkIn.toUtc(), DateTime.utc(2026, 12, 1));
      expect(r.checkOut.toUtc(), DateTime.utc(2026, 12, 5));
      expect(r.createdAt!.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
    });

    test('ISO-string dates still parse (existing behaviour)', () {
      final r = HotelRequest.fromMap(
        'req-1',
        req(
          checkIn: '2026-12-01T00:00:00.000Z',
          checkOut: '2026-12-05T00:00:00.000Z',
          createdAt: '2026-11-10T05:30:00.000Z',
        ),
      );
      expect(r.hasCheckIn, isTrue);
      expect(r.hasCheckOut, isTrue);
      expect(r.checkIn.toUtc(), DateTime.utc(2026, 12, 1));
      expect(r.checkOut.toUtc(), DateTime.utc(2026, 12, 5));
      expect(r.createdAt!.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
    });

    test('null checkIn / checkOut are invalid, dates fall back to 2000',
        () {
      final r = HotelRequest.fromMap(
        'req-1',
        req(checkIn: null, checkOut: null, createdAt: null),
      );
      expect(r.hasCheckIn, isFalse);
      expect(r.hasCheckOut, isFalse);
      expect(r.checkIn, DateTime(2000));
      expect(r.checkOut, DateTime(2000));
      expect(r.createdAt, isNull);
    });

    test('millis-int checkIn / checkOut parse', () {
      final inMs = DateTime.utc(2026, 12, 1).millisecondsSinceEpoch;
      final outMs = DateTime.utc(2026, 12, 5).millisecondsSinceEpoch;
      final r = HotelRequest.fromMap(
        'req-1',
        req(checkIn: inMs, checkOut: outMs),
      );
      expect(r.hasCheckIn, isTrue);
      expect(r.hasCheckOut, isTrue);
      expect(r.checkIn.toUtc(), DateTime.utc(2026, 12, 1));
      expect(r.checkOut.toUtc(), DateTime.utc(2026, 12, 5));
    });
  });

  group('VendorQuote.fromMap reviewedAt / respondedAt / syncedAt', () {
    test('Timestamps parse', () {
      final q = VendorQuote.fromMap('q-1', {
        'requestNumber': 'MF-REQ-TEST-0001',
        'vendorId': 'v-1',
        'vendorName': 'Test Vendor',
        'reviewedAt': _ts(2026, 11, 10, 5, 30),
        'respondedAt': _ts(2026, 11, 11, 5, 30),
        'syncedAt': _ts(2026, 11, 12, 5, 30),
      });
      expect(q.reviewedAt!.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
      expect(q.respondedAt!.toUtc(), DateTime.utc(2026, 11, 11, 5, 30));
      expect(q.syncedAt!.toUtc(), DateTime.utc(2026, 11, 12, 5, 30));
    });

    test('missing dates stay null, never throw', () {
      final q = VendorQuote.fromMap('q-1', {
        'requestNumber': 'MF-REQ-TEST-0001',
        'vendorId': 'v-1',
        'vendorName': 'Test Vendor',
      });
      expect(q.reviewedAt, isNull);
      expect(q.respondedAt, isNull);
      expect(q.syncedAt, isNull);
    });
  });

  group('FinTxn.fromMap date / createdAt (finance_models)', () {
    test('Timestamp date / createdAt parse', () {
      final t = FinTxn.fromMap('txn-1', {
        'voucher': 'payment',
        'date': _ts(2026, 11, 10, 5, 30),
        'debitAccountId': 'acc-1',
        'creditAccountId': 'acc-2',
        'amountPkr': 1000,
        'createdAt': _ts(2026, 11, 10, 6, 30),
      });
      // The voucher date reads on the Pakistan wall clock (05:30 UTC is
      // 10:30 in Lahore), whatever zone this machine is in, and goes
      // back as the same instant.
      expect(t.date, DateTime(2026, 11, 10, 10, 30));
      expect(t.toMap()['date'], '2026-11-10T05:30:00.000Z');
      expect(t.createdAt!.toUtc(), DateTime.utc(2026, 11, 10, 6, 30));
    });

    test('ISO-string dates still parse (existing behaviour)', () {
      final t = FinTxn.fromMap('txn-1', {
        'voucher': 'payment',
        'date': '2026-11-10T05:30:00.000Z',
        'debitAccountId': 'acc-1',
        'creditAccountId': 'acc-2',
        'amountPkr': 1000,
        'createdAt': '2026-11-10T06:30:00.000Z',
      });
      expect(t.date, DateTime(2026, 11, 10, 10, 30));
      expect(t.toMap()['date'], '2026-11-10T05:30:00.000Z');
      expect(t.createdAt!.toUtc(), DateTime.utc(2026, 11, 10, 6, 30));
    });

    test('null date falls back to DateTime(2000), null createdAt is null',
        () {
      final t = FinTxn.fromMap('txn-1', {
        'voucher': 'payment',
        'date': null,
        'debitAccountId': 'acc-1',
        'creditAccountId': 'acc-2',
        'amountPkr': 1000,
        'createdAt': null,
      });
      expect(t.date, DateTime(2000));
      expect(t.createdAt, isNull);
    });
  });

  group('BookingFile.fromMap createdAt (finance_models)', () {
    test('Timestamp createdAt parses', () {
      final f = BookingFile.fromMap('file-1', {
        'fileNo': 'FILE-TEST-0001',
        'customerName': 'Test Customer',
        'createdAt': _ts(2026, 11, 10, 5, 30),
      });
      expect(f.createdAt!.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
    });

    test('missing createdAt stays null, never throws', () {
      final f = BookingFile.fromMap('file-1', {
        'fileNo': 'FILE-TEST-0001',
        'customerName': 'Test Customer',
      });
      expect(f.createdAt, isNull);
    });
  });

  group('SheetConnection.fromMap lastSyncAt / createdAt', () {
    test('Timestamps parse', () {
      final c = SheetConnection.fromMap('conn-1', {
        'name': 'Test Sheet',
        'lastSyncAt': _ts(2026, 11, 10, 5, 30),
        'createdAt': _ts(2026, 11, 10, 6, 30),
      });
      expect(c.lastSyncAt!.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
      expect(c.createdAt!.toUtc(), DateTime.utc(2026, 11, 10, 6, 30));
    });

    test('missing dates stay null, never throw', () {
      final c = SheetConnection.fromMap('conn-1', {'name': 'Test Sheet'});
      expect(c.lastSyncAt, isNull);
      expect(c.createdAt, isNull);
    });
  });

  group('Vendor.fromMap lastSyncAt / lastTabSyncAt (via _dateFrom)', () {
    test('Timestamps parse', () {
      final v = Vendor.fromMap('v-1', {
        'name': 'Test Vendor',
        'lastSyncAt': _ts(2026, 11, 10, 5, 30),
        'lastTabSyncAt': _ts(2026, 11, 11, 5, 30),
      });
      expect(v.lastSyncAt!.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
      expect(v.lastTabSyncAt!.toUtc(), DateTime.utc(2026, 11, 11, 5, 30));
    });

    test('ISO-string dates still parse (existing behaviour)', () {
      final v = Vendor.fromMap('v-1', {
        'name': 'Test Vendor',
        'lastSyncAt': '2026-11-10T05:30:00.000Z',
        'lastTabSyncAt': '2026-11-11T05:30:00.000Z',
      });
      expect(v.lastSyncAt!.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
      expect(v.lastTabSyncAt!.toUtc(), DateTime.utc(2026, 11, 11, 5, 30));
    });

    test('missing dates stay null, never throw', () {
      final v = Vendor.fromMap('v-1', {'name': 'Test Vendor'});
      expect(v.lastSyncAt, isNull);
      expect(v.lastTabSyncAt, isNull);
    });
  });

  group('GroupTicket.fromMap createdAt', () {
    test('Timestamp createdAt parses', () {
      final g = GroupTicket.fromMap('gt-1', {
        'tripType': 'oneWay',
        'createdAt': _ts(2026, 11, 10, 5, 30),
      });
      expect(g.createdAt!.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
    });

    test('missing createdAt stays null, never throws', () {
      final g = GroupTicket.fromMap('gt-1', {'tripType': 'oneWay'});
      expect(g.createdAt, isNull);
    });
  });

  group('Inquiry.fromMap createdAt', () {
    test('Timestamp createdAt parses', () {
      final i = Inquiry.fromMap('inq-1', {
        'name': 'Test Customer',
        'phone': '03001234567',
        'message': 'Test inquiry',
        'createdAt': _ts(2026, 11, 10, 5, 30),
      });
      expect(i.createdAt!.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
    });

    test('missing createdAt stays null, never throws', () {
      final i = Inquiry.fromMap('inq-1', {
        'name': 'Test Customer',
        'phone': '03001234567',
        'message': 'Test inquiry',
      });
      expect(i.createdAt, isNull);
    });
  });
}
