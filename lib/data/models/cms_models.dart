import '../../core/utils/format.dart';
import '../airports.dart';

// CMS + CRM models. Every entity carries `enabled` and `order` so the
// admin can toggle and reorder without deleting.

/// Departments — also the permission unit for staff access.
/// What staff choose on a lead, booking or posting: the SERVICE, never
/// a department (owner decision). Each is stored as the id of the desk
/// that works it; anything else is 'sales' and reads "Other".
const kServiceCategories = <String, String>{
  'umrah': 'Umrah / Hajj',
  'visas': 'Visa',
  'hotels': 'Hotel',
  'ticketing': 'Air ticket',
  'groupTickets': 'Group tickets',
  'transport': 'Transport',
  'tours': 'Tour',
  'sales': 'Other',
};

/// The category a stored department id reads as.
String serviceCategoryLabel(String? dept) =>
    kServiceCategories[dept] ?? 'Other';

/// A stored department id as one of the category choices.
String serviceCategoryOf(String? dept) =>
    kServiceCategories.containsKey(dept) ? dept! : 'sales';

enum Department {
  superAdmin('super', 'Super Admin'),
  sales('sales', 'Sales Department'),
  umrah('umrah', 'Umrah Packages'),
  visas('visas', 'Visa Department'),
  hotels('hotels', 'Hotels Department'),
  ticketing('ticketing', 'Ticketing Department'),
  groupTickets('groupTickets', 'Group Tickets'),
  transport('transport', 'Transport Department'),
  tours('tours', 'International Tours'),
  operations('operations', 'Operations Department'),
  accounts('accounts', 'Accounts & Finance'),
  // §16 — before this there was no marketing department, so a marketing
  // hire had to be filed as `sales` (no content access) or handed super
  // admin. The real answer to "who runs marketing" was "give them
  // everything".
  digitalMarketing('digitalMarketing', 'Website & Digital Content'),
  hr('hr', 'HR Department');

  const Department(this.id, this.label);

  final String id;
  final String label;

  static Department byId(String? id) => Department.values
      .firstWhere((d) => d.id == id, orElse: () => Department.umrah);
}

/// Which department a lead belongs to, from the service it asked about.
///
/// ── WHY THIS EXISTS ────────────────────────────────────────────────────
///
/// It did not, and the absence had a cost: `_leadFromInquiry` fell back
/// to `'umrah'` for any lead whose document carried no `dept` key, and
/// the WhatsApp/phone-intent capture path never wrote one. So EVERY
/// intent lead — a Turkey visa question, a Jeddah transfer, a group fare
/// — landed in the Umrah queue, and the Umrah team spent their day
/// triaging other departments' work while those departments saw nothing.
///
/// Keys are the service keys the forms and the registry already use
/// (sheet-model.js), plus the free-text service labels the older capture
/// paths write. Matching is case-insensitive and substring-based on
/// purpose: `service` on an Inquiry is free text a form composed
/// ("Air Ticketing", "Umrah 15-day", "Turkey visa"), not an enum.
const Map<String, Department> kServiceDepartments = {
  'umrah': Department.umrah,
  'hajj': Department.umrah,
  'visa': Department.visas,
  'hotel': Department.hotels,
  'flight': Department.ticketing,
  'ticket': Department.ticketing,
  'airticket': Department.ticketing,
  'air': Department.ticketing,
  'groupticket': Department.groupTickets,
  'group': Department.groupTickets,
  'transport': Department.transport,
  'transfer': Department.transport,
  'tour': Department.tours,
  'holiday': Department.tours,
};

/// Which key wins when a service string contains more than one.
///
/// An explicit order rather than "longest key first": that heuristic put
/// `ticket` (6) ahead of `group` (5), so "Group ticket block" routed to
/// individual ticketing — and it would have broken again on the next tie
/// somebody added. The specific reading comes before the general one,
/// and the list says so out loud.
const List<String> _servicePrecedence = [
  'groupticket', 'group',
  'umrah', 'hajj',
  'visa',
  'transport', 'transfer',
  'hotel',
  'flight', 'airticket', 'ticket', 'air',
  'tour', 'holiday',
];

/// The department for a service string, or null when nothing matches.
///
/// Null rather than a guess: a lead nobody can route belongs in the
/// triage queue where somebody will look at it, not quietly added to one
/// team's list as though it were theirs.
///
/// Matching is substring-based and separator-blind, because `service` is
/// free text a form composed — "Air Ticketing", "Umrah 15-day",
/// "Group ticket block", "Turkey visa" — and not an enum.
Department? departmentForService(String? service) {
  final raw = (service ?? '').toLowerCase();
  if (raw.trim().isEmpty) return null;
  // "Group ticket" and "groupTicket" are the same request written by two
  // different forms.
  final squashed = raw.replaceAll(RegExp(r'[^a-z0-9]'), '');
  for (final k in _servicePrecedence) {
    final dept = kServiceDepartments[k];
    if (dept == null) continue;
    if (squashed.contains(k) || raw.contains(k)) return dept;
  }
  return null;
}

/// Where an unrouted lead goes.
///
/// Sales, not Umrah. Triage is the sales desk's job; Umrah is a delivery
/// team that was receiving every unlabelled enquiry in the business
/// because it happened to be first in an enum.
const Department kUnroutedDepartment = Department.sales;

/// Firestore dates arrive in three shapes (Timestamp, ISO string,
/// millis int): the web console and `FieldValue.serverTimestamp()`
/// both write real Timestamps, while `toMap()` writes ISO strings.
/// Never cast a date field to String first — a Timestamp cast throws
/// `type 'Timestamp' is not a subtype of type 'String?'` and kills
/// the whole staff list (web admin, User Management, 2026-11-16).
/// Same shape as the `_dt` helper in the staff app
/// (`lib/models/staff_member.dart`, REG-015, 2026-11-11).
/// Uses dynamic dispatch on `millisecondsSinceEpoch` so this file
/// needs no `cloud_firestore` import.
DateTime? _dt(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v.toLocal();
  try {
    final ms = (v as dynamic).millisecondsSinceEpoch as int;
    return DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  } catch (_) {}
  if (v is String) return DateTime.tryParse(v)?.toLocal();
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v).toLocal();
  return null;
}

/// Firestore text that arrived in another shape (an object where a
/// name was expected, a number where a status was expected) reads as
/// missing, never as a crash — one mistyped document must not take
/// the whole dashboard down. Mirrors the `_dt` rule already in this
/// file. The nullable form exists because several getters fall back
/// to a derived value when the field is absent — an empty string is
/// not absent, so those call sites need null, not ''.
String _s(dynamic v) => v is String ? v : '';
String? _sn(dynamic v) => v is String ? v : null;

