/// Posting Center › Add entry: ONE form for every service. Choose the
/// service; the form shows only that service's fields, in two even
/// columns that become one on a narrow window. A new service type or a
/// new visa type is added from the same form, with no new build.
library;

import '../../data/pricing_basis.dart';
import 'widgets/profit_gate.dart';
import '../../data/fx_api.dart';
import 'widgets/fx_convert.dart';
import 'widgets/search_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/admin_api.dart' show nextInvoiceNumber;
import '../../data/doc_numbers.dart';
import '../../data/finance_providers.dart';
import '../../data/invoice_costs.dart';
import '../../data/invoice_service_lines.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import '../../data/rate_table_repo.dart';
import '../../data/service_entry_types.dart';
import 'admin_finance.dart' show showPartyDialog;
import 'admin_invoices.dart' show receivePaymentOn;
import 'combined_receipt_dialog.dart' show showCombinedReceipt;
import '../../data/document_vault.dart';
import 'admin_providers.dart';
import 'documents/document_widgets.dart';
import 'excess_allocation_dialog.dart' show refuseIfApplied;
import 'invoice_costs_dialog.dart';
import 'invoice_service_form.dart' show loadAirports;
import 'widgets/admin_ui.dart' show runGuarded;

/// `MF-SE-261212-093015`: service entry, the day and the second.
String entryNumber(DateTime now) {
  String two(int n) => n.toString().padLeft(2, '0');
  return 'MF-SE-${two(now.year % 100)}${two(now.month)}${two(now.day)}-'
      '${two(now.hour)}${two(now.minute)}${two(now.second)}';
}

const _commonAirports = [
  'LHE',
  'ISB',
  'KHI',
  'MUX',
  'SKT',
  'PEW',
  'LYP',
  'UET',
  'JED',
  'MED',
  'RUH',
  'DMM',
  'DXB',
  'SHJ',
  'AUH',
  'DOH',
  'MCT',
  'IST',
];

String _iso(DateTime d) => d.toIso8601String().substring(0, 10);

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// `2026-12-12` reads as `12 Dec 2026`; anything else is shown as is.
String _niceDate(String iso) {
  final d = DateTime.tryParse(iso);
  return d == null ? iso : '${d.day} ${_months[d.month - 1]} ${d.year}';
}

IconData entryIcon(String service) => switch (service) {
  'ticket' => Icons.airplane_ticket_outlined,
  'visa' => Icons.approval_outlined,
  'umrah' => Icons.mosque_outlined,
  'hajj' => Icons.mosque_outlined,
  'hotel' => Icons.hotel_outlined,
  'transport' => Icons.directions_bus_outlined,
  'tour' => Icons.travel_explore_outlined,
  _ => Icons.category_outlined,
};

/// Groups the rupees as they are typed: 50000 becomes 50,000.
class _RupeeFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text.replaceAll(RegExp(r'[^0-9.]'), '');
    final dot = raw.indexOf('.');
    final whole = (dot < 0 ? raw : raw.substring(0, dot));
    final digits = whole.length > 12 ? whole.substring(0, 12) : whole;
    if (digits.isEmpty && dot < 0) return const TextEditingValue();
    final frac = dot < 0
        ? ''
        : '.${raw.substring(dot + 1).replaceAll('.', '')}';
    final text = '${money(int.parse(digits.isEmpty ? '0' : digits))}'
        '${frac.length > 3 ? frac.substring(0, 3) : frac}';
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.icon, {this.size = 40});
  final IconData icon;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: cc.ink900,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Icon(icon, size: size * .5, color: cc.gold300),
  );
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, this.color);
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      text,
      style: AppType.bodySmall(
        color: color,
      ).copyWith(fontSize: 11, fontWeight: FontWeight.w600),
    ),
  );
}

/// One service of a sale: its invoice line and its own vendor cost.
class _Line {
  const _Line({
    required this.type,
    required this.item,
    required this.vendorId,
    required this.costService,
    required this.costPkr,
    required this.currency,
    required this.costWhole,
    required this.rate,
  });
  final EntryType type;
  final InvoiceItem item;

  /// '' when no cost was entered for this service.
  final String vendorId;
  final String costService;
  final num costPkr;
  final String currency;
  final num costWhole;
  final double rate;
}

/// Invoices that look like [items] already sold to [customer]: the same
/// service line, or the same kind of service for the same amount within
/// the last 30 days. Also a line entered twice in [items] itself.
List<String> possibleDuplicateSales(
    List<InvoiceDoc> invoices, String customer, List<InvoiceItem> items,
    {DateTime? now}) {
  final who = customer.trim().toLowerCase();
  final today = now ?? DateTime.now();
  String norm(String t) => t.trim().toLowerCase();
  String kind(String t) => norm(t.split(':').first);
  final out = <String>[];
  for (var i = 0; i < items.length; i++) {
    if (items.take(i).any((x) => norm(x.title) == norm(items[i].title))) {
      out.add('"${items[i].title}" is on this entry twice.');
    }
  }
  for (final d in invoices) {
    if (d.kind != 'invoice' || d.status == 'cancelled') continue;
    if (norm(d.customerName) != who && norm(d.agencyName) != who) continue;
    final recent = d.createdAt != null &&
        today.difference(d.createdAt!).inDays.abs() <= 30;
    for (final item in items) {
      final same = d.items.any((x) =>
          norm(x.title) == norm(item.title) ||
          (recent &&
              kind(x.title) == kind(item.title) &&
              x.totalPkr == item.totalPkr));
      if (same) {
        out.add('Invoice ${d.number} for ${d.customerName} already has '
            '"${item.title}" (${moneyPkr(item.totalPkr)}).');
      }
    }
  }
  return out;
}

