/// WhatsApp Templates — the message sent for every event type, fully
/// editable without code changes. Each template supports placeholders
/// ({title}, {body}, {department}, {by}, {date}) and its own on/off
/// switch; the Twilio Cloud Function reads these live from
/// settings/waTemplates.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/notification_templates.dart';
import '../../data/notifications.dart';
import 'admin_providers.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

class AdminWhatsAppTemplates extends ConsumerStatefulWidget {
  const AdminWhatsAppTemplates({super.key});

  @override
  ConsumerState<AdminWhatsAppTemplates> createState() =>
      _AdminWhatsAppTemplatesState();
}

class _AdminWhatsAppTemplatesState
    extends ConsumerState<AdminWhatsAppTemplates> {
  final _controllers = <String, TextEditingController>{};
  final _enabled = <String, bool>{};
  bool _loaded = false;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _loadFrom(Map<String, dynamic>? saved) {
    final events =
        (saved?['events'] as Map?)?.cast<String, dynamic>() ?? const {};
    for (final e in kNotificationEvents) {
      final cfg = (events[e.id] as Map?)?.cast<String, dynamic>();
      _controllers[e.id] = TextEditingController(
          text: cfg?['template'] as String? ?? e.defaultTemplate);
      _enabled[e.id] = cfg?['enabled'] as bool? ?? true;
    }
    _loaded = true;
  }

  Future<void> _saveAll() async {
    setState(() => _saving = true);
    try {
      await ref.read(adminRepoProvider).saveSettings('waTemplates', {
        'events': {
          for (final e in kNotificationEvents)
            e.id: {
              'template': _controllers[e.id]!.text.trim().isEmpty
                  ? e.defaultTemplate
                  : _controllers[e.id]!.text,
              'enabled': _enabled[e.id] ?? true,
            }
        },
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Templates saved — Twilio uses them from the next '
                'notification.')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Live preview with sample values.
  String _preview(String template) => template
      .replaceAll('{title}', 'New lead: Ahmed Raza')
      .replaceAll('{body}', 'Umrah 15-day package · campaign Ramadan')
      .replaceAll('{department}', 'Sales Department')
      .replaceAll('{by}', 'ceo@mavensfly.com')
      .replaceAll('{date}', '10 Jul, 8:30 pm');

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(waTemplatesProvider);
    if (!_loaded) {
      if (saved.isLoading) {
        // The console's shared skeleton, not a bare spinner — the page
        // keeps its shape while the templates load.
        return const ConsoleTableSkeleton();
      }
      _loadFrom(saved.value);
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionToolbar(
            title: 'WhatsApp Templates',
            subtitle:
                'The exact message Twilio sends for every event. '
                'Placeholders: {title} {body} {department} {by} {date}',
            count: kNotificationEvents.length,
            actions: [
              OutlinedButton.icon(
                onPressed: () async {
                  // One click used to wipe every edited template with
                  // no confirm and no undo — the edits only survive if
                  // the operator remembered NOT to press Save after.
                  final go = await confirmDialog(
                    context,
                    title: 'Reset all templates?',
                    message: 'Every template below reverts to its '
                        'default wording. Your edits are lost when you '
                        'save afterwards. This cannot be undone.',
                    confirmLabel: 'Reset all',
                  );
                  if (!go) return;
                  setState(() {
                    for (final e in kNotificationEvents) {
                      _controllers[e.id]!.text = e.defaultTemplate;
                      _enabled[e.id] = true;
                    }
                  });
                },
                icon: const Icon(Icons.restart_alt, size: 16),
                label: const Text('Reset all to defaults'),
              ),
              FilledButton.icon(
                onPressed: _saving ? null : _saveAll,
                icon: const Icon(Icons.save_outlined, size: 16),
                label: Text(
                    _saving ? 'Saving…' : 'Save all templates'),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          for (final e in kNotificationEvents)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.md),
              child: AdminPanel(
                padding: const EdgeInsets.all(AppSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Row(children: [
                          Flexible(
                            child: Text(e.label,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.h3()
                                    .copyWith(fontSize: 15)),
                          ),
                          const SizedBox(width: 8),
                          (_enabled[e.id] ?? true)
                              ? StatusChip.confirmed(e.id)
                              : StatusChip.draft(e.id),
                        ]),
                      ),
                      Text('Send on WhatsApp',
                          style: AppType.bodySmall()),
                      Switch(
                        value: _enabled[e.id] ?? true,
                        activeThumbColor: cc.gold600,
                        onChanged: (v) =>
                            setState(() => _enabled[e.id] = v),
                      ),
                      IconButton(
                        tooltip: 'Reset this template',
                        icon: const Icon(Icons.restart_alt, size: 16),
                        onPressed: () => setState(() =>
                            _controllers[e.id]!.text =
                                e.defaultTemplate),
                      ),
                    ]),
                    const SizedBox(height: AppSpace.sm),
                    // Editor + live preview sit side by side on desktop
                    // and stack on phones (AdaptiveRow).
                    AdaptiveRow(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _controllers[e.id],
                            maxLines: 4,
                            style: AppType.bodySmall().copyWith(
                                color: cc.textPrimary,
                                fontSize: 12.5),
                            decoration: const InputDecoration(
                                isDense: true,
                                labelText: 'Template'),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        // WhatsApp-style live preview bubble.
                        Expanded(
                          child: Container(
                            padding:
                                const EdgeInsets.all(AppSpace.sm2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE7FFDB),
                              borderRadius: BorderRadius.only(
                                topLeft: const Radius.circular(2),
                                topRight: Radius.circular(
                                    AppRadius.sm),
                                bottomLeft:
                                    Radius.circular(AppRadius.sm),
                                bottomRight:
                                    Radius.circular(AppRadius.sm),
                              ),
                              border: Border.all(
                                  color: const Color(0xFFB8E6A6)),
                            ),
                            child: Text(
                              _preview(_controllers[e.id]!.text),
                              style: AppType.bodySmall().copyWith(
                                  color: const Color(0xFF1F2C34),
                                  fontSize: 12,
                                  height: 1.45),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
