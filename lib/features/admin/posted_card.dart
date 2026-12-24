/// The card after a posting (owner, 23 Dec: "after posting anything in the
/// Posting Center, why does no card show, so that we can go back, edit?").
///
/// The window that posted closes and this card stands on the page until it is
/// closed: what was posted, its number, day, account, party, amount and
/// reference, whether it waits for approval, and the ways on: back and forward
/// through what this login posted in this sitting, the entry itself, its
/// correction, its paper, the next one like it. The journal shows the same
/// card in the window it was written in.
///
/// The card speaks from the ledger as it stands, not from the form: an entry
/// that was corrected, voided or approved meanwhile says so.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/app_messenger.dart' show MessagesOnTop;
import '../../core/utils/export/invoice_pdf.dart';
import '../../core/utils/export/pdf_deliver.dart' show runPdfGuarded;
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/fx_api.dart' show fxRateText;
import '../../data/invoice_payment.dart'
    show amountInCurrency, referenceInNotes;
import '../../data/ledger_entry.dart'
    show EntryWords, correctedBy, correctionDocId;
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import '../../data/payment_rows.dart' show LedgerRow;
import '../../data/repositories.dart' show paymentSettingsProvider;
import 'admin_finance.dart' show printVoucherEntry, showVoucherDetail;
import 'admin_invoices.dart';
import 'admin_providers.dart';
import 'combined_receipt_dialog.dart'
    show combinedReceiptDoc, showCombinedReceipt;
import 'invoice_posting_queue.dart' show canPostLedger;
import 'payment_entry.dart'
    show editPaymentEntry, printPaymentEntry, showPaymentEntry;
import 'widgets/admin_ui.dart' show rs;
import 'widgets/console_components.dart' show StatusChip;

/// What was posted: how the card calls it, and the next one like it.
enum PostedKind {
  receipt('Payment received', 'Add another payment'),
  vendorPayment('Vendor paid', 'Add another payment'),
  bill('Vendor bill posted', 'Add another bill'),
  expense('Expense posted', 'Add another expense'),
  transfer('Transfer posted', 'Add another transfer'),
  creditNote('Credit note posted', 'Add another credit note'),
  debitNote('Debit note posted', 'Add another debit note'),
  journal('Journal posted', 'Add another voucher'),
  sale('Sale posted', 'Add another sale'),
  invoice('Invoice posted', 'Add another invoice');

  const PostedKind(this.title, this.another);
  final String title, another;

  /// The kind of a voucher of the one voucher window.
  static PostedKind ofVoucher(VoucherType type) => switch (type) {
    VoucherType.receipt => receipt,
    VoucherType.payment => vendorPayment,
    VoucherType.bill => bill,
    VoucherType.expense => expense,
    VoucherType.transfer => transfer,
    VoucherType.sale => sale,
    VoucherType.journal => journal,
  };
}

/// One thing posted in this sitting.
@immutable
class PostedEntry {
  const PostedEntry({
    required this.kind,
    required this.number,
    required this.by,
    this.posted = true,
    this.rows = const [],
    this.receipts = const [],
    this.invoice,
    this.names = const {},
    this.clearingId = '',
    this.currency = 'PKR',
    this.narration = '',
    this.says = const [],
    this.warns = const [],
    this.saysKey,
    this.again,
    this.another = '',
  });

  final PostedKind kind;

  /// The number it is known by: what the clerk writes on the paper.
  final String number;

  /// The login that posted it. Nobody else finds it in his sitting.
  final String by;

  /// False for an invoice that was saved while the ledger refused it: why is
  /// in [warns].
  final bool posted;

  /// Its ledger rows as they were written. The card looks each one up in the
  /// ledger, by its id, else by its number, and shows it as it stands there.
  final List<FinTxn> rows;

  /// The receipts of a payment received, one for each part of it.
  final List<InvoiceDoc> receipts;

  /// The invoice that was posted.
  final InvoiceDoc? invoice;

  /// Accounts and people by id, as the form knew them: one made on the form
  /// is named before the lists have it.
  final Map<String, String> names;

  /// A journal only: the account each of its rows goes against, the currency
  /// it was written in and its narration.
  final String clearingId, currency, narration;

  /// What else there is to know, and what did not go through beside it.
  final List<String> says, warns;

  /// The name [says] had before there was a card.
  final Key? saysKey;

  /// Opens the window for the next one like it; null when there is none.
  final void Function(BuildContext context)? again;

  /// What the button for [again] says when that is not [kind]'s own words.
  final String another;

  /// The same with one more sentence, or as it is when that is empty.
  PostedEntry saying(String words) => _with(says: [...says, words], words);

  /// The same with one more thing that did not go through.
  PostedEntry warning(String words) => _with(warns: [...warns, words], words);

  PostedEntry _with(String words, {List<String>? says, List<String>? warns}) =>
      words.isEmpty
      ? this
      : PostedEntry(
          kind: kind,
          number: number,
          by: by,
          posted: posted,
          rows: rows,
          receipts: receipts,
          invoice: invoice,
          names: names,
          clearingId: clearingId,
          currency: currency,
          narration: narration,
          says: says ?? this.says,
          warns: warns ?? this.warns,
          saysKey: saysKey,
          again: again,
          another: another,
        );
}

/// A payment received, for the card: the [receipts] its posting answered, and
/// what the ledger took for each. [from] is the account that paid.
PostedEntry postedPayment(
  List<InvoiceDoc> receipts, {
  required String number,
  required String by,
  required bool approved,
  required String accountId,
  required ({String id, String name}) from,
  String accountName = '',
  List<String> says = const [],
  List<String> warns = const [],
  Key? saysKey,
}) => PostedEntry(
  kind: PostedKind.receipt,
  number: number,
  by: by,
  receipts: receipts,
  names: {
    if (from.id.isNotEmpty) from.id: from.name,
    if (accountName.isNotEmpty) accountId: accountName,
  },
  rows: [
    for (final r in receipts)
      FinTxn(
        voucher: VoucherType.receipt,
        date: r.paidAt ?? r.createdAt ?? DateTime.now(),
        debitAccountId: accountId,
        creditAccountId: kAccountsReceivableId,
        amountPkr: r.paidPkr,
        partyId: from.id,
        refNo: r.number,
        currency: r.currency,
        fxRate: r.isForeign ? r.fxRateValue : 1,
        amountFx: r.isForeign ? r.totalFx : 0,
        approved: approved,
      ),
  ],
  says: says,
  warns: warns,
  saysKey: saysKey,
  again: (context) => showCombinedReceipt(context),
);

