import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/i18n/app_lang.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/export/package_pdf.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/package_card.dart' show PriceText, formatPkr;
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../data/models/travel_package.dart';
import '../../data/repositories.dart';
import '../../data/sample_data.dart';

class PackageDetailScreen extends ConsumerWidget {
  const PackageDetailScreen({super.key, required this.packageId});

  final String packageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(packageByIdProvider(packageId));
    final package = async.value ?? SampleData.byId(packageId);
    if (async.isLoading && package == null) {
      return const Padding(
        padding: EdgeInsets.all(120),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (package == null) {
      return const Padding(
        padding: EdgeInsets.all(64),
        child: Center(child: Text('Package not found.')),
      );
    }
    final mobile = context.isMobile;
    return Column(
      children: [
        PageHeader(
          title: package.title,
          subtitle: package.subtitle,
          imageUrl: package.imageUrl,
        ),
        const SizedBox(height: 32),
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
                    _InfoChips(package: package),
                    const SizedBox(height: 28),
                    if (package.description.isNotEmpty) ...[
                      Text(package.description),
                      const SizedBox(height: 28),
                    ],
                    if (package.customFields.isNotEmpty) ...[
                      const _SectionLabel('Details'),
                      const SizedBox(height: 12),
                      for (final f in package.customFields)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 150,
                                child: Text(f.label,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: BrandColors.navy)),
                              ),
                              Expanded(child: Text(f.value)),
                            ],
                          ),
                        ),
                      const SizedBox(height: 28),
                    ],
                    if (package.makkahHotel != null) ...[
                      const _SectionLabel('Hotels'),
                      const SizedBox(height: 12),
                      _HotelTile(
                          city: 'Makkah', hotel: package.makkahHotel!),
                      const SizedBox(height: 8),
                      _HotelTile(
                          city: 'Madinah', hotel: package.madinahHotel!),
                      const SizedBox(height: 28),
                    ],
                    const _SectionLabel("What's Included"),
                    const SizedBox(height: 12),
                    for (final item in package.inclusions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.check_circle,
                                color: BrandColors.gold, size: 20),
                            const SizedBox(width: 10),
                            Expanded(child: Text(item)),
                          ],
                        ),
                      ),
                    if (package.exclusions.isNotEmpty) ...[
                      const SizedBox(height: 28),
                      const _SectionLabel('Not Included'),
                      const SizedBox(height: 12),
                      for (final item in package.exclusions)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.remove_circle_outline,
                                  color: BrandColors.navy, size: 20),
                              const SizedBox(width: 10),
                              Expanded(child: Text(item)),
                            ],
                          ),
                        ),
                    ],
                    if (package.itinerary.isNotEmpty) ...[
                      const SizedBox(height: 28),
                      const _SectionLabel('Itinerary'),
                      const SizedBox(height: 12),
                      for (final day in package.itinerary)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.flag_outlined,
                                  color: BrandColors.navy, size: 20),
                              const SizedBox(width: 10),
                              Expanded(child: Text(day)),
                            ],
                          ),
                        ),
                    ],
                    if (package.requiredDocs.isNotEmpty) ...[
                      const SizedBox(height: 28),
                      const _SectionLabel('Required Documents'),
                      const SizedBox(height: 12),
                      for (final d in package.requiredDocs)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.description_outlined,
                                  color: BrandColors.navy, size: 20),
                              const SizedBox(width: 10),
                              Expanded(child: Text(d)),
                            ],
                          ),
                        ),
                    ],
                    if (package.faqs.isNotEmpty) ...[
                      const SizedBox(height: 28),
                      const _SectionLabel('FAQs'),
                      const SizedBox(height: 12),
                      for (final f in package.faqs)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              Text(f.question,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: BrandColors.navy)),
                              const SizedBox(height: 3),
                              Text(f.answer),
                            ],
                          ),
                        ),
                    ],
                    if (package.terms.isNotEmpty) ...[
                      const SizedBox(height: 28),
                      const _SectionLabel('Terms & Conditions'),
                      const SizedBox(height: 12),
                      Text(package.terms),
                    ],
                  ],
                ),
              ),
              SizedBox(width: mobile ? 0 : 32, height: mobile ? 32 : 0),
              Expanded(
                flex: mobile ? 0 : 1,
                child: _BookingCard(package: package),
              ),
            ],
          ),
        ),
        const SizedBox(height: 56),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
          fontSize: 20, fontWeight: FontWeight.w800, color: BrandColors.navy),
    );
  }
}

class _InfoChips extends StatelessWidget {
  const _InfoChips({required this.package});
  final TravelPackage package;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        Chip(
          avatar: const Icon(Icons.schedule, size: 18),
          label: Text(package.durationLabel),
        ),
        if (package.destination != null)
          Chip(
            avatar: const Icon(Icons.place_outlined, size: 18),
            label: Text(package.destination!),
          ),
        Chip(
          avatar: const Icon(Icons.category_outlined, size: 18),
          label: Text(package.category == PackageCategory.umrah
              ? 'Umrah Package'
              : 'International Tour'),
        ),
      ],
    );
  }
}

class _HotelTile extends StatelessWidget {
  const _HotelTile({required this.city, required this.hotel});
  final String city;
  final String hotel;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: BrandColors.navy.withValues(alpha: 0.12)),
      ),
      child: ListTile(
        leading: const Icon(Icons.hotel_outlined, color: BrandColors.navy),
        title: Text(city,
            style: const TextStyle(
                fontWeight: FontWeight.w700, color: BrandColors.navy)),
        subtitle: Text(hotel),
      ),
    );
  }
}

class _BookingCard extends ConsumerWidget {
  const _BookingCard({required this.package});
  final TravelPackage package;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(L.t(lang, 'common.startingFrom'),
                style: const TextStyle(
                    color: BrandColors.textMuted, fontSize: 13)),
            const SizedBox(height: 2),
            PriceText(amount: package.pricePkr, size: 32),
            Text(L.t(lang, 'common.perPerson'),
                style: const TextStyle(
                    color: BrandColors.textMuted, fontSize: 13)),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => openWhatsApp(
                message: 'Assalam o Alaikum! I am interested in the '
                    '"${package.title}" (${package.durationLabel}, from '
                    '${formatPkr(package.pricePkr)}). Please share details.',
              ),
              style: FilledButton.styleFrom(
                  backgroundColor: BrandColors.whatsappGreen),
              icon: const Icon(Icons.chat),
              label: Text(L.t(lang, 'common.bookWhatsapp')),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => context.go('/book/${package.id}'),
              icon: const Icon(Icons.event_available_outlined),
              label: Text(L.t(lang, 'common.bookOnline')),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => printPackagePdf(package),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Download PDF Brochure'),
            ),
            const SizedBox(height: 16),
            Text(
              'Questions? Call or WhatsApp ${AppConstants.whatsappDisplay}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: BrandColors.textMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
