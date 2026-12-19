/// Accounts' "Costs and vendors" for one invoice: pick the vendor,
/// enter the actual cost, post it to the vendor's ledger; reverse a
/// wrong line. Accounts and the CEO only.
library;

import '../../data/booking_costs.dart';
import '../../data/models/booking_crm.dart';
import 'booking_cost_providers.dart';
import 'booking_providers.dart';
import 'widgets/vendor_field.dart' show vendorServiceOf;
import 'widgets/profit_gate.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/invoice_costs.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import '../../data/fx_api.dart';
import '../../data/models/permissions.dart';
import 'admin_finance.dart' show showPartyDialog;
import 'admin_providers.dart';
import 'cost_entry_steps.dart';
import 'widgets/fx_convert.dart';
import 'invoice_posting_queue.dart' show canPostLedger;
import 'traveller_invoice.dart' show bookingInvoiceLines;
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';
import 'widgets/search_picker.dart';

/// Who may allocate costs: a login that can post to the ledger and has
/// been given costing (the CEO always).
bool canAllocateCosts(StaffMember? me) =>
    canPostLedger(me) &&
    (me!.department == Department.superAdmin ||
        (me.costAccess['custom'] != true &&
            staffCan(me, 'accounts.costing')) ||
        me.costAccess['post'] == true);

class CostPostRefused implements Exception {
  const CostPostRefused(this.message);
  final String message;
}

abstract interface class InvoiceCostWriter {
  /// Posts [txn] once. Refused when its reference is already in the
  /// ledger.
  Future<void> post(FinTxn txn, {required String logAs});
}

class FirestoreInvoiceCostWriter implements InvoiceCostWriter {
  FirestoreInvoiceCostWriter(this._db, this._me);
  final FirebaseFirestore _db;
  final StaffMember? _me;

  @override
  Future<void> post(FinTxn txn, {required String logAs}) async {
    await seedDefaultAccounts();
    final ref = _db.collection('finTxns').doc(costDocId(txn.refNo));
    final refused = await _db.runTransaction<String?>((tx) async {
      if ((await tx.get(ref)).exists) {
        return '${txn.refNo} is already in the ledger. Nothing was posted '
            'again.';
      }
      tx.set(ref, {
        ...txn.toMap()..['attachmentData'] = null,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      });
      tx.set(
        _db.collection('activity').doc(),
        ActivityEntry(
          byEmail: _me?.email ?? '',
          dept: _me?.department.id ?? '',
          action: 'finance',
          summary: logAs,
        ).toMap(),
      );
      return null;
    });
    if (refused != null) throw CostPostRefused(refused);
  }
}

final invoiceCostWriterProvider = Provider<InvoiceCostWriter>(
  (ref) => FirestoreInvoiceCostWriter(
    FirebaseFirestore.instance,
    ref.watch(staffSelfProvider).value,
  ),
);

/// A cost already worked out elsewhere (Operations' entry on the
/// quotation), offered in the form for Accounts to check and post.
typedef CostPrefill = ({
  String vendorId,
  String service,
  String currency,
  num amount,
  double rate,
  String note,

  /// The quotation line the cost was entered for ('' = none), used to
  /// find the matching line of the invoice.
  String lineTitle,
});

/// The line of [invoice] that service [c] of booking [b] was invoiced
/// as, or null when it cannot be told. A booking made from its invoice
/// names its services after the lines (inv1, inv2…). An invoice raised
/// from the booking carries each service's own wording: the line that
/// reads as [c], and as no other service of the booking, is its line.
int? invoiceLineOfService(
    InvoiceDoc invoice, ConfirmedBooking b, BookingComponent c) {
  final m = RegExp(r'^inv(\d+)$').firstMatch(c.id);
  if (m != null) {
    final i = int.parse(m.group(1)!) - 1;
    return i >= 0 && i < invoice.items.length ? i : null;
  }
  Set<String> titles(Iterable<BookingComponent> cs) => {
        for (final l in bookingInvoiceLines(b.copyWith(components: [...cs])))
          l.title,
      };
  final own = titles([c]);
  final others = titles([
    for (final x in b.components)
      if (x.id != c.id) x,
  ]);
  for (var i = 0; i < invoice.items.length; i++) {
    final t = invoice.items[i].title;
    if (own.contains(t) && !others.contains(t)) return i;
  }
  return null;
}

/// The first service of booking [b] whose cost is not yet a bill on
/// [invoice], or null: the one Costs and vendors offers when it is
/// opened on an invoice raised from the booking. A service has its bill
/// when the booking's costing lays one over it ([costs] links), or when
/// its own line of the invoice already has a cost entry that is not
/// reversed, posted or waiting for a finance approver. Entries posted on
/// no line that the costing could not place (older ones, or one waiting
/// for approval) may be any service's: as many services are passed
/// over, in booking order, as before. "A cost not listed above" is no
/// service's and passes over none.
BookingComponent? firstUnbilledService(InvoiceDoc invoice, ConfirmedBooking b,
    BookingCosts costs, List<FinTxn> txns) {
  final standing = [
    for (final l in invoiceCostLines(invoice.number, txns))
      if (!l.reversed) l,
  ];
  final billedLines = {
    for (final l in standing)
      if (costLineIndexOf(l.bill.description) case final int i) i,
  };
  final placed = {for (final l in costs.links.values) l.refNo};
  final loose = standing
      .where((l) =>
          costLineIndexOf(l.bill.description) == null &&
          !costNotListed(l.bill.description) &&
          !placed.contains(l.bill.refNo))
      .length;
  final open = [
    for (final c in b.components)
      // A cost that is already a vendor bill (linked, posted with the
      // invoice, or waiting for approval on its line) is never offered
      // for posting again.
      if ((costs.components[c.id] ?? 0) > 0 &&
          !costs.links.containsKey(c.id) &&
          !billedLines.contains(invoiceLineOfService(invoice, b, c)))
        c,
  ];
  return loose < open.length ? open[loose] : null;
}