/// What a login is called on its badge: an Admin (Manager) is "Admin"
/// whichever department its staff record was filed under, so the Admin
/// door does not read as that department's.
String staffBadgeLabel(StaffMember me) =>
    me.role == 'systemAdmin' &&
            me.department != Department.superAdmin
        ? 'Admin'
        : me.department.label;

class StaffMember {
  const StaffMember({
    required this.email,
    required this.name,
    required this.department,
    this.enabled = true,
    this.createdAt,
    this.phone = '',
    this.jobTitle = '',
    this.branch = '',
    this.reportingManager = '',
    this.role = 'staff', // systemAdmin | deptAdmin | staff
    this.perms = const {},
    this.permsConfigured = false,
    this.costAccess = const {},
    this.mustChangePassword = false,
    this.phoneVerified = false,
    this.photoData,
    this.createdBy = '',
    this.isTestAccount = false,
    this.notify,
  });

  final String email;
  final String name;
  final Department department;
  final bool enabled;
  final DateTime? createdAt;

  /// Accounts by department, or by the CEO's own grant to this person
  /// (`accounts.desk`): the finance screens, ledgers and postings.
  bool get worksAccounts =>
      department == Department.accounts || perms['accounts.desk'] == true;

  /// Mobile number — becomes the notification number once verified.
  final String phone;
  final String jobTitle;
  final String branch;

  /// Reporting manager's email.
  final String reportingManager;

  /// System role (administration scope). Feature access is governed by
  /// [perms] — see permissions.dart.
  final String role;

  /// Granular permissions: 'module.action' → granted. Empty = legacy
  /// account keeping its pre-upgrade department access.
  final Map<String, bool> perms;

  /// True once a human has saved this account's permissions.
  ///
  /// Distinguishes "configured to hold nothing" from "never configured",
  /// which an empty map cannot. Un-ticking every box writes an empty map,
  /// and reading that as "not set up yet" is how it came to grant every
  /// permission server-side. See firestore.rules' hasPerm().
  final bool permsConfigured;

  /// Purchase / vendor cost actions the CEO granted this login by
  /// name: add, view, edit, approve, post. See [canCost].
  final Map<String, bool> costAccess;

  /// Forces a password change on the next login (set on new accounts
  /// and admin resets).
  final bool mustChangePassword;
  final bool phoneVerified;

  /// Profile photo (base64 data URI, ≤300 KB). No upload control and
  /// no avatar renders it — READ BY NOTHING; carried through edits.
  final String? photoData;
  final String createdBy;

  /// Development/testing credential — clearly marked, never for
  /// production use.
  final bool isTestAccount;

  /// The member's OWN notification preferences (`notify.events`),
  /// written by the notification matrix — the one self-service write
  /// the rules allow — and read by the server's dispatcher
  /// (functions/notify-events.js). Carried here as an opaque map so
  /// that an admin edit, which replaces the whole document, does not
  /// silently reset what the member turned off. It used to.
  final Map<String, dynamic>? notify;

  Map<String, dynamic> toMap() => {
        'name': name,
        'department': department.id,
        'enabled': enabled,
        'createdAt': createdAt?.toUtc().toIso8601String() ??
            DateTime.now().toUtc().toIso8601String(),
        'phone': phone,
        'jobTitle': jobTitle,
        'branch': branch,
        'reportingManager': reportingManager,
        'role': role,
        'perms': perms,
        'permsConfigured': permsConfigured,
        if (costAccess.isNotEmpty) 'costAccess': costAccess,
        'mustChangePassword': mustChangePassword,
        'phoneVerified': phoneVerified,
        'photoData': photoData,
        'createdBy': createdBy,
        'isTestAccount': isTestAccount,
        if (notify != null) 'notify': notify,
      };

  factory StaffMember.fromMap(String email, Map<String, dynamic> m) =>
      StaffMember(
        email: email,
        name: m['name'] as String? ?? email,
        department: Department.byId(m['department'] as String?),
        enabled: m['enabled'] as bool? ?? false,
        createdAt: _dt(m['createdAt']),
        phone: m['phone'] as String? ?? '',
        jobTitle: m['jobTitle'] as String? ?? '',
        branch: m['branch'] as String? ?? '',
        reportingManager: m['reportingManager'] as String? ?? '',
        role: m['role'] as String? ?? 'staff',
        perms: Map<String, bool>.from(m['perms'] as Map? ?? const {}),
        permsConfigured: m['permsConfigured'] as bool? ?? false,
        costAccess: {
          for (final e in (m['costAccess'] as Map? ?? const {}).entries)
            if (e.value == true) '${e.key}': true,
        },
        mustChangePassword: m['mustChangePassword'] as bool? ?? false,
        phoneVerified: m['phoneVerified'] as bool? ?? false,
        photoData: m['photoData'] as String?,
        createdBy: m['createdBy'] as String? ?? '',
        isTestAccount: m['isTestAccount'] as bool? ?? false,
        notify: m['notify'] is Map
            ? Map<String, dynamic>.from(m['notify'] as Map)
            : null,
      );
}

/// Category → Service → RateOption (e.g. Umrah Visa → Saudi Umrah Visa →
/// 10/15/28/90-day/1-year rates).
class ServiceCategory {
  const ServiceCategory({
    this.id = '',
    required this.title,
    this.subtitle = '',
    this.icon = 'category',
    this.dept = 'visas',
    this.order = 0,
    this.enabled = true,
  });

  final String id;
  final String title;
  final String subtitle;
  final String icon;
  final String dept;
  final int order;
  final bool enabled;

  Map<String, dynamic> toMap() => {
        'title': title,
        'subtitle': subtitle,
        'icon': icon,
        'dept': dept,
        'order': order,
        'enabled': enabled,
      };

  factory ServiceCategory.fromMap(String id, Map<String, dynamic> m) =>
      ServiceCategory(
        id: id,
        title: m['title'] as String? ?? '',
        subtitle: m['subtitle'] as String? ?? '',
        icon: m['icon'] as String? ?? 'category',
        dept: m['dept'] as String? ?? 'visas',
        order: (m['order'] as num?)?.toInt() ?? 0,
        enabled: m['enabled'] as bool? ?? true,
      );
}

class ServiceItem {
  const ServiceItem({
    this.id = '',
    required this.categoryId,
    required this.title,
    this.description = '',
    this.imageUrl,
    this.order = 0,
    this.enabled = true,
  });

  final String id;
  final String categoryId;
  final String title;
  final String description;
  final String? imageUrl;
  final int order;
  final bool enabled;

  Map<String, dynamic> toMap() => {
        'categoryId': categoryId,
        'title': title,
        'description': description,
        'imageUrl': imageUrl,
        'order': order,
        'enabled': enabled,
      };

