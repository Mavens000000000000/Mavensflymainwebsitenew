/// Which service of an invoice each of its vendor costs paid for: the one
/// rule of the console, the same as the server's
/// (functions/cost-places.js). Both are held to one table,
/// tool/rules/fixtures/cost-line-of-bill.json: change the two together.
///
/// A cost bill (`<invoice>-COST-<n>`) says it in its own text,
/// ` — Line 3: <title>`: by the number and by the title the line had that
/// day. A bill the Posting Center wrote for a changed cost (`…-COST-E…`)
/// before 22 December 2026, 18:28 in Pakistan, has the title alone; the
/// bill whose place it took still says the number. What stands in the books
/// stays as it is, so it is read, on an invoice that may have changed since:
/// a title is typed over (the name of a traveller, another room), and a line
/// taken off moves the later ones up. A cost is for the first of these that
/// no other standing cost of its service has:
///
///  1. the line with its number and its title;
///  2. a line with its title, unless the line with its number says the same
///     title and more: then a name was typed into that one;
///  3. the line with its number, when that takes such a cost;
///  4. a line with its title after all.
///
/// When another cost has each of them, two costs stand on one line. A title
/// that is nowhere, and a number whose line takes no such cost or has its
/// own by its title: that service is not on the invoice any more.
///
/// A cost that names no line is, on an invoice of one service, for that
/// service, when it takes such a cost and has none yet. Every other is a
/// cost of the whole invoice: it says so itself (Costs and vendors, "A cost
/// not listed above"), or nothing tells its service.
library;

import '../core/utils/format.dart' show moneyPkr;
import 'invoice_costs.dart';
import 'models/cms_models.dart';
import 'models/finance_models.dart';

/// Said on a cost entered as belonging to no service of its invoice, so
/// that it is never taken for the cost of one.
const kWholeInvoiceNote = 'For the whole invoice';

/// What is said of the standing cost [bill] that is for no service of its
/// invoice.
String onNoServiceWords(FinTxn bill) {
  final title = costTitleOf(bill);
  return '${moneyPkr(bill.amountPkr)} is posted for '
      '${title.isEmpty ? 'the whole invoice, not for one service' : '“$title”, which is not on this invoice now'}';
}

/// The title the service of cost bill [t] had when it was posted, as the
/// bill says it; '' when it names no service.
String costTitleOf(FinTxn t) {
  final words = t.description;
  final tags = [..._tag.allMatches(words)];
  if (tags.isEmpty && !_fromPostingCenter(t)) return '';
  // Costs and vendors: `… — <vendor> — Line 2: <title> — <working>`. The
  // Posting Center has the vendor after the title, and until 22 December
  // 2026 no number: `Cost of invoice <number> — <title> — <vendor> — …`.
  final first = words.indexOf(' — ');
  final start = tags.isEmpty ? first + 3 : tags.first.end;
  var end = tags.length > 1 ? tags[1].start : words.length;
  final working = costWorkingWords(t);
  final at = working.isEmpty ? -1 : words.indexOf(' — $working', start);
  if (at >= 0 && at < end) end = at;
  final said = words.substring(start, end).trim();
  final vendor = said.lastIndexOf(' — ');
  return vendor > 0 && (tags.isEmpty || tags.first.start == first)
      ? said.substring(0, vendor)
      : said;
}

/// What is said of the standing [bills] of one service, which takes one:
/// `2 costs stand on this service: PKR 77 and PKR 36,100.`
String twiceWords(List<FinTxn> bills, {String on = 'this service'}) =>
    '${bills.length} costs stand on $on: '
    '${bills.map((b) => moneyPkr(b.amountPkr)).join(' and ')}.';

final _tag = RegExp(r' — Line (\d+): ');

/// True when cost bill [t] says that it belongs to no service.
bool saysWholeInvoice(FinTxn t) =>
    t.description.contains(' — $kWholeInvoiceNote');

/// What stands after `-COST-`: a number, or E and the moment for a cost
/// that was changed in the Posting Center.
String _suffix(FinTxn t) => t.refNo.split('-COST-').last;

bool _fromPostingCenter(FinTxn t) => _suffix(t).startsWith('E');

/// True when cost bill [t] says nothing of its service: neither its line, nor
/// its title, nor that it belongs to none.
bool _unsaid(FinTxn t) =>
    !_tag.hasMatch(t.description) &&
    !_fromPostingCenter(t) &&
    !saysWholeInvoice(t);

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

/// A line a bill names: by its number (from 0; -1 when that is not known) and
/// by the words its title begins.
typedef _Said = ({int n, String words});

