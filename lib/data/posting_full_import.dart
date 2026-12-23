/// The CEO's Full detail import: one Excel file with a tab for every
/// service and every working filled in. The server checks it, which
/// writes nothing, and one press stores and posts it
/// (`/admin/posting/full-import`, open to the CEO alone).
///
/// The sums, the statuses and the words of a row are the server's own:
/// this file only carries them. Names on the wire: CONTRACT "The CEO's
/// import", 22 Dec.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../core/utils/export/xlsx_read.dart';
import '../core/utils/format.dart' show moneyPkr;
import 'api_base.dart';
import 'hotel_pricing.dart' show HotelRateMode, hotelRateWords;
import 'server_status.dart';
import 'service_posting.dart';

// ── The file ───────────────────────────────────────────────────────────

/// One tab of the chosen file, as it goes to the server.
class FullImportTab {
  const FullImportTab(this.name, this.table, this.rowNumbers,
      {this.hiddenRows = const {}});
  final String name;

  /// The sheet's own numbers of rows that a filter hides in the file.
  /// They are sent like the others, and said on the page.
  final Set<int> hiddenRows;

  /// The headings, then the rows; empty rows are left out.
  final List<List<String>> table;

  /// The number each line of [table] has in the margin of the sheet.
  final List<int> rowNumbers;

  /// The sheet's own number for the server's [line], which counts the
  /// headings as 1.
  int rowOf(int line) =>
      line >= 1 && line <= rowNumbers.length ? rowNumbers[line - 1] : line;
}

/// A file read and ready to be checked.
class FullImportFile {
  const FullImportFile(
      {required this.name,
      required this.size,
      required this.tabs,
      this.hidden = const []});
  final String name;
  final int size;
  final List<FullImportTab> tabs;

  /// Hidden tabs. Whoever looks at the file does not see their rows, so
  /// they are named and not imported.
  final List<String> hidden;

  FullImportTab? tab(String name) =>
      tabs.where((t) => t.name == name).firstOrNull;

  /// Reads a chosen file. Throws [PostingFailure], in plain words, for
  /// anything that is not an Excel workbook with rows in it.
  factory FullImportFile.read(String name, Uint8List bytes) {
    final lower = name.toLowerCase();
    bool starts(List<int> with_) =>
        bytes.length > with_.length &&
        [for (var i = 0; i < with_.length; i++) bytes[i] == with_[i]]
            .every((same) => same);
    if (starts(const [0xD0, 0xCF])) {
      throw const PostingFailure(
          'This file is locked with a password, or it is an old .xls. In '
          'Excel take the password off, or choose Save As and Excel '
          'Workbook (.xlsx), then choose the file again.');
    }
    if (lower.endsWith('.numbers')) {
      throw const PostingFailure(
          'This is a Numbers file. In Numbers choose Export To and Excel, '
          'then choose the .xlsx file.');
    }
    if (!starts(const [0x50, 0x4B])) {
      throw PostingFailure(lower.endsWith('.csv') || lower.endsWith('.txt')
          ? 'A CSV file holds one list only. This import needs the Excel file '
              'with a tab for each service: in Excel choose Save As and Excel '
              'Workbook (.xlsx).'
          : 'This is not an Excel file. Choose an Excel Workbook (.xlsx) with '
              'a tab for each service.');
    }
    final List<XlsxTab> tabs;
    try {
      tabs = readXlsxTabs(bytes);
    } on FormatException {
      throw const PostingFailure(
          'This Excel file could not be read. Save it again as Excel Workbook '
          '(.xlsx), then choose it again.');
    }
    final names = _tabNames([for (final t in tabs) t.name]);
    final file = FullImportFile(name: name, size: bytes.length, tabs: [
      for (var i = 0; i < tabs.length; i++)
        if (!tabs[i].hidden)
          FullImportTab(names[i], tabs[i].rows, tabs[i].rowNumbers,
              hiddenRows: tabs[i].hiddenRows),
    ], hidden: [
      for (var i = 0; i < tabs.length; i++)
        if (tabs[i].hidden) names[i],
    ]);
    if (file.tabs.every((t) => t.table.length < 2)) {
      throw PostingFailure(file.hidden.isEmpty
          ? 'This file has no rows under its headings.'
          : 'This file has no rows to read. A hidden tab is not imported: '
              '${file.hidden.join(', ')}. In Excel unhide it, save the file and '
              'choose it again.');
    }
    return file;
  }
}

