import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/lead_day.dart';
import 'package:mavensfly/data/models/cms_models.dart';

Lead _lead(
  Map<String, dynamic> raw, {
  String status = 'new',
  String id = 'a',
}) => Lead(
  id: id,
  kind: LeadKind.inquiry,
  name: 'Bilal Aslam',
  phone: '${raw['phone'] ?? '0300 1112223'}',
  summary: '',
  dept: 'sales',
  status: LeadStatus.byId(status),
  createdAt: DateTime.parse('2026-12-24T06:00:00Z').toLocal(),
  raw: raw,
);

void main() {
  const held = {'handledBy': 'ayesha@example.test'};

  test('needs a call: held and nobody has spoken to the customer', () {
    expect(needsCall(_lead({'handledBy': ''})), isFalse);
    expect(needsCall(_lead(held)), isTrue);
    expect(
      needsCall(_lead({...held, 'heldContactAt': ''}, status: 'contacted')),
      isTrue,
      reason: 'it changed hands: the new holder has not called',
    );
    expect(
      needsCall(_lead(held, status: 'contacted')),
      isFalse,
      reason: 'an old lead: its status tells',
    );
    expect(
      needsCall(_lead({...held, 'heldContactAt': '2026-12-24T07:00:00Z'})),
      isFalse,
    );
    expect(needsCall(_lead(held, status: 'won')), isFalse);
  });

  test('needs a call again: the customer wrote after the last contact', () {
    final called = {...held, 'heldContactAt': '2026-12-24T07:00:00Z'};
    expect(
      needsCall(_lead({...called, 'resubmittedAt': '2026-12-24T08:00:00Z'})),
      isTrue,
    );
    expect(
      needsCall(_lead({...called, 'resubmittedAt': '2026-12-24T06:30:00Z'})),
      isFalse,
    );
    expect(
      needsCall(
        _lead({
          ...called,
          'resubmittedAt': '2026-12-24T08:00:00Z',
          'lastContact': {
            'kind': 'call',
            'text': '',
            'at': '2026-12-24T08:05:00Z',
            'by': 'x',
          },
        }),
      ),
      isFalse,
    );
  });

  test(
    'the badge: free and not called, no old list, nobody without a number',
    () {
      expect(
        leadsWaiting([
          _lead({'handledBy': ''}),
          _lead(held),
          _lead({...held, 'heldContactAt': '2026-12-24T07:00:00Z'}),
          _lead({'handledBy': '', 'waitWhy': 'imported'}),
          _lead({'handledBy': ''}, id: 'excel_1'),
          _lead({'handledBy': '', 'phone': ''}),
          _lead({'handledBy': '', 'phone': '', 'email': 'a@example.test'}),
          _lead({'handledBy': '', 'duplicateOf': 'a'}),
          _lead({'handledBy': ''}, status: 'lost'),
        ]),
        3,
      );
    },
  );
}
