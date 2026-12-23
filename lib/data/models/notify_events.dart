/// The notification event catalogue, console side.
///
/// ── WHY THIS LIST EXISTS TWICE ─────────────────────────────────────────
///
/// The authority is `functions/notify-events.js`: the server decides who
/// is told and on which channel, and it does so at delivery time. This
/// copy exists so the ADMIN SCREEN can draw the matrix and a member of
/// staff can see their own preferences without a round trip — the same
/// reason `CENTRAL_COLUMNS` exists on both sides of the sheet gateway.
///
/// The two are pinned against each other, id by id, by
/// tool/rules/notifyevents.test.mjs. A copy nobody checks is a copy that
/// drifts, and a drifted catalogue means the owner switches off an event
/// that no longer has that name.
library;

/// One event the business can notify about.
class NotifyEvent {
  const NotifyEvent(
    this.id,
    this.label, {
    required this.group,
    required this.priority,
    required this.channels,
    required this.audience,
    this.about = '',
  });

  final String id;
  final String label;
  final String group;

  /// urgent | high | normal | low
  final String priority;

  /// The channels this event uses BEFORE the admin narrows it.
  final List<String> channels;

  /// assignee | department | accounts | owner
  final String audience;

  /// One sentence for the operator, where the reason is not obvious.
  final String about;

  bool usesByDefault(String channel) => channels.contains(channel);
}

/// Every channel, in the order a person would list them.
///
/// `email` is last and default-off on every event: it is the slowest of
/// the four to be read, and the right channel to switch on per event
/// when somebody wants a paper trail without another phone buzzing.
const kNotifyChannels = ['inApp', 'whatsapp', 'push', 'email'];

const kNotifyChannelLabels = {
  'inApp': 'In-app',
  'whatsapp': 'WhatsApp',
  'push': 'Push',
  'email': 'Email',
};

/// Loudest first.
const kNotifyPriorities = ['urgent', 'high', 'normal', 'low'];

const kNotifyAudienceLabels = {
  'assignee': 'The person it is assigned to',
  'department': 'The owning department',
  'accounts': 'Accounts & Finance',
  'owner': 'The owner only',
};

