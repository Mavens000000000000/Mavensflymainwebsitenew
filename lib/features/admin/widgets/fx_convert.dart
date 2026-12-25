/// "Priced in SAR / USD": type the amount in that currency and the
/// rupee box beside it is filled at the day's rate from Daily ROE —
/// or type the rupees and the foreign amount is filled from them
/// (owner rule, 25 Dec: currency conversion works both ways on every
/// entry screen). The currency, amount and rate are handed back to
/// be kept.
library;

import '../../../core/utils/format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/typography.dart';
import '../../../data/fx_api.dart';
import '../../../data/pricing_basis.dart';
import '../service_rate_picker.dart';

typedef FxPrice = ({String currency, String amount, String rate});

class FxConvert extends ConsumerStatefulWidget {
  const FxConvert({
    super.key,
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
  });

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
  late final _amount = TextEditingController(
    text: widget.initial?.amount ?? '',
  );

  /// The ROE in use: today's Daily ROE until one is typed over it.
  late final _roe = TextEditingController(text: widget.initial?.rate ?? '');
  String get _rate => _roe.text.replaceAll(',', '').trim();

  /// Today's Daily ROE; '' when there is none.
  String _daily = '';
  bool _missing = false;

  /// Which side the operator typed in last: 'fx' or 'pkr'. A rate
  /// change moves the other side, never the side typed (the receive
  /// payment pattern).
  String _lastEdited = 'fx';

  /// True while this box itself writes the rupee box, so its own
  /// writing is never read back as the operator typing rupees.
  bool _writingPkr = false;

  @override
  void initState() {
    super.initState();
    widget.pkr.addListener(_pkrTyped);
  }

  void _setPkr(String text) {
    _writingPkr = true;
    widget.pkr.text = text;
    _writingPkr = false;
  }

  /// Rupees typed in the form's own box: the foreign amount fills in
  /// automatic at the ROE beside it.
  void _pkrTyped() {
    if (_writingPkr || _currency == 'PKR' || !mounted) return;
    _lastEdited = 'pkr';
    _apply();
  }

  late PricingBasis _basis = pricingBasis(widget.initialBasis['basis'] ?? '');
  late final _unitRate = TextEditingController(
    text: widget.initialBasis['rate'] ?? '',
  );
  late final Map<String, TextEditingController> _qty = {
    for (final f in const [
      'rooms',
      'nights',
      'persons',
      'vehicles',
      'days',
      'sectors',
      'groups',
      'units',
      'adults',
      'children',
      'infants',
    ])
      f: TextEditingController(
        text:
            widget.initialBasis[f] ??
            ((widget.counts[f] ?? 0) > 0 ? '${widget.counts[f]}' : ''),
      ),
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

  Future<void> _fromRates() async {
    final r = await showServiceRatePicker(
      context,
      kind: widget.kind!,
      b2b: widget.rateB2b ?? false,
      cost: widget.rateCost,
    );
    if (r == null || !mounted) return;
    widget.onRatePicked?.call(r);
    setState(() {
      _basis = r.basis;
      _unitRate.text = '${r.rate}';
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
      old.pkr.removeListener(_pkrTyped);
      widget.pkr.addListener(_pkrTyped);
    }
    // Dates or rooms changed on the form: the quantities follow, and
    // the total is worked out again.
    var changed = false;
    // A price agreed by hand is never replaced: the new sum is offered
    // beside it.
    final agreed = _agreedByHand;
    for (final e in widget.counts.entries) {
      if (e.value > 0 && e.value != (old.counts[e.key] ?? 0)) {
        _qty[e.key]?.text = '${e.value}';
        changed = true;
      }
    }
    if (changed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (agreed || _offer) {
          setState(() => _offer = true);
        } else {
          _work();
        }
      });
    }
  }

  /// The counts moved under an agreed price: the new sum is offered.
  bool _offer = false;

