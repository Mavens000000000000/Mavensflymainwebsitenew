// The old "Select imported travellers" picker, kept for older screens
// until it is retired (plan P2.4). The register reader's tests 1 and 2
// inverted: an invoice with no sheet service lists every service, as its
// filter says, and a saved-list traveller (who serves any service) is
// listed on a visa invoice too.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/imported_traveller_picker.dart';

ImportedTraveller _t(String id, String source, String service, String name) =>
    ImportedTraveller(
        id: id,
        source: source,
        service: service,
        serviceLabel: service.isEmpty ? 'Saved list' : service,
        name: name,
        passport: 'PP${name.length}',
        nationality: '',
        type: '',
        batch: 'file.xlsx',
        importedAt: '2026-12-18T00:00:00Z',
        account: '',
        status: source == 'list' ? 'Saved' : 'Unallocated',
        salePkr: 0,
        title: '',
        details: const []);

void main() {
  final pool = [
    _t('row:r1', 'sheet', 'visa', 'Sheet Visa Person'),
    _t('row:r2', 'sheet', 'hotel', 'Sheet Hotel Person'),
    _t('list:l1', 'list', '', 'Saved List Person'),
  ];

  Future<void> open(WidgetTester tester, String service) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: Scaffold(
                body: ImportedTravellerPicker(
                    service: service,
                    alreadyOn: const {},
                    load: () async => pool)))));
    await tester.pumpAndSettle();
  }

  testWidgets('an invoice with no sheet service lists every service, as the '
      'filter says', (tester) async {
    await open(tester, '');
    expect(find.text('Service: All services'), findsWidgets);
    expect(find.text('Saved List Person'), findsOneWidget);
    expect(find.text('Sheet Visa Person'), findsOneWidget);
    expect(find.text('Sheet Hotel Person'), findsOneWidget);
  });

  testWidgets('a visa invoice lists its sheet rows and the saved lists; '
      'another service\'s rows wait for the filter', (tester) async {
    await open(tester, 'visa');
    expect(find.text('Sheet Visa Person'), findsOneWidget);
    expect(find.text('Saved List Person'), findsOneWidget);
    expect(find.text('Sheet Hotel Person'), findsNothing);
  });
}
