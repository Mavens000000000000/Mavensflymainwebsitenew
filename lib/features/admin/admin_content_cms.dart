import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/cms_providers.dart';
import '../../data/models/cms_models.dart';
import 'admin_providers.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

/// Data-URI mime for an uploaded image name. WebP uploads were
/// labelled image/jpeg (only .png was checked), so the stored
/// data URI lied about its own bytes.
String _imageMime(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.webp')) return 'image/webp';
  return 'image/jpeg';
}

/// Website content manager: reviews, FAQs, offers, posts, hero text,
/// footer/contact and SEO — everything editable, nothing hardcoded.
class AdminContentCms extends StatelessWidget {
  const AdminContentCms({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 10,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The same screen header every other console section opens
          // with — this screen used to start cold at the tab strip.
          const Padding(
            padding: EdgeInsets.fromLTRB(
                AppSpace.lg, AppSpace.lg, AppSpace.lg, 0),
            child: SectionToolbar(
              title: 'Website Content',
              subtitle: 'Everything the public site shows — reviews, '
                  'FAQs, offers, posts, hero text and contact details. '
                  'Edits go live on save; hidden items stay saved here.',
            ),
          ),
          const SizedBox(height: AppSpace.smd),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
            child: const ConsoleTabBar(
              tabs: [
                'Reviews',
                'FAQs',
                'Offers',
                'News/Blog',
                'Airlines',
                'Booking Docs',
                'Pricing',
                'AI Bot',
                'Hero',
                'Contact & Footer',
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _ReviewsTab(),
                _FaqsTab(),
                _OffersTab(),
                _PostsTab(),
                _AirlinesTab(),
                _DocRequirementsTab(),
                const _PricingTab(),
                const _BotTab(),
                _SettingsFormTab(
                  doc: 'hero',
                  title: 'Homepage hero text',
                  fields: const [
                    ('title', 'Headline (use \\n for line break)', 2),
                    ('subtitle', 'Sub-headline', 3),
                    ('titleUr', 'Headline (Urdu, optional)', 2),
                    ('subtitleUr', 'Sub-headline (Urdu, optional)', 3),
                  ],
                ),
                _SettingsFormTab(
                  doc: 'site',
                  title: 'Contact, footer & socials',
                  fields: const [
                    ('whatsapp', 'WhatsApp number (92XXXXXXXXXX)', 1),
                    ('phoneDisplay', 'Phone shown on site', 1),
                    ('blurb', 'Footer company description', 3),
                    ('facebook', 'Facebook URL', 1),
                    ('instagram', 'Instagram URL', 1),
                    ('tiktok', 'TikTok URL', 1),
                    ('address', 'Office address', 2),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// AI assistant automation: enable switch, greeting/fallback texts and
/// keyword→answer rules.
class _BotTab extends ConsumerStatefulWidget {
  const _BotTab();

  @override
  ConsumerState<_BotTab> createState() => _BotTabState();
}

class _BotTabState extends ConsumerState<_BotTab> {
  final _greeting = TextEditingController();
  final _fallback = TextEditingController();
  bool _loaded = false;
  bool _saving = false;

  @override
  void dispose() {
    _greeting.dispose();
    _fallback.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(botSettingsProvider).value;
    final enabled = (settings?['enabled'] as bool?) ?? true;
    if (!_loaded && settings != null) {
      // toString, not a cast: a settings value written as another
      // type (console edit) must read as text, not crash the tab.
      _greeting.text = settings['greeting']?.toString() ?? '';
      _fallback.text = settings['fallback']?.toString() ?? '';
      _loaded = true;
    }
    final repo = ref.read(adminRepoProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminPanel(
            padding: const EdgeInsets.all(AppSpace.md),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Text('Assistant on the website',
                        style: AppType.h3().copyWith(fontSize: 17)),
                    const Spacer(),
                    Switch(
                      value: enabled,
                      activeThumbColor: cc.gold600,
                      // Immediate-save switch: failure was invisible
                      // and the switch silently snapped back
                      // (tiny-things NEW-09).
                      onChanged: (v) => runGuarded(
                          context,
                          () => repo.saveSettings('bot', {'enabled': v}),
                          success: v
                              ? 'Assistant on — live on the website.'
                              : 'Assistant off.'),
                    ),
                  ]),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                      'The bot answers from your rules below first, then '
                      'built-in knowledge (packages, visas, hotels, '
                      'tickets, transport). Anything it can\'t answer is '
                      'handed to WhatsApp and logged as a lead.',
                      style: AppType.bodySmall()),
                  const SizedBox(height: AppSpace.lg),
                  TextField(
                      controller: _greeting,
                      maxLines: 3,
                      decoration: const InputDecoration(
                          labelText: 'Greeting message')),
                  const SizedBox(height: AppSpace.md),
                  TextField(
                      controller: _fallback,
                      maxLines: 2,
                      decoration: const InputDecoration(
                          labelText:
                              'Fallback (when the bot has no answer)')),
                  const SizedBox(height: AppSpace.md),
                  FilledButton.icon(
                    onPressed: _saving
                        ? null
                        : () async {
                            setState(() => _saving = true);
                            try {
                              await repo.saveSettings('bot', {
                                'greeting': _greeting.text.trim(),
                                'fallback': _fallback.text.trim(),
                              });
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content: Text('Saved — live now.')));
                              }
                            } catch (e) {
                              // Quieter than the other two: this one had
                              // no success message either, so a denied
                              // save and a good one were indistinguishable
                              // from the outside.
                              if (context.mounted) {
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(SnackBar(
                                        backgroundColor: cc.error,
                                        content:
                                            Text('Nothing was saved: $e')));
                              }
                            } finally {
                              if (mounted) {
                                setState(() => _saving = false);
                              }
                            }
                          },
                    icon: const Icon(Icons.save_outlined),
                    label: Text(_saving ? 'Saving…' : 'Save texts'),
                  ),
                ],
              ),
          ),
          const SizedBox(height: AppSpace.lg),
          Text('Automation rules', style: AppType.h3()),
          const SizedBox(height: 4),
          Text(
              'If a visitor\'s message contains any keyword, the bot sends '
              'your reply. Example — keywords: "ramadan, ramzan" › reply '
              'with your Ramadan offer.',
              style: AppType.bodySmall()),
          SizedBox(
            height: 420,
            child: _CrudList<BotRule>(
              collection: 'botRules',
              itemsOf: (r) => r.watch(botRulesProvider),
              labelOf: (b) => b.keywords.join(', '),
              detailOf: (b) => b.reply,
              enabledOf: (b) => b.enabled,
              idOf: (b) => b.id,
              onEdit: (context, ref, existing) {
                final keywords = TextEditingController(
                    text: existing?.keywords.join(', '));
                final reply =
                    TextEditingController(text: existing?.reply);
                _formDialog(context,
                    title:
                        existing == null ? 'New Rule' : 'Edit Rule',
                    fields: [
                      ('Keywords (comma separated)', keywords, 2),
                      ('Bot reply', reply, 4),
                    ], onSave: () async {
                  await ref.read(adminRepoProvider).saveDoc(
                      'botRules',
                      existing?.id,
                      BotRule(
                        keywords: keywords.text
                            .split(',')
                            .map((k) => k.trim().toLowerCase())
                            .where((k) => k.isNotEmpty)
                            .toList(),
                        reply: reply.text.trim(),
                        order: existing?.order ??
                            DateTime.now().millisecondsSinceEpoch ~/
                                1000,
                        enabled: existing?.enabled ?? true,
                      ).toMap(),
                      logAs: 'Bot rule "${keywords.text.trim()}"');
                });
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Generic list-CRUD tab.
class _CrudList<T> extends ConsumerWidget {
  const _CrudList({
    required this.collection,
    required this.itemsOf,
    required this.labelOf,
    required this.detailOf,
    required this.enabledOf,
    required this.idOf,
    required this.onEdit,
  });

  final String collection;
  final AsyncValue<List<T>> Function(WidgetRef) itemsOf;
  final String Function(T) labelOf;
  final String Function(T) detailOf;
  final bool Function(T) enabledOf;
  final String Function(T) idOf;
  final void Function(BuildContext, WidgetRef, T?) onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(adminRepoProvider);
    final items = itemsOf(ref);
    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: () => onEdit(context, ref, null),
              icon: const Icon(Icons.add),
              label: const Text('Add'),
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          Expanded(
            child: AsyncSection<List<T>>(
              value: items,
              what: 'the $collection list',
              builder: (list) => list.isEmpty
                  ? EmptyState.noneExist(
                      icon: Icons.article_outlined,
                      title: 'Nothing here yet',
                      message: 'The site shows its built-in content '
                          'until you add items here.',
                      action: FilledButton.icon(
                        onPressed: () => onEdit(context, ref, null),
                        icon: const Icon(Icons.add),
                        label: const Text('Add the first item'),
                      ),
                    )
                  : ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: 6),
                      itemBuilder: (context, i) {
                        final item = list[i];
                        return AdminPanel(
                          child: ListTile(
                            dense: true,
                            title: Row(children: [
                              Flexible(
                                child: Text(labelOf(item),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppType.h3().copyWith(
                                        fontSize: 14,
                                        color: enabledOf(item)
                                            ? cc.textPrimary
                                            : cc.textTertiary)),
                              ),
                              const SizedBox(width: 8),
                              // Live vs hidden at a glance — the eye
                              // toggle alone made the operator read
                              // every row's title colour.
                              enabledOf(item)
                                  ? const StatusChip.confirmed('Live')
                                  : const StatusChip.draft('Hidden'),
                            ]),
                            subtitle: Text(detailOf(item),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.bodySmall()
                                    .copyWith(fontSize: 11.5)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  iconSize: 16,
                                  tooltip: enabledOf(item)
                                      ? 'Hide from site'
                                      : 'Show on site',
                                  // Fire-and-forget before: a failed
                                  // toggle snapped back with no reason
                                  // (tiny-things NEW-06).
                                  onPressed: () => runGuarded(
                                      context,
                                      () => repo.setEnabled(
                                          collection,
                                          idOf(item),
                                          !enabledOf(item)),
                                      success: enabledOf(item)
                                          ? 'Hidden from the site.'
                                          : 'Live on the site.'),
                                  icon: Icon(enabledOf(item)
                                      ? Icons.visibility
                                      : Icons.visibility_off),
                                ),
                                IconButton(
                                  iconSize: 16,
                                  tooltip: 'Edit',
                                  onPressed: () =>
                                      onEdit(context, ref, item),
                                  icon:
                                      const Icon(Icons.edit_outlined),
                                ),
                                IconButton(
                                  iconSize: 16,
                                  tooltip: 'Delete',
                                  // Customer-facing content: one
                                  // misclick must not silently remove
                                  // a live review, FAQ or offer.
                                  onPressed: () async {
                                    final sure = await confirmDialog(
                                        context,
                                        title: 'Delete this item?',
                                        message:
                                            'It disappears from the '
                                            'public website '
                                            'immediately. There is no '
                                            'undo.');
                                    if (sure && context.mounted) {
                                      // Discarded future before: a
                                      // denied delete was invisible
                                      // (tiny-things NEW-06).
                                      await runGuarded(
                                          context,
                                          () => repo.deleteDoc(
                                              collection, idOf(item)),
                                          success: 'Deleted.');
                                    }
                                  },
                                  icon: Icon(
                                      Icons.delete_outline,
                                      color: cc.error),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _formDialog(
  BuildContext context, {
  required String title,
  required List<(String label, TextEditingController c, int lines)> fields,
  required Future<void> Function() onSave,
}) async {
  var saving = false;
  String? firstFieldError;
  await showDialog(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: dialogWidth(context, 480),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (i, (label, c, lines)) in fields.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.md),
                  child: TextField(
                    controller: c,
                    maxLines: lines,
                    onChanged: i == 0
                        ? (_) =>
                            setLocal(() => firstFieldError = null)
                        : null,
                    decoration: InputDecoration(
                        labelText: label,
                        errorText: i == 0 ? firstFieldError : null),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed:
                saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          // No busy-disable before: a double-tap on a new item fired
          // two saves and created duplicates (tiny-things NEW-10).
          onPressed: saving
              ? null
              : () async {
            // The first field is the item's identity in every
            // caller (question, title, keywords) — a blank one
            // published a nameless row on the live site.
            if (fields.isNotEmpty &&
                fields.first.$2.text.trim().isEmpty) {
              setLocal(() => firstFieldError =
                  '${fields.first.$1} cannot be empty.');
              return;
            }
            setLocal(() => saving = true);
            // The dialog used to close whatever happened. A save the
            // rules refused looked exactly like a save that worked —
            // the form vanished, the list did not change, and the
            // operator's own typing was gone with it. It closes on
            // success now, and stays open with the reason on failure so
            // the text can be saved again once access is granted.
            final saved = await runGuarded(context, onSave,
                success: 'Saved.');
            if (context.mounted) setLocal(() => saving = false);
            if (saved && context.mounted) Navigator.pop(context);
          },
          child: Text(saving ? 'Saving…' : 'Save'),
        ),
      ],
      ),
    ),
  );
  // Callers create these controllers solely for this dialog and
  // never reuse them; they were leaked on every open before.
  for (final (_, c, _) in fields) {
    c.dispose();
  }
}

class _ReviewsTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _CrudList<Review>(
      collection: 'reviews',
      itemsOf: (r) => r.watch(reviewsProvider),
      labelOf: (r) => '${r.name} — ${r.stars}-star'
          '${r.imageData != null ? '  (photo)' : ''}'
          '${(r.videoUrl ?? '').isNotEmpty ? '  (video)' : ''}',
      detailOf: (r) => r.quote,
      enabledOf: (r) => r.enabled,
      idOf: (r) => r.id,
      onEdit: _showReviewDialog,
    );
  }

  // Custom dialog: text fields + photo/screenshot upload + video URL.
  void _showReviewDialog(
      BuildContext context, WidgetRef ref, Review? existing) {
    final name = TextEditingController(text: existing?.name);
    final detail = TextEditingController(text: existing?.detail);
    final quote = TextEditingController(text: existing?.quote);
    // A 1–5 rating is a CHOICE, not free text: it used to be a text
    // field whose garbage saved silently as 5 (NEW-14). Five
    // selectable tiles make an invalid rating untypeable, so the
    // old parse-and-refuse path is gone because it cannot occur.
    var stars = (existing?.stars ?? 5).clamp(1, 5);
    final video = TextEditingController(text: existing?.videoUrl);
    String? imageData = existing?.imageData;
    var saving = false;
    String? nameError;
    showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'New Review' : 'Edit Review'),
          content: SizedBox(
            width: dialogWidth(context, 480),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (label, c, lines) in [
                    ('Customer name', name, 1),
                    ('Detail (e.g. Executive Umrah — Lahore)', detail, 1),
                    ('Quote', quote, 3),
                    ('Video URL (YouTube or .mp4, optional)', video, 1),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpace.md),
                      child: TextField(
                        controller: c,
                        maxLines: lines,
                        onChanged: c == name
                            ? (_) =>
                                setDialogState(() => nameError = null)
                            : null,
                        decoration: InputDecoration(
                            labelText: label,
                            errorText: c == name ? nameError : null),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Stars',
                            style: AppType.bodySmall(
                                    color: cc.textPrimary)
                                .copyWith(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        Row(children: [
                          for (var i = 1; i <= 5; i++) ...[
                            if (i > 1)
                              const SizedBox(width: AppSpace.sm),
                            Expanded(
                              child: ConsoleSelectCard(
                                label: '$i',
                                leading: Icons.star,
                                selected: stars == i,
                                onSelected: (_) =>
                                    setDialogState(() => stars = i),
                              ),
                            ),
                          ],
                        ]),
                      ],
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            const typeGroup = XTypeGroup(
                                label: 'Images',
                                extensions: [
                                  'png', 'jpg', 'jpeg', 'webp' //
                                ]);
                            final file = await openFile(
                                acceptedTypeGroups: [typeGroup]);
                            if (file == null) return;
                            final bytes = await file.readAsBytes();
                            if (bytes.length > 600 * 1024) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content: Text(
                                            'Image too large (max 600 KB).')));
                              }
                              return;
                            }
                            final mime = _imageMime(file.name);
                            setDialogState(() => imageData =
                                'data:$mime;base64,${base64Encode(bytes)}');
                          },
                          icon: const Icon(Icons.add_photo_alternate_outlined,
                              size: 18),
                          label: Text(imageData == null
                              ? 'Add photo / screenshot'
                              : 'Photo attached'),
                        ),
                      ),
                      if (imageData != null)
                        IconButton(
                          tooltip: 'Remove photo',
                          onPressed: () =>
                              setDialogState(() => imageData = null),
                          icon: const Icon(Icons.close, size: 18),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed:
                    saving ? null : () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                // `stars` is tile-chosen 1–5 by construction — the
                // old text parse (garbage silently saved as 5,
                // NEW-14) has nothing left to refuse.
                final parsedStars = stars;
                // A nameless review must not reach the homepage.
                if (name.text.trim().isEmpty) {
                  setDialogState(() =>
                      nameError = 'Give the reviewer a name.');
                  return;
                }
                setDialogState(() => saving = true);
                final saved = await runGuarded(
                    context,
                    () => ref.read(adminRepoProvider).saveDoc(
                    'reviews',
                    existing?.id,
                    Review(
                      name: name.text.trim(),
                      detail: detail.text.trim(),
                      quote: quote.text.trim(),
                      stars: parsedStars,
                      order: existing?.order ??
                          DateTime.now().millisecondsSinceEpoch ~/ 1000,
                      enabled: existing?.enabled ?? true,
                      imageData: imageData,
                      videoUrl: video.text.trim().isEmpty
                          ? null
                          : video.text.trim(),
                    ).toMap(),
                    logAs: 'Review by ${name.text.trim()}'),
                    success: 'Review saved.');
                if (context.mounted) {
                  setDialogState(() => saving = false);
                }
                if (saved && context.mounted) Navigator.pop(context);
              },
              child: Text(saving ? 'Saving…' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AirlinesTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _CrudList<Airline>(
      collection: 'airlines',
      itemsOf: (r) => r.watch(airlinesProvider),
      labelOf: (a) => '${a.name}${a.logoData != null ? '  (logo)' : ''}',
      detailOf: (a) => a.logoData != null
          ? 'Logo uploaded — shown on the homepage card'
          : 'No logo yet — a monogram badge is shown instead',
      enabledOf: (a) => a.enabled,
      idOf: (a) => a.id,
      onEdit: _showAirlineDialog,
    );
  }

