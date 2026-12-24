/// What one person opens, as the CEO's page shows it: four cards, what every
/// press does, the numbers, the sentences, the way back, and the menu.
///
/// Pure rules, no screen. [AccessPerson] is the person on the page;
/// access_record.dart reads a staff record into one and says what Save
/// writes. [menuOf] is asked about a RECORD: the console draws its rail with
/// it and the page its preview, so the two cannot differ.
///
/// The words come from the design (SPEC.md of the Permissions module) and
/// its table of cases is replayed by test/access_model_test.dart.
library;

import 'access_options.dart';
import 'cms_models.dart';
import 'permissions.dart';

// ─────────────────────────────── the cards ──────────────────────────────

/// One card of the page. [switches] make "All"; [extras] stand under "Not
/// part of "All"". A screen that stands in two cards is ONE switch: it is
/// shown where it was given, and named in one quiet line in the other.
enum AccessCard {
  sales(
    'Sales',
    'Sales',
    'storefront_outlined',
    'Leads, quotes, bookings, invoices',
    [
      AccessSwitch.catalogue,
      AccessSwitch.leads,
      AccessSwitch.quotes,
      AccessSwitch.insights,
      AccessSwitch.bookings,
      AccessSwitch.invoices,
      AccessSwitch.tickets,
      AccessSwitch.reports,
      AccessSwitch.documents,
    ],
    [AccessSwitch.everylead, AccessSwitch.sheets],
  ),
  ops(
    'Operations',
    'Operations',
    'travel_explore_outlined',
    'Bookings, visas, hotels, transport',
    [
      AccessSwitch.bookings,
      AccessSwitch.visa,
      AccessSwitch.hotel,
      AccessSwitch.transport,
      AccessSwitch.tickets,
      AccessSwitch.catalogue,
      AccessSwitch.reports,
      AccessSwitch.documents,
    ],
    [],
  ),
  acc(
    'Accounts & Finance',
    'Accounts',
    'account_balance_outlined',
    'Statements, payments, ledger, bank',
    [
      ...kForAnyDepartment,
      AccessSwitch.vendors,
      AccessSwitch.every,
      AccessSwitch.post,
      AccessSwitch.costs,
      AccessSwitch.mreports,
      AccessSwitch.desk,
      AccessSwitch.approving,
    ],
    [AccessSwitch.profit],
  ),
  web(
    'Website',
    'Website',
    'language_outlined',
    'Rates, group seats, documents',
    [AccessSwitch.rates, AccessSwitch.seats, AccessSwitch.documents],
    [AccessSwitch.sheets, AccessSwitch.master],
  );

  const AccessCard(
    this.title,
    this.say,
    this.icon,
    this.line,
    this.switches,
    this.extras,
  );

  final String title;

  /// The short name, in sentences.
  final String say;
  final String icon;

  /// The small line while nothing, or just the usual, is given.
  final String line;
  final List<AccessSwitch> switches;
  final List<AccessSwitch> extras;

  bool holds(AccessSwitch o) => switches.contains(o) || extras.contains(o);
}

/// The Accounts card, block 1: "For any department".
const kForAnyDepartment = [
  AccessSwitch.invoice,
  AccessSwitch.pay,
  AccessSwitch.names,
  AccessSwitch.agents,
  AccessSwitch.customers,
];

/// The Accounts card, block 2: "Only you give this". Block 3 is the desk
/// and, under it, approving.
const kOnlyTheCeoGives = [
  AccessSwitch.vendors,
  AccessSwitch.every,
  AccessSwitch.post,
  AccessSwitch.costs,
  AccessSwitch.mreports,
  AccessSwitch.profit,
];

/// What the one switch "The Accounts desk" opens, icon and name. The
/// database has one lock for all of it, so none has a switch of its own.
const kDeskOpens = [
  ('speed_outlined', 'Finance Dashboard'),
  ('point_of_sale_outlined', 'Posting Center'),
  ('receipt_outlined', 'Vouchers'),
  ('edit_note_outlined', 'Journal voucher'),
  ('menu_book_outlined', 'General Ledger'),
  ('account_tree_outlined', 'Chart of Accounts'),
  ('account_balance_outlined', 'Bank & Cash'),
  ('fact_check_outlined', 'Bank Reconciliation'),
  ('credit_card_outlined', 'Pay a vendor'),
  ('storefront_outlined', 'Vendor bills'),
  ('shopping_bag_outlined', 'Office expenses'),
  ('note_alt_outlined', 'Credit, debit notes'),
  ('person_outline', 'Customers, agents'),
  ('task_alt_outlined', 'Payments to verify'),
  ('schedule_outlined', 'Overdue'),
  ('event_busy_outlined', 'Month-end'),
];

const _basic = [
  AccessSwitch.bookings,
  AccessSwitch.hotel,
  AccessSwitch.transport,
  AccessSwitch.catalogue,
  AccessSwitch.reports,
  AccessSwitch.documents,
];

/// The desk inside Operations. Each has a usual menu of its own.
enum AccessDesk {
  all('operations', 'All desks', 'Every board, no leads and no invoices', [
    AccessSwitch.visa,
    AccessSwitch.tickets,
    ..._basic,
  ]),
  visa('visas', 'Visa', 'Visa Travel Tracking, leads, quotations, invoices', [
    AccessSwitch.visa,
    ..._basic,
  ]),
  hotel('hotels', 'Hotel', 'Boards, leads, quotations, invoices', _basic),
  transport('transport', 'Transport', 'Boards and leads', _basic),
  ticketing(
    'ticketing',
    'Ticketing',
    'Group Tickets, leads, quotations, invoices',
    [AccessSwitch.tickets, ..._basic],
  ),
  groups(
    'groupTickets',
    'Group tickets',
    'Group Tickets, leads, quotations, invoices',
    [AccessSwitch.tickets, ..._basic],
  ),
  umrah(
    'umrah',
    'Umrah packages',
    'Boards, leads, quotations, invoices',
    _basic,
  ),
  tours('tours', 'Tours', 'Boards, leads, quotations, invoices', _basic);

  const AccessDesk(this.department, this.label, this.line, this.usual);

  /// The department id on the staff record.
  final String department;
  final String label;
  final String line;

  /// Its switches in the Operations card.
  final List<AccessSwitch> usual;

  /// In a sentence: "Operations", or "Hotel desk".
  String get say => this == all ? 'Operations' : '$label desk';

  static AccessDesk? byDepartment(String id) {
    for (final d in values) {
      if (d.department == id) return d;
    }
    return null;
  }
}

/// The small line of a role on the page.
const kRoleLines = {
  StaffRole.staff: 'Opens what you give',
  StaffRole.deptAdmin: 'Also looks after the users of the department',
  StaffRole.systemAdmin:
      'Opens every department, not the ledger, costs or profit',
};

// ───────────────────────── what hangs together ──────────────────────────

/// Cannot work without the other: giving one gives the other in its card.
const _needs = <AccessSwitch, List<AccessSwitch>>{
  AccessSwitch.insights: [AccessSwitch.leads],
  AccessSwitch.everylead: [AccessSwitch.leads],
  AccessSwitch.visa: [AccessSwitch.bookings],
  AccessSwitch.hotel: [AccessSwitch.bookings],
  AccessSwitch.transport: [AccessSwitch.bookings],
  AccessSwitch.post: [AccessSwitch.names],
  AccessSwitch.every: [AccessSwitch.agents, AccessSwitch.customers],
};

/// Opens a screen whose switch stands in another card.
const _brings = <AccessSwitch, List<AccessSwitch>>{
  AccessSwitch.invoice: [AccessSwitch.invoices],
  AccessSwitch.pay: [AccessSwitch.invoices],
  AccessSwitch.rates: [AccessSwitch.catalogue],
  AccessSwitch.seats: [AccessSwitch.tickets],
  AccessSwitch.desk: kDeskBrings,
};

/// The screens outside the ledger that the Accounts desk opens.
const kDeskBrings = [
  AccessSwitch.invoices,
  AccessSwitch.quotes,
  AccessSwitch.catalogue,
  AccessSwitch.visa,
  AccessSwitch.reports,
  AccessSwitch.documents,
];

/// Taking the first away takes the others along.
const _takesAlong = <AccessSwitch, List<AccessSwitch>>{
  AccessSwitch.leads: [AccessSwitch.insights, AccessSwitch.everylead],
  AccessSwitch.bookings: [
    AccessSwitch.visa,
    AccessSwitch.hotel,
    AccessSwitch.transport,
  ],
  AccessSwitch.names: [AccessSwitch.post],
  AccessSwitch.invoices: [AccessSwitch.invoice, AccessSwitch.pay],
  AccessSwitch.catalogue: [AccessSwitch.rates],
  AccessSwitch.tickets: [AccessSwitch.seats],
  AccessSwitch.desk: [AccessSwitch.approving],
};

/// Whoever has the Accounts desk has these by it: the server cannot refuse
/// them alone, so they are on and locked.
const _withDesk = [
  ...kForAnyDepartment,
  AccessSwitch.vendors,
  AccessSwitch.every,
  AccessSwitch.post,
];

/// On for a Manager, and may be switched off again.
const _managerHas = [...kForAnyDepartment, AccessSwitch.every];

/// The leads and quotations of somebody who may look only. Given by a
/// single press they come with their work: the record could not say it
/// otherwise beside the desk, so there is no finer switch for it then.
const _notAlone = [FineRight.makeQuotes, FineRight.workLeads];

// ─────────────────────────────── a person ───────────────────────────────

/// How a person has something.
enum HeldBy {
  /// A switch that can be pressed.
  press,

  /// With the Accounts desk: on and locked.
  desk,

  /// With the role: on and locked.
  role,

  /// Opened along by another switch.
  along,
}

class Held {
  const Held(this.card, this.by, [this.through]);

  /// The card it stands in.
  final AccessCard card;
  final HeldBy by;

  /// For [HeldBy.along]: the switch that opens it.
  final AccessSwitch? through;

  bool get locked => by == HeldBy.desk || by == HeldBy.role;
}

enum CardFill { none, some, all }

