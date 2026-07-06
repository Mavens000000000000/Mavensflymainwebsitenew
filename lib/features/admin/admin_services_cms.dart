import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/package_card.dart' show formatPkr;
import '../../data/cms_providers.dart';
import '../../data/models/cms_models.dart';
import 'admin_providers.dart';

/// Category → Service → Rate options manager.
/// Example: Umrah Visa → Saudi Umrah Visa → 10/15/28/90-day/1-year rates.
class AdminServicesCms extends ConsumerStatefulWidget {
  const AdminServicesCms({super.key});

  @override
  ConsumerState<AdminServicesCms> createState() =>
      _AdminServicesCmsState();
}

class _AdminServicesCmsState extends ConsumerState<AdminServicesCms> {
  String? _categoryId;
  String? _serviceId;

  @override
  Widget build(BuildContext context) {
    final categories =
        ref.watch(categoriesProvider).value ?? const <ServiceCategory>[];
    final services =
        ref.watch(servicesProvider).value ?? const <ServiceItem>[];
    final rates =
        ref.watch(rateOptionsProvider).value ?? const <RateOption>[];
    final repo = ref.read(adminRepoProvider);

    final catServices = services
        .where((s) => s.categoryId == _categoryId)
        .toList(growable: false);
    final svcRates = rates
        .where((r) => r.serviceId == _serviceId)
        .toList(growable: false);

    return Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Services & Rates', style: AppType.h2()),
          const SizedBox(height: 4),
          Text(
              'Categories → services → rate options. Everything here shows '
              'live on the public site (Services pages).',
              style: AppType.bodySmall()),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _EntityColumn<ServiceCategory>(
                    title: 'Categories',
                    items: categories,
                    selectedId: _categoryId,
                    idOf: (c) => c.id,
                    labelOf: (c) => c.title,
                    detailOf: (c) =>
                        '${Department.byId(c.dept).label}'
                        '${c.enabled ? '' : ' · hidden'}',
                    enabledOf: (c) => c.enabled,
                    orderOf: (c) => c.order,
                    collection: 'categories',
                    onSelect: (id) => setState(() {
                      _categoryId = id;
                      _serviceId = null;
                    }),
                    onAddEdit: (existing) =>
                        _editCategory(context, repo, existing),
                  ),
                ),
                const VerticalDivider(width: AppSpace.lg * 2),
                Expanded(
                  child: _categoryId == null
                      ? Center(
                          child: Text('Select a category',
                              style: AppType.bodySmall()))
                      : _EntityColumn<ServiceItem>(
                          title: 'Services',
                          items: catServices,
                          selectedId: _serviceId,
                          idOf: (s) => s.id,
                          labelOf: (s) => s.title,
                          detailOf: (s) => s.enabled ? '' : 'hidden',
                          enabledOf: (s) => s.enabled,
                          orderOf: (s) => s.order,
                          collection: 'services',
                          onSelect: (id) =>
                              setState(() => _serviceId = id),
                          onAddEdit: (existing) => _editService(
                              context, repo, _categoryId!, existing),
                        ),
                ),
                const VerticalDivider(width: AppSpace.lg * 2),
                Expanded(
                  child: _serviceId == null
                      ? Center(
                          child: Text('Select a service',
                              style: AppType.bodySmall()))
                      : _EntityColumn<RateOption>(
                          title: 'Rate options',
                          items: svcRates,
                          selectedId: null,
                          idOf: (r) => r.id,
                          labelOf: (r) => r.label,
                          detailOf: (r) =>
                              '${formatPkr(r.pricePkr)}'
                              '${r.detail.isEmpty ? '' : ' · ${r.detail}'}'
                              '${r.enabled ? '' : ' · hidden'}',
                          enabledOf: (r) => r.enabled,
                          orderOf: (r) => r.order,
                          collection: 'rates',
                          onSelect: (_) {},
                          onAddEdit: (existing) => _editRate(
                              context, repo, _serviceId!, existing),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editCategory(BuildContext context, AdminRepo repo,
      ServiceCategory? existing) async {
    final title = TextEditingController(text: existing?.title);
    final subtitle = TextEditingController(text: existing?.subtitle);
    var dept = existing?.dept ?? 'visas';
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? 'New Category' : 'Edit Category'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: title,
                decoration: const InputDecoration(
                    labelText: 'Title (e.g. Umrah Visa)')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: subtitle,
                decoration:
                    const InputDecoration(labelText: 'Short subtitle')),
            const SizedBox(height: AppSpace.md),
            StatefulBuilder(
              builder: (context, setLocal) =>
                  DropdownButtonFormField<String>(
                initialValue: dept,
                decoration:
                    const InputDecoration(labelText: 'Owning department'),
                items: [
                  for (final d in Department.values)
                    if (d != Department.superAdmin)
                      DropdownMenuItem(value: d.id, child: Text(d.label)),
                ],
                onChanged: (v) => setLocal(() => dept = v ?? dept),
              ),
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              await repo.saveDoc(
                  'categories',
                  existing?.id,
                  ServiceCategory(
                    title: title.text.trim(),
                    subtitle: subtitle.text.trim(),
                    dept: dept,
                    order: existing?.order ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
                    enabled: existing?.enabled ?? true,
                  ).toMap(),
                  logAs: 'Category "${title.text.trim()}"');
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _editService(BuildContext context, AdminRepo repo,
      String categoryId, ServiceItem? existing) async {
    final title = TextEditingController(text: existing?.title);
    final desc = TextEditingController(text: existing?.description);
    final image = TextEditingController(text: existing?.imageUrl);
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? 'New Service' : 'Edit Service'),
        content: SizedBox(
          width: 460,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: title,
                decoration: const InputDecoration(
                    labelText: 'Title (e.g. Saudi Umrah Visa)')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: desc,
                maxLines: 3,
                decoration:
                    const InputDecoration(labelText: 'Description')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: image,
                decoration: const InputDecoration(
                    labelText: 'Photo URL (optional)')),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              await repo.saveDoc(
                  'services',
                  existing?.id,
                  ServiceItem(
                    categoryId: categoryId,
                    title: title.text.trim(),
                    description: desc.text.trim(),
                    imageUrl: image.text.trim().isEmpty
                        ? null
                        : image.text.trim(),
                    order: existing?.order ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
                    enabled: existing?.enabled ?? true,
                  ).toMap(),
                  logAs: 'Service "${title.text.trim()}"');
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _editRate(BuildContext context, AdminRepo repo,
      String serviceId, RateOption? existing) async {
    final label = TextEditingController(text: existing?.label);
    final price = TextEditingController(
        text: existing == null ? '' : '${existing.pricePkr}');
    final detail = TextEditingController(text: existing?.detail);
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? 'New Rate' : 'Edit Rate'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: label,
                decoration: const InputDecoration(
                    labelText: 'Label (e.g. 28 Days Visa)')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: price,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Price PKR')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: detail,
                decoration: const InputDecoration(
                    labelText: 'Detail (e.g. 3–7 working days)')),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              await repo.saveDoc(
                  'rates',
                  existing?.id,
                  RateOption(
                    serviceId: serviceId,
                    label: label.text.trim(),
                    pricePkr: int.tryParse(price.text.trim()) ?? 0,
                    detail: detail.text.trim(),
                    order: existing?.order ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
                    enabled: existing?.enabled ?? true,
                  ).toMap(),
                  logAs: 'Rate "${label.text.trim()}"');
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

/// One column of the three-level manager: list + add/edit/enable/reorder/
/// delete controls.
class _EntityColumn<T> extends ConsumerWidget {
  const _EntityColumn({
    required this.title,
    required this.items,
    required this.selectedId,
    required this.idOf,
    required this.labelOf,
    required this.detailOf,
    required this.enabledOf,
    required this.orderOf,
    required this.collection,
    required this.onSelect,
    required this.onAddEdit,
  });

  final String title;
  final List<T> items;
  final String? selectedId;
  final String Function(T) idOf;
  final String Function(T) labelOf;
  final String Function(T) detailOf;
  final bool Function(T) enabledOf;
  final int Function(T) orderOf;
  final String collection;
  final void Function(String id) onSelect;
  final void Function(T? existing) onAddEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(adminRepoProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Text(title, style: AppType.h3()),
          const Spacer(),
          IconButton(
            tooltip: 'Add',
            onPressed: () => onAddEdit(null),
            icon: const Icon(Icons.add_circle_outline,
                color: AppColors.gold600),
          ),
        ]),
        const SizedBox(height: AppSpace.sm),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child:
                      Text('Nothing yet — add one.', style: AppType.bodySmall()))
              : ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, i) {
                    final item = items[i];
                    final id = idOf(item);
                    final selected = id == selectedId;
                    return Card(
                      color: selected ? AppColors.gold100 : Colors.white,
                      child: ListTile(
                        dense: true,
                        onTap: () => onSelect(id),
                        title: Text(labelOf(item),
                            style: AppType.h3().copyWith(
                                fontSize: 14,
                                color: enabledOf(item)
                                    ? AppColors.textPrimary
                                    : AppColors.textTertiary)),
                        subtitle: detailOf(item).isEmpty
                            ? null
                            : Text(detailOf(item),
                                style: AppType.bodySmall()
                                    .copyWith(fontSize: 11)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Move up',
                              iconSize: 15,
                              onPressed: i == 0
                                  ? null
                                  : () {
                                      repo.setOrder(collection, id,
                                          orderOf(items[i - 1]) - 1);
                                    },
                              icon: const Icon(Icons.arrow_upward),
                            ),
                            IconButton(
                              tooltip: enabledOf(item)
                                  ? 'Disable (hide from site)'
                                  : 'Enable',
                              iconSize: 15,
                              onPressed: () => repo.setEnabled(
                                  collection, id, !enabledOf(item)),
                              icon: Icon(enabledOf(item)
                                  ? Icons.visibility
                                  : Icons.visibility_off),
                            ),
                            IconButton(
                              tooltip: 'Edit',
                              iconSize: 15,
                              onPressed: () => onAddEdit(item),
                              icon: const Icon(Icons.edit_outlined),
                            ),
                            IconButton(
                              tooltip: 'Delete',
                              iconSize: 15,
                              onPressed: () => repo.deleteDoc(
                                  collection, id,
                                  logAs:
                                      '$collection "${labelOf(item)}" deleted'),
                              icon: const Icon(Icons.delete_outline,
                                  color: AppColors.error),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
