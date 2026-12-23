/// Group Tickets — blocked-seat inventory management.
///
/// One-way / return / multi-city fares with per-segment detail, seat
/// counts, cost vs selling price (cost visible to accounts/super only),
/// Excel import/export with a sample template, and a branded fare-sheet
/// PDF per ticket.
library;

import '../../core/utils/format.dart';
import '../../data/document_vault.dart' show DocLink;
import 'documents/document_widgets.dart' show DocumentsIconButton;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/export/group_ticket_pdf.dart';
import '../../core/utils/export/import_preview.dart';
import '../../data/group_tickets_providers.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/group_ticket.dart';
import '../../data/models/permissions.dart' show staffCan;
import 'admin_providers.dart';
import 'widgets/airport_field.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

final _money = MoneyFormat();

Color _ticketStatusColor(String s) => switch (s) {
      'filling' => StatusTone.waiting,
      'soldOut' => StatusTone.bad,
      'closed' => StatusTone.idle,
      _ => StatusTone.good,
    }
        .color;

/// The tile's status chip, on the redesign spec's five pairs
/// (spec §3) — the same tone mapping [_ticketStatusColor] gives the
/// leading icon, so chip and icon never disagree.
StatusChip _ticketStatusChip(String s) => switch (s) {
      'filling' => StatusChip.followUp(GroupTicket.statusLabel(s)),
      'soldOut' => StatusChip.cancelled(GroupTicket.statusLabel(s)),
      'closed' => StatusChip.draft(GroupTicket.statusLabel(s)),
      _ => StatusChip.confirmed(GroupTicket.statusLabel(s)),
    };

class AdminGroupTicketsSection extends ConsumerStatefulWidget {
  const AdminGroupTicketsSection({super.key});

  @override
  ConsumerState<AdminGroupTicketsSection> createState() =>
      _AdminGroupTicketsSectionState();
}

