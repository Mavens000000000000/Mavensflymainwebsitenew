// A Posting Center server for widget tests: it keeps what it is sent and
// follows the one rule the windows rely on, that a date sent back as it
// was shown is no change. Every name, passport and account is made up.
import 'dart:async';

import 'package:mavensfly/data/fx_api.dart';
import 'package:mavensfly/data/hotel_pricing.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/visa_travel.dart';

/// A visa as the server sends it. [dates]: typed at posting, so tracking
/// has them and the row's own fields do not. [bill]: the vendor bill its
/// posting raised; [paid]: what came in on its invoice; [ref]: how it was
/// posted.
PostingRow visaRow(String id, String name,
        {num sale = 45000,
        String invoice = 'MF-INV-1',
        String agent = 'AG1',
        String? agentName,
        (String, String) dates = ('', ''),
        (String, String) sheet = ('', ''),
        String returned = '',
        bool back = false,
        bool putBack = false,
        PostingReversal? reversed,
        List<PostingEdit> edits = const [],
        bool aside = false,
        PostingFx? pricedAt,
        String description = '',
        num cost = 0,
        PostingFx? costFx,
        String vendor = 'V1',
        String bill = '',
        num paid = 0,
        String ref = 'MF-PST-1',
        List<String> errors = const [],
        List<String> notes = const [],
        List<({String at, String by, String words})> history = const [],
        String postError = '',
        String passengers = '',
        String linkCheck = ''}) =>
    PostingRow(
      id: id,
      line: int.parse(id),
      fields: {
        'name': name,
        'passportNumber': 'ZZ000000$id',
        'visaType': 'Umrah',
        'travelDate': sheet.$1,
        'returnDate': sheet.$2,
        if (passengers.isNotEmpty) 'passengers': 0,
        'salePkr': sale,
      },
      errors: errors,
      notes: [
        ...notes,
        if (passengers.isNotEmpty)
          'Passengers "$passengers" not read; fill in later.',
      ],
      unread: {if (passengers.isNotEmpty) 'passengers': passengers},
      history: history,
      postError: postError,
      state: aside
          ? 'rejected'
          : errors.isEmpty
              ? 'imported'
              : 'failed',
      agentId: back ? '' : agent,
      agentName: back ? '' : agentName ?? kTestAccounts[agent]!,
      importedAt: '2026-12-20T08:00:00Z',
      source: 'visas.xlsx',
      postingRef: back ? '' : ref,
      invoice: back ? '' : invoice,
      postedBy: back ? '' : 'Test Accounts',
      postedAt: back ? '' : '2026-12-20T09:00:00Z',
      paidPkr: paid,
      invoiceTotalPkr: sale,
      // The server words these from the rest.
      importStatus: '',
      allocation: '',
      posting: '',
      payment: '',
      block: '',
      travelDeparture: dates.$1.isEmpty ? sheet.$1 : dates.$1,
      travelReturn: dates.$2.isEmpty ? sheet.$2 : dates.$2,
      travelReturned: returned,
      costVendorId: cost > 0 ? vendor : '',
      costVendor: cost > 0 ? kTestVendors[vendor]! : '',
      costPkr: cost,
      costBill: bill,
      costFx: costFx,
      linkCheck: linkCheck,
      pricedAt: pricedAt,
      description: description,
      edits: edits,
      reversals: back
          ? [
              PostingReversal('MF-INV-1', 'Test Agent One', 1, 45000,
                  'Test Accounts', '2026-12-21T10:00:00Z',
                  putBack
                      ? 'Sorted out by Test Accounts in the manual-check '
                          'card: back to Unposted from Test Agent One '
                          '(invoice MF-INV-1), account cleared, selling '
                          'amount retained.'
                      : 'Removed from invoice MF-INV-1 by Test Accounts; back '
                          'to Unposted, account cleared, selling amount '
                          'retained. Vendor bill MF-INV-1-COST-1 voided.'),
              // Posted once more since, and reversed.
              ?reversed,
            ]
          : const [],
    );

/// A hotel stay as the server sends it: its two dates, its counts (0: the
/// sheet did not say) and, when it has one already, its price: a plain
/// amount ([sale], [cost]), or one with its sum ([price], [costPrice]), as
/// the pencil and the CEO's sheet save it.
PostingRow hotelRow(String id, String name,
    {String hotel = 'Sample Tower Makkah',
    String city = '',
    String checkIn = '2027-01-10',
    String checkOut = '2027-01-14',
    int rooms = 2,
    int guests = 4,
    num sale = 0,
    PostingFx? pricedAt,
    HotelPrice? price,
    String vendor = '',
    num cost = 0,
    PostingFx? costFx,
    HotelPrice? costPrice,
    String agent = '',
    String? agentName,
    String invoice = '',
    String ref = 'MF-PST-1',
    String description = '',
    String unreadRooms = '',
    List<String> errors = const []}) {
    final stay = {
      'checkIn': checkIn,
      'checkOut': checkOut,
      'rooms': rooms,
      'guests': guests,
    };
    final sold = price == null ? null : workOut(price, stay);
    final spent = costPrice == null ? null : workOut(costPrice, stay);
    return PostingRow(
      id: id,
      line: int.parse(id),
      fields: {
        'name': name,
        'hotel': hotel,
        'city': city,
        ...stay,
        'roomType': '',
        'confirmationNumber': 'HCN00$id',
        'agent': '',
        'salePkr': sold?.amountPkr ?? sale,
        'note': '',
      },
      errors: errors,
      unread: {if (unreadRooms.isNotEmpty) 'rooms': unreadRooms},
      state: errors.isEmpty ? 'imported' : 'failed',
      agentId: agent,
      agentName: agentName ?? kTestAccounts[agent]!,
      importedAt: '2026-12-20T08:00:00Z',
      source: 'hotel-group.xlsx',
      postingRef: invoice.isEmpty ? '' : ref,
      invoice: invoice,
      postedBy: invoice.isEmpty ? '' : 'Test Accounts',
      postedAt: invoice.isEmpty ? '' : '2026-12-20T09:00:00Z',
      paidPkr: 0,
      invoiceTotalPkr: invoice.isEmpty ? 0 : sold?.amountPkr ?? sale,
      importStatus: '',
      allocation: '',
      posting: '',
      payment: '',
      block: '',
      missing: [
        if (city.isEmpty) 'City',
        if (checkIn.isEmpty) 'Check-in',
        if (checkOut.isEmpty) 'Check-out',
      ],
      costVendorId: vendor,
      costVendor: kTestVendors[vendor] ?? '',
      costPkr: spent?.amountPkr ?? cost,
      costFx: spent == null ? costFx : spent.fx,
      costPricing: spent?.pricing,
      pricedAt: sold == null ? pricedAt : sold.fx,
      pricing: sold?.pricing,
      description: description,
    );
}

