/// Streams and derived views for the Booking CRM.
///
/// ── THE MONEY IS NOT HERE ──────────────────────────────────────────────
///
/// [bookingMoney] is a PROJECTION of the linked invoice and the ledger.
/// The Booking CRM posts nothing, stores no totals and owns no accounts.
/// The reason is specific: `autoPost` dedupes on `(refNo, voucher)`, so
/// two different references for the same sale do not collide — they
/// double the revenue. There is already a path that turns a website
/// booking into a sale voucher, and a second one would silently double
/// every figure the owner reads.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/dept_scope.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/permissions.dart';
import 'admin_providers.dart';

/// How many bookings the console holds at once.
///
/// Windowed for the same reason the leads and invoices screens are: an
/// unbounded stream on a collection that only grows is a read bill that
/// only grows, and this project has already taken the API down once by
/// exhausting the daily quota.
class BookingWindow extends Notifier<int> {
  @override
  int build() => 300;
  void widen() => state = state + 300;
}

final bookingWindowProvider =
    NotifierProvider<BookingWindow, int>(BookingWindow.new);

/// Every confirmed booking the operator may see, newest first.
///
/// Ordered by `updatedAt` rather than travel date: the window is about
/// keeping recent WORK in memory, and a booking edited this morning
/// matters more than one departing in eight months. The dashboard and
/// the calendar filter this list in Dart.
final confirmedBookingsProvider =
    StreamProvider<List<ConfirmedBooking>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  final scope = ref.watch(viewScopeProvider);
  if (scope == null) return const Stream.empty();
  final col = FirebaseFirestore.instance.collection('confirmedBookings');
  List<ConfirmedBooking> read(QuerySnapshot<Map<String, dynamic>> s) => [
        for (final d in s.docs) ConfirmedBooking.fromMap(d.id, d.data()),
      ];
  if (!readsEveryBooking(scope)) {
    // A department: its own bookings, the ones assigned to this login
    // and the ones it created. The server refuses anything wider.
    return joinLive<ConfirmedBooking>(
      [
        for (final field in [
          // A salesperson: their own only (the rules refuse the rest).
          if (scope.dept != 'sales') 'dept',
          'assignedTo',
          'createdBy',
        ])
          col
              .where(field,
                  isEqualTo: field == 'dept' ? scope.dept : scope.email)
              .snapshots()
              .map(read),
      ],
      id: (b) => b.number,
      sort: (a, b) => (b.updatedAt ?? DateTime(2000))
          .compareTo(a.updatedAt ?? DateTime(2000)),
    );
  }
  final limit = ref.watch(bookingWindowProvider);
  return col
      .orderBy('updatedAt', descending: true)
      .limit(limit)
      .snapshots()
      .map(read);
});

/// One booking, live. Used by the detail page so an edit made by
/// somebody else appears without a reload.
final bookingProvider =
    StreamProvider.family<ConfirmedBooking?, String>((ref, number) {
  if (!FirebaseBootstrap.initialized) return Stream.value(null);
  return FirebaseFirestore.instance
      .collection('confirmedBookings')
      .doc(number)
      .snapshots()
      .map((d) => d.exists
          ? ConfirmedBooking.fromMap(d.id, d.data() ?? const {})
          : null);
});

/// What a booking is worth, and what is still owed.
///
/// Every field is derived. `sell` and `cost` come from the booking's own
/// components because that is the operator's working estimate before an
/// invoice exists; the moment one does, [invoiced] and [received] are
/// the truth and the panel says so.
class BookingMoney {
  const BookingMoney({
    required this.sellPkr,
    required this.costPkr,
    required this.invoicedPkr,
    required this.receivedPkr,
    required this.hasInvoice,
    required this.invoiceStatus,
  });

  final num sellPkr;
  final num costPkr;

  /// The invoice total, or zero when there is no invoice yet.
  final num invoicedPkr;

  /// What the customer has actually paid, from the invoice.
  final num receivedPkr;

  final bool hasInvoice;
  final String invoiceStatus;