/// The profit of the invoice once [addPkr] more cost is posted: its
/// sale (without tax) less the cost that counts now and [addPkr]. A
/// cost being corrected ([replacing]) is taken back out first, as its
/// reversal does, when it counts today.
num profitAfterCost(InvoiceCostTotals t, num addPkr,
        {InvoiceCostLine? replacing}) =>
    t.salePkr -
    (t.costPkr - (replacing != null && replacing.counts
        ? replacing.bill.amountPkr
        : 0)) -
    addPkr;

Future<void> showInvoiceCosts(
  BuildContext context,
  InvoiceDoc invoice, {
  CostPrefill? prefill,
  int? line,
}) => showDialog<void>(
  context: context,
  builder: (_) =>
      InvoiceCostsDialog(invoice: invoice, prefill: prefill, line: line),
);

class InvoiceCostsDialog extends ConsumerStatefulWidget {
  const InvoiceCostsDialog(
      {super.key, required this.invoice, this.prefill, this.line});
  final InvoiceDoc invoice;
  final CostPrefill? prefill;

  /// The invoice line the prefilled cost is for, when the caller knows
  /// it (a booking service posted to its vendor): the cost is posted
  /// against that line, so it is counted once, as that line's cost.
  final int? line;

  @override
  ConsumerState<InvoiceCostsDialog> createState() => _State();
}

class _State extends ConsumerState<InvoiceCostsDialog> {
  String _vendorId = '';
  late String _service = kCostServices.containsKey(widget.invoice.dept)
      ? widget.invoice.dept
      : '';
  String _currency = 'PKR';
  final _amount = TextEditingController();
  final _rate = TextEditingController();
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

  /// The invoice line the cost in the form is for; null = none.
  int? _line;

  /// True once the operator asked for every vendor, not the service's.
  bool _allVendors = false;

  /// True while entering a cost that belongs to no line of the invoice.
  bool _other = false;

  /// True once Accounts chose "A cost not listed above" for the cost in
  /// the form (or is correcting one posted so): the bill then says it is
  /// no service's, so it is never laid over a service's estimate.
  bool _notListed = false;

  /// True while a cost filled in from a booking or a quotation waits for
  /// the line it is for: the line could not be told from its wording,
  /// so Accounts chooses it rather than the cost going on no line.
  bool _needLine = false;

  ({List<String> services, bool package}) _choices(int i) => costChoicesForLine(
    widget.invoice.items[i].title,
    fallback: widget.invoice.dept,
  );

  /// The form is open: a service was chosen, or the invoice lists none.
  bool get _entering => _line != null || _other || widget.invoice.items.isEmpty;

  /// The posted cost being corrected: saving reverses it and posts
  /// the corrected one in its place.
  InvoiceCostLine? _editing;

  void _pick(int i, String service) => setState(() {
    _line = i;
    _other = false;
    _notListed = false;
    _needLine = false;
    _service = service;
    _error = null;
    _editing = null;
  });

  /// True when [l] is the one cost of a single-service line, which
  /// carries its own Edit and Remove.
  bool _onLine(List<InvoiceCostLine> lines, InvoiceCostLine l) {
    final i = costLineIndexOf(l.bill.description);
    if (i == null ||
        i >= widget.invoice.items.length ||
        widget.invoice.status == 'cancelled' ||
        _choices(i).services.length != 1) {
      return false;
    }
    return lines
            .where((x) =>
                !x.reversed && costLineIndexOf(x.bill.description) == i)
            .length ==
        1;
  }

  /// Opens the form on a posted cost, filled with what was posted.
  void _edit(InvoiceCostLine l) {
    final i = costLineIndexOf(l.bill.description);
    final service = costServiceOf(l.bill);
    final foreign = l.bill.currency != 'PKR' && l.bill.amountFx > 0;
    setState(() {
      _line = i != null && i < widget.invoice.items.length ? i : null;
      _other = _line == null;
      _notListed = _line == null && costNotListed(l.bill.description);
      _needLine = false;
      if (kCostServices.containsKey(service)) _service = service;
      _vendorId = l.bill.partyId ?? '';
      _currency = foreign ? l.bill.currency : 'PKR';
      _amount.text = '${foreign ? l.bill.amountFx : l.bill.amountPkr}';
      _rate.text = foreign ? '${l.bill.fxRate}' : '';
      _rateTyped = foreign;
      _note.clear();
      _error = null;
      _editing = l;
    });
  }

  String get _fullNote => [
    if (_line != null) costLineTag(_line!, widget.invoice.items[_line!].title),
    if (_line == null && _other && _notListed) kNotListedTag,
    if (_note.text.trim().isNotEmpty) _note.text.trim(),
  ].join(' — ');

  /// The line of the invoice a cost entered on the quotation is for:
  /// the one line that takes its service, or among several the one
  /// that carries the quotation line's name.
  int? _lineFor(String service, String lineTitle) {
    final items = widget.invoice.items;
    final takes = [
      for (var i = 0; i < items.length; i++)
        if (_choices(i).services.contains(service)) i,
    ];
    if (takes.length == 1) return takes.single;
    final name = lineTitle.split(',').first.trim().toLowerCase();
    if (name.isEmpty) return null;
    final named = [
      for (final i in takes)
        if (items[i].title.toLowerCase().contains(name)) i,
    ];
    return named.length == 1 ? named.single : null;
  }

