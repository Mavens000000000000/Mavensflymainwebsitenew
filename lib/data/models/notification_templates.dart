/// WhatsApp (Twilio) message templates — one per event type, fully
/// editable in the admin portal (settings/waTemplates). The Cloud
/// Function substitutes the placeholders when it sends:
///
///   {title}      — the notification headline
///   {body}       — the detail line
///   {department} — target department name
///   {by}         — staff member who triggered the event
///   {date}       — date/time of the event
library;

class NotificationEvent {
  const NotificationEvent(this.id, this.label, this.defaultTemplate);

  final String id;
  final String label;
  final String defaultTemplate;
}

/// Every event the platform can notify about. IDs match the `type`
/// stamped on notifications by the app (see notifications.dart) — the
/// extra ones are ready for future emitters, so templates never need a
/// code change.
const kNotificationEvents = <NotificationEvent>[
  NotificationEvent('lead', 'New lead received',
      '🟢 *New Lead — MavensFly*\n{title}\n{body}\n📍 {department} · {date}'),
  NotificationEvent('sheet', 'Google Sheet leads imported',
      '📥 *Campaign Leads Imported*\n{title}\n{body}\n📍 {department} · {date}'),
  NotificationEvent('assignment', 'Lead / customer assigned',
      '👤 *Assignment*\n{title}\n{body}\nAssigned by {by} · {date}'),
  NotificationEvent('status', 'Lead status updated',
      '🚩 *Status Update*\n{title}\n{body}\nBy {by} · {date}'),
  NotificationEvent('booking', 'New booking submitted',
      '🧳 *New Booking*\n{title}\n{body}\n📍 {department} · {date}'),
  NotificationEvent('invoice', 'Invoice created',
      '🧾 *Invoice*\n{title}\n{body}\nBy {by} · {date}'),
  NotificationEvent('receipt', 'Receipt generated',
      '🧾 *Official Receipt*\n{title}\n{body}\n{date}'),
  NotificationEvent('payment', 'Payment received / verified',
      '💰 *Payment Received*\n{title}\n{body}\nRecorded by {by} · {date}'),
  NotificationEvent('document', 'Document uploaded',
      '📄 *Document Uploaded*\n{title}\n{body}\n📍 {department} · {date}'),
  NotificationEvent('followup', 'Follow-up reminder',
      '⏰ *Follow-up Due*\n{title}\n{body}\n📍 {department} · {date}'),
  NotificationEvent('groupTicket', 'Group ticket updated',
      '✈️ *Group Tickets*\n{title}\n{body}\n{date}'),
  NotificationEvent('package', 'Package / service updated',
      '🗂 *Catalogue Update*\n{title}\n{body}\nBy {by} · {date}'),
  NotificationEvent('user', 'User account event',
      '🔐 *User Management*\n{title}\n{body}\nBy {by} · {date}'),
  NotificationEvent('task', 'Task assigned',
      '📌 *New Task*\n{title}\n{body}\nFrom {by} · {date}'),
  NotificationEvent('quote', 'Vendor quote received',
      '📥 *Quote In — MavensFly*\n{title}\n{body}\n📍 {department} · {date}'),
  NotificationEvent('rate', 'Rate approved / updated',
      '🏷 *Rate Update*\n{title}\n{body}\nBy {by} · {date}'),
  NotificationEvent('vendor', 'Supplier event',
      '🤝 *Supplier*\n{title}\n{body}\n{date}'),
  NotificationEvent('agent', 'Agent event',
      '🧑‍💼 *Agent*\n{title}\n{body}\n{date}'),
  NotificationEvent('customer', 'Customer event',
      '🧍 *Customer*\n{title}\n{body}\n📍 {department} · {date}'),
  NotificationEvent('general', 'Everything else',
      '🔔 *MavensFly Portal*\n{title}\n{body}\n{date}'),
];

NotificationEvent notificationEventById(String id) =>
    kNotificationEvents.firstWhere((e) => e.id == id,
        orElse: () => kNotificationEvents.last);
