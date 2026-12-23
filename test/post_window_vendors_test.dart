// Which vendors the Post window and Edit of a posted entry offer (audit 29,
// orders-E9): hotel, ticket and transport vendors stood in the list of a
// visa. The owner's order of 22 December: a vendor only in his own marked
// service, everywhere a cost is entered.
//
// Every vendor and traveller is made up.
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_posting_server.dart';
import 'support/made_up_sign_in.dart';
import 'support/post_window.dart';
import 'support/posting_desk.dart';
import 'support/vendor_master.dart';

void main() {
  setUpAll(signInMadeUp);

  /// The Post window over two visas.
  Future<void> on(WidgetTester t, Map<String, List<String>>? marked,
          Future<void> Function(PostWindow w) body) =>
      withVendorMaster(marked, () async => body(await PostWindow.open(
            t, [visaRow('1', 'Test Traveller 1', back: true),
                visaRow('2', 'Test Traveller 2', back: true)],
            service: 'visa')));

  /// Edit of a posted visa whose cost is on [vendor]'s account.
  Future<void> edit(WidgetTester t, Map<String, List<String>>? marked,
          Future<void> Function(PostingDesk d) body, {String vendor = 'V1'}) =>
      withVendorMaster(marked, () async {
        final d = await PostingDesk.open(
            t, [visaRow('1', 'Test Traveller 1', cost: 30000, vendor: vendor)],
            visas: true);
        await d.tap('posting-view-posted');
        await d.tap('posting-view-1');
        await d.tap('posting-entry-edit');
        await body(d);
      });

  /// The rows of the popup from top to bottom, without the add row.
  List<String> offered(Desk w) {
    final at = {
      for (final k in ['', 'V1', 'V2', 'V9', '__more__'])
        if (w.has('picker-option-$k'))
          w.t.getTopLeft(w.key('picker-option-$k')).dy: switch (k) {
            '' => 'none',
            '__more__' => 'more',
            _ => k,
          },
    };
    return [for (final y in at.keys.toList()..sort()) at[y]!];
  }

  Future<void> search(Desk w, String words) async {
    await w.t.enterText(w.key('picker-search'), words);
    await w.t.pumpAndSettle();
  }

  const visaAndHotel = {
    'V1': ['visas'],
    'V2': ['hotels'],
  };

  testWidgets('those of the service, and the others behind "Show every vendor"',
      (t) => on(t, visaAndHotel, (w) async {
            await w.tap('post-vendor-1');
            expect(offered(w), ['none', 'V1', 'more']);
            expect(find.text('Show every vendor'), findsOneWidget);
            await t.tap(find.text('Show every vendor'));
            await t.pumpAndSettle();
            expect(offered(w), ['none', 'V1', 'V2']);
            expect(find.text('OTHER SERVICE'), findsOneWidget);
            await t.tap(find.text('Test Vendor Two'));
            await t.pumpAndSettle();
            expect(find.text('Test Vendor Two'), findsOneWidget);

            // He stays in the box that holds him, and there alone.
            await w.tap('post-vendor-1');
            expect(offered(w), ['none', 'V1', 'V2']);
            await t.tap(find.byTooltip('Close'));
            await t.pumpAndSettle();
            await w.tap('post-vendor-2');
            expect(offered(w), ['none', 'V1', 'more']);
          }));

  testWidgets('"Vendor for all" offers the same',
      (t) => on(t, visaAndHotel, (w) async {
            await w.tap('post-vendor-all');
            expect(offered(w), ['none', 'V1', 'more']);
          }));

  testWidgets('a name that is typed finds any of them, so that nobody is '
      'added a second time', (t) => on(t, visaAndHotel, (w) async {
        await w.tap('post-vendor-1');
        await search(w, 'vendor two');
        expect(offered(w), ['V2']);
        expect(find.text('Add new vendor…'), findsNothing);
        await search(w, 'vendor');
        expect(offered(w), ['V1', 'V2'], reason: 'his own service first');
        await search(w, 'nobody of this name');
        expect(find.text('Add new vendor…'), findsOneWidget);
      }));

  testWidgets('one added here is offered to every row of it',
      (t) => on(t, visaAndHotel, (w) async {
            await w.tap('post-vendor-1');
            await w.press('Add new vendor…');
            await w.text('add-party-name', 'Test Vendor Nine');
            await w.tap('add-party-save');
            await w.tap('post-vendor-2');
            expect(offered(w), ['none', 'V1', 'V9', 'more']);
          }));

  for (final (so, marked) in [
    ('nobody is marked for any service', <String, List<String>>{}),
    ('the Vendor Master does not answer', null),
  ]) {
    testWidgets('while $so every vendor is there, as before',
        (t) => on(t, marked, (w) async {
              await w.tap('post-vendor-1');
              expect(offered(w), ['none', 'V1', 'V2']);
            }));
  }

  group('Edit of a posted entry', () {
    const box = 'posting-entry-vendor';
    Finder inBox(Desk d, String name) =>
        find.descendant(of: d.key(box), matching: find.text(name));

    testWidgets('offers those of the service first; one of the others takes '
        'the cost all the same', (t) => edit(t, visaAndHotel, (d) async {
          await d.tap(box);
          expect(offered(d), ['none', 'V1', 'more']);
          expect(find.text('1 account · search by name, code or phone'),
              findsOneWidget);
          await d.press('Show every vendor');
          expect(offered(d), ['none', 'V1', 'V2']);
          expect(find.text('OTHER SERVICE'), findsOneWidget);
          await d.press('Test Vendor Two');
          expect(inBox(d, 'Test Vendor Two'), findsOneWidget);

          // Both that the bill is his now and whose it was are in the list.
          await d.tap(box);
          expect(offered(d), ['none', 'V1', 'V2']);
          await t.tap(find.byTooltip('Close'));
          await t.pumpAndSettle();
          await d.tap('posting-entry-save');
          expect(d.server.calls.last, contains(' cost=V2/30000 '));
        }));

    testWidgets('a name that is typed finds any of them',
        (t) => edit(t, visaAndHotel, (d) async {
              await d.tap(box);
              await search(d, 'vendor two');
              expect(offered(d), ['V2']);
            }));

    testWidgets('the vendor whose bill it is stays in the list, whatever he '
        'is marked for', (t) => edit(t, const {
          'V1': ['visas'],
          'V2': ['hotels'],
        }, vendor: 'V2', (d) async {
          expect(inBox(d, 'Test Vendor Two'), findsOneWidget);
          await d.tap(box);
          expect(offered(d), ['none', 'V1', 'V2']);
          await d.press('Test Vendor One');
          expect(inBox(d, 'Test Vendor One'), findsOneWidget);
          await d.tap(box);
          expect(offered(d), ['none', 'V1', 'V2'],
              reason: 'whoever changes his mind finds him again');
        }));

    for (final (so, marked) in [
      ('nobody is marked for any service', <String, List<String>>{}),
      ('the Vendor Master does not answer', null),
    ]) {
      testWidgets('while $so every vendor is there, as before',
          (t) => edit(t, marked, (d) async {
                await d.tap(box);
                expect(offered(d), ['none', 'V1', 'V2']);
              }));
    }

    testWidgets('asks the Vendor Master once, and only where there is a box '
        'for the vendor', (t) async {
      var asked = 0;
      await withVendorMaster(visaAndHotel, asked: () => asked++, () async {
        final d = await PostingDesk.open(t, [
          visaRow('1', 'Test Traveller 1', cost: 30000),
          visaRow('2', 'Test Traveller 2', invoice: ''),
        ], visas: true);
        await d.tap('posting-view-all');
        await d.tap('posting-view-2');
        await d.tap('posting-entry-edit');
        expect(d.has(box), isFalse);
        expect(asked, 0);
        await d.press('Close');
        await d.tap('posting-view-1');
        expect(asked, 0, reason: 'nothing is chosen in the view');
        await d.tap('posting-entry-edit');
        await d.tap('posting-entry-back');
        await d.tap('posting-entry-edit');
        expect(asked, 1);
      });
    });
  });
}
