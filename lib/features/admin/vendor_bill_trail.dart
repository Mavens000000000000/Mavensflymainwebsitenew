/// Vendor bills and the bookings each is allocated to. One aligned
/// sheet, read from the vendor ledger. Every bill opens its full
/// voucher; the whole sheet exports to Excel and PDF (owner, 22 Dec).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/format.dart';
import '../../data/booking_costs.dart';
import '../../data/finance_providers.dart';
import '../../data/invoice_costs.dart' show costLineIndexOf;
import 'admin_finance.dart' show showVoucherDetail;
import 'booking_detail.dart';
import 'widgets/admin_ui.dart';
import 'widgets/profit_gate.dart';

Future<void> showVendorBillTrail(
  BuildContext context, {
  String vendorId = '',
  String vendorName = '',
  bool onlyOpen = false,
}) => showDialog<void>(
  context: context,
  builder: (_) => VendorBillTrailDialog(
    vendorId: vendorId,
    vendorName: vendorName,
    onlyOpen: onlyOpen,
  ),
);

/// What was sold behind [bills], every sale once, before the invoice's
/// discount. A bill carries the whole sale of the invoice line it was
/// entered for, so a package bought from three vendors shows its sale on
/// three bills; added up, one sale of 500,000 read 1,500,000. A bill
/// that names no line of its invoice carries the invoice total, which
/// holds every line already.
num sellingOnce(Iterable<VendorBill> bills) {
  final whole = <String, num>{};
  final lines = <String, Map<int, num>>{};
  for (final v in bills) {
    // The number in the bill's text is the one of its day: a line taken
    // off the invoice since has moved the later ones up.
    final line = v.line ?? 1 + (costLineIndexOf(v.description) ?? -1);
    final total = v.invoiceTotalPkr;
    if (line == 0 || (total > 0 && v.sellingPkr >= total)) {
      whole[v.invoiceNumber] = total > 0 ? total : v.sellingPkr;
    } else {
      (lines[v.invoiceNumber] ??= {})[line] = v.sellingPkr;
    }
  }
  num sum(Iterable<num> xs) => xs.fold<num>(0, (s, x) => s + x);
  return sum(whole.values) +
      sum([
        for (final e in lines.entries)
          if (!whole.containsKey(e.key)) sum(e.value.values),
      ]);
}

/// Stands in the Total row of the Excel and the PDF, in the Service
/// column, which is wide and empty there: the rows above repeat a sale
/// for each of its bills, so the column does not add up to its total.
const kSellingTotalNote = 'Selling: each sale once, before discount';

/// Whether the server sent the selling figures with [bills]. It decides
/// for itself who sees profit; where it said no and the console says yes,
/// there is no figure to show, and "selling PKR 0" would be a wrong one.
bool sellingSent(Iterable<VendorBill>? bills) =>
    (bills ?? const <VendorBill>[]).any((v) => v.m.containsKey('sellingPkr'));

class VendorBillTrailDialog extends ConsumerStatefulWidget {
  const VendorBillTrailDialog({
    super.key,
    this.vendorId = '',
    this.vendorName = '',
    this.onlyOpen = false,
  });
  final String vendorId;
  final String vendorName;
  final bool onlyOpen;

  @override
  ConsumerState<VendorBillTrailDialog> createState() => _State();
}

