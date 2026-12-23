// Which vendors the Post window offers (audit 29, orders-E9): hotel, ticket
// and transport vendors stood in the list of a visa. The owner's order of 22
// December: a vendor only in his own marked service, everywhere a cost is
// entered.
//
// Every vendor and traveller is made up.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/fake_posting_server.dart';
import 'support/made_up_sign_in.dart';
import 'support/post_window.dart';

void main() {
  setUpAll(signInMadeUp);

  /// The window over two visas; [marked] is what the Vendor Master says of
  /// each vendor, null when it does not answer.
  Future<void> on(WidgetTester t, Map<String, List<String>>? marked,
          Future<void> Function(PostWindow w) body) =>
      http.runWithClient(() async {
        final w = await PostWindow.open(
            t, [visaRow('1', 'Test Traveller 1', back: true),
                visaRow('2', 'Test Traveller 2', back: true)],
            service: 'visa');
        await body(w);
      }, () => MockClient((r) async {
            http.Response say(Object body) =>
                http.Response(jsonEncode(body), 200);
            if (r.url.path.endsWith('/admin/vendor-names') && marked != null) {
              return say({
                'vendors': [
                  for (final v in kTestVendors.entries)
                    {'id': v.key, 'name': v.value, 'services': marked[v.key]},
                ],
              });
            }
            if (r.url.path.endsWith('/admin/posting/party')) {
              return say({'ok': true, 'id': 'V9', 'name': 'Test Vendor Nine'});
            }
            return http.Response('{"error":"not now"}', 503);
          }));

  /// The rows of the popup from top to bottom, without the add row.
  List<String> offered(PostWindow w) {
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

  Future<void> search(PostWindow w, String words) async {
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
}