  void _showAirlineDialog(
      BuildContext context, WidgetRef ref, Airline? existing) {
    final name = TextEditingController(text: existing?.name);
    String? logoData = existing?.logoData;
    var saving = false;
    String? nameError;
    showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'New Airline' : 'Edit Airline'),
          content: SingleChildScrollView(child: SizedBox(
            width: dialogWidth(context, 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  onChanged: (_) =>
                      setDialogState(() => nameError = null),
                  decoration: InputDecoration(
                      labelText: 'Airline name (e.g. QATAR AIRWAYS)',
                      errorText: nameError),
                ),
                const SizedBox(height: AppSpace.md),
                Row(
                  children: [
                    if (logoData != null && logoData!.contains(','))
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpace.sm),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.memory(
                              base64Decode(logoData!.split(',').last),
                              width: 42,
                              height: 42,
                              fit: BoxFit.contain),
                        ),
                      ),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          const typeGroup = XTypeGroup(
                              label: 'Images',
                              extensions: ['png', 'jpg', 'jpeg', 'webp']);
                          final file = await openFile(
                              acceptedTypeGroups: [typeGroup]);
                          if (file == null) return;
                          final bytes = await file.readAsBytes();
                          if (bytes.length > 600 * 1024) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text(
                                          'Logo too large (max 600 KB). '
                                          'PNG with transparency looks '
                                          'best.')));
                            }
                            return;
                          }
                          final mime = _imageMime(file.name);
                          setDialogState(() => logoData =
                              'data:$mime;base64,${base64Encode(bytes)}');
                        },
                        icon: const Icon(Icons.upload_outlined, size: 18),
                        label: Text(logoData == null
                            ? 'Upload logo (PNG best)'
                            : 'Replace logo'),
                      ),
                    ),
                    if (logoData != null)
                      IconButton(
                        tooltip: 'Remove logo',
                        onPressed: () =>
                            setDialogState(() => logoData = null),
                        icon: const Icon(Icons.close, size: 18),
                      ),
                  ],
                ),
              ],
            ),
          )),
          actions: [
            TextButton(
                onPressed:
                    saving ? null : () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                // A nameless airline card must not reach the
                // homepage partners section.
                if (name.text.trim().isEmpty) {
                  setDialogState(() =>
                      nameError = 'Give the airline a name.');
                  return;
                }
                setDialogState(() => saving = true);
                final saved = await runGuarded(
                    context,
                    () => ref.read(adminRepoProvider).saveDoc(
                    'airlines',
                    existing?.id,
                    Airline(
                      name: name.text.trim(),
                      order: existing?.order ??
                          DateTime.now().millisecondsSinceEpoch ~/ 1000,
                      enabled: existing?.enabled ?? true,
                      logoData: logoData,
                    ).toMap(),
                    logAs: 'Airline "${name.text.trim()}"'),
                    success: 'Airline saved.');
                if (context.mounted) {
                  setDialogState(() => saving = false);
                }
                if (saved && context.mounted) Navigator.pop(context);
              },
              child: Text(saving ? 'Saving…' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DocRequirementsTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _CrudList<DocRequirement>(
      collection: 'docRequirements',
      itemsOf: (r) => r.watch(docRequirementsProvider),
      labelOf: (d) => d.title,
      detailOf: (d) => 'Required for: ${d.appliesTo}',
      enabledOf: (d) => d.enabled,
      idOf: (d) => d.id,
      onEdit: (context, ref, existing) {
        final title = TextEditingController(text: existing?.title);
        var appliesTo = existing?.appliesTo ?? 'all';
        var saving = false;
        String? titleError;
        showDialog<void>(
          context: context,
          builder: (context) => StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              title: Text(existing == null
                  ? 'New Required Document'
                  : 'Edit Required Document'),
              content: SingleChildScrollView(child: SizedBox(
                width: dialogWidth(context, 480),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: title,
                      onChanged: (_) =>
                          setDialogState(() => titleError = null),
                      decoration: InputDecoration(
                          labelText:
                              'Document title (e.g. Passport front page)',
                          errorText: titleError),
                    ),
                    const SizedBox(height: AppSpace.md),
                    // Three fixed choices as selectable tiles (the
                    // console's selection grammar), not a dropdown
                    // that hides two of the three answers behind a
                    // tap. Same three stored values.
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Required for bookings of',
                          style: AppType.bodySmall(
                                  color: cc.textPrimary)
                              .copyWith(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(height: 6),
                    for (final (value, label) in const [
                      ('all', 'All bookings'),
                      ('umrah', 'Umrah packages only'),
                      ('tours', 'Tours only'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: ConsoleSelectCard(
                          label: label,
                          selected: appliesTo == value,
                          onSelected: (_) =>
                              setDialogState(() => appliesTo = value),
                        ),
                      ),
                  ],
                ),
              )),
              actions: [
                TextButton(
                    onPressed: saving
                        ? null
                        : () => Navigator.pop(context),
                    child: const Text('Cancel')),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                    // A nameless required-document row would ask
                    // customers for an unnamed upload.
                    if (title.text.trim().isEmpty) {
                      setDialogState(() => titleError =
                          'Give the document a title.');
                      return;
                    }
                    setDialogState(() => saving = true);
                    final saved = await runGuarded(
                        context,
                        () => ref.read(adminRepoProvider).saveDoc(
                        'docRequirements',
                        existing?.id,
                        DocRequirement(
                          title: title.text.trim(),
                          appliesTo: appliesTo,
                          order: existing?.order ??
                              DateTime.now().millisecondsSinceEpoch ~/
                                  1000,
                          enabled: existing?.enabled ?? true,
                        ).toMap(),
                        logAs:
                            'Booking document "${title.text.trim()}"'),
                        success: 'Booking document saved.');
                    if (context.mounted) {
                      setDialogState(() => saving = false);
                    }
                    if (saved && context.mounted) Navigator.pop(context);
                  },
                  child: Text(saving ? 'Saving…' : 'Save'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Booking calculator settings: tax % and discount % applied live in the
/// booking summary. Stored as numbers in settings/pricing.
class _PricingTab extends ConsumerStatefulWidget {
  const _PricingTab();

  @override
  ConsumerState<_PricingTab> createState() => _PricingTabState();
}

class _PricingTabState extends ConsumerState<_PricingTab> {
  final _tax = TextEditingController();
  final _discount = TextEditingController();
  bool _loaded = false;
  bool _saving = false;
  String? _taxError;
  String? _discountError;

  /// Judges one percentage field: a usable 0–100 number, or the
  /// reason it cannot go live. An unparseable value used to save as
  /// 0% under a "Saved — live now" message (audit M-7); an empty
  /// field is refused too, with the way out named — type 0 to
  /// disable the line.
  String? _pctError(String label, DecimalParseResult parsed) {
    if (parsed.isEmpty) {
      return '$label is empty — enter 0 to disable this line.';
    }
    if (!parsed.isValid) return parsed.error;
    final v = parsed.value!;
    if (v < 0 || v > 100) return '$label must be between 0 and 100.';
    return null;
  }

  @override
  void dispose() {
    _tax.dispose();
    _discount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(pricingSettingsProvider).value;
    if (!_loaded && settings != null) {
      _tax.text = '${(settings['taxPct'] as num?) ?? 0}';
      _discount.text = '${(settings['discountPct'] as num?) ?? 0}';
      _loaded = true;
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: AdminPanel(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Booking price calculator', style: AppType.h3()),
            const SizedBox(height: 4),
            Text(
                'Applied live in the booking summary: subtotal − discount, '
                'then tax on the remainder. Set 0 to hide a line.',
                style: AppType.bodySmall()),
            const SizedBox(height: AppSpace.lg),
            // The two percentages are one decision (subtotal −
            // discount, then tax) — paired on desktop, stacked on a
            // phone, instead of two full-width fields pretending to
            // be unrelated.
            AdaptiveRow(spacing: AppSpace.md, children: [
              Expanded(
                child: TextField(
                  controller: _tax,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() => _taxError = null),
                  decoration: InputDecoration(
                      labelText: 'Tax %',
                      suffixText: '%',
                      errorText: _taxError),
                ),
              ),
              Expanded(
                child: TextField(
                  controller: _discount,
                  keyboardType: TextInputType.number,
                  onChanged: (_) =>
                      setState(() => _discountError = null),
                  decoration: InputDecoration(
                      labelText: 'Discount %',
                      suffixText: '%',
                      errorText: _discountError),
                ),
              ),
            ]),
            const SizedBox(height: AppSpace.lg),
            FilledButton.icon(
              onPressed: _saving
                  ? null
                  : () async {
                      final tax = parseDecimalInput(_tax.text);
                      final discount =
                          parseDecimalInput(_discount.text);
                      final taxError = _pctError('Tax %', tax);
                      final discountError =
                          _pctError('Discount %', discount);
                      if (taxError != null || discountError != null) {
                        setState(() {
                          _taxError = taxError;
                          _discountError = discountError;
                        });
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text(
                                    'Nothing was saved — fix the '
                                    'highlighted percentage.')));
                        return;
                      }
                      setState(() => _saving = true);
                      try {
                        await ref
                            .read(adminRepoProvider)
                            .saveSettings('pricing', {
                          'taxPct': tax.value!,
                          'discountPct': discount.value!,
                        });
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Saved — live now.')));
                        }
                      } catch (e) {
                        // saveSettings turns permission-denied into a
                        // StateError worded for exactly this screen,
                        // and an async onPressed throws it into the
                        // zone where NOTHING renders it — there is no
                        // runZonedGuarded anywhere in lib/.
                        //
                        // This screen is gated on content.edit, but
                        // settings/{id} is super-admin only in
                        // firestore.rules. So a marketing hire pressed
                        // Save, watched "Saving…" flip back to "Save",
                        // got no message either way, and the site kept
                        // serving the old value. The same widget in
                        // admin_finance_saas.dart has carried this
                        // catch for months — "a denied save vanished
                        // into the void and the operator assumed it
                        // took"; these copies never got it.
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              backgroundColor: cc.error,
                              content: Text('Nothing was saved: $e')));
                        }
                      } finally {
                        if (mounted) setState(() => _saving = false);
                      }
                    },
              icon: const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Saving…' : 'Save'),
            ),
          ],
          ),
        ),
      ),
    );
  }
}