class _AdminGroupTicketsSectionState
    extends ConsumerState<AdminGroupTicketsSection> {
  String _search = '';
  TripType? _tripType;
  String? _status;

  @override
  Widget build(BuildContext context) {
    final ticketsAsync = ref.watch(groupTicketsProvider);
    final me = ref.watch(staffSelfProvider).value;
    final seesCost = me != null &&
        (me.department == Department.superAdmin ||
            me.worksAccounts);
    // The module defines create/edit/export permissions, but only
    // Delete was gated — a view-only user saw working New / Edit /
    // Import / Export controls. Gate them the same way Delete is.
    final canCreate = staffCan(me, 'groupTickets.create');
    final canEdit = staffCan(me, 'groupTickets.edit');
    final canExport = staffCan(me, 'groupTickets.export');
    return AsyncSection<List<GroupTicket>>(
      value: ticketsAsync,
      what: 'the group tickets',
      onRetry: () => ref.invalidate(groupTicketsProvider),
      builder: (all) {
        var tickets = all;
        if (_tripType != null) {
          tickets = tickets
              .where((t) => t.tripType == _tripType)
              .toList(growable: false);
        }
        if (_status != null) {
          tickets = tickets
              .where((t) => t.status == _status)
              .toList(growable: false);
        }
        if (_search.isNotEmpty) {
          final q = _search.toLowerCase();
          // Flight numbers and dates are how the desk actually
          // looks a group up ("SV-737", "15 Sep") — route/airline
          // alone missed those.
          tickets = tickets
              .where((t) =>
                  t.routeLabel.toLowerCase().contains(q) ||
                  t.headlineAirline.toLowerCase().contains(q) ||
                  t.segments.any((s) =>
                      s.flightNo.toLowerCase().contains(q) ||
                      s.departDate.toLowerCase().contains(q)))
              .toList(growable: false);
        }
        // Closed groups are not sellable (the storefront provider
        // excludes them), so their seats must not inflate the
        // "Seats available" strip.
        final seatsLeft = all.fold(
            0,
            (s, t) =>
                s + (t.enabled && t.status != 'closed' ? t.seatsAvailable : 0));
        // Layout restructure (§2.11): controls pinned, list
        // virtualised; KPI tiles become one slim strip.
        return Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: TablePageColumn(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionToolbar(
                title: 'Group Tickets',
                subtitle:
                    'Blocked-seat inventory — one-way, return and '
                    'multi-city groups.',
                count: tickets.length,
                actions: [
                  if (canExport) ...[
                    OutlinedButton.icon(
                      onPressed: () => _import(context),
                      icon: const Icon(Icons.upload_file_outlined,
                          size: 16),
                      label: const Text('Import Excel'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          _export(tickets, seesCost: seesCost),
                      icon: const Icon(Icons.grid_on, size: 16),
                      label: const Text('Excel'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          _exportPdf(tickets, seesCost: seesCost),
                      icon: const Icon(Icons.picture_as_pdf_outlined,
                          size: 16),
                      label: const Text('PDF'),
                    ),
                  ],
                  if (canCreate)
                    FilledButton.icon(
                      onPressed: () => _edit(context, null),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('New Group Ticket'),
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.smd),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.md, vertical: AppSpace.smd),
                decoration: BoxDecoration(
                  color: cc.surface,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: cc.line),
                  boxShadow: AppShadows.e1,
                ),
                child: Wrap(
                  spacing: AppSpace.lg,
                  runSpacing: AppSpace.sm,
                  children: [
                    _slimStat('Active groups',
                        '${all.where((t) => t.enabled && t.status != 'closed').length}'),
                    _slimStat('Seats available', '$seatsLeft',
                        color: cc.success),
                    _slimStat('Filling fast',
                        '${all.where((t) => t.status == 'filling').length}',
                        color: cc.gold600),
                    _slimStat('Sold out',
                        '${all.where((t) => t.status == 'soldOut').length}',
                        color: cc.error),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.smd),
              // Status is a segmented pill group (spec §3, the B4
              // pattern) replacing the Status dropdown: All + every
              // status, each with its live count from the unfiltered
              // rows — the same numbers the StatCards above read, so
              // the two never disagree. Type stays a select.
              SegmentedFilter(
                options: [
                  SegmentedOption('All', count: all.length),
                  for (final s in GroupTicket.statuses)
                    SegmentedOption(GroupTicket.statusLabel(s),
                        count:
                            all.where((t) => t.status == s).length),
                ],
                selectedIndex: _status == null
                    ? 0
                    : GroupTicket.statuses.indexOf(_status!) + 1,
                onChanged: (i) => setState(() =>
                    _status = i == 0 ? null : GroupTicket.statuses[i - 1]),
              ),
              const SizedBox(height: AppSpace.sm),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ToolbarSearch(
                    hint: 'Search route / airline…',
                    onChanged: (v) => setState(() => _search = v),
                  ),
                  FilterDropdown<TripType?>(
                    label: 'Type',
                    value: _tripType,
                    items: [null, ...TripType.values],
                    display: (t) => t?.label ?? 'All',
                    onChanged: (v) => setState(() => _tripType = v),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.smd),
              // Two different empties (spec §3, S2 rule): nothing
              // exists yet (create action belongs here) vs rows
              // exist but the search/filters hide them (no create
              // action — offering one invites duplicates). The old
              // single state showed "Add first group" even when a
              // filter was hiding real inventory.
              Expanded(
                child: all.isEmpty
                    ? EmptyState.noneExist(
                        icon: Icons.airplane_ticket_outlined,
                        title: 'No group tickets yet',
                        message:
                            'Add your blocked-seat groups manually or '
                            'import a full inventory from Excel.',
                        action: canCreate
                            ? FilledButton.icon(
                                onPressed: () => _edit(context, null),
                                icon: const Icon(Icons.add, size: 18),
                                label: const Text('Add first group'),
                              )
                            : null,
                      )
                    : tickets.isEmpty
                        ? const EmptyState.noMatch(
                            icon: Icons.airplane_ticket_outlined,
                            title: 'No group tickets match',
                            message:
                                'Group tickets exist, but the current '
                                'search or filters hide them. Clear a '
                                'filter above to see more.',
                          )
                        : ListView.builder(
                            itemCount: tickets.length,
                            itemBuilder: (context, i) => Padding(
                              padding: const EdgeInsets.only(
                                  bottom: AppSpace.sm),
                              child: _ticketTile(tickets[i], seesCost,
                                  canEdit: canEdit),
                            ),
                          ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// One number in the slim summary strip (layout restructure
  /// §2.11): label + tabular value, no card chrome.
  Widget _slimStat(String label, String value, {Color? color}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label.toUpperCase(),
            style: AppType.eyebrow(color: cc.textTertiary)
                .copyWith(fontSize: 10.5, letterSpacing: 1.1)),
        Text(value,
            style: AppType.h2(color: color).copyWith(
                fontSize: 20,
                height: 1.1,
                fontFeatures: const [FontFeature.tabularFigures()])),
      ],
    );
  }

  Widget _ticketTile(GroupTicket t, bool seesCost,
      {required bool canEdit}) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final actions = _ticketActions(t, seesCost, canEdit: canEdit);
    return AdminPanel(
      child: ListTile(
        onTap: canEdit ? () => _edit(context, t) : null,
        contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md, vertical: 4),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color:
                _ticketStatusColor(t.status).withValues(alpha: .1),
            border: Border.all(color: _ticketStatusColor(t.status)),
          ),
          child: Icon(
              switch (t.tripType) {
                TripType.oneWay => Icons.trending_flat,
                TripType.returnTrip => Icons.sync_alt,
                TripType.multiCity => Icons.route_outlined,
              },
              size: 19,
              color: _ticketStatusColor(t.status)),
        ),
        // The headline and three chips in a Row ran 132 px past a
        // 360 phone; a Wrap takes a second line.
        title: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
          Text('${t.headlineAirline} · ${t.routeLabel}',
              style: AppType.h3().copyWith(fontSize: 15)),
          _ticketStatusChip(t.status),
          StatusChip.draft(t.tripType.label),
          if (!t.enabled) const StatusChip.cancelled('hidden'),
        ]),
        // Seats are the number the desk sells from (layout
        // restructure §2.11): tabular count + a meter of what is
        // left, under the route meta line.
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                [
                  if (t.departDate.isNotEmpty) 'Departs ${t.departDate}',
                  if (t.returnDate.isNotEmpty) 'Returns ${t.returnDate}',
                  t.cabinClass,
                  if (t.baggage.isNotEmpty) t.baggage,
                ].join(' · '),
                maxLines: narrow ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySmall(),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${t.seatsAvailable}/${t.seatsTotal} seats',
                    style: AppType.bodySmall(color: cc.textPrimary)
                        .copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [
                          FontFeature.tabularFigures()
                        ]),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  // The meter gives way before the count does.
                  Flexible(
                    child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 90),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: t.seatsTotal <= 0
                            ? 0
                            : (t.seatsAvailable / t.seatsTotal)
                                .clamp(0.0, 1.0),
                        minHeight: 5,
                        backgroundColor: cc.mist,
                        valueColor: AlwaysStoppedAnimation(
                            t.seatsAvailable <= 0
                                ? cc.error
                                : cc.success),
                      ),
                    ),
                  ),
                  ),
                ],
              ),
              // On a phone the price and the buttons took the whole
              // tile ("Trailing widget consumes the entire tile
              // width"); there they go under the words.
              if (narrow) ...[
                const SizedBox(height: 4),
                Wrap(
                    spacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.end,
                    children: actions),
              ],
            ],
          ),
        ),
        trailing: narrow
            ? null
            : Row(mainAxisSize: MainAxisSize.min, children: actions),
      ),
    );
  }

  /// The price and the buttons at the end of a ticket's row.
  List<Widget> _ticketActions(GroupTicket t, bool seesCost,
      {required bool canEdit}) {
    final repo = ref.read(adminRepoProvider);
    return [
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${t.currency} ${_money.format(t.sellingPrice)}',
                  style: AppType.price().copyWith(fontSize: 15)),
              if (seesCost && t.costPrice > 0)
                Text('cost ${_money.format(t.costPrice)}',
                    style: AppType.bodySmall(
                            color: cc.textTertiary)
                        .copyWith(fontSize: 10)),
            ],
          ),
          const SizedBox(width: AppSpace.sm),
          // The airline's block confirmation, PNR sheet, deposit proof.
          DocumentsIconButton(
              link: DocLink('groupTicket', t.id, t.routeLabel),
              category: 'ticket',
              title: 'Files · ${t.routeLabel}'),
          if (canEdit)
            IconButton(
              key: ValueKey('group-edit-${t.id}'),
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined, size: 18),
              onPressed: () => _edit(context, t),
            ),
          IconButton(
            tooltip: 'Fare sheet PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
            // Bypassed the guarded runner before: a render failure
            // was an unhandled throw behind a dead button (N-2).
            onPressed: () => runPdfGuarded(() => printGroupTicketPdf(t),
                label: 'fare sheet'),
          ),
          if (canEdit)
            IconButton(
            tooltip: t.enabled ? 'Hide from website' : 'Show on website',
            icon: Icon(
                t.enabled
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 18,
                color: t.enabled
                    ? cc.success
                    : cc.textTertiary),
            // Fire-and-forget before: a failed hide/show was
            // invisible (N-5).
            onPressed: () => runGuarded(
                context,
                () => repo.saveDoc(
                    'groupTickets', t.id, {'enabled': !t.enabled},
                    logAs:
                        'Group ${t.routeLabel} ${t.enabled ? 'hidden' : 'published'}'),
                success: t.enabled
                    ? '${t.routeLabel} hidden from the website.'
                    : '${t.routeLabel} is live on the website.'),
          ),
          // Rules: groupTickets.delete, which no department default holds.
          if (staffCan(ref.read(staffSelfProvider).value, 'groupTickets.delete'))
            IconButton(
            tooltip: 'Delete',
            icon: Icon(Icons.delete_outline,
                size: 18, color: cc.error),
            onPressed: () async {
              final ok = await confirmDialog(context,
                  title: 'Delete group ticket?',
                  message:
                      '"${t.headlineAirline} ${t.routeLabel}" will be '
                      'removed from the backend and the website.');
              if (!ok || !mounted) return;
              await runGuarded(
                  context,
                  () => repo.deleteDoc('groupTickets', t.id,
                      logAs: 'Group ticket ${t.routeLabel} deleted'),
                  success: '${t.routeLabel} deleted.');
            },
          ),
        ];
  }

  Future<void> _export(List<GroupTicket> tickets,
      {required bool seesCost}) {
    final headers = [
      'Trip type', 'Airline', 'Route', 'Departure city', 'Arrival city',
      'Departure date', 'Return date', 'Flight numbers', 'Class',
      'Baggage', 'Seats total', 'Seats available',
      if (seesCost) 'Cost price', 'Selling price', 'Currency', 'Status',
      'Notes'
    ];
    return exportSheet('mavensfly-group-tickets.csv', headers, [
      for (final t in tickets)
        [
          t.tripType.label,
          t.headlineAirline,
          t.routeLabel,
          t.segments.isEmpty ? '' : t.segments.first.fromCity,
          t.segments.isEmpty ? '' : t.segments.last.toCity,
          t.departDate,
          t.returnDate,
          t.segments.map((s) => s.flightNo).join(' / '),
          t.cabinClass,
          t.baggage,
          '${t.seatsTotal}',
          '${t.seatsAvailable}',
          if (seesCost) '${t.costPrice}',
          '${t.sellingPrice}',
          t.currency,
          GroupTicket.statusLabel(t.status),
          t.notes,
        ]
    ]);
  }

  Future<void> _exportPdf(List<GroupTicket> tickets,
      {required bool seesCost}) {
    // Cost column mirrors the CSV export exactly: visible only to
    // cost-permitted users. The audit caught the PDF ignoring
    // `seesCost` while the CSV honored it — same data, two answers.
    final headers = [
      'Type', 'Airline', 'Route', 'Departs', 'Returns', 'Class',
      'Baggage', 'Seats', if (seesCost) 'Cost', 'Price', 'Status'
    ];
    return runPdfGuarded(() => exportPdf('Group Tickets Inventory', headers, [
      for (final t in tickets)
        [
          t.tripType.label,
          t.headlineAirline,
          t.routeLabel,
          t.departDate,
          t.returnDate,
          t.cabinClass,
          t.baggage,
          '${t.seatsAvailable}/${t.seatsTotal}',
          if (seesCost) '${t.currency} ${_money.format(t.costPrice)}',
          '${t.currency} ${_money.format(t.sellingPrice)}',
          GroupTicket.statusLabel(t.status),
        ]
    ]));
  }

  Future<void> _import(BuildContext context) {
    return showCsvImportDialog(
      context,
      title: 'Import Group Tickets',
      templateFilename: 'mavensfly-group-tickets-template.csv',
      columns: const [
        ImportColumn('Trip type',
            required: true, example: 'Return'),
        ImportColumn('Airline', required: true, example: 'Saudia'),
        ImportColumn('Departure city',
            required: true, example: 'Lahore'),
        ImportColumn('Arrival city',
            required: true, example: 'Jeddah'),
        ImportColumn('Departure date',
            required: true, example: '15 Sep 2026'),
        ImportColumn('Return date', example: '30 Sep 2026'),
        ImportColumn('Flight number', example: 'SV-737'),
        ImportColumn('Class', example: 'Economy'),
        ImportColumn('Baggage', example: '30kg + 7kg'),
        ImportColumn('Seats total',
            required: true,
            example: '40',
            validator: requiredNumber),
        ImportColumn('Seats available',
            example: '40', validator: optionalNumber),
        ImportColumn('Cost price',
            example: '95000', validator: optionalNumber),
        ImportColumn('Selling price',
            required: true,
            example: '118000',
            validator: requiredNumber),
        ImportColumn('Currency', example: 'PKR'),
        ImportColumn('Status', example: 'available'),
        ImportColumn('Notes', example: 'Umrah group — direct flight'),
      ],
      onImport: (rows) async {
        final repo = ref.read(adminRepoProvider);
        var n = 0;
        for (final r in rows) {
          int num(String k) =>
              int.tryParse((r[k] ?? '').replaceAll(',', '')) ?? 0;
          final type = switch ((r['Trip type'] ?? '').toLowerCase()) {
            'return' || 'round trip' => TripType.returnTrip,
            'multi-city' || 'multicity' || 'multi city' =>
              TripType.multiCity,
            _ => TripType.oneWay,
          };
          final out = FlightSegment(
            airline: r['Airline'] ?? '',
            flightNo: r['Flight number'] ?? '',
            fromCity: r['Departure city'] ?? '',
            toCity: r['Arrival city'] ?? '',
            departDate: r['Departure date'] ?? '',
          );
          final segments = [
            out,
            if (type == TripType.returnTrip &&
                (r['Return date'] ?? '').isNotEmpty)
              FlightSegment(
                airline: r['Airline'] ?? '',
                fromCity: r['Arrival city'] ?? '',
                toCity: r['Departure city'] ?? '',
                departDate: r['Return date'] ?? '',
              ),
          ];
          final seatsTotal = num('Seats total');
          final seatsAvailRaw = (r['Seats available'] ?? '').isEmpty
              ? seatsTotal
              : num('Seats available');
          // A sheet row claiming more available than total would
          // publish "50 of 40" — clamp to the group size.
          final seatsAvailable =
              seatsAvailRaw > seatsTotal ? seatsTotal : seatsAvailRaw;
          // Status arrives as an id ('soldOut'), a label
          // ('Sold Out') or capitalised — only the exact id used
          // to match, so 'Sold Out' silently imported as Available.
          final statusRaw =
              (r['Status'] ?? '').trim().toLowerCase().replaceAll(' ', '');
          final status = switch (statusRaw) {
            'filling' || 'fillingfast' => 'filling',
            'soldout' => 'soldOut',
            'closed' => 'closed',
            _ => 'available',
          };
          await repo.saveDoc(
              'groupTickets',
              null,
              GroupTicket(
                tripType: type,
                segments: segments,
                airline: r['Airline'] ?? '',
                cabinClass: (r['Class'] ?? '').isEmpty
                    ? 'Economy'
                    : r['Class']!,
                baggage: r['Baggage'] ?? '',
                seatsTotal: seatsTotal,
                seatsAvailable: seatsAvailable,
                costPrice: num('Cost price'),
                sellingPrice: num('Selling price'),
                currency: (r['Currency'] ?? '').isEmpty
                    ? 'PKR'
                    : r['Currency']!,
                status: status,
                notes: r['Notes'] ?? '',
              ).toMap(),
              logAs: 'Group ticket imported');
          n++;
        }
        return n;
      },
    );
  }

  void _edit(BuildContext context, GroupTicket? existing) {
    showDialog<void>(
      context: context,
      // T-M4: a stray barrier tap must not discard this long form
      // (the editor asks on Cancel/Escape when dirty).
      barrierDismissible: false,
      builder: (_) => _GroupTicketEditor(existing: existing),
    );
  }
}

