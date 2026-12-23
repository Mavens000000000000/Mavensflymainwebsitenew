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
import 'widgets/app_table.dart' show appTableOnPhone;
import 'widgets/same_name.dart';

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
        name0: _q.trim(), account: widget.account, ticking: true);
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
    if (hit != null && !widget.alreadyOn.contains(hit.id)) {
      setState(() {
        _service = '*';
        _status = '';
      });
      await _tick(hit, true);
    }
    if (hit == null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Saved, but that traveller is already on an '
              'invoice, so cannot be added here.')));
    }
  }

  String _day(String iso) => iso.length >= 10 ? iso.substring(0, 10) : '';

  static String _statusOf(ImportedTraveller t) =>
      t.linkCheck.isEmpty ? t.status : kSameNameStatus;

  /// Ticks [t], or takes the tick away. One whose name is on an invoice
  /// already is ticked as a different person, or not at all.
  Future<void> _tick(ImportedTraveller t, bool on) async {
    if (on &&
        t.linkCheck.isNotEmpty &&
        !await askDifferentPerson(context, t.linkCheck)) {
      return;
    }
    if (!mounted) return;
    setState(() => on ? _ticked.add(t.id) : _ticked.remove(t.id));
  }

  @override
  Widget build(BuildContext context) {
    final all = _all ?? const <ImportedTraveller>[];
    final q = _q.trim().toLowerCase();
    final shown = [
      for (final t in all)
        if ((_service == '*' ||
                t.service == _service ||
                (_service == 'list' && t.source == 'list')) &&
            (_status.isEmpty || _statusOf(t) == _status) &&
            (q.isEmpty ||
                '${t.name} ${t.passport} ${t.batch} ${t.account} ${t.type}'
                    .toLowerCase()
                    .contains(q)))
          t,
    ];
    // One tick for all of them is no answer about a name that is on an
    // invoice already: those are ticked one by one.
    final free = [
      for (final t in shown)
        if (!widget.alreadyOn.contains(t.id) && t.linkCheck.isEmpty) t,
    ];
    final asked = shown
        .where((t) =>
            t.linkCheck.isNotEmpty && !widget.alreadyOn.contains(t.id))
        .length;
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
    final statuses = {for (final t in all) _statusOf(t)}.toList()..sort();

    final phone = appTableOnPhone(context);
    Widget row(ImportedTraveller t, {bool review = false}) {
      final on = widget.alreadyOn.contains(t.id);
      final status = Text(on ? 'On this invoice' : _statusOf(t),
          style: AppType.bodySmall(color: on ? cc.success : cc.warning));
      List<Widget> small(List<String> words, Color color, {int? lines}) => [
            if (words.any((w) => w.isNotEmpty))
              Text(words.where((w) => w.isNotEmpty).join(' · '),
                  maxLines: phone ? null : lines,
                  overflow:
                      phone || lines == null ? null : TextOverflow.ellipsis,
                  style: AppType.bodySmall(color: color)),
          ];
      final who = [
        Text(t.name,
            style: AppType.bodySmall(color: cc.textPrimary)
                .copyWith(fontWeight: FontWeight.w700)),
        ...small([
          if (t.passport.isNotEmpty) 'Passport ${t.passport}',
          t.nationality,
        ], cc.textSecondary),
      ];
      final what = [
        ...small([t.serviceLabel, t.type], cc.textPrimary),
        ...small([
          if (_day(t.importedAt).isNotEmpty) 'Imported ${_day(t.importedAt)}',
          t.batch,
        ], cc.textTertiary, lines: 1),
      ];
      final where = [
        status,
        ...small(['Not posted', t.account], cc.textTertiary, lines: 1),
      ];
      Widget column(List<Widget> texts) => Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: texts);
      final note = t.linkCheck.isNotEmpty && !on;
      return InkWell(
        key: ValueKey('imported-row-${t.id}'),
        onTap: on ? null : () => _tick(t, !_ticked.contains(t.id)),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: cc.line))),
          child: Row(
              crossAxisAlignment: phone || note
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 40,
                  child: review
                      ? IconButton(
                          tooltip: 'Take off the selection',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () => _tick(t, false),
                        )
                      : Checkbox(
                          value: on || _ticked.contains(t.id),
                          onChanged: on ? null : (v) => _tick(t, v == true),
                        ),
                ),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // The name beside its tick.
                        if (phone) const SizedBox(height: AppSpace.md),
                        if (phone)
                          column([...who, ...what, ...where])
                        else
                          Row(children: [
                            Expanded(flex: 5, child: column(who)),
                            Expanded(flex: 4, child: column(what)),
                            Expanded(flex: 3, child: column(where)),
                          ]),
                        if (note) SameNameNote(t.linkCheck),
                      ]),
                ),
              ]),
        ),
      );
    }

    final list = _review ? chosen : shown;
    final head = [
      if (!_review) ...[
        Text(
            'Travellers already imported and not yet on any invoice or '
            'account. They are linked to this invoice when it is saved, and '
            'leave this list.',
            style: AppType.bodySmall(color: cc.textSecondary)),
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
                      hintText: 'Name, passport, import or agent',
                      prefixIcon: Icon(Icons.search, size: 18)),
                ),
              ),
              FilterDropdown<String>(
                label: 'Service',
                value: _service,
                items: services.keys.toList(),
                display: (k) => services[k] ?? k,
                onChanged: (v) => setState(() => _service = v),
              ),
              FilterDropdown<String>(
                label: 'Status',
                value: _status,
                items: ['', ...statuses],
                display: (k) => k.isEmpty ? 'All' : k,
                onChanged: (v) => setState(() => _status = v),
              ),
            ]),
        const SizedBox(height: AppSpace.sm),
        Row(children: [
          Checkbox(
            key: const ValueKey('imported-all'),
            value: allTicked,
            onChanged: free.isEmpty
                ? null
                : (v) => setState(() => v == true
                    ? _ticked.addAll(free.map((t) => t.id))
                    : _ticked.removeAll(shown.map((t) => t.id))),
          ),
          Expanded(
              child: Text('Select all ${free.length} shown',
                  style: AppType.bodySmall(color: cc.textSecondary))),
          Text('${chosen.length} selected',
              key: const ValueKey('imported-count'),
              style: AppType.bodySmall(color: cc.textPrimary)
                  .copyWith(fontWeight: FontWeight.w700)),
        ]),
        if (asked > 0)
          Text(
              asked == 1
                  ? '1 more has a name that is on an invoice already: tick '
                      'that one by itself.'
                  : '$asked more have a name that is on an invoice already: '
                      'tick them one by one.',
              key: const ValueKey('imported-asked'),
              style: AppType.bodySmall(color: cc.warning)),
      ] else
        Text(
            '${chosen.length} traveller${chosen.length == 1 ? '' : 's'} will '
            'be added, one invoice line each. The price is asked next; each '
            'description can be edited on the invoice.',
            style: AppType.bodySmall(color: cc.textSecondary)),
      Divider(height: 12, color: cc.lineStrong),
    ];
    final empty = Text(
        all.isEmpty
            ? 'No imported traveller is waiting. Type a new traveller below, '
                'or import a sheet in the Posting Center.'
            : 'No free traveller matches. Change the service or the search.',
        style: AppType.bodySmall(color: cc.textSecondary));
    final rows = [for (final t in list) row(t, review: _review)];

    return AlertDialog(
      insetPadding: phone ? const EdgeInsets.all(AppSpace.sm) : null,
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
                // The boxes over the list fill a phone: there it is one page.
                : phone
                    ? ListView(children: [
                        ...head,
                        if (list.isEmpty) empty else ...rows,
                      ])
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                            ...head,
                            Expanded(
                              child: list.isEmpty
                                  ? Center(child: empty)
                                  : ListView(children: rows),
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