/// One of the lines a bill names, and the line of the invoice it is for: -1
/// for none. A bill that names no line stands here once.
class _Named {
  _Named(this.cost, _Said said, List<String> titles, String dept)
    : n = said.n,
      fit = _titled(titles, said.words),
      own = _ownLine(cost.bill, said, titles, dept);
  final InvoiceCostLine cost;
  final int n;

  /// The lines with its title.
  final List<int> fit;

  /// The line with its number, or -1 when there is none or it takes no such
  /// cost: neither one of the cost account of its bill nor of the service its
  /// words name. A bill that tells neither says the number.
  final int own;
  int line = -1;

  /// It has [line] by its title.
  bool byTitle = false;

  FinTxn get bill => cost.bill;
  bool get stands => !cost.reversed;
  late final service = costServiceOf(bill);

  /// It does not say its number itself.
  late final mute = !_tag.hasMatch(bill.description);

  static int _ownLine(
    FinTxn bill,
    _Said said,
    List<String> titles,
    String dept,
  ) {
    final n = said.n;
    if (n < 0 || n >= titles.length) return -1;
    final kinds = {
      costServiceOf(bill),
      costServiceForLine(said.words.split(' — ').first),
    }..remove('');
    final takes = costChoicesForLine(titles[n], fallback: dept).services;
    return kinds.isEmpty || kinds.any(takes.contains) ? n : -1;
  }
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
    final named = [
      for (final c in all)
        for (final said in switch (_says(c.bill, all)) {
          [] => const <_Said>[(n: -1, words: '')],
          final lines => lines,
        })
          _Named(c, said, titles, dept),
    ];

    /// The other standing costs of the service of [c] on [line]. One that
    /// says the same number is no other: it took the place of [c], which was
    /// cancelled; or one of the two does not say it itself, and Costs and
    /// vendors, which did not show that one, asked for the cost again.
    Iterable<_Named> others(int line, _Named c) => named.where(
      (x) =>
          x != c &&
          x.line == line &&
          (x.cost == c.cost ||
              x.stands &&
                  x.service == c.service &&
                  !(x.n >= 0 && x.n == c.n && (!c.stands || x.mute || c.mute))),
    );

    /// No other standing cost of the service of [c] has [line].
    bool free(int line, _Named c) => others(line, c).isEmpty;

    /// Gives every cost that has no line yet the one [of] says, if any.
    void give(int Function(_Named c) of, {bool byTitle = true}) {
      for (final c in named) {
        if (c.line >= 0) continue;
        c
          ..line = of(c)
          ..byTitle = byTitle && c.line >= 0;
      }
    }

    int alike(_Named c) => c.fit.where((i) => free(i, c)).firstOrNull ?? -1;

    /// A name was typed into its line: that says its title and more.
    bool typedOn(_Named c) =>
        c.own >= 0 &&
        c.fit.isNotEmpty &&
        !c.fit.contains(c.own) &&
        titles[c.own].contains(titles[c.fit.first].trim());

