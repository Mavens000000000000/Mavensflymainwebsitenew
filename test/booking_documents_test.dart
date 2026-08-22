// Paperwork, and the four ways a document checklist lies.
//
//   1. It is one undifferentiated pile. "Documents (3)" tells nobody
//      that the passport copy is not among them, and a booking travels
//      without it.
//   2. It is per BOOKING when the paperwork is per LEG. Two hotels need
//      two vouchers; one tick for "voucher" hides the missing one.
//   3. It is hand-written per service, so the eleventh service has no
//      list at all.
//   4. It deletes. Which passport copy was on file when the visa was
//      applied for is a question asked after something has gone wrong,
//      and by then the answer has to still exist.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_crm.dart';
import 'package:mavensfly/data/models/booking_spec.dart';
import 'package:mavensfly/features/admin/booking_documents.dart';

final now = DateTime.utc(2026, 8, 22, 9);

BookingComponent comp(String id, String kind,
        {ComponentStatus status = ComponentStatus.confirmed}) =>
    BookingComponent(id: id, kind: kind, status: status, supplierRef: 'R');

ConfirmedBooking bk(List<BookingComponent> components) => ConfirmedBooking(
      number: 'MF-BKG-1',
      dept: 'umrah',
      customerName: 'Ayesha Khan',
      components: components,
      createdAt: now,
    );

BookingDocument doc(String id, String slot,
        {String componentId = 'c1',
        DateTime? at,
        DateTime? superseded,
        String file = 'passport.jpg'}) =>
    BookingDocument(
      id: id,
      slot: slot,
      label: slot,
      fileName: file,
      mime: 'image/jpeg',
      componentId: componentId,
      uploadedAt: at ?? now,
      supersededAt: superseded,
    );

