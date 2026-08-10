import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/package_card.dart' show PriceText;
import '../../data/content/services_data.dart';
import '../../data/ticketing_providers.dart';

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
  const FlightQuery(
    this.from,
    this.to,
    this.date,
    this.travelers, {
    this.returnDate,
    this.cabin = 'economy',
  });
  final Airport from;
  final Airport to;
  final DateTime date;
  final int travelers;

  /// Round trip when set; one-way otherwise.
  final DateTime? returnDate;

  /// 'economy' | 'business' | 'first'
  final String cabin;
}

/// One result row: an in-house fare, a LIVE API fare, or a partner
/// handoff.
class FareResult {
  const FareResult({
    required this.source,
    required this.title,
    required this.subtitle,
    this.fromPkr,
    this.onOpen,
    this.inHouse = false,
    this.live = false,
  });
  final String source;
  final String title;
  final String subtitle;
  final int? fromPkr;
  final VoidCallback? onOpen;
  final bool inHouse;

  /// True when the price came from a live partner API feed.
  final bool live;
}

String _d(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
String _dShort(DateTime d) => DateFormat('yyMMdd').format(d);

List<FareResult> searchFares(FlightQuery q, TicketingSettings s) {
  final results = <FareResult>[];
  // 1) MavensFly inventory: indicative route fares maintained in-house.
  for (final r in flightRoutes) {
    final fromMatch = r.from.toLowerCase() == q.from.city.toLowerCase();
    final toMatch = r.to.toLowerCase() == q.to.city.toLowerCase();
    if (fromMatch && toMatch) {
      results.add(FareResult(
        source: 'MavensFly',
        title: '${q.from.city} \u203a ${q.to.city} · return',
        subtitle: '${r.airlineHint} · exact quote on WhatsApp in hours',
        fromPkr: r.fromPkr,
        inHouse: true,
        onOpen: () => openWhatsApp(service: 'flight',
            message: 'Assalam o Alaikum! Please quote flights '
                '${q.from.code} → ${q.to.code} on ${_d(q.date)} for '
                '${q.travelers} traveler${q.travelers == 1 ? '' : 's'}.'),
      ));
    }
  }
  if (results.isEmpty) {
    results.add(FareResult(
      source: 'MavensFly',
      title: '${q.from.city} \u203a ${q.to.city}',
      subtitle: 'Our IATA partners quote this route on request, '
          'usually within hours',
      inHouse: true,
      onOpen: () => openWhatsApp(service: 'flight',
          message: 'Assalam o Alaikum! Please quote flights '
              '${q.from.code} → ${q.to.code} on ${_d(q.date)} for '
              '${q.travelers} traveler${q.travelers == 1 ? '' : 's'}.'),
    ));
  }
  // 2) Partner connectors: the exact route, dates, travelers and cabin
  // pre-filled on the partner's live search. Toggles + affiliate IDs
  // are admin-controlled (Settings → Live Ticketing) so every handoff
  // is monetized the moment partner accounts are approved.
  final ret = q.returnDate;
  final route = '${q.from.code} → ${q.to.code}, ${_d(q.date)}'
      '${ret == null ? '' : ' – ${_d(ret)}'}';
  if (s.wegoEnabled) {
    final wegoUrl = 'https://www.wego.com/flights/searches/'
        '${q.from.code}-${q.to.code}/${_d(q.date)}'
        '${ret == null ? '' : '/${_d(ret)}'}'
        '?adults=${q.travelers}&cabin=${q.cabin}'
        '${s.wegoRef.isEmpty ? '' : '&ref=${Uri.encodeComponent(s.wegoRef)}'}';
    results.add(FareResult(
      source: 'Wego',
      title: 'Compare live prices on Wego',
      subtitle: 'Opens $route · ${q.travelers} pax, ${q.cabin}',
      live: true,
      onOpen: () => openExternal(wegoUrl),
    ));
  }
  if (s.sastaticketEnabled) {
    final sastaUrl = 'https://www.sastaticket.pk/air/search'
        '?origin=${q.from.code}&destination=${q.to.code}'
        '&departure=${_d(q.date)}'
        '${ret == null ? '&trip_type=one_way' : '&arrival=${_d(ret)}&trip_type=round_trip'}'
        '&adult=${q.travelers}&cabin=${q.cabin}'
        '&utm_source=mavensfly'
        '${s.sastaticketRef.isEmpty ? '' : '&ref=${Uri.encodeComponent(s.sastaticketRef)}'}';
    results.add(FareResult(
      source: 'Sastaticket',
      title: 'Compare live prices on Sastaticket',
      subtitle: 'Pakistan\'s OTA · opens $route',
      live: true,
      onOpen: () => openExternal(sastaUrl),
    ));
  }
  if (s.metaEnabled) {
    results.addAll([
      FareResult(
        source: 'Google Flights',
        title: 'Compare live prices on Google Flights',
        subtitle: 'Opens $route',
        onOpen: () => openExternal(
            'https://www.google.com/travel/flights?q='
            '${Uri.encodeComponent('Flights from ${q.from.code} to '
                '${q.to.code} on ${_d(q.date)}'
                '${ret == null ? '' : ' returning ${_d(ret)}'}')}'),
      ),
      FareResult(
        source: 'Skyscanner',
        title: 'Compare live prices on Skyscanner',
        subtitle: 'Opens $route',
        onOpen: () => openExternal(
            'https://www.skyscanner.net/transport/flights/'
            '${q.from.code.toLowerCase()}/${q.to.code.toLowerCase()}/'
            '${_dShort(q.date)}/'
            '${ret == null ? '' : '${_dShort(ret)}/'}'
            '?adultsv2=${q.travelers}&cabinclass=${q.cabin}'),
      ),
      FareResult(
        source: 'Kayak',
        title: 'Compare live prices on Kayak',
        subtitle: 'Opens $route',
        onOpen: () => openExternal(
            'https://www.kayak.com/flights/'
            '${q.from.code}-${q.to.code}/${_d(q.date)}'
            '${ret == null ? '' : '/${_d(ret)}'}'
            '/${q.travelers}adults'
            '${q.cabin == 'economy' ? '' : '/${q.cabin}'}'),
      ),
      FareResult(
        source: 'Momondo',
        title: 'Compare live prices on Momondo',
        subtitle: 'Opens $route',
        onOpen: () => openExternal(
            'https://www.momondo.com/flight-search/'
            '${q.from.code}-${q.to.code}/${_d(q.date)}'
            '${ret == null ? '' : '/${_d(ret)}'}'),
      ),
    ]);
  }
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
  DateTime _returnDate = DateTime.now().add(const Duration(days: 21));
  bool _roundTrip = false;
  String _cabin = 'economy';
  int _travelers = 2;
  List<FareResult>? _results;
  bool _loadingLive = false;
  int _searchSeq = 0;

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
    if (picked != null) {
      setState(() {
        _date = picked;
        if (_returnDate.isBefore(_date)) {
          _returnDate = _date.add(const Duration(days: 7));
        }
      });
    }
  }

  Future<void> _pickReturnDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _returnDate.isBefore(_date)
          ? _date.add(const Duration(days: 7))
          : _returnDate,
      firstDate: _date,
      lastDate: DateTime.now().add(const Duration(days: 400)),
    );
    if (picked != null) setState(() => _returnDate = picked);
  }

  Future<void> _search() async {
    final settings = ref.read(ticketingSettingsProvider);
    final q = FlightQuery(_from, _to, _date, _travelers,
        returnDate: _roundTrip ? _returnDate : null, cabin: _cabin);
    final seq = ++_searchSeq;
    setState(() {
      _results = searchFares(q, settings);
      _loadingLive = settings.tpToken.isNotEmpty;
    });
    if (settings.tpToken.isEmpty) return;
    // LIVE feed (Travelpayouts / Wego network): real bookable prices
    // ranked into the list right after our own fares.
    final live = await fetchLiveFares(
      origin: q.from.code,
      destination: q.to.code,
      departDate: _d(q.date),
      returnDate: q.returnDate == null ? null : _d(q.returnDate!),
      settings: settings,
    );
    if (!mounted || seq != _searchSeq) return;
    setState(() {
      _loadingLive = false;
      if (live.isEmpty || _results == null) return;
      final inHouseCount = _results!.where((r) => r.inHouse).length;
      _results!.insertAll(inHouseCount, [
        for (final f in live)
          FareResult(
            source: 'Live',
            title: '${f.airline} ${f.flightNumber} · '
                '${q.from.code} \u203a ${q.to.code}',
            subtitle:
                '${f.transfers == 0 ? 'Non-stop' : '${f.transfers} stop${f.transfers == 1 ? '' : 's'}'}'
                ' · live price, book online now',
            fromPkr: f.pricePkr,
            live: true,
            onOpen: () => openExternal(f.bookUrl),
          ),
      ]);
    });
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
          // Trip type + cabin class.
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final (label, round) in const [
                ('One way', false),
                ('Round trip', true)
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _roundTrip == round,
                  onSelected: (_) => setState(() {
                    _roundTrip = round;
                    _results = null;
                  }),
                  selectedColor: AppColors.ink800,
                  labelStyle: AppType.button().copyWith(
                      fontSize: 12.5,
                      color: _roundTrip == round
                          ? Colors.white
                          : AppColors.ink700),
                ),
              const SizedBox(width: AppSpace.xs),
              DropdownButton<String>(
                value: _cabin,
                underline: const SizedBox.shrink(),
                borderRadius: BorderRadius.circular(AppRadius.md),
                items: [
                  for (final (v, label) in const [
                    ('economy', 'Economy'),
                    ('business', 'Business'),
                    ('first', 'First Class')
                  ])
                    DropdownMenuItem(
                        value: v,
                        child: Text(label,
                            style: AppType.button()
                                .copyWith(fontSize: 13))),
                ],
                onChanged: (v) => setState(() {
                  _cabin = v ?? 'economy';
                  _results = null;
                }),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm + 4),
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
              if (_roundTrip) ...[
                const SizedBox(width: AppSpace.sm + 4),
                Expanded(
                  child: InkWell(
                    onTap: _pickReturnDate,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Return',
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
                        const Icon(Icons.event_repeat,
                            size: 17, color: AppColors.ink500),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                              DateFormat('EEE, d MMM yyyy')
                                  .format(_returnDate),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.body(
                                      color: AppColors.ink900)
                                  .copyWith(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700)),
                        ),
                      ]),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: AppSpace.sm + 4),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.paper,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: AppColors.line),
                ),
                // A bare +/- disc has no text to name it, and the
                // count it steps lives in a sibling Text it does not
                // own — so both need saying out loud.
                child: Row(children: [
                  IconButton(
                    onPressed: _travelers > 1
                        ? () => setState(() => _travelers--)
                        : null,
                    tooltip: 'Remove a traveller',
                    icon: const Icon(Icons.remove, size: 16),
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
                  ),
                  Semantics(
                    label: '$_travelers travellers',
                    excludeSemantics: true,
                    child: Text('$_travelers',
                        style: AppType.h3().copyWith(fontSize: 15)),
                  ),
                  IconButton(
                    onPressed: _travelers < 20
                        ? () => setState(() => _travelers++)
                        : null,
                    tooltip: 'Add a traveller',
                    icon: const Icon(Icons.add, size: 16),
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
                  ),
                ]),
              ),
            ]);
            final search = SizedBox(
              width: narrow ? double.infinity : null,
              child: GoldButton(
                label: 'Search Fares',
                icon: Icons.search,
                onPressed: _search,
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
                                          child: Text('BEST DEAL',
                                              style: AppType.eyebrow(
                                                      color: AppColors
                                                          .gold700)
                                                  .copyWith(
                                                      fontSize: 8.5,
                                                      letterSpacing:
                                                          1.1)),
                                        ),
                                      ] else if (r.live) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets
                                              .symmetric(
                                              horizontal: 8,
                                              vertical: 2),
                                          decoration: BoxDecoration(
                                            color: const Color(
                                                0xFFDCF3E6),
                                            borderRadius:
                                                BorderRadius.circular(
                                                    AppRadius.pill),
                                          ),
                                          child: Text('LIVE',
                                              style: AppType.eyebrow(
                                                      color: AppColors
                                                          .success)
                                                  .copyWith(
                                                      fontSize: 8.5,
                                                      letterSpacing:
                                                          1.4)),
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
                      if (_loadingLive)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              vertical: AppSpace.sm),
                          child: Row(children: [
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.gold500),
                            ),
                            const SizedBox(width: 10),
                            Text('Fetching live fares…',
                                style: AppType.bodySmall(
                                    color: AppColors.textSecondary)),
                          ]),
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
