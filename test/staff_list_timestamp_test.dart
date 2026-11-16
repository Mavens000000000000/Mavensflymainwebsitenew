/// Staff-list Timestamp crash (web admin, User Management, 2026-11-16).
///
/// The owner opened MANAGE → User Management and got:
///   "Could not load the staff list … type 'minified:y_' is not a
///   subtype of type 'String?'"
/// The staff list never loaded.
///
/// Root cause: `StaffMember.fromMap` parsed `createdAt` with
/// `DateTime.tryParse(m['createdAt'] as String? ?? '')`. Any staff doc
/// whose `createdAt` is a real Firestore Timestamp — which is what the
/// staff app writes (`FieldValue.serverTimestamp()`) and what the web
/// console writes — threw on that cast, and because
/// `staffListProvider` maps EVERY doc through `fromMap`, one such doc
/// killed the whole list. Fixed with a local `_dt` helper (same shape
/// as the staff app's `StaffMember._dt`, REG-015, 2026-11-11).
///
/// Same-pattern sweep (same batch): every other
/// `DateTime.tryParse(x as String? …)` date parse in `cms_models.dart`
/// and `booking.dart` now goes through `_dt` too, and
/// `staffListProvider` skips (and logs) any doc that still fails to
/// parse instead of killing the list.
///
/// Fail-before (by construction): on the pre-fix tree, the Timestamp
/// cases below throw `type 'Timestamp' is not a subtype of type
/// 'String?'` — the exact device error. The String / null cases
/// already passed and must keep passing.
///
/// Pure model tests — no Firebase app, no pump. `Timestamp` is a pure
/// value class; `Timestamp.fromDate` needs no initialisation.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking.dart';
import 'package:mavensfly/data/models/cms_models.dart';

Map<String, dynamic> _staffDoc({required dynamic createdAt}) => {
      'name': 'Test Member',
      'department': 'sales',
      'enabled': true,
      'createdAt': createdAt,
      'phone': '03001234567',
      'role': 'staff',
    };

Map<String, dynamic> _bookingDoc({
  required dynamic checkIn,
  required dynamic checkOut,
  required dynamic createdAt,
}) =>
    {
      'requestRef': 'MF-REQ-TEST-0001',
      'packageId': 'pkg-1',
      'packageTitle': 'Test Package',
      'customerName': 'Test Customer',
      'phone': '03001234567',
      'travelers': 2,
      'status': 'pending',
      'checkIn': checkIn,
      'checkOut': checkOut,
      'totalPkr': 100000,
      'createdAt': createdAt,
    };