/// What was posted since the console was opened, oldest first. It is kept in
/// memory only and is gone with the page.
final postedSittingProvider =
    NotifierProvider<PostedSitting, List<PostedEntry>>(PostedSitting.new);

class PostedSitting extends Notifier<List<PostedEntry>> {
  @override
  List<PostedEntry> build() => const [];

  /// What the lists have shown of it, by [seenInBooks]: an entry that was
  /// there and is not any more was deleted; one they never had is on its way.
  final seen = <String>{};

  /// Adds [entry] as the newest. A number that is there already (a second try
  /// that found its entry in the ledger) keeps its place.
  void add(PostedEntry entry) {
    final at = state.indexWhere(
      (e) => e.number == entry.number && e.by == entry.by,
    );
    state = at < 0 ? [...state, entry] : ([...state]..[at] = entry);
  }
}

/// What [login] posted, of a whole [sitting].
List<PostedEntry> postedBy(Iterable<PostedEntry> sitting, String login) => [
  for (final e in sitting)
    if (e.by == login) e,
];

/// One part of an entry: an invoice a payment went on, a bill it settled. One
/// that was deleted since is [voided] and has no row any more.
typedef PostedPart = ({String label, String amount, bool voided, FinTxn? row});

/// What the card shows of one entry, worked out from the books.
@immutable
class PostedView {
  const PostedView({
    required this.title,
    this.number = '',
    this.rows = const [],
    this.amount = '',
    this.sentence = '',
    this.replaces = '',
    this.asPosted = true,
    this.facts = const [],
    this.partsTitle = '',
    this.parts = const [],
    this.lines = const [],
    this.waits = '',
    this.voided = false,
    this.deleted = false,
    this.posted = true,
    this.receipts = const [],
  });

  /// `Payment received`, `Rs 200,000`, and the rest of the sentence.
  final String title, amount, sentence;

  /// The number the lists have it under now: a corrected amount stands under
  /// a number of its own.
  final String number;

  /// Its entries as they stand in the ledger, a corrected one in the place of
  /// the one it replaced.
  final List<FinTxn> rows;

  /// Which entry it was corrected from, and that this one is void; '' for one
  /// that never was.
  final String replaces;

  /// Whether it stands with the money it was posted with. What was said of it
  /// then ([PostedEntry.says]: `SAR 200 is still owed`) holds only so long.
  final bool asPosted;

  /// `Number`, `Day`, `Into`, `Reference`…, each with its value.
  final List<(String, String)> facts;
  final String partsTitle;
  final List<PostedPart> parts;

  /// The debit and credit lines of a journal, in words.
  final List<String> lines;

  /// What is said of an entry that waits for approval; '' when it counts.
  final String waits;

  /// Nothing of it counts any more.
  final bool voided;

  /// It is [voided] because nothing of it is in the books any more: there is
  /// nothing to open, to correct, to print or to send.
  final bool deleted;

  /// See [PostedEntry.posted].
  final bool posted;

  /// The receipts that stand, for the paper of the whole payment.
  final List<InvoiceDoc> receipts;
}

final _day = DateFormat('d MMM yyyy');
final _money = MoneyFormat();
const _notInTheBooks = 'It is not in the books any more.';

/// A part of a voucher's words: `via Cash`, `Ref: LESCO-11`.
String _partOf(String description, String mark) {
  for (final p in description.split(' · ')) {
    if (p.startsWith(mark)) return p.substring(mark.length).trim();
  }
  return '';
}

/// A voucher's words without how it was paid and its reference.
String _detailsOf(String description) => [
  for (final p in description.split(' · '))
    if (!p.startsWith('via ') && !p.startsWith('Ref: ')) p,
].join(' · ');

final _noteReason = RegExp(
  r'^(?:AUTO · )?(?:Credit|Debit) note \S+ — .*?: (.*?)(?: · Ref: .*)?$',
);
final _against = RegExp(r'^.* against (.+)$');

/// Whether [t] of the ledger is [row] as it was written: by its id, else by
/// its number. The shares of one vendor payment carry the same number, each on
/// its own bill.
bool _isRow(FinTxn t, FinTxn row) => row.id.isNotEmpty
    ? t.id == row.id
    : t.refNo == row.refNo &&
          t.voucher == row.voucher &&
          t.billId == row.billId;

/// [t] as it stands now. A corrected amount (Release 3) voids an entry and
/// posts its copy under a number of its own: the copy is the entry then. What
/// it took the place of is added to [replaced], the oldest first.
FinTxn _standing(FinTxn t, Iterable<FinTxn> ledger, List<FinTxn> replaced) {
  final by = correctedBy(t);
  if (by == null) return t;
  final copy = ledger
      .where((x) => x.id == correctionDocId(t.id) || x.refNo == by)
      .firstOrNull;
  if (copy == null || replaced.any((x) => x.id == copy.id)) return t;
  return _standing(copy, ledger, replaced..add(t));
}

String _rowKey(FinTxn row) => row.id.isNotEmpty
    ? row.id
    : '${row.voucher.name} ${row.refNo} ${row.billId}';
String _paperKey(InvoiceDoc d) => '${d.kind} ${d.number}';

/// The entries of [sitting] and its invoices that [ledger] and [papers] have,
/// for [PostedSitting.seen]. What is [known] is not looked for again.
Iterable<String> seenInBooks(
  Iterable<PostedEntry> sitting,
  Set<String> known, {
  Iterable<FinTxn> ledger = const [],
  Iterable<InvoiceDoc> papers = const [],
}) => [
  for (final e in sitting) ...[
    for (final row in e.rows)
      if (!known.contains(_rowKey(row)) && ledger.any((t) => _isRow(t, row)))
        _rowKey(row),
    if (e.invoice case final d?)
      if (!known.contains(_paperKey(d)) &&
          papers.any((p) => _paperKey(p) == _paperKey(d)))
        _paperKey(d),
  ],
];

