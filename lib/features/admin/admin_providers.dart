import '../../core/utils/format.dart';
import 'dart:async';

import '../../core/utils/speed_log.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../data/booking_costs.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../data/admin_api.dart'
    show postInvoiceSaleOnServer, syncPartyAccounts, syncPostingInvoice;
import '../../data/safeguards_api.dart';
import '../../data/finance_providers.dart';
import '../../data/import_dedupe.dart';
import '../../data/invoice_cancel.dart';
import '../../data/invoice_money_move.dart';
import '../../data/invoice_payment.dart';
import '../../data/invoice_allocation.dart';
import '../../data/dept_scope.dart';
import '../../data/lead_ownership.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import '../../data/notifications.dart';
import '../../data/models/booking.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import '../../data/models/inquiry.dart';
import '../../data/models/marketing_page.dart';
import '../../data/models/travel_package.dart';
import '../../data/tax_split.dart';

const kSuperAdminEmails = [
  'm.mukhtar.ali445@gmail.com',
  'mavensflytravelandtours@gmail.com', // CEO account
];

/// Signed-in Firebase user (null when logged out or backend offline).
final authStateProvider = StreamProvider<User?>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(null);
  return FirebaseAuth.instance.authStateChanges();
});

/// The signed-in user's staff record. Super admins get a synthetic record.
///
/// ── NULL MEANS "NO ACCESS", NOT "NOT YET" ──────────────────────────────
///
/// This resolving to `null` puts the console into its lockout screen, so
/// the difference between "we have not looked yet" and "we looked and
/// there is nothing" is the difference between a spinner and telling the
/// owner of the company that they have no access.
///
/// It used to emit `null` the instant `authStateProvider` had no value —
/// which on a cold load is simply Firebase Auth still restoring the
/// session from storage, a moment that exists on every single page load.
/// The Super Admin saw "Awaiting access" and had to refresh. While auth
/// is unresolved this now emits NOTHING and stays in the loading state,
/// and re-runs when auth answers.
final staffSelfProvider = StreamProvider<StaffMember?>((ref) {
  // Watch the signed-in ADDRESS, not the user object: the sign-in
  // service re-announces the same user whenever its token or profile
  // is renewed, and restarting on each of those kept the waiting
  // screen up while the record was asked for again and again.
  final waiting = ref.watch(
      authStateProvider.select((a) => a.isLoading && !a.hasValue));
  final email = ref.watch(authStateProvider.select((a) => a.value?.email));
  if (!FirebaseBootstrap.initialized) return Stream.value(null);
  // Auth has not answered yet. An empty stream never emits, so the
  // provider stays AsyncLoading — the honest state — until the watch
  // above re-runs this with a real answer.
  if (waiting) return const Stream<StaffMember?>.empty();
  if (email == null) return Stream.value(null);
  if (kSuperAdminEmails.contains(email)) {
    return Stream.value(StaffMember(
        email: email,
        name: email == 'mavensflytravelandtours@gmail.com'
            ? 'CEO'
            : 'Super Admin',
        department: Department.superAdmin));
  }
  return _staffRecordStream(email);
},
    // No automatic retry by the framework: it re-ran a refused read ten
    // more times, with the waiting screen up throughout (about 40 s, and
    // minutes before 12 Dec 2026). The stream above already retries what
    // is worth retrying.
    retry: (_, _) => null);

/// Why the staff record could not be read, in words the screen can use.
class StaffAccessError implements Exception {
  const StaffAccessError(this.kind, [this.detail = '']);

  /// 'unverified': the login's email address is not verified, which the
  /// database requires of every staff login. 'timeout': no answer came.
  /// 'other': anything else; [detail] carries the code.
  final String kind;
  final String detail;

  @override
  String toString() => 'StaffAccessError($kind${detail.isEmpty ? '' : ', $detail'})';
}

bool _refused(Object e) =>
    e is FirebaseException && e.code == 'permission-denied';

/// Asks the sign-in service afresh whether this login's email is
/// verified, and renews the token so the database sees the same answer.
Future<bool> _verifiedNow() async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return false;
  await user.reload();
  final fresh = FirebaseAuth.instance.currentUser;
  await fresh?.getIdToken(true);
  return fresh?.emailVerified ?? false;
}

Stream<StaffMember?> _staffRecordStream(String email) => staffRecordStream(
      email,
      open: () => FirebaseFirestore.instance
          .doc('staff/$email')
          .snapshots()
          .map((d) => d.data()),
      verifiedNow: _verifiedNow,
    );

/// The staff document, resubscribing with backoff rather than failing.
///
/// A refusal is never retried blindly. The database refuses a staff
/// read for two reasons: the login's email is not verified, or the
/// login is not an enabled staff member. The first is reported as
/// [StaffAccessError] 'unverified'; the second is the confirmed "no"
/// (null). A token issued before the address was verified is renewed
/// once and the read repeated. Silence for [firstAnswer] is an error
/// too, so the waiting screen always ends.
@visibleForTesting
Stream<StaffMember?> staffRecordStream(
  String email, {
  required Stream<Map<String, dynamic>?> Function() open,
  required Future<bool> Function() verifiedNow,
  Duration firstAnswer = const Duration(seconds: 15),
  Duration backoff = const Duration(milliseconds: 400),
}) async* {
  var attempt = 0;
  var renewed = false;
  while (true) {
    try {
      await for (final data in _firstEventWithin(open(), firstAnswer)) {
        attempt = 0;
        // A document that is genuinely absent, or present and disabled,
        // IS a confirmed no. That null is load-bearing and correct.
        yield data == null || data['enabled'] != true
            ? null
            : StaffMember.fromMap(email, data);
      }
      return;
    } catch (e) {
      if (_refused(e)) {
        bool verified;
        try {
          verified = await verifiedNow();
        } catch (_) {
          throw const StaffAccessError('other', 'permission-denied');
        }
        if (!verified) throw const StaffAccessError('unverified');
        if (renewed) {
          yield null;
          return;
        }
        renewed = true;
        continue;
      }
      attempt++;
      if (attempt >= 5) {
        if (e is TimeoutException) throw const StaffAccessError('timeout');
        throw StaffAccessError(
            'other', e is FirebaseException ? e.code : e.runtimeType.toString());
      }
      await Future<void>.delayed(backoff * (1 << (attempt - 1)));
    }
  }
}

/// [source], failing with a [TimeoutException] when its first event
/// takes longer than [limit]. Later events may be any time apart.
Stream<T> _firstEventWithin<T>(Stream<T> source, Duration limit) {
  late StreamController<T> out;
  StreamSubscription<T>? sub;
  Timer? timer;
  out = StreamController<T>(
    onListen: () {
      timer = Timer(limit, () {
        sub?.cancel();
        out.addError(TimeoutException('No answer', limit));
        out.close();
      });
      sub = source.listen((v) {
        timer?.cancel();
        out.add(v);
      }, onError: (Object e, StackTrace s) {
        timer?.cancel();
        out.addError(e, s);
      }, onDone: () {
        timer?.cancel();
        out.close();
      });
    },
    onCancel: () {
      timer?.cancel();
      return sub?.cancel();
    },
  );
  return out.stream;
}

bool canAccessDept(StaffMember? me, String dept) =>
    me != null &&
    (me.department == Department.superAdmin ||
        me.worksAccounts ||
        me.department.id == dept);

/// Resolved finance permissions for the signed-in user.
/// Super admins are always full Accounts Admins. Accounts-department
/// staff get the granular permissions assigned in Finance Users; with
/// no record yet they default to full access (so the first accounts
/// hire isn't locked out before the admin configures permissions).
final finPermsProvider = Provider<FinanceUser>((ref) {
  final me = ref.watch(staffSelfProvider).value;
  if (me == null) return const FinanceUser(email: '', enabled: false);
  if (me.department == Department.superAdmin) {
    return FinanceUser(email: me.email, admin: true);
  }
  if (!me.worksAccounts) {
    return FinanceUser(email: me.email, enabled: false);
  }
  final users = ref.watch(financeUsersProvider).value;
  final mine = users?.where((u) => u.email == me.email).toList();
  if (users == null || mine == null || mine.isEmpty) {
    return FinanceUser(email: me.email, admin: true);
  }
  return mine.first;
});

/// Who granted or revoked which cost action, to whom and when; newest
/// first. The CEO only.
final costAccessAuditProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  if (!FirebaseBootstrap.initialized) return const [];
  final m = await costAccessCall(null);
  return [
    for (final e in (m['log'] as List? ?? const []))
      if (e is Map) Map<String, dynamic>.from(e),
  ];
});

/// All staff (super admin management screen).
final staffListProvider = StreamProvider<List<StaffMember>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  return FirebaseFirestore.instance.collection('staff').snapshots().map(
    (s) {
      // One malformed staff doc must not kill the whole list: parse
      // each doc on its own and skip the ones that still fail
      // (REG-015 class — a Timestamp `createdAt` used to do exactly
      // that). The skip is logged so a bad doc stays visible in
      // DevTools instead of silently vanishing from the list.
      final out = <StaffMember>[];
      for (final d in s.docs) {
        try {
          out.add(StaffMember.fromMap(d.id, d.data()));
        } catch (e) {
          debugPrint('staffListProvider: skipping ${d.id}: $e');
        }
      }
      return out;
    },
  );
});

/// Live packages straight from Firestore — NO sample fallback.
final adminPackagesProvider = StreamProvider<List<TravelPackage>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  return FirebaseFirestore.instance.collection('packages').snapshots().map(
      (s) => s.docs
          .map((d) => TravelPackage.fromMap(d.id, d.data()))
          .toList(growable: false));
});

/// A department's newest [limit] leads: booking documents carry receipt
/// images inline, so a department must not download its whole history.
Stream<QuerySnapshot<Map<String, dynamic>>> _newestLeads(
        Query<Map<String, dynamic>> own, int limit) =>
    orElseLive(
        own.orderBy('createdAt', descending: true).limit(limit).snapshots(),
        own.snapshots);

/// The lead documents this login may ask the database for.
///
/// A lead manager reads the newest [window] of all of them. Everybody
/// else asks two questions and nothing wider (the server refuses it):
/// the leads this login holds, and the ones still available to it —
/// every available lead for Sales, the department's own otherwise. A
/// lead a colleague holds is in neither answer.
Stream<List<(String, Map<String, dynamic>)>> _leadDocs(
    String collection, StaffMember me, int window) {
  final col = FirebaseFirestore.instance.collection(collection);
  List<(String, Map<String, dynamic>)> read(
          QuerySnapshot<Map<String, dynamic>> s) =>
      s.docs.map((d) => (d.id, d.data())).toList(growable: false);
  final everything = isLeadManager(me) ||
      // Accounts verifies the payment on a website booking.
      (collection == 'bookings' && me.worksAccounts);
  if (everything) {
    return col
        .orderBy('createdAt', descending: true)
        .limit(window)
        .snapshots()
        .map(read);
  }
  var pool = col.where('handledBy', isEqualTo: '').where(
      collection == 'bookings' ? 'crmStatus' : 'status',
      whereIn: kOpenLeadStatuses);
  if (me.department != Department.sales) {
    pool = pool.where('dept', isEqualTo: me.department.id);
  }
  return joinLive<(String, Map<String, dynamic>)>(
    [
      _newestLeads(
              col.where('handledBy',
                  isEqualTo: me.email.trim().toLowerCase()),
              window)
          .map(read),
      _newestLeads(pool, window).map(read),
    ],
    id: (l) => l.$1,
    sort: (a, b) => 0,
  );
}

final inquiriesProvider = StreamProvider<List<Inquiry>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  final me = ref.watch(staffSelfProvider).value;
  if (me == null) return const Stream.empty();
  return _leadDocs('inquiries', me, 250).map((docs) => [
        for (final (id, m) in docs) Inquiry.fromMap(id, m),
      ]..sort((a, b) => (b.createdAt ?? DateTime(2000))
          .compareTo(a.createdAt ?? DateTime(2000))));
});

final bookingsProvider = StreamProvider<List<Booking>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  final me = ref.watch(staffSelfProvider).value;
  if (me == null) return const Stream.empty();
  return _leadDocs('bookings', me, 250).map((docs) => [
        for (final (id, m) in docs) Booking.fromMap(id, m),
      ]..sort((a, b) => (b.createdAt ?? DateTime(2000))
          .compareTo(a.createdAt ?? DateTime(2000))));
});

/// Raw docs (with CRM fields) for the unified lead pipeline.
/// How many of the most recent documents each lead stream downloads.
///
/// ── WHY THERE IS A WINDOW AT ALL ──────────────────────────────────────
///
/// These two streams used to snapshot the ENTIRE inquiries and bookings
/// collections — no limit, no order, alive from the moment the admin
/// opened. With persistence off (the lock-wedge fix) every console load
/// re-downloaded every lead ever created, and booking documents carry
/// base64 receipt images INLINE, so "every lead" includes megabytes of
/// blobs that no list row ever renders. The screen's cost grew with the
/// lifetime of the business, and by August it read as "the backend is
/// very slow" — the backend was fine; the client was asking it for the
/// company's entire history on every open.
///
/// The window is the newest N per collection, user-widened by "Load
/// older". Ordering by createdAt matches what inquiriesProvider /
/// bookingsProvider have always done, so a document those screens could
/// see is a document this one can see too.
class LeadsWindow extends Notifier<int> {
  @override
  int build() => 250;

  /// "Load older" — each press reaches another page into the archive.
  void widen() => state += 250;
}

final leadsWindowProvider = NotifierProvider<LeadsWindow, int>(LeadsWindow.new);

final _rawInquiriesProvider =
    StreamProvider<List<(String, Map<String, dynamic>)>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  final me = ref.watch(staffSelfProvider).value;
  if (me == null) return const Stream.empty();
  return _leadDocs('inquiries', me, ref.watch(leadsWindowProvider));
});

final _rawBookingsProvider =
    StreamProvider<List<(String, Map<String, dynamic>)>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  final me = ref.watch(staffSelfProvider).value;
  if (me == null) return const Stream.empty();
  return _leadDocs('bookings', me, ref.watch(leadsWindowProvider));
});

/// Firestore dates arrive in three shapes (Timestamp, ISO string,
/// millis int): the web console and `FieldValue.serverTimestamp()`
/// both write real Timestamps, while `toMap()` writes ISO strings.
/// Never cast a date field to String first — a Timestamp cast throws
/// `type 'Timestamp' is not a subtype of type 'String?'` and kills
/// the whole leads pipeline (`leadsProvider` maps EVERY inquiry and
/// booking doc through `_leadFromInquiry` / `_leadFromBooking` with
/// no per-doc try/catch — same class as the staff-list crash, web
/// admin, 2026-11-16). Same shape as the `_dt` helper in the staff
/// app (`lib/models/staff_member.dart`, REG-015, 2026-11-11) and in
/// the model files. Uses dynamic dispatch on `millisecondsSinceEpoch`
/// so this file needs no `cloud_firestore` import. (`_dt` is
/// library-private, so each file carries its own copy.)
DateTime? _dt(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v.toLocal();
  // The String/int shapes are tried BEFORE the dynamic dispatch, so
  // the catch below only ever fires for a genuinely unknown shape —
  // not for every ordinary ISO-string date in the pipeline.
  if (v is String) return DateTime.tryParse(v)?.toLocal();
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v).toLocal();
  try {
    final ms = (v as dynamic).millisecondsSinceEpoch as int;
    return DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  } catch (_) {
    // Not Timestamp-like and not a shape handled above: the field
    // reads as missing (null), never as a crash — one mistyped
    // document must not take the whole pipeline down. Deliberately
    // not logged per document: this runs for every lead on every
    // snapshot, so a log line here would be noise, not signal.
    return null;
  }
}

/// Firestore text that arrived in another shape (a phone stored as a
/// number, a flag stored as the string "true") reads as missing, never
/// as a crash — one mistyped document must not take the whole pipeline
/// down. Mirrors the `_dt` rule already in this file. The nullable form
/// exists because `dept` / `status` fall back to a derived value when
/// the field is absent — an empty string is not absent, so those call
/// sites need null, not ''.
String _s(dynamic v) => v is String ? v : '';
String? _sn(dynamic v) => v is String ? v : null;
bool _b(dynamic v) => v is bool ? v : false;

Lead _leadFromInquiry(String id, Map<String, dynamic> m) => Lead(
      id: id,
      kind: LeadKind.inquiry,
      name: _s(m['name']),
      phone: _s(m['phone']),
      summary: _s(m['message']),
      // A lead with no `dept` used to be read as UMRAH — so every
      // unlabelled enquiry in the business joined one delivery team's
      // queue because that string happened to be the fallback somebody
      // typed. The service is tried first (it is on the document and it
      // is what actually decides), and anything still unrouted goes to
      // the triage desk rather than to a team it was never for.
      dept: _sn(m['dept']) ??
          (departmentForService(_sn(m['service'])) ??
                  kUnroutedDepartment)
              .id,
      status: LeadStatus.byId(
          _sn(m['status']) ?? (_b(m['handled']) ? 'won' : 'new')),
      followUpAt: _dt(m['followUpAt']),
      createdAt: _dt(m['createdAt']),
      raw: m,
    );

Lead _leadFromBooking(String id, Map<String, dynamic> m) => Lead(
      id: id,
      kind: LeadKind.booking,
      name: _s(m['customerName']),
      phone: _s(m['phone']),
      summary:
          '${m['packageTitle'] ?? 'Booking'} · ${m['travelers'] ?? 1} pax'
          '${m['notes'] == null ? '' : ' · ${m['notes']}'}',
      // Same rule as inquiries above. A package booking names its
      // package, which is the best routing signal it has.
      dept: _sn(m['dept']) ??
          (departmentForService(
                      '${m['packageTitle'] ?? ''} ${m['service'] ?? ''}') ??
                  kUnroutedDepartment)
              .id,
      status: LeadStatus.byId(_sn(m['crmStatus']) ?? 'new'),
      followUpAt: _dt(m['followUpAt']),
      createdAt: _dt(m['createdAt']),
      raw: m,
    );

/// True when an error is Firestore telling us the RULES said no — the
/// caller lacks a permission, which for a joined pipeline means "show
/// them the half they may read", never "show them an error page".
bool _isPermissionDenied(Object? e) =>
    e.toString().contains('permission-denied');

/// Unified, newest-first lead pipeline (inquiries + bookings).
///
/// The two halves are permission-gated SEPARATELY server-side
/// (inquiries on crm.view, bookings on bookings.view), and several
/// legitimate permission sets hold one without the other — accounts
/// reads leads but not bookings, for instance. A denied half therefore
/// degrades to an empty slice instead of erroring the whole pipeline;
/// any OTHER error (network, outage) still surfaces with the retry.
final leadsProvider = Provider<AsyncValue<List<Lead>>>((ref) {
  final inq = ref.watch(_rawInquiriesProvider);
  final book = ref.watch(_rawBookingsProvider);
  final inqDenied = inq.hasError && _isPermissionDenied(inq.error);
  final bookDenied = book.hasError && _isPermissionDenied(book.error);
  if ((inq.isLoading && !inqDenied) || (book.isLoading && !bookDenied)) {
    return const AsyncValue.loading();
  }
  final error = (inqDenied ? null : inq.error) ??
      (bookDenied ? null : book.error);
  if (error != null) {
    return AsyncValue.error(error, StackTrace.current);
  }
  if (inqDenied && bookDenied) {
    // Both halves refused: this user genuinely may not read leads.
    return AsyncValue.error(
        'permission-denied: your account has neither leads (crm.view) '
        'nor bookings (bookings.view) access.',
        StackTrace.current);
  }
  // One malformed document must not take the whole dashboard down: a
  // mapper throw here used to rethrow out of `ref.watch(leadsProvider)`
  // in AdminDashboardHome.build and grey-box the console (the load
  // guard in the router only catches loadLibrary() failures, and
  // AsyncSection can only render an error it actually receives). Parse
  // each doc on its own and skip the ones that still fail — same shape
  // as staffListProvider above (REG-015 class). The skip is logged so
  // a bad doc stays visible in DevTools instead of silently vanishing.
  // The whole pipeline is never errored for one bad row: that would
  // hide all leads behind it, which is the same outage with nicer text.
  final leads = <Lead>[];
  for (final (id, m)
      in inq.value ?? const <(String, Map<String, dynamic>)>[]) {
    try {
      leads.add(_leadFromInquiry(id, m));
    } catch (e) {
      debugPrint('leadsProvider: skipping malformed inquiry $id: $e');
    }
  }
  for (final (id, m)
      in book.value ?? const <(String, Map<String, dynamic>)>[]) {
    try {
      leads.add(_leadFromBooking(id, m));
    } catch (e) {
      debugPrint('leadsProvider: skipping malformed booking $id: $e');
    }
  }
  // The same enquiry sent again is a line on the first lead's timeline,
  // not a second row.
  leads.removeWhere((l) => l.isDuplicate);
  leads.sort((a, b) => (b.createdAt ?? DateTime(2000))
      .compareTo(a.createdAt ?? DateTime(2000)));
  return AsyncValue.data(leads);
});

/// Notes thread for one lead.
final leadNotesProvider =
    StreamProvider.family<List<LeadNote>, (String, String)>((ref, key) {
  final (collection, id) = key;
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection(collection)
      .doc(id)
      .collection('notes')
      .orderBy('at', descending: true)
      .snapshots()
      .map((s) => s.docs
          .map((d) => LeadNote.fromMap(d.id, d.data()))
          .toList(growable: false));
});

/// Invoices & receipts window — same design as [leadsWindowProvider]:
/// the stream downloads the newest N, "Load older" widens it. The
/// stream used to snapshot the ENTIRE collection and sort client-side;
/// invoices grow monotonically (every mark-paid adds a receipt too), so
/// the screen's cost grew with the lifetime of the business.
class InvoicesWindow extends Notifier<int> {
  @override
  int build() => 250;
  void widen() => state += 250;
}

final invoicesWindowProvider =
    NotifierProvider<InvoicesWindow, int>(InvoicesWindow.new);

/// Invoices & receipts (staff-only per rules), newest first.
/// Who the signed-in login may read; null until the staff record is in.
final viewScopeProvider = Provider<ViewScope?>(
    (ref) => viewScopeOf(ref.watch(staffSelfProvider).value));

/// A part of a joined list that may be refused: empty until it answers.
Stream<List<T>> _softLive<T>(Stream<List<T>> s) async* {
  yield <T>[];
  yield* s.handleError((_) {});
}

final invoicesProvider = StreamProvider<List<InvoiceDoc>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  final scope = ref.watch(viewScopeProvider);
  if (scope == null) return const Stream.empty();
  final col = FirebaseFirestore.instance.collection('invoices');
  List<InvoiceDoc> read(QuerySnapshot<Map<String, dynamic>> s) =>
      List<InvoiceDoc>.unmodifiable(
          s.docs.map((d) => InvoiceDoc.fromMap(d.id, d.data())));
  if (!scope.all) {
    // A department: its own invoices and the ones this login raised.
    return joinLive<InvoiceDoc>(
      [
        col.where('dept', isEqualTo: scope.dept).snapshots().map(read),
        col.where('createdBy', isEqualTo: scope.email).snapshots().map(read),
        // And the ones this login posted from the Posting Center or
        // raised by confirming a quotation: those carry the selling
        // desk's department and the sales agent's name, so without
        // these two the person who made the invoice could not see it.
        // Until the matching database rule is published these two are
        // refused; they then add nothing instead of breaking the list.
        _softLive(col
            .where('postedBy', isEqualTo: scope.email)
            .snapshots()
            .map(read)),
        _softLive(col
            .where('confirmedBy', isEqualTo: scope.email)
            .snapshots()
            .map(read)),
      ],
      id: (d) => d.id,
      sort: (a, b) => (b.createdAt ?? DateTime(2000))
          .compareTo(a.createdAt ?? DateTime(2000)),
    );
  }
  final window = ref.watch(invoicesWindowProvider);
  return col
      .orderBy('createdAt', descending: true)
      .limit(window)
      .snapshots()
      .map(read);
});

final activityProvider = StreamProvider<List<ActivityEntry>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  final scope = ref.watch(viewScopeProvider);
  if (scope == null) return const Stream.empty();
  final col = FirebaseFirestore.instance.collection('activity');
  List<ActivityEntry> read(QuerySnapshot<Map<String, dynamic>> s) => s.docs
      .map((d) => ActivityEntry.fromMap(d.id, d.data()))
      .toList(growable: false);
  if (!scope.all) {
    // A department: its own entries of today and yesterday.
    final now = DateTime.now();
    return joinLive<ActivityEntry>(
      [
        for (final day in [now, now.subtract(const Duration(days: 1))])
          col
              .where('dept', isEqualTo: scope.dept)
              .where('day', isEqualTo: activityDay(day))
              .snapshots()
              .map(read),
      ],
      id: (e) => e.id,
      sort: (a, b) =>
          (b.at ?? DateTime(2000)).compareTo(a.at ?? DateTime(2000)),
    );
  }
  return col.orderBy('at', descending: true).limit(80).snapshots().map(read);
});

final brandingProvider = StreamProvider<Map<String, dynamic>?>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(null);
  return FirebaseFirestore.instance
      .doc('settings/branding')
      .snapshots()
      .map((d) => d.data());
});

/// The outcome of saving an invoice: the document ALWAYS lands, the
/// ledger may not. Callers must tell the operator which happened —
/// "saved" and "saved and posted" are different facts about money.
class InvoiceSaveResult {
  const InvoiceSaveResult({
    required this.id,
    required this.ledgerPosted,
    this.reason = '',
    this.boards = '',
  });

  final String id;
  final bool ledgerPosted;

  /// Plain-words explanation when [ledgerPosted] is false. When it is
  /// true and this is not empty, the invoice posted and there is
  /// something about its advance or its tax the operator must be told
  /// ([AdvanceNotChanged]).
  final String reason;

  /// Said when Hotel check-ins and Transport dispatch could not follow the
  /// save ([syncPostingInvoice]); '' when they did.
  final String boards;

  InvoiceSaveResult withBoards(String said) => InvoiceSaveResult(
      id: id, ledgerPosted: ledgerPosted, reason: reason, boards: said);
}

/// The sale posted, and its advance or its tax entry is not what the
/// invoice says: a note on a posted save, not a failure of it.
class AdvanceNotChanged implements Exception {
  const AdvanceNotChanged(this.message);
  final String message;

  /// The sentence alone: the tax-split migration lists what it could
  /// not do as `'$e'`.
  @override
  String toString() => message;
}

/// Paid on an invoice is not what a step worked with: somebody else's step
/// came in between. Nothing was written, and it is worked out again.
class _PaidMoved implements Exception {
  const _PaidMoved(this.nowPkr);
  final num nowPkr;
}

/// Money of one account was about to be applied to an invoice of another
/// ([AdminRepo.allocateExcessAmount]): the sale stands on [accountId], the
/// money is [moneyOf]'s. Said with their names, read outside the step.
class _NotThisAccount implements Exception {
  const _NotThisAccount(this.accountId, this.moneyOf);
  final String accountId;
  final String moneyOf;
}

/// The invoice was deleted between the save of its document and the posting
/// of its entries: nothing of it is posted, and the save says it is gone.
class _InvoiceGone implements Exception {
  const _InvoiceGone();
}

/// A combined payment that stopped at one of its shares. The shares before
/// it are in the ledger, and the same shares sent again carry on from there
/// ([AdminRepo.recordCombinedPayment]).
class CombinedPaymentStopped extends StateError {
  CombinedPaymentStopped(super.message, {required this.posted});

  /// The receipts of the shares that are posted.
  final List<InvoiceDoc> posted;
}

/// What `autoPost` actually did — because "it returned" was not an
/// answer anybody could act on.
/// True when a ledger entry found by its reference number is stamped
/// with a DIFFERENT invoice than the one being saved. Two invoices of
/// one number must never share, or replace, one entry.
bool entryBelongsToAnotherInvoice(
    Map<String, dynamic> entry, String? invoiceId) {
  final owner = '${entry['invoiceId'] ?? ''}';
  return invoiceId != null &&
      invoiceId.isNotEmpty &&
      (isOnAccount(entry) || (owner.isNotEmpty && owner != invoiceId));
}

/// True for money on the account and on no invoice, as a stored entry says
/// it ([FinTxn.moneyOnAccount]): received so, or left there when the invoice
/// it was received on went to another account, whose number it still carries.
bool isOnAccount(Map<String, dynamic> entry) =>
    entry['onAccount'] == true || '${entry['offInvoice'] ?? ''}'.isNotEmpty;

enum AutoPostResult {
  /// A new voucher was written.
  posted,

  /// The voucher existed and now matches its document again.
  resynced,

  /// The voucher existed and already matched.
  unchanged,

  /// Nothing to post — a zero amount or a missing reference.
  nothingToPost,

  /// A voucher for this reference EXISTS AND IS VOIDED, so nothing was
  /// written. Voiding was a human decision and this must not undo it —
  /// but the document is now unposted and will stay that way through
  /// any number of saves, which is exactly the thing that used to
  /// happen in silence.
  blockedByVoid,
}

/// The part of a payment that is on no invoice and stays on the account of
/// whoever paid, to be applied to an invoice later with Excess Amount.
///
/// [account] is the saved agent or customer; one with no id is looked for by
/// phone and name, as the account of an invoice is, and opened when nobody
/// has it yet.
typedef OnAccountPart = ({Party account, num amountPkr});

/// What was typed about one payment, the amount aside: a combined payment
/// is one of these shared over several invoices.
class _Payment {
  _Payment({
    required this.method,
    required this.paidAt,
    String reference = '',
    this.accountId,
    String payerName = '',
    this.remarks = '',
    this.currency = 'PKR',
    this.fxRate = 0,
    this.group = '',
  })  : ref = reference.trim(),
        payer = payerName.trim();

  final String method;
  final DateTime paidAt;
  final String ref;

  /// The cash/bank account the money went into; null = the till for
  /// cash and the main bank account for everything else.
  final String? accountId;
  final String payer;
  final String remarks;

  /// Paid in another currency: which, and the rate.
  final String currency;
  final double fxRate;

  /// The combined receipt this is one share of; '' for a payment of
  /// its own.
  final String group;
}

/// One payment on one invoice, worked out before anything of it is
/// written ([AdminRepo._planPayment]).
class _PaymentPlan {
  const _PaymentPlan({
    required this.invoice,
    required this.receipt,
    required this.amountPkr,
    required this.debitAccountId,
    required this.fresh,
    required this.documented,
    required this.done,
  });

  /// The invoice as it stands in the database.
  final InvoiceDoc invoice;

  /// Its receipt, under the number it takes.
  final InvoiceDoc receipt;
  final num amountPkr;
  final String debitAccountId;

  /// The number is new. Otherwise the ledger holds this payment's entry
  /// already, and what was left out is finished.
  final bool fresh;

  /// The receipt document is there already.
  final bool documented;

  /// All of it is recorded: there is nothing left to write.
  final bool done;
}

/// The part of a payment that stays on the account, worked out before
/// anything of the payment is written ([AdminRepo._planOnAccount]).
class _OnAccountPlan {
  const _OnAccountPlan({
    required this.receipt,
    required this.partyId,
    this.opens,
    this.done = false,
  });

  /// Its receipt, under the number it takes; the one that is there already
  /// when it is [done].
  final InvoiceDoc receipt;

  /// The account whose money it is.
  final String partyId;

  /// The account to open with it, when nobody has it yet.
  final Party? opens;

  /// It is recorded: the same payment was sent before.
  final bool done;
}

/// The number an entry was to take holds one already, posted in between: the
/// same press twice, or another payment ([AdminRepo._autoPost], onlyNew).
class _NumberTaken extends StateError {
  _NumberTaken(String number) : super(takenReceiptText(number));
}

class AdminRepo {
  AdminRepo(this._me,
      {this.canApprovePostings = true,
      List<FinTxn>? Function() loadedLedger = _noLedger})
      : _loaded = loadedLedger;

  static List<FinTxn>? _noLedger() => null;

  /// The ledger as the open screens have it, or null when none has
  /// loaded it. Only a hint of where to look ([excessAppliedTo]): what
  /// is acted on is read from the database.
  final List<FinTxn>? Function() _loaded;

  /// Whether the signed-in member may create an APPROVED ledger entry —
  /// finPermsProvider's `approve`. FinTxn defaults `approved: true`, and
  /// autoPost never said otherwise, so an accountant or posting user
  /// (post + invoice, no approve) had every invoice-driven voucher
  /// refused by the rules and was told only Accounts could post — while
  /// in Accounts. Without approve the voucher posts unapproved, for the
  /// approver to approve, exactly as the manual voucher form does.
  final bool canApprovePostings;

  final StaffMember? _me;
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  /// Records a CHANGE, with the value it replaced.
  ///
  /// `_log` writes a sentence, which answers "who did something" and not
  /// "what did it say before". A supplier disputing a rate, or a customer
  /// disputing a quote, is settled by the previous value — so anything
  /// that alters a request should come through here instead.
  Future<void> logChange({
    required String action,
    required String summary,
    String requestRef = '',
    String field = '',
    Object? from,
    Object? to,
  }) async {
    final me = _me;
    if (me == null) return;
    await _db.collection('activity').add(ActivityEntry(
          byEmail: me.email,
          dept: me.department.id,
          action: action,
          summary: summary,
          requestRef: requestRef,
          field: field,
          previousValue: from?.toString() ?? '',
          newValue: to?.toString() ?? '',
        ).toMap());
  }

