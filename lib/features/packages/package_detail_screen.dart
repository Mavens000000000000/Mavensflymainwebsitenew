import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/i18n/app_lang.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/export/pdf_lazy.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/package_card.dart'
    show PackageGrid, PriceText, formatPkr;
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/smart_image.dart';
import '../../data/models/travel_package.dart';
import '../../data/repositories.dart';
import '../../data/sample_data.dart';

class PackageDetailScreen extends ConsumerStatefulWidget {
  const PackageDetailScreen({super.key, required this.packageId});

  final String packageId;

  @override
  ConsumerState<PackageDetailScreen> createState() =>
      _PackageDetailScreenState();
}

class _PackageDetailScreenState extends ConsumerState<PackageDetailScreen> {
  // Desktop-only floating booking bar, pinned to the viewport via the
  // root Overlay (page content itself scrolls inside the shell).
  final OverlayPortalController _bar = OverlayPortalController();
  ScrollPosition? _scroll;
  TravelPackage? _package;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scroll = Scrollable.maybeOf(context)?.position;
      _scroll?.addListener(_onScroll);
    });
  }

  void _onScroll() {
    if (!mounted || _scroll == null) return;
    // pixels throws before the first scroll layout — guard like the shell.
    if (!(_scroll!.hasPixels && _scroll!.hasViewportDimension)) return;
    final wantBar = !context.isMobile && _scroll!.pixels > 520;
    if (wantBar && !_bar.isShowing) {
      _bar.show();
    } else if (!wantBar && _bar.isShowing) {
      _bar.hide();
    }
  }

  @override
  void dispose() {
    _scroll?.removeListener(_onScroll);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(packageByIdProvider(widget.packageId));
    final package = async.value ?? SampleData.byId(widget.packageId);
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
    _package = package;
    final mobile = context.isMobile;
    final hasExclusions = package.exclusions.isNotEmpty;
    return Column(
      children: [
        // Zero-size host for the viewport-pinned booking bar.
        OverlayPortal(
          controller: _bar,
          overlayChildBuilder: (context) => _StickyBookingBar(
            package: _package!,
          ),
          child: const SizedBox.shrink(),
        ),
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
                    if (package.description.trim().isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Text(package.description),
                    ],
                    if (package.customFields.isNotEmpty) ...[
                      const SizedBox(height: 28),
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
                    ],
                    if (package.allImages.length > 1) ...[
                      const SizedBox(height: 28),
                      _Gallery(images: package.allImages),
                    ],
                    const SizedBox(height: 28),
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
                    // Inclusions and exclusions side by side on desktop —
                    // honest selling reads better than a lone checklist.
                    if (hasExclusions && !mobile)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                              child: _ChecklistColumn(
                                  title: "What's Included",
                                  items: package.inclusions,
                                  included: true)),
                          const SizedBox(width: 28),
                          Expanded(
                              child: _ChecklistColumn(
                                  title: 'Not Included',
                                  items: package.exclusions,
                                  included: false)),
                        ],
                      )
                    else ...[
                      _ChecklistColumn(
                          title: "What's Included",
                          items: package.inclusions,
                          included: true),
                      if (hasExclusions) ...[
                        const SizedBox(height: 28),
                        _ChecklistColumn(
                            title: 'Not Included',
                            items: package.exclusions,
                            included: false),
                      ],
                    ],
                    if (package.itinerary.isNotEmpty) ...[
                      const SizedBox(height: 28),
                      const _SectionLabel('Itinerary'),
                      const SizedBox(height: 12),
                      for (final (i, day) in package.itinerary.indexed)
                        _ItineraryRow(
                            index: i + 1,
                            total: package.itinerary.length,
                            text: day),
                    ],
                    if (package.requiredDocs.isNotEmpty) ...[
                      const SizedBox(height: 28),
                      const _SectionLabel('Required Documents'),
                      const SizedBox(height: 12),
                      for (final d in package.requiredDocs)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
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
                      const _SectionLabel('Frequently Asked Questions'),
                      const SizedBox(height: 12),
                      for (final f in package.faqs) _FaqTile(faq: f),
                    ],
                    if (package.terms.trim().isNotEmpty) ...[
                      const SizedBox(height: 28),
                      _TermsPanel(terms: package.terms),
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
        _RelatedPackages(current: package),
        const SizedBox(height: 56),
      ],
    );
  }
}

/// Main photo + tappable thumbnail strip.
class _Gallery extends StatefulWidget {
  const _Gallery({required this.images});
  final List<String> images;

  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  int _selected = 0;

  @override
  Widget build(BuildContext context) {
    final images = widget.images;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionLabel('Gallery'),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: AnimatedSwitcher(
              duration: AppMotion.fast,
              child: SmartImage(
                key: ValueKey(_selected),
                url: images[_selected],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 64,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: images.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, i) => MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => setState(() => _selected = i),
                child: AnimatedContainer(
                  duration: AppMotion.fast,
                  width: 96,
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(
                      color: i == _selected
                          ? AppColors.gold500
                          : Colors.transparent,
                      width: 2,
                    ),
                    color: i == _selected
                        ? Colors.transparent
                        : Colors.white.withValues(alpha: 0.35),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: SmartImage(url: images[i]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Inclusions (check) or exclusions (dash) list under one label.
class _ChecklistColumn extends StatelessWidget {
  const _ChecklistColumn(
      {required this.title, required this.items, required this.included});
  final String title;
  final List<String> items;
  final bool included;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel(title),
        const SizedBox(height: 12),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                    included
                        ? Icons.check_circle
                        : Icons.remove_circle_outline,
                    color: included
                        ? BrandColors.gold
                        : AppColors.textTertiary,
                    size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(item,
                      style: included
                          ? null
                          : const TextStyle(
                              color: AppColors.textSecondary)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Numbered timeline row for itinerary days.
class _ItineraryRow extends StatelessWidget {
  const _ItineraryRow(
      {required this.index, required this.total, required this.text});
  final int index;
  final int total;
  final String text;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  gradient: AppColors.inkGradient,
                  shape: BoxShape.circle,
                ),
                child: Text('$index',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800)),
              ),
              if (index != total)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: AppColors.ink100,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 18),
              child: Text(text),
            ),
          ),
        ],
      ),
    );
  }
}

