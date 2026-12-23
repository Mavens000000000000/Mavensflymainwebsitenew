// A vendor name typed in full links that vendor, tapped or not. Before,
// only a tap on the list linked it: a booking typed quickly saved the
// name with no vendor account behind it.
//
// The list offers this service's vendors only (owner, 22 December), and
// it is never a dead end: with nobody marked for the service everybody is
// offered, "Show all vendors" opens the whole master, the vendor already
// on the form stays in it, and a list that did not load says so.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/widgets/vendor_field.dart';

const _hotels = (
  id: 'v1',
  name: 'Makkah Hotels Co',
  code: 'VN-1',
  city: '',
  services: ['hotels']
);
const _transport = (
  id: 'v2',
  name: 'Makkah Transport',
  code: 'VN-2',
  city: '',
  services: ['transport']
);

/// Marked for hotels too; its first word is no transport vendor's.
const _noor = (
  id: 'v4',
  name: 'Noor Hotel Desk',
  code: 'VN-4',
  city: '',
  services: ['hotels']
);

/// Not marked for any service in the Vendor Master.
const _unmarked = (
  id: 'v3',
  name: 'Sample Coaches',
  code: 'VN-3',
  city: 'Jeddah',
  services: <String>[]
);

/// The field on a form of [service], over [load]; returns the ids it
/// handed back.
Future<List<String>> _pump(WidgetTester t, String service,
    Future<List<VendorName>> Function() load,
    {String text = '', bool mayAdd = false}) async {
  final picked = <String>[];
  await t.pumpWidget(ProviderScope(
    overrides: [
      vendorNamesProvider.overrideWith((ref) => load()),
      vendorCanAddProvider.overrideWith((ref) async => mayAdd),
    ],
    child: MaterialApp(
        home: Scaffold(
            body: VendorField(
                controller: TextEditingController(text: text),
                service: service,
                onPicked: picked.add))),
  ));
  await t.pumpAndSettle();
  return picked;
}

final _box = find.byKey(const ValueKey('vendor-field'));
final _search = find.byKey(const ValueKey('picker-search'));

/// The vendors the popup lists, in order.
List<String> _listed(WidgetTester t) => [
      for (final v in const [_hotels, _transport, _unmarked])
        if (find.byKey(ValueKey('picker-option-${v.id}')).evaluate().isNotEmpty)
          v.name,
    ];

final _all = find.text('Show all vendors');
final _new = find.text('Add new vendor…');

/// What stands in the search of the popup.
String _sought(WidgetTester t) => t.widget<TextField>(_search).controller!.text;