  @override
  void initState() {
    super.initState();
    final p = widget.prefill;
    if (p == null) {
      _fromBooking();
      return;
    }
    _apply(p, line: widget.line);
  }

  /// '' or the booking the vendor and cost were taken from.
  String _bookingSource = '';
  String _bookingCost = '';

  /// Opened without a prefill on an invoice raised from a booking: the
  /// vendor and purchase cost entered on that booking fill the form, so
  /// they are not typed a second time. Nothing is posted by this.
  void _fromBooking() {
    final number = widget.invoice.bookingNumber;
    if (number.isEmpty) return;
    Future.wait([
      ref.read(bookingCostsProvider.future),
      ref.read(confirmedBookingsProvider.future),
    ]).then((got) {
      if (!mounted || _amount.text.trim().isNotEmpty) return;
      final all = got[0] as Map<String, BookingCosts>;
      final booking = (got[1] as List<ConfirmedBooking>)
          .where((b) => b.number == number)
          .firstOrNull;
      final costs = all[number];
      if (booking == null || costs == null) return;
      final c = firstUnbilledService(widget.invoice, booking, costs,
          ref.read(finTxnsProvider).value ?? const <FinTxn>[]);
      if (c == null) return;
      final f = costs.fx[c.id];
      // A SAR or USD figure is posted only while it gives the cost the
      // booking shows; otherwise the rupees are.
      final fx = f != null &&
          fxGivesPkr(
              costs.components[c.id]!,
              num.tryParse(f.amount.replaceAll(',', '')) ?? 0,
              double.tryParse(f.rate) ?? 0);
      setState(() {
        _apply((
          vendorId: c.supplierId,
          service: vendorServiceOf(c.kind),
          currency: fx ? f.currency : 'PKR',
          amount: fx
              ? num.tryParse(f.amount.replaceAll(',', '')) ?? 0
              : costs.components[c.id]!,
          rate: fx ? double.parse(f.rate) : 0,
          note: 'Booking $number'
              '${c.supplierRef.isEmpty ? '' : ' · ${c.supplierRef}'}',
          lineTitle: '',
        ), line: invoiceLineOfService(widget.invoice, booking, c));
        _bookingSource = number;
        _bookingCost = fx
            ? '${f.currency} ${f.amount} at ROE ${f.rate} = '
                '${moneyPkr(costs.components[c.id]!)}'
            : moneyPkr(costs.components[c.id]!);
      });
    }).catchError((_) {});
  }

  void _apply(CostPrefill p, {int? line}) {
    _vendorId = p.vendorId;
    if (kCostServices.containsKey(p.service)) _service = p.service;
    _currency = p.currency;
    _amount.text = '${p.amount}';
    if (p.currency != 'PKR') {
      _rate.text = '${p.rate}';
      _rateTyped = true;
    }
    _note.text = p.note;
    // The line the caller named, when it takes this service; else the
    // one line its wording points to. When neither tells the line, the
    // form asks for it: a cost posted on no line is counted beside the
    // estimates, on top of its own service's.
    _line = line != null &&
            line >= 0 &&
            line < widget.invoice.items.length &&
            _choices(line).services.contains(_service)
        ? line
        : _lineFor(_service, p.lineTitle);
    _other = false;
    _notListed = false;
    _needLine = _line == null && widget.invoice.items.isNotEmpty;
  }

  @override
  void dispose() {
    _amount.dispose();
    _rate.dispose();
    _note.dispose();
    super.dispose();
  }

