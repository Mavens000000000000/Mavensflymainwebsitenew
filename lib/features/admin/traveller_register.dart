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
import '../../data/models/pilgrims.dart' show pilgrimFromLine, samePilgrim;
import '../../data/traveller_lists.dart';
import 'traveller_lists.dart';
import 'traveller_timeline.dart';
import 'widgets/admin_ui.dart';
import 'widgets/search_picker.dart';

/// The travellers ticked; null when closed without choosing.
Future<List<ListedTraveller>?> showTravellerRegister(BuildContext context,
        {String pickFor = '', String account = '', bool canManage = false}) =>
    showDialog<List<ListedTraveller>>(
        context: context,
        barrierDismissible: false,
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

  /// A traveller who is in no list yet (their visa was not ours):
  /// typed here, saved in the register once, and ticked.
  Future<void> _typeNew() async {
    final typed = await typeNewTraveller(
        context, ref.read(travellerListApiProvider),
        name0: _search.text.trim(),
        account: _account.isNotEmpty ? _account : widget.account,
        ticking: widget.pickFor.isNotEmpty);
    if (typed == null || !mounted) return;
    await _load();
    if (!mounted) return;
    final pp = typed.passport;
    final nm = typed.name.toLowerCase();
    final hit = (_all ?? const <RegisterTraveller>[])
        .where((t) => pp.isNotEmpty
            ? t.passportNumber.toUpperCase() == pp
            : t.name.toLowerCase() == nm)
        .firstOrNull;
    setState(() {
      _search.clear();
      _status = _service = _account = '';
      if (hit != null && widget.pickFor.isNotEmpty) _ticked.add(hit.key);
    });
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
                                    if (t.gender.isNotEmpty) t.gender,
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
                                            // On a phone the line wraps
                                            // as far as it needs: it
                                            // carries the invoice and
                                            // booking numbers, and
                                            // "Male · ZZ …" was all a
                                            // 390 row showed. (Ellipsis
                                            // with no line count is ONE
                                            // line to the engine, so
                                            // the ellipsis goes too.)
                                            maxLines:
                                                MediaQuery.sizeOf(context)
                                                            .width <
                                                        600
                                                    ? null
                                                    : 1,
                                            overflow:
                                                MediaQuery.sizeOf(context)
                                                            .width <
                                                        600
                                                    ? TextOverflow.clip
                                                    : TextOverflow.ellipsis,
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
        // The server decides who may save one.
        if (widget.canManage || picking)
          FilledButton.tonalIcon(
              key: const ValueKey('register-type-new'),
              icon: const Icon(Icons.person_add_alt_1_outlined, size: 16),
              label: const Text('Type a new traveller'),
              onPressed: _typeNew),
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

/// Types one traveller into the Traveller Register (the one store) and
/// answers who was saved; null when cancelled. [ticking]: the caller
/// ticks the person for what it is picking names for.
Future<({String name, String passport})?> typeNewTraveller(
    BuildContext context, TravellerListApi api,
    {String name0 = '', String account = '', bool ticking = false}) async {
  final name = TextEditingController(text: name0);
    final passport = TextEditingController();
    final nationality = TextEditingController();
    final expiry = TextEditingController();
    var gender = '';
    final messenger = ScaffoldMessenger.of(context);
    List<TravellerAccount> accounts = const [];
    try {
      accounts = await api.accounts();
    } catch (_) {}
    if (!context.mounted) return null;
    final want = account
        .trim()
        .toLowerCase();
    var accountId = accounts
            .where((a) => a.name.toLowerCase() == want)
            .firstOrNull
            ?.id ??
        'cash';
    String? error;
    final saved = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (d) => StatefulBuilder(
            builder: (d, setD) => AlertDialog(
                  title: const Text('New traveller'),
                  content: SingleChildScrollView(child: SizedBox(
                    width: 420,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      TextField(
                          key: const ValueKey('new-traveller-name'),
                          controller: name,
                          autofocus: true,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                              labelText: 'Full name as on the passport *')),
                      const SizedBox(height: AppSpace.sm),
                      TextField(
                          key: const ValueKey('new-traveller-passport'),
                          controller: passport,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                              labelText: 'Passport number')),
                      const SizedBox(height: AppSpace.sm),
                      Row(children: [
                        Expanded(
                          child: TextField(
                              controller: nationality,
                              decoration: const InputDecoration(
                                  labelText: 'Nationality')),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: TextField(
                              controller: expiry,
                              decoration: const InputDecoration(
                                  labelText: 'Passport expiry',
                                  hintText: 'YYYY-MM-DD')),
                        ),
                      ]),
                      const SizedBox(height: AppSpace.sm),
                      DropdownButtonFormField<String>(
                        key: const ValueKey('new-traveller-gender'),
                        initialValue: gender,
                        isExpanded: true,
                        decoration:
                            const InputDecoration(labelText: 'Gender'),
                        items: const [
                          DropdownMenuItem(value: '', child: Text('Not said')),
                          DropdownMenuItem(value: 'Male', child: Text('Male')),
                          DropdownMenuItem(
                              value: 'Female', child: Text('Female')),
                        ],
                        onChanged: (v) => gender = v ?? '',
                      ),
                      const SizedBox(height: AppSpace.sm),
                      SearchPickerField(
                        key: const ValueKey('new-traveller-account'),
                        label: 'Keep under account',
                        hint: 'Choose an account',
                        icon: Icons.business_outlined,
                        value: accountId,
                        options: [
                          if (!accounts.any((a) => a.id == 'cash'))
                            const PickOption(
                                'cash', 'Walk-in / cash customer',
                                tag: 'Cash'),
                          for (final a in accounts)
                            PickOption(a.id, a.name, tag: a.kindLabel),
                        ],
                        onChanged: (v) => setD(() => accountId = v),
                      ),
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpace.sm),
                          child: Text(error!,
                              style: AppType.bodySmall(color: cc.error)),
                        ),
                    ]),
                  )),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(d, false),
                        child: const Text('Cancel')),
                    FilledButton(
                        key: const ValueKey('new-traveller-save'),
                        onPressed: () async {
                          if (name.text.trim().length < 2) {
                            setD(() => error = 'Type the traveller\'s name.');
                            return;
                          }
                          try {
                            final r = await api
                                .importRows(accountId,
                                    source: 'Typed in the console',
                                    rows: [
                                  TravellerDraft(
                                      name: name.text.trim(),
                                      passportNumber: passport.text
                                          .trim()
                                          .toUpperCase(),
                                      passportExpiry: expiry.text.trim(),
                                      nationality: nationality.text.trim(),
                                      gender: gender),
                                ]);
                            if (!d.mounted) return;
                            if (r.added == 0) {
                              messenger.showSnackBar(SnackBar(
                                  content: Text('That traveller is already '
                                      'in the register'
                                      '${ticking ? ': ticked.' : '.'}')));
                            }
                            Navigator.pop(d, true);
                          } on TravellerListFailure catch (e) {
                            setD(() => error = e.message);
                          } catch (e) {
                            setD(() => error = 'Not saved. Try again.');
                          }
                        },
                        child: Text(
                            ticking ? 'Save and tick' : 'Save traveller')),
                  ],
                )));
    if (saved != true) return null;
    return (
      name: name.text.trim(),
      passport: passport.text.trim().toUpperCase()
    );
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
            final people = [for (final l in have) pilgrimFromLine(l)];
            for (final t in picked) {
              final p = t.toPilgrim();
              final at = people.indexWhere((x) => samePilgrim(x, p));
              if (at < 0) {
                have.add(t.detailLine);
                people.add(p);
              } else if (people[at].passportNumber.isEmpty) {
                // Typed by name before: his register line takes its place.
                have[at] = t.detailLine;
                people[at] = p;
              }
            }
            names.text = have.join('\n');
            onPicked?.call(picked);
          },
        ),
      );
}
