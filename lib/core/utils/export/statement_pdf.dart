import '../../../core/utils/format.dart';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../data/models/finance_models.dart';
import '../../../data/payment_rows.dart';
import 'pdf_branding.dart';
import 'pdf_deliver.dart';

/// One line of a party account statement (already signed/aggregated by
/// the caller; this file only renders).
class StatementLine {
  const StatementLine({
    required this.date,
    required this.voucherLabel,
    required this.ref,
    required this.details,
    required this.debit,
    required this.credit,
    required this.balance,
    this.fx,
    this.fxBalance,
    this.fxRate = 0,
    this.fxDiff,
    this.fxPosting = false,
    this.invoiceNo = '',
    this.passenger = '',
    this.service = '',
    this.payRef = '',
    this.payment = false,
    this.tags = const [],
    this.tagsFx = const [],
    this.wholePkr = 0,
    this.wholeFx = 0,
  });

  /// A payment, whose paper says it in one plain sentence ([paymentNarrative])
  /// and not in the words of its entry: one line, however many invoices it was
  /// shared over (lib/data/payment_rows.dart).
  final bool payment;

  /// The invoices a payment went on, and how much of it each took; [tagsFx]
  /// the same in the currency it came in, empty for rupees.
  final List<PaymentTag> tags;
  final List<num> tagsFx;

  /// The whole payment, where the statement of one service shows only the part
  /// of it that is of that service; 0 when the line is all of it.
  final num wholePkr;
  final num wholeFx;

  /// What a line says of a payment it is only a part of, or ''.
  String partOfWords([String currency = 'Rs']) =>
      wholePkr == 0 ? '' : 'Part of a payment of $currency ${_rs(wholePkr)}';

  /// [details] and, for a payment, the invoices it went on: what the one cell
  /// of a sheet says.
  String get detailsWithTags => [
        details,
        for (final t in tags) paymentTagText(t),
        if (wholePkr != 0) partOfWords(),
      ].join('\n');

  /// The invoice the entry belongs to, or "On account" for money that is on
  /// none; '' when it has none.
  final String invoiceNo;

  /// The travellers of an invoice, named once on its own line.
  final String passenger;

  /// The service sold (Visa, Air ticket, Hotel …).
  final String service;

  /// A payment's bank reference or receipt number.
  final String payRef;

  /// An exchange gain or loss posted to the ledger: rupees only by
  /// nature, so it is not counted as an entry missing its riyals.
  final bool fxPosting;

  final DateTime date;
  final String voucherLabel;
  final String ref;
  final String details;
  final num debit; // charges (owed to us / by us) — 0 when credit line
  final num credit; // receipts/payments — 0 when debit line
  final num balance; // running balance after this line

  /// A vendor's statement in the currency they bill in (Saudi riyals):
  /// this entry in that currency, signed like debit/credit (a bill adds,
  /// a payment takes away). Null when the entry was recorded in rupees
  /// only; it is then in no riyal figure.
  final num? fx;

  /// The running riyal balance after this line; null when no riyal
  /// column is shown.
  final num? fxBalance;

  /// Rupees per one riyal on this entry, 0 when [fx] is null.
  final double fxRate;

  /// Rupees gained (+) or lost (−) because this entry settled riyals at
  /// a different rate than they were billed at; null when it settled
  /// none. For our own reading: never printed on the vendor's PDF.
  final num? fxDiff;
}

/// Works out the exchange gain or loss on a vendor account, entry by
/// entry, at the average rate of what is outstanding.
///
/// Riyals billed and not yet paid are carried at the rupees they were
/// billed for. A payment settles them at their average billed rate; if
/// it cost fewer rupees than that, the difference is a gain, if more, a
/// loss. A payment made before the bill is carried the same way and
/// settled when the bill arrives. Nothing here is posted to the ledger.
class FxCarry {
  num _owedFx = 0, _advFx = 0;
  double _owedPkr = 0, _advPkr = 0;

  /// [fx] signed as on the statement (bill +, payment −), [pkr] the
  /// rupees of the same entry. Returns the gain (+) or loss (−).
  num? apply(num fx, num pkr) {
    if (fx == 0) return null;
    final billed = fx > 0;
    var units = fx.abs();
    final perUnit = pkr / units;
    double? diff;
    // First against what stands on the other side.
    final poolFx = billed ? _advFx : _owedFx;
    if (poolFx > 0) {
      final part = units < poolFx ? units : poolFx;
      final poolPkr = billed ? _advPkr : _owedPkr;
      final carried = poolPkr * part / poolFx;
      // Billed value less what was paid for those riyals.
      diff = billed ? perUnit * part - carried : carried - perUnit * part;
      if (billed) {
        _advFx -= part;
        _advPkr -= carried;
      } else {
        _owedFx -= part;
        _owedPkr -= carried;
      }
      units -= part;
    }
    if (units > 0) {
      if (billed) {
        _owedFx += units;
        _owedPkr += perUnit * units;
      } else {
        _advFx += units;
        _advPkr += perUnit * units;
      }
    }
    return diff == null ? null : money2(diff);
  }

  /// A bill reversed: its riyals leave at the rupees they came in at.
  /// Nothing was settled, so nothing is gained or lost, but for what is
  /// left over when no riyal stands open any more.
  num? takeBack(num fx, num pkr) {
    final units = money2(_owedFx - _advFx - fx.abs());
    final left = _owedPkr - _advPkr - pkr;
    _owedFx = units > 0 ? units : 0;
    _owedPkr = units > 0 ? left : 0;
    _advFx = units < 0 ? -units : 0;
    _advPkr = units < 0 ? -left : 0;
    return units == 0 && money2(left) != 0 ? money2(left) : null;
  }
}

/// The riyal side of a vendor statement: what the vendor billed and
/// what was paid, as recorded in that currency on each entry. `hiddenGain`
/// is the difference that fell on a corrected bill, which is no line.
class FxStatement {
  FxStatement(this.currency, this.opening, List<StatementLine> lines,
      {this.otherEntries = 0,
      this.otherPkr = 0,
      this.otherOpeningPkr = 0,
      num hiddenGain = 0}) {
    gain += hiddenGain;
    for (final l in lines) {
      final v = l.fx;
      if (l.fxPosting) continue;
      if (v == null) {
        pkrOnly++;
        pkrOnlyPkr += l.debit + l.credit;
      } else if (v > 0) {
        billed += v;
      } else {
        paid += -v;
      }
      gain += l.fxDiff ?? 0;
    }
  }

  /// Exchange gain (+) or loss (−) on what was settled in the period.
  num gain = 0;
  final String currency;
  final num opening;
  num billed = 0, paid = 0, pkrOnlyPkr = 0;
  int pkrOnly = 0;
  num get closing => money2(opening + billed - paid);

  /// What the account holds outside [currency] up to the end of the
  /// period, whatever the statement shows of it: entries (and their
  /// rupees), and an opening balance, which is kept in rupees only.
  final int otherEntries;
  final num otherPkr;
  final num otherOpeningPkr;

  /// True while the whole account is in [currency]. Only then can a
  /// paper of the recorded amounts close as the books do: with one
  /// rupee payment left out, a vendor paid in full read "SAR 220
  /// payable" (22 Dec).
  bool get whole => pkrOnly == 0 && otherEntries == 0 && otherOpeningPkr == 0;
}

// Statement-only extras on top of the shared mf* palette.
const _panel = PdfColor.fromInt(0xFFF2F6FC);
const _grey = PdfColor.fromInt(0xFF69809D);

final _n = MoneyFormat();
String _rs(num v) => v < 0 ? '(${_n.format(-v)})' : _n.format(v);