class _GroupTicketEditor extends ConsumerStatefulWidget {
  const _GroupTicketEditor({this.existing});

  final GroupTicket? existing;

  @override
  ConsumerState<_GroupTicketEditor> createState() =>
      _GroupTicketEditorState();
}

class _SegmentControllers {
  _SegmentControllers([FlightSegment? s])
      : airline = TextEditingController(text: s?.airline),
        flightNo = TextEditingController(text: s?.flightNo),
        fromCity = TextEditingController(text: s?.fromCity),
        toCity = TextEditingController(text: s?.toCity),
        departDate = TextEditingController(text: s?.departDate),
        departTime = TextEditingController(text: s?.departTime),
        arriveTime = TextEditingController(text: s?.arriveTime);

  final TextEditingController airline;
  final TextEditingController flightNo;
  final TextEditingController fromCity;
  final TextEditingController toCity;
  final TextEditingController departDate;
  final TextEditingController departTime;
  final TextEditingController arriveTime;

  FlightSegment toSegment() => FlightSegment(
        airline: airline.text.trim(),
        flightNo: flightNo.text.trim(),
        fromCity: fromCity.text.trim(),
        toCity: toCity.text.trim(),
        departDate: departDate.text.trim(),
        departTime: departTime.text.trim(),
        arriveTime: arriveTime.text.trim(),
      );