  factory ServiceItem.fromMap(String id, Map<String, dynamic> m) =>
      ServiceItem(
        id: id,
        categoryId: m['categoryId'] as String? ?? '',
        title: m['title'] as String? ?? '',
        description: m['description'] as String? ?? '',
        imageUrl: m['imageUrl'] as String?,
        order: (m['order'] as num?)?.toInt() ?? 0,
        enabled: m['enabled'] as bool? ?? true,
      );
}

class RateOption {
  const RateOption({
    this.id = '',
    required this.serviceId,
    required this.label,
    required this.pricePkr,
    this.detail = '',
    this.order = 0,
    this.enabled = true,
  });

  final String id;
  final String serviceId;
  final String label; // e.g. "28 Days Visa"
  final num pricePkr;
  final String detail; // e.g. "Processing 3–7 working days"
  final int order;
  final bool enabled;

  Map<String, dynamic> toMap() => {
        'serviceId': serviceId,
        'label': label,
        'pricePkr': money2(pricePkr),
        'detail': detail,
        'order': order,
        'enabled': enabled,
      };

  factory RateOption.fromMap(String id, Map<String, dynamic> m) =>
      RateOption(
        id: id,
        serviceId: m['serviceId'] as String? ?? '',
        label: m['label'] as String? ?? '',
        pricePkr: (m['pricePkr'] as num?) ?? 0,
        detail: m['detail'] as String? ?? '',
        order: (m['order'] as num?)?.toInt() ?? 0,
        enabled: m['enabled'] as bool? ?? true,
      );
}

class Review {
  const Review({
    this.id = '',
    required this.name,
    required this.detail,
    required this.quote,
    this.stars = 5,
    this.order = 0,
    this.enabled = true,
    this.imageData,
    this.videoUrl,
  });

  final String id;
  final String name;
  final String detail;
  final String quote;
  final int stars;
  final int order;
  final bool enabled;

  /// Customer photo or review screenshot (base64 data URI, ≤600 KB).
  final String? imageData;

  /// Video testimonial link (YouTube or direct MP4).
  final String? videoUrl;

  Map<String, dynamic> toMap() => {
        'name': name,
        'detail': detail,
        'quote': quote,
        'stars': stars,
        'order': order,
        'enabled': enabled,
        'imageData': imageData,
        'videoUrl': videoUrl,
      };

  factory Review.fromMap(String id, Map<String, dynamic> m) => Review(
        id: id,
        name: m['name'] as String? ?? '',
        detail: m['detail'] as String? ?? '',
        quote: m['quote'] as String? ?? '',
        stars: (m['stars'] as num?)?.toInt() ?? 5,
        order: (m['order'] as num?)?.toInt() ?? 0,
        enabled: m['enabled'] as bool? ?? true,
        imageData: m['imageData'] as String?,
        videoUrl: m['videoUrl'] as String?,
      );
}

/// Airline shown in the partners section (admin-managed).
class Airline {
  const Airline(
      {this.id = '',
      required this.name,
      this.order = 0,
      this.enabled = true,
      this.logoData,
      this.logoAsset});

  final String id;
  final String name;
  final int order;
  final bool enabled;

  /// Airline logo uploaded by the admin (base64 data URI, ≤600 KB).
  final String? logoData;

  /// Bundled logo asset for the built-in airline list (real airline
  /// marks shipped with the app; admin uploads take priority).
  final String? logoAsset;

  Map<String, dynamic> toMap() => {
        'name': name,
        'order': order,
        'enabled': enabled,
        'logoData': logoData,
      };

  factory Airline.fromMap(String id, Map<String, dynamic> m) => Airline(
        id: id,
        name: m['name'] as String? ?? '',
        order: (m['order'] as num?)?.toInt() ?? 0,
        enabled: m['enabled'] as bool? ?? true,
        logoData: m['logoData'] as String?,
      );
}

/// Admin-configurable required document for the booking flow.
class DocRequirement {
  const DocRequirement({
    this.id = '',
    required this.title,
    this.appliesTo = 'all', // all | umrah | tours
    this.order = 0,
    this.enabled = true,
  });

  final String id;
  final String title;
  final String appliesTo;
  final int order;
  final bool enabled;

  Map<String, dynamic> toMap() => {
        'title': title,
        'appliesTo': appliesTo,
        'order': order,
        'enabled': enabled,
      };

  factory DocRequirement.fromMap(String id, Map<String, dynamic> m) =>
      DocRequirement(
        id: id,
        title: m['title'] as String? ?? '',
        appliesTo: m['appliesTo'] as String? ?? 'all',
        order: (m['order'] as num?)?.toInt() ?? 0,
        enabled: m['enabled'] as bool? ?? true,
      );
}

class FaqDoc {
  const FaqDoc({
    this.id = '',
    required this.question,
    required this.answer,
    this.category = 'General',
    this.order = 0,
    this.enabled = true,
  });

  final String id;
  final String question;
  final String answer;
  final String category;
  final int order;
  final bool enabled;

  Map<String, dynamic> toMap() => {
        'question': question,
        'answer': answer,
        'category': category,
        'order': order,
        'enabled': enabled,
      };

  factory FaqDoc.fromMap(String id, Map<String, dynamic> m) => FaqDoc(
        id: id,
        question: m['question'] as String? ?? '',
        answer: m['answer'] as String? ?? '',
        category: m['category'] as String? ?? 'General',
        order: (m['order'] as num?)?.toInt() ?? 0,
        enabled: m['enabled'] as bool? ?? true,
      );
}

class Offer {
  const Offer({
    this.id = '',
    required this.title,
    required this.detail,
    this.badge = 'OFFER',
    this.targetPath = '/umrah-packages',
    this.order = 0,
    this.enabled = true,
  });

  final String id;
  final String title;
  final String detail;
  final String badge;
  final String targetPath;
  final int order;
  final bool enabled;

  Map<String, dynamic> toMap() => {
        'title': title,
        'detail': detail,
        'badge': badge,
        'targetPath': targetPath,
        'order': order,
        'enabled': enabled,
      };

  factory Offer.fromMap(String id, Map<String, dynamic> m) => Offer(
        id: id,
        title: m['title'] as String? ?? '',
        detail: m['detail'] as String? ?? '',
        badge: m['badge'] as String? ?? 'OFFER',
        targetPath: m['targetPath'] as String? ?? '/umrah-packages',
        order: (m['order'] as num?)?.toInt() ?? 0,
        enabled: m['enabled'] as bool? ?? true,
      );
}

/// Title → URL words. Lowercase, ASCII letters/digits, single dashes.
///
/// Must produce the same string as `slugifyTitle` in tool/seo/posts.mjs
/// — the app resolves a link with this and the prerenderer names the
/// file with that, and a disagreement is a 404 on a page that exists.
/// The fixtures in tool/rules/newsslug.test.mjs run both.
String slugifyTitle(String title) => title
    .toLowerCase()
    .replaceAll(RegExp(r"['\u2019]"), '')
    .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '')
    .split('-')
    .where((w) => w.isNotEmpty)
    .take(8)
    .join('-');

