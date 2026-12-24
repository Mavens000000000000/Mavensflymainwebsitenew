// The bank slip of a payment is found where the payment is (review of 24
// December 2026, DOORS-1). A payment over three invoices is one line of the
// Vouchers list, known by the number of the payment. Its slip hangs on the
// receipt of one of its parts, where Receive payment files it and where
// Invoices & Receipts looks. The paperclip of the line asked under the number
// of the payment, which no receipt of it has: "No file is attached", with the
// slip lying on part 2.
//
// The real screens over the real repository; the files are kept by a stand-in
// for the server that answers as functions/document-vault.js does. Made-up
// names only.
// ignore_for_file: depend_on_referenced_packages
import 'dart:typed_data';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/document_vault.dart';
import 'package:mavensfly/features/admin/admin_finance.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/documents/document_widgets.dart';

import 'console_windows.dart';
import 'support/gill_ledger.dart';
import 'support/one_payment.dart';
import 'support/shots.dart' show loadConsoleFonts;
import 'support/signed_in.dart';

const _first = 'MF-RCP-261220-0001-P15250';
const _second = 'MF-RCP-261220-0002-P110880';
const _third = 'MF-RCP-261221-0001-P73870';

/// The company's files, by the record each hangs on.
class _Files implements DocumentVaultApi {
  final kept = <Map<String, dynamic>>[];

  /// What was asked for, in order.
  final asked = <String>[];

  void put(
    String receipt,
    String name, {
    String status = 'uploaded',
    String type = 'receipt',
  }) => kept.add({
    'id': 'd${kept.length + 1}',
    'fileName': name,
    'mime': 'application/pdf',
    'size': 90000,
    'status': status,
    'statusLabel': '${status[0].toUpperCase()}${status.substring(1)}',
    'categoryLabel': 'Customer Receipts',
    'createdAt': '2026-12-22T09:0${kept.length}:00Z',
    'linkType': type,
    'linkId': receipt,
    'linkLabel': '$receipt · Al Noor Travels',
    'mine': true,
  });

  Iterable<Map<String, dynamic>> _on(String type, String id) => kept.where(
    (d) => d['linkType'] == type && d['linkId'] == id,
  );

  /// `summaryOf` of functions/document-vault.js.
  DocSummary _sum(Iterable<Map<String, dynamic>> all) {
    final live = [
      for (final d in all)
        if ('${d['supersededBy'] ?? ''}'.isEmpty) '${d['status']}',
    ];
    if (live.isEmpty) return const DocSummary('none', 'Receipt Not Attached', 0);
    if (live.every((s) => s == 'verified')) {
      return DocSummary('verified', 'Verified', live.length);
    }
    return DocSummary(
      'uploaded',
      'Receipt Uploaded',
      live.length,
      'Verification Pending',
    );
  }

  @override
  Future<({List<VaultDoc> docs, DocSummary summary, int hidden})> forLink(
    DocLink link,
  ) async {
    asked.add('${link.type} ${link.id}');
    final on = _on(link.type, link.id);
    return (
      docs: [for (final d in on) VaultDoc.fromMap(d)],
      summary: _sum(on),
      hidden: 0,
    );
  }

  @override
  Future<Map<String, DocSummary>> summaries(
    String linkType,
    List<String> ids,
  ) async => {for (final id in ids) id: _sum(_on(linkType, id))};

  @override
  Future<VaultDoc> upload(
    PickedDoc file, {
    required String category,
    required DocLink link,
    String bookingId = '',
    String partyId = '',
    String partyName = '',
    String paymentId = '',
    String passengerId = '',
    String replaces = '',
    void Function(double done)? onProgress,
  }) async {
    final old = kept.where((d) => d['id'] == replaces).firstOrNull;
    // The server takes a new version on the record of the old one only.
    if (replaces.isNotEmpty &&
        (old == null ||
            old['linkType'] != link.type ||
            old['linkId'] != link.id)) {
      throw const DocFailure('The file to replace was not found.');
    }
    put(link.id, file.name, type: link.type);
    old?['supersededBy'] = kept.last['id'];
    return VaultDoc.fromMap(kept.last);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The file the person chooses on his computer.
class _Chosen extends FileSelectorPlatform {
  _Chosen(this.name);
  final String name;

  XFile get _file => XFile.fromData(Uint8List(3000), name: name, path: name);

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async => _file;

  @override
  Future<List<XFile>> openFiles({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async => [_file];
}

Finder get _panel => find.byType(DocumentsPanel).last;

Future<void> _close(WidgetTester t) =>
    press(t, find.descendant(of: _panel, matching: find.byTooltip('Close')));

/// Presses what reads a chosen file from the disk, which takes real time.
Future<void> _choose(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await settle(t, 3);
  await t.runAsync(() async {
    await t.tap(f);
    await Future<void>.delayed(const Duration(milliseconds: 60));
  });
  await settle(t, 20);
}

/// [body] with [child] on the screen, over the payment of the example and
/// [onAccount] more that stays on the account.
Future<void> _on(
  WidgetTester t,
  Widget child,
  _Files files,
  Future<void> Function() body, {
  Size size = laptop,
  num onAccount = 0,
}) async {
  windowSize(t, size);
  await FakeServer().run(() async {
    await t.runAsync(() async {
      await seedExample();
      await payExample(onAccount: onAccount);
    });
    await t.pumpWidget(
      consoleWindows(
        child,
        overrides: [documentVaultProvider.overrideWithValue(files)],
      ),
    );
    await settle(t);
    await body();
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 11));
    await t.pumpWidget(const SizedBox());
  });
}

/// Finds the payment in the Vouchers list and opens the files of its line.
Future<void> _filesOfTheLine(WidgetTester t) async {
  await t.enterText(
    find.widgetWithText(TextField, 'Search ref / party / amount…'),
    kNoorPaid,
  );
  await settle(t);
  await press(t, find.byType(DocumentsIconButton).hitTestable());
}

void main() {
  setUpAll(() async {
    await installLedger();
    await loadConsoleFonts();
  });

  for (final (where, size) in [('laptop', laptop), ('phone', phone)]) {
    for (final onAccount in [0, 40000]) {
      testWidgets('$where: the slip on any part of a payment is seen from its '
          'line in the Vouchers list${onAccount > 0 ? ', a part of it on '
                    'account' : ''}', (t) async {
        final files = _Files()
          ..put(_second, 'bank slip.pdf')
          ..put(kNoorPaid, 'filed under the payment.pdf');
        await _on(t, const VouchersScreen(), files, () async {
          await _filesOfTheLine(t);
          final said = wordsOf(t, _panel);
          expect(said, startsWith('Files · $kNoorPaid | '));
          expect(said, contains('bank slip.pdf'));
          expect(said, contains('filed under the payment.pdf'));
          expect(said, contains('RECEIPT UPLOADED'));
          expect(said, isNot(contains('No file is attached')));
          // It says which part each of them hangs on.
          expect(said, contains(_second));
          expect(files.asked.toSet(), {
            for (final n in [_first, _second, _third, kNoorPaid]) 'receipt $n',
          });
          expect(files.asked, hasLength(4), reason: 'each once');
        }, size: size, onAccount: onAccount);
      });
    }
  }

