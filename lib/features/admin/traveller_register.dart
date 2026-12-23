/// The Traveller Register: every traveller the company holds, from the
/// saved lists and the imported sheets, searched and filtered in one
/// place. Opened to browse, or to tick travellers for an invoice: the
/// record is reused, never imported a second time.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/service_posting.dart' show kPostingServices;
import '../../data/traveller_lists.dart';
import 'traveller_lists.dart';
import 'traveller_timeline.dart';
import 'widgets/admin_ui.dart';

/// The travellers ticked; null when closed without choosing. Used where
/// only the names are wanted (a booking's travellers).
Future<List<ListedTraveller>?> showTravellerRegister(BuildContext context,
        {String pickFor = '', String account = '', bool canManage = false}) =>
    showDialog<List<RegisterTraveller>>(
        context: context,
        builder: (_) => TravellerRegisterDialog(
            pickFor: pickFor,
            account: account,
            canManage: canManage)).then((picked) =>
        picked == null ? null : [for (final t in picked) t.toListed()]);

/// The register opened to choose travellers for an invoice: searched on
/// the server by name, passport, traveller id, import reference, agent
/// name or code, and status. A traveller another invoice holds for
/// [serviceKey], or whose only record another invoice holds, is shown in
/// red with the agent and invoice and cannot be ticked; one held for
/// another service is shown with a warning (owner decision D1). With
/// [mayAllowTwice] (Accounts) a person held for the same service can be
/// ticked when they have a record free to bill: the save then asks for
/// the reason. Nothing is held until the invoice is saved (D5).
/// [initialPage] is shown at once while the live first page is asked
/// for, and [onFirstPage] is told what came. Answers the people ticked,
/// with their records; null when closed.
Future<List<RegisterTraveller>?> showTravellerPicker(BuildContext context,
        {required String pickFor,
        String serviceKey = '',
        String invoice = '',
        String booking = '',
        String account = '',
        Set<String> already = const {},
        RegisterLoader? load,
        RegisterPage? initialPage,
        ValueChanged<RegisterPage>? onFirstPage,
        bool mayAllowTwice = false,
        VoidCallback? onRegisterChanged}) =>
    showDialog<List<RegisterTraveller>>(
        context: context,
        builder: (_) => TravellerRegisterDialog(
            pickFor: pickFor,
            account: account,
            canManage: true,
            forInvoice: true,
            serviceKey: serviceKey,
            invoice: invoice,
            booking: booking,
            already: already,
            load: load,
            initialPage: initialPage,
            onFirstPage: onFirstPage,
            mayAllowTwice: mayAllowTwice,
            onRegisterChanged: onRegisterChanged));

class TravellerRegisterDialog extends ConsumerStatefulWidget {
  const TravellerRegisterDialog(
      {super.key,
      this.pickFor = '',
      this.account = '',
      this.canManage = false,
      this.forInvoice = false,
      this.serviceKey = '',
      this.invoice = '',
      this.booking = '',
      this.already = const {},
      this.load,
      this.initialPage,
      this.onFirstPage,
      this.mayAllowTwice = false,
      this.onRegisterChanged});

  /// What the ticked travellers are for; empty when only browsing.
  final String pickFor;

  /// The customer or agent on the document: a traveller typed here is
  /// kept under it.
  final String account;
  final bool canManage;

  /// Chosen for an invoice: the whole register is searched and a
  /// traveller held for the same service cannot be ticked.
  final bool forInvoice;
  final String serviceKey;

  /// The invoice (or booking) being made: what it holds itself is not
  /// "held by another".
  final String invoice;
  final String booking;

  /// Register keys already chosen for the invoice: shown ticked.
  final Set<String> already;

  /// Where the pages come from; the server when null.
  final RegisterLoader? load;

  /// The first page as last seen, shown at once; the live one replaces
  /// it as soon as it comes ([onFirstPage] is told).
  final RegisterPage? initialPage;
  final ValueChanged<RegisterPage>? onFirstPage;

  /// Accounts: a person held for the same service may be ticked (the
  /// save asks for the reason, owner decision D1).
  final bool mayAllowTwice;

