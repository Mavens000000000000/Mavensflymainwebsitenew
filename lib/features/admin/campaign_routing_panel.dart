/// Campaign procurement routing — the screen that decides who, if
/// anyone, is asked to quote a campaign.
///
/// THE RULE THIS UI EXISTS TO ENFORCE: categorising a campaign as "air
/// ticket" must never, by itself, send its requests to the air-ticket
/// vendor panel. A promotional fare is a specific arrangement with
/// specific suppliers; broadcasting it to everyone leaks the campaign
/// and wastes supplier goodwill. So the category and the routing are
/// separate choices here, routing starts UNCONFIGURED, and an
/// unconfigured campaign shows a loud warning rather than quietly
/// behaving like a normal service request.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../data/admin_api.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/marketing_page.dart';
import '../../data/models/vendor.dart';
import 'admin_hotel_desk.dart' show vendorsProvider;
import '../../data/models/permissions.dart' show staffCan;
import 'admin_providers.dart' show staffListProvider, staffSelfProvider;
import 'widgets/admin_responsive.dart';

/// Editable routing state for one campaign. Owned by the campaign
/// editor so Save writes routing and content in a single document
/// write — two writes would let one land and the other die.
class CampaignRoutingPanel extends ConsumerStatefulWidget {
  const CampaignRoutingPanel({
    super.key,
    required this.slug,
    required this.initial,
    required this.onChanged,
  });

  final String slug;
  final CampaignRouting initial;
  final ValueChanged<CampaignRouting> onChanged;

  @override
  ConsumerState<CampaignRoutingPanel> createState() =>
      _CampaignRoutingPanelState();
}

class _CampaignRoutingPanelState extends ConsumerState<CampaignRoutingPanel> {
  late CampaignRouting _r = widget.initial;
  bool _creatingSheet = false;
  String _sheetResult = '';
  bool _sheetOk = false;

  void _set(CampaignRouting next) {
    setState(() => _r = next);
    widget.onChanged(next);
  }

