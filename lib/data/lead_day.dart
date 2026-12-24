/// The one rule book of the leads list: what a lead wants next, where it
/// stands, how the numbers are counted. Pure; the list, the badge, the
/// dashboard and the Team page ask here and nowhere else.
/// The groups, their order, the words of time and the eleven numbers follow.
library;

import 'lead_fields.dart';
import 'lead_ownership.dart';
import 'models/cms_models.dart';

/// The groups of "Next step". Their order depends on who looks (DESIGN-DAY 2).
enum LeadGroup { callNow, available, today, noStep, later, finished }

/// Held, open, and nobody has spoken to the customer since its holder got it,
/// or the customer wrote again after the last contact.
bool needsCall(Lead l) {
  if (l.owner.isEmpty || !l.isOpen) return false;
  // Absent on a lead from before the lead desk: then its first contact, or a
  // status past New, tells. Present and empty: not yet.
  final contacted = l.raw['heldContactAt'] is String
      ? l.heldContactAt != null
      : l.contacted;
  if (!contacted) return true;
  final again = l.wroteAgainAt;
  if (again == null) return false;
  final last =
      l.lastContact?.at ??
      l.heldContactAt ??
      (l.raw['lastActivityAt'] == null ? null : l.lastActivityAt);
  return last == null || again.isAfter(last);
}

/// Somebody can be reached: a phone number or an e-mail address. The server
/// asks the same before it gives a lead to anybody.
bool canBeReached(Lead l) =>
    [
      l.phone,
      l.whatsapp,
    ].any((v) => v.replaceAll(RegExp(r'\D'), '').length >= 7) ||
    RegExp(r'\S+@\S+').hasMatch(l.email);

/// An old list, not news: shared out by hand, never red, never on the badge.
bool isImported(Lead l) =>
    l.waitWhy == 'imported' ||
    l.raw['bulk'] == true ||
    l.id.startsWith('excel_');

/// The badge: not called yet + free, without old lists and without leads
/// nobody can be called for. The same number everywhere.
int leadsWaiting(Iterable<Lead> leads) => leads
    .where((l) => !l.isDuplicate && !isImported(l) && canBeReached(l))
    .where((l) => l.isAvailable || needsCall(l))
    .length;
