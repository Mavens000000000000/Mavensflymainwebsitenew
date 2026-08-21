import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/procurement/request_intake.dart';

/// The composers turn a per-service details map into the three strings
/// the universal sheet contract carries. What matters: the destination
/// is where the WORK is, the summary is labelled and ordered, and no
/// path exists for customer identity to enter — the intake never asks.
void main() {
  test('every service in the spec has fields and composes cleanly', () {
    for (final service in intakeFields.keys) {
      expect(intakeFields[service], isNotEmpty);
      // Empty details must not crash and must not invent content.
      expect(composeRequirements(service, {}), isEmpty);
      expect(composeServiceType(service, {}), service);
    }
  });

  test('a flight composes route, sub-type and summary', () {
    final d = {
      'origin': 'Lahore',
      'destination': 'Jeddah',
      'tripType': 'Return',
      'cabin': 'Economy',
      'departDate': '2026-09-01',
      'pax': '2',
      'children': '1',
    };
    expect(composeDestination('flight', d), 'Lahore › Jeddah');
    expect(composeServiceType('flight', d), 'Return · Economy');
    final req = composeRequirements('flight', d);
    expect(req, contains('From: Lahore'));
    // "Passengers" became "Adults". The field is STORED as `adults`
    // (composeTypedFields) and the vendor row prints it beside a
    // separate Children column — so a label reading "Passengers", with
    // a hint of "2 adults, 1 child", invited a TOTAL and produced
    // Adults 2 + Children 1 = three people for a two-person booking.
    // The label now says what the number means.
    expect(req, contains('Adults: 2'));
    expect(req, contains('Children: 1'));
    expect(composeTravelDate('flight', d), '2026-09-01');
  });

  test('umrah and hajj no longer lose their travel date', () {
    // composeTypedFields read `travelDates` and `startDate`. Neither is
    // an intake key for umrah (its keys are `travelMonth` and now
    // `travelDate`), so the request stored NO checkIn at all: the desk
    // card showed no dates and every date sort, SLA and reminder view
    // was blind to it.
    final umrah = composeTypedFields('umrah', {
      'travelMonth': 'Ramadan 2026',
      'travelDate': '2026-03-01',
      'pax': '4',
      'children': '2',
    });
    expect(umrah['checkIn'], '2026-03-01T00:00:00.000');
    expect(umrah['adults'], 4);
    expect(umrah['children'], 2);

    // A soft month alone still stores no date — it is not one — but it
    // is no longer the ONLY thing the operator can give.
    final soft = composeTypedFields('umrah', {'travelMonth': 'Ramadan 2026'});
    expect(soft.containsKey('checkIn'), isFalse);

    // Tour's own key keeps working.
    final tour = composeTypedFields('tour', {'startDate': '2026-05-04'});
    expect(tour['checkIn'], '2026-05-04T00:00:00.000');
  });

  test('a visa applicant count comes from the key the form writes', () {
    // `applicants` is a key no form produces; the intake key is `pax`.
    final visa = composeTypedFields('visa', {'pax': '3'});
    expect(visa['adults'], 3);
  });

  test('every field marked as a date is one the storage layer accepts', () {
    // The dialog offers a calendar for `date: true` fields and warns on
    // anything DateTime.tryParse would reject. If a field is marked a
    // date, an ISO value must survive composeTypedFields.
    for (final entry in intakeFields.entries) {
      for (final f in entry.value.where((f) => f.date)) {
        final out = composeTypedFields(entry.key, {f.key: '2026-09-01'});
        expect(out.values, contains('2026-09-01T00:00:00.000'),
            reason: '${entry.key}.${f.key} is marked a date but nothing '
                'stores it');
      }
    }
  });

  test('a hotel composes the way the brief\'s example reads', () {
    final d = {
      'city': 'Makkah',
      'hotelCategory': '5★',
      'mealPlan': 'Room + breakfast',
      'checkIn': '2026-09-01',
    };
    expect(composeDestination('hotel', d), 'Makkah');
    expect(composeServiceType('hotel', d), '5★ · Room + breakfast');
    expect(composeTravelDate('hotel', d), '2026-09-01');
  });

  test('umrah is always Makkah · Madinah — the work is there', () {
    expect(composeDestination('umrah', {}), 'Makkah · Madinah');
  });

  test('blank fields are omitted, not printed as empty labels', () {
    final req = composeRequirements('visa', {
      'country': 'UAE',
      'urgency': '',
    });
    expect(req, 'Country: UAE');
  });

  test('there is no field, in any service, that asks who the customer is',
      () {
    // The PII guarantee at the source: the intake specification itself
    // has no name/phone/email field, so no composer can leak one.
    const banned = ['name', 'phone', 'email', 'whatsapp', 'cnic'];

    // Two group-ticket fields legitimately contain the word "name" and
    // hold NO identity: an airline's name-change policy on a seat block,
    // and the deadline for submitting the passenger list. Both describe
    // a RULE about names; neither is a place to type one.
    //
    // An allow-list rather than a looser pattern, deliberately. The
    // substring rule is blunt and that is its value — it cannot be
    // argued around. Anything new that trips it should have to be
    // justified here, in the test, where a reviewer sees the argument
    // instead of a regex that quietly stopped matching.
    //
    // `hotel.hotelName` is the third: it is the name of a BUILDING. The
    // vendor sheet has always had an "Area / Hotel name" column and the
    // desk had no field for it, so the column silently received whatever
    // the composed subtype label happened to be — a meal plan, "BB", on
    // MF-REQ-20260816-9457. A column a supplier reads needs a field an
    // operator can type into, and a hotel's name is not a person's.
    const allowed = {'groupTicket.nameChangePolicy',
      'groupTicket.namesDeadline', 'hotel.hotelName'};

    for (final entry in intakeFields.entries) {
      for (final f in entry.value) {
        if (allowed.contains('${entry.key}.${f.key}')) continue;
        for (final b in banned) {
          expect(f.key.toLowerCase().contains(b), isFalse,
              reason: '${entry.key}.${f.key} looks like customer PII');
          expect(f.label.toLowerCase().contains(b), isFalse,
              reason: '${entry.key}.${f.label} looks like customer PII');
        }
      }
    }
  });
}
