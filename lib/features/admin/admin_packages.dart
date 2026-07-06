import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/package_card.dart' show formatPkr;
import '../../data/models/travel_package.dart';
import '../../data/repositories.dart' show seedSamplePackages;
import 'admin_providers.dart';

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
                _field(_itinerary, 'Itinerary — one day per line',
                    lines: 4),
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
