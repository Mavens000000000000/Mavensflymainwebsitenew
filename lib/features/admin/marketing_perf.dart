/// Lead performance — counts AND money, grouped by whatever you ask.
///
/// ── WHAT WAS MISSING ───────────────────────────────────────────────────
///
/// CRM Insights has had a campaign performance table since the CRM
/// shipped. It counts: total, today, new, working, won, lost, payment
/// pending, payment received, conversion %. Every one of those is a
/// COUNT. Not one of them is a rupee.
///
/// So the table could say "forty leads came from that campaign" and had
/// no way to say whether the campaign paid for itself — which is the
/// distinction `Lead.valuePkr`'s own doc comment names as the difference
/// between a fact and a decision, and the number that decides where next
/// month's advertising money goes.
///
/// Wave 6 made `source` and `campaign` TRUE for the first time (before
/// it, every form hard-coded `source: 'website'`) and added `valuePkr`.
/// Both landed with nothing reading them for money. Attribution captured
/// and never shown is the same shape of defect as the SEO tab that saved
/// into a void: the work happens, and no decision can be made from it.
///
/// ── AND CAMPAIGN IS NOT SOURCE ─────────────────────────────────────────
///
/// The table keyed on `campaign.isEmpty ? source : campaign`, collapsing
/// two different questions into one column. "How is Meta doing against
/// Google?" and "how is the Ramadan campaign doing?" are asked by
/// different people for different reasons, and one column cannot answer
/// both: a source with five campaigns simply disappears from it.
///
/// This module is deliberately pure Dart — no Flutter, no providers — so
/// the arithmetic that decides an advertising budget can be tested
/// directly rather than through a widget.
library;

import '../../core/utils/format.dart';
import '../../data/models/cms_models.dart';

/// One row of a performance table.
class LeadPerf {
  num total = 0;
  int fresh = 0;
  int working = 0; // contacted / quoted
  int won = 0;
  int lost = 0;
  int today = 0;
  int paymentPending = 0;
  int paymentReceived = 0;

  /// What the OPEN leads are estimated to be worth — fresh, contacted
  /// and quoted. The pipeline: money that has not happened yet.
  num pipelinePkr = 0;

  /// What the WON leads were worth. Money that did happen.
  num wonPkr = 0;

  /// What was written off with the lost ones. Kept separate rather than
  /// folded into the pipeline, because "we lost 2.4 million against that
  /// campaign" is its own sentence.
  num lostPkr = 0;

  int get pending => fresh + working;

  double get conversion => total == 0 ? 0 : won * 100 / total;

  /// Average value of a WON deal. Zero rather than NaN when nothing has
  /// been won — a table cell reading "NaN" is worse than one reading 0.
  num get avgWonPkr => won == 0 ? 0 : money2(wonPkr / won);

  void add(Lead l, DateTime today0) {
    total++;
    final value = l.valuePkr;
    switch (l.status) {
      case LeadStatus.fresh:
        fresh++;
        pipelinePkr += value;
      case LeadStatus.contacted || LeadStatus.quoted:
        working++;
        pipelinePkr += value;
      case LeadStatus.won:
        won++;
        wonPkr += value;
      case LeadStatus.lost:
        lost++;
        lostPkr += value;
    }
    if (l.createdAt != null && !l.createdAt!.isBefore(today0)) today++;
    if (l.paymentStatus == 'received') {
      paymentReceived++;
    } else if (l.paymentPending) {
      paymentPending++;
    }
  }
}

/// The label a lead is filed under when it names no campaign.
///
/// Not the empty string: a blank row in a performance table reads as a
/// rendering fault rather than as "these arrived without a campaign
/// tag", and the untagged bucket is usually the biggest one.
const kNoCampaign = '(no campaign)';

/// Likewise for a lead with no source at all — older rows, written
/// before attribution existed.
const kNoSource = '(unknown)';

/// Group leads by an arbitrary key.
///
/// [today0] is midnight of the day being treated as "today", passed in
/// rather than read from the clock so a test can state it.
Map<String, LeadPerf> groupLeads(
  Iterable<Lead> leads,
  String Function(Lead) key, {
  required DateTime today0,
}) {
  final out = <String, LeadPerf>{};
  for (final l in leads) {
    out.putIfAbsent(key(l), LeadPerf.new).add(l, today0);
  }
  return out;
}

/// Which campaign a lead belongs to.
String campaignOf(Lead l) =>
    l.campaign.trim().isEmpty ? kNoCampaign : l.campaign.trim();

/// Which source a lead came from.
///
/// `Lead.source` already defaults to 'website' / 'website booking' when
/// the field is absent, so an empty string here means the raw value was
/// explicitly blank.
String sourceOf(Lead l) =>
    l.source.trim().isEmpty ? kNoSource : l.source.trim();

/// Rows sorted the way a person reads them: by money won, then by
/// pipeline, then by volume.
///
/// Sorting by `total` — which the table did — puts the biggest bucket of
/// cheap leads at the top and buries the campaign that brought three
/// bookings worth two million. The ordering IS the recommendation, so it
/// should rank by what the reader is deciding with.
List<MapEntry<String, LeadPerf>> rankedByValue(Map<String, LeadPerf> g) {
  final entries = g.entries.toList();
  entries.sort((a, b) {
    final won = b.value.wonPkr.compareTo(a.value.wonPkr);
    if (won != 0) return won;
    final pipe = b.value.pipelinePkr.compareTo(a.value.pipelinePkr);
    if (pipe != 0) return pipe;
    final tot = b.value.total.compareTo(a.value.total);
    if (tot != 0) return tot;
    // A stable last resort, so two empty buckets do not swap places
    // between rebuilds and make the table look alive when it is not.
    return a.key.compareTo(b.key);
  });
  return entries;
}
