/// Picking a price from Service Rate Management (the one internal rate
/// table) for a booking service or an invoice line. The price is
/// filled, never locked: it can still be changed on the form.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/models/cms_models.dart';
import '../../data/pricing_basis.dart';
import '../../data/service_rates.dart';

/// The facts of an invoice line priced from Service Rates: the rate
/// and what it was multiplied by, then — for a [hotel] rate — the
/// Rooms, Nights and Guests the quantities asked, so every reader (the
/// costing windows, the PDFs, the statements) knows the stay. "Rate
/// basis" is written only where the line's unit price really is that
/// basis' rate: a room rate per night, a person rate per night, a
/// person rate for the stay. A visa or transport rate "per person" is
/// no stay, so it carries only its rate as before. [roe] ("77") adds
/// the rate of exchange a foreign rate was turned into rupees at.
List<ItemDetail> serviceRateFacts(
    {required PricingBasis basis,
    required Map<String, int> counts,
    required num price,
    required String currency,
    required bool hotel,
    String? roe}) {
  final rateBasis = !hotel
      ? ''
      : switch (basis.id) {
          'roomNight' => 'Per room per night',
          'personNight' => 'Per person per night',
          'person' => 'Per person for the stay',
          _ => '',
        };
  return [
    ItemDetail(
        'Rate',
        basis.factors.isEmpty
            ? '$currency ${MoneyFormat().format(price)}'
            : '${priceBreakdown(price, basis, counts, currency)} '
                '(${basis.label.toLowerCase()})'),
    if (hotel) ...[
      if ((counts['rooms'] ?? 0) > 0)
        ItemDetail('Rooms', '${counts['rooms']}'),
      if ((counts['nights'] ?? 0) > 0)
        ItemDetail('Nights', '${counts['nights']}'),
      if ((counts['persons'] ?? 0) > 0)
        ItemDetail('Guests', '${counts['persons']}'),
      if (rateBasis.isNotEmpty) ItemDetail('Rate basis', rateBasis),
    ],
    if (roe != null && roe.isNotEmpty)
      ItemDetail('ROE', '1 $currency = PKR $roe'),
  ];
}

/// The rate tabs a booking service (or invoice category) is priced from.
const kRateTabsOfKind = <String, List<String>>{
  'hotel': ['hotel'],
  'transport': ['transport', 'ziyarat'],
  'visa': ['visa'],
  'umrah': ['umrah', 'hotel', 'transport', 'ziyarat', 'visa'],
  'hajj': ['hajj'],
  'flight': ['ticketing', 'groupTicket'],
  'groupTicket': ['groupTicket', 'ticketing'],
  'tour': ['tour', 'ziyarat'],
  'other': ['other'],
};

/// The booking kind an invoice category is priced as.
const kRateKindOfInvoiceDept = <String, String>{
  'visas': 'visa',
  'ticketing': 'flight',
  'groupTickets': 'groupTicket',
  'hotels': 'hotel',
  'transport': 'transport',
  'umrah': 'umrah',
  'tours': 'tour',
};

class PickedRate {
  const PickedRate(
      {required this.title,
      required this.tab,
      required this.basisText,
      required this.rate,
      required this.currency,
      this.row = const {}});

  /// The whole rate (hotel name, city, room type…), to fill a form.
  final Map<String, dynamic> row;

  /// "Kiswa Towers · Makkah · Quad".
  final String title;

  /// The tab it came from: 'hotel', 'transport', 'visa'…
  final String tab;
  final String basisText;
  final num rate;
  final String currency;

  /// How the rate is multiplied, the same way the quotation works a
  /// hotel out: a room rate by rooms and nights, any other hotel rate
  /// by people and nights.
  PricingBasis get basis => pricingBasis(rateBasisId(tab, basisText));
}

/// What the hotel rate [title] is for, asked when its own Rate Basis is
/// empty: 'Per Room' or 'Per Person', null when cancelled. The quotation
/// and the invoice both ask; until then the one counted rooms and the
/// other people.
Future<String?> askHotelBasis(
        BuildContext context, String title, String price) =>
    showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: Text('This rate does not say what $price is for. Is it per '
            'room or per person?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          for (final w in const ['Per Room', 'Per Person'])
            OutlinedButton(
                key: ValueKey('hotel-basis-$w'),
                onPressed: () => Navigator.pop(d, w),
                child: Text(w)),
        ],
      ),
    );

/// The night's price of a hotel rate on a quotation line, which is always
/// counted by nights: a rate per stay is spread over the [nights]. Null
/// while a per-stay rate has no nights to be spread over.
double? hotelRatePerNight(String basisText, num rate, int? nights) {
  if (!basisText.toLowerCase().contains('stay')) return rate.toDouble();
  return (nights ?? 0) > 0 ? rate / nights! : null;
}

