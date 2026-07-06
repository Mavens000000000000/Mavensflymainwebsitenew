import 'package:flutter/material.dart';

import '../../core/design/typography.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../data/content/info_pages_data.dart';

class InfoPageScreen extends StatelessWidget {
  const InfoPageScreen({super.key, required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context) {
    final page = infoPageBySlug(slug);
    if (page == null) {
      return const Padding(
        padding: EdgeInsets.all(64),
        child: Center(child: Text('Page not found.')),
      );
    }
    return Column(
      children: [
        PageHeader(
          eyebrow: 'MavensFly',
          title: page.title,
          subtitle: page.tagline,
        ),
        const SizedBox(height: 40),
        ContentContainer(
          maxWidth: 820,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final s in page.sections) ...[
                Text(s.heading, style: AppType.h2().copyWith(fontSize: 22)),
                const SizedBox(height: 10),
                Text(s.body, style: AppType.body()),
                const SizedBox(height: 28),
              ],
            ],
          ),
        ),
        const SizedBox(height: 56),
      ],
    );
  }
}
