/// Popup-guided new-quotation flow (owner directive 2026-11-28,
/// Console UX Phase 2): "New quotation" opens a popup to choose the
/// service, then a popup for client type + customer basics, then the
/// builder opens prefilled — a SaaS-style guided start instead of
/// landing on a blank 7-step form.
///
/// The dialogs collect ONLY what the builder's step 1 already holds
/// (type, client type, customer, WhatsApp, email, travellers, dates,
/// notes). Nothing here numbers, prices, or saves anything: the
/// number is issued by the system on save, and the draft
/// autosaves from the moment the builder opens.
library;

import 'package:flutter/material.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../data/models/cms_models.dart';
import '../widgets/admin_responsive.dart';
import '../widgets/admin_ui.dart';
import '../widgets/console_components.dart';
import 'admin_quotation_models.dart';

/// What the flow hands back: the chosen service + a prefilled header.
typedef NewQuotationChoice = ({QuotationType type, QuotationHeader header});

/// Runs the two-popup flow. Returns null when the user cancels.
/// The caller pushes the builder with the choice.
Future<NewQuotationChoice?> showNewQuotationFlow(
  BuildContext context, {
  required StaffMember viewer,
}) {
  return showDialog<NewQuotationChoice>(
    context: context,
    builder: (_) => _NewQuotationDialog(viewer: viewer),
  );
}

/// Card copy per service (the approved redesign mock's wording).
const _serviceBlurb = <QuotationType, String>{
  QuotationType.umrahFullPackage:
      'Hotels, visa, transport & ziyarat in one package.',
  QuotationType.hotel: 'Makkah / Madinah hotels only, per room & night.',
  QuotationType.umrahVisa: 'Visa only, priced per traveller by duration.',
  QuotationType.transportZiyarat:
      'Airport transfers, intercity & ziyarat trips.',
  QuotationType.tourPackage: 'Tours & sightseeing packages, custom days.',
  QuotationType.visitVisa: 'Visit visas for other countries.',
  QuotationType.airTicket: 'Flights only — sectors, dates & fares.',
  QuotationType.customOther: 'Anything else — free-form service lines.',
};

const _serviceIcon = <QuotationType, IconData>{
  QuotationType.umrahFullPackage: Icons.nightlight_outlined,
  QuotationType.hotel: Icons.apartment_outlined,
  QuotationType.umrahVisa: Icons.badge_outlined,
  QuotationType.transportZiyarat: Icons.directions_bus_outlined,
  QuotationType.tourPackage: Icons.map_outlined,
  QuotationType.visitVisa: Icons.public_outlined,
  QuotationType.airTicket: Icons.flight_outlined,
  QuotationType.customOther: Icons.grid_view_outlined,
};

/// Real builder step count for a type: the three fixed steps
/// (Type & customer, Price summary, Payments & review) plus one per
/// visible block. Computed, never hardcoded, so the card can never
/// promise a step count the builder does not have.
int quotationStepCount(QuotationType t) => 3 + t.sections.length;

class _NewQuotationDialog extends StatefulWidget {
  const _NewQuotationDialog({required this.viewer});

  final StaffMember viewer;

  @override
  State<_NewQuotationDialog> createState() => _NewQuotationDialogState();
}

class _NewQuotationDialogState extends State<_NewQuotationDialog> {
  int _page = 0; // 0 = choose service, 1 = customer
  QuotationType _type = QuotationType.umrahFullPackage;
  QuotationClientType _clientType = QuotationClientType.b2c;

  final _nameCtrl = TextEditingController();
  final _whatsappCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  int _adults = 2;
  int _children = 0;
  int _infants = 0;
  DateTime? _from;
  DateTime? _to;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _whatsappCtrl.dispose();
    _emailCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  bool get _canCreate =>
      _nameCtrl.text.trim().isNotEmpty &&
      (_adults + _children + _infants) > 0;