/// What the card says of [e]. [ledger] and [papers] are the books as the
/// screens have them; what they do not have yet is told as it was written, and
/// what they have had ([seen]) and do not have any more is deleted.
PostedView postedView(
  PostedEntry e, {
  Iterable<FinTxn> ledger = const [],
  Iterable<InvoiceDoc> papers = const [],
  Map<String, FinAccount> accounts = const {},
  Map<String, Party> parties = const {},
  Set<String> seen = const {},
}) {
  bool gone(FinTxn row) =>
      seen.contains(_rowKey(row)) &&
      ledger.isNotEmpty &&
      !ledger.any((t) => _isRow(t, row));
  // The list of papers holds the newest ones: one that is older than all of
  // them left it for that alone.
  bool paperGone(InvoiceDoc d) =>
      seen.contains(_paperKey(d)) &&
      !papers.any((p) => _paperKey(p) == _paperKey(d)) &&
      papers.any(
        (p) => !(p.createdAt ?? DateTime(2000)).isAfter(
          d.createdAt ?? DateTime(2000),
        ),
      );
  final replaced = <FinTxn>[];
  FinTxn now(FinTxn row) => _standing(
    ledger.where((t) => _isRow(t, row)).firstOrNull ??
        (gone(row)
            ? FinTxn.fromMap(row.id, {...row.toMap(), 'voided': true})
            : row),
    ledger,
    replaced,
  );
  InvoiceDoc paper(InvoiceDoc d) =>
      papers
          .where((p) => p.kind == d.kind && p.number == d.number)
          .firstOrNull ??
      d;
  String account(String id) => accounts[id]?.name ?? e.names[id] ?? id;
  String person(String? id) {
    final p = parties[id];
    if (p == null) return e.names[id] ?? '';
    return p.code.isEmpty ? p.name : '${p.name} · ${p.code}';
  }

  final rows = [for (final r in e.rows) now(r)];
  final live = [
    for (final r in rows)
      if (!r.voided) r,
  ];
  final voided = rows.isNotEmpty && live.isEmpty;
  final deleted = voided && e.rows.every(gone);
  final waits = live.any((r) => !r.approved);

  if (e.kind == PostedKind.journal) {
    // Each line is one row against the clearing account: the total is one
    // side of the entry.
    final debits = rows.where((r) => r.debitAccountId != e.clearingId);
    final foreign = e.currency != 'PKR';
    final total = foreign
        ? '${e.currency} ${_money.format(debits.fold<num>(0, (s, r) => s + r.amountFx))}'
        : 'PKR ${_money.format(debits.fold<num>(0, (s, r) => s + r.amountPkr))}';
    bool changed(int i, FinTxn r) => r.description != e.rows[i].description;
    String line(int i, FinTxn r) {
      final debit = r.debitAccountId != e.clearingId;
      final id = debit ? r.debitAccountId : r.creditAccountId;
      final where =
          parties[r.partyId]?.name ??
          e.names[r.partyId] ??
          accounts[id]?.name ??
          e.names[id] ??
          id;
      final money = foreign
          ? '${e.currency} ${_money.format(r.amountFx)} = '
                'PKR ${_money.format(r.amountPkr)}'
          : r.currency == 'PKR'
          ? 'PKR ${_money.format(r.amountPkr)}'
          : 'PKR ${_money.format(r.amountPkr)} = ${r.currency} '
                '${_money.format(r.amountFx)} at ROE ${fxRateText(r.fxRate)}';
      // A line whose narration was changed since says its own words.
      final own = r.description.split(' — (compound ').first.trim();
      return '${debit ? 'Dr' : 'Cr'} $where — $money'
          '${changed(i, r) && own.isNotEmpty ? '\n$own' : ''}';
    }

    return PostedView(
      title:
          'Journal ${e.number} ${deleted
              ? 'deleted'
              : voided
              ? 'voided'
              : 'posted'}',
      number: e.number,
      rows: rows,
      sentence: deleted
          ? _notInTheBooks
          : '${rows.length} lines · $total balanced',
      facts: [
        if (rows.isNotEmpty) ('Day', _day.format(rows.first.date)),
        if (e.narration.isNotEmpty &&
            !rows.indexed.every((r) => changed(r.$1, r.$2)))
          ('Narration', e.narration),
      ],
      lines: [for (final (i, r) in rows.indexed) line(i, r)],
      waits: waits
          ? 'Waiting for approval. It counts in balances and statements '
                'once an approver confirms it.'
          : '',
      voided: voided,
      deleted: deleted,
    );
  }

  if (e.invoice case final posted?) {
    final d = paper(posted);
    final deleted = paperGone(posted);
    final costs = rows.where((r) => r.voucher != VoucherType.sale);
    return PostedView(
      title: deleted
          ? 'Deleted'
          : d.status == 'cancelled'
          ? 'Invoice cancelled'
          : e.posted
          ? e.kind.title
          : 'Invoice saved, not posted',
      number: d.number,
      rows: rows,
      amount: d.isForeign
          ? '${d.currency} ${_money.format(d.totalFx)}'
          : rs(d.totalPkr),
      sentence: deleted
          ? _notInTheBooks
          : '${d.isForeign ? '= ${rs(d.totalPkr)} at ${d.fxRate}, ' : ''}'
                'on the account of ${d.customerName}',
      facts: [
        ('Number', d.number),
        ('Day', _day.format(d.createdAt ?? DateTime.now())),
        (d.isB2b ? 'Agent' : 'Customer', d.customerName),
        if (d.bookingNumber.isNotEmpty) ('Booking', d.bookingNumber),
        ('Service', serviceCategoryLabel(d.dept)),
        if (!deleted) ...[
          if (d.paidPkr > 0) ('Received', rs(d.paidPkr)),
          ('Still owed', rs(d.balancePkr)),
        ],
      ],
      partsTitle: costs.isEmpty ? '' : 'What it costs us',
      parts: [
        for (final r in costs)
          (
            label: '${person(r.partyId)} · ${r.refNo}',
            amount: rs(r.amountPkr),
            voided: r.voided,
            row: gone(r) ? null : r,
          ),
      ],
      waits: waits && !deleted
          ? 'It waits for approval. It counts in balances and statements '
                'once an approver confirms it.'
          : '',
      voided: deleted || d.status == 'cancelled',
      deleted: deleted,
      posted: e.posted,
    );
  }

  final r = rows.first;
  // One part goes by the number the lists have it under; several by the
  // number of the payment.
  final number = rows.length == 1 ? r.refNo : e.number;
  // The words somebody wrote: a corrected copy says before them, once for
  // each time, what it corrects.
  final words = replaced.reversed.fold(
    r.description,
    (w, old) =>
        w.replaceFirst(EntryWords.correctionNarration(old.refNo, ''), ''),
  );
  String was(FinTxn t) =>
      '${t.refNo} for ${t.isForeign ? '${t.currency} ${_money.format(t.amountFx)}' : rs(t.amountPkr)}';
  final counts = live.isEmpty ? rows : live;
  final total = money2(counts.fold<num>(0, (s, t) => s + t.amountPkr));
  final fx = !r.isForeign
      ? 0
      // Each share of a payment is rounded by itself; what came in is not.
      : e.kind == PostedKind.receipt && counts.length > 1 && r.fxRate > 0
      ? amountInCurrency(total, r.fxRate)
      : money2(counts.fold<num>(0, (s, t) => s + t.amountFx));
  final receipts = [for (final d in e.receipts) paper(d)];
  final first = receipts.firstOrNull;
  // A customer whose name was only typed on the invoice has no account yet
  // that the card could know him by.
  final typed = first?.customerName ?? '';
  final known = person(r.partyId);
  final party = known.isEmpty ? typed : known;
  final name = parties[r.partyId]?.name ?? e.names[r.partyId] ?? typed;
  // His invoice may stand on another account: an agent's, whose phone he has.
  final another =
      typed.isNotEmpty &&
      name.isNotEmpty &&
      Party.normaliseName(typed) != Party.normaliseName(name);
  final onAccountOf = 'On account${another ? ' of $name' : ''}';
  final by = first?.paymentMethod ?? _partOf(words, 'via ');
  final reference = first == null
      ? _partOf(words, 'Ref: ')
      : referenceInNotes(first.notes);

  // What a payment went on, part by part.
  final parts = <PostedPart>[
    if (e.kind == PostedKind.receipt && receipts.isNotEmpty)
      for (final (i, d) in receipts.indexed)
        (
          label: d.moneyOnAccount ? onAccountOf : d.relatedNumber ?? d.number,
          amount: rs(i < rows.length ? rows[i].amountPkr : d.paidPkr),
          voided: i < rows.length && rows[i].voided,
          row: i < rows.length && !gone(rows[i]) ? rows[i] : null,
        )
    else if (e.kind == PostedKind.vendorPayment)
      for (final t in rows)
        if (t.voucher == VoucherType.payment && t.billId.isNotEmpty)
          (
            label:
                _against.firstMatch(t.description.split(' · ').first)?[1] ??
                t.refNo,
            amount: t.isForeign
                ? '${t.currency} ${_money.format(t.amountFx)}'
                : rs(t.amountPkr),
            voided: t.voided,
            row: gone(t) ? null : t,
          ),
  ];
  final paid = e.kind == PostedKind.vendorPayment
      ? money2(
          rows
              .where((t) => t.voucher == VoucherType.payment)
              .where((t) => voided || !t.voided)
              .fold<num>(0, (s, t) => s + t.amountPkr),
        )
      : total;
  String over(String one, String many) {
    final onIt = [
      for (final p in parts)
        if (p.label != onAccountOf) p,
    ];
    return onIt.isEmpty
        ? ''
        : '${onIt.length} ${onIt.length == 1 ? one : many}';
  }

  final onAccount = [
    for (final (i, d) in receipts.indexed)
      if (d.moneyOnAccount) i < rows.length ? rows[i].amountPkr : d.paidPkr,
  ].fold<num>(0, (a, b) => a + b);
  final details = _detailsOf(words);

  final (sentence, facts) = switch (e.kind) {
    PostedKind.receipt => (
      'received into ${account(r.debitAccountId)}'
          '${receipts.isEmpty
              ? ''
              : onAccount <= 0
              ? receipts.length == 1
                    ? ' on ${first!.relatedNumber}'
                    : ' and shared over ${over('invoice', 'invoices')}'
              : over('invoice', 'invoices').isEmpty
              ? ' and kept on account of $name'
              : ': ${rs(money2(total - onAccount))} on '
                    '${over('invoice', 'invoices')} and ${rs(onAccount)} '
                    'on account${another ? ' of $name' : ''}'}',
      [
        ('From', another ? typed : party),
        if (another) ('Account', party),
        ('Into', account(r.debitAccountId)),
        ('By', by),
        ('Reference', reference),
        ('Paid by', first?.payerName ?? ''),
        if (first == null) ('Details', details),
      ],
    ),
    PostedKind.vendorPayment => (
      'paid to $name from ${account(r.creditAccountId)}'
          '${parts.isEmpty
              ? ''
              : parts.length == 1
              ? ' on bill ${parts.single.label}'
              : ', shared over ${over('bill', 'bills')}'}',
      [
        ('To', party),
        ('From', account(r.creditAccountId)),
        ('By', by),
        ('Reference', reference),
        if (parts.isEmpty) ('Details', details),
      ],
    ),
    PostedKind.bill => (
      'we owe $name',
      [
        ('Vendor', party),
        ('Cost', account(r.debitAccountId)),
        ('Vendor\'s bill', reference),
        ('Details', details),
      ],
    ),
    PostedKind.expense => (
      'for ${account(r.debitAccountId)}, paid from '
          '${account(r.creditAccountId)}',
      [
        ('Expense', account(r.debitAccountId)),
        ('Paid from', account(r.creditAccountId)),
        ('By', by),
        ('Reference', reference),
        ('Details', details),
      ],
    ),
    PostedKind.transfer => (
      'from ${account(r.creditAccountId)} to ${account(r.debitAccountId)}',
      [
        ('From', account(r.creditAccountId)),
        ('To', account(r.debitAccountId)),
        ('Reference', reference),
        ('Details', details),
      ],
    ),
    PostedKind.creditNote || PostedKind.debitNote => (
      () {
        final less = e.kind == PostedKind.creditNote;
        return parties[r.partyId]?.type == 'vendor'
            ? 'we owe $name that much ${less ? 'more' : 'less'}'
            : '$name owes us that much ${less ? 'less' : 'more'}';
      }(),
      [
        ('Account', party),
        ('Service', serviceCategoryLabel(r.dept)),
        ('Reason', _noteReason.firstMatch(words)?[1] ?? words),
        ('Reference', reference),
      ],
    ),
    _ => (
      'on the account of $name',
      [('Customer', party), ('Reference', reference), ('Details', details)],
    ),
  };
  return PostedView(
    title: deleted
        ? 'Deleted'
        : voided
        ? 'Voided'
        : e.kind.title,
    number: number,
    rows: rows,
    replaces: replaced.isEmpty
        ? ''
        : 'It replaces ${replaced.map(was).join(' and ')}, '
              'which ${replaced.length == 1 ? 'is' : 'are'} void.',
    // Within a rupee: the window and the server round each by itself.
    asPosted: rows.indexed.every(
      (r) =>
          !r.$2.voided && (r.$2.amountPkr - e.rows[r.$1].amountPkr).abs() < 1,
    ),
    amount: fx > 0 ? '${r.currency} ${_money.format(fx)}' : rs(paid),
    sentence: deleted
        ? _notInTheBooks
        : voided
        ? 'It counts in no balance, statement or report.'
        : '${fx > 0 ? '= ${rs(paid)} at ${first?.rateSource == 'invoice' ? 'the invoice rate ' : ''}'
                        '${fxRateText(r.fxRate)}, ' : ''}'
              '$sentence',
    facts: [
      ('Number', number),
      // The paper a customer gets for it has the number of the payment.
      if (first != null && e.number != number) ('Receipt no.', e.number),
      // A credit and a debit note are a journal in every list.
      if (r.voucher == VoucherType.journal) ('Type', r.voucher.label),
      ('Day', _day.format(r.date)),
      for (final (label, value) in facts)
        if (value.trim().isNotEmpty) (label, value),
    ],
    // One part is in the sentence already.
    partsTitle: parts.length < 2
        ? ''
        : e.kind == PostedKind.receipt
        ? 'Where the money went'
        : 'Bills it paid',
    parts: parts,
    waits: waits
        ? e.kind == PostedKind.receipt
              ? 'It waits for approval. It counts in the balance once it is '
                    'approved.'
              : 'It waits for approval. It counts in balances and statements '
                    'once an approver confirms it.'
        : '',
    voided: voided,
    deleted: deleted,
    receipts: [
      for (final (i, d) in receipts.indexed)
        if (d.status != 'cancelled' && !(i < rows.length && rows[i].voided)) d,
    ],
  );
}

