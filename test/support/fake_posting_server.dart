// A Posting Center server for widget tests: it keeps what it is sent and
// follows the one rule the windows rely on, that a date sent back as it
// was shown is no change. Every name, passport and account is made up.
import 'dart:async';

import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/visa_travel.dart';

/// A visa as the server sends it. [dates]: typed at posting, so tracking
/// has them and the row's own fields do not.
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
        bool aside = false,
        PostingFx? pricedAt,
        String description = '',
        num cost = 0,
        PostingFx? costFx,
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
        'salePkr': sale,
      },
      errors: const [],
      state: aside ? 'rejected' : 'imported',
      agentId: back ? '' : agent,
      agentName: back ? '' : agentName ?? kTestAccounts[agent]!,
      importedAt: '2026-12-20T08:00:00Z',
      source: 'visas.xlsx',
      postingRef: back ? '' : 'MF-PST-1',
      invoice: back ? '' : invoice,
      postedBy: back ? '' : 'Test Accounts',
      postedAt: back ? '' : '2026-12-20T09:00:00Z',
      paidPkr: 0,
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
      costVendorId: cost > 0 ? 'V1' : '',
      costVendor: cost > 0 ? 'Test Vendor One' : '',
      costPkr: cost,
      costFx: costFx,
      linkCheck: linkCheck,
      pricedAt: pricedAt,
      description: description,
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
            ]
          : const [],
    );

const kTestAccounts = {
  '': '',
  'AG1': 'Test Agent One',
  'AG2': 'Test Agent Two',
};
const kTestVendors = {'V1': 'Test Vendor One', 'V2': 'Test Vendor Two'};

/// The server, as far as these windows need it: it keeps what it is
/// sent, and a date sent back as it was shown changes nothing.
class FakePostingServer implements ServicePostingApi, VisaTravelApi {
  FakePostingServer(this.rows);
  Map<String, PostingRow> rows;
  final calls = <String>[];
  bool canPost = true, canImport = true, canSetDates = true;

  /// The sheet has a gender column.
  bool gender = false;

  /// How often the whole list was asked for, and what the next answers
  /// wait for or fail with.
  int boards = 0;
  Completer<void>? holdBoard;
  String? failBoard;
  Map<String, Completer<void>> holdStuck = {};
  Map<String, List<StuckRow>> stuck = {}, manual = {};

  /// Why the next posting, or the next correction, is refused.
  String? blockPost, refuseEdit;

  /// The posting is done, and its answer never comes.
  bool loseAnswer = false;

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

