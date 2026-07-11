import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/brand_images.dart';
import '../../core/widgets/package_card.dart';
import '../../core/widgets/package_filter.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../data/repositories.dart';
import '../../data/sample_data.dart';

class ToursScreen extends ConsumerWidget {
  const ToursScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tours = ref.watch(toursProvider);
    return Column(
      children: [
        const PageHeader(
          title: 'International Tours',
          subtitle: 'Group tours and custom itineraries to the world\'s '
              'most exciting destinations',
          imageUrl: BrandImages.bannerParis,
        ),
        const SizedBox(height: 40),
        ContentContainer(
          child: tours.when(
            data: (items) => FilterablePackageGrid(packages: items),
            loading: () => const PackageGridSkeleton(),
            error: (_, _) =>
                FilterablePackageGrid(packages: SampleData.tours),
          ),
        ),
        const SizedBox(height: 56),
      ],
    );
  }
}