/// The names the parts of the card go by. The journal's are older than the
/// card and stay its own.
typedef PostedKeys = ({
  Key card,
  Key waits,
  Key back,
  Key forward,
  Key view,
  Key another,
  Key close,
});

const PostedKeys kPostedKeys = (
  card: ValueKey('posted-card'),
  waits: ValueKey('posted-waits'),
  back: ValueKey('posted-back'),
  forward: ValueKey('posted-forward'),
  view: ValueKey('posted-view'),
  another: ValueKey('posted-another'),
  close: ValueKey('posted-close'),
);

/// The card itself: it only shows. A null callback is a button that is not
/// there, but for Back and Forward, which are off at the ends.
class PostedCard extends StatelessWidget {
  const PostedCard({
    super.key,
    required this.view,
    this.keys = kPostedKeys,
    this.place = '',
    this.says = const [],
    this.warns = const [],
    this.saysKey,
    this.onBack,
    this.onForward,
    this.viewLabel = 'View',
    this.onView,
    this.onRow,
    this.onEdit,
    this.whyNotEdit = '',
    this.printLabel = 'Print',
    this.onPrint,
    this.onDownload,
    this.onWhatsapp,
    this.onEmail,
    this.anotherLabel = 'Add another',
    this.onAnother,
    this.onClose,
    this.window = false,
  });

