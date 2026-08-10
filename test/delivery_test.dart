import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/admin_delivery.dart';

/// The delivery screen exists to answer one question — "did it arrive?" —
/// so the counting behind it has to be right. A tile that says "3
/// delivered" when one of the three failed is worse than no screen: it
/// converts an unknown into a wrong answer.
void main() {
  FanoutRecord record(List<Map<String, dynamic>> vendors,
          {String master = 'ok'}) =>
      FanoutRecord.fromMap('inquiries_abc', {
        'reference': 'MF-REQ-260810-1111',
        'at': '2026-08-10T09:00:00Z',
        'service': 'hotel',
        'master': master,
        'vendors': vendors,
      });

  test('the three outcomes are counted apart', () {
    // They are three different jobs: a failure is a broken sheet, an
    // unconfigured vendor is a setup task, and ok is nothing to do.
    // Folding them together hides whichever is rarer.
    final r = record([
      {'vendor': 'v1', 'name': 'A', 'sheet': 'ok'},
      {'vendor': 'v2', 'name': 'B', 'sheet': 'failed 500: script exploded'},
      {'vendor': 'v3', 'name': 'C', 'sheet': 'not configured'},
      {'vendor': 'v4', 'name': 'D', 'sheet': 'ok'},
    ]);
    expect(r.delivered, 2);
    expect(r.failed, 1);
    expect(r.unconfigured, 1);
  });

  test('a request that reached nobody counts nothing as delivered', () {
    final r = record([
      {'vendor': 'v1', 'name': 'A', 'sheet': 'not configured'},
      {'vendor': 'v2', 'name': 'B', 'sheet': 'failed 403: forbidden'},
    ]);
    expect(r.delivered, 0);
    expect(r.failed, 1);
  });

  test('no suppliers matched at all is not a failure, and not a success',
      () {
    // A request for a service nobody supplies. Zero of everything, which
    // is exactly what the operator needs to see — the screen must not
    // paint it red as though a sheet had broken.
    final r = record(const []);
    expect(r.delivered, 0);
    expect(r.failed, 0);
    expect(r.unconfigured, 0);
  });

  test('the reference is what a customer would quote', () {
    expect(record(const []).reference, 'MF-REQ-260810-1111');
  });

  test('a record with no reference falls back to something, not empty', () {
    // Never show a blank row: an operator cannot act on one.
    final r = FanoutRecord.fromMap('inquiries_abc', const {});
    expect(r.reference, isNotEmpty);
  });

  test('the timestamp parses, so recent really is recent', () {
    // The list sorts on this. An unparsed date sorts every row to the
    // bottom and quietly turns "recent distributions" into "some
    // distributions, in no order".
    expect(record(const []).at, isNotNull);
    expect(record(const []).at!.toUtc().hour, 9);
  });

  test('rubbish in the vendors array does not crash the screen', () {
    // This document is written by a Cloud Function against live data. A
    // malformed entry must degrade to a missing row, not an admin
    // console that will not open.
    final r = FanoutRecord.fromMap('x', const {
      'vendors': ['not a map', 42, null],
    });
    expect(r.vendors, isEmpty);
    expect(r.delivered, 0);
  });
}
