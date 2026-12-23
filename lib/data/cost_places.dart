/// Which service of an invoice each of its vendor costs paid for: the one
/// rule of the console, the same as the server's
/// (functions/cost-places.js). Both are held to one table,
/// tool/rules/fixtures/cost-line-of-bill.json: change the two together.
///
/// A cost bill (`<invoice>-COST-<n>`) says it in its own text,
/// ` — Line 3: <title>`: by the number the line had that day, and by its
/// title. A bill the Posting Center wrote for a changed cost
/// (`…-COST-E…`) before 22 December 2026, 18:28 in Pakistan, has the title
/// and no number. What stands in the books stays as it is, so it is read:
///
///  1. by the title, the longest that fits, for a line taken off the
///     invoice since moves the later ones up;
///  2. by the number, where titles are alike or none fits, unless another
///     standing cost of the same service has that line by its title;
///  3. without a number, by the bill whose place it took, which still says
///     its line; of two lines alike else the one that has no cost yet;
///  4. on an invoice of one service: that service, when it takes such a
///     cost and has none yet.
///
/// What cannot be told is a cost of the whole invoice. So is one that says
/// so itself: Costs and vendors, "A cost not listed above".
library;

import '../core/utils/format.dart' show moneyPkr;
import 'invoice_costs.dart';
import 'models/cms_models.dart';
import 'models/finance_models.dart';

/// Said on a cost entered as belonging to no service of its invoice, so
/// that it is never taken for the cost of one.
const kWholeInvoiceNote = 'For the whole invoice';

/// What is said of a cost of [amountPkr] that is for no one service.
String wholeInvoiceWords(num amountPkr) =>
    '${moneyPkr(amountPkr)} is posted '
    'for the whole invoice, not for one service';

/// What is said of the standing [bills] of one service, which takes one:
/// `2 costs stand on this service: PKR 77 and PKR 36,100.`
String twiceWords(List<FinTxn> bills, {String on = 'this service'}) =>
    '${bills.length} costs stand on $on: '
    '${bills.map((b) => moneyPkr(b.amountPkr)).join(' and ')}.';

final _tag = RegExp(r' — Line (\d+): ');

bool _saysWhole(FinTxn t) => t.description.contains(' — $kWholeInvoiceNote');

/// What stands after `-COST-`: a number, or E and the moment for a cost
/// that was changed in the Posting Center.
String _suffix(FinTxn t) => t.refNo.split('-COST-').last;

bool _fromPostingCenter(FinTxn t) => _suffix(t).startsWith('E');

/// Bills in the order they were posted, the changed ones last.
int _inOrder(InvoiceCostLine a, InvoiceCostLine b) {
  int n(FinTxn t) =>
      _fromPostingCenter(t) ? 1 << 30 : int.tryParse(_suffix(t)) ?? 0;
  final by = n(a.bill).compareTo(n(b.bill));
  return by != 0 ? by : a.bill.refNo.compareTo(b.bill.refNo);
}

/// The lines of [titles] that [words] begin with: the longest that fit,
/// for "Umrah visa" also begins the visa with a traveller's name after it.
List<int> _titled(List<String> titles, String words) {
  final said = '$words — ';
  var most = 1;
  var at = <int>[];
  for (final (i, title) in titles.indexed) {
    final t = title.trim();
    if (t.length < most || !said.startsWith('$t — ')) continue;
    if (t.length > most) at = [];
    most = t.length;
    at.add(i);
  }
  return at;
}

/// What a bill says: lines it names by their [title], [alike] ones among
/// which nothing tells it, and lines it names by the [number] alone.
typedef _Said = ({List<int> title, List<List<int>> alike, List<int> number});

class _Bill {
  _Bill(this.cost, this.said) : service = costServiceOf(cost.bill);
  final InvoiceCostLine cost;
  final _Said said;
  final String service;
  final lines = <int>{};
  bool get stands => !cost.reversed;
}

/// The vendor costs of one invoice and the services they are for.
class CostPlaces {
  /// [costs] are all cost bills of [invoice] ([invoiceCostLines]), those
  /// that are out as well: they say where the one that took their place
  /// belongs.
  CostPlaces(InvoiceDoc invoice, Iterable<InvoiceCostLine> costs)
    : this.ofLines(
        [for (final i in invoice.items) i.title],
        costs,
        dept: invoice.dept,
      );