/// Expandable FAQ with the divider stripped for a clean card look.
class _FaqTile extends StatelessWidget {
  const _FaqTile({required this.faq});
  final PackageFaq faq;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.ink100),
      ),
      // ExpansionTile paints on the nearest Material — give it its own
      // so the white background and ink splashes actually render.
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          iconColor: AppColors.ink500,
          collapsedIconColor: AppColors.textTertiary,
          title: Text(faq.question,
              style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14.5,
                  color: BrandColors.navy)),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(faq.answer,
                  style: const TextStyle(
                      color: AppColors.textSecondary, height: 1.55)),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

/// Booking & cancellation terms, shown inline for price transparency.
class _TermsPanel extends StatelessWidget {
  const _TermsPanel({required this.terms});
  final String terms;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.md + 2),
      decoration: BoxDecoration(
        color: AppColors.ink50,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.ink100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.policy_outlined,
                  size: 18, color: AppColors.ink500),
              SizedBox(width: 8),
              Text('Booking & Cancellation Terms',
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      color: BrandColors.navy)),
            ],
          ),
          const SizedBox(height: 8),
          Text(terms,
              style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  height: 1.6)),
        ],
      ),
    );
  }
}

/// "You may also like" — other packages from the same category.
class _RelatedPackages extends ConsumerWidget {
  const _RelatedPackages({required this.current});
  final TravelPackage current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all =
        ref.watch(packagesProvider).value ?? SampleData.packages;
    final related = all
        .where((p) => p.id != current.id && p.category == current.category)
        .take(3)
        .toList(growable: false);
    if (related.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 48),
      child: ContentContainer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SectionLabel('You May Also Like'),
            const SizedBox(height: 16),
            PackageGrid(packages: related),
          ],
        ),
      ),
    );
  }
}

/// Viewport-pinned booking bar (desktop): appears once the inline price
/// box has scrolled away, so "Book" is never more than a glance away.
class _StickyBookingBar extends StatelessWidget {
  const _StickyBookingBar({required this.package});
  final TravelPackage package;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 22,
      child: Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 720),
            margin: const EdgeInsets.symmetric(horizontal: 24),
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.lg, vertical: AppSpace.sm + 4),
            decoration: BoxDecoration(
              gradient: AppColors.inkGradient,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(color: AppColors.lineOnDark),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x59051020),
                    blurRadius: 30,
                    offset: Offset(0, 12)),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(package.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5)),
                      Text(
                          'From ${formatPkr(package.pricePkr)} · '
                          '${package.durationLabel}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: AppColors.textOnDarkFaint,
                              fontSize: 12)),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.lg),
                FilledButton.icon(
                  onPressed: () => openWhatsApp(service: 'tour',
                    message:
                        'Assalam o Alaikum! I am interested in the '
                        '"${package.title}" (${package.durationLabel}, '
                        'from ${formatPkr(package.pricePkr)}). '
                        'Please share details.',
                  ),
                  style: FilledButton.styleFrom(
                      backgroundColor: BrandColors.whatsappGreen,
                      visualDensity: VisualDensity.compact),
                  icon: const Icon(Icons.chat, size: 16),
                  label: const Text('WhatsApp'),
                ),
                const SizedBox(width: AppSpace.sm),
                FilledButton.icon(
                  onPressed: () => context.go('/book/${package.id}'),
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.gold500,
                      visualDensity: VisualDensity.compact),
                  icon:
                      const Icon(Icons.event_available_outlined, size: 16),
                  label: const Text('Book Online'),
                ),
              ],
            ),
          ),
        ),
      ),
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
              onPressed: () => openWhatsApp(service: 'tour',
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
              onPressed: () => LazyPdf.printPackagePdf(context, package),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Download PDF Brochure'),
            ),
            const SizedBox(height: 16),
            // Trust signals at the moment of decision — not just on the
            // homepage far from the buy box.
            const _TrustRow(),
            const SizedBox(height: 12),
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

class _TrustRow extends StatelessWidget {
  const _TrustRow();

  static const _items = [
    // TODO(owner): licensed claim removed pending real DTS number.
    (Icons.verified_outlined, 'Pvt Ltd company'),
    (Icons.lock_outline, 'Secure booking'),
    (Icons.groups_outlined, '1,200+ pilgrims served'),
    (Icons.support_agent, '24/7 human support'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.sm + 4),
      decoration: BoxDecoration(
        color: AppColors.ink50,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.ink100),
      ),
      child: Wrap(
        spacing: AppSpace.md,
        runSpacing: 6,
        children: [
          for (final (icon, label) in _items)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: AppColors.ink500),
                const SizedBox(width: 5),
                Text(label,
                    style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary)),
              ],
            ),
        ],
      ),
    );
  }
}