  /// Told when a traveller was typed or a list imported here.
  final VoidCallback? onRegisterChanged;

  @override
  ConsumerState<TravellerRegisterDialog> createState() => _State();
}

/// The colour a state word is shown in.
Color travellerStateColor(String s) => switch (s) {
      'Posted to Agent' || 'Posted to B2C Customer' || 'Posted' => cc.success,
      'Allocated to Invoice' || 'Agent linked' => cc.info,
      'Selected in Draft' || 'Imported' => cc.warning,
      'Cancelled or Reversed' => cc.error,
      _ => cc.textSecondary,
    };

/// An ISO time as a Pakistan date: `12 Dec 2026`.
String travellerDay(String iso) {
  final t = DateTime.tryParse(iso);
  if (t == null) return '';
  final pk = t.toUtc().add(const Duration(hours: 5));
  const m = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${pk.day} ${m[pk.month - 1]} ${pk.year}';
}

/// Where a traveller stands, in one line: for a posted one the agent or
/// customer, the invoice, the posting date and the reference.
String travellerWhere(RegisterTraveller t) {
  final r = t.current;
  if (r != null && r.state.isNotEmpty) {
    final party = r.party;
    switch (r.state) {
      case 'Posted to Agent' || 'Posted to B2C Customer':
        return [
          if (party.isNotEmpty) party,
          if (r.invoice.isNotEmpty) r.invoice,
          if (r.postedAt.isNotEmpty) 'Posted ${travellerDay(r.postedAt)}',
          if (r.postingRef.isNotEmpty) 'Ref ${r.postingRef}',
        ].join(' · ');
      case 'Allocated to Invoice' || 'Selected in Draft':
        return [
          if (party.isNotEmpty) party,
          if (r.invoice.isNotEmpty) r.invoice,
          if (r.invoice.isEmpty && r.booking.isNotEmpty) 'Booking ${r.booking}',
          if (r.at.isNotEmpty) 'Since ${travellerDay(r.at)}',
        ].join(' · ');
      case 'Cancelled or Reversed':
        return [
          if (r.invoice.isNotEmpty) r.invoice,
          if (r.reason.isNotEmpty) r.reason,
          if (r.at.isNotEmpty) travellerDay(r.at),
          'free again',
        ].join(' · ');
    }
  }
  return [
    if (t.account.isNotEmpty) t.account,
    if (r != null && r.agentCode.isNotEmpty) r.agentCode,
    if (t.services.isNotEmpty) t.services.join(', '),
    if (t.invoices.isNotEmpty) 'Invoice ${t.invoices.join(', ')}',
    if (t.bookings.isNotEmpty) 'Booking ${t.bookings.join(', ')}',
    if (t.batches.isNotEmpty) 'File ${t.batches.first}',
    if (r != null && r.importRef.isNotEmpty) 'Import ${r.importRef}',
  ].join(' · ');
}

class _State extends ConsumerState<TravellerRegisterDialog> {
  List<RegisterTraveller>? _rows;
  RegisterPage? _page;
  String? _error;
  bool _more = false;
  int _seq = 0;
  Timer? _typing;
  final _search = TextEditingController();
  var _query = const RegisterQuery();
  final _ticked = <String>{};

  /// On a phone the filters fold away under one "Filters" button.
  bool _showFilters = false;

  /// Every traveller seen, by key: a tick survives a new search.
  final _seen = <String, RegisterTraveller>{};

  bool get _picking => widget.pickFor.isNotEmpty;

  RegisterLoader get _loader =>
      widget.load ?? ref.read(travellerRegisterLoaderProvider);

