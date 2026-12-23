/// Choosing imported travellers for an invoice: the travellers already
/// in the system that no invoice holds yet, searched, ticked, reviewed
/// and confirmed. Nothing is typed or imported a second time.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/service_posting.dart';
import '../../data/traveller_lists.dart';
import 'traveller_register.dart';
import 'widgets/admin_ui.dart';

/// The sheet-import service an invoice category bills.
const kServiceOfInvoiceDept = <String, String>{
  'visas': 'visa',
  'ticketing': 'ticket',
  'hotels': 'hotel',
  'transport': 'transport',
  'umrah': 'umrah',
  'tours': 'tour',
};

Future<List<ImportedTraveller>?> showImportedTravellerPicker(
  BuildContext context, {
  required String service,
  Set<String> alreadyOn = const {},
  String account = '',
  Future<List<ImportedTraveller>> Function() load = fetchEligibleTravellers,
}) =>
    showDialog<List<ImportedTraveller>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ImportedTravellerPicker(
          service: service,
          alreadyOn: alreadyOn,
          account: account,
          load: load),
    );

class ImportedTravellerPicker extends StatefulWidget {
  const ImportedTravellerPicker(
      {super.key,
      required this.service,
      required this.alreadyOn,
      this.account = '',
      required this.load});

  /// The invoice's agent or customer: a typed traveller is kept there.
  final String account;

  /// The invoice's service ('visa', 'ticket'…); '' when it has none.
  final String service;

  /// Record ids already on the invoice: shown, but cannot be ticked.
  final Set<String> alreadyOn;
  final Future<List<ImportedTraveller>> Function() load;

  @override
  State<ImportedTravellerPicker> createState() => _State();
}