  /// Copies `hotelVendors` into `vendors`, keeping the document ids.
  ///
  /// Returns (copied, skipped).
  ///
  /// Three deliberate properties, because a migration someone is afraid to
  /// press does not get pressed:
  ///
  /// - **Nothing is deleted.** `hotelVendors` is left exactly as it is. If
  ///   this turns out to have gone wrong, the original is still there and
  ///   the fix is to delete `vendors` and press it again.
  /// - **It never overwrites.** A vendor that already exists in `vendors`
  ///   is skipped, not merged. Otherwise pressing it twice would push
  ///   stale legacy data over edits made since the first run — which is
  ///   exactly what someone does when they are not sure whether it
  ///   worked.
  /// - **The ids are preserved**, so `hotelQuotes.vendorId` and every
  ///   `requestFanout` record still point at the right supplier. A
  ///   migration that re-keyed them would silently orphan every quote in
  ///   the system.
  /// One-off: drop free-text fare copy that contradicts a campaign's own
  /// structured FROM/TO pair.
  ///
  /// `saudi-promo-tickets` carried `Promotional fares from PKR
  /// 135,000–145,000*` in `fareNote` while `fareFrom`/`fareTo` said
  /// 115,000/140,000. The public page happened to render the pair, so
  /// the contradiction was invisible — but the two were free to
  /// disagree, and on a paid-ads landing page the wrong one is a
  /// mispriced offer, not a typo.
  ///
  /// Done in code rather than by hand so it is reviewable, idempotent
  /// and logged. It only ever CLEARS a field, and only when the numbers
  /// in it disagree with the campaign's own — a note that matches, or
  /// carries no figures, is left exactly as the admin wrote it.
  Future<(int cleared, int checked)> clearContradictingFareText() async {
    final pages = await _db.collection('marketingPages').get();
    var cleared = 0;
    for (final d in pages.docs) {
      final data = d.data();
      final raw = data['campaign'];
      if (raw is! Map) continue;
      final cfg = CampaignConfig.fromMap(Map<String, dynamic>.from(raw));
      if (cfg.fareRangeText.isEmpty) continue;
      final note = cfg.fareNote.trim();
      if (note.isEmpty || !cfg.textContradictsFare(note)) continue;
      await d.reference.update({'campaign.fareNote': ''});
      await logChange(
        action: 'migration',
        summary: 'cleared contradicting fare note on ${d.id}',
        field: 'campaign.fareNote',
        from: note,
        to: '(empty — now derived from ${cfg.fareRangeText})',
      );
      cleared++;
    }
    return (cleared, pages.docs.length);
  }

  Future<(int copied, int skipped)> migrateVendors() async {
    final legacy = await _db.collection('hotelVendors').get();
    var copied = 0, skipped = 0;
    for (final d in legacy.docs) {
      final target = _db.collection('vendors').doc(d.id);
      if ((await target.get()).exists) {
        skipped++;
        continue;
      }
      await target.set(d.data());
      copied++;
    }
    await logChange(
      action: 'migration',
      summary: 'hotelVendors › vendors',
      field: 'vendors',
      from: '${legacy.docs.length} in hotelVendors',
      to: '$copied copied, $skipped already present',
    );
    return (copied, skipped);
  }

  Future<void> _log(String action, String summary) async {
    final me = _me;
    if (me == null) return;
    await _db.collection('activity').add(ActivityEntry(
          byEmail: me.email,
          dept: me.department.id,
          action: action,
          summary: summary,
        ).toMap());
  }

  /// Best-effort activity log for writes that have ALREADY landed.
  ///
  /// The document write is the commit point; the log entry is not.
  /// When the two were one future, a log-leg failure was reported to
  /// the caller as a save failure — and the party dialog, told "Could
  /// not save" with its input preserved, invited a retry that created
  /// a second party with its opening balance counted twice (audit
  /// P-09). A landed write is never reported as failed because its
  /// audit note could not be written. Same treatment `saveInvoice`
  /// already gives its stamp/announce legs.
  Future<void> _logBestEffort(String action, String summary) async {
    try {
      await _log(action, summary);
    } catch (_) {
      // The write stands; only its audit note is missing.
    }
  }

  // ── Generic CMS save/delete with ordering ──────────────────────────────
  Future<void> saveDoc(
      String collection, String? id, Map<String, dynamic> data,
      {String? logAs}) async {
    final col = _db.collection(collection);
    if (id == null || id.isEmpty) {
      await col.add(data);
    } else {
      if (collection == 'finTxns') {
        await _refuseWhileApplied(id, data);
        await _refuseClosedMonthEntry(id, data);
      }
      if (collection != 'finTxns' || !await _voidWithItsPaper(id, data)) {
        await col.doc(id).set(data, SetOptions(merge: true));
      }
    }
    // Commit point passed — the log leg must not un-report it.
    await _logBestEffort('save', logAs ?? '$collection updated');
  }

  /// Voids money on account, or brings it back, together with its receipt,
  /// in one step: the paper stands `cancelled` while its entry is void. Who
  /// may see the receipts and not the ledger, the company's manager, saw a
  /// voided one as good money.
  ///
  /// False, with nothing written, when [data] is no void, when the entry has
  /// no such paper, or when this login may void and not change papers: the
  /// entry is then voided alone, as before, and the books are right.
  Future<bool> _voidWithItsPaper(String id, Map<String, dynamic> data) async {
    final voided = data['voided'];
    // A whole voucher (the booking import writes one) is not an edit.
    if (voided is! bool || data.containsKey('voucher')) return false;
    final entryRef = _db.collection('finTxns').doc(id);
    final entry = (await entryRef.get()).data();
    final number = '${entry?['refNo'] ?? ''}';
    if (entry == null ||
        entry['voucher'] != VoucherType.receipt.name ||
        !isOnAccount(entry) ||
        number.isEmpty) {
      return false;
    }
    final paperRef = _db.collection('invoices').doc(number);
    try {
      final paper = (await paperRef.get()).data();
      if (paper == null ||
          paper['kind'] != 'receipt' ||
          !isOnAccount(paper)) {
        return false;
      }
      final batch = _db.batch()
        ..set(entryRef, data, SetOptions(merge: true))
        ..update(paperRef, {'status': voided ? 'cancelled' : 'paid'});
      await batch.commit();
      return true;
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      return false;
    }
  }

  /// Refuses a void, or another amount, on a voucher whose money an
  /// invoice still shows as paid (Excess Amount): the invoice would go
  /// on showing money that is no longer in the books. The money comes
  /// off the invoice first, with Take off.
  ///
  /// The screens refuse it before they ask ([refuseIfApplied]). This is
  /// the check behind them all, and it reads the database: the invoice
  /// may be older than the ones a screen has loaded. A whole voucher
  /// (the booking import writes one) carries its `voucher` type and is
  /// not an edit of this kind.
  Future<void> _refuseWhileApplied(
      String id, Map<String, dynamic> data) async {
    final voids = data['voided'] == true;
    final amount =
        data.containsKey('voucher') ? null : data['amountPkr'] as num?;
    if (!voids && amount == null) return;
    final FinTxn txn;
    try {
      final now = await _db.collection('finTxns').doc(id).get();
      if (!now.exists) return;
      txn = FinTxn.fromMap(id, now.data()!);
    } catch (_) {
      throw StateError('Not changed: this entry could not be read just now, '
          'so it is not known whether an invoice counts its money. Try again '
          'in a minute.');
    }
    if (txn.voided || txn.invoiceAllocations.isEmpty) return;
    if (!voids && money2(amount!) == money2(txn.amountPkr)) return;
    final invoices = await invoicesNamedBy([txn]);
    if (invoices == null) throw StateError(allocationsUnreadText(txn));
    final open = openAllocations(txn, invoices);
    if (open.isNotEmpty) {
      throw StateError(
          voids ? voidLockText(txn, open) : amountLockText(txn, open));
    }
    // Its invoice was cancelled and the money paid back: with the receipt
    // void as well, the bank would be short of money that did come in. A
    // deletion and a correction are refused for the same reason.
    if (voids && txn.voucher == VoucherType.receipt) {
      await _refusePaidBack(txn, null, const [],
          delete: false, notDone: 'Not voided');
    }
  }

  /// [_refuseWhileApplied] for the void of several lines in one write, and
  /// then [_refuseClosedMonthEntry]'s word for them ([refuseVoidInClosedMonth]):
  /// the checks [saveDoc] makes for one line, in the same order. A journal
  /// of a closed month voided line by line in one batch used to be refused
  /// by the database and told as a missing permission.
  Future<void> refuseVoidWhileApplied(Iterable<FinTxn> lines) async {
    await Future.wait([
      for (final t in lines) _refuseWhileApplied(t.id, const {'voided': true}),
    ]);
    await refuseVoidInClosedMonth(lines);
  }

  /// Refuses a void, another amount or another day of an entry of a closed
  /// month, in words, before the database refuses it: that refusal was told
  /// as a missing permission, and sent the clerk to the wrong person. The
  /// CEO reopens the month first, as for Take off and Edit receipt.
  Future<void> _refuseClosedMonthEntry(
      String id, Map<String, dynamic> data) async {
    final touches = data.containsKey('voided') ||
        data.containsKey('amountPkr') ||
        data.containsKey('date');
    // A whole voucher (the booking import writes one) is not an edit.
    if (!touches || data.containsKey('voucher')) return;
    final [entry, books] = await Future.wait([
      _db.collection('finTxns').doc(id).get(),
      _db.doc('settings/books').get(),
    ]);
    if (!entry.exists) return;
    final closed = _closedMonth(books.data(), [
      '${entry.data()!['date'] ?? ''}',
      if (data['date'] is String) data['date'] as String,
    ]);
    if (closed == null) return;
    final what = data['voided'] == true
        ? 'Not voided'
        : data['voided'] == false
            ? 'Not brought back'
            : 'Not changed';
    throw StateError(closedMonthText(what, closed));
  }

  /// [_refuseClosedMonthEntry] for the void of several lines in one write.
  Future<void> refuseVoidInClosedMonth(Iterable<FinTxn> lines,
      {bool voided = true}) async {
    final books = await _db.doc('settings/books').get();
    final closed = _closedMonth(books.data(),
        [for (final t in lines) t.date.toUtc().toIso8601String()]);
    if (closed != null) {
      throw StateError(
          closedMonthText(voided ? 'Not voided' : 'Not brought back', closed));
    }
  }

  /// No money is dated in a closed month: the database refuses the entry, the
  /// CEO's too, and the refusal read as a missing permission. So it is said
  /// before anything is written.
  Future<void> refuseClosedDay(DateTime day,
      {String notDone = 'Not posted'}) async {
    final books = await _db.doc('settings/books').get();
    final closed = _closedMonth(books.data(), [day.toUtc().toIso8601String()]);
    if (closed != null) throw StateError(closedMonthText(notDone, closed));
  }

  /// The invoices whose numbers the Excess Amount allocations of [lines]
  /// name, read from the database: a screen has only the newest ones.
  /// Null when one of them could not be read. Lines without allocations
  /// cost no read.
  ///
  /// The one reader behind the refusal of a void and of another amount
  /// ([openAllocations]).
  Future<List<InvoiceDoc>?> invoicesNamedBy(Iterable<FinTxn> lines) async {
    final numbers = {
      for (final t in lines)
        for (final a in t.invoiceAllocations)
          if (a.invoiceNumber.isNotEmpty) a.invoiceNumber,
    };
    try {
      final found = await Future.wait([
        for (final n in numbers)
          _db.collection('invoices').where('number', isEqualTo: n).get(),
      ]);
      return [
        for (final s in found)
          for (final d in s.docs) InvoiceDoc.fromMap(d.id, d.data()),
      ];
    } catch (_) {
      return null;
    }
  }

  /// Creates a document and returns its id (used by importers that
  /// need to link children to freshly created parents).
  Future<String> addDoc(String collection, Map<String, dynamic> data,
      {String? logAs}) async {
    final doc = await _db.collection(collection).add(data);
    // The id is returned even if the audit note fails — the document
    // exists either way, and a caller told otherwise would create it
    // a second time.
    await _logBestEffort('save', logAs ?? '$collection added');
    return doc.id;
  }

  Future<void> deleteDoc(String collection, String id,
      {String? logAs}) async {
    await _db.collection(collection).doc(id).delete();
    await _logBestEffort('delete', logAs ?? '$collection/$id deleted');
  }

  Future<void> setEnabled(
          String collection, String id, bool enabled) =>
      _db
          .collection(collection)
          .doc(id)
          .update({'enabled': enabled});

  Future<void> setOrder(String collection, String id, int order) =>
      _db.collection(collection).doc(id).update({'order': order});

  // ── Packages ────────────────────────────────────────────────────────────
  Future<void> savePackage(TravelPackage p, {String? existingId}) async {
    final col = _db.collection('packages');
    final doc = (existingId != null && existingId.isNotEmpty)
        ? col.doc(existingId)
        : (p.id.isNotEmpty ? col.doc(p.id) : col.doc());
    await doc.set(p.toMap());
    // Commit point passed — a failed audit note must not report the
    // save as failed (the retry would mint a second package).
    await _logBestEffort('save', 'Package "${p.title}"');
  }

  Future<void> deletePackage(String id) async {
    await _db.collection('packages').doc(id).delete();
    await _logBestEffort('delete', 'Package $id');
  }

  // ── Leads (CRM) ────────────────────────────────────────────────────────
  /// Appends an entry to the lead's own history thread.
  Future<void> _leadHistory(Lead lead, String text) => _db
      .collection(lead.collection)
      .doc(lead.id)
      .collection('notes')
      .add(LeadNote(text: text, byEmail: _me?.email ?? 'system').toMap());

  Future<void> setLeadStatus(Lead lead, LeadStatus status) async {
    await _db.collection(lead.collection).doc(lead.id).update({
      lead.kind == LeadKind.booking ? 'crmStatus' : 'status': status.id,
      if (lead.kind == LeadKind.inquiry)
        'handled': status == LeadStatus.won || status == LeadStatus.lost,
      // When the win actually happened — the dashboard's "Won this
      // month" used createdAt, so a July lead won in August was never
      // counted in ANY month's wins.
      if (status == LeadStatus.won)
        'wonAt': DateTime.now().toUtc().toIso8601String(),
    });
    await _leadHistory(lead, 'Status › ${status.label}');
    await _log('status', '${lead.name} › ${status.label}');
    // Outcome changes matter beyond the department — notify.
    if (status == LeadStatus.won || status == LeadStatus.lost) {
      await pushNotification(
        title:
            'Lead ${status == LeadStatus.won ? 'CONVERTED' : 'lost'}: '
            '${lead.name}',
        body: lead.service.isNotEmpty ? lead.service : lead.summary,
        type: 'status',
      event: 'lead.status',
        dept: lead.dept,
        byEmail: _me?.email ?? '',
      );
    }
  }

  /// Bulk status change: ONE batch for the updates and history notes,
  /// ONE summary notification — the selection-bar loop used to make
  /// four writes and a notification per lead, so "Set status" on
  /// thirty leads was 120 writes and thirty phone pings.
  Future<void> bulkSetLeadStatus(
      List<Lead> leads, LeadStatus status) async {
    if (leads.isEmpty) return;
    final batch = _db.batch();
    final wonStamp = DateTime.now().toUtc().toIso8601String();
    for (final lead in leads) {
      batch.update(_db.collection(lead.collection).doc(lead.id), {
        lead.kind == LeadKind.booking ? 'crmStatus' : 'status':
            status.id,
        if (lead.kind == LeadKind.inquiry)
          'handled':
              status == LeadStatus.won || status == LeadStatus.lost,
        if (status == LeadStatus.won) 'wonAt': wonStamp,
      });
      batch.set(
        _db
            .collection(lead.collection)
            .doc(lead.id)
            .collection('notes')
            .doc(),
        LeadNote(
                text: 'Status › ${status.label}',
                byEmail: _me?.email ?? 'system')
            .toMap(),
      );
    }
    await batch.commit();
    await _log('status',
        '${leads.length} lead(s) › ${status.label}');
    if (status == LeadStatus.won || status == LeadStatus.lost) {
      await pushNotification(
        title: '${leads.length} lead(s) '
            '${status == LeadStatus.won ? 'CONVERTED' : 'lost'}',
        body: leads.take(4).map((l) => l.name).join(', ') +
            (leads.length > 4 ? '…' : ''),
        type: 'status',
      event: 'lead.status',
        dept: leads.first.dept,
        byEmail: _me?.email ?? '',
      );
    }
  }

  /// One lead handed to one person — the everyday path. Only the bulk
  /// assignment used to raise `lead.assigned`, so the person the
  /// catalogue promises to tell found out when they next opened the
  /// sheet.
  Future<void> assignLead(Lead lead, String? staffEmail) async {
    final to = (staffEmail ?? '').trim();
    await setLeadFields(lead, {'assignedTo': to},
        logAs: 'Assigned to ${to.isEmpty ? 'nobody' : to}');
    if (to.isEmpty || to == lead.raw['assignedTo']) return;
    await pushNotification(
      title: 'Lead assigned to you — ${lead.name}',
      body: lead.summary,
      type: 'assignment',
      event: 'lead.assigned',
      dept: lead.dept,
      toEmail: to,
      byEmail: _me?.email ?? '',
      refPath: '${lead.collection}/${lead.id}',
    );
  }

  Future<void> setLeadDept(Lead lead, String dept) async {
    await _db
        .collection(lead.collection)
        .doc(lead.id)
        .update({'dept': dept});
    await _leadHistory(
        lead, 'Assigned to ${Department.byId(dept).label}');
    await _log('assign', '${lead.name} › $dept department');
  }

  Future<void> setFollowUp(Lead lead, DateTime? at) async {
    await _db.collection(lead.collection).doc(lead.id).update(
        {'followUpAt': at?.toUtc().toIso8601String()});
    await _log('followup',
        '${lead.name} follow-up ${at == null ? 'cleared' : at.toString().substring(0, 16)}');
  }

  /// Generic CRM field update (assignedTo, paymentStatus, docsStatus…).
  Future<void> setLeadFields(Lead lead, Map<String, Object?> fields,
      {String? logAs, bool history = true}) async {
    await _db.collection(lead.collection).doc(lead.id).update(fields);
    if (history && logAs != null) await _leadHistory(lead, logAs);
    await _log('update', logAs ?? '${lead.name} updated');
  }

  /// Manual CRM lead entry (walk-in, phone call, Meta campaign…).
  Future<void> createManualLead(Map<String, dynamic> data) async {
    // A lead an employee typed in is theirs; one a manager typed in is
    // available to claim.
    final me = _me;
    final mine = me != null && !isLeadManager(me);
    final now = DateTime.now().toUtc().toIso8601String();
    final holder = mine ? me.email.trim().toLowerCase() : '';
    await _db.collection('inquiries').add({
      ...data,
      'handledBy': holder,
      'handledByName': mine ? me.name : '',
      if (mine) 'handledAt': now,
      if (mine) 'firstClaimedAt': now,
      // As Claim writes it: the reminder goes to this person alone.
      if (mine) 'assignedTo': holder,
      if (mine) 'assignedAt': now,
    });
    await _log('lead', 'Manual lead "${data['name']}" added');
    await pushNotification(
      title: 'New lead: ${data['name']}',
      body: [
        if ('${data['service'] ?? ''}'.isNotEmpty) data['service'],
        if ('${data['campaign'] ?? ''}'.isNotEmpty)
          'campaign ${data['campaign']}',
      ].join(' · '),
      type: 'lead',
      event: 'lead.new',
      dept: data['dept'] as String? ?? '',
      byEmail: _me?.email ?? '',
    );
  }

  /// Bulk lead import (Excel) — writes straight into the CRM pipeline.
  Future<int> importLeads(List<Map<String, dynamic>> docs) async {
    var batch = _db.batch();
    var pending = 0;
    for (final d in docs) {
      // Deterministic id from the row's identity: re-importing the
      // same file (the natural retry after an unclear outcome) lands
      // on the SAME documents instead of duplicating every lead. Zero
      // reads — dedupe by construction.
      final key = [
        d['name'], d['phone'], d['service'], d['campaign'], d['message']
      ].map((v) => '${v ?? ''}').join('\u0001');
      var h = 0x811c9dc5;
      for (final c in key.codeUnits) {
        h = ((h ^ c) * 0x01000193) & 0xFFFFFFFF;
      }
      batch.set(
          _db.collection('inquiries')
              .doc('excel_${h.toRadixString(36)}_'
                  '${key.length.toRadixString(36)}'), {
        ...d,
        'handledBy': '',
        'handledByName': '',
        // Same reason as the sheet importer: the Cloud Function fans every
        // new `inquiries` document out to every matching vendor, and its
        // only guard is this field. An Excel file of 300 historical leads
        // is a backfill, not 300 new demands, and without this stamp it
        // WhatsApps every supplier 300 times.
        'fanout': {'done': true, 'skipped': 'excel import'},
      });
      if (++pending >= 400) {
        await batch.commit();
        batch = _db.batch();
        pending = 0;
      }
    }
    if (pending > 0) await batch.commit();
    await _log('lead', '${docs.length} lead(s) imported from Excel');
    return docs.length;
  }

  /// Bulk assignment: department and/or staff member for many leads at
  /// once. Every touched lead gets a system note so the history shows
  /// who moved it where. An empty [staffEmail] makes them available
  /// again; [staffName] is how the holder reads on the lists.
  Future<void> bulkAssignLeads(List<Lead> leads,
      {String? dept, String? staffEmail, String? staffName}) async {
    if (dept == null && staffEmail == null) return;
    final name = (staffName ?? '').isEmpty ? staffEmail : staffName;
    final batch = _db.batch();
    for (final lead in leads) {
      batch.update(_db.collection(lead.collection).doc(lead.id), {
        'dept': ?dept,
        'assignedTo': ?staffEmail,
        // The owner: a lead a manager hands out is that person's alone.
        'handledBy': ?staffEmail?.trim().toLowerCase(),
        'handledByName': ?name,
        if (staffEmail != null)
          'handledAt': DateTime.now().toUtc().toIso8601String(),
        'assignedAt': DateTime.now().toUtc().toIso8601String(),
        'assignedBy': _me?.email ?? '',
      });
      batch.set(
        _db
            .collection(lead.collection)
            .doc(lead.id)
            .collection('notes')
            .doc(),
        LeadNote(
          text: [
            if (dept != null)
              'Assigned to ${Department.byId(dept).label}',
            if (staffEmail != null)
              staffEmail.isEmpty
                  ? 'Staff assignment cleared'
                  : 'Assigned to $name',
          ].join(' · '),
          byEmail: _me?.email ?? 'system',
        ).toMap(),
      );
    }
    await batch.commit();
    await _log(
        'assign',
        '${leads.length} lead(s) assigned'
        '${dept != null ? ' › ${Department.byId(dept).label}' : ''}'
        '${staffEmail != null && staffEmail.isNotEmpty ? ' › $staffEmail' : ''}');
    // Leads made available again are nobody's: no notice.
    if ((dept ?? '').isEmpty && (staffEmail ?? '').isEmpty) return;
    await pushNotification(
      title: '${leads.length} lead(s) assigned to you'
          '${dept != null ? 'r department' : ''}',
      body: leads.take(4).map((l) => l.name).join(', ') +
          (leads.length > 4 ? '…' : ''),
      type: 'assignment',
      event: 'lead.assigned',
      dept: dept ?? '',
      toEmail: staffEmail ?? '',
      byEmail: _me?.email ?? '',
    );
  }

  /// Follow-up reminders: notifies the assigned staff member (or the
  /// whole department) for every open lead whose follow-up is due
  /// today or overdue. Runs when the admin console opens; a per-day
  /// stamp on the lead keeps it to one reminder per lead per day.
  Future<void> sendFollowUpReminders(List<Lead> leads) async {
    final now = DateTime.now();
    final dayKey =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    var sent = 0;
    for (final lead in leads) {
      if (sent >= 15) break; // don't flood after a long weekend
      final due = lead.followUpAt;
      if (due == null ||
          lead.status == LeadStatus.won ||
          lead.status == LeadStatus.lost) {
        continue;
      }
      if (due.isAfter(DateTime(now.year, now.month, now.day, 23, 59))) {
        continue;
      }
      if (lead.raw['followupNotified'] == dayKey) continue;
      await _db
          .collection(lead.collection)
          .doc(lead.id)
          .update({'followupNotified': dayKey});
      await pushNotification(
        title: 'Follow-up due: ${lead.name}',
        body: [
          if (lead.phone.isNotEmpty) lead.phone,
          if (lead.service.isNotEmpty) lead.service,
          if (due.isBefore(DateTime(now.year, now.month, now.day)))
            'OVERDUE since ${due.day}/${due.month}',
        ].join(' · '),
        type: 'followup',
      event: 'lead.followup',
        dept: lead.dept,
        // A lead typed in before 'assignedTo' was written has a holder.
        toEmail: lead.assignedTo.isEmpty ? lead.owner : lead.assignedTo,
      );
      sent++;
    }
  }

  Future<void> addNote(Lead lead, String text) async {
    final me = _me;
    await _db
        .collection(lead.collection)
        .doc(lead.id)
        .collection('notes')
        .add(LeadNote(text: text, byEmail: me?.email ?? '?').toMap());
    await _log('note', 'Note on ${lead.name}');
  }

