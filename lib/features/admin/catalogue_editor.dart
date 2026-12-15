/// The form a rate desk fills to add a service or change its working
/// copy. Saving makes a draft; nothing reaches Sales from here.
library;

import 'package:flutter/material.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/service_catalogue.dart';

Future<RateContent?> showRateEditor(BuildContext context,
        {RateContent? initial}) =>
    showDialog<RateContent>(
        context: context,
        barrierDismissible: false,
        builder: (_) => RateEditorDialog(initial: initial));

class _RateRow {
  _RateRow([RateLine? r])
      : label = TextEditingController(text: r?.label ?? ''),
        amount = TextEditingController(
            text: r == null
                ? ''
                : (r.amount == r.amount.roundToDouble()
                    ? '${r.amount.round()}'
                    : '${r.amount}')),
        unit = TextEditingController(text: r?.unit ?? ''),
        currency = r?.currency ?? 'PKR';
  final TextEditingController label;
  final TextEditingController amount;
  final TextEditingController unit;
  String currency;
  void dispose() {
    label.dispose();
    amount.dispose();
    unit.dispose();
  }
}

class RateEditorDialog extends StatefulWidget {
  const RateEditorDialog({super.key, this.initial});
  final RateContent? initial;

  @override
  State<RateEditorDialog> createState() => _RateEditorState();
}

class _RateEditorState extends State<RateEditorDialog> {
  late String _category = widget.initial?.category ?? '';
  late String _availability = widget.initial?.availability ?? 'available';
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _destination =
      TextEditingController(text: widget.initial?.destination ?? '');
  late final _description =
      TextEditingController(text: widget.initial?.description ?? '');
  late final _selling =
      TextEditingController(text: widget.initial?.sellingDetails ?? '');
  late final _incl = TextEditingController(
      text: (widget.initial?.inclusions ?? const []).join('\n'));
  late final _excl = TextEditingController(
      text: (widget.initial?.exclusions ?? const []).join('\n'));
  late final _terms = TextEditingController(text: widget.initial?.terms ?? '');
  late final _offer = {
    for (final f in kOfferFields)
      f.$1: TextEditingController(text: widget.initial?.offer[f.$1] ?? ''),
  };
  late final _sourcing = {
    for (final f in kSourcingFields)
      f.$1: TextEditingController(text: widget.initial?.sourcing[f.$1] ?? ''),
  };
  late final _instructions =
      TextEditingController(text: widget.initial?.instructions ?? '');
  late String _from = widget.initial?.validFrom ?? '';
  late String _to = widget.initial?.validTo ?? '';
  late final List<_RateRow> _rates = [
    for (final r in widget.initial?.rates ?? const <RateLine>[]) _RateRow(r),
    if ((widget.initial?.rates ?? const []).isEmpty) _RateRow(),
  ];
  String? _error;

