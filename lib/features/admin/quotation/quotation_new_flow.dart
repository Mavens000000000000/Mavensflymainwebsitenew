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
import '../../../data/quotation_agents.dart';
import 'new_agent_dialog.dart';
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
  Future<List<QuotationAgent>> Function() loadAgents = fetchQuotationAgents,
}) {
  return showDialog<NewQuotationChoice>(
    context: context,
    builder: (_) =>
        _NewQuotationDialog(viewer: viewer, loadAgents: loadAgents),
  );
}

/// Card copy per service (the approved redesign mock's wording).
const _serviceBlurb = <QuotationType, String>{
  QuotationType.umrahFullPackage:
      'Hotels, visa, transport & ziyarat in one package.',
  QuotationType.hajjPackage:
      'Hajj package: hotels, visa, transport & services.',
  QuotationType.groupTicket: 'Group seats: sector, date, fare per seat.',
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
  QuotationType.hajjPackage: Icons.mosque_outlined,
  QuotationType.groupTicket: Icons.groups_outlined,
  QuotationType.hotel: Icons.apartment_outlined,
  QuotationType.umrahVisa: Icons.badge_outlined,
  QuotationType.transportZiyarat: Icons.directions_bus_outlined,
  QuotationType.tourPackage: Icons.map_outlined,
  QuotationType.visitVisa: Icons.public_outlined,
  QuotationType.airTicket: Icons.flight_outlined,
  QuotationType.customOther: Icons.grid_view_outlined,
};

/// Real builder step count for a type: the four fixed steps
/// (Customer, Travellers & dates, Price summary, Payments & review)
/// plus one per visible block. Computed, never hardcoded, so the card
/// can never promise a step count the builder does not have.
int quotationStepCount(QuotationType t) => 4 + t.sections.length;

class _NewQuotationDialog extends StatefulWidget {
  const _NewQuotationDialog({required this.viewer, required this.loadAgents});

  final StaffMember viewer;

  /// The agent accounts offered while a B2B name is typed.
  final Future<List<QuotationAgent>> Function() loadAgents;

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

  /// Null until asked for; empty with [_agentsFailed] when the server
  /// could not be asked.
  List<QuotationAgent>? _agents;
  bool _agentsFailed = false;

  bool get _b2b => _clientType == QuotationClientType.b2b;

  Future<void> _loadAgents() async {
    if (_agents != null) return;
    _agents = const [];
    try {
      final agents = await widget.loadAgents();
      if (mounted) setState(() => _agents = agents);
    } catch (_) {
      if (mounted) setState(() => _agentsFailed = true);
    }
  }

  /// The agent account chosen from the list, while the name still says
  /// that agent.
  QuotationAgent? _picked;

  QuotationAgent? get _agent =>
      _picked != null &&
              _picked!.name.toLowerCase() == _nameCtrl.text.trim().toLowerCase()
          ? _picked
          : null;

  void _pickAgent(QuotationAgent a) => setState(() {
        _picked = a;
        _nameCtrl.text = a.name;
        if (a.phone.isNotEmpty) _whatsappCtrl.text = a.phone;
        if (a.email.isNotEmpty) _emailCtrl.text = a.email;
      });

