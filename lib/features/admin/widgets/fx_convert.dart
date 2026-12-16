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

typedef FxPrice = ({String currency, String amount, String rate});

class FxConvert extends ConsumerStatefulWidget {
  const FxConvert(
      {super.key,
      required this.what,
      required this.pkr,
      required this.onChanged,
      this.initial});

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
  late String _rate = widget.initial?.rate ?? '';
  bool _missing = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pick(String c) async {
    setState(() {
      _currency = c;
      _rate = '';
      _missing = false;
    });
    if (c == 'PKR') return widget.onChanged(null);
    try {
      final s = await ref.read(fxApiProvider).rate(c);
      if (!mounted || _currency != c) return;
      setState(() {
        _rate = s.missing ? '' : s.rate;
        _missing = s.missing;
      });
    } catch (_) {
      if (mounted) setState(() => _missing = true);
    }
    _apply();
  }

  void _apply() {
    final units = double.tryParse(_amount.text.replaceAll(',', '').trim()) ?? 0;
    final rate = double.tryParse(_rate) ?? 0;
    if (_currency == 'PKR' || units <= 0 || rate <= 0) {
      widget.onChanged(null);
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
          Row(children: [
            SizedBox(
              width: 150,
              child: DropdownButtonFormField<String>(
                key: ValueKey('fx-convert-${widget.what}'),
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
            ],
          ]),
          if (_currency != 'PKR')
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 6),
              child: Text(
                  _missing
                      ? 'There is no $_currency rate for today. Add it in '
                          'Daily ROE Management, or type the rupee amount.'
                      : _rate.isEmpty
                          ? 'Getting today\'s rate…'
                          : '1 $_currency = PKR $_rate today. The rupee '
                              'amount below is filled from it.',
                  style: AppType.bodySmall(
                      color: _missing ? cc.error : cc.textSecondary)),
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
