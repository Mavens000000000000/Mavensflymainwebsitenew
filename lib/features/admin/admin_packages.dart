/// Packages & Services — fully dynamic catalogue management.
///
/// Any service type (Umrah package, international tour, honeymoon tour,
/// visa service, transport, ticketing…) with manual control of every
/// field: pricing, inclusions/exclusions, itinerary, required documents,
/// terms, FAQs and free-form custom fields. Enable/disable, reorder,
/// feature, per-package PDF, and Excel import/export with a template.
library;

import '../../core/utils/format.dart';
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

final _grouped = MoneyFormat();

/// Price as the package's own currency names it. The catalogue
/// used to format every row as PKR, so a package priced in USD
/// read "PKR 1,200" in the admin while its PDF said "USD 1,200".
String packagePriceLabel(num amount, String currency) =>
    currency.trim().toUpperCase() == 'PKR' || currency.trim().isEmpty
        ? formatPkr(amount)
        : '${currency.trim().toUpperCase()} ${_grouped.format(amount)}';

/// Why a package's imported price cannot be read, or null. The same
/// money parser as the editor: two decimal places are a price (the
/// export writes USD 1,299.99 as `1299.99`), anything else is refused
/// with its reason instead of being saved as 0.
String? packagePriceProblem(String v) {
  final p = parseMoneyInput(v);
  return p.value != null ? null : p.error ?? 'must be a number';
}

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

  // Ticked for a bulk action.
  final _picked = <String>{};
  bool _bulkBusy = false;

  /// Hides or deletes every ticked package, one at a time, and says
  /// which went through and which did not.
  Future<void> _bulk(List<TravelPackage> view, {required bool delete}) async {
    final chosen = [for (final p in view) if (_picked.contains(p.id)) p];
    if (chosen.isEmpty) return;
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
              title: Text(delete
                  ? 'Delete ${chosen.length} package'
                      '${chosen.length == 1 ? '' : 's'}?'
                  : 'Hide ${chosen.length} package'
                      '${chosen.length == 1 ? '' : 's'}?'),
              content: Text(delete
                  ? 'They are removed from the list for good. Bookings, '
                      'quotations and invoices already made keep their own '
                      'details. To keep a package for later, hide it instead.'
                  : 'They stay in the list, marked Hidden, and can be shown '
                      'again at any time.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c, false),
                    child: const Text('Cancel')),
                FilledButton(
                    key: const ValueKey('packages-bulk-confirm'),
                    onPressed: () => Navigator.pop(c, true),
                    child: Text(delete ? 'Delete' : 'Hide')),
              ],
            ));
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(adminRepoProvider);
    setState(() => _bulkBusy = true);
    final failed = <String>[];
    var done = 0;
    for (final p in chosen) {
      try {
        if (delete) {
          await repo.deletePackage(p.id);
        } else {
          await repo.saveDoc('packages', p.id, {'enabled': false},
              logAs: '"${p.title}" hidden');
        }
        done++;
        _picked.remove(p.id);
      } catch (_) {
        failed.add(p.title);
      }
    }
    if (!mounted) return;
    setState(() => _bulkBusy = false);
    messenger.showSnackBar(SnackBar(
        duration: Duration(seconds: failed.isEmpty ? 4 : 10),
        backgroundColor: failed.isEmpty ? null : cc.error,
        content: Text('$done ${delete ? 'deleted' : 'hidden'}.'
            '${failed.isEmpty ? '' : ' Could not ${delete ? 'delete' : 'hide'}: ${failed.join(', ')}. Your login may not be allowed, or the connection dropped.'}')));
  }

  Widget _bulkBar(List<TravelPackage> view) {
    final all = view.isNotEmpty && view.every((p) => _picked.contains(p.id));
    final n = view.where((p) => _picked.contains(p.id)).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm),
      child: Wrap(
          spacing: AppSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              Checkbox(
                  key: const ValueKey('packages-select-all'),
                  value: all,
                  onChanged: (v) => setState(() => v == true
                      ? _picked.addAll(view.map((p) => p.id))
                      : _picked.clear())),
              Text(n == 0 ? 'Select all' : '$n selected',
                  style: AppType.bodySmall(color: cc.textSecondary)),
            ]),
            if (n > 0 && _canPublish)
              OutlinedButton.icon(
                  key: const ValueKey('packages-bulk-hide'),
                  onPressed:
                      _bulkBusy ? null : () => _bulk(view, delete: false),
                  icon: const Icon(Icons.visibility_off_outlined, size: 16),
                  label: const Text('Hide selected')),
            if (n > 0 && _canDelete)
              OutlinedButton.icon(
                  key: const ValueKey('packages-bulk-delete'),
                  onPressed: _bulkBusy ? null : () => _bulk(view, delete: true),
                  icon: Icon(Icons.delete_outline, size: 16, color: cc.error),
                  label: Text(_bulkBusy ? 'Working…' : 'Delete selected')),
          ]),
    );
  }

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
          padding: const EdgeInsets.all(AppSpace.md),
          child: TablePageColumn(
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
                    icon: const Icon(Icons.add, size: 18),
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
                            itemCount: items.length + 1,
                            itemBuilder: (context, i) => i == 0
                                ? _bulkBar(items)
                                : Padding(
                                    padding: const EdgeInsets.only(
                                        bottom: AppSpace.sm),
                                    child: _tile(items[i - 1], i - 1, items),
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
        leading: Row(mainAxisSize: MainAxisSize.min, children: [
          Checkbox(
              key: ValueKey('package-pick-${p.id}'),
              value: _picked.contains(p.id),
              onChanged: (v) => setState(() =>
                  v == true ? _picked.add(p.id) : _picked.remove(p.id))),
          Container(
          width: 40,
          height: 40,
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
        ]),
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
          Text(packagePriceLabel(p.pricePkr, p.currency),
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
            key: ValueKey('package-edit-${p.id}'),
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined, size: 18),
            onPressed: () => _edit(context, p),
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
      'Title', 'Type', 'Category', 'Subtitle', 'Price PKR', 'Currency',
      'Nights',
      'Destination', 'Makkah hotel', 'Madinah hotel', 'Inclusions',
      'Exclusions', 'Itinerary', 'Required documents', 'Terms',
      'Featured', 'Enabled'
    ];
    final rows = [
      for (final p in items)
        [
          p.title, p.typeLabel, p.category.name, p.subtitle,
          '${p.pricePkr}', p.currency, '${p.nights}', p.destination ?? '',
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
                  p.title, p.typeLabel,
                  packagePriceLabel(p.pricePkr, p.currency),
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
            validator: packagePriceProblem),
        ImportColumn('Currency', example: 'PKR'),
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
            // The price as exported, halalas and cents kept: USD
            // 1,299.99 comes back as 1299.99, not 0.
            pricePkr: parseMoneyInput(r['Price PKR'] ?? '').value ?? 0,
            // The export carries the currency now; without this the
            // round trip silently re-priced every non-PKR package
            // as PKR.
            currency: (r['Currency'] ?? '').trim().isEmpty
                ? 'PKR'
                : r['Currency']!.trim(),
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

  /// T-M4: set once a save has landed (or a discard was confirmed)
  /// so the PopScope in build lets that one pop through.
  bool _allowPop = false;

  /// T-M4 baseline: every controller text + key state as the
  /// editor opened. A landed save re-baselines it, so saved work
  /// never reads as unsaved.
  late String _baseline = _snapshot();

  /// Everything Save would write, as one comparable string: all
  /// field controllers, the FAQ/custom row controllers, the
  /// storefront section and the featured switch.
  String _snapshot() {
    final parts = <String>[
      for (final c in [
        _type, _title, _subtitle, _description, _price, _currency,
        _nights, _destination, _makkah, _madinah, _image, _gallery,
        _inclusions, _exclusions, _itinerary, _requiredDocs, _terms,
      ])
        c.text,
      for (final (a, b) in _faqs) '${a.text}\u0001${b.text}',
      for (final (a, b) in _custom) '${a.text}\u0001${b.text}',
      '${_category.name}|$_featured',
    ];
    return parts.join('\u0001');
  }

  bool get _isDirty => _snapshot() != _baseline;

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
  void dispose() {
    // Every controller this editor created dies with it — none
    // were disposed before, so each open of this 60-field dialog
    // leaked its whole field set for the life of the session.
    for (final c in [
      _type, _title, _subtitle, _description, _price, _currency,
      _nights, _destination, _makkah, _madinah, _image, _gallery,
      _inclusions, _exclusions, _itinerary, _requiredDocs, _terms,
    ]) {
      c.dispose();
    }
    for (final (a, b) in [..._faqs, ..._custom]) {
      a.dispose();
      b.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // T-M4: leaving with unsaved edits asks first. Dirty is judged
    // at pop time against the open-time snapshot, because typing
    // in these fields does not rebuild the dialog — a build-time
    // canPop would be stale the moment a key is pressed. A landed
    // save sets _allowPop, so it never asks about saved work.
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _saving) return;
        if (!_isDirty) {
          setState(() => _allowPop = true);
          Navigator.of(context).pop();
          return;
        }
        final ok = await confirmDialog(context,
            title: 'Discard unsaved changes?',
            message: 'This package has changes that have not been '
                'saved. Close without saving them?',
            confirmLabel: 'Discard changes');
        if (ok && context.mounted) {
          setState(() => _allowPop = true);
          Navigator.of(context).pop();
        }
      },
      child: AlertDialog(
      title: Row(children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: cc.gold100,
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Icon(Icons.card_travel_outlined,
              size: 17, color: cc.gold600),
        ),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Text(
              e == null
                  ? 'New Package / Service'
                  : 'Edit "${e!.title}"',
              overflow: TextOverflow.ellipsis),
        ),
      ]),
      content: ConstrainedBox(
        // Bounded width AND height, so the summary strip and the
        // error banner below the scroll stay pinned with the
        // actions instead of scrolling away on this long form
        // (the Add Booking pattern). A fixed 62% is taller than
        // what an AlertDialog gets on a short window once its
        // title, actions and inset padding are taken out.
        constraints: BoxConstraints(
          maxWidth: dialogWidth(context, 700),
          maxHeight: MediaQuery.sizeOf(context).height * .62,
        ),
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
                      icon: Icons.info_outline,
                      title: 'Basics',
                      children: [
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
                      ],
                    ),
                    _sectionCard(
                      icon: Icons.payments_outlined,
                      title: 'Price & trip',
                      children: [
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
                      ],
                    ),
                    _sectionCard(
                      icon: Icons.photo_library_outlined,
                      title: 'Media',
                      children: [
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
                      ],
                    ),
                    _sectionCard(
                      icon: Icons.list_alt_outlined,
                      title: 'Inclusions & details',
                      children: [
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
                      ],
                    ),
                    _pairSection(Icons.quiz_outlined, 'FAQs', null,
                        'Question', 'Answer', _faqs),
                    _pairSection(
                        Icons.tune_outlined,
                        'Custom fields',
                        'Any structure this service needs.',
                        'Label (e.g. Visa validity)',
                        'Value (e.g. 90 days)',
                        _custom),
                  ],
                ),
              ),
            ),
            _summaryStrip(),
            // The refusal, pinned above the actions where the
            // operator is already looking. It used to sit at the
            // top of the scrolling form — on a 60-field editor a
            // failed Save read as a dead button (T-H3).
            if (_error != null) ...[
              const SizedBox(height: AppSpace.sm),
              _errorBanner(),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: _saving
                ? null
                : () => Navigator.maybePop(context),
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
              nights: nightsParsed.whole ?? 0,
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
            if (context.mounted) {
              // The save landed: clear dirty so the guard does not
              // ask about changes already on the server.
              _baseline = _snapshot();
              _allowPop = true;
              Navigator.pop(context);
            }
          },
          child: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ],
      ),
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
        // onChanged, not addListener: the builder runs on every
        // rebuild, and each run stacked another permanent listener
        // on the Autocomplete's controller.
        return TextField(
          controller: controller,
          focusNode: focusNode,
          onChanged: (v) => _type.text = v,
          decoration: const InputDecoration(
              labelText: 'Service type (any — e.g. Honeymoon Tour)'),
        );
      },
    );
  }

  /// One form section as a card: icon-chip + title header, then the
  /// section's fields. Presentation only — every field inside is
  /// the same widget with the same controller and callbacks as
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
  /// Errors used to go to a snackbar, which renders BEHIND this
  /// modal — Save simply looked dead (T-H3).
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

  /// What Save will publish, pinned above the actions: the price
  /// parsed with the SAME parser the save uses, so the pinned
  /// figure is exactly what will be stored. Display only — the
  /// save path below reads the controllers itself.
  Widget _summaryStrip() {
    return ListenableBuilder(
      listenable: Listenable.merge([_price, _nights, _currency]),
      builder: (context, _) {
        final price = parseMoneyInput(_price.text);
        final nights = parseMoneyInput(_nights.text);
        final priceText = price.isValid && price.value != null
            ? packagePriceLabel(price.value!, _currency.text)
            : '—';
        final nightsText = nights.isValid &&
                nights.value != null &&
                nights.value! > 0
            ? '${nights.value} nights'
            : 'nights n/a';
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
              child: Text('Publishes at',
                  style: AppType.bodySmall(color: cc.textSecondary)),
            ),
            Text(priceText,
                style: AppType.price().copyWith(fontSize: 16)),
            const SizedBox(width: AppSpace.sm),
            Text('· $nightsText',
                style:
                    AppType.bodySmall(color: cc.textTertiary)),
          ]),
        );
      },
    );
  }

  Widget _pairSection(
      IconData icon,
      String title,
      String? caption,
      String leftLabel,
      String rightLabel,
      List<(TextEditingController, TextEditingController)> rows) {
    // The rows themselves are untouched (label/value pair + close
    // button — the deferred layout item); the section only gains
    // the card shell its sibling sections have.
    return _sectionCard(
      icon: icon,
      title: title,
      children: [
        if (caption != null) ...[
          Text(caption,
              style: AppType.bodySmall(color: cc.textTertiary)),
          const SizedBox(height: AppSpace.sm),
        ],
        for (final (i, row) in rows.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.sm),
            // The premium pass left these rows alone because
            // AdaptiveRow stacks EVERY child on narrow screens —
            // the close button would land full-width under the
            // fields at 390px, detached from the row it removes.
            // This layout wraps only the FIELDS: wide keeps the
            // side-by-side row, narrow stacks the fields into a
            // column, and the close button stays inline trailing
            // at every width. Same fields, same handlers.
            child: LayoutBuilder(builder: (context, constraints) {
              final left = TextField(
                  controller: row.$1,
                  decoration: InputDecoration(
                      labelText: leftLabel, isDense: true));
              final right = TextField(
                  controller: row.$2,
                  decoration: InputDecoration(
                      labelText: rightLabel, isDense: true));
              final remove = IconButton(
                tooltip: 'Remove row',
                icon: const Icon(Icons.close, size: 15),
                onPressed: () => setState(() {
                  final gone = rows.removeAt(i);
                  gone.$1.dispose();
                  gone.$2.dispose();
                }),
              );
              if (constraints.maxWidth < 480) {
                return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment:
                              CrossAxisAlignment.stretch,
                          children: [
                            left,
                            const SizedBox(height: 4),
                            right,
                          ],
                        ),
                      ),
                      remove,
                    ]);
              }
              return Row(children: [
                Expanded(child: left),
                const SizedBox(width: 8),
                Expanded(flex: 2, child: right),
                remove,
              ]);
            }),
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