class Post {
  const Post({
    this.id = '',
    required this.title,
    required this.body,
    this.imageUrl,
    this.publishedAt,
    this.enabled = true,
  });

  final String id;
  final String title;
  final String body;
  final String? imageUrl;
  final DateTime? publishedAt;
  final bool enabled;

  /// The words-and-id URL this post is published at.
  ///
  /// ── WHY THE ID IS STILL IN IT ──────────────────────────────────────
  ///
  /// A slug derived from the title ALONE has to answer "what if two
  /// posts are called the same thing?", and the answer has to be
  /// identical in Dart (the app resolving a link) and in JavaScript (the
  /// prerenderer naming a file). Any disambiguation rule — a counter, a
  /// date suffix, first-one-wins — needs both sides to agree on the
  /// ORDER of the posts to produce the same answer, and they read the
  /// collection through different clients.
  ///
  /// Appending the document id makes the slug unique by construction, so
  /// there is no collision rule to keep in step and no ordering to
  /// agree on. tool/rules/newsslug.test.mjs runs the same fixtures
  /// through both implementations.
  ///
  /// Six characters of the id: enough that a clash needs the same six
  /// leading characters AND the same title, and short enough that the
  /// URL still reads as words.
  String get slug {
    final words = slugifyTitle(title);
    final tail = id.length <= 6 ? id : id.substring(0, 6);
    if (tail.isEmpty) return words;
    return words.isEmpty ? tail : '$words-$tail';
  }

  Map<String, dynamic> toMap() => {
        'title': title,
        'body': body,
        'imageUrl': imageUrl,
        'publishedAt': publishedAt?.toUtc().toIso8601String() ??
            DateTime.now().toUtc().toIso8601String(),
        'enabled': enabled,
      };

  factory Post.fromMap(String id, Map<String, dynamic> m) => Post(
        id: id,
        title: m['title'] as String? ?? '',
        body: m['body'] as String? ?? '',
        imageUrl: m['imageUrl'] as String?,
        publishedAt: _dt(m['publishedAt']),
        enabled: m['enabled'] as bool? ?? true,
      );
}

/// Invoice / receipt line item.
/// One named fact of an invoice line, as printed: `Sector`, `LHE › JED`.
class ItemDetail {
  const ItemDetail(this.label, this.value);
  final String label;
  final String value;
}

class InvoiceItem {
  const InvoiceItem(
      {required this.title,
      this.qty = 1,
      required this.unitPkr,
      this.unitFx = 0,
      this.details = const [],
      this.rowId = ''});

  /// The imported traveller record this line bills (`row:…` from an
  /// imported sheet, `list:…` from a saved list); '' when typed.
  final String rowId;
  final String title;
  final int qty;
  final num unitPkr;

  /// The price as typed on an invoice issued in SAR or USD; 0 on a
  /// rupee invoice. [unitPkr] is this at the invoice's rate.
  final num unitFx;

  /// Everything the service form was told, fact by fact, for the PDF
  /// and the statements. Empty on a line that was typed by hand.
  final List<ItemDetail> details;

  num get totalPkr => money2(qty * unitPkr);

  /// The first words of the line: `Air ticket`, `Hotel`.
  String get heading => title.split(' · ').first.trim();

  /// The heading as it prints: a word said twice running is said once
  /// ("Umrah Visa visa" is "Umrah Visa").
  String get cleanHeading {
    final out = <String>[];
    for (final w in heading.split(RegExp(r'\s+'))) {
      if (out.isNotEmpty && out.last.toLowerCase() == w.toLowerCase()) continue;
      out.add(w);
    }
    return out.join(' ');
  }

  /// The facts worth printing under the heading: one the heading
  /// already says (the passenger's name, the visa type) is not said
  /// again.
  List<ItemDetail> get cleanDetails {
    final said = heading.toLowerCase();
    return [
      for (final d in details)
        if (d.label == 'Calculation' ||
            !said.contains(d.value.trim().toLowerCase()))
          d,
    ];
  }

  /// The heading as the invoice prints it. A line built by the
  /// service form titles itself `Hotel · …`, so its first segment is
  /// the heading. A Posting Center / Add entry line titles itself
  /// with a comma summary (`Hotel: Guest, Hotel name, City, date` or
  /// `Hotel name, City — Guest`): the whole summary is not a heading,
  /// it is the entered facts run together, so the invoice heads the
  /// line with its service and prints every fact labelled under it
  /// (owner, 25 Dec: guest, hotel, city and check-in were missing
  /// because the summary swallowed them).
  String get invoiceHeading {
    if (title.contains(' · ')) return cleanHeading;
    final colon = title.indexOf(': ');
    if (colon > 0 && colon <= 30) return title.substring(0, colon).trim();
    final labels = {for (final d in details) d.label};
    if (labels.contains('Hotel')) return 'Hotel';
    if (labels.contains('Visa type')) return 'Visa';
    if (labels.contains('Sector') ||
        labels.contains('PNR') ||
        labels.contains('Ticket number')) {
      return 'Air ticket';
    }
    if (labels.contains('Pickup')) return 'Transport';
    if (labels.contains('Package')) return 'Umrah package';
    if (labels.contains('Destination')) return 'Tour';
    return cleanHeading;
  }

  /// Every entered fact, for the invoice: nothing the form was told
  /// is dropped because the title's summary also says it. The
  /// statement keeps its tidy [cleanDetails]; the invoice is the
  /// document of record and shows guest, hotel, city, check-in,
  /// check-out and the rest, each under its own label.
  List<ItemDetail> get invoiceDetails {
    final seen = <String>{};
    return [
      for (final d in details)
        if (d.value.trim().isNotEmpty &&
            seen.add('${d.label}\u0000${d.value.trim().toLowerCase()}'))
          d,
    ];
  }

  /// The entered wording after the heading that no fact already says:
  /// "Umrah Visa", "Saudia", "Badar Al Maasa, Makkah", "Airblue (PA)".
  /// A stored line may carry only sparse facts (Travellers, Duration)
  /// while its title holds the whole service; dropping these segments
  /// left hotel and airline names off invoices, vendor bills and
  /// statements (owner, 19 Dec). A segment counts as said only when
  /// every word of it already stands in the heading or a fact.
  List<String> get enteredDetailSegments {
    Set<String> words(String s) => s
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((w) => w.isNotEmpty)
        .toSet();
    final said = <String>{
      ...words(heading),
      for (final d in details) ...words(d.label),
      for (final d in details) ...words(d.value),
    };
    return [
      for (final s in title.split(' · ').skip(1))
        if (s.trim().isNotEmpty &&
            !s.toLowerCase().contains('(per ') &&
            !words(s).every(said.contains))
          s.trim(),
    ];
  }