void main() {
  group('StaffMember.fromMap createdAt (staff-list crash)', () {
    test('Timestamp createdAt parses — the device crash', () {
      final stamp = Timestamp.fromDate(DateTime.utc(2026, 11, 10, 5, 30));
      final m = StaffMember.fromMap(
        'member@mavensflytravel.com',
        _staffDoc(createdAt: stamp),
      );
      expect(m.createdAt, isNotNull);
      expect(m.createdAt!.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
      expect(m.name, 'Test Member');
    });

    test('ISO-string createdAt still parses (existing behaviour)', () {
      final m = StaffMember.fromMap(
        'member@mavensflytravel.com',
        _staffDoc(createdAt: '2026-11-10T05:30:00.000Z'),
      );
      expect(m.createdAt, isNotNull);
      expect(m.createdAt!.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
    });

    test('millis-int createdAt parses', () {
      final ms = DateTime.utc(2026, 11, 10, 5, 30).millisecondsSinceEpoch;
      final m = StaffMember.fromMap(
        'member@mavensflytravel.com',
        _staffDoc(createdAt: ms),
      );
      expect(m.createdAt, isNotNull);
      expect(m.createdAt!.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
    });

    test('missing / null / garbage createdAt is null, never throws', () {
      final missing = Map<String, dynamic>.from(
        _staffDoc(createdAt: '2026-11-10T05:30:00.000Z'),
      )..remove('createdAt');
      expect(
        StaffMember.fromMap('a@mavensflytravel.com', missing).createdAt,
        isNull,
      );
      expect(
        StaffMember.fromMap(
          'a@mavensflytravel.com',
          _staffDoc(createdAt: null),
        ).createdAt,
        isNull,
      );
      expect(
        StaffMember.fromMap(
          'a@mavensflytravel.com',
          _staffDoc(createdAt: 'not-a-date'),
        ).createdAt,
        isNull,
      );
      expect(
        StaffMember.fromMap(
          'a@mavensflytravel.com',
          _staffDoc(createdAt: true),
        ).createdAt,
        isNull,
      );
    });

    test('mixed staff list parses — one Timestamp doc no longer kills it',
        () {
      final docs = [
        _staffDoc(createdAt: Timestamp.fromDate(DateTime.utc(2026, 11, 10))),
        _staffDoc(createdAt: '2026-11-09T04:00:00.000Z'),
        _staffDoc(createdAt: null),
      ];
      final team = [
        for (var i = 0; i < docs.length; i++)
          StaffMember.fromMap('member$i@mavensflytravel.com', docs[i]),
      ];
      expect(team, hasLength(3));
      expect(team[0].createdAt, isNotNull);
      expect(team[1].createdAt, isNotNull);
      expect(team[2].createdAt, isNull);
      expect(team[0].department, Department.sales);
    });
  });

  group('Booking.fromMap dates (same-pattern sweep)', () {
    test('Timestamp checkIn / checkOut / createdAt parse', () {
      final b = Booking.fromMap(
        'bkg-1',
        _bookingDoc(
          checkIn: Timestamp.fromDate(DateTime.utc(2026, 12, 1)),
          checkOut: Timestamp.fromDate(DateTime.utc(2026, 12, 5)),
          createdAt: Timestamp.fromDate(DateTime.utc(2026, 11, 10, 5, 30)),
        ),
      );
      expect(b.checkIn!.toUtc(), DateTime.utc(2026, 12, 1));
      expect(b.checkOut!.toUtc(), DateTime.utc(2026, 12, 5));
      expect(b.createdAt!.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
    });

    test('ISO-string dates still parse (existing behaviour)', () {
      final b = Booking.fromMap(
        'bkg-1',
        _bookingDoc(
          checkIn: '2026-12-01T00:00:00.000Z',
          checkOut: '2026-12-05T00:00:00.000Z',
          createdAt: '2026-11-10T05:30:00.000Z',
        ),
      );
      expect(b.checkIn!.toUtc(), DateTime.utc(2026, 12, 1));
      expect(b.checkOut!.toUtc(), DateTime.utc(2026, 12, 5));
      expect(b.createdAt!.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
    });
  });

  group('swept models (same-pattern sweep)', () {
    test('Post.publishedAt accepts a Timestamp', () {
      final p = Post.fromMap('post-1', {
        'title': 'Test Post',
        'body': 'Body',
        'publishedAt': Timestamp.fromDate(DateTime.utc(2026, 11, 10, 5, 30)),
        'enabled': true,
      });
      expect(p.publishedAt, isNotNull);
      expect(p.publishedAt!.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
    });

    test('InvoiceDoc createdAt / paidAt accept Timestamps', () {
      final doc = InvoiceDoc.fromMap('inv-1', {
        'number': 'MF-INV-TEST-0001',
        'customerName': 'Test Customer',
        'phone': '03001234567',
        'dept': 'accounts',
        'items': [],
        'createdAt': Timestamp.fromDate(DateTime.utc(2026, 11, 10, 5, 30)),
        'paidAt': Timestamp.fromDate(DateTime.utc(2026, 11, 11, 5, 30)),
      });
      expect(doc.createdAt!.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
      expect(doc.paidAt!.toUtc(), DateTime.utc(2026, 11, 11, 5, 30));
    });

    test('Lead.wonAt accepts a Timestamp', () {
      final withStamp = Lead(
        id: 'lead-1',
        kind: LeadKind.inquiry,
        name: 'Test Lead',
        phone: '03001234567',
        summary: 'Test',
        dept: 'sales',
        status: LeadStatus.won,
        raw: {
          'wonAt': Timestamp.fromDate(DateTime.utc(2026, 11, 10, 5, 30)),
        },
      );
      expect(withStamp.wonAt, isNotNull);
      expect(withStamp.wonAt!.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
    });

    test('LeadNote.at and ActivityEntry.at accept Timestamps', () {
      final note = LeadNote.fromMap('note-1', {
        'text': 'Called',
        'byEmail': 'a@mavensflytravel.com',
        'at': Timestamp.fromDate(DateTime.utc(2026, 11, 10, 5, 30)),
      });
      expect(note.at!.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
      final entry = ActivityEntry.fromMap('act-1', {
        'byEmail': 'a@mavensflytravel.com',
        'dept': 'sales',
        'action': 'called',
        'summary': 'Called the customer',
        'at': Timestamp.fromDate(DateTime.utc(2026, 11, 10, 5, 30)),
      });
      expect(entry.at!.toUtc(), DateTime.utc(2026, 11, 10, 5, 30));
    });
  });
}
