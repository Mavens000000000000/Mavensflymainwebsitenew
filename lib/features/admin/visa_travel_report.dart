/// Visa Travel & Return Tracking: every visa posted to an agent's
/// account with its travel dates, the days left until the return as of
/// today, and whether the return has been confirmed.
library;

import 'widgets/admin_responsive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/csv_download_stub.dart'
    if (dart.library.js_interop) '../../core/utils/export/csv_download_web.dart';
import '../../core/utils/export/exporter.dart';
import '../../data/document_vault.dart';
import '../../data/visa_travel.dart';
import 'documents/document_widgets.dart';
import 'travel_dates_editor.dart';
import 'widgets/admin_ui.dart';
import 'widgets/missing_travel_dates_alert.dart';
import 'widgets/print_columns.dart';

Color travelStatusColor(String status) => switch (status) {
      'upcoming' => StatusTone.waiting.color,
      'travelling' => StatusTone.working.color,
      'returningToday' => StatusTone.needsReview.color,
      'overdue' => StatusTone.bad.color,
      'returned' => StatusTone.good.color,
      _ => cc.textTertiary,
    };

class VisaTravelReportScreen extends ConsumerStatefulWidget {
  const VisaTravelReportScreen(
      {super.key, this.onOpenSection, this.canOpenSection});

  /// Whether this login's menu has the screen of that name.
  final bool Function(String label)? canOpenSection;

  /// Opens another section of the console (the visa entry, the agent's
  /// posting); null where the login cannot.
  final void Function(String label)? onOpenSection;

  @override
  ConsumerState<VisaTravelReportScreen> createState() => _State();
}

class _State extends ConsumerState<VisaTravelReportScreen> {
  VisaTravelReport? _report;
  String? _error;
  bool _loading = true;
  String _bucket = 'all';
  String _search = '';
  String? _agent;
  String? _vendor;
  String? _visaType;
  String? _status;
  String? _postedBy;
  int? _maxRemaining;
  DateTimeRange? _departures;
  DateTimeRange? _returns;
  DateTimeRange? _postings;
  final _returnBusy = <String>{};