  /// The agent accounts matching what is typed, under the name box.
  Widget _agentChoices() {
    final matches = matchingAgents(_agents ?? const [], _nameCtrl.text);
    final chosen = _agent;
    if (matches.isEmpty && chosen != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
            [
              'Agent account',
              if (chosen.identity.isNotEmpty) chosen.identity,
              if (chosen.history.isNotEmpty) chosen.history,
            ].join('  ·  '),
            key: const ValueKey('quotation-agent-picked'),
            style: AppType.bodySmall(color: cc.textSecondary)),
      );
    }
    if (matches.isEmpty) {
      final none = _agents != null &&
          !_agentsFailed &&
          _nameCtrl.text.trim().length >= 2 &&
          !_agents!.any((a) =>
              a.name.toLowerCase() == _nameCtrl.text.trim().toLowerCase());
      final words = _agentsFailed
          ? 'The agent list could not be loaded. Type the name; choose '
              'the agent account in the builder before saving.'
          : none
              ? 'No agent account with this name. Open a new account '
                  'for it below.'
              : null;
      return words == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(words,
                  key: const ValueKey('quotation-agent-note'),
                  style: AppType.bodySmall(color: cc.textSecondary)),
            );
    }
    return Container(
      key: const ValueKey('quotation-agent-choices'),
      margin: const EdgeInsets.only(top: 6),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.line),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final a in matches)
          InkWell(
            key: ValueKey('quotation-agent-${a.name}'),
            onTap: () => _pickAgent(a),
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(children: [
                Icon(Icons.storefront_outlined,
                    size: 16, color: cc.textSecondary),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(a.name,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.body(color: cc.textPrimary)),
                      if (a.identity.isNotEmpty || a.history.isNotEmpty)
                        Text(
                            [
                              if (a.identity.isNotEmpty) a.identity,
                              if (a.history.isNotEmpty) a.history,
                            ].join('  ·  '),
                            overflow: TextOverflow.ellipsis,
                            style:
                                AppType.bodySmall(color: cc.textSecondary)),
                    ],
                  ),
                ),
                if (a.phone.isNotEmpty)
                  Text(a.phone,
                      style: AppType.bodySmall(color: cc.textSecondary)),
              ]),
            ),
          ),
      ]),
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _whatsappCtrl.dispose();
    _emailCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  // A B2B quotation is saved against an agent account: a typed name
  // with no account behind it would only be refused at save.
  bool get _canCreate =>
      _nameCtrl.text.trim().isNotEmpty &&
      (!_b2b || _agent != null || _agentsFailed) &&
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
        agentOrAgency: _b2b && _agent != null ? _agent!.name : '',
        agentCode: _b2b && _agent != null ? _agent!.code : '',
        agentId: _b2b && _agent != null ? _agent!.id : '',
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // On a phone the flow is the whole screen: no floating box with
    // the page showing round it.
    final phone = size.width < 600;
    return Dialog(
      backgroundColor: cc.surface,
      insetPadding: phone
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(phone ? 0 : AppRadius.xl),
      ),
      child: ConstrainedBox(
        constraints: phone
            ? BoxConstraints(
                minWidth: size.width,
                maxWidth: size.width,
                minHeight: size.height,
                maxHeight: size.height)
            : BoxConstraints(
                maxWidth: 860,
                maxHeight: size.height * .92,
              ),
        child: SafeArea(
          child: SingleChildScrollView(
          padding: EdgeInsets.all(phone ? AppSpace.smd : AppSpace.lg),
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
                          'NEW QUOTATION',
                          style: AppType.eyebrow(color: cc.textTertiary)
                              .copyWith(fontSize: 11, letterSpacing: 1.6),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _page == 0
                              ? 'What are you quoting?'
                              : 'Who is this quotation for?',
                          style: AppType.h2(color: cc.textPrimary)
                              .copyWith(
                                  fontSize: phone ? 21 : 26,
                                  fontWeight: FontWeight.w800),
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
                  Container(
                    decoration: BoxDecoration(
                      color: cc.mist,
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: 'Cancel',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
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
      ),
    );
  }

  Widget _servicePage() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, c) {
            final cols = c.maxWidth >= 760
                ? 5
                : c.maxWidth >= 600
                    ? 4
                    : 1;
            // A phone gets a list: one compact row per service.
            if (cols == 1) {
              return Column(children: [
                for (final t in QuotationType.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _ServiceCard(
                      type: t,
                      selected: t == _type,
                      row: true,
                      onTap: () => setState(() {
                        _type = t;
                        _page = 1;
                      }),
                    ),
                  ),
              ]);
            }
            return GridView.count(
              crossAxisCount: cols,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: AppSpace.smd,
              crossAxisSpacing: AppSpace.smd,
              childAspectRatio: cols == 5 ? 0.8 : 0.76,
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
            GradientPrimaryButton(
              label: 'Continue',
              icon: Icons.arrow_forward,
              height: 48,
              onPressed: () => setState(() => _page = 1),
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
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          decoration: BoxDecoration(
            color: cc.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: cc.line),
            boxShadow: AppShadows.e1,
          ),
          child: IntrinsicHeight(
            child: Row(
              children: [
                Container(
                  width: 4,
                  decoration: BoxDecoration(
                    gradient: AppColors.inkGradient,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 14),
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: AppColors.inkGradient,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(_serviceIcon[_type],
                      size: 22, color: AppColors.gold300),
                ),
                const SizedBox(width: AppSpace.smd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _type.label,
                        style: AppType.body(color: cc.textPrimary)
                            .copyWith(
                                fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '${quotationStepCount(_type)}-step builder · '
                        'number issued on save',
                        style: AppType.bodySmall(color: cc.textSecondary),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                  ),
                  onPressed: () => setState(() => _page = 0),
                  icon: const Icon(Icons.swap_horiz, size: 17),
                  label: const Text('Change'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpace.md),
        Text('CLIENT TYPE',
            style: AppType.eyebrow(color: cc.textTertiary)),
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
          onChanged: (i) {
            setState(() => _clientType = i == 0
                ? QuotationClientType.b2c
                : QuotationClientType.b2b);
            if (_b2b) _loadAgents();
          },
        ),
        const SizedBox(height: AppSpace.md),
        _twoCol(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _field(_b2b ? 'Agent name' : 'Customer name', _nameCtrl,
                  hint: _b2b
                      ? 'Name, agent code, company or phone'
                      : 'Customer name',
                  helper: _b2b
                      ? 'Type to choose from your agent accounts.'
                      : 'As it should appear on the quotation.'),
              if (_b2b) _agentChoices(),
              if (_b2b && _agent == null && !_agentsFailed)
                NewAgentButton(
                    typed: _nameCtrl.text,
                    onMade: (a) {
                      _agents = [...?_agents, a];
                      _pickAgent(a);
                    }),
              if (!_b2b)
                NewAgentButton(
                    customer: true,
                    typed: _nameCtrl.text,
                    onMade: (a) => setState(() {
                          _nameCtrl.text = a.name;
                          if (a.phone.isNotEmpty) _whatsappCtrl.text = a.phone;
                          if (a.email.isNotEmpty) _emailCtrl.text = a.email;
                        })),
            ],
          ),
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
                height: 52,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: cc.ink50,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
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
        Builder(builder: (context) {
          // A phone: one full-width line each, so the three steppers
          // line up under each other.
          final wide = MediaQuery.sizeOf(context).width < 600;
          final all = [
            _traveller('Adults', '12+ years', _adults,
                (v) => setState(() => _adults = v), wide: wide),
            _traveller('Children', '2–11 years', _children,
                (v) => setState(() => _children = v), wide: wide),
            _traveller('Infants', 'under 2 years', _infants,
                (v) => setState(() => _infants = v), wide: wide),
          ];
          return wide
              ? Column(children: [
                  for (final t in all)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 8), child: t),
                ])
              : Wrap(
                  spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: all);
        }),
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
            SizedBox(
              height: 48,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                ),
                onPressed: () => setState(() => _page = 0),
                icon: const Icon(Icons.arrow_back, size: 16),
                label: const Text('Back'),
              ),
            ),
            Text(
              '${_adults + _children + _infants} traveller'
              '${(_adults + _children + _infants) == 1 ? '' : 's'} · '
              '${_clientType.label}',
              style: AppType.bodySmall(color: cc.textSecondary)
                  .copyWith(fontWeight: FontWeight.w700),
            ),
            GradientPrimaryButton(
              label: 'Create draft & open builder',
              icon: Icons.arrow_forward,
              height: 48,
              onPressed: _canCreate ? _create : null,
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
                .copyWith(fontWeight: FontWeight.w700, fontSize: 13.5)),
        const SizedBox(height: 7),
        TextField(
          controller: ctrl,
          style: AppType.body(color: cc.textPrimary),
          maxLines: maxLines,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: AppType.body(color: cc.textTertiary),
            helperText: helper,
            filled: true,
            fillColor: cc.ink50,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: BorderSide(color: cc.line),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: BorderSide(color: cc.line),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: BorderSide(color: cc.gold500, width: 2),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          ),
        ),
      ],
    );
  }

  Widget _dateField(String label, DateTime? value, ValueChanged<DateTime> onPick) {
    final set = value != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: AppType.bodySmall(color: cc.textPrimary)
                .copyWith(fontWeight: FontWeight.w700, fontSize: 13.5)),
        const SizedBox(height: 7),
        Material(
          color: set ? cc.gold100 : cc.ink50,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: value ?? DateTime.now(),
                firstDate: DateTime(2024),
                lastDate: DateTime(2032),
              );
              if (picked != null) onPick(picked);
            },
            child: Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(
                  color: set ? cc.gold400 : cc.line,
                  width: set ? 1.5 : 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: set ? cc.gold600 : cc.surface,
                      shape: BoxShape.circle,
                      border:
                          Border.all(color: set ? cc.gold600 : cc.line),
                    ),
                    child: Icon(Icons.calendar_month_outlined,
                        size: 17,
                        color: set ? Colors.white : cc.ink600),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      value == null ? 'Pick a date' : dayOf(value),
                      style: AppType.body(
                              color:
                                  set ? cc.textPrimary : cc.textTertiary)
                          .copyWith(
                              fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                  ),
                  Icon(Icons.chevron_right,
                      size: 20, color: cc.textTertiary),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _traveller(
    String label,
    String sub,
    int value,
    ValueChanged<int> onChanged, {
    bool wide = false,
  }) {
    Widget stepButton(IconData icon, String tip, VoidCallback? onTap,
        {required bool filled}) {
      return Material(
        color: filled ? cc.gold600 : cc.surface,
        shape: CircleBorder(
          side: BorderSide(color: filled ? cc.gold600 : cc.lineStrong),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Tooltip(
            message: tip,
            child: SizedBox(
              width: 36,
              height: 36,
              child: Icon(
                icon,
                size: 18,
                color: onTap == null
                    ? cc.textTertiary
                    : filled
                        ? Colors.white
                        : cc.ink600,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(
        color: cc.surface,
        border: Border.all(color: cc.line),
        borderRadius: BorderRadius.circular(AppRadius.md),
        boxShadow: AppShadows.e1,
      ),
      child: Row(
        mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: AppType.bodySmall(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w700, fontSize: 14)),
              Text(sub, style: AppType.bodySmall(color: cc.textTertiary)),
            ],
          ),
          if (wide) const Spacer() else const SizedBox(width: 14),
          stepButton(Icons.remove, 'One less',
              value > 0 ? () => onChanged(value - 1) : null,
              filled: false),
          SizedBox(
            width: 36,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: AppType.price(color: cc.textPrimary)
                  .copyWith(fontSize: 17),
            ),
          ),
          stepButton(Icons.add, 'One more', () => onChanged(value + 1),
              filled: true),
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
            width: 26,
            height: 26,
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
                ? const Icon(Icons.check, size: 14, color: Colors.white)
                : Text(
                    '$n',
                    style: AppType.bodySmall(
                      color: current ? Colors.white : cc.textSecondary,
                    ).copyWith(fontWeight: FontWeight.w700, fontSize: 12),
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

    Widget line(bool filled) => Container(
          width: 28,
          height: 3,
          margin: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: filled ? cc.gold500 : cc.line,
            borderRadius: BorderRadius.circular(2),
          ),
        );

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          dot(1, 'Choose service'),
          line(page >= 1),
          dot(2, 'Customer'),
          line(page >= 2),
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
    this.row = false,
  });

  final QuotationType type;
  final bool selected;
  final VoidCallback onTap;

  /// One compact line, for a phone.
  final bool row;

  @override
  Widget build(BuildContext context) {
    if (row) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('quotation-service-${type.name}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              gradient: selected ? AppColors.inkGradient : null,
              color: selected ? null : cc.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                  color: selected ? AppColors.gold500 : cc.line,
                  width: selected ? 1.5 : 1),
            ),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: .16)
                      : cc.ink50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(_serviceIcon[type],
                    size: 20,
                    color: selected ? AppColors.gold300 : cc.ink600),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(type.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.body(
                                  color: selected
                                      ? Colors.white
                                      : cc.textPrimary)
                              .copyWith(
                                  fontWeight: FontWeight.w700, fontSize: 15)),
                      const SizedBox(height: 2),
                      Text(_serviceBlurb[type] ?? '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.bodySmall(
                                  color: selected
                                      ? Colors.white.withValues(alpha: .82)
                                      : cc.textSecondary)
                              .copyWith(fontSize: 12)),
                    ]),
              ),
              const SizedBox(width: 8),
              Text('${quotationStepCount(type)} steps',
                  style: AppType.bodySmall(
                          color: selected ? AppColors.gold300 : cc.textTertiary)
                      .copyWith(fontSize: 11, fontWeight: FontWeight.w700)),
              Icon(Icons.chevron_right,
                  size: 20,
                  color: selected ? Colors.white : cc.textTertiary),
            ]),
          ),
        ),
      );
    }
    // Premium v2: the selected card wears the logo gradient with
    // white text and an ice tick badge; unselected cards stay quiet
    // surfaces with a tinted icon disc.
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Stack(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: selected ? AppColors.inkGradient : null,
              color: selected ? null : cc.surface,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(
                color: selected ? AppColors.gold500 : cc.line,
                width: selected ? 2 : 1,
              ),
              boxShadow: selected ? AppShadows.e2 : AppShadows.e1,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: selected
                        ? Colors.white.withValues(alpha: .16)
                        : cc.ink50,
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: selected
                            ? Colors.white.withValues(alpha: .3)
                            : cc.line),
                  ),
                  child: Icon(_serviceIcon[type],
                      size: 20,
                      color: selected ? AppColors.gold300 : cc.ink600),
                ),
                const SizedBox(height: AppSpace.smd),
                Text(
                  type.label,
                  style: AppType.body(
                          color: selected ? Colors.white : cc.textPrimary)
                      .copyWith(
                          fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 3),
                Expanded(
                  child: Text(
                    _serviceBlurb[type] ?? '',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bodySmall(
                        color: selected
                            ? Colors.white.withValues(alpha: .82)
                            : cc.textSecondary),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: selected
                        ? Colors.white.withValues(alpha: .16)
                        : cc.gold100,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    '${quotationStepCount(type)} steps',
                    style: AppType.bodySmall(
                            color: selected
                                ? AppColors.gold300
                                : cc.gold700)
                        .copyWith(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          if (selected)
            Positioned(
              top: 10,
              right: 10,
              child: Container(
                width: 24,
                height: 24,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.gold500,
                ),
                child: const Icon(Icons.check, size: 15, color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }
}