  /// Creates the campaign's own spreadsheet through the SAME Gateway
  /// action the vendor factory uses — one sheet plant, one allow-list,
  /// one set of headers to keep right.
  Future<void> _createSheet() async {
    if (widget.slug.isEmpty) {
      setState(() {
        _sheetOk = false;
        _sheetResult = 'Save the campaign once first — the sheet is '
            'named after its slug.';
      });
      return;
    }
    setState(() {
      _creatingSheet = true;
      _sheetResult = '';
    });
    try {
      final tab = kServiceTabNames[_r.serviceKey] ?? 'Air Tickets';
      final res = await adminGateway({
        'action': 'createVendorSheet',
        'vendorName': 'CAMPAIGN ${widget.slug}',
        'services': [tab],
      });
      final id = (res['sheetId'] ?? '').toString();
      final url = (res['sheetUrl'] ?? '').toString();
      if (id.isEmpty) throw Exception('the Gateway returned no sheet id');
      _set(_r.copyWith(sheetId: id, sheetUrl: url, sheetTab: tab));
      setState(() {
        _sheetOk = true;
        _sheetResult = 'Campaign sheet created. Rows land in the "$tab" '
            'tab. Remember to press Save draft.';
      });
    } catch (e) {
      setState(() {
        _sheetOk = false;
        _sheetResult = '$e';
      });
    } finally {
      if (mounted) setState(() => _creatingSheet = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vendors = ref.watch(vendorsProvider).value ?? const <Vendor>[];
    // /vendors is readable on procurement.view only (a vendor record
    // carries the supplier's sheet credential). A marketing account
    // without it used to see an EMPTY supplier list and nothing saying
    // why — and saved campaigns with no supplier panel.
    final canSeeVendors =
        staffCan(ref.watch(staffSelfProvider).value, 'procurement.view');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Campaign routing',
          style: AppType.eyebrow(color: cc.textTertiary)),
      const SizedBox(height: 6),
      _statusBanner(),
      if (!canSeeVendors) ...[
        const SizedBox(height: 6),
        Text(
            'The supplier list needs the procurement.view permission — '
            'this account cannot pick suppliers for the campaign. Ask '
            'an admin to grant it, or to set the routing.',
            style: AppType.bodySmall(color: cc.warning)),
      ],
      if (!_canMakeSheet) ...[
        const SizedBox(height: 6),
        Text(
            'Creating the campaign sheet needs the procurement.manage '
            'permission. Everything else on this panel saves normally; '
            'ask an admin to make the sheet.',
            style: AppType.bodySmall(color: cc.warning)),
      ],
      const SizedBox(height: 10),

      // ── Category. Drives the sheet columns and vendor-facing
      //    wording — deliberately NOT the vendor selection.
      DropdownButtonFormField<String>(
        initialValue: _r.serviceKey,
        isDense: true,
        decoration: const InputDecoration(
          labelText: 'Campaign type',
          helperText: 'Sets the sheet columns and the wording vendors '
              'see. It does NOT choose vendors.',
          helperMaxLines: 2,
          isDense: true,
        ),
        items: [
          for (final (key, label) in kCampaignServices)
            DropdownMenuItem(value: key, child: Text(label)),
        ],
        onChanged: (v) => _set(_r.copyWith(serviceKey: v ?? 'flight')),
      ),
      const SizedBox(height: 14),

      // ── WHERE THE LEAD GOES ────────────────────────────────────────
      //
      // Everything below this block is about SUPPLIERS. This block is
      // about our own people, and it is a separate decision: a Saudia
      // promo is quoted by ticketing vendors but its leads might be
      // worked by the Umrah desk, because that is who converts them.
      //
      // Both are applied by the fan-out, server-side. The public form
      // has never been able to read this document and still cannot —
      // staff email addresses do not belong anywhere near a page an
      // ad links to.
      Text('Lead handling (our team)',
          style: AppType.bodySmall(color: cc.ink700)
              .copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(
        initialValue:
            _r.leadDept.isEmpty ? '' : serviceCategoryOf(_r.leadDept),
        isDense: true,
        decoration: const InputDecoration(
          labelText: 'Category of these leads',
          helperText: 'Leave on "From the campaign type" unless this '
              'campaign sells a different service.',
          helperMaxLines: 2,
          isDense: true,
        ),
        items: [
          const DropdownMenuItem(
              value: '', child: Text('From the campaign type')),
          for (final c in kServiceCategories.entries)
            DropdownMenuItem(value: c.key, child: Text(c.value)),
        ],
        onChanged: (v) => _set(_r.copyWith(leadDept: v ?? '')),
      ),
      const SizedBox(height: 10),
      _assignPicker(),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        value: _r.notifyOnLead,
        onChanged: (v) => _set(_r.copyWith(notifyOnLead: v)),
        title: const Text('Notify the team when a lead arrives'),
        subtitle: const Text(
            'A campaign nobody is watching is how a paid click goes '
            'unanswered until the next morning.',
            style: TextStyle(fontSize: 11.5)),
      ),
      const SizedBox(height: 14),

      Text('Vendor routing', style: AppType.bodySmall(color: cc.ink700)
          .copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      // Premium selectable tiles (the ConsoleSelectCard grammar:
      // the fill IS the state) instead of bare radio rows — this
      // choice decides whether a promo leaks to every supplier,
      // so it should read as four deliberate options, not a form
      // default. Same _set call the radios made.
      for (final mode in CampaignRoutingMode.values)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: _ModeTile(
            label: mode.label,
            blurb: _modeBlurb(mode),
            selected: _r.mode == mode,
            onTap: () => _set(_r.copyWith(mode: mode)),
          ),
        ),

      // ── Campaign-specific vendors: the campaign's own book.
      if (_r.mode == CampaignRoutingMode.campaignVendors) ...[
        const SizedBox(height: 8),
        _sheetBlock(),
      ],

      // ── Explicit vendor selection.
      if (_r.mode.usesExplicitVendors) ...[
        const SizedBox(height: 12),
        Text('Vendors for this campaign (${_r.vendorIds.length} selected)',
            style: AppType.bodySmall(color: cc.ink700)
                .copyWith(fontWeight: FontWeight.w700)),
        Text('Only these suppliers receive this campaign. Nothing here '
            'is inferred from the campaign type.',
            style: AppType.bodySmall(color: cc.ink500)),
        const SizedBox(height: 6),
        if (vendors.isEmpty)
          Text('No vendors found. Add them in Procurement Desk › Vendors.',
              style: AppType.bodySmall(color: cc.error))
        else
          Container(
            constraints: const BoxConstraints(maxHeight: 220),
            decoration: BoxDecoration(
              border: Border.all(color: cc.line),
              borderRadius: BorderRadius.circular(AppRadius.xs),
            ),
            child: ListView(shrinkWrap: true, children: [
              for (final v in vendors)
                CheckboxListTile(
                  dense: true,
                  value: _r.vendorIds.contains(v.id),
                  onChanged: (on) {
                    final next = [..._r.vendorIds];
                    if (on == true) {
                      if (!next.contains(v.id)) next.add(v.id);
                    } else {
                      next.remove(v.id);
                    }
                    _set(_r.copyWith(vendorIds: next));
                  },
                  title: Text(v.name, style: AppType.bodySmall()),
                  subtitle: Text(
                      [
                        if (v.serviceKeys.isNotEmpty)
                          v.serviceKeys.join(', '),
                        if (!v.enabled) 'INACTIVE',
                        if (v.sheetId.isEmpty) 'no sheet',
                      ].join(' · '),
                      style: AppType.bodySmall(color: cc.ink500)),
                ),
            ]),
          ),
      ],

      const SizedBox(height: 14),
      AdaptiveRow(spacing: AppSpace.md, children: [
        Expanded(
          child: TextFormField(
            initialValue: _r.maxVendors == 0 ? '' : '${_r.maxVendors}',
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
                labelText: 'Max vendors per request',
                helperText: 'Blank = use the global limit',
                isDense: true),
            onChanged: (v) =>
                _set(_r.copyWith(maxVendors: int.tryParse(v.trim()) ?? 0)),
          ),
        ),
        Expanded(
          child: TextFormField(
            initialValue: _r.slaHours == 0 ? '' : '${_r.slaHours}',
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
                labelText: 'Reply deadline (hours)',
                helperText: 'Blank = the service default',
                isDense: true),
            onChanged: (v) =>
                _set(_r.copyWith(slaHours: int.tryParse(v.trim()) ?? 0)),
          ),
        ),
      ]),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        value: _r.sheetEnabled,
        onChanged: (v) => _set(_r.copyWith(sheetEnabled: v)),
        title: const Text('Deliver rows to the Google Sheet'),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        value: _r.waEnabled,
        onChanged: (v) => _set(_r.copyWith(waEnabled: v)),
        title: const Text('Notify vendors on WhatsApp'),
      ),
    ]);
  }

  /// Who works this campaign's leads.
  ///
  /// Order matters: the FIRST name becomes the lead's `assignedTo`, and
  /// everyone picked is notified. Chips rather than a dropdown because
  /// the common answer is one person and the useful answer is
  /// occasionally three.
  Widget _assignPicker() {
    final staff = ref.watch(staffListProvider).value;
    if (staff == null) {
      return Text('Loading the staff list…',
          style: AppType.bodySmall(color: cc.textTertiary));
    }
    final pickable = [
      for (final m in staff)
        if (m.enabled && m.email.isNotEmpty) m,
    ]..sort((a, b) => a.email.compareTo(b.email));
    if (pickable.isEmpty) {
      return Text('No staff accounts to assign to yet.',
          style: AppType.bodySmall(color: cc.textTertiary));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
          _r.assignTo.isEmpty
              ? 'Assign to (nobody — the lead sits in the department '
                  'queue)'
              : 'Assign to · ${_r.assignTo.first} owns it',
          style: AppType.bodySmall(color: cc.textSecondary)),
      const SizedBox(height: 6),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final m in pickable)
          FilterChip(
            label: Text(m.email, style: const TextStyle(fontSize: 11.5)),
            selected: _r.assignTo.contains(m.email),
            onSelected: (on) {
              final next = [..._r.assignTo];
              // Append, never insert: the first name is the owner, and
              // re-ticking someone must not silently take ownership
              // away from whoever was picked first.
              on ? next.add(m.email) : next.remove(m.email);
              _set(_r.copyWith(assignTo: next));
            },
          ),
      ]),
    ]);
  }

  String _modeBlurb(CampaignRoutingMode m) => switch (m) {
        CampaignRoutingMode.none =>
          'Requests are saved and visible on the desk, but sent to '
              'nobody. This is the safe default.',
        CampaignRoutingMode.serviceVendors =>
          'Reuse the normal panel for this service. Choose this only if '
              'the promo really is open to every supplier.',
        CampaignRoutingMode.campaignVendors =>
          'One selected vendor, quoting into the campaign\'s own sheet '
              '(a book holds one row per request, so one vendor per book).',
        CampaignRoutingMode.manualVendors =>
          'Selected vendors only, each quoting in their own sheet.',
      };

  Widget _statusBanner() {
    final configured = _r.isConfigured;
    final color = configured ? cc.success : cc.error;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .08),
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Row(children: [
        Icon(configured ? Icons.verified_outlined : Icons.warning_amber_rounded,
            color: color, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            configured
                ? 'Routing configured — ${_r.mode.label.toLowerCase()}'
                    '${_r.mode.usesExplicitVendors ? ', ${_r.vendorIds.length} vendor(s)' : ''}.'
                : 'Vendor routing is not configured. Requests will be '
                    'stored in the system but will NOT be sent to vendors.',
            style: AppType.bodySmall(color: cc.ink700)
                .copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ]),
    );
  }

  /// createVendorSheet is gated on procurement.manage by the API, and
  /// the digital-marketing defaults this panel exists for hold no
  /// procurement key at all.
  bool get _canMakeSheet =>
      staffCan(ref.read(staffSelfProvider).value, 'procurement.manage');

  Widget _sheetBlock() {
    final has = _r.sheetId.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cc.ink50,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Campaign Google Sheet',
            style: AppType.bodySmall(color: cc.ink700)
                .copyWith(fontWeight: FontWeight.w700)),
        // A book holds ONE row per request (appendRequest is idempotent
        // on Request ID), so two vendors ticked shared one quote block —
        // the last to type won and the other's price never reached the
        // desk. The fan-out sends each row to its own vendor's sheet in
        // that case and records why; this is where the admin learns it
        // before saving rather than from the ledger afterwards.
        Text(
            has
                ? (_r.vendorIds.length > 1
                    ? 'A book holds ONE row per request, so only one '
                        'vendor can quote into it. With '
                        '${_r.vendorIds.length} ticked, each vendor\'s row '
                        'goes to their own sheet instead — untick down to '
                        'one, or disconnect the book.'
                    : 'The selected vendor quotes into this book.')
                : 'Not connected. Create a sheet, or paste an existing '
                    'sheet id below.',
            style: AppType.bodySmall(
                color: has && _r.vendorIds.length > 1
                    ? cc.error
                    : cc.ink500)),
        const SizedBox(height: 8),
        TextFormField(
          key: ValueKey('campaign-sheet-${_r.sheetId}'),
          initialValue: _r.sheetId,
          decoration: const InputDecoration(
              labelText: 'Sheet ID', isDense: true),
          onChanged: (v) => _set(_r.copyWith(sheetId: v.trim())),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
            // createVendorSheet is gated on procurement.manage by the
            // API, and the marketing defaults the routing panel exists
            // for hold no procurement key at all — so the one button
            // that gives a campaign its leads sheet answered "not
            // authorised", and the campaign saved with no sheet to
            // receive a row.
            onPressed: _creatingSheet || has || !_canMakeSheet
                ? null
                : _createSheet,
            icon: _creatingSheet
                ? const SizedBox(
                    width: 14, height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.add_chart_outlined, size: 16),
            label: Text(_creatingSheet
                ? 'Creating…'
                : has ? 'Sheet connected' : 'Create campaign sheet'),
          ),
          if (has && _r.sheetUrl.isNotEmpty)
            OutlinedButton.icon(
              onPressed: () => openExternalWithFeedback(_r.sheetUrl),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('Open sheet'),
            ),
          if (has)
            TextButton.icon(
              onPressed: () => _set(_r.copyWith(
                  sheetId: '', sheetUrl: '', sheetTab: '')),
              icon: const Icon(Icons.link_off, size: 16),
              label: const Text('Disconnect'),
            ),
        ]),
        if (_sheetResult.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(_sheetResult,
              style: AppType.bodySmall(
                  color: _sheetOk ? cc.success : cc.error)),
        ],
      ]),
    );
  }
}

