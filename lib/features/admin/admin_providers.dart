import '../../core/utils/format.dart';
import 'dart:async';

import '../../core/utils/speed_log.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../data/booking_costs.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
  });

  final String id;
  final bool ledgerPosted;

  /// Plain-words explanation when [ledgerPosted] is false.
  final String reason;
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

/// True for money that stayed with its account when the invoice it was
/// received on went to another one: it carries that invoice's number and
/// belongs to no invoice any more ([FinTxn.offInvoice]).
bool isOnAccount(Map<String, dynamic> entry) =>
    '${entry['offInvoice'] ?? ''}'.isNotEmpty;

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

class AdminRepo {
  AdminRepo(this._me, {this.canApprovePostings = true});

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
      await col.doc(id).set(data, SetOptions(merge: true));
    }
    // Commit point passed — the log leg must not un-report it.
    await _logBestEffort('save', logAs ?? '$collection updated');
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
    if (dup.docs.isNotEmpty) {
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
      final d = dup.docs.first;
      final existing = d.data();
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
        return AutoPostResult.blockedByVoid;
      }
      // Nor does the sale leave an account while money received on this
      // invoice stands there: the first account would keep the money and
      // the new one would be asked for it again. The editor asks where it
      // belongs ([moneyOnMovedInvoice]); this is for every other way here.
      final held = '${existing['partyId'] ?? ''}';
      if (voucher == VoucherType.sale &&
          invoiceId != null &&
          partyId != null &&
          held.isNotEmpty &&
          held != partyId) {
        final got = await _db
            .collection('finTxns')
            .where('invoiceId', isEqualTo: invoiceId)
            .get();
        final stands = got.docs.map((d) => d.data()).where((e) =>
            e['voucher'] == VoucherType.receipt.name &&
            e['voided'] != true &&
            e['partyId'] == held);
        if (stands.isNotEmpty) {
          throw StateError(moneyKeepsTheSale(
              refNo,
              money2(stands.fold<num>(
                  0, (a, e) => a + (e['amountPkr'] as num? ?? 0)))));
        }
      }
      final updates = <String, Object?>{};
      void set(String key, Object? value) {
        if (value == null) return;
        if (existing[key] != value) updates[key] = value;
      }
      if ((existing['amountPkr'] as num? ?? 0) != amountPkr) {
        updates['amountPkr'] = amountPkr;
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
      if (updates.isEmpty) return AutoPostResult.unchanged;
      await d.reference.update(updates);
      await _log(
          'finance',
          'AUTO voucher $refNo re-synced to its document '
          '(${updates.keys.join(', ')})');
      return AutoPostResult.resynced;
    }
    // Deterministic id, derived from the dedupe key itself (audit
    // P-02): the query above makes SEQUENTIAL retries safe, but two
    // concurrent saves can both observe "absent" — with `add()` both
    // would post. Writing to the key-derived id makes the racers
    // converge on one document instead. Vouchers written before this
    // (random ids) are still found by the query and re-synced above;
    // only new posts take the deterministic id.
    final docId = autoVoucherDocId(refNo, voucher);
    var ref = _db.collection('finTxns').doc(docId);
    // An advance that stayed with another account keeps its document and
    // was given a number of its own ([saveInvoiceWithMoney]). The next
    // advance on the invoice is written beside it, never over it.
    for (var n = 2; refNo.endsWith('-ADV'); n++) {
      final held = (await ref.get()).data();
      if (held == null || held['refNo'] == refNo) break;
      ref = _db.collection('finTxns').doc('${docId}_$n');
    }
    await ref.set(FinTxn(
          voucher: voucher,
          date: at,
          debitAccountId: debitId,
          creditAccountId: creditId,
          amountPkr: amountPkr,
          partyId: partyId,
          dept: dept,
          invoiceId: invoiceId,
          description: 'AUTO · $description',
          refNo: refNo,
          createdBy: _me?.email ?? 'auto-post',
          approved: canApprovePostings,
          currency: currency != 'PKR' && amountFx > 0 && fxRate > 0
              ? currency
              : 'PKR',
          fxRate: currency != 'PKR' && amountFx > 0 ? fxRate : 0,
          amountFx: currency != 'PKR' && fxRate > 0 ? amountFx : 0,
        ).toMap());
    await _log('auto-post', '${voucher.label} $refNo (PKR $amountPkr)');
    // Filed under the party's sub-head (the server does it too).
    unawaited(syncPartyAccounts());
    return AutoPostResult.posted;
  }

  /// Voids an auto-posted voucher that should no longer stand, without
  /// deleting it — the audit trail is the point.
  ///
  /// Returns true when something was actually voided.
  Future<bool> _voidAutoVoucher(String refNo, VoucherType voucher,
      String why) async {
    final found = await _db
        .collection('finTxns')
        .where('refNo', isEqualTo: refNo)
        .where('voucher', isEqualTo: voucher.name)
        .limit(1)
        .get();
    if (found.docs.isEmpty) return false;
    final d = found.docs.first;
    if (d.data()['voided'] == true) return false;
    await d.reference.update({
      'voided': true,
      'voidReason': why,
      'voidedAt': DateTime.now().toUtc().toIso8601String(),
      'voidedBy': _me?.email ?? 'auto-post',
    });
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
  Future<InvoiceSaveResult> saveInvoice(InvoiceDoc doc,
      {String? existingId}) async {
    final result = await timed(
        'Save invoice', () => _saveInvoice(doc, existingId: existingId));
    // The Posting Center follows the invoice as saved (owner,
    // 21 Dec): a traveller taken off here goes back to Unposted
    // there, account cleared, amount retained. Best effort — the
    // save above is never undone by this.
    if (doc.kind == 'invoice') await syncPostingInvoice(doc.number);
    return result;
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
    final from = '${sale?['partyId'] ?? ''}'.isNotEmpty
        ? '${sale!['partyId']}'
        : live.agentId.isNotEmpty
            ? live.agentId
            : await _findPartyId(name: live.customerName, phone: live.phone);
    final to = doc.agentId.isNotEmpty
        ? doc.agentId
        : await _findPartyId(name: doc.customerName, phone: doc.phone);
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
    // the account, not an entry of the invoice. It is looked for only when
    // Paid says more than the receipts do.
    final allocated = <InvoiceAllocated>[];
    final allocatedDates = <String>[];
    if (money2(live.paidPkr) > paidByLedger) {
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
    final putThere = allocated.fold<num>(0, (a, x) => a + x.amountPkr);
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
  Future<InvoiceSaveResult> saveInvoiceWithMoney(InvoiceDoc doc,
      {required InvoiceMoney money,
      required InvoiceMoneyAnswer answer}) async {
    final result = await timed(
        'Save invoice',
        () => _saveInvoice(doc,
            existingId: money.before.id,
            write: () => _writeWithMoney(doc, money, answer)));
    // Filed under the sub-heads in the commit already; the server looks
    // for anything still on the general account, as after every new post.
    unawaited(syncPartyAccounts());
    await syncPostingInvoice(doc.number);
    return result;
  }

  Future<void> _writeWithMoney(
      InvoiceDoc doc, InvoiceMoney money, InvoiceMoneyAnswer answer) async {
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
        Map<String, dynamic> entry(String id) {
          final e = now[txns.doc(id).path];
          if (e == null ||
              e['voided'] == true ||
              e['partyId'] != money.from.id ||
              isOnAccount(e)) {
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
        final closed = _closedMonth(books.data(), [
          for (final id in [
            ...money.saleEntries,
            for (final r in money.receipts) r.entryId,
            for (final a in money.allocated) a.entryId,
          ])
            '${entry(id)['date'] ?? ''}',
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
          final t = FinTxn.fromMap(a.entryId, entry(a.entryId));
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

  /// Refuses a payment from a window that was opened before the invoice
  /// went to another account: it would be posted on the account the
  /// invoice was taken away from.
  Future<void> _refuseIfMoved(InvoiceDoc opened) async {
    if (opened.id.isEmpty) return;
    final raw = (await _db.collection('invoices').doc(opened.id).get()).data();
    if (raw == null) return;
    final live = InvoiceDoc.fromMap(opened.id, raw);
    if (invoiceChangesAccount(opened, live)) {
      throw StateError(paymentAccountMoved(live));
    }
  }

  /// [wanted], or the next one when money that stayed with another account
  /// holds it: its entry, or its paper.
  Future<String> _receiptNumber(String wanted) =>
      freeReceiptNumber(wanted, (number) async {
        final (entry, paper) = await (
          _db
              .collection('finTxns')
              .where('refNo', isEqualTo: number)
              .where('voucher', isEqualTo: VoucherType.receipt.name)
              .limit(1)
              .get(),
          _db.collection('invoices').doc(number).get(),
        ).wait;
        return entry.docs.any((d) => isOnAccount(d.data())) ||
            isOnAccount(paper.data() ?? const {});
      });

  /// A slow action, for the company-wide speed report. Best effort.
  Future<void> logSlow(String summary) =>
      _log('slow', summary).catchError((_) {});

  /// [write] writes an existing invoice in another way than setting its
  /// document ([saveInvoiceWithMoney]).
  Future<InvoiceSaveResult> _saveInvoice(InvoiceDoc doc,
      {String? existingId, Future<void> Function()? write}) async {
    final col = _db.collection('invoices');
    final String id;
    if (existingId != null && existingId.isNotEmpty) {
      // What it was, for the record's history.
      InvoiceDoc? before;
      try {
        final old = await col.doc(existingId).get();
        if (old.exists) before = InvoiceDoc.fromMap(old.id, old.data()!);
      } catch (_) {}
      if (write != null) {
        await write();
      } else {
        // Whoever saves without having asked must not part an invoice from
        // the money received on it.
        final stays = before != null && moneyMayStay(before, doc)
            ? await moneyOnMovedInvoice(before, doc)
            : null;
        if (stays != null) throw StateError(stays.unanswered);
        await col.doc(existingId).set(doc.toMap());
      }
      id = existingId;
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
          note: 'Created for ${doc.customerName}, Rs ${doc.totalPkr}'));
    }
    String? serverWhy;
    // An invoice in SAR or USD is posted by the server, which checks
    // its rate against the daily rate and keeps the amount and rate
    // on the ledger entry.
    if (doc.kind == 'invoice' && doc.isForeign) {
      final refused = await postInvoiceSaleOnServer(id);
      await _announceInvoice(doc).catchError((_) {});
      if (refused == null) {
        return InvoiceSaveResult(id: id, ledgerPosted: true);
      }
      final why = 'The invoice is saved. $refused';
      await col.doc(id).set({
        'ledgerPending': true,
        'ledgerError': why,
      }, SetOptions(merge: true)).catchError((_) {});
      return InvoiceSaveResult(id: id, ledgerPosted: false, reason: why);
    }
    try {
      await _postInvoiceLedger(doc, invoiceId: id);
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
      await col.doc(id).set({
        'ledgerPending': true,
        'ledgerError': why,
      }, SetOptions(merge: true)).catchError((_) {});
      await _announceInvoice(doc).catchError((_) {});
      return InvoiceSaveResult(id: id, ledgerPosted: false, reason: why);
    }
    // Posted (or nothing to post) — clear any earlier failure flag,
    // and announce, side by side: neither waits on the other.
    await Future.wait([
      col.doc(id).set({
        'ledgerPending': false,
        'ledgerError': '',
      }, SetOptions(merge: true)).catchError((_) {}),
      _announceInvoice(doc).catchError((_) {}),
    ]);
    return InvoiceSaveResult(id: id, ledgerPosted: true);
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
    return 'The invoice is saved, but its ledger entries did not post: '
        '$e';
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

  /// How much of an invoice has been settled by its numbered RECEIPT,
  /// as opposed to the advance handed over when it was raised.
  ///
  /// markInvoicePaid mints a receipt document numbered by swapping INV
  /// for RCP in the invoice's own number, and posts a receipt voucher
  /// under that reference. Voided vouchers are excluded: a receipt
  /// somebody reversed did not settle anything.
  ///
  /// Returns 0 on any read failure — the caller then posts the advance
  /// exactly as it did before this existed, which is the behaviour that
  /// was correct for every invoice that has never been marked paid.
  Future<num> _settledByReceipt(String invoiceNumber) async {
    try {
      final rcp = await _db
          .collection('finTxns')
          .where('refNo', isEqualTo: invoiceNumber.replaceFirst('INV', 'RCP'))
          .where('voucher', isEqualTo: VoucherType.receipt.name)
          .get();
      // Money that stayed behind when the invoice went to another account
      // keeps its number and settles nothing here any more.
      var settled = rcp.docs
          .where((d) => d.data()['voided'] != true && !isOnAccount(d.data()))
          .fold<num>(
              0, (a, d) => a + (d.data()['amountPkr'] as num? ?? 0));
      // Instalment receipts (recordInvoicePayment) post under
      // `<RCP>-P<paid-so-far>` references. They are settled cash in
      // exactly the same sense — without counting them here, the
      // next invoice save would read paidPkr as an advance and post
      // the instalments a SECOND time under -ADV. The range runs on
      // refNo alone (single-field index, no composite to deploy);
      // the voucher kind is checked in Dart.
      final prefix = instalmentRefPrefix(invoiceNumber);
      final instalments = await _db
          .collection('finTxns')
          .where('refNo', isGreaterThanOrEqualTo: prefix)
          .where('refNo', isLessThan: '$prefix\uf8ff')
          .get();
      settled += instalments.docs
          .where((d) =>
              d.data()['voided'] != true &&
              !isOnAccount(d.data()) &&
              d.data()['voucher'] == VoucherType.receipt.name)
          .fold<num>(
              0, (a, d) => a + (d.data()['amountPkr'] as num? ?? 0));
      return settled;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _postInvoiceLedger(InvoiceDoc doc,
      {String? invoiceId}) async {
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
      final sale = await autoPost(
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
      if (doc.taxPkr > 0) {
        await autoPost(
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
        );
      } else {
        // Editing tax down to zero must retract the voucher, or the
        // liability stands forever against an invoice that no longer
        // charges it. This is the -ADV bug (an advance edited to zero
        // left its receipt posted, overstating cash) arriving in a new
        // place; it is written out here rather than discovered again.
        await _voidAutoVoucher('${doc.number}-TAX', VoucherType.journal,
            'tax on ${doc.number} reduced to zero');
      }

      // An advance taken at invoicing is REAL CASH: post its receipt
      // voucher too, or cash stays understated and the receivable
      // overstated by every advance ever collected (audit finding A2).
      final (cashName, _) = _cashAccountFor(doc.paymentMethod ?? '');
      // ── The advance is paidPkr MINUS what a receipt already settled ──
      //
      // `paidPkr` means "advance taken at invoicing" until
      // markInvoicePaid overwrites it with the grand total; from then on
      // it means "total received so far", while the -ADV voucher it
      // describes still stands at the original advance.
      //
      // Posting the raw field after that point re-posts the WHOLE
      // invoice as an advance, on top of the RCP receipt that already
      // recorded the same cash — so a paid invoice re-saved for a typo
      // doubled Cash in Hand and drove the customer's receivable
      // negative, their statement then claiming the agency owed the
      // pilgrim the full invoice back. Nothing on screen said so, and
      // autoPost could not dedupe it because -ADV and RCP-… are
      // different references.
      //
      // The bulk trigger was worse: applyTaxSplitMigration calls this
      // method for every invoice in its plan, and planTaxSplit does not
      // exclude paid ones. One press of "Re-post them" would have minted
      // a duplicate full-total receipt for every already-paid taxed
      // invoice at once.
      //
      // Subtracting the settlement restores the original meaning in all
      // three shapes: paid-in-full-at-invoicing (no RCP, so unchanged),
      // advance-then-marked-paid (total − balance = the real advance),
      // and unpaid-then-marked-paid (total − total = 0, so the else
      // branch retracts instead of posting).
      final settledPkr = await _settledByReceipt(doc.number);
      final advancePkr = doc.advanceGiven(settledPkr);
      if (advancePkr > 0) {
        await autoPost(
          invoiceId: invoiceId,
          voucher: VoucherType.receipt,
          refNo: '${doc.number}-ADV',
          amountPkr: advancePkr,
          debitAccountId: cashName == 'Bank Account' ? kBankId : kCashId,
          creditAccountId: kAccountsReceivableId,
          description:
              'Advance on ${doc.number} — ${doc.customerName}',
          dept: doc.dept,
          partyId: partyId,
          date: doc.createdAt,
        );
      } else {
        // Editing an advance DOWN TO ZERO used to skip this branch
        // entirely, so the -ADV receipt voucher posted earlier stood
        // forever: cash overstated by an advance the invoice no longer
        // claims was taken. (Editing down to a smaller NON-zero number
        // always re-synced correctly — only the drop to zero leaked.)
        await _voidAutoVoucher(
            '${doc.number}-ADV',
            VoucherType.receipt,
            'advance on ${doc.number} reduced to zero');
      }
    }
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
  /// rows whose description carries the "AUTO ·" stamp. A voucher an
  /// accountant typed by hand against the same reference is theirs, and
  /// stays. Rules allow all of this for the Super Admin only.
  ///
  /// A PAID invoice has a separate receipt DOCUMENT (INV to RCP number):
  /// that is its own row with its own delete — this one names it in the
  /// returned note so the operator knows it exists.
  Future<int> deleteInvoiceDoc(InvoiceDoc doc) async {
    final txns = await _db
        .collection('finTxns')
        .where('refNo', isGreaterThanOrEqualTo: doc.number)
        .where('refNo', isLessThan: '${doc.number}\uf8ff')
        .get();
    final batch = _db.batch();
    var vouchers = 0;
    for (final t in txns.docs) {
      final desc = (t.data()['description'] as String?) ?? '';
      if (!desc.startsWith('AUTO ·')) continue; // hand entries stay
      // A receipt has one entry, under its own number. The others found
      // here belong to other receipts of the invoice, whose numbers begin
      // the same way: -P50000 and -P5000-2 beside -P5000.
      if (doc.kind == 'receipt' && t.data()['refNo'] != doc.number) continue;
      batch.delete(t.reference);
      vouchers++;
    }
    batch.delete(_db.collection('invoices').doc(doc.id));
    await batch.commit();
    await _log('delete',
        '${doc.kind == 'receipt' ? 'Receipt' : 'Invoice'} ${doc.number} '
        'deleted with $vouchers auto ledger entr'
        '${vouchers == 1 ? 'y' : 'ies'}');
    // Its Posting Center rows come back Unposted at once (owner,
    // 21 Dec) — automatically, no click anywhere.
    if (doc.kind == 'invoice') {
      await syncPostingInvoice(doc.number, deleted: true);
    }
    return vouchers;
  }

  /// Cancels an invoice WITHOUT destroying the record (§7: the B2C
  /// money path needs a refund/credit route, and deletion is not one).
  /// Status becomes 'cancelled', its 'AUTO ·' vouchers are VOIDED (the
  /// audit trail stays; balances drop), and when money had already
  /// been received, a refund voucher is posted: Dr the department's
  /// sales (the income reverses), Cr Bank & Cash, on the customer's
  /// party so their statement shows the money going back.
  Future<void> cancelInvoiceDoc(InvoiceDoc doc,
      {bool refund = false, num refundPkr = 0}) async {
    await _cancelInvoiceDoc(doc, refund: refund, refundPkr: refundPkr);
    unawaited(addRecordHistory(
        recordId: doc.id,
        number: doc.number,
        kind: doc.kind,
        action: 'cancelled',
        changes: [(field: 'Status', from: doc.status, to: 'cancelled')],
        note: refund ? 'Refund of Rs $refundPkr posted' : ''));
  }

  Future<void> _cancelInvoiceDoc(InvoiceDoc doc,
      {bool refund = false, num refundPkr = 0}) async {
    final txns = await _db
        .collection('finTxns')
        .where('refNo', isGreaterThanOrEqualTo: doc.number)
        .where('refNo', isLessThan: '${doc.number}\uf8ff')
        .get();
    // ── The refund goes FIRST ─────────────────────────────────────────
    //
    // It used to run AFTER the batch. If it threw, AR and revenue had
    // already dropped correctly but the customer's cash was still
    // sitting in the Cash account with no offsetting entry — and the
    // Cancel button hides once status == 'cancelled', so the refund
    // could never be retried through the UI. Same shape as the
    // mark-paid ordering: everything before the irreversible-looking
    // state change is idempotent (autoPost dedupes on refNo + voucher),
    // so a failure leaves the invoice cancellable and a retry finishes
    // the job.
    if (refund && refundPkr > 0) {
      final partyId = doc.agentId.isNotEmpty
          ? doc.agentId
          : await partyIdFor(name: doc.customerName, phone: doc.phone);
      // ── Dr ACCOUNTS RECEIVABLE, not 'Sales Refunds' ─────────────────
      //
      // The old entry was Dr 'Sales Refunds' Cr Cash. Neither leg
      // touches AR, so `_partySigned` scored it zero and the refund was
      // invisible in the party balance, the aging, the statement lines
      // and the statement PDF — while the comment above it claimed the
      // opposite.
      //
      // Worse than invisible, it was WRONG. The customer had paid, so a
      // receipt had already credited AR; cancelling voids the SALE
      // voucher (this invoice's own AUTO entries) but not that receipt,
      // which carries the RCP number. AR was therefore left NEGATIVE by
      // the full amount — the statement saying we still owed the
      // customer money we had just handed back — permanently.
      //
      // Debiting AR clears exactly that, and the revenue reversal is
      // already accounted for by voiding the sale voucher. Debiting
      // 'Sales Refunds' as well would reverse the revenue TWICE.
      // check_vouchers: -REFUND is terminal — it is posted once, during
      // cancellation, and _postInvoiceLedger refuses to post anything
      // for an invoice whose status is 'cancelled'. There is no second
      // save that could re-sync it and therefore no drop-to-zero edit
      // to guard against, unlike -ADV and -TAX.
      // Credited to the account the money CAME INTO — the same switch
      // markInvoicePaid and the advance receipt use. Hard-coding Cash
      // here left Bank overstated by every refunded bank transfer.
      final (refundFrom, _) = _cashAccountFor(doc.paymentMethod ?? '');
      await autoPost(
        invoiceId: doc.id,
        voucher: VoucherType.payment,
        refNo: '${doc.number}-REFUND',
        amountPkr: refundPkr,
        debitAccountId: kAccountsReceivableId,
        creditAccountId: refundFrom == 'Bank Account' ? kBankId : kCashId,
        description: 'Refund — ${doc.number} ${doc.customerName}',
        dept: doc.dept,
        partyId: partyId,
        // Deliberately NOT `doc.createdAt`. Every other auto voucher
        // takes its document's date, but a refund is its own event:
        // the cash leaves the drawer the day the invoice is cancelled,
        // not the day it was raised. Back-dating it would move a cash
        // outflow into a period that has already been read and reported
        // — which is the very thing `date:` exists to prevent.
      );
    }
    final batch = _db.batch();
    var voided = 0;
    // Which of the invoice's own vouchers go is decided by
    // voidsOnCancel (lib/data/invoice_cancel.dart) — a pure function,
    // because the shape that was wrong here (paid in full at invoicing,
    // then cancelled with a refund: the -ADV receipt voided AND
    // refunded, the customer's statement showing them owing money they
    // had just been handed back) is one a test can now state outright.
    final refundPosted = refund && refundPkr > 0;
    for (final t in txns.docs) {
      final d = t.data();
      if (!voidsOnCancel(
          refNo: (d['refNo'] as String?) ?? '',
          description: (d['description'] as String?) ?? '',
          voided: d['voided'] == true,
          invoiceNumber: doc.number,
          refundPosted: refundPosted)) {
        continue;
      }
      batch.update(t.reference, {'voided': true});
      voided++;
    }
    batch.update(_db.collection('invoices').doc(doc.id),
        {'status': 'cancelled'});
    await batch.commit();
    await _log(
        'cancel',
        'Invoice ${doc.number} cancelled ($voided voucher'
        '${voided == 1 ? '' : 's'} voided'
        '${refund && refundPkr > 0 ? ', refund posted' : ''})');
    // Its Posting Center rows go back to Unposted (owner, 21 Dec).
    await syncPostingInvoice(doc.number);
  }

  /// Marks an invoice paid and issues its numbered receipt.
  Future<InvoiceDoc> markInvoicePaid(
      InvoiceDoc invoice, String method) async {
    final receipt = await _markInvoicePaid(invoice, method);
    _paymentHistory(
        invoice, receipt, invoice.balancePkr, method);
    return receipt;
  }

  Future<InvoiceDoc> _markInvoicePaid(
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
    await _refuseIfMoved(invoice);
    // A receipt corrected down to a part payment already holds the
    // plain RCP number: the settling payment takes its own, or it
    // would re-sync that receipt's ledger entry to the balance.
    final plain = invoice.number.replaceFirst('INV', 'RCP');
    final taken = await _db
        .collection('finTxns')
        .where('refNo', isEqualTo: plain)
        .where('voucher', isEqualTo: VoucherType.receipt.name)
        .limit(1)
        .get();
    final split = taken.docs.isNotEmpty;
    final receipt = InvoiceDoc(
      number: await _receiptNumber(receiptNumberForSettling(
          invoice.number, invoice.totalPkr,
          plainTaken: taken.docs.isNotEmpty)),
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
      paidAt: DateTime.now(),
      paymentMethod: method,
      relatedNumber: invoice.number,
    );
    // ── Order matters, because these three writes are not atomic ──────
    //
    // It used to be: flip the invoice to 'paid', create the receipt
    // document, post the receipt voucher. A failure anywhere after the
    // first write left the invoice showing PAID with no voucher behind
    // it — and "Mark paid" HIDES for status == 'paid', so the only
    // route to post that receipt was gone. Cash understated and AR
    // overstated permanently, on an invoice that looks green.
    //
    // Reversed. Every step before the last is idempotent — the receipt
    // document is keyed on the invoice's own number, and autoPost
    // dedupes on (refNo, voucher) — so a failure part-way leaves the
    // invoice NOT yet paid, the button still there, and a retry
    // finishing the job rather than doubling it.
    final (cashName, _) = _cashAccountFor(method);
    final partyId = await _invoicePartyId(invoice);
    await autoPost(
      invoiceId: invoice.id,
      voucher: VoucherType.receipt,
      refNo: receipt.number,
      amountPkr: remaining,
      debitAccountId: cashName == 'Bank Account' ? kBankId : kCashId,
      creditAccountId: kAccountsReceivableId,
      description:
          'Payment ${invoice.number} — ${invoice.customerName} via $method',
      dept: invoice.dept,
      partyId: partyId,
    );
    // The receipt DOCUMENT, keyed on its own number so a retry after a
    // mid-sequence failure updates it rather than minting a second one.
    await _db
        .collection('invoices')
        .doc(receipt.number)
        .set(receipt.toMap(), SetOptions(merge: true));
    // Last, and only now: the state change that hides the button.
    await _db.collection('invoices').doc(invoice.id).update({
      'status': 'paid',
      'paidPkr': money2(invoice.totalPkr),
      'paidAt': DateTime.now().toUtc().toIso8601String(),
      'paymentMethod': method,
    });
    // Commit point passed: the invoice IS paid. The log note and the
    // push notification are best-effort from here — when they were
    // awaited bare, a failure in either reported "not marked paid"
    // for money that had already posted (audit P-16).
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
  /// no invoice for money on account ([FinTxn.offInvoice]). Throws a
  /// sentence when either cannot be found.
  Future<({num amountPkr, InvoiceDoc? invoice, Map<String, dynamic> entry})>
      receiptInLedger(InvoiceDoc receipt) async {
    final found = await _db
        .collection('finTxns')
        .where('refNo', isEqualTo: receipt.number)
        .where('voucher', isEqualTo: VoucherType.receipt.name)
        .limit(1)
        .get();
    if (found.docs.isEmpty) {
      throw StateError('${receipt.number} has no entry in the ledger, so '
          'there is nothing to correct. Delete it and record the payment '
          'again.');
    }
    final entry = found.docs.first.data();
    if (entry['voided'] == true) {
      throw StateError('The ledger entry of ${receipt.number} was voided. '
          'Record the payment again instead.');
    }
    // Its number is still that of a receipt of the invoice it was on.
    if (isOnAccount(entry)) {
      return (
        amountPkr: ((entry['amountPkr'] as num?) ?? 0),
        invoice: null,
        entry: entry,
      );
    }
    final owner = '${entry['invoiceId'] ?? ''}';
    final byId = owner.isEmpty
        ? null
        : await _db.collection('invoices').doc(owner).get();
    DocumentSnapshot<Map<String, dynamic>>? inv =
        byId != null && byId.exists ? byId : null;
    if (inv == null) {
      final byNumber = await _db
          .collection('invoices')
          .where('number',
              isEqualTo: (receipt.relatedNumber ?? '').isNotEmpty
                  ? receipt.relatedNumber
                  : invoiceNumberFromReceipt(receipt.number))
          .limit(1)
          .get();
      if (byNumber.docs.isNotEmpty) inv = byNumber.docs.first;
    }
    if (inv == null) {
      throw StateError('The invoice of ${receipt.number} was not found.');
    }
    return (
      amountPkr: ((entry['amountPkr'] as num?) ?? 0),
      invoice: InvoiceDoc.fromMap(inv.id, inv.data() ?? const {}),
      entry: entry,
    );
  }

  /// Corrects a receipt: amount, method, date and reference. The
  /// ledger entry, the receipt and the invoice's paid figure follow,
  /// in that order, so a failure half-way never shows money the
  /// ledger does not hold.
  Future<void> editReceipt(
    InvoiceDoc receipt, {
    required num amountPkr,
    required String method,
    required DateTime paidAt,
    String reference = '',
  }) async {
    final now = await receiptInLedger(receipt);
    final invoice = now.invoice;
    // Money on account may be on other invoices with Excess Amount.
    final given = invoice != null
        ? 0
        : FinTxn.fromMap('', now.entry).allocatedToInvoicesPkr;
    final error = receiptEditError(
            amountPkr: amountPkr,
            oldAmountPkr: now.amountPkr,
            totalPkr: invoice?.totalPkr,
            paidPkr: invoice?.paidPkr) ??
        (amountPkr < given
            ? '${moneyPkr(given)} of it is on other invoices with Excess '
                'Amount, so it cannot be less.'
            : null);
    if (error != null) {
      throw StateError('${receipt.number}: $error Nothing was changed.');
    }
    final ref = reference.trim();
    final sameMethod = method == (receipt.paymentMethod ?? '');
    final (cashName, _) = _cashAccountFor(method);
    await autoPost(
      invoiceId: invoice?.id,
      voucher: VoucherType.receipt,
      refNo: receipt.number,
      amountPkr: amountPkr,
      // The account the money was put in stays unless the method moved.
      debitAccountId: sameMethod &&
              '${now.entry['debitAccountId'] ?? ''}'.isNotEmpty
          ? '${now.entry['debitAccountId']}'
          : cashName == 'Bank Account'
              ? kBankId
              : kCashId,
      creditAccountId: kAccountsReceivableId,
      description: 'Payment ${invoice?.number ?? 'on account'} — '
          '${(invoice ?? receipt).customerName} via $method'
          '${ref.isEmpty ? '' : ' · Ref: $ref'}'
          '${invoice == null ? ' · was on ${now.entry['offInvoice']}' : ''}',
      dept: invoice?.dept,
      partyId: '${now.entry['partyId'] ?? ''}'.isEmpty
          ? await _invoicePartyId(invoice ?? receipt)
          : '${now.entry['partyId']}',
      date: paidAt,
    );
    final changed = amountPkr != now.amountPkr;
    await _db.collection('invoices').doc(receipt.id).update({
      'paymentMethod': method,
      'paidAt': paidAt.toUtc().toIso8601String(),
      'notes': ref.isEmpty ? '' : 'Ref: $ref',
      // A corrected amount is printed as what it is: one payment line.
      if (changed) ...{
        'items': [
          InvoiceItem(
                  title: invoice == null
                      ? 'Payment on account'
                      : 'Payment against ${invoice.number}',
                  unitPkr: amountPkr)
              .toMap(),
        ],
        'discountPkr': 0,
        'discountPct': 0,
        'marginPkr': 0,
        'taxPkr': 0,
        'paidPkr': money2(amountPkr),
      },
    });
    if (invoice != null) {
      final paidAfter = money2(invoice.paidPkr - now.amountPkr + amountPkr);
      await _db.collection('invoices').doc(invoice.id).update({
        if (changed) 'paidPkr': money2(paidAfter),
        if (changed)
          'status': statusAfterPayment(
              totalPkr: invoice.totalPkr,
              paidAfterPkr: paidAfter,
              status: invoice.status),
        'paymentMethod': method,
      });
    }
    await _logBestEffort(
        'payment',
        '${receipt.number} corrected: PKR ${now.amountPkr} to '
            'PKR $amountPkr, $method');
    final change = <FieldChange>[
      if (changed)
        (field: 'Amount', from: 'Rs ${now.amountPkr}', to: 'Rs $amountPkr'),
      if (!sameMethod)
        (field: 'Method', from: receipt.paymentMethod ?? '', to: method),
      if ((receipt.notes) != (ref.isEmpty ? '' : 'Ref: $ref'))
        (field: 'Reference', from: receipt.notes, to: ref),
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
  /// Accounts Receivable, same party, same dept), the same write
  /// order (voucher, then receipt document, then the invoice flip —
  /// so a mid-sequence failure leaves the invoice not-yet-updated and
  /// a retry finishing the job), and the same amount refusals.
  ///
  /// Two things differ, both forced by instalments being several:
  /// the receipt reference is per-instalment (`<RCP>-P<paid-so-far>`,
  /// see invoice_payment.dart — a shared reference would make
  /// autoPost overwrite the previous instalment instead of adding),
  /// and the receipt document carries ONE line for the amount
  /// received, so its total — the figure the receipt PDF prints as
  /// "Amount received" and the Collected headline sums — is this
  /// instalment, not the whole invoice.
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
    final receipt = await _recordInvoicePayment(invoice,
        currency: currency,
        fxRate: fxRate,
        amountFx: amountFx,
        amountPkr: amountPkr,
        method: method,
        paidAt: paidAt,
        reference: reference,
        accountId: accountId,
        payerName: payerName,
        remarks: remarks);
    _paymentHistory(invoice, receipt, amountPkr, method);
    return receipt;
  }

  /// ONE payment shared over several invoices of the same account.
  ///
  /// Each invoice takes its share through the one receipt path (its own
  /// ledger entry, its own paid figure), and every share carries the
  /// same combined receipt number [group], so the statement, the ledger
  /// and the printed receipt show them as one payment. A share already
  /// posted is not posted twice: pressing Post again after a failure
  /// carries on from where it stopped.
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
  }) async {
    final fx = currency != 'PKR' && fxRate > 0;
    final live = [
      for (final s in shares)
        if (s.amountPkr > 0) s,
    ];
    if (live.isEmpty) throw StateError('Nothing to post.');
    // Every share is checked before the first is posted.
    for (final s in live) {
      final error = paymentAmountError(
          amountPkr: s.amountPkr,
          totalPkr: s.invoice.totalPkr,
          paidPkr: s.invoice.paidPkr,
          status: s.invoice.status);
      if (error != null) {
        throw StateError('${s.invoice.number}: $error Nothing was posted.');
      }
    }
    await Future.wait([for (final s in live) _refuseIfMoved(s.invoice)]);
    final receipts = <InvoiceDoc>[];
    for (final s in live) {
      final InvoiceDoc receipt;
      try {
        receipt = await _recordInvoicePayment(s.invoice,
            amountPkr: s.amountPkr,
            method: method,
            paidAt: paidAt,
            reference: reference,
            accountId: accountId,
            payerName: payerName,
            remarks: remarks,
            currency: fx ? currency : 'PKR',
            fxRate: fx ? fxRate : 0,
            amountFx: fx ? money2(s.amountPkr / fxRate) : 0,
            group: group,
            notify: false);
      } catch (e) {
        throw StateError('${receipts.length} of ${live.length} invoices were '
            'posted under $group before ${s.invoice.number} failed: '
            '${e is StateError ? e.message : e}. Open the list again and '
            'post the rest; what was posted is not posted twice.');
      }
      _paymentHistory(s.invoice, receipt, s.amountPkr, method);
      receipts.add(receipt);
    }
    final total = live.fold<num>(0, (a, s) => a + s.amountPkr);
    await _logBestEffort(
        'payment',
        'Combined receipt $group: PKR $total ($method) over '
            '${live.length} invoices — '
            '${[for (final s in live) '${s.invoice.number} PKR ${s.amountPkr}'].join(', ')}');
    try {
      await pushNotification(
        title: 'Payment received — $group',
        body: '${live.first.invoice.customerName} · PKR $total via $method '
            'over ${live.length} invoices',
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
    await _db.runTransaction((tx) async {
      final txnRef = _db.collection('finTxns').doc(txn.id);
      final invRef = _db.collection('invoices').doc(invoice.id);
      final txnSnap = await tx.get(txnRef);
      final invSnap = await tx.get(invRef);
      if (!txnSnap.exists || !invSnap.exists) {
        throw StateError('The voucher or the invoice no longer exists.');
      }
      final liveTxn = FinTxn.fromMap(txn.id, txnSnap.data()!);
      final liveInv = InvoiceDoc.fromMap(invoice.id, invSnap.data()!);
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
    });
    unawaited(addRecordHistory(
        recordId: invoice.id,
        number: invoice.number,
        kind: 'invoice',
        action: 'payment',
        changes: [
          (field: 'Paid', from: 'Rs ${invoice.paidPkr}',
              to: 'Rs ${money2(invoice.paidPkr + amount)}'),
        ],
        note: 'Rs $amount allocated from excess payment '
            '${txn.refNo.isEmpty ? txn.id : txn.refNo}'));
  }

  void _paymentHistory(
      InvoiceDoc invoice, InvoiceDoc receipt, num amountPkr, String method) {
    final paid = money2(invoice.paidPkr + amountPkr);
    unawaited(addRecordHistory(
        recordId: invoice.id,
        number: invoice.number,
        kind: 'invoice',
        action: 'payment',
        changes: [
          (field: 'Paid', from: 'Rs ${invoice.paidPkr}', to: 'Rs $paid'),
        ],
        note: 'Rs $amountPkr received via $method, receipt '
            '${receipt.number}'));
  }

  Future<InvoiceDoc> _recordInvoicePayment(
    InvoiceDoc invoice, {
    required num amountPkr,
    required String method,
    required DateTime paidAt,
    String reference = '',

    /// The cash/bank account the money went into; null = the till for
    /// cash and the main bank account for everything else.
    String? accountId,
    String payerName = '',
    String remarks = '',

    /// Paid in another currency: the amount handed over and the rate.
    String currency = 'PKR',
    double fxRate = 0,
    num amountFx = 0,

    /// The combined receipt this is one share of; '' for a payment of
    /// its own.
    String group = '',
    bool notify = true,
  }) async {
    final error = paymentAmountError(
      amountPkr: amountPkr,
      totalPkr: invoice.totalPkr,
      paidPkr: invoice.paidPkr,
      status: invoice.status,
    );
    if (error != null) {
      throw StateError('${invoice.number}: $error Nothing was posted.');
    }
    await _refuseIfMoved(invoice);
    final paidAfter = money2(invoice.paidPkr + amountPkr);
    final ref = reference.trim();
    final receipt = InvoiceDoc(
      number: await _receiptNumber(
          instalmentReceiptNumber(invoice.number, paidAfter)),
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
                '${currency != 'PKR' && amountFx > 0 ? ': $currency $amountFx at $fxRate' : ''}',
            unitPkr: amountPkr),
      ],
      currency: currency != 'PKR' && amountFx > 0 && fxRate > 0
          ? currency
          : 'PKR',
      fxRate: currency != 'PKR' && amountFx > 0 ? '$fxRate' : '',
      totalFx: currency != 'PKR' ? amountFx : 0,
      rateSource: currency != 'PKR' && amountFx > 0 ? 'daily' : '',
      paidPkr: amountPkr,
      status: 'paid',
      notes: [
        if (group.isNotEmpty) 'Combined receipt $group',
        if (ref.isNotEmpty) 'Ref: $ref',
        if (payerName.trim().isNotEmpty) 'Paid by: ${payerName.trim()}',
        if (remarks.trim().isNotEmpty) remarks.trim(),
      ].join(' · '),
      payerName: payerName.trim(),
      receiptGroup: group,
      terms: invoice.terms,
      createdBy: _me?.email ?? '',
      paidAt: paidAt,
      paymentMethod: method,
      relatedNumber: invoice.number,
    );
    final (cashName, _) = _cashAccountFor(method);
    final partyId = await _invoicePartyId(invoice);
    await autoPost(
      invoiceId: invoice.id,
      voucher: VoucherType.receipt,
      refNo: receipt.number,
      amountPkr: amountPkr,
      debitAccountId: accountId != null && accountId.isNotEmpty
          ? accountId
          : cashName == 'Bank Account'
              ? kBankId
              : kCashId,
      creditAccountId: kAccountsReceivableId,
      description:
          'Payment ${invoice.number} — ${invoice.customerName} via $method'
          '${currency != 'PKR' && amountFx > 0 ? ' · $currency $amountFx at $fxRate' : ''}'
          '${group.isEmpty ? '' : ' · Receipt $group'}'
          '${ref.isEmpty ? '' : ' · Ref: $ref'}'
          '${payerName.trim().isEmpty ? '' : ' · Paid by ${payerName.trim()}'}',
      dept: invoice.dept,
      partyId: partyId,
      // The day the money arrived, not the day the invoice was
      // raised — the whole point of a dated instalment receipt.
      date: paidAt,
      currency: currency,
      fxRate: fxRate,
      amountFx: amountFx,
    );
    // The receipt DOCUMENT, keyed on its own number so a retry after
    // a mid-sequence failure updates it rather than minting a second.
    await _db
        .collection('invoices')
        .doc(receipt.number)
        .set(receipt.toMap(), SetOptions(merge: true));
    // Last, and only now: the invoice's paid figure and status. The
    // status is recomputed from the amounts (the editor's rule), so
    // a part payment reads 'partial' and the settling payment 'paid'.
    await _db.collection('invoices').doc(invoice.id).update({
      'status': statusAfterPayment(
        totalPkr: invoice.totalPkr,
        paidAfterPkr: paidAfter,
        status: invoice.status,
      ),
      'paidPkr': money2(paidAfter),
      'paidAt': paidAt.toUtc().toIso8601String(),
      'paymentMethod': method,
    });
    // Commit point passed: the payment stands. Log + notification
    // are best-effort, exactly as in markInvoicePaid.
    await _logBestEffort(
        'payment',
        '${invoice.number} payment PKR $amountPkr ($method)'
        '${ref.isEmpty ? '' : ' · Ref: $ref'} — PKR $paidAfter of '
        '${invoice.totalPkr} received');
    if (!notify) return receipt;
    try {
      await pushNotification(
        title: 'Payment received — ${invoice.number}',
        body: '${invoice.customerName} · PKR $amountPkr via $method',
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
      canApprovePostings: ref.watch(finPermsProvider).can('approve'));
});
