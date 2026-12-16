/// What the Hotel check-ins or Transport desk last marked on one
/// service of a booking, for the booking's own screens. Both desks
/// write to the same booking, so this is read, never copied.
library;

import '../../../data/models/booking_crm.dart';
import 'ops_model.dart';
import 'stay_logic.dart';
import 'trip_logic.dart';

/// 'Checked in', 'Picked up'… or '' when the desk has marked nothing.
String opsDeskStatus(ConfirmedBooking b, BookingComponent c) {
  final ops = LineOps.of(b, c.id);
  if (c.kind == 'hotel') {
    final s = deriveStayStep(b, c, ops);
    return s.notMarked || s == StayStep.cancelled || s == StayStep.declined
        ? ''
        : s.label;
  }
  if (c.kind == 'transport') {
    final s = deriveTripStep(b, c, ops);
    return const {TripStep.requested, TripStep.cancelled, TripStep.declined}
            .contains(s)
        ? ''
        : s.label;
  }
  return '';
}
