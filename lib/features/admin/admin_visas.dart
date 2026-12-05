import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/package_card.dart' show formatPkr;
import '../../data/cms_providers.dart';
import '../../data/content/content_models.dart';
import 'admin_providers.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

/// Visas manager — Super Admin + Visa department. Every visa's rates
/// (day-based tiers), requirements, cover photo, processing info and
/// visibility is edited here. Saves override the built-in defaults per
/// slug; deleting an override reverts that visa to the built-in values.
class AdminVisasScreen extends ConsumerWidget {
  const AdminVisasScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Loading, error and empty each say what they ARE — the bare
    // `.value ?? []` rendered all three as a blank screen, which on
    // the screen that prices visas read as "all the visas are gone".
    final visasAsync = ref.watch(visaProductsProvider);
    if (!visasAsync.hasValue) {
      return AsyncSection<List<VisaCountry>>(
          value: visasAsync,
          what: 'the visa list',
          onRetry: () => ref.invalidate(visaProductsProvider),
          builder: (_) => const SizedBox.shrink());
    }
    final visas = visasAsync.value!;
    // Layout restructure (§2.10): toolbar pinned, list virtualised;
    // tier prices render as chips (label + price) instead of one
    // joined subtitle line; subtitle shortened to one line.
    return Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionToolbar(
            title: 'Visas',
            subtitle: 'Visa rates, requirements and covers — changes '
                'go live instantly.',
            count: visas.length,
            actions: [
              FilledButton.icon(
                onPressed: () => _edit(context, ref, null),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New Visa'),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.smd),
          Expanded(
            child: visas.isEmpty
                ? EmptyState.noneExist(
                    icon: Icons.approval_outlined,
                    title: 'No visas configured yet',
                    message: 'Add the first country — rates, day '
                        'tiers, requirements and cover photo.',
                    action: FilledButton.icon(
                      onPressed: () => _edit(context, ref, null),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('New Visa'),
                    ),
                  )
                : ListView.builder(
                    itemCount: visas.length,
                    itemBuilder: (context, i) {
                      final v = visas[i];
                      return Padding(
                        padding:
                            const EdgeInsets.only(bottom: AppSpace.sm),
                        child: AdminPanel(
                          child: ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: AppSpace.md, vertical: 2),
                            // Same leading disc as the sibling
                            // catalogue rows (Packages / Group
                            // Tickets) — a bare icon read as the
                            // odd one out.
                            leading: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: (v.enabled
                                        ? cc.ink600
                                        : cc.textTertiary)
                                    .withValues(alpha: .1),
                                border: Border.all(
                                    color: v.enabled
                                        ? cc.ink600
                                        : cc.textTertiary),
                              ),
                              child: Icon(
                                  v.enabled
                                      ? Icons.approval_outlined
                                      : Icons.visibility_off_outlined,
                                  size: 19,
                                  color: v.enabled
                                      ? cc.ink600
                                      : cc.textTertiary),
                            ),
                            title: Row(
                              children: [
                                Flexible(
                                  child: Text(v.country,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppType.h3()
                                          .copyWith(fontSize: 15)),
                                ),
                                if (v.popular) ...[
                                  const SizedBox(width: 8),
                                  StatusChip.custom('POPULAR',
                                      foreground: cc.gold700,
                                      background: cc.gold100),
                                ],
                                const SizedBox(width: 8),
                                v.enabled
                                    ? const StatusChip.confirmed('Visible')
                                    : const StatusChip.draft('Hidden'),
                              ],
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    v.visaType,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppType.bodySmall(),
                                  ),
                                  const SizedBox(height: 6),
                                  if (v.tiers.isEmpty)
                                    Text('no rates set',
                                        style: AppType.bodySmall(
                                            color: cc.textTertiary))
                                  else
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        for (final t in v.tiers)
                                          Container(
                                            padding:
                                                const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 3),
                                            decoration: BoxDecoration(
                                              color: cc.mist,
                                              borderRadius:
                                                  BorderRadius.circular(
                                                      AppRadius.pill),
                                            ),
                                            child: Text(
                                              '${t.label} · '
                                              '${formatPkr(t.pricePkr)}',
                                              style: AppType.bodySmall(
                                                      color:
                                                          cc.textPrimary)
                                                  .copyWith(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      fontFeatures: const [
                                                    FontFeature
                                                        .tabularFigures()
                                                  ]),
                                            ),
                                          ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                            trailing: IconButton(
                              tooltip: 'Edit',
                              icon: const Icon(Icons.edit_outlined,
                                  size: 19),
                              onPressed: () => _edit(context, ref, v),
                            ),
                            onTap: () => _edit(context, ref, v),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _edit(BuildContext context, WidgetRef ref, VisaCountry? v) {
    showDialog(
      context: context,
      builder: (_) => _VisaEditor(existing: v),
    );
  }
}

class _VisaEditor extends ConsumerStatefulWidget {
  const _VisaEditor({this.existing});
  final VisaCountry? existing;

  @override
  ConsumerState<_VisaEditor> createState() => _VisaEditorState();
}

class _VisaEditorState extends ConsumerState<_VisaEditor> {
  final _formKey = GlobalKey<FormState>();
  late final v = widget.existing;
  late final _slug = TextEditingController(text: v?.slug);
  late final _country = TextEditingController(text: v?.country);
  late final _type = TextEditingController(text: v?.visaType);
  late final _processing =
      TextEditingController(text: v?.processingTime);
  late final _stay = TextEditingController(text: v?.stayLength);
  late final _cover = TextEditingController(text: v?.imageUrl);
  late final _overview = TextEditingController(text: v?.overview);
  late final _tiers = TextEditingController(
      text: v?.tiers
          .map((t) => '${t.label} | ${t.pricePkr}')
          .join('\n'));
  late final _requirements =
      TextEditingController(text: v?.requirements.join('\n'));
  late final _notes = TextEditingController(text: v?.notes);
  late bool _popular = v?.popular ?? false;
  late bool _enabled = v?.enabled ?? true;
  bool _saving = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: cc.gold100,
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Icon(Icons.approval_outlined,
              size: 17, color: cc.gold600),
        ),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Text(v == null ? 'New Visa' : 'Edit ${v!.country}',
              overflow: TextOverflow.ellipsis),
        ),
      ]),
      content: ConstrainedBox(
        // Bounded width AND height, so the summary strip and the
        // error banner below the scroll stay pinned with the
        // actions (the Add Booking pattern).
        constraints: BoxConstraints(
          maxWidth: dialogWidth(context, 560),
          maxHeight: MediaQuery.sizeOf(context).height * .62,
        ),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionCard(
                        icon: Icons.visibility_outlined,
                        title: 'Visibility',
                        children: [
                          Row(children: [
                  Row(children: [
                    Switch(
                        value: _enabled,
                        onChanged: (x) =>
                            setState(() => _enabled = x)),
                    const Text('Visible'),
                  ]),
                  const SizedBox(width: AppSpace.lg),
                  Row(children: [
                    Switch(
                        value: _popular,
                        activeThumbColor: cc.gold600,
                        onChanged: (x) =>
                            setState(() => _popular = x)),
                    const Text('Popular'),
                  ]),
                          ]),
                        ],
                      ),
                      _sectionCard(
                        icon: Icons.badge_outlined,
                        title: 'Basics',
                        children: [
                _field(_country, 'Country / destination *',
                    validator: (x) => (x == null || x.trim().isEmpty)
                        ? 'Required'
                        : null),
                _field(_slug, 'URL slug * (e.g. uae — cannot change later)',
                    enabled: v == null,
                    validator: (x) {
                      final t = (x ?? '').trim();
                      if (t.isEmpty) return 'Required';
                      if (!RegExp(r'^[a-z0-9-]+$').hasMatch(t)) {
                        return 'Lowercase letters, numbers and dashes only';
                      }
                      return null;
                    }),
                _field(_type, 'Visa type (e.g. Visit visa 30/60 day)'),
                        ],
                      ),
                      _sectionCard(
                        icon: Icons.schedule_outlined,
                        title: 'Trip details',
                        children: [
                          AdaptiveRow(spacing: AppSpace.sm, children: [
                            Expanded(
                              child: _field(
                                  _processing, 'Processing time'),
                            ),
                            Expanded(
                              child:
                                  _field(_stay, 'Length of stay'),
                            ),
                          ]),
                _field(_cover, 'Cover photo URL (https://…)'),
                        ],
                      ),
                      _sectionCard(
                        icon: Icons.payments_outlined,
                        title: 'Rates',
                        children: [
                _field(_tiers,
                    'Rates by days — one per line as: 30 days | 32000',
                    lines: 3),
                        ],
                      ),
                      _sectionCard(
                        icon: Icons.description_outlined,
                        title: 'Content',
                        children: [
                _field(_requirements,
                    'Required documents — one per line', lines: 4),
                _field(_overview, 'Overview (customer-facing)',
                    lines: 3),
                _field(_notes, 'Note banner (optional)', lines: 2),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              _summaryStrip(),
              // The refusal, pinned above the actions. It used to
              // go to a snackbar, which renders BEHIND this modal —
              // Save simply looked dead (T-H3).
              if (_error != null) ...[
                const SizedBox(height: AppSpace.sm),
                _errorBanner(),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (v != null)
          TextButton(
            onPressed: _saving
                ? null
                : () async {
                    // Was one click, no question, no undo — and it wipes
                    // every day-tier and requirement typed for this
                    // country, sitting next to Cancel and Save in the
                    // same row of an edit dialog.
                    final sure = await confirmDialog(
                      context,
                      title: 'Reset ${v!.country} to defaults?',
                      message: 'Every price tier, processing time and '
                          'document requirement typed for ${v!.country} '
                          'is deleted and the built-in defaults come '
                          'back. This cannot be undone.',
                      confirmLabel: 'Reset',
                    );
                    if (!sure || !context.mounted) return;
                    // Removes the override; built-in defaults return.
                    final reset = await runGuarded(
                        context,
                        () => ref.read(adminRepoProvider).deleteDoc(
                            'visas', v!.slug,
                            logAs: 'visa ${v!.country}'),
                        success: '${v!.country} reset to defaults.');
                    if (reset && context.mounted) Navigator.pop(context);
                  },
            child: Text('Reset to defaults',
                style: TextStyle(color: cc.error)),
          ),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }

  /// One form section as a card: icon-chip + title header, then the
  /// section's fields. Presentation only — every field inside is
  /// the same widget with the same controller and validator as
  /// before the cards existed (the Add Booking pattern).
  Widget _sectionCard({
    required IconData icon,
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppSpace.smd),
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: cc.gold100,
                borderRadius: BorderRadius.circular(AppRadius.xs),
              ),
              child: Icon(icon, size: 16, color: cc.gold600),
            ),
            const SizedBox(width: AppSpace.sm),
            Text(title,
                style: AppType.h3(color: cc.textPrimary)
                    .copyWith(fontSize: 15)),
          ]),
          const SizedBox(height: AppSpace.smd),
          ...children,
        ],
      ),
    );
  }

  /// The refusal banner, pinned above the actions (see build).
  Widget _errorBanner() {
    return Container(
      width: double.infinity,
      padding:
          const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: cc.error.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.error.withValues(alpha: .4)),
      ),
      child: Text(_error!,
          style: AppType.bodySmall(color: cc.error)),
    );
  }

  /// What Save will publish, pinned above the actions: the tier
  /// count and the lowest tier price, parsed with the SAME parser
  /// the save uses. Display only — invalid lines are skipped here
  /// and still refuse the save by name.
  Widget _summaryStrip() {
    return ListenableBuilder(
      listenable: _tiers,
      builder: (context, _) {
        var count = 0;
        int? lowest;
        for (final line in _lines(_tiers)) {
          if (!line.contains('|')) continue;
          final parsed = parseMoneyInput(
              line.substring(line.indexOf('|') + 1));
          if (!parsed.isValid || parsed.value == null) continue;
          count++;
          if (lowest == null || parsed.value! < lowest) {
            lowest = parsed.value;
          }
        }
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: AppSpace.sm),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.md, vertical: AppSpace.sm2),
          decoration: BoxDecoration(
            color: cc.gold100,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
                color: cc.gold600.withValues(alpha: .35)),
          ),
          child: Row(children: [
            Icon(Icons.sell_outlined, size: 16, color: cc.gold700),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Text(
                  count == 0
                      ? 'No rate tiers yet'
                      : '$count rate tier${count == 1 ? '' : 's'}',
                  style: AppType.bodySmall(color: cc.textSecondary)),
            ),
            if (lowest != null) ...[
              Text('from ',
                  style:
                      AppType.bodySmall(color: cc.textTertiary)),
              Text(formatPkr(lowest!),
                  style: AppType.price().copyWith(fontSize: 16)),
            ],
          ]),
        );
      },
    );
  }

  Widget _field(TextEditingController c, String label,
      {int lines = 1,
      bool enabled = true,
      String? Function(String?)? validator}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.smd),
      child: TextFormField(
        controller: c,
        maxLines: lines,
        enabled: enabled,
        validator: validator,
        decoration: InputDecoration(labelText: label),
      ),
    );
  }

  List<String> _lines(TextEditingController c) => c.text
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList(growable: false);

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    // Parse the rate lines first: a price that cannot be read stops
    // the save with the reason visible — the old all-non-digit strip
    // turned "32,000.50" into 3200050 and garbage into a silent
    // Rs 0 on the live site (audit M-7).
    final tiers = <VisaTier>[];
    for (final line in _lines(_tiers)) {
      if (!line.contains('|')) continue;
      final parsed =
          parseMoneyInput(line.substring(line.indexOf('|') + 1));
      if (!parsed.isValid) {
        setState(() => _error = 'Rate line "$line": ${parsed.error}');
        return;
      }
      tiers.add(VisaTier(
        label: line.split('|').first.trim(),
        pricePkr: parsed.value ?? 0,
      ));
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final slug = (v?.slug ?? _slug.text.trim());
    final visa = VisaCountry(
      slug: slug,
      country: _country.text.trim(),
      visaType: _type.text.trim(),
      processingTime: _processing.text.trim(),
      stayLength: _stay.text.trim(),
      overview: _overview.text.trim(),
      requirements: _lines(_requirements),
      notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      popular: _popular,
      enabled: _enabled,
      imageUrl:
          _cover.text.trim().isEmpty ? null : _cover.text.trim(),
      tiers: tiers,
    );
    try {
      await ref.read(adminRepoProvider).saveDoc(
          'visas', slug, visa.toMap(),
          logAs: 'visa ${visa.country}');
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Save failed: $e');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