/// What a price comes to, by the paper that server and console are both
/// built after (the contract of 22 December): one unit in rupees to the
/// paisa first, then times the quantity. Written out here and not taken
/// from the console's own sums, so that the two have to agree.
class WorkedOut {
  WorkedOut._(this.price, this.rooms, this.nights, this.persons, this.qty,
      this.unitPkr, this.amountFx, this.amountPkr);
  final HotelPrice price;
  final int rooms, nights, persons, qty;
  final num unitPkr, amountFx, amountPkr;

  bool get foreign => price.currency != 'PKR';
  PostingFx? get fx => !foreign || amountFx <= 0
      ? null
      : (
          currency: price.currency,
          amount: _plain(amountFx),
          rate: price.roe,
        );

  /// The price as the console is sent it.
  HotelPricing get pricing => HotelPricing(
      basis: price.basis,
      rate: num.parse(price.rate),
      currency: price.currency,
      roe: foreign ? num.parse(price.roe) : 1,
      roeReason: price.roeReason,
      words: words);

  /// The sentence of the contract, written out by hand. A count that
  /// nobody stated is not in it.
  String get words {
    String some(int n, String what) => '$n $what${n == 1 ? '' : 's'}';
    String also(Iterable<String> said) =>
        said.isEmpty ? '' : ' (${said.join(', ')})';
    final c = price.currency;
    // 76.50, and 77.355 in full.
    final roe = !foreign
        ? ''
        : _round2(num.parse(price.roe)) == num.parse(price.roe)
            ? _comma(num.parse(price.roe))
            : price.roe;
    final sum = '$c ${_comma(amountFx)}'
        '${foreign ? ' at $roe = PKR ${_comma(amountPkr)}' : ''}';
    final rate = '$c ${_comma(num.parse(price.rate))}';
    final size = [
      if (nights > 0) some(nights, 'night'),
      if (rooms > 0) some(rooms, 'room'),
    ];
    return switch (price.basis) {
      HotelRateMode.perRoomNight => '$rate × ${some(rooms, 'room')} × '
          '${some(nights, 'night')} = $sum',
      HotelRateMode.perPerson => '$rate per person × '
          '${some(persons, 'person')} × ${some(nights, 'night')} = $sum'
          '${also([if (rooms > 0) some(rooms, 'room')])}',
      HotelRateMode.perPersonStay => '$rate per person for the stay × '
          '${some(persons, 'person')} = $sum${also(size.reversed)}',
      HotelRateMode.total => 'Total for the stay: $sum${also([
            if (size.isNotEmpty) size.join(' × '),
            if (persons > 0) some(persons, 'person'),
          ])}',
    };
  }

  static String _plain(num v) => v == v.roundToDouble()
      ? '${v.round()}'
      : v.toStringAsFixed(2);
  static String _comma(num v) => _plain(v)
      .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
}

/// To the paisa, as the server rounds.
num _round2(num n) => (n * 100).round() / 100;

WorkedOut workOut(HotelPrice price, Map<String, dynamic> fields) {
  final from = DateTime.tryParse('${fields['checkIn'] ?? ''}T00:00:00Z');
  final to = DateTime.tryParse('${fields['checkOut'] ?? ''}T00:00:00Z');
  int count(String key) => int.tryParse('${fields[key] ?? ''}') ?? 0;
  final nights = from == null || to == null || to.isBefore(from)
      ? 0
      : to.difference(from).inDays;
  final rooms = count('rooms'), persons = count('guests');
  final qty = switch (price.basis) {
    HotelRateMode.perRoomNight => rooms * nights,
    HotelRateMode.perPerson => persons * nights,
    HotelRateMode.perPersonStay => persons,
    HotelRateMode.total => 1,
  };
  final rate = num.parse(price.rate.replaceAll(',', ''));
  final unitPkr =
      _round2(rate * (price.currency == 'PKR' ? 1 : num.parse(price.roe)));
  return WorkedOut._(price, rooms, nights, persons, qty, unitPkr,
      _round2(rate * qty), _round2(qty * unitPkr));
}

/// What keeps a hotel price from being one, in the server's words.
List<String> waitingFor(HotelPrice price, Map<String, dynamic> fields) {
  final w = workOut(price, fields);
  final [from, to] = [
    for (final k in ['checkIn', 'checkOut'])
      DateTime.tryParse('${fields[k] ?? ''}'),
  ];
  final night = [HotelRateMode.perRoomNight, HotelRateMode.perPerson]
      .contains(price.basis);
  return [
    if (price.basis == HotelRateMode.perRoomNight && w.rooms == 0)
      'Rooms not stated — needed to price per room per night',
    if ([HotelRateMode.perPerson, HotelRateMode.perPersonStay]
            .contains(price.basis) &&
        w.persons == 0)
      'Guests not stated — needed to price per person',
    if (night && w.nights == 0)
      from == null || to == null
          ? 'Dates missing — needed to price per night'
          : to.isBefore(from)
              ? 'Check-out is before check-in — needed to price per night'
              : 'Same-day stay: 0 nights — price it as a total',
  ];
}

