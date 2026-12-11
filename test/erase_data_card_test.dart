// Settings: the erase button is the CEO's alone and needs the word.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/erase_data_card.dart';

Future<void> _pump(WidgetTester t, StaffMember me, EraseTradingData erase) =>
    t.pumpWidget(ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(me)),
        eraseTradingDataProvider.overrideWithValue(erase),
      ],
      child: const MaterialApp(home: Scaffold(body: EraseDataCard())),
    ));

void main() {
  testWidgets('an accountant does not see it', (t) async {
    await _pump(
        t,
        const StaffMember(
            email: 'a@example.test',
            name: 'Amna',
            department: Department.accounts),
        ({bool restartNumbers = false}) async => 0);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('erase-data-open')), findsNothing);
  });

  testWidgets('the CEO must type ERASE; only then is it sent, once',
      (t) async {
    var sent = 0;
    bool? restart;
    await _pump(
        t,
        StaffMember(
            email: kSuperAdminEmails.first,
            name: 'Owner',
            department: Department.superAdmin),
        ({bool restartNumbers = false}) async {
      restart = restartNumbers;
      sent++;
      return 42;
    });
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('erase-data-open')));
    await t.pumpAndSettle();
    FilledButton button() =>
        t.widget(find.byKey(const ValueKey('erase-data-confirm')));
    expect(button().onPressed, isNull);
    await t.enterText(find.byKey(const ValueKey('erase-data-word')), 'erase');
    await t.pump();
    expect(button().onPressed, isNull);
    await t.enterText(find.byKey(const ValueKey('erase-data-word')), 'ERASE');
    await t.pump();
    await t.tap(find.byKey(const ValueKey('erase-data-confirm')));
    await t.pumpAndSettle();
    expect(sent, 1);
    // Ticked unless the CEO unticks it.
    expect(restart, isTrue);
    expect(find.byKey(const ValueKey('erase-data-word')), findsNothing);
    await t.pump(const Duration(seconds: 7));
  });
}
