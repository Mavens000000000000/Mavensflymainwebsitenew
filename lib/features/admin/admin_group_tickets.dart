/// Group Tickets — blocked-seat inventory management.
///
/// One-way / return / multi-city fares with per-segment detail, seat
/// counts, cost vs selling price (cost visible to accounts/super only),
/// Excel import/export with a sample template, and a branded fare-sheet
/// PDF per ticket.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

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
import 'widgets/admin_ui.dart';

final _money = NumberFormat('#,##0');

Color _ticketStatusColor(String s) => switch (s) {
      'filling' => StatusTone.waiting,
      'soldOut' => StatusTone.bad,
      'closed' => StatusTone.idle,
      _ => StatusTone.good,
    }
        .color;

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
            me.department == Department.accounts);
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
          tickets = tickets
              .where((t) =>
                  t.routeLabel.toLowerCase().contains(q) ||
                  t.headlineAirline.toLowerCase().contains(q))
              .toList(growable: false);
        }
        final seatsLeft =
            all.fold(0, (s, t) => s + (t.enabled ? t.seatsAvailable : 0));
        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionToolbar(
                title: 'Group Tickets',
                subtitle:
                    'Blocked-seat inventory — one-way, return and '
                    'multi-city groups.',
                count: tickets.length,
                actions: [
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
                  FilledButton.icon(
                    onPressed: () => _edit(context, null),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('New Group Ticket'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              Wrap(
                spacing: AppSpace.sm + 4,
                runSpacing: AppSpace.sm + 4,
                children: [
                  StatCard(
                      label: 'Active groups',
                      value:
                          '${all.where((t) => t.enabled && t.status != 'closed').length}',
                      icon: Icons.airplane_ticket_outlined),
                  StatCard(
                      label: 'Seats available',
                      value: '$seatsLeft',
                      icon: Icons.event_seat_outlined,
                      color: cc.success),
                  StatCard(
                      label: 'Filling fast',
                      value:
                          '${all.where((t) => t.status == 'filling').length}',
                      icon: Icons.local_fire_department_outlined,
                      color: cc.gold600),
                  StatCard(
                      label: 'Sold out',
                      value:
                          '${all.where((t) => t.status == 'soldOut').length}',
                      icon: Icons.block_outlined,
                      color: cc.error),
                ],
              ),
              const SizedBox(height: AppSpace.md),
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
                  FilterDropdown<String?>(
                    label: 'Status',
                    value: _status,
                    items: const [null, ...GroupTicket.statuses],
                    display: (s) =>
                        s == null ? 'All' : GroupTicket.statusLabel(s),
                    onChanged: (v) => setState(() => _status = v),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              if (tickets.isEmpty)
                SizedBox(
                  height: 300,
                  child: EmptyState(
                    icon: Icons.airplane_ticket_outlined,
                    title: 'No group tickets yet',
                    message:
                        'Add your blocked-seat groups manually or '
                        'import a full inventory from Excel.',
                    action: FilledButton.icon(
                      onPressed: () => _edit(context, null),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add first group'),
                    ),
                  ),
                )
              else
                for (final t in tickets)
                  Padding(
                    padding:
                        const EdgeInsets.only(bottom: AppSpace.sm),
                    child: _ticketTile(t, seesCost),
                  ),
            ],
          ),
        );
      },
    );
  }

  Widget _ticketTile(GroupTicket t, bool seesCost) {
    final repo = ref.read(adminRepoProvider);
    return AdminPanel(
      child: ListTile(
        onTap: () => _edit(context, t),
        contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md, vertical: 4),
        leading: Container(
          width: 42,
          height: 42,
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
        title: Row(children: [
          Flexible(
            child: Text('${t.headlineAirline} · ${t.routeLabel}',
                overflow: TextOverflow.ellipsis,
                style: AppType.h3().copyWith(fontSize: 15)),
          ),
          const SizedBox(width: 8),
          StatusPill(GroupTicket.statusLabel(t.status),
              _ticketStatusColor(t.status)),
          const SizedBox(width: 6),
          StatusPill(t.tripType.label, cc.textTertiary),
          if (!t.enabled) ...[
            const SizedBox(width: 6),
            StatusPill('hidden', cc.error),
          ],
        ]),
        subtitle: Text(
          [
            if (t.departDate.isNotEmpty) 'Departs ${t.departDate}',
            if (t.returnDate.isNotEmpty) 'Returns ${t.returnDate}',
            t.cabinClass,
            if (t.baggage.isNotEmpty) t.baggage,
            '${t.seatsAvailable}/${t.seatsTotal} seats',
          ].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppType.bodySmall(),
        ),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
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
          IconButton(
            tooltip: 'Fare sheet PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
            onPressed: () => printGroupTicketPdf(t),
          ),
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
            onPressed: () => repo.saveDoc(
                'groupTickets', t.id, {'enabled': !t.enabled},
                logAs:
                    'Group ${t.routeLabel} ${t.enabled ? 'hidden' : 'published'}'),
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
        ]),
      ),
    );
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
    return exportPdf('Group Tickets Inventory', headers, [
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
    ]);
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
                seatsAvailable: (r['Seats available'] ?? '').isEmpty
                    ? seatsTotal
                    : num('Seats available'),
                costPrice: num('Cost price'),
                sellingPrice: num('Selling price'),
                currency: (r['Currency'] ?? '').isEmpty
                    ? 'PKR'
                    : r['Currency']!,
                status: GroupTicket.statuses
                        .contains((r['Status'] ?? '').trim())
                    ? r['Status']!.trim()
                    : 'available',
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

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(staffSelfProvider).value;
    final seesCost = me != null &&
        (me.department == Department.superAdmin ||
            me.department == Department.accounts);
    return AlertDialog(
      title: Text(widget.existing == null
          ? 'New Group Ticket'
          : 'Edit Group Ticket'),
      content: SizedBox(
        width: dialogWidth(context, 680),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: DropdownButtonFormField<TripType>(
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
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: DropdownButtonFormField<String>(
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
                const SizedBox(width: AppSpace.sm),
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
              const SizedBox(height: AppSpace.md),
              Text('FLIGHT SEGMENTS',
                  style: AppType.eyebrow(color: cc.gold600)),
              const SizedBox(height: AppSpace.sm),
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
                          icon: const Icon(Icons.close, size: 15),
                          onPressed: () => setState(() =>
                              _segments.removeAt(i).dispose()),
                        ),
                    ]),
                    Row(children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                            controller: s.airline,
                            decoration: const InputDecoration(
                                labelText: 'Airline', isDense: true)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                            controller: s.flightNo,
                            decoration: const InputDecoration(
                                labelText: 'Flight #', isDense: true)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                            controller: s.fromCity,
                            decoration: const InputDecoration(
                                labelText: 'From *', isDense: true)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                            controller: s.toCity,
                            decoration: const InputDecoration(
                                labelText: 'To *', isDense: true)),
                      ),
                    ]),
                    const SizedBox(height: AppSpace.sm),
                    Row(children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                            controller: s.departDate,
                            decoration: const InputDecoration(
                                labelText: 'Date (15 Sep 2026)',
                                isDense: true)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                            controller: s.departTime,
                            decoration: const InputDecoration(
                                labelText: 'Departs',
                                isDense: true)),
                      ),
                      const SizedBox(width: 8),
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
              const SizedBox(height: AppSpace.sm),
              Row(children: [
                Expanded(
                  child: TextField(
                      controller: _baggage,
                      decoration: const InputDecoration(
                          labelText: 'Baggage (30kg + 7kg)')),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: TextField(
                      controller: _seatsTotal,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Seats total')),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: TextField(
                      controller: _seatsAvailable,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Seats available')),
                ),
              ]),
              const SizedBox(height: AppSpace.md),
              Row(children: [
                if (seesCost) ...[
                  Expanded(
                    child: TextField(
                        controller: _cost,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Cost price (internal)')),
                  ),
                  const SizedBox(width: AppSpace.sm),
                ],
                Expanded(
                  child: TextField(
                      controller: _sell,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Selling price *')),
                ),
                const SizedBox(width: AppSpace.sm),
                SizedBox(
                  width: 90,
                  child: TextField(
                      controller: _currency,
                      decoration: const InputDecoration(
                          labelText: 'Currency')),
                ),
              ]),
              const SizedBox(height: AppSpace.md),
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
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: () async {
            final segments = [
              for (final s in _segments)
                if (s.fromCity.text.trim().isNotEmpty ||
                    s.toCity.text.trim().isNotEmpty)
                  s.toSegment(),
            ];
            if (segments.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content: Text(
                          'Add at least one flight segment.')));
              return;
            }
            final seatsAvailable =
                int.tryParse(_seatsAvailable.text) ?? 0;
            // Seats gone → sold out automatically; seats added back to
            // a sold-out group → available again. 'closed' stays manual.
            final status = _status == 'closed'
                ? 'closed'
                : seatsAvailable <= 0
                    ? 'soldOut'
                    : (_status == 'soldOut' ? 'available' : _status);
            final ticket = GroupTicket(
              tripType: _tripType,
              segments: segments,
              airline: segments.first.airline,
              cabinClass: _cabin,
              baggage: _baggage.text.trim(),
              seatsTotal: int.tryParse(_seatsTotal.text) ?? 0,
              seatsAvailable: seatsAvailable,
              costPrice: int.tryParse(_cost.text) ?? 0,
              sellingPrice: int.tryParse(_sell.text) ?? 0,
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
            final saved = await runGuarded(
                context,
                () => ref.read(adminRepoProvider).saveDoc(
                'groupTickets', widget.existing?.id, ticket.toMap(),
                logAs:
                    'Group ticket ${ticket.routeLabel} saved'),
                success: 'Group ticket saved.');
            if (saved && context.mounted) Navigator.pop(context);
          },
          child: const Text('Save group ticket'),
        ),
      ],
    );
  }
}
