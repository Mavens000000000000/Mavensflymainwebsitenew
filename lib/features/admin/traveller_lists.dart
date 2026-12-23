/// Traveller lists under an account: upload a CSV or Excel once, see who
/// is already posted to a booking and its invoice, and tick names into
/// a booking or one of its services.
library;

import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/booking_spec.dart';
import '../../data/traveller_lists.dart';
import 'booking_providers.dart';
import 'booking_repo.dart' show BookingSaveRefused;
import 'pilgrims_panel.dart' show pilgrimWriterProvider;
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

typedef PickedTravellerFile = ({String name, Uint8List bytes});

/// Opens the browser's file chooser for one `.xlsx` or `.csv`.
final travellerFilePickerProvider =
    Provider<Future<PickedTravellerFile?> Function()>((ref) => () async {
          final file = await openFile(acceptedTypeGroups: const [
            XTypeGroup(
                label: 'Excel or CSV', extensions: ['xlsx', 'csv', 'txt', 'xls']),
          ]);
          if (file == null) return null;
          return (name: file.name, bytes: await file.readAsBytes());
        });

typedef TravellerPick = ({
  TravellerAccount account,
  List<ListedTraveller> travellers,
});

/// The lists, to look at and upload to. From the Booking CRM.
Future<void> showTravellerLists(BuildContext context,
        {required bool canManage}) =>
    showDialog<void>(
      context: context,
      builder: (_) => TravellerListDialog(canManage: canManage),
    );

/// Ticks travellers off an account's list into [booking], and onto
/// [component] when one is given. The server holds them for the booking
/// first (Selected in Draft for that service, owner decision D3; refused,
/// naming who has them, when another booking or invoice holds them for
/// the same service); only then are they put on the booking, each with
/// the record they came from.
Future<void> importFromTravellerList(
    BuildContext context, WidgetRef ref, ConfirmedBooking booking,
    {BookingComponent? component}) async {
  final writer = ref.read(pilgrimWriterProvider);
  final api = ref.read(travellerListApiProvider);
  final messenger = ScaffoldMessenger.of(context);
  final service =
      component == null ? 'Traveller list' : bookingSpecFor(component.kind).label;
  final picked = await showDialog<TravellerPick>(
    context: context,
    builder: (_) => TravellerListDialog(
      canManage: true,
      pickFor: component == null
          ? 'booking ${booking.number}'
          : '$service of ${booking.number}',
      booking: booking.number,
      componentId: component?.id ?? '',
      initialAccountName: booking.customerName,
    ),
  );
  if (picked == null || picked.travellers.isEmpty) return;
  void say(String text, {bool bad = false}) => messenger.showSnackBar(SnackBar(
      backgroundColor: bad ? cc.error : null, content: Text(text)));
  final n = picked.travellers.length;
  try {
    await api.post([for (final t in picked.travellers) t.id],
        booking: booking.number,
        componentId: component?.id ?? '',
        service: service);
  } on TravellerListFailure catch (e) {
    return say('Nothing was added to this booking. ${e.message}', bad: true);
  }
  final what = '$n traveller${n == 1 ? '' : 's'} added to '
      '${component == null ? 'this booking' : service}';
  try {
    await writer.importInto(booking.number,
        travellers: [for (final t in picked.travellers) t.toPilgrim()],
        componentId: component?.id ?? '',
        from: picked.account.name);
  } on BookingSaveRefused catch (e) {
    return say(
        'Held for this booking, but not added to it. ${e.message}',
        bad: true);
  } catch (_) {
    return say(
        'Held for this booking, but not added to it. Check your '
        'connection and import them again.',
        bad: true);
  }
  say('$what from ${picked.account.name}. Held for this booking '
      '(Selected in Draft) until its invoice is saved.');
}

class TravellerListDialog extends ConsumerStatefulWidget {
  const TravellerListDialog({
    super.key,
    required this.canManage,
    this.pickFor,
    this.booking = '',
    this.componentId = '',
    this.initialAccountName = '',
    this.importFirst = false,
  });

  /// Opens the file picker as soon as an account is chosen, and ticks
  /// the names the file added.
  final bool importFirst;

  final bool canManage;

  /// What the ticked names go onto ("Air ticket of MF-BKG-1"). Null
  /// when the lists are only being looked at.
  final String? pickFor;
  final String booking;
  final String componentId;

