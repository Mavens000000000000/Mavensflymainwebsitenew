import '../../data/document_vault.dart' show DocLink;
import 'documents/document_widgets.dart' show DocumentsIconButton;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/package_card.dart' show formatPkr;
import '../../data/cms_providers.dart';
import '../../data/content/content_models.dart';
import '../../data/content/visa_countries_data.dart';
import 'admin_providers.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

/// Visas manager — Super Admin + Visa department. Every visa's rates
/// (day-based tiers), requirements, cover photo, processing info and
/// visibility is edited here. Saves override the built-in defaults per
/// slug; deleting an override reverts that visa to the built-in values.
class AdminVisasScreen extends ConsumerStatefulWidget {
  const AdminVisasScreen({super.key});

  @override
  ConsumerState<AdminVisasScreen> createState() =>
      _AdminVisasScreenState();
}

class _AdminVisasScreenState extends ConsumerState<AdminVisasScreen> {
  String _search = '';

  /// 0 = All, 1 = Visible, 2 = Hidden, 3 = Popular.
  int _filter = 0;

  @override
  Widget build(BuildContext context) {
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
    // Search + visibility filter, mirroring Packages / Group
    // Tickets: with 19 built-in countries plus admin-added ones,
    // scrolling to find one visa was the only route before.
    var filtered = visas;
    if (_filter == 1) {
      filtered = filtered.where((v) => v.enabled).toList(growable: false);
    } else if (_filter == 2) {
      filtered =
          filtered.where((v) => !v.enabled).toList(growable: false);
    } else if (_filter == 3) {
      filtered = filtered.where((v) => v.popular).toList(growable: false);
    }
    if (_search.isNotEmpty) {
      final q = _search.toLowerCase();
      filtered = filtered
          .where((v) =>
              v.country.toLowerCase().contains(q) ||
              v.visaType.toLowerCase().contains(q) ||
              v.slug.toLowerCase().contains(q) ||
              v.tiers.any((t) => t.label.toLowerCase().contains(q)))
          .toList(growable: false);
    }
    // Layout restructure (§2.10): toolbar pinned, list virtualised;
    // tier prices render as chips (label + price) instead of one
    // joined subtitle line; subtitle shortened to one line.
    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: TablePageColumn(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionToolbar(
            title: 'Visas',
            subtitle: 'Visa rates, requirements and covers — changes '
                'go live instantly.',
            count: filtered.length,
            actions: [
              FilledButton.icon(
                onPressed: () => _edit(null, visas),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New Visa'),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.smd),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ToolbarSearch(
                hint: 'Search country / type / rate…',
                onChanged: (v) => setState(() => _search = v),
              ),
              SegmentedFilter(
                options: [
                  SegmentedOption('All', count: visas.length),
                  SegmentedOption('Visible',
                      count: visas.where((v) => v.enabled).length),
                  SegmentedOption('Hidden',
                      count: visas.where((v) => !v.enabled).length),
                  SegmentedOption('Popular',
                      count: visas.where((v) => v.popular).length),
                ],
                selectedIndex: _filter,
                onChanged: (i) => setState(() => _filter = i),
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
                      onPressed: () => _edit(null, visas),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('New Visa'),
                    ),
                  )
                : filtered.isEmpty
                    ? const EmptyState.noMatch(
                        message: 'No visa matches the current search '
                            'or filter. Try a different search, or '
                            'pick All.',
                      )
                    : ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      final v = filtered[i];
                      // Three buttons at the end of the row left the
                      // country name no room on a phone ("Unit…");
                      // under 600 px they go beneath the words.
                      final narrow =
                          MediaQuery.sizeOf(context).width < 600;
                      final actions = <Widget>[
                        // Embassy forms, requirement sheets,
                        // sample approvals for this visa.
                        DocumentsIconButton(
                            link: DocLink('visaService', v.slug,
                                '${v.country} · ${v.visaType}'),
                            category: 'visa',
                            title: 'Files · ${v.country} visa'),
                        IconButton(
                          tooltip: 'Edit',
                          icon: const Icon(Icons.edit_outlined, size: 19),
                          onPressed: () => _edit(v, visas),
                        ),
                        IconButton(
                          key: ValueKey('visa-toggle-${v.slug}'),
                          tooltip: v.enabled
                              ? 'Hide from website'
                              : 'Show on website',
                          icon: Icon(
                              v.enabled
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 19),
                          onPressed: () => runGuarded(
                              context,
                              () => ref
                                  .read(adminRepoProvider)
                                  .setEnabled('visas', v.slug, !v.enabled),
                              success: v.enabled
                                  ? '${v.country} visa hidden '
                                      'from the website.'
                                  : '${v.country} visa is live '
                                      'on the website.'),
                        ),
                      ];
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
                            // A country and two pills in a Row ran 43 px
                            // past a phone; a Wrap takes a second line.
                            title: Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(v.country,
                                    style: AppType.h3()
                                        .copyWith(fontSize: 15)),
                                if (v.popular)
                                  StatusChip.custom('POPULAR',
                                      foreground: cc.gold700,
                                      background: cc.gold100),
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
                                    maxLines: narrow ? 2 : 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppType.bodySmall(),
                                  ),
                                  // Durations were editor-only —
                                  // the list priced a visa without
                                  // saying how long it takes or
                                  // how long the stay is.
                                  if (v.processingTime.isNotEmpty ||
                                      v.stayLength.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      [
                                        if (v.processingTime.isNotEmpty)
                                          'Processing: '
                                              '${v.processingTime}',
                                        if (v.stayLength.isNotEmpty)
                                          'Stay: ${v.stayLength}',
                                      ].join(' · '),
                                      maxLines: narrow ? 2 : 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppType.bodySmall(
                                          color: cc.textTertiary),
                                    ),
                                  ],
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
                                  if (narrow)
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: Wrap(
                                          spacing: 2,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: actions),
                                    ),
                                ],
                              ),
                            ),
                            trailing: narrow
                                ? null
                                : Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: actions),
                            onTap: () => _edit(v, visas),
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

  void _edit(VisaCountry? v, List<VisaCountry> all) {
    showDialog(
      context: context,
      // House pattern for editors (Packages, Group Tickets): a
      // tap outside must not silently throw away typed rates.
      barrierDismissible: false,
      builder: (_) => _VisaEditor(
        existing: v,
        existingSlugs: {for (final x in all) x.slug},
      ),
    );
  }
}