/// One card as it stands: what it shows and what its control says.
class CardState {
  const CardState({
    required this.card,
    required this.switches,
    required this.extras,
    required this.on,
    required this.extrasOn,
    required this.already,
    required this.withRole,
  });

  final AccessCard card;

  /// Its own switches, in order, without those that stand in another card.
  final List<AccessSwitch> switches;
  final List<AccessSwitch> extras;
  final int on;
  final int extrasOn;

  /// In the menu already, from another card; not counted here.
  final List<(AccessCard, List<AccessSwitch>)> already;

  /// A Manager's: everything on, with the role.
  final bool withRole;

  CardFill get fill => on == 0 && extrasOn == 0
      ? CardFill.none
      : on == switches.length
      ? CardFill.all
      : CardFill.some;

  /// "5 of 12", or "1 extra" when only something outside All is given.
  String get count => on > 0 ? '$on of ${switches.length}' : '$extrasOn extra';

  String get word => withRole
      ? 'All, with the role'
      : switch (fill) {
          CardFill.none => 'None',
          CardFill.all => 'All',
          CardFill.some => count,
        };
}

/// More and less than the usual, or than another state of the same person.
class AccessDiff {
  const AccessDiff({
    this.more = const [],
    this.less = const [],
    this.fine = 0,
    this.loose = false,
  });

  final List<AccessSwitch> more;
  final List<AccessSwitch> less;

  /// How many finer rights were changed.
  final int fine;

  /// Single options only: there is no usual to compare with.
  final bool loose;

  bool get isUsual => !loose && more.isEmpty && less.isEmpty && fine == 0;
}

/// What one press on a switch did.
class FlipAnswer {
  const FlipAnswer({
    required this.on,
    this.along = const [],
    this.whole = false,
    this.last = const [],
    this.refused = false,
  });

  final bool on;

  /// What came along, or went along.
  final List<AccessSwitch> along;

  /// The last missing switch: the department is whole now.
  final bool whole;

  /// The departments that went with their last switch.
  final List<AccessCard> last;

  /// Locked, or without the desk it needs: nothing was changed.
  final bool refused;
}

/// One person on the page. The presses change it in place; [copy] first to
/// keep the way back ([AccessEdit] does).
class AccessPerson {
  AccessPerson({
    this.name = '',
    this.role = StaffRole.staff,
    this.desk = AccessDesk.all,
    this.ceo = false,
    this.setUp = true,
    this.logins = false,
    this.inHr = false,
    this.unknownDepartment = false,
    Iterable<AccessCard> given = const [],
  }) : given = {...given};

  String name;
  StaffRole role;
  AccessDesk desk;
  final bool ceo;

  /// False for a login whose menu was never saved (an empty list).
  final bool setUp;

  /// The rights over other logins without the role Department Admin, from
  /// long ago or from HR. Once switched off it does not come back.
  bool logins;

  /// Stands in HR, which has no card: stays there until a card is given.
  final bool inHr;

  /// The console does not know the department on the record.
  final bool unknownDepartment;

  /// The departments that were given whole or in part.
  final Set<AccessCard> given;

  /// The switches that are on, card by card.
  final Map<AccessCard, Set<AccessSwitch>> on = {
    for (final c in AccessCard.values) c: <AccessSwitch>{},
  };

  /// Of those, what came along with a department and leaves with it.
  final Set<(AccessCard, AccessSwitch)> came = {};

  /// Finer rights that were changed by hand.
  final Map<FineRight, bool> fine = {};

  /// What the Accounts desk opens for everybody else and not for this
  /// person, whose list was made by hand before the module. Each has its own
  /// switch, until the desk is given anew.
  final Set<AccessSwitch> apart = {};

  /// What a Manager had before he became one.
  AccessPerson? before;

  String? _home;
  String _homeFor = '';

  AccessPerson copy() {
    final p =
        AccessPerson(
            name: name,
            role: role,
            desk: desk,
            ceo: ceo,
            setUp: setUp,
            logins: logins,
            inHr: inHr,
            unknownDepartment: unknownDepartment,
            given: given,
          )
          ..came.addAll(came)
          ..fine.addAll(fine)
          ..apart.addAll(apart)
          ..before = before
          .._home = _home
          .._homeFor = _homeFor;
    for (final c in AccessCard.values) {
      p.on[c]!.addAll(on[c]!);
    }
    return p;
  }

  void _become(AccessPerson other) {
    given
      ..clear()
      ..addAll(other.given);
    desk = other.desk;
    came
      ..clear()
      ..addAll(other.came);
    fine
      ..clear()
      ..addAll(other.fine);
    apart
      ..clear()
      ..addAll(other.apart);
    for (final c in AccessCard.values) {
      on[c]!
        ..clear()
        ..addAll(other.on[c]!);
    }
  }

  bool get isManager => role == StaffRole.systemAdmin;
  bool get _hasDesk => on[AccessCard.acc]!.contains(AccessSwitch.desk);
  bool get _hasSeats => on[AccessCard.web]!.contains(AccessSwitch.seats);

  /// Everything the person has, in which card, and how.
  Map<AccessSwitch, Held> get held {
    final out = <AccessSwitch, Held>{};
    if (ceo) return out;
    void put(AccessSwitch o, Held h) => out.putIfAbsent(o, () => h);
    if (isManager) {
      for (final c in const [
        AccessCard.sales,
        AccessCard.ops,
        AccessCard.web,
      ]) {
        for (final o in [...c.switches, ...c.extras]) {
          put(o, Held(c, HeldBy.role));
        }
      }
      put(AccessSwitch.invoice, const Held(AccessCard.acc, HeldBy.role));
    }
    for (final c in [
      ...AccessCard.values.where(given.contains),
      ...AccessCard.values.where((c) => !given.contains(c)),
    ]) {
      for (final o in [...c.switches, ...c.extras]) {
        if (on[c]!.contains(o)) put(o, Held(c, HeldBy.press));
      }
    }
    if (_hasDesk) {
      for (final o in _withDesk) {
        final h = out[o];
        if (!apart.contains(o) && (h == null || h.by == HeldBy.press)) {
          out[o] = Held(h?.card ?? AccessCard.acc, HeldBy.desk);
        }
      }
    }
    for (final MapEntry(key: o, value: h) in [...out.entries]) {
      final byDesk = o == AccessSwitch.desk || h.by == HeldBy.desk;
      for (final b in _brings[o] ?? const <AccessSwitch>[]) {
        if (byDesk && apart.contains(b)) continue;
        put(b, Held(h.card, HeldBy.along, o));
      }
    }
    // One right, one switch: seats changed inside Group Tickets are the
    // Website card's "Group ticket seats".
    final seats = out[AccessSwitch.tickets];
    if (seats != null && fineOn(FineRight.changeSeats)) {
      put(
        AccessSwitch.seats,
        Held(seats.card, HeldBy.along, AccessSwitch.tickets),
      );
    }
    return out;
  }

  bool has(AccessSwitch o) => held.containsKey(o);

  /// Whether the login opens anything at all: else there is nothing to save.
  bool get opensSomething => ceo || isManager || logins || held.isNotEmpty;

  /// One card as it stands.
  CardState cardOf(AccessCard card, [Map<AccessSwitch, Held>? of]) {
    final e = of ?? held;
    final quiet = <AccessCard, List<AccessSwitch>>{};
    bool mine(AccessSwitch o) {
      final h = e[o];
      if (h == null || h.card == card) return true;
      (quiet[h.card] ??= []).add(o);
      return false;
    }

    final switches = card.switches.where(mine).toList();
    final extras = card.extras.where(mine).toList();
    return CardState(
      card: card,
      switches: switches,
      extras: extras,
      on: switches.where(e.containsKey).length,
      extrasOn: extras.where(e.containsKey).length,
      already: [for (final q in quiet.entries) (q.key, q.value)],
      withRole: isManager && card != AccessCard.acc,
    );
  }

  // ── The usual ───────────────────────────────────────────────────────

  /// What a department brings into another card.
  Map<AccessCard, List<AccessSwitch>> lends(AccessCard card) {
    if (card == AccessCard.sales) return {AccessCard.acc: kForAnyDepartment};
    if (card != AccessCard.ops) return const {};
    final boss = [if (role == StaffRole.deptAdmin) AccessSwitch.insights];
    return switch (desk) {
      AccessDesk.all => const {
        AccessCard.acc: [AccessSwitch.names],
      },
      // Transport and Group tickets cannot change a booking by default, so
      // they import no names either.
      AccessDesk.transport => {
        AccessCard.sales: [AccessSwitch.leads, ...boss],
      },
      _ => {
        AccessCard.sales: [
          AccessSwitch.leads,
          AccessSwitch.quotes,
          AccessSwitch.invoices,
          ...boss,
        ],
        AccessCard.acc: desk == AccessDesk.groups
            ? [
                for (final o in kForAnyDepartment)
                  if (o != AccessSwitch.names) o,
              ]
            : kForAnyDepartment,
      },
    };
  }

  List<AccessSwitch> _usualIn(AccessCard card) =>
      card == AccessCard.ops ? desk.usual : card.switches;

  /// The same person with the usual of the same departments, desk and role.
  AccessPerson get usual {
    final p = AccessPerson(name: name, role: role, desk: desk, given: given);
    if (isManager) {
      p.on[AccessCard.acc]!.addAll(_managerHas);
      return p;
    }
    for (final c in given) {
      p.on[c]!.addAll(_usualIn(c));
    }
    for (final c in given) {
      p._bring(c);
    }
    return p.._settle();
  }

  /// More and less than [other]. The desk stands for all it opens.
  AccessDiff against(AccessPerson other) {
    final a = held, b = other.held;
    List<AccessSwitch> only(
      Map<AccessSwitch, Held> x,
      Map<AccessSwitch, Held> y,
    ) => [
      for (final MapEntry(key: o, value: h) in x.entries)
        if (h.by == HeldBy.press
            ? !y.containsKey(o) ||
                  // The desk opens quotations to look at, the switch to make
                  // them.
                  (o == AccessSwitch.quotes && y[o]!.by == HeldBy.along)
            // Both have the desk, and one of them not all of it.
            : !y.containsKey(o) &&
                  y.containsKey(AccessSwitch.desk) &&
                  (h.by == HeldBy.desk ||
                      h.through == AccessSwitch.desk ||
                      x[h.through]?.by == HeldBy.desk))
          o,
    ];
    final more = only(a, b), less = only(b, a);
    final costsCame = came.contains((AccessCard.acc, AccessSwitch.costs));
    if (more.contains(AccessSwitch.desk) && costsCame) {
      more.remove(AccessSwitch.costs);
    }
    if (less.contains(AccessSwitch.desk)) {
      less.removeWhere(
        (o) => o == AccessSwitch.approving || o == AccessSwitch.costs,
      );
    }
    return AccessDiff(more: more, less: less);
  }

