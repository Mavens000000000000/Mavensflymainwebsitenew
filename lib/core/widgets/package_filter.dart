import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../../data/models/travel_package.dart';
import 'package_card.dart';
import '../i18n/app_lang.dart';

enum _SortBy { recommended, priceLow, priceHigh, durationShort, durationLong }

/// Listing-page grid with a premium filter/sort bar: search, price
/// bucket chips, duration chips and a sort menu — all client-side, so
/// it works identically on live Firestore data and sample data.
///
/// [umrahFacets] adds the departure-city and airline facets from the
/// owner's original umrah-packages page. They keyword-match the whole
/// package text (title, inclusions, custom fields, FAQs…), so they
/// work on any admin-entered package without new data fields.
class FilterablePackageGrid extends StatefulWidget {
  const FilterablePackageGrid(
      {super.key, required this.packages, this.umrahFacets = false});

  final List<TravelPackage> packages;
  final bool umrahFacets;

  @override
  State<FilterablePackageGrid> createState() =>
      _FilterablePackageGridState();
}

class _FilterablePackageGridState extends State<FilterablePackageGrid> {
  final _search = TextEditingController();
  int? _priceBucket; // 0: <300k, 1: 300–500k, 2: 500k+
  int? _durationBucket; // 0: ≤7 nights, 1: 8–12, 2: 13+
  int? _cityIndex;
  int? _airlineIndex;
  _SortBy _sort = _SortBy.recommended;

  // Isolated: in Urdu these rendered as "+ 500k", "nights 12–8"
  // and "+13" — the last two change what the filter means.
  static final _priceLabels =
      ['Under 300k', '300k – 500k', '500k +'].map(ltr).toList();
  static final _durationLabels =
      ['Up to 7 nights', '8–12 nights', '13+'].map(ltr).toList();

  static const _cities = [
    'Lahore',
    'Islamabad',
    'Karachi',
    'Multan',
    'Faisalabad',
  ];

  /// Display label + the lowercase keywords that count as a match.
  static const _airlines = [
    ('Saudia', ['saudia', 'saudi air']),
    ('FlyDubai', ['flydubai', 'fly dubai']),
    ('PIA', ['pia', 'pakistan international']),
    ('Serene Air', ['serene']),
    ('Airblue', ['airblue', 'air blue']),
  ];

  /// All searchable text of a package, lowercased once.
  static String _haystack(TravelPackage p) => [
        p.title,
        p.subtitle,
        p.description,
        p.destination ?? '',
        p.inclusions.join(' '),
        p.itinerary.join(' '),
        for (final f in p.customFields) '${f.label} ${f.value}',
        for (final f in p.faqs) '${f.question} ${f.answer}',
      ].join(' ').toLowerCase();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool get _filtersActive =>
      _priceBucket != null ||
      _durationBucket != null ||
      _cityIndex != null ||
      _airlineIndex != null ||
      _search.text.trim().isNotEmpty;