class _VisaEditor extends ConsumerStatefulWidget {
  const _VisaEditor({this.existing, this.existingSlugs = const {}});
  final VisaCountry? existing;

  /// Slugs already in use, so a new visa cannot silently
  /// overwrite an existing one by reusing its slug.
  final Set<String> existingSlugs;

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
  void dispose() {
    _slug.dispose();
    _country.dispose();
    _type.dispose();
    _processing.dispose();
    _stay.dispose();
    _cover.dispose();
    _overview.dispose();
    _tiers.dispose();
    _requirements.dispose();
    _notes.dispose();
    super.dispose();
  }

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
                          // SwitchListTile (the Packages pattern):
                          // the label is part of the tap target,
                          // not dead text beside a small switch.
                          Row(children: [
                            Expanded(
                              child: SwitchListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text('Visible',
                                    style: AppType.bodySmall()),
                                value: _enabled,
                                onChanged: (x) =>
                                    setState(() => _enabled = x),
                              ),
                            ),
                            const SizedBox(width: AppSpace.lg),
                            Expanded(
                              child: SwitchListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text('Popular',
                                    style: AppType.bodySmall()),
                                value: _popular,
                                activeThumbColor: cc.gold600,
                                onChanged: (x) =>
                                    setState(() => _popular = x),
                              ),
                            ),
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
                // Validated only on create: on edit the slug is the
                // record's identity and the field is disabled, so
                // a legacy slug outside the pattern would have
                // dead-locked every save with no way to fix it.
                _field(_slug, 'URL slug * (e.g. uae — cannot change later)',
                    enabled: v == null,
                    validator: v == null
                        ? (x) {
                            final t = (x ?? '').trim();
                            if (t.isEmpty) return 'Required';
                            if (!RegExp(r'^[a-z0-9-]+$').hasMatch(t)) {
                              return 'Lowercase letters, numbers and dashes only';
                            }
                            return null;
                          }
                        : null),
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
                _field(_cover, 'Cover photo URL (https://…)',
                    validator: (x) {
                      final t = (x ?? '').trim();
                      if (t.isEmpty) return null;
                      if (!t.startsWith('https://') &&
                          !t.startsWith('http://')) {
                        return 'Enter a full link starting with https://';
                      }
                      return null;
                    }),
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
                    //
                    // "Reset to defaults" is only true for a built-in
                    // country: a visa added in this admin has no
                    // built-in version, so deleting its document
                    // deletes the visa itself. Say which one it is.
                    final builtIn =
                        visaCountryBySlug(v!.slug) != null;
                    final sure = await confirmDialog(
                      context,
                      title: builtIn
                          ? 'Reset ${v!.country} to defaults?'
                          : 'Delete ${v!.country}?',
                      message: builtIn
                          ? 'Every price tier, processing time and '
                              'document requirement typed for '
                              '${v!.country} is deleted and the '
                              'built-in defaults come back. This '
                              'cannot be undone.'
                          : '${v!.country} was added in this admin '
                              'and has no built-in version. Deleting '
                              'removes the visa and all its rates '
                              'from the website. This cannot be '
                              'undone.',
                      confirmLabel: builtIn ? 'Reset' : 'Delete',
                    );
                    if (!sure || !context.mounted) return;
                    // Removes the override; built-in defaults return
                    // (or, for an admin-added visa, the visa goes).
                    final reset = await runGuarded(
                        context,
                        () => ref.read(adminRepoProvider).deleteDoc(
                            'visas', v!.slug,
                            logAs: 'visa ${v!.country}'),
                        success: builtIn
                            ? '${v!.country} reset to defaults.'
                            : '${v!.country} deleted.');
                    if (reset && context.mounted) Navigator.pop(context);
                  },
            child: Text(
                visaCountryBySlug(v!.slug) != null
                    ? 'Reset to defaults'
                    : 'Delete visa',
                style: TextStyle(color: cc.error)),
          ),
        TextButton(
            // Disabled while saving, like Reset and Save already
            // were: closing mid-write looked like a cancel while
            // the save still landed.
            onPressed:
                _saving ? null : () => Navigator.pop(context),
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
      // The switch rows paint their press on the nearest Material,
      // which was under this coloured box (the same fix as AdminPanel).
      child: Material(
        type: MaterialType.transparency,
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
        var invalid = 0;
        num? lowest;
        final seen = <String>{};
        for (final line in _lines(_tiers)) {
          // Same acceptance as the save: a line without |, an
          // empty tier name, a repeated name or an unreadable /
          // missing price will refuse the save, so the strip
          // counts it as "to fix" instead of silently dropping
          // it from the preview.
          if (!line.contains('|')) {
            invalid++;
            continue;
          }
          final label = line.split('|').first.trim();
          final parsed = parseMoneyInput(
              line.substring(line.indexOf('|') + 1));
          if (label.isEmpty ||
              !seen.add(label.toLowerCase()) ||
              !parsed.isValid ||
              parsed.value == null) {
            invalid++;
            continue;
          }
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
                  count == 0 && invalid == 0
                      ? 'No rate tiers yet'
                      : '$count rate tier${count == 1 ? '' : 's'}'
                          '${invalid == 0 ? '' : ' · $invalid line${invalid == 1 ? '' : 's'} to fix'}',
                  style: AppType.bodySmall(
                      color: invalid == 0
                          ? cc.textSecondary
                          : cc.error)),
            ),
            if (lowest != null) ...[
              Text('from ',
                  style:
                      AppType.bodySmall(color: cc.textTertiary)),
              Text(formatPkr(lowest),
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
    // A stale refusal from an earlier attempt must not sit under
    // fresh field errors looking like the current problem.
    if (_error != null) setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    // A new visa reusing an existing slug would silently
    // overwrite that visa's rates (saveDoc merges by slug).
    if (v == null &&
        widget.existingSlugs.contains(_slug.text.trim())) {
      setState(() => _error =
          'A visa with the slug "${_slug.text.trim()}" already '
          'exists — edit that visa instead of creating a second '
          'one.');
      return;
    }
    // Parse the rate lines first: a price that cannot be read stops
    // the save with the reason visible — the old all-non-digit strip
    // turned "32,000.50" into 3200050 and garbage into a silent
    // Rs 0 on the live site (audit M-7). The same refusal now
    // covers the lines the old loop silently skipped: no | at
    // all (the tier vanished), an empty tier name, a repeated
    // tier name, and a missing price after | (which parsed as
    // "empty" and saved as a live Rs 0 tier).
    final tiers = <VisaTier>[];
    final seen = <String>{};
    for (final line in _lines(_tiers)) {
      if (!line.contains('|')) {
        setState(() => _error =
            'Rate line "$line": write it as 30 days | 32000');
        return;
      }
      final label = line.split('|').first.trim();
      if (label.isEmpty) {
        setState(() => _error =
            'Rate line "$line": the tier name before | is missing');
        return;
      }
      if (!seen.add(label.toLowerCase())) {
        setState(() => _error =
            'Rate tier "$label" is listed twice — keep one line '
            'per tier');
        return;
      }
      final parsed =
          parseMoneyInput(line.substring(line.indexOf('|') + 1));
      if (!parsed.isValid) {
        setState(() => _error = 'Rate line "$line": ${parsed.error}');
        return;
      }
      if (parsed.value == null) {
        setState(() => _error =
            'Rate line "$line": enter the price after |');
        return;
      }
      tiers.add(VisaTier(
        label: label,
        pricePkr: parsed.value!,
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