  void _create() {
    Navigator.of(context).pop<NewQuotationChoice>((
      type: _type,
      header: QuotationHeader(
        clientType: _clientType,
        customer: _nameCtrl.text.trim(),
        whatsapp: _whatsappCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        adults: _adults,
        children: _children,
        infants: _infants,
        takeOff: _from,
        returnDate: _to,
        preparedBy: widget.viewer.name,
        remarks: _notesCtrl.text.trim(),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      backgroundColor: cc.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 760,
          maxHeight: size.height * .92,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _page == 0
                              ? 'New quotation — what are you quoting?'
                              : 'Who is this quotation for?',
                          style: AppType.h2(color: cc.textPrimary),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _page == 0
                              ? 'Pick the service. The builder will open '
                                  'with only the steps that service needs.'
                              : 'Just the basics — everything else is '
                                  'filled in the builder, step by step.',
                          style: AppType.bodySmall(color: cc.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Cancel',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              _FlowSteps(page: _page),
              const SizedBox(height: AppSpace.md),
              if (_page == 0) _servicePage() else _customerPage(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _servicePage() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, c) {
            final cols = c.maxWidth >= 640 ? 4 : (c.maxWidth >= 400 ? 2 : 1);
            return GridView.count(
              crossAxisCount: cols,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: AppSpace.sm,
              crossAxisSpacing: AppSpace.sm,
              childAspectRatio: cols == 1 ? 2.6 : 0.88,
              children: [
                for (final t in QuotationType.values)
                  _ServiceCard(
                    type: t,
                    selected: t == _type,
                    onTap: () => setState(() {
                      _type = t;
                      _page = 1;
                    }),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: AppSpace.md),
        Container(
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.sm, vertical: AppSpace.sm),
          decoration: BoxDecoration(
            color: cc.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: cc.line),
            boxShadow: AppShadows.e2,
          ),
          child: Row(
          children: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            const Spacer(),
            Flexible(
              child: Text(
                'Tip: click a card to continue',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodySmall(color: cc.textTertiary),
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            FilledButton.icon(
              onPressed: () => setState(() => _page = 1),
              icon: const Icon(Icons.arrow_forward, size: 16),
              label: const Text('Continue'),
            ),
          ],
          ),
        ),
      ],
    );
  }

  Widget _customerPage() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Chosen service summary + Change (mock).
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.sm,
          ),
          decoration: BoxDecoration(
            color: cc.ink50,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: cc.line),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: cc.ink800,
                  borderRadius: BorderRadius.circular(AppRadius.xs),
                ),
                child: Icon(_serviceIcon[_type], size: 18, color: Colors.white),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _type.label,
                      style: AppType.body(color: cc.textPrimary)
                          .copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${quotationStepCount(_type)}-step builder · '
                      'number issued on save',
                      style: AppType.bodySmall(color: cc.textSecondary),
                    ),
                  ],
                ),
              ),
              OutlinedButton(
                onPressed: () => setState(() => _page = 0),
                child: const Text('Change'),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.md),
        Text('CLIENT TYPE',
            style: AppType.eyebrow(color: cc.gold600)),
        const SizedBox(height: AppSpace.xxs),
        Text('Client type',
            style: AppType.bodySmall(color: cc.textPrimary)
                .copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        SegmentedFilter(
          options: const [
            SegmentedOption('B2C — Direct customer'),
            SegmentedOption('B2B — Travel agent'),
          ],
          selectedIndex:
              _clientType == QuotationClientType.b2c ? 0 : 1,
          onChanged: (i) => setState(() => _clientType = i == 0
              ? QuotationClientType.b2c
              : QuotationClientType.b2b),
        ),
        const SizedBox(height: AppSpace.md),
        _twoCol(
          _field('Customer name', _nameCtrl,
              hint: 'Customer name',
              helper: 'As it should appear on the quotation.'),
          _field(
            'WhatsApp number',
            _whatsappCtrl,
            hint: '03XX-XXXXXXX',
            helper: 'Quotation PDF is sent on this number.',
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        _twoCol(
          _field('Email (optional)', _emailCtrl,
              hint: 'customer@example.com',
              helper: 'Only used if the quotation is emailed.'),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Prepared by',
                  style: AppType.bodySmall(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Container(
                height: 48,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: cc.mist,
                  borderRadius: BorderRadius.circular(AppRadius.xs),
                  border: Border.all(color: cc.line),
                ),
                child: Text(
                  widget.viewer.name,
                  style: AppType.body(color: cc.textSecondary),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.md),
        Text('Travellers',
            style: AppType.bodySmall(color: cc.textPrimary)
                .copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            _traveller('Adults', '12+ years', _adults,
                (v) => setState(() => _adults = v)),
            _traveller('Children', '2–11 years', _children,
                (v) => setState(() => _children = v)),
            _traveller('Infants', 'under 2 years', _infants,
                (v) => setState(() => _infants = v)),
          ],
        ),
        const SizedBox(height: AppSpace.md),
        _twoCol(
          _dateField('Travel from', _from, (d) => setState(() => _from = d)),
          _dateField('Travel to', _to, (d) => setState(() => _to = d)),
        ),
        const SizedBox(height: AppSpace.sm),
        _field(
          'Notes (optional)',
          _notesCtrl,
          hint: 'Anything the desk should remember about this customer…',
          maxLines: 2,
        ),
        const SizedBox(height: AppSpace.md),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.sm,
          ),
          decoration: BoxDecoration(
            color: cc.success.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Row(
            children: [
              Icon(Icons.check_circle_outline, size: 16, color: cc.success),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Your draft autosaves as you type. Close anytime — '
                  'continue from the list, exactly where you left off.',
                  style: AppType.bodySmall(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.md),
        Container(
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.sm, vertical: AppSpace.sm),
          decoration: BoxDecoration(
            color: cc.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: cc.line),
            boxShadow: AppShadows.e2,
          ),
          child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpace.md,
          runSpacing: AppSpace.sm,
          children: [
            TextButton.icon(
              onPressed: () => setState(() => _page = 0),
              icon: const Icon(Icons.arrow_back, size: 16),
              label: const Text('Back'),
            ),
            Text(
              '${_adults + _children + _infants} traveller'
              '${(_adults + _children + _infants) == 1 ? '' : 's'} · '
              '${_clientType.label}',
              style: AppType.bodySmall(color: cc.textSecondary)
                  .copyWith(fontWeight: FontWeight.w700),
            ),
            FilledButton.icon(
              onPressed: _canCreate ? _create : null,
              icon: const Icon(Icons.arrow_forward, size: 16),
              label: const Text('Create draft & open builder'),
            ),
          ],
          ),
        ),
      ],
    );
  }

  Widget _twoCol(Widget a, Widget b) {
    return AdaptiveRow(
      spacing: AppSpace.md,
      children: [Expanded(child: a), Expanded(child: b)],
    );
  }

  Widget _field(
    String label,
    TextEditingController ctrl, {
    String? hint,
    String? helper,
    int maxLines = 1,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: AppType.bodySmall(color: cc.textPrimary)
                .copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        TextField(
          controller: ctrl,
          maxLines: maxLines,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: hint,
            helperText: helper,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.xs),
              borderSide: BorderSide(color: cc.line),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
        ),
      ],
    );
  }

  Widget _dateField(String label, DateTime? value, ValueChanged<DateTime> onPick) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: AppType.bodySmall(color: cc.textPrimary)
                .copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          onPressed: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: value ?? DateTime.now(),
              firstDate: DateTime(2024),
              lastDate: DateTime(2032),
            );
            if (picked != null) onPick(picked);
          },
          icon: const Icon(Icons.calendar_month_outlined, size: 16),
          label: Text(value == null ? 'Pick a date' : dayOf(value)),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            alignment: Alignment.centerLeft,
          ),
        ),
      ],
    );
  }

  Widget _traveller(
    String label,
    String sub,
    int value,
    ValueChanged<int> onChanged,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        border: Border.all(color: cc.line),
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: AppType.bodySmall(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w700)),
              Text(sub, style: AppType.bodySmall(color: cc.textTertiary)),
            ],
          ),
          const SizedBox(width: 12),
          IconButton(
            icon: const Icon(Icons.remove, size: 16),
            onPressed: value > 0 ? () => onChanged(value - 1) : null,
            visualDensity: VisualDensity.compact,
          ),
          Text('$value',
              style: AppType.price(color: cc.textPrimary)
                  .copyWith(fontSize: 16)),
          IconButton(
            icon: const Icon(Icons.add, size: 16),
            onPressed: () => onChanged(value + 1),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

/// The 1-2-3 progress strip across the top of both popups.
class _FlowSteps extends StatelessWidget {
  const _FlowSteps({required this.page});

  final int page;

  @override
  Widget build(BuildContext context) {
    Widget dot(int n, String label) {
      final done = page > n - 1;
      final current = page == n - 1;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              // B5 (spec §4.3): done = green tick, active = ice.
              // gold600 (ice600) keeps the white number AA-legible.
              color: done
                  ? cc.success
                  : current
                      ? cc.gold600
                      : cc.mist,
            ),
            child: done
                ? const Icon(Icons.check, size: 13, color: Colors.white)
                : Text(
                    '$n',
                    style: AppType.bodySmall(
                      color: current ? Colors.white : cc.textSecondary,
                    ).copyWith(fontWeight: FontWeight.w700, fontSize: 11),
                  ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: AppType.bodySmall(
              color: current ? cc.ink800 : cc.textTertiary,
            ).copyWith(
              fontWeight: current ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      );
    }

    Widget line() => Container(
          width: 28,
          height: 2,
          margin: const EdgeInsets.symmetric(horizontal: 8),
          color: cc.line,
        );

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          dot(1, 'Choose service'),
          line(),
          dot(2, 'Customer'),
          line(),
          dot(3, 'Build quotation'),
        ],
      ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final QuotationType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Stack(
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpace.md),
            decoration: BoxDecoration(
              // B5 (spec §4.3): the selected card carries an ice
              // ring on an ice tint, plus the tick badge below.
              color: selected ? cc.gold100 : cc.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: selected ? cc.gold500 : cc.line,
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: cc.ink100,
                    borderRadius: BorderRadius.circular(AppRadius.xs),
                  ),
                  child: Icon(_serviceIcon[type], size: 20, color: cc.ink500),
                ),
                const SizedBox(height: AppSpace.sm),
                Text(
                  type.label,
                  style: AppType.body(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Expanded(
                  child: Text(
                    _serviceBlurb[type] ?? '',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bodySmall(color: cc.textSecondary),
                  ),
                ),
                Text(
                  '${quotationStepCount(type)} steps',
                  style: AppType.bodySmall(color: cc.ink500)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          if (selected)
            Positioned(
              top: 8,
              right: 8,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: cc.gold600,
                ),
                child: const Icon(Icons.check, size: 14, color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }
}