void main() {
  group('the required list comes from the services', () {
    test('a flight booking asks for a passport and a ticket', () {
      final slots = docSlots(bk([comp('c1', 'flight')]), const []);
      final labels = slots.map((s) => s.slot.key).toList();
      expect(labels, contains('passport'));
      expect(labels, contains('eticket'));
      expect(labels.contains('photo'), isFalse,
          reason: 'a visa photograph on an air ticket is the same defect '
              'as a cabin class on a hotel form');
    });

    test('a visa booking asks for the photograph that gets rejected', () {
      final slots = docSlots(bk([comp('c1', 'visa')]), const []);
      expect(slots.map((s) => s.slot.key), contains('photo'));
      final photo =
          slots.firstWhere((s) => s.slot.key == 'photo').slot;
      expect(photo.hint, isNotEmpty);
    });

    test('EVERY service in the spec table has a document list', () {
      for (final e in kBookingSpecs.entries) {
        expect(e.value.docs, isNotEmpty,
            reason: '${e.key} would show an empty paperwork panel');
        for (final d in e.value.docs) {
          expect(d.key.trim(), isNotEmpty);
          expect(d.label.trim(), isNotEmpty, reason: '${e.key}.${d.key}');
        }
      }
    });

    test('no service repeats a document key', () {
      for (final e in kBookingSpecs.entries) {
        final keys = e.value.docs.map((d) => d.key).toList();
        expect(keys.length, keys.toSet().length, reason: e.key);
      }
    });

    test('every service requires at least one document', () {
      // A slot list that is entirely optional is a checklist that can
      // never be wrong, which is the same as not having one.
      for (final e in kBookingSpecs.entries) {
        expect(e.value.requiredDocs, isNotEmpty, reason: e.key);
      }
    });
  });

  group('slots are per LEG, not per booking', () {
    test('two hotels need two vouchers', () {
      final b = bk([comp('h1', 'hotel'), comp('h2', 'hotel')]);
      final vouchers =
          docSlots(b, const []).where((s) => s.slot.key == 'voucher');
      expect(vouchers.length, 2);
      expect(vouchers.map((s) => s.componentId), ['h1', 'h2']);
    });

    test('filling one leg does not tick the other', () {
      final b = bk([comp('h1', 'hotel'), comp('h2', 'hotel')]);
      final slots = docSlots(b, [doc('d1', 'voucher', componentId: 'h1')]);
      final vouchers =
          slots.where((s) => s.slot.key == 'voucher').toList();
      expect(vouchers.firstWhere((s) => s.componentId == 'h1').filled,
          isTrue);
      expect(vouchers.firstWhere((s) => s.componentId == 'h2').filled,
          isFalse);
      expect(missingDocuments(b, [doc('d1', 'voucher', componentId: 'h1')])
          .where((s) => s.contains('Voucher'))
          .length,
          1);
    });

    test('a cancelled leg stops asking for its paperwork', () {
      final b = bk([
        comp('c1', 'hotel'),
        comp('c2', 'hotel', status: ComponentStatus.cancelled),
      ]);
      expect(docSlots(b, const []).map((s) => s.componentId).toSet(),
          {'c1'});
    });
  });

  group('what is missing is stated, not implied', () {
    test('an empty booking with services is all missing', () {
      final b = bk([comp('c1', 'flight')]);
      final missing = missingDocuments(b, const []);
      expect(missing, contains('Air ticket: Passport copy — every '
          'passenger'));
      expect(missing.length, bookingSpecFor('flight').requiredDocs.length);
    });

    test('an OPTIONAL slot left empty is not missing', () {
      final b = bk([comp('c1', 'flight')]);
      final optional = docSlots(b, const [])
          .where((s) => !s.slot.required)
          .toList();
      expect(optional, isNotEmpty);
      for (final s in optional) {
        expect(s.missing, isFalse);
      }
    });

    test('a booking with no services asks for nothing', () {
      expect(missingDocuments(bk(const []), const []), isEmpty);
    });
  });

  group('nothing is deleted, it is superseded', () {
    test('a replaced file stays, and the newest one is current', () {
      final b = bk([comp('c1', 'flight')]);
      final slots = docSlots(b, [
        doc('old', 'passport',
            at: now.subtract(const Duration(days: 3)),
            superseded: now,
            file: 'old.jpg'),
        doc('new', 'passport', file: 'new.jpg'),
      ]);
      final passport = slots.firstWhere((s) => s.slot.key == 'passport');
      expect(passport.current!.fileName, 'new.jpg');
      expect(passport.history.single.fileName, 'old.jpg',
          reason: 'the trail is evidence — it has to still be there');
      expect(passport.supersedes, 'new',
          reason: 'the next upload replaces the CURRENT one');
    });

    test('a slot holding only a superseded file reads as missing', () {
      // Otherwise "replaced by nothing" would look filled.
      final b = bk([comp('c1', 'flight')]);
      final s = docSlots(b, [doc('old', 'passport', superseded: now)])
          .firstWhere((s) => s.slot.key == 'passport');
      expect(s.filled, isFalse);
      expect(s.missing, isTrue);
      expect(s.history.length, 1);
    });

    test('the repo offers no delete at all', () {
      final src = File('lib/features/admin/booking_documents.dart')
          .readAsStringSync();
      expect(src.contains('.delete()'), isFalse);
      expect(src.contains('supersededAt'), isTrue);
    });

    test('and neither does the panel', () {
      final src = File('lib/features/admin/booking_documents_panel.dart')
          .readAsStringSync();
      expect(src.contains('.delete('), isFalse);
      expect(src.toLowerCase().contains('remove document'), isFalse);
    });
  });

  group('loose files are kept and shown', () {
    test('a file filling no slot still appears', () {
      final docs = [
        doc('d1', '', file: 'insurance.pdf'),
        doc('d2', 'passport'),
      ];
      expect(looseDocuments(docs).map((d) => d.fileName),
          ['insurance.pdf']);
    });

    test('a superseded loose file is not shown twice', () {
      final docs = [doc('d1', '', superseded: now, file: 'old.pdf')];
      expect(looseDocuments(docs), isEmpty);
    });
  });

  group('the bytes are not in the list', () {
    final model = File('lib/features/admin/booking_documents.dart')
        .readAsStringSync();

    test('the metadata document carries no data field', () {
      // Listing eight documents must not download eight files.
      expect(model.contains("'dataUri'"), isFalse);
      expect(model.contains("collection('blob')"), isTrue);
    });

    test('a document survives a round trip', () {
      final d = doc('d1', 'passport', file: 'p.jpg');
      final back = BookingDocument.fromMap('d1', d.toMap());
      expect(back.slot, 'passport');
      expect(back.fileName, 'p.jpg');
      expect(back.componentId, 'c1');
      expect(back.uploadedAt, d.uploadedAt);
      expect(back.isCurrent, isTrue);
    });

    test('the size ceiling is the one every other upload uses', () {
      expect(kBookingDocMaxBytes, 600 * 1024);
    });

    test('the rules cover the nested blob, or the file never opens', () {
      // Firestore rules do not cascade. Without its own match the
      // metadata reads and every Open button fails.
      final rules = File('firestore.rules').readAsStringSync();
      final block = rules.substring(rules.indexOf('match /documents/'));
      expect(block.contains('match /blob/{blobId}'), isTrue);
    });

    test('the panel is mounted on the booking detail', () {
      final detail = File('lib/features/admin/booking_detail.dart')
          .readAsStringSync();
      expect(detail.contains('BookingDocumentsPanel('), isTrue);
    });
  });
}
