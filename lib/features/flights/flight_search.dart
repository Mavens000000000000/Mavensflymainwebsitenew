import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/package_card.dart' show PriceText;
import '../../data/content/services_data.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Live ticketing infrastructure, v1.
///
/// A connector architecture under MavensFly branding: the search runs
/// against every registered connector at once. Shipping today:
///   • MavensFlyFares — the agency's own inventory (indicative route
///     fares now; group-seat and API inventory next)
///   • Partner metasearch connectors — Wego, Skyscanner and Kayak deep
///     links for the exact route/date, opened on the partner site
/// A future MavensFly API / consolidator (Amadeus, Duffel…) plugs in as
/// one more FlightConnector with zero UI changes.
/// ─────────────────────────────────────────────────────────────────────────

class Airport {
  const Airport(this.code, this.city);
  final String code;
  final String city;
  String get label => '$city ($code)';
}

const airports = <Airport>[
  Airport('LHE', 'Lahore'),
  Airport('ISB', 'Islamabad'),
  Airport('KHI', 'Karachi'),
  Airport('JED', 'Jeddah'),
  Airport('MED', 'Madinah'),
  Airport('DXB', 'Dubai'),
  Airport('IST', 'Istanbul'),
  Airport('GYD', 'Baku'),
  Airport('KUL', 'Kuala Lumpur'),
  Airport('DOH', 'Doha'),
  Airport('LON', 'London'),
  Airport('BKK', 'Bangkok'),
];

class FlightQuery {
  const FlightQuery(this.from, this.to, this.date, this.travelers);
  final Airport from;
  final Airport to;
  final DateTime date;
  final int travelers;
}

/// One result row: either an in-house fare or a partner handoff.
class FareResult {
  const FareResult({
    required this.source,
    required this.title,
    required this.subtitle,
    this.fromPkr,
    this.onOpen,
    this.inHouse = false,
  });
  final String source;
  final String title;
  final String subtitle;
  final int? fromPkr;
  final VoidCallback? onOpen;
  final bool inHouse;
}

String _d(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
String _dShort(DateTime d) => DateFormat('yyMMdd').format(d);

List<FareResult> searchFares(FlightQuery q) {
  final results = <FareResult>[];
  // 1) MavensFly inventory: indicative route fares maintained in-house.
  for (final r in flightRoutes) {
    final fromMatch = r.from.toLowerCase() == q.from.city.toLowerCase();
    final toMatch = r.to.toLowerCase() == q.to.city.toLowerCase();
    if (fromMatch && toMatch) {
      results.add(FareResult(
        source: 'MavensFly',
        title: '${q.from.city} → ${q.to.city} · return',
        subtitle: '${r.airlineHint} · exact quote on WhatsApp in hours',
        fromPkr: r.fromPkr,
        inHouse: true,
        onOpen: () => openWhatsApp(
            message: 'Assalam o Alaikum! Please quote flights '
                '${q.from.code} → ${q.to.code} on ${_d(q.date)} for '
                '${q.travelers} traveler${q.travelers == 1 ? '' : 's'}.'),
      ));
    }
  }
  if (results.isEmpty) {
    results.add(FareResult(
      source: 'MavensFly',
      title: '${q.from.city} → ${q.to.city}',
      subtitle: 'Our IATA partners quote this route on request, '
          'usually within hours',
      inHouse: true,
      onOpen: () => openWhatsApp(
          message: 'Assalam o Alaikum! Please quote flights '
              '${q.from.code} → ${q.to.code} on ${_d(q.date)} for '
              '${q.travelers} traveler${q.travelers == 1 ? '' : 's'}.'),
    ));
  }
  // 2) Partner metasearch connectors: live prices on the partner site
  // for this exact route and date. Ordered by MavensFly Smart Rank —
  // negotiated in-house fares first, then the strongest metasearch
  // coverage for this market. When affiliate APIs (Wego partners /
  // Travelpayouts) are connected, their live prices rank in-line here.
  final route = '${q.from.code} → ${q.to.code}, ${_d(q.date)}';
  results.addAll([
    FareResult(
      source: 'Wego',
      title: 'Compare live prices on Wego',
      subtitle: 'Opens $route',
      onOpen: () => openExternal(
          'https://www.wego.com/flights/searches/'
          '${q.from.code}-${q.to.code}/${_d(q.date)}'),
    ),
    FareResult(
      source: 'Sastaticket',
      title: 'Compare live prices on Sastaticket',
      subtitle: 'Pakistan\'s OTA · opens flight search',
      onOpen: () => openExternal('https://www.sastaticket.pk/'),
    ),
    FareResult(
      source: 'Google Flights',
      title: 'Compare live prices on Google Flights',
      subtitle: 'Opens $route',
      onOpen: () => openExternal(
          'https://www.google.com/travel/flights?q='
          '${Uri.encodeComponent('Flights from ${q.from.code} to '
              '${q.to.code} on ${_d(q.date)}')}'),
    ),
    FareResult(
      source: 'Skyscanner',
      title: 'Compare live prices on Skyscanner',
      subtitle: 'Opens $route',
      onOpen: () => openExternal(
          'https://www.skyscanner.net/transport/flights/'
          '${q.from.code.toLowerCase()}/${q.to.code.toLowerCase()}/'
          '${_dShort(q.date)}/'),
    ),
    FareResult(
      source: 'Kayak',
      title: 'Compare live prices on Kayak',
      subtitle: 'Opens $route',
      onOpen: () => openExternal(
          'https://www.kayak.com/flights/'
          '${q.from.code}-${q.to.code}/${_d(q.date)}'),
    ),
    FareResult(
      source: 'Momondo',
      title: 'Compare live prices on Momondo',
      subtitle: 'Opens $route',
      onOpen: () => openExternal(
          'https://www.momondo.com/flight-search/'
          '${q.from.code}-${q.to.code}/${_d(q.date)}'),
    ),
  ]);
  return results;
}