class _State extends ConsumerState<VendorBillTrailDialog> {
  List<VendorBill>? _bills;
  String _error = '';
  late bool _onlyOpen = widget.onlyOpen;
  String _search = '';
  String _vendor = '';
  String _from = '';
  String _to = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bills = await ref
          .read(bookingCostsApiProvider)
          .billTrail(vendorId: widget.vendorId);
      if (mounted) {
        setState(() {
          _bills = bills;
          _error = '';
        });
      }
    } on BookingCostsFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  static bool _open(VendorBill v) =>
      v.status != 'Cancelled' && v.remainingPkr > 0;

  bool _shown(VendorBill v) {
    if (_onlyOpen && !_open(v)) return false;
    if (_vendor.isNotEmpty && v.vendorName != _vendor) return false;
    if (_from.isNotEmpty && v.date.compareTo(_from) < 0) return false;
    if (_to.isNotEmpty && v.date.compareTo(_to) > 0) return false;
    final q = _search.trim().toLowerCase();
    if (q.isEmpty) return true;
    return [
      v.refNo, v.invoiceNumber, v.accountName, v.vendorName,
      v.serviceTitle, v.passengers, v.description, v.status,
    ].join(' ').toLowerCase().contains(q);
  }

  /// [profit]: the Selling figure is the sale side of the bill — with
  /// the cost beside it, the profit — shown to the CEO and whoever the
  /// CEO ticked `accounts.profit` by name, nobody else (owner decision
  /// 2026-12-17; audit 28 F9).
  List<Widget> _chips(VendorBill v, {required bool profit}) {
    final f = MoneyFormat();
    Widget chip(String label, String value, {Color? color}) =>
        value.trim().isEmpty
            ? const SizedBox.shrink()
            : Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: cc.surface,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: cc.line),
                ),
                child: RichText(
                  text: TextSpan(children: [
                    TextSpan(
                        text: '$label  ',
                        style: AppType.bodySmall(color: cc.textTertiary)
                            .copyWith(fontSize: 11)),
                    TextSpan(
                        text: value,
                        style: AppType.bodySmall(
                                color: color ?? cc.textPrimary)
                            .copyWith(
                                fontSize: 12.5, fontWeight: FontWeight.w700)),
                  ]),
                ),
              );
    return [
      chip('Bill', v.refNo),
      chip('Invoice', v.invoiceNumber),
      chip(v.accountType == 'b2b' ? 'Agent account' : 'Account',
          v.accountName),
      if (profit && v.sellingPkr > 0)
        chip('Selling', 'PKR ${f.format(v.sellingPkr)}'),
      chip('Vendor', v.vendorName),
      chip('Service', v.serviceTitle.isEmpty ? v.service : v.serviceTitle),
      chip('Passengers', v.passengers),
      if (v.currency != 'PKR' && v.amountFx > 0)
        chip('Costing',
            '${v.currency} ${f.format(v.amountFx)}'
            '${v.fxRate > 0 ? ' at ${v.fxRate}' : ''}'),
      chip('Cost PKR', f.format(v.amountPkr)),
      chip('Allocated', f.format(v.allocatedPkr)),
      chip('Left', f.format(v.remainingPkr),
          color: _open(v) ? cc.warning : null),
      chip('Status', v.status),
      chip('Date', v.date),
    ];
  }

  /// The bill's window; what was corrected in it is asked again once it
  /// closes, or the sheet went on showing the old figure.
  Future<void> _openBill(VendorBill v) async {
    final profit = ref.read(profitVisibleProvider) && sellingSent(_bills);
    final txns = ref.read(finTxnsProvider).value ?? const [];
    for (final t in txns) {
      if (t.id == v.id) {
        await showVoucherDetail(context, t);
        if (mounted) await _load();
        return;
      }
    }
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        key: const ValueKey('bill-trail-detail'),
        title: Text(v.refNo.isEmpty ? 'Vendor bill' : v.refNo,
            style: AppType.h2Page()),
        content: SizedBox(
          width: dialogWidth(c, 640),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(spacing: 8, runSpacing: 8, children: _chips(v, profit: profit)),
                if (v.description.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(v.description, style: AppType.bodySmall()),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Close')),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, VendorBill v, {required bool profit}) {
    final f = MoneyFormat();
    // On a phone the amount and the button beside it left the bill's
    // number 60 to 90 px, broken over three lines: there the number has
    // the line to itself and they stand under it.
    final phone = MediaQuery.sizeOf(context).width < 600;
    final strong = AppType.body(color: cc.textPrimary)
        .copyWith(fontWeight: FontWeight.w800);
    final number =
        Text(v.refNo.isEmpty ? 'Vendor bill' : v.refNo, style: strong);
    final amount = Text('PKR ${f.format(v.amountPkr)}', style: strong);
    return Container(
      key: ValueKey('bill-trail-${v.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('bill-trail-open-${v.id}'),
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: () => _openBill(v),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.smd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (phone) number,
                Row(children: [
                  Expanded(child: phone ? amount : number),
                  if (!phone) ...[amount, const SizedBox(width: 8)],
                  OutlinedButton.icon(
                    key: ValueKey('bill-trail-view-${v.id}'),
                    onPressed: () => _openBill(v),
                    icon: const Icon(Icons.open_in_new, size: 15),
                    label: const Text('Open bill'),
                  ),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: _chips(v, profit: profit)),
                const SizedBox(height: 8),
                if (v.allocations.isEmpty && v.status != 'Cancelled')
                  Text('Not linked to any booking yet.',
                      style: AppType.bodySmall(color: cc.warning))
                else
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    for (final a in v.allocations)
                      ActionChip(
                        key: ValueKey('bill-trail-${v.id}-${a.booking}'),
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(Icons.open_in_new, size: 14),
                        label: Text(
                            '${a.booking.startsWith('invoice ') ? 'Cost of ${a.booking}' : a.booking}'
                            ' · PKR ${f.format(a.amountPkr)}'),
                        onPressed: () => a.booking.startsWith('invoice ')
                            ? _openBill(v)
                            : showBookingDetail(context, a.booking),
                      ),
                  ]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static const _headers = [
    'Bill number', 'Invoice', 'Agent / account', 'Selling (PKR)',
    'Vendor', 'Service', 'Passengers', 'Currency', 'Cost (FX)',
    'Rate', 'Cost (PKR)', 'Allocated (PKR)', 'Left (PKR)', 'Status',
    'Date',
  ];

  /// The Selling column goes out only with profit (see [_chips]).
  static final _sellingColumn = _headers.indexOf('Selling (PKR)');

  static List<String> _columns(bool profit) => [
        for (var i = 0; i < _headers.length; i++)
          if (profit || i != _sellingColumn) _headers[i],
      ];

  /// The bills the Total adds up. A bill that was corrected or voided
  /// stays in the list, but the vendor is no longer owed it.
  static List<VendorBill> _standing(List<VendorBill> rows) => [
        for (final v in rows)
          if (v.status != 'Reversed' && v.status != 'Cancelled') v,
      ];

  /// The bill's own text is not a column here: it names the customer, and
  /// these files are sent to vendors for matching.
  List<List<String>> _table(List<VendorBill> rows, {required bool profit}) => [
        for (final row in [
          for (final v in rows)
            [
              v.refNo, v.invoiceNumber, v.accountName, '${v.sellingPkr}',
              v.vendorName,
              v.serviceTitle.isEmpty ? v.service : v.serviceTitle,
              v.passengers, v.currency, '${v.amountFx}', '${v.fxRate}',
              '${v.amountPkr}', '${v.allocatedPkr}', '${v.remainingPkr}',
              v.status, v.date,
            ],
          [
            'Total', '', '',
            '${sellingOnce(_standing(rows))}',
            '',
            [
              if (profit) kSellingTotalNote,
              if (_standing(rows).length < rows.length)
                'Reversed and cancelled bills left out',
            ].join('. '),
            '', '', '', '',
            '${_standing(rows).fold<num>(0, (s, v) => s + v.amountPkr)}',
            '${_standing(rows).fold<num>(0, (s, v) => s + v.allocatedPkr)}',
            '${_standing(rows).fold<num>(0, (s, v) => s + v.remainingPkr)}',
            '', '',
          ],
        ])
          [
            for (var i = 0; i < row.length; i++)
              if (profit || i != _sellingColumn) row[i],
          ],
      ];

  Future<void> _pickDate(bool from) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 2),
    );
    if (d == null) return;
    final day = '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    setState(() => from ? _from = day : _to = day);
  }

  @override
  Widget build(BuildContext context) {
    final all = _bills;
    final rows = [
      for (final v in all ?? const <VendorBill>[])
        if (_shown(v)) v,
    ];
    final open = [
      for (final v in all ?? const <VendorBill>[])
        if (_open(v)) v,
    ];
    final left = open.fold<num>(0, (s, v) => s + v.remainingPkr);
    final vendors = {
      for (final v in all ?? const <VendorBill>[])
        if (v.vendorName.isNotEmpty) v.vendorName,
    }.toList()
      ..sort();
    final phone = MediaQuery.sizeOf(context).width < 600;
    final profit = ref.watch(profitVisibleProvider) && sellingSent(all);
    return AlertDialog(
      insetPadding: phone ? const EdgeInsets.all(AppSpace.sm) : null,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.vendorId.isEmpty
                ? 'Vendor bills and their bookings'
                : 'Bills and bookings · ${widget.vendorName}',
            style: AppType.h2Page(),
          ),
          const SizedBox(height: AppSpace.xs),
          Text(
            all == null
                ? (_error.isEmpty ? 'Loading…' : _error)
                : open.isEmpty
                    ? '${all.length} bill${all.length == 1 ? '' : 's'}. '
                        'Every bill is allocated.'
                    : '${all.length} bill${all.length == 1 ? '' : 's'}; '
                        '${open.length} not fully allocated, '
                        'PKR ${MoneyFormat().format(left)} with no booking.',
            key: const ValueKey('bill-trail-summary'),
            style: AppType.bodySmall(
              color: all != null || _error.isEmpty
                  ? cc.textSecondary
                  : cc.error,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 980),
        height: 600,
        child: Column(children: [
          Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 340,
                  child: SegmentedButton<bool>(
                  key: const ValueKey('bill-trail-filter'),
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: false, label: Text('All bills')),
                    ButtonSegment(
                        value: true, label: Text('Not fully allocated')),
                  ],
                  selected: {_onlyOpen},
                  onSelectionChanged: (v) =>
                      setState(() => _onlyOpen = v.first),
                  ),
                ),
                SizedBox(
                  width: 260,
                  child: TextField(
                    key: const ValueKey('bill-trail-search'),
                    decoration: const InputDecoration(
                      isDense: true,
                      prefixIcon: Icon(Icons.search, size: 18),
                      hintText: 'Search bill, invoice, agent, passenger…',
                    ),
                    onChanged: (v) => setState(() => _search = v),
                  ),
                ),
                if (widget.vendorId.isEmpty && vendors.length > 1)
                  DropdownButton<String>(
                    key: const ValueKey('bill-trail-vendor'),
                    value: _vendor,
                    items: [
                      const DropdownMenuItem(
                          value: '', child: Text('All vendors')),
                      for (final name in vendors)
                        DropdownMenuItem(value: name, child: Text(name)),
                    ],
                    onChanged: (v) => setState(() => _vendor = v ?? ''),
                  ),
                OutlinedButton.icon(
                  key: const ValueKey('bill-trail-from'),
                  onPressed: () => _pickDate(true),
                  icon: const Icon(Icons.calendar_month_outlined, size: 16),
                  label: Text(_from.isEmpty ? 'From date' : 'From $_from'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('bill-trail-to'),
                  onPressed: () => _pickDate(false),
                  icon: const Icon(Icons.calendar_month_outlined, size: 16),
                  label: Text(_to.isEmpty ? 'To date' : 'To $_to'),
                ),
                if (_search.isNotEmpty ||
                    _vendor.isNotEmpty ||
                    _from.isNotEmpty ||
                    _to.isNotEmpty)
                  TextButton(
                    key: const ValueKey('bill-trail-clear'),
                    onPressed: () => setState(() {
                      _search = _vendor = _from = _to = '';
                    }),
                    child: const Text('Clear filters'),
                  ),
              ]),
          const SizedBox(height: AppSpace.sm),
          Expanded(
            child: all == null
            ? SizedBox(
                height: 80,
                child: Center(
                  child: _error.isEmpty
                      ? const CircularProgressIndicator()
                      : OutlinedButton(
                          key: const ValueKey('bill-trail-retry'),
                          onPressed: () {
                            setState(() => _error = '');
                            _load();
                          },
                          child: const Text('Try again')),
                ),
              )
            : rows.isEmpty
                ? Text(
                    _onlyOpen
                        ? 'Nothing is waiting.'
                        : 'No vendor bills yet.',
                    style: AppType.body(),
                  )
                : ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (context, i) =>
                        _row(context, rows[i], profit: profit),
                  ),
          ),
        ]),
      ),
      actions: [
        if (rows.isNotEmpty) ...[
          TextButton.icon(
            key: const ValueKey('bill-trail-excel'),
            onPressed: () => exportSheet('mavensfly-vendor-bills.csv',
                _columns(profit), _table(rows, profit: profit)),
            icon: const Icon(Icons.grid_on_outlined, size: 16),
            label: const Text('Excel'),
          ),
          TextButton.icon(
            key: const ValueKey('bill-trail-pdf'),
            onPressed: () => runPdfGuarded(() => exportPdf(
                'Vendor bills and their bookings', _columns(profit),
                _table(rows, profit: profit))),
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
            label: const Text('PDF'),
          ),
        ],
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