  double _num(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '').trim()) ?? 0;

  /// The day the cost belongs to in the vendor ledger.
  DateTime _costDate = DateTime.now();

  num get _pkr => _currency == 'PKR' ? _whole : pkrFor(_whole, _num(_rate));

  /// The amount box read by the one money parser: SAR 1,234.50 is
  /// 1234.5, and a third decimal place or a stray character is refused
  /// with its reason, never dropped in silence.
  MoneyParseResult get _parsed => parseMoneyInput(_amount.text);

  /// The amount typed (rupees, or riyals and halalas, dollars and
  /// cents), to two decimal places; 0 while it cannot be read.
  num get _whole => _parsed.value ?? 0;

  /// The Daily ROE of the cost date in the rate box, unless one was
  /// typed for this cost: the rate every cost form starts from.
  Future<void> _dailyRate() async {
    final c = _currency;
    final day = _costDate.toIso8601String().substring(0, 10);
    if (c == 'PKR') return;
    FxStamp? got;
    try {
      got = await ref.read(fxApiProvider).rate(c, date: day);
    } catch (_) {}
    if (!mounted ||
        c != _currency ||
        day != _costDate.toIso8601String().substring(0, 10)) {
      return;
    }
    if (_rateTyped) return;
    setState(() => _rate.text = got == null || got.missing ? '' : got.rate);
  }

  /// True once a rate was typed (or came with the cost being edited):
  /// a change of date then leaves it alone.
  bool _rateTyped = false;

  Future<void> _guard(Future<void> Function() work, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } on CostPostRefused catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Nothing was posted. Check your connection and try again.';
    }
    // The booking's costs are read again: a bill now stands where its
    // estimate was, for every login that sees the booking's cost.
    if (mounted) ref.invalidate(bookingCostsProvider);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _post(List<FinTxn> txns, List<Party> vendors) async {
    final inv = widget.invoice;
    if (!_parsed.isValid) {
      return setState(() => _error = 'Actual cost: ${_parsed.error}');
    }
    final problem = costLineProblem(
      invoice: inv,
      vendorId: _vendorId,
      service: _service,
      amountPkr: _pkr,
      currency: _currency,
      fxAmount: _whole,
      fxRate: _num(_rate),
    );
    if (problem != null) return setState(() => _error = problem);
    final vendor = vendors.firstWhere((v) => v.id == _vendorId);
    final perms = ref.read(finPermsProvider);
    final bill = buildCostBill(
      invoice: inv,
      n: nextCostNumber(inv.number, txns),
      vendorId: vendor.id,
      vendorName: vendor.name,
      service: _service,
      amountPkr: _pkr,
      by: perms.email,
      approved: perms.can('approve'),
      now: _costDate,
      note: _fullNote,
      currency: _currency,
      fxAmount: _whole,
      fxRate: _num(_rate),
    );
    final foreign = _currency == 'PKR'
        ? ''
        : ' ($_currency ${_amount.text.trim()} at ${_rate.text.trim()})';
    final old = _editing;
    final sure = await confirmDialog(
      context,
      title: old == null ? 'Post this cost?' : 'Change this cost?',
      message: old == null
          ? '${moneyPkr(bill.amountPkr)}$foreign will be owed to '
              '${vendor.name} for ${kCostServices[_service]} on invoice '
              '${inv.number}. It goes to the vendor ledger as ${bill.refNo}. '
              'It can be edited or removed afterwards from this screen.'
          : '${old.bill.refNo} (${moneyPkr(old.bill.amountPkr)}) is taken '
              'back out of the vendor ledger and ${moneyPkr(bill.amountPkr)}'
              '$foreign to ${vendor.name} is posted in its place as '
              '${bill.refNo}. Both entries stay on record.',
      confirmLabel: old == null ? 'Post cost' : 'Save change',
      destructive: false,
    );
    if (!sure || !mounted) return;
    final writer = ref.read(invoiceCostWriterProvider);
    await _guard(
      () async {
        if (old != null) {
          await writer.post(
            buildCostReversal(old.bill,
                by: perms.email,
                approved: perms.can('approve'),
                now: DateTime.now()),
            logAs: 'Cost ${old.bill.refNo} reversed to correct it',
          );
        }
        await writer.post(
          bill,
          logAs: 'Cost ${bill.refNo}: ${moneyPkr(bill.amountPkr)} to '
              '${vendor.name}',
        );
      },
      old != null
          ? 'Cost changed.'
          : bill.approved
              ? 'Cost posted to ${vendor.name}.'
              : 'Cost saved. It counts once a finance approver approves it.',
    );
    if (_error == null && mounted) {
      _amount.clear();
      _note.clear();
      setState(() {
        _line = null;
        _other = false;
        _notListed = false;
        _needLine = false;
        _editing = null;
      });
    }
  }

  /// The lines of the same service that have no cost yet, other than
  /// the one the form is open on.
  List<int> _sameUncosted(List<InvoiceCostLine> lines) {
    if (_line == null) return const [];
    final costed = {
      for (final l in lines)
        if (!l.reversed) costLineIndexOf(l.bill.description),
    };
    return [
      for (var i = 0; i < widget.invoice.items.length; i++)
        if (i != _line &&
            !costed.contains(i) &&
            _choices(i).services.contains(_service))
          i,
    ];
  }

  /// The cost in the form, posted once against this line and every
  /// other line of the same service still without a cost: eight visas
  /// from one vendor at one price are entered once, not eight times.
  Future<void> _postAll(List<FinTxn> txns, List<Party> vendors,
      List<InvoiceCostLine> lines) async {
    final inv = widget.invoice;
    if (!_parsed.isValid) {
      return setState(() => _error = 'Actual cost: ${_parsed.error}');
    }
    final problem = costLineProblem(
      invoice: inv,
      vendorId: _vendorId,
      service: _service,
      amountPkr: _pkr,
      currency: _currency,
      fxAmount: _whole,
      fxRate: _num(_rate),
    );
    if (problem != null) return setState(() => _error = problem);
    final targets = [_line!, ..._sameUncosted(lines)]..sort();
    final vendor = vendors.firstWhere((v) => v.id == _vendorId);
    final perms = ref.read(finPermsProvider);
    final each = _pkr;
    final sure = await confirmDialog(
      context,
      title: 'Post this cost on ${targets.length} services?',
      message: '${moneyPkr(each)} each, ${moneyPkr(each * targets.length)} '
          'in all, will be owed to ${vendor.name} for '
          '${targets.length} ${kCostServices[_service]} lines on invoice '
          '${inv.number}. Each line gets its own entry in the vendor '
          'ledger, so one can be reversed without the others.',
      confirmLabel: 'Post ${targets.length} costs',
      destructive: false,
    );
    if (!sure || !mounted) return;
    final first = nextCostNumber(inv.number, txns);
    final extra = _note.text.trim();
    var done = 0;
    await _guard(() async {
      for (final i in targets) {
        final bill = buildCostBill(
          invoice: inv,
          n: first + done,
          vendorId: vendor.id,
          vendorName: vendor.name,
          service: _service,
          amountPkr: each,
          by: perms.email,
          approved: perms.can('approve'),
          now: _costDate,
          note: [
            costLineTag(i, inv.items[i].title),
            if (extra.isNotEmpty) extra,
          ].join(' — '),
          currency: _currency,
          fxAmount: _whole,
          fxRate: _num(_rate),
        );
        await ref.read(invoiceCostWriterProvider).post(bill,
            logAs: 'Cost ${bill.refNo}: ${moneyPkr(bill.amountPkr)} to '
                '${vendor.name}');
        done++;
      }
    }, 'Cost posted on ${targets.length} services to ${vendor.name}.');
    if (!mounted) return;
    if (_error != null && done > 0) {
      setState(() => _error = '$done of ${targets.length} were posted, then: '
          '$_error Post the rest again; nothing is entered twice.');
    }
    if (_error == null) {
      _amount.clear();
      _note.clear();
      setState(() {
        _line = null;
        _other = false;
      });
    }
  }

  Future<void> _reverse(InvoiceCostLine l, String vendorName) async {
    final perms = ref.read(finPermsProvider);
    final sure = await confirmDialog(
      context,
      title: 'Remove this cost?',
      message:
          '${l.bill.refNo}, ${moneyPkr(l.bill.amountPkr)} to '
          '$vendorName, will be taken back out of the vendor ledger by a '
          'reversal entry. Both entries stay on record.',
      confirmLabel: 'Remove cost',
    );
    if (!sure || !mounted) return;
    final rev = buildCostReversal(
      l.bill,
      by: perms.email,
      approved: perms.can('approve'),
      now: DateTime.now(),
    );
    await _guard(
      () => ref
          .read(invoiceCostWriterProvider)
          .post(
            rev,
            logAs:
                'Cost ${l.bill.refNo} reversed: '
                '${moneyPkr(l.bill.amountPkr)} from $vendorName',
          ),
      '${l.bill.refNo} reversed.',
    );
  }

  /// One line of the invoice with what has been entered against it. A
  /// line that names its service has one button; a package has one per
  /// service it is bought in.
  Widget _lineRow(
    InvoiceDoc inv,
    int i,
    List<InvoiceCostLine> lines,
    Map<String, String> nameOf,
  ) {
    final item = inv.items[i];
    final c = _choices(i);
    final own = [
      for (final l in lines)
        if (!l.reversed && costLineIndexOf(l.bill.description) == i) l,
    ];
    final open = inv.status != 'cancelled';
    String said(Iterable<InvoiceCostLine> costs) => [
      for (final l in costs)
        '${nameOf[l.bill.partyId] ?? 'Vendor removed'} '
            '${moneyPkr(l.bill.amountPkr)}',
    ].join('  ·  ');
    Widget button(String service, bool has) {
      final picked = _line == i && _service == service;
      return OutlinedButton(
        key: ValueKey(c.package ? 'cost-line-$i-$service' : 'cost-line-$i'),
        onPressed: _busy ? null : () => _pick(i, service),
        child: Text(
          picked
              ? 'Entering'
              : has
              ? 'Add another'
              : 'Add cost',
        ),
      );
    }

    final single = c.services.length == 1;
    return Container(
      key: ValueKey('cost-line-row-$i'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.smd,
        vertical: AppSpace.sm,
      ),
      decoration: BoxDecoration(
        color: _line == i ? cc.gold100 : cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: _line == i ? cc.gold600 : cc.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: AppType.bodySmall(
                        color: cc.textPrimary,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (single) costChoiceLabel(c.services.single),
                        if (c.package) 'Package',
                        'Sale ${moneyPkr(item.qty * item.unitPkr)}',
                        if (single)
                          own.isEmpty ? 'no cost yet' : said(own)
                        else if (own.isEmpty)
                          'no cost yet',
                      ].join('  ·  '),
                      style: AppType.bodySmall(
                        color: own.isEmpty ? cc.warning : cc.success,
                      ),
                    ),
                  ],
                ),
              ),
              if (single && open && own.length == 1) ...[
                const SizedBox(width: AppSpace.sm),
                OutlinedButton(
                  key: ValueKey('cost-line-edit-$i'),
                  onPressed: _busy ? null : () => _edit(own.single),
                  child: Text(_editing == own.single ? 'Editing' : 'Edit'),
                ),
                const SizedBox(width: 6),
                OutlinedButton(
                  key: ValueKey('cost-line-remove-$i'),
                  style: OutlinedButton.styleFrom(foregroundColor: cc.error),
                  onPressed: _busy
                      ? null
                      : () => _reverse(
                          own.single,
                          nameOf[own.single.bill.partyId] ?? 'the vendor',
                        ),
                  child: const Text('Remove'),
                ),
                IconButton(
                  key: ValueKey('cost-line-$i'),
                  tooltip: 'Add a second cost for this service',
                  visualDensity: VisualDensity.compact,
                  onPressed:
                      _busy ? null : () => _pick(i, c.services.single),
                  icon: const Icon(Icons.add, size: 18),
                ),
              ] else if (single && open) ...[
                const SizedBox(width: AppSpace.sm),
                button(c.services.single, own.isNotEmpty),
              ],
            ],
          ),
          if (!single)
            for (final s in c.services)
              Builder(
                builder: (context) {
                  final part = [
                    for (final l in own)
                      if (costServiceOf(l.bill) == s) l,
                  ];
                  return Padding(
                    key: ValueKey('cost-part-$i-$s'),
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Expanded(
                        flex: 2,
                        child: Text(
                          costChoiceLabel(s, package: c.package),
                          style: AppType.bodySmall(color: cc.textPrimary),
                        ),
                      ),
                      const SizedBox(width: AppSpace.sm),
                        Expanded(
                          flex: 3,
                        child: Text(
                            part.isEmpty ? 'Not entered' : said(part),
                            style: AppType.bodySmall(
                              color: part.isEmpty
                                  ? cc.textTertiary
                                  : cc.success,
                            ),
                          ),
                        ),
                        if (open) button(s, part.isNotEmpty),
                      ],
                    ),
                  );
                },
              ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inv = widget.invoice;
    final txns = ref.watch(finTxnsProvider).value;
    final parties = ref.watch(partiesProvider).value ?? const <Party>[];
    final vendors = [
      for (final p in parties)
        if (p.type == 'vendor' && p.enabled) p,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final nameOf = {for (final p in parties) p.id: p.name};
    // Only the vendors that supply the service being costed.
    final shown = vendorsForService(vendors, _service,
        servicesOf: (v) => v.services,
        all: _allVendors,
        keep: (v) => v.id == _vendorId);
    final narrowed = shown.length < vendors.length;
    final lines = invoiceCostLines(inv.number, txns ?? const []);
    final t = InvoiceCostTotals(inv, lines);
    final salePosted = (txns ?? const <FinTxn>[]).any(
      (x) => x.voucher == VoucherType.sale && x.refNo == inv.number,
    );
    Widget fact(String label, String value, {Color? colour, Key? key}) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: AppType.bodySmall(color: cc.textSecondary)),
            Text(
              value,
              key: key,
              style: AppType.body(
                color: colour ?? cc.textPrimary,
              ).copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        );
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Costs and vendors', style: AppType.h2Page()),
          const SizedBox(height: AppSpace.xs),
          Text(
            'Invoice ${inv.number} · ${inv.customerName}',
            style: AppType.bodySmall(color: cc.textSecondary),
          ),
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 760),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: AppSpace.xl,
                runSpacing: AppSpace.sm,
                children: [
                  fact('Sale (without tax)', moneyPkr(t.salePkr)),
                  fact(
                    'Actual cost',
                    t.hasCost ? moneyPkr(t.costPkr) : 'Not entered',
                    key: const ValueKey('cost-total'),
                    colour: t.hasCost ? null : cc.warning,
                  ),
                  ProfitOnly(
                    child: fact(
                      'Profit',
                      t.hasCost ? moneyPkr(t.profitPkr) : 'Not known yet',
                      key: const ValueKey('cost-profit'),
                      colour: !t.hasCost
                          ? cc.warning
                          : t.profitPkr < 0
                          ? cc.error
                          : cc.success,
                    ),
                  ),
                  if (inv.items.isNotEmpty)
                    Builder(builder: (context) {
                      final p = costProgress(inv, [
                        for (final l in lines)
                          if (!l.reversed) l.bill,
                      ]);
                      return fact(
                        'Services costed',
                        '${p.done} of ${p.of}',
                        key: const ValueKey('cost-progress'),
                        colour: p.done >= p.of ? cc.success : cc.warning,
                      );
                    }),
                  if (t.awaitingPkr > 0)
                    fact(
                      'Waiting for approval',
                      moneyPkr(t.awaitingPkr),
                      colour: cc.warning,
                    ),
                ],
              ),
              if (txns != null && !salePosted)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.sm),
                  child: Text(
                    'This invoice is not in the ledger yet. Post it from '
                    '"Waiting for Accounts" so the sale and its cost are '
                    'both in the books.',
                    key: const ValueKey('cost-sale-missing'),
                    style: AppType.bodySmall(color: cc.warning),
                  ),
                ),
              const SizedBox(height: AppSpace.md),
              // First thing on the screen: one vendor and one cost for
              // every service, or one supplier bill shared out, in one go.
              if (inv.items.length > 1 &&
                  inv.status != 'cancelled' &&
                  {
                        for (final l in lines)
                          if (!l.reversed) costLineIndexOf(l.bill.description),
                      }.length <
                      inv.items.length)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: AppSpace.md),
                  padding: const EdgeInsets.all(AppSpace.sm2),
                  decoration: BoxDecoration(
                      color: cc.mist,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: cc.line)),
                  child: Row(children: [
                    Expanded(
                      child: Text(
                          'Cost every service on this invoice in one go: the '
                          'same vendor and cost for all, or one supplier bill '
                          'shared out.',
                          style: AppType.bodySmall(color: cc.textSecondary)),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    FilledButton.icon(
                      key: const ValueKey('cost-steps'),
                      onPressed: _busy
                          ? null
                          : () => showCostEntrySteps(context, inv),
                      icon: const Icon(Icons.playlist_add_check, size: 18),
                      label: const Text('Enter all costs at once'),
                    ),
                  ]),
                ),
              if (inv.items.isNotEmpty) ...[
                if (_bookingSource.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                        'Entered on booking $_bookingSource: $_bookingCost. '
                        'Not yet posted to the vendor. '
                        '${_needLine ? 'Choose its service below, then check '
                            'it and post' : 'It is filled in below: check it '
                            'and post'}, nothing is typed again.',
                        key: const ValueKey('cost-entered-on-booking'),
                        style: AppType.bodySmall(color: cc.success)
                            .copyWith(fontWeight: FontWeight.w700)),
                  ),
                Text(
                  'SERVICES ON THIS INVOICE',
                  style: AppType.eyebrow(color: cc.textTertiary),
                ),
                const SizedBox(height: 2),
                Text(
                  'A cost is entered against the service it paid for, '
                  'each with its own vendor. A package is costed '
                  'service by service.',
                  style: AppType.bodySmall(color: cc.textSecondary),
                ),
                const SizedBox(height: AppSpace.sm),
                for (var i = 0; i < inv.items.length; i++)
                  _lineRow(inv, i, lines, nameOf),
                const SizedBox(height: AppSpace.sm),
              ],
              if (lines.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.xs),
                  child: Text(
                    'COST ENTRIES IN THE VENDOR LEDGER',
                    style: AppType.eyebrow(color: cc.textTertiary),
                  ),
                ),
              for (final l in lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.sm),
                  child: Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        [
                          l.bill.refNo,
                          nameOf[l.bill.partyId] ?? 'Vendor removed',
                          moneyPkr(l.bill.amountPkr),
                          if (l.bill.currency != 'PKR')
                            '${l.bill.currency} ${l.bill.amountFx} at '
                                '${l.bill.fxRate}',
                        ].join(' · '),
                        style: AppType.bodySmall(color: cc.textPrimary)
                            .copyWith(
                              decoration: l.reversed
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                      ),
                      if (l.reversed)
                        const StatusChip.draft('Reversed')
                      else if (l.awaitingApproval)
                        const StatusChip.followUp('Waiting for approval')
                      else
                        const StatusChip.confirmed('Posted'),
                      if (!l.reversed && !_onLine(lines, l))
                        TextButton(
                          key: ValueKey('cost-reverse-${l.bill.refNo}'),
                          onPressed: _busy
                              ? null
                              : () => _reverse(
                                  l,
                                  nameOf[l.bill.partyId] ?? 'the vendor',
                                ),
                          child: const Text('Remove'),
                        ),
                      if (!l.reversed &&
                          inv.status != 'cancelled' &&
                          !_onLine(lines, l))
                        TextButton(
                          key: ValueKey('cost-edit-${l.bill.refNo}'),
                          onPressed: _busy ? null : () => _edit(l),
                          child: const Text('Edit'),
                        ),
                    ],
                  ),
                ),
              if (inv.status == 'cancelled')
                Text(
                  'This invoice is cancelled. No cost can be added.',
                  style: AppType.bodySmall(color: cc.textSecondary),
                )
              else ...[
                Text(
                  'ADD A COST',
                  style: AppType.eyebrow(color: cc.textTertiary),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _line != null
                            ? 'For: ${inv.items[_line!].title}'
                            : inv.items.isEmpty
                            ? 'For this invoice.'
                            : _other
                            ? 'A cost that belongs to no service '
                                  'listed on the invoice.'
                            : _needLine
                            ? 'Which service above is this cost for? '
                                  'Choose it there: the vendor and '
                                  'amount are already filled in.'
                            : 'Choose a service above to enter '
                                  'what its vendor charged.',
                        key: const ValueKey('cost-for'),
                        style:
                            AppType.bodySmall(
                              color: _line == null && !_needLine
                                  ? cc.textSecondary
                                  : _line == null
                                  ? cc.warning
                                  : cc.textPrimary,
                            ).copyWith(
                              fontWeight: _line == null && !_needLine
                                  ? FontWeight.w400
                                  : FontWeight.w700,
                            ),
                      ),
                    ),
                    if (inv.items.isNotEmpty && !_other)
                      TextButton(
                        key: const ValueKey('cost-other'),
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                _line = null;
                                _other = true;
                                _notListed = true;
                                _needLine = false;
                              }),
                        child: const Text('A cost not listed above'),
                      ),
                  ],
                ),
                if (_entering) ...[
                  const SizedBox(height: AppSpace.sm),
                  Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: AppSpace.sm,
                    children: [
                      SizedBox(
                        width: 280,
                        child: SearchPickerField(
                          key: ValueKey(
                            'cost-vendor-${shown.length}-$_vendorId',
                          ),
                          label: 'Vendor *',
                          hint: 'Search and choose the vendor',
                          icon: Icons.storefront_outlined,
                          value: _vendorId,
                          options: [
                            for (final v in shown)
                              PickOption(v.id, v.name,
                                  subtitle: v.phone, tag: v.code),
                          ],
                          onChanged: _busy
                              ? null
                              : (v) => setState(() => _vendorId = v),
                        ),
                      ),
                      TextButton.icon(
                        key: const ValueKey('cost-new-vendor'),
                        icon: const Icon(Icons.person_add_alt, size: 16),
                        label: const Text('New vendor'),
                        onPressed: _busy
                            ? null
                            : () async {
                                final id = await showPartyDialog(
                                  context,
                                  ref,
                                  null,
                                  forceType: 'vendor',
                                  prefillServices: [
                                    if (_service.isNotEmpty) _service,
                                  ],
                                );
                                if (id != null && mounted) {
                                  setState(() => _vendorId = id);
                                }
                              },
                      ),
                      if (_line != null)
                        // The service is the line's own: shown, not chosen.
                        SizedBox(
                          width: 220,
                          child: InputDecorator(
                            key: const ValueKey('cost-service-fixed'),
                            decoration: const InputDecoration(
                              labelText: 'Service',
                              isDense: true,
                            ),
                            child: Text(
                              costChoiceLabel(
                                _service,
                                package: _choices(_line!).package,
                              ),
                              style: AppType.body(color: cc.textPrimary),
                            ),
                          ),
                        )
                      else
                        SizedBox(
                          width: 220,
                          child: DropdownButtonFormField<String>(
                            key: const ValueKey('cost-service'),
                            initialValue: _service.isEmpty ? null : _service,
                            isDense: true,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Service *',
                              isDense: true,
                            ),
                            items: [
                              for (final e in kCostServices.entries)
                                DropdownMenuItem(
                                  value: e.key,
                                  child: Text(e.value),
                                ),
                            ],
                            onChanged: _busy
                                ? null
                                : (v) => setState(() => _service = v ?? ''),
                          ),
                        ),
                      SizedBox(
                        width: 150,
                        child: KeyedSubtree(
                          key: ValueKey('cost-currency-of-$_bookingSource'),
                          child: DropdownButtonFormField<String>(
                          key: const ValueKey('cost-currency'),
                          initialValue: _currency,
                          isDense: true,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Billed in',
                            isDense: true,
                          ),
                          items: const [
                            DropdownMenuItem(value: 'PKR', child: Text('PKR')),
                            DropdownMenuItem(value: 'SAR', child: Text('SAR')),
                            DropdownMenuItem(value: 'USD', child: Text('USD')),
                            DropdownMenuItem(value: 'AED', child: Text('AED')),
                          ],
                          onChanged: _busy
                              ? null
                              : (v) {
                                  setState(() {
                                    _currency = v ?? 'PKR';
                                    _rate.clear();
                                    _rateTyped = false;
                                  });
                                  // The Daily ROE of the cost date, the
                                  // same rate every cost form starts
                                  // from; Accounts can type over it.
                                  _dailyRate();
                                },
                        ),
                        ),
                      ),
                      EntryDateButton(
                        key: const ValueKey('cost-date'),
                        label: 'Cost date',
                        value: _costDate,
                        onPicked: (d) {
                          setState(() => _costDate = d);
                          if (!_rateTyped) _dailyRate();
                        },
                      ),
                      if (_bookingSource.isNotEmpty)
                        SizedBox(
                          width: double.infinity,
                          child: Text(
                              'Vendor and cost are filled from booking '
                              '$_bookingSource, as entered there. Check and '
                              'post: nothing needs typing again.',
                              key: const ValueKey('cost-from-booking'),
                              style: AppType.bodySmall(color: cc.success)),
                        ),
                      SizedBox(
                        width: 200,
                        child: TextField(
                          key: const ValueKey('cost-amount'),
                          controller: _amount,
                          enabled: !_busy,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          // The decimal point stays: a bill of SAR
                          // 1,234.50 is not SAR 123,450.
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9,.]'),
                            ),
                          ],
                          decoration: InputDecoration(
                            labelText: 'Actual cost ($_currency) *',
                            errorText: _parsed.error,
                            isDense: true,
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      if (_currency != 'PKR')
                        SizedBox(
                          width: 200,
                          child: TextField(
                            key: const ValueKey('cost-rate'),
                            controller: _rate,
                            enabled: !_busy,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9.]'),
                              ),
                            ],
                            decoration: InputDecoration(
                              labelText: 'Rupees for 1 $_currency *',
                              isDense: true,
                            ),
                            onChanged: (_) => setState(
                                () => _rateTyped = _rate.text.trim().isNotEmpty),
                          ),
                        ),
                      SizedBox(
                        width: 430,
                        child: TextField(
                          key: const ValueKey('cost-note'),
                          controller: _note,
                          enabled: !_busy,
                          decoration: const InputDecoration(
                            labelText:
                                'Note (vendor invoice number, traveller)',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (narrowed)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      key: const ValueKey('cost-all-vendors'),
                      onPressed: () => setState(() => _allVendors = true),
                      child: Text(
                        'Only ${kCostServices[_service]} vendors are shown. '
                        'Show all vendors',
                      ),
                    ),
                  ),
                if (_pkr > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpace.sm),
                      child: Text(
                        ref.watch(profitVisibleProvider)
                            ? 'Posts ${moneyPkr(_pkr)} to the vendor. Profit '
                                  'on this invoice becomes '
                                  '${moneyPkr(profitAfterCost(t, _pkr, replacing: _editing))}.'
                            : 'Posts ${moneyPkr(_pkr)} to the vendor.',
                        key: const ValueKey('cost-preview'),
                        style: AppType.bodySmall(
                          color: cc.textPrimary,
                        ).copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                if (_pkr > 0 &&
                    _line != null &&
                    _editing == null &&
                    txns != null &&
                    _sameUncosted(lines).isNotEmpty)
                  Builder(builder: (context) {
                    final n = _sameUncosted(lines).length + 1;
                    return Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        ref.watch(profitVisibleProvider)
                            ? '"Post same cost on all $n uncosted" posts '
                                  '${moneyPkr(_pkr * n)} in all. Profit on '
                                  'this invoice then becomes '
                                  '${moneyPkr(profitAfterCost(t, _pkr * n))}.'
                            : '"Post same cost on all $n uncosted" posts '
                                  '${moneyPkr(_pkr * n)} in all.',
                        key: const ValueKey('cost-preview-all'),
                        style: AppType.bodySmall(color: cc.textSecondary),
                      ),
                    );
                  }),
                ],
              ],
              if (_error != null) ...[
                const SizedBox(height: AppSpace.sm),
                Text(
                  _error!,
                  key: const ValueKey('cost-error'),
                  style: AppType.bodySmall(color: cc.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        if (inv.status != 'cancelled' && _entering)
          FilledButton(
            key: const ValueKey('cost-post'),
            onPressed: _busy || txns == null
                ? null
                : () => _post(txns, vendors),
            child: Text(_busy
                ? 'Posting…'
                : _editing != null
                    ? 'Save change'
                    : 'Post cost'),
          ),
        if (inv.status != 'cancelled' &&
            _line != null &&
            _editing == null &&
            txns != null &&
            _sameUncosted(lines).isNotEmpty)
          FilledButton.tonal(
            key: const ValueKey('cost-post-all'),
            onPressed: _busy ? null : () => _postAll(txns, vendors, lines),
            child: Text('Post same cost on all '
                '${_sameUncosted(lines).length + 1} uncosted'),
          ),
      ],
    );
  }
}