  VisaTravelApi get _api => ref.read(visaTravelApiProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = await _api.report();
      if (mounted) {
        setState(() {
          _report = r;
          _error = null;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  bool _inRange(String ymd, DateTimeRange? range) {
    if (range == null) return true;
    final d = ymdDate(ymd.length >= 10 ? ymd.substring(0, 10) : '');
    return d != null && !d.isBefore(range.start) && !d.isAfter(range.end);
  }

  /// Everything but the quick filter: the cards count from this.
  List<VisaTraveller> _filtered(List<VisaTraveller> all) {
    final q = _search.trim().toLowerCase();
    return [
      for (final r in all)
        if ((q.isEmpty ||
                r.name.toLowerCase().contains(q) ||
                r.passportNumber.toLowerCase().contains(q) ||
                r.agentName.toLowerCase().contains(q) ||
                r.vendorName.toLowerCase().contains(q) ||
                r.ref.toLowerCase().contains(q) ||
                r.invoice.toLowerCase().contains(q)) &&
            (_agent == null || r.agentName == _agent) &&
            (_vendor == null || r.vendorName == _vendor) &&
            (_visaType == null || r.visaType == _visaType) &&
            (_status == null || r.status == _status) &&
            (_postedBy == null || r.postedBy == _postedBy) &&
            (_maxRemaining == null ||
                (r.remainingDays != null &&
                    !r.returned &&
                    r.remainingDays! <= _maxRemaining!)) &&
            _inRange(r.departure, _departures) &&
            _inRange(r.returnDate, _returns) &&
            _inRange(r.postedYmd, _postings))
          r,
    ];
  }

  String _filtersInWords() {
    String range(DateTimeRange r) =>
        '${travelDate(ymdOf(r.start))} to ${travelDate(ymdOf(r.end))}';
    final parts = [
      if (_bucket != 'all') kTravelBuckets[_bucket] ?? _bucket,
      if (_search.trim().isNotEmpty) 'search "${_search.trim()}"',
      if (_agent != null) 'agent $_agent',
      if (_vendor != null) 'vendor $_vendor',
      if (_visaType != null) 'visa type $_visaType',
      if (_status != null) 'status $_status',
      if (_postedBy != null) 'posted by $_postedBy',
      if (_maxRemaining != null) 'at most $_maxRemaining days remaining',
      if (_departures != null) 'departure ${range(_departures!)}',
      if (_returns != null) 'return ${range(_returns!)}',
      if (_postings != null) 'posted ${range(_postings!)}',
    ];
    return parts.isEmpty ? 'All records' : parts.join('; ');
  }

  // Posting Date is the first date column (owner, 26 Dec), then the
  // travel dates in sequence.
  static const _headers = [
    'S.No', 'Posting Date', 'Departure', 'Return', 'Passenger',
    'Passport No.', 'Visa Type', 'Agent', 'Vendor',
    'Planned Stay', 'Days Remaining', 'Travel Status',
    'Posting Reference', 'Posted By',
  ];

  List<List<String>> _table(List<VisaTraveller> rows) => [
        for (var i = 0; i < rows.length; i++)
          [
            '${i + 1}', rows[i].postedDay,
            travelDate(rows[i].departure), travelDate(rows[i].returnDate),
            rows[i].name, rows[i].passportNumber, rows[i].visaType,
            rows[i].agentName, rows[i].vendorName,
            rows[i].stayLabel, rows[i].remaining, rows[i].statusLabel,
            rows[i].ref, rows[i].postedBy,
          ],
      ];

  String _summaryLine(List<VisaTraveller> rows) {
    int n(String b) => rows.where((r) => inTravelBucket(r, b)).length;
    return '${rows.length} records · ${n('travelling')} travelling · '
        '${n('overdue')} overdue · ${n('returned')} returned · '
        '${n('missing')} without complete dates';
  }

  Future<void> _export(String kind, List<VisaTraveller> rows) async {
    // Print columns (owner, 26 Dec): tick what shows — agent and
    // vendor included — one selection for print, Excel and
    // CSV, remembered on this computer. Cancel exports nothing.
    // The vendor column carried a longer name until 26 Dec; a saved
    // selection hiding it under that name still hides Vendor.
    final savedHidden = {
      for (final id in loadHiddenPrintColumns('visa-travel-tracking'))
        id == 'vendor-shirka' ? 'vendor' : id,
    }..removeWhere((id) => !printColumnsOf(_headers,
            lockedIds: const {'passenger'})
        .any((c) => c.id == id && !c.locked));
    final hidden = await showPrintColumnsDialog(
      context,
      reportTitle: 'Visa Travel & Return Tracking',
      reportKey: 'visa-travel-tracking',
      headers: _headers,
      lockedIds: const {'passenger'},
      initiallyHidden: savedHidden,
      actionLabel: switch (kind) {
        'xlsx' => 'Export Excel',
        'csv' => 'Export CSV',
        _ => 'Print / PDF',
      },
      outputsNote: 'print, Excel and CSV',
    );
    if (hidden == null || !mounted) return;
    final stamp = DateTime.now().toString().substring(0, 16);
    final shown = _headers.length - hidden.length;
    final note = 'MavensFLY Travel & Tours · generated $stamp · as of '
        '${travelDate(_report!.today)} · filters: ${_filtersInWords()} · '
        '${_summaryLine(rows)}'
        '${hidden.isEmpty ? '' : ' · columns: $shown of ${_headers.length} shown'}';
    final name = 'mavensfly-visa-travel-tracking-${_report!.today}';
    final filtered = filterPrintColumns(_headers, _table(rows), hidden,
        lockedIds: const {'passenger'});
    try {
      if (kind == 'xlsx') {
        await exportSheet(name, filtered.headers, filtered.rows,
            title: 'Visa Travel & Return Tracking — $note',
            chooseColumns: false);
      } else if (kind == 'csv') {
        String cell(String v) => '"${v.replaceAll('"', '""')}"';
        final csv = [
          cell('Visa Travel & Return Tracking — $note'),
          filtered.headers.map(cell).join(','),
          for (final r in filtered.rows) r.map(cell).join(','),
        ].join('\r\n');
        await downloadTextFile('$name.csv', csv, 'text/csv');
      } else {
        await exportPdf(
            'Visa Travel & Return Tracking', filtered.headers, filtered.rows,
            note: note, chooseColumns: false);
      }
    } catch (_) {}
  }

  Future<void> _pickRange(
      DateTimeRange? current, void Function(DateTimeRange?) set) async {
    final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime(2100),
        initialDateRange: current);
    if (picked != null && mounted) setState(() => set(picked));
  }

  void _replace(VisaTraveller row) {
    final r = _report!;
    setState(() => _report = VisaTravelReport(
        rows: [for (final x in r.rows) x.id == row.id ? row : x],
        today: r.today,
        generatedAt: r.generatedAt,
        canEdit: r.canEdit,
        canSeePosting: r.canSeePosting));
  }

  /// Quick return buttons in the Travel Status column (owner, 26 Dec):
  /// "Returned on date" confirms the entered return date in one tap;
  /// "Change date" picks the actual return date first. The row dialog
  /// flow stays exactly as it was.
  bool _canQuickReturn(VisaTraveller r) =>
      _report!.canEdit &&
      r.posted &&
      !r.returned &&
      r.departure.isNotEmpty &&
      r.departure.compareTo(_report!.today) <= 0;

  Future<void> _quickConfirm(VisaTraveller r, String actual) async {
    if (_returnBusy.contains(r.id)) return;
    setState(() => _returnBusy.add(r.id));
    VisaTraveller? next;
    await runGuarded(context, () async {
      next = await _api.confirmReturned(r.id, actual);
    }, success: 'Return confirmed for ${r.name}.');
    if (!mounted) return;
    setState(() => _returnBusy.remove(r.id));
    if (next != null) _replace(next!);
  }

  Future<void> _returnedOnDate(VisaTraveller r) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm passenger returned?'),
        content: Text('${r.name} returned on ${travelDate(r.returnDate)}, '
            'the return date entered in the system.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              key: const ValueKey('travel-quick-confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirm returned')),
        ],
      ),
    );
    if (go == true && mounted) await _quickConfirm(r, r.returnDate);
  }

