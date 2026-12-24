// What a stay window reads when it opens (D17): the history entries of
// that stay, and the state of its invoice's payment in one word. Each is
// one read, never a listener, and an amount is never among them.
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/booking_line_changes.dart';
import 'package:mavensfly/features/admin/ops/stay_reads.dart';

import 'support/ops_sample_days.dart';

/// Entries as the server and the Booking CRM store them.
const _entries = <Map<String, dynamic>>[
  {
    'what': 'Added Hotel',
    'detail': 'Sample Supplier',
    'by': 'sana.khalid@example.test',
    'at': '2026-12-20T06:00:00.000Z',
    'componentIds': ['inv1'],
  },
  {
    'what': 'Hotel stays updated from invoice MF-INV-270101-100011',
    'detail': 'Sample Towers: changed (Check-out 15 Jan 2027 › 17 Jan 2027); '
        'Sample Garden: changed (Rooms 1 › 2)',
    'by': 'sana.khalid@example.test',
    'at': '2026-12-22T06:05:00.000Z',
    'invoice': 'MF-INV-270101-100011',
    'componentIds': ['inv1', 'inv2'],
    'changes': [
      {
        'componentId': 'inv1',
        'field': 'checkOut',
        'from': '2027-01-15',
        'to': '2027-01-17',
      },
      {'componentId': 'inv2', 'field': 'rooms', 'from': '1', 'to': '2'},
      {
        'componentId': '',
        'field': 'customerName',
        'from': 'Sample Agency',
        'to': 'Second Agency',
      },
    ],
  },
  {
    'what': 'Hotel stay cancelled: taken off invoice MF-INV-270101-100011',
    'detail': '',
    'by': 'automatic check',
    'at': '2026-12-23T06:05:00.000Z',
    'componentIds': ['inv1'],
  },
];

Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('the entries of one stay', () {
    test('newest first, with the changes of this stay only', () {
      final got = stayTimelineFrom(_entries, 'inv1');
      expect([for (final e in got) e.what], [
        'Hotel stay cancelled: taken off invoice MF-INV-270101-100011',
        'Hotel stays updated from invoice MF-INV-270101-100011',
        'Added Hotel',
      ]);
      expect(got[1].lines, ['Check-out 15 Jan 2027 › 17 Jan 2027']);
      expect(got[1].at, DateTime.utc(2026, 12, 22, 6, 5));
      expect(stayTimelineFrom(_entries, 'inv2')
          .firstWhere((e) => e.lines.isNotEmpty)
          .lines, ['Rooms 1 › 2']);
    });

    test('a trip reads the same entries in its own words', () {
      const entry = {
        'what': 'Transfer changed from invoice MF-INV-270102-0012',
        'detail': 'Day 10 Jan 2027 › 12 Jan 2027 · Passengers 4 › 6',
        'by': 'automatic check',
        'at': '2027-01-05T06:05:00.000Z',
        'componentIds': ['inv1'],
        'changes': [
          {
            'componentId': 'inv1',
            'field': 'day',
            'from': '2027-01-10',
            'to': '2027-01-12',
          },
          {'componentId': 'inv1', 'field': 'pax', 'from': '4', 'to': '6'},
        ],
      };
      final got = stayTimelineFrom([entry], 'inv1', kTripFacts).single;
      expect(got.what, entry['what']);
      expect(got.lines, ['Day 10 Jan 2027 › 12 Jan 2027', 'Passengers 4 › 6']);
    });

    test('an entry without a change of its own says its detail', () {
      final got = stayTimelineFrom(_entries, 'inv1');
      expect(got.first.lines, isEmpty); // no detail either
      expect(got.last.lines, ['Sample Supplier']);
    });

    test('who: the name before the address, or the words of the automatic '
        'check as they stand', () {
      final got = stayTimelineFrom(_entries, 'inv1');
      expect(got.first.who, 'automatic check');
      expect(got.last.who, 'sana.khalid');
      expect(stayTimelineFrom(const [
        {'what': 'x', 'by': ''},
      ], 'inv1').single.who, 'someone');
    });

    test('who, with the staff list: the record\'s name as the board writes '
        'it; an address no record has keeps its first part', () {
      StayTimelineEntry one(String by) =>
          stayTimelineFrom([{'what': 'x', 'by': by}], 'inv1').single;
      // The sample editor's record is Sana Khalid.
      expect(stayWho(one(opsEditor.email), sampleStaff()), 'Sana K.');
      // The case of the letters never decides who it was.
      expect(stayWho(one(opsEditor.email.toUpperCase()), sampleStaff()),
          'Sana K.');
      // No staff list to hand, or nobody with that address: the first part.
      expect(stayWho(one(opsEditor.email), const []), 'ops.editor');
      expect(stayWho(one('Former.Staff@example.test'), sampleStaff()),
          'Former.Staff');
      expect(stayWho(one('automatic check'), sampleStaff()), 'automatic check');
      expect(stayWho(one(''), sampleStaff()), 'someone');
    });

    test('odd entries never throw, and an entry that says nothing is left '
        'out', () {
      final got = stayTimelineFrom(const [
        {'what': 7, 'at': 9, 'by': null, 'changes': 'x', 'detail': null},
        {
          'what': 'Updated Hotel',
          'at': 'soon',
          'by': 'sana.khalid@example.test',
          'changes': [
            'x',
            {'componentId': 'inv1', 'field': 'sellPkr', 'from': 1, 'to': 2},
            {'componentId': 'inv1', 'field': 'rooms', 'from': 1, 'to': 2},
          ],
        },
      ], 'inv1');
      expect(got.single.what, 'Updated Hotel');
      expect(got.single.at, isNull);
      expect(got.single.lines, ['Rooms 1 › 2']);
    });
  });

  group('the payment in one word', () {
    test('the four words, and nothing for anything else', () {
      expect(paymentWords('unpaid'), 'Unpaid');
      expect(paymentWords('partial'), 'Part paid');
      expect(paymentWords('paid'), 'Paid');
      expect(paymentWords('cancelled'), 'Invoice cancelled');
      expect(paymentWords(null), isNull);
      expect(paymentWords('draft'), isNull);
      expect(paymentWords(3), isNull);
    });
  });

  group('the reads, counted', () {
    late List<String> asked;

    ProviderContainer container(StaffMember? me,
        {Map<String, dynamic>? invoice = const {'status': 'partial'},
        Object? invoiceError}) {
      asked = [];
      final c = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          staffSelfProvider.overrideWith((ref) => Stream.value(me)),
          stayReaderProvider.overrideWithValue((
            timeline: (number, lineId) async {
              asked.add('timeline $number $lineId');
              return _entries;
            },
            invoice: (doc) async {
              asked.add('invoice $doc');
              if (invoiceError != null) throw invoiceError;
              return invoice;
            },
          )),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('one read for the history, however often the window is drawn',
        () async {
      final c = container(opsEditor);
      final p = stayTimelineProvider(('MF-BKG-270101-100011', 'inv1'));
      c.listen(p, (_, _) {});
      await _settle();
      c.read(p);
      c.read(p);
      expect(c.read(p).value, hasLength(3));
      expect(asked, ['timeline MF-BKG-270101-100011 inv1']);
    });

    test('one read for the payment when the login may see invoices',
        () async {
      const accounts = StaffMember(
        email: 'accounts.desk@example.test',
        name: 'Nida Akram',
        department: Department.accounts,
        perms: {'bookings.view': true, 'invoices.view': true},
        permsConfigured: true,
      );
      final c = container(accounts);
      c.listen(stayPaymentProvider('doc-1'), (_, _) {});
      await _settle();
      expect(c.read(stayPaymentProvider('doc-1')).value, 'Part paid');
      expect(asked, ['invoice doc-1']);
    });

    test('no read at all for a login that may not see invoices, or a stay '
        'without one', () async {
      final c = container(opsViewer);
      c.listen(stayPaymentProvider('doc-1'), (_, _) {});
      c.listen(stayPaymentProvider(''), (_, _) {});
      await _settle();
      expect(c.read(stayPaymentProvider('doc-1')).value, isNull);
      expect(c.read(stayPaymentProvider('doc-1')).hasError, isFalse);
      expect(c.read(stayPaymentProvider('')).value, isNull);
      expect(asked, isEmpty);
    });

    test('an invoice that is gone has no payment', () async {
      final c = container(opsOwner, invoice: null);
      c.listen(stayPaymentProvider('doc-1'), (_, _) {});
      await _settle();
      expect(c.read(stayPaymentProvider('doc-1')).value, isNull);
      expect(c.read(stayPaymentProvider('doc-1')).hasError, isFalse);
    });
  });

  group('the source', () {
    final src = File('lib/features/admin/ops/stay_reads.dart')
        .readAsStringSync()
        .replaceAll(RegExp(r'^\s*//.*$', multiLine: true), '');

    test('single reads only, the history capped at 50, no order that would '
        'need an index', () {
      expect(src.contains('.snapshots('), isFalse);
      expect(RegExp(r'\.get\(').allMatches(src).length, 2);
      expect(src, contains(".where('componentIds', arrayContains: "));
      expect(src, contains('.limit(50)'));
      expect(src.contains('.orderBy('), isFalse);
    });

    test('it writes nothing and names no amount', () {
      for (final banned in [
        '.set(', '.update(', '.add(', '.delete(',
        'Pkr', 'totalFx', 'amount',
      ]) {
        expect(src.contains(banned), isFalse, reason: banned);
      }
    });
  });
}