class _FaqsTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _CrudList<FaqDoc>(
      collection: 'faqs',
      itemsOf: (r) => r.watch(faqsProvider),
      labelOf: (f) => f.question,
      detailOf: (f) => '${f.category} · ${f.answer}',
      enabledOf: (f) => f.enabled,
      idOf: (f) => f.id,
      onEdit: (context, ref, existing) {
        final q = TextEditingController(text: existing?.question);
        final a = TextEditingController(text: existing?.answer);
        final cat = TextEditingController(
            text: existing?.category ?? 'General');
        _formDialog(context,
            title: existing == null ? 'New FAQ' : 'Edit FAQ',
            fields: [
              ('Question', q, 2),
              ('Answer', a, 4),
              ('Category (Bookings/Umrah/Visas/Payments…)', cat, 1),
            ], onSave: () async {
          await ref.read(adminRepoProvider).saveDoc(
              'faqs',
              existing?.id,
              FaqDoc(
                question: q.text.trim(),
                answer: a.text.trim(),
                category: cat.text.trim(),
                order: existing?.order ??
                    DateTime.now().millisecondsSinceEpoch ~/ 1000,
                enabled: existing?.enabled ?? true,
              ).toMap(),
              logAs: 'FAQ "${q.text.trim()}"');
        });
      },
    );
  }
}

