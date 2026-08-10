import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../data/ticketing_providers.dart';

/// Live hotel price comparison — the hotels-side twin of the flight
/// connectors. One search opens Booking.com, Agoda, Hotels.com or
/// Google Hotels with the exact city, dates and guests pre-filled
/// (affiliate IDs appended once configured in Settings → Live
/// Ticketing). The MavensFly trade-rate request always leads the list:
/// retail metasearch is the comparison, our procurement is the deal.
class HotelCompareStrip extends ConsumerStatefulWidget {
  const HotelCompareStrip({super.key});

  @override
  ConsumerState<HotelCompareStrip> createState() =>
      _HotelCompareStripState();
}

class _HotelCompareStripState extends ConsumerState<HotelCompareStrip> {
  static const _cities = [
    'Makkah',
    'Madinah',
    'Jeddah',
    'Dubai',
    'Istanbul',
    'Baku',
    'Kuala Lumpur',
    'Bangkok',
  ];

  String _city = _cities[0];
  DateTime _checkIn = DateTime.now().add(const Duration(days: 14));
  DateTime _checkOut = DateTime.now().add(const Duration(days: 18));
  int _guests = 2;
  bool _expanded = false;

  String get _inStr => DateFormat('yyyy-MM-dd').format(_checkIn);
  String get _outStr => DateFormat('yyyy-MM-dd').format(_checkOut);
  int get _nights =>
      _checkOut.difference(_checkIn).inDays.clamp(1, 30);

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 400)),
      initialDateRange:
          DateTimeRange(start: _checkIn, end: _checkOut),
    );
    if (picked != null) {
      setState(() {
        _checkIn = picked.start;
        _checkOut = picked.end.isAfter(picked.start)
            ? picked.end
            : picked.start.add(const Duration(days: 1));
      });
    }
  }

  List<(String, String)> _links(TicketingSettings s) {
    final city = Uri.encodeComponent(_city);
    return [
      (
        'Booking.com',
        'https://www.booking.com/searchresults.html'
            '?ss=$city&checkin=$_inStr&checkout=$_outStr'
            '&group_adults=$_guests&no_rooms=1&group_children=0'
            '${s.bookingAff.isEmpty ? '' : '&aid=${Uri.encodeComponent(s.bookingAff)}'}'
      ),
      (
        'Agoda',
        'https://www.agoda.com/search?textToSearch=$city'
            '&checkIn=$_inStr&los=$_nights&rooms=1&adults=$_guests'
            '&children=0'
            '${s.agodaCid.isEmpty ? '' : '&cid=${Uri.encodeComponent(s.agodaCid)}'}'
      ),
      (
        'Hotels.com',
        'https://www.hotels.com/Hotel-Search?destination=$city'
            '&startDate=$_inStr&endDate=$_outStr&adults=$_guests'
      ),
      (
        'Google Hotels',
        'https://www.google.com/travel/hotels?q='
            '${Uri.encodeComponent('hotels in $_city')}'
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(ticketingSettingsProvider);
    return Container(
      width: double.infinity,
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
              child: const Icon(Icons.travel_explore,
                  size: 18, color: AppColors.gold300),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Compare live hotel prices',
                  style: AppType.h3().copyWith(fontSize: 17)),
            ),
            Text('Retail vs our trade rates',
                style: AppType.bodySmall(color: AppColors.textTertiary)
                    .copyWith(fontSize: 11.5)),
          ]),
          const SizedBox(height: AppSpace.md),
          LayoutBuilder(builder: (context, constraints) {
            final narrow = constraints.maxWidth < 640;
            final cityField = DropdownButtonFormField<String>(
              initialValue: _city,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'City',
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
                for (final c in _cities)
                  DropdownMenuItem(
                      value: c,
                      child: Text(c,
                          style: AppType.body(color: AppColors.ink900)
                              .copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700))),
              ],
              onChanged: (c) =>
                  setState(() => _city = c ?? _cities[0]),
            );
            final dateField = InkWell(
              onTap: _pickRange,
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: 'Stay dates',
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
                child: Row(children: [
                  const Icon(Icons.date_range,
                      size: 17, color: AppColors.ink500),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                        '${DateFormat('d MMM').format(_checkIn)} – '
                        '${DateFormat('d MMM').format(_checkOut)}'
                        ' · $_nights night${_nights == 1 ? '' : 's'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.body(color: AppColors.ink900)
                            .copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w700)),
                  ),
                ]),
              ),
            );
            final guestField = Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.paper,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: AppColors.line),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                  onPressed: _guests > 1
                      ? () => setState(() => _guests--)
                      : null,
                  tooltip: 'Remove a guest',
                  icon: const Icon(Icons.remove, size: 16),
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
                ),
                Semantics(
                  label: '$_guests guests',
                  excludeSemantics: true,
                  child: Text('$_guests',
                      style: AppType.h3().copyWith(fontSize: 15)),
                ),
                IconButton(
                  onPressed: _guests < 12
                      ? () => setState(() => _guests++)
                      : null,
                  tooltip: 'Add a guest',
                  icon: const Icon(Icons.add, size: 16),
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
                ),
              ]),
            );
            final compare = FilledButton.icon(
              onPressed: () => setState(() => _expanded = true),
              icon: const Icon(Icons.search, size: 18),
              label: const Text('Compare'),
              style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 22, vertical: 18)),
            );
            if (narrow) {
              return Column(children: [
                cityField,
                const SizedBox(height: AppSpace.sm + 4),
                dateField,
                const SizedBox(height: AppSpace.sm + 4),
                Row(children: [
                  guestField,
                  const SizedBox(width: AppSpace.md),
                  Expanded(child: compare),
                ]),
              ]);
            }
            return Row(children: [
              Expanded(flex: 3, child: cityField),
              const SizedBox(width: AppSpace.sm + 4),
              Expanded(flex: 4, child: dateField),
              const SizedBox(width: AppSpace.sm + 4),
              guestField,
              const SizedBox(width: AppSpace.sm + 4),
              compare,
            ]);
          }),
          AnimatedSize(
            duration: AppMotion.slow,
            curve: AppMotion.easeOut,
            child: !_expanded
                ? const SizedBox(width: double.infinity)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: AppSpace.md),
                      const Divider(),
                      // MavensFly trade rate first — the deal.
                      InkWell(
                        onTap: () => openWhatsApp(service: 'hotel',
                            message:
                                'Assalam o Alaikum! Please quote hotels '
                                'in $_city, $_inStr to $_outStr for '
                                '$_guests guest'
                                '${_guests == 1 ? '' : 's'} at trade '
                                'rates.'),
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
                                gradient: AppColors.inkGradient,
                                borderRadius: BorderRadius.circular(
                                    AppRadius.sm),
                              ),
                              child: const Icon(Icons.verified,
                                  size: 19, color: AppColors.gold300),
                            ),
                            const SizedBox(width: AppSpace.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    Flexible(
                                      child: Text(
                                          'MavensFly trade rate — '
                                          '$_city',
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
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets
                                          .symmetric(
                                          horizontal: 8, vertical: 2),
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
                                                  letterSpacing: 1.1)),
                                    ),
                                  ]),
                                  Text(
                                      'Vendor-network pricing below '
                                      'retail · written quote in hours',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppType.bodySmall()
                                          .copyWith(fontSize: 12)),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpace.sm),
                            const Icon(Icons.chat,
                                size: 16, color: AppColors.gold600),
                          ]),
                        ),
                      ),
                      for (final (name, url) in _links(settings))
                        InkWell(
                          onTap: () => openExternal(url),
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
                                  color: AppColors.ink50,
                                  borderRadius: BorderRadius.circular(
                                      AppRadius.sm),
                                ),
                                child: Text(name[0],
                                    style: AppType.h3(
                                            color: AppColors.ink700)
                                        .copyWith(fontSize: 16)),
                              ),
                              const SizedBox(width: AppSpace.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        'Compare live prices on $name',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppType.body().copyWith(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors
                                                .textPrimary)),
                                    Text(
                                        'Opens $_city · '
                                        '${DateFormat('d MMM').format(_checkIn)}–'
                                        '${DateFormat('d MMM').format(_checkOut)}'
                                        ' · $_guests guest'
                                        '${_guests == 1 ? '' : 's'}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppType.bodySmall()
                                            .copyWith(fontSize: 12)),
                                  ],
                                ),
                              ),
                              const SizedBox(width: AppSpace.sm),
                              const Icon(Icons.open_in_new,
                                  size: 16, color: AppColors.gold600),
                            ]),
                          ),
                        ),
                      const SizedBox(height: 4),
                      Text(
                        'Retail links open live prices on the partner\'s '
                        'site — then ask us to beat them with our '
                        'vendor-network trade rate.',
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
