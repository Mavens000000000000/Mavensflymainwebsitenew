/// Daily ROE Management: the rates in force today, every rate ever
/// saved, the rates people typed over them, and the currency list.
/// The server decides who may change anything; this screen asks it.
library;

import '../../core/utils/format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/app_messenger.dart';

import '../../core/utils/export/csv_download_stub.dart'
    if (dart.library.js_interop) '../../core/utils/export/csv_download_web.dart';
import '../../data/fx_api.dart';

Future<void> showDailyRoe(BuildContext context) => showDialog<void>(
    context: context, builder: (_) => const DailyRoeDialog());

/// The shortcut every money screen carries.
class DailyRoeButton extends StatelessWidget {
  const DailyRoeButton({super.key});
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        key: const ValueKey('daily-roe-button'),
        onPressed: () => showDailyRoe(context),
        icon: const Icon(Icons.currency_exchange, size: 16),
        label: const Text('Daily ROE Management'),
      );
}

String _d(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

class DailyRoeDialog extends ConsumerStatefulWidget {
  const DailyRoeDialog({super.key});
  @override
  ConsumerState<DailyRoeDialog> createState() => _RoeState();
}

class _RoeState extends ConsumerState<DailyRoeDialog> {
  FxOverview? _o;
  String? _error;
  String _tab = 'rates';
  String _pair = '';
  String _from = '';
  String _to = '';

  FxApi get _api => ref.read(fxApiProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _o = await _api.overview();
      _error = null;
      ref.invalidate(fxCurrenciesProvider);
    } on FxFailure catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'The rates could not be loaded. Try again.';
    }
    if (mounted) setState(() {});
  }

  Future<void> _rate({FxRate? edit, String currency = ''}) async {
    final saved = await showDialog<bool>(
        context: context,
        builder: (_) => _RateDialog(
            api: _api,
            currencies: _o!.currencies,
            today: _o!.date,
            edit: edit,
            currency: currency));
    if (saved == true) {
      showRootSnack('Rate saved. Earlier transactions keep their own rate.');
      await _load();
    }
  }

  Future<void> _currency([FxCurrency? c]) async {
    final saved = await showDialog<bool>(
        context: context, builder: (_) => _CurrencyDialog(api: _api, edit: c));
    if (saved == true) await _load();
  }

  Future<void> _pickDate(bool from) async {
    final now = DateTime.now();
    final d = await showDatePicker(
        context: context,
        initialDate: now,
        firstDate: DateTime(2020),
        lastDate: DateTime(now.year + 2));
    if (d != null) setState(() => from ? _from = _d(d) : _to = _d(d));
  }

  Text _h(String t) => Text(t,
      style: AppType.bodySmall(color: cc.textSecondary)
          .copyWith(fontWeight: FontWeight.w700, letterSpacing: .6));

  Widget _tile(FxRate r) => Container(
        key: ValueKey('roe-current-${r.currency}'),
        width: 210,
        padding: const EdgeInsets.all(AppSpace.smd),
        decoration: BoxDecoration(
            color: cc.accent,
            borderRadius: BorderRadius.circular(AppRadius.sm)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('1 ${r.currency} =',
              style: AppType.bodySmall(
                  color: Colors.white.withValues(alpha: .75))),
          Text('PKR ${r.rate}',
              style: AppType.h2Page()
                  .copyWith(color: Colors.white, fontSize: 22)),
          Text(
              r.source == 'standing'
                  ? 'Standing rate: no daily rate yet'
                  : 'Daily rate from ${r.date}',
              style: AppType.bodySmall(
                  color: Colors.white.withValues(alpha: .75))),
        ]),
      );

  Widget _table(List<String> heads, List<List<Widget>> rows, String key) =>
      DecoratedBox(
        decoration: BoxDecoration(
            color: cc.surface,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: cc.line)),
        child: SizedBox(
          width: double.infinity,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              key: ValueKey(key),
              headingRowHeight: 36,
              dataRowMinHeight: 40,
              dataRowMaxHeight: 52,
              columns: [for (final h in heads) DataColumn(label: _h(h))],
              rows: [
                for (final r in rows)
                  DataRow(cells: [for (final c in r) DataCell(c)]),
              ],
            ),
          ),
        ),
      );

  Text _c(String t) =>
      Text(t, style: AppType.bodySmall(color: cc.textPrimary));

  String _when(String iso) => iso.length >= 16
      ? '${iso.substring(0, 10)} ${iso.substring(11, 16)}'
      : iso;

  Widget _rates(FxOverview o) {
    final rows = [
      for (final r in o.rates)
        if ((_pair.isEmpty || r.from == _pair || r.to == _pair) &&
            (_from.isEmpty || r.date.compareTo(_from) >= 0) &&
            (_to.isEmpty || r.date.compareTo(_to) <= 0))
          r,
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 170,
              child: DropdownButtonFormField<String>(
                key: const ValueKey('roe-pair'),
                initialValue: _pair,
                isDense: true,
                decoration: const InputDecoration(
                    border: OutlineInputBorder(), isDense: true),
                items: [
                  const DropdownMenuItem(
                      value: '', child: Text('All currencies')),
                  for (final c in o.currencies)
                    if (c.code != 'PKR')
                      DropdownMenuItem(value: c.code, child: Text(c.code)),
                ],
                onChanged: (v) => setState(() => _pair = v ?? ''),
              ),
            ),
            OutlinedButton(
                onPressed: () => _pickDate(true),
                child: Text(_from.isEmpty ? 'From date' : 'From $_from')),
            OutlinedButton(
                onPressed: () => _pickDate(false),
                child: Text(_to.isEmpty ? 'To date' : 'To $_to')),
            if (_from.isNotEmpty || _to.isNotEmpty)
              TextButton(
                  onPressed: () => setState(() {
                        _from = '';
                        _to = '';
                      }),
                  child: const Text('Clear dates')),
          ]),
      const SizedBox(height: AppSpace.sm),
      if (rows.isEmpty)
        Text('No rate saved for this filter.',
            style: AppType.body(color: cc.textSecondary))
      else
        _table(const [
          'EFFECTIVE DATE', 'PAIR', 'RATE', 'REMARKS', 'STATUS',
          'CREATED BY', 'LAST UPDATED', 'CHANGES', '', //
        ], [
          for (final r in rows)
            [
              _c(r.date),
              _c('${r.from} › ${r.to}'),
              Text(r.rate,
                  style: AppType.body(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w700)),
              _c(r.remarks),
              _c(r.status == 'withdrawn' ? 'Withdrawn' : 'Approved'),
              _c('${r.createdBy}\n${_when(r.createdAt)}'),
              _c('${r.updatedBy}\n${_when(r.updatedAt)}'),
              Tooltip(
                message: [
                  for (final h in r.history)
                    '${_when('${h['at']}')}  ${h['by']}  ${h['what']} '
                        '${h['rate']}'
                        '${h['was'] != null ? ' (was ${h['was']})' : ''}',
                ].join('\n'),
                child: _c('${r.history.length}'),
              ),
              o.canManage
                  ? TextButton(
                      key: ValueKey('roe-edit-${r.date}-${r.from}-${r.to}'),
                      onPressed: () => _rate(edit: r),
                      child: const Text('Edit'))
                  : const SizedBox.shrink(),
            ],
        ], 'roe-history'),
    ]);
  }

  Map<String, dynamic>? _report;
  String? _reportError;
  bool _reportBusy = false;

  Future<void> _loadReport() async {
    setState(() => _reportBusy = true);
    try {
      _report = await _api.report(from: _from, to: _to);
      _reportError = null;
    } on FxFailure catch (e) {
      _reportError = e.message == 'not authorised'
          ? 'This report is for the CEO, the managers and Accounts.'
          : e.message;
    } catch (_) {
      _reportError = 'The report could not be loaded. Try again.';
    }
    if (mounted) setState(() => _reportBusy = false);
  }

  String _m(Object? v) => MoneyFormat().format((v as num?) ?? 0);

  /// Everything recorded in SAR, USD and the rest, with its rupees.
  Widget _reportTab() {
    final r = _report;
    final rows = [
      for (final x in (r?['rows'] as List? ?? const []))
        Map<String, dynamic>.from(x as Map),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton(
                onPressed: () => _pickDate(true),
                child: Text(_from.isEmpty ? 'From date' : 'From $_from')),
            OutlinedButton(
                onPressed: () => _pickDate(false),
                child: Text(_to.isEmpty ? 'To date' : 'To $_to')),
            FilledButton(
                key: const ValueKey('roe-report-show'),
                onPressed: _reportBusy ? null : _loadReport,
                child: Text(_reportBusy ? 'Loading…' : 'Show report')),
            if (rows.isNotEmpty)
              OutlinedButton.icon(
                  key: const ValueKey('roe-report-csv'),
                  icon: const Icon(Icons.download_outlined, size: 16),
                  label: const Text('Export CSV'),
                  onPressed: () => downloadTextFile(
                      'currency-report${_from.isEmpty ? '' : '-$_from'}'
                          '${_to.isEmpty ? '' : '-to-$_to'}.csv',
                      [
                        'Currency,Type,Entries,Amount,In PKR,Average rate',
                        for (final x in rows)
                          '${x['currency']},${x['kind']},${x['count']},'
                              '${x['amountFx']},${x['amountPkr']},'
                              '${x['averageRate']}',
                        'Exchange gain,,,,${r?['exchangeGainPkr']},',
                        'Exchange loss,,,,${r?['exchangeLossPkr']},',
                        'Net exchange result,,,,${r?['netPkr']},',
                      ].join('\n'),
                      'text/csv')),
          ]),
      const SizedBox(height: AppSpace.sm),
      if (_reportError != null)
        Text(_reportError!, style: AppType.body(color: cc.error))
      else if (r == null)
        Text(
            'Choose the dates and press Show report. Leave the dates '
            'empty for everything.',
            style: AppType.body(color: cc.textSecondary))
      else ...[
        if (rows.isEmpty)
          Text('Nothing was recorded in a foreign currency in this period.',
              style: AppType.body(color: cc.textSecondary))
        else
          _table(const [
            'CURRENCY', 'TYPE', 'ENTRIES', 'AMOUNT', 'IN PKR', 'AVERAGE RATE',
          ], [
            for (final x in rows)
              [
                _c('${x['currency']}'),
                _c('${x['kind']}'),
                _c('${x['count']}'),
                _c('${x['currency']} ${_m(x['amountFx'])}'),
                _c('Rs ${_m(x['amountPkr'])}'),
                _c('${x['averageRate']}'),
              ],
          ], 'roe-report'),
        const SizedBox(height: AppSpace.sm),
        Text(
            'Exchange gain Rs ${_m(r['exchangeGainPkr'])} · Exchange loss '
            'Rs ${_m(r['exchangeLossPkr'])} · Net '
            '${((r['netPkr'] as num?) ?? 0) < 0 ? 'loss' : 'gain'} Rs '
            '${_m(((r['netPkr'] as num?) ?? 0).abs())}',
            key: const ValueKey('roe-report-result'),
            style: AppType.body(color: cc.textPrimary)
                .copyWith(fontWeight: FontWeight.w700)),
      ],
    ]);
  }

  Widget _overrides(FxOverview o) => o.overrides.isEmpty
      ? Text(
          o.canManage
              ? 'No rate has been typed over the daily rate.'
              : 'The override history is for the CEO, the managers and '
                  'Accounts.',
          style: AppType.body(color: cc.textSecondary))
      : _table(const [
          'WHEN', 'BY', 'CURRENCY', 'DAILY RATE', 'APPLIED RATE', 'REASON',
          'DOCUMENT', //
        ], [
          for (final x in o.overrides)
            [
              _c(_when('${x['at']}')),
              _c('${x['byName']}'),
              _c('${x['currency']} on ${x['date']}'),
              _c('${x['autoRate']}'.isEmpty ? 'none' : '${x['autoRate']}'),
              _c('${x['appliedRate']}'),
              _c('${x['reason']}'),
              _c('${x['document'] ?? ''}'),
            ],
        ], 'roe-overrides');

  Widget _currencies(FxOverview o) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _table(const [
          'CODE', 'NAME', 'SYMBOL', 'DECIMALS', 'STATUS', 'IN REPORTS', '', //
        ], [
          for (final c in o.currencies)
            [
              _c(c.code),
              _c(c.name),
              _c(c.symbol),
              _c('${c.decimals}'),
              _c(c.active ? 'Active' : 'Inactive'),
              _c(c.reporting ? 'Yes' : 'No'),
              o.canManage
                  ? TextButton(
                      onPressed: () => _currency(c), child: const Text('Edit'))
                  : const SizedBox.shrink(),
            ],
        ], 'roe-currencies'),
        const SizedBox(height: AppSpace.sm),
        if (o.canManage)
          OutlinedButton.icon(
              key: const ValueKey('roe-add-currency'),
              onPressed: _currency,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Add currency')),
      ]);

  @override
  Widget build(BuildContext context) {
    final o = _o;
    final phone = MediaQuery.sizeOf(context).width < 640;
    return Dialog(
      insetPadding: phone ? EdgeInsets.zero : const EdgeInsets.all(AppSpace.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080, maxHeight: 820),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(Icons.currency_exchange, color: cc.accent),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                    child: Text('Daily ROE Management',
                        style: AppType.h2Page())),
                if (o != null && o.canManage)
                  FilledButton.icon(
                      key: const ValueKey('roe-add-rate'),
                      onPressed: _rate,
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Add new rate')),
                IconButton(
                    tooltip: 'Refresh',
                    onPressed: _load,
                    icon: const Icon(Icons.refresh)),
                IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.close)),
              ]),
              Text(
                  'Accounts are kept in PKR. A transaction in another '
                  'currency is converted at the rate in force on its date '
                  'and keeps that rate for good.'
                  '${o == null || o.canManage ? '' : ' You can view the rates; only the CEO and the Accounts manager change them. You can still type a different rate on your own entry.'}',
                  style: AppType.bodySmall(color: cc.textSecondary)),
              const SizedBox(height: AppSpace.md),
              if (_error != null)
                Text(_error!, style: AppType.body(color: cc.error))
              else if (o == null)
                const LinearProgressIndicator(minHeight: 2)
              else
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _h('RATES IN FORCE ON ${o.date}'),
                        const SizedBox(height: 6),
                        Wrap(
                            spacing: AppSpace.sm,
                            runSpacing: AppSpace.sm,
                            children: [for (final r in o.current) _tile(r)]),
                        for (final m in o.missing)
                          Container(
                            key: ValueKey('roe-missing-$m'),
                            margin: const EdgeInsets.only(top: AppSpace.sm),
                            padding: const EdgeInsets.all(AppSpace.smd),
                            decoration: BoxDecoration(
                                color: cc.warning.withValues(alpha: .1),
                                borderRadius:
                                    BorderRadius.circular(AppRadius.sm),
                                border: Border.all(
                                    color: cc.warning.withValues(alpha: .5))),
                            child: Row(children: [
                              Icon(Icons.warning_amber_rounded,
                                  color: cc.warning, size: 18),
                              const SizedBox(width: AppSpace.sm),
                              Expanded(
                                  child: Text(
                                      'No $m to PKR rate. A $m transaction '
                                      'cannot be posted until one is added.',
                                      style: AppType.bodySmall(
                                          color: cc.textPrimary))),
                              if (o.canManage)
                                TextButton(
                                    onPressed: () => _rate(currency: m),
                                    child: const Text('Add rate')),
                            ]),
                          ),
                        const SizedBox(height: AppSpace.md),
                        Wrap(spacing: AppSpace.xs, children: [
                          for (final t in const [
                            ('rates', 'Rate history'),
                            ('overrides', 'Manual overrides'),
                            ('currencies', 'Currencies'),
                            ('report', 'Report by currency'),
                          ])
                            ChoiceChip(
                                key: ValueKey('roe-tab-${t.$1}'),
                                label: Text(t.$2),
                                selected: _tab == t.$1,
                                onSelected: (_) =>
                                    setState(() => _tab = t.$1)),
                        ]),
                        const SizedBox(height: AppSpace.sm),
                        switch (_tab) {
                          'overrides' => _overrides(o),
                          'currencies' => _currencies(o),
                          'report' => _reportTab(),
                          _ => _rates(o),
                        },
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RateDialog extends StatefulWidget {
  const _RateDialog(
      {required this.api,
      required this.currencies,
      this.today = '',
      this.edit,
      this.currency = ''});
  final String today;
  final FxApi api;
  final List<FxCurrency> currencies;
  final FxRate? edit;
  final String currency;
  @override
  State<_RateDialog> createState() => _RateDialogState();
}