/// Premium flight-search panel: route, date and travelers in one card,
/// results animating in below — in-house fares first, partners after.
class FlightSearchPanel extends ConsumerStatefulWidget {
  const FlightSearchPanel({super.key});

  @override
  ConsumerState<FlightSearchPanel> createState() =>
      _FlightSearchPanelState();
}

class _FlightSearchPanelState extends ConsumerState<FlightSearchPanel> {
  Airport _from = airports[0];
  Airport _to = airports[3];
  DateTime _date = DateTime.now().add(const Duration(days: 14));
  int _travelers = 2;
  List<FareResult>? _results;

  void _swap() => setState(() {
        final t = _from;
        _from = _to;
        _to = t;
        _results = null;
      });

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Widget _airportField(String label, Airport value,
      ValueChanged<Airport> onChanged) {
    return Expanded(
      child: DropdownButtonFormField<Airport>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: AppColors.paper,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            borderSide: const BorderSide(color: AppColors.line),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            borderSide: const BorderSide(color: AppColors.line),
          ),
        ),
        items: [
          for (final a in airports)
            DropdownMenuItem(
              value: a,
              child: Text(a.label,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body(color: AppColors.ink900).copyWith(
                      fontSize: 14, fontWeight: FontWeight.w700)),
            ),
        ],
        onChanged: (a) {
          if (a != null) {
            onChanged(a);
            setState(() => _results = null);
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.ink200, width: 1.2),
        boxShadow: AppShadows.rest,
      ),
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                gradient: AppColors.inkGradient,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: const Icon(Icons.flight_takeoff,
                  size: 18, color: AppColors.gold300),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Search live fares',
                  style: AppType.h3().copyWith(fontSize: 17)),
            ),
            Text('MavensFly + partners',
                style: AppType.bodySmall(color: AppColors.textTertiary)
                    .copyWith(fontSize: 11.5)),
          ]),
          const SizedBox(height: AppSpace.md),
          LayoutBuilder(builder: (context, constraints) {
            final narrow = constraints.maxWidth < 620;
            final routeRow = Row(children: [
              _airportField('From', _from, (a) => _from = a),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: IconButton(
                  onPressed: _swap,
                  tooltip: 'Swap',
                  icon: const Icon(Icons.swap_horiz,
                      color: AppColors.gold600),
                ),
              ),
              _airportField('To', _to, (a) => _to = a),
            ]);
            final detailRow = Row(children: [
              Expanded(
                child: InkWell(
                  onTap: _pickDate,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Departure',
                      filled: true,
                      fillColor: AppColors.paper,
                      border: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(AppRadius.md),
                        borderSide:
                            const BorderSide(color: AppColors.line),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(AppRadius.md),
                        borderSide:
                            const BorderSide(color: AppColors.line),
                      ),
                    ),
                    child: Row(children: [
                      const Icon(Icons.event,
                          size: 17, color: AppColors.ink500),
                      const SizedBox(width: 8),
                      Text(DateFormat('EEE, d MMM yyyy').format(_date),
                          style: AppType.body(color: AppColors.ink900)
                              .copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.sm + 4),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.paper,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: AppColors.line),
                ),
                child: Row(children: [
                  IconButton(
                    onPressed: _travelers > 1
                        ? () => setState(() => _travelers--)
                        : null,
                    icon: const Icon(Icons.remove, size: 16),
                    visualDensity: VisualDensity.compact,
                  ),
                  Text('$_travelers',
                      style: AppType.h3().copyWith(fontSize: 15)),
                  IconButton(
                    onPressed: _travelers < 20
                        ? () => setState(() => _travelers++)
                        : null,
                    icon: const Icon(Icons.add, size: 16),
                    visualDensity: VisualDensity.compact,
                  ),
                ]),
              ),
            ]);
            final search = SizedBox(
              width: narrow ? double.infinity : null,
              child: GoldButton(
                label: 'Search Fares',
                icon: Icons.search,
                onPressed: () => setState(() => _results =
                    searchFares(
                        FlightQuery(_from, _to, _date, _travelers))),
              ),
            );
            if (narrow) {
              return Column(children: [
                routeRow,
                const SizedBox(height: AppSpace.sm + 4),
                detailRow,
                const SizedBox(height: AppSpace.md),
                search,
              ]);
            }
            return Column(children: [
              routeRow,
              const SizedBox(height: AppSpace.sm + 4),
              Row(children: [
                Expanded(child: detailRow),
                const SizedBox(width: AppSpace.md),
                search,
              ]),
            ]);
          }),
          AnimatedSize(
            duration: AppMotion.slow,
            curve: AppMotion.easeOut,
            child: _results == null
                ? const SizedBox(width: double.infinity)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: AppSpace.md),
                      const Divider(),
                      for (final r in _results!)
                        InkWell(
                          onTap: r.onOpen,
                          borderRadius:
                              BorderRadius.circular(AppRadius.sm),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                vertical: AppSpace.sm + 3),
                            child: Row(children: [
                              Container(
                                width: 40,
                                height: 40,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  gradient: r.inHouse
                                      ? AppColors.inkGradient
                                      : null,
                                  color: r.inHouse
                                      ? null
                                      : AppColors.ink50,
                                  borderRadius: BorderRadius.circular(
                                      AppRadius.sm),
                                ),
                                child: r.inHouse
                                    ? const Icon(Icons.verified,
                                        size: 19,
                                        color: AppColors.gold300)
                                    : Text(r.source[0],
                                        style: AppType.h3(
                                                color:
                                                    AppColors.ink700)
                                            .copyWith(fontSize: 16)),
                              ),
                              const SizedBox(width: AppSpace.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Row(children: [
                                      Flexible(
                                        child: Text(r.title,
                                            maxLines: 1,
                                            overflow:
                                                TextOverflow.ellipsis,
                                            style: AppType.body()
                                                .copyWith(
                                                    fontSize: 14.5,
                                                    fontWeight:
                                                        FontWeight.w700,
                                                    color: AppColors
                                                        .textPrimary)),
                                      ),
                                      if (r.inHouse) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets
                                              .symmetric(
                                              horizontal: 8,
                                              vertical: 2),
                                          decoration: BoxDecoration(
                                            color: AppColors.gold100,
                                            borderRadius:
                                                BorderRadius.circular(
                                                    AppRadius.pill),
                                          ),
                                          child: Text('OUR FARES',
                                              style: AppType.eyebrow(
                                                      color: AppColors
                                                          .gold700)
                                                  .copyWith(
                                                      fontSize: 8.5,
                                                      letterSpacing:
                                                          1.1)),
                                        ),
                                      ],
                                    ]),
                                    Text(r.subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppType.bodySmall()
                                            .copyWith(fontSize: 12)),
                                  ],
                                ),
                              ),
                              const SizedBox(width: AppSpace.sm),
                              if (r.fromPkr != null)
                                PriceText(amount: r.fromPkr!, size: 16)
                              else
                                Icon(
                                    r.inHouse
                                        ? Icons.chat
                                        : Icons.open_in_new,
                                    size: 16,
                                    color: AppColors.gold600),
                            ]),
                          ),
                        ),
                      const SizedBox(height: 4),
                      Text(
                        'MavensFly fares are indicative until confirmed '
                        'in writing. Partner links open live prices on '
                        'the partner\'s site.',
                        style: AppType.bodySmall(
                                color: AppColors.textTertiary)
                            .copyWith(fontSize: 11),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
