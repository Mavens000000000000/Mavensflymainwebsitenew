import 'widgets/admin_responsive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/exporter.dart';
import '../../core/utils/export/import_preview.dart';
import '../../core/widgets/package_card.dart' show formatPkr;
import '../../data/cms_providers.dart';
import '../../data/models/cms_models.dart';
import '../../data/seed_frontend_data.dart';
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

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
  bool _seeding = false;

  /// Narrow-mode stepper position (layout restructure §2.9):
  /// display only — which of the three columns is on screen. The
  /// columns' own selection callbacks are untouched.
  int _narrowStep = 0;

  void _retryAll() {
    ref.invalidate(categoriesProvider);
    ref.invalidate(servicesProvider);
    ref.invalidate(rateOptionsProvider);
  }

  /// The "pick the level above first" placeholder for a column
  /// whose parent is not selected yet.
  Widget _columnHint(IconData icon, String text) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 28, color: cc.textTertiary),
        const SizedBox(height: AppSpace.sm),
        Text(text, style: AppType.bodySmall(color: cc.textTertiary)),
      ]),
    );
  }

  /// Editor dialog title with the console's icon chip — the same
  /// title grammar as the Packages / Visas / Group Tickets editors.
  Widget _dialogTitle(IconData icon, String text) {
    return Row(children: [
      Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: cc.gold100,
          borderRadius: BorderRadius.circular(AppRadius.xs),
        ),
        child: Icon(icon, size: 17, color: cc.gold600),
      ),
      const SizedBox(width: AppSpace.sm),
      Expanded(child: Text(text, overflow: TextOverflow.ellipsis)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    // Loading and error used to render as "empty": `.value ?? []`
    // showed a 0 count, three "Nothing yet" states and — worst —
    // the "Import website content" seed button during every cold
    // load and after any error (T-H2). The screen is now gated on
    // the three AsyncValues; the columns below only ever build
    // with real data, so the seed button appears only on a
    // confirmed-empty catalogue.
    final categoriesAsync = ref.watch(categoriesProvider);
    final servicesAsync = ref.watch(servicesProvider);
    final ratesAsync = ref.watch(rateOptionsProvider);
    return AsyncSection<List<ServiceCategory>>(
      value: categoriesAsync,
      what: 'the services',
      onRetry: _retryAll,
      builder: (categories) => AsyncSection<List<ServiceItem>>(
        value: servicesAsync,
        what: 'the services',
        onRetry: _retryAll,
        builder: (services) => AsyncSection<List<RateOption>>(
          value: ratesAsync,
          what: 'the services',
          onRetry: _retryAll,
          builder: (rates) =>
              _buildContent(context, categories, services, rates),
        ),
      ),
    );
  }

  Widget _buildContent(
      BuildContext context,
      List<ServiceCategory> categories,
      List<ServiceItem> services,
      List<RateOption> rates) {
    final repo = ref.read(adminRepoProvider);

    final catServices = services
        .where((s) => s.categoryId == _categoryId)
        .toList(growable: false);
    final svcRates = rates
        .where((r) => r.serviceId == _serviceId)
        .toList(growable: false);

    // The three levels, built once so the wide row and the narrow
    // stack below render the identical columns.
    final categoriesColumn = _EntityColumn<ServiceCategory>(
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
      onAddEdit: (existing) => _editCategory(context, repo, existing),
    );
    final servicesColumn = _categoryId == null
        ? _columnHint(Icons.touch_app_outlined, 'Select a category')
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
            onSelect: (id) => setState(() => _serviceId = id),
            onAddEdit: (existing) =>
                _editService(context, repo, _categoryId!, existing),
          );
    final ratesColumn = _serviceId == null
        ? _columnHint(Icons.touch_app_outlined, 'Select a service')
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
            onAddEdit: (existing) =>
                _editRate(context, repo, _serviceId!, existing),
          );

    return Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: TablePageColumn(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionToolbar(
            title: 'Services & Rates',
            subtitle: 'Categories › services › rate options. Everything '
                'here shows live on the public site (Services pages).',
            count: categories.length,
            actions: [
              OutlinedButton.icon(
                onPressed: () => _import(context),
                icon: const Icon(Icons.upload_file_outlined, size: 16),
                label: const Text('Import Excel'),
              ),
              OutlinedButton.icon(
                onPressed: () => _export(categories, services, rates),
                icon: const Icon(Icons.grid_on, size: 16),
                label: const Text('Excel'),
              ),
              if (categories.isEmpty)
                FilledButton.icon(
                  onPressed: _seeding
                      ? null
                      : () async {
                    setState(() => _seeding = true);
                    try {
                      final n = await seedFrontendData();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text('$n records imported from the '
                                'website content.')));
                      }
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            backgroundColor: cc.error,
                            content: const Text(
                                'Import failed. Check your connection '
                                'and try again.')));
                      }
                    } finally {
                      if (mounted) setState(() => _seeding = false);
                    }
                  },
                  icon: const Icon(Icons.cloud_download_outlined,
                      size: 16),
                  label: Text(_seeding
                      ? 'Importing…'
                      : 'Import website content'),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.smd),
          Expanded(
            child: LayoutBuilder(builder: (context, box) {
              // Wide: the three levels side by side — flex 2:3:3 so
              // Rates (where the money lives) is wider than
              // Categories, dividers 24 not 48 (layout restructure
              // §2.9). Narrow (phone): a stepper — one column at a
              // time at full height, switched by the chips; the
              // columns and their selection callbacks are identical.
              if (box.maxWidth >= 900) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 2, child: categoriesColumn),
                    const VerticalDivider(width: AppSpace.lg),
                    Expanded(flex: 3, child: servicesColumn),
                    const VerticalDivider(width: AppSpace.lg),
                    Expanded(flex: 3, child: ratesColumn),
                  ],
                );
              }
              final columns = [
                categoriesColumn,
                servicesColumn,
                ratesColumn,
              ];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SegmentedFilter(
                    options: const [
                      SegmentedOption('Categories'),
                      SegmentedOption('Services'),
                      SegmentedOption('Rates'),
                    ],
                    selectedIndex: _narrowStep,
                    onChanged: (i) => setState(() => _narrowStep = i),
                  ),
                  const SizedBox(height: AppSpace.smd),
                  Expanded(child: columns[_narrowStep]),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }

  /// Flat export: one row per rate (or per service without rates).
  Future<void> _export(List<ServiceCategory> categories,
      List<ServiceItem> services, List<RateOption> rates) {
    const headers = [
      'Category', 'Department', 'Service', 'Description', 'Rate label',
      'Price PKR', 'Rate detail'
    ];
    final rows = <List<String>>[];
    for (final c in categories) {
      final catServices =
          services.where((s) => s.categoryId == c.id);
      for (final s in catServices) {
        final svcRates =
            rates.where((r) => r.serviceId == s.id).toList();
        if (svcRates.isEmpty) {
          rows.add([c.title, c.dept, s.title, s.description, '', '', '']);
        }
        for (final r in svcRates) {
          rows.add([
            c.title, c.dept, s.title, s.description, r.label,
            '${r.pricePkr}', r.detail
          ]);
        }
      }
    }
    return exportSheet('mavensfly-services-rates.csv', headers, rows);
  }

  /// Import: categories and services are created (or matched by title,
  /// case-insensitively); each row with a rate label adds a rate.
  Future<void> _import(BuildContext context) {
    return showCsvImportDialog(
      context,
      title: 'Import Services & Rates',
      templateFilename: 'mavensfly-services-template.csv',
      columns: const [
        ImportColumn('Category', required: true, example: 'Umrah Visa'),
        ImportColumn('Department', example: 'visas'),
        ImportColumn('Service',
            required: true, example: 'Saudi Umrah Visa'),
        ImportColumn('Description',
            example: 'E-visa processing with insurance'),
        ImportColumn('Rate label', example: '28 Days Visa'),
        ImportColumn('Price PKR',
            example: '32000', validator: optionalNumber),
        ImportColumn('Rate detail', example: 'Processing 3–7 days'),
      ],
      onImport: (rows) async {
        final repo = ref.read(adminRepoProvider);
        final categories = [
          ...ref.read(categoriesProvider).value ??
              const <ServiceCategory>[]
        ];
        final services = [
          ...ref.read(servicesProvider).value ?? const <ServiceItem>[]
        ];
        // title(lower) → id caches so repeated rows reuse new parents.
        final catIds = {
          for (final c in categories) c.title.toLowerCase(): c.id
        };
        final svcIds = {
          for (final s in services)
            '${s.categoryId}|${s.title.toLowerCase()}': s.id
        };
        var n = 0;
        for (final r in rows) {
          final catTitle = r['Category']!.trim();
          var catId = catIds[catTitle.toLowerCase()];
          if (catId == null) {
            catId = await repo.addDoc(
                'categories',
                ServiceCategory(
                  title: catTitle,
                  dept: Department.byId(r['Department']).id,
                ).toMap(),
                logAs: 'Category "$catTitle" imported');
            catIds[catTitle.toLowerCase()] = catId;
            n++;
          }
          final svcTitle = r['Service']!.trim();
          final svcKey = '$catId|${svcTitle.toLowerCase()}';
          var svcId = svcIds[svcKey];
          if (svcId == null) {
            svcId = await repo.addDoc(
                'services',
                ServiceItem(
                  categoryId: catId,
                  title: svcTitle,
                  description: r['Description'] ?? '',
                ).toMap(),
                logAs: 'Service "$svcTitle" imported');
            svcIds[svcKey] = svcId;
            n++;
          }
          if ((r['Rate label'] ?? '').isNotEmpty) {
            await repo.addDoc(
                'rates',
                RateOption(
                  serviceId: svcId,
                  label: r['Rate label']!,
                  pricePkr: int.tryParse(
                          (r['Price PKR'] ?? '').replaceAll(',', '')) ??
                      0,
                  detail: r['Rate detail'] ?? '',
                ).toMap(),
                logAs: 'Rate "${r['Rate label']}" imported');
            n++;
          }
        }
        return n;
      },
    );
  }

  Future<void> _editCategory(BuildContext context, AdminRepo repo,
      ServiceCategory? existing) async {
    final title = TextEditingController(text: existing?.title);
    final subtitle = TextEditingController(text: existing?.subtitle);
    var dept = existing?.dept ?? 'visas';
    var saving = false;
    String? titleError;
    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
        title: _dialogTitle(Icons.category_outlined,
            existing == null ? 'New Category' : 'Edit Category'),
        content: SingleChildScrollView(child: SizedBox(
          width: dialogWidth(context, 420),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: title,
                onChanged: (_) =>
                    setDialogState(() => titleError = null),
                decoration: InputDecoration(
                    labelText: 'Title (e.g. Umrah Visa)',
                    errorText: titleError)),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: subtitle,
                decoration:
                    const InputDecoration(labelText: 'Short subtitle')),
            const SizedBox(height: AppSpace.md),
            StatefulBuilder(
              builder: (context, setLocal) =>
                  DropdownButtonFormField<String>(
                initialValue: serviceCategoryOf(dept),
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Category'),
                items: [
                  for (final c in kServiceCategories.entries)
                    DropdownMenuItem(value: c.key, child: Text(c.value)),
                ],
                onChanged: (v) => setLocal(() => dept = v ?? dept),
              ),
            ),
          ]),
        )),
        actions: [
          TextButton(
              onPressed:
                  saving ? null : () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            // No busy-disable before: double-tap duplicated the
            // category on the live site (N-3).
            onPressed: saving
                ? null
                : () async {
              // A blank title published a nameless category card
              // on the live site; refuse it in-dialog instead.
              if (title.text.trim().isEmpty) {
                setDialogState(() =>
                    titleError = 'Give the category a title.');
                return;
              }
              setDialogState(() => saving = true);
              final saved = await runGuarded(
                  context,
                  () => repo.saveDoc(
                  'categories',
                  existing?.id,
                  ServiceCategory(
                    title: title.text.trim(),
                    subtitle: subtitle.text.trim(),
                    // Carried through: omitting it reset every
                    // edited category's storefront icon to the
                    // generic 'category' glyph.
                    icon: existing?.icon ?? 'category',
                    dept: dept,
                    order: existing?.order ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
                    enabled: existing?.enabled ?? true,
                  ).toMap(),
                  logAs: 'Category "${title.text.trim()}"'),
                  success: 'Category saved.');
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
    title.dispose();
    subtitle.dispose();
  }

  Future<void> _editService(BuildContext context, AdminRepo repo,
      String categoryId, ServiceItem? existing) async {
    final title = TextEditingController(text: existing?.title);
    final desc = TextEditingController(text: existing?.description);
    final image = TextEditingController(text: existing?.imageUrl);
    var saving = false;
    String? titleError;
    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
        title: _dialogTitle(Icons.miscellaneous_services_outlined,
            existing == null ? 'New Service' : 'Edit Service'),
        content: SingleChildScrollView(child: SizedBox(
          width: dialogWidth(context, 460),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: title,
                onChanged: (_) =>
                    setDialogState(() => titleError = null),
                decoration: InputDecoration(
                    labelText: 'Title (e.g. Saudi Umrah Visa)',
                    errorText: titleError)),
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
              // Same blank-title refusal as the category dialog:
              // a nameless service row must not go live.
              if (title.text.trim().isEmpty) {
                setDialogState(() =>
                    titleError = 'Give the service a title.');
                return;
              }
              setDialogState(() => saving = true);
              final saved = await runGuarded(
                  context,
                  () => repo.saveDoc(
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
                  logAs: 'Service "${title.text.trim()}"'),
                  success: 'Service saved.');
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
    title.dispose();
    desc.dispose();
    image.dispose();
  }

  Future<void> _editRate(BuildContext context, AdminRepo repo,
      String serviceId, RateOption? existing) async {
    final label = TextEditingController(text: existing?.label);
    final price = TextEditingController(
        text: existing == null ? '' : '${existing.pricePkr}');
    final detail = TextEditingController(text: existing?.detail);
    var saving = false;
    String? priceError;
    String? labelError;
    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
        title: _dialogTitle(Icons.payments_outlined,
            existing == null ? 'New Rate' : 'Edit Rate'),
        content: SingleChildScrollView(child: SizedBox(
          width: dialogWidth(context, 420),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: label,
                onChanged: (_) =>
                    setDialogState(() => labelError = null),
                decoration: InputDecoration(
                    labelText: 'Label (e.g. 28 Days Visa)',
                    errorText: labelError)),
            const SizedBox(height: AppSpace.md),
            // The shared money field: "45,000" previews and saves
            // as 45000. The old plain field fed `int.tryParse ?? 0`
            // at save — a comma-typed rate published as Rs 0
            // (audit F-11).
            MoneyField(
                controller: price,
                label: 'Price PKR',
                hintText: 'e.g. 45,000'),
            if (priceError != null) ...[
              const SizedBox(height: 4),
              Text(priceError!,
                  style: AppType.bodySmall(color: cc.error)),
            ],
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: detail,
                decoration: const InputDecoration(
                    labelText: 'Detail (e.g. 3–7 working days)')),
          ]),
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
              // A blank label published a nameless price row on
              // the live site; refuse it beside the field.
              if (label.text.trim().isEmpty) {
                setDialogState(() =>
                    labelError = 'Give the rate a label.');
                return;
              }
              // A price that cannot be read blocks the save with
              // the reason — it never becomes a published Rs 0.
              // The reason renders in-dialog now; a snackbar would
              // hide behind this modal.
              final parsedPrice = parseMoneyInput(price.text);
              if (!parsedPrice.isValid) {
                setDialogState(() =>
                    priceError = 'Price PKR: ${parsedPrice.error}');
                return;
              }
              setDialogState(() {
                saving = true;
                priceError = null;
              });
              final saved = await runGuarded(
                  context,
                  () => repo.saveDoc(
                  'rates',
                  existing?.id,
                  RateOption(
                    serviceId: serviceId,
                    label: label.text.trim(),
                    pricePkr: parsedPrice.value ?? 0,
                    detail: detail.text.trim(),
                    order: existing?.order ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
                    enabled: existing?.enabled ?? true,
                  ).toMap(),
                  logAs: 'Rate "${label.text.trim()}"'),
                  success: 'Rate saved.');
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
    label.dispose();
    price.dispose();
    detail.dispose();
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
            icon: Icon(Icons.add_circle_outline,
                color: cc.gold600),
          ),
        ]),
        const SizedBox(height: AppSpace.sm),
        Expanded(
          child: items.isEmpty
              ? const EmptyState.noneExist(
                  icon: Icons.inbox_outlined,
                  title: 'Nothing yet',
                  message: 'Use the + above to add the first one.',
                )
              : ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, i) {
                    final item = items[i];
                    final id = idOf(item);
                    final selected = id == selectedId;
                    // The console's panel grammar (surface + hairline
                    // + e1, accent border when selected) instead of
                    // a stock Card — same tap, same actions.
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius:
                            BorderRadius.circular(AppRadius.md),
                        border: Border.all(
                            color: selected ? cc.gold600 : cc.line),
                        boxShadow: AppShadows.e1,
                      ),
                      child: Material(
                        color: selected ? cc.gold100 : cc.surface,
                        borderRadius:
                            BorderRadius.circular(AppRadius.md),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                        dense: true,
                        onTap: () => onSelect(id),
                        title: Text(labelOf(item),
                            style: AppType.h3().copyWith(
                                fontSize: 14,
                                color: enabledOf(item)
                                    ? cc.textPrimary
                                    : cc.textTertiary)),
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
                              // Fire-and-forget before: denied
                              // writes were invisible (N-4).
                              onPressed: i == 0
                                  ? null
                                  : () => runGuarded(
                                      context,
                                      () => repo.setOrder(collection, id,
                                          orderOf(items[i - 1]) - 1)),
                              icon: const Icon(Icons.arrow_upward),
                            ),
                            IconButton(
                              tooltip: enabledOf(item)
                                  ? 'Disable (hide from site)'
                                  : 'Enable',
                              iconSize: 15,
                              onPressed: () => runGuarded(
                                  context,
                                  () => repo.setEnabled(
                                      collection, id, !enabledOf(item)),
                                  success: enabledOf(item)
                                      ? 'Hidden from the site.'
                                      : 'Live on the site.'),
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
                              onPressed: () async {
                                final sure = await confirmDialog(
                                    context,
                                    title:
                                        'Delete "${labelOf(item)}"?',
                                    message:
                                        'This service/rate disappears '
                                        'from the public website '
                                        'immediately. There is no '
                                        'undo.');
                                if (sure && context.mounted) {
                                  // Not awaited before: a failed
                                  // delete of a live rate read as
                                  // success (N-4).
                                  await runGuarded(
                                      context,
                                      () => repo.deleteDoc(collection, id,
                                          logAs:
                                              '$collection "${labelOf(item)}" deleted'),
                                      success:
                                          '"${labelOf(item)}" deleted.');
                                }
                              },
                              icon: Icon(Icons.delete_outline,
                                  color: cc.error),
                            ),
                          ],
                        ),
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