  final PostedView view;
  final PostedKeys keys;

  /// A window of its own rather than a card on a page. The window is built
  /// here, with the card and not around it: when the card cannot be drawn,
  /// what says so (BrokenPart) is a window too, with a Close.
  final bool window;

  /// `2 of 5 this sitting`; '' while there is only one.
  final String place;
  final List<String> says, warns;
  final Key? saysKey;
  final VoidCallback? onBack, onForward, onView, onEdit, onPrint, onDownload;
  final VoidCallback? onWhatsapp, onEmail, onAnother, onClose;

  /// Opens one entry of it: a part of a payment, a line of a journal.
  final void Function(FinTxn row)? onRow;
  final String viewLabel, whyNotEdit, printLabel, anotherLabel;

  @override
  Widget build(BuildContext context) {
    final (color, sign) = view.deleted
        ? (cc.error, Icons.delete_outline)
        : view.voided
        ? (cc.error, Icons.block)
        : !view.posted
        ? (cc.error, Icons.error_outline)
        : view.waits.isNotEmpty
        ? (cc.warning, Icons.schedule)
        : (cc.success, Icons.check_circle);
    final tab = AppType.bodySmall(color: cc.textPrimary).copyWith(
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    // A laptop of 768 lines and a phone whose browser keeps its bars leave the
    // card some 650, larger letters less. What was posted comes first there:
    // the sign beside its words, and where the money went beside the facts,
    // or right under the number and the day.
    final screen = MediaQuery.sizeOf(context);
    final low = screen.height / MediaQuery.textScalerOf(context).scale(1) < 760;
    final beside = low && screen.width >= 760 && view.partsTitle.isNotEmpty;
    Widget note(String words, Color c, {Key? key}) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        words,
        key: key,
        textAlign: TextAlign.center,
        style: AppType.bodySmall(
          color: c,
        ).copyWith(fontWeight: FontWeight.w600),
      ),
    );