  /// Against the INVOICE when one exists — the same base the panel
  /// prints as "Selling". Measured against the components' estimate
  /// while the invoice total sat beside it, the margin disagreed
  /// with the costing panel and the margin report by exactly the
  /// difference between the estimate and the invoice.
  num get marginPkr => (hasInvoice ? invoicedPkr : sellPkr) - costPkr;

  /// What the customer still owes. Against the INVOICE when one exists,
  /// because that is the document they were sent and the number the
  /// ledger agrees with; against the component total otherwise, which
  /// is an estimate and is labelled as one in the UI.
  num get outstandingPkr =>
      (hasInvoice ? invoicedPkr : sellPkr) - receivedPkr;

  bool get isPaid => hasInvoice && outstandingPkr <= 0;

  double get marginPct {
    final base = hasInvoice ? invoicedPkr : sellPkr;
    return base == 0 ? 0 : marginPkr / base;
  }
}

/// Joins a booking to its invoice from the already-loaded invoice list.
///
/// A per-booking Firestore read here would be one read per row on every
/// list render. The invoices stream is already in memory for the
/// Accounts screens, so this is free.
BookingMoney bookingMoney(
    ConfirmedBooking b, List<InvoiceDoc> invoices) {
  InvoiceDoc? inv;
  if (b.invoiceNumber.isNotEmpty) {
    for (final i in invoices) {
      if (i.number == b.invoiceNumber) {
        inv = i;
        break;
      }
    }
  }
  // A CANCELLED invoice is not an invoice. It was stored, read by
  // nothing, and the comment that said so was the only enforcement —
  // so a booking whose invoice had been cancelled showed "outstanding
  // PKR 240,000" against a document that no longer stands, and the
  // margin report took its Selling figure from the same void total.
  //
  // Treated as no invoice for every FIGURE, while the status is still
  // reported so the panel can say WHY rather than pretending none was
  // ever raised. That is the same line the invoices screen draws for
  // its own totals.
  final live = inv != null && inv.status != 'cancelled';
  return BookingMoney(
    sellPkr: b.sellPkr,
    costPkr: b.costPkr,
    invoicedPkr: live ? inv.totalPkr : 0,
    receivedPkr: live ? inv.paidPkr : 0,
    hasInvoice: live,
    invoiceStatus: inv?.status ?? '',
  );
}

final bookingMoneyProvider =
    Provider.family<BookingMoney, ConfirmedBooking>((ref, b) {
  final invoices = ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[];
  return bookingMoney(b, invoices);
});

/// The bookings this operator may work with, department-scoped.
///
/// Scoped in Dart rather than by a `.where('dept', …)` query, exactly as
/// the leads screen is and for the same reason: composite indexes are
/// deployed by hand in this project, and a missing one throws
/// FAILED_PRECONDITION for every department user at once — turning a
/// permissions decision into an outage.
/// [salesOwnOnly]: a salesperson's own bookings only (the Booking CRM
/// and the dashboard). The operations boards pass false: they lay out
/// whatever the server let this login read.
List<ConfirmedBooking> visibleBookings(
    List<ConfirmedBooking> all, StaffMember? me,
    {bool salesOwnOnly = true}) {
  if (me == null) return const [];
  if (me.department == Department.superAdmin ||
      me.role == StaffRole.systemAdmin.id ||
      // Accounts work every department's money.
      me.worksAccounts) {
    return all;
  }
  final mine = me.department.id;
  return [
    for (final b in all)
      if ((b.dept == mine &&
              !(salesOwnOnly && me.department == Department.sales)) ||
          b.assignedTo == me.email ||
          b.createdBy == me.email)
        b,
  ];
}