  @override
  void initState() {
    super.initState();
    _query = RegisterQuery(pick: widget.forInvoice);
    final seen = widget.initialPage;
    if (seen != null) {
      // Painted at once; the live page replaces it below.
      final got = seen.searched
          ? seen.travellers
          : searchRegister(seen.travellers, _query);
      _page = seen;
      _rows = got;
      for (final t in got) {
        _seen[t.key] = t;
      }
    }
    _load(first: true);
  }

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    super.dispose();
  }

  /// Loads the first page of [_query], or the next one when [more].
  Future<void> _load({bool more = false, bool first = false}) async {
    final seq = ++_seq;
    final q = more && _page != null
        ? _query.copyWith(after: _page!.next)
        : _query.copyWith(after: '');
    if (!first) {
      setState(() {
        _error = null;
        _more = more;
        if (!more) _rows = null;
      });
    }
    try {
      final page = await _loader(q);
      if (q.isFirst) widget.onFirstPage?.call(page);
      if (!mounted || seq != _seq) return;
      final got = page.searched ? page.travellers : searchRegister(page.travellers, q);
      setState(() {
        _page = page;
        _rows = more ? [...?_rows, ...got] : got;
        _more = false;
        for (final t in got) {
          _seen[t.key] = t;
        }
      });
    } on TravellerListFailure catch (e) {
      if (mounted && seq == _seq) setState(() => _error = e.message);
    } catch (_) {
      if (mounted && seq == _seq) {
        setState(() => _error = 'The travellers could not be loaded. '
            'Check your connection and try again.');
      }
    }
  }

  void _filter(RegisterQuery q) {
    _query = q;
    _load();
  }

  void _typed(String text) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 300),
        () => _filter(_query.copyWith(q: text.trim())));
  }

  /// A traveller who is in no list yet (their visa was not ours):
  /// typed here, saved in the register once, and ticked.
  Future<void> _typeNew() async {
    final typed = await typeNewTraveller(
        context, ref.read(travellerListApiProvider),
        name0: _search.text.trim(), account: widget.account);
    if (typed == null || !mounted) return;
    widget.onRegisterChanged?.call();
    final pp = typed.passport;
    final nm = typed.name.toLowerCase();
    _search.text = pp.isNotEmpty ? pp : typed.name;
    _query = RegisterQuery(q: _search.text, pick: widget.forInvoice);
    await _load();
    if (!mounted) return;
    // The one the import made: by passport, else the entry under the
    // account it was saved in; never another account's namesake.
    final hit = typedTravellerIn(_rows ?? const <RegisterTraveller>[],
        name: nm, passport: pp, accountId: typed.accountId);
    if (hit != null && _picking && _blocked(hit) == null) {
      setState(() => _ticked.add(hit.key));
    }
  }

  RegisterBlock? _block(RegisterTraveller t) => widget.forInvoice
      ? t.blockFor(widget.serviceKey,
          invoice: widget.invoice, booking: widget.booking)
      : null;

  /// What stops [t] being ticked; null when nothing does. Accounts may
  /// tick a person held for the same service who has a record free.
  RegisterRecord? _blocked(RegisterTraveller t) {
    final b = _block(t);
    if (b == null) return null;
    if (widget.mayAllowTwice && b.sameService && b.canAllow) return null;
    return b.held;
  }

  Widget _dropdown(String label, String value, Map<String, String> options,
          ValueChanged<String> onChanged,
          {double width = 190}) =>
      SizedBox(
        width: width,
        child: DropdownButtonFormField<String>(
          key: ValueKey('register-filter-$label'),
          initialValue: options.containsKey(value) ? value : '',
          isExpanded: true,
          decoration: InputDecoration(labelText: label, isDense: true),
          items: [
            const DropdownMenuItem(value: '', child: Text('All')),
            for (final o in options.entries)
              DropdownMenuItem(
                  value: o.key,
                  child: Text(o.value, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => onChanged(v ?? ''),
        ),
      );

  /// The warning beside a traveller someone else holds, in words.
  String _warning(RegisterTraveller t, String warn, RegisterBlock? b,
      bool blocked) {
    if (b == null) return warn;
    final what =
        kPostingServices[widget.serviceKey]?.toLowerCase() ?? 'service';
    if (!b.sameService) {
      return '$warn. Their only record is on that invoice, so it cannot '
          'be billed again here until it is cancelled or reversed.';
    }
    if (!blocked) {
      return '$warn. Accounts can allow a second invoice for this $what '
          'when saving, with the reason.';
    }
    return '$warn. Cannot be chosen for this $what until that invoice is '
        'cancelled or reversed.';
  }

  Widget _row(RegisterTraveller t, {bool narrow = false}) {
    final already = widget.already.contains(t.key);
    final on = already || _ticked.contains(t.key);
    final block = already ? null : _block(t);
    final blocked = already ? null : _blocked(t);
    final warn = _picking
        ? t.warningFor(invoice: widget.invoice, booking: widget.booking)
        : '';
    final where = travellerWhere(t);
    void toggle() => setState(
        () => _ticked.contains(t.key) ? _ticked.remove(t.key) : _ticked.add(t.key));
    final canTick = _picking && !already && blocked == null;
    final status = Container(
      key: ValueKey('register-status-${t.key}'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: travellerStateColor(t.status).withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Text(t.status,
          style: AppType.bodySmall(color: travellerStateColor(t.status))
              .copyWith(fontWeight: FontWeight.w700)),
    );
    final history = IconButton(
      key: ValueKey('register-history-${t.key}'),
      tooltip: 'History',
      visualDensity: VisualDensity.compact,
      icon: const Icon(Icons.history, size: 18),
      onPressed: () =>
          showTravellerTimeline(context, travellerKey: t.key, name: t.name),
    );
    final red = blocked != null || (block != null && !block.sameService);
    final lines = <Widget>[
      // On a phone the state and the history sit on their own row, so the
      // name and the warning keep the whole width.
      if (narrow) Row(children: [status, const Spacer(), history]),
      if (where.isNotEmpty)
        Text(where,
            key: ValueKey('register-where-${t.key}'),
            maxLines: narrow ? 3 : 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.bodySmall(color: cc.textSecondary)),
      if (already)
        Text('Already chosen for ${widget.pickFor}',
            style: AppType.bodySmall(color: cc.info)),
      if (!already && warn.isNotEmpty)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.warning_amber_rounded,
              size: 14, color: red ? cc.error : cc.warning),
          const SizedBox(width: 4),
          Expanded(
            child: Text(_warning(t, warn, block, blocked != null),
                key: ValueKey('register-warning-${t.key}'),
                style: AppType.bodySmall(color: red ? cc.error : cc.warning)),
          ),
        ]),
    ];
    return ListTile(
      key: ValueKey('register-row-${t.key}'),
      dense: true,
      contentPadding: narrow ? const EdgeInsets.symmetric(horizontal: 4) : null,
      horizontalTitleGap: narrow ? 4 : null,
      onTap: !_picking
          ? () =>
              showTravellerTimeline(context, travellerKey: t.key, name: t.name)
          : canTick
              ? toggle
              : null,
      leading: _picking
          ? Checkbox(
              key: ValueKey('register-tick-${t.key}'),
              value: on,
              onChanged: canTick ? (_) => toggle() : null)
          : const Icon(Icons.person_outline),
      title: Text(
          t.passportNumber.isEmpty
              ? t.name
              : '${t.name}  ·  ${t.passportNumber}',
          style: AppType.body(color: cc.textPrimary)
              .copyWith(fontWeight: FontWeight.w600)),
      subtitle: lines.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: lines),
      trailing: narrow
          ? null
          : Row(mainAxisSize: MainAxisSize.min, children: [status, history]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final page = _page;
    final accounts = <String>{
      for (final t in rows ?? const <RegisterTraveller>[])
        if (t.account.isNotEmpty) t.account,
      if (_query.account.isNotEmpty) _query.account,
    }.toList()
      ..sort();
    final total = page == null
        ? 0
        : page.searched
            ? page.total
            : page.travellers.length;
    final chosen = [
      for (final k in _ticked)
        if (_seen[k] != null) _seen[k]!,
    ];
    // A phone: the dialog takes the screen's width, the filters fold
    // into one row, and the list keeps the height.
    final screen = MediaQuery.sizeOf(context);
    final narrow = screen.width < 600;
    final filtersOn = [_query.account, _query.service, _query.status]
        .where((v) => v.isNotEmpty)
        .length;
    final filters = [
      _dropdown(
          'Agent or customer',
          _query.account,
          {for (final a in accounts) a: a},
          (v) => _filter(_query.copyWith(account: v)),
          width: narrow ? double.infinity : 190),
      _dropdown('Service', _query.service, kPostingServices,
          (v) => _filter(_query.copyWith(service: v)),
          width: narrow ? double.infinity : 190),
      _dropdown(
          'Status',
          _query.status,
          {for (final s in kTravellerStates) s: s},
          (v) => _filter(_query.copyWith(status: v)),
          width: narrow ? double.infinity : 190),
    ];
    return AlertDialog(
      key: const ValueKey('traveller-register'),
      insetPadding: narrow
          ? const EdgeInsets.symmetric(horizontal: 8, vertical: 16)
          : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      titlePadding: narrow ? const EdgeInsets.fromLTRB(16, 16, 16, 0) : null,
      contentPadding: narrow ? const EdgeInsets.fromLTRB(12, 12, 12, 0) : null,
      title: Text(_picking
          ? 'Choose travellers for ${widget.pickFor}'
          : 'Traveller Register'),
      content: SizedBox(
        width: narrow ? screen.width - 16 : dialogWidth(context, 980),
        height: narrow ? (screen.height - 230).clamp(320, 560).toDouble() : 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                crossAxisAlignment: WrapCrossAlignment.end,
                children: [
                  SizedBox(
                    width: narrow ? double.infinity : 300,
                    child: TextField(
                      key: const ValueKey('register-search'),
                      controller: _search,
                      autofocus: true,
                      onChanged: _typed,
                      onSubmitted: (v) {
                        _typing?.cancel();
                        _filter(_query.copyWith(q: v.trim()));
                      },
                      decoration: const InputDecoration(
                          isDense: true,
                          prefixIcon: Icon(Icons.search, size: 18),
                          labelText: 'Search',
                          hintText: 'Name, passport, traveller id, import '
                              'ref, agent or code'),
                    ),
                  ),
                  if (!narrow) ...filters,
                  if (narrow)
                    TextButton.icon(
                      key: const ValueKey('register-filters'),
                      onPressed: () =>
                          setState(() => _showFilters = !_showFilters),
                      icon: Icon(
                          _showFilters
                              ? Icons.expand_less
                              : Icons.filter_list,
                          size: 16),
                      label: Text(filtersOn == 0
                          ? 'Filters'
                          : 'Filters ($filtersOn on)'),
                    ),
                  if (narrow && _showFilters) ...filters,
                ]),
            const SizedBox(height: AppSpace.sm),
            Text(
                rows == null
                    ? 'Searching…'
                    : '${rows.length} of $total travellers'
                        '${_picking ? ' · ${_ticked.length} chosen' : ''}',
                key: const ValueKey('register-count'),
                style: AppType.bodySmall(color: cc.textSecondary)),
            const SizedBox(height: AppSpace.xs),
            Expanded(
              child: _error != null
                  ? Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_error!, style: AppType.body(color: cc.error)),
                      const SizedBox(height: AppSpace.sm),
                      OutlinedButton(
                          onPressed: _load, child: const Text('Try again')),
                    ]))
                  : rows == null
                      ? const Center(child: CircularProgressIndicator())
                      : rows.isEmpty
                          ? Center(
                              child: Text(
                                  _query.isFirst
                                      ? 'No traveller has been saved or '
                                          'imported yet.'
                                      : 'No traveller matches. Clear the '
                                          'search or the filters.',
                                  style:
                                      AppType.body(color: cc.textSecondary)))
                          : ListView.separated(
                              itemCount: rows.length +
                                  ((page?.next ?? '').isNotEmpty ? 1 : 0),
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (_, i) => i < rows.length
                                  ? _row(rows[i], narrow: narrow)
                                  : Padding(
                                      padding: const EdgeInsets.all(
                                          AppSpace.sm),
                                      child: Center(
                                        child: _more
                                            ? const CircularProgressIndicator()
                                            : OutlinedButton(
                                                key: const ValueKey(
                                                    'register-load-more'),
                                                onPressed: () =>
                                                    _load(more: true),
                                                child: Text(
                                                    'Load more (${rows.length} '
                                                    'of $total shown)')),
                                      ),
                                    ),
                            ),
            ),
          ],
        ),
      ),
      actions: [
        // The server decides who may save one.
        if (widget.canManage || _picking)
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
              widget.onRegisterChanged?.call();
              if (mounted) await _load();
            }),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_picking ? 'Cancel' : 'Close')),
        if (_picking)
          FilledButton(
              key: const ValueKey('register-use'),
              onPressed:
                  chosen.isEmpty ? null : () => Navigator.pop(context, chosen),
              child: Text(chosen.isEmpty
                  ? 'Tick travellers'
                  : 'Use ${chosen.length} traveller'
                      '${chosen.length == 1 ? '' : 's'}')),
      ],
    );
  }
}

