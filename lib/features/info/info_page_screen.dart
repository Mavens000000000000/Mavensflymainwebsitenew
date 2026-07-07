import 'package:flutter/material.dart';

import '../../core/widgets/page_header.dart';
import '../../core/widgets/reading_blocks.dart';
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
          maxWidth: 860,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < page.sections.length; i++)
                ReadingSection(
                  index: i + 1,
                  heading: page.sections[i].heading,
                  body: page.sections[i].body,
                ),
            ],
          ),
        ),
        const SizedBox(height: 56),
      ],
    );
  }
}