  /// More and less than the usual.
  AccessDiff get diff {
    if (ceo) return const AccessDiff();
    if (given.isEmpty && !isManager) return const AccessDiff(loose: true);
    final d = against(usual);
    return AccessDiff(more: d.more, less: d.less, fine: fineChanged().length);
  }

  /// What somebody without a whole department has.
  List<AccessSwitch> get single => [
    for (final MapEntry(key: o, value: h) in held.entries)
      if (h.by == HeldBy.press &&
          !(o == AccessSwitch.costs &&
              _hasDesk &&
              came.contains((AccessCard.acc, o))))
        o,
  ];

  // ── The presses ─────────────────────────────────────────────────────

  void _give(AccessCard card, AccessSwitch o, {bool along = false}) {
    if (on[card]!.add(o)) {
      if (along) came.add((card, o));
    } else if (!along) {
      came.remove((card, o));
    }
  }

  void _drop(AccessCard card, AccessSwitch o) {
    on[card]!.remove(o);
    came.remove((card, o));
  }

  void _bring(AccessCard card) {
    for (final MapEntry(key: to, value: list) in lends(card).entries) {
      for (final o in list) {
        // What only another switch opens is given too, or it would go away
        // with that one.
        final by = held[o]?.by;
        if (by == null || by == HeldBy.along) _give(to, o, along: true);
      }
    }
  }

  /// Nothing stays on that cannot work, and nothing says it is given while
  /// its card says None.
  void _settle() {
    for (var again = true; again;) {
      again = false;
      for (final c in AccessCard.values) {
        for (final o in [...on[c]!]) {
          if (o == AccessSwitch.approving) {
            if (!_hasDesk) _drop(AccessCard.acc, o);
            continue;
          }
          if (o == AccessSwitch.every &&
              (has(AccessSwitch.agents) || has(AccessSwitch.customers))) {
            continue;
          }
          for (final n in _needs[o] ?? const <AccessSwitch>[]) {
            if (has(n)) continue;
            _give(c, n);
            again = true;
          }
        }
      }
    }
    // The department Accounts IS the desk, for the database and the server:
    // without the desk only single options of it are left.
    if (!_hasDesk) given.remove(AccessCard.acc);
    given.removeWhere((c) => on[c]!.isEmpty);
    if (!isManager) {
      for (final c in AccessCard.values) {
        if (given.contains(c) && cardOf(c).fill == CardFill.none) {
          takeAll(c);
          return;
        }
      }
    }
    fine.removeWhere(
      (f, _) => !has(f.of) || (_notAlone.contains(f) && _mustWork(f.of)),
    );
  }

  /// What came along with a department leaves with it, unless another one
  /// brings it too.
  void _sweep() {
    final still = {
      for (final c in given)
        for (final MapEntry(key: to, value: list) in lends(c).entries)
          for (final o in list) (to, o),
      if (_hasDesk) (AccessCard.acc, AccessSwitch.costs),
    };
    for (final (c, o) in [...came]) {
      if (!still.contains((c, o))) _drop(c, o);
    }
    // Approving and posting a cost work with the desk only: alone they are
    // no option.
    if (!FineRight.values.any((f) => f.of == AccessSwitch.costs && _works(f))) {
      _drop(AccessCard.acc, AccessSwitch.costs);
    }
  }

  /// All: the department, with everything it has but what is never part of
  /// All.
  void giveAll(AccessCard card) {
    if (card == AccessCard.acc) apart.clear();
    for (final o in card.switches) {
      _give(card, o);
    }
    _giveDepartment(card);
    _settle();
  }

  void _giveDepartment(AccessCard card) {
    given.add(card);
    // Operations carries the right to look at quotations, and beside the
    // desk that opens the screen.
    if (card == AccessCard.ops) apart.remove(AccessSwitch.quotes);
    _bring(card);
  }

  /// None: the department goes, with what it brought.
  void takeAll(AccessCard card) {
    given.remove(card);
    for (final o in [...on[card]!]) {
      _drop(card, o);
    }
    if (card == AccessCard.ops) desk = AccessDesk.all;
    if (card == AccessCard.acc) came.removeWhere((k) => k.$1 == card);
    _sweep();
    _settle();
  }

  /// One switch, on or off.
  FlipAnswer flip(AccessCard card, AccessSwitch o) {
    final had = held;
    final now = had[o];
    if (now != null && now.locked) {
      return const FlipAnswer(on: true, refused: true);
    }
    if (o == AccessSwitch.approving && !had.containsKey(AccessSwitch.desk)) {
      return const FlipAnswer(on: false, refused: true);
    }
    final along = <AccessSwitch>{};
    if (now != null && now.by != HeldBy.along) {
      void off(AccessSwitch x) {
        for (final c in AccessCard.values) {
          _drop(c, x);
        }
        for (final y in _takesAlong[x] ?? const <AccessSwitch>[]) {
          if (held[y]?.by != HeldBy.press) continue;
          along.add(y);
          off(y);
        }
      }

      off(o);
      if (o == AccessSwitch.desk) {
        _sweep();
        if (had.containsKey(AccessSwitch.costs) && !has(AccessSwitch.costs)) {
          along.add(AccessSwitch.costs);
        }
      }
      if (!has(AccessSwitch.agents) &&
          !has(AccessSwitch.customers) &&
          has(AccessSwitch.every)) {
        _drop(AccessCard.acc, AccessSwitch.every);
        along.add(AccessSwitch.every);
      }
      final were = [...given];
      _settle();
      return FlipAnswer(
        on: false,
        along: [...along],
        last: [
          for (final c in were)
            // The desk alone was the department: its options are still on.
            if (!given.contains(c) &&
                !(c == AccessCard.acc && on[c]!.isNotEmpty))
              c,
        ],
      );
    }
    _give(card, o);
    if (o == AccessSwitch.desk) apart.clear();
    // Every account needs one kind of statement; with neither, both come.
    if (!(o == AccessSwitch.every &&
        (had.containsKey(AccessSwitch.agents) ||
            had.containsKey(AccessSwitch.customers)))) {
      for (final n in _needs[o] ?? const <AccessSwitch>[]) {
        if (had.containsKey(n)) continue;
        _give(card, n);
        along.add(n);
      }
    }
    // Whoever works as Accounts sees purchase costs (holdsAllCostAccess).
    if (o == AccessSwitch.desk && !has(AccessSwitch.costs)) {
      _give(AccessCard.acc, AccessSwitch.costs, along: true);
      along.add(AccessSwitch.costs);
    }
    _settle();
    // The last missing switch makes the department whole: the same as All.
    final whole = cardOf(card).fill == CardFill.all && !given.contains(card);
    if (whole) giveAll(card);
    return FlipAnswer(on: true, along: [...along], whole: whole);
  }

  /// A desk gives exactly its usual; extras in other cards stay.
  void setDesk(AccessDesk next) {
    if (given.contains(AccessCard.ops)) {
      for (final o in desk.usual) {
        if (!next.usual.contains(o)) _drop(AccessCard.ops, o);
      }
    }
    desk = next;
    given.add(AccessCard.ops);
    for (final o in next.usual) {
      _give(AccessCard.ops, o);
    }
    _sweep();
    _giveDepartment(AccessCard.ops);
    _settle();
  }

  /// Back from Manager gives what the person had before.
  void setRole(StaffRole next) {
    if (role == next) return;
    if (isManager) {
      final was = before?.copy() ?? AccessPerson();
      role = next;
      before = null;
      logins = was.logins && next == StaffRole.staff;
      _become(was);
    } else {
      if (next == StaffRole.systemAdmin) before = copy();
      role = next;
      // The rights over logins come with the role, and go with it.
      logins = false;
      if (isManager) {
        fine.removeWhere((f, _) => !_byName(f));
        for (final o in _managerHas) {
          _give(AccessCard.acc, o, along: true);
        }
      }
    }
    if (!isManager) {
      _sweep();
      for (final c in [...given]) {
        _bring(c);
      }
    }
    _settle();
  }

  /// Keeps departments, desk and role; every extra, every gap and every
  /// finer right that was changed goes.
  void backToUsual() => _become(usual);

  /// The same as [other] opens now. Not for a Manager, nor from one.
  void sameAs(AccessPerson other) {
    _become(other);
    // What came with the other one's role stays behind.
    final mine = usual;
    for (final (c, o) in [...came]) {
      if (!mine.on[c]!.contains(o) && o == AccessSwitch.insights) _drop(c, o);
    }
    _settle();
  }

  /// "Take away" of a login outside Accounts that works as Accounts: the
  /// desk, approving, the money reports and posting go. Costs given by name
  /// stay, and what the desk had covered of the usual of the departments.
  void takeFinanceAway() {
    final had = held;
    for (final o in [
      if (_hasDesk) ...[AccessSwitch.desk, AccessSwitch.mreports],
      AccessSwitch.post,
    ]) {
      if (on[AccessCard.acc]!.contains(o)) flip(AccessCard.acc, o);
    }
    if (isManager) return;
    for (final c in [...given]) {
      for (final MapEntry(key: to, value: list) in lends(c).entries) {
        for (final o in list) {
          if (had.containsKey(o) && !has(o)) _give(to, o, along: true);
        }
      }
    }
    _settle();
  }

  // ── The department the record is saved under ────────────────────────

  /// Never asked, never shown. The database opens records by this one, so a
  /// save that changes no department leaves it as it was read.
  String get mainDepartment =>
      _home != null && _homeFor == _homeKey ? _home! : _ruledDepartment;