/// Whose money a closing balance is, and the amount to print beside it. What
/// a customer or an agent paid ahead is theirs: it is never "payable by"
/// them, in brackets.
({num pkr, String words}) closingWords(Party party, num closing) =>
    party.isReceivable && closing < 0
        ? (pkr: -closing, words: 'in favour of ${party.name}')
        : (
            pkr: closing,
            words: '${party.isReceivable ? 'payable by' : 'payable to'} '
                '${party.name}'
          );
String _d(DateTime d) => DateFormat('dd MMM yyyy').format(d);

/// Renders a professional party account statement (agent or customer),
/// typically scoped to Visa services per the owner's directive, and saves it
/// straight to disk.
Future<void> downloadPartyStatementPdf({
  required Party party,
  required DateTime from,
  required DateTime to,
  required String scopeLabel,
  required num opening,
  required List<StatementLine> lines,
  required List<num> aging,
  Map<String, dynamic>? docSettings,
  FxStatement? fx,
  String subHead = '',
  String printCurrency = 'PKR',
  double printRate = 0,
  // Print columns (owner, 26 Dec): unticked parts leave the paper —
  // 'details', 'debit', 'credit', 'balance', 'summary'. Date and the
  // entry title always show.
  Set<String> hiddenColumns = const {},
}) async {
  final bytes = await buildPartyStatementPdfBytes(
    party: party,
    from: from,
    to: to,
    scopeLabel: scopeLabel,
    opening: opening,
    lines: lines,
    aging: aging,
    fx: fx,
    subHead: subHead,
    printCurrency: printCurrency,
    printRate: printRate,
    docSettings: docSettings,
    hiddenColumns: hiddenColumns,
  );
  await deliverPdf(bytes, 'statement-${party.name}');
}

/// Opens the statement in a SEPARATE browser tab (browser PDF viewer)
/// instead of the print dialog — owner-requested option.
Future<void> openPartyStatementPdfInTab({
  required Party party,
  required DateTime from,
  required DateTime to,
  required String scopeLabel,
  required num opening,
  required List<StatementLine> lines,
  required List<num> aging,
  Map<String, dynamic>? docSettings,
  FxStatement? fx,
  String subHead = '',
  String printCurrency = 'PKR',
  double printRate = 0,
  // Print columns (owner, 26 Dec): unticked parts leave the paper —
  // 'details', 'debit', 'credit', 'balance', 'summary'. Date and the
  // entry title always show.
  Set<String> hiddenColumns = const {},
}) async {
  final bytes = await buildPartyStatementPdfBytes(
    party: party,
    from: from,
    to: to,
    scopeLabel: scopeLabel,
    opening: opening,
    lines: lines,
    aging: aging,
    fx: fx,
    subHead: subHead,
    printCurrency: printCurrency,
    printRate: printRate,
    docSettings: docSettings,
    hiddenColumns: hiddenColumns,
  );
  await previewPdf(bytes, 'statement-${party.name}');
}

/// Owner, 21 Dec: an agent statement sent to a client came back as
/// a mess — every traveller repeated as his own visa line with
/// passport, gender, date of birth and the full calculation, so a
/// short account ran to dozens of pages. A statement is a summary:
/// one entry, one compact block; each service one short clear line
/// (Visa ×10 with the names, Hotel with city and check-in/out,
/// Ticket with airline/route/date, Transport with vehicle/route).
/// Nothing that identifies the service is dropped; the repetition
/// and the register noise (passport/gender/DOB) are.
List<String> compactStatementLines(String details) {
  final (title, groups) = _compactGroups(details);
  if (groups.isEmpty) return title.isEmpty ? const [] : [title];
  return [title, for (final g in groups) g.render()];
}

/// The entry title plus its services grouped (ten visa lines for ten
/// travellers become one group carrying all ten names).
(String, List<_ServiceGroup>) _compactGroups(String details) {
  // Join indented continuations back onto their service line.
  final raw = <String>[];
  for (final line in details.split('\n')) {
    if (line.trim().isEmpty) continue;
    if (line.startsWith('   ') && raw.isNotEmpty) {
      raw[raw.length - 1] = '${raw.last} · ${line.trim()}';
    } else {
      raw.add(line.trim());
    }
  }
  if (raw.isEmpty) return ('', const []);
  if (raw.length == 1) return (_shortenLine(raw.single), const []);

  var title = _shortenLine(raw.first);
  // "Invoice MF-INV-… — Gill Travel": the party is the statement's
  // own heading, said once at the top, not on every entry.
  if (title.startsWith('Invoice ') && title.contains(' — ')) {
    title = title.split(' — ').first;
  }
  final groups = <String, _ServiceGroup>{};
  final order = <String>[];
  for (final line in raw.skip(1)) {
    final g = _parseService(line);
    final key = g.key;
    if (groups.containsKey(key)) {
      groups[key]!.absorb(g);
    } else {
      groups[key] = g;
      order.add(key);
    }
  }
  return (title, [for (final k in order) groups[k]!]);
}

const _noiseLabels = {
  'gender', 'dob', 'date of birth', 'nationality', 'age',
  'passport', 'passport number', 'passport expiry', 'expiry',
  'vendor', 'supplier', 'calculation',
};
const _personLabels = {
  'traveller', 'travellers', 'traveller name', 'passenger',
  'passenger name', 'guest', 'guests', 'name',
};
const _shortLabels = {
  'check-in': 'In', 'check in': 'In', 'check-out': 'Out',
  'check out': 'Out', 'hotel confirmation number': 'Conf',
  'confirmation number': 'Conf', 'flight number': 'Flight',
  'departure date': 'Date', 'travel date': 'Date',
  'room type': 'Room', 'vehicle type': 'Vehicle',
  'visa type': 'Type', 'duration': 'Stay',
};

String _shortenLine(String line) {
  final kept = <String>[];
  for (final seg in line.split(' · ')) {
    final s = seg.trim();
    if (s.isEmpty) continue;
    final label = s.contains(':') ? s.split(':').first.trim().toLowerCase() : '';
    if (_noiseLabels.contains(label)) continue;
    kept.add(s);
  }
  return kept.join(' · ');
}

String _shortCalc(String s) {
  final m = RegExp(r'(SAR|PKR|USD|Rs)\s*([\d,]+)\s+per\s+(person|vehicle|room)')
      .firstMatch(s);
  if (m == null) return '';
  final per = m.group(3) == 'person' ? 'person' : m.group(3);
  return '${m.group(1)} ${m.group(2)}/$per';
}

class _ServiceGroup {
  _ServiceGroup(this.heading, this.facts, this.names, this.count, this.calc);
  final String heading;
  final List<String> facts;
  final List<String> names;
  int count;
  final String calc;

  String get key => '$heading|${facts.join('|')}|$calc';

  void absorb(_ServiceGroup other) {
    count += other.count;
    for (final n in other.names) {
      if (!names.contains(n)) names.add(n);
    }
  }

  String render() {
    final head = count > 1 ? '$heading ×$count' : heading;
    final parts = <String>[
      if (names.isNotEmpty) names.join(', '),
      ...facts,
      if (calc.isNotEmpty) calc,
    ];
    return parts.isEmpty ? head : '$head — ${parts.join(' · ')}';
  }
}