/// Types one traveller into the Traveller Register (the one store) and
/// answers who was saved and under which account's list; null when
/// cancelled.
Future<({String name, String passport, String accountId})?> typeNewTraveller(
    BuildContext context, TravellerListApi api,
    {String name0 = '', String account = ''}) async {
  final name = TextEditingController(text: name0);
    final passport = TextEditingController();
    final nationality = TextEditingController();
    final expiry = TextEditingController();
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
                        key: const ValueKey('new-traveller-account'),
                        initialValue: accountId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'Keep under account'),
                        items: [
                          if (!accounts.any((a) => a.id == 'cash'))
                            const DropdownMenuItem(
                                value: 'cash',
                                child: Text('Walk-in / cash customer')),
                          for (final a in accounts)
                            DropdownMenuItem(
                                value: a.id,
                                child: Text(a.name,
                                    overflow: TextOverflow.ellipsis)),
                        ],
                        onChanged: (v) => accountId = v ?? 'cash',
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
                                      nationality: nationality.text.trim()),
                                ]);
                            if (!d.mounted) return;
                            if (r.added == 0) {
                              messenger.showSnackBar(const SnackBar(
                                  content: Text('That traveller is already '
                                      'in the register: ticked.')));
                            }
                            Navigator.pop(d, true);
                          } on TravellerListFailure catch (e) {
                            setD(() => error = e.message);
                          } catch (e) {
                            setD(() => error = 'Not saved. Try again.');
                          }
                        },
                        child: const Text('Save and tick')),
                  ],
                )));
    if (saved != true) return null;
    return (
      name: name.text.trim(),
      passport: passport.text
          .trim()
          .toUpperCase()
          .replaceAll(RegExp('[^A-Z0-9]'), ''),
      accountId: accountId,
    );
}

