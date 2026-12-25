/// Agent and customer statements for a selling desk: balance, invoices,
/// receipts and refunds, read-only, with PDF and Excel.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/app_messenger.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/export/pdf_deliver.dart';
import '../../core/utils/export/print_columns.dart';
import '../../core/utils/export/statement_pdf.dart';
import '../../core/utils/format.dart';
import '../../data/agent_statement.dart';
import '../../data/document_email.dart';
import '../../data/models/cms_models.dart' show Department;
import '../../data/models/finance_models.dart';
import '../../data/finance_providers.dart' show docSettingsProvider;
import 'quotation/quotation_pdf_actions.dart' show quotationWhatsAppUrl;
import 'widgets/payment_tags.dart';
import 'widgets/send_email_dialog.dart';
import 'widgets/search_picker.dart';

Future<void> showAgentStatements(BuildContext context) => showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(AppSpace.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980, maxHeight: 860),
          child: const Padding(
            padding: EdgeInsets.all(AppSpace.md),
            child: AgentStatementView(),
          ),
        ),
      ),
    );

/// The words that go with a statement on WhatsApp.
String statementShareText(AgentStatement s, String from, String to) =>
    'Assalam-o-Alaikum ${s.account.name}, your statement of account from '
    'MavensFLY Travel & Tours for $from to $to is attached as a PDF. '
    '${s.balance > 0 ? 'Balance due: ${moneyPkr(s.balance)}.' : s.balance < 0 ? 'Balance in your favour: ${moneyPkr(-s.balance)}.' : 'Nothing is outstanding.'}';

/// A posting department in plain words.
String statementServiceLabel(String id) {
  for (final d in Department.values) {
    if (d.id == id) return d.label;
  }
  return id.isEmpty ? 'General' : id;
}

/// `Rs` on the customer's side: what they owe, or what we owe them.
String balanceWords(num balance) => balance > 0
    ? 'Owes us ${moneyPkr(balance)}'
    : balance < 0
        ? 'We owe ${moneyPkr(-balance)}'
        : 'Nothing outstanding';

/// The service of a line, in words; of a payment for several, each of them.
List<String> _servicesOf(AgentStatementLine l) => [
      for (final v in l.services.isEmpty ? [l.service] : l.services)
        statementServiceLabel(v),
    ];

class AgentStatementView extends ConsumerStatefulWidget {
  const AgentStatementView({super.key});

  @override
  ConsumerState<AgentStatementView> createState() => _State();
}

class _State extends ConsumerState<AgentStatementView> {
  List<StatementAccount>? _accounts;
  StatementAccount? _account;
  AgentStatement? _statement;
  // Default: the last three months. All dates stays one tap away,
  // but opening an old agent no longer pulls (and renders) their
  // whole history at once — that is what blew the stack on
  // 20 Dec (DataTable laid out every detailed row in one pass).
  DateTimeRange? _range = () {
    final now = DateTime.now();
    return DateTimeRange(
        start: DateTime(now.year, now.month - 3, now.day), end: now);
  }();
  int _page = 0;
  int _pageSize = 50;
  String _service = '';
  List<String> _services = const [];
  bool _busy = false;
  String? _error;

  AgentStatementApi get _api => ref.read(agentStatementApiProvider);

  @override
  void initState() {
    super.initState();
    _run(() async => _accounts = await _api.accounts());
  }

