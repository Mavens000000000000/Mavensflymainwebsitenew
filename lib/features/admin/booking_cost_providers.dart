/// Booking costs in the console: loaded from the API for the logins
/// that may see them, and laid over the bookings in memory.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/booking_costs.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import '../../data/models/booking_crm.dart';
import 'booking_providers.dart';

/// Every booking's costs by booking number; empty for a login that may
/// not see costs, which is never asked of the server at all.
final bookingCostsProvider =
    FutureProvider<Map<String, BookingCosts>>((ref) async {
  if (!ref.watch(bookingCostsVisibleProvider)) return const {};
  if (!FirebaseBootstrap.initialized &&
      ref.read(bookingCostsApiProvider) is HttpBookingCostsApi) {
    return const {};
  }
  return ref.watch(bookingCostsApiProvider).all();
});

/// [b] with its costs, for a login that may see them; [b] otherwise.
ConfirmedBooking costedBooking(Ref ref, ConfirmedBooking b) =>
    withBookingCosts(b, ref.watch(bookingCostsProvider).value?[b.number]);

/// The same from a widget.
ConfirmedBooking watchCostedBooking(WidgetRef ref, ConfirmedBooking b) =>
    withBookingCosts(b, ref.watch(bookingCostsProvider).value?[b.number]);

List<ConfirmedBooking> watchCostedBookings(
    WidgetRef ref, List<ConfirmedBooking> bookings) {
  final costs = ref.watch(bookingCostsProvider).value;
  if (costs == null || costs.isEmpty) return bookings;
  return [for (final b in bookings) withBookingCosts(b, costs[b.number])];
}
