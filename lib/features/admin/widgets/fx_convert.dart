/// "Priced in SAR / USD": type the amount in that currency and the
/// rupee box beside it is filled at the day's rate from Daily ROE.
/// The currency, amount and rate are handed back to be kept.
library;

import '../../../core/utils/format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/typography.dart';
import '../../../data/fx_api.dart';
import '../../../data/invoice_costs.dart' show fxGivesPkr;
import '../../../data/pricing_basis.dart';
import '../service_rate_picker.dart';

typedef FxPrice = ({String currency, String amount, String rate});

class FxConvert extends ConsumerStatefulWidget {
  const FxConvert(
      {super.key,
      required this.what,
      required this.pkr,
      required this.onChanged,
      this.initial,
      this.kind,
      this.counts = const {},
      this.initialBasis = const {},
      this.rateB2b,
      this.rateCost = false,
      this.onRatePicked,
      this.onBasis,
      this.onProblem,
      this.onTypedOver});

  /// Set on a cost box whose rupees may be typed over by hand: told
  /// when they were, after the foreign figure, its ROE and its working
  /// were cleared here (the cost is then the rupees as typed, in PKR).
  /// A SAR or USD figure kept beside rupees it no longer gives made a
  /// vendor bill posted from it later post the old conversion. The form
  /// drops the foreign figure it holds; [onChanged] is not called, so a
  /// form that rebuilds its rupee box on every change does not take the
  /// box away from the person typing in it.
  final VoidCallback? onTypedOver;

  /// Told why the amount typed cannot be saved yet (a foreign amount
  /// with no ROE), or '' when there is nothing wrong. A form must
  /// refuse to save while this is not empty: the rupee figure was not
  /// worked out, so the amount would be dropped without a word.
  final ValueChanged<String>? onProblem;

  /// Set on a cost box: offers the supplier cost from Service Rates.
  final bool rateCost;

  /// The rate that was picked, so the form can fill what it names
  /// (hotel, city, room type).
  final ValueChanged<PickedRate>? onRatePicked;

  /// Set on a selling price: offers "Pick from Service Rates", opening
  /// on the B2B rate when true, the B2C rate when false.
  final bool? rateB2b;

  /// The service being priced. With it the box asks how the price is
  /// charged (per room per night, per person…) and works the total out.
  final String? kind;

  /// Quantities the form already knows (rooms, nights, persons…).
  final Map<String, int> counts;

  /// What was saved before: basis, rate and one entry per quantity.
  final Map<String, String> initialBasis;

  /// The basis, rate, quantities and worked line, to keep on the
  /// service; empty when the price is a plain total.
  final ValueChanged<Map<String, String>>? onBasis;

  /// "Selling price", "Cost".
  final String what;

  /// The rupee box this fills.
  final TextEditingController pkr;
  final ValueChanged<FxPrice?> onChanged;
  final FxPrice? initial;

  @override
  ConsumerState<FxConvert> createState() => _FxConvertState();
}

class _FxConvertState extends ConsumerState<FxConvert> {
  late String _currency = widget.initial?.currency ?? 'PKR';
  late final _amount = TextEditingController(text: widget.initial?.amount ?? '');
  /// The ROE in use: today's Daily ROE until one is typed over it.
  late final _roe = TextEditingController(text: widget.initial?.rate ?? '');
  String get _rate => _roe.text.replaceAll(',', '').trim();

  /// Today's Daily ROE; '' when there is none.
  String _daily = '';
  bool _missing = false;

  late PricingBasis _basis = pricingBasis(widget.initialBasis['basis'] ?? '');
  late final _unitRate =
      TextEditingController(text: widget.initialBasis['rate'] ?? '');
  late final Map<String, TextEditingController> _qty = {
    for (final f in const [
      'rooms', 'nights', 'persons', 'vehicles', 'days', 'sectors', 'groups',
      'units', 'adults', 'children', 'infants',
    ])
      f: TextEditingController(
          text: widget.initialBasis[f] ??
              ((widget.counts[f] ?? 0) > 0 ? '${widget.counts[f]}' : '')),
  };

  /// One rate for each kind of traveller, for [kPaxTypeBasis].
  late final Map<String, TextEditingController> _paxRate = {
    for (final (_, r, _, _) in kPaxTypes)
      r: TextEditingController(text: widget.initialBasis[r] ?? ''),
  };
  bool get _byType => _basis.id == kPaxTypeBasis.id;
  Map<String, num> get _paxRates => {
        for (final e in _paxRate.entries)
          e.key: num.tryParse(e.value.text.replaceAll(',', '').trim()) ?? 0,
      };