  /// The record says [department]: kept while nothing it hangs on changes.
  void readDepartment(String department) {
    if (department == 'operations' && _confirms) return;
    if (department == 'accounts' && !_hasDesk) return;
    _home = department;
    _homeFor = _homeKey;
  }

  bool get _sells => const [
    AccessSwitch.quotes,
    AccessSwitch.leads,
    AccessSwitch.invoices,
  ].any(on[AccessCard.sales]!.contains);

  /// Operations as the main department may not confirm a quotation: never
  /// for somebody who sells.
  bool get _confirms => _sells || finelyHas(FineRight.makeQuotes);

  String get _homeKey => [
    isManager,
    for (final c in AccessCard.values) given.contains(c),
    desk.name,
    _sells,
    _confirms,
    _hasDesk,
    if (given.isEmpty) ...[
      has(AccessSwitch.hotel),
      has(AccessSwitch.transport),
    ],
  ].join(' ');

  String get _ruledDepartment {
    if (isManager) {
      final was = before?.mainDepartment ?? 'sales';
      return was == 'accounts' && !_hasDesk ? 'sales' : was;
    }
    if (given.contains(AccessCard.ops)) {
      if (desk != AccessDesk.all) {
        final readsAll =
            desk == AccessDesk.hotel || desk == AccessDesk.transport;
        return given.contains(AccessCard.sales) && !readsAll
            ? 'sales'
            : desk.department;
      }
      return _confirms ? 'sales' : desk.department;
    }
    if (given.isEmpty && inHr) return 'hr';
    if (_sells) return 'sales';
    if (given.contains(AccessCard.web)) return 'digitalMarketing';
    if (_hasDesk) return 'accounts';
    if (has(AccessSwitch.hotel)) return 'hotels';
    if (has(AccessSwitch.transport)) return 'transport';
    return 'sales';
  }

  /// One calm line in a card whose records the database does not open yet;
  /// '' when there is nothing to say.
  String closedNote(AccessCard card) {
    if (_hasDesk || isManager || ceo) return '';
    final main = mainDepartment;
    if (card == AccessCard.ops &&
        const ['sales', 'digitalMarketing', 'hr'].contains(main) &&
        const [
          AccessSwitch.visa,
          AccessSwitch.hotel,
          AccessSwitch.transport,
        ].any(has)) {
      return 'For now the boards show only $firstName\u2019s bookings.';
    }
    if (card == AccessCard.sales &&
        given.contains(card) &&
        const ['hotels', 'transport'].contains(main)) {
      return 'For now only the ${desk.label} desk\u2019s new leads.';
    }
    return '';
  }

  // ── Finer rights ────────────────────────────────────────────────────

  /// Where a screen comes from: a department, the Accounts desk, or a
  /// single press.
  _From _from(AccessSwitch o) {
    // Switched off, and open by the desk all the same: then as the desk has
    // it, not as the department had it.
    if (_hasDesk && kDeskBrings.contains(o) && !_pressed(o)) {
      return _From.desk;
    }
    if (given.contains(AccessCard.sales) &&
        AccessCard.sales.switches.contains(o)) {
      return _From.sales;
    }
    if (given.contains(AccessCard.ops) &&
        (AccessCard.ops.switches.contains(o) ||
            (lends(AccessCard.ops)[AccessCard.sales]?.contains(o) ?? false))) {
      return _From.ops;
    }
    return _From.press;
  }

  bool _pressed(AccessSwitch o) =>
      AccessCard.values.any((c) => on[c]!.contains(o));

  /// Beside the desk (and for quotations beside Operations, All desks) the
  /// record carries the right to look for another reason, so a screen given
  /// alone always comes with its work.
  bool _mustWork(AccessSwitch o) =>
      _from(o) == _From.press &&
      (_hasDesk ||
          (o == AccessSwitch.quotes &&
              given.contains(AccessCard.ops) &&
              desk == AccessDesk.all));

  /// The Manager's role does not carry it: costs, and the two totals.
  static bool _byName(FineRight f) =>
      f.of == AccessSwitch.costs || f == FineRight.totals;

  /// Is a finer right part of the usual here?
  bool fineUsual(FineRight f) {
    final from = _from(f.of);
    final boss = role == StaffRole.deptAdmin;
    bool at(List<AccessDesk> desks) =>
        from == _From.ops && desks.contains(desk);
    return switch (f) {
      FineRight.workLeads || FineRight.makeQuotes => from != _From.desk,
      FineRight.exportLeads => from == _From.sales || boss,
      FineRight.importLeads => boss,
      FineRight.changeBookings || FineRight.cancelBookings =>
        from != _From.desk &&
            !at(const [AccessDesk.transport, AccessDesk.groups]),
      FineRight.addVendorName => at(const [AccessDesk.all, AccessDesk.hotel]),
      FineRight.issueVoucher => at(const [
        AccessDesk.all,
        AccessDesk.hotel,
        AccessDesk.transport,
      ]),
      FineRight.changeInvoices => from != _From.ops || boss || _hasDesk,
      // Accounts' alone; the CEO gives them to one person by name.
      FineRight.totals => _hasDesk,
      FineRight.changeSeats =>
        _hasSeats || at(const [AccessDesk.ticketing, AccessDesk.groups]),
      FineRight.deleteSeats => at(const [AccessDesk.groups]),
      FineRight.exportSeats => at(const [
        AccessDesk.ticketing,
        AccessDesk.groups,
      ]),
      FineRight.approveCosts || FineRight.postCosts => _hasDesk,
      FineRight.submitRate ||
      FineRight.approveRate ||
      FineRight.connectSheet => false,
      _ => true,
    };
  }

  /// With the desk the two totals cannot be refused, nor the seats beside
  /// the Website's own switch for them.
  bool fineOn(FineRight f) =>
      (f == FineRight.totals && _hasDesk) ||
      (f == FineRight.changeSeats && _hasSeats) ||
      (fine[f] ?? fineUsual(f));

  /// "Inside these screens" of one card: the finer rights of the screens
  /// that are on there, in the order of the card's own switches.
  Map<AccessSwitch, List<FineRight>> fineIn(AccessCard card) {
    final e = held;
    final out = <AccessSwitch, List<FineRight>>{};
    for (final o in {...card.switches, ...card.extras, ...e.keys}) {
      final h = e[o];
      if (h == null || h.card != card) continue;
      final list = [
        for (final f in FineRight.values)
          if (f.of == o && _offered(f, h)) f,
      ];
      if (list.isNotEmpty) out[o] = list;
    }
    return out;
  }

  bool _offered(FineRight f, Held h) {
    if (h.by == HeldBy.role && !_byName(f)) return false;
    if (f == FineRight.totals && _hasDesk) return false;
    if (f == FineRight.changeSeats && _hasSeats) return false;
    return !(_notAlone.contains(f) && _from(f.of) == _From.press);
  }

  /// The finer rights that differ from the usual, in one card or in all.
  List<FineRight> fineChanged([AccessCard? card]) {
    final e = held;
    return [
      for (final f in FineRight.values)
        if (e.containsKey(f.of) &&
            (card == null || e[f.of]!.card == card) &&
            fineOn(f) != fineUsual(f))
          f,
    ];
  }

  /// One finer right, on or off. Rates and costs are nothing but theirs:
  /// with the last one off the switch goes off, and is returned.
  AccessSwitch? flipFine(FineRight f) {
    final next = !fineOn(f);
    if (next == fineUsual(f)) {
      fine.remove(f);
    } else {
      fine[f] = next;
    }
    final o = f.of;
    if (o != AccessSwitch.rates && o != AccessSwitch.costs) return null;
    final h = held[o];
    if (h == null || FineRight.values.any((x) => x.of == o && _works(x))) {
      return null;
    }
    fine.removeWhere((x, _) => x.of == o);
    flip(h.card, o);
    return o;
  }

  bool _works(FineRight f) => fineOn(f) && (!f.needsDesk || _hasDesk);

  /// Everything a finer right says is on and can work now.
  bool finelyHas(FineRight f) => has(f.of) && _works(f);

  // ── Words ───────────────────────────────────────────────────────────

  String get firstName {
    final first = name.trim().split(RegExp(r'\s+')).first;
    return first.isEmpty ? 'This person' : first;
  }

  /// "Sana’s", or "The" while there is no name.
  String get possessive => name.trim().isEmpty ? 'The' : '$firstName\u2019s';

  /// "Sales", "Hotel desk", … of the departments that were given.
  List<String> get departmentNames => [
    for (final c in AccessCard.values)
      if (given.contains(c)) c == AccessCard.ops ? desk.say : c.say,
  ];

  String labelOf(AccessSwitch o) =>
      o == AccessSwitch.mreports && _hasDesk ? 'Reports & Statements' : o.label;

  /// The short line under a switch: what the person really gets.
  String lineOf(AccessSwitch o, [Map<AccessSwitch, Held>? of]) {
    final e = of ?? held;
    final h = e[o];
    if (h?.by == HeldBy.desk) return 'Comes with the desk';
    if (h?.by == HeldBy.role) return 'Comes with the role';
    final desk = e.containsKey(AccessSwitch.desk);
    final on = h != null;
    return switch (o) {
      AccessSwitch.agents || AccessSwitch.customers
          when e.containsKey(AccessSwitch.every) =>
        o == AccessSwitch.agents ? 'Every agent' : 'Every customer',
      // The screen for names alone is the next release's; whoever posts,
      // and the Manager, has the one of today.
      AccessSwitch.names when !isManager && !e.containsKey(AccessSwitch.post) =>
        'The screen comes with the next release',
      AccessSwitch.mreports when desk => 'The company\u2019s results',
      AccessSwitch.desk when !on => 'Closed to other departments',
      AccessSwitch.approving when !desk => 'Only with the Accounts desk',
      AccessSwitch.bookings when on && !fineOn(FineRight.changeBookings) =>
        'Looks only, cannot change',
      AccessSwitch.bookings when on && !fineOn(FineRight.cancelBookings) =>
        'Cannot cancel a booking',
      AccessSwitch.leads when on && !fineOn(FineRight.workLeads) =>
        'Looks only, cannot take one',
      AccessSwitch.quotes when on && !fineOn(FineRight.makeQuotes) =>
        'Looks only, cannot make one',
      AccessSwitch.invoices when on && !fineOn(FineRight.changeInvoices) =>
        fineOn(FineRight.sendInvoices)
            ? 'Looks, prints and sends'
            : 'Looks only',
      AccessSwitch.costs
          when on &&
              !fineOn(FineRight.enterCosts) &&
              !fineOn(FineRight.changeCosts) =>
        'Sees them, changes nothing',
      AccessSwitch.rates when on && !fineOn(FineRight.publishRate) =>
        'Cannot publish a rate',
      _ => o.line,
    };
  }