_ServiceGroup _parseService(String line) {
  final segments = [for (final s in line.split(' · ')) s.trim()]
    ..removeWhere((s) => s.isEmpty);
  if (segments.isEmpty) return _ServiceGroup(line, const [], const [], 1, '');
  var heading = segments.first;
  var count = 1;
  final qty = RegExp(r'^(\d+)\s*×\s*(.+)$').firstMatch(heading);
  if (qty != null) {
    count = int.tryParse(qty.group(1)!) ?? 1;
    heading = qty.group(2)!.trim();
  }
  final names = <String>[];
  final facts = <String>[];
  var calc = '';
  final kind = heading.toLowerCase();
  // "Umrah Visa — Muhammad Shafay": the name is a traveller, not part
  // of the heading. "Hotel — Badar Al Maasa" stays whole.
  if (heading.contains(' — ') &&
      (kind.contains('visa') || kind.contains('ticket'))) {
    final bits = heading.split(' — ');
    heading = bits.first.trim();
    names.add(bits.skip(1).join(' — ').trim());
  }
  void addFact(String f) {
    if (f.isNotEmpty && !facts.contains(f)) facts.add(f);
  }

  for (final seg in segments.skip(1)) {
    // Unlabelled register facts from older lines.
    final trav = RegExp(r'^Traveller\s+\d+\s+(.+)$').firstMatch(seg);
    if (trav != null) {
      names.add(trav.group(1)!.trim());
      continue;
    }
    if (RegExp(r'^(Passport|Gender|DOB|Nationality)\b').hasMatch(seg)) {
      continue;
    }
    if (seg.startsWith('Calculation')) {
      calc = _shortCalc(seg);
      continue;
    }
    if (!seg.contains(':')) {
      addFact(seg);
      continue;
    }
    final label = seg.split(':').first.trim();
    final value = seg.split(':').skip(1).join(':').trim();
    final lower = label.toLowerCase();
    if (_noiseLabels.contains(lower)) {
      if (lower == 'calculation') calc = _shortCalc(value);
      continue;
    }
    if (_personLabels.contains(lower)) {
      // A count ("3 persons") is a fact; names are travellers.
      if (RegExp(r'^\d+\s*(persons?|adults?|pax)').hasMatch(value)) {
        addFact(value);
      } else {
        for (final n in value.split(RegExp(r',\s*'))) {
          if (n.trim().isNotEmpty && !names.contains(n.trim())) {
            names.add(n.trim());
          }
        }
      }
      continue;
    }
    if (lower == 'details') {
      // The entered wording: hotel/airline name — keep it bare.
      addFact(value);
      continue;
    }
    if (lower == 'cost') {
      calc = _shortCalc(value);
      if (calc.isEmpty) addFact(value);
      continue;
    }
    // A fact the heading already says is not said again.
    if (heading.toLowerCase().contains(value.toLowerCase()) &&
        value.length > 3) {
      continue;
    }
    addFact('${_shortLabels[lower] ?? label}: $value');
  }
  return _ServiceGroup(heading, facts, names, count, calc);
}

/// Owner chose Sample 4 "Minimal Luxury" (21 Dec): the detail reads
/// as complete flowing sentences, never broken fragments — "The
/// group stayed at Badar Al Maasa in Makkah in double-sharing rooms,
/// checking in on 24 December 2026 and checking out on 28 December
/// 2026." Built from the same grouped services as the compact
/// lines, so nothing identifying is dropped and no register noise
/// (passport/gender/DOB) returns. Returns (title, body sentences).

/// The narration a person actually wrote on the entry, if any.
/// Owner, 22 Dec: a JV payment of 82,795 carried the written
/// narration "refund processed into Gill Travel…" but the
/// statement printed the auto sentence "a payment … was received
/// and has been adjusted against the outstanding balance". What
/// was written is what shows; the auto sentence is only for an
/// entry whose narration was left empty. Auto-built descriptions
/// (invoice heading, "Payment received — bank", cost lines, the
/// voucher label itself) are not manual narration.
String _manualNarration(String details, String voucherLabel,
    {required bool hasServices}) {
  final first = details.split('\n').first.trim();
  if (first.isEmpty) return '';
  // Posting description rides after the auto invoice heading:
  // "Invoice MF-INV-… — Gill Travel (MF-POST-…) — <written>".
  if (first.startsWith('Invoice ')) {
    final parts = first.split(' — ');
    return parts.length >= 3 ? parts.skip(2).join(' — ').trim() : '';
  }
  if (hasServices) return '';
  final lower = first.toLowerCase();
  const autoStarts = [
    'payment received', 'cost of invoice', 'backend cost', 'tax on ',
    'sale invoice', 'customer receipt', 'vendor bill', 'vendor payment',
  ];
  if (autoStarts.any(lower.startsWith)) return '';
  if (lower == voucherLabel.trim().toLowerCase()) return '';
  // Voucher form appends "· via <method> · Ref: <ref>"; the journal
  // appends "— <party> (<account>) — Ref <ref> — (compound <ref>)".
  // Strip those auto tails, keep the written words whole.
  var core = first
      .split(' · ')
      .where((seg) =>
          !seg.trim().toLowerCase().startsWith('via ') &&
          !seg.trim().toLowerCase().startsWith('ref:'))
      .join(' · ')
      .trim();
  final dash = core.split(' — ');
  while (dash.length > 1 &&
      (dash.last.trim().startsWith('(compound') ||
          dash.last.trim().toLowerCase().startsWith('ref ') ||
          (dash.last.contains('(') && dash.last.trim().endsWith(')')))) {
    dash.removeLast();
  }
  core = dash.join(' — ').trim();
  if (core.isEmpty || core.toLowerCase() == voucherLabel.trim().toLowerCase()) {
    return '';
  }
  return core;
}

String _asSentence(String text) =>
    text.endsWith('.') ? text : '$text.';

/// Where a sentence ends and the next begins. The dot of "Mrs. Test" or
/// "T. Test" is no end: her title stood at the end of the row before, as if
/// it were the other traveller's.
final _sentenceEnd =
    RegExp(r'(?<=\.)(?<!\b(?:Mr|Mrs|Ms|Dr|Md|[A-Z])\.)\s+');

/// The rows [sentence] takes on the paper. The end of a page never cuts a
/// row, so one that names a whole group goes on in further rows, broken
/// after a comma: a row of 150 names fitted on no page, and the whole
/// statement failed.
List<String> _rowsOf(String sentence) {
  const width = 500;
  if (sentence.length <= 2 * width) return [sentence];
  final rows = <String>[];
  var rest = sentence;
  while (rest.length > width) {
    var end = rest.lastIndexOf(', ', width);
    if (end < 0) end = rest.lastIndexOf(' ', width);
    // A word longer than a row is cut where the row ends.
    end = end < 1 ? width : end + 1;
    rows.add(rest.substring(0, end).trimRight());
    rest = rest.substring(end).trimLeft();
  }
  return [...rows, if (rest.isNotEmpty) rest];
}

final _costBillHead = RegExp(
    r'^(Reversal of vendor|Vendor) bill .+ · Against invoice ');

/// A vendor's cost bill, told word for word as the screen and the Excel
/// tell it (costStatementDetails): the service with its travellers, then
/// the cost. Read as a line we sold, "Visa — Umrah Visa · Saudi Arabia —
/// A, B" gave the visa type as the traveller, named nobody and counted one
/// traveller for any number (22 Dec). Null for every other entry.
(String, String)? _costBillNarrative(String details) {
  final lines = [
    for (final l in details.split('\n'))
      if (l.trim().isNotEmpty) l.trim(),
  ];
  if (lines.isEmpty || !_costBillHead.hasMatch(lines.first)) return null;
  final reversed = lines.removeAt(0).startsWith('Reversal');
  // "Visa — Umrah Visa · Saudi Arabia" and "Visa: Umrah visa - Adult x 2"
  // are both headed "Visa"; a bill for two services names both.
  final title = {
    for (final l in lines)
      if (!l.startsWith('Cost: ')) l.split(' — ').first.split(': ').first,
  }.join(' · ');
  if (title.isEmpty) return null;
  return (
    reversed ? 'Reversal — $title' : title,
    [
      for (final l in lines)
        if (l != title) _asSentence(l),
    ].join(' '),
  );
}