    final head = Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
      child: Column(
        children: [
          Flex(
            direction: low ? Axis.horizontal : Axis.vertical,
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              Container(
                width: low ? 30 : 46,
                height: low ? 30 : 46,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .12),
                  shape: BoxShape.circle,
                ),
                child: Icon(sign, size: low ? 20 : 28, color: color),
              ),
              Flexible(
                child: Text(
                  view.title,
                  textAlign: TextAlign.center,
                  style: AppType.h2().copyWith(
                    fontSize: 19,
                    color: view.voided ? cc.error : null,
                  ),
                ),
              ),
            ],
          ),
          if (view.amount.isNotEmpty) ...[
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                view.amount,
                softWrap: false,
                style: AppType.h2().copyWith(
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  decoration: view.voided ? TextDecoration.lineThrough : null,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
          if (view.sentence.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              view.sentence,
              textAlign: TextAlign.center,
              style: AppType.body(color: cc.textSecondary),
            ),
          ],
          if (view.replaces.isNotEmpty)
            note(
              // An amount stands in one piece.
              view.replaces.replaceAll('Rs ', 'Rs\u00A0'),
              cc.textSecondary,
              key: const ValueKey('posted-replaces'),
            ),
          if (view.waits.isNotEmpty)
            note(view.waits, cc.warning, key: keys.waits),
          for (final w in warns) note(w, cc.error),
          if (says.isNotEmpty)
            note(says.join(' '), cc.textSecondary, key: saysKey),
        ],
      ),
    );

    // A number stands in one piece, in smaller letters where its line is
    // short; words go on in the next line.
    Widget whole(String words, TextStyle style) => words.contains(' ')
        ? Text(words, style: style)
        : FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(words, softWrap: false, style: style),
          );

    Widget fact(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 104,
            child: Text(
              label,
              style: AppType.bodySmall(color: cc.textSecondary),
            ),
          ),
          Expanded(child: whole(value, tab)),
        ],
      ),
    );

    final opens = Icon(Icons.chevron_right, size: 18, color: cc.textTertiary);
    VoidCallback? open(FinTxn? row) =>
        row == null || onRow == null ? null : () => onRow!(row);

    Widget part(int i, PostedPart p) => InkWell(
      key: ValueKey('posted-part-$i'),
      onTap: open(p.row),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: whole(
                p.label,
                tab.copyWith(
                  decoration: p.voided ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (p.voided) ...[
              StatusChip.cancelled(p.row == null ? 'DELETED' : 'VOID'),
              const SizedBox(width: 8),
            ],
            Text(p.amount, softWrap: false, style: tab),
            if (open(p.row) != null) opens,
          ],
        ),
      ),
    );

    Widget lineOf(int i, String words, FinTxn? row) => InkWell(
      key: ValueKey('posted-line-$i'),
      onTap: open(row),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: open(row) == null ? 3 : 7),
        child: Row(
          children: [
            Expanded(child: Text(words, style: tab)),
            if (open(row) != null) opens,
          ],
        ),
      ),
    );

    final where = [
      const SizedBox(height: 8),
      Text(
        view.partsTitle.toUpperCase(),
        style: AppType.eyebrow(color: cc.textTertiary).copyWith(fontSize: 10.5),
      ),
      for (final (i, p) in view.parts.indexed) ...[
        part(i, p),
        if (i < view.parts.length - 1) Divider(height: 1, color: cc.line),
      ],
    ];
    // On a low phone they come right after its number and its day.
    final first = low && !beside && view.partsTitle.isNotEmpty
        ? view.facts.indexWhere((f) => f.$1 == 'Day') + 1
        : view.facts.length;
    final facts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (label, value) in view.facts.take(first)) fact(label, value),
        if (view.lines.isNotEmpty) const SizedBox(height: 6),
        for (final (i, words) in view.lines.indexed)
          lineOf(i, words, view.rows.elementAtOrNull(i)),
        if (view.partsTitle.isNotEmpty && !beside) ...where,
        for (final (label, value) in view.facts.skip(first)) fact(label, value),
      ],
    );
    final body = Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 16, 10),
      child: beside
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 28,
              children: [
                Expanded(child: facts),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: where,
                  ),
                ),
              ],
            )
          : facts,
    );

    // Those of a customer's paper are five: on a low phone they stand in one
    // row, the sign over the word, where they took three.
    final small =
        low && screen.width < 600 && onPrint != null && onDownload != null;
    Widget tool(
      Key key,
      IconData icon,
      String label,
      VoidCallback? onPressed, {
      String? brief,
    }) => small
        ? OutlinedButton(
            key: key,
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 7),
              minimumSize: const Size(0, 48),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 2,
              children: [
                Icon(icon, size: 18),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    brief ?? label,
                    softWrap: false,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          )
        : OutlinedButton.icon(
            key: key,
            onPressed: onPressed,
            icon: Icon(icon, size: 17),
            label: Text(label),
          );
    final tools = <Widget>[
      if (onView != null) tool(keys.view, Icons.open_in_new, viewLabel, onView),
      if (onEdit != null)
        tool(
          const ValueKey('posted-edit'),
          Icons.edit_outlined,
          'Edit',
          onEdit,
        ),
      if (onPrint != null)
        tool(
          const ValueKey('posted-print'),
          Icons.print_outlined,
          printLabel,
          onPrint,
          brief: 'Print',
        ),
      if (onDownload != null)
        tool(
          const ValueKey('posted-download'),
          Icons.download_outlined,
          'Download',
          onDownload,
        ),
      if (onWhatsapp != null || onEmail != null)
        MenuAnchor(
          menuChildren: [
            if (onWhatsapp != null)
              MenuItemButton(
                key: const ValueKey('posted-send-whatsapp'),
                leadingIcon: const Icon(Icons.chat_outlined, size: 18),
                onPressed: onWhatsapp,
                child: const Text('WhatsApp'),
              ),
            if (onEmail != null)
              MenuItemButton(
                key: const ValueKey('posted-send-email'),
                leadingIcon: const Icon(Icons.outgoing_mail, size: 18),
                onPressed: onEmail,
                child: const Text('E-mail'),
              ),
          ],
          builder: (context, menu, _) => tool(
            const ValueKey('posted-send'),
            Icons.send_outlined,
            'Send',
            () => menu.isOpen ? menu.close() : menu.open(),
          ),
        ),
    ];

    // At an end there is no further: that button is plainly off.
    final walk = TextButton.styleFrom(
      foregroundColor: cc.textPrimary,
      disabledForegroundColor: cc.textTertiary.withValues(alpha: .5),
    );
    final foot = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (small)
            Row(
              spacing: 6,
              children: [for (final t in tools) Expanded(child: t)],
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: tools,
            ),
          if (whyNotEdit.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                whyNotEdit,
                key: const ValueKey('posted-why-not-edit'),
                textAlign: TextAlign.center,
                style: AppType.bodySmall(color: cc.textSecondary),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              TextButton.icon(
                key: keys.back,
                onPressed: onBack,
                style: walk,
                icon: const Icon(Icons.arrow_back, size: 17),
                label: const Text('Back'),
              ),
              Expanded(
                child: Text(
                  place,
                  textAlign: TextAlign.center,
                  style: AppType.bodySmall(color: cc.textSecondary),
                ),
              ),
              TextButton.icon(
                key: keys.forward,
                onPressed: onForward,
                style: walk,
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_forward, size: 17),
                label: const Text('Forward'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (onClose != null)
                Expanded(
                  child: OutlinedButton(
                    key: keys.close,
                    onPressed: onClose,
                    child: const Text('Close'),
                  ),
                ),
              if (onClose != null && onAnother != null)
                const SizedBox(width: 8),
              if (onAnother != null)
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    key: keys.another,
                    onPressed: onAnother,
                    style: FilledButton.styleFrom(
                      backgroundColor: cc.ink800,
                      foregroundColor: cc.onAccent,
                    ),
                    icon: const Icon(Icons.add, size: 17),
                    label: Text(anotherLabel, textAlign: TextAlign.center),
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    final said = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        head,
        Divider(height: 1, color: cc.line),
        body,
      ],
    );
    final line = Divider(height: 1, color: cc.line);
    final card = Container(
      key: keys.card,
      constraints: BoxConstraints(maxWidth: beside ? 740 : 560),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
        boxShadow: AppShadows.e1,
      ),
      // A payment over many invoices scrolls and the ways on stay in sight; on
      // a screen too low for both, all of it scrolls.
      child: screen.height < 520
          ? _Scrolled(child: Column(children: [said, line, foot]))
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: _Scrolled(child: said)),
                line,
                foot,
              ],
            ),
    );
    return !window
        ? card
        : Dialog(
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 12,
            ),
            backgroundColor: Colors.transparent,
            elevation: 0,
            child: card,
          );
  }
}

