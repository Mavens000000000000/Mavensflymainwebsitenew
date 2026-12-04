/// Packages & Services — fully dynamic catalogue management.
///
/// Any service type (Umrah package, international tour, honeymoon tour,
/// visa service, transport, ticketing…) with manual control of every
/// field: pricing, inclusions/exclusions, itinerary, required documents,
/// terms, FAQs and free-form custom fields. Enable/disable, reorder,
/// feature, per-package PDF, and Excel import/export with a template.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/export/import_preview.dart';
import '../../core/utils/export/package_pdf.dart';
import '../../core/widgets/package_card.dart' show formatPkr;
import '../../data/models/travel_package.dart';
import '../../data/seed_frontend_data.dart';
import '../../data/models/permissions.dart' show staffCan;
import 'admin_providers.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

/// Common service types offered as suggestions — the field stays free
/// text so any future type works without a code change.
const kPackageTypes = [
  'Umrah Package',
  'International Tour',
  'Honeymoon Tour',
  'Family Tour',
  'Visa Service',
  'Transport Service',
  'Ticketing Service',
  'Group Ticket',
  'Hotel Package',
];

class AdminPackagesSection extends ConsumerStatefulWidget {
  const AdminPackagesSection({super.key});

  @override
  ConsumerState<AdminPackagesSection> createState() =>
      _AdminPackagesSectionState();
}