  /// What is not given, for the end of the person's menu.
  List<String> get notGiven {
    final e = held;
    return [
      if (!e.containsKey(AccessSwitch.desk)) ...const [
        'vouchers',
        'journal',
        'ledger',
        'bank',
      ],
      if (!e.containsKey(AccessSwitch.vendors)) 'vendor statements',
      if (!e.containsKey(AccessSwitch.costs)) 'costs',
      if (!e.containsKey(AccessSwitch.profit)) 'profit',
    ];
  }

  /// What the person gets, in one sentence. [level] 0 is the whole one, 1
  /// drops "the usual … menu", 2 and 3 count instead of naming: the page
  /// takes the first that fits.
  List<AccessWord> sentence([int level = 0]) {
    if (ceo) return const [AccessWord('The CEO opens everything.')];
    final e = held, d = diff;
    final gets = AccessWord('$firstName gets ');
    const stop = AccessWord('.');
    if (isManager) {
      final not = [
        if (!e.containsKey(AccessSwitch.desk)) 'the ledger',
        if (!e.containsKey(AccessSwitch.costs)) 'costs',
        if (!e.containsKey(AccessSwitch.profit)) 'profit',
      ];
      final plus = _named(d.more, e, level);
      final minus = _named(d.less, usual.held, level);
      return [
        gets,
        const AccessWord('every department', AccessTone.name),
        AccessWord(
          not.isEmpty
              ? ', with the ledger, costs and profit'
              : ', not ${_listed(not, 'or')}',
        ),
        if (minus.isNotEmpty) ...[
          const AccessWord(', without '),
          ..._joined(minus),
        ],
        if (plus.isNotEmpty) ...[const AccessWord('. Also '), ..._joined(plus)],
        stop,
      ];
    }
    if (!opensSomething) {
      return [
        AccessWord(
          name.trim().isEmpty
              ? 'Nothing is given yet. Choose a department.'
              : '$firstName opens nothing yet. Choose a department.',
        ),
      ];
    }
    if (given.isEmpty) {
      return [
        gets,
        const AccessWord('only '),
        ..._joined([..._named(single, e, level, counted: true), ..._logins]),
        stop,
      ];
    }
    final names = [
      for (final n in departmentNames)
        AccessWord(
          level > 0 && n.endsWith(' desk') ? 'the $n' : n,
          AccessTone.name,
        ),
    ];
    final plus = [..._named(d.more, e, level), ..._logins];
    final minus = _named(
      d.less,
      usual.held,
      level,
      counted: true,
      only: given.length == 1 ? given.first : null,
    );
    return [
      gets,
      if (level == 0) const AccessWord('the usual '),
      ..._joined(names),
      if (level == 0) AccessWord(names.length > 1 ? ' menus' : ' menu'),
      if (minus.isNotEmpty) ...[
        const AccessWord(' without '),
        ..._joined(minus),
      ],
      if (plus.isNotEmpty) ...[const AccessWord(', plus '), ..._joined(plus)],
      if (d.fine > 0 && plus.isEmpty && minus.isEmpty)
        AccessWord(
          ', with ${d.fine} finer right${d.fine > 1 ? 's' : ''} changed',
        ),
      stop,
    ];
  }

  List<AccessWord> get _logins => [
    if (logins) const AccessWord('User Management', AccessTone.name),
  ];

  /// What this save changes against [was]; empty when nothing did.
  List<AccessWord> changesSince(AccessPerson was, [int level = 0]) {
    final out = <AccessWord>[];
    // A second sentence begins after a space.
    String who() => '${out.isEmpty ? '' : ' '}$firstName';
    if (was.role != role) {
      out.addAll([
        AccessWord('${who()} becomes '),
        AccessWord(role.label, AccessTone.name),
        const AccessWord('.'),
      ]);
    }
    final e = held, before = was.held;
    if (!isManager &&
        given.contains(AccessCard.ops) &&
        was.given.contains(AccessCard.ops) &&
        desk != was.desk) {
      final usual = diff.isUsual;
      out.addAll([
        AccessWord('${who()} moves to '),
        AccessWord(
          desk == AccessDesk.all ? 'all desks' : 'the ${desk.say}',
          AccessTone.name,
        ),
        AccessWord(usual ? ', with its usual menu.' : '.'),
      ]);
      if (usual) return out;
    }
    final d = against(was);
    final whole = [
      for (final c in AccessCard.values)
        if (given.contains(c) && !was.given.contains(c)) c,
    ];
    final gone = [
      for (final c in AccessCard.values)
        if (was.given.contains(c) &&
            !given.contains(c) &&
            // Accounts without its desk is named option by option, as long
            // as something of its own is left.
            (c != AccessCard.acc || on[c]!.every((o) => came.contains((c, o)))))
          c,
    ];
    List<AccessSwitch> outside(
      List<AccessSwitch> list,
      List<AccessCard> cards,
      Map<AccessSwitch, Held> of,
    ) => [
      for (final o in list)
        if (!cards.contains(of[o]?.card)) o,
    ];
    final plus = [
      for (final c in whole)
        AccessWord(
          c == AccessCard.ops && desk != AccessDesk.all
              ? 'the ${desk.say}'
              : 'all of ${c.say}',
          AccessTone.name,
        ),
      ..._named(outside(d.more, whole, e), e, level),
      if (logins && !was.logins) ..._logins,
    ];
    final minus = [
      for (final c in gone)
        AccessWord(c == AccessCard.ops ? was.desk.say : c.say, AccessTone.name),
      ..._named(outside(d.less, gone, before), before, level, counted: true),
      if (was.logins && !logins && role == was.role) ...was._logins,
    ];
    if (isManager == was.isManager) {
      if (isManager) {
        if (plus.isNotEmpty || minus.isNotEmpty) {
          out.addAll([
            AccessWord('${who()} will '),
            if (plus.isNotEmpty) ...[
              const AccessWord('also see '),
              ..._joined(plus),
            ],
            if (minus.isNotEmpty) ...[
              AccessWord('${plus.isEmpty ? '' : ', and '}no longer see '),
              ..._joined(minus, 'or'),
            ],
            const AccessWord('.'),
          ]);
        }
      } else if (plus.isNotEmpty) {
        out.addAll([
          AccessWord('${who()} will also see '),
          ..._joined(plus),
          if (minus.isNotEmpty) ...[
            const AccessWord(', and no longer '),
            ..._joined(minus, 'or'),
          ],
          const AccessWord('.'),
        ]);
      } else if (minus.isNotEmpty) {
        out.addAll([
          AccessWord('${who()} will no longer see '),
          ..._joined(minus, 'or'),
          const AccessWord('.'),
        ]);
      }
    }
    if (out.isNotEmpty) return out;
    final finer = [
      for (final f in FineRight.values)
        if (e.containsKey(f.of) && fineOn(f) != was.fineOn(f)) f,
    ];
    if (finer.length == 1) {
      final f = finer.single;
      return [
        AccessWord('$firstName ${fineOn(f) ? 'may now' : 'may no longer'} '),
        AccessWord(_doing(f), AccessTone.name),
        const AccessWord('.'),
      ];
    }
    return [
      if (finer.isNotEmpty)
        AccessWord('${finer.length} finer rights change for $firstName.'),
    ];
  }

  /// Everything a save would write about what the person opens. Two states
  /// with the same key are the same person.
  String get key => [
    ([
      for (final MapEntry(key: o, value: h) in held.entries)
        '${h.by == HeldBy.along ? '~' : ''}${o.name}',
    ]..sort()).join(' '),
    [
      for (final f in FineRight.values)
        if (has(f.of) && fineOn(f)) f.name,
    ].join(' '),
    role.id,
    if (given.contains(AccessCard.ops)) desk.name,
    ([for (final c in given) c.name]..sort()).join(' '),
    logins,
  ].join('|');
}

enum _From { sales, ops, desk, press }

/// "cancel a booking", after "Sana may no longer".
String _doing(FineRight f) {
  if (f == FineRight.totals) return 'see the totals, outstanding and collected';
  final l = f.label;
  return l[0].toLowerCase() + l.substring(1);
}

// ──────────────────────────────── words ─────────────────────────────────

enum AccessTone {
  plain,

  /// Bold.
  name,

  /// Bold, with the amber money sign before it; the two never part at the
  /// end of a line.
  money,
}

/// A piece of a sentence.
class AccessWord {
  const AccessWord(this.text, [this.tone = AccessTone.plain]);

  final String text;
  final AccessTone tone;

  @override
  String toString() => text;
}

String plainWords(Iterable<AccessWord> words) => words.join();

/// "A", "A and B", "A, B and C".
String _listed(List<String> names, [String last = 'and']) => names.length < 2
    ? names.join()
    : '${names.sublist(0, names.length - 1).join(', ')} $last ${names.last}';

List<AccessWord> _joined(List<AccessWord> parts, [String last = 'and']) => [
  for (final (i, p) in parts.indexed) ...[
    if (i > 0) AccessWord(i == parts.length - 1 ? ' $last ' : ', '),
    p,
  ],
];

/// Switches as people say them: both statements in one, the desk with and
/// without approving.
List<(AccessSwitch, String)> saidOf(List<AccessSwitch> list) {
  final both =
      list.contains(AccessSwitch.agents) &&
      list.contains(AccessSwitch.customers);
  final whole =
      list.contains(AccessSwitch.approving) && list.contains(AccessSwitch.desk);
  return [
    for (final o in list)
      if (!(both && o == AccessSwitch.customers) &&
          !(whole && o == AccessSwitch.approving))
        (
          o,
          switch (o) {
            AccessSwitch.agents when both => 'Agent & customer statements',
            AccessSwitch.desk when whole => 'the whole Accounts desk',
            AccessSwitch.desk => 'the Accounts desk',
            _ => o.label,
          },
        ),
  ];
}