  Future<void> _returnedChangeDate(VisaTraveller r) async {
    final today = ymdDate(_report!.today) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: today,
      firstDate: ymdDate(r.departure) ?? DateTime(2020),
      lastDate: today,
      helpText: 'Date ${r.name} actually returned',
      confirmText: 'Confirm returned',
    );
    if (picked != null && mounted) await _quickConfirm(r, ymdOf(picked));
  }

  Future<void> _open(VisaTraveller row) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _TravellerDialog(
        row: row,
        report: _report!,
        api: _api,
        onChanged: _replace,
        onOpenSection: widget.onOpenSection,
        canOpenSection: widget.canOpenSection,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    if (report == null) {
      return Center(
          child: _loading
              ? const CircularProgressIndicator()
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_error ?? 'Could not load the report.',
                      style: AppType.body(color: cc.error)),
                  const SizedBox(height: AppSpace.sm),
                  OutlinedButton(
                      onPressed: _load, child: const Text('Try again')),
                ]));
    }
    final base = _filtered(report.rows);
    final rows = [
      for (final r in base)
        if (inTravelBucket(r, _bucket)) r,
    ]..sort(travelRowOrder);
    int count(String b) => base.where((r) => inTravelBucket(r, b)).length;
    List<String> distinct(String Function(VisaTraveller) f) =>
        ({for (final r in report.rows) f(r)}..remove('')).toList()..sort();

    Widget card(String key, String label, {Color? color}) {
      final on = _bucket == key;
      return InkWell(
        key: ValueKey('travel-card-$key'),
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: () => setState(() => _bucket = on ? 'all' : key),
        child: Container(
          width: 148,
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.smd, vertical: AppSpace.sm),
          decoration: BoxDecoration(
            color: cc.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
                color: on ? cc.ink500 : cc.line, width: on ? 1.6 : 1),
          ),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${count(key)}',
                    style: AppType.h2(color: color ?? cc.textPrimary).copyWith(
                        fontSize: 22,
                        height: 1.1,
                        fontFeatures: const [FontFeature.tabularFigures()])),
                const SizedBox(height: 2),
                // "Returning within 7 days" ended in dots in a 148 px
                // card; two lines say it whole.
                Text(label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bodySmall(color: cc.textTertiary)
                        .copyWith(fontSize: 11.5)),
              ]),
        ),
      );
    }

    Widget drop(String label, String? value, List<String> items,
            void Function(String?) set,
            {String Function(String)? show}) =>
        FilterDropdown<String?>(
            label: label,
            value: value,
            items: [null, ...items],
            display: (v) => v == null ? 'All' : (show ?? (x) => x)(v),
            onChanged: (v) => setState(() => set(v)));
    Widget rangeChip(String label, DateTimeRange? r,
            void Function(DateTimeRange?) set) =>
        InputChip(
          avatar: const Icon(Icons.calendar_month_outlined, size: 16),
          label: Text(r == null
              ? label
              : '$label: ${travelDate(ymdOf(r.start))} – '
                  '${travelDate(ymdOf(r.end))}'),
          onPressed: () => _pickRange(r, set),
          onDeleted: r == null ? null : () => setState(() => set(null)),
        );

    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: TablePageColumn(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionToolbar(
          title: 'Visa Travel & Return Tracking',
          subtitle: 'Visas posted to an agent\'s account · as of '
              '${travelDate(report.today)} (Pakistan time)',
          count: rows.length,
          actions: [
            IconButton(
                tooltip: 'Refresh',
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh, size: 18)),
            OutlinedButton.icon(
                key: const ValueKey('travel-xlsx'),
                onPressed: () => _export('xlsx', rows),
                icon: const Icon(Icons.grid_on, size: 16),
                label: const Text('Excel')),
            OutlinedButton.icon(
                key: const ValueKey('travel-csv'),
                onPressed: () => _export('csv', rows),
                icon: const Icon(Icons.table_rows_outlined, size: 16),
                label: const Text('CSV')),
            OutlinedButton.icon(
                key: const ValueKey('travel-pdf'),
                onPressed: () => _export('pdf', rows),
                icon: const Icon(Icons.print_outlined, size: 16),
                label: const Text('PDF / Print')),
          ],
        ),
        if (count('missing') > 0) ...[
          const SizedBox(height: AppSpace.smd),
          MissingTravelDatesBanner(
            key: const ValueKey('travel-missing-dates-alert'),
            count: count('missing'),
            message: 'posted visa${count('missing') == 1 ? '' : 's'} '
                '${count('missing') == 1 ? 'has' : 'have'} NO TRAVEL '
                'DATES — open the row and add the travelling dates.',
            actionLabel: 'See Missing Travel Dates',
            onAction: () => setState(() => _bucket = 'missing'),
          ),
        ],
        const SizedBox(height: AppSpace.smd),
        Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
          card('total', 'Total visa travellers'),
          card('upcoming', 'Upcoming departures',
              color: travelStatusColor('upcoming')),
          card('travelling', 'Currently travelling',
              color: travelStatusColor('travelling')),
          card('within7', 'Returning within 7 days'),
          card('within15', 'Returning within 15 days'),
          card('within30', 'Returning within 30 days'),
          card('overdue', 'Return overdue', color: travelStatusColor('overdue')),
          card('returned', 'Returned', color: travelStatusColor('returned')),
        ]),
        const SizedBox(height: AppSpace.smd),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in kTravelBuckets.entries)
            ChoiceChip(
              key: ValueKey('travel-quick-${e.key}'),
              label: Text(e.value),
              selected: _bucket == e.key,
              onSelected: (_) => setState(() => _bucket = e.key),
            ),
        ]),
        const SizedBox(height: AppSpace.smd),
        Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ToolbarSearch(
                  hint: 'Passenger, passport, agent, vendor or posting ref…',
                  width: 290,
                  onChanged: (v) => setState(() => _search = v)),
              drop('Agent', _agent, distinct((r) => r.agentName),
                  (v) => _agent = v),
              drop('Vendor', _vendor,
                  distinct((r) => r.vendorName), (v) => _vendor = v),
              drop('Visa type', _visaType, distinct((r) => r.visaType),
                  (v) => _visaType = v),
              drop(
                  'Status',
                  _status,
                  const [
                    'upcoming', 'travelling', 'returningToday', 'overdue',
                    'returned', 'incomplete', 'none', 'reversed',
                  ],
                  (v) => _status = v,
                  show: (s) => const {
                        'upcoming': 'Upcoming',
                        'travelling': 'Travel Started',
                        'returningToday': 'Returning Today',
                        'overdue': 'Return Overdue',
                        'returned': 'Returned',
                        'incomplete': 'Dates Incomplete',
                        'none': 'No Travel Dates',
                        'reversed': 'Posting Reversed',
                      }[s]!),
              drop('Posted by', _postedBy, distinct((r) => r.postedBy),
                  (v) => _postedBy = v),
              FilterDropdown<int?>(
                  label: 'Remaining',
                  value: _maxRemaining,
                  items: const [null, 0, 3, 7, 15, 30, 60],
                  display: (v) => v == null
                      ? 'Any'
                      : v == 0
                          ? 'Today or overdue'
                          : '≤ $v days',
                  onChanged: (v) => setState(() => _maxRemaining = v)),
              rangeChip('Departure dates', _departures, (r) => _departures = r),
              rangeChip('Return dates', _returns, (r) => _returns = r),
              rangeChip('Posting dates', _postings, (r) => _postings = r),
            ]),
        const SizedBox(height: AppSpace.smd),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
                color: cc.surface,
                border: Border.all(color: cc.line),
                borderRadius: BorderRadius.circular(AppRadius.md)),
            child: rows.isEmpty
                ? Center(
                    child: Text(
                        report.rows.isEmpty
                            ? 'No visa has been posted to an agent\'s '
                                'account yet.'
                            : 'No traveller matches these filters.',
                        style: AppType.body(color: cc.textTertiary)))
                : _Table(
                        rows: rows,
                        onOpen: _open,
                        canQuickReturn: _canQuickReturn,
                        busyIds: _returnBusy,
                        today: report.today,
                        onReturnedOnDate: _returnedOnDate,
                        onChangeDate: _returnedChangeDate),
          ),
        ),
      ]),
    );
  }
}