  @override
  Future<PostingBoard> board(String service) async {
    boards++;
    final now = [
      for (final r in service == 'visa' ? rows.values : hotels) _worded(r),
    ];
    final hold = holdBoard, fail = failBoard;
    if (hold != null) await hold.future;
    if (fail != null) throw PostingFailure(fail);
    return PostingBoard(
      service: service,
      fields: [
        const PostingField('name', 'Passenger name', 'text', true),
        const PostingField(
            'passportNumber', 'Passport number', 'passport', true),
        const PostingField('visaType', 'Visa type', 'text', true),
        if (gender) const PostingField('gender', 'Gender', 'gender', false),
        const PostingField('travelDate', 'Travel date', 'date', false),
        const PostingField('returnDate', 'Return date', 'date', false),
        const PostingField('agent', 'Agent', 'text', false),
        const PostingField('salePkr', 'Sale amount (PKR)', 'money', false),
      ],
      template: const [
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
      services: const ['visa', 'hotel'],
      canImport: canImport,
      canPost: canPost,
      canSetDates: canSetDates,
    );
  }

  /// [r] with its badges as the real server words them, from what it
  /// holds now.
  static PostingRow _worded(PostingRow r) {
    final why = [
      if (r.setAside)
        'Set aside'
      else if (!r.posted) ...[
        if (r.agentId.isEmpty) 'Agent not selected',
        if (r.salePkr <= 0) 'Rate required',
      ],
    ];
    return PostingRow(
      id: r.id,
      line: r.line,
      fields: r.fields,
      errors: r.errors,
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
      importStatus: r.setAside ? 'Rejected' : 'Imported',
      allocation: r.setAside
          ? ''
          : r.agentId.isEmpty
              ? 'Not Allocated'
              : 'Allocated',
      posting: r.setAside
          ? ''
          : r.posted
              ? 'Posted to Agent Account'
              : 'Not Posted to Agent Account',
      payment: r.posted ? 'Payment Pending' : '',
      block: why.join('. '),
      reasons: why,
      reversals: r.reversals,
      costVendorId: r.costVendorId,
      costVendor: r.costVendor,
      costPkr: r.costPkr,
      costFx: r.costFx,
      linkCheck: r.linkCheck,
      travelDeparture: r.travelDeparture,
      travelReturn: r.travelReturn,
      travelReturned: r.travelReturned,
      description: r.description,
      pricedAt: r.pricedAt,
    );
  }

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
      String? description}) async {
    calls.add('update $id $fields${_seen(travelSeen)}'
        '${pricedAt == null ? '' : ' price=${switch (pricedAt.fx) {
            final fx? => '${fx.currency} ${fx.amount} at ${fx.rate}',
            _ => 'none',
          }}'}'
        '${description == null ? '' : ' description="$description"'}');
    await holdSave?.future;
    if (breakSave case final broken?) throw broken;
    // Checked again, so one that was set aside is taken back in.
    rows[id] = rows[id]!.saved(
        fields: _stored(fields),
        state: 'imported',
        pricedAt: pricedAt,
        description: description);
    _dates(id, fields['travelDate'], fields['returnDate'], travelSeen);
    return const [];
  }

  @override
  Future<({int done, int skipped})> allocate(List<String> ids, String agentId,
      {bool reject = false}) async {
    calls.add('allocate ${ids.join(',')} $agentId');
    for (final id in ids) {
      rows[id] =
          rows[id]!.saved(agentId: agentId, agentName: kTestAccounts[agentId]);
    }
    return (done: ids.length, skipped: 0);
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
      String description = ''}) async {
    calls.add('post ${ids.join(',')} $agentId rates=$rates'
        '${departure.isEmpty && returnDate.isEmpty && datesOver.isEmpty
            ? '' : ' dates=$departure/$returnDate'}'
        '${datesOver.isEmpty ? '' : ' on every one: ${datesOver.join(' and ')}'}'
        '${description.isEmpty ? '' : ' description="$description"'}');
    final first = rows[ids.first]!;
    if (first.posted) {
      return PostingOutcome(postings: const [], already: ids.length);
    }
    final why = blockPost ??
        (first.setAside
            ? 'Set aside'
            : first.salePkr <= 0
                ? 'Rate required'
                : null);
    if (why != null) {
      return PostingOutcome(
          postings: const [], already: 0, blocked: [(name: 'x', reason: why)]);
    }
    final refused = <({String name, String reason})>[];
    for (final id in ids) {
      final r = rows[id]!;
      // A date fills what is empty, unless it goes on every one.
      String of(String key, String box, String had) =>
          datesOver.contains(key) || had.isEmpty ? box : had;
      final now = (
        departure: of('departure', departure, r.shown('travelDate')),
        returnDate: of('return', returnDate, r.shown('returnDate')),
      );
      final why = refuseDates[id];
      if (why != null) refused.add((name: r.text('name'), reason: why));
      rows[id] = r.saved(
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
      PostingDone('MF-PST-7', 'MF-INV-7', kTestAccounts[agentId]!, ids.length,
          first.salePkr, costPkr: first.costPkr, datesRefused: refused),
    ], already: 0);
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
      TravelSeen? travelSeen}) async {
    calls.add('editPosted $id agent=$agentId $fields'
        '${cost == null ? '' : ' cost=${cost.vendorId}/${cost.costPkr}'}'
        '${costFx == null ? '' : ' at ${costFx.currency} ${costFx.amount} '
            'x ${costFx.rate}'}'
        '${clearCost ? ' cost off' : ''}'
        '${reason.isEmpty ? '' : ' reason=$reason'}${_seen(travelSeen)}');
    if (refuseEdit case final why?) throw PostingFailure(why);
    final was = rows[id]!;
    final moved = agentId.isNotEmpty && agentId != was.agentId;
    final changed = cost != null || clearCost;
    rows[id] = was.saved(
        fields: _stored(fields),
        agentId: moved ? agentId : null,
        agentName: moved ? kTestAccounts[agentId] : null,
        invoice: moved ? 'MF-INV-9' : null,
        cost: !changed
            ? null
            : (
                vendorId: cost?.vendorId ?? '',
                vendor: kTestVendors[cost?.vendorId] ?? '',
                pkr: cost?.costPkr ?? 0,
                fx: costFx,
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
