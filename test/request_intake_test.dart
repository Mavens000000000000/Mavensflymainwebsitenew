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
      'pax': '2 adults',
    };
    expect(composeDestination('flight', d), 'Lahore → Jeddah');
    expect(composeServiceType('flight', d), 'Return · Economy');
    final req = composeRequirements('flight', d);
    expect(req, contains('From: Lahore'));
    expect(req, contains('Passengers: 2 adults'));
    expect(composeTravelDate('flight', d), '2026-09-01');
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
    for (final entry in intakeFields.entries) {
      for (final f in entry.value) {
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