class _AdminPackagesSectionState
    extends ConsumerState<AdminPackagesSection> {
  bool get _canPublish =>
      staffCan(ref.read(staffSelfProvider).value, 'packages.publish');
  bool get _canDelete =>
      staffCan(ref.read(staffSelfProvider).value, 'packages.delete');
  String _search = '';
  String? _type;

  @override
  Widget build(BuildContext context) {
    final packagesAsync = ref.watch(adminPackagesProvider);
    // The rules gate delete on packages.delete and a change of
    // `enabled` on packages.publish; the row buttons follow the same
    // keys (see _canPublish / _canDelete).
    return AsyncSection<List<TravelPackage>>(
      value: packagesAsync,
      what: 'the packages',
      onRetry: () => ref.invalidate(adminPackagesProvider),
      builder: (all) {
        final sorted = [...all]..sort((a, b) {
            final byOrder = a.order.compareTo(b.order);
            return byOrder != 0
                ? byOrder
                : a.title.compareTo(b.title);
          });
        var items = sorted;
        if (_type != null) {
          items = items
              .where((p) => p.typeLabel == _type)
              .toList(growable: false);
        }
        if (_search.isNotEmpty) {
          final q = _search.toLowerCase();
          items = items
              .where((p) =>
                  p.title.toLowerCase().contains(q) ||
                  p.typeLabel.toLowerCase().contains(q) ||
                  (p.destination ?? '').toLowerCase().contains(q))
              .toList(growable: false);
        }
        final types = {for (final p in sorted) p.typeLabel}.toList()
          ..sort();
        // Layout restructure (§2.8): toolbar + search stay pinned,
        // the list virtualises in its own scroll (ListView.builder)
        // instead of the whole page scrolling with eager tiles.
        return Padding(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionToolbar(
                title: 'Packages & Services',
                subtitle:
                    'Every sellable product — flexible for any '
                    'service type, fully manual fields.',
                count: items.length,
                actions: [
                  OutlinedButton.icon(
                    onPressed: () => _import(context),
                    icon: const Icon(Icons.upload_file_outlined,
                        size: 16),
                    label: const Text('Import Excel'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _export(sorted, csv: true),
                    icon: const Icon(Icons.grid_on, size: 16),
                    label: const Text('Excel'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _export(sorted, csv: false),
                    icon: const Icon(Icons.picture_as_pdf_outlined,
                        size: 16),
                    label: const Text('PDF'),
                  ),
                  FilledButton.icon(
                    onPressed: () => _edit(context, null),
                    icon: const Icon(Icons.add),
                    label: const Text('New Package / Service'),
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
                    hint: 'Search title / type / destination…',
                    onChanged: (v) => setState(() => _search = v),
                  ),
                  // Spec §3: the type filter is a segmented pill group
                  // with live counts, not a dropdown — the operator
                  // sees how many of each type exist before choosing.
                  SegmentedFilter(
                    options: [
                      SegmentedOption('All', count: sorted.length),
                      for (final t in types)
                        SegmentedOption(t,
                            count: sorted
                                .where((p) => p.typeLabel == t)
                                .length),
                    ],
                    selectedIndex:
                        _type == null ? 0 : types.indexOf(_type!) + 1,
                    onChanged: (i) => setState(
                        () => _type = i == 0 ? null : types[i - 1]),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.smd),
              // Dynamic empty states (spec §3, S2 rule): a genuinely
              // empty catalogue offers the import; a search or type
              // filter hiding every row offers nothing to create —
              // the packages exist, the filter is hiding them.
              Expanded(
                child: sorted.isEmpty
                    ? EmptyState.noneExist(
                        icon: Icons.card_travel,
                        title: 'No packages in the backend yet',
                        message:
                            'Import everything currently shown on the '
                            'website with one click, then edit freely — '
                            'or start from a blank package.',
                        action: FilledButton.icon(
                          onPressed: () async {
                            try {
                              final n = await seedFrontendData();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(SnackBar(
                                        content: Text(
                                            '$n records imported from '
                                            'the website content.')));
                              }
                            } catch (_) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(SnackBar(
                                        backgroundColor: cc.error,
                                        content: const Text(
                                            'Import failed. Check your '
                                            'connection and try again.')));
                              }
                            }
                          },
                          icon: const Icon(
                              Icons.cloud_download_outlined,
                              size: 18),
                          label:
                              const Text('Import website content'),
                        ),
                      )
                    : items.isEmpty
                        ? const EmptyState.noMatch(
                            message: 'No package matches the current '
                                'search or type filter. Try a '
                                'different search, or pick All types.',
                          )
                        : ListView.builder(
                            itemCount: items.length,
                            itemBuilder: (context, i) => Padding(
                              padding: const EdgeInsets.only(
                                  bottom: AppSpace.sm),
                              child: _tile(items[i], i, items),
                            ),
                          ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _tile(TravelPackage p, int index, List<TravelPackage> view) {
    final repo = ref.read(adminRepoProvider);
    // Denser row (layout restructure §2.8): smaller leading disc,
    // dense tile, price right-aligned tabular (AppType.price),
    // status pills in the title row. AppTable migration skipped —
    // reorder + publish + PDF + delete actions don't map to table
    // columns without behaviour risk.
    return AdminPanel(
      child: ListTile(
        dense: true,
        onTap: () => _edit(context, p),
        contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md, vertical: 2),
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: (p.enabled ? cc.gold600 : cc.textTertiary)
                .withValues(alpha: .1),
            border: Border.all(
                color: p.enabled
                    ? cc.gold600
                    : cc.textTertiary),
          ),
          child: Icon(
              p.category == PackageCategory.umrah
                  ? Icons.mosque_outlined
                  : Icons.travel_explore_outlined,
              size: 19,
              color: p.enabled
                  ? cc.gold600
                  : cc.textTertiary),
        ),
        title: Row(children: [
          Flexible(
              child: Text(p.title,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.h3().copyWith(fontSize: 15))),
          const SizedBox(width: 8),
          StatusChip.custom(p.typeLabel,
              foreground: cc.ink500,
              background: cc.ink500.withValues(alpha: .09)),
          if (p.featured) ...[
            const SizedBox(width: 6),
            StatusChip.custom('featured',
                foreground: cc.gold600,
                background: cc.gold600.withValues(alpha: .09)),
          ],
          if (!p.enabled) ...[
            const SizedBox(width: 6),
            StatusChip.custom('hidden',
                foreground: cc.error,
                background: cc.error.withValues(alpha: .09)),
          ],
        ]),
        subtitle: Text(
            [
              if (p.subtitle.isNotEmpty) p.subtitle,
              if (p.nights > 0) p.durationLabel,
              if ((p.destination ?? '').isNotEmpty) p.destination!,
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.bodySmall()),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(formatPkr(p.pricePkr),
              style: AppType.price().copyWith(fontSize: 15)),
          const SizedBox(width: AppSpace.sm),
          IconButton(
            tooltip: 'Move up',
            icon: const Icon(Icons.arrow_upward, size: 16),
            onPressed: index == 0
                ? null
                : () => _swapOrder(p, view[index - 1]),
          ),
          IconButton(
            tooltip: 'Move down',
            icon: const Icon(Icons.arrow_downward, size: 16),
            onPressed: index == view.length - 1
                ? null
                : () => _swapOrder(p, view[index + 1]),
          ),
          IconButton(
            tooltip: 'Download PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
            // Bypassed the guarded runner before: a render failure
            // was an unhandled throw behind a dead button (N-2).
            onPressed: () => runPdfGuarded(() => printPackagePdf(p),
                label: 'package PDF'),
          ),
          if (_canPublish)
            IconButton(
            tooltip: p.enabled ? 'Hide from website' : 'Show on website',
            icon: Icon(
                p.enabled
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 18,
                color: p.enabled
                    ? cc.success
                    : cc.textTertiary),
            // Fire-and-forget before: "Hide from website" could
            // appear to work while the package stayed live (N-5).
            onPressed: () => runGuarded(
                context,
                () => repo.saveDoc(
                    'packages', p.id, {'enabled': !p.enabled},
                    logAs:
                        '"${p.title}" ${p.enabled ? 'hidden' : 'published'}'),
                success: p.enabled
                    ? '"${p.title}" hidden from the website.'
                    : '"${p.title}" is live on the website.'),
          ),
          if (_canDelete)
            IconButton(
            tooltip: 'Delete',
            icon: Icon(Icons.delete_outline,
                size: 18, color: cc.error),
            onPressed: () async {
              final ok = await confirmDialog(context,
                  title: 'Delete "${p.title}"?',
                  message:
                      'The package is removed from the backend and '
                      'the website.');
              if (!ok || !mounted) return;
              // A denied delete used to close the confirm dialog and do
              // nothing — no error, no row removed, no way to tell.
              await runGuarded(context, () => repo.deletePackage(p.id),
                  success: '"${p.title}" deleted.');
            },
          ),
        ]),
      ),
    );
  }

  Future<void> _swapOrder(TravelPackage a, TravelPackage b) async {
    final repo = ref.read(adminRepoProvider);
    // Orders may collide (legacy data) — write distinct values.
    // Two bare awaits before: a second failure left both rows on
    // the same order with no message (N-5). Guarded now, and the
    // midway state is named if only the first write lands.
    final ai = a.order == b.order ? b.order + 1 : a.order;
    var firstDone = false;
    final ok = await runGuarded(context, () async {
      await repo.saveDoc('packages', a.id, {'order': b.order});
      firstDone = true;
      await repo.saveDoc('packages', b.id, {'order': ai});
    });
    if (!ok && firstDone && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Reorder half-applied — one package moved, the other '
              'did not. Try the move again.')));
    }
  }

  Future<void> _export(List<TravelPackage> items,
      {required bool csv}) {
    final headers = [
      'Title', 'Type', 'Category', 'Subtitle', 'Price PKR', 'Nights',
      'Destination', 'Makkah hotel', 'Madinah hotel', 'Inclusions',
      'Exclusions', 'Itinerary', 'Required documents', 'Terms',
      'Featured', 'Enabled'
    ];
    final rows = [
      for (final p in items)
        [
          p.title, p.typeLabel, p.category.name, p.subtitle,
          '${p.pricePkr}', '${p.nights}', p.destination ?? '',
          p.makkahHotel ?? '', p.madinahHotel ?? '',
          p.inclusions.join(' | '), p.exclusions.join(' | '),
          p.itinerary.join(' | '), p.requiredDocs.join(' | '),
          p.terms, p.featured ? 'yes' : 'no', p.enabled ? 'yes' : 'no',
        ]
    ];
    return csv
        ? exportSheet('mavensfly-packages.csv', headers, rows)
        : runPdfGuarded(() => exportPdf(
            'Packages & Services Catalogue',
            [
              'Title', 'Type', 'Price', 'Nights', 'Destination',
              'Featured', 'Live'
            ],
            [
              for (final p in items)
                [
                  p.title, p.typeLabel, formatPkr(p.pricePkr),
                  '${p.nights}', p.destination ?? '—',
                  p.featured ? 'Yes' : '—', p.enabled ? 'Yes' : 'Hidden',
                ]
            ]));
  }

  Future<void> _import(BuildContext context) {
    List<String> splitList(String? v) => [
          for (final part in (v ?? '').split('|'))
            if (part.trim().isNotEmpty) part.trim()
        ];
    return showCsvImportDialog(
      context,
      title: 'Import Packages & Services',
      templateFilename: 'mavensfly-packages-template.csv',
      columns: const [
        ImportColumn('Title',
            required: true, example: 'Economy Umrah Package'),
        ImportColumn('Type', example: 'Umrah Package'),
        ImportColumn('Category', example: 'umrah'),
        ImportColumn('Subtitle',
            example: 'Comfortable pilgrimage for families'),
        ImportColumn('Price PKR',
            required: true, example: '285000',
            validator: requiredNumber),
        ImportColumn('Nights', example: '14',
            validator: optionalNumber),
        ImportColumn('Destination', example: 'Makkah & Madinah'),
        ImportColumn('Makkah hotel', example: 'Al Kiswah Towers'),
        ImportColumn('Madinah hotel', example: 'Manazil Al Madinah'),
        ImportColumn('Inclusions',
            example: 'Visa processing | Return airfare | Transfers'),
        ImportColumn('Exclusions', example: 'Lunch & dinner'),
        ImportColumn('Itinerary',
            example: 'Day 1 — Arrival | Day 2 — Ziyarat'),
        ImportColumn('Required documents',
            example: 'Passport (6+ months) | CNIC copy'),
        ImportColumn('Terms', example: 'Rates subject to availability'),
        ImportColumn('Featured', example: 'yes'),
      ],
      onImport: (rows) async {
        final repo = ref.read(adminRepoProvider);
        var n = 0;
        for (final r in rows) {
          await repo.savePackage(TravelPackage(
            id: '',
            category: (r['Category'] ?? '').toLowerCase() == 'tour'
                ? PackageCategory.tour
                : PackageCategory.umrah,
            type: r['Type'] ?? '',
            title: r['Title'] ?? '',
            subtitle: r['Subtitle'] ?? '',
            pricePkr:
                int.tryParse((r['Price PKR'] ?? '').replaceAll(',', '')) ??
                    0,
            nights: int.tryParse(r['Nights'] ?? '') ?? 0,
            destination: r['Destination'],
            makkahHotel: r['Makkah hotel'],
            madinahHotel: r['Madinah hotel'],
            inclusions: splitList(r['Inclusions']),
            exclusions: splitList(r['Exclusions']),
            itinerary: splitList(r['Itinerary']),
            requiredDocs: splitList(r['Required documents']),
            terms: r['Terms'] ?? '',
            featured:
                (r['Featured'] ?? '').toLowerCase().startsWith('y'),
          ));
          n++;
        }
        return n;
      },
    );
  }

  void _edit(BuildContext context, TravelPackage? existing) {
    showDialog<void>(
      context: context,
      // A 60-field editor must not be dismissed by a stray click
      // outside it — Cancel and Save are the two exits.
      barrierDismissible: false,
      builder: (_) => _PackageEditor(existing: existing),
    );
  }
}