(String, String) statementEntryNarrative(
  String details, {
  String voucherLabel = '',
  num amount = 0,
  String currency = 'Rs',
  String partyName = '',
}) {
  if (_costBillNarrative(details) case final bill?) return bill;
  final (rawTitle, groups) = _compactGroups(details);
  final manual = _manualNarration(details, voucherLabel,
      hasServices: groups.isNotEmpty);
  if (groups.isEmpty) {
    // Written narration wins over every auto sentence.
    if (manual.isNotEmpty) {
      return (
        voucherLabel.isEmpty ? 'Entry' : voucherLabel,
        _asSentence(manual),
      );
    }
    // A payment / receipt / journal line: one flowing sentence.
    final text = rawTitle.trim();
    final lower = voucherLabel.toLowerCase();
    if (amount != 0 &&
        (lower.contains('receipt') ||
            lower.contains('payment') ||
            text.toLowerCase().startsWith('payment'))) {
      var through = '';
      var ref = '';
      for (final seg in text.split(' · ')) {
        final s = seg.trim();
        if (s.toLowerCase().startsWith('payment received')) {
          final bank = s.split(' — ').skip(1).join(' — ').trim();
          if (bank.isNotEmpty) through = ' through $bank';
        } else if (s.toLowerCase().startsWith('ref:')) {
          ref = ' against reference ${s.split(':').skip(1).join(':').trim()}';
        } else if (through.isEmpty && s.contains('Bank')) {
          through = ' through $s';
        }
      }
      final party = partyName.isEmpty ? 'the account' : partyName;
      return (
        'Payment received',
        'A payment of $currency ${_rs(amount.abs())} was received'
            '$through$ref and has been adjusted against the '
            'outstanding balance of $party.',
      );
    }
    if (text.isEmpty) return (voucherLabel, '');
    final body = text.endsWith('.') ? text : '$text.';
    return (_entryTitle(text, groups), body);
  }
  final sentences = [
    if (manual.isNotEmpty) _asSentence(manual),
    for (final g in groups) _groupSentence(g),
  ];
  return (_entryTitle(rawTitle, groups), sentences.join(' '));
}

/// A payment as one plain sentence: all of its money, how it came, its
/// reference and who paid; then what somebody wrote besides. The invoices it
/// went on stand under it as tags.
(String, String) paymentNarrative(
  StatementLine l, {
  required String currency,
  required bool received,
}) {
  final said = paymentFacts(l.details);
  final amount = l.credit != 0 ? l.credit : l.debit;
  final part = l.partOfWords(currency);
  return (
    received ? 'Payment received' : 'Payment made',
    '$currency ${_rs(amount)}'
        // A paper in rupees also says the riyals that came.
        '${said.inCurrency.isEmpty || said.inCurrency.startsWith(currency) ? '' : ' (${said.inCurrency})'}'
        ' was ${received ? 'received' : 'paid'}'
        '${said.method.isEmpty ? '' : ' by ${said.method}'}'
        '${said.reference.isEmpty ? '' : ', reference ${said.reference}'}'
        '${said.payer.isEmpty ? '' : ', paid by ${said.payer}'}.'
        '${part.isEmpty ? '' : ' $part.'}'
        '${said.more.isEmpty ? '' : ' ${_asSentence(said.more)}'}',
  );
}

String _countWord(int n) => switch (n) {
      1 => 'one',
      2 => 'two',
      3 => 'three',
      4 => 'four',
      5 => 'five',
      6 => 'six',
      7 => 'seven',
      8 => 'eight',
      9 => 'nine',
      10 => 'ten',
      11 => 'eleven',
      12 => 'twelve',
      _ => '$n',
    };

String _namesPhrase(List<String> names) {
  if (names.isEmpty) return '';
  if (names.length == 1) return names.single;
  return '${names.take(names.length - 1).join(', ')} and ${names.last}';
}

String _entryTitle(String rawTitle, List<_ServiceGroup> groups) {
  if (groups.isEmpty) {
    final t = rawTitle.split(' · ').first.split(' — ').first.trim();
    return t.isEmpty ? 'Entry' : t;
  }
  bool has(String word) =>
      groups.any((g) => g.heading.toLowerCase().contains(word));
  final visa = groups.where((g) => g.heading.toLowerCase().contains('visa'));
  final travellers = visa.fold<int>(0, (s, g) => s + g.count);
  final kinds = [
    if (has('visa')) 'visa',
    if (has('hotel')) 'hotel',
    if (has('ticket')) 'ticket',
    if (has('transport')) 'transport',
  ];
  if (kinds.length >= 3 && travellers > 0) {
    // Only call it an Umrah package when an Umrah visa was entered;
    // a Dubai visit visa with hotel and ticket is not one.
    final umrah = visa.any((g) => _visaName(g).toLowerCase().contains('umrah'));
    return umrah
        ? 'Complete Umrah package for ${_countWord(travellers)} travellers'
        : 'Complete package for ${_countWord(travellers)} travellers';
  }
  if (kinds.length == 1 && kinds.single == 'visa' && travellers > 0) {
    final name = _visaName(visa.first);
    return travellers == 1
        ? '$name for one traveller'
        : '${_pluralVisa(name)} for ${_countWord(travellers)} travellers';
  }
  if (has('hotel') && has('transport') && kinds.length == 2) {
    final hotel = groups.firstWhere(
        (g) => g.heading.toLowerCase().contains('hotel'));
    final city = hotel.facts.join(' ').contains('Madinah')
        ? 'Madinah'
        : hotel.facts.join(' ').contains('Makkah')
            ? 'Makkah'
            : '';
    return city.isEmpty
        ? 'Hotel stay with transport'
        : '$city hotel stay with transport';
  }
  if (kinds.length == 1 && kinds.single == 'ticket') {
    final names = groups.fold<int>(0, (s, g) => s + g.names.length);
    return names > 1
        ? 'Air tickets for ${_countWord(names)} passengers'
        : 'Air ticket';
  }
  if (kinds.length == 1 && kinds.single == 'hotel') return 'Hotel stay';
  if (kinds.length == 1 && kinds.single == 'transport') return 'Transport';
  // Mixed services: name them plainly.
  final labels = <String>[];
  for (final g in groups) {
    final h = g.heading.split(' — ').first.trim();
    if (!labels.contains(h)) labels.add(h);
  }
  return labels.join(' · ');
}

Map<String, String> _factMap(_ServiceGroup g) {
  final map = <String, String>{};
  final bare = <String>[];
  for (final f in g.facts) {
    if (f.contains(':')) {
      map[f.split(':').first.trim().toLowerCase()] =
          f.split(':').skip(1).join(':').trim();
    } else {
      bare.add(f);
    }
  }
  if (bare.isNotEmpty) map['_bare'] = bare.join(' · ');
  return map;
}

String _longDate(String s) {
  final m = RegExp(r'^(\d{1,2})\s+([A-Za-z]{3,9})\s+(\d{4})$')
      .firstMatch(s.trim());
  if (m == null) return s.trim();
  const months = {
    'jan': 'January', 'feb': 'February', 'mar': 'March', 'apr': 'April',
    'may': 'May', 'jun': 'June', 'jul': 'July', 'aug': 'August',
    'sep': 'September', 'oct': 'October', 'nov': 'November',
    'dec': 'December',
  };
  final month = months[m.group(2)!.toLowerCase().substring(0, 3)];
  if (month == null) return s.trim();
  return '${m.group(1)!.padLeft(2, '0')} $month ${m.group(3)}';
}