  String _d(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _run(Future<void> Function() work) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } on AgentStatementFailure catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'That did not work. Try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _load() => _run(() async {
        _page = 0;
        _statement = null;
        _statement = await _api.statement(_account!.id,
            from: _range == null ? '' : _d(_range!.start),
            to: _range == null ? '' : _d(_range!.end),
            service: _service);
        if (_service.isEmpty) _services = _statement!.services;
      });

  AgentStatement? _pdfCacheFor;
  List<StatementLine>? _pdfCache;
  List<StatementLine> _pdfLines(AgentStatement s) {
    if (identical(_pdfCacheFor, s) && _pdfCache != null) return _pdfCache!;
    final lines = _buildPdfLines(s);
    _pdfCacheFor = s;
    _pdfCache = lines;
    return lines;
  }

  List<StatementLine> _buildPdfLines(AgentStatement s) => [
        for (final l in s.lines)
          StatementLine(
              date: DateTime.parse(l.date),
              voucherLabel: l.type,
              ref: l.ref,
              details: [
                if (l.service.isNotEmpty) statementServiceLabel(l.service),
                ...l.otherDetails,
              ].join('\n'),
              debit: l.debit,
              credit: l.credit,
              balance: l.balance,
              payment: l.parts.isNotEmpty,
              tags: l.parts,
              wholePkr: l.partOf),
      ];

  Party _party(AgentStatement s) => Party(
      id: s.account.id,
      name: s.account.name,
      type: s.account.type,
      phone: s.account.phone,
      email: s.account.email,
      address: s.account.address);

  DateTime _from(AgentStatement s) =>
      _range?.start ??
      (s.lines.isEmpty ? DateTime.now() : DateTime.parse(s.lines.first.date));

  String get _scope =>
      _service.isEmpty ? 'All services' : statementServiceLabel(_service);

  DateTime _to() => _range?.end ?? DateTime.now();

  Future<Uint8List?> _pdfBytes(AgentStatement s,
      {bool askColumns = true}) async {
    final hidden = askColumns
        ? await chooseStatementPrintColumns(context)
        : loadHiddenPrintColumns('party-statement');
    if (hidden == null) return null;
    return buildPartyStatementPdfBytes(
        hiddenColumns: hidden,
        party: _party(s),
        subHead: s.account.subHead,
        from: _from(s),
        to: _to(),
        scopeLabel: _scope,
        opening: s.opening,
        lines: _pdfLines(s),
        aging: s.aging,
        docSettings: ref.read(docSettingsProvider).value,
      );
  }

  /// The statement PDF handed to WhatsApp. Where the browser cannot
  /// share a file, the PDF is saved and the agent's chat opens with the
  /// covering words, for the PDF to be attached there.
  Future<void> _whatsApp(AgentStatement s) => runPdfGuarded(() async {
        final text = statementShareText(s, _d(_from(s)), _d(_to()));
        final title = 'statement-${s.account.name}';
        final bytes = await _pdfBytes(s);
        if (bytes == null) return;
        final result = await sharePdf(bytes, title, text: text);
        if (result != PdfShareResult.unsupported) return;
        await deliverPdf(bytes, title);
        showRootSnack('The statement PDF download has started. Attach it '
            'from your downloads in the WhatsApp chat that is opening.');
        await launchUrl(
            Uri.parse(
                quotationWhatsAppUrl(phone: s.account.phone, text: text)),
            mode: LaunchMode.externalApplication);
      }, label: 'statement PDF');

  @override
  Widget build(BuildContext context) {
    final s = _statement;
    final accounts = _accounts;
    Widget fact(String label, String value, {Color? colour}) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: AppType.bodySmall(color: cc.textSecondary)),
            Text(value,
                style: AppType.body(color: colour ?? cc.textPrimary)
                    .copyWith(fontWeight: FontWeight.w700)),
          ],
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(
              child: Text('Agent and customer statements',
                  style: AppType.h2Page())),
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.maybePop(context),
          ),
        ]),
        Text(
            'Read only, from the posted ledger: invoices, receipts, refunds '
            'and the balance. Costs and profit are not shown here.',
            style: AppType.bodySmall(color: cc.textSecondary)),
        const SizedBox(height: AppSpace.sm),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (accounts != null && accounts.isNotEmpty)
              SizedBox(
                width: 340,
                child: SearchPickerField(
                  key: const ValueKey('statement-account'),
                  label: 'Agent or customer',
                  hint: 'Choose an account',
                  icon: Icons.business_outlined,
                  value: _account?.id ?? '',
                  options: [
                    for (final a in accounts)
                      PickOption(a.id, a.label,
                          subtitle: a.phone,
                          tag: a.type == 'agent' ? 'Travel agent' : 'Customer',
                          search: '${a.name} ${a.email}'),
                  ],
                  onChanged: (id) {
                    final a = accounts.where((x) => x.id == id).firstOrNull;
                    if (a == null) return;
                    _account = a;
                    _service = '';
                    _services = const [];
                    _load();
                  },
                ),
              ),
            if (_account != null)
              OutlinedButton.icon(
                key: const ValueKey('statement-dates'),
                icon: const Icon(Icons.date_range_outlined, size: 16),
                label: Text(_range == null
                    ? 'All dates'
                    : '${_d(_range!.start)} to ${_d(_range!.end)}'),
                onPressed: _busy
                    ? null
                    : () async {
                        final now = DateTime.now();
                        final picked = await showDateRangePicker(
                            context: context,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(now.year + 1),
                            initialDateRange: _range);
                        if (picked == null) return;
                        _range = picked;
                        _load();
                      },
              ),
            if (_account != null && _services.length > 1)
              DropdownButton<String>(
                key: const ValueKey('statement-service'),
                value: _service,
                items: [
                  const DropdownMenuItem(
                      value: '', child: Text('All services')),
                  for (final v in _services)
                    DropdownMenuItem(
                        value: v, child: Text(statementServiceLabel(v))),
                ],
                onChanged: _busy
                    ? null
                    : (v) {
                        _service = v ?? '';
                        _load();
                      },
              ),
            if (_range != null)
              TextButton(
                key: const ValueKey('statement-all-dates'),
                onPressed: _busy
                    ? null
                    : () {
                        _range = null;
                        _load();
                      },
                child: const Text('Show all dates'),
              ),
            if (s != null) ...[
              OutlinedButton.icon(
                key: const ValueKey('statement-preview'),
                icon: const Icon(Icons.visibility_outlined, size: 16),
                label: const Text('Preview'),
                onPressed: () => runPdfGuarded(
                    () async {
                      final bytes = await _pdfBytes(s);
                      if (bytes != null) {
                        await previewPdf(bytes, 'statement-${s.account.name}');
                      }
                    },
                    label: 'statement PDF'),
              ),
              OutlinedButton.icon(
                key: const ValueKey('statement-pdf'),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                label: const Text('PDF'),
                onPressed: () => runPdfGuarded(
                  () async {
                    final hidden =
                        await chooseStatementPrintColumns(context);
                    if (hidden == null) return;
                    await downloadPartyStatementPdf(
                      hiddenColumns: hidden,
                    party: _party(s),
                    from: _from(s),
                    to: _to(),
                    scopeLabel: _scope,
                    opening: s.opening,
                    lines: _pdfLines(s),
                    aging: s.aging,
                    docSettings: ref.read(docSettingsProvider).value,
                    );
                  },
                  label: 'statement PDF',
                ),
              ),
              OutlinedButton.icon(
                key: const ValueKey('statement-email'),
                icon: const Icon(Icons.outgoing_mail, size: 16),
                label: const Text('Email'),
                onPressed: () => showSendDocumentEmail(
                  context,
                  kind: DocEmailKind.accountStatement,
                  number: s.account.name,
                  to: s.account.email,
                  customerName: s.account.name,
                  periodText: '${_d(_from(s))} to ${_d(_to())}',
                  dueText: s.balance > 0 ? moneyPkr(s.balance) : '',
                  fileTitle: 'statement-${s.account.name}',
                  buildPdf: () async =>
                      (await _pdfBytes(s, askColumns: false))!,
                ),
              ),
              OutlinedButton.icon(
                key: const ValueKey('statement-whatsapp'),
                icon: const Icon(Icons.chat_outlined, size: 16),
                label: const Text('WhatsApp'),
                onPressed: () => _whatsApp(s),
              ),
              OutlinedButton.icon(
                key: const ValueKey('statement-excel'),
                icon: const Icon(Icons.grid_on, size: 16),
                label: const Text('Excel'),
                onPressed: () => exportSheet(
                    'statement-${s.account.name}.xlsx',
                    const [
                      'Date', 'Type', 'Reference', 'Service', 'Details',
                      'Charged', 'Received', 'Balance', //
                    ],
                    [
                      ['', 'Opening balance', '', '', '', '', '', '${s.opening}'],
                      for (final l in s.lines)
                        [
                          l.date, l.type, l.ref,
                          _servicesOf(l).join(' · '),
                          l.details.join(' | '), '${l.debit}',
                          '${l.credit}', '${l.balance}', //
                        ],
                      ['', 'Closing balance', '', '', '', '', '', '${s.balance}'],
                    ],
                    title: 'Statement of ${s.account.name}'),
              ),
            ],
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: AppSpace.sm),
          Text(_error!,
              key: const ValueKey('statement-error'),
              style: AppType.bodySmall(color: cc.error)),
        ],
        const SizedBox(height: AppSpace.sm),
        if (_busy) const LinearProgressIndicator(),
        if (accounts != null && accounts.isEmpty)
          Text(
              'No account to show yet. You can open the agents and '
              'customers your department has invoiced, once Accounts has '
              'posted the invoice.',
              key: const ValueKey('statement-none'),
              style: AppType.bodySmall(color: cc.textSecondary)),
        if (s != null && _service.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.xs),
            child: Text(
                'Showing ${statementServiceLabel(_service)} only. The '
                'balance below is for this service; the account\'s opening '
                'balance is left out.',
                key: const ValueKey('statement-service-note'),
                style: AppType.bodySmall(color: cc.textSecondary)),
          ),
        if (s != null) ...[
          Wrap(spacing: AppSpace.xl, runSpacing: AppSpace.sm, children: [
            fact('Balance', balanceWords(s.balance),
                colour: s.balance > 0 ? cc.warning : null),
            fact('Opening balance', moneyPkr(s.opening)),
            fact('Invoiced', moneyPkr(s.invoiced)),
            fact('Received', moneyPkr(s.received)),
            if (s.balance > 0)
              fact(
                  'Older than 30 days',
                  moneyPkr(s.aging.skip(1).fold<num>(0, (a, b) => a + b)),
                  colour: s.aging.skip(1).any((a) => a > 0) ? cc.error : null),
          ]),
          const SizedBox(height: AppSpace.sm),
          Expanded(
            child: s.lines.isEmpty
                ? Text('Nothing was posted for this account in these dates.',
                    style: AppType.bodySmall(color: cc.textSecondary))
                : SingleChildScrollView(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        headingRowHeight: 36,
                        dataRowMinHeight: 34,
                        dataRowMaxHeight: double.infinity,
                        columns: [
                          for (final h in const [
                            'Date', 'Type', 'Reference', 'Service',
                            'Details', 'Charged', 'Received', 'Balance', //
                          ])
                            DataColumn(
                                label: Text(h,
                                    style: AppType.bodySmall(
                                            color: cc.textSecondary)
                                        .copyWith(
                                            fontWeight: FontWeight.w600))),
                        ],
                        rows: [
                          for (final l in s.lines
                              .skip(_page * _pageSize)
                              .take(_pageSize))
                            DataRow(cells: [
                              for (final c in [
                                l.date,
                                l.type,
                                l.ref,
                                _servicesOf(l).join('\n'),
                              ])
                                DataCell(Text(c,
                                    style: AppType.bodySmall(
                                        color: cc.textPrimary))),
                              DataCell(SizedBox(
                                width: 360,
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                      vertical: l.parts.isEmpty ? 0 : 6),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisAlignment:
                                        MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (l.parts.isEmpty ||
                                          l.otherDetails.isNotEmpty)
                                        Text(l.otherDetails.join('\n'),
                                            style: AppType.bodySmall(
                                                color: cc.textSecondary)),
                                      if (l.parts.isNotEmpty) ...[
                                        const SizedBox(height: AppSpace.xs),
                                        PaymentTags(l.parts),
                                      ],
                                      if (l.partOf != 0)
                                        Text(
                                            'Part of a payment of '
                                            '${moneyPkr(l.partOf)}',
                                            style: AppType.bodySmall(
                                                color: cc.textSecondary)),
                                    ],
                                  ),
                                ),
                              )),
                              for (final c in [
                                l.debit == 0 ? '' : moneyPkr(l.debit),
                                l.credit == 0 ? '' : moneyPkr(l.credit),
                                moneyPkr(l.balance),
                              ])
                                DataCell(Text(c,
                                    style: AppType.bodySmall(
                                        color: cc.textPrimary))),
                            ]),
                        ],
                      ),
                    ),
                  ),
          ),
          if (s.lines.length > _pageSize)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.sm),
              child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                Text(
                    'Showing ${_page * _pageSize + 1}–'
                    '${(_page + 1) * _pageSize > s.lines.length ? s.lines.length : (_page + 1) * _pageSize} '
                    'of ${s.lines.length} lines · PDF and Excel carry '
                    'every line',
                    style: AppType.bodySmall(color: cc.textSecondary)),
                const SizedBox(width: 16),
                DropdownButton<int>(
                  key: const ValueKey('statement-page-size'),
                  value: _pageSize,
                  items: [
                    for (final n in const [25, 50, 100, 250])
                      DropdownMenuItem(value: n, child: Text('$n / page')),
                  ],
                  onChanged: (v) => setState(() {
                    _pageSize = v ?? 50;
                    _page = 0;
                  }),
                ),
                IconButton(
                  key: const ValueKey('statement-prev-page'),
                  tooltip: 'Previous page',
                  onPressed: _page == 0
                      ? null
                      : () => setState(() => _page--),
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('Page ${_page + 1} of '
                    '${(s.lines.length / _pageSize).ceil()}'),
                IconButton(
                  key: const ValueKey('statement-next-page'),
                  tooltip: 'Next page',
                  onPressed: (_page + 1) * _pageSize >= s.lines.length
                      ? null
                      : () => setState(() => _page++),
                  icon: const Icon(Icons.chevron_right),
                ),
              ]),
            ),
        ] else
          const Spacer(),
      ],
    );
  }
}