class _Table extends StatelessWidget {
  const _Table(
      {required this.rows,
      required this.onOpen,
      required this.canQuickReturn,
      required this.busyIds,
      required this.today,
      required this.onReturnedOnDate,
      required this.onChangeDate});
  final List<VisaTraveller> rows;
  final void Function(VisaTraveller) onOpen;
  final bool Function(VisaTraveller) canQuickReturn;
  final Set<String> busyIds;
  final String today;
  final void Function(VisaTraveller) onReturnedOnDate;
  final void Function(VisaTraveller) onChangeDate;

  static const _w = <double>[
    44, 104, 104, 104, 180, 112, 100, 170, 170, 86, 136, 272, 118, 120
  ];

  @override
  Widget build(BuildContext context) {
    final width = _w.fold<double>(0, (a, b) => a + b) + 24 + 5;
    Widget cell(int i, Widget child) => SizedBox(
        width: _w[i],
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: child));
    Widget text(int i, String v, {bool strong = false, Color? color}) => cell(
        i,
        Text(v.isEmpty ? '—' : v,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.body(color: color ?? cc.textPrimary).copyWith(
                fontSize: 12.5,
                fontWeight: strong ? FontWeight.w700 : FontWeight.w400)));
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: width < box.maxWidth ? box.maxWidth : width,
          child: Column(children: [
            Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                  color: cc.mist,
                  border: Border(bottom: BorderSide(color: cc.line))),
              child: Row(children: [
                for (var i = 0; i < _State._headers.length; i++)
                  cell(
                      i,
                      Text(_State._headers[i].toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.bodySmall(color: cc.textSecondary)
                              .copyWith(
                                  fontSize: 10.5,
                                  letterSpacing: 0.5,
                                  fontWeight: FontWeight.w700))),
              ]),
            ),
            Expanded(
              // Built as it scrolls: thousands of travellers cost a
              // screenful of rows.
              child: ListView.builder(
                itemCount: rows.length,
                itemExtent: 62,
                itemBuilder: (context, i) {
                  final r = rows[i];
                  return InkWell(
                    key: ValueKey('travel-row-${r.id}'),
                    onTap: () => onOpen(r),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                          border: Border(
                              left: BorderSide(
                                  color: inTravelBucket(r, 'missing')
                                      ? cc.error
                                      : Colors.transparent,
                                  width: 5),
                              bottom: BorderSide(
                                  color: cc.line.withValues(alpha: .6)))),
                      child: Row(children: [
                        text(0, '${i + 1}', color: cc.textTertiary),
                        text(1, r.postedDay),
                        text(2, travelDate(r.departure)),
                        text(3, travelDate(r.returnDate)),
                        text(4, r.name, strong: true),
                        text(5, r.passportNumber),
                        text(6, r.visaType),
                        text(7, r.agentName),
                        text(8, r.vendorName),
                        text(9, r.stayLabel),
                        text(10, r.remaining,
                            strong: true,
                            color: r.status == 'overdue'
                                ? cc.error
                                : cc.textPrimary),
                        cell(
                            11,
                            Align(
                                alignment: Alignment.centerLeft,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    if (inTravelBucket(r, 'missing'))
                                      MissingTravelDatesBadge(
                                          key: ValueKey(
                                              'travel-no-dates-${r.id}'),
                                          incomplete:
                                              r.status == 'incomplete')
                                    else
                                      StatusPill(r.statusLabel,
                                          travelStatusColor(r.status)),
                                    if (canQuickReturn(r)) ...[
                                      const SizedBox(height: 4),
                                      Row(children: [
                                        Flexible(
                                            child: _QuickReturnButton(
                                          key: ValueKey(
                                              'travel-returned-on-date-${r.id}'),
                                          label: 'Returned on date',
                                          icon: Icons.flight_land,
                                          // A future entered date cannot
                                          // be confirmed as returned yet;
                                          // "Change date" covers an
                                          // early return.
                                          onPressed: busyIds.contains(r.id) ||
                                                  r.returnDate.isEmpty ||
                                                  r.returnDate
                                                          .compareTo(today) >
                                                      0
                                              ? null
                                              : () => onReturnedOnDate(r),
                                        )),
                                        const SizedBox(width: 6),
                                        Flexible(
                                            child: _QuickReturnButton(
                                          key: ValueKey(
                                              'travel-return-change-date-${r.id}'),
                                          label: 'Change date',
                                          icon: Icons.edit_calendar_outlined,
                                          onPressed: busyIds.contains(r.id)
                                              ? null
                                              : () => onChangeDate(r),
                                        )),
                                      ]),
                                    ],
                                  ],
                                ))),
                        text(12, r.ref),
                        text(13, r.postedBy),
                      ]),
                    ),
                  );
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The two small quick-return buttons under the status pill.
class _QuickReturnButton extends StatelessWidget {
  const _QuickReturnButton(
      {super.key,
      required this.label,
      required this.icon,
      required this.onPressed});
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 24,
        child: OutlinedButton.icon(
          onPressed: onPressed,
          icon: Icon(icon, size: 13),
          label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle:
                const TextStyle(
                fontFamily: 'Inter',
                fontSize: 11,
                fontWeight: FontWeight.w600),
          ),
        ),
      );
}