/// The visa as it was entered — "Dubai visa", "visit visa Dubai",
/// "Umrah Visa" — never assumed. Owner, 22 Dec: a Dubai visa was
/// narrated as "Umrah visas were issued" because the sentence was
/// hardcoded. The entered heading wins, then the entered visa
/// type, then the country; plain "Visa" when nothing was entered.
String _visaName(_ServiceGroup g) {
  final heading = g.heading.split(' — ').first.trim();
  if (heading.toLowerCase() != 'visa' &&
      heading.toLowerCase().contains('visa')) {
    return heading;
  }
  final facts = _factMap(g);
  final type = (facts['type'] ?? '').trim();
  if (type.isNotEmpty) {
    final named = type.toLowerCase().contains('visa') ? type : '$type visa';
    return named[0].toUpperCase() + named.substring(1);
  }
  final country = (facts['country'] ?? '').trim();
  if (country.isNotEmpty) return '$country visa';
  return heading.isEmpty ? 'Visa' : heading;
}

String _pluralVisa(String name) {
  final lower = name.toLowerCase();
  if (lower.endsWith('visa')) {
    return '${name.substring(0, name.length - 4)}visas';
  }
  // "visit visa Dubai" -> "visit visas Dubai".
  final at = lower.indexOf(' visa ');
  if (at >= 0) return '${name.substring(0, at + 5)}s${name.substring(at + 5)}';
  return '${name}s';
}

String _groupSentence(_ServiceGroup g) {
  final heading = g.heading;
  final kind = heading.toLowerCase();
  final facts = _factMap(g);
  final bare = facts.remove('_bare') ?? '';
  String fact(List<String> keys) {
    for (final k in keys) {
      final v = facts[k];
      if (v != null && v.isNotEmpty) return v;
    }
    return '';
  }

  if (kind.contains('visa')) {
    final n = g.count;
    final who = n == 1 ? 'one traveller' : '${_countWord(n)} travellers';
    final names = g.names.isEmpty ? '' : ' — ${_namesPhrase(g.names)} —';
    final rate = g.calc.isEmpty
        ? ''
        : ' at ${g.calc.replaceAll('/person', ' per person')}';
    final name = _visaName(g);
    // The entered type is in the name now; do not say it twice.
    final type = fact(['type']);
    final extra = [
      if (type.isNotEmpty &&
          !name.toLowerCase().contains(type.toLowerCase()))
        type,
      if (fact(['stay']).isNotEmpty) 'for ${fact(['stay'])}',
    ].join(' ');
    final issued = n == 1
        ? '$name was issued'
        : '${_pluralVisa(name)} were issued';
    return '$issued for $who$names$rate'
        '${extra.isEmpty ? '' : ', $extra'}.';
  }
  if (kind.contains('hotel')) {
    final name = heading.contains(' — ')
        ? heading.split(' — ').skip(1).join(' — ').trim()
        : (bare.isNotEmpty ? bare.split(' · ').first : '');
    final room = fact(['room']);
    final checkIn = fact(['in']);
    final checkOut = fact(['out']);
    final nights = fact(['nights']);
    final persons = g.facts.firstWhere(
        (f) => RegExp(r'^\d+\s*persons?$').hasMatch(f),
        orElse: () => '');
    final guests = g.names.isNotEmpty
        ? _namesPhrase(g.names)
        : persons.isNotEmpty
            ? '${_countWord(int.parse(persons.split(' ').first))} guests'.replaceFirstMapped(RegExp(r'^.'), (m) => m.group(0)!.toUpperCase())
            : 'The group';
    final stay = name.isEmpty ? 'stayed at the hotel' : 'stayed at $name';
    // The room count is said when the line carries it (owner, 22
    // Dec): "in 15 quad rooms", "in 15 rooms" with no type; the type
    // alone as before when there is no count.
    final roomCount = RegExp(r'^\d+$').hasMatch(fact(['rooms']).trim())
        ? int.parse(fact(['rooms']).trim())
        : 0;
    final countWord = roomCount > 0 ? '$roomCount ' : '';
    final roomText = room.isEmpty
        ? (roomCount > 0
            ? ' in $roomCount room${roomCount == 1 ? '' : 's'}'
            : '')
        : ' in $countWord${room.toLowerCase().replaceAll(' sharing', '-sharing')}${room.toLowerCase().contains('room') ? '' : (roomCount == 1 ? ' room' : ' rooms')}';
    final dates = checkIn.isNotEmpty && checkOut.isNotEmpty
        ? ', checking in on ${_longDate(checkIn)} and checking out '
            'on ${_longDate(checkOut)}'
        : checkIn.isNotEmpty
            ? ', checking in on ${_longDate(checkIn)}'
            : '';
    final nightsText = nights.isEmpty
        ? ''
        : ', ${RegExp(r'^\d+$').hasMatch(nights.trim()) ? '${nights.trim()} nights' : nights.toLowerCase()} in total';
    return '$guests $stay$roomText$dates$nightsText.';
  }
  if (kind.contains('ticket')) {
    final names = g.names.isEmpty ? 'the passengers' : _namesPhrase(g.names);
    final airline = fact(['airline']);
    final flight = fact(['flight']);
    final route = fact(['route']);
    final date = fact(['date']);
    final on = [
      if (airline.isNotEmpty) airline,
      if (flight.isNotEmpty) 'flight $flight',
    ].join(' ');
    final routeText = route.isEmpty
        ? ''
        : ' from ${route.replaceAll(' \u2192 ', ' to ')}';
    final dateText = date.isEmpty ? '' : ', departing on ${_longDate(date)}';
    return 'Air tickets were issued for $names'
        '${on.isEmpty ? '' : ' on $on'}$routeText$dateText.';
  }
  if (kind.contains('transport')) {
    final vehicle = fact(['vehicle']);
    final route = fact(['route']);
    final date = fact(['date']);
    final who = g.names.isNotEmpty ? _namesPhrase(g.names) : 'the guests';
    final v = vehicle.isEmpty ? 'A vehicle' : 'A $vehicle';
    final routeText = route.isEmpty
        ? ''
        : ' from ${route.replaceAll(' \u2192 ', ' to ')}';
    final dateText = date.isEmpty ? '' : ' on ${_longDate(date)}';
    return '$v transferred $who$routeText$dateText.';
  }
  // Any other service: heading plus its facts as one sentence.
  final parts = <String>[
    if (g.names.isNotEmpty) 'for ${_namesPhrase(g.names)}',
    ...g.facts,
    if (g.calc.isNotEmpty) g.calc.replaceAll('/person', ' per person'),
  ];
  final head = g.count > 1 ? '$heading ×${g.count}' : heading;
  return parts.isEmpty ? '$head.' : '$head — ${parts.join(', ')}.';
}


/// The detail of an entry with every rupee figure taken out, for a
/// statement printed in the currency the entry was recorded in: the
/// SAR working stays ("SAR 310 x 2 = SAR 620"), the rupee equivalent
/// and the rate it was converted at do not (owner, 22 Dec), nor what
/// they leave behind: an "=", an empty bracket, "on account", a label
/// with nothing after it. A part of the text that holds neither is not
/// touched.
String stripRupeeFigures(String details) => [
      for (final line in details.split('\n')) ?_withoutRupees(line),
    ].join('\n');