    give((c) => c.fit.contains(c.n) && free(c.n, c) ? c.n : -1);
    give((c) => typedOn(c) ? -1 : alike(c));
    give((c) => c.own >= 0 && free(c.own, c) ? c.own : -1, byTitle: false);
    give(alike);
    // Another cost has each of them.
    give(
      (c) => typedOn(c) || c.fit.contains(c.n)
          ? c.n
          : c.fit.firstOrNull ??
                (others(c.own, c).any((x) => x.byTitle) ? -1 : c.own),
      byTitle: false,
    );
    if (titles.length == 1) {
      final takes = costChoicesForLine(titles.single, fallback: dept).services;
      for (final c in named) {
        if (c.line >= 0 || c.n >= 0 || saysWholeInvoice(c.bill)) continue;
        // What the Posting Center posts is always the cost of a service.
        if (!_fromPostingCenter(c.bill) && !takes.contains(c.service)) continue;
        if (free(0, c)) c.line = 0;
      }
    }
    for (final c in named) {
      final at = _on[c.bill.refNo] ??= [];
      if (c.line >= 0 && !at.contains(c.line)) at.add(c.line);
    }
    for (final at in _on.values) {
      at.sort();
    }
    standing.addAll(all.where((c) => !c.reversed));
    _named = named;
  }

  final List<String> titles;
  final String dept;
  final _on = <String, List<int>>{};
  late final List<_Named> _named;

  /// The costs that stand (not voided, not cancelled), as they were posted.
  final standing = <InvoiceCostLine>[];

  /// The lines (from 0) the bill of reference [ref] is for; none for a cost
  /// of the whole invoice.
  List<int> linesOf(String ref) => _on[ref] ?? const [];

  /// True when the bill of reference [ref] is for one line and says the very
  /// title that only line [i] has: it can mean no other, whatever was taken
  /// off the invoice or added to it. A cost can be for a line without that:
  /// then all of them together tell it.
  bool names(String ref, int i) {
    final said = _named.where((c) => c.bill.refNo == ref);
    final own = titles[i].trim();
    return own.isNotEmpty &&
        said.length == 1 &&
        costTitleOf(said.single.bill) == own &&
        titles.where((t) => t.trim() == own).length == 1;
  }

  /// True when the bill of reference [ref] says nothing of its service: it
  /// stands on the only one there is, for want of another.
  bool unsaid(String ref) =>
      _named.any((c) => c.bill.refNo == ref && c.line >= 0 && _unsaid(c.bill));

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

  /// True when the costs of the whole invoice can be the costs of all these
  /// [lines] that have none, one for each. Only a cost that says nothing of
  /// its service can be that of any: not one that names another, nor one
  /// entered as belonging to none. A complete package is the cost of all when
  /// the invoice sells its parts one by one, a hotel and visas, and none of
  /// them has a cost of its own.
  bool mayCover(Iterable<int> lines) {
    bool package(String service) => service == 'umrah' || service == 'tours';
    final takes = [
      for (final t in titles) costChoicesForLine(t, fallback: dept).services,
    ];
    final left = [for (final l in whole) l.bill];
    if (left.any((t) => package(costServiceOf(t))) &&
        lines.length == titles.length &&
        {for (final t in titles) costServiceForLine(t)}.length > 1 &&
        !takes.any((services) => services.any(package))) {
      return true;
    }
    final costs = left.where(_unsaid).toList();
    // One cost for each line: a line that finds its cost given to another
    // takes it when that one can have a different cost.
    final has = <FinTxn, int>{};
    bool give(int line, Set<FinTxn> asked) => costs.any((t) {
      if (!takes[line].contains(costServiceOf(t)) || !asked.add(t)) {
        return false;
      }
      if (has[t] case final other? when !give(other, asked)) return false;
      has[t] = line;
      return true;
    });
    return lines.every((i) => give(i, {}));
  }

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

  /// The standing costs of one service of which one may be too many, service
  /// by service: one costing is entered for each. Of a package it is one for
  /// each part, but two vendors may share a part, the hotels of two cities:
  /// there it is two of one vendor, or any beside a bill that names no line,
  /// for Costs and vendors did not show that one and asked for it again.
  List<List<InvoiceCostLine>> get twice => [
    for (var i = 0; i < titles.length; i++) ...twiceOn(i),
  ];

  /// Those of line [i].
  List<List<InvoiceCostLine>> twiceOn(int i) => [
    for (final part in _parts(i))
      if (part.length > 1 &&
          (costChoicesForLine(titles[i], fallback: dept).services.length == 1 ||
              part.any((c) => !_tag.hasMatch(c.bill.description)) ||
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

  /// The lines [t] names.
  List<_Said> _says(
    FinTxn t,
    List<InvoiceCostLine> all, [
    Set<String> asked = const {},
  ]) {
    final words = t.description;
    final tags = [
      for (final m in _tag.allMatches(words))
        (n: (int.tryParse(m[1]!) ?? 0) - 1, words: words.substring(m.end)),
    ];
    if (tags.isNotEmpty) return tags;
    if (saysWholeInvoice(t)) return const [];
    final old = asked.contains(t.refNo) ? null : _before(t, all);
    final was = old == null
        ? const <_Said>[]
        : _says(old, all, {...asked, t.refNo});
    // `Cost of invoice <number> — <title> — <vendor> — …`
    final at = words.indexOf(' — ');
    final own = _fromPostingCenter(t) && at >= 0 ? words.substring(at + 3) : '';
    final fit = _titled(titles, own);
    if (fit.isEmpty) return was;
    final same =
        was.where((c) => fit.contains(c.n)).firstOrNull ??
        (was.length == 1 ? was.single : null);
    return [(n: same?.n ?? -1, words: own)];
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
    return old == null ||
            _tag.hasMatch(old.description) ||
            saysWholeInvoice(old)
        ? null
        : old;
  }
}

/// The lines (from 0) of [invoice] that [t] is for, one of its vendor costs
/// or the entry that cancels one; none for any other entry. [others] are all
/// its costs ([invoiceCostLines]); without them it is told by the entry's own
/// words and the invoice.
List<int> costLinesOf(
  FinTxn t,
  InvoiceDoc invoice, [
  Iterable<InvoiceCostLine> others = const [],
]) {
  if (!t.refNo.contains('-COST-')) return const [];
  final cancels = t.refNo.endsWith('-REV');
  final ref = cancels
      ? t.refNo.substring(0, t.refNo.length - '-REV'.length)
      : t.refNo;
  final costs = [...others];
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