class _TravellerDialog extends StatefulWidget {
  const _TravellerDialog({
    required this.row,
    required this.report,
    required this.api,
    required this.onChanged,
    this.onOpenSection,
    this.canOpenSection,
  });
  final VisaTraveller row;
  final VisaTravelReport report;
  final VisaTravelApi api;
  final void Function(VisaTraveller) onChanged;
  final void Function(String label)? onOpenSection;
  final bool Function(String label)? canOpenSection;

  @override
  State<_TravellerDialog> createState() => _TravellerDialogState();
}

class _TravellerDialogState extends State<_TravellerDialog> {
  late VisaTraveller _row = widget.row;
  bool _editing = false;
  bool _busy = false;
  late String _departure = _row.departure;
  late String _return = _row.returnDate;

  Future<void> _run(Future<VisaTraveller> Function() op, String done) async {
    setState(() => _busy = true);
    VisaTraveller? next;
    final ok = await runGuarded(context, () async => next = await op(),
        success: done);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok && next != null) {
        _row = next!;
        _editing = false;
        _departure = _row.departure;
        _return = _row.returnDate;
      }
    });
    if (ok && next != null) widget.onChanged(next!);
  }

  Future<void> _confirmReturned() async {
    final today = ymdDate(widget.report.today) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: today,
      firstDate: ymdDate(_row.departure) ?? DateTime(2020),
      lastDate: today,
      helpText: 'Date the passenger actually returned',
      confirmText: 'Confirm returned',
    );
    if (picked == null || !mounted) return;
    await _run(() => widget.api.confirmReturned(_row.id, ymdOf(picked)),
        'Return confirmed.');
  }

  Future<void> _undoReturned() async {
    final reason = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Correct the confirmed return?'),
        content: SingleChildScrollView(child: SizedBox(
          width: dialogWidth(context, 420),
          child: TextField(
            key: const ValueKey('travel-undo-reason'),
            controller: reason,
            autofocus: true,
            decoration: const InputDecoration(
                labelText: 'Why is the confirmation wrong',
                helperText: 'The earlier confirmation stays in the history.'),
          ),
        )),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Withdraw confirmation')),
        ],
      ),
    );
    if (go != true || !mounted) return;
    await _run(() => widget.api.undoReturned(_row.id, reason.text.trim()),
        'Confirmation withdrawn.');
  }

  bool _opens(String label) => widget.canOpenSection?.call(label) ?? true;

  /// Accounts and the CEO post in the Posting Center, a desk in Import &
  /// Posting: the first of the two that this menu has.
  String? get _visaScreen => const ['Posting Center', 'Import & Posting']
      .where(_opens)
      .firstOrNull;

  void _go(String label) {
    Navigator.pop(context);
    widget.onOpenSection?.call(label);
  }

  @override
  Widget build(BuildContext context) {
    final r = _row;
    final canEdit = widget.report.canEdit;
    final wrong = TravelDatesEditor.problem(_departure, _return);
    final canReturn = canEdit && r.posted && !r.returned && !_editing;
    // Nobody comes back before he has left.
    final left = r.departure.isEmpty ||
        r.departure.compareTo(widget.report.today) <= 0;
    final links = widget.onOpenSection != null;
    final visaScreen = _visaScreen;
    final toPosting = links && widget.report.canSeePosting;
    // What a grey button below is waiting for.
    final why = [
      if (canReturn && !left)
        'The return can be confirmed from ${travelDate(r.departure)}, the '
            'day of departure.',
      if (links && visaScreen == null)
        'The visa entry opens in the Posting Center, which is not in your '
            'menu.',
      if (toPosting && !_opens('Statements'))
        'The agent\'s account opens in Statements, which is not in your '
            'menu.',
    ];
    String when(String iso) => iso.length < 16
        ? ''
        : '${travelDate(iso.substring(0, 10))} '
            '${DateTime.tryParse(iso)?.toLocal().toString().substring(11, 16) ?? ''}';
    return AlertDialog(
      title: Row(children: [
        Expanded(child: Text(r.name.isEmpty ? 'Passenger' : r.name)),
        StatusPill(r.statusLabel, travelStatusColor(r.status)),
      ]),
      content: SizedBox(
        width: dialogWidth(context, 620),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              DetailRow('Passport number', r.passportNumber),
              DetailRow('Agent', r.agentName),
              if (r.vendorName.isNotEmpty)
                DetailRow('Vendor', r.vendorName),
              DetailRow('Nationality', r.nationality),
              DetailRow('Passport expiry', r.passportExpiry),
              DetailRow('Visa type',
                  [r.visaType, r.country].where((v) => v.isNotEmpty).join(' · ')),
              if (r.applicationDate.isNotEmpty)
                DetailRow('Application date', r.applicationDate),
              if (r.visaNumber.isNotEmpty)
                DetailRow('Visa number', r.visaNumber),
              if (r.issueDate.isNotEmpty)
                DetailRow('Visa issue date', r.issueDate),
              if (r.visaExpiry.isNotEmpty)
                DetailRow('Visa expiry', r.visaExpiry),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: DocumentsButton(
                      link: DocLink('passenger', r.id,
                          '${r.name} · ${r.passportNumber}'),
                      category: 'visa',
                      title: 'Visa & passport files · ${r.name}',
                      partyId: r.agentId,
                      partyName: r.agentName),
                ),
              ),
              DetailRow('Posting reference',
                  [r.ref, r.invoice].where((v) => v.isNotEmpty).join(' · ')),
              DetailRow('Posting date', r.postedDay),
              DetailRow('Posted by', r.postedBy),
              if (!r.posted)
                DetailRow('Posting reversed',
                    r.reversedReason.isEmpty ? 'Yes' : r.reversedReason),
              const Divider(height: AppSpace.lg * 1.5),
              if (_editing) ...[
                TravelDatesEditor(
                  departure: _departure,
                  returnDate: _return,
                  onChanged: (d, x) => setState(() {
                    _departure = d;
                    _return = x;
                  }),
                ),
                const SizedBox(height: AppSpace.sm),
                Row(children: [
                  FilledButton(
                    key: const ValueKey('travel-save'),
                    onPressed: _busy || wrong != null
                        ? null
                        : () => _run(
                            () => widget.api.setDates(r.id,
                                departure: _departure, returnDate: _return),
                            'Travel dates saved.'),
                    child: Text(_busy ? 'Saving…' : 'Save travel dates'),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                _editing = false;
                                _departure = r.departure;
                                _return = r.returnDate;
                              }),
                      child: const Text('Cancel')),
                ]),
              ] else ...[
                DetailRow('Departure date',
                    r.departure.isEmpty ? 'Not set' : travelDate(r.departure)),
                DetailRow('Return date',
                    r.returnDate.isEmpty ? 'Not set' : travelDate(r.returnDate)),
                DetailRow('Total planned stay',
                    r.stayLabel.isEmpty ? 'Not counted' : r.stayLabel),
                DetailRow('Days remaining',
                    r.remaining.isEmpty ? '—' : r.remaining),
                if (r.returned) ...[
                  DetailRow('Actually returned', travelDate(r.returnedActual)),
                  DetailRow('Confirmed',
                      '${when(r.returnedAt)} by ${r.returnedBy}'),
                ],
                DetailRow(
                    'Last updated',
                    r.updatedAt.isEmpty
                        ? ''
                        : '${when(r.updatedAt)} by ${r.updatedBy}'),
              ],
              const SizedBox(height: AppSpace.sm),
              Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
                if (canEdit && !_editing)
                  OutlinedButton.icon(
                    key: const ValueKey('travel-edit'),
                    icon: const Icon(Icons.edit_calendar_outlined, size: 16),
                    label: Text(r.departure.isEmpty && r.returnDate.isEmpty
                        ? 'Add Travel Dates'
                        : 'Edit Travel Dates'),
                    onPressed: _busy ? null : () => setState(() => _editing = true),
                  ),
                if (canReturn)
                  FilledButton.icon(
                    key: const ValueKey('travel-returned'),
                    icon: const Icon(Icons.flight_land, size: 16),
                    label: const Text('Confirm Passenger Returned'),
                    onPressed: _busy || !left ? null : _confirmReturned,
                  ),
                if (canEdit && r.returned)
                  OutlinedButton.icon(
                    key: const ValueKey('travel-undo'),
                    icon: const Icon(Icons.undo, size: 16),
                    label: const Text('Correct Confirmed Return'),
                    onPressed: _busy ? null : _undoReturned,
                  ),
                if (links)
                  OutlinedButton.icon(
                    key: const ValueKey('travel-visa-entry'),
                    icon: const Icon(Icons.badge_outlined, size: 16),
                    label: const Text('View Visa Entry'),
                    onPressed:
                        visaScreen == null ? null : () => _go(visaScreen),
                  ),
                if (toPosting)
                  OutlinedButton.icon(
                    key: const ValueKey('travel-agent-posting'),
                    icon: const Icon(Icons.receipt_long_outlined, size: 16),
                    label: const Text('View Agent Account Posting'),
                    onPressed:
                        _opens('Statements') ? () => _go('Statements') : null,
                  ),
              ]),
              for (final w in why)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(w,
                      style: AppType.bodySmall(color: cc.textSecondary)),
                ),
              const Divider(height: AppSpace.lg * 1.5),
              Text('ACTIVITY HISTORY',
                  style: AppType.eyebrow(color: cc.textTertiary)),
              const SizedBox(height: AppSpace.xs),
              if (r.history.isEmpty)
                Text('No travel information has been recorded yet.',
                    style: AppType.bodySmall(color: cc.textTertiary)),
              for (final h in r.history.reversed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text('${when(h.at)} · ${h.by} — ${h.text}',
                      style: AppType.bodySmall()),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }
}