/// The pricing basis a rate's "Rate Basis" wording stands for.
String rateBasisId(String tab, String basisText) {
  final t = basisText.toLowerCase();
  bool has(String w) => t.contains(w);
  switch (tab) {
    case 'hotel':
      if (has('room')) return has('stay') ? 'room' : 'roomNight';
      return has('stay') ? 'person' : 'personNight';
    case 'transport' || 'ziyarat':
      if (has('person') || has('pax') || has('seat')) return 'person';
      if (has('day')) return 'vehicleDay';
      if (has('group')) return 'group';
      return 'vehicle';
    default:
      if (has('group')) return 'group';
      if (has('sector')) return 'sector';
      if (has('night')) return 'personNight';
      if (has('day')) return 'day';
      return 'person';
  }
}

/// Asks the quantities a picked rate is multiplied by ("2 rooms, 6
/// nights"); null when cancelled. A basis with none answers at once.
Future<Map<String, int>?> askRateQuantities(
    BuildContext context, PickedRate r,
    {Map<String, int> seed = const {}}) {
  final basis = r.basis;
  if (basis.factors.isEmpty) return Future.value(const {});
  final c = {
    for (final f in basis.factors)
      f: TextEditingController(
          text: (seed[f] ?? 0) > 0 ? '${seed[f]}' : (f == 'persons' ? '1' : '')),
  };
  Map<String, int> counts() =>
      {for (final e in c.entries) e.key: int.tryParse(e.value.text.trim()) ?? 0};
  return showDialog<Map<String, int>>(
      context: context,
      builder: (d) => StatefulBuilder(builder: (d, setD) {
            final line = priceBreakdown(r.rate, basis, counts(), r.currency);
            return AlertDialog(
              title: Text(r.title),
              content: SingleChildScrollView(child: SizedBox(
                width: 420,
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${r.currency} ${r.rate} ${basis.label.toLowerCase()}',
                          style: AppType.bodySmall(color: cc.textSecondary)),
                      const SizedBox(height: AppSpace.sm),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final f in basis.factors)
                          SizedBox(
                            width: 120,
                            child: TextField(
                                key: ValueKey('rate-qty-$f'),
                                controller: c[f],
                                autofocus: f == basis.factors.first,
                                keyboardType: TextInputType.number,
                                onChanged: (_) => setD(() {}),
                                decoration: InputDecoration(
                                    isDense: true,
                                    labelText:
                                        '${f[0].toUpperCase()}${f.substring(1)}')),
                          ),
                      ]),
                      const SizedBox(height: AppSpace.sm),
                      Text(
                          line.isEmpty
                              ? 'Enter ${basis.factors.join(' and ')}.'
                              : line,
                          key: const ValueKey('rate-qty-calc'),
                          style: AppType.bodySmall(
                                  color: line.isEmpty
                                      ? cc.error
                                      : cc.textPrimary)
                              .copyWith(fontWeight: FontWeight.w700)),
                    ]),
              )),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(d),
                    child: const Text('Cancel')),
                FilledButton(
                    key: const ValueKey('rate-qty-add'),
                    onPressed: line.isEmpty
                        ? null
                        : () => Navigator.pop(d, counts()),
                    child: const Text('Add to the invoice')),
              ],
            );
          }));
}

const _wordKeys = [
  'city', 'roomType', 'roomCategory', 'mealPlan', 'visaType', 'duration',
  'route', 'vehicle', 'capacity', 'destination', 'details', 'season',
];

Future<PickedRate?> showServiceRatePicker(BuildContext context,
        {required String kind, required bool b2b, bool cost = false}) =>
    showDialog<PickedRate>(
        context: context,
        builder: (_) => _Picker(kind: kind, b2b: b2b, cost: cost));

class _Picker extends ConsumerStatefulWidget {
  const _Picker({required this.kind, required this.b2b, this.cost = false});
  final String kind;
  final bool b2b;

  /// Picking what the supplier charges, not what the customer pays.
  final bool cost;

  @override
  ConsumerState<_Picker> createState() => _State();
}

