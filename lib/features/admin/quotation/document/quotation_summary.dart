/// What a quotation comes to, said once: the figures of its Summary.
///
/// Up to four figures, each for a bar of its own and all of one size: the
/// total, the total per person, both again in riyals; and the rate they
/// were turned at, once, for the line under the bars. The customer's paper
/// (both formats, both languages), the editor, the record, the list's card
/// and the words of the e-mail read them from here. The page behind Copy
/// link works them out in functions/quotation-summary.js; one table,
/// tool/rules/fixtures/quotation-summary.json, holds the two together:
/// change them together.
///
/// Nothing is priced here: the net total, the travellers who share it and
/// the prices by age come from document_wiring.dart, as before. A figure
/// that may not be given is left out, never guessed:
///  * per person, when adults, children and infants pay different prices
///    (each group keeps its own line on the paper), and for one traveller,
///    whose share is the total itself. Where the rooms of one night differ
///    in size it is an average, and is called so;
///  * riyals, when nothing on the quotation is priced in riyals. The Simple
///    format turns every line into riyals, so there they stay.
library;

import '../admin_quotation_models.dart';
import 'document_models.dart';
import 'document_wiring.dart';

/// A rate as people write it: 76 and 76.35, never 76.00.
String roeText(double roe) =>
    roe.toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), '');

/// "1 SAR = PKR 76".
String sarRateText(double roe) => '1 SAR = PKR ${roeText(roe)}';

/// SAR value of the document's lines that are priced in PKR at face
/// (rateLabel starting with "PKR", e.g. "PKR 115,000 @ 76.00").
///
/// The real sample splits the investment summary into "SAR-priced
/// services in PKR" vs "PKR-priced items" - this reproduces that split
/// from the document's own lines. Invariant: the split always sums to the
/// model's gross, i.e.
/// `(grossSar - pkrPricedSar) * roe + (pkrPricedSar * roe + pkrItems)`
/// == `grossTotalPkr`. Display-only; pricing itself stays in the model.
double pkrPricedSar(QuotationDocument doc) {
  var total = 0.0;
  for (final s in doc.sections) {
    for (final l in s.lines) {
      if (l.rateLabel.trim().toUpperCase().startsWith('PKR')) {
        total += l.amountSar ?? 0;
      }
    }
  }
  return total;
}

/// The figures of the Summary, in the order of their bars.
enum SummaryFigure { total, perPerson, totalSar, perPersonSar }

class QuotationSummary {
  const QuotationSummary._(
    this.figures, {
    required this.travellers,
    required this.infantsNotCounted,
    required this.average,
    required this.byAge,
    required this.rate,
    required this.roe,
  });

  /// [netPkr] is shared over [sharedBy] travellers and turned at [roe].
  factory QuotationSummary.of({
    required double netPkr,
    required double roe,
    required int sharedBy,
    bool infantsNotCounted = false,
    bool average = false,
    bool byAge = false,
    bool inRiyals = true,
  }) {
    // The total as it is printed, so the other figures agree with it.
    final total = netPkr.roundToDouble();
    final each = !byAge && sharedBy > 1 && total > 0;
    final sar = inRiyals && roe > 0 && total > 0;
    return QuotationSummary._(
      {
        SummaryFigure.total: total,
        if (each) SummaryFigure.perPerson: total / sharedBy,
        if (sar) SummaryFigure.totalSar: total / roe,
        if (sar && each) SummaryFigure.perPersonSar: total / sharedBy / roe,
      },
      travellers: sharedBy,
      infantsNotCounted: infantsNotCounted,
      average: average,
      byAge: byAge,
      rate: sar ? roe : null,
      roe: roe,
    );
  }

  /// From the lines of a quotation, as the editor holds them and a saved
  /// one gives them back. [netPkr] is their price after the discount.
  factory QuotationSummary.ofLines({
    required QuotationHeader header,
    required List<HotelLine> hotels,
    required List<VisaLine> visas,
    required List<TransportLine> transport,
    required List<ServiceLine> services,
    required double netPkr,
    required double roe,
    DocumentTheme theme = DocumentTheme.premium,
  }) {
    final sharedBy = perPersonTravellers(
      header,
      hotels: hotels,
      visas: visas,
      transport: transport,
      services: services,
    );
    return QuotationSummary.of(
      netPkr: netPkr,
      roe: roe,
      sharedBy: sharedBy,
      infantsNotCounted: sharedBy < header.totalPax,
      average: roomsDifferInSize(hotels),
      byAge: pricesDifferByAge(ageBreakdown(visas, services, roe), sharedBy),
      inRiyals:
          theme == DocumentTheme.simple ||
          quotationHasRiyalLine(
            hotels: hotels,
            visas: visas,
            transport: transport,
            services: services,
          ),
    );
  }

  /// From the customer's paper.
  factory QuotationSummary.ofDocument(QuotationDocument doc) {
    final p = doc.pricing;
    final sharedBy = doc.perPersonCount ?? doc.totalPax;
    return QuotationSummary.of(
      netPkr: p.netTotalPkr,
      roe: p.roe,
      sharedBy: sharedBy,
      infantsNotCounted: doc.infants > 0 && sharedBy < doc.totalPax,
      average: doc.roomsDiffer,
      byAge: pricesDifferByAge(doc.byAge, sharedBy),
      inRiyals:
          doc.theme == DocumentTheme.simple ||
          p.grossTotalSar - pkrPricedSar(doc) > 0.005,
    );
  }

  /// The figures there are, in rupees or riyals, in the order of the bars.
  final Map<SummaryFigure, double> figures;

  /// The travellers the total is shared over.
  final int travellers;

  /// True when the trip has infants nobody charges: they do not share.
  final bool infantsNotCounted;

  /// True when the group sleeps in rooms of different sizes
  /// ([roomsDifferInSize]): the share of one person is an average.
  final bool average;

  /// True when the age groups do not all pay the same: no one price per
  /// person ([pricesDifferByAge]).
  final bool byAge;

  /// The rate to say under the bars; null when no figure is in riyals.
  final double? rate;

  /// The quotation's own rate, whether it is said or not.
  final double roe;

  /// The words of a bar, in English ([DocStrings] has the Urdu).
  String label(SummaryFigure f) => switch (f) {
    SummaryFigure.total => 'Total amount',
    SummaryFigure.perPerson =>
      '${average ? 'Average' : 'Total'} per person ($travellers travellers'
          '${infantsNotCounted ? ', infants not counted' : ''})',
    SummaryFigure.totalSar => 'Total in SAR',
    SummaryFigure.perPersonSar =>
      average ? 'Average per person in SAR' : 'Per person in SAR',
  };

  /// The figure of a bar with its currency: whole, a half going up.
  String amount(SummaryFigure f) => switch (f) {
    SummaryFigure.total ||
    SummaryFigure.perPerson => 'PKR ${whole(figures[f]!)}',
    SummaryFigure.totalSar ||
    SummaryFigure.perPersonSar => 'SAR ${whole(figures[f]!)}',
  };

  /// Each bar as (label, amount).
  List<(String, String)> get bars => [
    for (final f in figures.keys) (label(f), amount(f)),
  ];

  /// "1 SAR = PKR 76", or '' when no figure is in riyals.
  String get rateText => rate == null ? '' : sarRateText(rate!);

  /// The whole Summary in words, a figure a line, for an e-mail.
  String get words => [
    for (final (label, amount) in bars) '$label: $amount',
    if (rate != null) 'Exchange rate: $rateText',
  ].join('\n');

  /// 1250000 as "1,250,000": whole, a half going up.
  static String whole(double v) => v
      .toStringAsFixed(0)
      .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
}