/// Options by name while they are few, counted per card once they are many.
/// [counted]: what is taken, or given alone: "4 options of Sales", and just
/// "4 options" for the [only] department there is; else "4 from Sales".
List<AccessWord> _named(
  List<AccessSwitch> list,
  Map<AccessSwitch, Held> e,
  int level, {
  bool counted = false,
  AccessCard? only,
}) {
  final max = level > 2
      ? 0
      : level > 1
      ? 1
      : 2;
  final out = <AccessWord>[];
  for (final c in AccessCard.values) {
    final here = [
      for (final o in list)
        if (e[o]?.card == c) o,
    ];
    final calm = [
      for (final o in here)
        if (!o.money) o,
    ];
    final loud = [
      for (final o in here)
        if (o.money) o,
    ];
    if (calm.isNotEmpty) {
      final said = saidOf(calm);
      if (said.length <= max) {
        out.addAll([for (final s in said) AccessWord(s.$2, AccessTone.name)]);
      } else {
        final n = calm.length;
        out.add(
          AccessWord(
            counted
                ? '$n option${n > 1 ? 's' : ''}'
                      '${only == c ? '' : ' of ${c.say}'}'
                : '$n from ${c.say}',
            AccessTone.name,
          ),
        );
      }
    }
    if (loud.isNotEmpty) {
      final said = saidOf(loud);
      if (said.length <= (max < 1 ? 1 : max)) {
        out.addAll([for (final s in said) AccessWord(s.$2, AccessTone.money)]);
      } else {
        out.add(AccessWord('${loud.length} money options', AccessTone.money));
      }
    }
  }
  return out;
}

// ─────────────────────── one sitting on the page ────────────────────────

/// What a big step says once; with money the amber sign stands before it.
class AccessMessage {
  const AccessMessage(this.text, {this.money = false, this.undo = true});

  final String text;
  final bool money;

  /// Offer "Undo" beside it.
  final bool undo;
}

/// One person being given or changed: as opened, as they stand now, what the
/// last press said and the way back from it. The next change of any kind
/// takes message and Undo away; a calm single switch says nothing.
class AccessEdit {
  /// A new user.
  AccessEdit.create({String name = ''})
    : was = null,
      person = AccessPerson(name: name);

  /// Somebody in the list. [was] stays as it is.
  AccessEdit.open(AccessPerson this.was) : person = was.copy();

  final AccessPerson? was;
  AccessPerson person;
  AccessMessage? message;
  AccessPerson? _undo;

  bool get canUndo => _undo != null;

  void undo() {
    final back = _undo;
    if (back == null) return;
    person = back;
    message = null;
    _undo = null;
  }

  /// Is what the person opens different from the record as it was opened?
  bool get changed =>
      was == null ? person.opensSomething : was!.key != person.key;

  /// Whether there is something to save: a login never set up may be saved
  /// as it is, once. What was typed on the form is the page's to know.
  bool get maySave =>
      person.opensSomething && (was == null || changed || !was!.setUp);

  /// What this save changes; what the person gets when nothing did.
  List<AccessWord> sentence([int level = 0]) {
    if (was != null && changed) {
      final c = person.changesSince(was!, level);
      if (c.isNotEmpty) return c;
    }
    return person.sentence(level);
  }

  void _step(AccessMessage? Function() press) {
    final old = person.copy();
    message = press();
    _undo = message == null ? null : old;
  }

  String _names(Iterable<AccessSwitch> list) =>
      _listed([for (final o in list) person.labelOf(o)]);

  String _along(List<AccessSwitch> list, String one, String many) {
    final plural = list.length > 1 || list.first == AccessSwitch.costs;
    return '${_names(list)} ${plural ? many : one} with it.';
  }

  /// The control of a card: All or None.
  void pressCard(AccessCard card, {required bool all}) {
    final now = person.cardOf(card);
    final given = person.given.contains(card);
    // Accounts is whole without a mark of its own when nothing is missing.
    if (all
        ? now.fill == CardFill.all && given
        : now.fill == CardFill.none && !given) {
      return;
    }
    _step(() {
      final had = person.held;
      if (all) {
        person.giveAll(card);
        if (card == AccessCard.acc) {
          return AccessMessage(
            'All of Accounts given: ledger, bank, vouchers and purchase '
            'costs. Not '
            '${person.has(AccessSwitch.profit) ? 'taken away: ' : ''}profit.',
            money: true,
          );
        }
        return now.fill == CardFill.none
            ? null
            : AccessMessage('All of ${card.say} given.');
      }
      person.takeAll(card);
      final has = person.held;
      final went = [
        for (final MapEntry(key: o, value: h) in had.entries)
          if (card != AccessCard.acc &&
              h.card == AccessCard.acc &&
              h.by == HeldBy.press &&
              !has.containsKey(o))
            o,
      ];
      final stays = [
        for (final MapEntry(key: o, value: h) in has.entries)
          if (had[o]?.card == card && h.card != card) o,
      ];
      return AccessMessage(
        [
          '${card.say} taken away.',
          if (went.length == 1) '${_names(went)} goes with it.',
          if (went.length > 1) '${went.length} options of Accounts go with it.',
          if (stays.isNotEmpty) _stay(stays, has),
        ].join(' '),
      );
    });
  }

  /// "Service Catalogue and Booking CRM stay for Operations."
  String _stay(List<AccessSwitch> stays, Map<AccessSwitch, Held> has) {
    final by = AccessCard.values.firstWhere(
      (c) => stays.any((o) => has[o]!.card == c),
    );
    final pressed = [
      for (final o in stays)
        if (has[o]!.by == HeldBy.press) o,
    ];
    return '${pressed.isEmpty ? 'Some screens' : _names(pressed)} '
        '${pressed.length == 1 ? 'stays' : 'stay'} for ${by.say}.';
  }

  /// One switch in a card.
  void press(AccessCard card, AccessSwitch o) {
    _step(() {
      final r = person.flip(card, o);
      if (r.refused) return null;
      final label = person.labelOf(o);
      if (r.whole) {
        return AccessMessage(
          'That is all of ${card.say} now.',
          money: card == AccessCard.acc,
        );
      }
      if (r.on) {
        if (!o.money && r.along.isEmpty) return null;
        return AccessMessage(
          [
            '$label given.',
            if (o.money) '${person.firstName} ${o.opens}.',
            if (r.along.isNotEmpty) _along(r.along, 'opens', 'open'),
          ].join(' '),
          money: o.money,
        );
      }
      if (r.along.isNotEmpty) {
        return AccessMessage(
          '$label taken away. ${_along(r.along, 'goes', 'go')}',
        );
      }
      if (r.last.isNotEmpty) {
        return AccessMessage('That was the last of ${r.last.first.say}.');
      }
      return o.money ? AccessMessage('$label taken away.') : null;
    });
  }

  /// A finer right inside a screen.
  void pressFine(FineRight f) {
    _step(() {
      final gone = person.flipFine(f);
      return gone == null
          ? null
          : AccessMessage(
              '${person.labelOf(gone)} taken away: nothing of it was left on.',
            );
    });
  }

  void chooseDesk(AccessDesk desk) {
    if (person.given.contains(AccessCard.ops) && person.desk == desk) return;
    _step(() {
      person.setDesk(desk);
      return AccessMessage(
        desk == AccessDesk.all
            ? 'All desks: the usual Operations menu is given.'
            : '${desk.say}: its usual menu is given.',
      );
    });
  }

  void chooseRole(StaffRole role) {
    if (person.role == role) return;
    _step(() {
      final was = person.role;
      person.setRole(role);
      final who = person.name.trim().isEmpty ? 'The person' : person.firstName;
      return AccessMessage(switch (role) {
        StaffRole.systemAdmin =>
          '$who is Admin (Manager) now and opens every department.',
        StaffRole.deptAdmin =>
          '$who is Department Admin now. User Management comes with it.',
        StaffRole.staff when was == StaffRole.systemAdmin =>
          '$who is a Staff Member again, with what was given before.',
        StaffRole.staff =>
          '$who is a Staff Member again, without User Management.',
      });
    });
  }

  /// The one switch of somebody who has the rights over logins without the
  /// role.
  void pressLogins() => _step(() {
    person.logins = !person.logins;
    return null;
  });

  void backToUsual() => _step(() {
    person.backToUsual();
    if (person.isManager) {
      return const AccessMessage('Back to the usual of a Manager.');
    }
    final names = person.departmentNames;
    return AccessMessage(
      'Back to the usual ${_listed(names)} menu${names.length > 1 ? 's' : ''}.',
    );
  });

  void sameAs(AccessPerson other) => _step(() {
    person.sameAs(other);
    final money = person.diff.more.where((o) => o.money).toList();
    return AccessMessage(
      '${person.firstName} opens the same as ${other.firstName}'
      '${money.isEmpty ? '' : ', ${_names(money)} too'}.',
      money: money.isNotEmpty,
    );
  });

  /// The round choice of a Manager or a Department Admin who opens a login:
  /// one department with its usual, nothing else.
  void chooseOne(AccessCard card, [AccessDesk desk = AccessDesk.all]) =>
      _step(() {
        final one = AccessPerson(name: person.name);
        if (card == AccessCard.ops) {
          one.setDesk(desk);
        } else {
          one.giveAll(card);
        }
        person = one;
        return null;
      });
}

// ─────────────────────────────── the menu ───────────────────────────────

/// The doors of the console. The names are the ids of `Workspace`
/// (portal/department_portal.dart).
enum AccessDoor {
  sales('Sales Department', 'Sales'),
  operations('Operations Department', 'Operations'),
  website('Website & Digital Content', 'Website'),
  finance('Accounts & Finance', 'Accounts'),
  admin('Admin', 'Admin'),
  ceo('CEO', 'CEO');

  const AccessDoor(this.title, this.say);
  final String title;
  final String say;
}