  /// How the line is named in a calculation or statement list: the
  /// heading with what distinguishes it — "Hotel — Badar Al Maasa,
  /// Makkah", "Air ticket — Test Traveller One · Airblue (PA)".
  String get calculationLabel {
    final rest = [
      for (final s in title.split(' · ').skip(1))
        if (s.trim().isNotEmpty) s.trim(),
    ];
    if (rest.isNotEmpty) return '$cleanHeading — ${rest.take(2).join(' · ')}';
    // A comma-summary title: name the line by its service and the
    // facts that distinguish it, not by the whole summary again.
    String? fact(String label) {
      for (final d in details) {
        if (d.label == label && d.value.trim().isNotEmpty) return d.value.trim();
      }
      return null;
    }

    final parts = <String>[
      if (fact('Hotel') != null)
        [fact('Hotel'), fact('City')].whereType<String>().join(', '),
      if (fact('Guest name') != null) fact('Guest name')!,
      if (fact('Passenger name') != null) fact('Passenger name')!,
      if (fact('Sector') != null) fact('Sector')!,
      if (fact('Visa type') != null) fact('Visa type')!,
      if (fact('Pickup') != null && fact('Drop-off') != null)
        '${fact('Pickup')} › ${fact('Drop-off')}',
      if (fact('Package') != null) fact('Package')!,
      if (fact('Destination') != null) fact('Destination')!,
    ];
    if (parts.isEmpty) return cleanHeading;
    return '$invoiceHeading — ${parts.take(2).join(' · ')}';
  }

  /// The service on a statement or a ledger: the heading, then its
  /// facts beside it when they are short, under it when they are not.
  String get statementLine {
    const short = {
      'Passport number': 'Passport',
      'Passenger name': 'Passenger',
      'Hotel confirmation number': 'Confirmation',
    };
    // A comma-summary title (Add entry / Posting Center) is the
    // entered facts run together, not a heading: cleanDetails would
    // drop guest, hotel, city and check-in as "already said" — the
    // same bug the invoice had, on the voucher and statement too
    // (owner, 25 Dec). Head it with its service, facts labelled.
    final summary = !title.contains(' · ') &&
        title.contains(', ') &&
        details.isNotEmpty &&
        invoiceHeading != cleanHeading;
    final facts = details.isEmpty
        ? detailRows
        : [
            if (enteredDetailSegments.isNotEmpty)
              'Details: ${withCityNames(enteredDetailSegments.join(' · '))}',
            for (final d in summary ? invoiceDetails : cleanDetails)
              if (d.label != 'Calculation')
                '${short[d.label] ?? d.label}: ${withCityNames(d.value)}',
          ];
    // A legacy per-person transport line's qty is its persons, not
    // vehicles: its rate is per vehicle, so no qty prefix stands.
    final legacyTransport =
        cleanHeading.toLowerCase().contains('transport') &&
            title.toLowerCase().contains('(per person)');
    final head =
        '${qty > 1 && !legacyTransport ? '$qty × ' : ''}$cleanHeading';
    if (facts.isEmpty) return head;
    final all = facts.join(' · ');
    return head.length + all.length <= 78 ? '$head · $all' : '$head\n   $all';
  }

  /// The line in full, one fact per row.
  List<String> get detailRows => details.isNotEmpty
      ? [
          if (enteredDetailSegments.isNotEmpty)
            'Details: ${withCityNames(enteredDetailSegments.join(' · '))}',
          for (final d in details)
            '${d.label}: ${withCityNames(d.value)}',
        ]
      : title
          .split(' · ')
          .skip(1)
          .map((s) => withCityNames(s.trim()))
          .toList();

  Map<String, dynamic> toMap() => {
        'title': title,
        'qty': qty,
        // A line priced in SAR or USD keeps its rupees to more than two
        // places, so qty × unitPkr is the line's own qty × price × rate
        // rounded once (what it posts), not a rounded unit times qty.
        'unitPkr': unitFx > 0 ? unitPkr : money2(unitPkr),
        if (unitFx > 0) 'unitFx': money2(unitFx),
        if (rowId.isNotEmpty) 'rowId': rowId,
        if (details.isNotEmpty)
          'details': [
            for (final d in details) {'l': d.label, 'v': d.value},
          ],
      };

  factory InvoiceItem.fromMap(Map<String, dynamic> m) => InvoiceItem(
        title: m['title'] as String? ?? '',
        qty: (m['qty'] as num?)?.toInt() ?? 1,
        unitPkr: (m['unitPkr'] as num?) ?? 0,
        unitFx: (m['unitFx'] as num?) ?? 0,
        rowId: '${m['rowId'] ?? ''}',
        details: [
          for (final d in (m['details'] as List? ?? const []))
            if (d is Map && '${d['v'] ?? ''}'.trim().isNotEmpty)
              ItemDetail('${d['l'] ?? ''}', '${d['v']}'),
        ],
      );
}

/// Invoice (kind=invoice) or payment receipt (kind=receipt).
///
/// [partyType] switches between B2C (retail customer) and B2B (travel
/// agent) documents. For B2B, [customerName] carries the agent name and
/// [agencyName] the agency; the PDFs label the fields accordingly.
class InvoiceDoc {
  const InvoiceDoc({
    this.id = '',
    required this.number,
    this.kind = 'invoice',
    this.partyType = 'b2c', // b2c | b2b
    required this.customerName,
    this.agencyName = '',
    this.agentId = '',
    required this.phone,
    this.email = '',
    required this.dept,
    this.serviceCategory = '',
    required this.items,
    this.discountPkr = 0,
    this.discountPct = 0,
    this.marginPkr = 0,
    this.taxPkr = 0,
    this.paidPkr = 0,
    this.status = 'unpaid',
    this.notes = '',
    this.terms = '',
    this.createdBy = '',
    this.createdAt,
    this.paidAt,
    this.paymentMethod,
    this.relatedNumber,
    this.quotationNumber = '',
    this.payerName = '',
    this.bookingNumber = '',
    this.travel = const {},
    this.receiptGroup = '',
    this.offInvoice = '',
    this.onAccount = false,
    this.ledgerPending = false,
    this.currency = 'PKR',
    this.fxRate = '',
    this.totalFx = 0,
    this.discountFx = 0,
    this.rateSource = '',
    this.amendments = const [],
    this.deletedReceiptNumbers = const [],
  });

  /// The numbers of receipts of this invoice that were deleted. A number is
  /// never given out again: the printed receipt and the files of the old one
  /// would show on the new one (lib/data/invoice_payment.dart,
  /// receiptNumberFor).
  final List<String> deletedReceiptNumbers;

  /// The currency the invoice was issued in. The books stay in rupees:
  /// every PKR figure here is that amount at [fxRate], the rate fixed
  /// on the day the invoice was made and never changed afterwards.
  final String currency;
  final String fxRate;
  final num totalFx;
  final num discountFx;