/// One line of a detail, its own indent kept: that is how the compact
/// lines know the facts of a service from the next service. Null when
/// rupees were all it held.
String? _withoutRupees(String line) {
  final text = line.trimLeft();
  final parts = [
    for (final part in text.split(' · ')) ?_partWithoutRupees(part),
  ];
  return parts.isEmpty
      ? null
      : line.substring(0, line.length - text.length) + parts.join(' · ');
}

String? _partWithoutRupees(String part) {
  if (_rateFact.hasMatch(part)) return null;
  var s = part
      .replaceAll(_rupeesPerUnit, '')
      .replaceAll(_rupeesFirst, '')
      .replaceAll(_rupees, '')
      .replaceAllMapped(_amountAtRate, (m) => m[1]!)
      .replaceAll(_rateAlone, '')
      .replaceAllMapped(_invoiceRate, (m) => m[1]!);
  if (s == part) return part;
  s = s
      .replaceAll(RegExp(r'\(\s*\)'), '')
      .replaceAll(RegExp(r'\s*=(?=\s*(?:[).,;—]|$))'), '')
      .replaceAll(RegExp(r'—\s*(?=—)|^[\s—/=]+|[\s—/=]+$'), '')
      .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
      .replaceAllMapped(RegExp(r' +([).,;])'), (m) => m[1]!)
      .trim();
  return s.isEmpty || RegExp(r'^[^:—]{1,40}:$').hasMatch(s) ? null : s;
}

const _figure = r'\d+(?:,\d+)*(?:\.\d+)?';
const _rupeeFigure =
    '\\b(?:[Pp][Kk][Rr]|[Rr][Ss]\\.?)\\s*$_figure(?:\\s?/-)?';

/// After a rate the number has ended: "at 77 =" and "at 77, …" are
/// rates; "at 10:30", "at 2 hotels" and "at 14%" are not.
const _ends = r'(?!(?:[,.]?\d)*(?:\s*[A-Za-z:%]|[/-]))';

/// "Rate of exchange: SAR 1 = PKR 77 (…)": a fact of its own.
final _rateFact = RegExp(
    r'^\s*(?:ROE|(?:rate of )?exchange(?: rate)?)\s*:',
    caseSensitive: false);

/// "at Rs 77 per SAR 1", "1 SAR = PKR 77".
final _rupeesPerUnit = RegExp('(?:\\bat\\s+)?(?:'
    '$_rupeeFigure\\s*(?:per|/)\\s*(?:1\\s*)?[A-Z]{3}\\b'
    '(?:\\s*1(?![\\d,.]))?(?!\\s*\\d)'
    '|\\b(?:1\\s*[A-Z]{3}|[A-Z]{3}\\s*1)\\s*=\\s*$_rupeeFigure)');

/// "PKR 45,000 = SAR 584.42": the riyals stay.
final _rupeesFirst = RegExp('$_rupeeFigure\\s*=\\s*(?=[A-Z]{3}\\s*\\d)');

/// "PKR 47,740", "PKR 47,740 @ 77", "at Rs 77", "PKR 93,960 on account".
final _rupees = RegExp('(?:\\bat\\s+|@\\s*)?$_rupeeFigure'
    '(?:\\s*(?:@|\\bat\\b)\\s*(?:ROE\\s*)?$_figure$_ends)?'
    '(?:\\s+on account\\b(?! of))?');

/// "SAR 620 at 77", "SAR 400 at ROE 77.5", "SAR 100 received at 77".
final _amountAtRate = RegExp(
    '(\\b[A-Z]{3}\\s?$_figure(?:\\s+(?:received|paid|billed|booked))?)\\s+at\\s+'
    '(?:(?:the\\s+)?(?:ROE|rate)(?:\\s+of)?\\s+)?$_figure$_ends');

/// "at ROE 77", "ROE 77", "@ 77", wherever they stand.
final _rateAlone =
    RegExp('(?:\\bat\\s+)?\\bROE\\s*:?\\s*$_figure|@\\s*$_figure$_ends');

/// "cleared at the invoice rate 75".
final _invoiceRate = RegExp('(\\binvoice rate)\\s+$_figure');

/// How many invoices of a payment stand in one row of the paper, and how one
/// of them is drawn: a small box, as on the screen.
const _tagsInRow = 2;
pw.Widget _tagBox(String text) => pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: pw.BoxDecoration(
        color: _panel,
        borderRadius: pw.BorderRadius.circular(3),
        border: pw.Border.all(color: mfAccentSoft, width: 0.5),
      ),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 7.6,
          color: mfNavy,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    );