class _OffersTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _CrudList<Offer>(
      collection: 'offers',
      itemsOf: (r) => r.watch(offersProvider),
      labelOf: (o) => '${o.badge} — ${o.title}',
      detailOf: (o) => '${o.detail} › ${o.targetPath}',
      enabledOf: (o) => o.enabled,
      idOf: (o) => o.id,
      onEdit: (context, ref, existing) {
        final title = TextEditingController(text: existing?.title);
        final detail = TextEditingController(text: existing?.detail);
        final badge =
            TextEditingController(text: existing?.badge ?? 'OFFER');
        final target = TextEditingController(
            text: existing?.targetPath ?? '/umrah-packages');
        _formDialog(context,
            title: existing == null ? 'New Offer' : 'Edit Offer',
            fields: [
              ('Title (e.g. Ramadan Umrah Early-Bird)', title, 1),
              ('Detail line', detail, 2),
              ('Badge (OFFER / HOT / NEW)', badge, 1),
              ('Target path (/umrah-packages)', target, 1),
            ], onSave: () async {
          await ref.read(adminRepoProvider).saveDoc(
              'offers',
              existing?.id,
              Offer(
                title: title.text.trim(),
                detail: detail.text.trim(),
                badge: badge.text.trim(),
                targetPath: target.text.trim(),
                order: existing?.order ??
                    DateTime.now().millisecondsSinceEpoch ~/ 1000,
                enabled: existing?.enabled ?? true,
              ).toMap(),
              logAs: 'Offer "${title.text.trim()}"');
        });
      },
    );
  }
}

