/// Who may do what with a lead, asked by name in one place. The database and
/// the server ask the same again.
library;

import '../../../data/lead_ownership.dart';
import '../../../data/models/cms_models.dart';
import '../lead_ownership_widgets.dart' show cannotHandle;

/// Every button in the lead's window, and every field.
bool mayWork(StaffMember? me, Lead lead) =>
    me != null &&
    me.enabled &&
    cannotHandle(me, [lead]) == null &&
    (isLeadManager(me) || lead.heldBy(me.email));

/// The number, the message and the timeline of a lead: its holder and the
/// managers. A free lead shows them to managers only (audit A1, A5).
bool mayRead(StaffMember? me, Lead lead) =>
    me != null && me.enabled && (isLeadManager(me) || lead.heldBy(me.email));

/// Delete works only for the owner's login (audit R2).
bool mayDelete(StaffMember? me) =>
    me != null && me.enabled && me.department == Department.superAdmin;