/// Whether this operator may see what a booking COST us.
///
/// ── ACCOUNTS, OR THE OWNER. NOBODY ELSE. ───────────────────────────────
///
/// Owner directive: costing and accounting belong to the Accounts
/// department and to Admin. So the answer is yes for three people and no
/// for everyone else:
///
///   the Accounts department   by membership, not by a ticked box — the
///                             desk that owns the money should not be one
///                             un-ticked chip away from losing its own
///                             screens, and the four accounts that exist
///                             today already have saved permission maps
///                             that predate this panel.
///   Super Admin / sysadmin    through [staffCan]'s own bypass.
///   anybody explicitly given  `accounts.costing`, which has been in the
///                             catalogue all along. Reusing it beat
///                             minting `bookings.costs`: two gates on one
///                             secret is how one of them ends up open.
///
/// What it hides: the supplier cost, the margin, the margin %, the cost
/// input and the whole costing panel. What it never hides: the SELLING
/// price, what the customer has paid and what they still owe. A desk that
/// cannot see what it sold something for cannot do its job; a desk that
/// can see the margin is one screenshot away from the customer knowing
/// it.
///
/// Owner decision 2026-12-18: no role carries it. The CEO, Accounts,
/// and a login the CEO granted View Purchase / Vendor Cost.
bool canSeeBookingCosts(StaffMember? me) => canCost(me, 'view');

final bookingCostsVisibleProvider = Provider<bool>((ref) =>
    canSeeBookingCosts(ref.watch(staffSelfProvider).value));

final myBookingsProvider = Provider<List<ConfirmedBooking>>((ref) {
  final all = ref.watch(confirmedBookingsProvider).value ??
      const <ConfirmedBooking>[];
  return visibleBookings(all, ref.watch(staffSelfProvider).value);
});

/// Every booking this login may see, with NO window limit — for
/// export/print only (owner, 26 Dec: the file must carry the whole
/// filtered set, not the newest 300 the board holds, and not only
/// the page on screen). Same scope queries as the live stream, read
/// once; the board's window and read bill stay as they were.
Future<List<ConfirmedBooking>> fetchAllVisibleBookings(WidgetRef ref) async {
  if (!FirebaseBootstrap.initialized) return const [];
  final scope = ref.read(viewScopeProvider);
  if (scope == null) return const [];
  final col = FirebaseFirestore.instance.collection('confirmedBookings');
  List<ConfirmedBooking> read(QuerySnapshot<Map<String, dynamic>> s) => [
        for (final d in s.docs) ConfirmedBooking.fromMap(d.id, d.data()),
      ];
  final List<ConfirmedBooking> all;
  if (readsEveryBooking(scope)) {
    all = read(await col.orderBy('updatedAt', descending: true).get());
  } else {
    final byNumber = <String, ConfirmedBooking>{};
    for (final field in [
      if (scope.dept != 'sales') 'dept',
      'assignedTo',
      'createdBy',
    ]) {
      final snap = await col
          .where(field,
              isEqualTo: field == 'dept' ? scope.dept : scope.email)
          .get();
      for (final b in read(snap)) {
        byNumber[b.number] = b;
      }
    }
    all = byNumber.values.toList()
      ..sort((a, b) => (b.updatedAt ?? DateTime(2000))
          .compareTo(a.updatedAt ?? DateTime(2000)));
  }
  return visibleBookings(all, ref.read(staffSelfProvider).value);
}

/// Who may open "Quotations and vendor costs": Accounts, the owner, a
/// System Admin and the Operations desks that arrange the services.
/// A selling desk may not (the gateway refuses it too): what a sale
/// cost is not a salesperson's figure.
bool canOpenQuotationWork(StaffMember? me) =>
    me != null &&
    me.enabled &&
    (me.department == Department.superAdmin ||
        me.worksAccounts ||
        me.role == StaffRole.systemAdmin.id ||
        const {
          'operations', 'umrah', 'visas', 'hotels', 'ticketing',
          'groupTickets', 'transport', 'tours',
        }.contains(me.department.id));

/// Who enters and reads what a vendor charges on a quotation: Accounts,
/// the Operations manager, an Admin (Manager) and the CEO (owner
/// decisions 2026-12-12 and 2026-12-16; the gateway enforces it).
bool canEnterVendorCost(StaffMember? me) =>
    me != null &&
    me.enabled &&
    (me.department == Department.superAdmin ||
        me.role == StaffRole.systemAdmin.id ||
        me.worksAccounts ||
        (me.department.id == 'operations' &&
            me.role == StaffRole.deptAdmin.id));