class _PostsTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _CrudList<Post>(
      collection: 'posts',
      itemsOf: (r) => r.watch(postsProvider),
      labelOf: (p) => p.title,
      detailOf: (p) => p.body,
      enabledOf: (p) => p.enabled,
      idOf: (p) => p.id,
      onEdit: (context, ref, existing) {
        final title = TextEditingController(text: existing?.title);
        final body = TextEditingController(text: existing?.body);
        final image = TextEditingController(text: existing?.imageUrl);
        _formDialog(context,
            title: existing == null
                ? 'New Post / Announcement'
                : 'Edit Post',
            fields: [
              ('Title', title, 1),
              ('Body (plain text, blank line = paragraph)', body, 8),
              ('Image URL (optional)', image, 1),
            ], onSave: () async {
          await ref.read(adminRepoProvider).saveDoc(
              'posts',
              existing?.id,
              Post(
                title: title.text.trim(),
                body: body.text.trim(),
                imageUrl: image.text.trim().isEmpty
                    ? null
                    : image.text.trim(),
                publishedAt: existing?.publishedAt,
                enabled: existing?.enabled ?? true,
              ).toMap(),
              logAs: 'Post "${title.text.trim()}"');
        });
      },
    );
  }
}

/// Simple key-value settings editor bound to settings/{doc}.
class _SettingsFormTab extends ConsumerStatefulWidget {
  const _SettingsFormTab(
      {required this.doc, required this.title, required this.fields});