/// The columns of the hotel service, as the server names them.
const kHotelFields = [
  PostingField('name', 'Guest name', 'text', true),
  PostingField('hotel', 'Hotel', 'text', true),
  PostingField('city', 'City', 'text', false, need: true),
  PostingField('checkIn', 'Check-in', 'date', false, need: true),
  PostingField('checkOut', 'Check-out', 'date', false, need: true),
  PostingField('rooms', 'Rooms', 'int', false),
  PostingField('guests', 'Guests', 'int', false),
  PostingField('roomType', 'Room type', 'text', false),
  PostingField('confirmationNumber', 'Confirmation number', 'text', false),
  PostingField('agent', 'Agent', 'text', false),
  PostingField('salePkr', 'Sale amount (PKR)', 'money', false),
  PostingField('note', 'Note', 'text', false),
];

const kTestAccounts = {
  '': '',
  'AG1': 'Test Agent One',
  'AG2': 'Test Agent Two',
};
const kTestVendors = {'V1': 'Test Vendor One', 'V2': 'Test Vendor Two'};

/// The server, as far as these windows need it: it keeps what it is
/// sent, and a date sent back as it was shown changes nothing.
class FakePostingServer
    implements PricedPostingApi, AskingPostingApi, VisaTravelApi {
  FakePostingServer(this.rows);
  Map<String, PostingRow> rows;
  final calls = <String>[];

  /// The server of before 22 December: it reads today's parts alone and
  /// sends no working of a price.
  bool old = false;

  /// Today's Daily ROE.
  Map<String, String> roe = {'SAR': '77'};

  /// Every posting and every correction as it was asked for.
  final posts = <
      ({
    List<String> ids,
    PostingWorkings workings,
    Map<String, num> rates,
    Map<String, ({String vendorId, num costPkr})> costs,
    Map<String, PostingFx> rateFx,
    Map<String, PostingFx> costFx,
  })>[];
  final corrections = <
      ({
    String id,
    Map<String, String> fields,
    ({PostingFx? fx})? pricedAt,
    ({HotelPrice? price})? pricing,
    ({String vendorId, num costPkr})? cost,
    HotelPrice? costPrice,
    String roeReason,
  })>[];
  bool canPost = true, canImport = true, canSetDates = true;

  /// Only the CEO's login is sent true.
  bool canDelete = false, canFullImport = false;

  /// The services this login may open. The others are refused, and the
  /// refusal names these unless [silent].
  List<String> services = const ['visa', 'hotel'];
  bool silent = false;

  /// The sheet has a gender column, or one for how many travel.
  bool gender = false, passengers = false;

  /// How often the whole list was asked for, of which services, and what
  /// the next answers wait for or fail with.
  int boards = 0;
  final opened = <String>[];
  Completer<void>? holdBoard;
  String? failBoard;
  Map<String, Completer<void>> holdStuck = {};
  Map<String, List<StuckRow>> stuck = {}, manual = {};

  /// Why the next posting, or the next correction, is refused.
  String? blockPost, refuseEdit;

  /// The bookings a correction repeats: what the refusal says, and their
  /// ids. It is taken once a person said of each that it is another one;
  /// [told] is what was said with every correction.
  ({String words, List<String> ids})? twin;
  final told = <List<String>>[];
  List<String> _different = const [];

  /// What was said of the lines of a sheet, with the last import or check.
  Map<int, String> lines = const {};

  @override
  ServicePostingApi answered(
      {List<String> different = const [], Map<int, String> rows = const {}}) {
    _different = different;
    lines = rows;
    return this;
  }

  void _askAboutTwins() {
    final said = _different;
    _different = const [];
    told.add(said);
    if (twin case final t? when !t.ids.every(said.contains)) {
      throw PostingFailure.from(409, {
        'error': t.words,
        'twins': [for (final id in t.ids) {'id': id}],
      });
    }
  }

  /// What the checks still find wrong with the next row that is corrected.
  List<String> stillWrong = const [];

  /// The posting is done, and its answer never comes.
  bool loseAnswer = false;

  /// The next posting is refused as a whole with this.
  PostingFailure? breakPost;

  /// What the next save of an entry's details waits for, or breaks with.
  Completer<void>? holdSave;
  Object? breakSave;

  /// Why the travelling dates of a row are refused, and what the next
  /// Apply to all waits for or fails with.
  Map<String, String> refuseDates = {};
  Completer<void>? holdFill;
  String? failFill;

  /// The accounts, when a test needs others.
  List<PostingAgent> agents = const [
    PostingAgent('AG1', 'Test Agent One'),
    PostingAgent('AG2', 'Test Agent Two'),
  ];

  /// The rows of the other service, when a test opens one.
  List<PostingRow> hotels = const [];

  /// The sheets imported and the postings reversed so far.
  List<PostingBatch> batches = const [];
  List<PostingReversal> reversals = const [];

  /// Every sheet that was sent, with the service it was sent as, and what
  /// the next answer to one waits for.
  final sheets = <({String service, String source, bool stored})>[];
  Completer<void>? holdImport;

  /// What the next answer to Allocate, Set aside, Delete or Reverse waits
  /// for.
  Completer<void>? holdWork;

  /// Rows somebody posted or deleted in the meantime: Allocate and Set
  /// aside skip them.
  Set<String> skips = const {};

  @override
  Future<PostingBoard> board(String service) async {
    boards++;
    opened.add(service);
    if (!services.contains(service)) {
      throw PostingFailure.from(403, {
        'error': 'This service is not open to your login.',
        if (!silent) 'services': services,
      });
    }
    bool stay(PostingRow r) => r.fields.containsKey('checkIn');
    // Hotel stays stand with the other rows, and show under Hotel.
    final now = [
      for (final r in service == 'visa'
          ? rows.values.where((r) => !stay(r))
          : [...hotels, ...rows.values.where(stay)])
        _worded(r),
    ];
    final stays = service != 'visa' && now.any(stay);
    final hold = holdBoard, fail = failBoard;
    if (hold != null) await hold.future;
    if (fail != null) throw PostingFailure(fail);
    return PostingBoard(
      service: service,
      fields: stays ? kHotelFields : [
        const PostingField('name', 'Passenger name', 'text', true),
        const PostingField(
            'passportNumber', 'Passport number', 'passport', true),
        const PostingField('visaType', 'Visa type', 'text', true),
        if (gender) const PostingField('gender', 'Gender', 'gender', false),
        if (passengers)
          const PostingField('passengers', 'Passengers', 'int', false),
        const PostingField('travelDate', 'Travel date', 'date', false),
        const PostingField('returnDate', 'Return date', 'date', false),
        const PostingField('agent', 'Agent', 'text', false),
        const PostingField('salePkr', 'Sale amount (PKR)', 'money', false),
      ],
      template: stays
          ? const [
              ['Guest name', 'Hotel', 'Check-in', 'Check-out'],
              ['', '', '', '']
            ]
          : const [
              ['Passenger name', 'Passport number', 'Visa type', 'Travel date'],
              ['', '', '', '']
            ],
      rows: now,
      agents: agents,
      vendors: canPost
          ? [for (final v in kTestVendors.entries) PostingAgent(v.key, v.value)]
          : const [],
      batches: batches,
      reversals: reversals,
      services: services,
      canImport: canImport,
      canPost: canPost,
      canSetDates: canSetDates,
      canDelete: canDelete,
      canFullImport: canFullImport,
    );
  }

  /// Every row of the sheet is good.
  @override
  Future<ImportResult> import(String service, String source,
      List<List<String>> table,
      {required bool dryRun, Map<String, String> accounts = const {}}) async {
    sheets.add((service: service, source: source, stored: !dryRun));
    await holdImport?.future;
    return ImportResult(table.length - 1, table.length - 1, 0, 0, [
      for (final (i, r) in table.indexed)
        if (i > 0) PreviewRow(i + 1, {'name': r.first}, const [], '', ''),
    ]);
  }

  /// [r] with its badges as the real server words them, from what it
  /// holds now.
  PostingRow _worded(PostingRow r) {
    final pricing = old ? null : _holding(r.pricing, r.fields, r.salePkr);
    final why = [
      if (r.setAside)
        'Set aside'
      else if (r.failed)
        'Validation required'
      else if (!r.posted) ...[
        if (r.agentId.isEmpty) 'Agent not selected',
        if (r.unread['rooms'] case final said?)
          'Rooms "$said" is not a whole number',
        if (r.salePkr <= 0) 'Rate required',
        if (pricing != null) ...waitingFor(pricing.typed, r.fields),
      ],
    ];
    return PostingRow(
      id: r.id,
      line: r.line,
      fields: r.fields,
      errors: r.errors,
      postError: r.postError,
      notes: r.notes,
      history: r.history,
      unread: r.unread,
      missing: r.missing,
      state: r.state,
      agentId: r.agentId,
      agentName: r.agentName,
      importedAt: r.importedAt,
      importedBy: 'Test Visa Desk',
      source: r.source,
      postingRef: r.postingRef,
      invoice: r.invoice,
      postedBy: r.postedBy,
      postedAt: r.postedAt,
      paidPkr: r.paidPkr,
      invoiceTotalPkr: r.invoiceTotalPkr,
      importStatus: r.setAside
          ? 'Rejected'
          : r.failed
              ? 'Failed'
              : 'Imported',
      allocation: r.failed
          ? ''
          : r.agentId.isEmpty
              ? 'Not Allocated'
              : 'Allocated',
      posting: r.failed
          ? ''
          : r.posted
              ? 'Posted to Agent Account'
              : 'Not Posted to Agent Account',
      payment: r.posted ? 'Payment Pending' : '',
      block: why.join('. '),
      reasons: why,
      reversals: r.reversals,
      edits: r.edits,
      costVendorId: r.costVendorId,
      costVendor: r.costVendor,
      costPkr: r.costPkr,
      costBill: r.costBill,
      costFx: r.costFx,
      costPricing: old ? null : _holding(r.costPricing, r.fields, r.costPkr),
      linkCheck: r.linkCheck,
      travelDeparture: r.travelDeparture,
      travelReturn: r.travelReturn,
      travelReturned: r.travelReturned,
      description: r.description,
      pricedAt: r.pricedAt,
      pricing: pricing,
    );
  }

  /// A working is believed only while it still comes to the rupees beside
  /// it, with the rooms, nights and guests the row has now.
  static HotelPricing? _holding(
      HotelPricing? kept, Map<String, dynamic> fields, num pkr) {
    if (kept == null) return null;
    final now = workOut(kept.typed, fields);
    return (now.amountPkr - pkr).abs() < 0.005 ? now.pricing : null;
  }

  /// Why [p] cannot be taken at its rate of exchange; '' when it can. The
  /// rate a row was saved with is never asked about again.
  String _roeProblem(String currency, String rate, String reason,
      ({String currency, num roe})? kept) {
    final daily = num.tryParse(roe[currency] ?? '');
    final now = num.tryParse(rate) ?? 0;
    return currency == 'PKR' ||
            daily == null ||
            now == daily ||
            (kept?.currency == currency && kept?.roe == now) ||
            reason.trim().length >= 3
        ? ''
        : 'Say why the rate was changed: $currency $rate, '
            "today's Daily ROE is ${roe[currency]}.";
  }

  static ({String currency, num roe})? _keptRoe(
          HotelPricing? pricing, PostingFx? fx) =>
      pricing != null
          ? (currency: pricing.currency, roe: pricing.roe)
          : fx == null
              ? null
              : (currency: fx.currency, roe: num.tryParse(fx.rate) ?? 0);

  @override
  Future<PostingSummary> summary() async {
    final kept = [for (final r in rows.values) if (!r.setAside) r];
    int n(bool Function(PostingRow) f) => kept.where(f).length;
    final visa = PostingCount(
        total: kept.length,
        posted: n((r) => r.posted),
        unposted: n((r) => !r.posted),
        ready: n((r) => !r.posted && r.agentId.isNotEmpty && r.salePkr > 0),
        noAgent: n((r) => !r.posted && r.agentId.isEmpty),
        noRate: n((r) => !r.posted && r.salePkr <= 0));
    return PostingSummary(
        all: visa,
        services: {'visa': visa},
        labels: const {'visa': 'Visa', 'hotel': 'Hotel'});
  }

  @override
  Future<({List<StuckRow> stuck, List<StuckRow> manual})> stuckRows(
      String service) async {
    await holdStuck[service]?.future;
    return (stuck: stuck[service] ?? const [], manual: manual[service] ?? const []);
  }

  /// Why the manual check says no, and what its answer waits for.
  String? refuseResolve;
  Completer<void>? holdResolve;

  @override
  Future<ManualResolved> manualResolve(String id, String action,
      {String invoice = '', bool notOnInvoice = false, StuckLine? line}) async {
    calls.add('$action $id on $invoice'
        '${notOnInvoice ? ', not on it' : ''}'
        '${line == null ? '' : ', line ${line.line} ${line.title}'}');
    await holdResolve?.future;
    if (refuseResolve case final why?) throw PostingFailure(why);
    final r = [
      for (final list in [...stuck.values, ...manual.values])
        for (final x in list) if (x.id == id) x,
    ].first;
    void drop(Map<String, List<StuckRow>> from) => from.updateAll(
        (_, list) => [for (final x in list) if (x.id != id) x]);
    drop(stuck);
    drop(manual);
    return (
      name: r.name,
      agentName: r.agentName,
      invoice: r.invoice,
      amountPkr: line?.amountPkr ?? r.amountPkr,
      wasPkr: r.amountPkr,
    );
  }

  @override
  Future<int> reconcileStuck(List<String> ids) async {
    calls.add('put back ${ids.join(',')}');
    await holdResolve?.future;
    stuck.updateAll(
        (_, list) => [for (final x in list) if (!ids.contains(x.id)) x]);
    return ids.length;
  }

  /// Only what is empty is filled, as the rows are when it is asked.
  @override
  Future<DatesFilled> fillDates(List<String> ids,
      {required String departure, required String returnDate}) async {
    calls.add('fill ${ids.join(',')} $departure/$returnDate');
    await holdFill?.future;
    if (failFill case final why?) throw VisaTravelFailure(why);
    final saved = <VisaTraveller>[], kept = <VisaTraveller>[];
    final failed = <({String id, String name, String reason})>[];
    for (final id in ids) {
      final r = rows[id]!;
      if (refuseDates[id] case final why?) {
        failed.add((id: id, name: r.text('name'), reason: why));
        continue;
      }
      final had = r.shown('travelDate').isNotEmpty &&
          r.shown('returnDate').isNotEmpty;
      rows[id] = r.saved(dates: (
        departure: r.shown('travelDate').isEmpty
            ? departure : r.shown('travelDate'),
        returnDate: r.shown('returnDate').isEmpty
            ? returnDate : r.shown('returnDate'),
      ));
      (had ? kept : saved).add(VisaTraveller.fromMap({
        'id': id,
        'departure': rows[id]!.shown('travelDate'),
        'return': rows[id]!.shown('returnDate'),
      }));
    }
    return (saved: saved, kept: kept, failed: failed);
  }

  void _dates(String id, String? dep, String? ret, TravelSeen? seen) {
    final r = rows[id]!;
    rows[id] = r.saved(dates: (
      departure: dep == null || dep == seen?.departure
          ? r.shown('travelDate') : dep,
      returnDate: ret == null || ret == seen?.returnDate
          ? r.shown('returnDate') : ret,
    ));
  }

  Map<String, dynamic> _stored(Map<String, String> fields) => {
        for (final e in fields.entries)
          if (e.key != 'travelDate' && e.key != 'returnDate')
            e.key: e.key == 'salePkr' ? _money(e.value) : e.value,
      };

  /// An amount as the server reads it: "PKR 52,000" is 52000, and an
  /// empty box is none.
  static num _money(String typed) {
    final n = typed.replaceAll(
        RegExp(r'(rs\.?|pkr|,|\s)', caseSensitive: false), '');
    return n.isEmpty ? 0 : num.parse(n);
  }

  static String _seen(TravelSeen? s) =>
      s == null ? '' : ' seen=${s.departure}/${s.returnDate}';

  @override
  Future<List<String>> update(String id, Map<String, String> fields,
          {TravelSeen? travelSeen,
          ({PostingFx? fx})? pricedAt,
          String? description}) =>
      updatePriced(id, fields,
          travelSeen: travelSeen,
          pricedAt: pricedAt,
          description: description);

  @override
  Future<List<String>> updatePriced(String id, Map<String, String> fields,
      {TravelSeen? travelSeen,
      ({PostingFx? fx})? pricedAt,
      String? description,
      ({HotelPrice? price})? pricing,
      String roeReason = ''}) async {
    corrections.add((
      id: id,
      fields: fields,
      pricedAt: pricedAt,
      pricing: pricing,
      cost: null,
      costPrice: null,
      roeReason: roeReason,
    ));
    calls.add('update $id $fields${_seen(travelSeen)}'
        '${pricedAt == null ? '' : ' price=${switch (pricedAt.fx) {
            final fx? => '${fx.currency} ${fx.amount} at ${fx.rate}',
            _ => 'none',
          }}'}'
        '${description == null ? '' : ' description="$description"'}');
    await holdSave?.future;
    if (breakSave case final broken?) throw broken;
    _askAboutTwins();
    final was = rows[id]!, price = old ? null : pricing?.price;
    final fx = pricedAt?.fx;
    if (!old && price != null || fx != null && !old) {
      final why = _roeProblem(
          price?.currency ?? fx!.currency,
          price?.roe ?? fx!.rate,
          price?.roeReason ?? roeReason,
          _keptRoe(was.pricing, was.pricedAt));
      if (why.isNotEmpty) {
        throw const PostingFailure('Say why the rate was changed.');
      }
    }
    final now = {...was.fields, ..._stored(fields)};
    // With a price the rupees beside it are not read: they follow from it
    // and the rooms, nights and guests the row has now.
    final sum = price == null ? null : workOut(price, now);
    if (sum != null) now['salePkr'] = sum.amountPkr;
    // Checked again, so one that was set aside is taken back in.
    final wrong = stillWrong;
    rows[id] = was.saved(
        fields: now,
        state: wrong.isEmpty ? 'imported' : 'failed',
        errors: wrong,
        pricedAt: sum == null ? pricedAt : (fx: sum.fx),
        description: description,
        pricing: (
          sum: sum?.pricing ??
              (!old && pricing != null && pricing.price == null
                  ? null
                  : _holding(was.pricing, now, (now['salePkr'] as num?) ?? 0))
        ),
        costPricing: (sum: _holding(was.costPricing, now, was.costPkr)));
    _dates(id, fields['travelDate'], fields['returnDate'], travelSeen);
    return wrong;
  }

  @override
  Future<({int done, int skipped})> allocate(List<String> ids, String agentId,
      {bool reject = false}) async {
    calls.add('allocate ${ids.join(',')} $agentId');
    await holdWork?.future;
    final done = [for (final id in ids) if (!skips.contains(id)) id];
    for (final id in done) {
      rows[id] =
          rows[id]!.saved(agentId: agentId, agentName: kTestAccounts[agentId]);
    }
    return (done: done.length, skipped: ids.length - done.length);
  }

  /// A posted row stays; the others go.
  @override
  Future<({int done, int skipped, int posted})> delete(
      List<String> ids) async {
    calls.add('delete ${ids.join(',')}');
    await holdWork?.future;
    final kept = ids.where((id) => rows[id]?.posted ?? false).length;
    rows.removeWhere((id, r) => ids.contains(id) && !r.posted);
    return (done: ids.length - kept, skipped: kept, posted: kept);
  }

  /// Every row of the invoice is back with its account, not posted.
  @override
  Future<int> reverse(String invoice, String reason) async {
    calls.add('reverse $invoice $reason');
    await holdWork?.future;
    final on = [for (final r in rows.values) if (r.invoice == invoice) r.id];
    for (final id in on) {
      rows[id] = rows[id]!.saved(invoice: '');
    }
    return on.length;
  }

  @override
  Future<PostingOutcome> post(List<String> ids,
          {String agentId = '',
          Map<String, num> rates = const {},
          Map<String, ({String vendorId, num costPkr})> costs = const {},
          Map<String, PostingFx> rateFx = const {},
          Map<String, PostingFx> costFx = const {},
          String departure = '',
          String returnDate = '',
          List<String> datesOver = const [],
          String description = ''}) =>
      postPriced(ids, const PostingWorkings(),
          agentId: agentId,
          rates: rates,
          costs: costs,
          rateFx: rateFx,
          costFx: costFx,
          departure: departure,
          returnDate: returnDate,
          datesOver: datesOver,
          description: description);

  static const _oneRupee = 1;
  static String _comma(num v) => WorkedOut._comma(v);

  /// Why the price of one row is not posted as it was sent, and what is
  /// posted when it is.
  ({String why, num pkr, PostingFx? fx, HotelPricing? pricing}) _side(
      PostingRow r, HotelPrice? typed, num? sent, PostingFx? fx,
      Map<String, String> reasons,
      {required num stored,
      required PostingFx? storedFx,
      required HotelPricing? storedPricing}) {
    ({String why, num pkr, PostingFx? fx, HotelPricing? pricing}) no(
            String why) =>
        (why: why, pkr: 0, fx: null, pricing: null);
    // Nothing sent: what is stored on the row.
    final price = old
        ? null
        : typed ??
            (sent == null
                ? _holding(storedPricing, r.fields, stored)?.typed
                : null);
    if (price != null) {
      final waits = waitingFor(price, r.fields);
      if (waits.isNotEmpty) return no(waits.join('. '));
      final sum = workOut(price, r.fields);
      if (sent != null && (sent - sum.amountPkr).abs() > _oneRupee) {
        return no('Working does not add up: ${price.currency} '
            '${_comma(num.parse(price.rate))} at ${price.roe} is '
            'PKR ${_comma(sum.unitPkr)}, not PKR ${_comma(sent)}. Open the '
            'row again.');
      }
      final roe = _roeProblem(
          price.currency,
          price.roe,
          reasons['${price.currency}|${price.roe}'] ?? price.roeReason,
          _keptRoe(storedPricing, storedFx));
      if (roe.isNotEmpty) return no(roe);
      return (
        why: '',
        pkr: sum.amountPkr,
        fx: sum.fx,
        pricing: sum.pricing
      );
    }
    final pkr = sent ?? stored;
    final note = sent == null ? storedFx : fx;
    if (note != null && !old) {
      final comes = num.parse(note.amount.replaceAll(',', '')) *
          num.parse(note.rate);
      if ((comes - pkr).abs() > _oneRupee) {
        return no('Working does not add up: ${note.currency} ${note.amount} '
            'at ${note.rate} is PKR ${_comma(comes)}, not PKR '
            '${_comma(pkr)}. Open the row again.');
      }
      final roe = _roeProblem(note.currency, note.rate,
          reasons['${note.currency}|${note.rate}'] ?? '',
          _keptRoe(storedPricing, storedFx));
      if (roe.isNotEmpty) return no(roe);
    }
    return (why: '', pkr: pkr, fx: note, pricing: null);
  }

  @override
  Future<PostingOutcome> postPriced(List<String> ids, PostingWorkings workings,
      {String agentId = '',
      Map<String, num> rates = const {},
      Map<String, ({String vendorId, num costPkr})> costs = const {},
      Map<String, PostingFx> rateFx = const {},
      Map<String, PostingFx> costFx = const {},
      String departure = '',
      String returnDate = '',
      List<String> datesOver = const [],
      String description = ''}) async {
    posts.add((
      ids: ids,
      workings: workings,
      rates: rates,
      costs: costs,
      rateFx: rateFx,
      costFx: costFx,
    ));
    calls.add('post ${ids.join(',')} $agentId rates=$rates'
        '${departure.isEmpty && returnDate.isEmpty && datesOver.isEmpty
            ? '' : ' dates=$departure/$returnDate'}'
        '${datesOver.isEmpty ? '' : ' on every one: ${datesOver.join(' and ')}'}'
        '${description.isEmpty ? '' : ' description="$description"'}');
    if (breakPost case final broken?) throw broken;
    // A row it no longer has (deleted meanwhile) is in none of its lists.
    ids = [for (final id in ids) if (rows.containsKey(id)) id];
    if (ids.isEmpty) return const PostingOutcome(postings: [], already: 0);
    final first = rows[ids.first]!;
    if (first.posted) {
      return PostingOutcome(postings: const [], already: ids.length);
    }
    final why = blockPost ??
        (first.setAside
            ? 'Set aside'
            : (rates[ids.first] ?? first.salePkr) <= 0
                ? 'Rate required'
                : null);
    if (why != null) {
      return PostingOutcome(
          postings: const [], already: 0, blocked: [(name: 'x', reason: why)]);
    }
    final refused = <({String name, String reason})>[];
    final blocked = <({String name, String reason})>[];
    var posted = 0;
    num total = 0, spent = 0;
    for (final id in ids) {
      final r = rows[id]!;
      final sale = _side(r, workings.rates[id], rates[id], rateFx[id],
          workings.roeReasons,
          stored: r.salePkr, storedFx: r.pricedAt, storedPricing: r.pricing);
      final cost = _side(r, workings.costs[id], costs[id]?.costPkr, costFx[id],
          workings.roeReasons,
          stored: r.costPkr, storedFx: r.costFx, storedPricing: r.costPricing);
      final held = [sale.why, cost.why].where((x) => x.isNotEmpty);
      if (held.isNotEmpty) {
        blocked.add((name: r.text('name'), reason: held.first));
        continue;
      }
      posted++;
      total += sale.pkr;
      spent += cost.pkr;
      // A date fills what is empty, unless it goes on every one.
      String of(String key, String box, String had) =>
          datesOver.contains(key) || had.isEmpty ? box : had;
      final now = (
        departure: of('departure', departure, r.shown('travelDate')),
        returnDate: of('return', returnDate, r.shown('returnDate')),
      );
      final why = refuseDates[id];
      if (why != null) refused.add((name: r.text('name'), reason: why));
      final vendor = costs[id]?.vendorId ?? r.costVendorId;
      // A whole amount sent back as it was is no new price of the cost.
      final sameCost = r.costPricing == null &&
          cost.pricing?.basis == HotelRateMode.total &&
          vendor == r.costVendorId &&
          cost.pkr == r.costPkr &&
          cost.fx == r.costFx;
      rows[id] = r.saved(
          fields: {'salePkr': sale.pkr},
          pricedAt: (fx: sale.fx),
          pricing: (sum: sale.pricing),
          cost: (
            vendorId: vendor,
            vendor: kTestVendors[vendor] ?? '',
            pkr: cost.pkr,
            fx: cost.fx,
          ),
          costPricing: (sum: sameCost ? null : cost.pricing),
          invoice: 'MF-INV-7',
          agentId: agentId,
          agentName: kTestAccounts[agentId],
          dates: why == null ? now : null);
    }
    if (loseAnswer) {
      throw const PostingFailure('Could not reach the server.',
          unanswered: true);
    }
    return PostingOutcome(postings: [
      if (posted > 0)
        PostingDone('MF-PST-7', 'MF-INV-7', kTestAccounts[agentId]!, posted,
            total, costPkr: spent, datesRefused: refused),
    ], already: 0, blocked: blocked);
  }

  /// The vendor bill of an entry has the first cost number of its
  /// invoice; one raised again on that invoice takes the second.
  @override
  Future<PostedEdit> editPosted(String id,
          {required String agentId,
          required Map<String, String> fields,
          ({String vendorId, num costPkr})? cost,
          PostingFx? costFx,
          bool clearCost = false,
          String reason = '',
          TravelSeen? travelSeen}) =>
      editPostedPriced(id,
          agentId: agentId,
          fields: fields,
          cost: cost,
          costFx: costFx,
          clearCost: clearCost,
          reason: reason,
          travelSeen: travelSeen);

  @override
  Future<PostedEdit> editPostedPriced(String id,
      {required String agentId,
      required Map<String, String> fields,
      ({String vendorId, num costPkr})? cost,
      PostingFx? costFx,
      bool clearCost = false,
      String reason = '',
      TravelSeen? travelSeen,
      HotelPrice? price,
      HotelPrice? costPrice,
      String roeReason = ''}) async {
    corrections.add((
      id: id,
      fields: fields,
      pricedAt: null,
      pricing: price == null ? null : (price: price),
      cost: cost,
      costPrice: costPrice,
      roeReason: roeReason,
    ));
    calls.add('editPosted $id agent=$agentId $fields'
        '${cost == null ? '' : ' cost=${cost.vendorId}/${cost.costPkr}'}'
        '${costFx == null ? '' : ' at ${costFx.currency} ${costFx.amount} '
            'x ${costFx.rate}'}'
        '${clearCost ? ' cost off' : ''}'
        '${reason.isEmpty ? '' : ' reason=$reason'}${_seen(travelSeen)}');
    if (refuseEdit case final why?) throw PostingFailure(why);
    _askAboutTwins();
    final was = rows[id]!;
    final moved = agentId.isNotEmpty && agentId != was.agentId;
    final changed = cost != null || clearCost;
    if (!old) {
      for (final (p, kept) in [
        (price, _keptRoe(was.pricing, was.pricedAt)),
        (costPrice, _keptRoe(was.costPricing, was.costFx)),
      ]) {
        if (p == null) continue;
        final said = p.roeReason.isEmpty ? roeReason : p.roeReason;
        if (_roeProblem(p.currency, p.roe, said, kept).isNotEmpty) {
          throw const PostingFailure('Say why the rate was changed.');
        }
      }
    }
    final now = {...was.fields, ..._stored(fields)};
    final sum = old || price == null ? null : workOut(price, now);
    final spent = old || costPrice == null || cost == null
        ? null
        : workOut(costPrice, now);
    if (sum != null) now['salePkr'] = sum.amountPkr;
    rows[id] = was.saved(
        fields: now,
        pricedAt: sum == null ? null : (fx: sum.fx),
        pricing: (
          sum: sum?.pricing ??
              _holding(was.pricing, now, (now['salePkr'] as num?) ?? 0)
        ),
        costPricing: (
          sum: spent?.pricing ??
              (changed ? null : _holding(was.costPricing, now, was.costPkr))
        ),
        agentId: moved ? agentId : null,
        agentName: moved ? kTestAccounts[agentId] : null,
        invoice: moved ? 'MF-INV-9' : null,
        cost: !changed
            ? null
            : (
                vendorId: cost?.vendorId ?? '',
                vendor: kTestVendors[cost?.vendorId] ?? '',
                pkr: spent?.amountPkr ?? cost?.costPkr ?? 0,
                fx: spent == null ? costFx : spent.fx,
              ));
    _dates(id, fields['travelDate'], fields['returnDate'], travelSeen);
    final r = rows[id]!;
    final raised = r.costPkr > 0 && (changed || moved);
    return (
      invoice: r.invoice,
      agentName: r.agentName,
      amountPkr: r.salePkr,
      moved: moved,
      bill: raised ? '${r.invoice}-COST-${moved ? 1 : 2}' : '',
      billPkr: raised ? r.costPkr : 0,
      vendorName: raised ? r.costVendor : '',
      voidedBill: was.costPkr > 0 && (changed || moved)
          ? '${was.invoice}-COST-1' : '',
    );
  }

  @override
  Future<VisaTraveller> setDates(String id,
      {required String departure,
      required String returnDate,
      TravelSeen? seen,
      String reason = ''}) async {
    calls.add('dates $id $departure/$returnDate'
        '${reason.isEmpty ? '' : ' reason=$reason'}${_seen(seen)}');
    if (refuseDates[id] case final why?) throw VisaTravelFailure(why);
    _dates(id, departure, returnDate, seen);
    return VisaTraveller.fromMap({
      'id': id,
      'departure': rows[id]!.shown('travelDate'),
      'return': rows[id]!.shown('returnDate'),
    });
  }

  /// Travel tracking has a visa without dates too.
  bool trackUndated = false;

  /// Travel tracking for a login that may post: dates, no return.
  @override
  Future<VisaTravelReport> report() async => VisaTravelReport(
        rows: [
          if (trackUndated)
            VisaTraveller.fromMap(const {
              'id': 'r2', 'posted': true, 'ref': 'MF-PST-1',
              'invoice': 'MF-INV-1', 'postedAt': '2026-12-20T09:00:00Z',
              'postedBy': 'Test Accounts', 'agentId': 'AG1',
              'agentName': 'Test Agent One', 'name': 'Test Traveller Two',
              'passportNumber': 'ZZ0000002', 'visaType': 'Umrah',
              'status': 'none', 'statusLabel': 'No Travel Dates',
            }),
          VisaTraveller.fromMap(const {
            'id': 'r1', 'posted': true, 'ref': 'MF-PST-1',
            'invoice': 'MF-INV-1', 'postedAt': '2026-12-20T09:00:00Z',
            'postedBy': 'Test Accounts', 'agentId': 'AG1',
            'agentName': 'Test Agent One', 'name': 'Test Traveller One',
            'passportNumber': 'ZZ0000001', 'visaType': 'Umrah',
            'departure': '2027-01-10', 'return': '2027-01-25',
            'plannedDays': 15, 'remainingDays': 35,
            'remaining': '35 Days Remaining', 'status': 'upcoming',
            'statusLabel': 'Upcoming', 'updatedAt': '2026-12-21T09:00:00Z',
            'updatedBy': 'Test Visa Desk',
            'history': [
              {
                'text': 'Travel dates entered: 10 Jan 2027 to 25 Jan 2027',
                'byName': 'Test Visa Desk', 'at': '2026-12-21T09:00:00Z',
              },
            ],
          }),
        ],
        today: '2026-12-21',
        generatedAt: '2026-12-21T09:00:00Z',
        canEdit: false,
        canSetDates: true,
        canSeePosting: true,
      );

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

/// Daily ROE Management as the windows read it: [daily] is today's rate
/// of each currency; one that is not in it has none.
class FakeFxApi extends FxApi {
  FakeFxApi([this.daily = const {'SAR': '77'}]);
  Map<String, String> daily;

  /// The rates cannot be read.
  bool down = false;

  /// What the answers wait for.
  Completer<void>? hold;

  @override
  Future<FxStamp> rate(String currency, {String date = ''}) async {
    await hold?.future;
    if (down) throw const FxFailure('Could not reach the server. Try again.');
    final rate = daily[currency];
    return FxStamp(
        currency: currency,
        rate: rate ?? '',
        source: rate == null ? '' : 'daily',
        rateDate: rate == null ? '' : '2026-12-22',
        missing: rate == null);
  }
}