/// One vendor-routing mode as a premium selectable tile: label +
/// consequence blurb, selected = navy fill with the foreground
/// flipped for the dark console (cc.ink800 inverts there), the
/// same grammar as ConsoleSelectCard with room for the blurb a
/// routing decision needs. 44px+ target, 160ms transition.
class _ModeTile extends StatelessWidget {
  const _ModeTile({
    required this.label,
    required this.blurb,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String blurb;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final onSelected = cc.dark ? cc.paper : Colors.white;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          onTap: selected ? null : onTap,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(
                horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? cc.ink800 : cc.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                  color: selected ? cc.ink800 : cc.line),
              boxShadow: selected ? AppShadows.e1 : const <BoxShadow>[],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 18,
                  color: selected ? onSelected : cc.textTertiary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label,
                          style: AppType.bodySmall(
                            color:
                                selected ? onSelected : cc.textPrimary,
                          ).copyWith(
                              fontSize: 13,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(blurb,
                          style: AppType.bodySmall(
                            color: selected
                                ? onSelected.withValues(alpha: .78)
                                : cc.ink500,
                          ).copyWith(fontSize: 11.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Requests that arrived from a campaign, as a desk view. Kept separate
/// from the service desk so campaign traffic can be read on its own —
/// the brief's "Service Requests vs Campaign Requests" separation —
/// without duplicating the request pipeline.
Stream<List<Map<String, dynamic>>> campaignRequestsStream(String slug) {
  return FirebaseFirestore.instance
      .collection('hotelRequests')
      .where('campaignId', isEqualTo: slug)
      .limit(200)
      .snapshots()
      .map((s) => [
            for (final d in s.docs) {'id': d.id, ...d.data()},
          ]);
}