/// The screens that stand in a menu, under the names the menu has today,
/// with the name of a Material icon.
enum AccessScreen {
  dashboard('Dashboard', 'dashboard_outlined'),
  quotations('Quotations', 'request_quote_outlined'),
  leads('Website Leads', 'people_alt_outlined'),
  catalogue('Service Catalogue', 'storefront_outlined'),
  insights('CRM Insights', 'insights_outlined'),
  invoices('Invoices & Receipts', 'receipt_long_outlined'),

  /// The statements of the selling desks. Never called "Statements": that
  /// is Accounts' own screen. The label follows what is given.
  statements('Agent & customer statements', 'description_outlined'),
  tickets('Group Tickets', 'airplane_ticket_outlined'),
  bookings('Booking CRM', 'event_available_outlined'),
  transport('Transport dispatch', 'directions_bus_outlined'),
  hotel('Hotel check-ins', 'bed_outlined'),
  importPosting('Import & Posting', 'upload_file_outlined'),
  financeDashboard('Finance Dashboard', 'speed_outlined'),
  chartOfAccounts('Chart of Accounts', 'account_tree_outlined'),
  generalLedger('General Ledger', 'menu_book_outlined'),
  bankReconciliation('Bank Reconciliation', 'fact_check_outlined'),
  customers('Customers', 'person_outline'),
  travelAgents('Travel Agents', 'handshake_outlined'),
  vendors('Vendors', 'storefront_outlined'),
  allStatements('Statements', 'description_outlined'),
  postingCenter('Posting Center', 'point_of_sale_outlined'),
  vouchers('Vouchers', 'receipt_outlined'),
  bankCash('Bank & Cash', 'account_balance_outlined'),
  serviceCosting('Service Costing', 'price_change_outlined'),
  financeReports('Reports & Statements', 'assessment_outlined'),
  taxCharges('Tax & Charges', 'percent_outlined'),
  documentBranding('Document Branding', 'branding_watermark_outlined'),
  reports('Reports', 'assessment_outlined'),
  visaTravel('Visa Travel Tracking', 'flight_takeoff_outlined'),
  documents('Documents', 'folder_copy_outlined'),
  rateManagement('Service Rate Management', 'price_change_outlined'),
  googleSheets('Google Sheets', 'table_chart_outlined'),
  users('User Management', 'badge_outlined'),
  whatsAppTemplates('WhatsApp Templates', 'chat_outlined'),
  twilio('Twilio / WhatsApp Setup', 'forum_outlined'),
  emailAi('Email & AI Setup', 'mark_email_read_outlined'),
  systemLogs('System Logs', 'list_alt_outlined'),
  settings('Settings', 'settings_outlined');

  const AccessScreen(this.label, this.icon);
  final String label;
  final String icon;
}

/// Something that opens inside a screen, for the preview: "New invoice".
class MenuPart {
  const MenuPart(this.text, this.by);
  final String text;
  final AccessSwitch by;
  bool get money => by.money;
}

/// One line of a menu.
class MenuEntry {
  MenuEntry(
    this.screen, {
    String? label,
    this.by,
    this.parts = const [],
    this.added = false,
  }) : label = label ?? screen.label;

  final AccessScreen screen;
  final String label;

  /// The switch that gives it; null for what comes with the login or role.
  final AccessSwitch? by;
  final List<MenuPart> parts;

  /// More than the usual: only in the preview (previewOf).
  final bool added;
}

class MenuGroup {
  const MenuGroup(this.heading, this.entries);
  final String heading;
  final List<MenuEntry> entries;
}

/// The rail of every door: headings in the order they are drawn, screens in
/// the order of today. A heading without screens is where an option of
/// another department goes.
const _rails = <AccessDoor, List<(String, List<AccessScreen>)>>{
  AccessDoor.sales: [
    ('OVERVIEW', [AccessScreen.dashboard]),
    (
      'SALES',
      [
        AccessScreen.catalogue,
        AccessScreen.leads,
        AccessScreen.quotations,
        AccessScreen.insights,
      ],
    ),
    (
      'BOOKINGS & BILLING',
      [
        AccessScreen.bookings,
        AccessScreen.invoices,
        AccessScreen.statements,
        AccessScreen.importPosting,
        AccessScreen.tickets,
      ],
    ),
    ('OPERATIONS', []),
    ('REPORTS', [AccessScreen.reports]),
    ('CONTENT & SYSTEM', _system),
  ],
  AccessDoor.operations: [
    ('OVERVIEW', [AccessScreen.dashboard]),
    ('BOOKINGS', [AccessScreen.bookings, AccessScreen.importPosting]),
    ('VISA DESK', [AccessScreen.visaTravel]),
    ('HOTEL DESK', [AccessScreen.hotel]),
    ('TRANSPORT DESK', [AccessScreen.transport]),
    ('TICKETING DESK', [AccessScreen.tickets]),
    ('RATES (READ ONLY)', [AccessScreen.catalogue]),
    ('SALES', []),
    ('BOOKINGS & BILLING', []),
    ('REPORTS', [AccessScreen.reports]),
    ('CONTENT & SYSTEM', _system),
  ],
  AccessDoor.website: [
    ('OVERVIEW', [AccessScreen.dashboard]),
    ('WEBSITE', [AccessScreen.googleSheets]),
    ('RATES FOR SALES', [AccessScreen.tickets]),
    ('BROCHURES & MEDIA', [AccessScreen.catalogue, AccessScreen.documents]),
    ('SALES', []),
    ('BOOKINGS & BILLING', []),
    ('OPERATIONS', []),
    ('REPORTS', []),
    ('CONTENT & SYSTEM', [AccessScreen.rateManagement, AccessScreen.users]),
  ],
  AccessDoor.finance: [
    (
      'FINANCE',
      [AccessScreen.financeDashboard, AccessScreen.invoices, ..._ledger],
    ),
    (
      'SALES RECORDS',
      [
        AccessScreen.dashboard,
        AccessScreen.quotations,
        AccessScreen.catalogue,
        AccessScreen.bookings,
      ],
    ),
    ('REPORTS', [AccessScreen.reports, AccessScreen.visaTravel]),
    ('SALES', []),
    ('BOOKINGS & BILLING', []),
    ('OPERATIONS', []),
    ('CONTENT & SYSTEM', [AccessScreen.documents, AccessScreen.users]),
  ],
  AccessDoor.admin: [
    _overview,
    (
      'SALES',
      [
        AccessScreen.catalogue,
        AccessScreen.insights,
        AccessScreen.invoices,
        AccessScreen.statements,
        AccessScreen.tickets,
      ],
    ),
    (
      'OPERATIONS',
      [
        AccessScreen.bookings,
        AccessScreen.transport,
        AccessScreen.hotel,
        AccessScreen.importPosting,
      ],
    ),
    (
      'FINANCE',
      [AccessScreen.customers, AccessScreen.travelAgents, AccessScreen.vendors],
    ),
    ('REPORTS', [AccessScreen.reports, AccessScreen.visaTravel]),
    ('CONTENT & SYSTEM', _system),
  ],
  // The CEO's statements are the Statements of FINANCE.
  AccessDoor.ceo: [
    _overview,
    (
      'SALES',
      [
        AccessScreen.catalogue,
        AccessScreen.insights,
        AccessScreen.invoices,
        AccessScreen.tickets,
      ],
    ),
    (
      'OPERATIONS',
      [AccessScreen.bookings, AccessScreen.transport, AccessScreen.hotel],
    ),
    ('FINANCE', [AccessScreen.financeDashboard, ..._ledger]),
    ('REPORTS', [AccessScreen.reports, AccessScreen.visaTravel]),
    (
      'CONTENT & SYSTEM',
      [
        ..._system,
        AccessScreen.whatsAppTemplates,
        AccessScreen.twilio,
        AccessScreen.emailAi,
        AccessScreen.systemLogs,
        AccessScreen.settings,
      ],
    ),
  ],
};
const _overview = (
  'OVERVIEW',
  [AccessScreen.dashboard, AccessScreen.quotations, AccessScreen.leads],
);
const _system = [
  AccessScreen.documents,
  AccessScreen.rateManagement,
  AccessScreen.googleSheets,
  AccessScreen.users,
];
const _ledger = [
  AccessScreen.chartOfAccounts,
  AccessScreen.generalLedger,
  AccessScreen.bankReconciliation,
  AccessScreen.customers,
  AccessScreen.travelAgents,
  AccessScreen.vendors,
  AccessScreen.allStatements,
  AccessScreen.postingCenter,
  AccessScreen.vouchers,
  AccessScreen.bankCash,
  AccessScreen.serviceCosting,
  AccessScreen.financeReports,
  AccessScreen.taxCharges,
  AccessScreen.documentBranding,
];

/// The heading of a screen in a rail that has no place of its own for it.
const _elsewhere = <AccessScreen, String>{
  AccessScreen.catalogue: 'SALES',
  AccessScreen.leads: 'SALES',
  AccessScreen.quotations: 'SALES',
  AccessScreen.insights: 'SALES',
  AccessScreen.bookings: 'BOOKINGS & BILLING',
  AccessScreen.invoices: 'BOOKINGS & BILLING',
  AccessScreen.statements: 'BOOKINGS & BILLING',
  AccessScreen.importPosting: 'BOOKINGS & BILLING',
  AccessScreen.tickets: 'BOOKINGS & BILLING',
  AccessScreen.visaTravel: 'OPERATIONS',
  AccessScreen.hotel: 'OPERATIONS',
  AccessScreen.transport: 'OPERATIONS',
  AccessScreen.reports: 'REPORTS',
  AccessScreen.documents: 'CONTENT & SYSTEM',
  AccessScreen.googleSheets: 'CONTENT & SYSTEM',
  AccessScreen.rateManagement: 'CONTENT & SYSTEM',
  AccessScreen.users: 'CONTENT & SYSTEM',
};

/// The departments behind the Sales door: Sales and the service desks,
/// which sell too.
const _sellingDoor = [...kSellingDepartments, 'transport'];