  final String doc;
  final String title;
  final List<(String key, String label, int lines)> fields;

  @override
  ConsumerState<_SettingsFormTab> createState() =>
      _SettingsFormTabState();
}

class _SettingsFormTabState extends ConsumerState<_SettingsFormTab> {
  final Map<String, TextEditingController> _controllers = {};
  bool _loaded = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    for (final (key, _, _) in widget.fields) {
      _controllers[key] = TextEditingController();
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.doc == 'hero'
        ? ref.watch(heroSettingsProvider).value
        : ref.watch(siteSettingsProvider).value;
    if (!_loaded && settings != null) {
      for (final e in _controllers.entries) {
        // toString, not a cast — same reason as the bot tab: a
        // non-string settings value must not crash the form.
        e.value.text = settings[e.key]?.toString() ?? '';
      }
      _loaded = true;
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: AdminPanel(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, style: AppType.h3()),
            const SizedBox(height: 4),
            Text('Leave a field empty to use the built-in default.',
                style: AppType.bodySmall()),
            const SizedBox(height: AppSpace.lg),
            for (final (key, label, lines) in widget.fields)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.md),
                child: TextField(
                  controller: _controllers[key],
                  maxLines: lines,
                  decoration: InputDecoration(labelText: label),
                ),
              ),
            FilledButton.icon(
              onPressed: _saving
                  ? null
                  : () async {
                      setState(() => _saving = true);
                      try {
                        await ref.read(adminRepoProvider).saveSettings(
                            widget.doc, {
                          for (final e in _controllers.entries)
                            e.key: e.value.text.trim()
                        });
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Saved — live now.')));
                        }
                      } catch (e) {
                        // saveSettings turns permission-denied into a
                        // StateError worded for exactly this screen,
                        // and an async onPressed throws it into the
                        // zone where NOTHING renders it — there is no
                        // runZonedGuarded anywhere in lib/.
                        //
                        // This screen is gated on content.edit, but
                        // settings/{id} is super-admin only in
                        // firestore.rules. So a marketing hire pressed
                        // Save, watched "Saving…" flip back to "Save",
                        // got no message either way, and the site kept
                        // serving the old value. The same widget in
                        // admin_finance_saas.dart has carried this
                        // catch for months — "a denied save vanished
                        // into the void and the operator assumed it
                        // took"; these copies never got it.
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              backgroundColor: cc.error,
                              content: Text('Nothing was saved: $e')));
                        }
                      } finally {
                        if (mounted) setState(() => _saving = false);
                      }
                    },
              icon: const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Saving…' : 'Save'),
            ),
          ],
          ),
        ),
      ),
    );
  }
}

