import 'package:flutter/material.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../data/content/visa_countries_data.dart';

class VisaCountryScreen extends StatelessWidget {
  const VisaCountryScreen({super.key, required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context) {
    final v = visaCountryBySlug(slug);
    if (v == null) {
      return const Padding(
        padding: EdgeInsets.all(64),
        child: Center(child: Text('Visa information not found.')),
      );
    }
    final mobile = context.isMobile;
    return Column(
      children: [
        PageHeader(
          eyebrow: 'Visa assistance',
          title: '${v.country} Visa',
          subtitle: v.visaType,
        ),
        const SizedBox(height: 40),
        ContentContainer(
          child: Flex(
            direction: mobile ? Axis.vertical : Axis.horizontal,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: mobile ? 0 : 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('How it works', style: AppType.h2()),
                    const SizedBox(height: AppSpace.md),
                    Text(v.overview, style: AppType.body()),
                    const SizedBox(height: AppSpace.xl),
                    Text('Required documents', style: AppType.h2()),
                    const SizedBox(height: AppSpace.md),
                    for (final r in v.requirements)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.check_circle,
                                color: AppColors.gold500, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Text(r, style: AppType.body())),
                          ],
                        ),
                      ),
                    if (v.notes != null) ...[
                      const SizedBox(height: AppSpace.md),
                      Container(
                        padding: const EdgeInsets.all(AppSpace.md),
                        decoration: BoxDecoration(
                          color: AppColors.gold100.withValues(alpha: .6),
                          borderRadius:
                              BorderRadius.circular(AppRadius.sm),
                          border: Border.all(color: AppColors.gold300),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.info_outline,
                                color: AppColors.gold700, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Text(v.notes!,
                                    style: AppType.bodySmall(
                                        color: AppColors.textPrimary))),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(
                  width: mobile ? 0 : AppSpace.xl,
                  height: mobile ? AppSpace.xl : 0),
              Expanded(
                flex: mobile ? 0 : 1,
                child: Column(
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpace.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _FactRow(
                                icon: Icons.schedule,
                                label: 'Processing time',
                                value: v.processingTime),
                            const Divider(height: AppSpace.lg * 2),
                            _FactRow(
                                icon: Icons.calendar_month_outlined,
                                label: 'Length of stay',
                                value: v.stayLength),
                            const Divider(height: AppSpace.lg * 2),
                            const _FactRow(
                                icon: Icons.payments_outlined,
                                label: 'Fee',
                                value:
                                    'Current fee quoted on inquiry — rates '
                                    'change with exchange and embassy '
                                    'updates'),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.lg),
                    GoldButton(
                      label: 'Start My Application',
                      icon: Icons.chat,
                      onPressed: () => openWhatsApp(
                          message: 'Assalam o Alaikum! I need help with a '
                              '${v.country} visa (${v.visaType}).'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 56),
      ],
    );
  }
}

class _FactRow extends StatelessWidget {
  const _FactRow(
      {required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: AppColors.gold600, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label.toUpperCase(),
                  style: AppType.eyebrow(color: AppColors.textTertiary)
                      .copyWith(fontSize: 10, letterSpacing: 1.6)),
              const SizedBox(height: 4),
              Text(value, style: AppType.bodySmall()),
            ],
          ),
        ),
      ],
    );
  }
}