  /// daily, override, quotation or invoice (a receipt).
  final String rateSource;

  /// Changes made after a quotation was confirmed, kept as saved.
  final List<dynamic> amendments;

  bool get isForeign => currency != 'PKR' && fxRate.isNotEmpty;
  double get fxRateValue => double.tryParse(fxRate) ?? 0;

  /// What is still owed, in the invoice's own currency.
  num get balanceFx =>
      !isForeign || fxRateValue <= 0 ? 0 : money2(balancePkr / fxRateValue);

  final String id;
  final String number;
  final String kind; // invoice | receipt
  final String partyType; // b2c | b2b
  final String customerName; // B2B: agent name
  final String agencyName; // B2B only

  /// The saved travel agent account this invoice is posted to; ''
  /// when the agent was typed by hand.
  final String agentId;
  final String phone;
  final String email;
  final String dept;
  final String serviceCategory;
  final List<InvoiceItem> items;

  /// Flat discount in PKR, applied after the percentage discount.
  final num discountPkr;

  /// Percentage discount on the subtotal (0–100).
  final double discountPct;

  /// Extra margin / service charges added on top.
  final num marginPkr;

  /// Tax / government fees.
  final num taxPkr;

  /// Amount already received against this document.
  final num paidPkr;
  final String status; // unpaid | partial | paid | cancelled
  final String notes;

  /// Per-document terms override ('' = branding default).
  final String terms;
  final String createdBy;
  final DateTime? createdAt;
  final DateTime? paidAt;
  final String? paymentMethod;
  final String? relatedNumber; // receipt → its invoice number

  /// The quotation this invoice was made from, '' when it was not.
  final String quotationNumber;

  /// The Booking CRM booking this invoice was raised from; '' when the
  /// invoice came first (its booking is then made from it).
  final String bookingNumber;

  /// Optional hotel, transport and flight details of an Umrah invoice,
  /// for its voucher: {hotels: [...], transport: [...], flights: [...]}.
  final Map<String, dynamic> travel;

  /// A receipt: who handed the money over, when that is not the
  /// account's own name. '' otherwise.
  final String payerName;

  /// A receipt that is one share of a combined payment: the combined
  /// receipt's number, the same on every share. '' otherwise.
  final String receiptGroup;

  /// A receipt whose money stayed with its account when the invoice it
  /// was received on went to another one: that invoice's number. It is
  /// money on account now, on no invoice. '' otherwise.
  final String offInvoice;

  /// A receipt for money received on the account and on no invoice: an
  /// advance, or what a payment came to more than its invoices.
  final bool onAccount;

  /// Whether a receipt's money is on the account and on no invoice, in
  /// either way: received so, or left there when its invoice went to another
  /// account ([offInvoice] has that invoice's number).
  bool get moneyOnAccount => onAccount || offInvoice.isNotEmpty;

  /// What stands where a receipt names its invoice: the invoice's number, or
  /// `On account` for money that is on none.
  String get againstText =>
      moneyOnAccount ? 'On account' : relatedNumber ?? '';

  /// The ledger does not hold this invoice as it was saved. The server
  /// and the save write it beside the invoice; it is only read here.
  final bool ledgerPending;

  bool get isB2b => partyType == 'b2b';

  /// Each service in words with every fact of it, for a statement.
  List<String> get detailLines => [
        for (final i in items) i.statementLine,
      ];

  num get subtotalPkr =>
      money2(items.fold<num>(0, (sum, item) => sum + item.totalPkr));

  num get discountTotalPkr =>
      money2((subtotalPkr * discountPct / 100).round() + discountPkr);

  /// Grand total: subtotal − discounts + margin + tax. What the
  /// customer owes.
  num get totalPkr =>
      money2(subtotalPkr - discountTotalPkr + marginPkr + taxPkr);

  /// What the agency actually EARNED on this invoice — the total less
  /// the tax it is merely collecting.
  ///
  /// `taxPkr` is a government fee charged on top and owed onward; it is
  /// not the agency's money at any point. Crediting it to
  /// `sales_<dept>` — which is what posting the whole `totalPkr` as one
  /// sale did — overstates revenue by every rupee of tax ever charged,
  /// and leaves nothing on the balance sheet showing what is owed. The
  /// seeded chart has carried a `taxes_payable` account since the
  /// finance module shipped and nothing had ever posted to it.
  ///
  /// The discount is deliberately NOT split out the same way. A
  /// discount on a package price is a trade discount — it is how the
  /// price was arrived at, not an expense — so revenue is correctly
  /// recorded net of it. Tax is different in kind, not in degree.
  num get revenuePkr => money2(totalPkr - taxPkr);

  num get balancePkr => money2(totalPkr - paidPkr);

  /// How much the customer actually handed over AT INVOICING, given how
  /// much has since been settled by a numbered receipt.
  ///
  /// ── WHY THIS IS NOT JUST `paidPkr` ─────────────────────────────────
  ///
  /// `paidPkr` carries two incompatible meanings over an invoice's life.
  /// The editor writes it as "advance taken at invoicing", and the
  /// ledger backs that reading with a `<number>-ADV` receipt voucher.
  /// But `markInvoicePaid` posts a SEPARATE `RCP-…` receipt for the
  /// balance and then overwrites `paidPkr` with the grand total — from
  /// that moment the field means "total received so far", and the -ADV
  /// voucher it is supposed to describe no longer matches it.
  ///
  /// Posting from the raw field after that point re-posts the whole
  /// invoice as an advance, on top of the RCP receipt that already
  /// recorded the same money: cash doubled, and the customer's
  /// receivable driven negative so their statement says the agency owes
  /// THEM. Subtracting what a receipt has already settled restores the
  /// original meaning in every case — including the ordinary one, where
  /// nothing has been settled and this returns `paidPkr` unchanged.
  ///
  /// Clamped at zero: a hand-edited invoice whose receipts exceed its
  /// paid figure should post no advance, not a negative one.
  num advanceGiven(num settledPkr) =>
      (paidPkr - settledPkr).clamp(0, paidPkr);