class _RateDialogState extends State<_RateDialog> {
  late String _date = widget.edit?.date ??
      (widget.today.isNotEmpty ? widget.today : _d(DateTime.now()));
  late String _from = widget.edit?.from ??
      (widget.currency.isNotEmpty ? widget.currency : 'SAR');
  late String _to = widget.edit?.to ?? 'PKR';
  late final _rate = TextEditingController(text: widget.edit?.rate ?? '');
  late final _remarks =
      TextEditingController(text: widget.edit?.remarks ?? '');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _rate.dispose();
    _remarks.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.saveRate(
          date: _date,
          from: _from,
          to: _to,
          rate: _rate.text.trim(),
          remarks: _remarks.text.trim());
      if (mounted) Navigator.pop(context, true);
      return;
    } on FxFailure catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Nothing was saved. Try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final edit = widget.edit != null;
    final codes = [
      for (final c in widget.currencies)
        if (c.active) c.code
    ];
    InputDecoration dec(String l) => InputDecoration(
        labelText: l, border: const OutlineInputBorder(), isDense: true);
    Widget pick(String label, String value, ValueChanged<String> on) =>
        DropdownButtonFormField<String>(
          initialValue: codes.contains(value) ? value : null,
          decoration: dec(label),
          items: [
            for (final c in codes) DropdownMenuItem(value: c, child: Text(c))
          ],
          onChanged: edit ? null : (v) => setState(() => on(v ?? value)),
        );
    return AlertDialog(
      title: Text(edit ? 'Edit daily rate' : 'Add new rate'),
      content: SingleChildScrollView(child: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          InkWell(
            onTap: edit
                ? null
                : () async {
                    final d = await showDatePicker(
                        context: context,
                        initialDate: DateTime.tryParse(_date) ?? DateTime.now(),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(DateTime.now().year + 2));
                    if (d != null) setState(() => _date = _d(d));
                  },
            child: InputDecorator(
                decoration: dec('Effective date'), child: Text(_date)),
          ),
          const SizedBox(height: AppSpace.sm),
          Row(children: [
            Expanded(child: pick('Base currency', _from, (v) => _from = v)),
            const SizedBox(width: AppSpace.sm),
            Expanded(child: pick('Target currency', _to, (v) => _to = v)),
          ]),
          const SizedBox(height: AppSpace.sm),
          TextField(
              key: const ValueKey('roe-rate-field'),
              controller: _rate,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: dec('Exchange rate: 1 $_from in $_to')),
          const SizedBox(height: AppSpace.sm),
          TextField(
              controller: _remarks, decoration: dec('Description / remarks')),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.sm),
              child: Text(_error!, style: AppType.bodySmall(color: cc.error)),
            ),
        ]),
      )),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
            key: const ValueKey('roe-rate-save'),
            onPressed: _busy ? null : _save,
            child: Text(_busy ? 'Saving…' : 'Save rate')),
      ],
    );
  }
}

