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

  /// The only placeholders the sender substitutes (server:
  /// functions/notify-outbox.js). Anything else in braces reaches
  /// staff phones verbatim (audit R-22).
  static const _knownPlaceholders = {
    'title', 'body', 'department', 'by', 'date'
  };

  /// Unknown `{…}` tokens in [template], e.g. `{titel}` or the
  /// vendor-style `{{1}}`. Empty when every token is known.
  /// Double braces are always wrong here: the sender replaces
  /// single-brace tokens, so `{{title}}` would arrive wrapped in
  /// leftover braces.
  List<String> _unknownPlaceholders(String template) {
    final found = <String>{};
    if (template.contains('{{') || template.contains('}}')) {
      found.add('{{…}} (double braces)');
    }
    for (final m in RegExp(r'\{([^{}]*)\}').allMatches(template)) {
      final token = (m.group(1) ?? '').trim();
      if (!_knownPlaceholders.contains(token)) found.add(m.group(0)!);
    }
    return found.toList()..sort();
  }

  Future<void> _saveAll() async {
    // Refuse to save a template carrying a placeholder the sender
    // will not substitute — it would be delivered to staff phones
    // exactly as typed (audit R-22).
    for (final e in kNotificationEvents) {
      final text = _controllers[e.id]!.text;
      if (text.trim().isEmpty) continue; // blank saves the default
      final unknown = _unknownPlaceholders(text);
      if (unknown.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: cc.error,
            content: Text('Nothing was saved — "${e.label}" uses '
                '${unknown.join(', ')}, which the sender does not '
                'replace. Known placeholders: {title} {body} '
                '{department} {by} {date}.')));
        return;
      }
    }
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
    } catch (e) {
      // No catch before: a denied save looked identical to a good
      // one and the operator believed new wording was live
      // (tiny-things NEW-02).
      if (mounted) {
        final denied = e.toString().contains('permission-denied');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: cc.error,
            content: Text(denied
                ? 'Nothing was saved — your account does not have '
                    'permission to change WhatsApp templates.'
                : 'Nothing was saved. Check your connection and '
                    'try again.')));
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
      if (saved.hasError) {
        // An errored read used to fall through to _loadFrom(null):
        // every template showed its DEFAULT wording, and pressing
        // Save then overwrote the real saved templates with those
        // defaults (az-audit 2026-12-07). Denied is not empty.
        return AsyncSection<Map<String, dynamic>?>(
            value: saved,
            what: 'the WhatsApp templates',
            onRetry: () => ref.invalidate(waTemplatesProvider),
            builder: (_) => const SizedBox.shrink());
      }
      _loadFrom(saved.value);
    }
    // Pinned header + pinned save bar, list scrolls between them:
    // with ~20 templates the Save button used to scroll away with
    // the toolbar, so finishing an edit at the bottom meant
    // scrolling back to the top to save it.
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.lg, AppSpace.lg, AppSpace.lg, 0),
      child: TablePageColumn(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionToolbar(
            title: 'WhatsApp Templates',
            subtitle:
                'The exact message Twilio sends for every event. '
                'Placeholders: {title} {body} {department} {by} {date}',
            count: kNotificationEvents.length,
          ),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                        // Beside the switch and the reset button a
                        // phone leaves the name ~70 px when the chip
                        // shares its line ("Lead / / custom / er
                        // ass…" at 360): below the narrow breakpoint
                        // the chip goes under the name.
                        child: context.isNarrow
                            ? Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(e.label,
                                      style: AppType.h3()
                                          .copyWith(fontSize: 15)),
                                  const SizedBox(height: 4),
                                  (_enabled[e.id] ?? true)
                                      ? StatusChip.confirmed(e.id)
                                      : StatusChip.draft(e.id),
                                ],
                              )
                            : Row(children: [
                                Flexible(
                                  child: Text(e.label,
                                      maxLines: 2,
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
                      // No room for the words beside a name on a phone.
                      if (MediaQuery.sizeOf(context).width >= 600)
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
                    // An unknown placeholder would be sent to staff
                    // phones exactly as typed (audit R-22) — say so
                    // here, and Save refuses it too.
                    if (_unknownPlaceholders(
                            _controllers[e.id]!.text)
                        .isNotEmpty) ...[
                      const SizedBox(height: AppSpace.sm),
                      Text(
                          'Unknown placeholder '
                          '${_unknownPlaceholders(_controllers[e.id]!.text).join(', ')}'
                          ' — the sender only replaces {title} {body} '
                          '{department} {by} {date}. Anything else is '
                          'delivered exactly as typed.',
                          style: AppType.bodySmall(color: cc.error)),
                    ],
                  ],
                ),
              ),
            ),
                ],
              ),
            ),
          ),
          // Sticky save bar (e2, like the builder's action bar):
          // the one Save for the whole screen, always in reach.
          Container(
            margin: const EdgeInsets.only(top: AppSpace.sm),
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.smd, vertical: AppSpace.sm),
            decoration: BoxDecoration(
              color: cc.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: cc.line),
              boxShadow: AppShadows.e2,
            ),
            child: Wrap(
              spacing: AppSpace.md,
              runSpacing: AppSpace.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                    '${kNotificationEvents.length} templates — '
                    'edits apply on save.',
                    style: AppType.bodySmall(
                        color: cc.textSecondary)),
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
          ),
          const SizedBox(height: AppSpace.lg),
        ],
      ),
    );
  }
}