/// Numbers names a tab after its sheet and its table, `Hotel - Table 1`:
/// that is the tab Hotel, unless the sheet has more tables than one.
List<String> _tabNames(List<String> names) {
  String sheet(String n) =>
      RegExp(r'^(.+?) ?- ?Table ?\d+$').firstMatch(n)?[1]?.trim() ?? n;
  return [
    for (final n in names)
      names.where((o) => sheet(o) == sheet(n)).length == 1 ? sheet(n) : n,
  ];
}

// ── What is chosen by hand ─────────────────────────────────────────────

/// How one tab is read.
class FullImportSettings {
  const FullImportSettings(
      {this.currency = '',
      this.strictTotals = false,
      this.includeSetAside = false});

  /// For rows that name no currency; '' until it is said.
  final String currency;

  /// A row whose sum differs from the total on the sheet fails, instead
  /// of being priced at the sheet's total.
  final bool strictTotals;

  /// Rows set aside earlier are taken too.
  final bool includeSetAside;

  FullImportSettings copyWith(
          {String? currency, bool? strictTotals, bool? includeSetAside}) =>
      FullImportSettings(
          currency: currency ?? this.currency,
          strictTotals: strictTotals ?? this.strictTotals,
          includeSetAside: includeSetAside ?? this.includeSetAside);

  Map<String, dynamic> toJson() => {
        'currency': currency,
        'strictTotals': strictTotals,
        'includeSetAside': includeSetAside,
      };
}

/// Everything the CEO chose on the check screen.
class FullImportChoices {
  const FullImportChoices(
      {this.agents = const {},
      this.vendors = const {},
      this.tabAgent = const {},
      this.tabVendor = const {},
      this.settings = const {},
      this.roeReasons = const {},
      this.answers = const {}});

  /// The account chosen for a name on the sheet, by the server's key of
  /// that name; '' for "No account".
  final Map<String, String> agents, vendors;

  /// The one account of a tab's rows that name none.
  final Map<String, String> tabAgent, tabVendor;
  final Map<String, FullImportSettings> settings;

  /// Why a changed exchange rate was used, by "SAR|78".
  final Map<String, String> roeReasons;

  /// What was said of the rows that may be a booking which is there already
  /// ([SheetTwin.answer]), by their tab and their line.
  final Map<String, Map<int, String>> answers;

  FullImportSettings of(String tab) =>
      settings[tab] ?? const FullImportSettings();

  bool get isEmpty =>
      agents.isEmpty &&
      vendors.isEmpty &&
      tabAgent.isEmpty &&
      tabVendor.isEmpty &&
      settings.isEmpty &&
      roeReasons.isEmpty &&
      answers.isEmpty;

  /// With [answer] for a row; '' takes back what was said of it.
  FullImportChoices answered(String tab, int line, String answer) {
    final said = {...?answers[tab], line: answer}
      ..removeWhere((_, a) => a.isEmpty);
    return copyWith(answers: {
      for (final e in answers.entries)
        if (e.key != tab) e.key: e.value,
      if (said.isNotEmpty) tab: said,
    });
  }