class _PackageEditor extends ConsumerStatefulWidget {
  const _PackageEditor({this.existing});

  final TravelPackage? existing;

  @override
  ConsumerState<_PackageEditor> createState() => _PackageEditorState();
}

class _PackageEditorState extends ConsumerState<_PackageEditor> {
  TravelPackage? get e => widget.existing;

  bool _saving = false;
  String? _error;

  late PackageCategory _category =
      e?.category ?? PackageCategory.umrah;
  late final _type = TextEditingController(text: e?.type);
  late final _title = TextEditingController(text: e?.title);
  late final _subtitle = TextEditingController(text: e?.subtitle);
  late final _description =
      TextEditingController(text: e?.description);
  late final _price =
      TextEditingController(text: '${e?.pricePkr ?? 0}');
  late final _currency =
      TextEditingController(text: e?.currency ?? 'PKR');
  late final _nights = TextEditingController(text: '${e?.nights ?? 0}');
  late final _destination =
      TextEditingController(text: e?.destination);
  late final _makkah = TextEditingController(text: e?.makkahHotel);
  late final _madinah = TextEditingController(text: e?.madinahHotel);
  late final _image = TextEditingController(text: e?.imageUrl);
  late final _gallery =
      TextEditingController(text: (e?.galleryUrls ?? []).join('\n'));
  late final _inclusions =
      TextEditingController(text: (e?.inclusions ?? []).join('\n'));
  late final _exclusions =
      TextEditingController(text: (e?.exclusions ?? []).join('\n'));
  late final _itinerary =
      TextEditingController(text: (e?.itinerary ?? []).join('\n'));
  late final _requiredDocs =
      TextEditingController(text: (e?.requiredDocs ?? []).join('\n'));
  late final _terms = TextEditingController(text: e?.terms);
  late bool _featured = e?.featured ?? false;
  late final List<(TextEditingController, TextEditingController)> _faqs = [
    for (final f in e?.faqs ?? const <PackageFaq>[])
      (
        TextEditingController(text: f.question),
        TextEditingController(text: f.answer)
      )
  ];
  late final List<(TextEditingController, TextEditingController)>
      _custom = [
    for (final f in e?.customFields ?? const <CustomField>[])
      (
        TextEditingController(text: f.label),
        TextEditingController(text: f.value)
      )
  ];

