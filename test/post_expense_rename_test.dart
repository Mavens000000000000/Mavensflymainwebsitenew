// Owner, 25 Dec 2026: the Posting Center card "Office expense"
// (Rent, salaries, utilities, marketing) is renamed "Post expense".
// Label only: it still opens the same expense voucher, so stored
// voucher types, accounts and reports are untouched.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/portal/department_portal.dart';

import 'support/console_as.dart';
import 'support/shots.dart';
import 'support/signed_in.dart';

void main() {
  setUpAll(() async {
    await installSignedIn();
    await loadConsoleFonts();
  });
  tearDownAll(deleteOwnShots);

  testShots('Posting Center card reads Post expense', (t) async {
    await FakeServer(const {}).run(() async {
      await pumpConsoleAs(t, ceoLogin, door: Workspace.finance);
      await openSection(t, 'Posting Center');
      expect(find.text('Post expense'), findsOneWidget);
      expect(find.text('Office expense'), findsNothing);
      expect(
        find.text('Rent, salaries, utilities, marketing.'),
        findsOneWidget,
      );
      await t.ensureVisible(find.text('Post expense'));
      await t.pumpAndSettle();
      final file = await shoot(t, '01-post-expense');
      expect(file.lengthSync(), greaterThan(20000));
      await leaveConsole(t);
    });
  });
}