  /// A call, a WhatsApp, an email or a note on the lead's timeline.
  /// The first contact is stamped once (the response time is measured
  /// to it) and moves a new lead to Contacted.
  Future<void> logLeadInteraction(Lead lead, String kind, String text) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final contact = kind != 'note';
    final ref = _db.collection(lead.collection).doc(lead.id);
    final batch = _db.batch()
      ..set(
          ref.collection('notes').doc(),
          LeadNote(text: text, byEmail: _me?.email ?? '?', kind: kind)
              .toMap())
      ..update(ref, {
        'lastActivityAt': now,
        if (contact) 'contactCount': FieldValue.increment(1),
        if (contact && lead.firstContactAt == null) 'firstContactAt': now,
        if (contact && lead.status == LeadStatus.fresh)
          lead.statusField: LeadStatus.contacted.id,
      });
    await batch.commit();
    await _logBestEffort(kind, 'Lead ${lead.requestRef} · $kind logged');
  }

  /// The follow-up was done; [next] books the one after it.
  Future<void> completeFollowUp(Lead lead, {DateTime? next}) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final ref = _db.collection(lead.collection).doc(lead.id);
    final batch = _db.batch()
      ..set(
          ref.collection('notes').doc(),
          LeadNote(
                  text: next == null
                      ? 'Follow-up completed'
                      : 'Follow-up completed · next '
                          '${next.toString().substring(0, 16)}',
                  byEmail: _me?.email ?? '?',
                  kind: 'followup')
              .toMap())
      ..update(ref, {
        'followUpAt': next?.toUtc().toIso8601String(),
        'followUpsDone': FieldValue.increment(1),
        'lastActivityAt': now,
      });
    await batch.commit();
    await _logBestEffort('followup', 'Lead ${lead.requestRef} follow-up done');
  }

  /// Ends a lead that did not convert: [lost] to a competitor or a no,
  /// otherwise closed (duplicate, wrong number, not a real enquiry). The
  /// reason stays on the lead.
  Future<void> closeLead(Lead lead,
      {required bool lost, required String reason}) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final ref = _db.collection(lead.collection).doc(lead.id);
    final batch = _db.batch()
      ..set(
          ref.collection('notes').doc(),
          LeadNote(
                  text: '${lost ? 'Marked lost' : 'Closed'} — $reason',
                  byEmail: _me?.email ?? '?',
                  kind: lost ? 'lost' : 'closed')
              .toMap())
      ..update(ref, {
        lead.statusField: LeadStatus.lost.id,
        if (lead.kind == LeadKind.inquiry) 'handled': true,
        'closure': lost ? 'lost' : 'closed',
        'closeReason': reason,
        'closedAt': now,
        'closedBy': _me?.email ?? '',
        'followUpAt': null,
        'lastActivityAt': now,
      });
    await batch.commit();
    await _logBestEffort(
        'status', 'Lead ${lead.requestRef} ${lost ? 'lost' : 'closed'}');
  }

  Future<void> deleteLead(Lead lead) async {
    await bulkDeleteLeads([lead]);
  }

  /// Delete the selected leads, their notes, and (for bookings) their
  /// uploaded documents — permanently.
  ///
  /// Firestore never cascade-deletes a subcollection: the old
  /// single-lead delete removed only the parent doc, so every deleted
  /// lead left its notes thread orphaned in the database — invisible,
  /// uncounted, and unpaid-for storage of customer history. Bookings
  /// are worse: their `documents` subcollection holds passport and
  /// CNIC scans, which must not outlive the record they belong to.
  ///
  /// Batched under Firestore's 500-op ceiling. Ordered so a failure
  /// partway is always recoverable: a lead's subdocuments are enqueued
  /// BEFORE its parent, so an interrupted run leaves either a fully
  /// deleted lead or a still-visible lead missing some history — never
  /// an invisible orphan pile.
  ///
  /// Rules allow this for the Super Admin only; anyone else gets
  /// permission-denied, which the caller shows verbatim.
  Future<int> bulkDeleteLeads(List<Lead> leads) async {
    var batch = _db.batch();
    var ops = 0;
    Future<void> flushIfFull() async {
      if (ops >= 400) {
        await batch.commit();
        batch = _db.batch();
        ops = 0;
      }
    }

    for (final lead in leads) {
      final doc = _db.collection(lead.collection).doc(lead.id);
      for (final sub in [
        'notes',
        if (lead.kind == LeadKind.booking) 'documents',
      ]) {
        final children = await doc.collection(sub).get();
        for (final c in children.docs) {
          batch.delete(c.reference);
          ops++;
          await flushIfFull();
        }
      }
      batch.delete(doc);
      ops++;
      await flushIfFull();
    }
    if (ops > 0) await batch.commit();
    await _log('delete',
        '${leads.length} lead(s) deleted with their notes and documents');
    return leads.length;
  }

  // ── Auto-posting bridge (QuickBooks-style) ─────────────────────────────
  // Operational documents post their own double-entry vouchers, so the
  // ledgers, party statements, aging and P&L stay live without manual
  // entry. Idempotent by (voucher, refNo); manual vouchers stay possible.

  /// Finds a system ledger account by exact name, creating it on first
  /// use so auto-posting never depends on chart-of-accounts setup.
  Future<String> _ensureAccount(String name, AccountType type,
      {String group = '', bool isCash = false}) async {
    final q = await _db
        .collection('finAccounts')
        .where('name', isEqualTo: name)
        .limit(1)
        .get();
    if (q.docs.isNotEmpty) return q.docs.first.id;
    final doc = await _db
        .collection('finAccounts')
        .add(FinAccount(name: name, type: type, group: group, isCash: isCash)
            .toMap());
    return doc.id;
  }

  /// Ensures a SEEDED chart account (fixed id like 'ar', 'sales_umrah')
  /// exists, creating it from the default chart when missing. Fixed ids
  /// are what the statement/aging engine matches on — an auto-posted
  /// voucher against a name-matched duplicate account is invisible to
  /// every party report (the audit found exactly that in production).
  Future<String> _ensureSeededAccount(String id) async {
    final ref = _db.collection('finAccounts').doc(id);
    final snap = await ref.get();
    if (!snap.exists) {
      final seed = kDefaultAccounts[id];
      if (seed != null) {
        await ref.set(seed.toMap());
      }
    }
    return id;
  }

  /// The ledger account an invoice belongs to: the saved travel agent
  /// chosen on it, else the customer or agent matched by phone or name.
  Future<String?> _invoicePartyId(InvoiceDoc doc) async =>
      doc.agentId.isNotEmpty
          ? doc.agentId
          : partyIdFor(
              name: doc.customerName,
              phone: doc.phone,
              email: doc.email,
              type: doc.isB2b ? 'agent' : 'customer');

  /// The account [invoice] stands on: its saved travel agent; for a customer,
  /// who is known by name and phone only, the account his sale is posted to,
  /// as Excess Amount reads it ([saleEntryOf]), as long as that account is
  /// there; without a sale, the one the books look for. Null when nobody has
  /// it yet: nothing is opened here.
  ///
  /// Its money goes there too. Looked for afresh by phone and name, a payment
  /// lands on another account than the invoice it pays when somebody saved a
  /// second account of that phone since.
  Future<String?> _standsOn(InvoiceDoc invoice) async {
    if (invoice.agentId.isNotEmpty) return invoice.agentId;
    final sales = await _db
        .collection('finTxns')
        .where('refNo', isEqualTo: invoice.number)
        .where('voucher', isEqualTo: VoucherType.sale.name)
        .get();
    // Another invoice may carry the same number.
    final sale = saleEntryOf(invoice, [
      for (final d in sales.docs)
        if ('${d.data()['invoiceId'] ?? ''}' case final of
            when of.isEmpty || of == invoice.id)
          FinTxn.fromMap(d.id, d.data()),
    ]);
    final id = sale?.partyId ?? '';
    if (id.isNotEmpty &&
        (await _db.collection('parties').doc(id).get()).exists) {
      return id;
    }
    return _findPartyId(name: invoice.customerName, phone: invoice.phone);
  }

  /// The party this document belongs to, resolved by phone first (the
  /// stable key in Pakistan) then by name, created when new — so every
  /// auto-posted voucher lands on a statement.
  ///
  /// Matching is on NORMALISED keys, not raw strings. It used to be
  /// `where('phone', isEqualTo: phone.trim())` and
  /// `where('name', isEqualTo: n)`, so "0300-1234567" and "03001234567"
  /// resolved to two different customers, and so did "Ahmed Khan" and
  /// "ahmed khan" — and the miss did not fail, it CREATED one. Every
  /// invoice save, every mark-paid, every booking import and every CSV
  /// row ran through here, which is how the posting screen's customer
  /// dropdown filled with machine-made near-duplicates the accountant
  /// never typed and cannot tell apart.
  ///
  /// Raw `phone` and `name` are still stored and still displayed; only
  /// the MATCH is normalised. Legacy documents written before the keys
  /// existed are backfilled by runPartyKeySweep on boot, and the raw
  /// fallbacks below cover the window before that runs.
  Future<String?> partyIdFor(
      {required String name,
      String phone = '',
      String email = '',
      String type = 'customer'}) async {
    final n = name.trim();
    if (n.isEmpty) return null;
    try {
      final found = await _findPartyId(name: n, phone: phone);
      if (found != null) return found;
      final doc = await _db.collection('parties').add(Party(
              name: n, type: type, phone: phone.trim(), email: email.trim())
          .toMap());
      return doc.id;
    } catch (_) {
      return null;
    }
  }

  /// The first half of [partyIdFor]: the account this name and phone are
  /// found under, or null. Nothing is opened.
  Future<String?> _findPartyId(
      {required String name, String phone = ''}) async {
    final n = name.trim();
    final col = _db.collection('parties');
    final pk = Party.normalisePhone(phone);
    final nk = Party.normaliseName(n);
    // A phone is the strongest identity we hold; a name is not unique.
    if (pk.isNotEmpty) {
      final byKey = await col.where('phoneKey', isEqualTo: pk).limit(1).get();
      if (byKey.docs.isNotEmpty) return byKey.docs.first.id;
      final byRaw =
          await col.where('phone', isEqualTo: phone.trim()).limit(1).get();
      if (byRaw.docs.isNotEmpty) return byRaw.docs.first.id;
    }
    if (nk.isNotEmpty) {
      final byKey = await col.where('nameKey', isEqualTo: nk).limit(1).get();
      if (byKey.docs.isNotEmpty) return byKey.docs.first.id;
      final byRaw = await col.where('name', isEqualTo: n).limit(1).get();
      if (byRaw.docs.isNotEmpty) return byRaw.docs.first.id;
    }
    return null;
  }

  /// Posts one auto voucher unless the same (voucher, refNo) already
  /// exists — safe to call on every save of the same document.
  ///
  /// Accounts are given EITHER as seeded chart ids ([debitAccountId] /
  /// [creditAccountId] — preferred, they are what reports match on) or
  /// by display name (legacy callers). [partyId] links the voucher to
  /// the customer/agent so statements, balances and aging see it.
  Future<AutoPostResult> autoPost({
    required VoucherType voucher,
    required String refNo,
    required num amountPkr,
    String? debitAccountId,
    String? creditAccountId,
    String debitAccount = '',
    AccountType debitType = AccountType.asset,
    String creditAccount = '',
    AccountType creditType = AccountType.income,
    String debitGroup = '',
    String creditGroup = '',
    bool debitIsCash = false,
    String description = '',
    String? dept,
    String? partyId,

    /// The invoice document this voucher belongs to, when it has one.
    /// firestore.rules refuses a voucher whose dept disagrees with that
    /// invoice's — see FinTxn.invoiceId for why the number alone could
    /// not carry this.
    String? invoiceId,

    /// The date the voucher belongs to — the DOCUMENT's date, not the
    /// moment somebody pressed Save. An invoice raised today for a
    /// service delivered last month posted into today's period, so a
    /// back-dated invoice silently moved revenue between months and the
    /// P&L for a closed period changed after it was read.
    DateTime? date,

    /// Money that moved in another currency: its amount and the rate
    /// it was converted at, kept beside the rupees.
    String currency = 'PKR',
    double fxRate = 0,
    num amountFx = 0,

    /// [refNo] was free when it was chosen (a receipt's number). An entry
    /// found under it all the same was posted in that moment: the same
    /// press twice, or another payment, which must not be written over.
    bool onlyNew = false,
  }) =>
      _autoPost(
        voucher: voucher,
        refNo: refNo,
        amountPkr: amountPkr,
        debitAccountId: debitAccountId,
        creditAccountId: creditAccountId,
        debitAccount: debitAccount,
        debitType: debitType,
        creditAccount: creditAccount,
        creditType: creditType,
        debitGroup: debitGroup,
        creditGroup: creditGroup,
        debitIsCash: debitIsCash,
        description: description,
        dept: dept,
        partyId: partyId,
        invoiceId: invoiceId,
        date: date,
        currency: currency,
        fxRate: fxRate,
        amountFx: amountFx,
        onlyNew: onlyNew,
      );

  /// [autoPost], with what must happen in the same step as the entry.
  ///
  /// [along] is asked inside the transaction that writes the entry, with
  /// the entry as it stands there (null when this makes it). It reads what
  /// it needs and may refuse, and then nothing is written; its answer
  /// makes the writes that go with the entry. It is not asked when nothing
  /// is posted: no amount, or a voided entry.
  Future<AutoPostResult> _autoPost({
    required VoucherType voucher,
    required String refNo,
    required num amountPkr,
    String? debitAccountId,
    String? creditAccountId,
    String debitAccount = '',
    AccountType debitType = AccountType.asset,
    String creditAccount = '',
    AccountType creditType = AccountType.income,
    String debitGroup = '',
    String creditGroup = '',
    bool debitIsCash = false,
    String description = '',
    String? dept,
    String? partyId,
    String? invoiceId,
    DateTime? date,
    String currency = 'PKR',
    double fxRate = 0,
    num amountFx = 0,
    bool onlyNew = false,

    /// Money on the account, on no invoice ([FinTxn.onAccount]).
    bool onAccount = false,
    Future<void Function()> Function(
            Transaction tx, Map<String, dynamic>? entry)?
        along,

    /// The entry to write, when the caller chose it among several under
    /// [refNo] (a receipt's own entry beside one somebody typed under its
    /// number, [receiptsOwnEntries]). Else the first one found.
    String? entryId,
  }) async {
    if (amountPkr <= 0 || refNo.isEmpty) return AutoPostResult.nothingToPost;
    // The duplicate look-up and the two account look-ups do not depend
    // on each other: asked together, one round trip instead of three.
    final dupAsked = _db
        .collection('finTxns')
        .where('refNo', isEqualTo: refNo)
        .where('voucher', isEqualTo: voucher.name)
        .limit(1)
        .get();
    final debitAsked = debitAccountId != null
        ? _ensureSeededAccount(debitAccountId)
        : _ensureAccount(debitAccount, debitType,
            group: debitGroup, isCash: debitIsCash);
    final creditAsked = creditAccountId != null
        ? _ensureSeededAccount(creditAccountId)
        : _ensureAccount(creditAccount, creditType, group: creditGroup);
    final at = date ?? DateTime.now();
    final (dup, debitId, creditId) =
        await (dupAsked, debitAsked, creditAsked).wait;
    // The same press twice posts the same entry: anything else under a
    // number that was free is somebody else's. Filed under the sub-head of
    // its party since (`ar` to `ar_agents`), it is the same one.
    void refuseAnother(Map<String, dynamic> there) {
      final debit = '${there['debitAccountId'] ?? ''}';
      final filed = debit.startsWith('${debitId}_') &&
          (debitId == kAccountsReceivableId || debitId == kAccountsPayableId);
      if (there['amountPkr'] != amountPkr ||
          debit != debitId && !filed ||
          there['description'] != 'AUTO · $description' ||
          there['createdBy'] != (_me?.email ?? 'auto-post')) {
        throw _NumberTaken(refNo);
      }
    }

    // Deterministic id, derived from the dedupe key itself (audit
    // P-02): the query above makes SEQUENTIAL retries safe, but two
    // concurrent saves can both observe "absent" — with `add()` both
    // would post. Writing to the key-derived id makes the racers
    // converge on one document instead. Vouchers written before this
    // (random ids) are still found by the query and re-synced below;
    // only new posts take the deterministic id.
    final first = dup.docs.firstOrNull;
    // The entry the caller chose under the number: the first one found could
    // be one somebody typed in Vouchers, and the correction would be theirs.
    final chosen = entryId == null || entryId == first?.id
        ? null
        : await _db.collection('finTxns').doc(entryId).get();
    final found = chosen != null ? chosen.data() : first?.data();
    final docId = autoVoucherDocId(refNo, voucher);
    var entryRef = chosen?.reference ??
        first?.reference ??
        _db.collection('finTxns').doc(docId);
    // An advance that stayed with another account keeps its document and
    // was given a number of its own ([saveInvoiceWithMoney]). The next
    // advance on the invoice is written beside it, never over it.
    for (var n = 2; found == null && refNo.endsWith('-ADV'); n++) {
      final held = (await entryRef.get()).data();
      if (held == null || held['refNo'] == refNo) break;
      entryRef = _db.collection('finTxns').doc('${docId}_$n');
    }
    // The sale does not leave an account while money received on this
    // invoice stands there: the first account would keep the money and
    // the new one would be asked for it again. The editor asks where it
    // belongs ([moneyOnMovedInvoice]); this is for every other way here.
    num staysPkr = 0;
    final heldBy = '${found?['partyId'] ?? ''}';
    if (voucher == VoucherType.sale &&
        invoiceId != null &&
        partyId != null &&
        heldBy.isNotEmpty &&
        heldBy != partyId) {
      final got = await _db
          .collection('finTxns')
          .where('invoiceId', isEqualTo: invoiceId)
          .get();
      staysPkr = money2(got.docs
          .map((d) => d.data())
          .where((e) =>
              e['voucher'] == VoucherType.receipt.name &&
              e['voided'] != true &&
              e['partyId'] == heldBy)
          .fold<num>(0, (a, e) => a + (e['amountPkr'] as num? ?? 0)));
    }
    final entry = FinTxn(
      voucher: voucher,
      date: at,
      debitAccountId: debitId,
      creditAccountId: creditId,
      amountPkr: amountPkr,
      partyId: partyId,
      dept: dept,
      invoiceId: invoiceId,
      onAccount: onAccount,
      description: 'AUTO · $description',
      refNo: refNo,
      createdBy: _me?.email ?? 'auto-post',
      approved: canApprovePostings,
      currency:
          currency != 'PKR' && amountFx > 0 && fxRate > 0 ? currency : 'PKR',
      fxRate: currency != 'PKR' && amountFx > 0 ? fxRate : 0,
      amountFx: currency != 'PKR' && fxRate > 0 ? amountFx : 0,
    ).toMap();

    // What becomes of the entry as it stands: made, brought in line with
    // its document, or left alone. With it, the fields to write.
    (AutoPostResult, Map<String, dynamic>) decide(
        Map<String, dynamic>? existing) {
      if (existing == null) return (AutoPostResult.posted, entry);
      // The voucher exists — but the DOCUMENT may have changed since it
      // was posted, and only TWO of its fields used to follow: amount
      // and party. So changing an invoice's department from Umrah to
      // Ticketing left the voucher crediting sales_umrah and carrying
      // dept:'umrah' FOREVER, while the invoice screen said Ticketing —
      // and Sales by Department, dept-wise profit, the P&L breakdown
      // and every departmental statement scope were permanently wrong
      // with nothing on screen to suggest it.
      //
      // Everything the document decides now follows it.
      //
      // The entry of ANOTHER invoice that carries the same number is
      // never re-synced to this one: that replaced a customer's sale
      // with an agent's. Refused, in words.
      if (entryBelongsToAnotherInvoice(existing, invoiceId)) {
        throw StateError(isOnAccount(existing)
            ? 'Number $refNo is held by money on account that was once '
                'received on this invoice. Nothing was posted, and that '
                'money was not changed.'
            : 'Number $refNo is already used by another '
                'invoice, so nothing was posted to the ledger and the other '
                'entry was not changed. Give this invoice a new number.');
      }
      if (existing['voided'] == true) {
        // Voiding was a human decision and this must not undo it — but
        // it must not be SILENT either. Returning quietly meant an
        // invoice whose voucher had been voided could never post again,
        // through any number of saves, with no indicator anywhere. The
        // caller is told, and says so.
        return (AutoPostResult.blockedByVoid, const {});
      }
      if (onlyNew) {
        refuseAnother(existing);
        return (AutoPostResult.unchanged, const {});
      }
      if (staysPkr > 0) throw StateError(moneyKeepsTheSale(refNo, staysPkr));
      final updates = <String, dynamic>{};
      void set(String key, Object? value) {
        if (value == null) return;
        if (existing[key] != value) updates[key] = value;
      }
      if ((existing['amountPkr'] as num? ?? 0) != amountPkr) {
        updates['amountPkr'] = amountPkr;
      }
      if (currency != 'PKR' && amountFx > 0 && fxRate > 0) {
        set('currency', currency);
        set('fxRate', fxRate);
        set('amountFx', amountFx);
      }
      set('partyId', partyId);
      set('dept', dept);
      set('invoiceId', invoiceId);
      // A voucher already filed under the party's sub-head is not
      // pulled back to the general account it was first posted to.
      bool filed(String key, String id) {
        final cur = '${existing[key] ?? ''}';
        return cur.startsWith('${id}_') &&
            (id == kAccountsReceivableId || id == kAccountsPayableId);
      }

      if (!filed('debitAccountId', debitId)) set('debitAccountId', debitId);
      if (!filed('creditAccountId', creditId)) {
        set('creditAccountId', creditId);
      }
      set('description', 'AUTO · $description');
      final iso = at.toUtc().toIso8601String();
      if ('${existing['date'] ?? ''}' != iso) updates['date'] = iso;
      if (updates.isEmpty) return (AutoPostResult.unchanged, const {});
      // Money of this voucher that an invoice counts as paid (Excess
      // Amount) must stay the money it was. A note typed with the number
      // of an applied credit note arrives here: another amount, another
      // party, or a debit note's accounts (which turn the credit into a
      // charge) would leave the invoice showing money it never got.
      final applied =
          FinTxn.fromMap(entryRef.id, existing).invoiceAllocations;
      if (applied.isNotEmpty &&
          [
            'amountPkr',
            'partyId',
            'creditAccountId',
            // The till or the bank a receipt went into is no invoice's
            // business.
            if (voucher != VoucherType.receipt) 'debitAccountId',
          ].any(updates.containsKey)) {
        final to = {for (final a in applied) a.invoiceNumber}.toList();
        throw StateError('$refNo is applied to '
            'invoice${to.length == 1 ? '' : 's'} ${to.join(' and ')} with '
            'Excess Amount, so its amount, account and party cannot change. '
            'Give this note a new number, or take $refNo off '
            '${to.length == 1 ? 'that invoice' : 'those invoices'} first.');
      }
      return (AutoPostResult.resynced, updates);
    }

    final AutoPostResult result;
    final Map<String, dynamic> written;
    if (along != null || (onlyNew && found == null)) {
      // One step, with the entry read inside it. Two payments that chose
      // one number at the same moment must not converge on one entry: only
      // the first is written.
      (result, written) = await _inTransaction((tx) async {
        final there = (await tx.get(entryRef)).data();
        final (result, fields) = decide(there);
        if (result != AutoPostResult.blockedByVoid) {
          final write = await along?.call(tx, there);
          if (there == null) {
            tx.set(entryRef, fields);
          } else if (fields.isNotEmpty) {
            tx.update(entryRef, fields);
          }
          write?.call();
        }
        return (result, fields);
      });
    } else {
      (result, written) = decide(found);
      if (result == AutoPostResult.posted) {
        await entryRef.set(written);
      } else if (written.isNotEmpty) {
        await entryRef.update(written);
      }
    }
    // Best effort: what is written stands, with all that went with it.
    if (result == AutoPostResult.resynced) {
      await _logBestEffort(
          'finance',
          'AUTO voucher $refNo re-synced to its document '
              '(${written.keys.join(', ')})');
    } else if (result == AutoPostResult.posted) {
      await _logBestEffort(
          'auto-post', '${voucher.label} $refNo (PKR $amountPkr)');
      // Filed under the party's sub-head (the server does it too).
      unawaited(syncPartyAccounts());
    }
    return result;
  }

  /// Voids an auto-posted voucher that should no longer stand, without
  /// deleting it — the audit trail is the point.
  ///
  /// [onlyWhile] is asked in the same step, before anything is written: it
  /// throws when the voucher must stay after all.
  ///
  /// Returns true when something was actually voided.
  Future<bool> _voidAutoVoucher(String refNo, VoucherType voucher,
      String why, {Future<void> Function(Transaction tx)? onlyWhile}) async {
    final found = await _db
        .collection('finTxns')
        .where('refNo', isEqualTo: refNo)
        .where('voucher', isEqualTo: voucher.name)
        .limit(1)
        .get();
    if (found.docs.isEmpty) return false;
    final d = found.docs.first;
    if (d.data()['voided'] == true) return false;
    final voided = {
      'voided': true,
      'voidReason': why,
      'voidedAt': DateTime.now().toUtc().toIso8601String(),
      'voidedBy': _me?.email ?? 'auto-post',
    };
    if (onlyWhile == null) {
      await d.reference.update(voided);
    } else {
      await _inTransaction((tx) async {
        await onlyWhile(tx);
        tx.update(d.reference, voided);
      });
    }
    await _log('finance', 'AUTO voucher $refNo voided — $why');
    return true;
  }

  /// Cash/bank ledger account for a receipt's payment method.
  // One switch for every cash-side posting — see cashAccountNameFor.
  (String, String) _cashAccountFor(String method) =>
      (cashAccountNameFor(method), 'Cash & Bank');

  // ── Invoices & receipts ────────────────────────────────────────────────
  /// Saves the invoice document, then posts its ledger vouchers.
  ///
  /// These are TWO writes under TWO DIFFERENT PERMISSIONS, and every
  /// selling department has the first without the second: `/invoices`
  /// is gated on `invoices.create` (sales, umrah, tours, visas, hotels,
  /// ticketing, groupTickets all hold it) while `/finTxns` is gated on
  /// `isAccounts()` — department equals accounts. So a Ticketing user
  /// raising an invoice wrote the document, then hit permission-denied
  /// on the voucher, and the exception travelled up into a bare
  /// `catch (_)` in the editor that only re-armed the Save button. No
  /// message. The operator pressed Save again, a FRESH number was
  /// minted, and a SECOND invoice document appeared — while revenue,
  /// receivables, the customer statement and the P&L stayed short by
  /// the whole amount, with an invoice list that looked healthy.
  ///
  /// The document write is never rolled back — an invoice the customer
  /// has been given must not vanish. Instead the ledger outcome is
  /// REPORTED, and a failure is stamped on the document so it can be
  /// found and posted later.
  ///
  /// [paidWhenOpened] is the Paid this copy of the invoice was opened
  /// with. When Paid has changed in the database since (money applied,
  /// taken off or received), a save that would write another Paid is
  /// refused and nothing is written: an editor left open across a Take
  /// off would otherwise put the money just taken off back into Paid,
  /// and into the bank as an advance.
  Future<InvoiceSaveResult> saveInvoice(InvoiceDoc doc,
      {String? existingId, num? paidWhenOpened, InvoiceDoc? opened}) async {
    final result = await timed(
        'Save invoice',
        () => _saveInvoice(doc,
            existingId: existingId,
            paidWhenOpened: paidWhenOpened,
            opened: opened));
    if (doc.kind != 'invoice') return result;
    if (existingId != null && existingId.isNotEmpty) {
      await _entriesFollow(existingId, doc);
    }
    // The Posting Center follows the invoice as saved (owner,
    // 21 Dec): a traveller taken off here goes back to Unposted
    // there, account cleared, amount retained. Best effort — the
    // save above is never undone by this.
    return result.withBoards(await syncPostingInvoice(doc.number));
  }

  /// The other entries of the invoice [id] follow it to the department it is
  /// saved for: what was received on it, what its vendors billed for it and
  /// what we paid them.
  ///
  /// The sale, the tax and the advance follow by themselves ([_autoPost]). The
  /// rest stayed on the department the invoice had left. The statement of one
  /// service then showed the invoice without its money; and as the database
  /// holds an entry against the department of its invoice, nobody could tick,
  /// void or approve one of them any more, nor the payment it was a part of.
  ///
  /// Best effort, like the Posting Center: an entry of a closed month stays as
  /// it is, a selling desk may not write the ledger (the server does it for
  /// them, functions/invoice-ledger.js), and what did not follow here does
  /// when it is ticked against the bank's statement.
  Future<void> _entriesFollow(String id, InvoiceDoc doc) async {
    try {
      final own = await _db
          .collection('finTxns')
          .where('invoiceId', isEqualTo: id)
          .get();
      final behind = [
        for (final d in own.docs)
          if ('${d.data()['dept'] ?? ''}' != doc.dept) d,
      ];
      if (behind.isEmpty) return;
      final until = '${(await _db.doc('settings/books').get())
          .data()?['closedUntilIso'] ?? ''}';
      final batch = _db.batch();
      final moved = <String>[];
      for (final d in behind) {
        final t = FinTxn.fromMap(d.id, d.data());
        if ('${d.data()['date'] ?? ''}'.compareTo(until) < 0) continue;
        if (!t.agreesWithItsRate) continue;
        batch.update(d.reference, {'dept': doc.dept});
        moved.add(t.refNo);
      }
      if (moved.isEmpty) return;
      await batch.commit();
      await _logBestEffort('finance',
          '${moved.join(', ')} follow ${doc.number} to ${doc.dept}');
    } catch (_) {/* the invoice is saved all the same */}
  }

  // ── An invoice that goes to another account ─────────────────────────
  //
  // The sale follows the invoice at the next save (autoPost re-syncs its
  // party). The money received on it did not, so it stayed on the ledger of
  // the account the invoice left (audit 29, invoices-E1). The editor asks
  // where it belongs, and the answer is written together with the invoice.
  // The arithmetic and the words are in invoice_money_move.dart.

  /// The money received on [opened] that this save would leave behind on
  /// the account the invoice goes away from; null when the invoice stays
  /// on its account or nothing was received. Reads only.
  ///
  /// Throws a sentence when the save must not go on at all: a login that
  /// cannot write the ledger, a closed month, or an invoice somebody else
  /// changed since it was opened.
  Future<InvoiceMoney?> moneyOnMovedInvoice(
      InvoiceDoc opened, InvoiceDoc doc) async {
    if (opened.id.isEmpty || opened.kind != 'invoice') return null;
    final invoices = _db.collection('invoices');
    final raw = (await invoices.doc(opened.id).get()).data();
    if (raw == null) return null;
    final live = InvoiceDoc.fromMap(opened.id, raw);
    // Somebody else gave it away or cancelled it since it was opened: this
    // copy would take the invoice back, and its Paid with it.
    if (invoiceChangesAccount(opened, live) ||
        (live.status == 'cancelled') != (opened.status == 'cancelled')) {
      throw StateError(invoiceMovedMeanwhile(live));
    }
    // The price was corrected since this copy was opened: written over, the
    // copy would put the old price back together with the move of the
    // money. Not when this very copy sets the price the invoice has now.
    if (money2(opened.totalPkr) != money2(live.totalPkr) &&
        money2(doc.totalPkr) != money2(live.totalPkr)) {
      throw StateError(
          priceChangedMeanwhile(live.number, opened.totalPkr, live.totalPkr));
    }
    if (live.status == 'cancelled') return null;
    final me = _me;
    if (me != null &&
        me.department != Department.superAdmin &&
        !me.worksAccounts) {
      // The ledger and the accounts are closed to the selling desks. An
      // advance that still waits for Accounts is not in the ledger yet, so
      // it follows the invoice by itself; the server refuses to part the
      // sale from money that is.
      if (live.paidPkr <= 0 ||
          live.ledgerPending ||
          !surelyAnotherAccount(live, doc)) {
        return null;
      }
      throw StateError(moneyNeedsAccounts(live));
    }
    final number = live.number;
    final rcp = number.replaceFirst('INV', 'RCP');
    final txns = _db.collection('finTxns');
    final [mine, sales, advances, receipts, papers, twins] = await Future.wait([
      txns.where('invoiceId', isEqualTo: opened.id).get(),
      txns
          .where('refNo', whereIn: [number, '$number-TAX'])
          .get(),
      txns.where('refNo', isEqualTo: '$number-ADV').get(),
      txns
          .where('refNo', isGreaterThanOrEqualTo: rcp)
          .where('refNo', isLessThan: '$rcp\uf8ff')
          .get(),
      invoices.where('relatedNumber', isEqualTo: number).get(),
      invoices.where('number', isEqualTo: number).get(),
    ]);
    // The entries stamped with this invoice, and the older ones that carry
    // only its number, unless another invoice carries that number too.
    final entries = {for (final d in mine.docs) d.id: d.data()};
    if (twins.docs.where((d) => d.data()['kind'] == 'invoice').length < 2) {
      for (final d in [...sales.docs, ...advances.docs, ...receipts.docs]) {
        if ('${d.data()['invoiceId'] ?? ''}'.isEmpty) entries[d.id] = d.data();
      }
    }
    entries.removeWhere((_, e) => isOnAccount(e));
    bool stands(Map<String, dynamic> e) => e['voided'] != true;
    num amountOf(Map<String, dynamic> e) => (e['amountPkr'] as num?) ?? 0;
    // The account the invoice stands on: its sale's; an invoice that never
    // reached the ledger is on the one it was saved for.
    final sale = entries.values
        .where((e) =>
            stands(e) &&
            e['voucher'] == VoucherType.sale.name &&
            e['refNo'] == number)
        .firstOrNull;
    var from = '${sale?['partyId'] ?? ''}'.isNotEmpty
        ? '${sale!['partyId']}'
        : live.agentId.isNotEmpty
            ? live.agentId
            : await _findPartyId(name: live.customerName, phone: live.phone);
    final to = doc.agentId.isNotEmpty
        ? doc.agentId
        : await _findPartyId(name: doc.customerName, phone: doc.phone);
    // Money received while the invoice said one account and its sale stood
    // on another (a selling desk changed the agent, and the server kept the
    // sale where it was) is on the account the invoice said. When the
    // sale's account is the one the invoice goes to, or holds none of the
    // money, the money is asked about from where it stands.
    if (from != null) {
      final holds = {
        for (final e in entries.values)
          if (stands(e) &&
              e['voucher'] == VoucherType.receipt.name &&
              '${e['partyId'] ?? ''}'.isNotEmpty)
            '${e['partyId']}',
      };
      if ((from == to || !holds.contains(from)) &&
          holds.any((p) => p != to && p != from)) {
        from = holds.firstWhere((p) => p != to && p != from);
      }
    }
    if (from == null || from == to) return null;

    final rcpts = [
      for (final MapEntry(:key, :value) in entries.entries)
        if (value['voucher'] == VoucherType.receipt.name) (id: key, e: value),
    ]..sort((a, b) => '${a.e['date']}'.compareTo('${b.e['date']}'));
    final standing = [for (final r in rcpts) if (stands(r.e)) r];
    final here = [
      for (final r in standing)
        if (r.e['partyId'] == from) r,
    ];
    final paidByLedger = money2(standing.fold(0, (a, r) => a + amountOf(r.e)));
    // Money put on the invoice with Excess Amount is a note on a voucher of
    // the account, not an entry of the invoice. It is looked for whenever
    // the invoice changes hands: Paid typed down by hand, or an advance the
    // live version posted for it, hide it behind the receipts.
    final allocated = <InvoiceAllocated>[];
    final allocatedDates = <String>[];
    final all = await txns.where('partyId', isEqualTo: from).get();
    for (final d in all.docs) {
      if (!stands(d.data())) continue;
      final t = FinTxn.fromMap(d.id, d.data());
      final here = t.invoiceAllocations
          .where((a) => a.invoiceNumber == number)
          .fold<num>(0, (a, x) => a + x.amountPkr);
      if (here <= 0) continue;
      allocated.add(InvoiceAllocated(
          entryId: d.id,
          number: t.refNo.isEmpty ? 'a voucher' : t.refNo,
          amountPkr: money2(here)));
      allocatedDates.add('${d.data()['date'] ?? ''}');
    }
    final putThere = money2(allocated.fold<num>(0, (a, x) => a + x.amountPkr));
    // An advance entry that may count the applied money a second time (the
    // live version posted one at the save after Apply) would go along as
    // the agent's own money, or stay behind as money on account that was
    // never received. Taken off first, the next save puts the entry right.
    final held = ownMoneyOf(number, [
      for (final r in rcpts) FinTxn.fromMap(r.id, r.e),
    ]);
    if (advanceStep(
            paidPkr: live.paidPkr,
            receiptsPkr: held.receiptsPkr,
            appliedPkr: putThere,
            liveAdvancePkr: held.advancePkr)
        .keep) {
      throw StateError(
          advanceMayCountTwice(number, held.advancePkr, putThere));
    }
    // Money of this invoice that was left on the account it goes back to
    // waits there for Excess Amount. Typed into Paid it would be posted as
    // an advance, a second time.
    final waiting = money2(receipts.docs
        .map((d) => d.data())
        .where((e) =>
            stands(e) && e['offInvoice'] == number && e['partyId'] == to)
        .fold<num>(0, (a, e) => a + amountOf(e)));
    if (waiting > 0 && money2(doc.paidPkr) > money2(live.paidPkr)) {
      throw StateError(moneyWaitsThere(number, doc.customerName.trim(),
          waiting, doc.paidPkr, live.paidPkr));
    }
    if (here.isEmpty && allocated.isEmpty) return null;

    // There is money to ask about, so Paid in the editor must be the Paid
    // of the invoice as it stands.
    if (money2(opened.paidPkr) != money2(live.paidPkr)) {
      throw StateError(
          paidChangedMeanwhile(number, opened.paidPkr, live.paidPkr));
    }
    final books = await _db.doc('settings/books').get();
    final closed = _closedMonth(books.data(), [
      '${raw['createdAt'] ?? ''}',
      for (final r in here) '${r.e['date'] ?? ''}',
      ...allocatedDates,
    ]);
    if (closed != null) {
      throw StateError(moneyMonthClosed(closed, number,
          money2(here.fold<num>(putThere, (a, r) => a + amountOf(r.e)))));
    }

    final paperOf = {
      for (final d in papers.docs)
        if (d.data()['kind'] == 'receipt')
          '${d.data()['number']}': InvoiceDoc.fromMap(d.id, d.data()),
    };
    // A receipt from before papers named their invoice is found by number.
    await Future.wait([
      for (final r in here)
        if (r.e['refNo'] != '$number-ADV' &&
            !paperOf.containsKey('${r.e['refNo']}'))
          invoices.doc('${r.e['refNo']}').get().then((d) {
            final data = d.data();
            if (data != null) {
              paperOf['${r.e['refNo']}'] = InvoiceDoc.fromMap(d.id, data);
            }
          }),
    ]);
    Future<Party> party(String? id, InvoiceDoc of) async {
      final data = id == null
          ? null
          : (await _db.collection('parties').doc(id).get()).data();
      return data != null
          ? Party.fromMap(id!, data)
          : Party(
              id: id ?? '',
              name: of.customerName.trim(),
              type: of.isB2b ? 'agent' : 'customer',
              phone: of.phone.trim(),
              email: of.email.trim());
    }

    final (fromParty, toParty) =
        await (party(from, live), party(to, doc)).wait;
    final voided = rcpts
        .where((r) => !stands(r.e))
        .fold<num>(0, (a, r) => a + amountOf(r.e));
    final uncounted = money2(live.paidPkr - paidByLedger - putThere);
    final fxd = {
      for (final e in entries.values)
        if (stands(e) && '${e['refNo'] ?? ''}'.startsWith('FXD-'))
          '${e['refNo']}'.substring(4),
    };
    return InvoiceMoney(
      before: live,
      from: fromParty,
      to: toParty,
      receipts: [
        for (final r in here)
          InvoiceReceived(
            entryId: r.id,
            number: '${r.e['refNo'] ?? ''}',
            amountPkr: money2(amountOf(r.e)),
            date: DateTime.tryParse('${r.e['date'] ?? ''}'),
            method: paperOf['${r.e['refNo']}']?.paymentMethod ?? '',
            waiting: r.e['approved'] == false,
            advance: r.e['refNo'] == '$number-ADV',
            group: paperOf['${r.e['refNo']}']?.receiptGroup ?? '',
            paperId: paperOf['${r.e['refNo']}']?.id ?? '',
          ),
      ],
      allocated: allocated,
      elsewherePkr: money2(standing
          .where((r) => r.e['partyId'] != from)
          .fold<num>(0, (a, r) => a + amountOf(r.e))),
      voidedPkr: uncounted <= 0
          ? 0
          : uncounted < voided
              ? uncounted
              : money2(voided),
      saleEntries: [
        for (final MapEntry(:key, :value) in entries.entries)
          if (stands(value) &&
              value['partyId'] == from &&
              (value['refNo'] == number || value['refNo'] == '$number-TAX') &&
              value['voucher'] != VoucherType.receipt.name &&
              FinTxn.fromMap(key, value).agreesWithItsRate)
            key,
      ],
      fxSettled: [
        for (final r in here)
          if (fxd.contains('${r.e['refNo']}')) '${r.e['refNo']}',
      ],
      accountNumbers: {
        for (final d in receipts.docs)
          if (isOnAccount(d.data())) '${d.data()['refNo']}',
      },
    );
  }

  /// [moneyOnMovedInvoice] for a save that was sent for approval: there is
  /// no opened copy, the invoice is taken as it stands.
  Future<InvoiceMoney?> moneyOnStoredInvoice(String id, InvoiceDoc doc) async {
    final raw = (await _db.collection('invoices').doc(id).get()).data();
    return raw == null
        ? null
        : moneyOnMovedInvoice(InvoiceDoc.fromMap(id, raw), doc);
  }

  /// The first closed month among [dates] in words, or null. The same
  /// comparison the database makes (firestore.rules, booksOpen).
  String? _closedMonth(Map<String, dynamic>? books, Iterable<String> dates) {
    final until = '${books?['closedUntilIso'] ?? ''}';
    if (until.isEmpty) return null;
    for (final d in dates) {
      final at = d.compareTo(until) < 0 ? DateTime.tryParse(d) : null;
      if (at != null) return monthName(monthKey(at));
    }
    return null;
  }

  /// [saveInvoice] for an invoice that goes to another account with money
  /// received on it. [doc] is the invoice as it is saved after [answer]
  /// ([InvoiceMoney.invoiceAfter]). The invoice, its sale, the receipts,
  /// their papers and the line that says who did it are ONE commit:
  /// refused, or failed half-way, nothing has changed.
  ///
  /// [paidWhenOpened] and [opened] are the Paid and the copy the invoice was
  /// opened with, when the caller has them, as [saveInvoice] takes them: a
  /// copy read before the price was corrected, the invoice given to another
  /// account or its Paid changed is refused inside the commit instead of
  /// putting the old figures back ([_checkCopyStands]).
  Future<InvoiceSaveResult> saveInvoiceWithMoney(InvoiceDoc doc,
      {required InvoiceMoney money,
      required InvoiceMoneyAnswer answer,
      num? paidWhenOpened,
      InvoiceDoc? opened}) async {
    final result = await timed(
        'Save invoice',
        () => _saveInvoice(doc,
            existingId: money.before.id,
            write: () => _writeWithMoney(doc, money, answer,
                paidWhenOpened: paidWhenOpened, opened: opened)));
    // In the commit an entry keeps the department the invoice had before it,
    // as the rules ask for.
    await _entriesFollow(money.before.id, doc);
    // Filed under the sub-heads in the commit already; the server looks
    // for anything still on the general account, as after every new post.
    unawaited(syncPartyAccounts());
    return result.withBoards(await syncPostingInvoice(doc.number));
  }

  Future<void> _writeWithMoney(
      InvoiceDoc doc, InvoiceMoney money, InvoiceMoneyAnswer answer,
      {num? paidWhenOpened, InvoiceDoc? opened}) async {
    final moves = answer == InvoiceMoneyAnswer.move;
    final number = money.number;
    final cannot = moves ? money.cannotMove : money.cannotLeave;
    if (cannot.isNotEmpty) throw StateError('$cannot Nothing was saved.');
    final head = subHeadIdOf(money.to);
    final headRef = _db.collection('finAccounts').doc(head);
    final invoices = _db.collection('invoices');
    final txns = _db.collection('finTxns');
    final parties = _db.collection('parties');
    // A name nobody saved yet gets its account in the same commit.
    final to =
        money.to.id.isEmpty ? parties.doc() : parties.doc(money.to.id);
    final me = _me;
    try {
      await _inTransaction((tx) async {
        final [inv, books, sub, ...held] = await Future.wait([
          tx.get(invoices.doc(money.before.id)),
          tx.get(_db.doc('settings/books')),
          tx.get(headRef),
          for (final id in money.saleEntries) tx.get(txns.doc(id)),
          for (final r in money.receipts) tx.get(txns.doc(r.entryId)),
          for (final a in money.allocated) tx.get(txns.doc(a.entryId)),
          for (final r in money.receipts)
            if (r.paperId.isNotEmpty) tx.get(invoices.doc(r.paperId)),
        ]);
        final now = {for (final d in held) d.reference.path: d.data()};
        // Everything has to stand as it stood when the question was asked.
        final raw = inv.data();
        // Unless it stands exactly as the first turn of this very step wrote
        // it: the answer to that turn was lost and the library runs the body
        // again. The sale and the money went in the same commit, so it is
        // done, and the save goes on to the advance.
        if (raw != null && sameRecord(raw, doc.toMap())) return;
        final live =
            raw == null ? null : InvoiceDoc.fromMap(money.before.id, raw);
        if (live == null ||
            live.status == 'cancelled' ||
            invoiceChangesAccount(money.before, live)) {
          throw StateError(live == null
              ? '$number no longer exists. Nothing was saved.'
              : invoiceMovedMeanwhile(live));
        }
        if (money2(live.paidPkr) != money2(money.before.paidPkr)) {
          throw StateError(paidChangedMeanwhile(
              number, money.before.paidPkr, live.paidPkr));
        }
        // The copy as it was opened, and the Paid it was opened with, where
        // the caller has them: read before the price was corrected, the
        // invoice given to another account or Paid changed, the copy would
        // put the old figures back, as it would in a save without a money
        // question.
        _checkCopyStands(live, doc, paidWhenOpened, opened: opened);
        // The invoice's own entries may not have become money on account;
        // a voucher applied with Excess Amount may well be one (money an
        // earlier invoice left on the account).
        Map<String, dynamic> entry(String id, {bool applied = false}) {
          final e = now[txns.doc(id).path];
          if (e == null ||
              e['voided'] == true ||
              e['partyId'] != money.from.id ||
              (!applied && isOnAccount(e))) {
            throw StateError(moneyChangedMeanwhile(number));
          }
          return e;
        }

        for (final r in money.receipts) {
          if (money2((entry(r.entryId)['amountPkr'] as num?) ?? 0) !=
              r.amountPkr) {
            throw StateError(moneyChangedMeanwhile(number));
          }
        }
        // What each applied voucher still names for this invoice has to be
        // what the question showed: taken off and put back by another desk,
        // with other money of the same amount, Paid alone would not tell.
        for (final a in money.allocated) {
          final t = FinTxn.fromMap(a.entryId, entry(a.entryId, applied: true));
          if (appliedTotalPkr(appliedToInvoice(number, [t])) != a.amountPkr) {
            throw StateError(moneyChangedMeanwhile(number));
          }
        }
        final closed = _closedMonth(books.data(), [
          for (final id in [
            ...money.saleEntries,
            for (final r in money.receipts) r.entryId,
          ])
            '${entry(id)['date'] ?? ''}',
          for (final a in money.allocated)
            '${entry(a.entryId, applied: true)['date'] ?? ''}',
        ]);
        if (closed != null) {
          throw StateError(moneyMonthClosed(closed, number, money.totalPkr));
        }
        // The rules compare an entry's department with the invoice as it
        // stands before this commit.
        Map<String, Object?> onNewAccount(Map<String, dynamic> e) => {
              'partyId': to.id,
              for (final side in ['debitAccountId', 'creditAccountId'])
                if (isReceivableControl('${e[side]}')) side: head,
              if ('${e['invoiceId'] ?? ''}'.isNotEmpty &&
                  e['dept'] != raw!['dept'])
                'dept': raw['dept'],
            };

        // A sub-head of the chart that nothing was filed under yet.
        final seed = sub.exists ? null : kDefaultAccounts[head];
        if (seed != null) tx.set(headRef, seed.toMap());
        if (money.to.id.isEmpty) tx.set(to, money.to.toMap());
        tx.set(invoices.doc(money.before.id), doc.toMap());
        for (final id in money.saleEntries) {
          final e = entry(id);
          tx.update(txns.doc(id), {
            ...onNewAccount(e),
            'description': withAccountName('${e['description'] ?? ''}',
                invoiceNumber: number,
                oldName: live.customerName,
                newName: doc.customerName,
                whole: true),
          });
        }
        for (final r in money.receipts) {
          final e = entry(r.entryId);
          final words = '${e['description'] ?? ''}';
          final paper =
              r.paperId.isEmpty ? null : now[invoices.doc(r.paperId).path];
          if (moves) {
            tx.update(txns.doc(r.entryId), {
              ...onNewAccount(e),
              'description': withAccountName(words,
                  invoiceNumber: number,
                  oldName: live.customerName,
                  newName: doc.customerName,
                  whole: r.advance),
            });
            if (paper != null) {
              tx.update(invoices.doc(r.paperId), paperOfAccount(doc));
            }
          } else {
            tx.update(txns.doc(r.entryId), {
              'invoiceId': '',
              'offInvoice': number,
              'description': onAccountWords(words, number),
              // An advance has only the invoice's own number, and the next
              // advance on the invoice needs that.
              if (r.advance)
                'refNo': onAccountNumber(number, money.accountNumbers),
            });
            if (paper != null) {
              tx.update(
                  invoices.doc(r.paperId),
                  paperOnAccount(InvoiceDoc.fromMap(r.paperId, paper), number,
                      r.amountPkr));
            }
          }
        }
        for (final a in money.allocated) {
          final t = FinTxn.fromMap(a.entryId, entry(a.entryId, applied: true));
          tx.update(txns.doc(a.entryId), {
            'invoiceAllocations': [
              for (final x in t.invoiceAllocations)
                if (x.invoiceNumber != number)
                  {
                    'invoiceNumber': x.invoiceNumber,
                    'amountPkr': money2(x.amountPkr),
                  },
            ],
          });
        }
        if (me != null) {
          tx.set(
              _db.collection('activity').doc(),
              ActivityEntry(
                byEmail: me.email,
                dept: me.department.id,
                action: 'finance',
                summary: money.done(answer),
                field: 'account',
                previousValue: money.from.name,
                newValue: moves
                    ? money.to.name
                    : 'money on account of ${money.from.name}',
              ).toMap());
        }
      });
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      throw StateError('The ledger did not accept this change for your '
          'login. Nothing was saved. Ask the Accounts manager to change the '
          'account of $number.');
    }
    // It is written. The same line on the invoice and on each receipt.
    final change = moves
        ? (field: 'Account', from: money.from.name, to: money.to.name)
        : (field: 'Invoice', from: number, to: 'money on account');
    for (final (id, no, kind) in [
      (money.before.id, number, 'invoice'),
      for (final r in money.receipts)
        if (r.paperId.isNotEmpty) (r.paperId, r.number, 'receipt'),
    ]) {
      unawaited(addRecordHistory(
          recordId: id,
          number: no,
          kind: kind,
          action: moves ? 'money moved' : 'money left on account',
          changes: [if (kind == 'receipt') change],
          note: money.done(answer)));
    }
  }

  /// A transaction whose body may refuse in words. An error thrown in the
  /// body undoes the transaction, but on the web it comes back without its
  /// type and its words ("Dart exception thrown from converted Future"),
  /// so it is thrown again here as it was.
  Future<T> _inTransaction<T>(Future<T> Function(Transaction tx) body) async {
    (Object, StackTrace)? thrown;
    try {
      return await _db.runTransaction((tx) async {
        thrown = null;
        try {
          return await body(tx);
        } catch (e, at) {
          thrown = (e, at);
          rethrow;
        }
      });
    } catch (_) {
      if (thrown case (final e, final at)) Error.throwWithStackTrace(e, at);
      rethrow;
    }
  }

  /// A slow action, for the company-wide speed report. Best effort.
  Future<void> logSlow(String summary) =>
      _log('slow', summary).catchError((_) {});

  /// [write] writes an existing invoice in another way than setting its
  /// document ([saveInvoiceWithMoney]). [opened] is the invoice as the copy
  /// being saved was opened, when the caller has it: a copy opened on another
  /// price or account than the invoice has now is refused ([_checkCopy]).
  Future<InvoiceSaveResult> _saveInvoice(InvoiceDoc doc,
      {String? existingId,
      num? paidWhenOpened,
      InvoiceDoc? opened,
      Future<void> Function()? write}) async {
    final col = _db.collection('invoices');
    final isNew = existingId == null || existingId.isEmpty;
    // What it was, for the record's history, the advance it had and the
    // account its applied money came from.
    InvoiceDoc? before;
    final String id;
    if (!isNew) {
      id = existingId;
      before = await _beforeSave(
          () => col.doc(id).get().then((old) =>
              old.exists ? InvoiceDoc.fromMap(id, old.data()!) : null),
          '${doc.number} could not be read and written');
      if (write != null) {
        await write();
      } else {
        // Whoever saves without having asked must not part an invoice from
        // the money received on it.
        final was = before;
        final stays = was != null && moneyMayStay(was, doc)
            ? await _beforeSave(() => moneyOnMovedInvoice(was, doc),
                'the money received on ${doc.number} could not be read')
            : null;
        if (stays != null) throw StateError(stays.unanswered);
        before =
            await _writeOver(id, doc, paidWhenOpened, was: was, opened: opened);
      }
      if (before != null) {
        unawaited(addRecordHistory(
            recordId: id,
            number: doc.number,
            kind: doc.kind,
            action: 'edited',
            changes: invoiceChanges(before, doc)));
      }
    } else {
      id = (await col.add(doc.toMap())).id;
      unawaited(addRecordHistory(
          recordId: id,
          number: doc.number,
          kind: doc.kind,
          action: 'created',
          note: 'Created for ${doc.customerName}, Rs ${money(doc.totalPkr)}'));
    }
    // Paid moved while the copy was open, to the very figure typed here:
    // this save pressed again after a lost answer, or other money of the
    // same amount that another desk put on the invoice. The two look alike,
    // so the save is not refused, and it is said with the result.
    final once = write == null &&
            paidWhenOpened != null &&
            before != null &&
            money2(before.paidPkr) != money2(paidWhenOpened) &&
            money2(doc.paidPkr) != money2(paidWhenOpened)
        ? paidCountedOnceText(doc.number, before.paidPkr, paidWhenOpened)
        : '';
    String andOnce(String why) =>
        [why, once].where((s) => s.isNotEmpty).join(' ');
    String? serverWhy;
    // An invoice in SAR or USD is posted by the server, which checks
    // its rate against the daily rate and keeps the amount and rate
    // on the ledger entry.
    if (doc.kind == 'invoice' && doc.isForeign) {
      final refused = await postInvoiceSaleOnServer(id);
      await _announceInvoice(doc).catchError((_) {});
      if (refused == null) {
        return InvoiceSaveResult(id: id, ledgerPosted: true, reason: once);
      }
      final why = 'The invoice is saved. $refused';
      await _flagLedger(id, pending: true, error: why);
      return InvoiceSaveResult(
          id: id, ledgerPosted: false, reason: andOnce(why));
    }
    try {
      await _postInvoiceLedger(doc, invoiceId: id, was: before, isNew: isNew);
    } on _InvoiceGone {
      // The CEO deleted it in the second between the document and its
      // entries: the sale used to come back into the ledger by itself.
      throw StateError(
          'The invoice was deleted in the meantime. Nothing was saved.');
    } on AdvanceNotChanged catch (e) {
      // The sale is in the ledger; its advance or its tax is not what the
      // invoice says, and why is said on the screen and kept on the
      // invoice.
      await _flagLedger(id, pending: true, error: e.message);
      await _announceInvoice(doc).catchError((_) {});
      return InvoiceSaveResult(
          id: id, ledgerPosted: true, reason: andOnce(e.message));
    } catch (e) {
      // A Sales login cannot write vouchers itself: the server posts
      // the sale for it, so a confirmed invoice is in the customer
      // ledger at once (owner decision 2026-12-14).
      if (e.toString().contains('permission-denied')) {
        final refused = await postInvoiceSaleOnServer(id);
        if (refused == null) {
          await _announceInvoice(doc).catchError((_) {});
          return InvoiceSaveResult(id: id, ledgerPosted: true);
        }
        // The server's own reason (a number already in use, a voided
        // entry) is the one the user needs.
        serverWhy = 'The invoice is saved. $refused';
      }
      final why = serverWhy ?? _deniedLedgerReason(e);
      // Best-effort flag; never let stamping the failure become a
      // second failure that hides the first.
      await _flagLedger(id, pending: true, error: why);
      await _announceInvoice(doc).catchError((_) {});
      return InvoiceSaveResult(
          id: id, ledgerPosted: false, reason: andOnce(why));
    }
    // Posted (or nothing to post) — clear any earlier failure flag,
    // and announce, side by side: neither waits on the other.
    await Future.wait([
      _flagLedger(id, pending: false, error: ''),
      _announceInvoice(doc).catchError((_) {}),
    ]);
    return InvoiceSaveResult(id: id, ledgerPosted: true, reason: once);
  }

  /// Stamps how the ledger went on the invoice [id]. Best effort, and only
  /// on an invoice that is there: written with merge, the flags of an
  /// invoice deleted in the meantime made a nameless document among the
  /// invoices.
  Future<void> _flagLedger(String id,
          {required bool pending, required String error}) =>
      _db.collection('invoices').doc(id).update({
        'ledgerPending': pending,
        'ledgerError': error,
      }).catchError((_) {});

  /// Writes [doc] over the invoice [id], and answers with the invoice as it
  /// was; null when there was none.
  ///
  /// Read, checked and written in one step. Money taken off, applied or
  /// received in between changes the invoice, and then all three are done
  /// again: written over in three steps, that change was lost and its money
  /// came back as an advance. An invoice that cannot be read is not
  /// written either.
  ///
  /// [was] is the invoice as this save first read it, when the money on it
  /// was looked at; [opened] the copy as it was opened ([_checkCopy]).
  Future<InvoiceDoc?> _writeOver(String id, InvoiceDoc doc, num? paidWhenOpened,
      {InvoiceDoc? was, InvoiceDoc? opened}) async {
    final ref = _db.collection('invoices').doc(id);
    return _beforeSave(
        () => _inTransaction((tx) async {
              final snap = await tx.get(ref);
              // Deleted while this copy was open, or in the second the save
              // takes: written all the same, the invoice, its sale and its
              // advance came back without a word.
              if (!snap.exists) {
                throw StateError(
                    'The invoice was deleted in the meantime. Nothing was '
                    'saved.');
              }
              final now = InvoiceDoc.fromMap(id, snap.data()!);
              // Given to another account since the money on it was looked
              // at, in the same second: this copy would take it back, and
              // the advance with it. Not when it stands on the very account
              // this copy saves it for (the first turn's own write, read
              // back after a lost answer).
              if (was != null &&
                  now.kind == 'invoice' &&
                  invoiceChangesAccount(was, now) &&
                  invoiceChangesAccount(doc, now)) {
                throw StateError(invoiceMovedMeanwhile(now));
              }
              await _checkCopy(now, doc, paidWhenOpened, opened: opened);
              tx.set(ref, doc.toMap());
              return now;
            }),
        '${doc.number} could not be read and written');
  }

  /// What a save has to know before it writes. Where the database does not
  /// answer [ask], [what] says so in words and nothing is saved. A denial
  /// is told as one; anything else is the connection.
  Future<T> _beforeSave<T>(Future<T> Function() ask, String what) async {
    try {
      return await ask();
    } on Exception catch (e) {
      if (e.toString().contains('permission-denied')) rethrow;
      throw StateError(
          'Nothing was saved: $what just now. Try again in a minute.');
    }
  }

  /// Refuses a copy of an invoice that may not be written over it as it
  /// stands [now]: read before the invoice was cancelled or its Paid
  /// changed, with a Paid that may not be typed, or with another account
  /// while money is applied. With [opened], the copy as it was opened, also
  /// one read before the price was corrected or the invoice was given to
  /// another account: written over, it would put the old price or the old
  /// account back. Nothing has been written when this throws.
  Future<void> _checkCopy(InvoiceDoc now, InvoiceDoc doc, num? paidWhenOpened,
      {InvoiceDoc? opened}) async {
    _checkCopyStands(now, doc, paidWhenOpened, opened: opened);
    final stands = money2(now.paidPkr);
    final next = money2(doc.paidPkr);
    if (doc.kind != 'invoice') return;
    // An invoice without a saved agent belongs to whoever has its phone or
    // its name. Applied money is looked for whenever the invoice changes
    // hands, whatever Paid says: typed down by hand, Paid hid it.
    final moves = now.agentId != doc.agentId ||
        doc.agentId.isEmpty &&
            (now.phone != doc.phone ||
                now.customerName != doc.customerName ||
                now.agencyName != doc.agencyName);
    if (next == stands && !moves) return;
    final List<AppliedMoney> applied;
    final OwnMoney own;
    try {
      applied = (await _readApplied(now)).lines;
      if (applied.isEmpty) return;
      if (moves) {
        // The save finds this money by the account it is on. An invoice
        // moved away from that account would lose it, and the save after
        // this one would post it as an advance.
        final accounts = doc.agentId.isNotEmpty
            ? {doc.agentId}
            : await _accountsOf([doc]);
        final left = [
          for (final a in applied)
            if (!accounts.contains(a.txn.partyId)) a,
        ];
        if (left.isNotEmpty) {
          throw StateError(accountLockText(doc.number, left));
        }
      }
      if (next == stands) return;
      own = (await _readOwnMoney(now.number)).own;
    } on Exception catch (e) {
      // This login cannot read the ledger: saved as before, and the check
      // above still stops a copy read before Paid changed.
      if (e.toString().contains('permission-denied')) return;
      throw StateError('Nothing was saved: the money applied to '
          '${doc.number} with Excess Amount could not be checked just now. '
          'Try again in a minute.');
    }
    final error = typedPaidError(now, next, applied: applied, own: own);
    if (error != null) throw StateError(error);
  }

  /// The part of [_checkCopy] that reads nothing, so a save with a money
  /// question runs it inside its commit too ([_writeWithMoney]): the copy
  /// is not written over an invoice cancelled meanwhile, nor, with [opened]
  /// (the copy as it was opened), over one whose price was corrected or
  /// that was given to another account since, nor with a Paid that may not
  /// be typed while Paid changed since [paidWhenOpened]. Nothing has been
  /// written when this throws.
  void _checkCopyStands(InvoiceDoc now, InvoiceDoc doc, num? paidWhenOpened,
      {InvoiceDoc? opened}) {
    if (now.status == 'cancelled' && doc.status != 'cancelled') {
      throw StateError(cancelledMeanwhileText(doc.number));
    }
    if (opened != null && now.kind == 'invoice') {
      if (money2(opened.totalPkr) != money2(now.totalPkr) &&
          money2(doc.totalPkr) != money2(now.totalPkr)) {
        throw StateError(
            priceChangedMeanwhile(doc.number, opened.totalPkr, now.totalPkr));
      }
      if (invoiceChangesAccount(opened, now) &&
          invoiceChangesAccount(doc, now)) {
        throw StateError(invoiceMovedMeanwhile(now));
      }
    }
    final stands = money2(now.paidPkr);
    final next = money2(doc.paidPkr);
    if (paidWhenOpened != null &&
        money2(paidWhenOpened) != stands &&
        next != stands) {
      throw StateError(paidChangedText(doc.number, paidWhenOpened, stands));
    }
  }

  /// Plain words for a ledger write the rules refused, so the operator
  /// is told what to do rather than shown a Firebase exception.
  String _deniedLedgerReason(Object e) {
    if (e.toString().contains('permission-denied')) {
      return 'Your account can raise invoices but cannot post to the '
          'ledger — only the Accounts department can. The invoice '
          'is saved; ask Accounts to post it.';
    }
    // A voided voucher is not a fault, it is a decision somebody made —
    // and it means further saves will never post this invoice. Said in
    // its own words rather than as "did not post: Bad state: …".
    if (e is StateError) return 'The invoice is saved. ${e.message}';
    // The database's own text ("[cloud_firestore/unavailable] The service
    // is currently unavailable.") never reaches a window; it goes to the
    // log, where whoever looks into it reads it.
    unawaited(_logBestEffort('finance', 'Ledger entries did not post: $e'));
    return 'The invoice is saved, but its ledger entries did not post: the '
        'database did not answer just now. Save it again in a minute; what '
        'is posted is not posted twice.';
  }

  // ── The Wave 12 tax-split migration ─────────────────────────────────
  //
  // Invoices raised before the split still carry one sale voucher at
  // the full total and no tax voucher. Two ledger shapes at once is
  // worse than either, so there is a migration — with a dry run first,
  // because this moves money between accounts on documents that have
  // already been read and reported on.
  //
  // Nothing here deletes. The repair is to call the ordinary posting
  // path again: autoPost dedupes on (refNo, voucher), so it re-syncs
  // the sale voucher down to revenue and adds the -TAX journal. Running
  // it twice finds everything already correct and writes nothing.

  /// Reads the ledger and works out what the migration would do.
  /// Writes nothing.
  ///
  /// This reads every invoice and every live voucher, which is a real
  /// cost on a quota that has been exhausted before. It is deliberate:
  /// the question "which invoices still post tax as revenue" cannot be
  /// answered from an index, and this runs only when a person presses
  /// a button, twice in the life of the business — once to look, once
  /// to fix.
  Future<TaxSplitPlan> planTaxSplitMigration() async {
    final invoices = await _db.collection('invoices').get();
    final txns = await _db
        .collection('finTxns')
        .where('voided', isEqualTo: false)
        .get();

    final postedSale = <String, num>{};
    final hasTax = <String>{};
    for (final d in txns.docs) {
      final m = d.data();
      final ref = m['refNo'] as String? ?? '';
      if (ref.isEmpty) continue;
      if (m['voucher'] == VoucherType.sale.name) {
        postedSale[ref] = (m['amountPkr'] as num? ?? 0);
      } else if (ref.endsWith('-TAX')) {
        hasTax.add(ref.substring(0, ref.length - 4));
      }
    }
    return planTaxSplit(
      invoices.docs.map((d) => InvoiceDoc.fromMap(d.id, d.data())),
      postedSalePkr: postedSale,
      hasTaxVoucher: hasTax,
    );
  }

  /// Applies a plan produced by [planTaxSplitMigration].
  ///
  /// Re-reads each invoice rather than trusting the plan's copy, so a
  /// document edited between the dry run and the Apply is posted as it
  /// now stands and not as it was when somebody last looked at it.
  /// Returns the numbers that failed, with the reason, rather than
  /// aborting the whole run on the first one.
  Future<List<({String number, String error})>> applyTaxSplitMigration(
      TaxSplitPlan plan) async {
    final failures = <({String number, String error})>[];
    var done = 0;
    for (final step in plan.steps) {
      try {
        final snap =
            await _db.collection('invoices').doc(step.invoiceId).get();
        final data = snap.data();
        if (data == null) {
          failures.add((number: step.number,
              error: 'the invoice no longer exists'));
          continue;
        }
        await _postInvoiceLedger(InvoiceDoc.fromMap(snap.id, data),
            invoiceId: snap.id);
        done++;
      } catch (e) {
        failures.add((number: step.number, error: '$e'));
      }
    }
    await _log(
        'finance',
        'Tax-split migration: $done of ${plan.count} invoice'
        '${plan.count == 1 ? '' : 's'} re-posted, PKR '
        '${plan.revenueMovedPkr} moved from Sales to Taxes Payable'
        '${failures.isEmpty ? '' : ', ${failures.length} failed'}');
    return failures;
  }

  /// What an invoice's own entries hold in the ledger ([ownMoneyOf]): how
  /// much of it has been settled by its numbered RECEIPTS, as opposed to
  /// the advance handed over when it was raised, and what its live advance
  /// entry stands at. With it, the account that entry was put in; '' when
  /// there is none.
  ///
  /// markInvoicePaid mints a receipt document numbered by swapping INV
  /// for RCP in the invoice's own number, and posts a receipt voucher
  /// under that reference. Voided vouchers are excluded: a receipt
  /// somebody reversed did not settle anything.
  ///
  /// Throws when they cannot be read. Receipts that were not read used to
  /// count as nothing, and then their money was posted as an advance.
  Future<({OwnMoney own, String advanceAccountId})> _readOwnMoney(
      String invoiceNumber) async {
    final col = _db.collection('finTxns');
    // Instalment receipts (recordInvoicePayment) post under
    // `<RCP>-P<paid-so-far>` references. They are settled cash in
    // exactly the same sense — without counting them here, the
    // next invoice save would read paidPkr as an advance and post
    // the instalments a SECOND time under -ADV. The range runs on
    // refNo alone (single-field index, no composite to deploy);
    // the voucher kind is checked in Dart.
    final prefix = instalmentRefPrefix(invoiceNumber);
    final found = await Future.wait([
      col
          .where('refNo', isEqualTo: invoiceNumber.replaceFirst('INV', 'RCP'))
          .where('voucher', isEqualTo: VoucherType.receipt.name)
          .get(),
      col
          .where('refNo', isGreaterThanOrEqualTo: prefix)
          .where('refNo', isLessThan: '$prefix\uf8ff')
          .get(),
      col
          .where('refNo', isEqualTo: '$invoiceNumber-ADV')
          .where('voucher', isEqualTo: VoucherType.receipt.name)
          .get(),
    ]);
    final entries = [
      for (final s in found)
        for (final d in s.docs) FinTxn.fromMap(d.id, d.data()),
    ];
    return (
      own: ownMoneyOf(invoiceNumber, entries),
      advanceAccountId: entries
              .where((t) => t.refNo == '$invoiceNumber-ADV' && !t.voided)
              .firstOrNull
              ?.debitAccountId ??
          '',
    );
  }

  /// [_readOwnMoney] without the account; null when it could not be read.
  Future<OwnMoney?> _ownMoney(String invoiceNumber) async {
    try {
      return (await _readOwnMoney(invoiceNumber)).own;
    } catch (_) {
      return null;
    }
  }

  /// The ledger accounts money applied to these copies of an invoice can
  /// have come from: every account the invoice may belong to, by its
  /// agent account, its phone and its names. The Excess Amount window
  /// picks one of them by one rule ([partyForInvoice]), the sale is
  /// posted to one by another ([_invoicePartyId]); both are in here.
  ///
  /// Reads only: unlike [partyIdFor] it never creates an account. And no
  /// limit: a common name can belong to many accounts, and the one left
  /// out would be the one the money came from. A key that comes to
  /// nothing is not asked for; it would match every account without one.
  Future<Set<String>> _accountsOf(Iterable<InvoiceDoc> copies,
      {String? resolved}) async {
    final ids = <String>{
      if (resolved != null && resolved.isNotEmpty) resolved,
      for (final d in copies)
        if (d.agentId.isNotEmpty) d.agentId,
    };
    final phones = {for (final d in copies) Party.normalisePhone(d.phone)};
    final names = {
      for (final d in copies) ...[
        Party.normaliseName(d.customerName),
        Party.normaliseName(d.agencyName),
      ],
    };
    final parties = _db.collection('parties');
    final found = await Future.wait([
      for (final k in phones)
        if (k.isNotEmpty) parties.where('phoneKey', isEqualTo: k).get(),
      for (final k in names)
        if (k.isNotEmpty) parties.where('nameKey', isEqualTo: k).get(),
    ]);
    for (final s in found) {
      ids.addAll(s.docs.map((d) => d.id));
    }
    return ids;
  }

  /// The money applied to [doc] with Excess Amount, read from the
  /// ledger, not from the invoice; null when it could not be read.
  ///
  /// The vouchers are asked for account by account, because an
  /// allocation carries the invoice's number and no query can look
  /// inside it. [was] is the invoice as it stood before this save, whose
  /// account may be another one; and where a screen has the whole ledger
  /// loaded, a voucher it shows applied to this invoice is read again by
  /// its id, whatever account it is on.
  Future<({num totalPkr, List<AppliedMoney> lines})?> excessAppliedTo(
      InvoiceDoc doc,
      {String? partyId,
      InvoiceDoc? was}) async {
    try {
      return await _readApplied(doc, partyId: partyId, was: was);
    } catch (_) {
      return null;
    }
  }

  /// [excessAppliedTo], for a caller that tells a login without the ledger
  /// from a read that failed: it throws instead.
  Future<({num totalPkr, List<AppliedMoney> lines})> _readApplied(
      InvoiceDoc doc,
      {String? partyId,
      InvoiceDoc? was}) async {
    final col = _db.collection('finTxns');
    final accounts = await _accountsOf([doc, ?was], resolved: partyId);
    final byAccount = await Future.wait([
      for (final id in accounts) col.where('partyId', isEqualTo: id).get(),
    ]);
    final vouchers = <String, FinTxn>{
      for (final s in byAccount)
        for (final d in s.docs)
          if (((d.data()['invoiceAllocations'] as List?) ?? const [])
              .isNotEmpty)
            d.id: FinTxn.fromMap(d.id, d.data()),
    };
    for (final a in appliedToInvoice(doc.number, _loaded() ?? const [])) {
      if (vouchers.containsKey(a.txn.id)) continue;
      final d = await col.doc(a.txn.id).get();
      if (d.exists) vouchers[d.id] = FinTxn.fromMap(d.id, d.data()!);
    }
    final lines = appliedToInvoice(doc.number, vouchers.values);
    return (totalPkr: appliedTotalPkr(lines), lines: lines);
  }

  /// [was] is the invoice as it stood before this save, and [isNew] says
  /// this save made it.
  ///
  /// Throws [AdvanceNotChanged] when the sale posted and its tax or its
  /// advance did not, with what the operator must be told.
  Future<void> _postInvoiceLedger(InvoiceDoc doc,
      {required String invoiceId, InvoiceDoc? was, bool isNew = false}) async {
    // Auto-post the sale: receivable up, service revenue up — against
    // the SEEDED chart ids ('ar', 'sales_<dept>') and the resolved
    // party, so the statement, balance and aging engines (which match
    // on those ids + partyId) actually see the invoice. The old
    // name-matched 'Accounts Receivable' / free-text 'Sales – <cat>'
    // accounts polluted the chart and were invisible to every report.
    if (doc.kind == 'invoice' && doc.status != 'cancelled') {
      final partyId = await _invoicePartyId(doc);
      // The sale is posted at REVENUE, not at the total. `taxPkr` is a
      // government fee collected on the agency's behalf and owed
      // onward; it was never the agency's income. Crediting the whole
      // total to sales_<dept> overstated revenue by every rupee of tax
      // ever charged, showed no liability for it anywhere on the
      // balance sheet, and made dept-wise profit and the P&L wrong by
      // the same amount. The tax rides on its own voucher below.
      final sale = await _autoPost(
        invoiceId: invoiceId,
        voucher: VoucherType.sale,
        refNo: doc.number,
        amountPkr: doc.revenuePkr,
        debitAccountId: kAccountsReceivableId,
        creditAccountId: salesAccountFor(doc.dept),
        description: 'Invoice ${doc.number} — ${doc.customerName}',
        dept: doc.dept,
        partyId: partyId,
        date: doc.createdAt,
        along: (tx, there) => _invoiceStands(tx, invoiceId, there),
      );
      if (sale == AutoPostResult.blockedByVoid) {
        throw StateError(
            'the sale voucher for ${doc.number} was voided, so this '
            'invoice is NOT in the ledger and further saves will not '
            'put it there. Un-void it in Vouchers, or cancel this '
            'invoice and raise a new one.');
      }
      // The other half of the split: the customer owes the tax too, so
      // the receivable is debited again and the credit goes to the
      // liability. Together the two vouchers debit AR by exactly
      // doc.totalPkr, so the customer's balance, statement and aging
      // are unchanged — only WHERE the money was credited moves.
      //
      // Same refNo family as -ADV, which is what makes it idempotent:
      // autoPost dedupes on (refNo, voucher), so re-saving the invoice
      // re-syncs this voucher rather than posting a second one.
      final notes = <String>[];
      if (doc.taxPkr > 0) {
        final tax = await _autoPost(
          invoiceId: invoiceId,
          // A JOURNAL, not a sale. Every "sales" report — the
          // dashboard's Sales Today tile, salesByPeriod, Sales by
          // Department — selects on `voucher == sale` and sums
          // amountPkr, so posting the tax leg as a sale would put the
          // tax straight back into the revenue figures the split exists
          // to take it out of, while ALSO showing it as a liability.
          // Debit receivable, credit liability, no revenue: that is a
          // journal entry, and calling it one is what keeps the reports
          // honest.
          voucher: VoucherType.journal,
          refNo: '${doc.number}-TAX',
          amountPkr: doc.taxPkr,
          debitAccountId: kAccountsReceivableId,
          creditAccountId: kTaxesPayableId,
          description: 'Tax on ${doc.number} — ${doc.customerName}',
          dept: doc.dept,
          partyId: partyId,
          date: doc.createdAt,
          along: (tx, there) => _invoiceStands(tx, invoiceId, there),
        );
        // Tax set to 0 and typed again meets the entry that was voided when
        // it went to 0. It is not posted over that, and nobody was told.
        if (tax == AutoPostResult.blockedByVoid) {
          notes.add('Its tax (Rs ${money(doc.taxPkr)}) is not in the ledger: '
              'the entry ${doc.number}-TAX was voided, and a voided entry is '
              'not posted again. Un-void it in Vouchers, then save the '
              'invoice again.');
        }
      } else {
        // Editing tax down to zero must retract the voucher, or the
        // liability stands forever against an invoice that no longer
        // charges it. This is the -ADV bug (an advance edited to zero
        // left its receipt posted, overstating cash) arriving in a new
        // place; it is written out here rather than discovered again.
        await _voidAutoVoucher('${doc.number}-TAX', VoucherType.journal,
            'tax on ${doc.number} reduced to zero');
      }

      final advance = await _postAdvance(doc,
          invoiceId: invoiceId, partyId: partyId, was: was, isNew: isNew);
      if (advance.isNotEmpty) notes.add(advance);
      if (notes.isNotEmpty) throw AdvanceNotChanged(notes.join(' '));
    }
  }

  /// Inside the step that posts a new entry of the invoice [id] ([entry] is
  /// null): the invoice is still there. Deleted in the second between the
  /// save of its document and this posting, its sale used to come back alone
  /// into the ledger. An entry that stands already is brought in line
  /// without this read: a delete takes the entries with the invoice.
  Future<void Function()> _invoiceStands(
      Transaction tx, String id, Map<String, dynamic>? entry) async {
    if (entry != null) return () {};
    final snap = await tx.get(_db.collection('invoices').doc(id));
    if (!snap.exists) throw const _InvoiceGone();
    return () {};
  }

  /// Brings the advance entry of an invoice in line with its Paid: posts
  /// it, changes it, voids it or leaves it ([advanceStep]). Answers what
  /// the operator must be told about it, '' when there is nothing to tell.
  ///
  /// An advance taken at invoicing is REAL CASH: its receipt voucher is
  /// posted too, or cash stays understated and the receivable overstated
  /// by every advance ever collected (audit finding A2).
  ///
  /// ── The advance is paidPkr MINUS what a receipt already settled ──────
  ///
  /// `paidPkr` means "advance taken at invoicing" until markInvoicePaid
  /// overwrites it with the grand total; from then on it means "total
  /// received so far", while the -ADV voucher it describes still stands at
  /// the original advance.
  ///
  /// Posting the raw field after that point re-posts the WHOLE invoice as
  /// an advance, on top of the RCP receipt that already recorded the same
  /// cash — so a paid invoice re-saved for a typo doubled Cash in Hand and
  /// drove the customer's receivable negative, their statement then
  /// claiming the agency owed the pilgrim the full invoice back. Nothing on
  /// screen said so, and autoPost could not dedupe it because -ADV and
  /// RCP-… are different references.
  ///
  /// The bulk trigger was worse: applyTaxSplitMigration posts every invoice
  /// in its plan, and planTaxSplit does not exclude paid ones. One press of
  /// "Re-post them" would have minted a duplicate full-total receipt for
  /// every already-paid taxed invoice at once.
  ///
  /// Subtracting the settlement restores the original meaning in all three
  /// shapes: paid-in-full-at-invoicing (no RCP, so unchanged),
  /// advance-then-marked-paid (total − balance = the real advance), and
  /// unpaid-then-marked-paid (total − total = 0, so the entry is retracted
  /// instead of posted).
  ///
  /// Money applied with Excess Amount raises paidPkr as well and has a
  /// voucher of its own, in the ledger since the day it came in. Read as an
  /// advance, it went into the bank a second time on the next save
  /// (LINK-01), so it is subtracted too.
  ///
  /// ── Paid is read once more where the entry is written ────────────────
  ///
  /// The save takes several trips to the database, and money can be taken
  /// off, applied or received during any of them. An advance worked out from
  /// the Paid of before counts that money again. So the entry is written
  /// only while Paid is what it was worked out from; otherwise it is worked
  /// out afresh.
  Future<String> _postAdvance(InvoiceDoc doc,
      {required String invoiceId,
      required String? partyId,
      required InvoiceDoc? was,
      required bool isNew}) async {
    final number = doc.number;
    final ref = _db.collection('invoices').doc(invoiceId);
    var paid = money2(doc.paidPkr);
    // Throws when Paid is not what the entry was worked out from.
    void paidStands(DocumentSnapshot<Map<String, dynamic>> snap) {
      if (!snap.exists) throw const _InvoiceGone();
      final now = InvoiceDoc.fromMap(invoiceId, snap.data()!);
      if (now.status == 'cancelled') {
        throw AdvanceNotChanged('$number was cancelled while it was being '
            'saved, so its advance entry was not posted or changed.');
      }
      // Given to another account in the same second: the entry worked out
      // here would go back to the account the invoice was taken from. The
      // invoice itself is written already, so this is said as it is.
      if (invoiceChangesAccount(doc, now)) {
        throw AdvanceNotChanged('$number went to ${now.customerName.trim()} '
            'while it was being saved, so its advance entry was not posted '
            'or changed. Open the invoice again and save it once more.');
      }
      if (money2(now.paidPkr) != paid) throw _PaidMoved(money2(now.paidPkr));
    }

    // Where nothing is written, asked by itself.
    Future<void> stillStands() async {
      final DocumentSnapshot<Map<String, dynamic>> snap;
      try {
        snap = await ref.get();
      } catch (_) {
        throw AdvanceNotChanged('$number could not be read again, so its '
            'advance entry was not posted or changed. Save it again in a '
            'minute.');
      }
      paidStands(snap);
    }

    for (var turn = 1; turn <= 3; turn++) {
      OwnMoney own = (receiptsPkr: 0, advancePkr: 0);
      var advanceAccountId = '';
      num appliedPkr = 0;
      // Not on a new invoice: nothing in the ledger can name a number
      // that was given out a moment ago.
      if (!isNew) {
        try {
          (:own, :advanceAccountId) = await _readOwnMoney(number);
        } catch (_) {
          throw AdvanceNotChanged('What was received on $number could not be '
              'read, so its advance entry was not posted or changed. Save it '
              'again in a minute.');
        }
        // With nothing received beyond the receipts and no advance entry
        // there is no advance to work out, and the account's vouchers are
        // not read.
        if (paid <= own.receiptsPkr && own.advancePkr == 0) {
          // Unless a payment that landed in the same second counted what
          // was typed here: Paid is then more than these receipts, and the
          // typed money is worked out afresh. Where the invoice cannot be
          // read again, nothing is said: the ledger holds the receipts.
          try {
            await stillStands();
          } on _PaidMoved catch (e) {
            paid = e.nowPkr;
            continue;
          } on AdvanceNotChanged {
            return '';
          }
          return '';
        }
        final applied =
            await excessAppliedTo(doc, partyId: partyId, was: was);
        if (applied == null) {
          throw AdvanceNotChanged('The money applied to $number with '
              'Excess Amount could not be read, so its advance entry was not '
              'posted or changed. Save it again in a minute.');
        }
        appliedPkr = applied.totalPkr;
      }
      ({num advancePkr, bool keep}) stepFrom(num paidBeforePkr) => advanceStep(
          paidPkr: paid,
          receiptsPkr: own.receiptsPkr,
          appliedPkr: appliedPkr,
          liveAdvancePkr: own.advancePkr,
          paidBeforePkr: paidBeforePkr);
      // Paid before this save, less or more by what somebody else took off
      // or added while it ran. If they typed another Paid instead, the
      // entry still agrees with the one before this save.
      final before = (was ?? doc).paidPkr;
      var step = stepFrom(before + paid - doc.paidPkr);
      if (step.keep) step = stepFrom(before);
      try {
        if (step.keep) {
          await stillStands();
          return await _keepAdvance(number, invoiceId,
              livePkr: own.advancePkr, appliedPkr: appliedPkr);
        }
        if (step.advancePkr > 0) {
          final (cashName, _) = _cashAccountFor(doc.paymentMethod ?? '');
          final posted = await _autoPost(
            invoiceId: invoiceId,
            voucher: VoucherType.receipt,
            refNo: '${doc.number}-ADV',
            amountPkr: step.advancePkr,
            // The till or the bank it was put in when it was taken. The
            // payment method on the invoice is the last payment's, and
            // moved the advance from the one to the other.
            debitAccountId: advanceAccountId.isNotEmpty
                ? advanceAccountId
                : cashName == 'Bank Account'
                    ? kBankId
                    : kCashId,
            creditAccountId: kAccountsReceivableId,
            description: 'Advance on $number — ${doc.customerName}',
            dept: doc.dept,
            partyId: partyId,
            date: doc.createdAt,
            along: isNew
                ? null
                : (tx, _) async {
                    paidStands(await tx.get(ref));
                    return () {};
                  },
          );
          // Voided when it went to 0, or by hand. A voided entry is not
          // brought back by a save, and this used to pass in silence: Paid
          // showed money the ledger does not hold.
          return posted == AutoPostResult.blockedByVoid
              ? 'Rs ${money(step.advancePkr)} of Paid on $number is not in '
                  'the ledger: its advance entry $number-ADV was voided, and '
                  'a voided entry is not posted again. Set Paid back to '
                  'Rs ${money(money2(paid - step.advancePkr))}; if the '
                  'Rs ${money(step.advancePkr)} was received, record it with '
                  'Receive payment.'
              : '';
        }
        if (own.advancePkr > 0) {
          // Editing an advance DOWN TO ZERO used to skip this branch
          // entirely, so the -ADV receipt voucher posted earlier stood
          // forever: cash overstated by an advance the invoice no longer
          // claims was taken. (Editing down to a smaller NON-zero number
          // always re-synced correctly — only the drop to zero leaked.)
          await _voidAutoVoucher('${doc.number}-ADV', VoucherType.receipt,
              'advance on $number reduced to zero',
              onlyWhile: (tx) async => paidStands(await tx.get(ref)));
          return '';
        }
        // No advance, and no entry: nothing to write. Unless Paid moved,
        // and what was read does not belong together.
        if (!isNew) await stillStands();
        return '';
      } on _PaidMoved catch (e) {
        paid = e.nowPkr;
      } on AdvanceNotChanged {
        rethrow;
      } on Exception catch (e) {
        // The sale went through, so this login may post: it is this entry
        // that the database will not have changed. Taken for a login that
        // may not post at all, it was called posted by the server.
        if (isNew || !e.toString().contains('permission-denied')) rethrow;
        return 'Its advance entry $number-ADV stands at '
            'Rs ${money(own.advancePkr)} and should be '
            'Rs ${money(step.advancePkr)}, but the database refused the '
            'change: its month may be closed, or your login may not change '
            'it. Tell the CEO.';
      }
    }
    throw AdvanceNotChanged('Paid on $number kept changing while it was being '
        'saved, so its advance entry was not posted or changed. Open the '
        'invoice again and save it once more.');
  }

  /// Leaves an advance entry that may count applied money twice as it is,
  /// and answers the words for it. No screen reads the flag the save leaves
  /// on the invoice, so they also go where the CEO looks: History and the
  /// activity log.
  Future<String> _keepAdvance(String number, String invoiceId,
      {required num livePkr, required num appliedPkr}) async {
    final why = 'Its advance entry $number-ADV '
        '(Rs ${money(livePkr)}) was left as it is: it may count '
        'money applied with Excess Amount (Rs ${money(appliedPkr)}) a '
        'second time. Do not void it; report $number to the CEO, '
        'who decides the correction.';
    await _logBestEffort(
        'finance',
        'Advance $number-ADV left at Rs ${money(livePkr)}: '
            'money applied with Excess Amount (Rs ${money(appliedPkr)})');
    unawaited(addRecordHistory(
        recordId: invoiceId,
        number: number,
        kind: 'invoice',
        action: 'advance kept',
        note: why));
    return why;
  }

  Future<void> _announceInvoice(InvoiceDoc doc) async {
    final what = doc.kind == 'receipt' ? 'Receipt' : 'Invoice';
    await _log('invoice',
        '$what ${doc.number} — ${doc.customerName} '
        '(PKR ${doc.totalPkr})');
    await pushNotification(
      title: '$what ${doc.number} created',
      body: '${doc.customerName} · PKR ${doc.totalPkr}',
      type: 'invoice',
      event: 'invoice.created',
      dept: 'accounts',
      byEmail: _me?.email ?? '',
    );
  }

  /// Delete one invoice or receipt document AND its auto-posted ledger
  /// entries — permanently.
  ///
  /// An invoice is not a lead: saving one auto-posts a sale voucher, and
  /// an advance posts a receipt voucher under `number-ADV`. A delete
  /// that removes only the document leaves those vouchers orphaned in
  /// the ledger, quietly inflating receivables and revenue forever —
  /// worse books than the junk document itself.
  ///
  /// So the cleanup queries finTxns for refNo in [number, number\uf8ff)
  /// — the number itself plus its suffixed entries — and deletes ONLY
  /// the entries the invoice posted for itself ([isInvoicesOwnEntry]). A
  /// voucher an accountant typed by hand against the same reference is
  /// theirs, and stays. Rules allow all of this for the Super Admin only.
  ///
  /// A PAID invoice has a separate receipt DOCUMENT (INV to RCP number):
  /// that is its own row with its own delete ([_deleteReceipt]) — the
  /// question before this one says that it stays.
  ///
  /// Refused while money is applied to the invoice with Excess Amount:
  /// the vouchers would go on naming an invoice that is not there, and
  /// with no invoice to open, no screen could release their money. A
  /// cancelled invoice can be deleted: its money was refunded when it
  /// was cancelled and cannot be taken off it any more. What is live of
  /// that money then stays in the ledger: the refund, and the advance it
  /// handed back. That money moved, and deleting the document must not put
  /// it back into the bank. Its sale and its tax go, also where an earlier
  /// cancellation left them standing.
  Future<int> deleteInvoiceDoc(InvoiceDoc doc,
      {void Function(String note)? said}) async {
    if (doc.kind == 'receipt') {
      // Paid on its invoice is worked out from what remains, in the one
      // step; when another desk moved Paid between the look-ups and that
      // step, it is all read again, up to three turns, as Take off does.
      for (var turn = 1;; turn++) {
        try {
          return await _deleteReceipt(doc, said: said);
        } on _PaidMoved {
          if (turn == 3) {
            throw StateError('Not deleted: Paid on '
                '${doc.relatedNumber ?? invoiceNumberFromReceipt(doc.number)} '
                'is being changed by somebody else. Try again in a minute.');
          }
        }
      }
    }
    final ref = _db.collection('invoices').doc(doc.id);
    var vouchers = 0;
    // The document and its entries go in one step that reads the invoice
    // first: money applied to it in the second between the look-ups and the
    // deletion changes its Paid, and it is all looked up again, up to three
    // turns. Written as a batch, the voucher went on naming an invoice that
    // was gone, with its money tied up.
    for (var turn = 1;; turn++) {
      final fresh = await ref.get();
      if (!fresh.exists) throw StateError('${doc.number} is deleted already.');
      final current = InvoiceDoc.fromMap(doc.id, fresh.data()!);
      if (current.kind == 'invoice' && current.status != 'cancelled') {
        final applied = await excessAppliedTo(current);
        if (applied == null) {
          throw StateError('Not deleted: the money applied with Excess Amount '
              'could not be checked. Try again.');
        }
        if (applied.lines.isNotEmpty) {
          throw StateError(deleteLockText(doc.number, applied.lines));
        }
      }
      final txns = await _db
          .collection('finTxns')
          .where('refNo', isGreaterThanOrEqualTo: doc.number)
          .where('refNo', isLessThan: '${doc.number}\uf8ff')
          .get();
      final going = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
      for (final d in txns.docs) {
        final t = FinTxn.fromMap(d.id, d.data());
        if (!isInvoicesOwnEntry(t,
            invoiceNumber: doc.number, invoiceId: doc.id)) {
          continue;
        }
        if (current.status == 'cancelled' &&
            !t.voided &&
            (t.voucher == VoucherType.receipt ||
                t.voucher == VoucherType.payment)) {
          continue; // the refund, and the money it handed back
        }
        going.add(d);
      }
      // An invoice of a closed month, or one with entries there, is not
      // deleted: the month's books would change. Said in words, as Cancel
      // and Edit receipt say it; the database let the CEO through without.
      final books = await _db.doc('settings/books').get();
      final closed = _closedMonth(books.data(), [
        for (final d in going) '${d.data()['date'] ?? ''}',
        if (current.createdAt != null)
          current.createdAt!.toUtc().toIso8601String(),
      ]);
      if (closed != null) {
        throw StateError(closedMonthText('Not deleted', closed));
      }
      try {
        await _inTransaction((tx) async {
          final snap = await tx.get(ref);
          if (!snap.exists) {
            throw StateError('${doc.number} is deleted already.');
          }
          final live = InvoiceDoc.fromMap(doc.id, snap.data()!);
          if (money2(live.paidPkr) != money2(current.paidPkr)) {
            throw _PaidMoved(money2(live.paidPkr));
          }
          for (final d in going) {
            tx.delete(d.reference);
          }
          tx.delete(ref);
        });
      } on _PaidMoved {
        if (turn == 3) {
          throw StateError('Not deleted: Paid on ${doc.number} is being '
              'changed by somebody else. Try again in a minute.');
        }
        continue;
      }
      vouchers = going.length;
      break;
    }
    await _log('delete',
        'Invoice ${doc.number} deleted with $vouchers auto ledger entr'
        '${vouchers == 1 ? 'y' : 'ies'}');
    // Its Posting Center rows come back Unposted at once (owner,
    // 21 Dec) — automatically, no click anywhere.
    if (doc.kind == 'invoice') {
      await syncPostingInvoice(doc.number, deleted: true);
    }
    return vouchers;
  }

  /// Deletes a receipt, in one step: the document, its entry in the ledger
  /// (and the exchange difference beside it), and its amount from what the
  /// invoice shows as paid. How many entries went.
  ///
  /// The amount used to stay on the invoice: it said received, the ledger
  /// did not, and the next save of the invoice posted the difference into
  /// the bank as an advance (audit LINK-05). And a receipt in riyals kept
  /// its entry, because the words of what the server posts are others.
  ///
  /// An entry somebody typed against the same number is theirs and stays.
  ///
  /// What the invoice shows as paid is worked out from the entries that
  /// remain, read again inside the step: two receipts deleted in the same
  /// second, or one deleted while another is corrected, applied or taken
  /// off, used to leave Paid above the ledger, and the next save posted the
  /// difference into the bank. Paid itself has to be what it was before the
  /// step, or [_PaidMoved] asks for a fresh turn. The invoice then shows
  /// the method and day of the latest receipt that remains.
  Future<int> _deleteReceipt(InvoiceDoc receipt,
      {void Function(String note)? said}) async {
    final number = receipt.number;
    final invoices = _db.collection('invoices');
    final txns = _db.collection('finTxns');
    final found = await txns
        .where('refNo', whereIn: [number, 'FXD-$number'])
        .get();
    final own = receiptsOwnEntries(
        number, [for (final d in found.docs) FinTxn.fromMap(d.id, d.data())]);
    final entry = own.firstOrNull;
    // Its money may be on other invoices with Excess Amount by now.
    if (entry != null && entry.invoiceAllocations.isNotEmpty) {
      final named = await invoicesNamedBy([entry]);
      if (named == null) throw StateError(allocationsUnreadText(entry));
      final open = openAllocations(entry, named);
      if (open.isNotEmpty) {
        throw StateError(voidLockText(entry, open, delete: true));
      }
    }
    // Money on account is on no invoice, or not any more.
    final onAccount =
        receipt.moneyOnAccount || (entry?.moneyOnAccount ?? false);
    final ofReceipt = onAccount
        ? null
        : await _invoiceOfReceipt(receipt, entry?.invoiceId ?? '');
    final on = ofReceipt?.invoice;
    // Two invoices under one number, and this receipt on neither or on both:
    // Paid is left alone on them, and the deletion says so.
    final note = ofReceipt?.note ?? '';
    // Money on account whose money a cancellation paid back (applied to an
    // invoice that was then cancelled with a refund) stays in the books.
    if (entry != null && onAccount) {
      await _refusePaidBack(entry, null, const [], delete: true);
    }
    final beside = on == null ? null : await _moneyBeside(on, own);
    final others = on == null
        ? const <DocumentReference<Map<String, dynamic>>>[]
        : [
            for (final p in await _receiptPapersOf(on))
              if (p.id != receipt.id) p,
          ];
    // The refund a cancellation of the invoice posted, when it was
    // cancelled: money that was paid back stays in the books, and so does
    // the receipt it paid back. Found here, read again inside the step,
    // where a refund posted in between is found under the id its first
    // share takes.
    final refunds = on == null
        ? const <DocumentReference<Map<String, dynamic>>>[]
        : await _refundRefsOf(on);
    final paid = await _inTransaction((tx) async {
      final [paper, books, ...held] = await Future.wait([
        tx.get(invoices.doc(receipt.id)),
        tx.get(_db.doc('settings/books')),
        for (final t in own) tx.get(txns.doc(t.id)),
        if (on != null) tx.get(invoices.doc(on.id)),
        // What else the invoice holds, as it stands in this very step:
        // another desk may have deleted, corrected, applied or taken off
        // in the meantime, or cancelled the invoice with a refund.
        if (beside != null) ...[
          for (final t in beside.entries) tx.get(txns.doc(t.id)),
          for (final t in beside.vouchers) tx.get(txns.doc(t.id)),
          for (final p in others) tx.get(p),
          for (final r in refunds) tx.get(r),
        ],
      ]);
      if (!paper.exists) throw StateError('$number is deleted already.');
      final entries = held.sublist(0, own.length);
      // As they were read above, or not at all: corrected, applied or moved
      // in the meantime, the money is somewhere else.
      for (final (i, d) in entries.indexed) {
        final was = own[i];
        final now = d.exists ? FinTxn.fromMap(d.id, d.data()!) : null;
        if (now == null ||
            now.amountPkr != was.amountPkr ||
            now.voided != was.voided ||
            now.offInvoice != was.offInvoice ||
            now.invoiceAllocations.length != was.invoiceAllocations.length) {
          throw StateError('$number changed just now. Nothing was deleted. '
              'Try again.');
        }
      }
      // A receipt of a closed month stays: the month's books would change.
      // The database let the CEO through without a word.
      final closed = _closedMonth(books.data(), [
        for (final d in entries) '${d.data()?['date'] ?? ''}',
        if (receipt.paidAt != null) receipt.paidAt!.toUtc().toIso8601String(),
      ]);
      if (closed != null) {
        throw StateError(closedMonthText('Not deleted', closed));
      }
      for (final d in entries) {
        tx.delete(d.reference);
      }
      tx.delete(paper.reference);
      if (on == null || beside == null) return null;
      final inv = held[own.length];
      if (!inv.exists) return null;
      final live = InvoiceDoc.fromMap(inv.id, inv.data()!);
      var at = own.length + 1;
      List<DocumentSnapshot<Map<String, dynamic>>> next(int n) {
        final out = held.sublist(at, at + n);
        at += n;
        return out;
      }
      List<FinTxn> found(Iterable<DocumentSnapshot<Map<String, dynamic>>> docs) =>
          [
            for (final d in docs)
              if (d.exists) FinTxn.fromMap(d.id, d.data()!),
          ];
      final entriesNow = found(next(beside.entries.length));
      final vouchersNow = found(next(beside.vouchers.length));
      final papersNow = [
        for (final d in next(others.length))
          if (d.exists) InvoiceDoc.fromMap(d.id, d.data()!),
      ];
      final refundsNow = found(next(refunds.length));
      // Its number is never given out again.
      final gone = [
        ...live.deletedReceiptNumbers,
        if (!live.deletedReceiptNumbers.contains(number)) number,
      ];
      // Of a cancelled invoice the money was paid back. While that refund
      // stands, the receipt it paid back stays too; without one, what had
      // been paid on the invoice is its history.
      if (live.status == 'cancelled') {
        final refund =
            _liveRefund(refundsNow, live, entry?.debitAccountId ?? '');
        if (refund != null) {
          throw StateError(refundedReceiptText(
              invoiceNumber: live.number,
              paidBackPkr: entry?.amountPkr ?? receipt.paidPkr,
              on: refund.date,
              entry: refund.refNo));
        }
        tx.update(inv.reference, {'deletedReceiptNumbers': gone});
        return null;
      }
      // Paid as it was read before this step, or the whole is read again:
      // the money beside this receipt was looked for with that Paid.
      if (money2(live.paidPkr) != money2(on.paidPkr)) {
        throw _PaidMoved(money2(live.paidPkr));
      }
      final ownNow = ownMoneyOf(on.number, entriesNow);
      final appliedNow =
          appliedTotalPkr(appliedToInvoice(on.number, vouchersNow));
      // The receipts that remain: their papers, less the voided ones.
      final voided = {
        for (final t in entriesNow)
          if (t.voided) t.refNo,
      };
      final latest = latestReceipt(papersNow
          .where((p) => !p.moneyOnAccount && !voided.contains(p.number)));
      // Of a voided entry the money is off Paid already when Paid says no
      // more than the books hold without it.
      final offAlready = (entry?.voided ?? false) &&
          money2(live.paidPkr) <=
              money2(ownNow.receiptsPkr + ownNow.advancePkr + appliedNow);
      final after = offAlready
          ? null
          : paidAfterTakeOff(live, entry?.amountPkr ?? receipt.paidPkr,
              stillAppliedPkr: appliedNow, own: ownNow);
      final lowered =
          after == null || after.paidPkr == money2(live.paidPkr) ? null : after;
      final paidNow = lowered?.paidPkr ?? money2(live.paidPkr);
      // The invoice shows the method and day of the latest receipt that
      // remains; none, once nothing is paid on it.
      final shown = <String, dynamic>{
        'deletedReceiptNumbers': gone,
        if (lowered != null) ...{
          'paidPkr': lowered.paidPkr,
          'status': lowered.status,
        },
        if (paidNow <= 0)
          ...{'paidAt': null, 'paymentMethod': null}
        else if (latest != null) ...{
          if (latest.method != live.paymentMethod)
            'paymentMethod': latest.method,
          if (!sameMoment(latest.paidAt, live.paidAt))
            'paidAt': latest.paidAt?.toUtc().toIso8601String(),
        },
      };
      tx.update(inv.reference, shown);
      return lowered == null
          ? null
          : (
              from: 'Rs ${money(live.paidPkr)}',
              to: 'Rs ${money(lowered.paidPkr)}'
            );
    });
    await _logBestEffort(
        'delete',
        'Receipt $number deleted with ${own.length} auto ledger entr'
            '${own.length == 1 ? 'y' : 'ies'}'
            '${paid == null ? '' : '. Paid on ${on!.number}: ${paid.from} '
                'before, ${paid.to} now'}'
            '${note.isEmpty ? '' : '. $note'}');
    if (note.isNotEmpty) said?.call(note);
    if (paid != null) {
      unawaited(addRecordHistory(
          recordId: on!.id,
          number: on.number,
          kind: 'invoice',
          action: 'receipt deleted',
          changes: [(field: 'Paid', from: paid.from, to: paid.to)],
          note: '$number deleted'));
    }
    return own.length;
  }

  /// What [on] holds in the ledger beside the entries [without]: its own
  /// entries, and the vouchers whose money is applied to it with Excess
  /// Amount. Found here; read again, as they stand, inside the one step.
  Future<({List<FinTxn> entries, List<FinTxn> vouchers})> _moneyBeside(
      InvoiceDoc on, List<FinTxn> without,
      {String notDone = 'Not deleted'}) async {
    try {
      final (entries, applied) =
          await (_ownEntriesOf(on), _readApplied(on)).wait;
      final ids = {for (final t in without) t.id};
      return (
        entries: [
          for (final t in entries)
            if (!ids.contains(t.id)) t,
        ],
        vouchers: [for (final a in applied.lines) a.txn],
      );
    } catch (_) {
      throw StateError('$notDone: what else was received on ${on.number} '
          'could not be read just now. Try again in a minute.');
    }
  }

  /// The receipt papers of [invoice]: those that name it, and the older ones
  /// under its number.
  Future<List<DocumentReference<Map<String, dynamic>>>> _receiptPapersOf(
      InvoiceDoc invoice) async {
    final invoices = _db.collection('invoices');
    final rcp = invoice.number.replaceFirst('INV', 'RCP');
    final found = await Future.wait([
      invoices.where('relatedNumber', isEqualTo: invoice.number).get(),
      invoices
          .where('number', isGreaterThanOrEqualTo: rcp)
          .where('number', isLessThan: '$rcp\uf8ff')
          .get(),
    ]);
    return {
      for (final s in found)
        for (final d in s.docs)
          if (d.data()['kind'] == 'receipt') d.id: d.reference,
    }.values.toList();
  }

  /// The refund entries a cancellation of [invoice] posted, as references:
  /// those under its number, and the id the first share of a refund takes
  /// ([refundNumber]), so that a cancellation that lands between the look-up
  /// and the step is found inside the step too.
  Future<List<DocumentReference<Map<String, dynamic>>>> _refundRefsOf(
      InvoiceDoc invoice) async {
    final txns = _db.collection('finTxns');
    final refs = {
      for (final d in await _entriesUnder(invoice))
        if (isRefundEntry(FinTxn.fromMap(d.id, d.data()),
            invoiceNumber: invoice.number, invoiceId: invoice.id))
          d.id: d.reference,
    };
    final first =
        autoVoucherDocId(refundNumber(invoice.number, 0), VoucherType.payment);
    refs.putIfAbsent(first, () => txns.doc(first));
    return refs.values.toList();
  }

  /// The live refund entry of [invoice] among [refunds], the one that credits
  /// [accountId] first; null when none stands.
  FinTxn? _liveRefund(
      List<FinTxn> refunds, InvoiceDoc invoice, String accountId) {
    final live = [
      for (final t in refunds)
        if (!t.voided &&
            isRefundEntry(t,
                invoiceNumber: invoice.number, invoiceId: invoice.id))
          t,
    ];
    return live.where((t) => t.creditAccountId == accountId).firstOrNull ??
        live.firstOrNull;
  }

  /// Refuses the deletion of a receipt, or a change of its amount or money
  /// account, when a cancellation paid its money back and that refund
  /// stands: of its own [invoice], or, for money on account ([invoice]
  /// null), of an invoice its money was applied to with Excess Amount. The
  /// refunds are read as they stand now ([refundRefs] for the invoice).
  /// [notDone] says it of a void.
  Future<void> _refusePaidBack(
      FinTxn entry,
      InvoiceDoc? invoice,
      List<DocumentReference<Map<String, dynamic>>> refundRefs,
      {required bool delete, String notDone = ''}) async {
    Future<FinTxn?> refundOf(InvoiceDoc of,
        List<DocumentReference<Map<String, dynamic>>> refs) async {
      final docs = await Future.wait([for (final r in refs) r.get()]);
      return _liveRefund([
        for (final d in docs)
          if (d.exists) FinTxn.fromMap(d.id, d.data()!),
      ], of, entry.debitAccountId);
    }

    if (invoice != null) {
      if (invoice.status != 'cancelled') return;
      final refund = await refundOf(invoice, refundRefs);
      if (refund == null) return;
      throw StateError(refundedReceiptText(
          invoiceNumber: invoice.number,
          paidBackPkr: entry.amountPkr,
          on: refund.date,
          entry: refund.refNo,
          delete: delete));
    }
    if (entry.invoiceAllocations.isEmpty) return;
    final named = await invoicesNamedBy([entry]);
    if (named == null) throw StateError(allocationsUnreadText(entry));
    num shareOf(String number) => money2(entry.invoiceAllocations
        .where((a) => a.invoiceNumber == number)
        .fold<num>(0, (s, a) => s + a.amountPkr));
    for (final i in named) {
      if (i.status != 'cancelled') continue;
      final share = shareOf(i.number);
      if (share <= 0) continue;
      final refund = await refundOf(i, await _refundRefsOf(i));
      if (refund == null) continue;
      throw StateError(refundedReceiptText(
          invoiceNumber: i.number,
          paidBackPkr: share,
          on: refund.date,
          entry: refund.refNo,
          whole: false,
          delete: delete,
          notDone: notDone));
    }
    // An invoice that was cancelled, paid back and then deleted: its refund
    // stands under its number, and the money it paid back stays the same.
    // Without this the lock on applied money spoke instead, of an invoice
    // nobody could open to take the money off.
    final found = {for (final i in named) i.number};
    for (final number in {
      for (final a in entry.invoiceAllocations) a.invoiceNumber
    }) {
      if (number.isEmpty || found.contains(number)) continue;
      final share = shareOf(number);
      if (share <= 0) continue;
      final gone = InvoiceDoc(
          number: number, customerName: '', phone: '', dept: '', items: const []);
      final refunds = [
        for (final d in await _entriesUnder(gone))
          if (d.data()['voided'] != true) FinTxn.fromMap(d.id, d.data()),
      ].where((t) => isRefundEntry(t,
          invoiceNumber: number, invoiceId: t.invoiceId ?? ''));
      final refund = refunds
              .where((t) => t.creditAccountId == entry.debitAccountId)
              .firstOrNull ??
          refunds.firstOrNull;
      if (refund == null) continue;
      throw StateError(refundedReceiptText(
          invoiceNumber: number,
          paidBackPkr: share,
          on: refund.date,
          entry: refund.refNo,
          whole: false,
          delete: delete,
          notDone: notDone));
    }
  }

  /// The invoice a receipt was received on, by the id its entry carries or
  /// by its number; null when there is none.
  /// The invoice a receipt was received on: by its id, else by its number.
  /// Two invoices may carry one number (from before numbers were given one
  /// by one): the one on the receipt's account is taken; with none or
  /// several of them there, none, and [note] says why Paid is left alone.
  Future<({InvoiceDoc? invoice, String note})> _invoiceOfReceipt(
      InvoiceDoc receipt, String invoiceId) async {
    final invoices = _db.collection('invoices');
    if (invoiceId.isNotEmpty) {
      final byId = await invoices.doc(invoiceId).get();
      if (byId.exists) {
        return (invoice: InvoiceDoc.fromMap(byId.id, byId.data()!), note: '');
      }
    }
    final related = receipt.relatedNumber ?? '';
    final number =
        related.isNotEmpty ? related : invoiceNumberFromReceipt(receipt.number);
    final byNumber = await invoices.where('number', isEqualTo: number).get();
    final all = [
      for (final d in byNumber.docs)
        if (d.data()['kind'] != 'receipt') InvoiceDoc.fromMap(d.id, d.data()),
    ];
    if (all.length <= 1) return (invoice: all.firstOrNull, note: '');
    final mine = [
      for (final i in all)
        if (!invoiceChangesAccount(i, receipt)) i,
    ];
    if (mine.length == 1) return (invoice: mine.single, note: '');
    return (
      invoice: null,
      note: '${all.length} invoices carry the number $number and '
          '${mine.isEmpty ? 'none of them is' : '${mine.length} of them are'} '
          'on the account of ${receipt.customerName.trim()}, so Paid was left '
          'as it is on all of them.'
    );
  }

  /// Every entry an invoice's money can stand in: those stamped with it, and
  /// the older ones that carry only its number.
  Future<List<FinTxn>> _ownEntriesOf(InvoiceDoc invoice) async {
    final txns = _db.collection('finTxns');
    final rcp = invoice.number.replaceFirst('INV', 'RCP');
    final found = await Future.wait([
      if (invoice.id.isNotEmpty)
        txns.where('invoiceId', isEqualTo: invoice.id).get(),
      txns
          .where('refNo', isGreaterThanOrEqualTo: rcp)
          .where('refNo', isLessThan: '$rcp\uf8ff')
          .get(),
      txns.where('refNo', isEqualTo: '${invoice.number}-ADV').get(),
    ]);
    return {
      for (final s in found)
        for (final d in s.docs) d.id: FinTxn.fromMap(d.id, d.data()),
    }.values.toList();
  }

  /// Cancels an invoice WITHOUT destroying the record (§7: the B2C
  /// money path needs a refund/credit route, and deletion is not one).
  /// Status becomes 'cancelled', its 'AUTO ·' vouchers are VOIDED (the
  /// audit trail stays; balances drop), and when money had already
  /// been received, a refund voucher is posted: Dr the department's
  /// sales (the income reverses), Cr Bank & Cash, on the customer's
  /// party so their statement shows the money going back.
  ///
  /// Refused, with nothing written, when Paid is not what it was on [doc]:
  /// the question was answered, or the refund approved, for that amount.
  /// Money taken off since would be paid out and still wait on the
  /// account; money applied since would be neither refunded nor free. Also
  /// refused when the invoice went to another account since [doc] was read.
  ///
  /// The refund is what the ledger holds for the invoice, paid back to the
  /// account and from the money account each entry stands in
  /// ([refundPlan]); [refundPkr] says that a refund is wanted, and what the
  /// question was asked for. The answer says what was paid back, and why
  /// that is not simply Paid when it is not.
  Future<CancelResult> cancelInvoiceDoc(InvoiceDoc doc,
      {bool refund = false, num refundPkr = 0}) async {
    final result =
        await _cancelInvoiceDoc(doc, refund: refund, refundPkr: refundPkr);
    unawaited(addRecordHistory(
        recordId: doc.id,
        number: doc.number,
        kind: doc.kind,
        action: 'cancelled',
        changes: [(field: 'Status', from: doc.status, to: 'cancelled')],
        note: result.refunded.isNotEmpty
            ? 'Refund of Rs ${money(result.refundedPkr)} posted: '
                '${refundSharesWords(result.refunded)}'
            : result.note));
    return result;
  }

  /// Whether an approved change can still be carried out on the books as
  /// they stand; throws the sentence when it cannot. [doc] is the copy the
  /// approval carries: of the invoice, or of the receipt to correct.
  ///
  /// Asked before the approval is used up. Paid may have changed while it
  /// waited, and a change that was refused only afterwards was gone, while
  /// the Approvals window called it applied.
  Future<void> checkApproved(String type, InvoiceDoc doc,
      {String? existingId,
      num? paidWhenOpened,
      InvoiceDoc? opened,
      num? amountPkr,
      DateTime? paidAt,
      ReceiptSeen? seen}) async {
    final invoices = _db.collection('invoices');
    switch (type) {
      case 'discount':
        // A new invoice: there is nothing it could be out of date with.
        if (existingId == null || existingId.isEmpty) return;
        final snap = await invoices.doc(existingId).get();
        if (!snap.exists) {
          throw StateError('The discount was not given: ${doc.number} no '
              'longer exists.');
        }
        final now = InvoiceDoc.fromMap(existingId, snap.data()!);
        if (now.status == 'cancelled' && doc.status != 'cancelled') {
          throw StateError('The discount was not given: ${doc.number} was '
              'cancelled after it was asked for.');
        }
        if (paidWhenOpened != null &&
            money2(paidWhenOpened) != money2(now.paidPkr) &&
            money2(doc.paidPkr) != money2(now.paidPkr)) {
          throw StateError(discountPaidMovedText(
              doc.number, paidWhenOpened, now.paidPkr));
        }
        // The copy as the discount was asked for: the price corrected or
        // the invoice given to another account since, it would put them
        // back.
        await _checkCopy(now, doc, paidWhenOpened, opened: opened);
      case 'refund':
        _checkCancel(doc, await invoices.doc(doc.id).get());
        _checkCancelMonth(
            doc,
            await _voidedByCancel(doc, refundPosted: true),
            await _db.doc('settings/books').get());
      case 'receipt':
        final now = await receiptInLedger(doc);
        // The receipt as the window found it when the correction was asked
        // for (an older approval carries only the paper, and that is what
        // was seen); corrected by another desk since, the approval is of no
        // use.
        final opened = seen ?? seenOnPaper(doc);
        final paper = await invoices.doc(doc.id).get();
        if (!paper.exists) {
          throw StateError('${doc.number} was deleted in the meantime. '
              'Nothing was changed.');
        }
        final said = InvoiceDoc.fromMap(paper.id, paper.data()!);
        final since = receiptChangedSince(opened,
            amountPkr: now.amountPkr,
            accountId: '${now.entry['debitAccountId'] ?? ''}',
            method: said.paymentMethod ?? '',
            paidAt: said.paidAt,
            notes: said.notes,
            paperAmountPkr: said.paidPkr);
        if (since != null) throw StateError(since);
        final error = receiptEditError(
            amountPkr: amountPkr ?? now.amountPkr,
            oldAmountPkr: now.amountPkr,
            totalPkr: now.invoice?.totalPkr,
            paidPkr: now.invoice?.paidPkr);
        if (error != null) {
          throw StateError('${doc.number}: $error Nothing was changed.');
        }
        if (amountPkr != null && amountPkr != now.amountPkr) {
          _refuseSettledAmount(doc, now.entry);
          // Money that a cancellation paid back stays in the books.
          await _refusePaidBack(
              FinTxn.fromMap(now.id, now.entry),
              now.invoice,
              now.invoice == null
                  ? const []
                  : await _refundRefsOf(now.invoice!),
              delete: false);
        }
        _checkReceiptMonth(
            doc, await _db.doc('settings/books').get(), now.entry, paidAt);
        if (now.invoice == null) {
          await _refuseWhileApplied(
              now.id, {'amountPkr': amountPkr ?? now.amountPkr});
        }
    }
  }

  /// Whether [doc] can still be cancelled on the invoice as it stands in
  /// [snap]; throws the sentence when it cannot.
  void _checkCancel(
      InvoiceDoc doc, DocumentSnapshot<Map<String, dynamic>> snap) {
    if (!snap.exists) {
      throw StateError('${doc.number} no longer exists. Nothing was changed.');
    }
    final now = InvoiceDoc.fromMap(doc.id, snap.data()!);
    if (now.status == 'cancelled') {
      throw StateError('${doc.number} is cancelled already. Nothing was '
          'changed.');
    }
    if (money2(now.paidPkr) != money2(doc.paidPkr)) {
      throw StateError(
          cancelPaidMovedText(doc.number, doc.paidPkr, now.paidPkr));
    }
    // The question, or the request for approval, was for the invoice on the
    // account it had then. Given to another account since, with its money,
    // the refund would be worked out for the wrong one.
    if (invoiceChangesAccount(doc, now)) {
      throw StateError(cancelMovedText(now));
    }
  }

  /// The entries that go when [doc] is cancelled.
  ///
  /// Which of the invoice's own vouchers those are is decided by
  /// voidsOnCancel (lib/data/invoice_cancel.dart) — a pure function,
  /// because the shape that was wrong here (paid in full at invoicing,
  /// then cancelled with a refund: the -ADV receipt voided AND
  /// refunded, the customer's statement showing them owing money they
  /// had just been handed back) is one a test can now state outright.
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _voidedByCancel(
          InvoiceDoc doc,
          {required bool refundPosted}) async =>
      _voidsAmong(await _entriesUnder(doc), doc, refundPosted: refundPosted);

  /// Stops a cancellation that would change a closed month: the database
  /// refuses it, and says no more than that.
  void _checkCancelMonth(
      InvoiceDoc doc,
      List<QueryDocumentSnapshot<Map<String, dynamic>>> voids,
      DocumentSnapshot<Map<String, dynamic>> books) {
    final closed = _closedMonth(
        books.data(), [for (final v in voids) '${v.data()['date'] ?? ''}']);
    if (closed != null) {
      throw StateError('${doc.number} was not cancelled: $closed is closed, '
          'and its entries there cannot change. Ask the CEO to reopen the '
          'month.');
    }
  }

  Future<CancelResult> _cancelInvoiceDoc(InvoiceDoc doc,
      {bool refund = false, num refundPkr = 0}) async {
    final invoiceRef = _db.collection('invoices').doc(doc.id);
    final txns = _db.collection('finTxns');
    _checkCancel(doc, await invoiceRef.get());
    final refundAsked = refund && refundPkr > 0;
    final under = await _entriesUnder(doc);
    final voids = _voidsAmong(under, doc, refundPosted: refundAsked);
    // Refunds an earlier cancellation of this invoice posted, live or
    // voided; the cancellation then did not finish.
    final earlier = [
      for (final d in under)
        if (isRefundEntry(FinTxn.fromMap(d.id, d.data()),
            invoiceNumber: doc.number, invoiceId: doc.id))
          d.reference,
    ];
    // The entries the refund is worked out from: the invoice's own receipts
    // and advance, and the vouchers whose money is applied to it. Found
    // here, read again inside the step.
    final candidates = <String, DocumentReference<Map<String, dynamic>>>{};
    if (refundAsked) {
      try {
        final (entries, applied) =
            await (_ownEntriesOf(doc), _readApplied(doc)).wait;
        for (final t in [...entries, ...applied.lines.map((a) => a.txn)]) {
          candidates[t.id] = txns.doc(t.id);
        }
      } on Exception catch (e) {
        if (e.toString().contains('permission-denied')) rethrow;
        throw StateError('${doc.number} was not cancelled: what was received '
            'on it could not be read just now. Try again in a minute.');
      }
    }
    final me = _me;
    // ── One step: the refund, the vouchers and the status ─────────────
    //
    // The refund used to run AFTER the rest. If it threw, AR and revenue
    // had already dropped correctly but the customer's cash was still
    // sitting in the Cash account with no offsetting entry — and the
    // Cancel button hides once status == 'cancelled', so the refund
    // could never be retried through the UI. Then it ran before, and a
    // failure after it left money paid out on an invoice still open. Now
    // all of it lands or none of it does, and the invoice and its money are
    // read once more where the refund is written: the refund is worked out
    // from the entries as they stand in this very step ([refundPlan]),
    // every account and money account getting back what its entries hold.
    //
    // ── Dr ACCOUNTS RECEIVABLE, not 'Sales Refunds' ─────────────────
    //
    // The customer had paid, so a receipt had already credited AR;
    // cancelling voids the SALE voucher but not that receipt. Debiting AR
    // clears exactly that, and the revenue reversal is already accounted
    // for by voiding the sale voucher. Debiting 'Sales Refunds' as well
    // would reverse the revenue TWICE. The credit goes to the money account
    // the receipt stands in: the refund used to leave the account the
    // invoice's last payment method named, and a cash receipt refunded
    // after a bank one left the bank short and the till over by the same
    // amount.
    final result = await _inTransaction((tx) async {
      final inv = await tx.get(invoiceRef);
      _checkCancel(doc, inv);
      _checkCancelMonth(doc, voids, await tx.get(_db.doc('settings/books')));
      final now = InvoiceDoc.fromMap(doc.id, inv.data()!);
      final dept = inv.data()!['dept'];
      final held = await Future.wait([
        for (final ref in candidates.values) tx.get(ref),
        for (final ref in earlier) tx.get(ref),
      ]);
      final entries = [
        for (final d in held.take(candidates.length))
          if (d.exists) FinTxn.fromMap(d.id, d.data()!),
      ];
      final refunds = [
        for (final d in held.skip(candidates.length))
          if (d.exists) FinTxn.fromMap(d.id, d.data()!),
      ];
      final voidedRefund = refunds.where((t) => t.voided).firstOrNull;
      if (refundAsked && voidedRefund != null) {
        throw StateError('${doc.number} was not cancelled: an earlier refund '
            'of it, ${voidedRefund.refNo}, was voided, and a voided entry is '
            'not posted again. Un-void it in Vouchers, then cancel the '
            'invoice.');
      }
      // The shares, then the names for their words.
      var plan = refundAsked ? refundPlan(entries, now) : const <RefundShare>[];
      if (refundAsked && refunds.isNotEmpty) plan = const [];
      final parties = {
        for (final s in plan)
          if (s.partyId.isNotEmpty) s.partyId: _db.collection('parties').doc(s.partyId),
      };
      final accounts = {
        for (final s in plan)
          s.accountId: _db.collection('finAccounts').doc(s.accountId),
      };
      final named = await Future.wait([
        for (final ref in parties.values) tx.get(ref),
        for (final ref in accounts.values) tx.get(ref),
      ]);
      final names = {
        for (final d in named)
          if (d.exists && '${d.data()!['name'] ?? ''}'.trim().isNotEmpty)
            d.reference.path: '${d.data()!['name']}'.trim(),
      };
      if (plan.isNotEmpty) {
        plan = refundPlan(entries, now,
            partyName: (id) =>
                names['parties/$id'] ??
                (id == now.agentId ? now.customerName.trim() : id),
            accountName: (id) => names['finAccounts/$id'] ?? id);
      }
      final note = !refundAsked
          ? ''
          : refunds.isNotEmpty
              ? 'The refund of ${doc.number} was posted earlier '
                  '(${refunds.map((t) => t.refNo).join(', ')}) and stands, so '
                  'it was not posted again.'
              : refundNote(doc.number, refundPkr, plan);

      // ── The writes ───────────────────────────────────────────────────
      for (final v in voids) {
        final t = FinTxn.fromMap(v.id, v.data());
        tx.update(v.reference, {
          'voided': true,
          // The database holds an entry against its invoice's department,
          // and the rupees of a foreign one against its amount at its
          // rate. The server posts the sale of a foreign invoice without
          // the tax, but with the foreign amount of all of it.
          if ((t.invoiceId ?? '').isNotEmpty && v.data()['dept'] != dept)
            'dept': dept,
          if (!t.agreesWithItsRate && t.fxRate > 0)
            'amountFx': t.amountPkr / t.fxRate,
        });
      }
      // Deliberately dated today, not `doc.createdAt`. Every other auto
      // voucher takes its document's date, but a refund is its own event:
      // the cash leaves the drawer the day the invoice is cancelled, not
      // the day it was raised.
      //
      // check_vouchers: -REFUND is terminal — it is posted once, during
      // cancellation, and _postInvoiceLedger refuses to post anything
      // for an invoice whose status is 'cancelled'. There is no second
      // save that could re-sync it and therefore no drop-to-zero edit
      // to guard against, unlike -ADV and -TAX. One share per account
      // the money sits in: -REFUND, then -REFUND-2, -REFUND-3 …
      for (final (i, share) in plan.indexed) {
        final refNo = refundNumber(doc.number, i);
        tx.set(
            txns.doc(autoVoucherDocId(refNo, VoucherType.payment)),
            FinTxn(
              voucher: VoucherType.payment,
              date: DateTime.now(),
              debitAccountId: kAccountsReceivableId,
              creditAccountId: share.accountId,
              amountPkr: share.amountPkr,
              partyId: share.partyId.isEmpty ? null : share.partyId,
              dept: now.dept,
              invoiceId: doc.id,
              description: 'AUTO · Refund — ${doc.number} ${share.partyName}',
              refNo: refNo,
              createdBy: me?.email ?? 'auto-post',
              approved: canApprovePostings,
            ).toMap());
      }
      tx.update(invoiceRef, {'status': 'cancelled'});
      return CancelResult(refunded: plan, note: note);
    });
    if (result.refunded.isNotEmpty) {
      await _logBestEffort(
          'auto-post',
          'Payment ${refundNumber(doc.number, 0)} (PKR '
              '${result.refundedPkr})');
      // Filed under the party's sub-head (the server does it too).
      unawaited(syncPartyAccounts());
    }
    await _logBestEffort(
        'cancel',
        'Invoice ${doc.number} cancelled (${voids.length} voucher'
            '${voids.length == 1 ? '' : 's'} voided'
            '${result.refunded.isEmpty ? '' : ', refund of Rs ${money(result.refundedPkr)} posted'})');
    // Its Posting Center rows go back to Unposted (owner, 21 Dec).
    await syncPostingInvoice(doc.number);
    return result;
  }

  /// Every entry under the invoice's number and its suffixes (`-TAX`,
  /// `-ADV`, `-REFUND`, `-COST-1` …).
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _entriesUnder(
          InvoiceDoc doc) async =>
      (await _db
              .collection('finTxns')
              .where('refNo', isGreaterThanOrEqualTo: doc.number)
              .where('refNo', isLessThan: '${doc.number}\uf8ff')
              .get())
          .docs;

  /// Those of [under] that go when [doc] is cancelled ([voidsOnCancel]).
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _voidsAmong(
          List<QueryDocumentSnapshot<Map<String, dynamic>>> under,
          InvoiceDoc doc,
          {required bool refundPosted}) =>
      [
        for (final d in under)
          if (voidsOnCancel(FinTxn.fromMap(d.id, d.data()),
              invoiceNumber: doc.number,
              invoiceId: doc.id,
              refundPosted: refundPosted))
            d,
      ];

  /// Works out one payment without writing anything: the invoice as it
  /// stands in the database, whether [copy] of it is still good, and the
  /// number its receipt takes ([receiptNumberFor]).
  ///
  /// [numbers] is what that number should be on an invoice, in the order to
  /// try, and [receipt] makes the receipt document under a number.
  Future<_PaymentPlan> _planPayment(
    InvoiceDoc copy, {
    required num amountPkr,
    required String debitAccountId,
    required List<String> Function(InvoiceDoc invoice) numbers,
    required InvoiceDoc Function(InvoiceDoc invoice, String number) receipt,
  }) async {
    void refuseAmount(InvoiceDoc invoice) {
      final error = paymentAmountError(
        amountPkr: amountPkr,
        totalPkr: invoice.totalPkr,
        paidPkr: invoice.paidPkr,
        status: invoice.status,
      );
      if (error != null) {
        throw StateError('${invoice.number}: ${andNothingPosted(error)}');
      }
    }

    refuseAmount(copy);
    final invoices = _db.collection('invoices');
    final rcp = copy.number.replaceFirst('INV', 'RCP');
    // Asked together: one wait instead of three.
    final invoiceAsked = invoices.doc(copy.id).get();
    final entriesAsked = _db
        .collection('finTxns')
        .where('refNo', isGreaterThanOrEqualTo: rcp)
        .where('refNo', isLessThan: '$rcp\uf8ff')
        .get();
    final papersAsked = invoices
        .where('number', isGreaterThanOrEqualTo: rcp)
        .where('number', isLessThan: '$rcp\uf8ff')
        .get();
    await Future.wait<Object>([invoiceAsked, entriesAsked, papersAsked]);

    final snap = await invoiceAsked;
    if (!snap.exists) {
      throw StateError('${copy.number} no longer exists. Nothing was posted.');
    }
    final invoice = InvoiceDoc.fromMap(copy.id, snap.data()!);
    // The window was opened before the invoice went to another account: the
    // payment would be posted on the account it was taken away from.
    if (invoiceChangesAccount(copy, invoice)) {
      throw StateError(paymentAccountMoved(invoice));
    }
    bool ofThisInvoice(Object? number) =>
        number == rcp || '$number'.startsWith('$rcp-');
    final entries = [
      for (final d in (await entriesAsked).docs)
        if (d.data()['voucher'] == VoucherType.receipt.name &&
            ofThisInvoice(d.data()['refNo']))
          FinTxn.fromMap(d.id, d.data()),
    ];
    final papers = {
      for (final d in (await papersAsked).docs)
        if (d.data()['kind'] == 'receipt' && ofThisInvoice(d.data()['number']))
          '${d.data()['number']}': InvoiceDoc.fromMap(d.id, d.data()),
    };
    // Another invoice may carry the same number, and then its receipts do.
    // And money that stayed with another account when this invoice went from
    // there keeps its number, but is not the invoice's any more.
    bool ours(FinTxn t) =>
        !t.moneyOnAccount &&
        ((t.invoiceId ?? '').isEmpty || t.invoiceId == invoice.id);

    final details = receipt(invoice, rcp);
    HeldReceipt held(String number) {
      final under = [
        for (final t in entries)
          if (t.refNo == number) t,
      ];
      final live = [
        for (final t in under)
          if (!t.voided) t,
      ];
      final paper = papers[number];
      return HeldReceipt(
        number,
        amountPkr: live.isEmpty
            ? null
            : money2(live.fold<num>(0, (a, t) => a + t.amountPkr)),
        voided: live.length < under.length,
        ours: under.every(ours),
        documented: paper != null,
        same: paper != null &&
            samePayment(paper, details) &&
            live.every((t) => t.debitAccountId == debitAccountId),
      );
    }

    final taken = [
      for (final n in {
        for (final t in entries) t.refNo,
        ...papers.keys,
        // The numbers of receipts that were deleted hold nothing and are
        // never given out again (held as taken, with no entry and no paper).
        ...invoice.deletedReceiptNumbers,
      })
        held(n),
    ];
    _PaymentPlan plan(String number,
            {bool fresh = false, bool done = false}) =>
        _PaymentPlan(
          invoice: invoice,
          receipt: (done ? papers[number] : null) ?? receipt(invoice, number),
          amountPkr: amountPkr,
          debitAccountId: debitAccountId,
          fresh: fresh,
          documented: papers.containsKey(number),
          done: done,
        );

    // One share of a combined receipt whose share of this invoice is in the
    // ledger already: posting that receipt again must not add to it.
    final group = details.receiptGroup;
    final share = group.isEmpty
        ? null
        : entries
            .where((t) =>
                !t.voided &&
                ours(t) &&
                // Of this login, and of the whole number: the neighbour's
                // payment of the same second has the next one, `-2`, and may
                // stand on this very invoice.
                t.createdBy == (_me?.email ?? 'auto-post') &&
                switch (papers[t.refNo]) {
                  null => saysPartOf(t.description, group),
                  final paper => paper.receiptGroup == group,
                })
            .firstOrNull;
    if (share != null) {
      final asPosted = held(share.refNo);
      if (asPosted.holds(amountPkr) && asPosted.same) {
        return plan(share.refNo, done: true);
      }
      if (asPosted.documented || share.amountPkr != amountPkr) {
        throw StateError(shareAlreadyPostedText(
            invoice.number, share.refNo, share.amountPkr));
      }
      // Its entry only: it stopped half-way, and is finished below.
    } else if (money2(invoice.paidPkr) != money2(copy.paidPkr)) {
      // The same press once more, from a window that was not closed: the
      // same person recorded the same payment a moment ago, under the
      // number this copy comes to. With its bank reference it is known
      // whenever it is pressed: a line may be dead for longer than a moment.
      bool thisPress(InvoiceDoc paper) =>
          paper.createdBy == (_me?.email ?? '') &&
          (group.isEmpty && referenceInNotes(paper.notes).isNotEmpty ||
              paper.createdAt != null &&
                  DateTime.now().difference(paper.createdAt!).abs() <
                      const Duration(minutes: 2));
      if (money2(invoice.paidPkr) == money2(copy.paidPkr + amountPkr)) {
        for (final n in numbers(copy)) {
          final last = lastReceiptOf(n, taken);
          if (last != null &&
              last.same &&
              last.holds(amountPkr) &&
              thisPress(papers[last.number]!)) {
            return plan(last.number, done: true);
          }
        }
      }
      // Cash has no reference: the same amount on the same day may be the
      // money of an answer that never came, or more of it. The receipt that
      // is there is named, and who took the money knows.
      final like = group.isNotEmpty
          ? null
          : taken.where((r) => r.same && r.holds(amountPkr)).firstOrNull;
      if (like != null) {
        throw StateError(alreadyOnInvoiceText(papers[like.number]!,
            way: 'If more came in, record it once more.'));
      }
      // Any other change: what was typed was typed against another balance,
      // and may be the very payment somebody else has just recorded.
      throw StateError(paidMovedText(
          invoice.number, copy.paidPkr, invoice.paidPkr,
          combined: group.isNotEmpty));
    }
    refuseAmount(invoice);
    if (share != null) return plan(share.refNo);

    final at = await receiptNumberFor(
      wanted: numbers(invoice),
      held: taken,
      amountPkr: amountPkr,
      uncountedPkr: () => _uncountedPkr(invoice, entries.where(ours)),
    );
    if (at.use == ReceiptNumberUse.unclear) {
      throw StateError(uncountedReceiptText(
          at.number, amountPkr, invoice.number, invoice.paidPkr));
    }
    return plan(at.number, fresh: at.use == ReceiptNumberUse.free);
  }

  /// What the ledger holds for [invoice] that its Paid does not count: its
  /// live [receipts], its advance and the money applied to it with Excess
  /// Amount, less Paid. Below zero when Paid counts more than the ledger
  /// holds.
  Future<num> _uncountedPkr(
      InvoiceDoc invoice, Iterable<FinTxn> receipts) async {
    final (applied, own) =
        await (excessAppliedTo(invoice), _ownMoney(invoice.number)).wait;
    if (applied == null || own == null) {
      throw StateError('What is already received on ${invoice.number} could '
          'not be checked just now, so nothing was posted. Try again in a '
          'minute.');
    }
    return money2(receipts
            .where((t) => !t.voided)
            .fold<num>(0, (a, t) => a + t.amountPkr) +
        applied.totalPkr +
        own.advancePkr -
        invoice.paidPkr);
  }

  /// Records what [_planPayment] worked out. Paid before and after; null
  /// when the payment turned out to be recorded already (the same press
  /// twice), so that it is not told a second time either.
  ///
  /// ── One step: the ledger entry, the receipt and Paid ──────────────
  ///
  /// The entry used to go first and the other two after it. In between,
  /// the ledger held money that Paid did not count yet, and whatever
  /// looked at both just then went wrong by that payment: a save lowered
  /// the advance by it. Now all three land or none does, two payments at
  /// the same moment both count, and a receipt document always means that
  /// Paid counts its money.
  ///
  /// A payment an earlier version left half-way (its entry alone) is
  /// finished here under its own number ([receiptNumberFor]).
  Future<({num fromPkr, num toPkr})?> _postPayment(
    _PaymentPlan plan, {
    required String description,
    String currency = 'PKR',
    double fxRate = 0,
    num amountFx = 0,
  }) async {
    if (plan.done) return null;
    final invoice = plan.invoice;
    final receipt = plan.receipt;
    final paperRef = _db.collection('invoices').doc(receipt.number);
    final invoiceRef = _db.collection('invoices').doc(invoice.id);
    ({num fromPkr, num toPkr})? paid;
    final posted = await _autoPost(
      invoiceId: invoice.id,
      voucher: VoucherType.receipt,
      refNo: receipt.number,
      amountPkr: plan.amountPkr,
      debitAccountId: plan.debitAccountId,
      creditAccountId: kAccountsReceivableId,
      description: description,
      dept: invoice.dept,
      partyId: await _standsOn(invoice) ?? await _invoicePartyId(invoice),
      // The day the money arrived, not the day the invoice was
      // raised: the whole point of a dated receipt.
      date: receipt.paidAt,
      currency: currency,
      fxRate: fxRate,
      amountFx: amountFx,
      onlyNew: plan.fresh,
      along: (tx, _) async {
        paid = null;
        final paper = await tx.get(paperRef);
        final snap = await tx.get(invoiceRef);
        if (!snap.exists) {
          throw StateError('${invoice.number} no longer exists. Nothing was '
              'posted.');
        }
        final now = InvoiceDoc.fromMap(invoice.id, snap.data()!);
        if (invoiceChangesAccount(invoice, now)) {
          throw StateError(paymentAccountMoved(now));
        }
        // Recorded in the meantime, by the same press twice at once.
        if (paper.exists &&
            (!plan.documented ||
                money2(now.paidPkr) != money2(invoice.paidPkr))) {
          return () {};
        }
        // Cancelled, or paid by somebody else, since it was worked out.
        final error = paymentAmountError(
          amountPkr: plan.amountPkr,
          totalPkr: now.totalPkr,
          paidPkr: now.paidPkr,
          status: now.status,
        );
        if (error != null) {
          throw StateError('${invoice.number}: ${andNothingPosted(error)}');
        }
        final after = money2(now.paidPkr + plan.amountPkr);
        paid = (fromPkr: now.paidPkr, toPkr: after);
        return () {
          // Keyed on its own number, so it is never made twice.
          tx.set(paperRef, receipt.toMap(), SetOptions(merge: true));
          // The status is recomputed from the amounts (the editor's rule),
          // so a part payment reads 'partial' and the settling payment
          // 'paid'.
          tx.update(invoiceRef, {
            'status': statusAfterPayment(
              totalPkr: now.totalPkr,
              paidAfterPkr: after,
              status: now.status,
            ),
            'paidPkr': after,
            'paidAt':
                (receipt.paidAt ?? DateTime.now()).toUtc().toIso8601String(),
            'paymentMethod': receipt.paymentMethod,
          });
        };
      },
    );
    if (posted == AutoPostResult.blockedByVoid) {
      throw StateError(voidedReceiptText(receipt.number));
    }
    return paid;
  }

  /// Marks an invoice paid and issues its numbered receipt.
  Future<InvoiceDoc> markInvoicePaid(
      InvoiceDoc invoice, String method) async {
    // ── Two guards, both for money that was never received ────────────
    //
    // The button used to render for status == 'cancelled' (it only
    // hides on 'paid'), and the receipt amount was
    // `remaining > 0 ? remaining : invoice.totalPkr`. Together:
    //
    //   a fully-paid invoice is cancelled with a refund — books correct
    //   — somebody opens it later, sees "Mark paid" because the status
    //   is 'cancelled' and not 'paid', presses it, and `remaining` is
    //   ZERO so the fallback fires and posts a receipt for the FULL
    //   total. Cash overstated by the whole invoice, AR pushed that far
    //   negative, and the customer's statement shows a payment that
    //   never happened for money that was actually returned to them.
    //
    // A zero remaining is not a reason to invent an amount. It is a
    // reason to stop.
    final remaining = invoice.balancePkr;
    if (invoice.status == 'cancelled') {
      throw StateError(
          '${invoice.number} is cancelled. Raise a new invoice rather '
          'than marking a cancelled one paid — a receipt against it '
          'would post cash the customer never sent.');
    }
    if (remaining <= 0) {
      throw StateError(
          '${invoice.number} has nothing outstanding (PKR '
          '${invoice.paidPkr} of ${invoice.totalPkr} already received). '
          'Nothing was posted.');
    }
    final now = DateTime.now();
    // The plain RCP number, unless a receipt holds it: one corrected down
    // to a part payment, or one that was voided. The settling payment then
    // takes its own, or it would replace that receipt.
    final plain = receiptNumberForSettling(invoice.number, invoice.totalPkr,
        plainTaken: false);
    InvoiceDoc receiptOf(InvoiceDoc invoice, String number) {
      final split = number != plain;
      return InvoiceDoc(
        number: number,
        kind: 'receipt',
        partyType: invoice.partyType,
        agentId: invoice.agentId,
        customerName: invoice.customerName,
        agencyName: invoice.agencyName,
        phone: invoice.phone,
        email: invoice.email,
        dept: invoice.dept,
        serviceCategory: invoice.serviceCategory,
        // When an earlier receipt already stands, this one is for the
        // balance that arrived now, not for the whole invoice again.
        items: split
            ? [
                InvoiceItem(
                    title: 'Balance payment against ${invoice.number}',
                    unitPkr: remaining),
              ]
            : invoice.items,
        discountPkr: split ? 0 : invoice.discountPkr,
        discountPct: split ? 0 : invoice.discountPct,
        marginPkr: split ? 0 : invoice.marginPkr,
        taxPkr: split ? 0 : invoice.taxPkr,
        paidPkr: split ? remaining : invoice.totalPkr,
        status: 'paid',
        terms: invoice.terms,
        createdBy: _me?.email ?? '',
        paidAt: now,
        paymentMethod: method,
        relatedNumber: invoice.number,
      );
    }

    final (cashName, _) = _cashAccountFor(method);
    final plan = await _planPayment(
      invoice,
      amountPkr: remaining,
      debitAccountId: cashName == 'Bank Account' ? kBankId : kCashId,
      numbers: (invoice) => [
        for (final taken in [false, true])
          receiptNumberForSettling(invoice.number, invoice.totalPkr,
              plainTaken: taken),
      ],
      receipt: receiptOf,
    );
    final receipt = plan.receipt;
    final paid = await _postPayment(plan,
        description:
            'Payment ${invoice.number} — ${invoice.customerName} via $method');
    if (paid == null) return receipt;
    // Commit point passed: the invoice IS paid. The log note and the
    // push notification are best-effort from here — when they were
    // awaited bare, a failure in either reported "not marked paid"
    // for money that had already posted (audit P-16).
    _paymentHistory(invoice, receipt, remaining, method, paid);
    await _logBestEffort('payment',
        '${invoice.number} PAID (PKR ${invoice.totalPkr}, $method)');
    try {
      await pushNotification(
        title: 'Payment received — ${invoice.number}',
        body: '${invoice.customerName} · PKR ${invoice.totalPkr} '
            'via $method',
        type: 'payment',
        event: 'payment.received',
        dept: 'accounts',
        byEmail: _me?.email ?? '',
      );
    } catch (_) {
      // The payment stands; only its notification is missing.
    }
    return receipt;
  }

  /// What a receipt stands at in the ledger, and the invoice it paid;
  /// no invoice for money on account ([FinTxn.offInvoice]). [id] is that of
  /// its [entry]. Throws a sentence when either cannot be found.
  Future<
      ({
        num amountPkr,
        InvoiceDoc? invoice,
        String id,
        Map<String, dynamic> entry
      })> receiptInLedger(InvoiceDoc receipt) async {
    final found = await _db
        .collection('finTxns')
        .where('refNo', isEqualTo: receipt.number)
        .where('voucher', isEqualTo: VoucherType.receipt.name)
        .get();
    if (found.docs.isEmpty) {
      throw StateError('${receipt.number} has no entry in the ledger, so '
          'there is nothing to correct. Delete it and record the payment '
          'again.');
    }
    // Its own entry among those under its number: one somebody typed in
    // Vouchers under the same number is theirs, and is not corrected here
    // ([receiptsOwnEntries], as the deletion chooses). The first one found
    // used to be taken, and the typed one was changed.
    final all = [for (final d in found.docs) FinTxn.fromMap(d.id, d.data())];
    final own = receiptsOwnEntries(receipt.number, all).firstOrNull;
    if (own == null) {
      final one = all.length == 1;
      throw StateError('${receipt.number} has no entry of its own in the '
          'ledger: ${one ? 'the entry' : 'the ${all.length} entries'} under '
          'its number ${one ? 'was' : 'were'} typed in Vouchers, and '
          '${one ? 'it is' : 'they are'} not changed here. Delete the receipt '
          'and record the payment again.');
    }
    final entry = found.docs.firstWhere((d) => d.id == own.id).data();
    if (entry['voided'] == true) {
      throw StateError('The ledger entry of ${receipt.number} was voided. '
          'Record the payment again instead.');
    }
    // Its number is still that of a receipt of the invoice it was on.
    if (isOnAccount(entry)) {
      return (
        amountPkr: ((entry['amountPkr'] as num?) ?? 0),
        invoice: null,
        id: own.id,
        entry: entry,
      );
    }
    final of = await _invoiceOfReceipt(receipt, '${entry['invoiceId'] ?? ''}');
    final invoice = of.invoice;
    if (invoice == null) {
      throw StateError(of.note.isNotEmpty
          ? 'Not corrected: ${of.note}'
          : 'The invoice of ${receipt.number} was not found.');
    }
    return (
      amountPkr: ((entry['amountPkr'] as num?) ?? 0),
      invoice: invoice,
      id: own.id,
      entry: entry,
    );
  }

  void _refuseSettledAmount(InvoiceDoc receipt, Map<String, dynamic> entry) {
    if (!isSettledAtInvoiceRate(entry)) return;
    throw StateError(settledAmountText(receipt.number, '${entry['currency']}'));
  }

  /// Stops a correction of a receipt out of a closed month, or into one
  /// ([paidAt]): the database refuses it, and says no more than that.
  void _checkReceiptMonth(
      InvoiceDoc receipt,
      DocumentSnapshot<Map<String, dynamic>> books,
      Map<String, dynamic> entry,
      DateTime? paidAt) {
    final closed = _closedMonth(books.data(), [
      '${entry['date'] ?? ''}',
      if (paidAt != null) paidAt.toUtc().toIso8601String(),
    ]);
    if (closed != null) {
      throw StateError('${receipt.number} was not corrected: $closed is '
          'closed. Ask the CEO to reopen the month.');
    }
  }

  /// Corrects a receipt: amount, method, date and reference. The
  /// ledger entry, the receipt and the invoice's paid figure change in
  /// one step, and Paid by the difference to what the receipt stood at:
  /// money taken off, applied or received while this window was open
  /// stays counted as it is.
  Future<void> editReceipt(
    InvoiceDoc receipt, {
    required num amountPkr,
    required String method,
    required DateTime paidAt,
    String reference = '',
    ReceiptSeen? seen,
  }) async {
    final now = await receiptInLedger(receipt);
    // No invoice for money that stayed on account when its invoice went to
    // another one.
    final invoice = now.invoice;
    final words = '${now.entry['description'] ?? ''}';
    // The reference the receipt carries, cut exactly as it was written: the
    // one in its ledger words, else (a receipt recorded before the words
    // carried it) the one on its paper.
    final oldRef = referenceInWords(words).isNotEmpty
        ? referenceInWords(words)
        : referenceInNotes(receipt.notes);
    void check(num stood, InvoiceDoc? on) {
      final error = receiptEditError(
          amountPkr: amountPkr,
          oldAmountPkr: stood,
          totalPkr: on?.totalPkr,
          paidPkr: on?.paidPkr);
      if (error != null) {
        throw StateError('${receipt.number}: $error Nothing was changed.');
      }
    }

    check(now.amountPkr, invoice);
    if (amountPkr != now.amountPkr) {
      _refuseSettledAmount(receipt, now.entry);
      if (invoice == null) {
        try {
          await _refuseWhileApplied(now.id, {'amountPkr': amountPkr});
        } on StateError catch (e) {
          // The same refusal serves the Vouchers screen, which has a
          // narration; this window has a method and a reference.
          throw StateError(e.message.replaceFirst(
              'The date and narration can still be changed.',
              'The method, the date and the reference can still be changed.'));
        }
      }
    }
    final ref = reference.trim();
    final wasMethod = receipt.paymentMethod ?? '';
    final sameMethod = method == wasMethod;
    final receiptRef = _db.collection('invoices').doc(receipt.id);
    final invoiceRef =
        invoice == null ? null : _db.collection('invoices').doc(invoice.id);
    // The money stays in the account it was put in unless the method was
    // changed from a cash one to a bank one or the other way round: Bank
    // Transfer for Online / IBFT, or Bank Transfer for a cheque that went
    // into Meezan, keeps it where it is. It used to go to the till for every
    // method that was not Bank Transfer or Card.
    final wasIn = '${now.entry['debitAccountId'] ?? ''}';
    final wasCash =
        wasIn.isNotEmpty ? wasIn == kCashId : isCashMethod(wasMethod);
    final willBeCash = isCashMethod(method);
    final into = wasIn.isNotEmpty &&
            (sameMethod || method.isEmpty || wasCash == willBeCash)
        ? wasIn
        : willBeCash
            ? kCashId
            : kBankId;
    // Money that a cancellation paid back stays in the books, in the
    // account it was in: neither the amount nor the account of such a
    // receipt changes while the refund stands.
    final refundRefs = invoice == null
        ? const <DocumentReference<Map<String, dynamic>>>[]
        : await _refundRefsOf(invoice);
    if (amountPkr != now.amountPkr || into != wasIn) {
      await _refusePaidBack(FinTxn.fromMap(now.id, now.entry), invoice,
          refundRefs, delete: false);
    }
    // Money that came in riyals or dollars: its amount there follows the
    // rupees at the rate it was taken at, or the database refuses the two.
    final currency = '${now.entry['currency'] ?? 'PKR'}';
    final rate = ((now.entry['fxRate'] as num?) ?? 0).toDouble();
    final amountFx = currency == 'PKR' || rate <= 0 || amountPkr == now.amountPkr
        ? null
        : amountInCurrency(amountPkr, rate);
    // The exchange difference beside a receipt cleared at the invoice's
    // rate went into the same account on the same day.
    final beside = !isSettledAtInvoiceRate(now.entry)
        ? const <QueryDocumentSnapshot<Map<String, dynamic>>>[]
        : [
            for (final d in (await _db
                    .collection('finTxns')
                    .where('refNo', isEqualTo: 'FXD-${receipt.number}')
                    .get())
                .docs)
              if (d.data()['voided'] != true &&
                  d.data()['invoiceId'] == now.entry['invoiceId'])
                d,
          ];
    // The other receipts of the invoice: it shows the method and day of the
    // latest one that remains once this one is corrected.
    final others = invoice == null
        ? const <DocumentReference<Map<String, dynamic>>>[]
        : [
            for (final p in await _receiptPapersOf(invoice))
              if (p.id != receipt.id) p,
          ];
    final voidedNumbers = invoice == null
        ? const <String>{}
        : {
            for (final t in await _ownEntriesOf(invoice))
              if (t.voided) t.refNo,
          };
    // What else the invoice holds: its other entries and the money applied
    // to it. Read again inside the step; Paid never goes below them.
    final held = invoice == null
        ? null
        : await _moneyBeside(invoice, [FinTxn.fromMap(now.id, now.entry)],
            notDone: 'Not corrected');
    final posted = await _autoPost(
      invoiceId: invoice?.id,
      voucher: VoucherType.receipt,
      refNo: receipt.number,
      amountPkr: amountPkr,
      debitAccountId: into,
      creditAccountId: kAccountsReceivableId,
      entryId: now.id,
      description: correctedPaymentWords(
          invoice == null
              ? words
              : withAccountName(words,
                  invoiceNumber: invoice.number,
                  oldName: receipt.customerName,
                  newName: invoice.customerName),
          method: method,
          reference: ref,
          amountFx: amountFx,
          name: invoice?.customerName ?? receipt.customerName,
          oldReference: oldRef),
      currency: amountFx == null ? 'PKR' : currency,
      fxRate: rate,
      amountFx: amountFx ?? 0,
      dept: invoice?.dept,
      partyId: '${now.entry['partyId'] ?? ''}'.isEmpty
          ? await _invoicePartyId(invoice ?? receipt)
          : '${now.entry['partyId']}',
      date: paidAt,
      along: (tx, entry) async {
        final finTxns = _db.collection('finTxns');
        final [paper, books, ...on] = await Future.wait([
          tx.get(receiptRef),
          tx.get(_db.doc('settings/books')),
          if (invoiceRef != null) tx.get(invoiceRef),
          for (final p in others) tx.get(p),
          for (final r in refundRefs) tx.get(r),
          if (held != null) ...[
            for (final t in held.entries) tx.get(finTxns.doc(t.id)),
            for (final t in held.vouchers) tx.get(finTxns.doc(t.id)),
          ],
        ]);
        final snap = invoiceRef == null ? null : on.first;
        final rest = (invoiceRef == null ? on : on.skip(1)).toList();
        final papers = rest.take(others.length);
        List<FinTxn> found(
                Iterable<DocumentSnapshot<Map<String, dynamic>>> docs) =>
            [
              for (final d in docs)
                if (d.exists) FinTxn.fromMap(d.id, d.data()!),
            ];
        final refundsNow =
            found(rest.skip(others.length).take(refundRefs.length));
        final heldNow = rest.skip(others.length + refundRefs.length).toList();
        final entriesNow = found(heldNow.take(held?.entries.length ?? 0));
        final vouchersNow = found(heldNow.skip(held?.entries.length ?? 0));
        if (entry == null || !paper.exists || (snap != null && !snap.exists)) {
          throw StateError('${receipt.number} was deleted in the meantime. '
              'Nothing was changed.');
        }
        _checkReceiptMonth(receipt, books, entry, paidAt);
        final said = InvoiceDoc.fromMap(paper.id, paper.data()!);
        // Both as they stand now: somebody else may have corrected the
        // receipt, or changed Paid, since they were read above.
        final stood = (entry['amountPkr'] as num?) ?? 0;
        // The paper's figure: it and Paid are written together, and an
        // earlier version could leave the entry corrected and the paper not.
        // Paid follows from the paper's figure to the corrected one, and the
        // paper is written whenever it differs from it.
        final paperStood =
            money2(said.paidPkr) > 0 ? money2(said.paidPkr) : money2(stood);
        final live =
            snap == null ? null : InvoiceDoc.fromMap(snap.id, snap.data()!);
        // The entry's account, as it stands in this step: the invoice went to
        // another account with its money between the look-ups above and now,
        // and the entry would be written back onto the account it left.
        if (isOnAccount(entry) != (invoice == null) ||
            (live != null && invoiceChangesAccount(invoice!, live)) ||
            '${entry['partyId'] ?? ''}' != '${now.entry['partyId'] ?? ''}') {
          throw StateError('The invoice of ${receipt.number} went to another '
              'account in the meantime. Nothing was changed. Close this '
              'window and open the receipt again.');
        }
        check(paperStood, live);
        // Cancelled with a refund in the meantime: what was paid back stays.
        if (live != null &&
            live.status == 'cancelled' &&
            (amountPkr != stood || into != wasIn)) {
          final refund = _liveRefund(refundsNow, live, wasIn);
          if (refund != null) {
            throw StateError(refundedReceiptText(
                invoiceNumber: live.number,
                paidBackPkr: stood,
                on: refund.date,
                entry: refund.refNo,
                delete: false));
          }
        }
        // The receipt as the window found it (a caller without the window
        // saw the paper), or another desk corrected it in the meantime and
        // this window would write that over.
        final since = receiptChangedSince(seen ?? seenOnPaper(receipt),
            amountPkr: stood,
            accountId: '${entry['debitAccountId'] ?? ''}',
            method: said.paymentMethod ?? '',
            paidAt: said.paidAt,
            notes: said.notes,
            paperAmountPkr: said.paidPkr);
        if (since != null) throw StateError(since);
        final changed = amountPkr != stood || amountPkr != paperStood;
        // Its amount in riyals was worked out from what it stood at.
        if (stood != now.amountPkr && currency != 'PKR') {
          throw StateError('${receipt.number} changed just now. Nothing was '
              'corrected. Close this window and open the receipt again.');
        }
        return () {
          for (final d in beside) {
            tx.update(d.reference, {
              'date': paidAt.toUtc().toIso8601String(),
              // The database holds an entry against its invoice's department.
              if (snap != null) 'dept': snap.data()!['dept'],
              for (final side in ['debitAccountId', 'creditAccountId'])
                if (d.data()[side] == wasIn) side: into,
            });
          }
          tx.update(receiptRef, {
            // A method that was never recorded stays unrecorded.
            'paymentMethod': method.isEmpty ? said.paymentMethod : method,
            'paidAt': paidAt.toUtc().toIso8601String(),
            'notes': notesWithReference(said.notes, ref, oldReference: oldRef),
            // A corrected amount is printed as what it is: one payment
            // line.
            if (changed) ...{
              'items': [
                InvoiceItem(
                        title: amountFx != null && said.items.length == 1
                            ? withAmountFx(said.items.single.title, amountFx)
                            : said.onAccount
                                ? kOnAccountLine
                                : invoice == null
                                    ? 'Payment on account'
                                    : 'Payment against ${invoice.number}',
                        unitPkr: amountPkr)
                    .toMap(),
              ],
              'totalFx': ?amountFx,
              'discountPkr': 0,
              'discountPct': 0,
              'marginPkr': 0,
              'taxPkr': 0,
              'paidPkr': money2(amountPkr),
            },
          });
          if (live == null) return;
          // Paid by the difference, and never below the money that stands
          // on the invoice in this step: its other receipts, this one as
          // corrected, and the money applied to it where Paid counts that.
          // Typed down by hand, Paid went below zero. The advance is what
          // Paid holds beyond those, not what its entry says: a save that
          // takes the advance out while this runs has lowered Paid, and its
          // entry follows later. An invoice whose Paid counts its receipts
          // and none of the applied money (put right by hand before there
          // was Take off) goes on so.
          final ownNow = ownMoneyOf(live.number, [
            for (final t in entriesNow)
              // An entry somebody typed under one of its numbers is theirs.
              if (isInvoicesReceiptEntry(t,
                  invoiceNumber: live.number, invoiceId: live.id))
                t,
          ]);
          final appliedNow =
              appliedTotalPkr(appliedToInvoice(live.number, vouchersNow));
          final receiptsBeside = money2(ownNow.receiptsPkr);
          final beyond = money2(live.paidPkr - receiptsBeside - paperStood);
          final countsApplied = appliedNow <= 0 || beyond != 0;
          final floor = money2(
              receiptsBeside + amountPkr + (countsApplied ? appliedNow : 0));
          var paidAfter = money2(live.paidPkr - paperStood + amountPkr);
          if (paidAfter < floor) paidAfter = floor;
          // The invoice shows the method and day of the latest receipt
          // that remains, this one as corrected.
          final latest = latestReceipt([
                InvoiceDoc.fromMap(paper.id, {
                  ...paper.data()!,
                  'paymentMethod': method,
                  'paidAt': paidAt.toUtc().toIso8601String(),
                }),
                for (final d in papers)
                  if (d.exists) InvoiceDoc.fromMap(d.id, d.data()!),
              ].where((p) =>
                  !p.moneyOnAccount &&
                  !voidedNumbers.contains(p.number))) ??
              (method: method, paidAt: paidAt);
          final shown = <String, dynamic>{
            if (paidAfter != money2(live.paidPkr)) ...{
              'paidPkr': paidAfter,
              'status': statusAfterPayment(
                  totalPkr: live.totalPkr,
                  paidAfterPkr: paidAfter,
                  status: live.status),
            },
            if (latest.method != live.paymentMethod)
              'paymentMethod': latest.method,
            if (!sameMoment(latest.paidAt, live.paidAt))
              'paidAt': latest.paidAt?.toUtc().toIso8601String(),
          };
          if (shown.isNotEmpty) tx.update(snap!.reference, shown);
        };
      },
    );
    if (posted == AutoPostResult.blockedByVoid) {
      throw StateError('The ledger entry of ${receipt.number} was voided. '
          'Record the payment again instead.');
    }
    final changed = amountPkr != now.amountPkr;
    await _logBestEffort(
        'payment',
        '${receipt.number} corrected: PKR ${now.amountPkr} to '
            'PKR $amountPkr, $method');
    String day(DateTime d) => DateFormat('d MMM yyyy').format(d.toLocal());
    final paidOn = day(receipt.paidAt ?? paidAt);
    final change = <FieldChange>[
      if (changed)
        (
          field: 'Amount',
          from: 'Rs ${money(now.amountPkr)}',
          to: 'Rs ${money(amountPkr)}'
        ),
      if (!sameMethod)
        (field: 'Method', from: receipt.paymentMethod ?? '', to: method),
      if (paidOn != day(paidAt))
        (field: 'Paid on', from: paidOn, to: day(paidAt)),
      if (oldRef != ref) (field: 'Reference', from: oldRef, to: ref),
    ];
    for (final (rid, num, kind) in [
      (receipt.id, receipt.number, 'receipt'),
      if (invoice != null) (invoice.id, invoice.number, 'invoice'),
    ]) {
      unawaited(addRecordHistory(
          recordId: rid,
          number: num,
          kind: kind,
          action: 'receipt corrected',
          changes: change,
          note: '${receipt.number} corrected'));
    }
  }

  /// Records ONE instalment payment against an invoice and issues its
  /// dated receipt (audit M9: part payments used to exist only as a
  /// cumulative Paid-field edit — no dated receipt, no reference, no
  /// per-instalment record).
  ///
  /// This is `markInvoicePaid` generalised to a part amount, NOT a
  /// second ledger path: the same receipt voucher (Dr Cash/Bank, Cr
  /// Accounts Receivable, same party, same dept), written in the same
  /// one step with the receipt document and the invoice's Paid, and the
  /// same amount refusals.
  ///
  /// Two things differ, both forced by instalments being several:
  /// the receipt reference is per-instalment (`<RCP>-P<paid-so-far>`,
  /// see invoice_payment.dart — a shared reference would make
  /// autoPost overwrite the previous instalment instead of adding),
  /// and the receipt document carries ONE line for the amount
  /// received, so its total — the figure the receipt PDF prints as
  /// "Amount received" and the Collected headline sums — is this
  /// instalment, not the whole invoice.
  ///
  /// Refused when Paid changed after [invoice] was read, unless it was
  /// this very payment that changed it: pressing twice records it once.
  Future<InvoiceDoc> recordInvoicePayment(
    InvoiceDoc invoice, {
    required num amountPkr,
    required String method,
    required DateTime paidAt,
    String reference = '',
    String? accountId,
    String payerName = '',
    String remarks = '',
    String currency = 'PKR',
    double fxRate = 0,
    num amountFx = 0,
  }) async {
    final payment = _Payment(
        currency: currency,
        fxRate: fxRate,
        method: method,
        paidAt: paidAt,
        reference: reference,
        accountId: accountId,
        payerName: payerName,
        remarks: remarks);
    await refuseClosedDay(paidAt, notDone: 'Not recorded');
    final plan = await _planInvoicePayment(
        invoice, payment, amountPkr, amountFx: amountFx);
    await _recordInvoicePayment(plan, payment, amountFx: amountFx);
    return plan.receipt;
  }

  /// The unpaid invoices of an account, asked for by the account: a screen
  /// holds the newest papers only, and an older invoice is owed as much.
  ///
  /// An agent's go by his id; a customer's, and those of an agent whose name
  /// was typed, by the [names] and the [phones] the invoices carry. Questions
  /// of equality only, so no index is needed for them. An invoice of another
  /// account of the same name may be among the answers: whose it is, the
  /// caller says as the books do. The server is asked, never what this
  /// browser remembers: a lost connection is no answer.
  Future<List<InvoiceDoc>> unpaidInvoicesOf({
    String agentId = '',
    Set<String> names = const {},
    Set<String> phones = const {},
  }) async {
    final found = await Future.wait([
      for (final (field, value) in [
        ('agentId', agentId),
        for (final name in names) ('customerName', name),
        for (final phone in phones) ('phone', phone),
      ])
        if (value.trim().isNotEmpty)
          for (final status in const ['unpaid', 'partial'])
            _db
                .collection('invoices')
                .where(field, isEqualTo: value)
                .where('status', isEqualTo: status)
                .get(const GetOptions(source: Source.server)),
    ]);
    return {
      for (final answer in found)
        for (final d in answer.docs) d.id: InvoiceDoc.fromMap(d.id, d.data()),
    }.values.toList();
  }

  /// The unpaid invoices that stand on the account [partyId], asked for by
  /// their sales: a customer's invoice carries the name and phone that were
  /// typed, and one that is spelled another way than his account is not found
  /// by them ([unpaidInvoicesOf]). The server is asked here too.
  Future<List<InvoiceDoc>> unpaidInvoicesStandingOn(String partyId) async {
    const server = GetOptions(source: Source.server);
    final sales = await _db
        .collection('finTxns')
        .where('partyId', isEqualTo: partyId)
        .where('voucher', isEqualTo: VoucherType.sale.name)
        .get(server);
    // A sale names its invoice by the id; two invoices may carry one number.
    final ids = <String>{}, numbers = <String>{};
    final all = {
      for (final d in sales.docs)
        if (d.data()['voided'] != true) '${d.data()['refNo'] ?? ''}',
    }.where((n) => n.isNotEmpty).toList();
    for (final d in sales.docs) {
      if (d.data()['voided'] == true) continue;
      final of = '${d.data()['invoiceId'] ?? ''}';
      of.isEmpty ? numbers.add('${d.data()['refNo'] ?? ''}') : ids.add(of);
    }
    final found = await Future.wait([
      // As many numbers as one question takes.
      for (var i = 0; i < all.length; i += 30)
        _db
            .collection('invoices')
            .where('number', whereIn: all.skip(i).take(30).toList())
            .get(server),
    ]);
    return [
      for (final answer in found)
        for (final d in answer.docs)
          if (InvoiceDoc.fromMap(d.id, d.data()) case final invoice
              when (ids.contains(d.id) || numbers.contains(invoice.number)) &&
                  invoice.kind == 'invoice' &&
                  invoice.status != 'cancelled' &&
                  invoice.balancePkr > 0)
            invoice,
    ];
  }

  /// ONE payment shared over several invoices of the same account.
  ///
  /// Each invoice takes its share through the one receipt path (its own
  /// ledger entry, its own paid figure), and every share carries the
  /// same combined receipt number [group], so the statement, the ledger
  /// and the printed receipt show them as one payment. A share already
  /// posted is not posted twice: the same shares sent again after a
  /// failure ([CombinedPaymentStopped]) carry on from where it stopped.
  ///
  /// [onAccount] is what of the payment is on no invoice: all of it when
  /// there are no shares. It is posted last, its entry and its receipt in one
  /// step, under the payment's own number ([_planOnAccount]), and its receipt
  /// is the last one answered.
  ///
  /// [receivedPkr] is the whole payment. The parts that are sent and what
  /// the books hold under [group] already, on other invoices or on account,
  /// may not come to more than that: an invoice its share paid in full is not
  /// in a list of unpaid invoices any more, and the payment shared out afresh
  /// over the ones that are left, or kept on account, would post its money
  /// twice.
  Future<List<InvoiceDoc>> recordCombinedPayment(
    List<({InvoiceDoc invoice, num amountPkr})> shares, {
    required String group,
    required String method,
    required DateTime paidAt,
    String reference = '',
    String? accountId,
    String payerName = '',
    String remarks = '',
    String currency = 'PKR',
    double fxRate = 0,
    num? receivedPkr,
    OnAccountPart? onAccount,
  }) async {
    final fx = currency != 'PKR' && fxRate > 0;
    final live = [
      for (final s in shares)
        if (s.amountPkr > 0) s,
    ];
    final stays = onAccount != null && onAccount.amountPkr > 0;
    if (live.isEmpty && !stays) throw StateError('Nothing to post.');
    final me = _me;
    final noRight = me == null
        ? null
        : noReceiptRightText(me, onInvoices: live.isNotEmpty);
    if (noRight != null) throw StateError(noRight);
    await refuseClosedDay(paidAt, notDone: 'Not recorded');
    final OnAccountPart? rest = !stays
        ? null
        : (
            account: live.isEmpty
                ? onAccount.account
                : await _accountOfShares(
                    [for (final s in live) s.invoice], onAccount.account),
            amountPkr: money2(onAccount.amountPkr),
          );
    final number = await _numberOfPayment(group);
    final total = money2(live.fold<num>(
        rest?.amountPkr ?? 0, (a, s) => a + s.amountPkr));
    if (receivedPkr != null) {
      final held = await _heldUnder(
          number, {for (final s in live) s.invoice.number},
          onAccountSent: rest != null);
      if (held.pkr > 0 && money2(held.pkr + total) > money2(receivedPkr)) {
        throw StateError(combinedTooMuchText(
            group: number,
            heldPkr: held.pkr,
            heldOn: held.on,
            onAccount: held.onAccount,
            sentPkr: total,
            receivedPkr: receivedPkr));
      }
    }
    final payment = _Payment(
        method: method,
        paidAt: paidAt,
        reference: reference,
        accountId: accountId,
        payerName: payerName,
        remarks: remarks,
        currency: fx ? currency : 'PKR',
        fxRate: fx ? fxRate : 0,
        group: number);
    num fxOf(num amountPkr) => fx ? amountInCurrency(amountPkr, fxRate) : 0;
    // Every part is worked out before the first is posted: one that is
    // refused stops them all with nothing in the ledger.
    final worked = await Future.wait<Object>([
      for (final s in live)
        _planInvoicePayment(s.invoice, payment, s.amountPkr,
            amountFx: fxOf(s.amountPkr)),
      if (rest != null)
        _planOnAccount(rest, payment,
            amountFx: fxOf(rest.amountPkr), beside: live.isNotEmpty),
    ]);
    final plans = worked.whereType<_PaymentPlan>().toList();
    final receipts = <InvoiceDoc>[];
    CombinedPaymentStopped stoppedAt(String invoiceNumber, Object e) {
      final done = [
        for (final p in plans.take(receipts.length))
          (invoiceNumber: p.invoice.number, amountPkr: p.amountPkr),
      ];
      return CombinedPaymentStopped(
          combinedStoppedText(
              posted: done,
              leftPkr: money2(
                  total - done.fold<num>(0, (a, p) => a + p.amountPkr)),
              atInvoice: invoiceNumber,
              why: e.toString().contains('permission-denied')
                  ? 'the database refused it'
                  : e is FirebaseException || e is TimeoutException
                      ? 'the connection failed'
                      : 'the posting stopped'),
          posted: receipts);
    }

    var posted = 0;
    for (final plan in plans) {
      try {
        final recorded = await _recordInvoicePayment(plan, payment,
            amountFx: fxOf(plan.amountPkr), notify: false);
        if (recorded) posted++;
      } catch (e) {
        throw stoppedAt(plan.invoice.number, e);
      }
      receipts.add(plan.receipt);
    }
    if (rest != null) {
      try {
        var plan = worked.whereType<_OnAccountPlan>().single;
        // An account nobody had yet was opened by the first share: what stays
        // goes there, not on a second one of the same name.
        if (plan.opens != null && live.isNotEmpty) {
          plan = await _planOnAccount(rest, payment,
              amountFx: fxOf(rest.amountPkr), beside: true);
        }
        final (:receipt, :recorded) = await _postOnAccount(plan, rest, payment,
            amountFx: fxOf(rest.amountPkr), beside: live.isNotEmpty);
        if (recorded) posted++;
        receipts.add(receipt);
      } on StateError catch (e) {
        // Refused in words with nothing of the payment in the ledger: the
        // words say more than "the posting stopped".
        if (receipts.isEmpty) rethrow;
        throw stoppedAt('', e);
      } catch (e) {
        throw stoppedAt('', e);
      }
    }
    // The same press twice: all of it was recorded, and told, before.
    if (posted == 0) return receipts;
    final under = receipts.last.receiptGroup;
    final who = live.isEmpty
        ? rest!.account.name.trim()
        : live.first.invoice.customerName;
    final went = paymentWentText(live.length, onAccount: rest != null);
    await _logBestEffort(
        'payment',
        live.isEmpty
            ? 'Payment on account $under: PKR $total ($method) — $who'
            : 'Combined receipt $under: PKR $total ($method) $went — '
                '${[
                for (final s in live) '${s.invoice.number} PKR ${s.amountPkr}',
                if (rest != null) 'on account PKR ${rest.amountPkr}',
              ].join(', ')}');
    try {
      await pushNotification(
        title: 'Payment received — $under',
        body: paymentBellText(who, total, method,
            went: went, waits: !canApprovePostings),
        type: 'payment',
        event: 'payment.received',
        dept: 'accounts',
        byEmail: _me?.email ?? '',
      );
    } catch (_) {
      // The payment stands; only its notification is missing.
    }
    return receipts;
  }

  /// The account what stays of a payment goes on when it has shares: the one
  /// its [invoices] stand on ([_standsOn]), whatever account was [asked] for.
  ///
  /// The window knows the accounts by name and phone. The sale of an invoice
  /// may stand on another one of the same phone, an agent's or one that is
  /// switched off: its share went there, the rest stayed with the account
  /// that was asked for, and could be applied to none of his invoices.
  ///
  /// Refused in words when the invoices stand on several accounts, or when
  /// the one that was asked for was deleted.
  Future<Party> _accountOfShares(
      List<InvoiceDoc> invoices, Party asked) async {
    final parties = _db.collection('parties');
    final on = await Future.wait([for (final i in invoices) _standsOn(i)]);
    final ids = {...on.nonNulls};
    if (ids.length > 1) {
      final names = {for (final id in ids) id: await _partyName(id)};
      throw StateError(severalAccountsText([
        for (final (i, d) in invoices.indexed)
          if (on[i] case final id?)
            '${d.number} is on the account of ${names[id]}',
      ]));
    }
    final id = ids.firstOrNull;
    if (id == null || id == asked.id) return asked;
    if (asked.id.isNotEmpty && !(await parties.doc(asked.id).get()).exists) {
      throw StateError(accountGoneText(asked.name.trim()));
    }
    final account = (await parties.doc(id).get()).data();
    return account == null ? asked : Party.fromMap(id, account);
  }

  /// The number the whole payment goes under: [group], made from the time of
  /// day, or the next free one when somebody else's payment has it (two desks
  /// in one second). The ledger gathers the parts of a payment by its number,
  /// so it is settled before the first of them is posted.
  ///
  /// A payment of this login that is there already, from an earlier press,
  /// keeps the number it was given.
  Future<String> _numberOfPayment(String group) async {
    final [papers, entries] = await Future.wait([
      for (final (col, field) in [
        ('invoices', 'receiptGroup'),
        ('finTxns', 'refNo'),
      ])
        _db
            .collection(col)
            .where(field, isGreaterThanOrEqualTo: group)
            .where(field, isLessThan: '$group\uf8ff')
            .get(),
    ]);
    final numbers = [
      for (final d in papers.docs) '${d.data()['receiptGroup']}',
      for (final d in entries.docs) '${d.data()['refNo']}',
    ];
    final mine = {
      for (final d in papers.docs)
        if (d.data()['createdBy'] == (_me?.email ?? ''))
          '${d.data()['receiptGroup']}',
    }.where((n) => isNumberOfPayment(n, group));
    return mine.firstOrNull ?? freePaymentNumber(group, numbers);
  }

  /// What the books hold under the combined receipt [group] on invoices
  /// other than [sent], and on account: how much, and where. Receipts this
  /// login posted: a receipt number is made from the time of day, and
  /// somebody else may have come to the same one in the same second.
  ///
  /// [onAccountSent]: a part on account is sent now as well. The one the
  /// books hold is then that part, not money beside it, and
  /// [_planOnAccount] says whether it is the same.
  Future<({num pkr, List<String> on, bool onAccount})> _heldUnder(
      String group, Set<String> sent,
      {bool onAccountSent = false}) async {
    final papers = await _db
        .collection('invoices')
        .where('receiptGroup', isEqualTo: group)
        .get();
    num pkr = 0;
    final on = <String>[];
    var onAccount = false;
    for (final d in papers.docs) {
      final receipt = InvoiceDoc.fromMap(d.id, d.data());
      final invoice = receipt.relatedNumber ?? '';
      if (sent.contains(invoice) ||
          receipt.onAccount && onAccountSent ||
          receipt.createdBy != (_me?.email ?? '')) {
        continue;
      }
      // A receipt that was voided since holds nothing.
      final entries = await _db
          .collection('finTxns')
          .where('refNo', isEqualTo: receipt.number)
          .where('voucher', isEqualTo: VoucherType.receipt.name)
          .get();
      final live = [
        for (final e in entries.docs)
          if (e.data()['voided'] != true) e.data()['amountPkr'] as num? ?? 0,
      ];
      if (live.isEmpty) continue;
      pkr += live.fold<num>(0, (a, b) => a + b);
      if (receipt.moneyOnAccount) {
        onAccount = true;
      } else {
        on.add(invoice);
      }
    }
    return (pkr: money2(pkr), on: on, onAccount: onAccount);
  }

  /// Works out the part of a payment that stays on the account, without
  /// writing anything: whose account it is, and the number its receipt takes.
  /// [beside] says that the payment has shares on invoices as well.
  ///
  /// What this login holds on account under the number of the payment is this
  /// part, from an earlier press: the same again is done, and answered with
  /// the receipt that is there; anything else is refused, or the money would
  /// be posted twice. The number is the payment's own ([_numberOfPayment]);
  /// one that somebody else's payment has taken since stays theirs, and the
  /// next free one is taken.
  Future<_OnAccountPlan> _planOnAccount(OnAccountPart part, _Payment p,
      {num amountFx = 0, bool beside = false}) async {
    final name = part.account.name.trim();
    final parties = _db.collection('parties');
    var partyId = part.account.id;
    Party? opens;
    if (partyId.isNotEmpty) {
      if (!(await parties.doc(partyId).get()).exists) {
        throw StateError(accountGoneText(name));
      }
    } else {
      final found = await _findPartyId(name: name, phone: part.account.phone);
      if (found == null) {
        opens = Party(
            name: name,
            type: part.account.type,
            phone: part.account.phone.trim(),
            email: part.account.email.trim());
      }
      partyId = found ?? parties.doc().id;
    }
    final [entries, papers] = await Future.wait([
      for (final (col, field) in [
        ('finTxns', 'refNo'),
        ('invoices', 'number'),
      ])
        _db
            .collection(col)
            .where(field, isGreaterThanOrEqualTo: p.group)
            .where(field, isLessThan: '${p.group}\uf8ff')
            .get(),
    ]);
    final receipts = {
      for (final d in papers.docs)
        '${d.data()['number']}': InvoiceDoc.fromMap(d.id, d.data()),
    };
    InvoiceDoc receipt(String number) => _onAccountReceipt(part, p, number,
        partyId: partyId, amountFx: amountFx, beside: beside);
    final mine = [
      for (final d in entries.docs)
        if (d.data()['onAccount'] == true &&
            d.data()['createdBy'] == (_me?.email ?? 'auto-post') &&
            isNumberOfPayment('${d.data()['refNo']}', p.group))
          FinTxn.fromMap(d.id, d.data()),
    ];
    if (mine.isNotEmpty) {
      final there = mine.where((t) => !t.voided).firstOrNull;
      if (there == null) {
        throw StateError(voidedOnAccountText(mine.first.refNo));
      }
      final paper = receipts[there.refNo];
      if (paper == null ||
          there.amountPkr != part.amountPkr ||
          there.partyId != partyId ||
          there.debitAccountId != _debitAccountOf(p) ||
          !samePayment(paper, receipt(there.refNo))) {
        throw StateError(onAccountPostedText(
            paper?.customerName ?? name, there.refNo, there.amountPkr));
      }
      return _OnAccountPlan(receipt: paper, partyId: partyId, done: true);
    }
    return _OnAccountPlan(
      receipt: receipt(freePaymentNumber(p.group, [
        for (final d in entries.docs) '${d.data()['refNo']}',
        ...receipts.keys,
      ])),
      partyId: partyId,
      opens: opens,
    );
  }

  /// The receipt for the part of a payment that stays on the account: one
  /// line, on no invoice. It is of the payment its shares are of; one that
  /// has none ([beside]) goes under the receipt's own [number], whichever
  /// that came to be.
  InvoiceDoc _onAccountReceipt(OnAccountPart part, _Payment p, String number,
      {required String partyId, num amountFx = 0, bool beside = false}) {
    final who = part.account;
    final fx = p.currency != 'PKR' && amountFx > 0;
    return InvoiceDoc(
      number: number,
      kind: 'receipt',
      onAccount: true,
      partyType: who.isAgent ? 'b2b' : 'b2c',
      agentId: who.isAgent ? partyId : '',
      customerName: who.name.trim(),
      agencyName: who.isAgent ? who.name.trim() : '',
      phone: who.phone.trim(),
      email: who.email.trim(),
      dept: Department.accounts.id,
      items: [
        InvoiceItem(
            title: '$kOnAccountLine'
                '${fx ? ': ${p.currency} $amountFx at ${p.fxRate}' : ''}',
            unitPkr: part.amountPkr),
      ],
      currency: fx ? p.currency : 'PKR',
      fxRate: fx ? '${p.fxRate}' : '',
      totalFx: fx ? amountFx : 0,
      rateSource: fx ? 'daily' : '',
      paidPkr: part.amountPkr,
      status: 'paid',
      notes: _receiptNotes(p, combined: beside),
      payerName: p.payer,
      receiptGroup: beside ? p.group : number,
      createdBy: _me?.email ?? '',
      paidAt: p.paidAt,
      paymentMethod: p.method,
    );
  }

  /// Records what [_planOnAccount] worked out: the ledger entry, the receipt
  /// and, when nobody had it yet, the account, in ONE step. Answers the
  /// receipt, and whether it was recorded now.
  ///
  /// When the number was taken between the look-up and the step, all of it is
  /// looked up again: the same press twice is then found done, and another
  /// desk's payment leaves this one the next number.
  Future<({InvoiceDoc receipt, bool recorded})> _postOnAccount(
      _OnAccountPlan plan, OnAccountPart part, _Payment p,
      {num amountFx = 0, bool beside = false}) async {
    for (var turn = 1;; turn++) {
      final receipt = plan.receipt;
      if (plan.done) return (receipt: receipt, recorded: false);
      final paperRef = _db.collection('invoices').doc(receipt.number);
      final partyRef = _db.collection('parties').doc(plan.partyId);
      final opens = plan.opens;
      final data = receipt.toMap();
      // The answer to this very step was lost, and the library ran it again:
      // it found its own work.
      var landed = false;
      try {
        final posted = await _autoPost(
          voucher: VoucherType.receipt,
          refNo: receipt.number,
          amountPkr: part.amountPkr,
          debitAccountId: _debitAccountOf(p),
          creditAccountId: kAccountsReceivableId,
          // The words carry the number of the payment, as its shares' do.
          description: 'Payment on account — ${receipt.customerName}'
              '${_cameBy(p, amountFx: amountFx, receipt: receipt.receiptGroup)}',
          partyId: plan.partyId,
          onAccount: true,
          // The day the money arrived.
          date: p.paidAt,
          currency: p.currency,
          fxRate: p.fxRate,
          amountFx: amountFx,
          onlyNew: true,
          along: (tx, there) async {
            final paper = await tx.get(paperRef);
            final party = await tx.get(partyRef);
            landed = there != null && sameRecord(paper.data(), data);
            if (landed) return () {};
            if (there != null || paper.exists) {
              throw _NumberTaken(receipt.number);
            }
            if (opens == null && !party.exists) {
              throw StateError(accountGoneText(receipt.customerName));
            }
            return () {
              if (opens != null) tx.set(partyRef, opens.toMap());
              tx.set(paperRef, data);
            };
          },
        );
        if (posted == AutoPostResult.posted || landed) {
          unawaited(addRecordHistory(
              recordId: receipt.number,
              number: receipt.number,
              kind: 'receipt',
              action: 'payment',
              note: 'Rs ${money(part.amountPkr)} received on account via '
                  '${p.method}, receipt ${receipt.number}'));
          return (receipt: receipt, recorded: true);
        }
        // Voided in between: looked up again below.
      } on _NumberTaken {
        if (turn == 9) rethrow;
      }
      plan = await _planOnAccount(part, p, amountFx: amountFx, beside: beside);
    }
  }

  /// Allocate excess (unallocated) money already received on [txn]
  /// to [invoice]: the voucher records the link and the invoice paid
  /// figure/status catch up, in one transaction re-reading both, so
  /// the same rupee can never be allocated twice and the ledger —
  /// where the money already sits — is not posted a second time.
  Future<void> allocateExcessAmount({
    required FinTxn txn,
    required InvoiceDoc invoice,
    required num amountPkr,
  }) async {
    final amount = money2(amountPkr);
    // The voucher's allocations as the first turn found them. A later turn
    // that finds exactly the one it wrote in between has nothing left to do:
    // the answer to the first was lost, and the library ran the body again.
    // Counted again, one press stood twice on the voucher.
    List<({String invoiceNumber, num amountPkr})>? first;
    // The invoice's own sale entry: the account it stands on is the account
    // whose money may be applied (the window offers by it too). Found here,
    // read again inside the step.
    final sales = await _db
        .collection('finTxns')
        .where('refNo', isEqualTo: invoice.number)
        .where('voucher', isEqualTo: VoucherType.sale.name)
        .get();
    await _inTransaction((tx) async {
      final txnRef = _db.collection('finTxns').doc(txn.id);
      final invRef = _db.collection('invoices').doc(invoice.id);
      final txnSnap = await tx.get(txnRef);
      final invSnap = await tx.get(invRef);
      final books = await tx.get(_db.doc('settings/books'));
      final salesNow = [
        for (final d in sales.docs)
          if ((await tx.get(d.reference)).data() case final data?)
            FinTxn.fromMap(d.id, data),
      ];
      if (!txnSnap.exists) {
        throw StateError('Not applied: ${voucherName(txn)} was deleted in '
            'the meantime.');
      }
      if (!invSnap.exists) {
        throw StateError('Not applied: ${invoice.number} was deleted in the '
            'meantime.');
      }
      final liveTxn = FinTxn.fromMap(txn.id, txnSnap.data()!);
      final liveInv = InvoiceDoc.fromMap(invoice.id, invSnap.data()!);
      final were = liveTxn.invoiceAllocations;
      if (first == null) {
        first = were;
      } else if (_justApplied(first!, were, liveInv.number, amount)) {
        return;
      }
      // Voided on another screen while this window was open: its money
      // is not in the books any more.
      if (liveTxn.voided) {
        throw StateError('Not applied: ${voucherName(liveTxn)} was voided.');
      }
      // Money of a closed month: the database refuses the write, and the
      // refusal read as a missing permission.
      final closed = _closedMonth(
          books.data(), [liveTxn.date.toUtc().toIso8601String()]);
      if (closed != null) {
        throw StateError(closedMonthText('Not applied', closed));
      }
      // Given to another account since the window was opened (for an
      // invoice outside the loaded list the window never refreshes): the
      // money would go on another account's invoice.
      if (invoiceChangesAccount(invoice, liveInv)) {
        throw StateError(invoiceMovedMeanwhile(liveInv));
      }
      // Only money of the account the invoice's sale stands on; without a
      // sale entry, of the account saved on the invoice. Two customers of
      // one name: the window used to offer the other one's money.
      final saleOn = salesNow
          .where((s) => !s.voided && (s.partyId ?? '').isNotEmpty)
          .map((s) => s.partyId!)
          .firstOrNull;
      final accountOf = saleOn ?? (liveInv.agentId.isNotEmpty ? liveInv.agentId : null);
      final moneyOf = liveTxn.partyId ?? '';
      if (accountOf != null && moneyOf.isNotEmpty && moneyOf != accountOf) {
        throw _NotThisAccount(accountOf, moneyOf);
      }
      final source = ExcessSource(
          liveTxn, money2(liveTxn.amountPkr),
          money2(liveTxn.allocatedToInvoicesPkr));
      final error = allocationError(
          source: source, invoice: liveInv, amountPkr: amount);
      if (error != null) throw StateError(error);
      tx.update(txnRef, {
        'invoiceAllocations': [
          for (final a in liveTxn.invoiceAllocations)
            {'invoiceNumber': a.invoiceNumber, 'amountPkr': money2(a.amountPkr)},
          {'invoiceNumber': liveInv.number, 'amountPkr': amount},
        ],
      });
      final paid = money2(liveInv.paidPkr + amount);
      tx.update(invRef, {
        'paidPkr': paid,
        'status': statusAfterAllocation(liveInv, amount),
        if (paid >= liveInv.totalPkr)
          'paidAt': DateTime.now().toUtc().toIso8601String(),
      });
    }).onError<_NotThisAccount>((e, _) async {
      // Said with the names, read outside the step.
      final (account, money) =
          await (_partyName(e.accountId), _partyName(e.moneyOf)).wait;
      throw StateError('Not applied: ${voucherName(txn)} is money of $money, '
          'and ${invoice.number} is on the account of $account. Money is '
          'applied only to an invoice of the account it was received on.');
    });
    final ref = txn.refNo.isEmpty ? txn.id : txn.refNo;
    // A credit note, a journal or a transfer is not a payment, and the
    // history does not call it one.
    final credited = txn.voucher != VoucherType.receipt;
    unawaited(addRecordHistory(
        recordId: invoice.id,
        number: invoice.number,
        kind: 'invoice',
        action: credited ? 'credited' : 'payment',
        changes: [
          (field: 'Paid', from: 'Rs ${money(invoice.paidPkr)}',
              to: 'Rs ${money(invoice.paidPkr + amount)}'),
        ],
        note: credited
            ? 'Rs ${money(amount)} credited from ${excessLabel(txn)} $ref '
                '(Excess Amount)'
            : 'Rs ${money(amount)} allocated from excess payment $ref'));
  }

  /// How an account is named in a sentence: its kind and its name, with its
  /// phone, because two accounts may share a name; the id when it cannot be
  /// read.
  Future<String> _partyName(String id) async {
    try {
      final data = (await _db.collection('parties').doc(id).get()).data();
      if (data == null) return id;
      final p = Party.fromMap(id, data);
      final kind = switch (p.type) {
        'agent' => 'the agent ',
        'customer' => 'the customer ',
        'vendor' => 'the vendor ',
        _ => 'the account ',
      };
      final phone = p.phone.trim();
      return '$kind${p.name.trim()}${phone.isEmpty ? '' : ' ($phone)'}';
    } catch (_) {
      return id;
    }
  }

  /// Whether [now] is [before] with exactly one allocation of [amountPkr] to
  /// [invoiceNumber] added at the end: what one turn of [allocateExcessAmount]
  /// writes.
  static bool _justApplied(
      List<({String invoiceNumber, num amountPkr})> before,
      List<({String invoiceNumber, num amountPkr})> now,
      String invoiceNumber,
      num amountPkr) {
    if (now.length != before.length + 1) return false;
    for (var i = 0; i < before.length; i++) {
      if (now[i].invoiceNumber != before[i].invoiceNumber ||
          money2(now[i].amountPkr) != money2(before[i].amountPkr)) {
        return false;
      }
    }
    return now.last.invoiceNumber == invoiceNumber &&
        money2(now.last.amountPkr) == money2(amountPkr);
  }

  /// Takes the money [txn] applied to [invoice] off it again: the whole
  /// amount, whether it was applied once or more often. The voucher loses
  /// its link to the invoice, so its money is waiting on the account once
  /// more, and the invoice's Paid goes down by the same amount. Nothing
  /// is posted: the money itself never moved. On an invoice that was put
  /// right by hand before there was Take off, Paid stays: it does not
  /// count this money any more ([paidAfterTakeOff]).
  ///
  /// Refused on a cancelled invoice, whose money was refunded when it was
  /// cancelled, and for a voucher of a closed month ([books], fetched by
  /// the caller; the database refuses it too). It works on a voucher that
  /// is void already, which could happen before voiding was refused.
  Future<void> takeOffExcessAllocation({
    required FinTxn txn,
    required InvoiceDoc invoice,
    Books? books,
  }) async {
    final name = voucherName(txn);
    if (books?.isClosed(txn.date) ?? false) {
      final month = monthName(monthKey(txn.date));
      throw StateError('$name is dated '
          '${DateFormat('d MMM yyyy').format(txn.date)} and $month is '
          'closed, so its money cannot be taken off. Ask the CEO to reopen '
          '${month.split(' ').first}.');
    }
    // Taken off with what the invoice holds besides: its own entries and
    // the other vouchers applied to it (paidAfterTakeOff). They are read
    // after Paid and used only while Paid is still the same; otherwise it
    // starts afresh.
    ({num off, num from, num to})? done;
    for (var turn = 1; done == null; turn++) {
      try {
        done = await _takeOff(txn, invoice, name);
      } on _PaidMoved {
        if (turn == 3) {
          throw StateError('Not taken off: Paid on ${invoice.number} is '
              'being changed by somebody else. Try again in a minute.');
        }
      }
    }
    unawaited(addRecordHistory(
        recordId: invoice.id,
        number: invoice.number,
        kind: 'invoice',
        action: 'taken off',
        changes: [
          (field: 'Paid', from: 'Rs ${money(done.from)}',
              to: 'Rs ${money(done.to)}'),
        ],
        note: 'Rs ${money(done.off)} from '
            '${txn.refNo.isEmpty ? txn.id : txn.refNo} taken off '
            '(Excess Amount)'));
  }

  /// One try of [takeOffExcessAllocation]; [name] is the voucher's. Throws
  /// [_PaidMoved], with nothing written, when Paid changed while it was
  /// worked out.
  Future<({num off, num from, num to})> _takeOff(
      FinTxn txn, InvoiceDoc invoice, String name) async {
    final vouchers = _db.collection('finTxns');
    final txnRef = vouchers.doc(txn.id);
    final invRef = _db.collection('invoices').doc(invoice.id);
    InvoiceDoc read(DocumentSnapshot<Map<String, dynamic>> snap) {
      if (!snap.exists) throw StateError('The invoice no longer exists.');
      return InvoiceDoc.fromMap(invoice.id, snap.data()!);
    }

    final paidPkr = money2(read(await invRef.get()).paidPkr);
    final (applied, own) =
        await (excessAppliedTo(invoice), _ownMoney(invoice.number)).wait;
    if (applied == null || own == null) {
      throw StateError('Not taken off: the money applied to '
          '${invoice.number} with Excess Amount could not be read just now. '
          'Try again in a minute.');
    }
    return _inTransaction((tx) async {
      final txnSnap = await tx.get(txnRef);
      final liveInv = read(await tx.get(invRef));
      if (!txnSnap.exists) throw StateError('The voucher no longer exists.');
      final liveTxn = FinTxn.fromMap(txn.id, txnSnap.data()!);
      final off = appliedTotalPkr(appliedToInvoice(liveInv.number, [liveTxn]));
      if (off == 0) {
        throw StateError('Nothing from $name is applied to '
            '${liveInv.number} any more.');
      }
      if (money2(liveInv.paidPkr) != paidPkr) {
        throw _PaidMoved(money2(liveInv.paidPkr));
      }
      // The other vouchers as they are now: two people may be taking two
      // of them off at the same moment.
      final others = <FinTxn>[];
      for (final a in applied.lines) {
        if (a.txn.id == txn.id) continue;
        final snap = await tx.get(vouchers.doc(a.txn.id));
        if (snap.exists) others.add(FinTxn.fromMap(snap.id, snap.data()!));
      }
      final left = paidAfterTakeOff(liveInv, off,
          stillAppliedPkr:
              appliedTotalPkr(appliedToInvoice(liveInv.number, others)),
          own: own);
      // Its money was refunded with the rest of Paid. Money that Paid did
      // not count was not, and may still come off.
      if (liveInv.status == 'cancelled' && left.paidPkr != paidPkr) {
        throw StateError(takeOffCancelledText(liveInv.number));
      }
      tx.update(txnRef, {
        'invoiceAllocations': [
          for (final a in liveTxn.invoiceAllocations)
            if (a.invoiceNumber != liveInv.number)
              {
                'invoiceNumber': a.invoiceNumber,
                'amountPkr': money2(a.amountPkr),
              },
        ],
      });
      tx.update(invRef, {'paidPkr': left.paidPkr, 'status': left.status});
      return (off: off, from: liveInv.paidPkr, to: left.paidPkr);
    });
  }

  void _paymentHistory(InvoiceDoc invoice, InvoiceDoc receipt, num amountPkr,
      String method, ({num fromPkr, num toPkr}) paid) {
    unawaited(addRecordHistory(
        recordId: invoice.id,
        number: invoice.number,
        kind: 'invoice',
        action: 'payment',
        changes: [
          (
            field: 'Paid',
            from: 'Rs ${money(paid.fromPkr)}',
            to: 'Rs ${money(paid.toPkr)}'
          ),
        ],
        note: 'Rs ${money(amountPkr)} received via $method, receipt '
            '${receipt.number}'));
  }

  /// The cash or bank account the money of [p] went into.
  String _debitAccountOf(_Payment p) {
    if ((p.accountId ?? '').isNotEmpty) return p.accountId!;
    final (cashName, _) = _cashAccountFor(p.method);
    return cashName == 'Bank Account' ? kBankId : kCashId;
  }

  /// How [p] came, for the words of its entry, without what is not known:
  /// ` via Bank Transfer · SAR 500 at 76 · Receipt MF-CRV-… · Ref: … · Paid
  /// by …`.
  static String _cameBy(_Payment p, {num amountFx = 0, String receipt = ''}) =>
      ' via ${p.method}'
      '${p.currency != 'PKR' && amountFx > 0 ? ' · ${p.currency} $amountFx at ${p.fxRate}' : ''}'
      '${receipt.isEmpty ? '' : ' · Receipt $receipt'}'
      '${p.ref.isEmpty ? '' : ' · Ref: ${p.ref}'}'
      '${p.payer.isEmpty ? '' : ' · Paid by ${p.payer}'}';

  /// What a receipt notes of [p]; [combined]: it is one of several receipts
  /// of one payment.
  static String _receiptNotes(_Payment p, {required bool combined}) => [
        if (combined) 'Combined receipt ${p.group}',
        if (p.ref.isNotEmpty) 'Ref: ${p.ref}',
        if (p.payer.isNotEmpty) 'Paid by: ${p.payer}',
        if (p.remarks.trim().isNotEmpty) p.remarks.trim(),
      ].join(' · ');

  /// [_planPayment] for one instalment: its receipt is numbered from what
  /// Paid comes to with it, and carries the details of [p].
  Future<_PaymentPlan> _planInvoicePayment(
      InvoiceDoc copy, _Payment p, num amountPkr,
      {num amountFx = 0}) {
    final fx = p.currency != 'PKR' && amountFx > 0;
    return _planPayment(
      copy,
      amountPkr: amountPkr,
      debitAccountId: _debitAccountOf(p),
      numbers: (invoice) => [
        instalmentReceiptNumber(
            invoice.number, money2(invoice.paidPkr + amountPkr)),
      ],
      receipt: (invoice, number) => InvoiceDoc(
        number: number,
        kind: 'receipt',
        partyType: invoice.partyType,
        agentId: invoice.agentId,
        customerName: invoice.customerName,
        agencyName: invoice.agencyName,
        phone: invoice.phone,
        email: invoice.email,
        dept: invoice.dept,
        serviceCategory: invoice.serviceCategory,
        items: [
          InvoiceItem(
              title: 'Payment against ${invoice.number}'
                  '${fx ? ': ${p.currency} $amountFx at ${p.fxRate}' : ''}',
              unitPkr: amountPkr),
        ],
        currency: fx && p.fxRate > 0 ? p.currency : 'PKR',
        fxRate: fx ? '${p.fxRate}' : '',
        totalFx: p.currency != 'PKR' ? amountFx : 0,
        rateSource: fx ? 'daily' : '',
        paidPkr: amountPkr,
        status: 'paid',
        notes: _receiptNotes(p, combined: p.group.isNotEmpty),
        payerName: p.payer,
        receiptGroup: p.group,
        terms: invoice.terms,
        createdBy: _me?.email ?? '',
        paidAt: p.paidAt,
        paymentMethod: p.method,
        relatedNumber: invoice.number,
      ),
    );
  }

  /// Records one planned instalment. Answers false when it turned out to be
  /// recorded already.
  Future<bool> _recordInvoicePayment(_PaymentPlan plan, _Payment p,
      {num amountFx = 0, bool notify = true}) async {
    final invoice = plan.invoice;
    final amountPkr = plan.amountPkr;
    final method = p.method;
    final paid = await _postPayment(
      plan,
      description: 'Payment ${invoice.number} — ${invoice.customerName}'
          '${_cameBy(p, amountFx: amountFx, receipt: p.group)}',
      currency: p.currency,
      fxRate: p.fxRate,
      amountFx: amountFx,
    );
    if (paid == null) return false;
    // Commit point passed: the payment stands. Log + notification
    // are best-effort, exactly as in markInvoicePaid.
    _paymentHistory(invoice, plan.receipt, amountPkr, method, paid);
    await _logBestEffort(
        'payment',
        '${invoice.number} payment PKR $amountPkr ($method)'
        '${p.ref.isEmpty ? '' : ' · Ref: ${p.ref}'} — PKR ${paid.toPkr} of '
        '${invoice.totalPkr} received');
    if (!notify) return true;
    try {
      await pushNotification(
        title: 'Payment received — ${invoice.number}',
        body: paymentBellText(invoice.customerName, amountPkr, method,
            waits: !canApprovePostings),
        type: 'payment',
        event: 'payment.received',
        dept: 'accounts',
        byEmail: _me?.email ?? '',
      );
    } catch (_) {
      // The payment stands; only its notification is missing.
    }
    return true;
  }

  // (deleteInvoice(id) was removed: it deleted the document but left
  // its 'AUTO ·' vouchers orphaned in the ledger. deleteInvoiceDoc is
  // the one delete path — document and vouchers go together.)

  // ── Staff ───────────────────────────────────────────────────────────────
  Future<void> saveStaff(StaffMember s) async {
    // A full set(), deliberately — `perms` must be REPLACED, or an
    // un-ticked permission would survive a merge. So every field the
    // document carries has to ride on the model, including the
    // member's own `notify` preferences (see StaffMember.notify).
    await _db.doc('staff/${s.email}').set(s.toMap());
    await _log('staff', '${s.email} › ${s.department.label}'
        '${s.enabled ? '' : ' (disabled)'}');
  }

  /// Grants or revokes one login's purchase-cost actions. The change
  /// and its audit entry land together or not at all. CEO only: the
  /// rules refuse anyone else.
  Future<void> setCostAccess(StaffMember user, Map<String, bool> next) async {
    final me = _me;
    if (me == null) throw const BookingCostsFailure('Sign in again.');
    await costAccessCall({
      'email': user.email,
      'byName': me.name,
      'access': {
        for (final e in next.entries)
          if (e.value && e.key != 'custom') e.key: true,
      },
    });
  }

  Future<void> deleteStaff(String email) async {
    await _db.doc('staff/$email').delete();
    await _log('staff', '$email removed');
  }

  // ── Settings ────────────────────────────────────────────────────────────
  /// Settings writes are Super-Admin-only in firestore.rules. Every
  /// dialog that can reach this is visible to more people than that, so
  /// a denial must come back as a sentence a person can act on — the
  /// silent version of this failure is a manager who "saved" a pipeline
  /// switch that never changed.
  Future<void> saveSettings(String doc, Map<String, Object?> data) async {
    try {
      await _db.doc('settings/$doc').set(data, SetOptions(merge: true));
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw StateError(
            'permission-denied: system settings can only be changed by '
            'the Super Admin account. You are signed in as '
            '${_me?.email ?? 'an unknown user'} — nothing was saved.');
      }
      rethrow;
    }
    await _log('settings', 'settings/$doc updated');
  }

  /// Writes into the write-only credential vault (secrets/{doc}) —
  /// Firestore rules block ALL client reads; only the Cloud Function
  /// consumes these. The activity log never records values.
  Future<void> saveSecret(String doc, Map<String, Object?> data) async {
    await _db.doc('secrets/$doc').set(data, SetOptions(merge: true));
    await _log('settings', 'Integration credentials for "$doc" updated');
  }

  Future<void> saveBranding(Map<String, Object?> data) =>
      saveSettings('branding', data);
  Future<void> savePayment(Map<String, Object?> data) =>
      saveSettings('payment', data);
  Future<void> saveCurrency(Map<String, Object?> data) =>
      saveSettings('currency', data);
}

final adminRepoProvider = Provider<AdminRepo>((ref) {
  final me = ref.watch(staffSelfProvider).value;
  return AdminRepo(me,
      canApprovePostings: ref.watch(finPermsProvider).can('approve'),
      // Looked at, never asked for: reading a provider nobody uses would
      // start downloading the whole ledger, for a Sales login too.
      loadedLedger: () => ref.mounted && ref.exists(finTxnsProvider)
          ? ref.read(finTxnsProvider).value
          : null);
});