Future<Uint8List> buildPartyStatementPdfBytes({
  required Party party,
  required DateTime from,
  required DateTime to,
  required String scopeLabel, // e.g. 'Visa services' / 'All departments'
  required num opening,
  required List<StatementLine> lines,
  required List<num> aging, // 0-30 / 31-60 / 61-90 / 90+
  Map<String, dynamic>? docSettings,
  FxStatement? fx,
  String subHead = '',
  String printCurrency = 'PKR',
  double printRate = 0,
  // Print columns (owner, 26 Dec): unticked parts leave the paper —
  // 'details', 'debit', 'credit', 'balance', 'summary'. Date and the
  // entry title always show.
  Set<String> hiddenColumns = const {},
}) async {
  // Printed in another currency at a rate the operator gave: every
  // rupee figure is divided by it, so the paper closes as the books do.
  // The ledger is untouched; this is a print, and the note under the
  // heading says the rate.
  final converted = printCurrency != 'PKR' && printRate > 0;
  // Printed as recorded, with no rate (owner, 22 Dec): a SAR statement
  // shows the actual SAR amount of every SAR entry, opening to closing,
  // and no rupee figure anywhere. Only while that is the whole account:
  // what such a paper leaves out would still be owed or paid.
  final nativeFx = !converted &&
      printCurrency != 'PKR' &&
      fx != null &&
      fx.currency == printCurrency &&
      fx.whole;
  final cur = converted || nativeFx ? printCurrency : 'Rs';
  if (converted) {
    num c(num v) => money2(v / printRate);
    opening = c(opening);
    aging = [for (final a in aging) c(a)];
    lines = [
      for (final l in lines)
        StatementLine(
          date: l.date,
          voucherLabel: l.voucherLabel,
          ref: l.ref,
          details: l.details,
          debit: c(l.debit),
          credit: c(l.credit),
          balance: c(l.balance),
          invoiceNo: l.invoiceNo,
          passenger: l.passenger,
          service: l.service,
          payRef: l.payRef,
          payment: l.payment,
          tags: [
            for (final t in l.tags)
              (number: t.number, amountPkr: c(t.amountPkr)),
          ],
          wholePkr: c(l.wholePkr),
        ),
    ];
    fx = null;
  } else if (nativeFx) {
    opening = fx.opening;
    var bal = opening;
    lines = [
      for (final l in lines)
        if (l.fx != null && !l.fxPosting)
          StatementLine(
            date: l.date,
            voucherLabel: l.voucherLabel,
            ref: l.ref,
            details: stripRupeeFigures(l.details),
            debit: l.fx! > 0 ? l.fx! : 0,
            credit: l.fx! < 0 ? -l.fx! : 0,
            balance: bal += l.fx!,
            invoiceNo: l.invoiceNo,
            passenger: l.passenger,
            service: l.service,
            payRef: l.payRef,
            payment: l.payment,
            tags: [
              for (final (i, t) in l.tags.indexed)
                if (i < l.tagsFx.length)
                  (number: t.number, amountPkr: l.tagsFx[i]),
            ],
            wholePkr: l.wholeFx,
          ),
    ];
    fx = null;
  }
  final logo = await mfLogoImage();
  docSettings ??= await mfDocSettings();
  final doc = pw.Document(
    title: 'Account Statement — ${party.name}',
    author: 'MavensFly Travel And Tours Pvt Ltd',
    theme: await mfDocTheme(),
  );

  final totalDebit = lines.fold<num>(0, (acc, l) => acc + l.debit);
  final totalCredit = lines.fold<num>(0, (acc, l) => acc + l.credit);
  final closing = lines.isEmpty ? opening : lines.last.balance;
  final whose = closingWords(party, closing);
  final isAgent = party.isAgent;
  final stmtNo =
      'MF-STM-${DateFormat('yyMMdd').format(DateTime.now())}-'
      '${DateTime.now().millisecondsSinceEpoch % 10000}';
  String setting(String key, String fallback) {
    final v = (docSettings?[key] as String?)?.trim();
    return (v == null || v.isEmpty) ? fallback : v;
  }

  // Sample 4 "Minimal Luxury" (owner chose it 21 Dec): white
  // space, thin gold hairlines, elegant labels, one entry one
  // block with flowing-sentence detail. No giant table — entries
  // are plain rows, so layout stays linear however long the
  // statement is (the 20 Dec "Page Unresponsive" fix).
  const gold = PdfColor.fromInt(0xFFC9A961);
  const green = PdfColor.fromInt(0xFF1F7A4D);
  pw.TextStyle labelStyle({PdfColor color = gold}) => pw.TextStyle(
        fontSize: 6.8,
        color: color,
        letterSpacing: 1.4,
        fontWeight: pw.FontWeight.bold,
      );
  pw.Widget goldRule() => pw.Container(height: 0.9, color: gold);

  pw.Widget summaryStrip(List<(String, String)> items) => pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          for (final (l, v) in items)
            pw.Expanded(
              child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(l, style: labelStyle()),
                pw.SizedBox(height: 3),
                pw.Text(
                  v,
                  style: pw.TextStyle(
                    fontSize: 12,
                    color: mfNavy,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
              ),
            ),
        ],
      );

  // One entry, one small table: date | title + flowing sentences
  // | amount/balance, exactly the Sample 4 geometry. Sentence rows
  // split across pages so no half-page is left empty, and small
  // tables keep layout linear (20 Dec speed fix).
  pw.Widget entryTable(StatementLine l) {
    final amount = l.credit != 0 ? -l.credit : l.debit;
    final (title, body) = l.payment
        ? paymentNarrative(l, currency: cur, received: party.isReceivable)
        : statementEntryNarrative(
            l.details,
            voucherLabel: l.voucherLabel,
            amount: amount,
            currency: cur,
            partyName: party.name,
          );
    final sentences = [
      if (!hiddenColumns.contains('details') && body.isNotEmpty)
        for (final s in body.split(_sentenceEnd)) ..._rowsOf(s),
    ];
    pw.Widget cell(pw.Widget w,
            {double top = 0, double bottom = 0, double right = 0}) =>
        pw.Padding(
          padding: pw.EdgeInsets.only(top: top, bottom: bottom, right: right),
          child: w,
        );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 7.5),
      child: pw.Table(
        // A receipt's number needs 90, the widest amount 106. The sentences
        // keep the width they always had.
        columnWidths: const {
          0: pw.FixedColumnWidth(104),
          1: pw.FlexColumnWidth(),
          2: pw.FixedColumnWidth(110),
        },
        children: [
          pw.TableRow(children: [
            cell(
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    _d(l.date),
                    style: pw.TextStyle(
                      fontSize: 8.6,
                      color: mfNavy,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    l.voucherLabel,
                    style: pw.TextStyle(fontSize: 7.6, color: _grey),
                  ),
                  // A number stands in one piece, a long one in smaller
                  // letters: "MF-CRV-261223-201" over "554" is no number
                  // anybody can look up.
                  if (l.ref.isNotEmpty)
                    pw.FittedBox(
                      fit: pw.BoxFit.scaleDown,
                      alignment: pw.Alignment.centerLeft,
                      child: pw.Text(
                        l.ref,
                        style: pw.TextStyle(fontSize: 7.6, color: _grey),
                      ),
                    ),
                ],
              ),
              right: 8,
            ),
            cell(
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    title,
                    style: pw.TextStyle(
                      fontSize: 10.5,
                      color: mfNavy,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  if (sentences.isNotEmpty) ...[
                    pw.SizedBox(height: 3),
                    pw.Text(
                      sentences.first,
                      style: pw.TextStyle(
                        fontSize: 9,
                        color: mfInk,
                        lineSpacing: 2.2,
                      ),
                    ),
                  ],
                ],
              ),
              bottom: 1.5,
              right: 4,
            ),
            cell(
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  if (!((amount < 0 && hiddenColumns.contains('credit')) ||
                      (amount >= 0 && hiddenColumns.contains('debit'))))
                    pw.Text(
                    amount < 0
                        ? '− $cur ${_rs(-amount)}'
                        : '$cur ${_rs(amount)}',
                    textAlign: pw.TextAlign.right,
                    style: pw.TextStyle(
                      fontSize: 11,
                      color: amount < 0 ? green : mfNavy,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  if (fx != null)
                    pw.Text(
                      l.fx == null
                          ? 'Rs only'
                          : '${fx.currency} ${_rs(l.fx!)}',
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(fontSize: 7.8, color: _grey),
                    ),
                  // Running balance with EVERY entry, right under its
                  // amount (owner, 22 Dec). It used to sit beside the
                  // second sentence, so one-sentence entries — most
                  // payments — showed no balance at all, and the rest
                  // looked overwritten by the narration.
                  if (!hiddenColumns.contains('balance')) ...[
                  pw.SizedBox(height: 3),
                  pw.Text(
                    'Balance',
                    textAlign: pw.TextAlign.right,
                    style: pw.TextStyle(
                      fontSize: 6.8,
                      color: gold,
                      letterSpacing: 1.2,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    '$cur ${_rs(l.balance)}',
                    textAlign: pw.TextAlign.right,
                    style: pw.TextStyle(
                      fontSize: 9.5,
                      color: mfNavy,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  if (fx != null && l.fxBalance != null)
                    pw.Text(
                      '${fx.currency} ${_rs(l.fxBalance!)}',
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(fontSize: 7.8, color: _grey),
                    ),
                  ],
                ],
              ),
            ),
          ]),
          for (final sentence in sentences.skip(1))
            pw.TableRow(children: [
              pw.SizedBox(),
              cell(
                pw.Text(
                  sentence,
                  style: pw.TextStyle(
                    fontSize: 9,
                    color: mfInk,
                    lineSpacing: 2.2,
                  ),
                ),
                bottom: 1.5,
                right: 4,
              ),
              pw.SizedBox(),
            ]),
          // The invoices a payment went on, a few to a row: the end of a page
          // never cuts a row, and a payment may be on a hundred of them.
          for (var i = 0;
              !hiddenColumns.contains('details') && i < l.tags.length;
              i += _tagsInRow)
            pw.TableRow(children: [
              pw.SizedBox(),
              cell(
                pw.Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  children: [
                    for (final t in l.tags.skip(i).take(_tagsInRow))
                      _tagBox(paymentTagText(t)),
                  ],
                ),
                top: 3,
                bottom: 1,
                right: 4,
              ),
              pw.SizedBox(),
            ]),
        ],
      ),
    );
  }

  doc.addPage(
    pw.MultiPage(
      maxPages:
          10000, // owner: unlimited — a long statement/ledger must never die at page 20
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(38, 34, 38, 30),
      // Full premium header on page 1; a slim one after that, so a
      // long statement is entries, not repeated letterhead.
      header: (ctx) => ctx.pageNumber == 1
          ? pw.SizedBox()
          : pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    if (logo != null) pw.Image(logo, height: 30),
                    pw.Spacer(),
                    pw.Text(
                      '${isAgent ? 'AGENT' : 'CUSTOMER'} STATEMENT · ${party.name}',
                      style: pw.TextStyle(
                        fontSize: 9,
                        color: mfNavy,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 6),
                pw.Container(height: 0.9, color: gold),
                pw.SizedBox(height: 4),
              ],
            ),
      footer: (ctx) => pw.Column(
        children: [
          mfDocFooter(docSettings: docSettings),
          pw.SizedBox(height: 2),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 7, color: mfMuted),
            ),
          ),
        ],
      ),
      build: (ctx) => [
        // Sample 4 opening: logo + title, statement-for + closing.
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            if (logo != null)
              pw.Image(logo, height: 48)
            else
              pw.Text(
                'MAVENS FLY',
                style: pw.TextStyle(
                  fontSize: 15,
                  color: mfNavy,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 2,
                ),
              ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  isAgent
                      ? 'AGENT ACCOUNT STATEMENT'
                      : party.isCustomer
                          ? 'CUSTOMER ACCOUNT STATEMENT'
                          : 'ACCOUNT STATEMENT',
                  style: pw.TextStyle(
                    fontSize: 15,
                    color: mfNavy,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 1.6,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  '${_d(from)} — ${_d(to)} · $scopeLabel',
                  style: pw.TextStyle(fontSize: 8.4, color: _grey),
                ),
                pw.Text(
                  '$stmtNo · printed ${_d(DateTime.now())}',
                  style: pw.TextStyle(fontSize: 7.6, color: _grey),
                ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 10),
        pw.Container(height: 2.2, color: mfNavy),
        pw.SizedBox(height: 12),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('STATEMENT FOR', style: labelStyle(color: mfAccent)),
                pw.SizedBox(height: 2),
                pw.Text(
                  party.name,
                  style: pw.TextStyle(
                    fontSize: 17,
                    color: mfNavy,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  '${Party.labelFor(party.type)}'
                  '${party.phone.isEmpty ? '' : ' · ${party.phone}'}'
                  '${party.email.isEmpty ? '' : ' · ${party.email}'}',
                  style: pw.TextStyle(fontSize: 8.4, color: _grey),
                ),
                if (subHead.isNotEmpty)
                  pw.Text(
                    'Chart of Accounts: $subHead',
                    style: pw.TextStyle(fontSize: 8.4, color: _grey),
                  ),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text('CLOSING BALANCE',
                    style: labelStyle(color: mfAccent)),
                pw.SizedBox(height: 2),
                pw.Text(
                  '$cur ${_rs(whose.pkr)}',
                  style: pw.TextStyle(
                    fontSize: 17,
                    color: mfBlue,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  whose.words,
                  style: pw.TextStyle(fontSize: 8.4, color: _grey),
                ),
              ],
            ),
          ],
        ),
        if (converted || nativeFx) ...[
          pw.SizedBox(height: 6),
          pw.Text(
            nativeFx
                ? 'All amounts are in $printCurrency, exactly as recorded '
                    'on each entry.'
                : 'All amounts are shown in $printCurrency, converted from '
                    'Pakistani rupees at Rs ${printRate == printRate.roundToDouble() ? printRate.toStringAsFixed(0) : printRate} per $printCurrency 1.',
            style: pw.TextStyle(fontSize: 8, color: _grey),
          ),
        ],
        pw.SizedBox(height: 12),
        if (!hiddenColumns.contains('summary'))
        summaryStrip([
          ('OPENING', '$cur ${_rs(opening)}'),
          (
            isAgent || party.isCustomer ? 'INVOICED' : 'BILLED',
            '$cur ${_rs(totalDebit)}'
          ),
          (
            party.isReceivable ? 'RECEIVED' : 'PAID',
            '$cur ${_rs(totalCredit)}'
          ),
          ('CLOSING', '$cur ${_rs(closing)}'),
        ]),
        if (fx != null && !hiddenColumns.contains('summary')) ...[
          pw.SizedBox(height: 10),
          summaryStrip([
            ('OPENING (${fx.currency})', '${fx.currency} ${_rs(fx.opening)}'),
            ('BILLED (${fx.currency})', '${fx.currency} ${_rs(fx.billed)}'),
            ('PAID (${fx.currency})', '${fx.currency} ${_rs(fx.paid)}'),
            ('CLOSING (${fx.currency})', '${fx.currency} ${_rs(fx.closing)}'),
          ]),
          if (fx.pkrOnly > 0) ...[
            pw.SizedBox(height: 4),
            pw.Text(
              '${fx.pkrOnly} ${fx.pkrOnly == 1 ? 'entry was' : 'entries were'} '
              'recorded in rupees only (Rs ${_rs(fx.pkrOnlyPkr)}) and '
              '${fx.pkrOnly == 1 ? 'is' : 'are'} not in the '
              '${fx.currency} figures.',
              style: pw.TextStyle(fontSize: 7.5, color: _grey),
            ),
          ],
        ],
        pw.SizedBox(height: 10),
        goldRule(),
        pw.SizedBox(height: 6),
        if (lines.isEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 10),
            child: pw.Text(
              'No entries in this period. The balance brought forward '
              'of $cur ${_rs(opening)} remains unchanged.',
              style: pw.TextStyle(fontSize: 9, color: mfInk),
            ),
          ),
        for (final (i, l) in lines.indexed) ...[
          entryTable(l),
          if (i < lines.length - 1)
            pw.Container(height: 0.6, color: mfLine),
        ],
        pw.SizedBox(height: 8),
        goldRule(),
        pw.SizedBox(height: 10),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.end,
          children: [
            pw.Text(
              'Closing balance ${whose.words}:   ',
              style: pw.TextStyle(fontSize: 9.5, color: _grey),
            ),
            pw.Text(
              '$cur ${_rs(whose.pkr)}',
              style: pw.TextStyle(
                fontSize: 14,
                color: mfBlue,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ],
        ),
        if (!nativeFx) ...[
        pw.SizedBox(height: 12),
        // Aging strip (receivables view of the closing balance).
        pw.Text(
          'OUTSTANDING BY AGE',
          style: pw.TextStyle(
            fontSize: 7,
            color: gold,
            letterSpacing: 1.5,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 5),
        pw.Row(
          children: [
            for (final (label, v) in [
              ('0–30 days', aging[0]),
              ('31–60 days', aging[1]),
              ('61–90 days', aging[2]),
              ('90+ days', aging[3]),
            ])
              pw.Expanded(
                child: pw.Container(
                  margin: const pw.EdgeInsets.only(right: 8),
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: pw.BoxDecoration(
                    color: _panel,
                    borderRadius: pw.BorderRadius.circular(5),
                    border: pw.Border.all(color: mfAccentSoft, width: 0.5),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        label,
                        style: pw.TextStyle(fontSize: 6.5, color: _grey),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        '$cur ${_rs(v)}',
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          color: mfNavy,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        ],
        pw.SizedBox(height: 10),
        // Terms + signature.
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'TERMS',
                    style: pw.TextStyle(
                      fontSize: 7,
                      color: mfAccent,
                      letterSpacing: 1.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    setting('terms', kDefaultTerms),
                    style: pw.TextStyle(
                      fontSize: 7,
                      color: _grey,
                      lineSpacing: 2,
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(width: 24),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Container(width: 130, height: 0.8, color: mfNavy),
                pw.SizedBox(height: 3),
                pw.Text(
                  setting('signatureLabel', 'Authorized Signature'),
                  style: pw.TextStyle(fontSize: 7.5, color: _grey),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  );

  return doc.save();
}