class _State extends ConsumerState<_Picker> {
  List<(RateCategory, Map<String, dynamic>)>? _rows;
  String? _error;
  String _q = '';
  late bool _b2b = widget.b2b;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    final tabs = [
      for (final k in kRateTabsOfKind[widget.kind] ?? const ['other'])
        kRateCategories.firstWhere((c) => c.key == k),
    ];
    try {
      final api = ref.read(serviceRatesProvider);
      final sheets = <String, RateSheet>{};
      for (final kind in {for (final t in tabs) t.kind}) {
        sheets[kind] = await api.sheet(kind);
      }
      if (!mounted) return;
      setState(() => _rows = [
            for (final t in tabs)
              for (final r in sheets[t.kind]!.rows)
                // An Admin login is sent every rate; only what is on
                // offer today may be sold.
                if (rateInCategory(t, r) &&
                    (r['standing'] == null || r['standing'] == 'Current'))
                  (t, r),
          ]);
    } on RateFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'The rates could not be read.');
    }
  }

  num _rate(Map<String, dynamic> r) {
    num of(String k) => num.tryParse('${r[k] ?? ''}') ?? 0;
    if (widget.cost) return of('costAdult');
    final want = of(_b2b ? 'b2bAdult' : 'b2cAdult');
    return want > 0 ? want : of(_b2b ? 'b2cAdult' : 'b2bAdult');
  }

  String _words(Map<String, dynamic> r) => [
        for (final k in _wordKeys)
          if ('${r[k] ?? ''}'.trim().isNotEmpty) '${r[k]}'.trim(),
      ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final shown = [
      for (final e in _rows ?? const <(RateCategory, Map<String, dynamic>)>[])
        if (q.isEmpty ||
            '${e.$2['name']} ${_words(e.$2)} ${e.$1.label}'
                .toLowerCase()
                .contains(q))
          e,
    ];
    return AlertDialog(
      title: Text(widget.cost
          ? 'Pick the supplier cost from Service Rates'
          : 'Pick from Service Rates'),
      content: SizedBox(
        width: 760,
        height: 520,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              'The company\'s own rates, on offer today. The price is '
              'filled in and can still be changed.',
              style: AppType.bodySmall(color: cc.textSecondary)),
          const SizedBox(height: AppSpace.sm),
          Row(children: [
            Expanded(
              child: TextField(
                key: const ValueKey('rate-pick-search'),
                autofocus: true,
                onChanged: (v) => setState(() => _q = v),
                decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Hotel, city, route, visa…',
                    prefixIcon: Icon(Icons.search, size: 18)),
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            if (!widget.cost)
            SegmentedButton<bool>(
              key: const ValueKey('rate-pick-b2b'),
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, label: Text('B2C rate')),
                ButtonSegment(value: true, label: Text('B2B rate')),
              ],
              selected: {_b2b},
              onSelectionChanged: (s) => setState(() => _b2b = s.first),
            ),
          ]),
          Divider(height: 16, color: cc.lineStrong),
          Expanded(
            child: _error != null
                ? Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, style: AppType.bodySmall(color: cc.error)),
                    TextButton(
                        onPressed: _load, child: const Text('Try again')),
                  ])
                : _rows == null
                    ? const Center(child: CircularProgressIndicator())
                    : shown.isEmpty
                        ? Center(
                            child: Text(
                                _rows!.isEmpty
                                    ? 'No rate is on offer today for this '
                                        'service. Add or renew one in '
                                        'Service Rate Management.'
                                    : 'No rate matches the search.',
                                textAlign: TextAlign.center,
                                style: AppType.bodySmall(
                                    color: cc.textSecondary)))
                        : ListView.separated(
                            itemCount: shown.length,
                            separatorBuilder: (_, _) =>
                                Divider(height: 1, color: cc.line),
                            itemBuilder: (context, i) {
                              final (tab, r) = shown[i];
                              final rate = _rate(r);
                              final cur =
                                  '${r['currency'] ?? ''}'.trim().isEmpty
                                      ? 'SAR'
                                      : '${r['currency']}'.trim().toUpperCase();
                              final basisText = '${r['basis'] ?? ''}'.trim();
                              final basis = pricingBasis(
                                  rateBasisId(tab.key, basisText));
                              final words = _words(r);
                              return ListTile(
                                key: ValueKey('rate-pick-${r['id']}'),
                                dense: true,
                                enabled: rate > 0,
                                title: Text('${r['name'] ?? ''}',
                                    style: AppType.body(color: cc.textPrimary)
                                        .copyWith(
                                            fontWeight: FontWeight.w700)),
                                subtitle: Text(
                                    [
                                      tab.label,
                                      if (words.isNotEmpty) words,
                                    ].join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                                // Two tight lines: at the type scale's
                                // line height the pair overflowed the
                                // dense tile by 5px on every row.
                                trailing: Column(
                                    mainAxisAlignment:
                                        MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                          rate > 0
                                              ? '$cur $rate'
                                              : widget.cost
                                                  ? 'No cost rate'
                                                  : 'No rate',
                                          style: AppType.body(
                                                  color: cc.textPrimary)
                                              .copyWith(
                                                  height: 1.2,
                                                  fontWeight:
                                                      FontWeight.w700)),
                                      Text(basis.label.toLowerCase(),
                                          style: AppType.bodySmall(
                                                  color: cc.textSecondary)
                                              .copyWith(height: 1.2)),
                                    ]),
                                onTap: () async {
                                  final title = [
                                    '${r['name'] ?? ''}'.trim(),
                                    if (words.isNotEmpty) words,
                                  ].join(' · ');
                                  final said = tab.key == 'hotel' &&
                                          basisText.isEmpty
                                      ? await askHotelBasis(
                                          context, title, '$cur $rate')
                                      : basisText;
                                  if (said == null || !context.mounted) return;
                                  Navigator.pop(
                                      context,
                                      PickedRate(
                                          title: title,
                                          tab: tab.key,
                                          basisText: said,
                                          rate: rate,
                                          currency: cur,
                                          row: r));
                                },
                              );
                            }),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
      ],
    );
  }
}