void main() {
  testWidgets('typing the whole name links the vendor; a part does not',
      (t) async {
    final picked =
        await _pump(t, 'hotel', () async => const [_hotels, _transport]);
    await t.enterText(_box, 'Makkah');
    await t.pump();
    expect(picked.last, '');
    await t.enterText(_box, 'makkah hotels co ');
    await t.pump();
    expect(picked.last, 'v1');
  });

  testWidgets('a vendor of another service, or of none, is linked by its full '
      'name too', (t) async {
    final picked = await _pump(
        t, 'hotel', () async => const [_hotels, _transport, _unmarked]);
    await t.enterText(_box, 'Makkah Transport');
    await t.pump();
    expect(picked.last, 'v2');
    await t.enterText(_box, 'sample coaches');
    await t.pump();
    expect(picked.last, 'v3');
  });

  testWidgets('of two vendors with one name the one of this service is meant',
      (t) async {
    const twin = (
      id: 'v9',
      name: 'Makkah Hotels Co',
      code: 'VN-9',
      city: '',
      services: ['transport']
    );
    final picked = await _pump(t, 'hotel', () async => const [twin, _hotels]);
    await t.enterText(_box, 'Makkah Hotels Co');
    await t.pump();
    expect(picked.last, 'v1');
  });

  testWidgets('a tap opens the list, with this service\'s vendors only; one '
      'tap more opens them all, and the search goes along', (t) async {
    final picked = await _pump(
        t, 'transport', () async => const [_hotels, _transport, _unmarked]);
    await t.tap(_box);
    await t.pumpAndSettle();
    expect(_listed(t), ['Makkah Transport']);

    // A vendor that is not marked for transport is found all the same.
    await t.enterText(_search, 'coaches');
    await t.pumpAndSettle();
    expect(_listed(t), isEmpty);
    expect(_all, findsOneWidget);
    await t.tap(_all);
    await t.pumpAndSettle();
    expect(_sought(t), 'coaches');
    expect(_listed(t), ['Sample Coaches']);
    expect(_all, findsNothing);
    await t.enterText(_search, '');
    await t.pumpAndSettle();
    expect(_listed(t), ['Makkah Hotels Co', 'Makkah Transport', 'Sample Coaches']);
    await t.tap(find.text('Sample Coaches'));
    await t.pumpAndSettle();
    expect(picked.last, 'v3');
    expect(t.widget<TextField>(_box).controller!.text, 'Sample Coaches');

    // It is on the form now: the short list keeps it.
    await t.tap(_box);
    await t.pumpAndSettle();
    expect(_listed(t), ['Makkah Transport', 'Sample Coaches']);
  });

  // The words of a new vendor may all occur in other vendors' names. Then
  // "Show all vendors" was found, and the way to add the vendor was gone.
  testWidgets('a new vendor can be added while only "Show all vendors" is '
      'found, there and in the full list', (t) async {
    await _pump(t, 'transport',
        () async => const [_hotels, _transport, _unmarked, _noor],
        mayAdd: true);
    await t.tap(_box);
    await t.pumpAndSettle();
    await t.enterText(_search, 'makkah');
    await t.pumpAndSettle();
    expect(_listed(t), ['Makkah Transport']);
    expect(_new, findsNothing, reason: 'the one wanted may be listed');

    await t.enterText(_search, 'Noor Coaches');
    await t.pumpAndSettle();
    expect(_listed(t), isEmpty);
    expect(_all, findsOneWidget);
    expect(_new, findsOneWidget);
    // Enter looks among all the vendors first, for the same words.
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(_sought(t), 'Noor Coaches');
    expect(_listed(t), isEmpty);
    expect(_all, findsNothing);
    await t.tap(_new);
    await t.pumpAndSettle();
    expect(find.text('New transport vendor'), findsOneWidget);
  });

  testWidgets('a login that may not add a vendor is not offered it either',
      (t) async {
    await _pump(t, 'transport',
        () async => const [_hotels, _transport, _unmarked, _noor]);
    await t.tap(_box);
    await t.pumpAndSettle();
    await t.enterText(_search, 'Noor Coaches');
    await t.pumpAndSettle();
    expect(_all, findsOneWidget);
    expect(_new, findsNothing);
  });

  testWidgets('nobody is marked for transport: everybody is offered',
      (t) async {
    final picked =
        await _pump(t, 'transport', () async => const [_hotels, _unmarked]);
    await t.tap(_box);
    await t.pumpAndSettle();
    expect(_listed(t), ['Makkah Hotels Co', 'Sample Coaches']);
    expect(_all, findsNothing);
    await t.tap(find.text('Sample Coaches'));
    await t.pumpAndSettle();
    expect(picked.last, 'v3');
  });

  testWidgets('what is typed goes on in the search; a vendor already linked '
      'shows the list', (t) async {
    await _pump(
        t, 'transport', () async => const [_hotels, _transport, _unmarked],
        text: 'makkah tr');
    await t.tap(_box);
    await t.pumpAndSettle();
    expect(t.widget<TextField>(_search).controller!.text, 'makkah tr');
    expect(_listed(t), ['Makkah Transport']);
    await t.tap(find.text('Makkah Transport'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('vendor-browse')));
    await t.pumpAndSettle();
    expect(_search, findsOneWidget, reason: 'one popup, not two');
    expect(t.widget<TextField>(_search).controller!.text, '');
  });

  for (final (what, failure) in [
    ('refused by the server', StateError('Your login cannot see vendors.')),
    ('lost on the way', Exception('offline')),
  ]) {
    testWidgets('a list $what says so, and the next tap asks again',
        (t) async {
      var up = false;
      final picked = await _pump(
          t,
          'hotel',
          () async => up
              ? const <VendorName>[_hotels, _transport]
              : throw failure);
      const words = 'The vendor list could not be loaded. Tap the box to try '
          'again.';
      await t.enterText(_box, 'Makkah Hotels Co');
      await t.pump();
      expect(find.text(words), findsOneWidget,
          reason: 'the name was not linked, and this is why');
      expect(picked.last, '');

      await t.tap(_box);
      await t.pumpAndSettle(const Duration(milliseconds: 500));
      expect(_search, findsNothing, reason: 'no empty list');
      expect(find.text(words), findsOneWidget);

      up = true;
      await t.tap(_box);
      await t.pumpAndSettle();
      expect(_listed(t), ['Makkah Hotels Co']);
      await t.tap(find.text('Makkah Hotels Co').last);
      await t.pumpAndSettle();
      expect(picked.last, 'v1');
      expect(find.text(words), findsNothing);
    });
  }
}