  /// Opens on the account with this name, when there is one.
  final String initialAccountName;

  @override
  ConsumerState<TravellerListDialog> createState() => _State();
}

class _State extends ConsumerState<TravellerListDialog> {
  List<TravellerAccount>? _accounts;
  TravellerAccount? _account;
  List<ListedTraveller>? _list;
  final _ticked = <String>{};
  final _find = TextEditingController();
  bool _busy = false;
  bool _importAsked = false;
  bool _unpostedOnly = false;
  String? _error;

  bool get _picking => widget.pickFor != null;
  TravellerListApi get _api => ref.read(travellerListApiProvider);

  @override
  void initState() {
    super.initState();
    _loadAccounts();
  }

  @override
  void dispose() {
    _find.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } on TravellerListFailure catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'That did not work. Try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _loadAccounts() => _run(() async {
        final accounts = await _api.accounts();
        _accounts = accounts;
        final want = widget.initialAccountName.trim().toLowerCase();
        final match = accounts.where(
            (a) => want.isNotEmpty && a.name.trim().toLowerCase() == want);
        if (match.isNotEmpty) {
          _account = match.first;
          _list = await _api.travellers(match.first.id);
        }
      }).then((_) => _importIfAsked());

  void _importIfAsked() {
    if (!widget.importFirst || _importAsked || _account == null || !mounted) {
      return;
    }
    _importAsked = true;
    _import();
  }

  Future<void> _open(TravellerAccount a) => _run(() async {
        _account = a;
        _list = null;
        _ticked.clear();
        _list = await _api.travellers(a.id);
      }).then((_) => _importIfAsked());

  Future<void> _import() async {
    final account = _account!;
    final messenger = ScaffoldMessenger.of(context);
    final file = await ref.read(travellerFilePickerProvider)();
    if (file == null || !mounted) return;
    final TravellerSheet sheet;
    try {
      sheet = parseTravellerSheet(travellerFileTable(file.name, file.bytes));
    } on TravellerListFailure catch (e) {
      setState(() => _error = e.message);
      return;
    }
    final go = await showDialog<bool>(
      context: context,
      builder: (_) => _ImportPreview(
          sheet: sheet, account: account, filename: file.name),
    );
    if (go != true || !mounted) return;
    await _run(() async {
      final r = await _api.importRows(account.id,
          source: file.name, rows: sheet.rows);
      messenger.showSnackBar(SnackBar(
          content: Text('${r.added} added under ${account.name}'
              '${r.skipped > 0 ? ', ${r.skipped} already on the list' : ''}')));
      final before = {for (final t in _list ?? const <ListedTraveller>[]) t.id};
      _list = await _api.travellers(account.id);
      if (_picking) {
        _ticked.addAll([
          for (final t in _list!)
            if (!before.contains(t.id)) t.id,
        ]);
      }
    });
  }

  Future<void> _remove(ListedTraveller t) => _run(() async {
        await _api.remove([t.id]);
        _list = await _api.travellers(_account!.id);
      });

  @override
  Widget build(BuildContext context) {
    final invoiceOf = {
      for (final b in ref.watch(myBookingsProvider)) b.number: b.invoiceNumber,
    };
    final q = _find.text.trim().toLowerCase();
    final shown = [
      for (final t in _list ?? const <ListedTraveller>[])
        if ((!_unpostedOnly || !t.isPosted) &&
            (q.isEmpty ||
                t.name.toLowerCase().contains(q) ||
                t.passportNumber.toLowerCase().contains(q)))
          t,
    ];
    final accounts = _accounts;
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
              !_picking
                  ? 'Traveller lists'
                  : widget.booking.isEmpty
                      ? 'Choose travellers'
                      : 'Import from traveller list',
              style: AppType.h2Page()),
          const SizedBox(height: AppSpace.xs),
          Text(
              _picking
                  ? widget.booking.isEmpty
                      ? 'Tick the travellers for ${widget.pickFor}. Their '
                          'names and passport numbers are filled in for you.'
                      : 'Tick the travellers for ${widget.pickFor}. They are '
                          'then tagged Posted, with the booking and its invoice.'
                  : 'One list per account: Cash sale, a customer or a '
                      'travel agent. Upload a CSV or Excel once and use the '
                      'names in any booking.',
              style: AppType.bodySmall(color: cc.textSecondary)),
        ],
      ),
      content: SizedBox(
        width: dialogWidth(context, 760),
        height: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (accounts != null)
                  DropdownMenu<TravellerAccount>(
                    key: const ValueKey('traveller-account'),
                    width: 300,
                    label: const Text('Account'),
                    enableFilter: true,
                    requestFocusOnTap: true,
                    initialSelection: _account,
                    dropdownMenuEntries: [
                      for (final a in accounts)
                        DropdownMenuEntry(value: a, label: a.label),
                    ],
                    onSelected: (a) {
                      if (a != null && a.id != _account?.id) _open(a);
                    },
                  ),
                if (widget.canManage && _account != null)
                  OutlinedButton.icon(
                    key: const ValueKey('traveller-import-file'),
                    icon: const Icon(Icons.upload_file_outlined, size: 16),
                    label: const Text('Import CSV or Excel'),
                    onPressed: _busy ? null : _import,
                  ),
                TextButton.icon(
                  key: const ValueKey('traveller-sample'),
                  icon: const Icon(Icons.download_outlined, size: 16),
                  label: const Text('Sample file'),
                  onPressed: () => exportSheet('traveller-list-sample.xlsx',
                      kTravellerSheetHeaders, const [kTravellerSheetExample]),
                ),
              ],
            ),
            if (_list != null && _list!.isNotEmpty) ...[
              const SizedBox(height: AppSpace.sm),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 240,
                    child: TextField(
                      key: const ValueKey('traveller-find'),
                      controller: _find,
                      decoration: const InputDecoration(
                          labelText: 'Find a name or passport', isDense: true),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  FilterChip(
                    key: const ValueKey('traveller-unposted-only'),
                    label: const Text('Only not posted'),
                    selected: _unpostedOnly,
                    onSelected: (v) => setState(() => _unpostedOnly = v),
                  ),
                  if (_picking)
                    TextButton(
                      key: const ValueKey('traveller-tick-all'),
                      onPressed: () => setState(() => _ticked
                          .addAll([for (final t in shown) t.id])),
                      child: Text('Tick all ${shown.length} shown'),
                    ),
                  Text(
                      '${_list!.where((t) => t.isPosted).length} of '
                      '${_list!.length} posted',
                      key: const ValueKey('traveller-posted-count'),
                      style: AppType.bodySmall(color: cc.textSecondary)),
                ],
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: AppSpace.sm),
              Text(_error!,
                  key: const ValueKey('traveller-error'),
                  style: AppType.bodySmall(color: cc.error)),
            ],
            const SizedBox(height: AppSpace.sm),
            if (_busy) const LinearProgressIndicator(),
            Expanded(
              child: _account == null
                  ? Text(
                      accounts == null
                          ? (_busy ? 'Loading accounts…' : '')
                          : 'Choose the account whose travellers you want.',
                      style: AppType.bodySmall(color: cc.textSecondary))
                  : _list == null
                      ? const SizedBox.shrink()
                      : shown.isEmpty
                          ? Text(
                              _list!.isEmpty
                                  ? 'No travellers under ${_account!.name} '
                                      'yet. Press Import CSV or Excel to '
                                      'upload a list.'
                                  : 'No traveller matches.',
                              style: AppType.bodySmall(
                                  color: cc.textSecondary))
                          : ListView.separated(
                              itemCount: shown.length,
                              separatorBuilder: (_, _) =>
                                  Divider(height: 1, color: cc.mist),
                              itemBuilder: (_, i) =>
                                  _row(shown[i], invoiceOf),
                            ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(_picking ? 'Go back' : 'Close'),
        ),
        if (_picking)
          FilledButton(
            key: const ValueKey('traveller-pick-done'),
            onPressed: _ticked.isEmpty || _busy
                ? null
                : () => Navigator.pop<TravellerPick>(context, (
                      account: _account!,
                      travellers: [
                        for (final t in _list!)
                          if (_ticked.contains(t.id)) t,
                      ],
                    )),
            child: Text(_ticked.isEmpty
                ? 'Tick travellers to add'
                : 'Add ${_ticked.length} to ${widget.pickFor}'),
          ),
      ],
    );
  }

  Widget _row(ListedTraveller t, Map<String, String> invoiceOf) {
    final here = t.posted.any((p) =>
        p.booking == widget.booking && p.componentId == widget.componentId);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_picking)
            Checkbox(
              key: ValueKey('traveller-tick-${t.id}'),
              value: _ticked.contains(t.id),
              onChanged: (v) => setState(
                  () => v == true ? _ticked.add(t.id) : _ticked.remove(t.id)),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.name,
                    style: AppType.bodySmall(color: cc.textPrimary)
                        .copyWith(fontWeight: FontWeight.w600)),
                Text(
                    [
                      t.passportNumber.isEmpty
                          ? 'No passport number'
                          : 'Passport ${t.passportNumber}'
                              '${t.passportExpiry.isEmpty ? '' : ', expires ${t.passportExpiry}'}',
                      if (t.dateOfBirth.isNotEmpty) 'Born ${t.dateOfBirth}',
                      if (t.nationality.isNotEmpty) t.nationality,
                    ].join(' · '),
                    style: AppType.bodySmall(color: cc.textSecondary)),
                const SizedBox(height: 2),
                if (!t.isPosted)
                  const StatusChip.draft('Not posted')
                else
                  for (final p in t.posted)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const StatusChip.confirmed('Posted'),
                          Text(
                              _postedText(
                                  p, invoiceOf[p.booking] ?? p.invoice),
                              style: AppType.bodySmall(
                                  color: cc.textSecondary)),
                        ],
                      ),
                    ),
                if (_picking && here)
                  Text('Already on ${widget.pickFor}.',
                      style: AppType.bodySmall(color: cc.warning)),
              ],
            ),
          ),
          if (!_picking && widget.canManage && !t.isPosted)
            IconButton(
              key: ValueKey('traveller-remove-${t.id}'),
              tooltip: 'Take off the list',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close, size: 16),
              onPressed: _busy ? null : () => _remove(t),
            ),
        ],
      ),
    );
  }

  String _postedText(TravellerPosting p, String invoice) => [
        p.booking,
        if (p.service.isNotEmpty) p.service,
        invoice.isEmpty ? 'no invoice yet' : 'Invoice $invoice',
        _account!.name,
      ].join(' · ');
}

