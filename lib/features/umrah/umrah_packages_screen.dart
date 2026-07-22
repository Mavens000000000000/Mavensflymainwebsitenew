import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/brand_images.dart';
import '../../core/widgets/package_card.dart';
import '../../core/widgets/package_filter.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../data/repositories.dart';
import '../../data/sample_data.dart';
import 'umrah_customizer_section.dart';

class UmrahPackagesScreen extends ConsumerWidget {
  const UmrahPackagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final packages = ref.watch(umrahPackagesProvider);
    return Column(
      children: [
        const PageHeader(
          title: 'Umrah Packages',
          subtitle:
              'Complete packages with visa, flights, hotels, transport and Ziyarat',
          imageUrl: BrandImages.bannerMosqueDomes,
        ),
        const SizedBox(height: 40),
        ContentContainer(
          child: packages.when(
            data: (items) =>
                FilterablePackageGrid(packages: items, umrahFacets: true),
            loading: () => const PackageGridSkeleton(),
            error: (_, _) => FilterablePackageGrid(
                packages: SampleData.umrahPackages, umrahFacets: true),
          ),
        ),
        const SizedBox(height: 56),
        // Didn't find an exact fit? The 5-step customizer files a
        // lead with the Umrah department for a tailored plan.
        const UmrahCustomizerBand(),
        const SizedBox(height: 56),
      ],
    );
  }
}