  @override
  void dispose() {
    for (final c in [
      _name, _destination, _description, _selling, _incl, _excl, _terms,
      _instructions,
    ]) {
      c.dispose();
    }
    for (final r in _rates) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(bool from) async {
    final now = DateTime.now();
    final d = await showDatePicker(
        context: context,
        initialDate: DateTime.tryParse(from ? _from : _to) ?? now,
        firstDate: DateTime(now.year - 1),
        lastDate: DateTime(now.year + 4));
    if (d == null) return;
    final s =
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    setState(() => from ? _from = s : _to = s);
  }

  List<String> _lines(TextEditingController c) => [
        for (final l in c.text.split('\n'))
          if (l.trim().isNotEmpty) l.trim(),
      ];

  void _save() {
    final rates = <RateLine>[];
    for (final r in _rates) {
      final label = r.label.text.trim();
      final raw = r.amount.text.replaceAll(',', '').trim();
      if (label.isEmpty && raw.isEmpty) continue;
      final amount = num.tryParse(raw);
      if (label.isEmpty || amount == null || amount < 0) {
        setState(() => _error =
            'Every rate needs a label and an amount in figures.');
        return;
      }
      rates.add(RateLine(
          label: label,
          amount: amount,
          currency: r.currency,
          unit: r.unit.text.trim()));
    }
    if (_category.isEmpty) {
      setState(() => _error = 'Choose the service category.');
      return;
    }
    if (_name.text.trim().length < 3) {
      setState(() => _error = 'Give the service a name.');
      return;
    }
    if (_from.isNotEmpty && _to.isNotEmpty && _to.compareTo(_from) < 0) {
      setState(() => _error = 'Valid to is before valid from.');
      return;
    }
    Navigator.pop(
        context,
        RateContent(
          category: _category,
          name: _name.text.trim(),
          destination: _destination.text.trim(),
          description: _description.text.trim(),
          sellingDetails: _selling.text.trim(),
          rates: rates,
          validFrom: _from,
          validTo: _to,
          inclusions: _lines(_incl),
          exclusions: _lines(_excl),
          terms: _terms.text.trim(),
          instructions: _instructions.text.trim(),
          availability: _availability,
          offer: kOfferCategories.contains(_category)
              ? {
                  for (final e in _offer.entries)
                    if (e.value.text.trim().isNotEmpty)
                      e.key: e.value.text.trim(),
                }
              : const {},
          sourcing: {
            for (final e in _sourcing.entries)
              if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
          },
        ));
  }

  @override
  Widget build(BuildContext context) {
    Widget field(TextEditingController c, String label,
            {int lines = 1, String? hint, int? max}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.smd),
          child: TextField(
            controller: c,
            minLines: lines,
            maxLines: lines == 1 ? 1 : lines + 3,
            maxLength: max,
            decoration: InputDecoration(
                labelText: label, hintText: hint, counterText: ''),
          ),
        );
    Widget date(String label, String value, bool from) => Expanded(
          child: InkWell(
            onTap: () => _pick(from),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: label,
                suffixIcon: value.isEmpty
                    ? const Icon(Icons.event_outlined, size: 18)
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () =>
                            setState(() => from ? _from = '' : _to = '')),
              ),
              child: Text(value.isEmpty ? 'Not set' : value),
            ),
          ),
        );
    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpace.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 900),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.initial == null ? 'Add service' : 'Edit service',
                  style: AppType.h2Page()),
              Text(
                  'Saved as a draft. Sales sees it only after it is '
                  'approved and published.',
                  style: AppType.bodySmall(color: cc.textSecondary)),
              const SizedBox(height: AppSpace.md),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DropdownButtonFormField<String>(
                        key: const ValueKey('rate-category'),
                        initialValue: _category.isEmpty ? null : _category,
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'Service category'),
                        items: [
                          for (final c in kRateCategories)
                            DropdownMenuItem(value: c.$1, child: Text(c.$2)),
                        ],
                        onChanged: (v) => setState(() => _category = v ?? ''),
                      ),
                      const SizedBox(height: AppSpace.smd),
                      field(_name, 'Service name',
                          hint: 'Swissotel Makkah, 5 nights', max: 120),
                      field(_destination, 'City or destination', max: 80),
                      field(_description, 'Description', lines: 3, max: 2000),
                      if (kOfferCategories.contains(_category)) ...[
                        Text('TICKET / OFFER DETAILS',
                            style: AppType.eyebrow(color: cc.textTertiary)),
                        const SizedBox(height: AppSpace.xs),
                        for (final f in kOfferFields)
                          field(_offer[f.$1]!, f.$2,
                              hint: f.$1.endsWith('Date') ||
                                      f.$1.endsWith('Deadline')
                                  ? 'YYYY-MM-DD'
                                  : f.$1 == 'sector'
                                      ? 'LHE - JED - LHE'
                                      : null,
                              lines: f.$1 == 'conditions' ? 2 : 1,
                              max: f.$1 == 'conditions' ? 600 : 80),
                      ],
                      Text('VENDOR AND SOURCE  ·  NOT SHOWN TO SALES AGENTS',
                          style: AppType.eyebrow(color: cc.textTertiary)),
                      const SizedBox(height: AppSpace.xs),
                      for (final f in kSourcingFields)
                        field(_sourcing[f.$1]!, f.$2,
                            lines: f.$1 == 'remarks' ? 2 : 1,
                            max: f.$1 == 'remarks' ? 400 : 100),
                      Text('RATES',
                          style: AppType.eyebrow(color: cc.textTertiary)),
                      const SizedBox(height: AppSpace.xs),
                      for (var i = 0; i < _rates.length; i++)
                        Padding(
                          padding:
                              const EdgeInsets.only(bottom: AppSpace.sm),
                          child: Row(children: [
                            Expanded(
                              flex: 4,
                              child: TextField(
                                  controller: _rates[i].label,
                                  decoration: const InputDecoration(
                                      labelText: 'Rate for',
                                      hintText: 'Double room')),
                            ),
                            const SizedBox(width: AppSpace.sm),
                            SizedBox(
                              width: 92,
                              child: DropdownButtonFormField<String>(
                                initialValue: _rates[i].currency,
                                decoration: const InputDecoration(
                                    labelText: 'Currency'),
                                items: [
                                  for (final c in kRateCurrencies)
                                    DropdownMenuItem(
                                        value: c, child: Text(c)),
                                ],
                                onChanged: (v) => setState(
                                    () => _rates[i].currency = v ?? 'PKR'),
                              ),
                            ),
                            const SizedBox(width: AppSpace.sm),
                            Expanded(
                              flex: 2,
                              child: TextField(
                                  controller: _rates[i].amount,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                      labelText: 'Amount')),
                            ),
                            const SizedBox(width: AppSpace.sm),
                            Expanded(
                              flex: 2,
                              child: TextField(
                                  controller: _rates[i].unit,
                                  decoration: const InputDecoration(
                                      labelText: 'Per',
                                      hintText: 'per night')),
                            ),
                            IconButton(
                                tooltip: 'Remove this rate',
                                onPressed: _rates.length == 1
                                    ? null
                                    : () => setState(
                                        () => _rates.removeAt(i).dispose()),
                                icon: const Icon(Icons.delete_outline)),
                          ]),
                        ),
                      TextButton.icon(
                          onPressed: () =>
                              setState(() => _rates.add(_RateRow())),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Add rate')),
                      const SizedBox(height: AppSpace.sm),
                      Row(children: [
                        date('Valid from', _from, true),
                        const SizedBox(width: AppSpace.sm),
                        date('Valid to', _to, false),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _availability,
                            decoration: const InputDecoration(
                                labelText: 'Availability'),
                            items: [
                              for (final a in kRateAvailability.entries)
                                DropdownMenuItem(
                                    value: a.key, child: Text(a.value)),
                            ],
                            onChanged: (v) => setState(
                                () => _availability = v ?? 'available'),
                          ),
                        ),
                      ]),
                      const SizedBox(height: AppSpace.smd),
                      field(_selling, 'Selling details',
                          lines: 2, max: 2000),
                      field(_incl, 'Included (one per line)', lines: 3),
                      field(_excl, 'Not included (one per line)', lines: 2),
                      field(_terms, 'Terms and conditions',
                          lines: 3, max: 3000),
                      field(_instructions,
                          'Selling instructions (staff only, not on the brochure)',
                          lines: 2, max: 1500),
                    ],
                  ),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.sm),
                  child: Text(_error!, style: AppType.body(color: cc.error)),
                ),
              const SizedBox(height: AppSpace.md),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel')),
                const SizedBox(width: AppSpace.sm),
                FilledButton(
                    key: const ValueKey('rate-save'),
                    onPressed: _save,
                    child: const Text('Save draft')),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
