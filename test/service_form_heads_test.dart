// The names typed on a service and the number of heads that is charged.
// Ten names pasted for one traveller were billed as one. The repair of that
// then looked at the adults of a hotel alone, although the children are
// counted in boxes of their own: four names for a family of 2 + 1 + 1 made
// six guests, PKR 180,000 instead of PKR 120,000, and the vendor's bill
// grew with it. Made-up names only.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/invoice_costs.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/traveller_lists.dart' show ListedTraveller;
import 'package:mavensfly/features/admin/invoice_service_form.dart';
import 'package:mavensfly/features/admin/widgets/vendor_field.dart';

typedef _Out = ({
  List<InvoiceItem> lines,
  ServiceCostLink? cost,
  List<ListedTraveller> travellers
});

const _family = [
  'Ahmed Sample AB1111111',
  'Sara Sample AB2222222',
  'Ali Sample AB3333333',
  'Baby Sample AB4444444',
];

Future<List<_Out?>> _open(WidgetTester t, InvoiceService service) async {
  t.view.physicalSize = const Size(1366, 3400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final out = <_Out?>[];
  await t.pumpWidget(ProviderScope(
    overrides: [
      vendorNamesProvider.overrideWith((ref) async => const <VendorName>[
            (
              id: 'VE-sample',
              name: 'Sample Hotel Desk',
              code: 'VN-1',
              city: '',
              services: ['hotels', 'visas']
            ),
          ]),
      vendorCanAddProvider.overrideWith((ref) async => true),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => FilledButton(
            onPressed: () async => out.add(await showInvoiceServiceFormWithCost(
                context, service,
                costing: true, vendorLink: true)),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
  return out;
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> _type(WidgetTester t, String key, String text) async {
  final f = find.byKey(ValueKey('svc-$key'));
  await t.ensureVisible(f);
  await t.enterText(f, text);
  await t.pumpAndSettle();
}

String _in(WidgetTester t, String key) =>
    t.widget<TextField>(find.byKey(ValueKey('svc-$key'))).controller!.text;

Future<void> _day(WidgetTester t, String key, String day) async {
  await _tap(t, find.byKey(ValueKey('svc-$key')));
  await t.tap(find.text(day).last);
  await t.pumpAndSettle();
  await t.tap(find.text('OK'));
  await t.pumpAndSettle();
}

/// Names as a person types them: one line more at a time.
Future<void> _names(WidgetTester t, List<String> names) async {
  for (var i = 1; i <= names.length; i++) {
    await _type(t, 'names', names.take(i).join('\n'));
  }
}

/// Three nights, priced per person sharing at PKR 10,000.
Future<List<_Out?>> _hotel(WidgetTester t) async {
  final out = await _open(t, InvoiceService.hotel);
  await _type(t, 'hotel', 'Sample Hotel');
  await _type(t, 'city', 'Makkah');
  await _day(t, 'checkIn', '20');
  await _day(t, 'checkOut', '23');
  await _tap(
      t,
      find.descendant(
          of: find.byKey(const ValueKey('svc-hotel-mode')),
          matching: find.text('Per person (sharing)')));
  await _type(t, 'rate', '10000');
  return out;
}

Future<InvoiceItem> _add(WidgetTester t, List<_Out?> out) async {
  await _tap(t, find.byKey(const ValueKey('svc-add')));
  return out.single!.lines.single;
}

void main() {
  testWidgets('a hotel for 2 adults, 1 child and 1 infant stays at four when '
      'the four names are typed, for the customer and for the vendor',
      (t) async {
    final out = await _hotel(t);
    await _type(t, 'guests', '2');
    await _type(t, 'children', '1');
    await _type(t, 'infants', '1');
    await t.enterText(
        find.byKey(const ValueKey('vendor-field')), 'Sample Hotel Desk');
    await t.pumpAndSettle();
    await _tap(t, find.byKey(const ValueKey('svc-pCurrency')));
    await t.tap(find.text('PKR').last);
    await t.pumpAndSettle();
    await _type(t, 'pCost', '8000');
    await _names(t, _family);
    expect(_in(t, 'guests'), '2');
    final line = await _add(t, out);
    expect(line.totalPkr, 4 * 3 * 10000);
    expect(line.details.firstWhere((d) => d.label == 'Guests').value,
        '2 adults, 1 child, 1 infant');
    expect(out.single!.cost!.amountPkr, 4 * 3 * 8000);
  });

  testWidgets('names typed first: the children counted after them are no '
      'adults', (t) async {
    final out = await _hotel(t);
    await _names(t, _family);
    expect(_in(t, 'guests'), '4');
    await _type(t, 'children', '1');
    await _type(t, 'infants', '1');
    expect(_in(t, 'guests'), '2');
    expect((await _add(t, out)).totalPkr, 4 * 3 * 10000);
  });

  testWidgets('a fifth name on a family of four is one adult more, and goes '
      'with the name', (t) async {
    await _hotel(t);
    await _type(t, 'guests', '2');
    await _type(t, 'children', '1');
    await _type(t, 'infants', '1');
    await _names(t, [..._family, 'Omar Sample AB5555555']);
    expect(_in(t, 'guests'), '3');
    await _tap(t, find.byKey(const ValueKey('svc-remove-name-4')));
    expect(_in(t, 'guests'), '2');
    // Fewer names than people: they need not all be named.
    await _tap(t, find.byKey(const ValueKey('svc-remove-name-3')));
    expect(_in(t, 'guests'), '2');
  });

  testWidgets('ten names pasted on a visa for one are ten travellers',
      (t) async {
    final out = await _open(t, InvoiceService.visa);
    await _type(t, 'visaType', 'Umrah Visa');
    await _type(t, 'fee', '40000');
    await _type(t, 'names',
        [for (var i = 0; i < 10; i++) 'Sample $i AB000000$i'].join('\n'));
    expect(_in(t, 'travellers'), '10');
    final line = await _add(t, out);
    expect((line.qty, line.totalPkr), (10, 400000));
  });

  testWidgets('a passport typed on a line of its own, then put right, is one '
      'traveller', (t) async {
    final out = await _open(t, InvoiceService.visa);
    await _type(t, 'visaType', 'Umrah Visa');
    await _type(t, 'fee', '40000');
    await _type(t, 'names', 'Ahmed Sample\nAB1111111');
    expect(_in(t, 'travellers'), '2');
    await _type(t, 'names', 'Ahmed Sample AB1111111');
    expect(_in(t, 'travellers'), '1');
    final line = await _add(t, out);
    expect((line.qty, line.totalPkr), (1, 40000));
  });

  testWidgets('a number typed by hand stays when a name goes', (t) async {
    await _open(t, InvoiceService.visa);
    await _type(t, 'names', 'Ahmed Sample\nSara Sample\nAli Sample');
    expect(_in(t, 'travellers'), '3');
    await _type(t, 'travellers', '5');
    await _type(t, 'names', 'Ahmed Sample');
    expect(_in(t, 'travellers'), '5');
  });

  // As before: the number that counted these very lines follows them down.
  testWidgets('a traveller taken off a visa for two leaves one', (t) async {
    await _open(t, InvoiceService.visa);
    await _type(t, 'travellers', '2');
    await _type(t, 'names', 'Ahmed Sample\nSara Sample');
    await _tap(t, find.byKey(const ValueKey('svc-remove-name-0')));
    expect(_in(t, 'travellers'), '1');
  });
}