  /// Whether the price stands at another figure than the rate comes to,
  /// in its own currency or in rupees.
  bool get _agreedByHand {
    final worked = _worked;
    if (worked == null) return false;
    final pkr = parseAmount(widget.pkr.text) ?? 0;
    if (_currency == 'PKR') return pkr > 0 && (pkr - worked).abs() >= 0.5;
    final amount = parseAmount(_amount.text) ?? 0;
    final roe = num.tryParse(_rate) ?? 0;
    return (amount > 0 && (amount - worked).abs() >= 0.01) ||
        (pkr > 0 && roe > 0 && (pkr - money2(amount * roe)).abs() >= 1);
  }

  /// Rate × quantities into the amount box, then the rupees from it.
  void _work() {
    _offer = false;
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
      _setPkr(MoneyFormat().format(total));
      widget.onChanged(null);
    } else {
      _amount.text = text;
      _lastEdited = 'fx';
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
    widget.pkr.removeListener(_pkrTyped);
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
    });
    if (c == 'PKR') {
      widget.onProblem?.call('');
      widget.onChanged(null);
      _work();
      return;
    }
    // Rupees already typed and no foreign amount yet: they lead, and
    // the foreign amount fills in when the rate lands.
    if ((parseAmount(_amount.text) ?? 0) <= 0 &&
        (parseAmount(widget.pkr.text) ?? 0) > 0) {
      _lastEdited = 'pkr';
    }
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
    _apply();
  }

  void _apply() {
    final rate = double.tryParse(_rate) ?? 0;
    if (_currency != 'PKR' && _lastEdited == 'pkr') {
      // Rupees lead: they stay exactly as typed, and the foreign
      // amount is worked out from them at the ROE.
      final pkr = parseAmount(widget.pkr.text) ?? 0;
      widget.onProblem?.call(
        pkr > 0 && rate <= 0
            ? '${widget.what} is typed in PKR but has no ROE, so the '
                  '$_currency amount cannot be worked out. Type the ROE '
                  'beside it, or change its currency to PKR. Nothing was '
                  'saved.'
            : '',
      );
      final fx = fxFromPkr(pkr, rate);
      if (fx == null) {
        widget.onChanged(null);
        setState(() {});
        return;
      }
      _amount.text = fxAmountText(fx);
      // The books take the pair only when they agree within a rupee:
      // at a high rate two decimals are worth more than that, so the
      // amount handed back keeps more of them (the box still shows
      // two). The rupees typed are what posts.
      final kept = (fx * rate - pkr).abs() < 0.9
          ? fx
          : (pkr / rate * 10000).round() / 10000;
      widget.onChanged((
        currency: _currency,
        amount: kept == kept.roundToDouble()
            ? '${kept.round()}'
            : kept
                  .toStringAsFixed(4)
                  .replaceFirst(RegExp(r'0+$'), '')
                  .replaceFirst(RegExp(r'\.$'), ''),
        rate: _rate,
      ));
      setState(() {});
      return;
    }
    final units = double.tryParse(_amount.text.replaceAll(',', '').trim()) ?? 0;
    widget.onProblem?.call(
      _currency != 'PKR' && units > 0 && rate <= 0
          ? '${widget.what} is typed in $_currency but has no ROE, so it '
                'has no rupee amount. Type the ROE beside it, or change its '
                'currency to PKR. Nothing was saved.'
          : '',
    );
    if (_currency == 'PKR' || units <= 0 || rate <= 0) {
      widget.onChanged(null);
      setState(() {});
      return;
    }
    _setPkr(MoneyFormat().format(money2(units * rate)));
    widget.onChanged((
      currency: _currency,
      amount: _amount.text.trim(),
      rate: _rate,
    ));
    setState(() {});
  }

  Widget _currencyBox(Set<String> codes) => DropdownButtonFormField<String>(
    key: ValueKey('fx-convert-${widget.what}-$_picked'),
    initialValue: _currency,
    decoration: InputDecoration(
      labelText: '${widget.what} currency',
      isDense: true,
    ),
    items: [for (final c in codes) DropdownMenuItem(value: c, child: Text(c))],
    onChanged: (v) => _pick(v ?? 'PKR'),
  );

  /// Currency, amount and ROE in one row. On a narrow form the amount
  /// takes a line of its own, so every figure of it can be read.
  Widget _foreign(Set<String> codes) {
    final amount = TextField(
      key: ValueKey('fx-convert-${widget.what}-amount'),
      controller: _amount,
      keyboardType: TextInputType.number,
      onChanged: (_) {
        _lastEdited = 'fx';
        _apply();
      },
      decoration: InputDecoration(
        labelText: '${widget.what} in $_currency',
        isDense: true,
      ),
    );
    final roe = SizedBox(
      width: 92,
      child: TextField(
        key: ValueKey('fx-convert-${widget.what}-roe'),
        controller: _roe,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => _apply(),
        decoration: const InputDecoration(labelText: 'ROE', isDense: true),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth >= 420
          ? Row(
              children: [
                SizedBox(width: 150, child: _currencyBox(codes)),
                const SizedBox(width: 8),
                Expanded(child: amount),
                const SizedBox(width: 8),
                roe,
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(child: _currencyBox(codes)),
                    const SizedBox(width: 8),
                    roe,
                  ],
                ),
                const SizedBox(height: 8),
                amount,
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final codes = {
      'PKR',
      'SAR',
      'USD',
      'AED',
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
                    label: Text(
                      widget.rateCost
                          ? 'Pick cost from Service Rates'
                          : 'Pick from Service Rates',
                    ),
                    onPressed: _fromRates,
                  ),
                  if (_rateName.isNotEmpty)
                    Text(
                      'From: $_rateName',
                      key: ValueKey('price-rate-name-${widget.what}'),
                      style: AppType.bodySmall(color: cc.success),
                    ),
                ],
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 14,
            children: [
              SizedBox(
                width: 210,
                child: KeyedSubtree(
                  key: ValueKey('basis-$_picked'),
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('price-basis-${widget.what}'),
                    initialValue: _basis.id,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: '${widget.what} is charged',
                      isDense: true,
                    ),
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
                        isDense: true,
                      ),
                    ),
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
                        isDense: true,
                      ),
                    ),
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
                      labelText: 'Rate ($_currency)',
                      isDense: true,
                    ),
                  ),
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
                        labelText: '${f[0].toUpperCase()}${f.substring(1)}',
                        isDense: true,
                      ),
                    ),
                  ),
              ],
            ],
          ),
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
                  color: _worked == null ? cc.error : cc.textPrimary,
                ).copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          if (_offer && _agreedByHand)
            Row(
              children: [
                Flexible(
                  child: Text(
                    'The agreed price stays. The rate now comes to '
                    '$_currency ${MoneyFormat().format(_worked!)}.',
                    key: ValueKey('price-offer-${widget.what}'),
                    style: AppType.bodySmall(color: cc.warning),
                  ),
                ),
                TextButton(onPressed: _work, child: const Text('Use it')),
              ],
            ),
        ],
        _currency == 'PKR'
            // In a row: it takes the width of the form, or a form that
            // centres what is narrower moves all of these boxes in.
            ? Row(children: [SizedBox(width: 150, child: _currencyBox(codes))])
            : _foreign(codes),
        if (_currency != 'PKR')
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 6),
            child: Text(
              (double.tryParse(_rate) ?? 0) > 0
                  ? _rate == _daily
                        ? '1 $_currency = PKR $_rate (today\'s Daily ROE). '
                              'Type over the ROE to use another rate for '
                              'this entry. Type either amount — the '
                              'other fills in automatic.'
                        : '1 $_currency = PKR $_rate, typed for this '
                              'entry${_daily.isEmpty ? '' : ' (Daily ROE is $_daily)'}. '
                              'Type either amount — the other fills in '
                              'automatic.'
                  : _missing
                  ? 'There is no $_currency rate for today in Daily '
                        'ROE. Type the ROE for this entry.'
                  : 'Getting today\'s rate…',
              key: ValueKey('fx-convert-${widget.what}-note'),
              style: AppType.bodySmall(
                color: _missing && (double.tryParse(_rate) ?? 0) <= 0
                    ? cc.error
                    : cc.textSecondary,
              ),
            ),
          ),
      ],
    );
  }
}

/// A day chosen for an entry: today unless the operator picks another.
class EntryDateButton extends StatelessWidget {
  const EntryDateButton({
    super.key,
    required this.label,
    required this.value,
    required this.onPicked,
  });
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
