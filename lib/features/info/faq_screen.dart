import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../data/cms_providers.dart';
import '../../data/content/content_models.dart';
import '../../data/content/info_pages_data.dart';

class FaqScreen extends ConsumerWidget {
  const FaqScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // CMS FAQs take over when published; built-ins otherwise.
    final cms = (ref.watch(faqsProvider).value ?? const [])
        .where((f) => f.enabled)
        .toList(growable: false);
    final items = cms.isNotEmpty
        ? [
            for (final f in cms)
              FaqItem(f.question, f.answer, category: f.category)
          ]
        : faqs;
    final categories = <String>[];
    for (final f in items) {
      if (!categories.contains(f.category)) categories.add(f.category);
    }
    return Column(
      children: [
        const PageHeader(
          title: 'Frequently Asked Questions',
          subtitle: 'Bookings, Umrah, visas, payments and support — '
              'answered honestly',
        ),
        const SizedBox(height: 40),
        ContentContainer(
          maxWidth: 860,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final category in categories) ...[
                Text(category, style: AppType.h2().copyWith(fontSize: 24)),
                const SizedBox(height: AppSpace.md),
                for (final f
                    in items.where((f) => f.category == category))
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.sm + 4),
                    child: Card(
                      child: Theme(
                        data: Theme.of(context)
                            .copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          tilePadding: const EdgeInsets.symmetric(
                              horizontal: AppSpace.lg, vertical: 4),
                          childrenPadding: const EdgeInsets.fromLTRB(
                              AppSpace.lg, 0, AppSpace.lg, AppSpace.lg),
                          iconColor: AppColors.gold600,
                          collapsedIconColor: AppColors.textTertiary,
                          title: Text(f.question,
                              style:
                                  AppType.h3().copyWith(fontSize: 15.5)),
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child:
                                  Text(f.answer, style: AppType.body()),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: AppSpace.lg),
              ],
              Center(
                child: Column(
                  children: [
                    Text('Still have a question?', style: AppType.h3()),
                    const SizedBox(height: AppSpace.md),
                    GoldButton(
                      label: 'Ask on WhatsApp',
                      icon: Icons.chat,
                      onPressed: () => openWhatsApp(
                          message:
                              'Assalam o Alaikum! I have a question: '),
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