  Map<String, dynamic> toMap() => {
        'number': number,
        'kind': kind,
        'partyType': partyType,
        'customerName': customerName,
        'agencyName': agencyName,
        if (agentId.isNotEmpty) 'agentId': agentId,
        'phone': phone,
        'email': email,
        'dept': dept,
        'serviceCategory': serviceCategory,
        'items': items.map((i) => i.toMap()).toList(),
        'discountPkr': money2(discountPkr),
        'discountPct': discountPct,
        'marginPkr': money2(marginPkr),
        'taxPkr': money2(taxPkr),
        'paidPkr': money2(paidPkr),
        'status': status,
        'notes': notes,
        'terms': terms,
        'createdBy': createdBy,
        'createdAt': createdAt?.toUtc().toIso8601String() ??
            DateTime.now().toUtc().toIso8601String(),
        'paidAt': paidAt?.toUtc().toIso8601String(),
        'paymentMethod': paymentMethod,
        'relatedNumber': relatedNumber,
        if (quotationNumber.isNotEmpty) 'quotationNumber': quotationNumber,
        if (payerName.isNotEmpty) 'payerName': payerName,
        if (bookingNumber.isNotEmpty) 'bookingNumber': bookingNumber,
        if (travel.isNotEmpty) 'travel': travel,
        if (receiptGroup.isNotEmpty) 'receiptGroup': receiptGroup,
        if (offInvoice.isNotEmpty) 'offInvoice': offInvoice,
        if (onAccount) 'onAccount': true,
        if (currency != 'PKR') 'currency': currency,
        if (currency != 'PKR') 'fxRate': fxRate,
        if (currency != 'PKR') 'totalFx': money2(totalFx),
        if (currency != 'PKR' && discountFx > 0) 'discountFx': money2(discountFx),
        if (currency != 'PKR') 'rateSource': rateSource,
        if (amendments.isNotEmpty) 'amendments': amendments,
        if (deletedReceiptNumbers.isNotEmpty)
          'deletedReceiptNumbers': deletedReceiptNumbers,
      };

  factory InvoiceDoc.fromMap(String id, Map<String, dynamic> m) =>
      InvoiceDoc(
        id: id,
        number: m['number'] as String? ?? '',
        kind: m['kind'] as String? ?? 'invoice',
        partyType: m['partyType'] as String? ?? 'b2c',
        customerName: m['customerName'] as String? ?? '',
        agencyName: m['agencyName'] as String? ?? '',
        agentId: m['agentId'] as String? ?? '',
        phone: m['phone'] as String? ?? '',
        email: m['email'] as String? ?? '',
        dept: m['dept'] as String? ?? 'accounts',
        serviceCategory: m['serviceCategory'] as String? ?? '',
        items: [
          for (final i in (m['items'] as List? ?? const []))
            InvoiceItem.fromMap(Map<String, dynamic>.from(i)),
        ],
        discountPkr: (m['discountPkr'] as num?) ?? 0,
        discountPct: (m['discountPct'] as num?)?.toDouble() ?? 0,
        marginPkr: (m['marginPkr'] as num?) ?? 0,
        taxPkr: (m['taxPkr'] as num?) ?? 0,
        paidPkr: (m['paidPkr'] as num?) ?? 0,
        status: m['status'] as String? ?? 'unpaid',
        notes: m['notes'] as String? ?? '',
        terms: m['terms'] as String? ?? '',
        createdBy: m['createdBy'] as String? ?? '',
        createdAt: _dt(m['createdAt']),
        paidAt: _dt(m['paidAt']),
        paymentMethod: m['paymentMethod'] as String?,
        relatedNumber: m['relatedNumber'] as String?,
        quotationNumber: m['quotationNumber'] as String? ?? '',
        payerName: m['payerName'] as String? ?? '',
        bookingNumber: m['bookingNumber'] as String? ?? '',
        travel: m['travel'] is Map
            ? Map<String, dynamic>.from(m['travel'] as Map)
            : const {},
        receiptGroup: m['receiptGroup'] as String? ?? '',
        offInvoice: m['offInvoice'] as String? ?? '',
        onAccount: m['onAccount'] == true,
        ledgerPending: m['ledgerPending'] == true,
        currency: m['currency'] as String? ?? 'PKR',
        fxRate: '${m['fxRate'] ?? ''}',
        totalFx: m['totalFx'] as num? ?? 0,
        discountFx: (m['discountFx'] as num?) ?? 0,
        rateSource: m['rateSource'] as String? ?? '',
        amendments: m['amendments'] as List? ?? const [],
        deletedReceiptNumbers: [
          for (final n in (m['deletedReceiptNumbers'] as List? ?? const []))
            '$n',
        ],
      );
}

/// Admin-defined bot automation rule: if a visitor message contains any of
/// the keywords, the assistant answers with [reply].
class BotRule {
  const BotRule({
    this.id = '',
    required this.keywords,
    required this.reply,
    this.order = 0,
    this.enabled = true,
  });

  final String id;
  final List<String> keywords;
  final String reply;
  final int order;
  final bool enabled;

  Map<String, dynamic> toMap() => {
        'keywords': keywords,
        'reply': reply,
        'order': order,
        'enabled': enabled,
      };

  factory BotRule.fromMap(String id, Map<String, dynamic> m) => BotRule(
        id: id,
        keywords: List<String>.from(m['keywords'] as List? ?? const []),
        reply: m['reply'] as String? ?? '',
        order: (m['order'] as num?)?.toInt() ?? 0,
        enabled: m['enabled'] as bool? ?? true,
      );
}

/// Unified CRM view over inquiries and bookings.
enum LeadKind { inquiry, booking }

enum LeadStatus {
  fresh('new', 'New'),
  contacted('contacted', 'Contacted'),
  quoted('quoted', 'Quoted'),
  won('won', 'Won'),
  lost('lost', 'Lost');

  const LeadStatus(this.id, this.label);
  final String id;
  final String label;

  static LeadStatus byId(String? id) => LeadStatus.values
      .firstWhere((s) => s.id == id, orElse: () => LeadStatus.fresh);
}

class Lead {
  const Lead({
    required this.id,
    required this.kind,
    required this.name,
    required this.phone,
    required this.summary,
    required this.dept,
    required this.status,
    this.followUpAt,
    this.createdAt,
    this.raw = const {},
  });

  final String id;
  final LeadKind kind;
  final String name;
  final String phone;
  final String summary;
  final String dept;
  final LeadStatus status;
  final DateTime? followUpAt;
  final DateTime? createdAt;
  final Map<String, dynamic> raw;

  String get collection =>
      kind == LeadKind.inquiry ? 'inquiries' : 'bookings';

  // ── CRM extras carried in [raw] so both inquiries and bookings share
  //    one lead pipeline without schema migrations.
  String get email => _s(raw['email']);
  String get city => _s(raw['city']);
  String get service =>
      _sn(raw['service']) ?? _sn(raw['packageTitle']) ?? '';
  String get campaign => _s(raw['campaign']);
  String get source =>
      _sn(raw['source']) ??
      (kind == LeadKind.booking ? 'website booking' : 'website');
  String get assignedTo => _s(raw['assignedTo']);

