import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/admin_dashboard.dart';
import 'package:mavensfly/features/admin/widgets/admin_nav_config.dart';

void main() {
  test('every heading a department rail uses is one the menu draws', () {
    for (final rail in [kSalesRail, kOperationsRail, kWebsiteRail]) {
      for (final (group, _) in rail) {
        expect(kAdminNavGroups, contains(group), reason: group);
      }
    }
  });

  test('the Website rail carries no enquiries and Operations no website tools',
      () {
    final web = [for (final (_, l) in kWebsiteRail) ...l];
    final ops = [for (final (_, l) in kOperationsRail) ...l];
    expect(web, isNot(contains('Website Leads')));
    expect(web, contains('Google Sheets'));
    // Internal ERP pricing is not the website desk's (owner, 2026-12-17).
    expect(web, isNot(contains('Service Rate Management')));
    for (final l in ['Website Content', 'Website Tools', 'Marketing Pages',
      'Packages & Services', 'Services & Rates', 'Visas']) {
      expect(web, isNot(contains(l)), reason: l);
    }
    for (final l in ['Website Content', 'Website Tools', 'Marketing Pages',
      'Service Rate Management', 'Packages & Services', 'Website Leads']) {
      expect(ops, isNot(contains(l)), reason: l);
    }
  });
}
