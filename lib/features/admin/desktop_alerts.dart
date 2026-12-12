/// Desktop alerts for the notifications that need someone to act: a
/// payment waiting to verify, and bookings, trips, stays, tasks and
/// refunds that need attention. Shown by the browser, so they appear
/// over other windows while the console (or its installed app) is open.
library;

import '../../core/pwa/desktop_alert.dart';
import '../../core/storage/local_store_stub.dart'
    if (dart.library.js_interop) '../../core/storage/local_store_web.dart';
import '../../data/notifications.dart';

const _muteKey = 'mf.console.alerts.off';

bool desktopAlertsMuted() {
  try {
    return readLocal(_muteKey) == '1';
  } catch (_) {
    return false;
  }
}

void setDesktopAlertsMuted(bool muted) {
  try {
    writeLocal(_muteKey, muted ? '1' : '');
  } catch (_) {}
}

/// Whether [n] is one that needs action.
bool needsAction(AppNotification n) {
  final e = n.event;
  if (e.isEmpty) return n.type == 'payment' || n.type == 'booking';
  return e == 'payment.submitted' ||
      e == 'payment.pending' ||
      e == 'refund.due' ||
      e == 'task.assigned' ||
      e == 'task.overdue' ||
      e.startsWith('transfer.') ||
      e.startsWith('stay.') ||
      const {
        'booking.assigned',
        'booking.approaching',
        'booking.deadline',
        'booking.docsMissing',
        'booking.confirmed',
      }.contains(e);
}

/// Remembers what this session has already seen and alerts once for
/// each new unread notification that needs action. What was already
/// there when the console opened is never alerted.
class DesktopAlerts {
  DesktopAlerts({this.show = showDesktopAlert, this.muted = desktopAlertsMuted});

  final void Function(String title, String body, {String tag}) show;
  final bool Function() muted;
  Set<String>? _seen;

  void offer(List<AppNotification> items, String myEmail) {
    final seen = _seen;
    if (seen == null) {
      _seen = {for (final n in items) n.id};
      return;
    }
    for (final n in items) {
      if (!seen.add(n.id)) continue;
      if (n.readFor(myEmail) || n.byEmail == myEmail) continue;
      if (!needsAction(n) || muted()) continue;
      show(n.title, n.body, tag: n.id);
    }
  }
}
