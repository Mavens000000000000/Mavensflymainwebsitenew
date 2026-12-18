// A vendor name typed in full links that vendor, tapped or not. Before,
// only a tap on the list linked it: a booking typed quickly saved the
// name with no vendor account behind it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/widgets/vendor_field.dart';

void main() {
  testWidgets('typing the whole name links the vendor; a part does not',
      (t) async {
    final c = TextEditingController();
    final picked = <String>[];
    await t.pumpWidget(ProviderScope(
      overrides: [
        vendorNamesProvider.overrideWith((ref) async => const <VendorName>[
              (id: 'v1', name: 'Makkah Hotels Co', code: 'VN-1', city: '', services: ['hotels']),
              (id: 'v2', name: 'Makkah Transport', code: 'VN-2', city: '', services: ['transport']),
            ]),
        vendorCanAddProvider.overrideWith((ref) async => false),
      ],
      child: MaterialApp(
          home: Scaffold(
              body: VendorField(
                  controller: c, service: 'hotel', onPicked: picked.add))),
    ));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('vendor-field')), 'Makkah');
    await t.pump();
    expect(picked.last, '');
    await t.enterText(
        find.byKey(const ValueKey('vendor-field')), 'makkah hotels co ');
    await t.pump();
    expect(picked.last, 'v1');
  });
}