  /// The same for any list of services with the [titles] of the invoice's
  /// lines, as the services of a booking.
  CostPlaces.ofLines(
    this.titles,
    Iterable<InvoiceCostLine> costs, {
    this.dept = '',
  }) {
    final all = [...costs]..sort(_inOrder);
    final bills = [for (final c in all) _Bill(c, _says(c.bill, all))];

    /// Another standing cost of the service of [b] is on [line].
    bool taken(int line, _Bill b) => bills.any(
      (x) =>
          x != b &&
          x.stands &&
          x.service == b.service &&
          x.lines.contains(line),
    );

    for (final b in bills) {
      b.lines.addAll(b.said.title);
    }
    for (final b in bills) {
      for (final fit in b.said.alike) {
        final free = fit
            .where((i) => !b.lines.contains(i) && !(b.stands && taken(i, b)))
            .firstOrNull;
        if (free != null) b.lines.add(free);
      }
    }
    final byNumber = [
      for (final b in bills)
        [
          for (final i in b.said.number)
            if (!(b.stands && taken(i, b))) i,
        ],
    ];
    for (final (k, b) in bills.indexed) {
      b.lines.addAll(byNumber[k]);
    }
    if (titles.length == 1) {
      final takes = costChoicesForLine(titles.single, fallback: dept).services;
      for (final b in bills) {
        final t = b.cost.bill;
        if (b.lines.isNotEmpty || _saysWhole(t)) continue;
        // What the Posting Center posts is always the cost of a service.
        if (!_fromPostingCenter(t) && !takes.contains(b.service)) continue;
        if (!(b.stands && taken(0, b))) b.lines.add(0);
      }
    }
    for (final b in bills) {
      _on[b.cost.bill.refNo] = [...b.lines]..sort();
      if (b.stands) standing.add(b.cost);
    }
  }

  final List<String> titles;
  final String dept;
  final _on = <String, List<int>>{};

  /// The costs that stand (not voided, not cancelled), as they were posted.
  final standing = <InvoiceCostLine>[];

  /// The lines (from 0) the bill of reference [ref] is for; none for a cost
  /// of the whole invoice.
  List<int> linesOf(String ref) => _on[ref] ?? const [];

  /// The standing costs of line [i].
  List<InvoiceCostLine> onLine(int i) => [
    for (final c in standing)
      if (linesOf(c.bill.refNo).contains(i)) c,
  ];

  /// The standing costs that are for no one service.
  List<InvoiceCostLine> get whole => [
    for (final c in standing)
      if (linesOf(c.bill.refNo).isEmpty) c,
  ];

  /// The lines no standing cost is for.
  List<int> get noCost => [
    for (var i = 0; i < titles.length; i++)
      if (onLine(i).isEmpty) i,
  ];

  /// The lines a cost [l] of the whole invoice can be put on: those that
  /// take its service. One that has such a cost already is not free.
  List<({int line, bool free})> linesFor(InvoiceCostLine l) {
    final service = costServiceOf(l.bill);
    return [
      for (final (i, title) in titles.indexed)
        if (costChoicesForLine(title, fallback: dept).services case final takes
            when takes.contains(service))
          (
            line: i,
            free: !onLine(
              i,
            ).any((c) => takes.length == 1 || costServiceOf(c.bill) == service),
          ),
    ];
  }

  /// The standing costs of one service of which one may have been entered
  /// twice, service by service: two of one vendor, or any beside a bill that
  /// names no line, for Costs and vendors did not show that one and asked
  /// for it again. One costing is entered for a service (of a package, for
  /// each part). Two vendors who shared a service are nothing to look at.
  List<List<InvoiceCostLine>> get twice => [
    for (var i = 0; i < titles.length; i++) ...twiceOn(i),
  ];

  /// Those of line [i].
  List<List<InvoiceCostLine>> twiceOn(int i) => [
    for (final part in _parts(i))
      if (part.length > 1 &&
          (part.any((c) => !_tag.hasMatch(c.bill.description)) ||
              {for (final c in part) c.bill.partyId}.length < part.length))
        part,
  ];

  /// The standing costs of line [i], those of each part of a package apart.
  List<List<InvoiceCostLine>> _parts(int i) {
    final costs = onLine(i);
    final parts = costChoicesForLine(titles[i], fallback: dept).services;
    if (parts.length == 1) return [costs];
    return [
      for (final s in {for (final c in costs) costServiceOf(c.bill)})
        [
          for (final c in costs)
            if (costServiceOf(c.bill) == s) c,
        ],
    ];
  }

