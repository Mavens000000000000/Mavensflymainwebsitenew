/// Website tools for the Website & Digital Content department: the
/// media library. The public homepage lives in its own repository.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/tokens.dart';
import '../../data/cms_providers.dart';
import 'admin_providers.dart';
import 'website_tools_more.dart';
import 'widgets/admin_ui.dart';

class WebsiteToolsScreen extends ConsumerWidget {
  const WebsiteToolsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final site = ref.watch(siteSettingsProvider).value;
    return ListView(padding: const EdgeInsets.all(AppSpace.md), children: [
      const SectionToolbar(
        title: 'Website Tools',
        subtitle: 'Image links the team reuses across pages, packages '
            'and brochures.',
      ),
      const SizedBox(height: AppSpace.md),
      MediaLibraryPanel(
          site: site,
          save: (data, done) => runGuarded(context,
              () => ref.read(adminRepoProvider).saveSettings('site', data),
              success: done)),
    ]);
  }
}