const kNotifyEvents = <NotifyEvent>[
  NotifyEvent('lead.new', 'New lead received',
      group: 'Leads', priority: 'high',
      channels: ['inApp', 'whatsapp', 'push'],
      audience: 'department',
      about: 'A lead nobody answers is the most expensive thing this business produces, so this one is loud by default.'),
  NotifyEvent('lead.assigned', 'Lead assigned to you',
      group: 'Leads', priority: 'high',
      channels: ['inApp', 'push'],
      audience: 'assignee'),
  NotifyEvent('lead.status', 'Lead status changed',
      group: 'Leads', priority: 'low',
      channels: ['inApp'],
      audience: 'department'),
  NotifyEvent('lead.followup', 'Follow-up due',
      group: 'Leads', priority: 'high',
      channels: ['inApp', 'push'],
      audience: 'assignee'),
  NotifyEvent('lead.imported', 'Leads imported from a sheet',
      group: 'Leads', priority: 'normal',
      channels: ['inApp'],
      audience: 'department'),
  // v1.3.0 Wave G (P2) — handling / lock / sheet events. The client
  // catalogue only: the SERVER is the emitter and the authority
  // (functions/lead-handling-alerts.js; spec in staff-app-rebuild
  // upgrade-1.3.0/server-changes.md). Shapes mirror the existing
  // `lead.*` events: `handled`/`released` are the department's in-app
  // record; `reassigned` is loud, to the new holder; `sentToSheet` is
  // quiet, to the sheet owner.
  NotifyEvent('lead.handled', 'Lead handling started',
      group: 'Leads',
      priority: 'normal',
      channels: ['inApp'],
      audience: 'department',
      about:
          'A staff member started handling a lead — the department can see who holds it.'),
  NotifyEvent('lead.released', 'Lead handling released',
      group: 'Leads',
      priority: 'normal',
      channels: ['inApp'],
      audience: 'department',
      about:
          'A handling lock was released — the lead is available again.'),
  NotifyEvent('lead.reassigned', 'Lead reassigned to you',
      group: 'Leads',
      priority: 'high',
      channels: ['inApp', 'push'],
      audience: 'assignee'),
  NotifyEvent('lead.sentToSheet', 'Lead sent to My Sheet',
      group: 'Leads',
      priority: 'low',
      channels: ['inApp'],
      audience: 'assignee',
      about:
          'A handled lead was added to a staff member\'s My Sheet.'),
  NotifyEvent('request.new', 'New customer request',
      group: 'Procurement', priority: 'high',
      channels: ['inApp', 'whatsapp', 'push'],
      audience: 'department'),
  NotifyEvent('request.assigned', 'Request assigned to you',
      group: 'Procurement', priority: 'high',
      channels: ['inApp', 'push'],
      audience: 'assignee'),
  NotifyEvent('vendor.quote', 'Supplier sent a quotation',
      group: 'Procurement', priority: 'high',
      channels: ['inApp', 'whatsapp', 'push'],
      audience: 'department'),
  NotifyEvent('vendor.booking', 'Supplier confirmed a booking',
      group: 'Procurement', priority: 'high',
      channels: ['inApp', 'whatsapp', 'push'],
      audience: 'department'),
  NotifyEvent('quotation.created', 'Quotation created',
      group: 'Procurement', priority: 'normal',
      channels: ['inApp'],
      audience: 'department'),
  NotifyEvent('quotation.sent', 'Quotation sent to the customer',
      group: 'Procurement', priority: 'normal',
      channels: ['inApp'],
      audience: 'department'),
  NotifyEvent('client.response', 'Customer replied',
      group: 'Procurement', priority: 'high',
      channels: ['inApp', 'push'],
      audience: 'assignee'),
  NotifyEvent('booking.confirmed', 'Booking confirmed',
      group: 'Bookings', priority: 'high',
      channels: ['inApp', 'whatsapp', 'push'],
      audience: 'department',
      about: 'The moment a lead becomes an obligation.'),
  NotifyEvent('booking.assigned', 'Booking assigned to you',
      group: 'Bookings', priority: 'high',
      channels: ['inApp', 'push'],
      audience: 'assignee'),
  NotifyEvent('booking.status', 'Booking status changed',
      group: 'Bookings', priority: 'low',
      channels: ['inApp'],
      audience: 'assignee'),
  NotifyEvent('booking.cancelled', 'Booking cancelled',
      group: 'Bookings', priority: 'high',
      channels: ['inApp', 'whatsapp', 'push'],
      audience: 'department'),
  NotifyEvent('booking.approaching', 'Travel date approaching',
      group: 'Bookings', priority: 'high',
      channels: ['inApp', 'push'],
      audience: 'assignee'),
  NotifyEvent('booking.deadline', 'Deadline about to pass',
      group: 'Bookings', priority: 'urgent',
      channels: ['inApp', 'whatsapp', 'push'],
      audience: 'assignee',
      about: 'A ticketing time limit cancels a confirmed sale in silence. This is the one event that exists to be interrupted by.'),
  NotifyEvent('booking.docs', 'Document uploaded',
      group: 'Bookings', priority: 'low',
      channels: ['inApp'],
      audience: 'assignee'),
  NotifyEvent('booking.docsMissing', 'Documents still missing',
      group: 'Bookings', priority: 'high',
      channels: ['inApp', 'push'],
      audience: 'assignee'),
  NotifyEvent('booking.voucher', 'Voucher issued',
      group: 'Bookings', priority: 'normal',
      channels: ['inApp'],
      audience: 'assignee'),
  NotifyEvent('transfer.noDriver', 'Trip starting soon with no driver',
      group: 'Bookings', priority: 'high',
      channels: ['inApp'],
      audience: 'department',
      about: 'Raised by the server when a pick-up is two hours away or less and the trip still has no driver. In-app only.'),
  NotifyEvent('stay.unmarked', 'Stay not marked on its day',
      group: 'Bookings', priority: 'normal',
      channels: ['inApp'],
      audience: 'department',
      about: 'Raised each morning for a hotel stay whose check-in day was yesterday and that nobody marked. In-app only.'),
  NotifyEvent('task.assigned', 'Task assigned to you',
      group: 'Work', priority: 'normal',
      channels: ['inApp', 'push'],
      audience: 'assignee'),
  NotifyEvent('task.overdue', 'Task overdue',
      group: 'Work', priority: 'urgent',
      channels: ['inApp', 'whatsapp', 'push'],
      audience: 'assignee'),
  NotifyEvent('task.done', 'Task completed',
      group: 'Work', priority: 'low',
      channels: ['inApp'],
      audience: 'department'),
  NotifyEvent('invoice.created', 'Invoice created',
      group: 'Money', priority: 'normal',
      channels: ['inApp'],
      audience: 'accounts'),
  NotifyEvent('payment.received', 'Payment received',
      group: 'Money', priority: 'high',
      channels: ['inApp', 'whatsapp', 'push'],
      audience: 'accounts'),
  NotifyEvent('payment.pending', 'Payment outstanding',
      group: 'Money', priority: 'high',
      channels: ['inApp', 'push'],
      audience: 'accounts'),
  NotifyEvent('payment.submitted', 'Payment waiting to be verified',
      group: 'Money', priority: 'high',
      channels: ['inApp', 'push'],
      audience: 'accounts'),
  NotifyEvent('payment.verified', 'Payment verified',
      group: 'Money', priority: 'normal',
      channels: ['inApp'],
      audience: 'accounts'),
  NotifyEvent('refund.due', 'Refund owed to a customer',
      group: 'Money', priority: 'high',
      channels: ['inApp', 'push'],
      audience: 'accounts'),
  NotifyEvent('approval.requested', 'Approval wanted',
      group: 'Money', priority: 'high',
      channels: ['inApp', 'push'],
      audience: 'owner',
      about: 'A discount, refund or receipt change above the limit waits '
          'until the CEO or the company manager has answered.'),
  NotifyEvent('approval.decided', 'Your request was answered',
      group: 'Money', priority: 'high',
      channels: ['inApp', 'push'],
      audience: 'assignee'),
  NotifyEvent('admin.action', 'Administrative change',
      group: 'System', priority: 'low',
      channels: ['inApp'],
      audience: 'owner'),
  NotifyEvent('system.sync', 'A sync or integration failed',
      group: 'System', priority: 'high',
      channels: ['inApp', 'push'],
      audience: 'owner'),
  NotifyEvent('general', 'Anything else',
      group: 'System', priority: 'normal',
      channels: ['inApp'],
      audience: 'department'),
];