  testWidgets('a paper put on from the line hangs on the first receipt of the '
      'payment: its window and Invoices & Receipts have it', (t) async {
    final files = _Files();
    FileSelectorPlatform.instance = _Chosen('cheque.pdf');
    await _on(t, const VouchersScreen(), files, () async {
      await _filesOfTheLine(t);
      expect(wordsOf(t, _panel), contains('RECEIPT NOT ATTACHED'));
      await _choose(t, key('doc-add'));
      expect(wordsOf(t, _panel), contains('cheque.pdf'));
      expect(
        [for (final d in files.kept) '${d['linkType']} ${d['linkId']}'],
        ['receipt $_first'],
      );
      await _close(t);
      // The window of the payment: the paperclip of its first part.
      await press(t, find.byTooltip('View voucher details'));
      await press(
        t,
        find.descendant(
          of: key('payment-part-0'),
          matching: find.byType(DocumentsIconButton),
        ),
      );
      expect(wordsOf(t, _panel), contains('cheque.pdf'));
      await _close(t);
    });
  });

  testWidgets('and is "Receipt Uploaded" in Invoices & Receipts', (t) async {
    final files = _Files()..put(_first, 'cheque.pdf');
    await _on(t, const AdminInvoicesSection(), files, () async {
      await press(t, key('invoice-type-filter'));
      await press(t, find.text('Type: Receipts').last);
      expect(
        [
          for (final e in find.byType(DocStatusTag).evaluate())
            (e.widget as DocStatusTag).summary.label,
        ]..sort(),
        ['Receipt Not Attached', 'Receipt Not Attached', 'Receipt Uploaded'],
      );
    });
  });

  testWidgets('a new version of a file stays on the part its file hangs on', (
    t,
  ) async {
    final files = _Files()..put(_second, 'bank slip.pdf');
    FileSelectorPlatform.instance = _Chosen('bank slip, readable.pdf');
    await _on(t, const VouchersScreen(), files, () async {
      await _filesOfTheLine(t);
      await press(
        t,
        find.descendant(of: _panel, matching: find.byTooltip('More')),
      );
      await _choose(t, find.text('Replace with a new version'));
      expect(wordsOf(t, _panel), contains('bank slip, readable.pdf'));
      expect(
        [for (final d in files.kept) '${d['linkId']} ${d['fileName']}'],
        ['$_second bank slip.pdf', '$_second bank slip, readable.pdf'],
      );
    });
  });

  test('the files of several records as one tag, by the rule of the server', () {
    const none = DocSummary('none', 'Receipt Not Attached', 0);
    const up = DocSummary(
      'uploaded',
      'Receipt Uploaded',
      2,
      'Verification Pending',
    );
    const ok = DocSummary('verified', 'Verified', 1);
    const wait = DocSummary('pending', 'Upload Pending', 1);
    const failed = DocSummary('failed', 'Upload Failed', 1);
    String of(List<DocSummary> all) {
      final s = DocSummary.together(all);
      return '${s.key} ${s.label} ${s.count}';
    }

    expect(of([none, none]), 'none Receipt Not Attached 0');
    expect(of([none, up, none]), 'uploaded Receipt Uploaded 2');
    expect(of([ok, none, ok]), 'verified Verified 2');
    expect(of([ok, up]), 'uploaded Receipt Uploaded 3');
    expect(of([ok, wait]), 'uploaded Receipt Uploaded 2');
    expect(of([failed, wait]), 'pending Upload Pending 2');
    expect(of([none, failed]), 'failed Upload Failed 1');
  });
}