/// What does not fit is scrolled, and the bar beside it says that there is
/// more.
class _Scrolled extends StatefulWidget {
  const _Scrolled({required this.child});
  final Widget child;

  @override
  State<_Scrolled> createState() => _ScrolledState();
}

class _ScrolledState extends State<_Scrolled> {
  final _at = ScrollController();

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: _at,
    thumbVisibility: true,
    child: SingleChildScrollView(controller: _at, child: widget.child),
  );
}

/// The card on the books: the sitting of this login, what its rights allow,
/// and what each button does.
class PostedSittingCard extends ConsumerStatefulWidget {
  const PostedSittingCard({
    super.key,
    required this.number,
    required this.onAnother,
    this.keys = kPostedKeys,
    this.onClose,
    this.window = false,
  });

  /// The entry it opens on.
  final String number;
  final PostedKeys keys;

  /// See [PostedCard.window].
  final bool window;

  /// Closes what the card stands in; null when it stands on a page.
  final VoidCallback? onClose;

  /// Opens the window for the next one like an entry.
  final void Function(BuildContext context, PostedEntry entry) onAnother;

  @override
  ConsumerState<PostedSittingCard> createState() => _SittingState();
}

class _SittingState extends ConsumerState<PostedSittingCard> {
  /// The number on show; the sitting may grow meanwhile.
  late String _number = widget.number;

  @override
  void didUpdateWidget(PostedSittingCard old) {
    super.didUpdateWidget(old);
    if (old.number != widget.number) _number = widget.number;
  }

  /// Said when the books do not answer with [number]: no button is dead.
  void _notFound(String number, {String where = 'Vouchers'}) =>
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text('Could not open $number from here. Find it in $where.'),
        ),
      );

  /// [row] as the ledger has it. One that was not written by this console
  /// (the server posts a riyal payment) or by a repository that keeps its id
  /// is asked for by its number.
  Future<FinTxn?> _found(FinTxn row) async {
    final known = (ref.read(finTxnsProvider).value ?? const <FinTxn>[])
        .where((t) => _isRow(t, row))
        .firstOrNull;
    if (known != null) return known;
    if (row.id.isNotEmpty) return row;
    try {
      final got = await FirebaseFirestore.instance
          .collection('finTxns')
          .where('refNo', isEqualTo: row.refNo)
          .get();
      return [
        for (final d in got.docs) FinTxn.fromMap(d.id, d.data()),
      ].where((t) => _isRow(t, row)).firstOrNull;
    } catch (_) {
      return null;
    }
  }

  /// The paper with [number] as the database has it, with its own id.
  Future<InvoiceDoc?> _paper(String number) async {
    final known = (ref.read(invoicesProvider).value ?? const <InvoiceDoc>[])
        .where((d) => d.number == number)
        .firstOrNull;
    if (known != null) return known;
    try {
      final got = await FirebaseFirestore.instance
          .collection('invoices')
          .where('number', isEqualTo: number)
          .get();
      final d = got.docs.firstOrNull;
      return d == null ? null : InvoiceDoc.fromMap(d.id, d.data());
    } catch (_) {
      return null;
    }
  }

  /// What its doors open, from the ledger: the parts of a payment of several,
  /// of anything else the entry it is. Those that stand, or all of them when
  /// none does.
  Future<List<FinTxn>> _entries(PostedView v) async {
    final rows = v.parts.length > 1
        ? [for (final p in v.parts) ?p.row]
        : [v.parts.firstOrNull?.row ?? v.rows.first];
    final standing = [
      for (final r in rows)
        if (!r.voided) r,
    ];
    return [
      for (final r in standing.isEmpty ? rows : standing) ?await _found(r),
    ];
  }

  Future<void> _open(FinTxn row) async {
    final t = await _found(row);
    if (!mounted) return;
    if (t == null) return _notFound(row.refNo);
    await showVoucherDetail(context, t);
  }

  Future<void> _view(PostedEntry e, PostedView v) async {
    final invoice = e.invoice;
    if (invoice != null) {
      final d = await _paper(invoice.number);
      if (!mounted) return;
      if (d == null) return _notFound(invoice.number, where: 'Invoices');
      return showInvoiceWindow(context, d.id);
    }
    final rows = await _entries(v);
    if (!mounted) return;
    if (rows.isEmpty) return _notFound(v.number);
    if (rows.length < 2) return showVoucherDetail(context, rows.single);
    showPaymentEntry(context, ref, LedgerRow(rows));
  }

  /// As in the entry's own window and in that of a payment: the whole entry
  /// is corrected (Release 3), a receipt on its paper, where the invoice
  /// follows.
  Future<void> _edit(PostedEntry e, PostedView v) async {
    final container = ProviderScope.containerOf(context);
    final invoice = e.invoice;
    if (invoice != null) {
      final d = await _paper(invoice.number);
      if (!mounted) return;
      if (d == null) return _notFound(invoice.number, where: 'Invoices');
      return showInvoiceEditor(
        context,
        container,
        existing: d,
        partyType: d.partyType,
      );
    }
    final rows = await _entries(v);
    if (!mounted) return;
    if (rows.isEmpty) return _notFound(v.number);
    await editPaymentEntry(context, ref, LedgerRow(rows));
  }

  /// One voucher for the whole of it: every bill of a payment, every line of
  /// a journal.
  Future<void> _printVoucher(PostedView v) async {
    final rows = await _entries(v);
    if (!mounted) return;
    if (rows.isEmpty) return _notFound(v.number);
    rows.length > 1
        ? printPaymentEntry(ref, LedgerRow(rows))
        : printVoucherEntry(context, ref, rows.single);
  }

  @override
  Widget build(BuildContext context) {
    final perms = ref.watch(finPermsProvider);
    final me = ref.watch(staffSelfProvider).value;
    final mine = postedBy(ref.watch(postedSittingProvider), perms.email);
    if (mine.isEmpty) return const SizedBox.shrink();
    // A selling desk posts its invoice through the server and does not read
    // the ledger: the card then tells it as it was written.
    final reads = canPostLedger(me);
    final found = mine.indexWhere((e) => e.number == _number);
    final at = found < 0 ? mine.length - 1 : found;
    final e = mine[at];
    final ledger = reads
        ? ref.watch(finTxnsProvider).value ?? const <FinTxn>[]
        : const <FinTxn>[];
    final papers = ref.watch(invoicesProvider).value ?? const <InvoiceDoc>[];
    final seen = ref.read(postedSittingProvider.notifier).seen;
    seen.addAll(seenInBooks(mine, seen, ledger: ledger, papers: papers));
    final v = postedView(
      e,
      seen: seen,
      ledger: ledger,
      papers: papers,
      accounts: {
        if (reads)
          for (final a
              in ref.watch(finAccountsProvider).value ?? const <FinAccount>[])
            a.id: a,
      },
      parties: {
        if (reads)
          for (final p in ref.watch(partiesProvider).value ?? const <Party>[])
            p.id: p,
      },
    );
    final journal = e.kind == PostedKind.journal;

    // The paper of a customer: his receipt for the whole payment, or his
    // invoice. A voucher is our own.
    final paper = v.deleted
        ? null
        : e.invoice != null
        ? papers.where((d) => d.number == e.invoice!.number).firstOrNull ??
              e.invoice
        : v.receipts.isEmpty
        ? null
        // A payment on one invoice is its own paper.
        : v.receipts.length == 1 && v.receipts.single.receiptGroup.isEmpty
        ? v.receipts.single
        : combinedReceiptDoc(e.number, v.receipts);
    final bank = ref.watch(paymentSettingsProvider).value;
    final settings = ref.watch(docSettingsProvider).value;

    // Who corrects it: whom its own window lets, and nobody else.
    final mayEdit = e.invoice != null
        ? canEditInvoices(me)
        : canEditStatementEntries(
            isCeo: me?.department == Department.superAdmin,
            worksAccounts: me?.worksAccounts ?? false,
            staffRole: me?.role ?? '',
            finance: perms,
          );
    final whyNotEdit = v.voided || mayEdit
        ? ''
        : [
            'Only the CEO or the Accounts & Finance Manager changes a posted '
                'entry.',
            // The paper of a payment has an Edit of its own there.
            if (v.receipts.isNotEmpty && mayPostReceipts(me))
              'You can correct the receipt in Invoices & Receipts.',
          ].join(' ');
    final sends = paper != null && !v.voided && maySendPapers(me);

    void go(int to) => setState(() => _number = mine[to].number);
    return PostedCard(
      view: v,
      keys: widget.keys,
      window: widget.window,
      place: mine.length < 2
          ? ''
          : '${journal ? 'voucher ' : ''}${at + 1} of ${mine.length} '
                'this sitting',
      says: v.deleted || !v.asPosted ? const [] : e.says,
      warns: v.voided ? const [] : e.warns,
      saysKey: e.saysKey,
      onBack: at > 0 ? () => go(at - 1) : null,
      onForward: at < mine.length - 1 ? () => go(at + 1) : null,
      viewLabel: journal ? 'Open this voucher' : 'View',
      onView: v.deleted || e.rows.isEmpty && e.invoice == null
          ? null
          : () => _view(e, v),
      onRow: v.deleted ? null : _open,
      onEdit: v.voided || !mayEdit ? null : () => _edit(e, v),
      whyNotEdit: whyNotEdit,
      printLabel: paper == null
          ? 'Print'
          : e.invoice != null
          ? 'Print invoice'
          : 'Print receipt',
      // As in the payment's own window: Print opens the paper, Download keeps
      // it as a file.
      onPrint: paper != null
          ? () => runPdfGuarded(
              () => previewInvoicePdf(
                paper,
                bankDetails: bank,
                docSettings: settings,
              ),
              label: 'PDF for ${paper.number}',
            )
          : !v.deleted && perms.can('export')
          ? () => _printVoucher(v)
          : null,
      onDownload: paper == null
          ? null
          : () => runPdfGuarded(
              () => printInvoicePdf(
                paper,
                bankDetails: bank,
                docSettings: settings,
              ),
              label: 'PDF for ${paper.number}',
            ),
      onWhatsapp: sends
          ? () => sendPaperOnWhatsapp(
              context,
              paper,
              bankDetails: bank,
              docSettings: settings,
            )
          : null,
      onEmail: sends
          ? () => sendPaperByEmail(
              context,
              paper,
              bankDetails: bank,
              docSettings: settings,
            )
          : null,
      anotherLabel: e.another.isEmpty ? e.kind.another : e.another,
      onAnother: e.again == null ? null : () => widget.onAnother(context, e),
      onClose: widget.onClose,
    );
  }
}