NotifyEvent? notifyEventById(String id) {
  for (final e in kNotifyEvents) {
    if (e.id == id) return e;
  }
  return null;
}

/// Grouped for the admin screen, in catalogue order.
List<({String group, List<NotifyEvent> events})> notifyEventGroups() {
  final out = <String, List<NotifyEvent>>{};
  for (final e in kNotifyEvents) {
    (out[e.group] ??= <NotifyEvent>[]).add(e);
  }
  return [
    for (final entry in out.entries)
      (group: entry.key, events: entry.value),
  ];
}

/// Whether [channel] is live for [eventId], given the admin's matrix and
/// one user's own preferences.
///
/// THE RULE, and it must match resolveChannels() in notify-events.js:
/// the admin is an UPPER BOUND and the user is a filter inside it. A
/// user may switch a channel off for themselves; a user may never switch
/// on one the admin disabled. In-app can never be removed — the
/// notification centre is the record.
bool notifyChannelLive(
  String eventId,
  String channel, {
  Map<String, dynamic> matrix = const {},
  Map<String, dynamic> user = const {},
}) {
  final def = notifyEventById(eventId);
  if (def == null) return channel == 'inApp';
  if (channel == 'inApp') return true;
  final events = (matrix['events'] as Map?) ?? const {};
  final admin = (events[eventId] as Map?) ?? const {};
  if (admin['enabled'] == false) return false;
  if (channel == 'whatsapp' && matrix['whatsappEnabled'] == false) {
    return false;
  }
  if (channel == 'push' && matrix['pushEnabled'] == false) return false;
  if (channel == 'email' && matrix['emailEnabled'] == false) return false;
  final adminSays = admin[channel];
  final allowed =
      adminSays == null ? def.usesByDefault(channel) : adminSays == true;
  if (!allowed) return false;
  final mine = ((user['events'] as Map?) ?? const {})[eventId] as Map?;
  if (mine != null && mine[channel] == false) return false;
  return true;
}

/// The priority in force for an event.
String notifyPriority(String eventId,
    {Map<String, dynamic> matrix = const {}}) {
  final def = notifyEventById(eventId);
  final events = (matrix['events'] as Map?) ?? const {};
  final admin = (events[eventId] as Map?) ?? const {};
  final chosen = '${admin['priority'] ?? ''}'.trim();
  if (kNotifyPriorities.contains(chosen)) return chosen;
  return def?.priority ?? 'normal';
}