/// The doors this login may enter, the one it works in first. The CEO's own
/// door is not said here: it knows him by his address
/// (portal/department_portal.dart).
List<AccessDoor> doorsOf(StaffMember me) {
  if (isCeo(me)) {
    return const [
      AccessDoor.finance,
      AccessDoor.sales,
      AccessDoor.operations,
      AccessDoor.website,
    ];
  }
  final manager = me.role == StaffRole.systemAdmin.id;
  final main = me.departmentId;
  final marked = isMarked(me);
  // Behind the mark the main department is only where the record is saved;
  // what was given stands beside it by name. A Manager's stands alone.
  bool given(String id) =>
      marked && !manager ? me.perms['dept.$id'] == true : main == id;
  final home = main == 'accounts'
      ? AccessDoor.finance
      : main == 'digitalMarketing'
      ? AccessDoor.website
      : kOperationsDepartments.contains(main)
      ? AccessDoor.operations
      : AccessDoor.sales;
  return {
    if (manager) AccessDoor.admin,
    home,
    if (_sellingDoor.any(given)) AccessDoor.sales,
    if (kOperationsDepartments.any(given)) AccessDoor.operations,
    if (me.worksAccounts) AccessDoor.finance,
    // Also whoever was given website editing by name, long ago.
    if (given('digitalMarketing') ||
        me.perms['content.edit'] == true ||
        me.perms['marketing.manage'] == true ||
        (manager && !marked && me.perms.isNotEmpty))
      AccessDoor.website,
  }.toList();
}

/// The menu of this login behind [door]: headings and entries, in the order
/// to draw them. The console draws its rail with it, and the page asks it
/// about the record that Save would write.
///
/// A record saved before the module keeps the rail it has. On one the module
/// saved, an option that stands in no rail of the person's doors is put into
/// the first of them: what the CEO gave can be opened.
List<MenuGroup> menuOf(StaffMember? me, AccessDoor door) {
  if (me == null || !me.enabled) return const [];
  final doors = doorsOf(me);
  if (door == AccessDoor.ceo ? !isCeo(me) : !doors.contains(door)) {
    return const [];
  }
  final opens = screensOf(me);
  final homeless = <AccessScreen>[
    if (isMarked(me) && door == doors.first)
      for (final s in opens.keys)
        if (!doors.any(
          (d) =>
              // The Accounts door has the statements as a screen of its own.
              (d == AccessDoor.finance && s == AccessScreen.statements) ||
              _rails[d]!.any((g) => g.$2.contains(s)),
        ))
          s,
  ];
  return [
    for (final (heading, screens) in _rails[door]!)
      if ([
            for (final s in screens)
              if (opens[s] != null && _stands(me, door, s)) opens[s]!,
            for (final s in homeless)
              if (_elsewhere[s] == heading) opens[s]!,
          ]
          case final entries when entries.isNotEmpty)
        MenuGroup(heading, entries),
  ];
}

/// Where today's rail says less than the list of its door.
bool _stands(StaffMember me, AccessDoor door, AccessScreen s) {
  final manager = me.role == StaffRole.systemAdmin.id;
  return switch (s) {
    // The Manager has it behind his own door.
    AccessScreen.importPosting => manager == (door == AccessDoor.admin),
    // These two rails had no User Management and no rates before.
    AccessScreen.users || AccessScreen.rateManagement =>
      isMarked(me) ||
          (door != AccessDoor.website && door != AccessDoor.finance),
    // The finance rail of the CEO has the ledger, not the sales records.
    AccessScreen.dashboard ||
    AccessScreen.quotations ||
    AccessScreen.catalogue ||
    AccessScreen.bookings => !(isCeo(me) && door == AccessDoor.finance),
    _ => true,
  };
}

/// Every screen this login opens, whatever the door, with what is inside.
Map<AccessScreen, MenuEntry> screensOf(StaffMember me) {
  if (isCeo(me)) {
    return {
      for (final s in AccessScreen.values)
        // Accounts and the CEO post from the Posting Center.
        if (s != AccessScreen.importPosting) s: MenuEntry(s),
    };
  }
  bool has(AccessOption o) => holds(me, o);
  // The old keys of the desk's two extra screens, as `staffCan` reads them.
  bool named(String key) =>
      isMarked(me) ? me.perms[key] == true : staffCan(me, key);
  final manager = me.role == StaffRole.systemAdmin.id;
  final desk = me.worksAccounts;
  final ledger = desk && has(AccessOption.financeLists);
  // Beside the desk the right to look at leads, and beside Operations (All
  // desks) the one to look at quotations, does not say that the screen was
  // given: only its work does, by name, a yes or a no.
  bool given(AccessOption work) =>
      !isMarked(me) || me.perms.containsKey(work.id);
  final allDesks =
      me.perms['dept.operations'] == true && me.perms['dept.sales'] != true;
  final rates = FineRight.values.any(
    (f) => f.of == AccessSwitch.rates && has(f.gives.first),
  );
  final costs = kCostActions.any((a) => canCost(me, a.$1));
  final out = <AccessScreen, MenuEntry>{};
  void put(
    AccessScreen s,
    bool opens, {
    AccessSwitch? by,
    String? label,
    List<(bool, String, AccessSwitch)> parts = const [],
  }) {
    if (!opens) return;
    out[s] = MenuEntry(
      s,
      by: by,
      label: label,
      parts: [
        for (final (on, text, by) in parts)
          if (on) MenuPart(text, by),
      ],
    );
  }

  put(AccessScreen.dashboard, true);
  put(
    AccessScreen.catalogue,
    has(AccessOption.serviceCatalogue) || ledger,
    by: AccessSwitch.catalogue,
    parts: [(rates, 'Adds and publishes rates', AccessSwitch.rates)],
  );
  put(
    AccessScreen.leads,
    has(AccessOption.leads) && (!desk || given(AccessOption.workLeads)),
    by: AccessSwitch.leads,
    parts: [
      (
        has(AccessOption.everyLead),
        'Every colleague\u2019s leads',
        AccessSwitch.everylead,
      ),
    ],
  );
  put(
    AccessScreen.quotations,
    has(AccessOption.quotations) &&
        (desk || !allDesks || given(AccessOption.makeQuotations)),
    by: AccessSwitch.quotes,
  );
  put(
    AccessScreen.insights,
    has(AccessOption.crmInsights),
    by: AccessSwitch.insights,
  );
  put(
    AccessScreen.bookings,
    has(AccessOption.bookings),
    by: AccessSwitch.bookings,
    parts: [(costs, 'With purchase costs', AccessSwitch.costs)],
  );
  put(
    AccessScreen.invoices,
    has(AccessOption.invoices),
    by: AccessSwitch.invoices,
    parts: [
      (has(AccessOption.postInvoice), 'New invoice', AccessSwitch.invoice),
      (has(AccessOption.receivePayment), 'payments', AccessSwitch.pay),
      (
        !desk && has(AccessOption.moneyReports),
        'sales performance',
        AccessSwitch.mreports,
      ),
      (has(AccessOption.profit), 'profit', AccessSwitch.profit),
    ],
  );
  put(
    AccessScreen.tickets,
    has(AccessOption.groupTickets),
    by: AccessSwitch.tickets,
    parts: [
      (
        has(AccessOption.changeSeats),
        'Adds and changes seats',
        AccessSwitch.seats,
      ),
    ],
  );
  put(
    AccessScreen.visaTravel,
    has(AccessOption.visaTravel),
    by: AccessSwitch.visa,
  );
  put(
    AccessScreen.hotel,
    has(AccessOption.hotelCheckins),
    by: AccessSwitch.hotel,
  );
  put(
    AccessScreen.transport,
    has(AccessOption.transportDispatch),
    by: AccessSwitch.transport,
  );
  put(
    AccessScreen.reports,
    has(AccessOption.reports),
    by: AccessSwitch.reports,
  );
  put(
    AccessScreen.documents,
    has(AccessOption.documents),
    by: AccessSwitch.documents,
  );
  put(
    AccessScreen.googleSheets,
    has(AccessOption.googleSheets),
    by: AccessSwitch.sheets,
  );
  put(
    AccessScreen.rateManagement,
    has(AccessOption.rateManagement),
    by: AccessSwitch.master,
  );
  // The screen for names alone comes with the next release. Until then this
  // line is the one of today: the Manager's, and now also of whoever posts
  // service sheets without the desk (Accounts does it in the Posting
  // Center).
  put(
    AccessScreen.importPosting,
    !desk &&
        (has(AccessOption.postSheets) ||
            (manager && has(AccessOption.importNames))),
    by: AccessSwitch.names,
    parts: [
      (has(AccessOption.postSheets), 'Posts to accounts', AccessSwitch.post),
    ],
  );
  final agents = has(AccessOption.agentStatements);
  final customers = has(AccessOption.customerStatements);
  final vendors = has(AccessOption.vendorStatements);
  put(
    AccessScreen.statements,
    agents || customers || vendors,
    by: agents
        ? AccessSwitch.agents
        : customers
        ? AccessSwitch.customers
        : AccessSwitch.vendors,
    label: agents && customers
        ? null
        : agents
        ? AccessSwitch.agents.label
        : customers
        ? AccessSwitch.customers.label
        : AccessSwitch.vendors.label,
    parts: [
      if (agents || customers) ...[
        (vendors, 'Vendors too', AccessSwitch.vendors),
        (has(AccessOption.everyAccount), 'every account', AccessSwitch.every),
      ],
    ],
  );
  for (final s in const [
    AccessScreen.financeDashboard,
    AccessScreen.chartOfAccounts,
    AccessScreen.generalLedger,
    AccessScreen.bankReconciliation,
    AccessScreen.allStatements,
    AccessScreen.postingCenter,
    AccessScreen.vouchers,
    AccessScreen.bankCash,
  ]) {
    put(s, ledger, by: AccessSwitch.desk);
  }
  put(
    AccessScreen.serviceCosting,
    ledger && named('accounts.costing'),
    by: AccessSwitch.costs,
  );
  put(
    AccessScreen.financeReports,
    ledger && named('accounts.reports'),
    by: AccessSwitch.mreports,
  );
  // The company manager keeps the accounts without the ledger.
  for (final s in const [
    AccessScreen.customers,
    AccessScreen.travelAgents,
    AccessScreen.vendors,
  ]) {
    put(s, ledger || (manager && !desk), by: AccessSwitch.desk);
  }
  put(AccessScreen.users, has(AccessOption.users));
  return out;
}