/// Under a "Travellers" box: ticks people in the Traveller Register and
/// adds their names, one a line. Nobody already named is added twice.
/// The one register picker is used: a traveller another booking or
/// invoice holds for this service ([serviceKey]) is named and cannot be
/// ticked. [onPicked] is told who was ticked, with their records, so the
/// booking keeps the record each came from.
class RegisterNamesButton extends StatelessWidget {
  const RegisterNamesButton(
      {super.key,
      required this.names,
      this.onPicked,
      this.pickFor = '',
      this.serviceKey = '',
      this.booking = '',
      this.account = ''});

  final TextEditingController names;
  final void Function(List<RegisterTraveller> picked)? onPicked;
  final String pickFor;

  /// The service the box is for, and the booking (empty while it is
  /// being made) and its customer or agent.
  final String serviceKey;
  final String booking;
  final String account;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const ValueKey('travellers-from-register'),
          icon: const Icon(Icons.how_to_reg_outlined, size: 16),
          label: const Text('Pick from Traveller Register'),
          onPressed: () async {
            final have = names.text
                .split('\n')
                .map((l) => l.trim())
                .where((l) => l.isNotEmpty)
                .toList();
            final picked = await showTravellerPicker(context,
                pickFor: pickFor.isEmpty ? 'this service' : pickFor,
                serviceKey: serviceKey,
                booking: booking,
                account: account);
            if (picked == null || picked.isEmpty) return;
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