  /// WHICH AD produced this lead — source, medium, campaign, campaign
  /// id, ad set, ad, click id, referring host and landing page.
  ///
  /// It has been written on every lead since attribution shipped and
  /// had no getter, so nothing in the console could read it. The CRM
  /// showed `Source: meta-ads` and stopped; the question the owner
  /// actually asks — which ad set is paying for itself — had no answer
  /// on screen even though the answer was in the document.
  ///
  /// Rendered through `attributionRows` (core/marketing/
  /// attribution_labels.dart), never raw: `utm_term` is an AD SET on
  /// Meta and a KEYWORD on Google, and printing the key would state one
  /// of those wrongly.
  Map<String, dynamic> get attribution {
    final a = raw['attribution'];
    if (a is! Map) return const {};
    return {for (final e in a.entries) '${e.key}': e.value};
  }

  /// The MF-REQ- reference the customer was shown and quotes back.
  ///
  /// It has been WRITTEN on every lead since references existed
  /// (inquiry.dart) and had no getter, so nothing rendered it, the
  /// search could not find it and the CSV and PDF exports omitted it. A
  /// customer on WhatsApp says "MF-REQ-20260821-0007" and the CRM had no
  /// way to answer.
  ///
  /// `requestNumber` is the key a booking carries; both are the same
  /// thing under different names in two collections.
  String get requestRef =>
      _sn(raw['requestRef']) ?? _sn(raw['number']) ?? '';

  /// What this lead is worth, in rupees. Zero when nobody has said.
  ///
  /// ── THE NUMBER THAT WAS NOT THERE ──────────────────────────────────
  ///
  /// Without it there is no pipeline value, no average deal size and —
  /// now that a lead finally records which ad it came from — no campaign
  /// ROI, which for a B2C travel agency is the number that decides where
  /// next month's money goes. "We got 40 leads from that campaign" and
  /// "that campaign paid for itself" are different sentences, and only
  /// the second one is a decision.
  ///
  /// Deliberately the operator's ESTIMATE, not a derived figure. It is
  /// set when a lead is quoted and corrected when it is won; deriving it
  /// from an invoice would mean it only exists after the money does,
  /// which is exactly too late to be a pipeline number. A booking's own
  /// total is used when nothing has been typed, because that one IS
  /// known.
  num get valuePkr {
    final typed = raw['valuePkr'];
    if (typed is num && typed > 0) return typed;
    final booked = raw['totalPkr'];
    if (booked is num && booked > 0) return booked;
    return 0;
  }
  String get paymentStatus =>
      _sn(raw['paymentStatus']) ?? 'pending';

  /// When the deal was actually won — stamped on the status
  /// transition since Aug 2026; null for wins recorded before that.
  DateTime? get wonAt => _dt(raw['wonAt']);

  /// The chase list: the deal is WON and the money has not arrived.
  /// A fresh or quoted lead has not been asked to pay yet. Three
  /// screens each counted "payment pending" their own way (the leads
  /// list even excluded won deals — the only ones that can owe), so
  /// the number changed depending on which screen you trusted.
  bool get paymentPending =>
      status == LeadStatus.won && paymentStatus != 'received';
  String get docsStatus => _sn(raw['docsStatus']) ?? 'pending';

  /// The package a booking is for ('' for an enquiry).
  String get packageTitle => _s(raw['packageTitle']);

  /// The picture of a receipt a customer sent with a booking ('' for none).
  String get receiptUrl => _s(raw['receiptUrl']);

  /// Google Sheet the lead was imported from ('' = not sheet-imported).
  String get sheetSource => _s(raw['sheetSource']);

  /// Customer requirements captured by the handling department.
  String get requirements => _s(raw['requirements']);

  /// Final outcome/result noted by the department.
  String get finalResult => _s(raw['finalResult']);

  /// Custom form questions & answers (unmapped sheet columns, campaign
  /// form extras) — header → answer.
  Map<String, String> get formAnswers {
    final m = raw['formAnswers'];
    if (m is! Map) return const {};
    return {
      for (final e in m.entries)
        if ('${e.value}'.trim().isNotEmpty) '${e.key}': '${e.value}'
    };
  }
}

class LeadNote {
  const LeadNote({
    this.id = '',
    required this.text,
    required this.byEmail,
    this.at,
    this.kind = 'note',
  });

  final String id;
  final String text;
  final String byEmail;
  final DateTime? at;

  /// What this line of the timeline is: note, call, whatsapp, email,
  /// followup, claim, release, reassign, lost, closed, resubmit.
  final String kind;

  Map<String, dynamic> toMap() => {
        'text': text,
        'byEmail': byEmail,
        'kind': kind,
        'at': at?.toUtc().toIso8601String() ??
            DateTime.now().toUtc().toIso8601String(),
      };

  factory LeadNote.fromMap(String id, Map<String, dynamic> m) => LeadNote(
        id: id,
        text: _s(m['text']),
        byEmail: _s(m['byEmail']),
        at: _dt(m['at']),
        kind: _sn(m['kind']) ?? 'note',
      );
}

class ActivityEntry {
  const ActivityEntry({
    this.id = '',
    required this.byEmail,
    required this.dept,
    required this.action,
    required this.summary,
    this.requestRef = '',
    this.field = '',
    this.previousValue = '',
    this.newValue = '',
    this.at,
  });

  final String id;
  final String byEmail;
  final String dept;
  final String action;
  final String summary;

  /// The MavensFly request this action belongs to (MF-REQ-…), where there
  /// is one. Without it the log is a list of sentences: you can read that
  /// somebody approved a quotation, and not which request it was for.
  final String requestRef;

  /// What changed, and from what to what.
  ///
  /// The log recorded only a summary string, so "User Ali reviewed
  /// quotation" was the whole record — no way to answer "what rate did it
  /// say before he changed it", which is the question an audit trail
  /// exists to answer. A dispute with a supplier or a customer is settled
  /// by the previous value, not by the sentence.
  final String field;
  final String previousValue;
  final String newValue;

  final DateTime? at;

  Map<String, dynamic> toMap() => {
        'byEmail': byEmail,
        'dept': dept,
        'action': action,
        'summary': summary,
        if (requestRef.isNotEmpty) 'requestRef': requestRef,
        if (field.isNotEmpty) 'field': field,
        if (previousValue.isNotEmpty) 'previousValue': previousValue,
        if (newValue.isNotEmpty) 'newValue': newValue,
        'at': (at ?? DateTime.now()).toUtc().toIso8601String(),
        // The day alone, so a department can read its recent entries.
        'day': (at ?? DateTime.now()).toUtc().toIso8601String().substring(0, 10),
      };

  factory ActivityEntry.fromMap(String id, Map<String, dynamic> m) =>
      ActivityEntry(
        id: id,
        byEmail: m['byEmail'] as String? ?? '',
        dept: m['dept'] as String? ?? '',
        action: m['action'] as String? ?? '',
        summary: m['summary'] as String? ?? '',
        requestRef: m['requestRef'] as String? ?? '',
        field: m['field'] as String? ?? '',
        previousValue: m['previousValue'] as String? ?? '',
        newValue: m['newValue'] as String? ?? '',
        at: _dt(m['at']),
      );
}
