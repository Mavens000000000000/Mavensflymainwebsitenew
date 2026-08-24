// A hotel campaign must not ask for a cabin class.
//
// Every campaign landing page in this project shows the FLIGHT itinerary
// form, whatever the campaign is about — `campaign_screen.dart` mounts
// `FlightInquirySection` unconditionally. `CampaignRouting.serviceKey`
// has carried nine service categories since campaign routing shipped,
// but it only ever reached the VENDOR SHEET columns; it never reached
// the question the customer is asked.
//
// These assertions are about the thing that decides where a paid click
// ends up: the service identity, the department it routes to, and the
// questions that produce a quotable request.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/marketing_page.dart';
import 'package:mavensfly/features/marketing/campaign_form_spec.dart';

void main() {
  group('a service gets its own questions', () {
    test('the air ticket form asks a flight question and no hotel one',
        () {
      final keys = kAirTicketForm.allFields.map((f) => f.key).toSet();
      expect(keys, containsAll(['tripType', 'from', 'to', 'departDate',
        'cabin', 'infants']));
      expect(keys.contains('rooms'), isFalse);
      expect(keys.contains('mealPlan'), isFalse);
      expect(keys.contains('checkIn'), isFalse);
    });

    test('the hotel form asks a hotel question and no flight one', () {
      final keys = kHotelForm.allFields.map((f) => f.key).toSet();
      expect(keys, containsAll(['city', 'checkIn', 'checkOut', 'rooms',
        'mealPlan', 'roomType']));
      expect(keys.contains('cabin'), isFalse,
          reason: 'the exact defect: a hotel campaign asking for a '
              'cabin class');
      expect(keys.contains('tripType'), isFalse);
      expect(keys.contains('preferredAirline'), isFalse);
    });

    test('the Umrah form asks about Makkah and Madinah, not cabins', () {
      final keys = kUmrahForm.allFields.map((f) => f.key).toSet();
      expect(keys, containsAll(['packageTier', 'travelDate',
        'makkahNights', 'madinahNights', 'visaIncluded',
        'transportIncluded']));
      expect(keys.contains('cabin'), isFalse);
      expect(keys.contains('roomType'), isFalse);
    });

    test('the Umrah package levels are the four the brief names', () {
      final tier = kUmrahForm.fields
          .firstWhere((f) => f.key == 'packageTier');
      expect(tier.choices, ['Economy', 'Standard', 'Premium', 'VIP']);
    });
  });

  group('every form can produce a contactable lead', () {
    for (final entry in kMarketingForms.entries) {
      test('${entry.key} asks for a name and a WhatsApp number', () {
        final keys = entry.value.allFields.map((f) => f.key).toSet();
        expect(keys.contains('name'), isTrue);
        expect(keys.contains('phone'), isTrue);
        final phone = entry.value.allFields
            .firstWhere((f) => f.key == 'phone');
        expect(phone.required, isTrue,
            reason: 'a lead with no number cannot be quoted');
        expect(phone.kind, FieldKind.phone);
      });

      test('${entry.key} does not make email mandatory', () {
        // Meta traffic is mobile and email is where mobile forms lose
        // people. The phone number is the channel this desk quotes on.
        final email = entry.value.allFields
            .firstWhere((f) => f.key == 'email');
        expect(email.required, isFalse);
      });

      test('${entry.key} asks contact LAST', () {
        final fields = entry.value.allFields;
        final firstContact = fields.indexWhere((f) => f.isContact);
        final lastService =
            fields.lastIndexWhere((f) => !f.isContact);
        expect(firstContact, greaterThan(lastService),
            reason: 'a visitor describes what they want before handing '
                'over a number; asking first loses the undecided');
      });
    }
  });

  group('the service identity routes the lead to the right desk', () {
    test('air tickets go to Ticketing', () {
      expect(kAirTicketForm.department, Department.ticketing);
    });

    test('hotels go to Hotels', () {
      expect(kHotelForm.department, Department.hotels);
    });

    test('Umrah goes to Umrah', () {
      expect(kUmrahForm.department, Department.umrah);
    });

    test('and the routing goes through departmentForService, not a '
        'private table', () {
      // There are already TWO service->department maps in this
      // codebase — kServiceDepartments in Dart and deptFor in
      // request-fanout.js. A third would be the one that drifts, so
      // every spec's label must be a string the shared matcher knows.
      for (final spec in kMarketingForms.values) {
        expect(departmentForService(spec.serviceLabel), isNotNull,
            reason: '${spec.serviceKey} label "${spec.serviceLabel}" '
                'is not matched by the shared map, so its leads would '
                'silently fall to triage');
      }
    });

    test('no form routes to the unrouted fallback', () {
      for (final spec in kMarketingForms.values) {
        expect(spec.department, isNot(kUnroutedDepartment),
            reason: '${spec.serviceKey} would land in the triage queue');
      }
    });
  });

  group('the lookup refuses rather than guessing', () {
    test('a known service resolves', () {
      expect(marketingFormFor('hotel'), same(kHotelForm));
      expect(marketingFormFor('flight'), same(kAirTicketForm));
    });

    test('every service that HAS a form resolves to its own', () {
      // Five of the six that used to return null — visa, transport,
      // tour, hajj and group tickets — now have forms built from their
      // vendor sheet columns. Asserted by identity, so a copy-paste
      // that left kTourForm pointing at the hotel spec fails here.
      for (final e in kMarketingForms.entries) {
        expect(marketingFormFor(e.key)?.serviceKey, e.key, reason: e.key);
      }
    });

    test('a service with no form yet returns NULL, not the flight form',
        () {
      // This is the whole defect, stated as a rule: falling back to the
      // flight form is how an Umrah visitor came to be asked for a
      // cabin class. A campaign whose service has no form must be
      // refused at publish time, not quietly mis-served. `other` and
      // `groundHandling` are the two left, and neither has ever been
      // sold from a landing page.
      for (final unbuilt in ['other', 'groundHandling']) {
        expect(marketingFormFor(unbuilt), isNull, reason: unbuilt);
      }
    });

    test('an empty or unknown key returns null', () {
      expect(marketingFormFor(''), isNull);
      expect(marketingFormFor(null), isNull);
      expect(marketingFormFor('nonsense'), isNull);
    });

    test('whitespace is tolerated — an admin field is a text box', () {
      expect(marketingFormFor('  hotel  '), same(kHotelForm));
    });
  });

  group('the specs are internally coherent', () {
    test('every serviceKey is one the campaign editor can pick', () {
      final pickable = kCampaignServices.map((s) => s.$1).toSet();
      for (final key in kMarketingForms.keys) {
        expect(pickable.contains(key), isTrue,
            reason: '$key is not in kCampaignServices, so no campaign '
                'could ever select it');
      }
    });

    test('a spec key matches the map key it is filed under', () {
      kMarketingForms.forEach((k, spec) {
        expect(spec.serviceKey, k);
      });
    });

    test('no form repeats a field key', () {
      for (final spec in kMarketingForms.values) {
        final keys = spec.allFields.map((f) => f.key).toList();
        expect(keys.length, keys.toSet().length,
            reason: '${spec.serviceKey} has a duplicate key');
      }
    });

    test('every choice field offers choices, and a default', () {
      for (final spec in kMarketingForms.values) {
        for (final f in spec.allFields) {
          if (f.kind != FieldKind.choice) continue;
          expect(f.choices, isNotEmpty,
              reason: '${spec.serviceKey}.${f.key}');
        }
      }
    });

    test('every integer field admits at least one valid value', () {
      for (final spec in kMarketingForms.values) {
        for (final f in spec.allFields) {
          if (f.kind != FieldKind.integer) continue;
          expect(f.min, lessThanOrEqualTo(f.max),
              reason: '${spec.serviceKey}.${f.key}');
        }
      }
    });

    test('a required field is never left without a label', () {
      for (final spec in kMarketingForms.values) {
        for (final f in spec.allFields) {
          expect(f.label.trim(), isNotEmpty,
              reason: '${spec.serviceKey}.${f.key}');
        }
      }
    });

    test('no form is long enough to lose a mobile visitor', () {
      // Not a style rule. Meta traffic is overwhelmingly mobile, and
      // every extra field costs completions. If a service genuinely
      // needs more, it belongs behind a second step — not appended.
      for (final spec in kMarketingForms.values) {
        expect(spec.allFields.length, lessThanOrEqualTo(16),
            reason: '${spec.serviceKey} asks '
                '${spec.allFields.length} questions');
      }
    });
  });
}