  void dispose() {
    airline.dispose();
    flightNo.dispose();
    fromCity.dispose();
    toCity.dispose();
    departDate.dispose();
    departTime.dispose();
    arriveTime.dispose();
  }
}

class _GroupTicketEditorState
    extends ConsumerState<_GroupTicketEditor> {
  bool _saving = false;
  String? _error;

  /// T-M4: set once a save has landed (or a discard was confirmed)
  /// so the PopScope in build lets that one pop through.
  bool _allowPop = false;

  /// T-M4 baseline: every controller text + key state as the
  /// editor opened. A landed save re-baselines it, so saved work
  /// never reads as unsaved.
  late String _baseline = _snapshot();

  /// Everything Save would write, as one comparable string: the
  /// field controllers, every segment's controllers, and the
  /// trip/status/cabin selections.
  String _snapshot() {
    final parts = <String>[
      for (final c in [
        _baggage, _seatsTotal, _seatsAvailable, _cost, _sell,
        _currency, _notes, _terms,
      ])
        c.text,
      for (final s in _segments)
        [
          s.airline.text, s.flightNo.text, s.fromCity.text,
          s.toCity.text, s.departDate.text, s.departTime.text,
          s.arriveTime.text,
        ].join('\u0001'),
      '${_tripType.name}|$_status|$_cabin',
    ];
    return parts.join('\u0001');
  }

  bool get _isDirty => _snapshot() != _baseline;

  late TripType _tripType =
      widget.existing?.tripType ?? TripType.returnTrip;
  late String _status = widget.existing?.status ?? 'available';
  late String _cabin = widget.existing?.cabinClass ?? 'Economy';
  late final _baggage =
      TextEditingController(text: widget.existing?.baggage);
  late final _seatsTotal = TextEditingController(
      text: '${widget.existing?.seatsTotal ?? 0}');
  late final _seatsAvailable = TextEditingController(
      text: '${widget.existing?.seatsAvailable ?? 0}');
  late final _cost = TextEditingController(
      text: '${widget.existing?.costPrice ?? 0}');
  late final _sell = TextEditingController(
      text: '${widget.existing?.sellingPrice ?? 0}');
  late final _currency =
      TextEditingController(text: widget.existing?.currency ?? 'PKR');
  late final _notes =
      TextEditingController(text: widget.existing?.notes);
  late final _terms =
      TextEditingController(text: widget.existing?.terms);
  late final List<_SegmentControllers> _segments = [
    for (final s in widget.existing?.segments ??
        [const FlightSegment(), const FlightSegment()])
      _SegmentControllers(s)
  ];

  @override
  void dispose() {
    for (final s in _segments) {
      s.dispose();
    }
    _baggage.dispose();
    _seatsTotal.dispose();
    _seatsAvailable.dispose();
    _cost.dispose();
    _sell.dispose();
    _currency.dispose();
    _notes.dispose();
    _terms.dispose();
    super.dispose();
  }

  /// One form section as a card: icon-chip + title header, then the
  /// section's fields. Presentation only — every field inside is
  /// the same widget with the same controller and callbacks as
  /// before the cards existed (the Add Booking pattern).
  Widget _sectionCard({
    required IconData icon,
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppSpace.smd),
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: cc.gold100,
                borderRadius: BorderRadius.circular(AppRadius.xs),
              ),
              child: Icon(icon, size: 16, color: cc.gold600),
            ),
            const SizedBox(width: AppSpace.sm),
            Text(title,
                style: AppType.h3(color: cc.textPrimary)
                    .copyWith(fontSize: 15)),
          ]),
          const SizedBox(height: AppSpace.smd),
          ...children,
        ],
      ),
    );
  }

  /// The refusal banner, pinned above the actions (see build).
  /// Refusals used to go to a snackbar behind this modal — Save
  /// looked dead (T-H3).
  Widget _errorBanner() {
    return Container(
      width: double.infinity,
      padding:
          const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: cc.error.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.error.withValues(alpha: .4)),
      ),
      child: Text(_error!,
          style: AppType.bodySmall(color: cc.error)),
    );
  }

  /// What Save will publish, pinned above the actions: seats and
  /// selling price parsed with the SAME parser the save uses, so
  /// the pinned figures are exactly what will be stored. Display
  /// only — the save path reads the controllers itself.
  Widget _summaryStrip() {
    return ListenableBuilder(
      listenable: Listenable.merge(
          [_seatsAvailable, _seatsTotal, _sell, _currency]),
      builder: (context, _) {
        final avail = parseMoneyInput(_seatsAvailable.text);
        final total = parseMoneyInput(_seatsTotal.text);
        final sell = parseMoneyInput(_sell.text);
        final seatsText = avail.isValid &&
                avail.value != null &&
                total.isValid &&
                total.value != null
            ? '${avail.value}/${total.value} seats'
            : 'seats —';
        final cur = _currency.text.trim().isEmpty
            ? 'PKR'
            : _currency.text.trim();
        final priceText = sell.isValid && sell.value != null
            ? '$cur ${_money.format(sell.value!)}'
            : '—';
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: AppSpace.sm),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.md, vertical: AppSpace.sm2),
          decoration: BoxDecoration(
            color: cc.gold100,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
                color: cc.gold600.withValues(alpha: .35)),
          ),
          child: Row(children: [
            Icon(Icons.event_seat_outlined,
                size: 16, color: cc.gold700),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Text(seatsText,
                  style: AppType.bodySmall(color: cc.textSecondary)
                      .copyWith(fontFeatures: const [
                    FontFeature.tabularFigures()
                  ])),
            ),
            Text(priceText,
                style: AppType.price().copyWith(fontSize: 16)),
          ]),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(staffSelfProvider).value;
    final seesCost = me != null &&
        (me.department == Department.superAdmin ||
            me.worksAccounts);
    // T-M4: leaving with unsaved edits asks first. Dirty is judged
    // at pop time against the open-time snapshot, because typing
    // in these fields does not rebuild the dialog — a build-time
    // canPop would be stale the moment a key is pressed. A landed
    // save sets _allowPop, so it never asks about saved work.
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _saving) return;
        if (!_isDirty) {
          setState(() => _allowPop = true);
          Navigator.of(context).pop();
          return;
        }
        final ok = await confirmDialog(context,
            title: 'Discard unsaved changes?',
            message: 'This group ticket has changes that have not '
                'been saved. Close without saving them?',
            confirmLabel: 'Discard changes');
        if (ok && context.mounted) {
          setState(() => _allowPop = true);
          Navigator.of(context).pop();
        }
      },
      child: AlertDialog(
      title: Row(children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: cc.gold100,
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Icon(Icons.airplane_ticket_outlined,
              size: 17, color: cc.gold600),
        ),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Text(
              widget.existing == null
                  ? 'New Group Ticket'
                  : 'Edit Group Ticket',
              overflow: TextOverflow.ellipsis),
        ),
      ]),
      content: ConstrainedBox(
        // Bounded width AND height, so the summary strip and the
        // error banner below the scroll stay pinned with the
        // actions (the Add Booking pattern).
        constraints: BoxConstraints(
          maxWidth: dialogWidth(context, 680),
          maxHeight: MediaQuery.sizeOf(context).height * .62,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionCard(
                      icon: Icons.flight_outlined,
                      title: 'Trip',
                      children: [
                        AdaptiveRow(spacing: AppSpace.sm, children: [
                Expanded(
                  child: DropdownButtonFormField<TripType>(
                    isExpanded: true,
                    initialValue: _tripType,
                    decoration:
                        const InputDecoration(labelText: 'Trip type'),
                    items: [
                      for (final t in TripType.values)
                        DropdownMenuItem(
                            value: t, child: Text(t.label)),
                    ],
                    onChanged: (v) => setState(() {
                      _tripType = v ?? TripType.oneWay;
                      if (_tripType == TripType.oneWay &&
                          _segments.length > 1) {
                        _segments.removeRange(1, _segments.length);
                      } else if (_tripType == TripType.returnTrip &&
                          _segments.length < 2) {
                        _segments.add(_SegmentControllers());
                      }
                    }),
                  ),
                ),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    // Without this the field is as wide as its longest
                    // item and ran 1.6 px past a 360 phone.
                    isExpanded: true,
                    initialValue: _cabin,
                    decoration:
                        const InputDecoration(labelText: 'Class'),
                    items: const [
                      DropdownMenuItem(
                          value: 'Economy', child: Text('Economy')),
                      DropdownMenuItem(
                          value: 'Premium Economy',
                          child: Text('Premium Economy')),
                      DropdownMenuItem(
                          value: 'Business', child: Text('Business')),
                      DropdownMenuItem(
                          value: 'First', child: Text('First')),
                    ],
                    onChanged: (v) =>
                        setState(() => _cabin = v ?? 'Economy'),
                  ),
                ),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _status,
                    decoration:
                        const InputDecoration(labelText: 'Status'),
                    items: [
                      for (final s in GroupTicket.statuses)
                        DropdownMenuItem(
                            value: s,
                            child:
                                Text(GroupTicket.statusLabel(s))),
                    ],
                    onChanged: (v) =>
                        setState(() => _status = v ?? 'available'),
                  ),
                ),
                      ]),
                      ],
                    ),
                    _sectionCard(
                      icon: Icons.route_outlined,
                      title: 'Flight segments',
                      children: [
              for (final (i, s) in _segments.indexed) ...[
                Container(
                  padding: const EdgeInsets.all(AppSpace.sm),
                  margin: const EdgeInsets.only(bottom: AppSpace.sm),
                  decoration: BoxDecoration(
                    color: cc.paper,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(color: cc.line),
                  ),
                  child: Column(children: [
                    Row(children: [
                      Text(
                          _tripType == TripType.returnTrip
                              ? (i == 0 ? 'OUTBOUND' : 'RETURN')
                              : 'SEGMENT ${i + 1}',
                          style: AppType.eyebrow(
                                  color: cc.textTertiary)
                              .copyWith(fontSize: 9)),
                      const Spacer(),
                      if (_segments.length > 1)
                        IconButton(
                          tooltip: 'Remove segment',
                          icon: const Icon(Icons.close, size: 15),
                          onPressed: () => setState(() =>
                              _segments.removeAt(i).dispose()),
                        ),
                    ]),
                    AdaptiveRow(spacing: AppSpace.sm, children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                            controller: s.airline,
                            decoration: const InputDecoration(
                                labelText: 'Airline', isDense: true)),
                      ),
                      Expanded(
                        child: TextField(
                            controller: s.flightNo,
                            decoration: const InputDecoration(
                                labelText: 'Flight #', isDense: true)),
                      ),
                      Expanded(
                        flex: 2,
                        child: AirportField(
                            fieldKey: 'gt-seg-$i-fromCity',
                            controller: s.fromCity,
                            label: 'From *',
                            onChanged: () => setState(() {})),
                      ),
                      Expanded(
                        flex: 2,
                        child: AirportField(
                            fieldKey: 'gt-seg-$i-toCity',
                            controller: s.toCity,
                            label: 'To *',
                            onChanged: () => setState(() {})),
                      ),
                    ]),
                    const SizedBox(height: AppSpace.sm),
                    AdaptiveRow(spacing: AppSpace.sm, children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                            controller: s.departDate,
                            decoration: const InputDecoration(
                                labelText: 'Date (15 Sep 2026)',
                                isDense: true)),
                      ),
                      Expanded(
                        child: TextField(
                            controller: s.departTime,
                            decoration: const InputDecoration(
                                labelText: 'Departs',
                                isDense: true)),
                      ),
                      Expanded(
                        child: TextField(
                            controller: s.arriveTime,
                            decoration: const InputDecoration(
                                labelText: 'Arrives',
                                isDense: true)),
                      ),
                    ]),
                  ]),
                ),
              ],
              if (_tripType == TripType.multiCity)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(
                        () => _segments.add(_SegmentControllers())),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Add segment'),
                  ),
                ),
                      ],
                    ),
                    _sectionCard(
                      icon: Icons.event_seat_outlined,
                      title: 'Seats & baggage',
                      children: [
                        AdaptiveRow(spacing: AppSpace.sm, children: [
                Expanded(
                  child: TextField(
                      controller: _baggage,
                      decoration: const InputDecoration(
                          labelText: 'Baggage (30kg + 7kg)')),
                ),
                Expanded(
                  child: TextField(
                      controller: _seatsTotal,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Seats total')),
                ),
                Expanded(
                  child: TextField(
                      controller: _seatsAvailable,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Seats available')),
                ),
              ]),
                      ],
                    ),
                    _sectionCard(
                      icon: Icons.payments_outlined,
                      title: 'Price',
                      children: [
                        AdaptiveRow(spacing: AppSpace.sm, children: [
                if (seesCost)
                  Expanded(
                    // The shared money field: "45,000" previews and
                    // saves as 45000. The old plain field fed
                    // `int.tryParse ?? 0` at save — a comma-typed
                    // price published as Rs 0 (audit F-11).
                    child: MoneyField(
                        controller: _cost,
                        label: 'Cost price (internal)',
                        hintText: 'e.g. 45,000'),
                  ),
                Expanded(
                  child: MoneyField(
                      controller: _sell,
                      label: 'Selling price *',
                      hintText: 'e.g. 52,000'),
                ),
                SizedBox(
                  width: 90,
                  child: TextField(
                      controller: _currency,
                      decoration: const InputDecoration(
                          labelText: 'Currency')),
                ),
              ]),
                      ],
                    ),
                    _sectionCard(
                      icon: Icons.notes_outlined,
                      title: 'Notes & terms',
                      children: [
                        TextField(
                  controller: _notes,
                  maxLines: 2,
                  decoration:
                      const InputDecoration(labelText: 'Notes')),
              const SizedBox(height: AppSpace.md),
              TextField(
                  controller: _terms,
                  maxLines: 2,
                  decoration: const InputDecoration(
                      labelText: 'Terms & conditions (shown on PDF)')),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            _summaryStrip(),
            // The refusal, pinned above the actions where the
            // operator is already looking. It used to sit at the
            // top of the scrolling form — a failed Save read as a
            // dead button (T-H3).
            if (_error != null) ...[
              const SizedBox(height: AppSpace.sm),
              _errorBanner(),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: _saving
                ? null
                : () => Navigator.maybePop(context),
            child: const Text('Cancel')),
        FilledButton(
          // No busy-disable before: double-tap on "New" duplicated
          // the group ticket (N-3).
          onPressed: _saving
              ? null
              : () async {
            final segments = [
              for (final s in _segments)
                if (s.fromCity.text.trim().isNotEmpty ||
                    s.toCity.text.trim().isNotEmpty)
                  s.toSegment(),
            ];
            if (segments.isEmpty) {
              setState(() =>
                  _error = 'Add at least one flight segment.');
              return;
            }
            // From/To are marked required, but a half-filled
            // segment (From only) used to save as "Lahore > " on
            // the website and the fare-sheet PDF.
            final half = segments.indexWhere(
                (s) => s.fromCity.isEmpty || s.toCity.isEmpty);
            if (half >= 0) {
              setState(() => _error =
                  'Segment ${half + 1}: fill both From and To.');
              return;
            }
            // Every number goes through the one money parser: a
            // comma-typed price saves as its real value, and text
            // that cannot be read blocks the save with the reason
            // named. The old `int.tryParse ?? 0` silently published
            // Rs 0 prices (audit F-11) and flipped a group to
            // soldOut on a seats typo (M-6).
            num? wholeField(TextEditingController c, String label) {
              final p = parseMoneyInput(c.text);
              if (!p.isValid) {
                setState(() => _error = '$label: ${p.error}');
                return null;
              }
              return p.whole ?? 0;
            }

            final seatsAvailable =
                wholeField(_seatsAvailable, 'Seats available');
            if (seatsAvailable == null) return;
            final seatsTotal = wholeField(_seatsTotal, 'Seats total');
            if (seatsTotal == null) return;
            final costPrice = wholeField(_cost, 'Cost price');
            if (costPrice == null) return;
            final sellingPrice = wholeField(_sell, 'Selling price');
            if (sellingPrice == null) return;
            // Selling price is marked required, but an empty field
            // parsed to 0 and published "PKR 0" on the website.
            if (sellingPrice <= 0) {
              setState(() => _error =
                  'Selling price: enter a price above 0.');
              return;
            }
            // More seats available than the group holds saved
            // happily before ("50 of 40" on the fare sheet).
            if (seatsAvailable > seatsTotal) {
              setState(() => _error =
                  'Seats available ($seatsAvailable) cannot be more '
                  'than seats total ($seatsTotal).');
              return;
            }
            // Seats gone → sold out automatically. Seats added back
            // to a group that was sold out at zero → available
            // again. A Sold Out the operator picked by hand (seats
            // still remaining) is respected, not silently flipped
            // back to Available. 'closed' stays manual.
            final wasSoldOutEmpty = widget.existing != null &&
                widget.existing!.status == 'soldOut' &&
                widget.existing!.seatsAvailable <= 0;
            final status = _status == 'closed'
                ? 'closed'
                : seatsAvailable <= 0
                    ? 'soldOut'
                    : (_status == 'soldOut' && wasSoldOutEmpty
                        ? 'available'
                        : _status);
            final ticket = GroupTicket(
              tripType: _tripType,
              segments: segments,
              airline: segments.first.airline,
              cabinClass: _cabin,
              baggage: _baggage.text.trim(),
              seatsTotal: seatsTotal.round(),
              seatsAvailable: seatsAvailable.round(),
              costPrice: costPrice,
              sellingPrice: sellingPrice,
              currency: _currency.text.trim().isEmpty
                  ? 'PKR'
                  : _currency.text.trim(),
              status: status,
              notes: _notes.text.trim(),
              terms: _terms.text.trim(),
              order: widget.existing?.order ?? 0,
              enabled: widget.existing?.enabled ?? true,
              createdAt: widget.existing?.createdAt,
            );
            setState(() {
              _saving = true;
              _error = null;
            });
            final saved = await runGuarded(
                context,
                () => ref.read(adminRepoProvider).saveDoc(
                'groupTickets', widget.existing?.id, ticket.toMap(),
                logAs:
                    'Group ticket ${ticket.routeLabel} saved'),
                success: 'Group ticket saved.');
            if (mounted) setState(() => _saving = false);
            if (saved && context.mounted) {
              // The save landed: clear dirty so the guard does not
              // ask about changes already on the server.
              _baseline = _snapshot();
              _allowPop = true;
              Navigator.pop(context);
            }
          },
          child: Text(_saving ? 'Saving…' : 'Save group ticket'),
        ),
      ],
      ),
    );
  }
}