  /// What the basis comes to in the price's currency; null while a
  /// rate or a quantity is still missing.
  num? get _worked => _byType
      ? paxTypeTotal(_counts, _paxRates)
      : (_rateTyped <= 0 ? null : priceTotal(_rateTyped, _basis, _counts));
  String get _calc => _byType
      ? paxTypeBreakdown(_counts, _paxRates, _currency)
      : priceBreakdown(_rateTyped, _basis, _counts, _currency);

  /// The rate picked from Service Rate Management; '' once the rate is
  /// typed over by hand.
  late String _rateName = widget.initialBasis['rateName'] ?? '';

  /// Bumped when a rate is picked, so the dropdowns show what it set.
  int _picked = 0;

  /// Said once the rupees were typed over a foreign figure; '' else.
  String _typedOverNote = '';

  @override
  void initState() {
    super.initState();
    widget.pkr.addListener(_pkrEdited);
  }

  /// The rupee box was typed over by hand: when the foreign figure no
  /// longer gives what it now says, the figure, its ROE and its working
  /// are cleared and the cost is the rupees as typed.
  void _pkrEdited() {
    if (widget.onTypedOver == null || _currency == 'PKR') return;
    final units =
        double.tryParse(_amount.text.replaceAll(',', '').trim()) ?? 0;
    final rate = double.tryParse(_rate) ?? 0;
    if (units <= 0 || rate <= 0) return;
    final typed = parseAmount(widget.pkr.text) ?? 0;
    if (fxGivesPkr(typed, units, rate)) return;
    final was = '$_currency ${_amount.text.trim()} at ROE $_rate';
    setState(() {
      _currency = 'PKR';
      _amount.clear();
      _roe.clear();
      _daily = '';
      _missing = false;
      _basis = kTotalBasis;
      _unitRate.clear();
      for (final c in _paxRate.values) {
        c.clear();
      }
      _rateName = '';
      _picked++;
      _typedOverNote = '${widget.what} typed in rupees over $was: the '
          'rupees are the ${widget.what.toLowerCase()}, and $was is not '
          'kept with it.';
    });
    widget.onProblem?.call('');
    widget.onBasis?.call(const {});
    widget.onTypedOver!();
  }

  Future<void> _fromRates() async {
    final r = await showServiceRatePicker(context,
        kind: widget.kind!,
        b2b: widget.rateB2b ?? false,
        cost: widget.rateCost);
    if (r == null || !mounted) return;
    widget.onRatePicked?.call(r);
    // A rate with its own child and infant prices, for travellers
    // counted by age: each is charged their own rate, the same as a
    // quotation, not the adult rate for everyone.
    final counts = _counts;
    final byAge = r.byAge &&
        (counts['adults'] ?? 0) +
                (counts['children'] ?? 0) +
                (counts['infants'] ?? 0) >
            0;
    setState(() {
      _basis = byAge ? kPaxTypeBasis : r.basis;
      _unitRate.text = '${r.rate}';
      if (byAge) {
        _paxRate['rateAdult']!.text = '${r.rate}';
        _paxRate['rateChild']!.text = r.rateChild > 0 ? '${r.rateChild}' : '';
        _paxRate['rateInfant']!.text =
            r.rateInfant > 0 ? '${r.rateInfant}' : '';
      }
      _rateName = r.title;
      _picked++;
    });
    await _pick(r.currency);
    if (mounted) setState(() => _picked++);
  }

  Map<String, int> get _counts => {
        for (final e in _qty.entries) e.key: int.tryParse(e.value.text.trim()) ?? 0,
      };
  num get _rateTyped =>
      num.tryParse(_unitRate.text.replaceAll(',', '').trim()) ?? 0;