class _ImportPreview extends StatelessWidget {
  const _ImportPreview(
      {required this.sheet, required this.account, required this.filename});
  final TravellerSheet sheet;
  final TravellerAccount account;
  final String filename;

  @override
  Widget build(BuildContext context) {
    final n = sheet.rows.length;
    return AlertDialog(
      title: Text('Check before adding', style: AppType.h2Page()),
      content: SizedBox(
        width: dialogWidth(context, 520),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                  '$filename: $n traveller${n == 1 ? '' : 's'} ready to add '
                  'under ${account.label}. A traveller already on this '
                  'list is not added twice.',
                  key: const ValueKey('traveller-preview-count'),
                  style: AppType.bodySmall(color: cc.textPrimary)),
              const SizedBox(height: AppSpace.sm),
              for (final r in sheet.rows.take(8))
                Text(
                    [
                      r.name,
                      if (r.passportNumber.isNotEmpty) r.passportNumber,
                      if (r.passportExpiry.isNotEmpty)
                        'expires ${r.passportExpiry}',
                    ].join(' · '),
                    style: AppType.bodySmall(color: cc.textSecondary)),
              if (n > 8)
                Text('and ${n - 8} more',
                    style: AppType.bodySmall(color: cc.textTertiary)),
              if (sheet.problems.isNotEmpty) ...[
                const SizedBox(height: AppSpace.md),
                Text(
                    '${sheet.problems.length} left out. Correct the file '
                    'and upload it again to add them:',
                    style: AppType.bodySmall(color: cc.error)
                        .copyWith(fontWeight: FontWeight.w600)),
                for (final p in sheet.problems)
                  Text(p, style: AppType.bodySmall(color: cc.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Go back'),
        ),
        FilledButton(
          key: const ValueKey('traveller-preview-add'),
          onPressed: n == 0 ? null : () => Navigator.pop(context, true),
          child: Text(n == 0
              ? 'Nothing to add'
              : 'Add $n traveller${n == 1 ? '' : 's'}'),
        ),
      ],
    );
  }
}