/// Pay a vendor › New invoice: what [vendorId] billed for a service,
/// with the sale it belongs to. One save posts the bill to the vendor
/// and the sale to the agent or customer.
Future<void> showVendorInvoiceDialog(
  BuildContext context,
  String vendorId, {
  String service = 'hotel',
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => ServiceEntryDialog(
    initialService: service,
    vendorId: vendorId,
    vendorBill: true,
  ),
);

/// The one Vendor bill door (owner, 26 Dec): a service card opens this
/// popup with every invoice field of that service. The agent/customer
/// account and the margin are optional: with them one save makes the
/// invoice and the vendor bill together; without them the vendor bill
/// alone is saved and the sale can be posted later.
Future<void> showVendorBillDialog(
  BuildContext context, {
  String vendorId = '',
  String service = 'hotel',
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => ServiceEntryDialog(
    initialService: service,
    vendorId: vendorId,
    vendorBill: true,
  ),
);

/// What the pricing basis multiplies by for each built-in service.
const _pricingKind = {
  'ticket': 'flight',
  'visa': 'visa',
  'umrah': 'umrah',
  'hajj': 'hajj',
  'hotel': 'hotel',
  'transport': 'transport',
  'tour': 'tour',
};

class ServiceEntryDialog extends ConsumerStatefulWidget {
  const ServiceEntryDialog({
    super.key,
    this.initialService = 'ticket',
    this.airports,
    this.vendorId = '',
    this.vendorBill = false,
  });

  /// Vendor bill mode: the sale side (agent/customer + margin) is
  /// optional; the bill alone saves when it is left blank.
  final bool vendorBill;

  /// The vendor whose invoice this is; it cannot be changed here.
  final String vendorId;
  final String initialService;

  /// The airport list; loaded from the bundle when null (tests pass it).
  final List<Airport>? airports;

  @override
  ConsumerState<ServiceEntryDialog> createState() => _EntryState();
}

class _EntryState extends ConsumerState<ServiceEntryDialog> {
  late String _service = widget.initialService;
  final _c = <String, TextEditingController>{};
  final _customer = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();

  /// Passport, ticket, voucher…: sent once the entry is saved.
  final List<PickedDoc> _files = [];

  /// The sale as typed in SAR, USD… with its ROE; null for rupees.
  FxPrice? _saleFx;

  /// Services already added to this sale; the form holds one more.
  final List<_Line> _lines = [];
  DateTime _date = DateTime.now();
  bool _agent = false;
  List<Airport> _airports = const [];
  String _error = '';
  bool _saving = false;

  // Vendor & cost: optional now, or later from Costs and vendors.
  String _vendorId = '';
  String _currency = 'PKR';
  String _costService = '';

  /// Extra charges and discount on the sale, in rupees.
  final _extra = TextEditingController();
  final _discount = TextEditingController();

  /// How the vendor charges: the Booking CRM pricing basis and its rate.
  String _costBasis = 'total';
  final _costUnit = TextEditingController();

  bool get _locked => widget.vendorId.isNotEmpty;

  /// Fills the ROE box from Daily ROE when nothing else filled it.
  Future<void> _dailyRoe(String c) async {
    if (c == 'PKR' || _rate.text.trim().isNotEmpty) return;
    try {
      final s = await ref.read(fxApiProvider).rate(c);
      if (!mounted || _currency != c || s.missing) return;
      if (_rate.text.trim().isEmpty) setState(() => _rate.text = s.rate);
    } catch (_) {}
  }

  /// The sale before charges and discount, and what is invoiced.
  num get _saleBase => parseAmount(_amount.text) ?? 0;
  num get _saleTotal => money2(_saleBase +
      (parseAmount(_extra.text) ?? 0) -
      (parseAmount(_discount.text) ?? 0));

  /// Rooms, nights, persons… of the service in the form.
  Map<String, int> _counts(EntryType type) {
    final v = _values(type);
    DateTime? d(String k) => DateTime.tryParse(v[k] ?? '');
    final (a, b) = switch (type.id) {
      'hotel' => (d('checkIn'), d('checkOut')),
      'transport' => (d('date'), null),
      _ => (d('travelDate') ?? d('departure'), d('returnDate')),
    };
    final pax = int.tryParse(
            v['passengers'] ?? v['pilgrims'] ?? v['travellers'] ?? '') ??
        1;
    return pricingCounts(start: a, end: b, fields: v, pax: pax);
  }

  /// Fills the cost from its rate and basis: 100 × 2 rooms × 6 nights.
  void _workCost(EntryType type) {
    final basis = pricingBasis(_costBasis);
    if (basis.factors.isEmpty) return;
    final total =
        priceTotal(parseAmount(_costUnit.text) ?? 0, basis, _counts(type));
    _cost.text = total == null || total <= 0
        ? ''
        : (total == total.roundToDouble()
            ? total.toStringAsFixed(0)
            : total.toStringAsFixed(2));
  }
  final _cost = TextEditingController();
  final _rate = TextEditingController();

  /// Margin over the vendor cost (vendor bill mode): typing it fills
  /// the sale amount automatic, cost + margin.
  final _margin = TextEditingController();

  /// The rupee side of a foreign cost, kept in step both ways: PKR
  /// typed + ROE fills the foreign cost, foreign typed fills PKR.
  final _costPkrBox = TextEditingController();
  String _costLastEdited = 'fx';

  void _syncCostPkrBox() {
    if (_currency == 'PKR') return;
    final pkr = fxToPkr(_costWhole, _rateValue);
    if (pkr != null) _costPkrBox.text = pkr.toStringAsFixed(0);
  }

  void _syncCostFromPkr() {
    final fx = fxFromPkr(parseAmount(_costPkrBox.text) ?? 0, _rateValue);
    if (fx != null) _cost.text = fxAmountText(fx);
  }

  void _applyMargin() {
    final margin = parseAmount(_margin.text);
    if (margin == null || _costPkr <= 0) return;
    _amount.text = money2(_costPkr + margin).toStringAsFixed(0);
  }

  num get _costWhole =>
      parseAmount(_cost.text) ?? 0;
  double get _rateValue => double.tryParse(_rate.text.trim()) ?? 0;
  num get _costPkr =>
      _currency == 'PKR' ? _costWhole : pkrFor(_costWhole, _rateValue);

  @override
  void initState() {
    super.initState();
    _vendorId = widget.vendorId;
    if (widget.airports != null) {
      _airports = widget.airports!;
    } else {
      loadAirports().then((a) {
        if (mounted) setState(() => _airports = a);
      });
    }
  }

  @override
  void dispose() {
    for (final c in [..._c.values, _customer, _amount, _note, _cost, _rate, _margin, _costPkrBox, _extra, _discount, _costUnit]) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctl(String key) =>
      _c.putIfAbsent('$_service.$key', TextEditingController.new);

  Map<String, String> _values(EntryType t) => {
    for (final f in t.fields) f.key: _ctl(f.key).text.trim(),
  };

  /// The service in the form as one line of the sale, or why not.
  (_Line?, String) _lineOf(EntryType type) {
    final values = _values(type);
    final amount = _saleTotal;
    final extra = parseAmount(_extra.text) ?? 0;
    final discount = parseAmount(_discount.text) ?? 0;
    var problem = entryProblem(type, values);
    if (problem.isEmpty) {
      for (final f in type.fields.where((f) => f.type == 'airport')) {
        final v = values[f.key]!;
        if (v.isNotEmpty && !_airports.any((a) => a.short == v)) {
          problem = '${f.label}: choose the airport from the list.';
        }
      }
    }
    for (final (a, b, say) in const [
      ('checkIn', 'checkOut', 'Check-out is before check-in.'),
      ('travelDate', 'returnDate', 'Return date is before the travel date.'),
    ]) {
      final x = DateTime.tryParse(values[a] ?? '');
      final y = DateTime.tryParse(values[b] ?? '');
      if (problem.isEmpty && x != null && y != null && y.isBefore(x)) {
        problem = say;
      }
    }
    if (problem.isEmpty && amount <= 0 && !widget.vendorBill) {
      problem = 'Enter the sale amount.';
    }
    final me = ref.read(staffSelfProvider).value;
    final withCost = canAllocateCosts(me) &&
        (_locked || _vendorId.isNotEmpty || _costWhole > 0);
    if (problem.isEmpty && _locked && !canAllocateCosts(me)) {
      problem = 'Your login may not enter vendor costs.';
    }
    if (problem.isEmpty && _locked && _costWhole <= 0) {
      problem = 'Enter what the vendor billed.';
    }
    if (problem.isEmpty && widget.vendorBill && _vendorId.isEmpty) {
      problem = 'Choose the vendor.';
    }
    if (problem.isEmpty && widget.vendorBill && _costWhole <= 0) {
      problem = 'Enter what the vendor billed.';
    }
    final costService = type.dept.isEmpty ? _costService : type.dept;
    if (problem.isEmpty && withCost) {
      problem =
          costLineProblem(
            invoice: const InvoiceDoc(
                id: '', number: '-', customerName: '', phone: '',
                dept: '', items: [], createdBy: ''),
            vendorId: _vendorId,
            service: costService,
            amountPkr: _costPkr,
            currency: _currency,
            fxAmount: _costWhole,
            fxRate: _rateValue,
          ) ??
          '';
      if (problem == 'Choose the service.') {
        problem = 'Choose what the cost is counted under.';
      }
    }
    if (problem.isNotEmpty) return (null, problem);
    final fx = _saleFx;
    return (
      _Line(
        type: type,
        item: InvoiceItem(
          title: entrySummary(type, values),
          unitPkr: amount,
          details: [
            for (final d in entryDetails(type, values)) ItemDetail(d.l, d.v),
            // Kept only while it still comes to the rupees saved.
            if (fx != null &&
                ((double.tryParse(fx.amount.replaceAll(',', '')) ?? 0) *
                                (double.tryParse(fx.rate) ?? 0) -
                            _saleBase)
                        .abs() <
                    1)
              ItemDetail(
                  'Priced at', '${fx.currency} ${fx.amount} at ROE ${fx.rate}'),
            if (extra > 0) ItemDetail('Additional charges', moneyPkr(extra)),
            if (discount > 0) ItemDetail('Discount', moneyPkr(discount)),
          ],
        ),
        vendorId: withCost ? _vendorId : '',
        costService: costService,
        costPkr: withCost ? _costPkr : 0,
        currency: _currency,
        costWhole: _costWhole,
        rate: _rateValue,
      ),
      '',
    );
  }

  /// True while nothing has been typed for the service in the form.
  bool _blank(EntryType type) =>
      _amount.text.trim().isEmpty &&
      _margin.text.trim().isEmpty &&
      (_locked || _vendorId.isEmpty) &&
      _cost.text.trim().isEmpty &&
      _values(type).values.every((v) => v.isEmpty);

  /// Keeps the service in the form as a line and clears the form for
  /// the next one.
  void _addLine(EntryType type) {
    final (line, problem) = _lineOf(type);
    if (line == null) return setState(() => _error = problem);
    setState(() {
      _lines.add(line);
      _error = '';
      for (final f in type.fields) {
        _ctl(f.key).clear();
      }
      _amount.clear();
      _cost.clear();
      _rate.clear();
      _saleFx = null;
      _vendorId = widget.vendorId;
      _extra.clear();
      _discount.clear();
      _costUnit.clear();
      _margin.clear();
      _costPkrBox.clear();
    });
  }

  /// Asks before saving a sale that looks like one already entered.
  Future<bool> _confirmDuplicates(List<String> found) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          key: const ValueKey('entry-duplicate'),
          title: const Text('This may already be entered'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final f in found)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(f),
                    ),
                  const Text(
                      'Saving again puts the sale on the account a second '
                      'time.'),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              key: const ValueKey('entry-duplicate-back'),
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Go back'),
            ),
            FilledButton(
              key: const ValueKey('entry-duplicate-save'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save anyway'),
            ),
          ],
        ),
      ) ??
      false;

  /// Vendor bill alone: no agent/customer chosen yet, or the margin
  /// is not decided. The bill posts to the vendor with every entered
  /// service detail; the sale can be made later (owner, 26 Dec).
  Future<void> _saveBillOnly(EntryType type) async {
    final lines = [..._lines];
    if (lines.isEmpty || !_blank(type)) {
      final (line, problem) = _lineOf(type);
      if (line == null) return setState(() => _error = problem);
      lines.add(line);
    }
    final parties = ref.read(partiesProvider).value ?? const <Party>[];
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final perms = ref.read(finPermsProvider);
      var said = '';
      for (final l in lines) {
        final vendor = parties.firstWhere((v) => v.id == l.vendorId);
        final refNo = docNumber('MF-VB');
        final bill = FinTxn(
          voucher: VoucherType.bill,
          date: _date,
          debitAccountId: cosAccountFor(l.costService),
          creditAccountId: kAccountsPayableId,
          amountPkr: l.costPkr,
          partyId: vendor.id,
          dept: l.type.dept.isEmpty ? l.costService : l.type.dept,
          service: l.type.id,
          serviceLabel: l.type.label,
          description: [
            'Vendor bill',
            l.item.title,
            vendor.name,
            if (_note.text.trim().isNotEmpty) _note.text.trim(),
          ].join(' — '),
          details: [
            for (final d in l.item.details)
              if (!d.label.startsWith('Priced at') &&
                  d.label != 'Additional charges' &&
                  d.label != 'Discount')
                (l: d.label, v: d.value),
            (
              l: 'Cost',
              v: l.currency == 'PKR'
                  ? moneyPkr(l.costPkr)
                  : '${l.currency} ${l.costWhole} at ROE ${l.rate} = '
                        '${moneyPkr(l.costPkr)}',
            ),
          ],
          refNo: refNo,
          currency: l.currency,
          fxRate: l.currency == 'PKR' ? 1 : l.rate,
          amountFx: l.currency == 'PKR' ? 0 : l.costWhole,
          createdBy: perms.email,
          approved: perms.can('approve'),
        );
        await ref
            .read(invoiceCostWriterProvider)
            .post(
              bill,
              logAs:
                  'Vendor bill $refNo: ${moneyPkr(bill.amountPkr)} to '
                  '${vendor.name} (${l.item.title})',
            );
        said +=
            'Vendor bill $refNo saved: ${moneyPkr(bill.amountPkr)} owed '
            'to ${vendor.name}. ';
      }
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(said.trim())));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e is CostPostRefused
            ? e.message
            : 'The vendor bill was not saved. Check the connection '
                  'and try again.';
      });
    }
  }

  Future<void> _save(EntryType type) async {
    final name = _customer.text.trim();
    if (widget.vendorBill && name.length < 2) {
      return _saveBillOnly(type);
    }
    if (name.length < 2) {
      return setState(() => _error = 'Enter the customer or agent.');
    }
    if (widget.vendorBill && _saleTotal <= 0) {
      return setState(
        () => _error =
            'Write the margin or the sale amount, or clear the '
            'agent/customer to save the vendor bill alone.',
      );
    }
    final lines = [..._lines];
    // The service still in the form is part of the sale, unless
    // services were added and the form was left empty.
    if (lines.isEmpty || !_blank(type)) {
      final (line, problem) = _lineOf(type);
      if (line == null) return setState(() => _error = problem);
      lines.add(line);
    }
    final parties = ref.read(partiesProvider).value ?? const <Party>[];
    final total = lines.fold<num>(0, (s, l) => s + l.item.totalPkr);
    InvoiceDoc invoice(String number, {String id = ''}) {
      final known = parties
          .where((p) => p.name.toLowerCase() == name.toLowerCase())
          .firstOrNull;
      return InvoiceDoc(
        id: id,
        number: number,
        partyType: _agent ? 'b2b' : 'b2c',
        customerName: name,
        phone: known?.phone ?? '',
        email: known?.email ?? '',
        // One invoice is counted under one department: the first
        // service's.
        dept: lines.first.type.dept,
        serviceCategory:
            {for (final l in lines) l.type.label}.join(', '),
        items: [for (final l in lines) l.item],
        notes: _note.text.trim(),
        createdBy: ref.read(finPermsProvider).email,
        createdAt: _date,
      );
    }

    final found = possibleDuplicateSales(
        ref.read(invoicesProvider).value ?? const <InvoiceDoc>[],
        name,
        [for (final l in lines) l.item]);
    if (found.isNotEmpty && !await _confirmDuplicates(found)) return;
    if (!mounted) return;
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final repo = ref.read(adminRepoProvider);
      final perms = ref.read(finPermsProvider);
      final number =
          await nextInvoiceNumber(b2b: _agent) ??
          docNumber('MF-INV${_agent ? '-B2B' : ''}');
      // ONE posting: the invoice, whose save puts the sale on the
      // customer's account. Nothing else records this sale.
      final saved = await repo.saveInvoice(invoice(number));
      var said = 'Invoice $number saved: ${moneyPkr(total)} on $name.';
      if (!saved.ledgerPosted) said = saved.reason;
      // Each service's cost goes to its own vendor's account.
      var n = 0;
      for (var i = 0; i < lines.length; i++) {
        final l = lines[i];
        if (l.vendorId.isEmpty) continue;
        final vendor = parties.firstWhere((v) => v.id == l.vendorId);
        final bill = buildCostBill(
          invoice: invoice(number, id: saved.id),
          n: ++n,
          vendorId: vendor.id,
          vendorName: vendor.name,
          service: l.costService,
          amountPkr: l.costPkr,
          by: perms.email,
          approved: perms.can('approve'),
          now: DateTime.now(),
          note: costLineTag(i, l.item.title),
          currency: l.currency,
          fxAmount: l.costWhole,
          fxRate: l.rate,
        );
        try {
          await ref
              .read(invoiceCostWriterProvider)
              .post(
                bill,
                logAs:
                    'Cost ${bill.refNo}: ${moneyPkr(bill.amountPkr)} to '
                    '${vendor.name}',
              );
          said +=
              ' Cost ${moneyPkr(bill.amountPkr)} is owed to '
              '${vendor.name}.';
        } catch (e) {
          said +=
              ' The cost for ${vendor.name} was NOT posted ($e): add it '
              'from Costs and vendors on this invoice.';
        }
      }
      if (!mounted) return;
      // Kept against the invoice: one place for the sale's papers.
      final sent = await uploadDocumentsFor(
          context, ref.read(documentVaultProvider), _files,
          category: 'invoice',
          link: DocLink('invoice', number, '$number · $name'),
          bookingId: number,
          partyName: name);
      if (sent.isNotEmpty) said += ' $sent';
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(said)));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error =
            'The entry was not saved. Check the connection and try '
            'again.';
      });
    }
  }

  Future<void> _addVendor(String service) async {
    final id = await showPartyDialog(
      context,
      ref,
      null,
      forceType: 'vendor',
      prefillServices: [if (service.isNotEmpty) service],
    );
    if (id != null && mounted) setState(() => _vendorId = id);
  }

  Future<String?> _ask(String title, String label) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: SizedBox(
          width: 360,
          child: TextField(
            key: const ValueKey('entry-ask'),
            controller: c,
            autofocus: true,
            decoration: InputDecoration(labelText: label),
            onSubmitted: (v) => Navigator.pop(context, v.trim()),
          ),
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('entry-ask-ok'),
            onPressed: () => Navigator.pop(context, c.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  String _newName = '';

  Future<void> _addCustomer() async {
    final v = await _ask('New customer or agent', 'Name');
    if (!mounted) return;
    setState(() {
      if (v != null && v.length >= 2) _newName = v;
      _customer.text = v != null && v.length >= 2 ? v : '';
    });
  }

  Future<void> _addVisaType() async {
    final v = await _ask(
      'New visa type',
      'Visa type, for example Medical visa',
    );
    if (v == null || v.isEmpty || !mounted) return;
    final said = await ref.read(entryTypeAdderProvider)(visaType: v);
    if (!mounted) return;
    setState(() {
      _error = said;
      if (said.isEmpty) _ctl('visaType').text = v;
    });
  }

  Future<void> _addServiceType() async {
    final made = await showDialog<String>(
      context: context,
      builder: (_) => const _NewTypeDialog(),
    );
    if (made != null && mounted) setState(() => _service = made);
  }

  /// A date box the height of every other box; it opens the calendar.
  Widget _dateBox({
    required Key key,
    required String label,
    required String iso,
    required ValueChanged<DateTime> onPicked,
    DateTime? first,
    DateTime? last,
  }) {
    final from = first ?? DateTime(2020);
    final to = last ?? DateTime(2035);
    var start = DateTime.tryParse(iso) ?? DateTime.now();
    if (start.isBefore(from)) start = from;
    if (start.isAfter(to)) start = to;
    return InkWell(
      key: key,
      borderRadius: BorderRadius.circular(8),
      onTap: () async {
        final d = await showDatePicker(
          context: context,
          initialDate: start,
          firstDate: from,
          lastDate: to,
        );
        if (d != null) onPicked(d);
      },
      child: InputDecorator(
        isEmpty: iso.isEmpty,
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.event_outlined, size: 18),
        ),
        child: Text(
          _niceDate(iso),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppType.body(),
        ),
      ),
    );
  }

  Widget _chip({
    required Key key,
    required IconData icon,
    required String label,
    required bool on,
    required VoidCallback onTap,
  }) => Material(
    key: key,
    color: on ? cc.ink900 : cc.surface,
    shape: StadiumBorder(
      side: BorderSide(color: on ? cc.ink900 : cc.lineStrong),
    ),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: on ? cc.gold300 : cc.textSecondary),
            const SizedBox(width: 7),
            Text(
              label,
              style: AppType.bodySmall(
                color: on ? cc.onAccent : cc.textPrimary,
              ).copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _figure(String label, String value, {Color? color}) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: '$label  ',
          style: AppType.bodySmall(color: cc.textTertiary),
        ),
        TextSpan(
          text: value,
          style: AppType.bodySmall(color: color ?? cc.textPrimary).copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );

  Widget _section(String title, IconData icon, Widget child) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
    decoration: BoxDecoration(
      color: cc.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: cc.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 15, color: cc.accentStrong),
            const SizedBox(width: 8),
            Text(
              title,
              style: AppType.eyebrow(
                color: cc.textSecondary,
              ).copyWith(fontSize: 10.5, letterSpacing: 1.4),
            ),
          ],
        ),
        const SizedBox(height: 14),
        child,
      ],
    ),
  );

  Widget _field(EntryField f, List<String> visaTypes) {
    final c = _ctl(f.key);
    final label = '${f.label}${f.required ? ' *' : ''}';
    final key = ValueKey('entry-${f.key}');
    switch (f.type) {
      case 'date':
        return _dateBox(
          key: key,
          label: label,
          iso: c.text,
          first: f.key == 'checkOut' || f.key == 'returnDate'
              ? DateTime.tryParse(
                  _ctl(f.key == 'checkOut' ? 'checkIn' : 'travelDate').text,
                )
              : null,
          onPicked: (d) => setState(() => c.text = _iso(d)),
        );
      case 'int':
        return TextField(
          key: key,
          controller: c,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(labelText: label),
        );
      case 'airport':
        // The menu opens on the busiest airports and narrows to
        // whatever is typed, by city or by code, over the whole list.
        DropdownMenuEntry<Airport> entry(Airport x) => DropdownMenuEntry(
          value: x,
          label: x.short,
          trailingIcon: Text(x.country),
        );
        return LayoutBuilder(
          builder: (context, box) => DropdownMenu<Airport>(
            key: key,
            controller: c,
            width: box.maxWidth,
            menuHeight: 280,
            enableFilter: true,
            requestFocusOnTap: true,
            label: Text(label),
            hintText: 'Lahore or LHE',
            filterCallback: (entries, typed) => [
              for (final x in matchingAirports(_airports, typed, max: 12))
                entry(x),
            ],
            dropdownMenuEntries: [
              for (final code in _commonAirports)
                for (final x in _airports.where((x) => x.code == code))
                  entry(x),
            ],
          ),
        );
      case 'visaType':
        return LayoutBuilder(
          builder: (context, box) => DropdownMenu<String>(
            key: key,
            controller: c,
            width: box.maxWidth,
            enableFilter: true,
            requestFocusOnTap: true,
            label: Text(label),
            onSelected: (v) {
              if (v == '+') {
                c.clear();
                _addVisaType();
              }
            },
            dropdownMenuEntries: [
              for (final v in visaTypes) DropdownMenuEntry(value: v, label: v),
              const DropdownMenuEntry(
                value: '+',
                label: 'Add a new visa type…',
                leadingIcon: Icon(Icons.add, size: 18),
              ),
            ],
          ),
        );
      default:
        return TextField(
          key: key,
          controller: c,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(labelText: label),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final book =
        ref.watch(entryTypeBookProvider).value ?? const EntryTypeBook();
    final type = book.types.firstWhere(
      (t) => t.id == _service,
      orElse: () => book.types.first,
    );
    final parties = [
      for (final p in ref.watch(partiesProvider).value ?? const <Party>[])
        if (p.enabled && p.type != 'vendor') p,
    ];
    final amount = _saleTotal;
    final counts = _counts(type);
    // Kept loaded: the save checks it for a sale entered before.
    ref.watch(invoicesProvider);
    final wide = MediaQuery.sizeOf(context).width >= 560;
    final canCost = canAllocateCosts(ref.watch(staffSelfProvider).value);
    final rates = canCost ? ref.watch(rateTableProvider).value : null;
    final costService = type.dept.isEmpty ? _costService : type.dept;
    final allParties = ref.watch(partiesProvider).value ?? const <Party>[];
    final vendors = vendorsForService(
      [
        for (final p in allParties)
          if (p.type == 'vendor' && p.enabled) p,
      ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
      costService,
      servicesOf: (v) => v.services,
      all: costService.isEmpty,
      keep: (v) => v.id == _vendorId,
    );
    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: wide ? 32 : 10,
        vertical: wide ? 28 : 12,
      ),
      clipBehavior: Clip.antiAlias,
      backgroundColor: cc.paper,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              color: cc.surface,
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 16),
              child: Row(
                children: [
                  _Badge(entryIcon(type.id)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.vendorBill ? 'Vendor bill' : 'Service entry',
                          style: AppType.h3().copyWith(fontSize: 18),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.vendorBill
                              ? 'What the vendor billed for this service. '
                                    'Choose the agent or customer and add '
                                    'the margin to make the invoice in the '
                                    'same save — or leave them blank and '
                                    'save the vendor bill alone.'
                              : 'A sale on the customer\'s account, posted '
                                    'as a balanced entry.',
                          maxLines: 2,
                          style: AppType.bodySmall(color: cc.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('entry-close'),
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: cc.line),
            // Body
            Flexible(
              child: Theme(
                // Every box in the form is the same height, whatever its kind.
                data: Theme.of(context).copyWith(
                  visualDensity: VisualDensity.standard,
                  inputDecorationTheme: Theme.of(context).inputDecorationTheme
                      .copyWith(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                        constraints: const BoxConstraints(
                          minHeight: 48,
                          maxHeight: 48,
                        ),
                        suffixIconConstraints: const BoxConstraints(
                          minWidth: 40,
                          minHeight: 40,
                        ),
                      ),
                ),
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 20 : 12,
                    16,
                    wide ? 20 : 12,
                    4,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 2, bottom: 10),
                        child: Text(
                          widget.vendorBill ? 'SERVICE' : 'WHAT WAS SOLD',
                          style: AppType.eyebrow(
                            color: cc.textTertiary,
                          ).copyWith(fontSize: 10.5, letterSpacing: 1.4),
                        ),
                      ),
                      Wrap(
                        key: const ValueKey('entry-service'),
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final t in book.types)
                            _chip(
                              key: ValueKey('entry-service-${t.id}'),
                              icon: entryIcon(t.id),
                              label: t.label,
                              on: t.id == type.id,
                              onTap: () => setState(() {
                                _service = t.id;
                                _error = '';
                              }),
                            ),
                          _chip(
                            key: const ValueKey('entry-service-new'),
                            icon: Icons.add,
                            label: 'New service type',
                            on: false,
                            onTap: () => _addServiceType().ignore(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      LayoutBuilder(
                        builder: (context, box) {
                          const gap = 14.0;
                          // The section's own padding and border: 34.
                          final inner = box.maxWidth - 34;
                          final two = inner >= 440;
                          final w = two ? (inner - gap) / 2 : inner;
                          Widget cell(Widget child) =>
                              SizedBox(width: w, child: child);
                          Widget grid(List<Widget> cells) => Wrap(
                            spacing: gap,
                            runSpacing: gap,
                            children: cells,
                          );
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (_lines.isNotEmpty) ...[
                                _section(
                                  'SERVICES ON THIS SALE',
                                  Icons.playlist_add_check,
                                  Column(children: [
                                    for (final (i, l) in _lines.indexed)
                                      ListTile(
                                        key: ValueKey('entry-line-$i'),
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        title: Text(l.item.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis),
                                        subtitle: Text(
                                          l.vendorId.isEmpty
                                              ? 'Sale ${moneyPkr(l.item.totalPkr)}  ·  cost not entered'
                                              : 'Sale ${moneyPkr(l.item.totalPkr)}  ·  cost '
                                                  '${moneyPkr(l.costPkr)} to '
                                                  '${allParties.where((p) => p.id == l.vendorId).firstOrNull?.name ?? 'vendor'}',
                                        ),
                                        trailing: IconButton(
                                          key: ValueKey('entry-line-remove-$i'),
                                          tooltip: 'Remove this service',
                                          icon: const Icon(
                                              Icons.delete_outline,
                                              size: 20),
                                          onPressed: () => setState(
                                              () => _lines.removeAt(i)),
                                        ),
                                      ),
                                  ]),
                                ),
                                const SizedBox(height: 16),
                              ],
                              _section(
                                widget.vendorBill ? 'AGENT / CUSTOMER · OPTIONAL' : 'CUSTOMER',
                                Icons.person_outline,
                                grid([
                                  cell(
                                    SearchPickerField(
                                      key: ValueKey(
                                          'entry-customer-$_newName'),
                                      label: widget.vendorBill ? 'Agent or customer (optional)' : 'Customer or agent *',
                                      hint: 'Choose a customer or agent',
                                      icon: Icons.business_outlined,
                                      value: _customer.text,
                                      addLabel:
                                          'Add a new customer or agent…',
                                      options: [
                                        if (_newName.isNotEmpty)
                                          PickOption(_newName, _newName,
                                              tag: 'New'),
                                        for (final p in parties)
                                          if (p.name != _newName)
                                            PickOption(p.name, p.name,
                                                subtitle: [
                                                  if (p.code.isNotEmpty)
                                                    p.code,
                                                  if (p.phone.isNotEmpty)
                                                    p.phone,
                                                ].join(' · '),
                                                tag: p.type == 'agent'
                                                    ? 'Agent'
                                                    : 'Customer'),
                                      ],
                                      onChanged: (v) {
                                        if (v == kPickerAddNew) {
                                          return _addCustomer().ignore();
                                        }
                                        setState(() {
                                          _customer.text = v;
                                          _agent = parties.any((p) =>
                                              p.name == v &&
                                              p.type == 'agent');
                                        });
                                      },
                                    ),
                                  ),
                                  cell(
                                    Container(
                                      key: const ValueKey('entry-party-type'),
                                      height: 48,
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: cc.mist,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: cc.line),
                                      ),
                                      child: Row(
                                        children: [
                                          for (final (agent, text) in const [
                                            (false, 'Customer'),
                                            (true, 'Travel agent'),
                                          ])
                                            Expanded(
                                              child: Material(
                                                color: _agent == agent
                                                    ? cc.surface
                                                    : Colors.transparent,
                                                elevation: _agent == agent
                                                    ? 1
                                                    : 0,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                child: InkWell(
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                  onTap: () => setState(
                                                    () => _agent = agent,
                                                  ),
                                                  child: Center(
                                                    child: Text(
                                                      text,
                                                      style:
                                                          AppType.bodySmall(
                                                            color:
                                                                _agent == agent
                                                                ? cc.textPrimary
                                                                : cc.textSecondary,
                                                          ).copyWith(
                                                            fontWeight:
                                                                FontWeight.w600,
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ]),
                              ),
                              _section(
                                '${type.label.toUpperCase()} DETAILS',
                                entryIcon(type.id),
                                grid([
                                  for (final f in type.fields)
                                    cell(
                                      KeyedSubtree(
                                        key: ValueKey(
                                          'cell-$_service-${f.key}',
                                        ),
                                        child: _field(f, book.visaTypes),
                                      ),
                                    ),
                                ]),
                              ),
                              _section(
                                'AMOUNT',
                                Icons.payments_outlined,
                                grid([
                                  // Sold in SAR, USD…: the amount and
                                  // ROE fill the rupee box below.
                                  SizedBox(
                                    width: inner,
                                    child: FxConvert(
                                      key: ValueKey('entry-sale-fx-${_lines.length}'),
                                      what: 'Sale',
                                      pkr: _amount,
                                      kind: _pricingKind[type.id] ?? 'other',
                                      counts: counts,
                                      onChanged: (fx) =>
                                          setState(() => _saleFx = fx),
                                    ),
                                  ),
                                  if (type.id == 'hotel')
                                    SizedBox(
                                      width: inner,
                                      child: Text(
                                        'Nights: ${counts['nights']}  ·  '
                                        'Rooms: ${counts['rooms']}  ·  '
                                        'Persons: ${counts['persons']}',
                                        key: const ValueKey('entry-counts'),
                                        style: AppType.bodySmall(
                                            color: cc.textSecondary),
                                      ),
                                    ),
                                  cell(
                                    TextField(
                                      key: const ValueKey('entry-amount'),
                                      controller: _amount,
                                      keyboardType: TextInputType.number,
                                      inputFormatters: [_RupeeFormatter()],
                                      textInputAction: TextInputAction.next,
                                      onChanged: (_) => setState(() {}),
                                      style: AppType.body().copyWith(
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                      decoration: InputDecoration(
                                        labelText: widget.vendorBill ? 'Sale amount (optional)' : 'Sale amount *',
                                        prefixText: 'PKR  ',
                                      ),
                                    ),
                                  ),
                                  if (widget.vendorBill)
                                    cell(
                                      TextField(
                                        key: const ValueKey('entry-margin'),
                                        controller: _margin,
                                        keyboardType: TextInputType.number,
                                        inputFormatters: [_RupeeFormatter()],
                                        textInputAction: TextInputAction.next,
                                        onChanged: (_) =>
                                            setState(_applyMargin),
                                        decoration: const InputDecoration(
                                          labelText:
                                              'Margin (optional)',
                                          prefixText: 'PKR  ',
                                          helperText:
                                              'Sale = cost + margin',
                                        ),
                                      ),
                                    ),
                                  cell(
                                    TextField(
                                      key: const ValueKey('entry-extra'),
                                      controller: _extra,
                                      keyboardType: TextInputType.number,
                                      inputFormatters: [_RupeeFormatter()],
                                      onChanged: (_) => setState(() {}),
                                      decoration: const InputDecoration(
                                        labelText: 'Additional charges',
                                        prefixText: 'PKR  ',
                                      ),
                                    ),
                                  ),
                                  cell(
                                    TextField(
                                      key: const ValueKey('entry-discount'),
                                      controller: _discount,
                                      keyboardType: TextInputType.number,
                                      inputFormatters: [_RupeeFormatter()],
                                      onChanged: (_) => setState(() {}),
                                      decoration: const InputDecoration(
                                        labelText: 'Discount',
                                        prefixText: 'PKR  ',
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: inner,
                                    child: Text(
                                      'Sale posts to: Accounts receivable › '
                                      '${_agent ? 'Travel agents (B2B)' : 'Customers (B2C)'}'
                                      '${_customer.text.trim().isEmpty ? '' : ' › ${_customer.text.trim()}'}.'
                                      '${_locked ? '  Vendor bill posts to: Accounts payable › ${allParties.where((p) => p.id == widget.vendorId).firstOrNull?.name ?? 'vendor'}.' : ''}',
                                      key: const ValueKey('entry-accounts'),
                                      style: AppType.bodySmall(
                                          color: cc.textSecondary),
                                    ),
                                  ),
                                  SizedBox(
                                    width: inner,
                                    child: Text(
                                      'Invoice total: ${moneyPkr(amount)}'
                                      '${amount != _saleBase ? '  (sale ${moneyPkr(_saleBase)} + charges − discount)' : ''}',
                                      key: const ValueKey('entry-final'),
                                      style: AppType.body().copyWith(
                                          fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                  cell(
                                    _dateBox(
                                      key: const ValueKey('entry-posting-date'),
                                      label: 'Entry date',
                                      iso: _iso(_date),
                                      last: DateTime.now(),
                                      onPicked: (d) =>
                                          setState(() => _date = d),
                                    ),
                                  ),
                                  SizedBox(
                                    width: inner,
                                    child: TextField(
                                      key: const ValueKey('entry-note'),
                                      controller: _note,
                                      decoration: const InputDecoration(
                                        labelText: 'Note (optional)',
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: inner,
                                    child: AttachDocumentsField(
                                      key: const ValueKey('entry-files'),
                                      files: _files,
                                      label: 'Attach documents: passport, '
                                          'ticket, visa, voucher (optional)',
                                    ),
                                  ),
                                ]),
                              ),
                              if (canCost)
                                _section(
                                  widget.vendorBill
                                      ? 'VENDOR BILL  ·  WHAT THE VENDOR BILLED'
                                      : 'VENDOR & COST  ·  OPTIONAL, CAN BE ADDED LATER',
                                  Icons.storefront_outlined,
                                  grid([
                                    if (_locked)
                                      cell(
                                        InputDecorator(
                                          key: const ValueKey(
                                              'entry-vendor-locked'),
                                          decoration: const InputDecoration(
                                              labelText: 'Vendor'),
                                          child: Text(
                                            allParties
                                                    .where((p) =>
                                                        p.id == widget.vendorId)
                                                    .firstOrNull
                                                    ?.name ??
                                                'Vendor',
                                          ),
                                        ),
                                      )
                                    else
                                    cell(
                                      SearchPickerField(
                                        key: ValueKey(
                                          'entry-vendor-$_vendorId-${vendors.length}',
                                        ),
                                        label: 'Vendor',
                                        hint: 'Choose a vendor',
                                        icon: Icons.storefront_outlined,
                                        value: _vendorId,
                                        addLabel: 'Add a new vendor…',
                                        options: [
                                          for (final v in vendors)
                                            PickOption(v.id, v.name,
                                                subtitle: v.code,
                                                tag: 'Vendor'),
                                        ],
                                        onChanged: (v) {
                                          if (v == kPickerAddNew) {
                                            return _addVendor(costService)
                                                .ignore();
                                          }
                                          setState(() => _vendorId = v);
                                        },
                                      ),
                                    ),
                                    cell(
                                      DropdownMenu<String>(
                                        key: const ValueKey('entry-currency'),
                                        width: w,
                                        label: const Text('Vendor billed in'),
                                        initialSelection: _currency,
                                        onSelected: (v) {
                                          setState(() {
                                            _currency = v ?? 'PKR';
                                            final r =
                                                rates
                                                    ?.rows[_currency]
                                                    ?.market ??
                                                0;
                                            _rate.text =
                                                _currency == 'PKR' || r <= 0
                                                ? ''
                                                : '$r';
                                          });
                                          _dailyRoe(_currency);
                                        },
                                        dropdownMenuEntries: const [
                                          DropdownMenuEntry(
                                            value: 'PKR',
                                            label: 'PKR  ·  Pakistani rupee',
                                          ),
                                          DropdownMenuEntry(
                                            value: 'SAR',
                                            label: 'SAR  ·  Saudi riyal',
                                          ),
                                          DropdownMenuEntry(
                                            value: 'USD',
                                            label: 'USD  ·  US dollar',
                                          ),
                                          DropdownMenuEntry(
                                            value: 'AED',
                                            label: 'AED  ·  UAE dirham',
                                          ),
                                        ],
                                      ),
                                    ),
                                    cell(
                                      DropdownButtonFormField<String>(
                                        key: const ValueKey('entry-cost-basis'),
                                        initialValue: _costBasis,
                                        isExpanded: true,
                                        decoration: const InputDecoration(
                                            labelText: 'Cost is charged'),
                                        items: [
                                          for (final b in pricingBasesFor(
                                              _pricingKind[type.id] ??
                                                  'other'))
                                            if (b.id != kPaxTypeBasis.id)
                                            DropdownMenuItem(
                                                value: b.id,
                                                child: Text(b.label)),
                                        ],
                                        onChanged: (v) => setState(() {
                                          _costBasis = v ?? 'total';
                                          _workCost(type);
                                        }),
                                      ),
                                    ),
                                    if (_costBasis != 'total')
                                      cell(
                                        TextField(
                                          key: const ValueKey('entry-cost-unit'),
                                          controller: _costUnit,
                                          keyboardType: const TextInputType
                                              .numberWithOptions(decimal: true),
                                          onChanged: (_) => setState(
                                              () => _workCost(type)),
                                          decoration: InputDecoration(
                                            labelText: 'Rate ($_currency)',
                                          ),
                                        ),
                                      ),
                                    if (_costBasis != 'total')
                                      SizedBox(
                                        width: inner,
                                        child: Text(
                                          priceBreakdown(
                                                      parseAmount(_costUnit
                                                              .text) ??
                                                          0,
                                                      pricingBasis(_costBasis),
                                                      counts,
                                                      _currency)
                                                  .isEmpty
                                              ? 'Fill ${pricingBasis(_costBasis).factors.join(' and ')} above and the rate: the cost is worked out.'
                                              : priceBreakdown(
                                                  parseAmount(
                                                          _costUnit.text) ??
                                                      0,
                                                  pricingBasis(_costBasis),
                                                  counts,
                                                  _currency),
                                          key: const ValueKey(
                                              'entry-cost-breakdown'),
                                          style: AppType.bodySmall(
                                              color: cc.textSecondary),
                                        ),
                                      ),
                                    cell(
                                      TextField(
                                        key: const ValueKey('entry-cost'),
                                        readOnly: _costBasis != 'total',
                                        controller: _cost,
                                        keyboardType: TextInputType.number,
                                        inputFormatters: [_RupeeFormatter()],
                                        onChanged: (_) => setState(() {
                                          _costLastEdited = 'fx';
                                          _syncCostPkrBox();
                                          _applyMargin();
                                        }),
                                        decoration: InputDecoration(
                                          labelText: 'Cost',
                                          prefixText: '$_currency  ',
                                        ),
                                      ),
                                    ),
                                    if (_currency != 'PKR')
                                      cell(
                                        TextField(
                                          key: const ValueKey('entry-rate'),
                                          controller: _rate,
                                          keyboardType:
                                              const TextInputType.numberWithOptions(
                                                decimal: true,
                                              ),
                                          inputFormatters: [
                                            FilteringTextInputFormatter.allow(
                                              RegExp(r'[0-9.]'),
                                            ),
                                          ],
                                          onChanged: (_) => setState(() {
                                            if (_costLastEdited == 'pkr') {
                                              _syncCostFromPkr();
                                            } else {
                                              _syncCostPkrBox();
                                            }
                                            _applyMargin();
                                          }),
                                          decoration: InputDecoration(
                                            labelText:
                                                'Rate of exchange (PKR per 1 $_currency)',
                                          ),
                                        ),
                                      ),
                                    if (_currency != 'PKR')
                                      cell(
                                        TextField(
                                          key: const ValueKey(
                                            'entry-cost-pkr-box',
                                          ),
                                          controller: _costPkrBox,
                                          keyboardType: TextInputType.number,
                                          inputFormatters: [
                                            _RupeeFormatter(),
                                          ],
                                          onChanged: (_) => setState(() {
                                            _costLastEdited = 'pkr';
                                            _syncCostFromPkr();
                                            _applyMargin();
                                          }),
                                          decoration: const InputDecoration(
                                            labelText: 'Cost (PKR)',
                                            prefixText: 'PKR  ',
                                          ),
                                        ),
                                      ),
                                    // After the boxes, never before: a line
                                    // appearing above them moved the Cost box
                                    // and it lost the cursor after one digit.
                                    if (_currency != 'PKR' && _costPkr > 0)
                                      SizedBox(
                                        width: inner,
                                        child: Text(
                                          '$_currency ${_cost.text} at ROE '
                                          '${_rate.text} = ${moneyPkr(_costPkr)}',
                                          key: const ValueKey('entry-cost-pkr'),
                                          style: AppType.bodySmall(
                                              color: cc.textSecondary),
                                        ),
                                      ),
                                    if (type.dept.isEmpty)
                                      cell(
                                        DropdownMenu<String>(
                                          key: const ValueKey(
                                            'entry-cost-service',
                                          ),
                                          width: w,
                                          label: const Text(
                                            'Cost counted under',
                                          ),
                                          initialSelection: _costService.isEmpty
                                              ? null
                                              : _costService,
                                          onSelected: (v) => setState(
                                            () => _costService = v ?? '',
                                          ),
                                          dropdownMenuEntries: [
                                            for (final e
                                                in kCostServices.entries)
                                              DropdownMenuEntry(
                                                value: e.key,
                                                label: e.value,
                                              ),
                                          ],
                                        ),
                                      ),
                                    SizedBox(
                                      width: inner,
                                      child: Container(
                                        key: const ValueKey('entry-profit'),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: cc.mist,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Wrap(
                                          spacing: 24,
                                          runSpacing: 6,
                                          children: [
                                            _figure('Sale', moneyPkr(amount)),
                                            _figure(
                                              'Cost',
                                              _costPkr > 0
                                                  ? moneyPkr(_costPkr)
                                                  : 'Not entered',
                                            ),
                                            ProfitOnly(
                                              child: _figure(
                                                'Profit',
                                                _costPkr > 0 && amount > 0
                                                    ? '${moneyPkr(amount - _costPkr)}'
                                                          '  (${((amount - _costPkr) / amount * 100).round()}%)'
                                                    : '—',
                                                color:
                                                    _costPkr > 0 &&
                                                        amount < _costPkr
                                                    ? cc.error
                                                    : cc.success,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ]),
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Footer: the message or the running total, then the actions.
            Divider(height: 1, color: cc.line),
            Container(
              color: cc.surface,
              padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
              child: Builder(
                builder: (context) {
                  final info = SizedBox(
                    height: 48,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _error.isNotEmpty
                          ? Row(
                              children: [
                                Icon(
                                  Icons.error_outline,
                                  size: 17,
                                  color: cc.error,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _error,
                                    key: const ValueKey('entry-error'),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppType.bodySmall(color: cc.error),
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _lines.isEmpty
                                      ? type.label
                                      : '${_lines.length} added + ${type.label}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppType.bodySmall(
                                    color: cc.textSecondary,
                                  ),
                                ),
                                Text(
                                  amount + _lines.fold<num>(0, (t, l) => t + l.item.totalPkr) > 0
                                      ? moneyPkr(amount + _lines.fold<num>(0, (t, l) => t + l.item.totalPkr))
                                      : 'PKR —',
                                  key: const ValueKey('entry-total'),
                                  maxLines: 1,
                                  style: AppType.body().copyWith(
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                    ),
                  );
                  final actions = <Widget>[
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      key: const ValueKey('entry-add-line'),
                      onPressed: _saving ? null : () => _addLine(type),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add another service'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      key: const ValueKey('entry-save'),
                      onPressed: _saving ? null : () => _save(type),
                      icon: _saving
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check, size: 18),
                      label: Text(
                        _saving
                            ? 'Saving…'
                            : widget.vendorBill
                            ? (_customer.text.trim().isEmpty
                                  ? 'Save vendor bill'
                                  : 'Save invoice + vendor bill')
                            : 'Save entry',
                      ),
                    ),
                  ];
                  return wide
                      ? Row(
                          children: [
                            Expanded(child: info),
                            const SizedBox(width: 12),
                            ...actions,
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            info,
                            const SizedBox(height: 8),
                            Wrap(
                              alignment: WrapAlignment.end,
                              runSpacing: 8,
                              children: actions,
                            ),
                          ],
                        );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NewTypeDialog extends ConsumerStatefulWidget {
  const _NewTypeDialog();
  @override
  ConsumerState<_NewTypeDialog> createState() => _NewTypeState();
}

class _NewTypeState extends ConsumerState<_NewTypeDialog> {
  final _name = TextEditingController();
  final _fields = TextEditingController();
  String _dept = '';
  String _error = '';
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _fields.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final labels = [
      for (final l in _fields.text.split(RegExp(r'[\n,]')))
        if (l.trim().isNotEmpty) l.trim(),
    ];
    if (_name.text.trim().length < 2 || labels.isEmpty) {
      return setState(
        () => _error = 'Give the service a name and at least one field.',
      );
    }
    setState(() => _saving = true);
    final said = await ref.read(entryTypeAdderProvider)(
      type: {
        'label': _name.text.trim(),
        'dept': _dept,
        'fields': [
          for (final l in labels) {'label': l, 'type': fieldTypeForLabel(l)},
        ],
      },
    );
    if (!mounted) return;
    if (said.isNotEmpty) {
      return setState(() {
        _saving = false;
        _error = said;
      });
    }
    // The new type arrives through the settings stream; find its id.
    final name = _name.text.trim().toLowerCase();
    final nav = Navigator.of(context);
    for (var i = 0; i < 20 && mounted; i++) {
      final book = ref.read(entryTypeBookProvider).value;
      final made = book?.custom
          .where((t) => t.label.toLowerCase() == name)
          .firstOrNull;
      if (made != null) return nav.pop(made.id);
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    if (mounted) nav.pop();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('New service type'),
    content: SingleChildScrollView(child: SizedBox(
      width: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('newtype-name'),
            controller: _name,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Service name *',
              hintText: 'Travel insurance',
            ),
          ),
          const SizedBox(height: 14),
          DropdownMenu<String>(
            key: const ValueKey('newtype-dept'),
            width: 440,
            label: const Text('Its sales are counted under'),
            initialSelection: _dept,
            onSelected: (v) => _dept = v ?? '',
            dropdownMenuEntries: [
              for (final d in kEntryDepartments.entries)
                DropdownMenuEntry(value: d.key, label: d.value),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            key: const ValueKey('newtype-fields'),
            controller: _fields,
            minLines: 4,
            maxLines: 8,
            decoration: const InputDecoration(
              labelText: 'Its fields, one per line *',
              alignLabelWithHint: true,
              hintText: 'Traveller name\nPolicy number\nStart date',
              helperText:
                  'A field with "date" in its name gets a '
                  'calendar; "nights", "rooms" or "passengers" take '
                  'numbers.',
            ),
          ),
          SizedBox(
            height: 36,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _error,
                key: const ValueKey('newtype-error'),
                style: AppType.bodySmall(color: cc.error),
              ),
            ),
          ),
        ],
      ),
    )),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('newtype-save'),
        onPressed: _saving ? null : _save,
        child: Text(_saving ? 'Adding…' : 'Add service type'),
      ),
    ],
  );
}

String _serviceOfDept(String dept) => switch (dept) {
  'ticketing' => 'ticket',
  'visas' => 'visa',
  'umrah' => 'umrah',
  'hotels' => 'hotel',
  'transport' => 'transport',
  'tours' => 'tour',
  _ => '',
};

/// Every sale, newest first, whichever door it came through: each is
/// ONE invoice, shown with what was sold, what is still owed and (for
/// Accounts) what it cost. Entries made before invoices carried them
/// stay listed as they were saved.
class ServiceEntryList extends ConsumerStatefulWidget {
  const ServiceEntryList({super.key, this.max = 30});
  final int max;

  @override
  ConsumerState<ServiceEntryList> createState() => _EntryListState();
}

class _EntryListState extends ConsumerState<ServiceEntryList> {
  String _q = '';
  String _state = 'all';

  Future<void> _void(FinTxn t) async {
    if (await refuseIfApplied(context, ref, [t])) return;
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Void ${t.refNo}?'),
        content: const Text(
          'It leaves every balance and report and '
          'stays here, struck through, for the audit trail.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('entry-void-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Void'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await runGuarded(
      context,
      () => ref.read(adminRepoProvider).saveDoc('finTxns', t.id, {
        'voided': true,
      }, logAs: 'Entry ${t.refNo} voided'),
    );
  }

  Widget _row({
    required Key key,
    required String service,
    required String who,
    required String pill,
    required List<({String l, String v})> details,
    required String meta,
    required num amountPkr,
    required Widget status,
    required bool struck,
    String money = '',
    Color? moneyColor,
    List<Widget> actions = const [],
  }) => LayoutBuilder(
    builder: (context, box) {
      final narrow = box.maxWidth < 760;
      final strike = struck ? TextDecoration.lineThrough : null;
      final whoBlock = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                who,
                style: AppType.body().copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  decoration: strike,
                ),
              ),
              if (pill.isNotEmpty) _Pill(pill, cc.info),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.bodySmall(
              color: cc.textTertiary,
            ).copyWith(fontSize: 11.5),
          ),
        ],
      );
      final detailBlock = Wrap(
        spacing: 14,
        runSpacing: 2,
        children: [
          for (final d in details)
            Text.rich(
              TextSpan(
                children: [
                  if (d.l.isNotEmpty)
                    TextSpan(
                      text: '${d.l}  ',
                      style: AppType.bodySmall(
                        color: cc.textTertiary,
                      ).copyWith(fontSize: 12),
                    ),
                  TextSpan(
                    text: _niceDate(d.v),
                    style: AppType.bodySmall(
                      color: cc.textPrimary,
                    ).copyWith(fontSize: 12),
                  ),
                ],
              ),
            ),
        ],
      );
      final statusBlock = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          status,
          if (money.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              money,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppType.bodySmall(
                color: moneyColor ?? cc.textSecondary,
              ).copyWith(fontSize: 11.5),
            ),
          ],
        ],
      );
      final amount = Text(
        narrow
            ? moneyPkr(amountPkr)
            : moneyPkr(amountPkr).replaceFirst('PKR ', ''),
        style: AppType.body().copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          decoration: strike,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
      return Opacity(
        opacity: struck ? .6 : 1,
        child: Container(
          key: key,
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: cc.line)),
          ),
          child: narrow
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Badge(entryIcon(service), size: 32),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          whoBlock,
                          if (details.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            detailBlock,
                          ],
                          const SizedBox(height: 8),
                          amount,
                          const SizedBox(height: 4),
                          statusBlock,
                          if (actions.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Wrap(spacing: 4, children: actions),
                            ),
                        ],
                      ),
                    ),
                  ],
                )
              : Row(
                  children: [
                    _Badge(entryIcon(service), size: 32),
                    const SizedBox(width: 12),
                    Expanded(flex: 5, child: whoBlock),
                    const SizedBox(width: 12),
                    Expanded(flex: 6, child: detailBlock),
                    const SizedBox(width: 12),
                    SizedBox(width: 176, child: statusBlock),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 110,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: amount,
                      ),
                    ),
                    SizedBox(
                      width: 132,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: actions,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final txns = ref.watch(finTxnsProvider).value ?? const <FinTxn>[];
    final invoices = [
      for (final i in ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[])
        if (i.kind == 'invoice') i,
    ];
    final names = {
      for (final p in ref.watch(partiesProvider).value ?? const <Party>[])
        p.id: p.name,
    };
    final canVoid = ref.watch(finPermsProvider).can('void');
    final canCost = canAllocateCosts(ref.watch(staffSelfProvider).value);
    final costs = canCost ? ledgerCostByInvoice(txns) : const <String, num>{};
    final q = _q.trim().toLowerCase();
    bool hit(Iterable<String> words) =>
        q.isEmpty || words.join(' ').toLowerCase().contains(q);

    final rows = <(DateTime, Widget, num, String)>[
      for (final i in invoices)
        if (hit([
          i.customerName,
          i.agencyName,
          i.number,
          i.serviceCategory,
          for (final it in i.items) ...[it.title, for (final d in it.details) d.value],
        ]))
          (
            i.createdAt ?? DateTime(2000),
            () {
              final cancelled = i.status == 'cancelled';
              final cost = costs[i.number] ?? 0;
              final due = i.balancePkr;
              return _row(
                key: ValueKey('entry-row-${i.number}'),
                service: _serviceOfDept(i.dept),
                who: i.customerName,
                pill: i.serviceCategory.isNotEmpty
                    ? i.serviceCategory
                    : (kEntryDepartments[i.dept] ?? ''),
                details: [
                  for (final it in i.items.take(2))
                    if (it.details.isNotEmpty)
                      for (final d in it.details) (l: d.label, v: d.value)
                    else
                      (l: '', v: it.title),
                  if (i.items.length > 2)
                    (l: '', v: '+${i.items.length - 2} more lines'),
                ],
                meta:
                    '${i.number}  ·  '
                    '${i.createdAt == null ? '' : _niceDate(_iso(i.createdAt!))}'
                    '${i.createdBy.isEmpty ? '' : '  ·  ${i.createdBy}'}',
                amountPkr: i.totalPkr,
                struck: cancelled,
                status: cancelled
                    ? _Pill('Cancelled', cc.error)
                    : due <= 0
                    ? _Pill('Paid', cc.success)
                    : i.paidPkr > 0
                    ? _Pill('Balance ${moneyPkr(due)}', cc.warning)
                    : _Pill('Unpaid', cc.warning),
                money: !canCost || cancelled
                    ? ''
                    : cost > 0
                    ? ref.watch(profitVisibleProvider)
                          ? 'Cost ${moneyPkr(cost)}  ·  Profit '
                                '${moneyPkr(i.revenuePkr - cost)}'
                          : 'Cost ${moneyPkr(cost)}'
                    : 'Cost not entered',
                moneyColor: cost > 0 ? cc.textSecondary : cc.warning,
                actions: [
                  DocumentsIconButton(
                      link: DocLink('invoice', i.number,
                          '${i.number} · ${i.customerName}'),
                      category: documentCategoryForService(i.serviceCategory),
                      title: 'Files · ${i.number}',
                      partyName: i.customerName),
                  if (!cancelled && due > 0)
                    IconButton(
                      key: ValueKey('entry-receive-${i.number}'),
                      tooltip: 'Receive payment',
                      icon: const Icon(Icons.payments_outlined, size: 18),
                      onPressed: () => receivePaymentOn(context, ref, i),
                    ),
                  if (canCost && !cancelled)
                    IconButton(
                      key: ValueKey('entry-cost-${i.number}'),
                      tooltip: 'Costs and vendors',
                      icon: const Icon(Icons.storefront_outlined, size: 18),
                      onPressed: () => showInvoiceCosts(context, i),
                    ),
                ],
              );
            }(),
            i.status == 'cancelled' ? 0 : i.totalPkr,
            i.status == 'cancelled'
                ? 'void'
                : i.balancePkr <= 0
                ? 'paid'
                : i.paidPkr > 0
                ? 'part'
                : 'unpaid',
          ),
      for (final t in txns)
        // A sale entered before entries had an invoice. A vendor's cost
        // bill carries its service too (since 22 Dec, for the Vendor
        // bills sheet): it is money owed, never a sale of this list.
        if (t.service.isNotEmpty &&
            t.voucher == VoucherType.sale &&
            hit([
              t.serviceLabel,
              names[t.partyId] ?? '',
              t.refNo,
              for (final d in t.details) d.v,
            ]))
          (
            t.createdAt ?? t.date,
            _row(
              key: ValueKey('entry-row-${t.refNo}'),
              service: t.service,
              who: names[t.partyId] ?? 'Customer',
              pill: t.serviceLabel,
              details: t.details,
              meta:
                  '${t.refNo}  ·  ${_niceDate(_iso(t.date))}  ·  '
                  '${t.createdBy}',
              amountPkr: t.amountPkr,
              struck: t.voided,
              status: t.voided
                  ? _Pill('Voided', cc.error)
                  : t.approved
                  ? _Pill('Posted, no invoice', cc.success)
                  : _Pill('Awaiting approval', cc.warning),
              actions: [
                DocumentsIconButton(
                    link: DocLink('posting', t.refNo,
                        '${t.refNo} · ${names[t.partyId] ?? ''}'),
                    category: documentCategoryForService(t.service),
                    title: 'Files · ${t.refNo}',
                    partyId: t.partyId ?? '',
                    partyName: names[t.partyId] ?? ''),
                if (!t.voided && canVoid)
                  IconButton(
                    key: ValueKey('entry-void-${t.refNo}'),
                    tooltip: 'Void this entry (kept for audit)',
                    icon: const Icon(Icons.block_outlined, size: 18),
                    onPressed: () => _void(t),
                  ),
              ],
            ),
            t.voided ? 0 : t.amountPkr,
            t.voided
                ? 'void'
                : t.approved
                ? 'posted'
                : 'pending',
          ),
    ]..sort((a, b) => b.$1.compareTo(a.$1));

    final counts = <String, num>{};
    for (final r in rows) {
      counts[r.$4] = (counts[r.$4] ?? 0) + 1;
    }
    final shown = [
      for (final r in rows)
        if (_state == 'all' || r.$4 == _state) r,
    ];
    final total = shown.fold<num>(0, (sum, r) => sum + r.$3);
    const states = [
      ('all', 'All'),
      ('unpaid', 'Unpaid'),
      ('part', 'Part paid'),
      ('paid', 'Paid'),
      ('posted', 'Posted, no invoice'),
      ('pending', 'Awaiting approval'),
      ('void', 'Cancelled'),
    ];
    Widget head(String text, {bool right = false}) => Text(
      text.toUpperCase(),
      textAlign: right ? TextAlign.right : TextAlign.left,
      style: AppType.eyebrow(
        color: cc.textSecondary,
      ).copyWith(fontSize: 10.5, letterSpacing: .8),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 300,
                height: 40,
                child: TextField(
                  key: const ValueKey('entries-search'),
                  onChanged: (v) => setState(() => _q = v),
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Search customer, service or number',
                    prefixIcon: Icon(Icons.search, size: 18),
                  ),
                ),
              ),
              Wrap(
                key: const ValueKey('entries-status-filter'),
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (id, label) in states)
                    if (id == 'all' || (counts[id] ?? 0) > 0)
                      ChoiceChip(
                        key: ValueKey('entries-state-$id'),
                        selected: _state == id,
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          '$label  '
                          '${id == 'all' ? rows.length : counts[id]}',
                        ),
                        labelStyle: AppType.bodySmall(
                          color: _state == id ? cc.onAccent : cc.textSecondary,
                        ).copyWith(fontSize: 12, fontWeight: FontWeight.w600),
                        selectedColor: cc.ink800,
                        backgroundColor: cc.surface,
                        side: BorderSide(
                          color: _state == id ? cc.ink800 : cc.line,
                        ),
                        onSelected: (_) => setState(() => _state = id),
                      ),
                ],
              ),
              Text(
                '${shown.length} ${shown.length == 1 ? 'entry' : 'entries'}'
                '  ·  ${moneyPkr(total)}',
                key: const ValueKey('entries-total'),
                style: AppType.bodySmall(
                  color: cc.textSecondary,
                ).copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        LayoutBuilder(
          builder: (context, box) => box.maxWidth < 760 || shown.isEmpty
              ? Divider(height: 1, thickness: 1, color: cc.line)
              : Container(
                  height: 38,
                  padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
                  decoration: BoxDecoration(
                    color: cc.mist.withValues(alpha: .6),
                    border: Border.symmetric(
                      horizontal: BorderSide(color: cc.line),
                    ),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 44),
                      Expanded(flex: 5, child: head('Customer')),
                      const SizedBox(width: 12),
                      Expanded(flex: 6, child: head('Service details')),
                      const SizedBox(width: 12),
                      SizedBox(width: 176, child: head('Status')),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 110,
                        child: head('Amount (PKR)', right: true),
                      ),
                      const SizedBox(width: 132),
                    ],
                  ),
                ),
        ),
        if (shown.isEmpty)
          Container(
            key: const ValueKey('entries-empty'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
            child: Column(
              children: [
                Icon(
                  Icons.receipt_long_outlined,
                  size: 28,
                  color: cc.textTertiary,
                ),
                const SizedBox(height: 8),
                Text(
                  q.isEmpty && _state == 'all'
                      ? 'No entries yet'
                      : 'Nothing matches',
                  style: AppType.body().copyWith(fontWeight: FontWeight.w600),
                ),
                if (q.isEmpty && _state == 'all') ...[
                  const SizedBox(height: 2),
                  Text(
                    'A sale appears here once its booking is posted.',
                    style: AppType.bodySmall(color: cc.textSecondary),
                  ),
                ],
              ],
            ),
          ),
        for (final r in shown.take(widget.max)) r.$2,
        if (shown.length > widget.max)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Text(
              'Showing the latest ${widget.max}. Search to find an older '
              'one, or open Invoices & Receipts for the full list.',
              style: AppType.bodySmall(color: cc.textTertiary),
            ),
          ),
      ],
    );
  }
}

/// Money in: B2B or B2C, the agent or customer account, its invoices,
/// the amount, currency, method and the cash or bank account.
Future<void> showReceivePayment(BuildContext context) =>
    showCombinedReceipt(context);
