import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/brand_images.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/hover_lift.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../data/group_tickets_providers.dart';
import '../../data/models/group_ticket.dart';

final _money = NumberFormat('#,##0');

/// Public Group Tickets page: live blocked-seat fares managed from the
/// admin Group Tickets module, each with a WhatsApp booking CTA.
class GroupTicketsScreen extends ConsumerWidget {
  const GroupTicketsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tickets = ref.watch(publicGroupTicketsProvider);
    return Column(
      children: [
        const PageHeader(
          title: 'Group Tickets',
          subtitle: 'Confirmed blocked seats on popular routes — '
              'one-way, return and multi-city groups at special fares',
          imageUrl: BrandImages.wingSunset,
        ),
        const SizedBox(height: 40),
        ContentContainer(
          child: tickets.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, _) => _empty(),
            data: (items) => items.isEmpty
                ? _empty()
                : LayoutBuilder(builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 1024
                        ? 2
                        : 1;
                    final width = (constraints.maxWidth -
                            (columns - 1) * AppSpace.lg) /
                        columns;
                    return Wrap(
                      spacing: AppSpace.lg,
                      runSpacing: AppSpace.lg,
                      children: [
                        for (final t in items)
                          SizedBox(
                              width: width,
                              child: _TicketCard(ticket: t)),
                      ],
                    );
                  }),
          ),
        ),
        const SizedBox(height: 56),
      ],
    );
  }

  Widget _empty() => Padding(
        padding: const EdgeInsets.all(48),
        child: Column(children: [
          const Icon(Icons.airplane_ticket_outlined,
              size: 44, color: AppColors.gold400),
          const SizedBox(height: AppSpace.md),
          Text('New group fares are being loaded.',
              style: AppType.h3()),
          const SizedBox(height: 6),
          Text(
              'Contact us on WhatsApp for today\'s group ticket '
              'availability and rates.',
              textAlign: TextAlign.center,
              style: AppType.body()),
          const SizedBox(height: AppSpace.md),
          FilledButton.icon(
            onPressed: () => openWhatsApp(service: 'groupTicket',
                message: 'Assalam o Alaikum! I would like to know '
                    'about your current group ticket fares.'),
            icon: const Icon(Icons.chat, size: 18),
            label: const Text('Ask on WhatsApp'),
          ),
        ]),
      );
}

class _TicketCard extends StatelessWidget {
  const _TicketCard({required this.ticket});

  final GroupTicket ticket;

  @override
  Widget build(BuildContext context) {
    final t = ticket;
    final low = t.seatsAvailable > 0 && t.seatsAvailable <= 5;
    final soldOut = t.status == 'soldOut' || t.seatsAvailable <= 0;
    return HoverLift(
      goldBorderOnHover: true,
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  gradient: AppColors.inkGradient,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(
                    switch (t.tripType) {
                      TripType.oneWay => Icons.trending_flat,
                      TripType.returnTrip => Icons.sync_alt,
                      TripType.multiCity => Icons.route_outlined,
                    },
                    color: AppColors.gold300,
                    size: 20),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.headlineAirline,
                        style: AppType.h3().copyWith(fontSize: 16)),
                    Text(
                        '${t.tripType.label} · ${t.cabinClass}'
                        '${t.baggage.isEmpty ? '' : ' · ${t.baggage}'}',
                        style: AppType.bodySmall()
                            .copyWith(fontSize: 11.5)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                      '${t.currency} ${_money.format(t.sellingPrice)}',
                      style: AppType.price().copyWith(fontSize: 18)),
                  Text('per seat',
                      style: AppType.bodySmall(
                              color: AppColors.textTertiary)
                          .copyWith(fontSize: 10)),
                ],
              ),
            ]),
            const Divider(height: AppSpace.lg * 2),
            for (final s in t.segments)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.sm),
                child: Row(children: [
                  const Icon(Icons.flight_takeoff,
                      size: 15, color: AppColors.gold600),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Text(
                        '${s.fromCity} \u203a ${s.toCity}'
                        '${s.flightNo.isEmpty ? '' : '  ·  ${s.flightNo}'}',
                        style: AppType.body().copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary)),
                  ),
                  Text(
                      [
                        s.departDate,
                        if (s.departTime.isNotEmpty) s.departTime,
                      ].join(' · '),
                      style: AppType.bodySmall()
                          .copyWith(fontSize: 11.5)),
                ]),
              ),
            const SizedBox(height: AppSpace.sm),
            Row(children: [
              if (soldOut)
                _chip('SOLD OUT', AppColors.error)
              else if (low)
                _chip('ONLY ${t.seatsAvailable} SEATS LEFT',
                    AppColors.error)
              else if (t.status == 'filling')
                _chip('FILLING FAST', AppColors.gold600)
              else
                _chip('${t.seatsAvailable} SEATS AVAILABLE',
                    AppColors.success),
              const Spacer(),
              FilledButton.icon(
                onPressed: soldOut
                    ? null
                    : () => openWhatsApp(service: 'groupTicket',
                        message:
                            'Assalam o Alaikum! I want to book the '
                            '${t.headlineAirline} group ticket '
                            '${t.routeLabel} (${t.departDate}). '
                            'Please share details.'),
                icon: const Icon(Icons.chat, size: 16),
                label: Text(soldOut ? 'Sold out' : 'Book on WhatsApp'),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _chip(String text, Color color) => Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .1),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: color.withValues(alpha: .45)),
        ),
        child: Text(text,
            style: AppType.eyebrow(color: color)
                .copyWith(fontSize: 9, letterSpacing: 1)),
      );
}