  @override
  void didUpdateWidget(FxConvert old) {
    super.didUpdateWidget(old);
    if (old.pkr != widget.pkr) {
      old.pkr.removeListener(_pkrEdited);
      widget.pkr.addListener(_pkrEdited);
    }
    // Dates or rooms changed on the form: the quantities follow, and
    // the total is worked out again.
    var changed = false;
    for (final e in widget.counts.entries) {
      if (e.value > 0 && e.value != (old.counts[e.key] ?? 0)) {
        _qty[e.key]?.text = '${e.value}';
        changed = true;
      }
    }
    if (changed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _work();
      });
    }
  }

  /// Rate × quantities into the amount box, then the rupees from it.
  void _work() {
    _typedOverNote = '';
    if (_basis.factors.isEmpty) {
      widget.onBasis?.call(const {});
      return;
    }
    final total = _worked;
    if (total == null || total <= 0) {
      setState(() {});
      return;
    }
    final text = total == total.roundToDouble()
        ? total.toStringAsFixed(0)
        : total.toStringAsFixed(2);
    if (_currency == 'PKR') {
      widget.pkr.text = MoneyFormat().format(total);
      widget.onChanged(null);
    } else {
      _amount.text = text;
      _apply();
    }
    widget.onBasis?.call({
      'basis': _basis.id,
      if (_byType)
        for (final e in _paxRate.entries) e.key: e.value.text.trim()
      else
        'rate': _unitRate.text.trim(),
      for (final f in _basis.factors) f: '${_counts[f]}',
      'qty': _byType
          ? '${_basis.factors.fold<int>(0, (n, f) => n + (_counts[f] ?? 0))}'
          : '${priceQuantity(_basis, _counts)}',
      'calc': _calc,
      if (_rateName.isNotEmpty) 'rateName': _rateName,
    });
    setState(() {});
  }

  @override
  void dispose() {
    widget.pkr.removeListener(_pkrEdited);
    _amount.dispose();
    _roe.dispose();
    _unitRate.dispose();
    for (final c in _paxRate.values) {
      c.dispose();
    }
    for (final c in _qty.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(String c) async {
    setState(() {
      _currency = c;
      _roe.text = '';
      _daily = '';
      _missing = false;
      _typedOverNote = '';
    });
    if (c == 'PKR') {
      widget.onProblem?.call('');
      widget.onChanged(null);
      _work();
      return;
    }
    // A rate × quantity total is now in [c]: it goes into the amount
    // box at once, so the rupee box is never left holding the figure
    // worked out in the old currency with nothing said. Until the ROE
    // is known the form is told there is no rupee amount yet.
    _refill();
    try {
      final s = await ref.read(fxApiProvider).rate(c);
      if (!mounted || _currency != c) return;
      setState(() {
        _daily = s.missing ? '' : s.rate;
        // A rate typed while the day's was being fetched stays.
        if (_rate.isEmpty) _roe.text = _daily;
        _missing = s.missing;
      });
    } catch (_) {
      if (mounted) setState(() => _missing = true);
    }
    if (mounted && _currency == c) _refill();
  }

  /// The amount box from the rate × quantities when the price is
  /// charged that way, then the rupees from the amount.
  void _refill() => _basis.factors.isNotEmpty ? _work() : _apply();

  void _apply() {
    _typedOverNote = '';
    final units = double.tryParse(_amount.text.replaceAll(',', '').trim()) ?? 0;
    final rate = double.tryParse(_rate) ?? 0;
    widget.onProblem?.call(_currency != 'PKR' && units > 0 && rate <= 0
        ? '${widget.what} is typed in $_currency but has no ROE, so it '
            'has no rupee amount. Type the ROE beside it, or change its '
            'currency to PKR. Nothing was saved.'
        : '');
    if (_currency == 'PKR' || units <= 0 || rate <= 0) {
      widget.onChanged(null);
      setState(() {});
      return;
    }
    widget.pkr.text = MoneyFormat().format(money2(units * rate));
    widget.onChanged(
        (currency: _currency, amount: _amount.text.trim(), rate: _rate));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final codes = {
      'PKR', 'SAR', 'USD', 'AED',
      for (final c
          in ref.watch(fxCurrenciesProvider).value ?? const <FxCurrency>[])
        if (c.active) c.code,
      _currency,
    };
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.kind != null) ...[
            if (widget.rateB2b != null || widget.rateCost)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        key: ValueKey('price-from-rates-${widget.what}'),
                        icon: const Icon(Icons.price_change_outlined, size: 16),
                        label: Text(widget.rateCost
                            ? 'Pick cost from Service Rates'
                            : 'Pick from Service Rates'),
                        onPressed: _fromRates,
                      ),
                      if (_rateName.isNotEmpty)
                        Text('From: $_rateName',
                            key: ValueKey('price-rate-name-${widget.what}'),
                            style: AppType.bodySmall(color: cc.success)),
                    ]),
              ),
            Wrap(spacing: 8, runSpacing: 14, children: [
              SizedBox(
                width: 210,
                child: KeyedSubtree(
                  key: ValueKey('basis-$_picked'),
                  child: DropdownButtonFormField<String>(
                  key: ValueKey('price-basis-${widget.what}'),
                  initialValue: _basis.id,
                  isExpanded: true,
                  decoration: InputDecoration(
                      labelText: '${widget.what} is charged', isDense: true),
                  items: [
                    for (final b in {
                      ...pricingBasesFor(widget.kind!),
                      _basis,
                    })
                      DropdownMenuItem(value: b.id, child: Text(b.label)),
                  ],
                  onChanged: (v) {
                    setState(() => _basis = pricingBasis(v ?? 'total'));
                    _work();
                  },
                ),
                ),
              ),
              if (_byType)
                for (final (k, r, one, many) in kPaxTypes) ...[
                  SizedBox(
                    width: 92,
                    child: TextField(
                        key: ValueKey('price-qty-${widget.what}-$k'),
                        controller: _qty[k],
                        keyboardType: TextInputType.number,
                        onChanged: (_) => _work(),
                        decoration: InputDecoration(
                            labelText:
                                '${many[0].toUpperCase()}${many.substring(1)}',
                            isDense: true)),
                  ),
                  SizedBox(
                    width: 150,
                    child: TextField(
                        key: ValueKey('price-rate-${widget.what}-$k'),
                        controller: _paxRate[r],
                        keyboardType: TextInputType.number,
                        onChanged: (_) {
                          _rateName = '';
                          _work();
                        },
                        decoration: InputDecoration(
                            labelText: 'Per $one ($_currency)',
                            isDense: true)),
                  ),
                ]
              else if (_basis.factors.isNotEmpty) ...[
                SizedBox(
                  width: 130,
                  child: TextField(
                      key: ValueKey('price-rate-${widget.what}'),
                      controller: _unitRate,
                      keyboardType: TextInputType.number,
                      onChanged: (_) {
                        _rateName = '';
                        _work();
                      },
                      decoration: InputDecoration(
                          labelText: 'Rate ($_currency)', isDense: true)),
                ),
                for (final f in _basis.factors)
                  SizedBox(
                    width: 92,
                    child: TextField(
                        key: ValueKey('price-qty-${widget.what}-$f'),
                        controller: _qty[f],
                        keyboardType: TextInputType.number,
                        onChanged: (_) => _work(),
                        decoration: InputDecoration(
                            labelText:
                                '${f[0].toUpperCase()}${f.substring(1)}',
                            isDense: true)),
                  ),
              ],
            ]),
            if (_basis.factors.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: Text(
                    _worked == null
                        ? _byType
                            ? 'Enter how many adults, children and infants, '
                                'and the price for each: the total is worked '
                                'out from them.'
                            : 'Enter the rate and '
                                '${_basis.factors.join(' and ')}: the total '
                                'is worked out from them.'
                        : _calc,
                    key: ValueKey('price-calc-${widget.what}'),
                    style: AppType.bodySmall(
                            color: _worked == null
                                ? cc.error
                                : cc.textPrimary)
                        .copyWith(fontWeight: FontWeight.w700)),
              ),
          ],
          Row(children: [
            SizedBox(
              width: 150,
              child: DropdownButtonFormField<String>(
                key: ValueKey('fx-convert-${widget.what}-$_picked'),
                initialValue: _currency,
                decoration: InputDecoration(
                    labelText: '${widget.what} currency', isDense: true),
                items: [
                  for (final c in codes)
                    DropdownMenuItem(value: c, child: Text(c)),
                ],
                onChanged: (v) => _pick(v ?? 'PKR'),
              ),
            ),
            if (_currency != 'PKR') ...[
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                    key: ValueKey('fx-convert-${widget.what}-amount'),
                    controller: _amount,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => _apply(),
                    decoration: InputDecoration(
                        labelText: '${widget.what} in $_currency',
                        isDense: true)),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 92,
                child: TextField(
                    key: ValueKey('fx-convert-${widget.what}-roe'),
                    controller: _roe,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => _apply(),
                    decoration: const InputDecoration(
                        labelText: 'ROE', isDense: true)),
              ),
            ],
          ]),
          if (_typedOverNote.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 6),
              child: Text(_typedOverNote,
                  key: ValueKey('fx-convert-${widget.what}-typed-over'),
                  style: AppType.bodySmall(color: cc.textSecondary)),
            ),
          if (_currency != 'PKR')
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 6),
              child: Text(
                  (double.tryParse(_rate) ?? 0) > 0
                      ? _rate == _daily
                          ? '1 $_currency = PKR $_rate (today\'s Daily ROE). '
                              'Type over the ROE to use another rate for '
                              'this entry.'
                          : '1 $_currency = PKR $_rate, typed for this '
                              'entry${_daily.isEmpty ? '' : ' (Daily ROE is $_daily)'}. '
                              'The rupee amount is filled from it.'
                      : _missing
                          ? 'There is no $_currency rate for today in Daily '
                              'ROE. Type the ROE for this entry.'
                          : 'Getting today\'s rate…',
                  key: ValueKey('fx-convert-${widget.what}-note'),
                  style: AppType.bodySmall(
                      color: _missing && (double.tryParse(_rate) ?? 0) <= 0
                          ? cc.error
                          : cc.textSecondary)),
            ),
        ]);
  }
}

/// A day chosen for an entry: today unless the operator picks another.
class EntryDateButton extends StatelessWidget {
  const EntryDateButton(
      {super.key, required this.label, required this.value, required this.onPicked});
  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onPicked;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        icon: const Icon(Icons.event_outlined, size: 16),
        label: Text('$label: ${DateFormat('d MMM yyyy').format(value)}'),
        onPressed: () async {
          final d = await showDatePicker(
            context: context,
            initialDate: value,
            firstDate: DateTime(2020),
            lastDate: DateTime(DateTime.now().year + 2),
          );
          if (d != null) onPicked(d);
        },
      );
}
