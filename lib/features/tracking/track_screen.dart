import 'package:flutter/material.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/reveal.dart';
import '../hotels/hotel_request.dart';

/// One tracking hub for every service desk: hotel (HR), transport
/// (TR) and air-ticket (FR) requests share the same public status
/// mirror, so a single page answers "where is my request?" no matter
/// which desk it went to.
class TrackScreen extends StatelessWidget {
  const TrackScreen({super.key});

  static const _hints = [
    (Icons.hotel_outlined, 'HR-…', 'Hotel reservation requests'),
    (Icons.airport_shuttle_outlined, 'TR-…', 'Transport requests'),
    (Icons.flight_takeoff, 'FR-…', 'Air ticket requests'),
    (Icons.phone_iphone, 'Phone', 'The WhatsApp number you used'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const PageHeader(
          eyebrow: 'Live status',
          title: 'Track My Request',
          subtitle: 'Enter your request number or WhatsApp number to '
              'see the live status of any hotel, transport or air '
              'ticket request',
        ),
        const SizedBox(height: 40),
        ContentContainer(
          maxWidth: 760,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // What can be tracked here.
              Reveal(
                child: LayoutBuilder(builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 640 ? 4 : 2;
                  final width = ((constraints.maxWidth -
                              (columns - 1) * AppSpace.sm) /
                          columns)
                      .clamp(0.0, double.infinity);
                  return Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: AppSpace.sm,
                    children: [
                      for (final (icon, code, label) in _hints)
                        SizedBox(
                          width: width,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 12),
                            decoration: BoxDecoration(
                              color: AppColors.ink50,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.md),
                              border:
                                  Border.all(color: AppColors.ink200),
                            ),
                            child: Row(children: [
                              Icon(icon,
                                  size: 18, color: AppColors.ink500),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(code,
                                        style: AppType.h3().copyWith(
                                            fontSize: 13.5)),
                                    Text(label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppType.bodySmall(
                                                color: AppColors
                                                    .textSecondary)
                                            .copyWith(fontSize: 11)),
                                  ],
                                ),
                              ),
                            ]),
                          ),
                        ),
                    ],
                  );
                }),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.lg),
        // The tracker brings its own ContentContainer(760).
        const Reveal(
          delay: Duration(milliseconds: 120),
          child: HotelRequestTracker(),
        ),
        const SizedBox(height: 64),
      ],
    );
  }
}