class _CurrencyDialog extends StatefulWidget {
  const _CurrencyDialog({required this.api, this.edit});
  final FxApi api;
  final FxCurrency? edit;
  @override
  State<_CurrencyDialog> createState() => _CurrencyDialogState();
}

class _CurrencyDialogState extends State<_CurrencyDialog> {
  late final _code = TextEditingController(text: widget.edit?.code ?? '');
  late final _name = TextEditingController(text: widget.edit?.name ?? '');
  late final _symbol = TextEditingController(text: widget.edit?.symbol ?? '');
  late int _decimals = widget.edit?.decimals ?? 2;
  late bool _active = widget.edit?.active ?? true;
  late bool _reporting = widget.edit?.reporting ?? true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    _symbol.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.saveCurrency(FxCurrency(
          _code.text.trim().toUpperCase(), _name.text.trim(),
          _symbol.text.trim(), _decimals,
          active: _active, reporting: _reporting));
      if (mounted) Navigator.pop(context, true);
      return;
    } on FxFailure catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Nothing was saved. Try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration dec(String l) => InputDecoration(
        labelText: l, border: const OutlineInputBorder(), isDense: true);
    return AlertDialog(
      title: Text(widget.edit == null ? 'Add currency' : 'Edit currency'),
      content: SingleChildScrollView(child: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: _code,
              enabled: widget.edit == null,
              decoration: dec('Currency code (ISO, like AED)')),
          const SizedBox(height: AppSpace.sm),
          TextField(controller: _name, decoration: dec('Currency name')),
          const SizedBox(height: AppSpace.sm),
          Row(children: [
            Expanded(
                child: TextField(
                    controller: _symbol, decoration: dec('Symbol'))),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: DropdownButtonFormField<int>(
                initialValue: _decimals,
                decoration: dec('Decimal places'),
                items: [
                  for (var i = 0; i <= 4; i++)
                    DropdownMenuItem(value: i, child: Text('$i'))
                ],
                onChanged: (v) => setState(() => _decimals = v ?? 2),
              ),
            ),
          ]),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Active'),
              value: _active,
              onChanged: (v) => setState(() => _active = v)),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Available in reports'),
              value: _reporting,
              onChanged: (v) => setState(() => _reporting = v)),
          if (_error != null)
            Text(_error!, style: AppType.bodySmall(color: cc.error)),
        ]),
      )),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(_busy ? 'Saving…' : 'Save')),
      ],
    );
  }
}