  /// How many lines have a cost still standing, of how many. A package
  /// counts once, as soon as any of its parts is costed.
  ({int done, int of}) get progress =>
      (done: titles.length - noCost.length, of: titles.length);

  _Said _says(
    FinTxn t,
    List<InvoiceCostLine> all, [
    Set<String> asked = const {},
  ]) {
    final title = <int>[], number = <int>[];
    final alike = <List<int>>[];
    final said = (title: title, alike: alike, number: number);
    final words = t.description;
    final tags = _tag.allMatches(words).toList();
    for (final m in tags) {
      final n = (int.tryParse(m[1]!) ?? 0) - 1;
      final fit = _titled(titles, words.substring(m.end));
      if (fit.length == 1 || fit.contains(n)) {
        title.add(fit.length == 1 ? fit.single : n);
      } else if (fit.isNotEmpty) {
        alike.add(fit);
      } else if (n >= 0 && n < titles.length) {
        number.add(n);
      }
    }
    if (tags.isNotEmpty || _saysWhole(t)) return said;
    // `Cost of invoice <number> — <title> — <vendor> — …`
    final at = words.indexOf(' — ');
    final fit = _fromPostingCenter(t) && at >= 0
        ? _titled(titles, words.substring(at + 3))
        : const <int>[];
    if (fit.length == 1) return (title: fit, alike: alike, number: number);
    final old = asked.contains(t.refNo) ? null : _before(t, all);
    final was = old == null ? said : _says(old, all, {...asked, t.refNo});
    if (fit.isEmpty) return was;
    final same = [...was.title, ...was.number].where(fit.contains);
    return (
      title: [?same.firstOrNull],
      alike: [if (same.isEmpty) fit],
      number: number,
    );
  }

  /// The bill whose place [t], which names no line, took, or null.
  static FinTxn? _before(FinTxn t, List<InvoiceCostLine> all) {
    if (_fromPostingCenter(t)) {
      // The Posting Center voids the old bill and writes the new one at one
      // moment.
      final at = t.createdAt;
      final gone = [
        for (final c in all)
          if (at != null &&
              c.bill.refNo != t.refNo &&
              c.bill.voided &&
              (c.bill.voidedAt?.isAtSameMomentAs(at) ?? false))
            c.bill,
      ];
      return gone.length == 1 ? gone.single : null;
    }
    // Corrected in Costs and vendors, which writes the bill it replaces. A
    // cost it showed on a service was put on none on purpose.
    final old = t.replacesRef.isEmpty || t.replacesRef == t.refNo
        ? null
        : all.where((c) => c.bill.refNo == t.replacesRef).firstOrNull?.bill;
    return old == null || _tag.hasMatch(old.description) || _saysWhole(old)
        ? null
        : old;
  }
}

/// The lines (from 0) of [invoice] that [t] is for, one of its vendor costs
/// or the entry that cancels one; none for any other entry. [ledger] has
/// its other costs; without them it is told by the entry's own words and
/// the invoice.
List<int> costLinesOf(
  FinTxn t,
  InvoiceDoc invoice, [
  List<FinTxn> ledger = const [],
]) {
  if (!t.refNo.contains('-COST-')) return const [];
  final cancels = t.refNo.endsWith('-REV');
  final ref = cancels
      ? t.refNo.substring(0, t.refNo.length - '-REV'.length)
      : t.refNo;
  final costs = invoiceCostLines(invoice.number, ledger);
  if (!costs.any((c) => c.bill.refNo == ref)) {
    // `Reversal of <bill> — <the bill's own text>`
    final at = cancels ? t.description.indexOf(' — ') : -1;
    costs.add(
      InvoiceCostLine(
        FinTxn(
          voucher: VoucherType.bill,
          date: t.date,
          debitAccountId: cancels ? t.creditAccountId : t.debitAccountId,
          creditAccountId: cancels ? t.debitAccountId : t.creditAccountId,
          amountPkr: t.amountPkr,
          description: at < 0 ? t.description : t.description.substring(at + 3),
          refNo: ref,
          replacesRef: t.replacesRef,
          createdAt: t.createdAt,
        ),
        null,
      ),
    );
  }
  return CostPlaces(invoice, costs).linesOf(ref);
}