  List<TravelPackage> get _visible {
    final q = _search.text.trim().toLowerCase();
    var items = widget.packages.where((p) {
      if (q.isNotEmpty &&
          !p.title.toLowerCase().contains(q) &&
          !p.subtitle.toLowerCase().contains(q) &&
          !(p.destination?.toLowerCase().contains(q) ?? false)) {
        return false;
      }
      if (_priceBucket == 0 && p.pricePkr >= 300000) return false;
      if (_priceBucket == 1 &&
          (p.pricePkr < 300000 || p.pricePkr > 500000)) {
        return false;
      }
      if (_priceBucket == 2 && p.pricePkr <= 500000) return false;
      if (_durationBucket == 0 && p.nights > 7) return false;
      if (_durationBucket == 1 && (p.nights < 8 || p.nights > 12)) {
        return false;
      }
      if (_durationBucket == 2 && p.nights < 13) return false;
      if (_cityIndex != null || _airlineIndex != null) {
        final hay = _haystack(p);
        if (_cityIndex != null &&
            !hay.contains(_cities[_cityIndex!].toLowerCase())) {
          return false;
        }
        if (_airlineIndex != null &&
            !_airlines[_airlineIndex!]
                .$2
                .any((k) => hay.contains(k))) {
          return false;
        }
      }
      return true;
    }).toList();
    switch (_sort) {
      case _SortBy.recommended:
        items.sort((a, b) {
          if (a.featured != b.featured) return a.featured ? -1 : 1;
          return a.pricePkr.compareTo(b.pricePkr);
        });
      case _SortBy.priceLow:
        items.sort((a, b) => a.pricePkr.compareTo(b.pricePkr));
      case _SortBy.priceHigh:
        items.sort((a, b) => b.pricePkr.compareTo(a.pricePkr));
      case _SortBy.durationShort:
        items.sort((a, b) => a.nights.compareTo(b.nights));
      case _SortBy.durationLong:
        items.sort((a, b) => b.nights.compareTo(a.nights));
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FilterBar(
          search: _search,
          onChanged: () => setState(() {}),
          priceBucket: _priceBucket,
          onPrice: (i) => setState(
              () => _priceBucket = _priceBucket == i ? null : i),
          priceLabels: _priceLabels,
          durationBucket: _durationBucket,
          onDuration: (i) => setState(
              () => _durationBucket = _durationBucket == i ? null : i),
          durationLabels: _durationLabels,
          cityLabels: widget.umrahFacets ? _cities : null,
          cityIndex: _cityIndex,
          onCity: (i) =>
              setState(() => _cityIndex = _cityIndex == i ? null : i),
          airlineLabels: widget.umrahFacets
              ? [for (final a in _airlines) a.$1]
              : null,
          airlineIndex: _airlineIndex,
          onAirline: (i) => setState(
              () => _airlineIndex = _airlineIndex == i ? null : i),
          sort: _sort,
          onSort: (s) => setState(() => _sort = s),
          resultCount: visible.length,
          filtersActive: _filtersActive,
          onClear: () => setState(() {
            _search.clear();
            _priceBucket = null;
            _durationBucket = null;
            _cityIndex = null;
            _airlineIndex = null;
            _sort = _SortBy.recommended;
          }),
        ),
        const SizedBox(height: AppSpace.lg),
        if (visible.isEmpty)
          _EmptyState(onClear: () => setState(() {
                _search.clear();
                _priceBucket = null;
                _durationBucket = null;
                _cityIndex = null;
                _airlineIndex = null;
              }))
        else
          PackageGrid(packages: visible),
      ],
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.search,
    required this.onChanged,
    required this.priceBucket,
    required this.onPrice,
    required this.priceLabels,
    required this.durationBucket,
    required this.onDuration,
    required this.durationLabels,
    this.cityLabels,
    this.cityIndex,
    required this.onCity,
    this.airlineLabels,
    this.airlineIndex,
    required this.onAirline,
    required this.sort,
    required this.onSort,
    required this.resultCount,
    required this.filtersActive,
    required this.onClear,
  });

  final TextEditingController search;
  final VoidCallback onChanged;
  final int? priceBucket;
  final ValueChanged<int> onPrice;
  final List<String> priceLabels;
  final int? durationBucket;
  final ValueChanged<int> onDuration;
  final List<String> durationLabels;
  final List<String>? cityLabels;
  final int? cityIndex;
  final ValueChanged<int> onCity;
  final List<String>? airlineLabels;
  final int? airlineIndex;
  final ValueChanged<int> onAirline;
  final _SortBy sort;
  final ValueChanged<_SortBy> onSort;
  final int resultCount;
  final bool filtersActive;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.md + 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.ink100),
        boxShadow: AppShadows.rest,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: search,
                  onChanged: (_) => onChanged(),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Search by name or destination…',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      borderSide:
                          const BorderSide(color: AppColors.ink100),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      borderSide:
                          const BorderSide(color: AppColors.ink100),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.sm + 4),
              PopupMenuButton<_SortBy>(
                initialValue: sort,
                onSelected: onSort,
                tooltip: 'Sort',
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md)),
                itemBuilder: (_) => const [
                  PopupMenuItem(
                      value: _SortBy.recommended,
                      child: Text('Recommended')),
                  PopupMenuItem(
                      value: _SortBy.priceLow,
                      child: Text('Price: low to high')),
                  PopupMenuItem(
                      value: _SortBy.priceHigh,
                      child: Text('Price: high to low')),
                  PopupMenuItem(
                      value: _SortBy.durationShort,
                      child: Text('Duration: shortest')),
                  PopupMenuItem(
                      value: _SortBy.durationLong,
                      child: Text('Duration: longest')),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(color: AppColors.ink100),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(Icons.swap_vert,
                          size: 18, color: AppColors.ink500),
                      SizedBox(width: 6),
                      Text('Sort',
                          style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                              color: AppColors.textPrimary)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm + 4),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const _ChipGroupLabel('PRICE'),
              for (final (i, label) in priceLabels.indexed)
                _FilterChip(
                    label: label,
                    selected: priceBucket == i,
                    onTap: () => onPrice(i)),
              const SizedBox(width: AppSpace.sm),
              const _ChipGroupLabel('DURATION'),
              for (final (i, label) in durationLabels.indexed)
                _FilterChip(
                    label: label,
                    selected: durationBucket == i,
                    onTap: () => onDuration(i)),
              if (cityLabels != null) ...[
                const SizedBox(width: AppSpace.sm),
                const _ChipGroupLabel('DEPARTURE'),
                for (final (i, label) in cityLabels!.indexed)
                  _FilterChip(
                      label: label,
                      selected: cityIndex == i,
                      onTap: () => onCity(i)),
              ],
              if (airlineLabels != null) ...[
                const SizedBox(width: AppSpace.sm),
                const _ChipGroupLabel('AIRLINE'),
                for (final (i, label) in airlineLabels!.indexed)
                  _FilterChip(
                      label: label,
                      selected: airlineIndex == i,
                      onTap: () => onAirline(i)),
              ],
              if (filtersActive) ...[
                const SizedBox(width: AppSpace.sm),
                TextButton.icon(
                  onPressed: onClear,
                  icon: const Icon(Icons.close, size: 14),
                  label: Text('Clear · $resultCount result'
                      '${resultCount == 1 ? '' : 's'}'),
                  style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _ChipGroupLabel extends StatelessWidget {
  const _ChipGroupLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text,
        style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.4,
            color: AppColors.textTertiary));
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip(
      {required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // A single-select filter. `selected` is the part that matters: it is
    // how a screen-reader user knows which filter is already applied,
    // which the colour swap alone does not convey.
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          padding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? AppColors.ink800 : Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
                color: selected ? AppColors.ink800 : AppColors.ink100),
          ),
          child: Text(label,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : AppColors.textSecondary)),
        ),
      ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onClear});
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 56),
      decoration: BoxDecoration(
        color: AppColors.ink50,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.ink100),
      ),
      child: Column(
        children: [
          const Icon(Icons.travel_explore,
              size: 40, color: AppColors.textTertiary),
          const SizedBox(height: AppSpace.md),
          const Text('No packages match these filters',
              style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: AppColors.textPrimary)),
          const SizedBox(height: 6),
          const Text(
              'Try widening the price or duration — or ask us on '
              'WhatsApp for a custom quote.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: AppSpace.md),
          OutlinedButton.icon(
            onPressed: onClear,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('Clear filters'),
          ),
        ],
      ),
    );
  }
}
