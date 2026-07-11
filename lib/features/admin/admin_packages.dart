import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/csv_import.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/widgets/package_card.dart' show formatPkr;
import '../../data/models/travel_package.dart';
import '../../data/repositories.dart' show seedSamplePackages;
import 'admin_providers.dart';

const _csvHeaders = [
  'title', 'subtitle', 'category', 'pricePkr', 'nights',
  'inclusions', 'makkahHotel', 'madinahHotel', 'destination',
  'imageUrl' //
];

class AdminPackagesSection extends ConsumerWidget {
  const AdminPackagesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final packages = ref.watch(adminPackagesProvider);
    return Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Packages & Tours', style: AppType.h2()),
              const Spacer(),
              IconButton(
                tooltip: 'Import from Excel/CSV',
                onPressed: () => _import(context, ref),
                icon: const Icon(Icons.upload_file_outlined, size: 20),
              ),
              IconButton(
                tooltip: 'Export CSV (Excel)',
                onPressed: () => _export(ref, csv: true),
                icon: const Icon(Icons.grid_on_outlined, size: 20),
              ),
              IconButton(
                tooltip: 'Export / print PDF',
                onPressed: () => _export(ref, csv: false),
                icon:
                    const Icon(Icons.picture_as_pdf_outlined, size: 20),
              ),
              const SizedBox(width: AppSpace.sm),
              FilledButton.icon(
                onPressed: () => _edit(context, ref, null),
                icon: const Icon(Icons.add),
                label: const Text('New Package'),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: packages.when(
              loading: () =>
                  const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                  child: Text('Cannot load packages: $e',
                      style: AppType.body())),
              data: (items) => items.isEmpty
                  ? _EmptyState(
                      onSeed: () async {
                        await seedSamplePackages();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text(
                                      'Sample packages imported — edit them freely.')));
                        }
                      },
                    )
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpace.sm),
                      itemBuilder: (context, i) {
                        final p = items[i];
                        return Card(
                          child: ListTile(
                            leading: Icon(
                              p.category == PackageCategory.umrah
                                  ? Icons.mosque_outlined
                                  : Icons.travel_explore,
                              color: AppColors.ink800,
                            ),
                            title: Text(p.title,
                                style: AppType.h3()
                                    .copyWith(fontSize: 16)),
                            subtitle: Text(
                                '${p.category.name} · ${p.durationLabel} · '
                                'from ${formatPkr(p.pricePkr)}'
                                '${p.featured ? ' · FEATURED' : ''}',
                                style: AppType.bodySmall()),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Edit',
                                  icon: const Icon(Icons.edit_outlined),
                                  onPressed: () =>
                                      _edit(context, ref, p),
                                ),
                                IconButton(
                                  tooltip: 'Delete',
                                  icon: const Icon(
                                      Icons.delete_outline,
                                      color: AppColors.error),
                                  onPressed: () =>
                                      _confirmDelete(context, ref, p),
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

  Future<void> _confirmDelete(
      BuildContext context, WidgetRef ref, TravelPackage p) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete package?'),
        content: Text('"${p.title}" will be removed from the website.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.error),
              child: const Text('Delete')),
        ],
      ),
    );
    if (yes == true) await ref.read(adminRepoProvider).deletePackage(p.id);
  }

  void _edit(BuildContext context, WidgetRef ref, TravelPackage? existing) {
    showDialog(
      context: context,
      builder: (_) => _PackageEditor(existing: existing),
    );
  }

  Future<void> _export(WidgetRef ref, {required bool csv}) async {
    final items = ref.read(adminPackagesProvider).value ?? const [];
    final rows = [
      for (final p in items)
        [
          p.title, p.subtitle, p.category.name, '${p.pricePkr}',
          '${p.nights}', p.inclusions.join('; '), p.makkahHotel ?? '',
          p.madinahHotel ?? '', p.destination ?? '', p.imageUrl ?? '' //
        ]
    ];
    if (csv) {
      await exportCsv('mavensfly-packages.csv', _csvHeaders, rows);
    } else {
      await exportPdf('Packages & Tours', _csvHeaders, rows);
    }
  }

  /// Import packages from a CSV exported here or written in Excel with
  /// the same column names (first row = headers, any order).
  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final rows = await pickCsvRows();
    if (rows == null || rows.length < 2) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('CSV needs a header row plus data rows. '
                'Tip: use "Export CSV" as the template.')));
      }
      return;
    }
    final header = [for (final h in rows.first) h.trim()];
    String cell(List<String> row, String name) {
      final i = header.indexOf(name);
      return i < 0 || i >= row.length ? '' : row[i].trim();
    }

    final packages = <TravelPackage>[];
    for (final row in rows.skip(1)) {
      final title = cell(row, 'title');
      if (title.isEmpty) continue;
      packages.add(TravelPackage(
        id: '',
        title: title,
        subtitle: cell(row, 'subtitle'),
        category: cell(row, 'category') == 'tour'
            ? PackageCategory.tour
            : PackageCategory.umrah,
        pricePkr: int.tryParse(
                cell(row, 'pricePkr').replaceAll(',', '')) ??
            0,
        nights: int.tryParse(cell(row, 'nights')) ?? 0,
        inclusions: cell(row, 'inclusions')
            .split(';')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList(),
        makkahHotel: cell(row, 'makkahHotel').isEmpty
            ? null
            : cell(row, 'makkahHotel'),
        madinahHotel: cell(row, 'madinahHotel').isEmpty
            ? null
            : cell(row, 'madinahHotel'),
        destination: cell(row, 'destination').isEmpty
            ? null
            : cell(row, 'destination'),
        imageUrl:
            cell(row, 'imageUrl').isEmpty ? null : cell(row, 'imageUrl'),
      ));
    }
    if (packages.isEmpty || !context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Import packages?'),
        content: Text(
            '${packages.length} package${packages.length == 1 ? '' : 's'} '
            'found in the file:\n\n'
            '${packages.take(5).map((p) => '• ${p.title}').join('\n')}'
            '${packages.length > 5 ? '\n…' : ''}'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text('Import ${packages.length}')),
        ],
      ),
    );
    if (confirmed != true) return;
    final repo = ref.read(adminRepoProvider);
    for (final p in packages) {
      await repo.savePackage(p);
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:
              Text('${packages.length} packages imported — live now.')));
    }
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onSeed});
  final Future<void> Function() onSeed;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.inventory_2_outlined,
              size: 56, color: AppColors.textTertiary),
          const SizedBox(height: AppSpace.md),
          Text('No packages in the database yet', style: AppType.h3()),
          const SizedBox(height: AppSpace.sm),
          Text(
              'The website is currently showing built-in samples.\n'
              'Import them here as a starting point, then edit freely.',
              textAlign: TextAlign.center,
              style: AppType.bodySmall()),
          const SizedBox(height: AppSpace.lg),
          FilledButton.icon(
            onPressed: onSeed,
            icon: const Icon(Icons.download),
            label: const Text('Import sample packages'),
          ),
        ],
      ),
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
  final _formKey = GlobalKey<FormState>();
  late final p = widget.existing;
  late final _title = TextEditingController(text: p?.title);
  late final _subtitle = TextEditingController(text: p?.subtitle);
  late final _price =
      TextEditingController(text: p == null ? '' : '${p!.pricePkr}');
  late final _nights =
      TextEditingController(text: p == null ? '' : '${p!.nights}');
  late final _makkah = TextEditingController(text: p?.makkahHotel);
  late final _madinah = TextEditingController(text: p?.madinahHotel);
  late final _destination = TextEditingController(text: p?.destination);
  late final _imageUrl = TextEditingController(text: p?.imageUrl);
  late final _inclusions =
      TextEditingController(text: p?.inclusions.join('\n'));
  late final _itinerary =
      TextEditingController(text: p?.itinerary.join('\n'));
  late final _gallery =
      TextEditingController(text: p?.galleryUrls.join('\n'));
  late final _exclusions =
      TextEditingController(text: p?.exclusions.join('\n'));
  late final _faqs = TextEditingController(
      text: p?.faqs
          .map((f) => '${f.question} | ${f.answer}')
          .join('\n'));
  late final _terms = TextEditingController(text: p?.terms);
  late PackageCategory _category = p?.category ?? PackageCategory.umrah;
  late bool _featured = p?.featured ?? false;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(p == null ? 'New Package' : 'Edit Package'),
      content: SizedBox(
        width: 560,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  Expanded(
                    child: DropdownButtonFormField<PackageCategory>(
                      initialValue: _category,
                      items: const [
                        DropdownMenuItem(
                            value: PackageCategory.umrah,
                            child: Text('Umrah package')),
                        DropdownMenuItem(
                            value: PackageCategory.tour,
                            child: Text('International tour')),
                      ],
                      onChanged: (v) =>
                          setState(() => _category = v!),
                    ),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Row(children: [
                    Switch(
                        value: _featured,
                        activeThumbColor: AppColors.gold600,
                        onChanged: (v) =>
                            setState(() => _featured = v)),
                    const Text('Featured'),
                  ]),
                ]),
                const SizedBox(height: AppSpace.md),
                _field(_title, 'Title *',
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Required'
                        : null),
                _field(_subtitle, 'Short subtitle'),
                Row(children: [
                  Expanded(
                      child: _field(_price, 'Price PKR *',
                          keyboard: TextInputType.number,
                          validator: (v) =>
                              int.tryParse(v ?? '') == null
                                  ? 'Number required'
                                  : null)),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                      child: _field(_nights, 'Nights *',
                          keyboard: TextInputType.number,
                          validator: (v) =>
                              int.tryParse(v ?? '') == null
                                  ? 'Number required'
                                  : null)),
                ]),
                if (_category == PackageCategory.umrah) ...[
                  _field(_makkah, 'Makkah hotel'),
                  _field(_madinah, 'Madinah hotel'),
                ] else
                  _field(_destination, 'Destination'),
                _field(_imageUrl, 'Photo URL (https://…)'),
                _field(_inclusions, 'Inclusions — one per line',
                    lines: 4),
                _field(_exclusions, 'NOT included — one per line',
                    lines: 3),
                _field(_itinerary, 'Itinerary — one day per line',
                    lines: 4),
                _field(_gallery,
                    'Gallery photo URLs — one per line', lines: 3),
                _field(_faqs,
                    'FAQs — one per line as: Question | Answer',
                    lines: 3),
                _field(_terms, 'Booking & cancellation terms',
                    lines: 3),
              ],
            ),
          ),
        ),
      ),
      actions: [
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

  Widget _field(TextEditingController c, String label,
      {TextInputType? keyboard,
      int lines = 1,
      String? Function(String?)? validator}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: TextFormField(
        controller: c,
        maxLines: lines,
        keyboardType: keyboard,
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
    setState(() => _saving = true);
    final pkg = TravelPackage(
      id: p?.id ?? '',
      category: _category,
      title: _title.text.trim(),
      subtitle: _subtitle.text.trim(),
      pricePkr: int.parse(_price.text.trim()),
      nights: int.parse(_nights.text.trim()),
      inclusions: _lines(_inclusions),
      makkahHotel:
          _makkah.text.trim().isEmpty ? null : _makkah.text.trim(),
      madinahHotel:
          _madinah.text.trim().isEmpty ? null : _madinah.text.trim(),
      destination: _destination.text.trim().isEmpty
          ? null
          : _destination.text.trim(),
      itinerary: _lines(_itinerary),
      featured: _featured,
      imageUrl:
          _imageUrl.text.trim().isEmpty ? null : _imageUrl.text.trim(),
      galleryUrls: _lines(_gallery),
      exclusions: _lines(_exclusions),
      faqs: [
        // One per line: "Question | Answer".
        for (final line in _lines(_faqs))
          if (line.contains('|'))
            PackageFaq(
              question: line.split('|').first.trim(),
              answer:
                  line.substring(line.indexOf('|') + 1).trim(),
            ),
      ],
      terms: _terms.text.trim().isEmpty ? null : _terms.text.trim(),
    );
    try {
      await ref
          .read(adminRepoProvider)
          .savePackage(pkg, existingId: p?.id);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Save failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