/// Opens the window for the next one like [entry] and takes away the window
/// [context] stands in. The new one is opened first, while there is still a
/// place on the screen to take the console's look from.
void postAnother(BuildContext context, PostedEntry entry) {
  final navigator = Navigator.of(context);
  final route = ModalRoute.of(context);
  entry.again?.call(context);
  if (route is! PopupRoute) return;
  route.isCurrent ? navigator.pop() : navigator.removeRoute(route);
}

/// The page a posting window stands on: where its card is shown once the
/// window has closed, in the look the page has. Taken before the window
/// opens, since the row it was opened from may be gone by then.
class PostedPlace {
  PostedPlace._(this._navigator, this._look, this._books);

  factory PostedPlace.of(BuildContext context) {
    final navigator = Navigator.of(context, rootNavigator: true);
    return PostedPlace._(
      navigator,
      InheritedTheme.capture(from: context, to: navigator.context),
      ProviderScope.containerOf(context, listen: false),
    );
  }

  final NavigatorState _navigator;
  final CapturedThemes _look;
  final ProviderContainer _books;

  /// Adds [entry] to the sitting and shows its card, until it is closed.
  Future<void> show(PostedEntry entry) async {
    _books.read(postedSittingProvider.notifier).add(entry);
    if (!_navigator.mounted) return;
    await showDialog<void>(
      context: _navigator.context,
      // A second press meant for the window that just closed must not take
      // the card away unread.
      barrierDismissible: false,
      builder: (_) => _look.wrap(_PostedWindow(entry.number)),
    );
  }
}

class _PostedWindow extends StatelessWidget {
  const _PostedWindow(this.number);
  final String number;

  @override
  Widget build(BuildContext context) => MessagesOnTop(
    child: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.pop(context),
      },
      child: Focus(
        autofocus: true,
        child: PostedSittingCard(
          number: number,
          window: true,
          onClose: () => Navigator.pop(context),
          onAnother: postAnother,
        ),
      ),
    ),
  );
}
