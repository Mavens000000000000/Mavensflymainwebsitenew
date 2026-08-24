/// The form stops being code.
///
/// Two things are being asserted, and only one of them is about
/// serialisation.
///
/// The first: a form that survives a round trip through Firestore. A
/// field lost between `toMap` and `fromMap` is a question the landing
/// page silently stops asking, and nothing anywhere would report it.
///
/// The second, and the one that actually costs money: a CONDITIONAL
/// field must not be able to block a submission. A required question
/// hidden by its own rule, still counted by validation, produces a form
/// that refuses to send and will not say why — because the offending
/// question is not on screen. That is not a bug somebody reports; it is
/// a visitor who leaves.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/marketing_page.dart';
import 'package:mavensfly/features/marketing/campaign_form_spec.dart';

void main() {
  group('a form survives the round trip', () {
    test('every built-in spec comes back identical', () {
      // Generic over the whole registry, so a new service cannot ship
      // with a field shape that does not persist.
      for (final entry in kMarketingForms.entries) {
        final back = MarketingFormSpec.fromMap(entry.value.toMap());
        expect(back, isNotNull, reason: entry.key);
        expect(back!.serviceKey, entry.value.serviceKey);
        expect(back.serviceLabel, entry.value.serviceLabel);
        expect(back.submitLabel, entry.value.submitLabel);
        expect([for (final f in back.fields) f.key],
            [for (final f in entry.value.fields) f.key],
            reason: '${entry.key} lost or reordered a field');
      }
    });

    test('and so does every property of a field', () {
      const f = FormFieldSpec('rooms', 'How many rooms',
          kind: FieldKind.integer,
          required: true,
          hint: '2',
          min: 1,
          max: 9,
          help: 'Two adults per room.');
      final back = FormFieldSpec.fromMap(f.toMap())!;
      expect(back.key, 'rooms');
      expect(back.label, 'How many rooms');
      expect(back.kind, FieldKind.integer);
      expect(back.required, isTrue);
      expect(back.hint, '2');
      expect(back.min, 1);
      expect(back.max, 9);
      expect(back.help, 'Two adults per room.');
    });

    test('a condition survives too', () {
      const f = FormFieldSpec('returnDate', 'Return date',
          kind: FieldKind.date,
          showIf: FieldCondition('tripType', ['Round Trip']));
      final back = FormFieldSpec.fromMap(f.toMap())!;
      expect(back.showIf, isNotNull);
      expect(back.showIf!.field, 'tripType');
      expect(back.showIf!.equalsAny, ['Round Trip']);
      expect(back.showIf!.negate, isFalse);
      expect(
          FormFieldSpec.fromMap(const FormFieldSpec('x', 'X',
                  showIf: FieldCondition('y', ['a'], negate: true))
              .toMap())!
              .showIf!
              .negate,
          isTrue);
    });

    test('a choice field is never restored with an empty dropdown', () {
      // Firestore can hand back a choice field whose options were
      // cleared. An empty dropdown is a question the visitor cannot get
      // past — text is a worse question and a working one.
      final back = FormFieldSpec.fromMap({
        'key': 'cabin',
        'label': 'Cabin',
        'kind': 'choice',
        'choices': <String>[],
      })!;
      expect(back.kind, FieldKind.text);
    });

    test('one unusable entry is dropped, not thrown', () {
      // A page that renders five of its six questions still converts.
      // A page that throws converts nobody.
      final spec = MarketingFormSpec.fromMap({
        'serviceKey': 'hotel',
        'fields': [
          {'key': 'city', 'label': 'Destination'},
          {'key': '', 'label': 'no key'},
          {'label': 'no key at all'},
          'not even a map',
          {'key': 'rooms', 'label': 'Rooms', 'kind': 'integer'},
        ],
      })!;
      expect([for (final f in spec.fields) f.key], ['city', 'rooms']);
    });

    test('a form with no usable field at all is null, so the caller '
        'falls back rather than rendering an empty page', () {
      expect(MarketingFormSpec.fromMap({'serviceKey': 'hotel'}), isNull);
      expect(MarketingFormSpec.fromMap({'fields': []}), isNull);
      expect(MarketingFormSpec.fromMap(null), isNull);
      expect(MarketingFormSpec.fromMap('nonsense'), isNull);
    });

    test('a blank serviceLabel falls back rather than routing to triage',
        () {
      // departmentForService matches on this string. Empty means every
      // lead from the campaign lands in the unrouted queue.
      final spec = MarketingFormSpec.fromMap({
        'serviceKey': 'hotel',
        'serviceLabel': '   ',
        'fields': [
          {'key': 'city', 'label': 'Destination'},
        ],
      })!;
      expect(spec.serviceLabel, kHotelForm.serviceLabel);
      expect(spec.department, Department.hotels);
    });
  });

  group('a question is only asked when it applies', () {
    const spec = MarketingFormSpec(
      serviceKey: 'groupTicket',
      serviceLabel: 'Group ticket',
      submitLabel: 'Send',
      fields: [
        FormFieldSpec('tripType', 'Trip type',
            kind: FieldKind.choice,
            required: true,
            choices: ['Round Trip', 'One Way']),
        FormFieldSpec('returnDate', 'Return date',
            kind: FieldKind.date,
            required: true,
            showIf: FieldCondition('tripType', ['Round Trip'])),
      ],
    );

    test('One Way does not ask for a return date', () {
      final keys = [
        for (final f in spec.visibleFields({'tripType': 'One Way'})) f.key,
      ];
      expect(keys, isNot(contains('returnDate')));
      expect(keys, contains('tripType'));
    });

    test('Round Trip does', () {
      expect(
          [for (final f in spec.visibleFields({'tripType': 'Round Trip'}))
            f.key],
          contains('returnDate'));
    });

    test('contact fields are never conditional', () {
      for (final answers in [
        {'tripType': 'One Way'},
        {'tripType': 'Round Trip'},
        <String, String>{},
      ]) {
        final keys = [for (final f in spec.visibleFields(answers)) f.key];
        expect(keys, containsAll(['name', 'phone', 'email']),
            reason: 'a lead with no way to reach it is not a lead');
      }
    });

    test('an unanswered dependency hides the question rather than '
        'asking it on a premise nobody established', () {
      expect(
          [for (final f in spec.visibleFields(const {})) f.key],
          isNot(contains('returnDate')));
    });

    test('negate inverts it', () {
      const s = MarketingFormSpec(
        serviceKey: 'x',
        serviceLabel: 'X',
        submitLabel: 'Send',
        fields: [
          FormFieldSpec('a', 'A',
              kind: FieldKind.choice, choices: ['yes', 'no']),
          FormFieldSpec('b', 'B',
              showIf: FieldCondition('a', ['yes'], negate: true)),
        ],
      );
      expect([for (final f in s.visibleFields({'a': 'yes'})) f.key],
          isNot(contains('b')));
      expect([for (final f in s.visibleFields({'a': 'no'})) f.key],
          contains('b'));
    });
  });

  group('a hidden question cannot block the send button', () {
    const spec = MarketingFormSpec(
      serviceKey: 'groupTicket',
      serviceLabel: 'Group ticket',
      submitLabel: 'Send',
      fields: [
        FormFieldSpec('tripType', 'Trip type',
            kind: FieldKind.choice,
            required: true,
            choices: ['Round Trip', 'One Way']),
        FormFieldSpec('returnDate', 'Return date',
            kind: FieldKind.date,
            required: true,
            showIf: FieldCondition('tripType', ['Round Trip'])),
      ],
    );

    test('a required-but-hidden field is not counted missing', () {
      // THE test in this file. Counting it would produce a form that
      // refuses to send and cannot say which question is unanswered,
      // because the question is not on screen.
      final missing = spec.missingRequired({
        'tripType': 'One Way',
        'name': 'Ayesha',
        'phone': '03001234567',
      });
      expect([for (final f in missing) f.key], isEmpty);
    });

    test('but a required-and-visible one is', () {
      final missing = spec.missingRequired({
        'tripType': 'Round Trip',
        'name': 'Ayesha',
        'phone': '03001234567',
      });
      expect([for (final f in missing) f.key], ['returnDate']);
    });

    test('and so is a missing contact detail', () {
      expect(
          [for (final f in spec.missingRequired({'tripType': 'One Way'}))
            f.key],
          ['name', 'phone']);
    });
  });

  group('an abandoned answer does not travel to a supplier', () {
    const spec = MarketingFormSpec(
      serviceKey: 'groupTicket',
      serviceLabel: 'Group ticket',
      submitLabel: 'Send',
      fields: [
        FormFieldSpec('tripType', 'Trip type',
            kind: FieldKind.choice, choices: ['Round Trip', 'One Way']),
        FormFieldSpec('returnDate', 'Return date',
            kind: FieldKind.date,
            showIf: FieldCondition('tripType', ['Round Trip'])),
      ],
    );

    test('a return date typed and then switched away from is pruned', () {
      // Otherwise the supplier quotes the leg the customer abandoned.
      final pruned = spec.prune({
        'tripType': 'One Way',
        'returnDate': '2026-09-13',
        'name': 'Ayesha',
      });
      expect(pruned.containsKey('returnDate'), isFalse);
      expect(pruned['tripType'], 'One Way');
      expect(pruned['name'], 'Ayesha');
    });

    test('and kept when it still applies', () {
      expect(
          spec.prune({
            'tripType': 'Round Trip',
            'returnDate': '2026-09-13',
          })['returnDate'],
          '2026-09-13');
    });
  });

  group('which form a campaign actually shows', () {
    test('none saved — the service default', () {
      expect(campaignForm(null, 'hotel')?.serviceKey, 'hotel');
      expect(campaignForm(null, 'umrah')?.serviceKey, 'umrah');
    });

    test('saved — the campaign own', () {
      const own = MarketingFormSpec(
        serviceKey: 'hotel',
        serviceLabel: 'Hotel Booking',
        submitLabel: 'Send',
        fields: [FormFieldSpec('city', 'Where to?')],
      );
      final got = campaignForm(own, 'hotel')!;
      expect(got.fields.single.label, 'Where to?');
    });

    test('saved for the WRONG service is ignored', () {
      // Changing the service changes what a supplier quotes. Carrying
      // the old questions over is how a hotel campaign came to ask for
      // a cabin class.
      const own = MarketingFormSpec(
        serviceKey: 'flight',
        serviceLabel: 'Air Ticketing',
        submitLabel: 'Send',
        fields: [FormFieldSpec('cabin', 'Cabin')],
      );
      expect(campaignForm(own, 'hotel')!.serviceKey, 'hotel');
      expect([for (final f in campaignForm(own, 'hotel')!.fields) f.key],
          isNot(contains('cabin')));
    });

    test('a service with no form at all is still null, not the wrong '
        'form', () {
      // A wrong form loses the lead more quietly than no form does.
      expect(campaignForm(null, 'groundHandling'), isNull);
      expect(campaignForm(null, 'other'), isNull);
      expect(campaignForm(null, ''), isNull);
    });
  });

  group('the page carries its form', () {
    test('through toMap and back', () {
      const own = MarketingFormSpec(
        serviceKey: 'hotel',
        serviceLabel: 'Hotel Booking',
        submitLabel: 'Send',
        fields: [FormFieldSpec('city', 'Where to?', required: true)],
      );
      final page = MarketingPage(
          slug: 'x', internalName: 'X', serviceKey: 'hotel', form: own);
      final back = MarketingPage.fromMap('x', page.toMap());
      expect(back.form, isNotNull);
      expect(back.form!.fields.single.label, 'Where to?');
      expect(back.form!.fields.single.required, isTrue);
    });

    test('and omits the key entirely when the campaign still tracks the '
        'default', () {
      // The write is a merge. An empty `form` key would blank a form
      // somebody customised from an editor that did not know about it.
      final m = const MarketingPage(slug: 'x', internalName: 'X').toMap();
      expect(m.containsKey('form'), isFalse);
      expect(MarketingPage.fromMap('x', m).form, isNull);
    });
  });

  group('the five services that had no form', () {
    test('all eight services now have one', () {
      expect(kMarketingForms.keys.toSet(), {
        'flight', 'hotel', 'umrah', 'visa', 'transport', 'tour', 'hajj',
        'groupTicket',
      });
    });

    test('and each routes to a real department, not triage', () {
      for (final e in kMarketingForms.entries) {
        expect(e.value.department, isNot(kUnroutedDepartment),
            reason: '${e.key} would send every lead to the unrouted '
                'queue');
      }
    });

    test('each asks for something, and asks contact last', () {
      for (final e in kMarketingForms.entries) {
        expect(e.value.fields, isNotEmpty, reason: e.key);
        final all = [for (final f in e.value.allFields) f.key];
        expect(all.sublist(all.length - 3), ['name', 'phone', 'email'],
            reason: '${e.key} asks for a phone number before it asks '
                'what the visitor wants');
      }
    });

    test('no service form asks a contact question twice', () {
      for (final e in kMarketingForms.entries) {
        for (final f in e.value.fields) {
          expect(f.isContact, isFalse,
              reason: '${e.key}.${f.key} duplicates a contact field, '
                  'which renders it twice');
        }
      }
    });

    test('every key within a form is unique', () {
      for (final e in kMarketingForms.entries) {
        final keys = [for (final f in e.value.allFields) f.key];
        expect(keys.toSet().length, keys.length, reason: e.key);
      }
    });

    test('every condition points at an EARLIER field with fixed '
        'choices', () {
      // A condition on a later answer can never be true when the
      // question is reached, so the field is dead. One on free text is
      // a string match nobody can predict.
      for (final e in kMarketingForms.entries) {
        final fields = e.value.fields;
        for (var i = 0; i < fields.length; i++) {
          final c = fields[i].showIf;
          if (c == null) continue;
          final at = fields.indexWhere((f) => f.key == c.field);
          expect(at, greaterThanOrEqualTo(0),
              reason: '${e.key}.${fields[i].key} depends on "${c.field}", '
                  'which is not on this form');
          expect(at, lessThan(i),
              reason: '${e.key}.${fields[i].key} depends on a LATER '
                  'field, so it can never show');
          expect(fields[at].choices, contains(c.equalsAny.first),
              reason: '${e.key}.${fields[i].key} waits for a value '
                  '"${c.equalsAny.first}" that ${c.field} cannot take');
        }
      }
    });

    test('a required field is never hidden behind a condition that has '
        'no default', () {
      // A choice field defaults to its first option, so a condition on
      // one is always evaluable. A condition on anything else can leave
      // a required question permanently unreachable.
      for (final e in kMarketingForms.entries) {
        for (final f in e.value.fields) {
          if (f.showIf == null || !f.required) continue;
          final src =
              e.value.fields.firstWhere((x) => x.key == f.showIf!.field);
          expect(src.kind, FieldKind.choice, reason: '${e.key}.${f.key}');
        }
      }
    });
  });
}
