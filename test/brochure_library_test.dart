import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/brochure_library.dart';
import 'package:mavensfly/features/admin/brochure_library.dart';

class _Api extends BrochureApi {
  _Api(this.shelf);
  final BrochureShelf shelf;
  @override
  Future<BrochureShelf> load() async => shelf;
  @override
  Future<Uint8List> bytes(Brochure b, {void Function(double)? progress}) async =>
      Uint8List(0);
}

const _b = Brochure(
  id: 'b1',
  title: 'Umrah packages 2027',
  name: 'umrah-2027.pdf',
  mime: 'application/pdf',
  size: 3 * 1024 * 1024,
  category: 'Umrah',
  note: 'Valid until 30 March.',
  parts: 7,
  uploadedBy: 'Omar Farooq',
  uploadedAt: '2026-12-12T09:00:00.000Z',
);

Future<void> _pump(WidgetTester t, BrochureShelf shelf, Size size) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
      home: Scaffold(
          body: Padding(
              padding: const EdgeInsets.all(16),
              child: BrochureLibrary(api: _Api(shelf))))));
  await t.pumpAndSettle();
}

void main() {
  test('a file is cut into parts that join back', () {
    final text = 'A' * 1500;
    final parts = brochureParts(text, 600);
    expect(parts.map((p) => p.length), [600, 600, 300]);
    expect(parts.join(), text);
    expect(brochureParts('', 600), isEmpty);
  });

  test('which files the library takes', () {
    expect(brochureMimeOf('a.PDF'), 'application/pdf');
    expect(brochureMimeOf('poster.jpeg'), 'image/jpeg');
    expect(brochureMimeOf('rates.docx'), isNull);
    expect(_b.sizeLabel, '3.0 MB');
  });

  for (final size in const [Size(1400, 900), Size(390, 800)]) {
    testWidgets('Sales at ${size.width.toInt()} wide: download and share, '
        'no add and no remove', (t) async {
      await _pump(
          t,
          const BrochureShelf(items: [_b], categories: ['Umrah', 'Other']),
          size);
      expect(find.text('Umrah packages 2027'), findsOneWidget);
      expect(find.byKey(const ValueKey('brochure-download-b1')), findsOneWidget);
      expect(find.byKey(const ValueKey('brochure-share-b1')), findsOneWidget);
      expect(find.byKey(const ValueKey('brochure-add')), findsNothing);
      expect(find.byKey(const ValueKey('brochure-remove-b1')), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('an uploader gets Add and Remove', (t) async {
    await _pump(
        t,
        const BrochureShelf(
            items: [_b], canUpload: true, categories: ['Umrah', 'Other']),
        const Size(1400, 900));
    expect(find.byKey(const ValueKey('brochure-add')), findsOneWidget);
    expect(find.byKey(const ValueKey('brochure-remove-b1')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('brochure-add')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('brochure-pick')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('brochure-save')));
    await t.pump();
    expect(find.text('Choose the files.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('files are ticked one by one or all at once for one download',
      (t) async {
    await _pump(
        t,
        BrochureShelf(items: [
          _b,
          Brochure(
              id: 'b2', title: 'Hajj poster', name: 'hajj.png',
              mime: 'image/png', size: 1000, category: 'Hajj', note: '',
              parts: 1, uploadedBy: 'Omar', uploadedAt: _b.uploadedAt),
        ], categories: const ['Umrah', 'Hajj']),
        const Size(1400, 900));
    expect(find.byKey(const ValueKey('brochure-download-marked')), findsNothing);
    await t.tap(find.byKey(const ValueKey('brochure-mark-b1')));
    await t.pump();
    expect(find.text('Download 1 file'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('brochure-select-all')));
    await t.pump();
    expect(find.text('Download 2 files'), findsOneWidget);
    expect(find.text('2 selected'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('brochure-select-all')));
    await t.pump();
    expect(find.byKey(const ValueKey('brochure-download-marked')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('an empty library tells Sales who fills it', (t) async {
    await _pump(t, const BrochureShelf(), const Size(1400, 900));
    expect(find.text('No brochures yet'), findsOneWidget);
    expect(find.textContaining('Operations and Accounts add them'),
        findsOneWidget);
  });
}
