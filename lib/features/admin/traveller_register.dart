/// The Traveller Register: every traveller the company holds, from the
/// saved lists and the imported sheets, searched and filtered in one
/// place. Opened to browse, or to tick travellers for an invoice: the
/// record is reused, never imported a second time.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/traveller_lists.dart';
import 'traveller_lists.dart';
import 'traveller_timeline.dart';
import 'widgets/admin_ui.dart';

/// The travellers ticked; null when closed without choosing.
Future<List<ListedTraveller>?> showTravellerRegister(BuildContext context,
        {String pickFor = '', String account = '', bool canManage = false}) =>
    showDialog<List<ListedTraveller>>(
        context: context,
        builder: (_) => TravellerRegisterDialog(
            pickFor: pickFor, account: account, canManage: canManage));

class TravellerRegisterDialog extends ConsumerStatefulWidget {
  const TravellerRegisterDialog(
      {super.key, this.pickFor = '', this.account = '', this.canManage = false});

  /// What the ticked travellers are for; empty when only browsing.
  final String pickFor;

  /// The customer or agent on the document, offered as a filter.
  final String account;
  final bool canManage;

  @override
  ConsumerState<TravellerRegisterDialog> createState() => _State();
}

class _State extends ConsumerState<TravellerRegisterDialog> {
  List<RegisterTraveller>? _all;
  String? _error;
  final _search = TextEditingController();
  String _status = '';
  String _service = '';
  String _account = '';
  final _ticked = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final list = await ref.read(travellerRegisterLoaderProvider)();
      if (!mounted) return;
      setState(() {
        _all = list;
        // Start on the document's own account when it has travellers.
        final want = widget.account.trim().toLowerCase();
        if (want.isNotEmpty &&
            list.any((t) => t.account.toLowerCase() == want)) {
          _account = list
              .firstWhere((t) => t.account.toLowerCase() == want)
              .account;
        }
      });
    } on TravellerListFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The travellers could not be loaded. '
            'Check your connection and try again.');
      }
    }
  }

  List<RegisterTraveller> get _shown {
    final q = _search.text.trim().toLowerCase();
    return [
      for (final t in _all ?? const <RegisterTraveller>[])
        if ((_status.isEmpty || t.status == _status) &&
            (_service.isEmpty || t.services.contains(_service)) &&
            (_account.isEmpty || t.account == _account) &&
            (q.isEmpty ||
                [
                  t.name,
                  t.passportNumber,
                  t.account,
                  ...t.batches,
                  ...t.invoices,
                  ...t.bookings,
                ].any((s) => s.toLowerCase().contains(q))))
          t,
    ];
  }

  Widget _filter(String label, String value, List<String> options,
          ValueChanged<String> onChanged) =>
      SizedBox(
        width: 190,
        child: DropdownButtonFormField<String>(
          key: ValueKey('register-filter-$label'),
          initialValue: options.contains(value) ? value : '',
          isExpanded: true,
          decoration: InputDecoration(labelText: label, isDense: true),
          items: [
            const DropdownMenuItem(value: '', child: Text('All')),
            for (final o in options)
              DropdownMenuItem(
                  value: o, child: Text(o, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => onChanged(v ?? '')),
        ),
      );

  Color _statusColor(String s) => switch (s) {
        'Posted' => cc.success,
        'Agent linked' => cc.info,
        'Imported' => cc.warning,
        _ => cc.textSecondary,
      };

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final picking = widget.pickFor.isNotEmpty;
    final shown = _shown;
    List<String> distinct(Iterable<String> v) =>
        ({...v}..remove('')).toList()..sort();
    return AlertDialog(
      key: const ValueKey('traveller-register'),
      title: Text(picking
          ? 'Choose travellers for ${widget.pickFor}'
          : 'Traveller Register'),
      content: SizedBox(
        width: dialogWidth(context, 980),
        height: 560,
        child: _error != null
            ? Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_error!, style: AppType.body(color: cc.error)),
                const SizedBox(height: AppSpace.sm),
                OutlinedButton(onPressed: _load, child: const Text('Try again')),
              ]))
            : all == null
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                          spacing: AppSpace.sm,
                          runSpacing: AppSpace.sm,
                          crossAxisAlignment: WrapCrossAlignment.end,
                          children: [
                            SizedBox(
                              width: 260,
                              child: TextField(
                                key: const ValueKey('register-search'),
                                controller: _search,
                                autofocus: true,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                    isDense: true,
                                    prefixIcon: Icon(Icons.search, size: 18),
                                    labelText: 'Search',
                                    hintText:
                                        'Name, passport, agent, invoice, file'),
                              ),
                            ),
                            _filter(
                                'Agent or customer',
                                _account,
                                distinct(all.map((t) => t.account)),
                                (v) => _account = v),
                            _filter(
                                'Service',
                                _service,
                                distinct(all.expand((t) => t.services)),
                                (v) => _service = v),
                            _filter(
                                'Status',
                                _status,
                                const [
                                  'Saved',
                                  'Imported',
                                  'Agent linked',
                                  'Posted'
                                ],
                                (v) => _status = v),
                          ]),
                      const SizedBox(height: AppSpace.sm),
                      Text(
                          '${shown.length} of ${all.length} travellers'
                          '${picking ? ' · ${_ticked.length} chosen' : ''}',
                          key: const ValueKey('register-count'),
                          style: AppType.bodySmall(color: cc.textSecondary)),
                      const SizedBox(height: AppSpace.xs),
                      Expanded(
                        child: shown.isEmpty
                            ? Center(
                                child: Text(
                                    all.isEmpty
                                        ? 'No traveller has been saved or '
                                            'imported yet.'
                                        : 'No traveller matches. Clear the '
                                            'search or the filters.',
                                    style: AppType.body(
                                        color: cc.textSecondary)))
                            : ListView.separated(
                                itemCount: shown.length,
                                separatorBuilder: (_, _) =>
                                    const Divider(height: 1),
                                itemBuilder: (_, i) {
                                  final t = shown[i];
                                  final where = [
                                    if (t.account.isNotEmpty) t.account,
                                    if (t.services.isNotEmpty)
                                      t.services.join(', '),
                                    if (t.invoices.isNotEmpty)
                                      'Invoice ${t.invoices.join(', ')}',
                                    if (t.bookings.isNotEmpty)
                                      'Booking ${t.bookings.join(', ')}',
                                    if (t.batches.isNotEmpty)
                                      'File ${t.batches.first}',
                                  ].join(' · ');
                                  final on = _ticked.contains(t.key);
                                  return ListTile(
                                    key: ValueKey('register-row-${t.key}'),
                                    dense: true,
                                    onTap: !picking
                                        ? () => showTravellerTimeline(context,
                                            travellerKey: t.key, name: t.name)
                                        : () => setState(() => on
                                            ? _ticked.remove(t.key)
                                            : _ticked.add(t.key)),
                                    leading: picking
                                        ? Checkbox(
                                            value: on,
                                            onChanged: (v) => setState(() =>
                                                v == true
                                                    ? _ticked.add(t.key)
                                                    : _ticked.remove(t.key)))
                                        : const Icon(Icons.person_outline),
                                    title: Text(
                                        t.passportNumber.isEmpty
                                            ? t.name
                                            : '${t.name}  ·  ${t.passportNumber}',
                                        style: AppType.body(
                                                color: cc.textPrimary)
                                            .copyWith(
                                                fontWeight: FontWeight.w600)),
                                    subtitle: where.isEmpty
                                        ? null
                                        : Text(where,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppType.bodySmall(
                                                color: cc.textSecondary)),
                                    trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(t.status,
                                              style: AppType.bodySmall(
                                                      color: _statusColor(
                                                          t.status))
                                                  .copyWith(
                                                      fontWeight:
                                                          FontWeight.w700)),
                                          IconButton(
                                            key: ValueKey(
                                                'register-history-${t.key}'),
                                            tooltip: 'History',
                                            visualDensity:
                                                VisualDensity.compact,
                                            icon: const Icon(Icons.history,
                                                size: 18),
                                            onPressed: () =>
                                                showTravellerTimeline(context,
                                                    travellerKey: t.key,
                                                    name: t.name),
                                          ),
                                        ]),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
      ),
      actions: [
        TextButton.icon(
            key: const ValueKey('register-import'),
            icon: const Icon(Icons.upload_file_outlined, size: 16),
            label: const Text('Add or import travellers'),
            onPressed: () async {
              await showTravellerLists(context, canManage: widget.canManage);
              if (mounted) await _load();
            }),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(picking ? 'Cancel' : 'Close')),
        if (picking)
          FilledButton(
              key: const ValueKey('register-use'),
              onPressed: _ticked.isEmpty
                  ? null
                  : () => Navigator.pop(context, [
                        for (final t in all ?? const <RegisterTraveller>[])
                          if (_ticked.contains(t.key)) t.toListed(),
                      ]),
              child: Text(_ticked.isEmpty
                  ? 'Tick travellers'
                  : 'Use ${_ticked.length} traveller'
                      '${_ticked.length == 1 ? '' : 's'}')),
      ],
    );
  }
}

/// Under a "Travellers" box: ticks people in the Traveller Register and
/// adds their names, one a line. Nobody already named is added twice.
class RegisterNamesButton extends StatelessWidget {
  const RegisterNamesButton(
      {super.key, required this.names, this.onPicked, this.pickFor = ''});

  final TextEditingController names;
  final void Function(List<ListedTraveller> picked)? onPicked;
  final String pickFor;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const ValueKey('travellers-from-register'),
          icon: const Icon(Icons.how_to_reg_outlined, size: 16),
          label: const Text('Pick from Traveller Register'),
          onPressed: () async {
            final picked = await showTravellerRegister(context,
                pickFor: pickFor.isEmpty ? 'this service' : pickFor);
            if (picked == null || picked.isEmpty) return;
            final have = names.text
                .split('\n')
                .map((l) => l.trim())
                .where((l) => l.isNotEmpty)
                .toList();
            final seen = {for (final l in have) l.toLowerCase()};
            for (final t in picked) {
              if (seen.add(t.name.trim().toLowerCase())) have.add(t.name.trim());
            }
            names.text = have.join('\n');
            onPicked?.call(picked);
          },
        ),
      );
}
