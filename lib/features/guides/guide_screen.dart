import 'package:flutter/material.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../data/content/guides_data.dart';

class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key, required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context) {
    final g = guideBySlug(slug);
    if (g == null) {
      return const Padding(
        padding: EdgeInsets.all(64),
        child: Center(child: Text('Guide not found.')),
      );
    }
    return Column(
      children: [
        PageHeader(
          eyebrow: g.category == 'umrah' ? 'Umrah guide' : 'Travel guide',
          title: g.title,
          subtitle: g.tagline,
          imageUrl: g.imageUrl,
        ),
        const SizedBox(height: 40),
        ContentContainer(
          maxWidth: 820,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final s in g.sections) ...[
                Text(s.heading, style: AppType.h2().copyWith(fontSize: 24)),
                const SizedBox(height: AppSpace.sm + 4),
                Text(s.body, style: AppType.body()),
                const SizedBox(height: AppSpace.xl),
              ],
              Center(
                child: Column(
                  children: [
                    Text('Questions about your journey?',
                        style: AppType.h3()),
                    const SizedBox(height: AppSpace.md),
                    GoldButton(
                      label: 'Ask Our Travel Assistant',
                      icon: Icons.chat,
                      onPressed: () => openWhatsApp(
                          message:
                              'Assalam o Alaikum! I was reading your guide '
                              '"${g.title}" and have a question.'),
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