  List<String> _lines(TextEditingController c) => [
        for (final l in c.text.split('\n'))
          if (l.trim().isNotEmpty) l.trim()
      ];

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(e == null
          ? 'New Package / Service'
          : 'Edit "${e!.title}"'),
      content: SizedBox(
        width: dialogWidth(context, 700),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Errors used to go to a snackbar, which renders BEHIND
              // this modal — Save simply looked dead (T-H3). The
              // reason now sits inside the dialog.
              if (_error != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: cc.error.withValues(alpha: .08),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(
                        color: cc.error.withValues(alpha: .4)),
                  ),
                  child: Text(_error!,
                      style: AppType.bodySmall(color: cc.error)),
                ),
                const SizedBox(height: AppSpace.md),
              ],
              AdaptiveRow(spacing: AppSpace.sm, children: [
                Expanded(
                  flex: 2,
                  child: _typeField(),
                ),
                Expanded(
                  child: DropdownButtonFormField<PackageCategory>(
                    initialValue: _category,
                    decoration: const InputDecoration(
                        labelText: 'Storefront section'),
                    items: const [
                      DropdownMenuItem(
                          value: PackageCategory.umrah,
                          child: Text('Umrah pages')),
                      DropdownMenuItem(
                          value: PackageCategory.tour,
                          child: Text('Tours pages')),
                    ],
                    onChanged: (v) => setState(
                        () => _category = v ?? PackageCategory.umrah),
                  ),
                ),
                SizedBox(
                  width: 130,
                  child: SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title:
                        Text('Featured', style: AppType.bodySmall()),
                    value: _featured,
                    onChanged: (v) => setState(() => _featured = v),
                  ),
                ),
              ]),
              const SizedBox(height: AppSpace.md),
              TextField(
                  controller: _title,
                  decoration:
                      const InputDecoration(labelText: 'Title *')),
              const SizedBox(height: AppSpace.md),
              TextField(
                  controller: _subtitle,
                  decoration:
                      const InputDecoration(labelText: 'Subtitle')),
              const SizedBox(height: AppSpace.md),
              TextField(
                  controller: _description,
                  maxLines: 3,
                  decoration: const InputDecoration(
                      labelText: 'Description')),
              const SizedBox(height: AppSpace.md),
              AdaptiveRow(spacing: AppSpace.sm, children: [
                Expanded(
                  // The shared money field (spec §3): commas are
                  // fine and the operator sees "Will be saved as
                  // Rs …" before saving, instead of a bare number
                  // box whose parse happened out of sight.
                  child: MoneyField(
                      label: 'Price *',
                      controller: _price,
                      hintText: 'e.g. 285,000'),
                ),
                SizedBox(
                  width: 90,
                  child: TextField(
                      controller: _currency,
                      decoration: const InputDecoration(
                          labelText: 'Currency')),
                ),
                Expanded(
                  child: TextField(
                      controller: _nights,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Nights (0 = n/a)')),
                ),
                Expanded(
                  flex: 2,
                  child: TextField(
                      controller: _destination,
                      decoration: const InputDecoration(
                          labelText: 'Destination')),
                ),
              ]),
              const SizedBox(height: AppSpace.md),
              AdaptiveRow(spacing: AppSpace.sm, children: [
                Expanded(
                  child: TextField(
                      controller: _makkah,
                      decoration: const InputDecoration(
                          labelText: 'Makkah hotel (Umrah)')),
                ),
                Expanded(
                  child: TextField(
                      controller: _madinah,
                      decoration: const InputDecoration(
                          labelText: 'Madinah hotel (Umrah)')),
                ),
              ]),
              const SizedBox(height: AppSpace.md),
              TextField(
                  controller: _image,
                  decoration: const InputDecoration(
                      labelText: 'Image URL')),
              const SizedBox(height: AppSpace.md),
              TextField(
                  controller: _gallery,
                  maxLines: 3,
                  decoration: const InputDecoration(
                      labelText:
                          'Gallery photo URLs (one per line)')),
              const SizedBox(height: AppSpace.md),
              AdaptiveRow(spacing: AppSpace.sm, children: [
                Expanded(
                  child: TextField(
                      controller: _inclusions,
                      maxLines: 5,
                      decoration: const InputDecoration(
                          labelText: 'Inclusions (one per line)')),
                ),
                Expanded(
                  child: TextField(
                      controller: _exclusions,
                      maxLines: 5,
                      decoration: const InputDecoration(
                          labelText: 'Exclusions (one per line)')),
                ),
              ]),
              const SizedBox(height: AppSpace.md),
              AdaptiveRow(spacing: AppSpace.sm, children: [
                Expanded(
                  child: TextField(
                      controller: _itinerary,
                      maxLines: 5,
                      decoration: const InputDecoration(
                          labelText:
                              'Itinerary / plan (one per line)')),
                ),
                Expanded(
                  child: TextField(
                      controller: _requiredDocs,
                      maxLines: 5,
                      decoration: const InputDecoration(
                          labelText:
                              'Required documents (one per '
                              'line)')),
                ),
              ]),
              const SizedBox(height: AppSpace.md),
              TextField(
                  controller: _terms,
                  maxLines: 2,
                  decoration: const InputDecoration(
                      labelText: 'Terms & conditions')),
              const SizedBox(height: AppSpace.md),
              _pairSection('FAQS', 'Question', 'Answer', _faqs),
              const SizedBox(height: AppSpace.md),
              _pairSection(
                  'CUSTOM FIELDS — any structure this service needs',
                  'Label (e.g. Visa validity)',
                  'Value (e.g. 90 days)',
                  _custom),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed:
                _saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          // No try/catch and no busy flag before: a failed save was
          // silence, and a double-tap created duplicates (N-1/T-H1).
          onPressed: _saving
              ? null
              : () async {
            // Say why nothing happened, and stop a typo'd price from
            // publishing a PKR 0 package to the public site.
            // Refusals render in the in-dialog banner above — a
            // snackbar would hide behind this modal (T-H3).
            if (_title.text.trim().isEmpty) {
              setState(() => _error =
                  'Give the package a title before saving.');
              return;
            }
            final priceResult = parseMoneyInput(_price.text);
            if (!priceResult.isValid) {
              setState(() => _error =
                  'The price cannot be used: ${priceResult.error}');
              return;
            }
            // Nights was `int.tryParse ?? 0` — a typo silently saved
            // 0 nights (slice-02 N-18). Refuse garbage instead.
            final nightsParsed = parseMoneyInput(_nights.text);
            if (!nightsParsed.isValid) {
              setState(() => _error =
                  'Nights cannot be used: ${nightsParsed.error}');
              return;
            }
            if ((priceResult.value ?? 0) == 0) {
              final go = await confirmDialog(
                context,
                title: 'Save with no price?',
                message: 'The public page will show this package at '
                    'PKR 0. Continue only if that is intended.',
                confirmLabel: 'Save at PKR 0',
                destructive: false,
              );
              if (!go) return;
            }
            if (!context.mounted) return;
            setState(() {
              _saving = true;
              _error = null;
            });
            final pkg = TravelPackage(
              id: e?.id ?? '',
              category: _category,
              type: _type.text.trim(),
              title: _title.text.trim(),
              subtitle: _subtitle.text.trim(),
              description: _description.text.trim(),
              pricePkr: priceResult.value ?? 0,
              currency: _currency.text.trim().isEmpty
                  ? 'PKR'
                  : _currency.text.trim(),
              nights: nightsParsed.value ?? 0,
              destination: _destination.text.trim().isEmpty
                  ? null
                  : _destination.text.trim(),
              makkahHotel: _makkah.text.trim().isEmpty
                  ? null
                  : _makkah.text.trim(),
              madinahHotel: _madinah.text.trim().isEmpty
                  ? null
                  : _madinah.text.trim(),
              imageUrl: _image.text.trim().isEmpty
                  ? null
                  : _image.text.trim(),
              galleryUrls: _lines(_gallery),
              inclusions: _lines(_inclusions),
              exclusions: _lines(_exclusions),
              itinerary: _lines(_itinerary),
              requiredDocs: _lines(_requiredDocs),
              terms: _terms.text.trim(),
              faqs: [
                for (final (q, a) in _faqs)
                  if (q.text.trim().isNotEmpty)
                    PackageFaq(
                        question: q.text.trim(),
                        answer: a.text.trim()),
              ],
              customFields: [
                for (final (l, v) in _custom)
                  if (l.text.trim().isNotEmpty)
                    CustomField(
                        label: l.text.trim(), value: v.text.trim()),
              ],
              featured: _featured,
              enabled: e?.enabled ?? true,
              order: e?.order ?? 0,
            );
            try {
              await ref
                  .read(adminRepoProvider)
                  .savePackage(pkg, existingId: e?.id);
            } catch (err) {
              // Stay open with the reason in the banner — the form
              // (and the operator's typing) survives a refusal.
              if (mounted) {
                setState(() {
                  _saving = false;
                  _error = err
                          .toString()
                          .contains('permission-denied')
                      ? 'Nothing was saved — your account does not '
                          'have permission to save packages.'
                      : 'Nothing was saved. Check your connection '
                          'and press Save again.';
                });
              }
              return;
            }
            if (context.mounted) Navigator.pop(context);
          },
          child: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }

  Widget _typeField() {
    return Autocomplete<String>(
      initialValue: TextEditingValue(text: e?.type ?? ''),
      optionsBuilder: (v) => v.text.isEmpty
          ? kPackageTypes
          : kPackageTypes.where((t) =>
              t.toLowerCase().contains(v.text.toLowerCase())),
      onSelected: (v) => _type.text = v,
      fieldViewBuilder:
          (context, controller, focusNode, onFieldSubmitted) {
        controller.addListener(() => _type.text = controller.text);
        return TextField(
          controller: controller,
          focusNode: focusNode,
          decoration: const InputDecoration(
              labelText: 'Service type (any — e.g. Honeymoon Tour)'),
        );
      },
    );
  }

  Widget _pairSection(
      String title,
      String leftLabel,
      String rightLabel,
      List<(TextEditingController, TextEditingController)> rows) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppType.eyebrow(color: cc.gold600)),
        const SizedBox(height: AppSpace.sm),
        for (final (i, row) in rows.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.sm),
            child: Row(children: [
              Expanded(
                child: TextField(
                    controller: row.$1,
                    decoration: InputDecoration(
                        labelText: leftLabel, isDense: true)),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextField(
                    controller: row.$2,
                    decoration: InputDecoration(
                        labelText: rightLabel, isDense: true)),
              ),
              IconButton(
                tooltip: 'Remove row',
                icon: const Icon(Icons.close, size: 15),
                onPressed: () => setState(() => rows.removeAt(i)),
              ),
            ]),
          ),
        TextButton.icon(
          onPressed: () => setState(() => rows
              .add((TextEditingController(), TextEditingController()))),
          icon: const Icon(Icons.add, size: 16),
          label: const Text('Add row'),
        ),
      ],
    );
  }
}
