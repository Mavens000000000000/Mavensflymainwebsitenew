// The one identity the offline camera signs in as.
//
// A super admin passes every gate in admin_dashboard.dart (`_perm` goes
// through `staffCan`, which is true for the superAdmin department;
// `_superOnly`, `_serviceDepts`, `_visaDept`, `_userAdmins`,
// `_accountsDept` and `_any` all pass), so the rail shows all 37
// sections. Tax & Charges and Document Branding check the DEPARTMENT,
// not the role, which is why this is `Department.superAdmin` and not a
// `systemAdmin` role in another department.
//
// The address is in the reserved `.invalid` domain: it can never be a
// real mailbox, and it is what the rail's identity card and the top
// bar's account chip show in every picture. Never copy the drawer
// test's identity (test/admin_menu_drawer_test.dart), which looks like
// a real company address.
//
// Batch 0.1, plan section 2.5. Lives in tool/shots only; nothing in
// lib/ imports it.
import 'package:mavensfly/data/models/cms_models.dart';

/// The demo super admin every Route A picture is taken as.
const kDemoStaff = StaffMember(
  email: 'demo@example.invalid',
  name: 'Demo User',
  department: Department.superAdmin,
);