class _State extends State<ImportedTravellerPicker> {
  List<ImportedTraveller>? _all;
  String? _error;
  String _q = '';
  // An invoice with no sheet service opens on every service, as the
  // filter says ('*'), not on saved lists alone.
  late String _service = widget.service.isEmpty ? '*' : widget.service;
  String _status = '';
  final _ticked = <String>{};
  bool _review = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final got = await widget.load();
      if (mounted) setState(() => _all = got);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  /// A pilgrim who was never imported: saved to the Traveller Register,
  /// then ticked here like any other.
  Future<void> _typeNew() async {
    final typed = await typeNewTraveller(context,
        ProviderScope.containerOf(context).read(travellerListApiProvider),
        name0: _q.trim(), account: widget.account);
    if (typed == null || !mounted) return;
    await _load();
    if (!mounted) return;
    final hit = (_all ?? const <ImportedTraveller>[])
        .where((t) =>
            t.source == 'list' &&
            (typed.passport.isNotEmpty
                ? t.passport.toUpperCase() == typed.passport
                : t.name.toLowerCase() == typed.name.toLowerCase()))
        .firstOrNull;
    setState(() {
      if (hit != null && !widget.alreadyOn.contains(hit.id)) {
        _ticked.add(hit.id);
        _service = '*';
        _status = '';
      }
    });
    if (hit == null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Saved, but that traveller is already on an '
              'invoice, so cannot be added here.')));
    }
  }

  String _day(String iso) => iso.length >= 10 ? iso.substring(0, 10) : '';

  @override
  Widget build(BuildContext context) {
    final all = _all ?? const <ImportedTraveller>[];
    final q = _q.trim().toLowerCase();
    final shown = [
      for (final t in all)
        // A saved-list traveller serves any service, as in the
        // register; 'list' shows saved lists alone.
        if ((_service == 'list'
                ? t.source == 'list'
                : _service == '*' ||
                    t.service == _service ||
                    t.source == 'list') &&
            (_status.isEmpty || t.status == _status) &&
            (q.isEmpty ||
                '${t.name} ${t.passport} ${t.batch} ${t.account} ${t.type}'
                    .toLowerCase()
                    .contains(q)))
          t,
    ];
    final free = [
      for (final t in shown)
        if (!widget.alreadyOn.contains(t.id)) t,
    ];
    final chosen = [
      for (final t in all)
        if (_ticked.contains(t.id)) t,
    ];
    final allTicked = free.isNotEmpty && free.every((t) => _ticked.contains(t.id));
    final services = <String, String>{
      if (widget.service.isNotEmpty)
        widget.service: kPostingServices[widget.service] ?? widget.service,
      '*': 'All services',
      for (final e in kPostingServices.entries)
        if (e.key != widget.service) e.key: e.value,
      'list': 'Saved lists (no service)',
    };
    final statuses = {for (final t in all) t.status}.toList()..sort();

    Widget row(ImportedTraveller t, {bool review = false}) {
      final on = widget.alreadyOn.contains(t.id);
      return InkWell(
        key: ValueKey('imported-row-${t.id}'),
        onTap: on
            ? null
            : () => setState(() => _ticked.contains(t.id)
                ? _ticked.remove(t.id)
                : _ticked.add(t.id)),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: cc.line))),
          child: Row(children: [
            SizedBox(
              width: 40,
              child: review
                  ? IconButton(
                      tooltip: 'Take off the selection',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () => setState(() => _ticked.remove(t.id)),
                    )
                  : Checkbox(
                      value: on || _ticked.contains(t.id),
                      onChanged: on
                          ? null
                          : (v) => setState(() => v == true
                              ? _ticked.add(t.id)
                              : _ticked.remove(t.id)),
                    ),
            ),
            Expanded(
              flex: 5,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.name,
                        style: AppType.bodySmall(color: cc.textPrimary)
                            .copyWith(fontWeight: FontWeight.w700)),
                    Text(
                        [
                          if (t.passport.isNotEmpty) 'Passport ${t.passport}',
                          if (t.nationality.isNotEmpty) t.nationality,
                        ].join(' · '),
                        style: AppType.bodySmall(color: cc.textSecondary)),
                  ]),
            ),
            Expanded(
              flex: 4,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        [t.serviceLabel, if (t.type.isNotEmpty) t.type]
                            .join(' · '),
                        style: AppType.bodySmall(color: cc.textPrimary)),
                    Text(
                        [
                          if (_day(t.importedAt).isNotEmpty)
                            'Imported ${_day(t.importedAt)}',
                          if (t.batch.isNotEmpty) t.batch,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodySmall(color: cc.textTertiary)),
                  ]),
            ),
            Expanded(
              flex: 3,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(on ? 'On this invoice' : t.status,
                        style: AppType.bodySmall(
                            color: on ? cc.success : cc.warning)),
                    Text(
                        [
                          'Not posted',
                          if (t.account.isNotEmpty) t.account,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodySmall(color: cc.textTertiary)),
                  ]),
            ),
          ]),
        ),
      );
    }

    return AlertDialog(
      title: Text(_review
          ? 'Check the travellers to add'
          : 'Select imported travellers'),
      content: SizedBox(
        width: 860,
        height: 560,
        child: _error != null
            ? Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_error!, style: AppType.bodySmall(color: cc.error)),
                TextButton(onPressed: _load, child: const Text('Try again')),
              ])
            : _all == null
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        if (!_review) ...[
                          Text(
                              'Travellers already imported and not yet on '
                              'any invoice or account. They are linked to '
                              'this invoice when it is saved, and leave '
                              'this list.',
                              style:
                                  AppType.bodySmall(color: cc.textSecondary)),
                          const SizedBox(height: AppSpace.sm),
                          Wrap(
                              spacing: AppSpace.sm,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                SizedBox(
                                  width: 320,
                                  child: TextField(
                                    key: const ValueKey('imported-search'),
                                    autofocus: true,
                                    onChanged: (v) => setState(() => _q = v),
                                    decoration: const InputDecoration(
                                        isDense: true,
                                        hintText:
                                            'Name, passport, import or agent',
                                        prefixIcon:
                                            Icon(Icons.search, size: 18)),
                                  ),
                                ),
                                FilterDropdown<String>(
                                  label: 'Service',
                                  value: _service,
                                  items: services.keys.toList(),
                                  display: (k) => services[k] ?? k,
                                  onChanged: (v) =>
                                      setState(() => _service = v),
                                ),
                                FilterDropdown<String>(
                                  label: 'Status',
                                  value: _status,
                                  items: ['', ...statuses],
                                  display: (k) => k.isEmpty ? 'All' : k,
                                  onChanged: (v) =>
                                      setState(() => _status = v),
                                ),
                              ]),
                          const SizedBox(height: AppSpace.sm),
                          Row(children: [
                            Checkbox(
                              key: const ValueKey('imported-all'),
                              value: allTicked,
                              onChanged: free.isEmpty
                                  ? null
                                  : (v) => setState(() {
                                        for (final t in free) {
                                          v == true
                                              ? _ticked.add(t.id)
                                              : _ticked.remove(t.id);
                                        }
                                      }),
                            ),
                            Text('Select all ${free.length} shown',
                                style: AppType.bodySmall(
                                    color: cc.textSecondary)),
                            const Spacer(),
                            Text('${chosen.length} selected',
                                key: const ValueKey('imported-count'),
                                style: AppType.bodySmall(color: cc.textPrimary)
                                    .copyWith(fontWeight: FontWeight.w700)),
                          ]),
                        ] else
                          Text(
                              '${chosen.length} traveller'
                              '${chosen.length == 1 ? '' : 's'} will be '
                              'added, one invoice line each. The price is '
                              'asked next; each description can be edited '
                              'on the invoice.',
                              style:
                                  AppType.bodySmall(color: cc.textSecondary)),
                        Divider(height: 12, color: cc.lineStrong),
                        Expanded(
                          child: (_review ? chosen : shown).isEmpty
                              ? Center(
                                  child: Text(
                                      all.isEmpty
                                          ? 'No imported traveller is '
                                              'waiting. Type a new traveller '
                                              'below, or import a sheet in '
                                              'the Posting Center.'
                                          : 'No free traveller matches. '
                                              'Change the service or the '
                                              'search.',
                                      style: AppType.bodySmall(
                                          color: cc.textSecondary)))
                              : ListView(children: [
                                  for (final t in _review ? chosen : shown)
                                    row(t, review: _review),
                                ]),
                        ),
                      ]),
      ),
      actions: [
        if (!_review)
          FilledButton.tonalIcon(
              key: const ValueKey('imported-type-new'),
              icon: const Icon(Icons.person_add_alt_1_outlined, size: 16),
              label: const Text('Type a new traveller'),
              onPressed: _all == null ? null : _typeNew),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        if (_review)
          TextButton(
              onPressed: () => setState(() => _review = false),
              child: const Text('Back to the list')),
        FilledButton(
          key: ValueKey(_review ? 'imported-confirm' : 'imported-review'),
          onPressed: chosen.isEmpty
              ? null
              : _review
                  ? () => Navigator.pop(context, chosen)
                  : () => setState(() => _review = true),
          child: Text(_review
              ? 'Add ${chosen.length} to the invoice'
              : 'Review ${chosen.length} selected'),
        ),
      ],
    );
  }
}