  FullImportChoices copyWith(
          {Map<String, String>? agents,
          Map<String, String>? vendors,
          Map<String, String>? tabAgent,
          Map<String, String>? tabVendor,
          Map<String, FullImportSettings>? settings,
          Map<String, String>? roeReasons,
          Map<String, Map<int, String>>? answers}) =>
      FullImportChoices(
          agents: agents ?? this.agents,
          vendors: vendors ?? this.vendors,
          tabAgent: tabAgent ?? this.tabAgent,
          tabVendor: tabVendor ?? this.tabVendor,
          settings: settings ?? this.settings,
          roeReasons: roeReasons ?? this.roeReasons,
          answers: answers ?? this.answers);
}

// ── What the server answers ────────────────────────────────────────────

Map<String, dynamic> _map(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : const {};
List<Map<String, dynamic>> _maps(Object? v) => [
      for (final x in v is List ? v : const [])
        if (x is Map) Map<String, dynamic>.from(x),
    ];
List<String> _words(Object? v) => [
      for (final x in v is List ? v : (v == null || '$v'.isEmpty ? const [] : [v]))
        '$x',
    ];
String _s(Object? v) => v == null ? '' : '$v';
num _n(Object? v) => v is num ? v : num.tryParse(_s(v)) ?? 0;
int _count(Object? v) => _n(v).toInt();

/// A sum in another currency with the exchange rate it was turned at.
class FullImportFx {
  const FullImportFx(this.currency, this.amount, this.roe);
  factory FullImportFx.fromJson(Map<String, dynamic> m) =>
      FullImportFx(_s(m['currency']), _n(m['amount']), _n(m['roe']));
  final String currency;
  final num amount, roe;
}

/// One side of a row, worked out by the server.
class FullImportPrice {
  const FullImportPrice(
      {required this.currency,
      this.basis,
      this.rate = 0,
      required this.roe,
      required this.roeSource,
      required this.amountPkr,
      required this.words});
  static FullImportPrice? of(Object? v) => v is! Map
      ? null
      : FullImportPrice(
          currency: _s(v['currency']),
          basis: [
            for (final b in HotelRateMode.values)
              if (b.name == _s(v['basis'])) b,
          ].firstOrNull,
          rate: _n(v['rate']),
          roe: _n(v['roe']),
          roeSource: _s(v['roeSource']),
          amountPkr: _n(v['amountPkr']),
          words: _s(v['words']));
  final String currency;

  /// How a stay is charged; null for a row of another service.
  final HotelRateMode? basis;
  final num rate, roe;

  /// "daily", "standing", "typed", or '' for rupees.
  final String roeSource;
  final num amountPkr;

  /// The whole sum in words, as the invoice line will say it.
  final String words;

  /// What stands on the row: the sum, or the rate alone while a count of
  /// the stay is missing, never a sum that comes to nothing.
  String get shown => amountPkr <= 0
      ? hotelRateWords(basis ?? HotelRateMode.total, rate,
          currency: currency, roe: roe)
      : words.isEmpty
          ? moneyPkr(amountPkr)
          : words;

  /// The key its reason goes by, "SAR|78".
  String get roeKey => PostingWorkings.key(currency, roe);
}

/// A name on the sheet and the account it means.
class FullImportName {
  const FullImportName(
      {required this.sheet,
      required this.key,
      this.tabs = const [],
      this.rows = 0,
      this.id = '',
      this.name = '',
      this.code = '',
      this.how = '',
      this.by = '',
      this.at = ''});
  factory FullImportName.fromJson(Map<String, dynamic> m) => FullImportName(
      sheet: _s(m['sheet']),
      key: _s(m['key'] ?? _s(m['sheet']).trim().toLowerCase()),
      tabs: _words(m['tabs']),
      rows: _count(m['rows']),
      id: _s(m['id']),
      name: _s(m['name']),
      code: _s(m['code']),
      how: _s(m['how']),
      by: _s(m['by']),
      at: _s(m['at']));
  final String sheet, key, id, name, code;
  final List<String> tabs;
  final int rows;

  /// How the account was found: "code", "name", "remembered", "chosen",
  /// "none" (No account was chosen), or '' when nothing matches.
  final String how;

  /// Who made a remembered choice, and the day.
  final String by, at;

  /// Nothing matches this name and nobody chose: it is asked in red.
  bool get open => id.isEmpty && how != 'none';
}

/// A changed exchange rate that needs a reason once, for every row that
/// has none of its own.
class FullImportReason {
  const FullImportReason(
      {required this.key,
      required this.currency,
      required this.roe,
      required this.daily,
      required this.rows,
      required this.reason});
  factory FullImportReason.fromJson(Map<String, dynamic> m) =>
      FullImportReason(
          key: _s(m['key']),
          currency: _s(m['currency']),
          roe: _s(m['roe']),
          daily: _s(m['daily']),
          rows: _count(m['rows']),
          reason: _s(m['reason']));
  final String key, currency, roe, daily, reason;
  final int rows;
}

/// One line of the totals: a service, an agent account or a vendor
/// account, with the money of the rows that will post.
class FullImportTotal {
  const FullImportTotal(
      {required this.id,
      required this.name,
      this.rows = 0,
      this.invoices = 0,
      this.bills = 0,
      this.sellingPkr = 0,
      this.costPkr = 0,
      this.sellingFx = const [],
      this.costFx = const []});
  factory FullImportTotal.fromJson(Map<String, dynamic> m) => FullImportTotal(
      id: _s(m['service'] ?? m['id']),
      name: _s(m['label'] ?? m['name']),
      rows: _count(m['rows']),
      invoices: _count(m['invoices']),
      bills: _count(m['bills']),
      sellingPkr: _n(m['sellingPkr']),
      costPkr: _n(m['costPkr']),
      sellingFx: [for (final x in _maps(m['sellingFx'])) FullImportFx.fromJson(x)],
      costFx: [for (final x in _maps(m['costFx'])) FullImportFx.fromJson(x)]);
  final String id, name;
  final int rows, invoices, bills;
  final num sellingPkr, costPkr;
  final List<FullImportFx> sellingFx, costFx;
}

/// Why rows are left out, counted. Of those the server holds back, [asked]
/// wait for nothing but an answer ([FullImportRow.asks]), [held] for more.
class FullImportLeft {
  const FullImportLeft(
      {this.rows = 0,
      this.error = 0,
      this.held = 0,
      this.asked = 0,
      this.noAccount = 0,
      this.setAside = 0,
      this.posted = 0,
      this.twice = 0});
  factory FullImportLeft.fromJson(Map<String, dynamic> m, {int asked = 0}) =>
      FullImportLeft(
          rows: _count(m['rows']),
          error: _count(m['error']),
          held: _count(m['held']) - asked,
          asked: asked,
          noAccount: _count(m['noAccount']),
          setAside: _count(m['setAside']),
          posted: _count(m['posted']),
          twice: _count(m['twice']));
  final int rows, error, held, asked, noAccount, setAside, posted, twice;

  /// "1 with an error, 1 already posted, 12 without an account"
  String get words => [
        if (error > 0) '$error with an error',
        if (held > 0) '$held held back',
        if (asked > 0) '$asked to be answered',
        if (posted > 0) '$posted already posted',
        if (noAccount > 0) '$noAccount without an account',
        if (setAside > 0) '$setAside set aside earlier',
        if (twice > 0) '$twice in the file twice',
      ].join(', ');
}

/// Where a row stands. In the order the screen lists them.
enum FullImportStatus {
  error('Error', 'with an error'),
  noAccount('Account missing', 'without an account'),
  held('Held back', 'held back'),
  ready('Ready', 'ready'),
  twice('Twice in the file', 'in the file twice'),
  setAside('Set aside', 'set aside earlier'),
  posted('Already posted', 'already posted');

  const FullImportStatus(this.label, this.counted);
  final String label;

  /// After a number: "12 without an account".
  final String counted;

  /// A status this console does not know holds nothing up and is not
  /// called ready.
  static FullImportStatus of(String s) =>
      values.where((v) => v.name == s).firstOrNull ?? held;

  /// Something to do before it can post.
  bool get open => this == error || this == noAccount || this == held;
}

class FullImportRow {
  const FullImportRow(
      {required this.line,
      required this.id,
      required this.status,
      this.why = const [],
      this.notes = const [],
      this.fields = const {},
      this.agentSheet = '',
      this.agentId = '',
      this.agentName = '',
      this.vendorSheet = '',
      this.vendorId = '',
      this.vendorName = '',
      this.selling,
      this.cost,
      this.completes = '',
      this.invoice = '',
      this.like});
  factory FullImportRow.fromJson(Map<String, dynamic> m) => FullImportRow(
      line: _count(m['line']),
      id: _s(m['id']),
      status: FullImportStatus.of(_s(m['status'])),
      why: _words(m['why']),
      notes: _words(m['notes']),
      fields: _map(m['fields']),
      agentSheet: _s(m['agentSheet']),
      agentId: _s(m['agentId']),
      agentName: _s(m['agentName']),
      vendorSheet: _s(m['vendorSheet']),
      vendorId: _s(m['vendorId']),
      vendorName: _s(m['vendorName']),
      selling: FullImportPrice.of(m['selling']),
      cost: FullImportPrice.of(m['cost']),
      completes: _s(m['completes']),
      invoice: _s(m['invoice']),
      like: SheetTwin.fromJson(m['like']));

  /// Counted from the headings, which are 1; [FullImportTab.rowOf] says
  /// which row of the sheet that is.
  final int line;
  final String id, invoice, completes;
  final FullImportStatus status;

  /// Why it is not posted, and what is worth knowing about one that is.
  final List<String> why, notes;
  final Map<String, dynamic> fields;
  final String agentSheet, agentId, agentName;
  final String vendorSheet, vendorId, vendorName;
  final FullImportPrice? selling, cost;

  /// The booking that is there already and that this row may be, with what
  /// was said about it. The server asks as it does about a sheet of the
  /// team; null when there is no question.
  final SheetTwin? like;

  /// Only a person can say whether it is that one, and nobody did.
  bool get asks => like?.answer == '';

  String text(String key) => _s(fields[key]).trim();
  String get name => text('name');
}

/// The columns a service shows, first the traveller's name.
typedef FullImportColumn = ({String key, String label, String type});

/// One tab as the server read it.
class FullImportSheet {
  const FullImportSheet(
      {required this.tab,
      required this.service,
      this.currency = '',
      this.currencyAsk = false,
      this.columns = const [],
      this.rows = const []});
  factory FullImportSheet.fromJson(Map<String, dynamic> m) => FullImportSheet(
      tab: _s(m['tab']),
      service: _s(m['service']),
      currency: _s(m['currency']),
      currencyAsk: m['currencyAsk'] == true,
      columns: [
        for (final c in _maps(m['columns']))
          (key: _s(c['key']), label: _s(c['label']), type: _s(c['type'])),
      ],
      rows: [for (final r in _maps(m['rows'])) FullImportRow.fromJson(r)]);
  final String tab, service;

  /// The currency of the rows that name none; [currencyAsk]: none is
  /// named and the figures look like riyals or dollars.
  final String currency;
  final bool currencyAsk;
  final List<FullImportColumn> columns;
  final List<FullImportRow> rows;

  int count(FullImportStatus s) => rows.where((r) => r.status == s).length;
}

/// The whole answer of a check. Nothing was written for it.
class FullImportCheck {
  const FullImportCheck(
      {required this.digest,
      this.read = const [],
      this.skipped = const [],
      this.unread = const [],
      this.notes = const [],
      this.agents = const [],
      this.vendors = const [],
      this.reasons = const [],
      this.rows = 0,
      this.invoices = 0,
      this.bills = 0,
      this.sellingPkr = 0,
      this.costPkr = 0,
      this.byService = const [],
      this.byAgent = const [],
      this.byVendor = const [],
      this.left = const FullImportLeft(),
      this.sheets = const []});
  factory FullImportCheck.fromJson(Map<String, dynamic> m) {
    final file = _map(m['file']);
    final t = _map(m['totals']);
    List<FullImportTotal> totals(String key) =>
        [for (final x in _maps(t[key])) FullImportTotal.fromJson(x)];
    final sheets = [
      for (final x in _maps(m['tabs'])) FullImportSheet.fromJson(x),
    ];
    return FullImportCheck(
        digest: _s(m['digest']),
        read: [
          for (final x in _maps(file['read']))
            (tab: _s(x['tab']), service: _s(x['service']), rows: _count(x['rows'])),
        ],
        skipped: [
          for (final x in _maps(file['skipped']))
            (tab: _s(x['tab']), why: _s(x['why'])),
        ],
        unread: [
          for (final x in _maps(file['unread']))
            (tab: _s(x['tab']), column: _s(x['column']), hint: _s(x['hint'])),
        ],
        notes: [
          for (final x in _maps(file['notes']))
            (tab: _s(x['tab']), text: _s(x['text'])),
        ],
        agents: _names(m['agents']),
        vendors: _names(m['vendors']),
        reasons: [
          for (final x in _maps(m['reasons'])) FullImportReason.fromJson(x),
        ],
        rows: _count(t['rows']),
        invoices: _count(t['invoices']),
        bills: _count(t['bills']),
        sellingPkr: _n(t['sellingPkr']),
        costPkr: _n(t['costPkr']),
        byService: totals('services'),
        byAgent: totals('agents'),
        byVendor: totals('vendors'),
        left: FullImportLeft.fromJson(_map(t['left']),
            asked: sheets
                .expand((s) => s.rows)
                .where((r) => r.asks && r.status == FullImportStatus.held)
                .length),
        sheets: sheets);
  }

  /// Rows without a name are asked for tab by tab, never as a name ''.
  static List<FullImportName> _names(Object? v) => [
        for (final x in _maps(v)) FullImportName.fromJson(x),
      ].where((n) => n.key.isNotEmpty).toList();

  /// What the CEO saw: it goes back with the press, and the server posts
  /// only when it still comes to the same.
  final String digest;
  final List<({String tab, String service, int rows})> read;
  final List<({String tab, String why})> skipped;
  final List<({String tab, String column, String hint})> unread;
  final List<({String tab, String text})> notes;
  final List<FullImportName> agents, vendors;
  final List<FullImportReason> reasons;

  /// The rows that will post, and their money.
  final int rows, invoices, bills;
  final num sellingPkr, costPkr;
  final List<FullImportTotal> byService, byAgent, byVendor;
  final FullImportLeft left;
  final List<FullImportSheet> sheets;

  Iterable<FullImportRow> get ready => sheets
      .expand((s) => s.rows)
      .where((r) => r.status == FullImportStatus.ready);
}

/// An invoice the press raised.
class FullImportPosting {
  const FullImportPosting(
      {required this.ref,
      required this.invoice,
      required this.agent,
      required this.service,
      required this.label,
      required this.rows,
      required this.totalPkr,
      required this.bills,
      required this.costPkr});
  factory FullImportPosting.fromJson(Map<String, dynamic> m) =>
      FullImportPosting(
          ref: _s(m['ref']),
          invoice: _s(m['invoice']),
          agent: _s(m['agent']),
          service: _s(m['service']),
          label: _s(m['label']),
          rows: _count(m['rows']),
          totalPkr: _n(m['totalPkr']),
          bills: _count(m['bills']),
          costPkr: _n(m['costPkr']));
  final String ref, invoice, agent, service, label;
  final int rows, bills;
  final num totalPkr, costPkr;
}

/// What one press did.
class FullImportDone {
  const FullImportDone(
      {required this.posted,
      required this.batch,
      this.imported = 0,
      this.completed = 0,
      this.postings = const [],
      this.left = const [],
      this.failed = const []});
  factory FullImportDone.fromJson(Map<String, dynamic> m) => FullImportDone(
      posted: _s(m['mode']) == 'post',
      batch: _s(m['batch']),
      imported: _count(m['imported']),
      completed: _count(m['completed']),
      postings: [
        for (final x in _maps(m['postings'])) FullImportPosting.fromJson(x),
      ],
      left: [
        for (final x in _maps(m['left']))
          (
            tab: _s(x['tab']),
            line: _count(x['line']),
            name: _s(x['name']),
            status: FullImportStatus.of(_s(x['status'])),
            why: _words(x['why']).join(' '),
          ),
      ],
      failed: [
        for (final x in _maps(m['failed']))
          (
            service: _s(x['service']),
            agent: _s(x['agent']),
            rows: _count(x['rows']),
            reason: _s(x['reason']),
          ),
      ]);

  /// Posted, not only stored for the team.
  final bool posted;
  final String batch;

  /// New rows stored, and rows of the team's import completed.
  final int imported, completed;
  final List<FullImportPosting> postings;
  final List<
      ({
        String tab,
        int line,
        String name,
        FullImportStatus status,
        String why
      })> left;
  final List<({String service, String agent, int rows, String reason})> failed;
}

/// Something changed between the check and the press: nothing was posted,
/// and [check] is how it stands now.
class FullImportChanged implements Exception {
  const FullImportChanged(this.message, this.check);
  final String message;
  final FullImportCheck check;
  @override
  String toString() => message;
}

/// The import broke off halfway and the server says so itself: nothing was
/// posted, and some of the rows are stored by now.
class FullImportStopped extends PostingFailure {
  const FullImportStopped(super.message);
}

/// One tab of the template: its name, the headings and an example row.
typedef FullImportTemplateTab = ({
  String name,
  String service,
  List<List<String>> table
});

// ── The api ────────────────────────────────────────────────────────────

abstract class FullImportApi {
  Future<List<FullImportTemplateTab>> template();

  /// Works everything out and writes nothing.
  Future<FullImportCheck> check(FullImportFile file, FullImportChoices choices);

  /// Stores the rows and, with [post], posts what is ready. [digest] is
  /// the one of the check the CEO saw. Throws [FullImportChanged] when it
  /// would no longer come to the same, [FullImportStopped] when it broke off
  /// before anything was posted, and a [PostingFailure] that is `unanswered`
  /// when it may have been done all the same.
  Future<FullImportDone> run(FullImportFile file, FullImportChoices choices,
      {required bool post, required String digest});
}

class HttpFullImportApi implements FullImportApi {
  const HttpFullImportApi();
  static const _path = '/admin/posting/full-import';

  Future<({int status, Map<String, dynamic> map})> _send(String path,
      {Object? body, required Duration wait}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const PostingFailure('Sign in again.');
    final uri = Uri.parse('$kApiBase$path');
    http.Response r;
    try {
      final token = await user.getIdToken() ?? '';
      r = await (body == null
              ? http.get(uri, headers: {'Authorization': 'Bearer $token'})
              : http.post(uri,
                  headers: {
                    'Content-Type': 'application/json',
                    'Authorization': 'Bearer $token',
                  },
                  body: json.encode(body)))
          .timeout(wait);
    } catch (_) {
      noteServerUnreachable();
      throw const PostingFailure(
          'Could not reach the server. Check your connection and try again.',
          unanswered: true);
    }
    noteGatewayStatus(r.statusCode);
    try {
      return (status: r.statusCode, map: _map(json.decode(r.body)));
    } catch (_) {
      return (status: r.statusCode, map: const <String, dynamic>{});
    }
  }

  @override
  Future<List<FullImportTemplateTab>> template() async {
    final r = await _send('$_path/template', wait: const Duration(seconds: 60));
    if (r.status != 200) throw fullImportRefusal(r.status, r.map);
    return templateTabs(r.map);
  }

  @override
  Future<FullImportCheck> check(
      FullImportFile file, FullImportChoices choices) async {
    final r = await _send(_path,
        body: fullImportBody('check', file, choices),
        // A big file is worked out against every stored row.
        wait: const Duration(seconds: 120));
    if (r.status != 200 || r.map['ok'] != true) {
      throw fullImportRefusal(r.status, r.map);
    }
    return FullImportCheck.fromJson(r.map);
  }

  @override
  Future<FullImportDone> run(FullImportFile file, FullImportChoices choices,
      {required bool post, required String digest}) async {
    final r = await _send(_path,
        body: fullImportBody(post ? 'post' : 'import', file, choices,
            digest: digest),
        wait: const Duration(minutes: 5));
    if (r.status == 200 && r.map['ok'] == true) {
      return FullImportDone.fromJson(r.map);
    }
    throw fullImportRefusal(r.status, r.map, wrote: true);
  }
}

/// The request, as the contract words it.
Map<String, dynamic> fullImportBody(
        String mode, FullImportFile file, FullImportChoices choices,
        {String digest = ''}) =>
    {
      'mode': mode,
      'source': file.name,
      'size': file.size,
      'tabs': [
        for (final t in file.tabs) {'name': t.name, 'table': t.table},
      ],
      'settings': {
        for (final t in file.tabs) t.name: choices.of(t.name).toJson(),
      },
      'agents': choices.agents,
      'vendors': choices.vendors,
      'tabAgent': {
        for (final t in file.tabs) t.name: choices.tabAgent[t.name] ?? '',
      },
      'tabVendor': {
        for (final t in file.tabs) t.name: choices.tabVendor[t.name] ?? '',
      },
      'roeReasons': choices.roeReasons,
      if (choices.answers.isNotEmpty)
        'answers': {
          for (final t in choices.answers.entries)
            t.key: {for (final a in t.value.entries) '${a.key}': a.value},
        },
      'digest': digest,
    };

/// What a refusal means, in words. [wrote]: the request was one that
/// writes, so a server that broke off may have done a part of it.
Exception fullImportRefusal(int status, Map<String, dynamic> map,
    {bool wrote = false}) {
  final said = _s(map['error']);
  if (status == 409 && map['check'] is Map) {
    return FullImportChanged(
        said.isEmpty ? 'Something changed since the check. Look again.' : said,
        FullImportCheck.fromJson(_map(map['check'])));
  }
  // A fault nobody foresaw is sent with its cause, in words for no clerk.
  // Without one these are the import's own words for where it stopped.
  if (wrote && status == 500 && said.isNotEmpty && !map.containsKey('cause')) {
    return FullImportStopped(said);
  }
  return PostingFailure(
      switch (status) {
        401 => 'Sign in again.',
        403 when said.isNotEmpty && said != 'not authorised' => said,
        403 => 'Only the CEO can use the Full detail import.',
        404 => 'This needs the latest server. Ask for the API to be deployed.',
        413 => 'The file is too large. Split it and import each part.',
        400 || 409 when said.isNotEmpty => said,
        _ => 'That did not work. Try again.',
      },
      unanswered: wrote && status >= 500);
}

List<FullImportTemplateTab> templateTabs(Map<String, dynamic> map) => [
      for (final t in _maps(map['tabs']))
        (
          name: _s(t['name']),
          service: _s(t['service']),
          table: [
            for (final r in t['table'] is List ? t['table'] as List : const [])
              [for (final c in r is List ? r : const []) _s(c)],
          ],
        ),
    ];

final fullImportApiProvider =
    Provider<FullImportApi>((ref) => const HttpFullImportApi());

/// Adds an agent, vendor or customer without leaving the check.
final fullImportAddPartyProvider =
    Provider<PostingPartyCreator>((ref) => createPostingParty);
